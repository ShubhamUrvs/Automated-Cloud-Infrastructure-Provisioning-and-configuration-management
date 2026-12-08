# ==============================================================================
# Safe Infrastructure Cleanup Script (Windows PowerShell)
# ==============================================================================
# Displays the Terraform destruction plan and requires explicit confirmation
# before deleting any Azure resources.

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$TfDir = Join-Path $RepoRoot "terraform"

$subId = az account show --query id -o tsv 2>$null
if ($LASTEXITCODE -ne 0 -or -not $subId) {
    throw "Not logged in to Azure CLI. Run 'az login' first."
}
if (-not $env:ARM_SUBSCRIPTION_ID) {
    $env:ARM_SUBSCRIPTION_ID = $subId
}

Push-Location $TfDir
try {
    Write-Host "=== Generating Terraform destroy plan ===" -ForegroundColor Cyan
    terraform plan -destroy -input=false
    if ($LASTEXITCODE -ne 0) { throw "terraform plan -destroy failed." }

    Write-Host "`n========================================================================" -ForegroundColor Red
    Write-Host "WARNING: The Azure resources listed above will be PERMANENTLY DELETED." -ForegroundColor Red
    Write-Host "========================================================================" -ForegroundColor Red
    $confirm = Read-Host "Type 'DESTROY' in all caps to confirm deletion (anything else aborts)"
    if ($confirm -ne "DESTROY") {
        Write-Host "Destroy aborted by user. Azure resources were NOT deleted." -ForegroundColor Yellow
        exit 0
    }

    terraform destroy -auto-approve=false
} finally {
    Pop-Location
}
