# Project Architecture — Automated Cloud Infrastructure Provisioning & Configuration Management

## 1. Project Description

This repository implements an end-to-end **Infrastructure-as-Code (IaC)**, **Configuration Management**, and **Service Monitoring** pipeline on **Microsoft Azure** (compatible with **Azure for Students**).

Instead of manually creating cloud virtual machines, copying public/private IP addresses, hand-editing Ansible inventories, and manually registering targets in a monitoring server, the entire lifecycle is automated across two **Ubuntu 24.04 LTS** Azure Virtual Machines:

1. **Infrastructure Provisioning (Terraform):** Provisions the Azure Resource Group (`rg-int333-monitoring-lab`), Virtual Network (`10.33.0.0/16`), Subnet (`10.33.1.0/24`), two Static Standard Public IPs, NICs, least-privilege Network Security Groups (NSGs), and both Ubuntu VMs (`Standard_B1s` by default).
2. **Dynamic IP Bridge (`templatefile()` + `local_file`):** Renders `terraform/hosts.tftpl` directly from live Azure VM public and private IP attributes into `ansible/inventory/hosts.ini` with zero manual copy/paste.
3. **Automated Configuration & Monitoring (Ansible):**
   - **Application VM (`[webserver]`):** Installs and configures **Nginx** (TCP `80`) with a custom status page and **NRPE** (`nagios-nrpe-server`, TCP `5666`) exposing `check_load` and `check_root` strictly to the Monitoring VM's private IP.
   - **Monitoring VM (`[monitoring]`):** Installs **Nagios Core 4** + **Apache2** (`/nagios4/` authenticated via `nagiosadmin`) and dynamically registers the Application VM via its private VNet IP for `PING`, `SSH`, `HTTP`, `CPU Load`, and `Root Disk Usage` checks.
4. **Cross-Platform Control Node & CI Validation:** Includes Linux/WSL Bash scripts, Windows PowerShell + Dockerized Ansible (`docker/ansible.Dockerfile`), GitHub Actions (`.github/workflows/ci.yml`), and Azure Pipelines (`azure-pipelines.yml`).

---

## 2. System Architecture Diagram

```mermaid
flowchart TB
    subgraph ControlNode["Control Node (Linux / WSL / Windows + Docker)"]
        AZ["Azure CLI (az login)"]
        TF["Terraform (azurerm ~> 4.0, local ~> 2.5)"]
        INV["Generated ansible/inventory/hosts.ini"]
        ANS["Ansible Control Node (ansible-playbook site.yml)"]
        TF -->|"1. Provisions Azure resources"| VNet
        TF -->|"2. templatefile(hosts.tftpl) -> local_file"| INV
        INV -->|"3. Supplies live public & private IPs"| ANS
    end

    subgraph Azure["Microsoft Azure Subscription (rg-int333-monitoring-lab)"]
        subgraph VNet["Virtual Network (10.33.0.0/16) -> Subnet (10.33.1.0/24)"]
            subgraph AppVM["Application VM (int333-mon-app-vm)"]
                AppNSG["App NSG (SSH:22, HTTP:80, NRPE:5666 Monitor-only)"]
                NGINX["Nginx Web Server (TCP 80)"]
                NRPE["NRPE Agent (TCP 5666: check_load, check_root)"]
            end
            subgraph MonVM["Monitoring VM (int333-mon-monitor-vm)"]
                MonNSG["Monitor NSG (SSH:22, HTTP:80 Admin-only)"]
                NAGIOS["Nagios Core 4 + Monitoring Plugins"]
                APACHE["Apache2 Web UI (/nagios4/)"]
            end
        end
    end

    ANS -->|"SSH (TCP 22) via Public IP"| AppVM
    ANS -->|"SSH (TCP 22) via Public IP"| MonVM
    NAGIOS -->|"Private IP: ICMP, TCP 22, TCP 80"| NGINX
    NAGIOS -->|"Private IP: check_nrpe (TCP 5666)"| NRPE
```

---

## 3. End-to-End Execution Pipeline

1. **Preflight Validation (`scripts/preflight.sh` / `scripts/preflight.ps1`):**
   - Verifies required CLI tools (`az`, `terraform`, `ssh`, `ansible` or `docker`), active Azure CLI login, `terraform/terraform.tfvars`, `terraform fmt -check`, `terraform validate`, and Ansible `--syntax-check`.
2. **Provisioning & Approval Gate (`scripts/deploy.sh` / `scripts/deploy.ps1`):**
   - Runs `terraform plan -out=tfplan`, displays the cost/resource warning, and requires explicit `yes` confirmation before running `terraform apply`.
   - Generates `ansible/inventory/hosts.ini` with `[webserver]` and `[monitoring]` groups containing each VM's public IP (SSH target) and `private_ip` variable.
