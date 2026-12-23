#!/usr/bin/env bash
# OVHcloud vps3 (6 vCores / 12 GB RAM / 100 GB disk) host bootstrap:
# fresh Ubuntu 24.04 LTS minimal -> single-node K3s GitOps host.
#
# Idempotent: every stage checks existing state before changing anything and
# prints PASS/FAIL verification lines. Safe to re-run stage by stage.
#
# Usage:
#   sudo ./scripts/bootstrap.sh              # keeps public SSH (22/tcp) open
#   sudo ./scripts/bootstrap.sh --lock-ssh   # closes public SSH once Tailscale is connected
#   sudo TAILSCALE_AUTHKEY=tskey-auth-xxxx ./scripts/bootstrap.sh   # unattended Tailscale join
#
# Public SSH is always (re)opened in stage 2 so a fresh host can never lock you
# out; `--lock-ssh` removes it again as the last step, after Tailscale is up.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

LOCK_SSH=false
FAILED=0

log() { printf '\n=== %s\n' "$*"; }

usage() {
  cat <<'USAGE'
Bootstrap a fresh Ubuntu 24.04 host into a single-node K3s GitOps host.

  --lock-ssh   Remove the public SSH rule (22/tcp) as the final step. Only use
               once `ssh <user>@<host>.ts.net` over Tailscale works.
  -h, --help   Show this help.

Environment:
  TAILSCALE_AUTHKEY  Optional Tailscale auth key for unattended `tailscale up`.
USAGE
}

verify_stage() {
  local stage="$1"
  shift
  local check
  for check in "$@"; do
    if eval "$check" >/dev/null 2>&1; then
      printf 'PASS  [stage %s] %s\n' "$stage" "$check"
    else
      printf 'FAIL  [stage %s] %s\n' "$stage" "$check"
      FAILED=$((FAILED + 1))
    fi
  done
}

wait_for() {
  local what="$1" timeout="$2"
  shift 2
  local deadline=$((SECONDS + timeout))
  until "$@" >/dev/null 2>&1; do
    if ((SECONDS >= deadline)); then
      printf 'TIMEOUT (%ss) waiting for %s\n' "$timeout" "$what" >&2
      return 1
    fi
    sleep 5
  done
  printf 'ready: %s\n' "$what"
}

stage_1_base_packages() {
  log 'Stage 1/10: system update and base packages'
  apt-get update -y
  apt-get upgrade -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold"
  apt-get install -y --no-install-recommends \
    curl gnupg ca-certificates ufw jq apt-transport-https

  verify_stage 1 \
    'command -v curl' \
    'command -v gpg' \
    'command -v jq' \
    'command -v ufw'
}

stage_2_firewall() {
  log 'Stage 2/10: UFW firewall hardening'
  ufw default deny incoming
  ufw default allow outgoing
  # Public: Traefik Ingress for the portfolio site only (HTTP redirect + HTTPS).
  ufw allow 80/tcp comment 'Traefik HTTP (public portfolio ingress)'
  ufw allow 443/tcp comment 'Traefik HTTPS (public portfolio ingress)'
  # Private: everything else rides the Tailscale interface (SSH, K3s API 6443,
  # NodePorts 30000-32767 fronted by `tailscale serve`).
  ufw allow in on tailscale0 comment 'Tailscale private network'
  # Kubernetes (K3s + Cilium) pod & service CIDRs must reach the local API
  # server (6443) and route pod-to-service / pod-to-internet traffic.
  ufw allow from 10.42.0.0/16 to any comment 'K3s pod CIDR'
  ufw allow from 10.43.0.0/16 to any comment 'K3s service CIDR'
  ufw route allow from 10.42.0.0/16 to any comment 'K3s pod forwarding'
  ufw route allow from 10.43.0.0/16 to any comment 'K3s service forwarding'
  # Kept open during bootstrap; `--lock-ssh` removes it at the end of the run.
  ufw allow 22/tcp comment 'Temporary public SSH - removed by --lock-ssh'
  ufw --force enable

  verify_stage 2 \
    'ufw status | grep -q "Status: active"' \
    'ufw status | grep -q "443/tcp"' \
    'ufw status | grep -q "tailscale0"'
}

