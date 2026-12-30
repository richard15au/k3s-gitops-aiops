# OVH VPS3 K3s GitOps + AIOps Platform — Permanent Agent & RichPlugin Rules (`AGENTS.md`)

> **Always active in every session.** Antigravity automatically discovers and loads this file and `.agents/plugins/` on startup—follow these rules automatically without the user having to ask.

---

## 1. RichPlugin Workflow (Mandatory)
- **Installed plugins:** `.agents/plugins/rich-plugin/`, `.agents/plugins/ecc` (symlinked), `.agents/plugins/ponytail` (symlinked), with repo config in `.agents/stack.json` and global AI/ML API credentials in `~/.config/rich-plugin/env` (**never read, print, or commit secrets**).
- **Orchestrator role:** Plan, delegate, review diffs, run verification checks, and manage git branches/commits/PRs. Keep your own reading small and focused.
- **Apply `size-rule` before writing code or manifests:**
  - **Direct (do it yourself):** ≤ 2 files and ~60 changed lines, one-line fixes, config tweaks, or small doc edits.
  - **Delegate to AI/ML API workers:** ≥ 3 files or ~80+ lines, multi-manifest scaffolds, test suites (`--role qa`), or larger architecture/changelog docs (`--role docs`).
  - Run workers detached with log output:
    ```bash
    mkdir -p .agents/logs
    python3 .agents/plugins/rich-plugin/scripts/worker.py --role builder --max-turns 65 @.agents/logs/task.md > .agents/logs/w-<name>.out 2>&1; echo "exit $?" >> .agents/logs/w-<name>.out
    ```
- **Worker completion & review:**
  - Do **not** poll workers in a tight loop; rely on background task notifications and report completion promptly.
  - Use `ponytail-review` after implementation to trim bloat and keep diffs minimal.
  - **Strike rule:** Exit code `2` or failing checks = Strike 1 (inspect partial work first; if files are valid, finish/verify directly, otherwise rerun once with the exact error). Two strikes on the same file = fix it yourself. Exit code `1` = retry once, then fix directly.
- **Git, Specs & Vault conventions:**
  - **Repository:** `https://github.com/richard15au/k3s-gitops-aiops` (**public repo** — enforce strict zero-secrets, zero real IPs/keys/credentials hygiene on every commit).
  - Never push directly to `main` (after initial repo bootstrap). Work on feature/fix branches (`feat/<name>`, `fix/<name>`, `chore/<name>`) using Conventional Commits and open PRs via `gh pr create`.
  - `vault/specs/` is human-owned (only tick checkboxes in `## Tasks` after completion). Write a changelog entry in `vault/changelog/<YYYY-MM-DD>-<slug>.md` for every feature PR.

---

## 2. Target Platform & Architecture Constraints
- **Host:** Single-node **OVHcloud `vps3`** (6 vCores, 12 GB RAM, 100 GB disk), fresh Ubuntu 24.04 LTS minimal.
- **Cluster Stack:**
  - **K3s** single-node server installed with `--flannel-backend=none --disable-network-policy --secrets-encryption` (keep built-in **Traefik** as public Ingress controller).
  - **Cilium** CNI installed via Helm (manages pod networking and `CiliumNetworkPolicy` egress/ingress controls).
  - **Argo CD** (App-of-Apps pattern rooted at `gitops/bootstrap/root-app.yaml`).
  - **cert-manager** (Let's Encrypt TLS for public Ingress only).
  - **CloudNativePG** operator running `postgres-main` (PostgreSQL 17 + `pgvector`, `15Gi` `local-path` PVC, DNS `postgres-main-rw.default.svc.cluster.local:5432`, separate DB/user per app, daily compressed `pg_dumpall` CronJob → Cloudflare R2).
- **Repository Layout:**
  - `scripts/bootstrap.sh` — idempotent Ubuntu 24.04 host bootstrap + stage verification.
  - `infra/` — **Terraform** (not OpenTofu; Cloudflare R2 remote state, public portfolio DNS only, R2 backup bucket & lifecycle rules).
  - `gitops/bootstrap/root-app.yaml` — Argo CD App-of-Apps root manifest.
  - `gitops/apps/` — `postgres`, `monitoring`, `k8sgpt`, `portfolio`, `homepage`, `n8n`, `omniroute`, `hermes`, `tailscale-operator` (Vaultwarden removed in favor of local-first RichVault on Windows).

---

## 3. Non-Negotiable Security & Operational Rules
1. **Strict Public vs. Private Isolation:**
   - **Public (Traefik `Ingress` + `cert-manager` TLS):** `portfolio` **only** — completely public, read-only, zero authentication (no OAuth/Entra ID). Future video showcase assets must be served from Cloudflare R2 or YouTube embeds, never from K3s disk.
   - **Private (NO public Traefik `Ingress`):** `argocd`, `homepage`, `n8n`, `omniroute`, `hermes`, `grafana`, `prometheus`, `alertmanager`. Access strictly over **Tailscale** (`ingressClassName: tailscale` via Tailscale Kubernetes Operator → `https://<app>.tailcc682c.ts.net`).
   - **Master Secrets:** Stored locally in **RichVault** on Windows; pushed out-of-band to encrypted K3s `Secret`s on `ovh-rich` (never committed to Git).
2. **AIOps Read-Only / PR-Only Rule:**
   - AI agents (`K8sGPT Operator` with `--anonymize` & read-only RBAC, `OmniRoute`, `n8n`, `Hermes`) must **never** patch live cluster resources directly.
   - All remediations flow through: `Prometheus/Alertmanager` or `K8sGPT` → authenticated `n8n` webhook → `OmniRoute` analysis → **GitHub PR** on `gitops/` → human merge → **Argo CD** sync.
3. **12 GB RAM Budget (Lean Monitoring):**
   - `kube-prometheus-stack` must stay within ~0.8–1.6 GB RAM: `retention: 7d` (max `14d`), `retentionSize: 8GB`, `scrapeInterval: 30s`, and disable unused K3s control-plane scrapers (`kubeControllerManager`, `kubeScheduler`, `kubeProxy`).
   - Set explicit CPU/memory `requests` and `limits` on every workload to prevent OOMKills on the single 12 GB node.
4. **Zero Secrets in Git:**
   - Never commit `.env` files, API keys, passwords, kubeconfigs, or real Vaultwarden exports.
   - Provide `Secret` templates with placeholder values only; rely on K3s `--secrets-encryption` at rest.

---

## 4. Host Split & Verification Commands
- **This Oracle orchestrator VM:** Has `bash`, `python3` (`PyYAML`), `gh`, and AI/ML API RichPlugin workers. Does **not** have `terraform`, `tofu`, `kubectl`, `helm`, `kustomize`, or `shellcheck` installed locally.
- **Always run before finishing changes (configured in `.agents/stack.json`):**
  - YAML validation (`python3` + `yaml.safe_load_all` over `gitops/**/*.yaml`)
  - Shell syntax check (`bash -n scripts/*.sh`)
  - Secret hygiene check (no committed `.env*` other than `.env.example`)
- **Run on target OVH `vps3` (or workstation with IaC/K8s CLIs):** `terraform validate`, `terraform plan`, `helm template`, `kubectl apply --dry-run=client`, and live `bootstrap.sh` / backup CronJob verification.
