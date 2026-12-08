# Troubleshooting Guide — INT333 Azure DevOps Project

## 1. Azure Authentication & Subscription Errors

**Symptom:** `Error: building AzureRM Client: please ensure you have installed Azure CLI` or `subscription_id must be set`.
- **Cause:** Not logged into Azure CLI or `ARM_SUBSCRIPTION_ID` not exported for AzureRM `~> 4.0`.
- **Fix:**
  ```bash
  az login
  az account show --output table
  export ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
  ```
  Alternatively, set `subscription_id = "<your-uuid>"` inside `terraform/terraform.tfvars`.

## 2. Azure for Students Quota or VM SKU Not Available

**Symptom:** `SkuNotAvailable` or `Operation could not be completed as it results in exceeding approved Total Regional Cores quota`.
- **Cause:** Azure for Students accounts have regional restrictions and small vCPU quotas (often 2–4 vCPUs total).
- **Fix:**
  1. Check available SKUs in your region:
     ```bash
     az vm list-skus --location centralindia --size Standard_B --output table
     ```
  2. Try another allowed region (e.g., `eastus`, `southeastasia`, `uksouth`, `centralindia`) or update `vm_size` in `terraform/terraform.tfvars` (e.g., `Standard_B1s` or `Standard_B1ms`).

## 3. SSH Timeout or Connection Refused After `terraform apply`

**Symptom:** `ansible all -m ping` fails with `Connection timed out` or `Permission denied (publickey)`.
- **Causes & Fixes:**
  1. **Your public IP changed:** Check `curl -s https://ifconfig.me`, update `admin_source_cidr` in `terraform/terraform.tfvars`, and run `terraform apply` to update the NSG rules.
  2. **VM still booting (`cloud-init`):** Newly provisioned Ubuntu VMs on `Standard_B1s` can take 60–120 seconds before `sshd` accepts connections. `site.yml` uses `wait_for_connection` with a 300-second timeout; re-run `./scripts/verify.sh` after a minute.
  3. **Wrong private key path in `hosts.ini`:** Ensure `ssh_private_key_path` in `terraform.tfvars` matches the WSL/Linux path to the private key matching `ssh_public_key_path` (e.g., `~/.ssh/id_ed25519` with `chmod 600 ~/.ssh/id_ed25519`).

## 4. `apt` Repository Lock or Transient Download Failure

**Symptom:** `Could not get lock /var/lib/dpkg/lock-frontend` during Ansible `apt` tasks.
- **Cause:** Ubuntu's `unattended-upgrades` or `cloud-init` is running right after first boot.
- **Fix:** Wait 30–60 seconds and re-run `ansible-playbook -i ansible/inventory/hosts.ini ansible/playbooks/site.yml`. Playbooks are idempotent and will safely resume.

## 5. Nagios Web Dashboard Returns 403 Forbidden or 401 Unauthorized

**Symptom:** Browser shows `403 Forbidden` or rejects login at `http://<monitor_public_ip>/nagios4/`.
- **Causes & Fixes:**
  1. **Apache config not reloaded / module missing:** Ensure `configure_nagios.yml` / `install_nagios.yml` ran cleanly and check:
     ```bash
     sudo apache2ctl -t
     sudo systemctl status apache2
     ```
  2. **Wrong URL path:** Ubuntu's `nagios4` package serves the UI at `/nagios4/` (not `/nagios/`).
  3. **Password not set or mismatched:** Re-run with `export NAGIOS_ADMIN_PASSWORD='YourPassword'` and run `ansible-playbook -i ansible/inventory/hosts.ini ansible/playbooks/install_nagios.yml`.
  4. **IP blocked by Azure NSG:** Confirm your current public IP matches `admin_source_cidr`.

## 6. Nagios Configuration Validation Fails (`nagios4 -v`)

**Symptom:** `configure_nagios.yml` aborts at `nagios4 -v /etc/nagios4/nagios.cfg`.
- **Cause:** Syntax error or duplicate command/host name in `/etc/nagios4/conf.d/`.
- **Fix:** Note that `configure_nagios.yml` intentionally **does not restart** `nagios4` if `nagios4 -v` fails, preventing downtime on an existing setup. Inspect the exact error:
  ```bash
  sudo /usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg
  ```
  Ensure no manual files inside `/etc/nagios4/conf.d/` duplicate `check_nrpe_int333` or host `int333-app-vm`.

## 7. NRPE Checks Fail (`CHECK_NRPE: Error - Could not complete SSL handshake` or `Connection refused`)

**Symptom:** `CPU Load` or `Root Disk Usage` shows `CRITICAL` or `UNKNOWN` in Nagios while `PING` and `SSH` are `OK`.
- **Causes & Fixes:**
  1. **`allowed_hosts` mismatch:** On the Application VM, verify `/etc/nagios/nrpe.cfg` contains the Monitoring VM's **private IP**:
     ```bash
     grep allowed_hosts /etc/nagios/nrpe.cfg
     sudo systemctl status nagios-nrpe-server
     ```
  2. **Azure NSG blocks TCP 5666:** Confirm `Allow-NRPE-From-Monitor` in `int333-mon-app-nsg` specifies `<monitor_private_ip>/32`.
  3. **Plugin argument mismatch (`CHECK_NRPE: Received 0 bytes from daemon`):** Confirm `/etc/nagios/nrpe.d/nrpe_local.cfg` defines `command[check_load]` and `command[check_root]` and matches `web_host.cfg.j2`.
  4. **Manual test from Monitoring VM:**
     ```bash
     /usr/lib/nagios/plugins/check_nrpe -H <app_private_ip> -c check_load
     /usr/lib/nagios/plugins/check_nrpe -H <app_private_ip> -c check_root
     ```
