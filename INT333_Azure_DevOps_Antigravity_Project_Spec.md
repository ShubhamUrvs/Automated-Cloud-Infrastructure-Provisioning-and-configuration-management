# INT333 Project Build Specification

## Automated Azure Infrastructure Provisioning, Configuration Management and Monitoring with Terraform, Ansible and Nagios

**Purpose:** Give this complete specification to Antigravity CLI as the
implementation brief for building the INT333 project.

**Target cloud:** Microsoft Azure (Azure for Students subscription)\
**Infrastructure:** Two Ubuntu Linux virtual machines\
**Automation:** Terraform + Ansible\
**Monitoring:** Nagios Core + NRPE\
**Primary innovation:** Automatically inject live Azure VM IP addresses
into Ansible inventory and Nagios host configuration without manual
copy/paste.

------------------------------------------------------------------------

# 1. Instructions to the coding agent

Act as a senior DevOps engineer. Build a complete, working,
well-documented student project that implements the requirements below.

1.  First inspect the current working directory. If it contains an
    existing project, understand it and preserve useful work. Do not
    delete or overwrite user files without explaining the change.
2.  Create the project in the current directory using the repository
    structure in this document.
3.  Implement real, executable Terraform and Ansible files---not
    pseudocode or illustrative fragments.
4.  Prefer secure, cost-conscious Azure resources suitable for an Azure
    for Students subscription.
5.  Do not ask the user to paste Azure passwords, client secrets,
    private SSH keys, subscription secrets, or access tokens into source
    files, chat, or Git.
6.  Authenticate to Azure using Azure CLI login (`az login`) and
    Terraform's AzureRM provider using the Azure CLI authentication
    flow. Do not hardcode credentials.
7.  Do not run `terraform apply`, create billable cloud resources,
    change Azure resources, or destroy resources without showing the
    plan and obtaining the user's explicit approval first.
8.  Do not run `terraform destroy` unless the user explicitly requests
    it and confirms after seeing what will be deleted.
9.  Build scripts that make the sequence reproducible: validate
    Terraform, provision after approval, generate inventory, wait for
    SSH readiness, run Ansible, validate Nagios, and report results.
10. Test all syntax and local checks that can be performed without
    creating cloud resources. Clearly distinguish checks actually run
    from checks that still require Azure deployment.
11. Never claim a test passed unless it was actually executed and its
    result was observed.
12. Add comments and beginner-friendly documentation explaining each
    file, command, and major decision.

If a required value is missing, use a safe variable with a clear example
in `terraform.tfvars.example` and explain how the user supplies it. Do
not invent subscription IDs, public IPs, SSH key paths, or Azure
resource IDs.

# 2. Project problem and objectives

Traditional cloud operations often require administrators to create VMs,
copy their IP addresses, manually edit configuration-management
inventories, install software, and register hosts in monitoring
configuration. This causes manual errors, configuration drift, delays,
and unmonitored infrastructure.

Build a pipeline that:

-   Provisions one application VM and one monitoring VM in Azure using
    Terraform.
-   Creates the required Azure virtual network, subnet, public IPs,
    network interfaces, and Network Security Groups (NSGs).
-   Uses Terraform `local_file` and `templatefile()` to generate Ansible
    inventory from the actual Azure VM public/private IP attributes.
-   Uses Ansible over SSH to configure both Ubuntu VMs.
-   Installs Nginx and a custom HTML status page on the application VM.
-   Installs and configures NRPE on the application VM.
-   Installs and configures Nagios Core and its required plugins on the
    monitoring VM.
-   Dynamically registers the application VM in Nagios using its private
    IP.
-   Monitors host reachability, SSH, HTTP, CPU load, and root disk
    usage.
-   Verifies failure detection by stopping Nginx and observing the HTTP
    check become CRITICAL, then restores Nginx and observes recovery.

# 3. Architecture

Create this architecture:

