
param(
    [switch]$ConfirmDestroy,
    [string]$KeyBackup = "$env:LOCALAPPDATA\MLops-backup\sealed-key-backup.yaml"
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$Infra = Join-Path $Root "infra"
$Kubeconfig = Join-Path $Infra "cluster.kubeconfig"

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
    Write-Host "Checking target infrastructure..." -ForegroundColor Cyan

    $ClusterName = & tofu "-chdir=$Infra" output -raw cluster_name

    if ($LASTEXITCODE -ne 0 -or
        $ClusterName -ne "projet-ml-platform") {
        throw "Unexpected cluster. Destruction refused."
    }

    Write-Host "Target cluster: $ClusterName"

    if (-not $ConfirmDestroy) {
        Write-Host "PREVIEW ONLY - No resources will be destroyed." `
            -ForegroundColor Yellow

        & tofu "-chdir=$Infra" plan -destroy -input=false -json |
    ForEach-Object {
        $Event = $_ | ConvertFrom-Json

        if ($Event.type -eq "change_summary") {
            $Event.'@message'
        }
    }

if ($LASTEXITCODE -ne 0) {
    throw "Destruction plan failed."
}

        exit 0
    }

    if (-not (Test-Path $KeyBackup -PathType Leaf)) {
        throw "Sealed Secrets key backup not found."
    }

    if (-not (Select-String -Path $KeyBackup `
        -Pattern '^\s+tls.key:' -Quiet)) {
        throw "Invalid key backup."
    }

    Write-Host "Key backup exists." -ForegroundColor Green
    Write-Host "WARNING: Cluster workloads and local data will be lost." `
        -ForegroundColor Red

    $Confirmation = Read-Host "Type projet-ml-platform to confirm"

    if ($Confirmation -ne "projet-ml-platform") {
        throw "Destruction cancelled."
    }

    $Timer = [System.Diagnostics.Stopwatch]::StartNew()

    & tofu "-chdir=$Infra" apply -destroy -auto-approve -input=false -json |
    ForEach-Object {
        $Event = $_ | ConvertFrom-Json

        if ($Event.type -eq "change_summary") {
            $Event.'@message'
        }
    }

if ($LASTEXITCODE -ne 0) {
    throw "Infrastructure destruction failed."
}

$Clusters = & kind get clusters

if ($LASTEXITCODE -ne 0) {
    throw "Unable to verify cluster deletion."
}

if ($Clusters -contains "projet-ml-platform") {
    throw "Target cluster still exists."
}

    $Timer.Stop()

    Write-Host "DESTROY COMPLETED" -ForegroundColor Green
    Write-Host "Duration: $($Timer.Elapsed)"

}
catch {
    Write-Host "[ERROR] $_" -ForegroundColor Red
    exit 1
}
