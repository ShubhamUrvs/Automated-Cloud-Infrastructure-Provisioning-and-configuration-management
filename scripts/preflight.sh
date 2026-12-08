#!/usr/bin/env bash
# ==============================================================================
# Preflight Check Script (Linux / WSL)
# ==============================================================================
# Verifies required CLI tools, Azure authentication, active subscription,
# terraform.tfvars presence, and Terraform formatting/validation.
# Does NOT create or modify any Azure resources.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
TF_DIR="${REPO_ROOT}/terraform"
ANSIBLE_DIR="${REPO_ROOT}/ansible"

echo "=== [1/6] Checking required CLI tools ==="
MISSING_TOOLS=0
for tool in az terraform ansible ansible-playbook ansible-galaxy ssh; do
  if command -v "${tool}" >/dev/null 2>&1; then
    echo "  [OK] ${tool}: $(command -v "${tool}")"
  else
    echo "  [MISSING] ${tool} was not found in PATH"
    MISSING_TOOLS=1
  fi
done

if [[ "${MISSING_TOOLS}" -ne 0 ]]; then
  echo "ERROR: Install the missing tools above before continuing." >&2
  exit 1
fi

echo ""
echo "=== [2/6] Checking tool versions ==="
az version --output table 2>/dev/null || az --version | head -n 5
terraform version | head -n 2
ansible-playbook --version | head -n 2
ssh -V 2>&1 || true

echo ""
echo "=== [3/6] Checking Azure CLI login session ==="
if ! az account show >/dev/null 2>&1; then
  echo "ERROR: Not logged in to Azure CLI. Run 'az login' first." >&2
  exit 1
fi

SUB_NAME="$(az account show --query name -o tsv)"
SUB_ID="$(az account show --query id -o tsv)"
export ARM_SUBSCRIPTION_ID="${ARM_SUBSCRIPTION_ID:-$SUB_ID}"
echo "  Active Subscription : ${SUB_NAME} (${SUB_ID})"

echo ""
echo "=== [4/6] Checking terraform.tfvars configuration ==="
if [[ ! -f "${TF_DIR}/terraform.tfvars" ]]; then
  echo "ERROR: ${TF_DIR}/terraform.tfvars not found." >&2
  echo "Copy terraform/terraform.tfvars.example to terraform/terraform.tfvars and fill in:" >&2
  echo "  - location (Azure region)" >&2
  echo "  - admin_username" >&2
  echo "  - ssh_public_key_path & ssh_private_key_path" >&2
  echo "  - admin_source_cidr (your public IP/32)" >&2
  exit 1
fi

TF_REGION="$(grep -E '^[[:space:]]*location[[:space:]]*=' "${TF_DIR}/terraform.tfvars" | head -n1 | sed -E 's/.*=[[:space:]]*"([^"]+)".*/\1/' || true)"
echo "  Configured Region   : ${TF_REGION:-default from variables.tf}"

echo ""
echo "=== [5/6] Checking Ansible Galaxy collections ==="
if ! ansible-galaxy collection list community.general >/dev/null 2>&1; then
  echo "  [INFO] Installing community.general collection from ansible/requirements.yml..."
  ansible-galaxy collection install -r "${ANSIBLE_DIR}/requirements.yml"
else
  echo "  [OK] community.general collection is installed."
fi

echo ""
echo "=== [6/6] Running Terraform format check, init, and validate ==="
cd "${TF_DIR}"
terraform fmt -check -diff
terraform init -input=false
terraform validate

echo ""
echo "Preflight checks PASSED. No Azure resources have been created."
