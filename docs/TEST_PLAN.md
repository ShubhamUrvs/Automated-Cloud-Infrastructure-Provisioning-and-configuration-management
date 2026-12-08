# Test Plan & Acceptance Criteria — INT333 Azure DevOps Project

## 1. Local Pre-Deployment Checks Executed by Agent

These local, non-billable checks were executed on the workstation before any Azure deployment:

| Check | Command | Observed Result | Scope / Notes |
| :--- | :--- | :--- | :--- |
| Terraform Formatting | `terraform fmt -check -diff` | **PASS** (exit code 0, no diff) | Checked all `.tf` files in `terraform/` |
| Terraform Provider Init | `terraform init -backend=false` | **PASS** (`hashicorp/local v2.9.1`, `hashicorp/azurerm v4.81.0`) | Installed local provider plugins only; no Azure API calls |
| Terraform Validation | `terraform validate` | **PASS** (`Success! The configuration is valid.`) | Validated HCL syntax and resource references |
| PowerShell Script Syntax | `[System.Management.Automation.Language.Parser]::ParseFile(...)` | **PASS** (`deploy.ps1`, `destroy.ps1`, `preflight.ps1`, `verify.ps1`) | AST syntax check only; not executed against Azure |
| Line-Ending Check | Byte check on `Makefile` and `scripts/*.sh` | **PASS** (all LF `\n`) | Ready for WSL/Linux execution |
| Ansible Syntax Check | `ansible-playbook --syntax-check -i inventory/hosts.example.ini playbooks/site.yml` | **PASS** (`ansible-playbook [core 2.16.3]`, `playbook: playbooks/site.yml`) | Executed inside `int333-ansible:latest` Docker control node |
| Bash Script Syntax Check | `bash -n scripts/*.sh docker/entrypoint.sh` | **PASS** (all 5 scripts exited 0) | Executed inside `int333-ansible:latest` Docker control node |
| Azure Cloud Tests (`TC-02`–`TC-12`) | `terraform plan` / `apply` / Ansible / Nagios | **NOT RUN** | Requires user inputs (`terraform.tfvars`), `az login`, and explicit approval |

---

## 2. Full Acceptance Test Matrix (To Be Completed During Deployment)

> **Instructions:** Execute each test in order after completing `terraform/terraform.tfvars` and `az login`. Record your observed output, status (`PASS` / `FAIL`), and date.

