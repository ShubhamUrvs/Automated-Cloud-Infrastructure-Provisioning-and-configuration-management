# ==============================================================================
# End-to-End Orchestration Script (Windows PowerShell + Docker/WSL Ansible)
# ==============================================================================
# Runs preflight checks, creates a Terraform plan, pauses for explicit human
# approval before creating billable Azure resources, verifies hosts.ini, waits
# for SSH readiness, runs Ansible playbooks inside Docker/WSL, and validates Nagios.

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$TfDir = Join-Path $RepoRoot "terraform"
$InventoryFile = Join-Path $RepoRoot "ansible\inventory\hosts.ini"
$PlanFile = Join-Path $TfDir "tfplan"
$RunAnsible = Join-Path $PSScriptRoot "run-ansible.ps1"

& (Join-Path $PSScriptRoot "preflight.ps1")

$subId = az account show --query id -o tsv
if (-not $env:ARM_SUBSCRIPTION_ID) {
    $env:ARM_SUBSCRIPTION_ID = $subId
}

Push-Location $TfDir
try {
    Write-Host "`n=== Generating Terraform execution plan ===" -ForegroundColor Cyan
    terraform plan -input=false -out="$PlanFile"
    if ($LASTEXITCODE -ne 0) { throw "terraform plan failed." }

    Write-Host "`n========================================================================" -ForegroundColor Yellow
    Write-Host "COST & RESOURCE WARNING:" -ForegroundColor Yellow
    Write-Host "Applying this plan creates billable Azure resources (2 VMs, 2 Public IPs," -ForegroundColor Yellow
    Write-Host "VNet, Subnet, NICs, and NSGs) in your Azure subscription." -ForegroundColor Yellow
    Write-Host "========================================================================" -ForegroundColor Yellow
    $approve = Read-Host "Review the plan above. Type 'yes' to run terraform apply (anything else aborts)"
    if ($approve -ne "yes") {
        Write-Host "Deployment aborted by user. No Azure resources were created or changed." -ForegroundColor Yellow
        exit 0
    }

    Write-Host "`n=== Applying Terraform plan ===" -ForegroundColor Cyan
    terraform apply -input=false "$PlanFile"
    if ($LASTEXITCODE -ne 0) { throw "terraform apply failed." }

    $appIp = terraform output -raw app_vm_public_ip
    $monIp = terraform output -raw monitor_vm_public_ip
} finally {
    if (Test-Path $PlanFile) { Remove-Item $PlanFile -Force }
    Pop-Location
}

Write-Host "`n=== Verifying generated Ansible inventory ===" -ForegroundColor Cyan
if (-not (Test-Path $InventoryFile)) {
    throw "Expected inventory not found at $InventoryFile"
}
$invContent = Get-Content $InventoryFile -Raw
if ($invContent -notmatch "\[webserver\]" -or $invContent -notmatch "\[monitoring\]") {
    throw "$InventoryFile is missing [webserver] or [monitoring] groups."
}
Write-Host $invContent

if (-not $env:NAGIOS_ADMIN_PASSWORD) {
    $secPass = Read-Host "Enter password for Nagios web user 'nagiosadmin' (min 8 chars)" -AsSecureString
    $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secPass)
    try {
        $plainPass = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
    } finally {
        [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
    if ($plainPass.Length -lt 8) {
        throw "NAGIOS_ADMIN_PASSWORD must be at least 8 characters."
    }
    $env:NAGIOS_ADMIN_PASSWORD = $plainPass
}

Write-Host "`n=== Waiting for SSH readiness on both Azure VMs ===" -ForegroundColor Cyan
foreach ($ip in @($appIp, $monIp)) {
    Write-Host "  Waiting for TCP 22 on $ip..."
    $ready = $false
    for ($attempt = 1; $attempt -le 30; $attempt++) {
        $probe = Test-NetConnection -ComputerName $ip -Port 22 -WarningAction SilentlyContinue
        if ($probe.TcpTestSucceeded) {
            Write-Host "  [OK] ${ip}:22 is reachable (attempt $attempt)" -ForegroundColor Green
            $ready = $true
            break
        }
        Start-Sleep -Seconds 10
    }
    if (-not $ready) {
        throw "Timed out waiting for SSH on ${ip}:22. Check admin_source_cidr in NSG."
    }
}

Write-Host "`n=== Running Ansible syntax check, ping, and site.yml ===" -ForegroundColor Cyan
& $RunAnsible -BashCommand "ansible-playbook --syntax-check -i inventory/hosts.ini playbooks/site.yml && ansible all -i inventory/hosts.ini -m ping && ansible-playbook -i inventory/hosts.ini playbooks/site.yml"

Write-Host "`n=== Validating Nagios service and configuration ===" -ForegroundColor Cyan
& $RunAnsible -BashCommand "ansible monitoring -i inventory/hosts.ini -b -m ansible.builtin.command -a '/usr/sbin/nagios4 -v /etc/nagios4/nagios.cfg' && ansible monitoring -i inventory/hosts.ini -b -m ansible.builtin.command -a 'systemctl is-active nagios4 apache2'"

Push-Location $TfDir
try {
    Write-Host "`n========================================================================" -ForegroundColor Green
    Write-Host "DEPLOYMENT COMPLETE" -ForegroundColor Green
    Write-Host "========================================================================" -ForegroundColor Green
    Write-Host "Application Website URL : $(terraform output -raw application_url)"
    Write-Host "Nagios Dashboard URL    : $(terraform output -raw nagios_dashboard_url)"
    Write-Host "Nagios Username         : nagiosadmin"
} finally {
    Pop-Location
}
