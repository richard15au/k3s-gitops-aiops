---
date: 2026-12-23
type: changelog
branch: feat/platform-scaffold
tags:
  - k3s
  - gitops
  - terraform
  - aiops
---

# 2026-12-23 — OVH VPS3 K3s GitOps + AIOps Platform Scaffold

## Summary
Scaffolded the complete single-node OVHcloud `vps3` (6 vCores, 12 GB RAM, 100 GB disk) K3s GitOps + AIOps platform across `scripts/`, `infra/`, `gitops/`, and `docs/`.

## Changes
- **Host Bootstrap & Private Exposure (`scripts/`):**
  - Added idempotent `scripts/bootstrap.sh` for fresh Ubuntu 24.04 LTS minimal (UFW hardening with optional `--lock-ssh`, Tailscale, K3s with `--flannel-backend=none --disable-network-policy --secrets-encryption`, Helm, Cilium CNI, `cert-manager`, CloudNativePG, Argo CD, and per-stage verification).
  - Added `scripts/tailscale-serve.sh` mapping private NodePorts over host-level `tailscale serve` HTTPS (`vaultwarden:443`, `grafana:8443`, `argocd:8444`, `n8n:8445`, `homepage:8446`, `prometheus:8447`, `alertmanager:8448`).
- **Terraform IaC (`infra/`):**
  - Added pure Terraform configuration for Cloudflare DNS (public `portfolio` record only) and Cloudflare R2 backup bucket with retention lifecycle + S3-compatible R2 remote state backend snippet (`versions.tf`, `variables.tf`, `cloudflare-dns.tf`, `r2-backups.tf`, `terraform.tfvars.example`, `README.md`).
- **GitOps App-of-Apps & Workloads (`gitops/`):**
  - Added `gitops/bootstrap/root-app.yaml`, `cert-manager-issuer.yaml`, and 9 Argo CD `Application` manifests under `gitops/bootstrap/apps/`.
  - Added manifests/Helm values and placeholder `Secret` templates for `postgres`, `monitoring` (lean `kube-prometheus-stack`), `k8sgpt` (read-only + `--anonymize` → OmniRoute → n8n webhook), `portfolio` (only public Traefik Ingress + Let's Encrypt TLS), `vaultwarden` (`SIGNUPS_ALLOWED=false`), `homepage`, `n8n`, `omniroute`, and `hermes`.
- **Operations (`docs/`):**
  - Added `docs/ovh-reset-runbook.md` covering OVH `vps3` reinstall, bootstrap, secret migration from local `.env` backups, Vaultwarden CSV restore, and R2 backup CronJob verification.

## Verification
- `PyYAML` validation across all 38 YAML files in `gitops/`: **PASS**
- `bash -n scripts/*.sh`: **PASS**
- Secret hygiene & exposure policy audit (only `portfolio` Ingress, `SIGNUPS_ALLOWED=false`, no committed `.env`/tfvars): **PASS**
- Runtime checks (`terraform validate/plan`, `helm template`, live `bootstrap.sh`) pending execution on workstation / freshly reset OVH `vps3`.
