#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
# prerequisites.sh — Bootstrap remote Terraform state infrastructure
# Run once per subscription before the first terraform init
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# ── Configuration (override via env vars or edit below) ──
SUBSCRIPTION_ID="${SUBSCRIPTION_ID:-}"
LOCATION="${LOCATION:-canadacentral}"
TFSTATE_RG="${TFSTATE_RG:-rg-tfstate-saas}"
TFSTATE_SA="${TFSTATE_SA:-}"  # Must be globally unique — set before running
TFSTATE_CONTAINER="${TFSTATE_CONTAINER:-tfstate}"

# ── Validation ────────────────────────────────────────────────────────────────
echo "=== Validating prerequisites ==="

# Check Azure CLI
if ! command -v az &>/dev/null; then
  echo "❌ Azure CLI not found. Install: https://docs.microsoft.com/en-us/cli/azure/install-azure-cli"
  exit 1
fi
echo "✅ Azure CLI found: $(az --version | head -1)"

# Check Terraform
if ! command -v terraform &>/dev/null; then
  echo "❌ Terraform not found. Install: https://developer.hashicorp.com/terraform/downloads"
  exit 1
fi
TF_VERSION=$(terraform version -json | jq -r '.terraform_version')
echo "✅ Terraform found: v${TF_VERSION}"

# Check jq
if ! command -v jq &>/dev/null; then
  echo "❌ jq not found. Install: apt-get install jq / brew install jq"
  exit 1
fi

# Validate required env vars
if [[ -z "$TFSTATE_SA" ]]; then
  echo "❌ TFSTATE_SA (storage account name) must be set. Storage account names must be globally unique."
  echo "   Example: export TFSTATE_SA=stterraformsaasXXXX"
  exit 1
fi

# ── Azure Login Check ─────────────────────────────────────────────────────────
echo ""
echo "=== Checking Azure authentication ==="
SIGNED_IN_USER=$(az account show --query user.name -o tsv 2>/dev/null || echo "NOT_LOGGED_IN")
if [[ "$SIGNED_IN_USER" == "NOT_LOGGED_IN" ]]; then
  echo "⚠️  Not logged in. Running az login..."
  az login
fi
echo "✅ Logged in as: $(az account show --query user.name -o tsv)"

# Set subscription if provided
if [[ -n "$SUBSCRIPTION_ID" ]]; then
  az account set --subscription "$SUBSCRIPTION_ID"
fi
echo "✅ Active subscription: $(az account show --query name -o tsv)"

# ── Create Terraform State Infrastructure ────────────────────────────────────
echo ""
echo "=== Creating Terraform remote state infrastructure ==="

# Resource group
echo "Creating resource group: $TFSTATE_RG"
az group create \
  --name "$TFSTATE_RG" \
  --location "$LOCATION" \
  --output none
echo "✅ Resource group created: $TFSTATE_RG"

# Storage account
echo "Creating storage account: $TFSTATE_SA"
az storage account create \
  --name "$TFSTATE_SA" \
  --resource-group "$TFSTATE_RG" \
  --location "$LOCATION" \
  --sku Standard_LRS \
  --kind StorageV2 \
  --allow-blob-public-access false \
  --min-tls-version TLS1_2 \
  --output none
echo "✅ Storage account created: $TFSTATE_SA"

# Enable versioning + soft delete on the storage account
az storage account blob-service-properties update \
  --account-name "$TFSTATE_SA" \
  --resource-group "$TFSTATE_RG" \
  --enable-versioning true \
  --enable-delete-retention true \
  --delete-retention-days 30 \
  --output none
echo "✅ Blob versioning + soft delete enabled"

# Blob container
echo "Creating blob container: $TFSTATE_CONTAINER"
az storage container create \
  --name "$TFSTATE_CONTAINER" \
  --account-name "$TFSTATE_SA" \
  --auth-mode login \
  --output none
echo "✅ Blob container created: $TFSTATE_CONTAINER"

# ── Output Summary ────────────────────────────────────────────────────────────
echo ""
echo "═══════════════════════════════════════════════════"
echo "✅ Terraform state infrastructure ready"
echo ""
echo "Use these values in your terraform init commands:"
echo ""
echo "  -backend-config=\"resource_group_name=$TFSTATE_RG\""
echo "  -backend-config=\"storage_account_name=$TFSTATE_SA\""
echo "  -backend-config=\"container_name=$TFSTATE_CONTAINER\""
echo "  -backend-config=\"key=dev.terraform.tfstate\"  # change per environment"
echo "═══════════════════════════════════════════════════"
