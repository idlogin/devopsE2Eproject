#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
# teardown.sh
# Tears down all AWS resources to stop incurring charges.
# ──────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
TERRAFORM_DIR="$PROJECT_ROOT/terraform"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log()   { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $*"; }
err()   { echo -e "${RED}[ERROR]${NC} $*" >&2; }

main() {
  echo ""
  log "═══ DevOps E2E — Teardown ═══"
  echo ""

  read -rp "This will DESTROY all AWS resources. Continue? (yes/no): " confirm
  if [[ "$confirm" != "yes" ]]; then
    log "Aborted."
    exit 0
  fi

  # ── Remove ArgoCD application (prevents orphaned K8s resources) ────
  log "Removing ArgoCD application..."
  kubectl delete -f "$PROJECT_ROOT/argocd/application.yaml" --ignore-not-found || true
  kubectl delete -f "$PROJECT_ROOT/argocd/project.yaml" --ignore-not-found || true

  # ── Remove ArgoCD & Argo Rollouts ──────────────────────────────────
  log "Removing ArgoCD..."
  kubectl delete -n argocd \
    -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml \
    --ignore-not-found || true

  log "Removing Argo Rollouts..."
  kubectl delete -n argo-rollouts \
    -f https://github.com/argoproj/argo-rollouts/releases/latest/download/install.yaml \
    --ignore-not-found || true

  # ── Remove application namespace ───────────────────────────────────
  log "Removing application namespace..."
  kubectl delete namespace devops-e2e --ignore-not-found || true
  kubectl delete namespace argo-rollouts --ignore-not-found || true
  kubectl delete namespace argocd --ignore-not-found || true

  # ── Terraform destroy ──────────────────────────────────────────────
  log "Destroying AWS infrastructure with Terraform..."
  cd "$TERRAFORM_DIR"
  terraform destroy -auto-approve

  echo ""
  log "═══ Teardown complete. All resources destroyed. ═══"
  echo ""
}

main "$@"
