# ==============================================================================
# Helper: Execute Ansible Commands via Docker (or WSL Ubuntu if installed)
# ==============================================================================
# Keeps Docker/WSL invocation logic in one place for preflight/deploy/verify.

param(
    [Parameter(Mandatory = $true)]
    [string]$BashCommand,

    [switch]$FromRepoRoot
)

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$ImageName = "int333-ansible:latest"
$WorkDir = if ($FromRepoRoot) { "/workspace" } else { "/workspace/ansible" }

# Check if a WSL Ubuntu distro with Ansible is available
$wslHasUbuntuAnsible = $false
if (Get-Command "wsl" -ErrorAction SilentlyContinue) {
    $distros = wsl -l -q 2>$null
    if ($distros -match "^Ubuntu") {
        $probe = wsl -d Ubuntu bash -lc "command -v ansible-playbook || true" 2>$null
        if ($probe) { $wslHasUbuntuAnsible = $true }
    }
}

if ($wslHasUbuntuAnsible) {
    $wslRepo = (wsl -d Ubuntu wslpath -a "$RepoRoot").Trim()
    $targetDir = if ($FromRepoRoot) { $wslRepo } else { "$wslRepo/ansible" }
    wsl -d Ubuntu bash -lc "cd '$targetDir' && $BashCommand"
    if ($LASTEXITCODE -ne 0) { throw "WSL Ansible command failed with exit code $LASTEXITCODE." }
    exit 0
}

# Otherwise run via Docker Desktop container
if (-not (Get-Command "docker" -ErrorAction SilentlyContinue)) {
    throw "Neither WSL Ubuntu Ansible nor Docker CLI was found."
}

docker info --format "{{.ServerVersion}}" *> $null
if ($LASTEXITCODE -ne 0) {
    throw "Docker Desktop daemon is not running. Start Docker Desktop and try again."
}

docker image inspect $ImageName *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Building Dockerized Ansible image ($ImageName)..." -ForegroundColor Cyan
    Push-Location $RepoRoot
    try {
        docker build -f "docker/ansible.Dockerfile" -t $ImageName .
        if ($LASTEXITCODE -ne 0) { throw "Failed to build $ImageName." }
    } finally {
        Pop-Location
    }
}

$scriptText = ($BashCommand -replace "`r`n", "`n") + "`n"
$cmdB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($scriptText))

$sshDir = Join-Path $env:USERPROFILE ".ssh"
$dockerArgs = @(
    "run", "--rm",
    "-v", "${RepoRoot}:/workspace",
    "-w", $WorkDir,
    "-e", "ANSIBLE_CMD_B64=$cmdB64"
)
if (Test-Path $sshDir) {
    $dockerArgs += @("-v", "${sshDir}:/tmp/host-ssh:ro")
}
if ($env:NAGIOS_ADMIN_PASSWORD) {
    $dockerArgs += @("-e", "NAGIOS_ADMIN_PASSWORD=$($env:NAGIOS_ADMIN_PASSWORD)")
}
$dockerArgs += @($ImageName, "bash", "-c", 'printf "%s" "$ANSIBLE_CMD_B64" | base64 -d | bash -seuo pipefail')

& docker @dockerArgs
if ($LASTEXITCODE -ne 0) {
    throw "Docker Ansible command failed with exit code $LASTEXITCODE."
}