``` text
Developer workstation (Windows / WSL / Ubuntu)
|
|-- Azure CLI: az login
|-- Terraform: AzureRM provider
|-- Ansible control node
|
|  Terraform provisions Azure resources
|  Terraform local_file generates inventory using live VM IPs
|  Ansible connects to VMs over SSH
|
+----------------------- Azure Subscription -----------------------+
|                                                                    |
|  Resource Group                                                    |
|    |                                                               |
|    +-- Virtual Network                                             |
|    |     +-- Subnet                                                 |
|    |                                                               |
|    +-- Application VM (Ubuntu LTS)                                  |
|    |     +-- Nginx web server (TCP 80)                              |
|    |     +-- NRPE agent (TCP 5666)                                  |
|    |     +-- check_load and check_disk plugins                      |
|    |                                                               |
|    +-- Monitoring VM (Ubuntu LTS)                                   |
|          +-- Nagios Core                                            |
|          +-- Nagios plugins                                         |
|          +-- check_nrpe plugin                                      |
|          +-- Nagios web interface                                   |
|                                                                    |
+--------------------------------------------------------------------+

Nagios Monitoring VM -- NRPE/TCP 5666 --> Application VM
Nagios Monitoring VM -- HTTP/TCP 80 --> Application VM
Nagios Monitoring VM -- SSH/TCP 22 --> Application VM (availability check)
User browser -- HTTP/TCP 80 --> Application VM website
User browser -- HTTP/TCP 80 --> Monitoring VM Nagios dashboard
```

The two VMs must be in the same VNet/subnet or in correctly routed
subnets. Use private IPs for internal monitoring traffic. Use public IPs
for administrator SSH access and browser demonstration, with inbound
access restricted as described below.

# 4. Technology responsibilities

  -----------------------------------------------------------------------
  Technology                          Responsibility
  ----------------------------------- -----------------------------------
  Azure                               Cloud platform hosting the virtual
                                      machines and network

  Azure Virtual Network               Private network for the VMs

  Azure NSG                           Firewall rules controlling
                                      inbound/outbound traffic

  Terraform                           Declaratively creates Azure
                                      infrastructure

  Terraform `local_file`              Writes the generated Ansible
                                      inventory locally

  Terraform `templatefile()`          Renders the inventory template with
                                      live IP values

  Ansible                             Configures the VMs over SSH

  Nginx                               Hosts the demonstration website

  NRPE                                Executes remote monitoring checks
                                      on the application VM

  Nagios Core                         Monitors hosts and services and
                                      presents dashboard status
  -----------------------------------------------------------------------

Do not introduce AWS resources or AWS-specific provider configuration.
This is an Azure implementation.

# 5. Azure infrastructure requirements

Use the Terraform AzureRM provider. Use a current stable provider
version and pin a compatible version constraint. Use an Ubuntu LTS image
supported in the selected Azure region; make the publisher, offer, SKU,
and version configurable or use a documented, verified image reference.

Create:

1.  Resource Group.
2.  Virtual Network.
3.  Subnet.
4.  Network Security Group for the application VM.
5.  Network Security Group for the monitoring VM.
6.  Public IP for the application VM.
7.  Public IP for the monitoring VM.
8.  Network interfaces.
9.  Application Linux VM.
10. Monitoring Linux VM.
11. Associate each NIC with the correct NSG.

Use a small, subscription-eligible VM size. Do not assume a particular
size is free or available. Make VM size and region configurable, and
document that Azure for Students quotas, regional availability, and
current pricing must be checked in the Azure portal before deployment.

Use SSH public-key authentication. Terraform should accept the SSH
public key path or public key content through variables. Do not put a
private key into Terraform configuration or Git.

## 5.1 Network security rules

Implement least-privilege rules:

### Application VM NSG

-   TCP 22 (SSH): allow only from the administrator's public IP/CIDR
    supplied by the user.
-   TCP 80 (HTTP): allow from the internet only if the user enables
    public website demonstration; make this configurable.
-   TCP 5666 (NRPE): allow only from the monitoring VM's private IP or a
    narrowly scoped monitoring subnet.
