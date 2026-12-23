# `infra/` — Terraform (Cloudflare)

Manages exactly two things:

- the **public** `A` record for the portfolio site only (`cloudflare-dns.tf`);
- the Cloudflare **R2 bucket + retention lifecycle** for `pg_dumpall` backups (`r2-backups.tf`).

Terraform state is stored in a separate R2 bucket (`tfstate`), never in this repo.

## 0. Prerequisites

- Terraform >= 1.6, run from your workstation (not the VPS).
- A Cloudflare API token with `Zone:DNS:Edit` and `Account:R2:Edit`:

```bash
export CLOUDFLARE_API_TOKEN=<token>
```

## 1. Bootstrap the R2 state bucket (once)

1. Cloudflare dashboard → **R2 → Create bucket** → name `tfstate` (same location as the backup bucket).
2. **R2 → Manage R2 API Tokens → Create API token** → *Object Read & Write*, scoped to `tfstate`.
3. Export the S3-compatible credentials:

```bash
export AWS_ACCESS_KEY_ID=<r2 access key id>
export AWS_SECRET_ACCESS_KEY=<r2 secret access key>
```

4. In `versions.tf`, uncomment the `backend "s3" { ... }` block and replace
   `<cloudflare_account_id>` with your 32-character account id.

## 2. Configure variables

```bash
cd infra
cp terraform.tfvars.example terraform.tfvars   # git-ignored; fill in real values
```

## 3. Plan and apply

```bash
terraform init      # downloads the cloudflare provider (~> 4.0) and connects to the R2 backend
terraform plan
terraform apply
```

## Notes

- **Nothing internal gets public DNS.** Argo CD, Vaultwarden, Grafana, Prometheus,
  Alertmanager, n8n, Homepage, OmniRoute and Hermes are reachable only over
  Tailscale (`scripts/tailscale-serve.sh`). Never add records for them here.
- The lifecycle rule expires objects under `pg_dumpall/` after
  `backup_retention_days`; the CronJob only uploads, R2 prunes.
- `terraform.tfvars`, state files and `.terraform/` must never be committed.
