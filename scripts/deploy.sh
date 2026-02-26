#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# deploy.sh — Full environment deployment: Terraform + App Service push
# Usage: ./scripts/deploy.sh <environment>
# Example: ./scripts/deploy.sh dev
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# ── Args ──────────────────────────────────────────────────────────────────────
ENVIRONMENT="${1:-}"
if [[ -z "$ENVIRONMENT" ]]; then
  echo "Usage: $0 <environment>"
  echo "  environment: dev | qa | uat | demo | prod"
  exit 1
fi

VALID_ENVS=("dev" "qa" "uat" "demo" "prod")
if [[ ! " ${VALID_ENVS[*]} " =~ " ${ENVIRONMENT} " ]]; then
  echo "❌ Invalid environment: $ENVIRONMENT"
  echo "   Valid values: ${VALID_ENVS[*]}"
  exit 1
fi

# ── Configuration ─────────────────────────────────────────────────────────────
LOCATION="${LOCATION:-canadacentral}"
RESOURCE_PREFIX="${RESOURCE_PREFIX:-saas}"
TFSTATE_SA="${TFSTATE_SA:?TFSTATE_SA env var required}"
TFSTATE_RG="${TFSTATE_RG:?TFSTATE_RG env var required}"
ALERT_EMAIL="${ALERT_EMAIL:?ALERT_EMAIL env var required}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TF_DIR="$REPO_ROOT/terraform"

echo "╔══════════════════════════════════════════════════════════╗"
echo "║  Azure Enterprise SaaS Platform — Deployment Script     ║"
echo "║  Environment: ${ENVIRONMENT^^}"
echo "╚══════════════════════════════════════════════════════════╝"
echo ""

# ── Production guard ──────────────────────────────────────────────────────────
if [[ "$ENVIRONMENT" == "prod" ]]; then
  echo "⚠️  WARNING: You are deploying to PRODUCTION"
  echo ""
  read -rp "Type 'production' to confirm: " CONFIRM
  if [[ "$CONFIRM" != "production" ]]; then
    echo "Deployment cancelled."
    exit 0
  fi
fi

# ── STEP 1: Validate prerequisites ───────────────────────────────────────────
echo ""
echo "=== STEP 1/5: Validating prerequisites ==="
for CMD in az terraform jq; do
  if ! command -v "$CMD" &>/dev/null; then
    echo "❌ Required tool not found: $CMD"
    exit 1
  fi
done
echo "✅ All prerequisites present"

# ── STEP 2: Terraform Init ────────────────────────────────────────────────────
echo ""
echo "=== STEP 2/5: Terraform Init ==="
cd "$TF_DIR"
terraform init \
  -backend-config="resource_group_name=$TFSTATE_RG" \
  -backend-config="storage_account_name=$TFSTATE_SA" \
  -backend-config="container_name=tfstate" \
  -backend-config="key=${ENVIRONMENT}.terraform.tfstate" \
  -reconfigure \
  -upgrade
echo "✅ Terraform initialized"

# ── STEP 3: Terraform Plan ────────────────────────────────────────────────────
echo ""
echo "=== STEP 3/5: Terraform Plan ==="
terraform plan \
  -var="environment=$ENVIRONMENT" \
  -var="location=$LOCATION" \
  -var="resource_prefix=$RESOURCE_PREFIX" \
  -var="alert_email=$ALERT_EMAIL" \
  -out="tfplan-${ENVIRONMENT}"

echo ""
read -rp "Review the plan above. Apply changes? (yes/no): " APPLY_CONFIRM
if [[ "$APPLY_CONFIRM" != "yes" ]]; then
  echo "Deployment cancelled after plan review."
  exit 0
fi

# ── STEP 4: Terraform Apply ───────────────────────────────────────────────────
echo ""
echo "=== STEP 4/5: Terraform Apply ==="
terraform apply "tfplan-${ENVIRONMENT}"
echo "✅ Infrastructure provisioned for $ENVIRONMENT"

# ── STEP 5: Show Outputs ──────────────────────────────────────────────────────
echo ""
echo "=== STEP 5/5: Deployment Summary ==="
echo ""
terraform output

echo ""
echo "╔══════════════════════════════════════════════════════════╗"
echo "║  ✅ Deployment complete: ${ENVIRONMENT^^}"
echo "║  Use Azure DevOps pipelines for application code deploy. ║"
echo "╚══════════════════════════════════════════════════════════╝"