-   Do not expose NRPE port 5666 to `0.0.0.0/0`.

### Monitoring VM NSG

-   TCP 22 (SSH): allow only from the administrator's public IP/CIDR
    supplied by the user.
-   TCP 80 (Nagios web interface): allow only from the administrator's
    public IP/CIDR. Do not expose the dashboard publicly by default.
-   Allow required outbound traffic for package installation and
    monitoring.
-   Do not open unnecessary ports.

If the user's administrator IP changes, explain how to update the
variable and run `terraform apply`.

# 6. Terraform implementation

Create a `terraform/` directory containing at least:

``` text
terraform/
  versions.tf
  provider.tf
  variables.tf
  main.tf
  networking.tf
  security.tf
  compute.tf
  outputs.tf
  hosts.tftpl
  terraform.tfvars.example
  .gitignore
```

You may split files differently if the resulting project is clear and
modular.

Requirements:

-   Configure `hashicorp/azurerm` and `hashicorp/local`.
-   Use `features {}` in the AzureRM provider configuration.
-   Authenticate through Azure CLI after `az login`; do not hardcode
    secrets.
-   Define variables for subscription ID if needed by the provider,
    region, resource group name, VM size, admin username, SSH public
    key, admin source CIDR, VNet/subnet CIDRs, and optional public HTTP
    access.
-   Add validation for important variables where practical.
-   Use resource names that clearly distinguish app and monitoring
    resources.
-   Add tags such as project, environment, and owner where appropriate.
-   Export the public and private IPs of both VMs as Terraform outputs.
-   Ensure the generated inventory is written to
    `ansible/inventory/hosts.ini` relative to the repository root, not
    to an unpredictable working directory.
-   Use Terraform dependencies/expressions so the generated inventory is
    created only after the VMs and their IP attributes are known.

## 6.1 Dynamic IP bridge (core innovation)

Create `terraform/hosts.tftpl` similar to:

``` ini
[webserver]
${app_public_ip} ansible_user=${admin_username} ansible_ssh_private_key_file=${private_key_path} private_ip=${app_private_ip}

[monitoring]
${monitor_public_ip} ansible_user=${admin_username} ansible_ssh_private_key_file=${private_key_path} private_ip=${monitor_private_ip}
```

Use Terraform `local_file` with `templatefile()` to render the template
using the actual VM attributes:

-   Application public IP
-   Application private IP
-   Monitoring public IP
-   Monitoring private IP
-   Admin username
-   SSH private-key path (path only; never the key contents)

The exact implementation must use valid HCL and safe path handling.
Ensure the output directory exists before writing the file (create it in
the repository or use a documented setup script). Do not use placeholder
IPs in the generated inventory.

The generated `hosts.ini` must be Git-ignored if it contains live
infrastructure details. Provide `hosts.example.ini` only if useful, with
placeholders and no secrets.

Important distinction: - Terraform uses `${variable}` syntax inside
`.tftpl`. - Ansible/Jinja2 uses `{{ variable }}` syntax inside `.j2`. -
Do not mix the two template syntaxes.

# 7. Ansible implementation

Create:

``` text
ansible/
  ansible.cfg
  inventory/
    .gitkeep
  playbooks/
    site.yml
    deploy_web.yml
    configure_nrpe.yml
    install_nagios.yml
    configure_nagios.yml
  templates/
    index.html.j2
    nrpe_local.cfg.j2
    web_host.cfg.j2
    nagios_command.cfg.j2
  files/
  group_vars/
    all.yml
```

Use `hosts.ini` generated by Terraform. Configure SSH connection options
in `ansible.cfg` where useful. Use `become: true` for privileged
package/service/configuration tasks. Use fully qualified Ansible
collection module names where practical, and document any required
collections.

## 7.1 Application server playbooks

On `[webserver]`:

-   Wait for SSH readiness before configuration.
-   Update apt package metadata.
-   Install Nginx.
-   Deploy a custom `index.html` using a Jinja2 template.
-   Ensure Nginx is enabled and running.
-   Install NRPE server and Nagios plugins using Ubuntu packages where
    available.