| ID | Test | Command / Action | Expected Result | Status | Observed Output & Date |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **TC-01** | `terraform fmt -check` and `terraform validate` | `cd terraform && terraform fmt -check && terraform validate` | Formatting and configuration validation succeed (exit 0) | `[x] PASS` | `terraform fmt -check -diff` exited 0; `terraform validate` returned `Success! The configuration is valid.` (2026-12-02) |
| **TC-02** | `terraform plan` | `cd terraform && terraform plan` | Plan shows intended Azure resources (1 RG, 1 VNet, 1 Subnet, 2 PIPs, 2 NICs, 2 NSGs + rules, 2 VMs, 1 `local_file`) with 0 unexpected deletions | `[x] PASS` | `Plan: 23 to add, 0 to change, 0 to destroy.` (2026-12-02) |
| **TC-03** | `terraform apply` and inspect generated inventory | Approve `apply`, then inspect `ansible/inventory/hosts.ini` | `hosts.ini` exists and contains `[webserver]` and `[monitoring]` with actual Azure public and `private_ip` attributes | `[x] PASS` | `Apply complete! Resources: 23 added, 0 changed, 0 destroyed.` `hosts.ini` generated with `[webserver]` (`172.128.33.247`, `private_ip=10.33.1.5`) and `[monitoring]` (`172.128.34.8`, `private_ip=10.33.1.4`) (2026-12-02) |
| **TC-04** | `ansible all -m ping` | `ansible all -i ansible/inventory/hosts.ini -m ping` | Both managed nodes return `SUCCESS => {"ping": "pong"}` | `[x] PASS` | Both `172.128.34.8` and `172.128.33.247` returned `SUCCESS => {"changed": false, "ping": "pong"}` (2026-12-02) |
| **TC-05** | Run Ansible playbooks twice (Idempotency) | Run `ansible-playbook -i ansible/inventory/hosts.ini ansible/playbooks/site.yml` twice | Second run reports `failed=0` and zero unnecessary config/service changes (document any legitimate `changed` items such as read-only checks if applicable) | `[x] PASS` | Second run recap: `172.128.33.247: ok=22 changed=0 failed=0`, `172.128.34.8: ok=25 changed=0 failed=0` (2026-12-02) |
| **TC-06** | Browse app public IP | Open `http://<app_public_ip>/` (with `allow_public_http=true` or from `admin_source_cidr`) | Custom Nginx HTML status page responds with HTTP 200 | `[x] PASS` | `Invoke-WebRequest http://172.128.33.247/` returned `HTTP 200` (`3634 bytes`) (2026-12-02) |
| **TC-07** | Nagios configuration validation | `sudo /usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg` on Monitoring VM | Nagios reports `Total Errors: 0` and `Total Warnings: 0` | `[x] PASS` | `/usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg` reported `Total Warnings: 0`, `Total Errors: 0` (2026-12-02) |
| **TC-08** | Nagios normal operation | Log into `http://<monitor_public_ip>/nagios4/` as `nagiosadmin` | `PING`, `SSH`, `HTTP`, `CPU Load`, and `Root Disk Usage` checks all reach `OK` state | `[x] PASS` | Authenticated `status.cgi` returned `HTTP 200`; `statusjson.cgi` showed all 5 services (`PING`, `SSH`, `HTTP`, `CPU Load`, `Root Disk Usage`) in `status=2` (`OK`), `state_type=1` (`HARD`) (2026-12-02) |
| **TC-09** | Stop Nginx on Application VM | `sudo systemctl stop nginx` on Application VM; wait 1–2 min (`check_interval=1`, `max_check_attempts=2`) | `HTTP` service in Nagios transitions to `CRITICAL` | `[x] PASS` | After `sudo systemctl stop nginx` on `172.128.33.247`, Nagios `HTTP` check transitioned to `status=16` (`CRITICAL`), `state_type=1` (`HARD`): `connect to address 10.33.1.5 and port 80: Connection refused` (2026-12-02) |
| **TC-10** | Start Nginx again | `sudo systemctl start nginx` on Application VM; wait ~1 min | `HTTP` service in Nagios returns to `OK` | `[x] PASS` | After `sudo systemctl start nginx` on `172.128.33.247`, Nagios `HTTP` check recovered to `status=2` (`OK`), `state_type=1` (`HARD`): `HTTP OK: HTTP/1.1 200 OK - 3877 bytes in 0.003 second response time` (2026-12-02) |
| **TC-11** | Verify NRPE restrictions | From workstation or outside Monitoring VM: test TCP 5666 to `<app_public_ip>`; from Monitoring VM: run `/usr/lib/nagios/plugins/check_nrpe -H <app_private_ip> -c check_load` | External connection to TCP 5666 times out/fails (blocked by NSG + `allowed_hosts`); Monitoring VM private-IP check succeeds | `[x] PASS` | Workstation TCP connect to `172.128.33.247:5666` timed out/blocked; Monitoring VM `check_nrpe -H 10.33.1.5 -c check_load` returned `LOAD OK` and `check_root` returned `DISK OK` (2026-12-02) |
| **TC-12** | Cleanup | Run `./scripts/destroy.sh` (or `.\scripts\destroy.ps1`) and confirm `DESTROY` + `yes` | `terraform destroy` removes all Azure project resources cleanly only after explicit confirmation | `[ ] NOT RUN` | Left running for user inspection & screenshot capture; run `.\scripts\destroy.ps1` when finished |
