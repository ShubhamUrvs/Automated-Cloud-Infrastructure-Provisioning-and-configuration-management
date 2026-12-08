# Viva Preparation — Questions & Answers (INT333)

This guide contains 22 viva questions and answers tailored for a B.Tech CSE presentation of this project.

---

### Q1. Why is Microsoft Azure used in this project?
**Answer:** Microsoft Azure provides an enterprise-grade Infrastructure-as-a-Service (IaaS) platform with student-friendly access via **Azure for Students**. It natively supports Virtual Networks, Network Security Groups, Linux VMs, and standard Terraform (`hashicorp/azurerm`) automation. *(Note: Azure was chosen as the cloud platform in place of AWS from the original synopsis, subject to faculty approval, while keeping the exact same IaC + Configuration Management + Monitoring architecture.)*

### Q2. Why are Terraform, Ansible, and Nagios kept as three separate tools instead of doing everything in one tool?
**Answer:** Each tool solves a distinct layer of the DevOps lifecycle cleanly (separation of concerns):
- **Terraform** handles *infrastructure provisioning* (creating VMs, VNets, NICs, Public IPs, NSGs) declaratively and tracks resource state.
- **Ansible** handles *configuration management* (installing packages, rendering templates, managing services) idempotently over SSH once VMs exist.
- **Nagios Core + NRPE** handles *continuous runtime monitoring* (polling HTTP, SSH, PING, CPU load, and disk usage) after deployment.

### Q3. What is the primary innovation of this project?
**Answer:** **Dynamic IP Injection (Zero-Copy-Paste Automation).** Instead of provisioning VMs and manually copying their IPs into Ansible inventories and Nagios configs, Terraform uses `templatefile()` and `local_file` to write `ansible/inventory/hosts.ini` directly from Azure's live VM IP outputs. Ansible then reads `private_ip` from that inventory to automatically register the Application VM in Nagios and authorize the Monitoring VM inside NRPE.

### Q4. What is Terraform State (`.tfstate`), and why should it never be committed to Git?
**Answer:** Terraform state (`terraform.tfstate`) maps your `.tf` configuration to real resource IDs and attributes in Azure. It enables Terraform to compute diffs (`plan`), update resources in place, and cleanly `destroy` them. Because `.tfstate` contains sensitive infrastructure metadata and resource IDs, it is listed in `.gitignore` and never committed to Git.

### Q5. Explain Azure Resource Group, Virtual Network (VNet), Subnet, and NSG.
**Answer:**
- **Resource Group:** A logical container holding all Azure resources for the project so they can be managed and deleted together.
- **Virtual Network (VNet):** An isolated private software-defined network (`10.33.0.0/16`) in Azure.
- **Subnet:** A smaller IP range (`10.33.1.0/24`) inside the VNet where both VM NICs reside.
- **Network Security Group (NSG):** A stateful Layer-3/4 firewall attached to each NIC that filters inbound and outbound traffic using prioritized Allow/Deny rules.

### Q6. Why do the VMs have both Public and Private IP addresses?
**Answer:**
- **Public IPs** allow the administrator (from `admin_source_cidr`) to SSH into both VMs, run Ansible from the workstation, and view the Nginx page and Nagios dashboard in a browser.
- **Private IPs** keep internal monitoring traffic (PING, SSH, HTTP, and NRPE port `5666`) inside the Azure VNet, reducing latency and avoiding public internet exposure for NRPE.

### Q7. How do `local_file` and `templatefile()` work together in Terraform?
**Answer:** `templatefile("${path.module}/hosts.tftpl", { ... })` reads the `.tftpl` template and substitutes `${variable}` placeholders with actual IP addresses returned by the Azure VM resources. The `local_file` resource then writes that rendered string to `ansible/inventory/hosts.ini` only after both VMs exist (`depends_on`).

### Q8. What is the difference between `${variable}` in `.tftpl` and `{{ variable }}` in `.j2`?
**Answer:** Terraform templates (`.tftpl`) use HCL interpolation syntax (`${...}`) evaluated during `terraform apply`. Ansible templates (`.j2`) use Jinja2 syntax (`{{ ... }}`) evaluated on the Ansible control node when running `ansible-playbook`. Mixing them causes template parsing errors.

### Q9. What is an Ansible Inventory and how is ours structured?
**Answer:** An Ansible inventory defines managed hosts and groups. Our generated `hosts.ini` has two groups: `[webserver]` (the Application VM) and `[monitoring]` (the Monitoring VM). Each entry specifies the public IP for SSH, `ansible_user`, `ansible_ssh_private_key_file`, and a custom host variable `private_ip`.

### Q10. Why is Ansible called "agentless," and how does it connect to Azure VMs?
**Answer:** Ansible does not require a permanently running background daemon on target servers. It connects from the control node over standard **SSH (port 22)** using Python on the target Ubuntu nodes, pushes temporary modules, executes tasks, and disconnects.

### Q11. What is Idempotency in Ansible, and why does it matter?
**Answer:** Idempotency means running the same playbook multiple times produces the exact same end state without breaking configuration or repeating unnecessary changes. For example, `apt: state=present` or `template:` only reports `changed` when the package isn't installed or the file content differs.