-   Configure NRPE to allow localhost and the monitoring VM's private
    IP.
-   Configure only required NRPE commands, including CPU load and root
    disk usage.
-   Ensure the NRPE daemon is enabled and running.
-   Validate configuration and test the local NRPE plugin commands.
-   Add a handler to restart Nginx when the website changes.
-   Add a handler to restart NRPE when its configuration changes.

Do not assume plugin paths without checking the installed Ubuntu package
paths. Detect or document the actual paths and use the same paths
consistently in NRPE and Nagios command definitions.

Example NRPE checks to implement: - `check_load` - `check_root` or
`check_disk` for `/`

Use sensible warning and critical thresholds and document them.

## 7.2 Monitoring server playbooks

On `[monitoring]`:

-   Install Nagios Core and required dependencies.
-   Install Nagios plugins.
-   Install/configure the `check_nrpe` plugin on the monitoring node.
-   Configure Nagios web access with authentication.
-   Create the Nagios host definition for the application VM.
-   Create service definitions for PING, SSH, HTTP, CPU load, and root
    disk usage.
-   Render the host configuration with the application's private IP from
    inventory.
-   Ensure the configuration file is included by `nagios.cfg`.
-   Validate the configuration before restarting/reloading Nagios.
-   Enable and start the appropriate Nagios and web-server services.

Choose one installation method and implement it completely: - Prefer
Ubuntu packages if the selected Ubuntu release provides a suitable,
working Nagios Core package. - Otherwise install Nagios Core from its
official source release using a reproducible Ansible task sequence,
pinned version, dependencies, service unit, and web configuration.

Do not mix package-installation and source-installation paths. Document
the actual service name, binary path, config path, and dashboard URL
that the chosen method uses.

## 7.3 Nagios service checks

Configure the following checks:

1.  Host PING: verifies network reachability.
2.  SSH: verifies TCP port 22 is reachable.
3.  HTTP: verifies the app responds successfully on port 80.
4.  CPU load: executes NRPE `check_load`.
5.  Root disk: executes NRPE disk check for `/`.

Define the `check_nrpe` command in Nagios with the correct plugin path
and arguments. Define all referenced commands and service templates.
Ensure host and service names match exactly.

For HTTP, use an appropriate check command and ensure the app server's
NSG permits the monitoring server to reach TCP 80. For CPU and disk,
ensure NRPE permits the monitoring server's private IP and the NSG
allows TCP 5666 only from that source.

# 8. Orchestration and one-command workflow

Create a root-level `Makefile` or shell scripts suitable for the user's
operating system. Provide both: - A recommended Linux/WSL workflow using
Bash. - PowerShell guidance if the user is running native Windows.

Suggested scripts:

``` text
scripts/
  preflight.sh
  deploy.sh
  destroy.sh
  verify.sh
```

The deployment workflow should:

1.  Check required tools: Azure CLI, Terraform, Ansible, SSH client.
2.  Check Azure login with `az account show`.
3.  Display the selected subscription and region.
4.  Run `terraform fmt -check`.
5.  Run `terraform init`.
6.  Run `terraform validate`.
7.  Run `terraform plan`.
8.  Stop and ask the user to review/approve before `terraform apply`.
9.  Run `terraform apply` only after explicit approval.
10. Wait until both VMs accept SSH connections.
11. Verify the generated `ansible/inventory/hosts.ini` exists and
    contains both host groups.
12. Run Ansible connectivity test.
13. Run Ansible syntax checks.
14. Execute `ansible-playbook playbooks/site.yml`.
15. Verify Nagios configuration and service status.
16. Print the application URL and Nagios dashboard URL from Terraform
    outputs.
17. Print useful troubleshooting commands.

Do not silently apply or destroy resources. Do not put interactive
approval behind a flag that defaults to yes.

# 9. Testing and acceptance criteria

