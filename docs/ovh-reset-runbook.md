# OVHcloud `vps3` Reset Runbook

Rebuild the single-node OVHcloud `vps3` (6 vCores / 12 GB RAM / 100 GB disk) as a fresh
Ubuntu 24.04 LTS minimal host and bring the whole GitOps + AIOps platform back from Git.

> **Why**: the current VPS is dirty and we already have backups, so a clean rebuild is faster
> and safer than in-place surgery. Everything except secrets lives in
> `github.com/richard15au/k3s-gitops-aiops`; secrets and the Vaultwarden vault are restored
> from your local backups below. Real IPs, tokens and passwords never go into Git.

---

## 0. Pre-flight — confirm you have everything

Stop here until every box is ticked:

- [ ] **Vaultwarden vault export** (`.json`/`.csv`) downloaded and openable locally.
- [ ] **Local `.env` backups** of `/opt/docker/arcane/.env` and `/opt/docker/main-stack/.env`
      (copy them off the VPS now, e.g. `scp` into `~/vps-backup/`).
- [ ] **Database dumps** you care about (anything outside PostgreSQL `postgres-main`,
      which is recreated empty and only restored if you kept a `pg_dumpall` archive).
- [ ] **Cloudflare**: `CLOUDFLARE_API_TOKEN` in a password manager, R2 S3 credentials for the
      `tfstate` bucket, and the R2 backup bucket (`k3s-postgres-backups`) still intact.
- [ ] **Tailscale admin console** access (to remove the stale `vps3` machine node).
- [ ] **OVHcloud manager** access to `vps3`.

---

## 1. Reinstall `vps3` with Ubuntu 24.04 LTS minimal

1. OVHcloud manager → **Bare Metal Cloud / VPS → `vps3` → Reinstall my server**.
2. Distribution: **Ubuntu 24.04 LTS (minimal)**; SSH key: add your public key (no password login).
3. Wait for the "installation complete" email, note the new IPv4 if it changed, then check DNS:

   ```bash
   dig +short portfolio.example.com   # replace with your real portfolio hostname
   ```

   If the IPv4 changed: in `infra/`, update `vps_ipv4` in `terraform.tfvars`, then
   `terraform apply` (step 5).

---

## 2. First login and host bootstrap

```bash
ssh ubuntu@<vps-ipv4>
sudo apt-get update && sudo apt-get install -y git
git clone https://github.com/richard15au/k3s-gitops-aiops.git ~/k3s-gitops-aiops
cd ~/k3s-gitops-aiops
```

Run the 10-stage bootstrap (system packages, UFW, Tailscale, K3s, Helm, Cilium,
cert-manager, CloudNativePG, Argo CD, verification):

```bash
# Unattended Tailscale join (create the auth key in the Tailscale admin console):
sudo TAILSCALE_AUTHKEY=tskey-auth-xxxxx-xxxxx ./scripts/bootstrap.sh
# ...or just `sudo ./scripts/bootstrap.sh` and follow the printed login URL.
```

Every stage prints `PASS`/`FAIL` lines. Do not continue past a `FAIL` — re-run the script
after fixing it (the script is idempotent). **Public SSH (22/tcp) stays open for now.**

In the Tailscale admin console, delete the old `vps3` machine entry if it is still listed,
so the new node claims the hostname.

---

## 3. Verify Tailscale SSH, then lock down public SSH

Open a **second** terminal first and confirm the private path works:

```bash
ssh ubuntu@<host>.<tailnet>.ts.net      # must succeed before locking down
```

Then, keeping that first session open:

```bash
cd ~/k3s-gitops-aiops
sudo ./scripts/bootstrap.sh --lock-ssh
```

This removes the `22/tcp` rule from UFW; afterwards only `80/tcp` and `443/tcp`
(public portfolio Ingress) and traffic on `tailscale0` are allowed. If the Tailscale
session drops and you still have one SSH session, re-open it with
`sudo ufw allow 22/tcp` and debug.

---

## 4. Create Kubernetes `Secret`s from the local `.env` backups

Copy the local backups to the VPS over Tailscale (`scp`), then create the Secrets.
Check the Secret names/keys each app expects before creating them:

```bash
grep -rn "secretKeyRef\|envFrom\|secretName" gitops/apps/<app>
```

```bash
# Example: one Secret per app from its .env backup (never commit these files).
kubectl -n <namespace> create secret generic <secret-name> \
  --from-env-file=$HOME/vps-backup/arcane.env \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl -n <namespace> create secret generic <secret-name> \
  --from-env-file=$HOME/vps-backup/main-stack.env \
  --dry-run=client -o yaml | kubectl apply -f -
```