### Q12. What is the role of Ansible Handlers?
**Answer:** Handlers are special tasks (such as `Restart nginx` or `Restart nagios-nrpe-server`) that run **only when notified** by a task whose state actually changed, avoiding unnecessary service restarts on subsequent playbook runs.

### Q13. How does `configure_nagios.yml` prevent breaking a working Nagios server?
**Answer:** Before restarting `nagios4`, the playbook runs `/usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg` inside a `block`/`rescue` check. If Nagios reports any configuration errors, the playbook fails immediately **without restarting** the running Nagios daemon.

### Q14. What is Nginx, and what does an HTTP 200 status code mean?
**Answer:** Nginx is a lightweight, high-performance open-source web server. On the Application VM, it serves our custom HTML status page on TCP port `80`. An **HTTP 200 OK** status code confirms the server is running and successfully returned the requested page to the client or Nagios `check_http` plugin.

### Q15. What is NRPE and why does it listen on TCP port 5666?
**Answer:** **NRPE (Nagios Remote Plugin Executor)** is a monitoring agent running on the Application VM (`nagios-nrpe-server`). Because network checks like `check_http` cannot directly inspect internal OS metrics like CPU load or `/` disk usage over the network, Nagios sends `check_nrpe` requests over TCP port `5666` to NRPE, which executes local plugins (`check_load`, `check_disk`) and returns the result.

### Q16. How is NRPE secured in this project?
**Answer:** Defense in depth at two layers:
1. **Azure NSG layer:** `Allow-NRPE-From-Monitor` (priority 140) allows TCP `5666` strictly from `<monitor_private_ip>/32`, while `Deny-NRPE-All-Other` (priority 4000) blocks TCP `5666` from all other sources (`*`).
2. **Application layer:** `/etc/nagios/nrpe.cfg` sets `allowed_hosts=127.0.0.1,::1,<monitor_private_ip>`, so NRPE itself rejects connections from any unauthorized host.

### Q17. Differentiate between Nagios Host Definitions and Service Definitions.
**Answer:**
- A **Host Definition** (`define host`) represents the server itself (`int333-app-vm`), its IP address (`private_ip`), and host reachability check (`check_ping`).
- A **Service Definition** (`define service`) represents an individual resource or application running on that host—here: `PING`, `SSH`, `HTTP`, `CPU Load`, and `Root Disk Usage`.

### Q18. Explain the four Nagios monitoring states: OK, WARNING, CRITICAL, and UNKNOWN.
**Answer:**
- **OK (0):** The service is operating normally within thresholds.
- **WARNING (1):** A soft threshold was crossed (e.g., `< 20%` root disk free or elevated CPU load), signaling early attention.
- **CRITICAL (2):** A critical threshold was breached (e.g., `< 10%` disk free) or the service is down (e.g., Nginx stopped -> HTTP connection refused).
- **UNKNOWN (3):** Invalid plugin syntax, missing command, or NRPE communication failure prevented determining the status.

### Q19. Walk through the failure simulation and recovery test (TC-09 and TC-10).
**Answer:** When we stop Nginx (`sudo systemctl stop nginx`) on the Application VM, Nagios's next `check_http` probe receives `Connection refused`. After `max_check_attempts` (`2` attempts at 1-minute intervals), the HTTP service transitions from `SOFT` to `HARD CRITICAL` on the dashboard. When we run `sudo systemctl start nginx`, the next `check_http` succeeds with HTTP `200 OK` and Nagios restores the service state to `OK`.

### Q20. Why does our project use `check_nrpe_int333` without `-a $ARG2$`?
**Answer:** Ubuntu's `nagios-nrpe-plugin` package ships `/etc/nagios-plugins/config/check_nrpe.cfg` with `check_nrpe` expecting `-a $ARG2$` (which requires `dont_blame_nrpe=1` or an argument list). Defining `check_nrpe_int333` cleanly as `/usr/lib/nagios/plugins/check_nrpe -H $HOSTADDRESS$ -c $ARG1$` avoids command-name collisions and works securely with `dont_blame_nrpe=0` (no arbitrary remote arguments).

### Q21. Why did we enforce `admin_source_cidr != "0.0.0.0/0"` and `allow_public_http = false` by default?
**Answer:** Following the **principle of least privilege**, exposing SSH (`22`) or the Nagios dashboard (`80` on the monitoring VM) to `0.0.0.0/0` invites brute-force and automated scanning attacks. Restricting management ports to the student's `/32` public IP protects the VMs while keeping `allow_public_http` toggleable for live demos.

### Q22. How do you control cloud costs on an Azure for Students subscription?
**Answer:**
1. Use small VM SKUs (`Standard_B1s`) and `Standard_LRS` OS disks instead of Premium SSDs.
2. Deploy only the 2 required VMs—no load balancers, managed databases, or Key Vaults.
3. Review `terraform plan` before every `apply`, and run `./scripts/destroy.sh` (`terraform destroy`) immediately after testing/demonstration so hourly VM and Public IP charges stop.
