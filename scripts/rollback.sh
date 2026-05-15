#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
# rollback.sh
# Manually triggers a rollback via Argo Rollouts.
# Usage: ./scripts/rollback.sh
# ──────────────────────────────────────────────────────────────────────
set -euo pipefail

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

ROLLOUT_NAME="devops-e2e-app"
NAMESPACE="devops-e2e"

log() { echo -e "${GREEN}[INFO]${NC}  $*"; }
err() { echo -e "${RED}[ERROR]${NC} $*" >&2; }

# Check if kubectl plugin is available
if kubectl argo rollouts version &>/dev/null; then
  ROLLOUTS_CMD="kubectl argo rollouts"
else
  warn "kubectl argo rollouts plugin not found. Using kubectl directly."
  ROLLOUTS_CMD=""
fi

main() {
  echo ""
  log "═══ Rollback: $ROLLOUT_NAME ═══"
  echo ""

  # Show current status
  log "Current rollout status:"
  if [[ -n "$ROLLOUTS_CMD" ]]; then
    $ROLLOUTS_CMD status "$ROLLOUT_NAME" -n "$NAMESPACE" || true
  else
    kubectl get rollout "$ROLLOUT_NAME" -n "$NAMESPACE" -o wide || true
  fi

  echo ""
  read -rp "Proceed with rollback to previous version? (yes/no): " confirm
  if [[ "$confirm" != "yes" ]]; then
    log "Aborted."
    exit 0
  fi

  # Execute rollback
  if [[ -n "$ROLLOUTS_CMD" ]]; then
    log "Aborting current rollout..."
    $ROLLOUTS_CMD abort "$ROLLOUT_NAME" -n "$NAMESPACE" || true

    log "Rolling back to previous revision..."
    $ROLLOUTS_CMD undo "$ROLLOUT_NAME" -n "$NAMESPACE"

    log "Waiting for rollback to complete..."
    $ROLLOUTS_CMD status "$ROLLOUT_NAME" -n "$NAMESPACE" --timeout=120s
  else
    log "Patching rollout to previous revision..."
    kubectl patch rollout "$ROLLOUT_NAME" -n "$NAMESPACE" \
      --type merge -p '{"spec":{"restartAt":"'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'"}}'
  fi

  echo ""
  log "═══ Rollback complete ═══"
}

main "$@"
