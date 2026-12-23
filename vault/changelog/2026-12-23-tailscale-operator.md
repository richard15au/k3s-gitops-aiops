---
date: 2026-12-23
type: changelog
branch: feat/tailscale-operator
tags:
  - tailscale
  - gitops
  - ingress
---

# 2026-12-23 — Tailscale Kubernetes Operator & Port-Free Private URLs

## Summary
Added the **Tailscale Kubernetes Operator** (`tailscale` namespace) and tailnet-only `Ingress` manifests (`ingressClassName: tailscale`, funnel disabled) so every private app has a clean, port-free HTTPS address (`https://<app>.tailcc682c.ts.net`).

## Changes
- Added Argo CD multi-source `Application` `gitops/bootstrap/apps/tailscale-operator.yaml` + lean `values.yaml` (using pre-created `operator-oauth` Secret in `tailscale` namespace, `operatorConfig.defaultTags: tag:k8s-operator`, `proxyConfig.defaultTags: tag:k8s`) and placeholder `secret-template.yaml`.
- Added private `ingressClassName: tailscale` Ingresses for `vaultwarden`, `argocd`, `homepage`, `n8n`, `grafana`, `prometheus`, and `alertmanager`.
- Updated `vaultwarden` `DOMAIN` (`https://vaultwarden.tailcc682c.ts.net`) and `homepage` links to the clean port-free URLs.
- Kept `portfolio` as the **only** public Traefik `Ingress`.

## Verification
- `PyYAML` validation across all 46 YAML files: **PASS**
- Ingress policy audit (only `portfolio` on `traefik`; all private Ingresses on `tailscale` with `funnel` disabled): **PASS**
- Secret hygiene check: **PASS**
