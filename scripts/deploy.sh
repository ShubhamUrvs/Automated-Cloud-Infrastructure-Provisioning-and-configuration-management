#!/usr/bin/env bash
# ==============================================================================
# End-to-End Orchestration Script (Linux / WSL)
# ==============================================================================
# Runs preflight checks, builds a Terraform plan, pauses for explicit human
# approval before creating billable Azure resources, waits for SSH readiness,
# verifies the generated Ansible inventory, runs Ansible playbooks, and validates
# Nagios monitoring.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
TF_DIR="${REPO_ROOT}/terraform"
ANSIBLE_DIR="${REPO_ROOT}/ansible"
INVENTORY_FILE="${ANSIBLE_DIR}/inventory/hosts.ini"
PLAN_FILE="${TF_DIR}/tfplan"

cleanup_plan() {
  rm -f "${PLAN_FILE}"
}
trap cleanup_plan EXIT

# Steps 1-6: Preflight (tools, az login, subscription/region, fmt, init, validate)
"${SCRIPT_DIR}/preflight.sh"

SUB_ID="$(az account show --query id -o tsv)"
export ARM_SUBSCRIPTION_ID="${ARM_SUBSCRIPTION_ID:-$SUB_ID}"

echo ""
echo "=== [7/15] Generating Terraform execution plan ==="
cd "${TF_DIR}"
terraform plan -input=false -out="${PLAN_FILE}"

echo ""
echo "========================================================================"
echo "COST & RESOURCE WARNING:"
echo "Applying this plan will create billable Azure resources (2 Linux VMs,"
echo "2 Public IPs, Virtual Network, Subnet, NICs, and NSGs) in your account."
echo "========================================================================"
read -r -p "Review the plan above. Type 'yes' to run terraform apply (anything else aborts): " APPROVE
if [[ "${APPROVE}" != "yes" ]]; then
  echo "Deployment aborted by user. No Azure resources were created or changed."
  exit 0
fi

echo ""
echo "=== [8/15] Applying Terraform plan ==="
terraform apply -input=false "${PLAN_FILE}"

echo ""
echo "=== [9/15] Verifying generated Ansible inventory ==="
if [[ ! -f "${INVENTORY_FILE}" ]]; then
  echo "ERROR: Expected inventory file not found at ${INVENTORY_FILE}" >&2
  exit 1
fi
if ! grep -q '^\[webserver\]' "${INVENTORY_FILE}" || ! grep -q '^\[monitoring\]' "${INVENTORY_FILE}"; then
  echo "ERROR: ${INVENTORY_FILE} does not contain both [webserver] and [monitoring] groups." >&2
  exit 1
fi
echo "Generated inventory verified:"
cat "${INVENTORY_FILE}"

echo ""
echo "=== [10/15] Preparing Nagios admin web credentials ==="
if [[ -z "${NAGIOS_ADMIN_PASSWORD:-}" ]]; then
  read -r -s -p "Enter password for Nagios web user 'nagiosadmin' (min 8 chars): " NAGIOS_ADMIN_PASSWORD
  echo ""
  if [[ ${#NAGIOS_ADMIN_PASSWORD} -lt 8 ]]; then
    echo "ERROR: NAGIOS_ADMIN_PASSWORD must be at least 8 characters." >&2
    exit 1
  fi
  export NAGIOS_ADMIN_PASSWORD
fi

echo ""
echo "=== [11/15] Waiting for SSH readiness on both Azure VMs ==="
APP_IP="$(terraform output -raw app_vm_public_ip)"
MON_IP="$(terraform output -raw monitor_vm_public_ip)"
for host_ip in "${APP_IP}" "${MON_IP}"; do
  echo "  Waiting for TCP 22 on ${host_ip}..."
  ready=0
  for attempt in $(seq 1 30); do
    if timeout 5 bash -c "cat < /dev/null > /dev/tcp/${host_ip}/22" 2>/dev/null; then
      echo "  [OK] ${host_ip}:22 is reachable (attempt ${attempt})"
      ready=1
      break
    fi
    sleep 10
  done
  if [[ "${ready}" -ne 1 ]]; then
    echo "ERROR: Timed out waiting for SSH on ${host_ip}:22. Check admin_source_cidr in NSG." >&2
    exit 1
  fi
done

echo ""
echo "=== [12/15] Running Ansible syntax check ==="
cd "${ANSIBLE_DIR}"
ansible-playbook --syntax-check -i "${INVENTORY_FILE}" playbooks/site.yml

echo ""
echo "=== [13/15] Testing Ansible SSH connectivity (ping) ==="
ansible all -i "${INVENTORY_FILE}" -m ping

echo ""
echo "=== [14/15] Running Ansible configuration playbooks ==="
ansible-playbook -i "${INVENTORY_FILE}" playbooks/site.yml

echo ""
echo "=== [15/15] Validating Nagios service and configuration ==="
ansible monitoring -i "${INVENTORY_FILE}" -b -m ansible.builtin.command -a "/usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg"
ansible monitoring -i "${INVENTORY_FILE}" -b -m ansible.builtin.command -a "systemctl is-active nagios4 apache2"

echo ""
echo "========================================================================"
echo "DEPLOYMENT COMPLETE"
echo "========================================================================"
cd "${TF_DIR}"
echo "Application Website URL : $(terraform output -raw application_url)"
echo "Nagios Dashboard URL    : $(terraform output -raw nagios_dashboard_url)"
echo "Nagios Username         : nagiosadmin"
echo ""
echo "Useful Troubleshooting & Verification Commands:"
echo "  ./scripts/verify.sh"
echo "  ansible all -i ansible/inventory/hosts.ini -m ping"
echo "  ssh -i <private_key> <user>@$(terraform output -raw monitor_vm_public_ip) 'sudo /usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg'"
echo "  ssh -i <private_key> <user>@$(terraform output -raw app_vm_public_ip) 'sudo systemctl status nginx nagios-nrpe-server'"
echo "  ./scripts/destroy.sh   # Clean up Azure resources when finished"
