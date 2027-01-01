
param(
    [switch]$Execute,
    [string]$Revision = "main",
    [int]$SyncTimeoutMinutes = 45,
    [string]$KeyBackup = "$env:LOCALAPPDATA\MLops-backup\sealed-key-backup.yaml"
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$DestroyScript = Join-Path $PSScriptRoot "destroy.ps1"
$UpScript = Join-Path $PSScriptRoot "up.ps1"
$Kubeconfig = Join-Path $Root "infra\cluster.kubeconfig"

function Invoke-Checked {
    param(
        [string]$Command,
        [string[]]$Arguments
    )

    & $Command @Arguments

    if ($LASTEXITCODE -ne 0) {
        throw "$Command failed (exit code $LASTEXITCODE)"
    }
}

try {

    Write-Host "=====================================" -ForegroundColor Cyan
    Write-Host "ML PLATFORM - REBUILD" -ForegroundColor Cyan
    Write-Host "=====================================" -ForegroundColor Cyan

    Write-Host "`nSTEP 1 - Pre-flight checks"

    foreach ($Tool in @("docker", "tofu", "kubectl", "helm", "kind")) {
        if (-not (Get-Command $Tool -ErrorAction SilentlyContinue)) {
            throw "Missing tool: $Tool"
        }
    }

    Invoke-Checked "docker" @(
        "info", "--format", "{{.ServerVersion}}"
    )

    foreach ($File in @($DestroyScript, $UpScript, $KeyBackup)) {
        if (-not (Test-Path $File -PathType Leaf)) {
            throw "Required file not found: $File"
        }

        if ((Get-Item $File).Length -eq 0) {
            throw "Required file is empty: $File"
        }
    }

    Write-Host "[OK] Required files and tools available" `
        -ForegroundColor Green

    Write-Host "`nSTEP 2 - Destruction preview"

    Invoke-Checked "powershell" @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", $DestroyScript,
        "-KeyBackup", $KeyBackup
    )

    if (-not $Execute) {

        Write-Host "`nREBUILD PREVIEW COMPLETED" `
            -ForegroundColor Green

        Write-Host "No infrastructure was destroyed."
        Write-Host "Git revision: $Revision"

        exit 0
    }

    Write-Host "`nWARNING: Local cluster data will be lost." `
        -ForegroundColor Red

    $Timer = [System.Diagnostics.Stopwatch]::StartNew()

    Write-Host "`nSTEP 3 - Controlled destruction"

    Invoke-Checked "powershell" @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", $DestroyScript,
        "-ConfirmDestroy",
        "-KeyBackup", $KeyBackup
    )

    Write-Host "`nSTEP 4 - Platform provisioning"

    Invoke-Checked "powershell" @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", $UpScript,
        "-Revision", $Revision,
        "-KeyBackup", $KeyBackup
    )

    Write-Host "`nSTEP 5 - Kubernetes validation"

    Invoke-Checked "kubectl" @(
        "--kubeconfig", $Kubeconfig,
        "wait", "--for=condition=Ready",
        "nodes", "--all",
        "--timeout=300s"
    )

    Write-Host "`nSTEP 6 - GitOps synchronization"

    $ExpectedApps = @(
        "platform-root",
        "sealed-secrets",
        "kyverno",
        "kyverno-policies"
    )

    $Deadline = (Get-Date).AddMinutes($SyncTimeoutMinutes)
    $Ready = $false

    do {

        $Raw = & kubectl --kubeconfig $Kubeconfig `
            -n argocd get applications -o json

        if ($LASTEXITCODE -ne 0) {
            throw "Unable to retrieve Argo CD applications."
        }

        $Apps = ($Raw -join "`n" | ConvertFrom-Json).items

        $Ready = $true

        foreach ($Name in $ExpectedApps) {

            $App = $Apps | Where-Object {
                $_.metadata.name -eq $Name
            }

            if (-not $App -or
                $App.status.sync.status -ne "Synced" -or
                $App.status.health.status -ne "Healthy") {

                $Ready = $false
            }
        }

        if (-not $Ready) {
            Write-Host "Waiting for platform applications..."
            Start-Sleep -Seconds 15
        }

    } while (-not $Ready -and (Get-Date) -lt $Deadline)

    if (-not $Ready) {
        throw "GitOps synchronization timed out after $SyncTimeoutMinutes minutes."
    }

    Invoke-Checked "kubectl" @(
        "--kubeconfig", $Kubeconfig,
        "-n", "argocd", "get", "applications"
    )

    $Timer.Stop()

    Write-Host "`nREBUILD COMPLETED" -ForegroundColor Green
    Write-Host "Git revision: $Revision"
    Write-Host "Total duration: $($Timer.Elapsed)"
    Write-Host "Duration in seconds: $($Timer.Elapsed.TotalSeconds)"
    Write-Host "Baseline platform applications validated."

}
catch {

    Write-Host "`n[ERROR] $_" -ForegroundColor Red
    exit 1

}