stage_3_tailscale() {
  log 'Stage 3/10: Tailscale'
  if ! command -v tailscale >/dev/null 2>&1; then
    curl -fsSL https://tailscale.com/install.sh | sh
  fi
  if tailscale ip -4 >/dev/null 2>&1; then
    printf 'Tailscale is already connected.\n'
  elif [[ -n "${TAILSCALE_AUTHKEY:-}" ]]; then
    tailscale up --ssh --authkey "$TAILSCALE_AUTHKEY"
  else
    printf 'Tailscale needs a one-time login: open the URL printed below.\n'
    tailscale up --ssh
  fi
  tailscale status || true

  verify_stage 3 \
    'command -v tailscale' \
    'systemctl is-active tailscaled' \
    'tailscale ip -4'
}

stage_4_k3s() {
  log 'Stage 4/10: K3s server (built-in Traefik + kube-proxy kept, CNI delegated to Cilium)'
  if ! command -v k3s >/dev/null 2>&1; then
    curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC='server --flannel-backend=none --disable-network-policy --secrets-encryption --write-kubeconfig-mode=600' sh -
  fi

  # The node registers immediately but only becomes Ready once Cilium (stage 6) is up.
  wait_for 'k3s node registration' 300 bash -c 'kubectl get nodes -o name | grep -q node'

  verify_stage 4 \
    'systemctl is-active k3s' \
    'test -f /etc/rancher/k3s/k3s.yaml' \
    'kubectl get nodes -o name | grep -q node'
}

stage_5_helm() {
  log 'Stage 5/10: Helm v3'
  if ! command -v helm >/dev/null 2>&1; then
    curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
  fi
  helm version --short

  verify_stage 5 'helm version --short | grep -q "^v3"'
}

stage_6_cilium() {
  log 'Stage 6/10: Cilium CNI'
  helm repo add cilium https://helm.cilium.io/ --force-update
  helm repo update cilium
  helm upgrade --install cilium cilium/cilium \
    --namespace kube-system \
    --set kubeProxyReplacement=false \
    --set operator.replicas=1 \
    --set ipam.operator.clusterPoolIPv4PodCIDRList='{10.42.0.0/16}' \
    --set ipam.operator.clusterPoolIPv4MaskSize=24 \
    --set resources.requests.cpu=100m \
    --set resources.requests.memory=256Mi \
    --set resources.limits.memory=1Gi \
    --set operator.resources.requests.cpu=50m \
    --set operator.resources.requests.memory=128Mi \
    --set operator.resources.limits.memory=512Mi

  wait_for 'node Ready (CNI up)' 420 bash -c 'kubectl wait --for=condition=Ready nodes --all --timeout=30s'

  verify_stage 6 \
    'kubectl -n kube-system rollout status daemonset/cilium --timeout=120s' \
    'kubectl get nodes | grep -qw Ready'
}

stage_7_cert_manager() {
  log 'Stage 7/10: cert-manager'
  helm repo add jetstack https://charts.jetstack.io --force-update
  helm repo update jetstack
  helm upgrade --install cert-manager jetstack/cert-manager \
    --namespace cert-manager --create-namespace \
    --set crds.enabled=true \
    --set resources.requests.cpu=50m \
    --set resources.requests.memory=64Mi \
    --set resources.limits.memory=256Mi \
    --set webhook.resources.requests.cpu=20m \
    --set webhook.resources.requests.memory=32Mi \
    --set webhook.resources.limits.memory=128Mi \
    --set cainjector.resources.requests.cpu=20m \
    --set cainjector.resources.requests.memory=64Mi \
    --set cainjector.resources.limits.memory=256Mi

  wait_for 'cert-manager controller' 300 bash -c \
    'kubectl -n cert-manager rollout status deploy/cert-manager --timeout=30s'

  verify_stage 7 \
    'kubectl -n cert-manager rollout status deploy/cert-manager --timeout=60s' \
    'kubectl -n cert-manager rollout status deploy/cert-manager-webhook --timeout=60s' \
    'kubectl -n cert-manager rollout status deploy/cert-manager-cainjector --timeout=60s' \
    'kubectl get crd certificates.cert-manager.io'
}

stage_8_cloudnative_pg() {
  log 'Stage 8/10: CloudNativePG operator'
  helm repo add cnpg https://cloudnative-pg.github.io/charts --force-update
  helm repo update cnpg
  helm upgrade --install cnpg cnpg/cloudnative-pg \
    --namespace cnpg-system --create-namespace \
    --set resources.requests.cpu=50m \
    --set resources.requests.memory=128Mi \
    --set resources.limits.memory=512Mi

  wait_for 'CloudNativePG operator' 300 bash -c \
    'kubectl -n cnpg-system rollout status deploy/cnpg-cloudnative-pg --timeout=30s'

  verify_stage 8 \
    'kubectl -n cnpg-system rollout status deploy/cnpg-cloudnative-pg --timeout=60s' \
    'kubectl get crd clusters.postgresql.cnpg.io'
}

