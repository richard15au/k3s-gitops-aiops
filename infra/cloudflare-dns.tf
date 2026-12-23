# Public DNS.
#
# ONLY the portfolio site gets a public DNS record: it is served by the K3s
# Traefik Ingress with cert-manager TLS and is completely public/read-only.
#
# Every other service (argocd, vaultwarden, homepage, n8n, omniroute, hermes,
# grafana, prometheus, alertmanager) is private: reachable exclusively over the
# Tailscale tailnet (`100.x.y.z` / `*.ts.net` via `tailscale serve`). Do NOT add
# public DNS records, Ingresses or NodePorts for them.

resource "cloudflare_record" "portfolio" {
  zone_id = var.cloudflare_zone_id
  name    = var.portfolio_domain
  type    = "A"
  content = var.vps_ipv4
  proxied = true
  ttl     = 1 # 1 = automatic; Cloudflare requires this for proxied records.
  comment = "Public portfolio site only (Traefik Ingress + cert-manager TLS)"
}
