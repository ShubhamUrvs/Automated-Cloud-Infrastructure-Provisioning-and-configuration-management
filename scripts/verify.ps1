# ==============================================================================
# Post-Deployment Verification Script (Windows PowerShell + Docker/WSL Ansible)
# ==============================================================================

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$TfDir = Join-Path $RepoRoot "terraform"
$InventoryFile = Join-Path $RepoRoot "ansible\inventory\hosts.ini"
$RunAnsible = Join-Path $PSScriptRoot "run-ansible.ps1"

if (-not (Test-Path $InventoryFile)) {
    throw "Inventory file not found at $InventoryFile. Run deploy.ps1 first."
}

Push-Location $TfDir
try {
    $appPrivIp = terraform output -raw app_vm_private_ip
    $appUrl = terraform output -raw application_url
    $nagiosUrl = terraform output -raw nagios_dashboard_url
} finally {
    Pop-Location
}

Write-Host "=== Verifying Ansible, Nginx, NRPE, and Nagios ===" -ForegroundColor Cyan
$verifyCmd = @(
    "ansible all -i inventory/hosts.ini -m ping",
    "ansible webserver -i inventory/hosts.ini -b -m ansible.builtin.command -a 'systemctl is-active nginx nagios-nrpe-server'",
    "ansible webserver -i inventory/hosts.ini -m ansible.builtin.uri -a 'url=http://127.0.0.1/ status_code=200'",
    "ansible monitoring -i inventory/hosts.ini -b -m ansible.builtin.command -a '/usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg'",
    "ansible monitoring -i inventory/hosts.ini -b -m ansible.builtin.command -a 'systemctl is-active nagios4 apache2'",
    "ansible monitoring -i inventory/hosts.ini -b -m ansible.builtin.command -a '/usr/lib/nagios/plugins/check_nrpe -H $appPrivIp -c check_load'",
    "ansible monitoring -i inventory/hosts.ini -b -m ansible.builtin.command -a '/usr/lib/nagios/plugins/check_nrpe -H $appPrivIp -c check_root'"
) -join " && "

& $RunAnsible -BashCommand $verifyCmd

Write-Host "`nVerification complete." -ForegroundColor Green
Write-Host "Application URL      : $appUrl"
Write-Host "Nagios Dashboard URL : $nagiosUrl"
