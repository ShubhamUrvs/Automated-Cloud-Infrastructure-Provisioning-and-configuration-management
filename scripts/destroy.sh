#!/usr/bin/env bash
# ==============================================================================
# Safe Infrastructure Cleanup Script (Linux / WSL)
# ==============================================================================
# Displays the Terraform destruction plan and requires explicit confirmation
# before deleting any Azure resources.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
TF_DIR="${REPO_ROOT}/terraform"

if ! az account show >/dev/null 2>&1; then
  echo "ERROR: Not logged in to Azure CLI. Run 'az login' first." >&2
  exit 1
fi

SUB_ID="$(az account show --query id -o tsv)"
export ARM_SUBSCRIPTION_ID="${ARM_SUBSCRIPTION_ID:-$SUB_ID}"

cd "${TF_DIR}"

echo "=== Generating Terraform destroy plan ==="
terraform plan -destroy -input=false

echo ""
echo "========================================================================"
echo "WARNING: The resources listed above will be PERMANENTLY DELETED."
echo "========================================================================"
read -r -p "Type 'DESTROY' in all caps to confirm deletion (anything else aborts): " CONFIRM
if [[ "${CONFIRM}" != "DESTROY" ]]; then
  echo "Destroy aborted by user. Azure resources were NOT deleted."
  exit 0
fi

terraform destroy -auto-approve=false
echo "Azure resources destroyed."