stage_9_argocd() {
  log 'Stage 9/10: Argo CD'
  helm repo add argo https://argoproj.github.io/argo-helm --force-update
  helm repo update argo
  # Dex, notifications and ApplicationSet controllers are unused here: disabled to
  # stay inside the 12 GB RAM budget. Local admin login only.
  helm upgrade --install argocd argo/argo-cd \
    --namespace argocd --create-namespace \
    --set dex.enabled=false \
    --set notifications.enabled=false \
    --set applicationSet.enabled=false \
    --set server.service.type=NodePort \
    --set server.service.nodePortHttp=30444 \
    --set server.service.nodePortHttps=30449 \
    --set 'configs.params.server\.insecure=true' \
    --set controller.resources.requests.cpu=100m \
    --set controller.resources.requests.memory=256Mi \
    --set controller.resources.limits.memory=768Mi \
    --set server.resources.requests.cpu=50m \
    --set server.resources.requests.memory=128Mi \
    --set server.resources.limits.memory=512Mi \
    --set repoServer.resources.requests.cpu=50m \
    --set repoServer.resources.requests.memory=128Mi \
    --set repoServer.resources.limits.memory=512Mi \
    --set redis.resources.requests.cpu=25m \
    --set redis.resources.requests.memory=64Mi \
    --set redis.resources.limits.memory=128Mi

  wait_for 'argocd-server' 420 bash -c \
    'kubectl -n argocd rollout status deploy/argocd-server --timeout=30s'

  verify_stage 9 \
    'kubectl -n argocd rollout status deploy/argocd-server --timeout=60s' \
    'kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=60s' \
    'kubectl -n argocd get svc argocd-server | grep -q 30444'
}

lock_public_ssh() {
  log 'Locking down public SSH (22/tcp)'
  if ! tailscale ip -4 >/dev/null 2>&1; then
    printf 'Refusing to close public SSH: Tailscale is not connected.\n' >&2
    printf 'Run `sudo tailscale up --ssh`, confirm `ssh %s@<host>.ts.net` works, then re-run --lock-ssh.\n' "${SUDO_USER:-${USER:-root}}" >&2
    exit 1
  fi
  if ufw status | grep -q '22/tcp'; then
    ufw delete allow 22/tcp \
      || printf 'Remove the 22/tcp rule manually: `ufw status numbered`, then `ufw delete <num>`.\n' >&2
  fi
  printf 'Public SSH removed. Keep this session open until Tailscale SSH is confirmed.\n'

  verify_stage 10 \
    '! ufw status | grep -q "22/tcp"' \
    'ufw status | grep -q "tailscale0"'
}

stage_10_next_steps() {
  log 'Stage 10/10: verification summary and next steps'
  if ((FAILED > 0)); then
    printf 'Verification: %s check(s) FAILED - fix them before continuing.\n' "$FAILED"
  else
    printf 'Verification: every stage check PASSED.\n'
  fi

  cat <<'NEXT'

Next steps
  1. Public DNS + Cloudflare R2 backup bucket (from your workstation):
       cd infra && terraform init && terraform plan && terraform apply
  2. Apply the Argo CD App-of-Apps root manifest:
       kubectl apply -f gitops/bootstrap/root-app.yaml
  3. Argo CD admin password:
       kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
  4. Expose the private services over Tailscale HTTPS:
       sudo ./scripts/tailscale-serve.sh

  Kubeconfig for a non-root user:
       sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config
       sudo chown "$USER" ~/.kube/config
NEXT

  if ((FAILED > 0)); then
    exit 1
  fi
}

main() {
  local arg
  while (($# > 0)); do
    arg="$1"
    case "$arg" in
      --lock-ssh) LOCK_SSH=true ;;
      -h|--help) usage; exit 0 ;;
      *) printf 'Unknown argument: %s\n\n' "$arg" >&2; usage >&2; exit 2 ;;
    esac
    shift
  done

  if [[ $EUID -ne 0 ]]; then
    printf 'Run this script as root: sudo %s\n' "$0" >&2
    exit 1
  fi

  stage_1_base_packages
  stage_2_firewall
  stage_3_tailscale
  stage_4_k3s
  stage_5_helm
  stage_6_cilium
  stage_7_cert_manager
  stage_8_cloudnative_pg
  stage_9_argocd
  if [[ "$LOCK_SSH" == true ]]; then
    lock_public_ssh
  fi
  stage_10_next_steps
}

main "$@"
