#!/usr/bin/env bash
# ==============================================================================
# Post-Deployment Verification Script (Linux / WSL)
# ==============================================================================
# Verifies generated inventory, Ansible reachability, Nginx HTTP 200,
# NRPE execution over the private VNet, and Nagios configuration/service health.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
TF_DIR="${REPO_ROOT}/terraform"
ANSIBLE_DIR="${REPO_ROOT}/ansible"
INVENTORY_FILE="${ANSIBLE_DIR}/inventory/hosts.ini"

if [[ ! -f "${INVENTORY_FILE}" ]]; then
  echo "ERROR: ${INVENTORY_FILE} does not exist. Run ./scripts/deploy.sh first." >&2
  exit 1
fi

cd "${ANSIBLE_DIR}"

echo "=== [1/5] Verifying Ansible inventory groups ==="
grep -q '^\[webserver\]' "${INVENTORY_FILE}"
grep -q '^\[monitoring\]' "${INVENTORY_FILE}"
cat "${INVENTORY_FILE}"

echo ""
echo "=== [2/5] Running Ansible ping test ==="
ansible all -i "${INVENTORY_FILE}" -m ping

echo ""
echo "=== [3/5] Checking Nginx service and local HTTP 200 on Application VM ==="
ansible webserver -i "${INVENTORY_FILE}" -b -m ansible.builtin.command -a "systemctl is-active nginx nagios-nrpe-server"
ansible webserver -i "${INVENTORY_FILE}" -m ansible.builtin.uri -a "url=http://127.0.0.1/ status_code=200"

echo ""
echo "=== [4/5] Checking Nagios configuration and services on Monitoring VM ==="
ansible monitoring -i "${INVENTORY_FILE}" -b -m ansible.builtin.command -a "/usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg"
ansible monitoring -i "${INVENTORY_FILE}" -b -m ansible.builtin.command -a "systemctl is-active nagios4 apache2"

echo ""
echo "=== [5/5] Testing NRPE check_load and check_root from Monitoring VM over private IP ==="
APP_PRIV_IP="$(cd "${TF_DIR}" && terraform output -raw app_vm_private_ip)"
ansible monitoring -i "${INVENTORY_FILE}" -b -m ansible.builtin.command -a "/usr/lib/nagios/plugins/check_nrpe -H ${APP_PRIV_IP} -c check_load"
ansible monitoring -i "${INVENTORY_FILE}" -b -m ansible.builtin.command -a "/usr/lib/nagios/plugins/check_nrpe -H ${APP_PRIV_IP} -c check_root"

echo ""
echo "Verification complete."
cd "${TF_DIR}"
echo "Application URL      : $(terraform output -raw application_url)"
echo "Nagios Dashboard URL : $(terraform output -raw nagios_dashboard_url)"
