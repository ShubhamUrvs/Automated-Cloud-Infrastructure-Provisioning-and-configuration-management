# ==============================================================================
# Preflight Check Script (Windows PowerShell + Docker/WSL Ansible)
# ==============================================================================
# Checks CLI tools, Docker/WSL Ansible control node, Azure login,
# terraform.tfvars, Terraform fmt/init/validate, and Ansible syntax check.
# Does NOT create or modify any Azure resources.

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$TfDir = Join-Path $RepoRoot "terraform"

Write-Host "=== [1/6] Checking Windows CLI tools & Ansible runtime ===" -ForegroundColor Cyan
$missing = $false
foreach ($tool in @("az", "terraform", "ssh", "docker")) {
    $cmd = Get-Command $tool -ErrorAction SilentlyContinue
    if ($cmd) {
        Write-Host "  [OK] $tool : $($cmd.Source)" -ForegroundColor Green
    } else {
        Write-Host "  [MISSING] $tool not found in PATH" -ForegroundColor Red
        $missing = $true
    }
}
if ($missing) {
    throw "Missing required CLI tools above."
}

Write-Host "`n=== [2/6] Checking tool versions ===" -ForegroundColor Cyan
terraform version | Select-Object -First 2
az version
& (Join-Path $PSScriptRoot "run-ansible.ps1") -BashCommand "ansible-playbook --version | head -n 2"

Write-Host "`n=== [3/6] Checking Azure CLI login ===" -ForegroundColor Cyan
$subJson = az account show -o json 2>$null
if ($LASTEXITCODE -ne 0 -or -not $subJson) {
    throw "Not logged in to Azure CLI. Run 'az login' first."
}
$sub = $subJson | ConvertFrom-Json
if (-not $env:ARM_SUBSCRIPTION_ID) {
    $env:ARM_SUBSCRIPTION_ID = $sub.id
}
Write-Host "  Active Subscription : $($sub.name) ($($sub.id))" -ForegroundColor Green

Write-Host "`n=== [4/6] Checking terraform/terraform.tfvars ===" -ForegroundColor Cyan
$tfvarsPath = Join-Path $TfDir "terraform.tfvars"
if (-not (Test-Path $tfvarsPath)) {
    throw "Missing $tfvarsPath. Copy terraform/terraform.tfvars.example to terraform/terraform.tfvars and configure your region, SSH key paths, and admin_source_cidr."
}
Write-Host "  [OK] Found $tfvarsPath" -ForegroundColor Green

Write-Host "`n=== [5/6] Running Terraform fmt check, init, and validate ===" -ForegroundColor Cyan
Push-Location $TfDir
try {
    terraform fmt -check -diff
    if ($LASTEXITCODE -ne 0) { throw "terraform fmt -check failed." }

    terraform init -input=false
    if ($LASTEXITCODE -ne 0) { throw "terraform init failed." }

    terraform validate
    if ($LASTEXITCODE -ne 0) { throw "terraform validate failed." }
} finally {
    Pop-Location
}

Write-Host "`n=== [6/6] Running Ansible syntax check in Docker ===" -ForegroundColor Cyan
& (Join-Path $PSScriptRoot "run-ansible.ps1") -BashCommand 'INV=$(test -f inventory/hosts.ini && echo inventory/hosts.ini || echo inventory/hosts.example.ini); ansible-playbook --syntax-check -i "$INV" playbooks/site.yml'

Write-Host "`nPreflight checks PASSED. No Azure resources have been created." -ForegroundColor Green
