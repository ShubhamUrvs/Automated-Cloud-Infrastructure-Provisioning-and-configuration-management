# INT333 DevOps Project: Automated Azure Infrastructure, Configuration Management & Monitoring

> **Platform Note:** This implementation adapts the INT333 synopsis to **Microsoft Azure** (compatible with **Azure for Students**) in place of AWS, subject to faculty approval. The core innovation—Terraform-generated live IP inventory and dynamic Nagios host registration—remains unchanged.

## 1. Project Overview & Problem Statement

Traditional cloud setups often force operators to provision virtual machines, manually copy IP addresses, hand-edit Ansible inventories, install software, and manually register hosts in a monitoring server. That manual handoff introduces typos, configuration drift, delays, and unmonitored servers.

This project automates the entire workflow end-to-end across **two Ubuntu 24.04 LTS Azure Virtual Machines**:

1. **Terraform** provisions the Azure Resource Group, Virtual Network, Subnet, Public IPs, NICs, least-privilege Network Security Groups (NSGs), and both Ubuntu VMs.
2. **Dynamic IP Bridge (`local_file` + `templatefile()`)** writes `ansible/inventory/hosts.ini` directly from Azure's live public and private VM IP attributes—zero manual copy/paste.
3. **Ansible** connects over SSH to configure:
   - **Application VM (`[webserver]`):** Nginx + custom HTML status page + NRPE agent (`check_load`, `check_root`).
   - **Monitoring VM (`[monitoring]`):** Nagios Core 4 + Apache2 authenticated web UI (`/nagios4/`) + monitoring plugins + `check_nrpe`, dynamically registering the Application VM using its **private IP**.

---

## 2. Architecture & Data Flow