Generate fresh values for anything that was an API token, DB password, `ADMIN_TOKEN`
or webhook URL — do not reuse old ones. Then delete the `.env` copies from the VPS
once the Secrets exist (`shred -u $HOME/vps-backup/*.env`) — K3s `--secrets-encryption`
keeps them encrypted at rest inside the cluster.

---

## 5. Apply Cloudflare DNS + R2 backups (from your workstation)

```bash
cd infra
cp terraform.tfvars.example terraform.tfvars   # fill in real values, never commit
export CLOUDFLARE_API_TOKEN=...
terraform init && terraform plan && terraform apply
```

See `infra/README.md` for the one-time R2 `tfstate` bucket bootstrap. This creates the
public `A` record for the portfolio **only**, plus the `k3s-postgres-backups` R2 bucket
and its retention lifecycle. No internal service gets public DNS.

---

## 6. Apply the Argo CD App-of-Apps root

```bash
kubectl apply -f gitops/bootstrap/root-app.yaml
kubectl -n argocd get applications
```

Argo CD then reconciles `gitops/apps/*`: `postgres` (`postgres-main`, PostgreSQL 17 +
`pgvector`), `portfolio` (public Ingress + cert-manager TLS), and the private stack
(`vaultwarden`, `homepage`, `n8n`, `omniroute`, `hermes`, `monitoring`, `k8sgpt`).
Wait for `postgres-main` to be healthy:

```bash
kubectl -n default get clusters.postgresql.cnpg.io
kubectl -n default get pods -l cnpg.io/cluster=postgres-main
```

---

## 7. Expose the private services over Tailscale HTTPS

```bash
sudo ./scripts/tailscale-serve.sh
```

It maps: `443 → vaultwarden (30443)`, `8443 → grafana (30300)`, `8444 → argocd (30444)`,
`8445 → n8n (30678)`, `8446 → homepage (30301)`, `8447 → prometheus (30900)`,
`8448 → alertmanager (30903)` and prints `tailscale serve status`.

Argo CD login (`https://<host>.<tailnet>.ts.net:8444`, user `admin`):

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
```

---

## 8. Restore the Vaultwarden vault

Vaultwarden starts with an empty database, so the account must be created **without**
opening public signups (`SIGNUPS_ALLOWED=false` always):

1. Get the admin token from the Vaultwarden Secret and open
   `https://<host>.<tailnet>.ts.net/admin`.
2. **Invite** your email address from the admin panel (invite works with signups disabled).
3. Follow the invite link, create the account, then import the saved vault export
   (`.json` preferred over `.csv`) under **Tools → Import data**.
4. Confirm the enforcement, then delete the export from your laptop's clipboard/downloads:

   ```bash
   kubectl -n vaultwarden get deploy vaultwarden \
     -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="SIGNUPS_ALLOWED")].value}'
   # must print: false
   ```

5. Log in with the Bitwarden mobile app using `https://<host>.<tailnet>.ts.net`
   (port 443, valid `*.ts.net` certificate) to confirm sync works.

---

## 9. Test the `pg_dumpall` → R2 backup CronJob

```bash
kubectl get cronjob -A | grep -i dump
kubectl -n <namespace> create job --from=cronjob/<cronjob-name> pg-dumpall-manual-$(date +%s)
kubectl -n <namespace> logs job/pg-dumpall-manual-<timestamp> -f
```

Confirm the compressed dump landed in R2:

```bash
export AWS_ACCESS_KEY_ID=<r2 key id> AWS_SECRET_ACCESS_KEY=<r2 secret key>
aws s3 ls s3://k3s-postgres-backups/pg_dumpall/ \
  --endpoint-url https://<cloudflare_account_id>.r2.cloudflarestorage.com
```

A fresh object dated today = the backup pipeline is restored. Delete the manual Job afterwards
(`kubectl -n <namespace> delete job pg-dumpall-manual-<timestamp>`) so the next scheduled run
starts clean.

---

## 10. Post-reset checklist

- [ ] `ufw status` shows only `80/tcp`, `443/tcp` and `tailscale0`.
- [ ] `kubectl get nodes` → `Ready`; Cilium, cert-manager, CloudNativePG and Argo CD pods healthy.
- [ ] `https://portfolio.example.com` serves the public site over valid TLS.
- [ ] `tailscale serve status` shows all seven mappings.
- [ ] Vaultwarden login + sync work; `SIGNUPS_ALLOWED=false`.
- [ ] Argo CD shows every Application `Synced`/`Healthy`.
- [ ] Manual `pg_dumpall` run produced an object in R2.
- [ ] No `.env`, kubeconfig, export or token left on the VPS or in Git (`git status` clean).