3. **Ansible Configuration (`ansible/playbooks/site.yml`):**
   - Validates inventory groups and waits for SSH/cloud-init readiness (`wait_for_connection`).
   - `deploy_web.yml`: Configures Nginx and renders `ansible/templates/index.html.j2` and `nginx_default.conf.j2`.
   - `configure_nrpe.yml`: Configures `nagios-nrpe-server` with `allowed_hosts` restricted to the Monitoring VM's `private_ip` and renders `nrpe_local.cfg.j2`.
   - `install_nagios.yml`: Installs `nagios4`, `nagios-plugins`, `nagios-nrpe-plugin`, and Apache2 CGI basic auth (`nagios4_apache.conf.j2`).
   - `configure_nagios.yml`: Renders `nagios_command.cfg.j2` and `web_host.cfg.j2` targeting the Application VM's `private_ip`, validates config with `/usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg`, and starts `nagios4` and `apache2`.
4. **Verification & Teardown:**
   - `scripts/verify.sh` / `scripts/verify.ps1`: Validates `ansible all -m ping`, Nginx HTTP `200`, `nagios4 -v`, active services, and remote `check_nrpe` execution over the private IP.
   - `scripts/destroy.sh` / `scripts/destroy.ps1`: Previews `terraform plan -destroy` and requires typing `DESTROY` before deleting Azure resources.

---

## 4. Network Security Group (NSG) & Traffic Matrix

| NSG | Priority | Rule Name | Source | Port / Protocol | Action | Purpose |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `app-nsg` | `100` | `Allow-SSH-From-Admin` | `var.admin_source_cidr` | TCP `22` | Allow | Admin & Ansible SSH access |
| `app-nsg` | `110` | `Allow-SSH-From-Monitor` | Monitoring VM Private IP `/32` | TCP `22` | Allow | Nagios `check_ssh` monitoring |
| `app-nsg` | `120` | `Allow-HTTP-User` | `Internet` (if `allow_public_http=true`) else `var.admin_source_cidr` | TCP `80` | Allow | Nginx web access |
| `app-nsg` | `130` | `Allow-HTTP-From-Monitor` | Monitoring VM Private IP `/32` | TCP `80` | Allow | Nagios `check_http` monitoring |
| `app-nsg` | `140` | `Allow-NRPE-From-Monitor` | Monitoring VM Private IP `/32` | TCP `5666` | Allow | Nagios `check_nrpe` checks |
| `app-nsg` | `150` | `Allow-ICMP-From-Monitor` | Monitoring VM Private IP `/32` | ICMP | Allow | Nagios host `PING` check |
| `app-nsg` | `4000` | `Deny-NRPE-All-Other` | `*` | TCP `5666` | Deny | Defense-in-depth block on NRPE |
| `monitor-nsg` | `100` | `Allow-SSH-From-Admin` | `var.admin_source_cidr` | TCP `22` | Allow | Admin & Ansible SSH access |
| `monitor-nsg` | `110` | `Allow-Nagios-HTTP-From-Admin` | `var.admin_source_cidr` | TCP `80` | Allow | Nagios `/nagios4/` web UI |

---

## 5. CI/CD Validation Architecture

Both **GitHub Actions** (`.github/workflows/ci.yml`) and **Azure Pipelines** (`azure-pipelines.yml`) run non-billable validation on every push and pull request to `main`:

- **Terraform Validation:** `terraform fmt -check -diff`, `terraform init -backend=false -input=false`, and `terraform validate`.
- **Ansible Validation:** Installs `community.general` from `ansible/requirements.yml` and runs `ansible-playbook --syntax-check -i inventory/hosts.example.ini playbooks/site.yml`.
- **Scripts & Container Validation:** Runs `bash -n` and `shellcheck -S error` across `scripts/*.sh` and `docker/entrypoint.sh`, builds `docker/ansible.Dockerfile`, and verifies `ansible-playbook --version` inside the built container.

---

## 6. Key Project Files

- **Terraform IaC:** `terraform/versions.tf`, `terraform/provider.tf`, `terraform/variables.tf`, `terraform/main.tf`, `terraform/networking.tf`, `terraform/security.tf`, `terraform/compute.tf`, `terraform/outputs.tf`, `terraform/hosts.tftpl`
- **Ansible Automation:** `ansible/ansible.cfg`, `ansible/requirements.yml`, `ansible/group_vars/all.yml`, `ansible/playbooks/site.yml`, `ansible/playbooks/deploy_web.yml`, `ansible/playbooks/configure_nrpe.yml`, `ansible/playbooks/install_nagios.yml`, `ansible/playbooks/configure_nagios.yml`
- **Docker & Scripts:** `docker/ansible.Dockerfile`, `docker/entrypoint.sh`, `scripts/preflight.*`, `scripts/deploy.*`, `scripts/verify.*`, `scripts/destroy.*`, `scripts/run-ansible.ps1`
- **Documentation:** `README.md`, `docs/ARCHITECTURE.md`, `docs/IMPLEMENTATION_GUIDE.md`, `docs/TEST_PLAN.md`, `docs/TROUBLESHOOTING.md`, `docs/VIVA_QUESTIONS.md`