Create a `docs/TEST_PLAN.md` with the following test cases and actual
expected outcomes.

  ------------------------------------------------------------------------
  ID                      Test                     Expected result
  ----------------------- ------------------------ -----------------------
  TC-01                   `terraform fmt -check`   Formatting and
                          and `terraform validate` configuration
                                                   validation succeed

  TC-02                   `terraform plan`         Plan shows intended
                                                   Azure resources without
                                                   unexpected deletions

  TC-03                   `terraform apply` and    `hosts.ini` contains
                          inspect generated        actual public/private
                          inventory                IPs for both VMs

  TC-04                   `ansible all -m ping`    Both managed nodes
                                                   return `pong`

  TC-05                   Run Ansible playbooks    Second run has no
                          twice                    unnecessary changes;
                                                   explain any legitimate
                                                   changes

  TC-06                   Browse app public IP     Custom Nginx website
                                                   responds with HTTP 200

  TC-07                   Nagios configuration     Nagios reports zero
                          validation               configuration errors

  TC-08                   Nagios normal operation  PING, SSH, HTTP, CPU
                                                   and disk checks become
                                                   OK

  TC-09                   Stop Nginx on            HTTP service becomes
                          application VM           CRITICAL after the
                                                   configured check/retry
                                                   interval

  TC-10                   Start Nginx again        HTTP service returns to
                                                   OK after a successful
                                                   check

  TC-11                   Verify NRPE restrictions NRPE port is not
                                                   publicly exposed; only
                                                   monitoring VM can reach
                                                   it

  TC-12                   Cleanup                  `terraform destroy`
                                                   removes project
                                                   resources only after
                                                   explicit user
                                                   confirmation
  ------------------------------------------------------------------------

Do not pre-fill results as PASS. Create a results table for the user to
fill in after running the tests. If the agent actually executes a test,
record the real observed result and command.

# 10. Error handling and reliability

-   Use Ansible handlers for service restarts only when configuration
    changes.
-   Use Ansible `block`/`rescue` where meaningful, but do not hide
    errors or report success after a failed recovery.
-   Fail early if Azure login, Terraform validation, SSH connectivity,
    or Nagios configuration validation fails.
-   Use clear error messages and troubleshooting instructions.
-   Ensure Nagios is not restarted if `nagios -v` reports configuration
    errors.
-   Ensure generated inventory is not used before Terraform has created
    it.
-   Avoid `shell`/`command` when a reliable Ansible module exists.
-   Keep playbooks idempotent.
-   Use `wait_for` or a suitable readiness check after VM creation.
-   Document Azure boot/SSH delays and package repository failures.

# 11. Repository, security and documentation

Create:

``` text
project-int333/
  terraform/
  ansible/
  scripts/
  docs/
    ARCHITECTURE.md
    IMPLEMENTATION_GUIDE.md
    TEST_PLAN.md
    TROUBLESHOOTING.md
    VIVA_QUESTIONS.md
  screenshots/
    .gitkeep
  report/
    .gitkeep
  README.md
  .gitignore
```

`.gitignore` must exclude at least: - `.terraform/` - `*.tfstate` -
`*.tfstate.*` - `*.tfplan` - `terraform.tfvars` - generated
`ansible/inventory/hosts.ini` - private keys and common key file
extensions - Ansible retry files - local secrets and environment files

Never commit: - Azure credentials or access tokens - SSH private keys -
Terraform state - real passwords - secret files

README must explain: - Project overview and problem statement. -
Architecture and data flow. - Azure resources created. - Prerequisites
and supported operating system. - Azure login and subscription
selection. - SSH key creation and configuration. - How to configure
variables. - How to run Terraform safely. - How to run Ansible. - How to
access the app and Nagios dashboard. - How to test service failure and
recovery. - How to destroy resources safely. - Cost and security
warnings.

Include beginner-friendly explanations of: - Resource Group, VNet,
subnet, VM, public/private IP, NSG. - Terraform provider, resource,
variable, output, state, `local_file`, `templatefile`. - Ansible
inventory, playbook, task, module, handler, template, idempotency. -
Nginx, Nagios host/service checks, NRPE, monitoring states.