```text
Workstation (Windows PowerShell + WSL Ubuntu / Linux)
  |-- Azure CLI (`az login`)
  |-- Terraform (`azurerm` + `local`)
  |-- Ansible Control Node (SSH)
  |
  v
Microsoft Azure Subscription (Resource Group: rg-int333-monitoring-lab)
  +-- Virtual Network (10.33.0.0/16) -> Subnet (10.33.1.0/24)
        |-- Application VM  (Nginx TCP 80 + NRPE TCP 5666)
        +-- Monitoring VM   (Nagios Core 4 + Apache2 TCP 80)

Internal VNet Monitoring Traffic (Private IPs):
  Monitoring VM -- ICMP / SSH:22 / HTTP:80 / NRPE:5666 --> Application VM
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the complete port matrix and resource diagram.

### Azure Resources Created
- `azurerm_resource_group`
- `azurerm_virtual_network` & `azurerm_subnet`
- `azurerm_public_ip` (x2, Static Standard SKU)
- `azurerm_network_interface` (x2)
- `azurerm_network_security_group` (x2) & NIC-to-NSG associations
- `azurerm_linux_virtual_machine` (x2: Application VM & Monitoring VM)

---

## 3. Repository Layout

```text
.
├── terraform/                 # Azure IaC & hosts.tftpl dynamic inventory generator
├── ansible/                   # Ansible config, playbooks, Jinja2 templates, group_vars
├── docker/                    # Dockerized Ansible control node for Windows hosts
├── scripts/                   # Bash (Linux/WSL) & PowerShell (Windows + Docker) scripts
├── docs/                      # Architecture, Implementation Guide, Test Plan, Troubleshooting, Viva Q&A
├── screenshots/               # Folder for user-captured demonstration screenshots
├── report/                    # Folder for project report deliverables
├── Makefile                   # One-command shortcuts for Linux/WSL
├── .gitignore                 # Excludes state, tfvars, live hosts.ini, keys, and secrets
└── README.md
```

---

## 4. Prerequisites & Supported Operating Systems

- **Recommended Control Node:** Ubuntu Linux, **Windows 10/11 with WSL 2 (Ubuntu)**, or **Windows PowerShell + Docker Desktop** (using the included `docker/ansible.Dockerfile` image `int333-ansible:latest`).
- **Native Windows:** `scripts/*.ps1` run `az` and `terraform` natively in PowerShell and automatically execute Ansible inside `int333-ansible:latest` (or WSL Ubuntu if installed).
- **Tools Required:**
  - [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) (`az`)
  - [Terraform](https://developer.hashicorp.com/terraform/install) (`>= 1.5.0`)
  - [Ansible](https://docs.ansible.com/ansible/latest/installation_guide/intro_installation.html) (`ansible`, `ansible-playbook`, `ansible-galaxy` in Linux/WSL)
  - OpenSSH client (`ssh`, `ssh-keygen`)

---

## 5. Setup & Safe Execution Steps

### Step 1: Azure Login & Subscription Selection
```bash
az login
az account show --output table
# Optional if you have multiple subscriptions:
az account set --subscription "<YOUR_SUBSCRIPTION_ID>"
```
> **Cost & Quota Warning (Azure for Students):** Two running VMs (`Standard_B1s`) and two Static Standard Public IPs consume student credits hourly. Always check regional quotas and current pricing in the Azure Portal before deploying, and destroy resources when done.

### Step 2: Create an SSH Key Pair
If you do not already have an SSH key pair (in WSL/Linux):
```bash
ssh-keygen -t ed25519 -C "int333-azure" -f ~/.ssh/id_ed25519
chmod 600 ~/.ssh/id_ed25519
```
Never commit private keys (`id_ed25519`, `*.pem`, `*.key`) to Git.

### Step 3: Configure Terraform Variables
```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
```
Edit `terraform/terraform.tfvars` and set:
- `location`: Azure region (e.g., `"centralindia"`, `"eastus"`).
- `admin_username`: Linux username (default `"azureuser"`).
- `ssh_public_key_path` & `ssh_private_key_path`: Paths to your key pair (e.g., `~/.ssh/id_ed25519.pub` and `~/.ssh/id_ed25519`).
- `admin_source_cidr`: Your current public IP + `/32` (find via `curl -s https://ifconfig.me`). `0.0.0.0/0` is rejected for security.
- `allow_public_http`: Keep `false` by default, or set `true` only during public web demonstration.

### Step 4: Run Terraform Safely (Plan -> Review -> Approve)
```bash
./scripts/preflight.sh
```
Or run the full orchestrated workflow (which stops for explicit `yes` approval before `terraform apply`):
```bash
# Linux / WSL
./scripts/deploy.sh

# Windows PowerShell (runs Terraform locally and Ansible via WSL)
.\scripts\deploy.ps1
```
No Azure resources are created until you inspect `terraform plan` and explicitly type `yes`.

### Step 5: Running Ansible Independently (After `terraform apply`)
```bash
export NAGIOS_ADMIN_PASSWORD="ChooseAStrongPassword"
ansible-galaxy collection install -r ansible/requirements.yml
ansible all -i ansible/inventory/hosts.ini -m ping
ansible-playbook -i ansible/inventory/hosts.ini ansible/playbooks/site.yml
```
Run `./scripts/verify.sh` (or `.\scripts\verify.ps1`) to validate Nginx, NRPE over the private IP, and Nagios.

### Step 6: Access the Application & Nagios Dashboard
Retrieve live URLs from Terraform:
```bash
cd terraform
terraform output application_url
terraform output nagios_dashboard_url
```
- **Nginx Website:** `http://<app_public_ip>/`
- **Nagios Dashboard:** `http://<monitor_public_ip>/nagios4/` (Username: `nagiosadmin`, Password: your `NAGIOS_ADMIN_PASSWORD`)

### Step 7: Test Service Failure & Recovery
1. Verify all 5 Nagios services (`PING`, `SSH`, `HTTP`, `CPU Load`, `Root Disk Usage`) show **OK**.
2. Stop Nginx on the Application VM:
   ```bash
   ssh -i ~/.ssh/id_ed25519 azureuser@<app_public_ip> "sudo systemctl stop nginx"
   ```
3. Wait 1–2 minutes and refresh Nagios -> **HTTP** transitions to **CRITICAL**.
4. Restart Nginx:
   ```bash
   ssh -i ~/.ssh/id_ed25519 azureuser@<app_public_ip> "sudo systemctl start nginx"
   ```
5. Wait ~1 minute and refresh Nagios -> **HTTP** returns to **OK**.

### Step 8: Destroy Resources Safely (Stop Billing)
```bash
# Linux / WSL
./scripts/destroy.sh

# Windows PowerShell
.\scripts\destroy.ps1
```
You will be shown `terraform plan -destroy` and asked to type `DESTROY` (and confirm `yes`) before any Azure resource is deleted.

---

## 6. Security & Cost Warnings

- **Least Privilege NSGs:** SSH (`22`) and the Nagios dashboard (`80` on Monitoring VM) are restricted strictly to `admin_source_cidr`. NRPE (`5666`) is allowed **only** from the Monitoring VM's private IP and explicitly denied from `*`.
- **No Secrets in Git:** `terraform.tfvars`, `*.tfstate*`, `ansible/inventory/hosts.ini`, private keys, and passwords are excluded via `.gitignore`.
- **Dynamic IP Changes:** If your workstation public IP changes, update `admin_source_cidr` in `terraform/terraform.tfvars` and run `terraform apply`.
- **Credit Conservation:** Always run `destroy.sh` / `destroy.ps1` after testing or viva demonstration.

---

## 7. Beginner-Friendly Concepts Glossary

### Microsoft Azure Concepts
- **Resource Group:** A logical folder in Azure that groups all related resources so they can be tracked and deleted cleanly together.
- **Virtual Network (VNet):** Your private, isolated network in Azure (`10.33.0.0/16`).
- **Subnet:** A smaller slice of the VNet (`10.33.1.0/24`) where the two VMs live and communicate privately.
- **Virtual Machine (VM):** A cloud-hosted Ubuntu Linux server running on Azure compute hardware.
- **Public vs. Private IP:** Public IPs are reachable from the internet (for SSH & browser demos); Private IPs stay inside the VNet (for secure internal NRPE/HTTP monitoring).
- **Network Security Group (NSG):** Azure's virtual firewall attached to each VM's network interface (NIC) controlling allowed/denied ports and source IPs.

### Terraform Concepts
- **Provider (`azurerm`, `local`):** Plugin that teaches Terraform how to talk to Azure APIs or write local files.
- **Resource:** A declarative infrastructure object Terraform creates and manages (e.g., `azurerm_linux_virtual_machine`).
- **Variable & Output:** Inputs (`variables.tf`) customize deployments without editing code; Outputs (`outputs.tf`) print useful values like VM IPs and URLs.
- **State (`terraform.tfstate`):** Terraform's record of the real Azure resources it created.
- **`templatefile()` & `local_file`:** Built-in functions/resources that render `hosts.tftpl` with live VM IPs and save `ansible/inventory/hosts.ini` locally.

### Ansible Concepts
- **Inventory (`hosts.ini`):** List of target servers grouped into `[webserver]` and `[monitoring]`.
- **Playbook:** YAML file (`site.yml`, `deploy_web.yml`, etc.) describing the desired server configuration.
- **Task & Module:** A single step in a playbook calling a built-in unit like `ansible.builtin.apt` or `ansible.builtin.template`.
- **Handler:** A task (like restarting Nginx) triggered *only* when a configuration file actually changes.
- **Template (`.j2`):** Jinja2 file rendered dynamically with host variables before copying to a server.
- **Idempotency:** Running the same playbook twice produces the same state without unnecessary restarts or errors.

### Nginx, Nagios & NRPE Concepts
- **Nginx:** High-performance web server hosting our status page on port `80`.
- **Nagios Host & Service Checks:** Host checks test whether the server is alive (`PING`); Service checks verify specific capabilities (`SSH`, `HTTP`, `CPU Load`, `Root Disk Usage`).
- **NRPE:** Agent on the Application VM listening on TCP `5666` that runs local plugins (`check_load`, `check_disk`) for Nagios.
- **Monitoring States:** `OK` (healthy), `WARNING` (threshold approached), `CRITICAL` (service down or threshold breached), `UNKNOWN` (check/NRPE error).

---

## 8. Screenshot Checklist (For Your Report & Submission)

Capture real screenshots from your own deployment in `screenshots/`:

- [ ] `01_azure_resource_group.png` — Azure Portal showing the Resource Group and all created resources.
- [ ] `02_azure_running_vms.png` — Azure Portal showing both running Ubuntu VMs (`app-vm` and `monitor-vm`).
- [ ] `03_terraform_apply_output.png` — Terminal showing `terraform apply` completion and IP/URL outputs.
- [ ] `04_generated_hosts_ini.png` — Contents of generated `ansible/inventory/hosts.ini` (mask public IPs if sharing publicly).
- [ ] `05_ansible_ping_success.png` — `ansible all -m ping` returning `SUCCESS => pong` for both nodes.
- [ ] `06_ansible_playbook_recap.png` — `ansible-playbook playbooks/site.yml` PLAY RECAP with `failed=0`.
- [ ] `07_custom_nginx_website.png` — Browser showing the custom Nginx status page on Application VM.
- [ ] `08_nrpe_allowed_hosts.png` — `/etc/nagios/nrpe.cfg` and `nrpe_local.cfg` showing `allowed_hosts` with Monitoring VM private IP.
- [ ] `09_nagios_healthy_dashboard.png` — Nagios Core dashboard (`/nagios4/`) showing all 5 checks in `OK` state.
- [ ] `10_nagios_http_critical.png` — Nagios dashboard showing `HTTP` in `CRITICAL` state after stopping Nginx.
- [ ] `11_nagios_http_recovered.png` — Nagios dashboard showing `HTTP` back in `OK` state after starting Nginx.

---

## 9. Additional Documentation

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- [docs/IMPLEMENTATION_GUIDE.md](docs/IMPLEMENTATION_GUIDE.md)
- [docs/TEST_PLAN.md](docs/TEST_PLAN.md)
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
- [docs/VIVA_QUESTIONS.md](docs/VIVA_QUESTIONS.md)
