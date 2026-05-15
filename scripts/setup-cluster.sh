#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
# setup-cluster.sh
# Provisions infrastructure and installs ArgoCD + Argo Rollouts on EKS.
# Run this ONCE after cloning the repo.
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

# ── Pre-flight checks ────────────────────────────────────────────────
check_prerequisites() {
  local missing=0
  for cmd in aws terraform kubectl helm; do
    if ! command -v "$cmd" &>/dev/null; then
      err "Required tool not found: $cmd"
      missing=1
    fi
  done
  if [[ $missing -eq 1 ]]; then
    err "Install missing tools and re-run."
    exit 1
  fi

  if ! aws sts get-caller-identity &>/dev/null; then
    err "AWS credentials not configured. Run 'aws configure' first."
    exit 1
  fi
  log "All prerequisites satisfied."
}

# ── 1. Terraform — VPC + EKS + ECR ───────────────────────────────────
provision_infrastructure() {
  log "Provisioning AWS infrastructure with Terraform..."
  cd "$TERRAFORM_DIR"

  terraform init -upgrade
  terraform plan -out=tfplan
  terraform apply tfplan
  rm -f tfplan

  log "Infrastructure provisioned successfully."
}

# ── 2. Configure kubectl ─────────────────────────────────────────────
configure_kubectl() {
  local cluster_name region
  cd "$TERRAFORM_DIR"
  cluster_name=$(terraform output -raw cluster_name)
  region=$(terraform output -raw aws_region)

  log "Updating kubeconfig for cluster: $cluster_name"
  aws eks update-kubeconfig \
    --name "$cluster_name" \
    --region "$region" \
    --alias "$cluster_name"

  kubectl cluster-info
  log "kubectl configured."
}

# ── 3. Install Argo Rollouts ─────────────────────────────────────────
install_argo_rollouts() {
  log "Installing Argo Rollouts..."

  kubectl create namespace argo-rollouts --dry-run=client -o yaml | kubectl apply -f -
  kubectl apply -n argo-rollouts \
    -f https://github.com/argoproj/argo-rollouts/releases/latest/download/install.yaml

  log "Waiting for Argo Rollouts controller to be ready..."
  kubectl -n argo-rollouts rollout status deployment/argo-rollouts \
    --timeout=120s || {
      warn "Argo Rollouts controller not ready within 120s — check manually."
    }

  log "Argo Rollouts installed."
}

# ── 4. Install ArgoCD ────────────────────────────────────────────────
install_argocd() {
  log "Installing ArgoCD..."

  kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
  kubectl apply -n argocd \
    -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

  log "Waiting for ArgoCD server to be ready..."
  kubectl -n argocd rollout status deployment/argocd-server \
    --timeout=180s || {
      warn "ArgoCD server not ready within 180s — check manually."
    }

  # Retrieve initial admin password
  local argocd_pw
  argocd_pw=$(kubectl -n argocd get secret argocd-initial-admin-secret \
    -o jsonpath="{.data.password}" | base64 -d)

  echo ""
  log "══════════════════════════════════════════════════════════"
  log "ArgoCD installed successfully."
  log "  Username : admin"
  log "  Password : $argocd_pw"
  log ""
  log "  Access UI via port-forward:"
  log "    kubectl port-forward svc/argocd-server -n argocd 8080:443"
  log "    Then open: https://localhost:8080"
  log "══════════════════════════════════════════════════════════"
}

# ── 5. Apply ArgoCD Project & Application ─────────────────────────────
apply_argocd_manifests() {
  log "Applying ArgoCD project and application manifests..."
  kubectl apply -f "$PROJECT_ROOT/argocd/project.yaml"
  kubectl apply -f "$PROJECT_ROOT/argocd/application.yaml"
  log "ArgoCD application registered. It will sync once the image is pushed."
}

# ── Main ──────────────────────────────────────────────────────────────
main() {
  echo ""
  log "═══ DevOps E2E — Cluster Setup ═══"
  echo ""

  check_prerequisites
  provision_infrastructure
  configure_kubectl
  install_argo_rollouts
  install_argocd
  apply_argocd_manifests

  echo ""
  log "═══ Setup complete! ═══"
  log "Next steps:"
  log "  1. Push this repo to GitHub."
  log "  2. Add the following GitHub Actions secrets:"
  log "       AWS_ACCOUNT_ID, AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY"
  log "  3. Push a commit to trigger the CI/CD pipeline."
  echo ""
}

main "$@"