# 12. Screenshots and final demonstration

Create a screenshot checklist in the README. The user should capture
their own actual environment screenshots for:

1.  Azure Resource Group and resources.
2.  Two running Azure VMs.
3.  Terraform apply output.
4.  Generated `hosts.ini` with IPs (mask public IPs in public reports if
    desired).
5.  Ansible ping success.
6.  Ansible playbook recap.
7.  Custom Nginx website.
8.  NRPE configuration showing allowed monitoring host.
9.  Nagios dashboard with healthy checks.
10. HTTP CRITICAL state after stopping Nginx.
11. HTTP OK state after restarting Nginx.

Do not generate fake screenshots or claim that cloud resources exist
before deployment.

# 13. Viva preparation

Create at least 20 question-and-answer pairs covering: - Why Azure is
used. - Why Terraform, Ansible, and Nagios are separate. - Terraform
state. - Azure Resource Group, VNet, subnet and NSG. - Public versus
private IP. - Dynamic IP injection. - `local_file` and `templatefile`. -
Ansible inventory and playbooks. - SSH and agentless architecture. -
Idempotency. - Nginx and HTTP 200. - NRPE and TCP 5666. - Nagios host
and service definitions. - OK, WARNING, CRITICAL and UNKNOWN. - Failure
simulation and recovery. - Security and cost management.

Answers must be technically accurate and understandable to a B.Tech CSE
student.

# 14. Important constraints and implementation notes

-   This project is being adapted from an AWS-oriented synopsis to
    Azure. Use Azure throughout the code and documentation. Mention in
    the report that Azure is the selected cloud implementation platform
    in place of AWS, subject to faculty approval.
-   The key innovation is still Terraform-generated live IP inventory
    and dynamic Nagios host registration.
-   Terraform creates the infrastructure and local inventory file;
    Ansible configures the software and renders the Nagios Jinja2
    configuration. Keep these responsibilities distinct.
-   `terraform apply` alone does not run Ansible unless explicitly
    orchestrated. Implement and document the orchestration script.
-   Do not promise "100% automation" until the complete approved
    deployment workflow has been tested end-to-end.
-   Azure for Students subscriptions have quotas, region restrictions,
    and changing credit/eligibility rules. Verify availability and
    estimated costs before deployment.
-   Avoid unnecessary premium services, managed databases, load
    balancers, or additional VMs.
-   The basic deliverable must use exactly two Linux VMs unless the user
    explicitly approves a change.
-   Do not add Azure Key Vault as a required component. It is optional
    and outside the minimum scope.
-   Use safe defaults and least-privilege network access.

# 15. Definition of done

The project is complete when:

1.  All source files and documentation exist in the repository.
2.  Terraform formatting and validation pass.
3.  Terraform plan is reviewed and approved by the user.
4.  Azure has exactly the intended two VMs and required networking
    resources.
5.  Terraform automatically generates the Ansible inventory with actual
    VM IPs.
6.  Ansible connects to both VMs and configures them successfully.
7.  Nginx serves the custom page.
8.  NRPE is reachable only from the monitoring VM.
9.  Nagios registers the application host using its private IP.
10. Nagios monitors PING, SSH, HTTP, CPU load, and root disk usage.
11. Stopping Nginx causes an HTTP CRITICAL alert and restarting it
    restores OK.
12. The README, test plan, architecture document, troubleshooting guide,
    and viva questions are complete.
13. The user is shown how to clean up the Azure resources safely.

# 16. First response expected from the agent

Before creating or deploying resources, respond with:

-   A short summary of the planned architecture.
-   The tools and versions detected on the machine.
-   The files/directories you plan to create or modify.
-   Any missing user inputs (especially Azure region, admin username,
    SSH public key path, and administrator public IP/CIDR).
-   A warning about potential Azure student-credit consumption.
-   A clear statement that no Azure resources will be created until the
    user reviews and approves the Terraform plan.

Then implement the local project files and run safe local validation
checks. Pause before any billable or destructive cloud action.
