#!/usr/bin/env bash
# Expose the private K3s NodePorts over host-level Tailscale HTTPS, which serves
# valid `*.ts.net` certificates (required by Bitwarden/Vaultwarden clients).
# Nothing here is reachable from the public internet: `tailscale serve` only
# answers on the tailnet.
#
# Idempotent: `tailscale serve --bg` replaces any existing mapping for the port.
#
# Usage: sudo ./scripts/tailscale-serve.sh
set -euo pipefail

if ! command -v tailscale >/dev/null 2>&1; then
  printf 'tailscale is not installed; run scripts/bootstrap.sh first.\n' >&2
  exit 1
fi

if ! tailscale ip -4 >/dev/null 2>&1; then
  printf 'tailscale is not connected; run: sudo tailscale up --ssh\n' >&2
  exit 1
fi

serve() {
  local name="$1" https_port="$2" node_port="$3"
  printf '%-12s https://<host>.ts.net:%s -> http://127.0.0.1:%s\n' "$name" "$https_port" "$node_port"
  tailscale serve --bg --https="$https_port" "http://127.0.0.1:$node_port"
}

# Vaultwarden owns the default HTTPS port so Bitwarden mobile/web clients work
# without a custom port.
serve vaultwarden 443 30443
serve grafana 8443 30300
serve argocd 8444 30444
serve n8n 8445 30678
serve homepage 8446 30301
serve prometheus 8447 30900
serve alertmanager 8448 30903

printf '\n'
tailscale serve status
