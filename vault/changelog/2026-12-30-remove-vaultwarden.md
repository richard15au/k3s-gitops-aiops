---
date: 2026-12-30
type: changelog
branch: chore/remove-vaultwarden
tags:
  - gitops
  - vaultwarden
  - richvault
---

# 2026-12-30 — Remove Vaultwarden (Replaced by Local-First RichVault)

## Summary
Removed Vaultwarden from the K3s GitOps stack since password management and local `.env` secrets are now handled by **RichVault** on Windows.

## Changes
- Removed `gitops/apps/vaultwarden/` and `gitops/bootstrap/apps/vaultwarden.yaml` (Argo CD `prune: true` removes the workload, Service, Ingress, and `ts-vaultwarden` proxy pod).
- Removed the Vaultwarden tile from `gitops/apps/homepage/configmap.yaml` and port `443` mapping from `scripts/tailscale-serve.sh`.
- Updated `AGENTS.md` to reflect RichVault + Tailscale Operator architecture.

## Verification
- `PyYAML` validation, `bash -n scripts/*.sh`, and secret hygiene check: **PASS**
