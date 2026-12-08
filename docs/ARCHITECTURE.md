# Architecture Specification — INT333 Automated Azure Infrastructure & Monitoring

> **Platform Note:** This project adapts the INT333 synopsis to **Microsoft Azure** (Azure for Students compatible) in place of AWS, subject to faculty approval. The core innovation—Terraform-generated live IP inventory and dynamic Nagios host registration—remains identical.

## 1. High-Level Architecture

```text
Developer Workstation (Windows PowerShell + WSL Ubuntu / Linux)
  |-- Azure CLI (`az login`)
  |-- Terraform (`hashicorp/azurerm` ~> 4.0, `hashicorp/local` ~> 2.5)
  |-- Ansible Control Node (over SSH)
  |
  | 1. Terraform provisions Azure VNet, NSGs, Public IPs, NICs, and 2 Ubuntu VMs
  | 2. Terraform `local_file` + `templatefile()` writes `ansible/inventory/hosts.ini`
  | 3. Ansible reads `hosts.ini` and configures both VMs over SSH
  v
+-------------------------- Microsoft Azure Subscription --------------------------+
|                                                                                  |
|  Resource Group: rg-int333-monitoring-lab                                        |
|    |                                                                             |
|    +-- Virtual Network: int333-mon-vnet (10.33.0.0/16)                           |
|          +-- Subnet: int333-mon-subnet (10.33.1.0/24)                            |
|                |                                                                 |
|                +-- Application VM (int333-mon-app-vm, Ubuntu 24.04 LTS)          |
|                |     |-- Public IP  (Static Standard)                            |
|                |     |-- Private IP (VNet internal)                              |
|                |     |-- App NSG    (SSH/Admin, HTTP/Config, NRPE/Monitor-only)  |
|                |     |-- Nginx      (TCP 80)                                     |
|                |     +-- NRPE Agent (TCP 5666: check_load, check_root)           |
|                |                                                                 |
|                +-- Monitoring VM (int333-mon-monitor-vm, Ubuntu 24.04 LTS)       |
|                      |-- Public IP  (Static Standard)                            |
|                      |-- Private IP (VNet internal)                              |
|                      |-- Monitor NSG (SSH/Admin, HTTP/Admin only)                |
|                      |-- Nagios Core 4 (/usr/sbin/nagios4, service: nagios4)     |
|                      |-- Apache2 Web UI (/nagios4/ with Basic Auth)              |
|                      +-- Monitoring Plugins + check_nrpe                         |
|                                                                                  |
+----------------------------------------------------------------------------------+
```

## 2. Traffic & Monitoring Data Flow

| Source | Destination | Port / Protocol | Purpose |
| :--- | :--- | :--- | :--- |
| Administrator Workstation (`admin_source_cidr`) | Application VM Public IP | TCP 22 (SSH) | Ansible configuration & admin SSH |
| Administrator Workstation (`admin_source_cidr`) | Monitoring VM Public IP | TCP 22 (SSH) | Ansible configuration & admin SSH |
| Administrator Workstation (`admin_source_cidr`) | Monitoring VM Public IP | TCP 80 (HTTP) | Nagios Core Web Dashboard (`/nagios4/`) |
| Admin CIDR (or Internet if `allow_public_http=true`) | Application VM Public IP | TCP 80 (HTTP) | Demonstration Nginx status page |
| Monitoring VM Private IP | Application VM Private IP | ICMP | Host reachability & `PING` check |
| Monitoring VM Private IP | Application VM Private IP | TCP 22 | `check_ssh` service check |
| Monitoring VM Private IP | Application VM Private IP | TCP 80 | `check_http` service check |
| Monitoring VM Private IP | Application VM Private IP | TCP 5666 | `check_nrpe` (`check_load`, `check_root`) |

All monitoring traffic between Nagios and the Application VM travels strictly over the **Azure Virtual Network private IPs**. NRPE port `5666` is explicitly denied from all other sources (`Deny-NRPE-All-Other` rule at NSG priority `4000`) and restricted inside `/etc/nagios/nrpe.cfg` (`allowed_hosts=127.0.0.1,::1,<monitor_private_ip>`).

## 3. Core Innovation: Dynamic IP Bridge

1. Terraform provisions both Azure VMs and waits until Azure assigns their Public and Private IPv4 addresses.
2. `terraform/main.tf` evaluates `local_file.ansible_inventory` using `templatefile("${path.module}/hosts.tftpl", ...)` and writes `ansible/inventory/hosts.ini`.
3. `ansible/inventory/hosts.ini` stores both the public IP (`inventory_hostname` for SSH) and the `private_ip` host variable for each VM.
4. Ansible playbooks reference `hostvars[groups['monitoring'][0]]['private_ip']` inside `configure_nrpe.yml` and `hostvars[groups['webserver'][0]]['private_ip']` inside `web_host.cfg.j2`.
5. Zero manual IP copy/paste is required across provisioning, configuration management, and Nagios host registration.

## 4. Azure Resource Inventory

1. `azurerm_resource_group.main`
2. `azurerm_virtual_network.main`
3. `azurerm_subnet.main`
4. `azurerm_public_ip.app` & `azurerm_public_ip.monitor` (Static Standard SKU)
5. `azurerm_network_interface.app` & `azurerm_network_interface.monitor`
6. `azurerm_network_security_group.app` & `azurerm_network_security_group.monitor`
7. `azurerm_network_interface_security_group_association.app` & `.monitor`
8. `azurerm_linux_virtual_machine.app` & `azurerm_linux_virtual_machine.monitor`
9. `local_file.ansible_inventory` (local file resource, no Azure cost)
