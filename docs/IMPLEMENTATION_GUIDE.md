# Implementation Guide — INT333 Automated Azure Deployment

This guide explains every stage of setting up, deploying, verifying, and cleaning up the project.

## 1. Prerequisites & Supported Platforms

- **Control Node (Recommended):** Ubuntu Linux, Windows 10/11 with **WSL 2 (Ubuntu)**, or **Windows PowerShell + Docker Desktop** (`docker/ansible.Dockerfile`), because Ansible runs natively on Linux.
- **Native Windows Option:** Terraform, Azure CLI, and OpenSSH work natively in PowerShell (`scripts/*.ps1`), while `scripts/run-ansible.ps1` automatically executes Ansible inside the `int333-ansible:latest` Docker container (or WSL Ubuntu if installed).
- **Required Tools:**
  - Azure CLI (`az`)
  - Terraform (`>= 1.5.0`, tested with `v1.17.0` syntax validation)
  - Ansible & `ansible-galaxy` (on Linux/WSL)
  - OpenSSH client (`ssh`, `ssh-keygen`)
- **Azure Account:** Active **Azure for Students** (or Pay-As-You-Go) subscription. Always verify your regional vCPU quota and VM SKU pricing in the Azure Portal before deploying.

## 2. Step-by-Step Deployment

### Step 1: Authenticate to Azure
```bash
az login
az account show --output table
```
If you have multiple subscriptions:
```bash
az account set --subscription "<SUBSCRIPTION_NAME_OR_ID>"
export ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
```

### Step 2: Generate an SSH Key Pair (if needed)
```bash
ssh-keygen -t ed25519 -C "int333-azure-lab" -f ~/.ssh/id_ed25519
```
- Public key: `~/.ssh/id_ed25519.pub` (uploaded to the VMs by Terraform)
- Private key: `~/.ssh/id_ed25519` (referenced by path in `hosts.ini`, never uploaded or committed)

### Step 3: Find Your Public IP CIDR
```bash
curl -s https://ifconfig.me
```
Append `/32` (for example, `203.0.113.10/32`) for `admin_source_cidr`.

### Step 4: Configure `terraform/terraform.tfvars`
```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
```
Edit `terraform/terraform.tfvars` and supply:
- `location` (for example, `"centralindia"` or `"eastus"` — verify quota in Azure Portal)
- `vm_size` (default `"Standard_B1s"`; check regional availability)
- `admin_username` (default `"azureuser"`)
- `ssh_public_key_path` & `ssh_private_key_path`
- `admin_source_cidr` (your `<public-ip>/32`)

### Step 5: Run Preflight & Plan (Safe — No Cloud Changes)
On Linux/WSL:
```bash
./scripts/preflight.sh
cd terraform && terraform plan
```
Or on Windows PowerShell:
```powershell
.\scripts\preflight.ps1
```

### Step 6: Approve and Deploy
Run the orchestration script, inspect the Terraform plan carefully, and type `yes` only when ready to create the Azure resources:
```bash
./scripts/deploy.sh
```
When prompted for `NAGIOS_ADMIN_PASSWORD`, enter a strong password (minimum 8 characters) for the `nagiosadmin` web UI account.

## 3. Installed Software & Verified Ubuntu Paths

### Application VM (`[webserver]`)
- **Nginx:** Installed via `apt` (`nginx`), serving `/var/www/html/index.html` rendered from `ansible/templates/index.html.j2`.
- **NRPE:** Installed via `apt` (`nagios-nrpe-server`, `monitoring-plugins`, `nagios-nrpe-plugin`):
  - Main config: `/etc/nagios/nrpe.cfg` (`allowed_hosts` restricted to `127.0.0.1,::1,<monitor_private_ip>`)
  - Custom checks: `/etc/nagios/nrpe.d/nrpe_local.cfg`
  - Service name: `nagios-nrpe-server`
  - Plugin binaries: `/usr/lib/nagios/plugins/check_load` and `/usr/lib/nagios/plugins/check_disk`

### Monitoring VM (`[monitoring]`)
- **Nagios Core 4:** Installed via official Ubuntu APT packages (`nagios4`, `nagios4-cgi`, `nagios4-common`, `monitoring-plugins`, `nagios-nrpe-plugin`, `apache2`, `libapache2-mod-php`):
  - Binary: `/usr/sbin/nagios4`
  - Main config: `/etc/nagios4/nagios.cfg`
  - Custom objects dir: `/etc/nagios4/conf.d/` (`int333_commands.cfg`, `app_webserver.cfg`)
  - Web auth file: `/etc/nagios4/htpasswd.users` (`nagiosadmin`, Basic Auth)
  - Apache config: `/etc/apache2/conf-available/nagios4-cgi.conf`
  - Services: `nagios4`, `apache2`
  - Dashboard URL: `http://<monitor_public_ip>/nagios4/`

## 4. Verifying Failure Detection & Recovery

1. Open `http://<monitor_public_ip>/nagios4/` and confirm all 5 checks (`PING`, `SSH`, `HTTP`, `CPU Load`, `Root Disk Usage`) are **OK**.
2. Stop Nginx on the Application VM:
   ```bash
   ssh -i ~/.ssh/id_ed25519 azureuser@<app_public_ip> "sudo systemctl stop nginx"
   ```
3. Wait 1–2 minutes (`check_interval=1`, `retry_interval=1`, `max_check_attempts=2`). Observe the **HTTP** service transition to **CRITICAL** (`Connection refused`).
4. Start Nginx again:
   ```bash
   ssh -i ~/.ssh/id_ed25519 azureuser@<app_public_ip> "sudo systemctl start nginx"
   ```
5. Wait ~1 minute and observe the **HTTP** service recover to **OK**.

## 5. Updating Admin IP If Your IP Changes
If your ISP assigns you a new public IP address:
1. Update `admin_source_cidr` in `terraform/terraform.tfvars`.
2. Run `cd terraform && terraform plan` and review the NSG rule diff.
3. Run `terraform apply` to update the Azure NSG rules in-place without recreating the VMs.

## 6. Safe Cleanup
When finished demonstrating the project, destroy all billable Azure resources:
```bash
./scripts/destroy.sh
```
Review the destroy plan and type `DESTROY` (then `yes` at Terraform's confirmation prompt).
