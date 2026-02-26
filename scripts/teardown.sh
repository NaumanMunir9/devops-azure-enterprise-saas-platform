#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# teardown.sh — Destroy all resources for a given environment
# Usage: ./scripts/teardown.sh <environment>
# NEVER destroys production without multiple explicit confirmations
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

ENVIRONMENT="${1:-}"
if [[ -z "$ENVIRONMENT" ]]; then
  echo "Usage: $0 <environment>"
  echo "  environment: dev | qa | uat | demo"
  echo ""
  echo "  ⛔ Production teardown is disabled in this script."
  echo "     Open an incident ticket and involve the engineering lead."
  exit 1
fi

# ── Block production teardown ─────────────────────────────────────────────────
if [[ "$ENVIRONMENT" == "prod" ]]; then
  echo "⛔ PRODUCTION TEARDOWN IS BLOCKED"
  echo ""
  echo "This script does not support destroying production infrastructure."
  echo "If you need to decommission production:"
  echo "  1. Open a P0 change request ticket"
  echo "  2. Get sign-off from Engineering Lead + CTO"
  echo "  3. Run terraform destroy manually with explicit -target flags"
  echo "  4. Document all steps in the incident log"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="$(cd "$SCRIPT_DIR/../terraform" && pwd)"
TFSTATE_SA="${TFSTATE_SA:?TFSTATE_SA env var required}"
TFSTATE_RG="${TFSTATE_RG:?TFSTATE_RG env var required}"

echo "╔══════════════════════════════════════════════════════════╗"
echo "║  Azure Enterprise SaaS Platform — TEARDOWN              ║"
echo "║  Environment: ${ENVIRONMENT^^}"
echo "╚══════════════════════════════════════════════════════════╝"
echo ""
echo "⚠️  This will DESTROY all infrastructure for: $ENVIRONMENT"
echo ""

# ── Multiple confirmation prompts ─────────────────────────────────────────────
echo "This action is irreversible for all resources not protected by soft-delete."
read -rp "Type the environment name to confirm ('$ENVIRONMENT'): " CONFIRM1
if [[ "$CONFIRM1" != "$ENVIRONMENT" ]]; then
  echo "Teardown cancelled."
  exit 0
fi

read -rp "Are you absolutely sure? Type 'destroy' to proceed: " CONFIRM2
if [[ "$CONFIRM2" != "destroy" ]]; then
  echo "Teardown cancelled."
  exit 0
fi

echo ""
echo "=== Initializing Terraform for $ENVIRONMENT ==="
cd "$TF_DIR"
terraform init \
  -backend-config="resource_group_name=$TFSTATE_RG" \
  -backend-config="storage_account_name=$TFSTATE_SA" \
  -backend-config="container_name=tfstate" \
  -backend-config="key=${ENVIRONMENT}.terraform.tfstate" \
  -reconfigure

echo ""
echo "=== Running terraform destroy plan ==="
terraform plan \
  -destroy \
  -var="environment=$ENVIRONMENT" \
  -var="location=${LOCATION:-canadacentral}" \
  -var="alert_email=${ALERT_EMAIL:-placeholder@example.com}" \
  -out="tfplan-destroy-${ENVIRONMENT}"

echo ""
read -rp "Final confirmation — apply destroy? (yes/no): " FINAL_CONFIRM
if [[ "$FINAL_CONFIRM" != "yes" ]]; then
  echo "Teardown cancelled."
  exit 0
fi

echo ""
echo "=== Destroying infrastructure for $ENVIRONMENT ==="
terraform apply "tfplan-destroy-${ENVIRONMENT}"

echo ""
echo "╔══════════════════════════════════════════════════════════╗"
echo "║  ✅ Teardown complete: ${ENVIRONMENT^^}"
echo "╚══════════════════════════════════════════════════════════╝"
