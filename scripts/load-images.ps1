param(
    [string]$ClusterName = "projet-ml-platform"
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot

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

# Images built from this repository (no public registry).
# Keep tags in sync with the manifests that reference them.
$Images = @(
    @{ Tag = "mlflow-server:3.1.1-2"; Context = "platform\ml\mlflow\image" },
    @{ Tag = "iris-train:1.0.1";      Context = "examples\iris" }
)

foreach ($Image in $Images) {
    $Context = Join-Path $Root $Image.Context

    if (-not (Test-Path (Join-Path $Context "Dockerfile"))) {
        throw "Dockerfile not found in $Context"
    }

    Write-Host "Building $($Image.Tag)" -ForegroundColor Cyan
    Invoke-Checked "docker" @("build", "-t", $Image.Tag, $Context)

    Write-Host "Loading $($Image.Tag) into kind cluster $ClusterName" -ForegroundColor Cyan
    Invoke-Checked "kind" @("load", "docker-image", $Image.Tag, "--name", $ClusterName)
}

foreach ($Node in @("$ClusterName-control-plane", "$ClusterName-worker")) {
    $Present = & docker exec $Node crictl images 2>$null
    foreach ($Image in $Images) {
        $Name = $Image.Tag.Split(":")[0]
        if (-not ($Present | Select-String -SimpleMatch $Name)) {
            throw "Image $($Image.Tag) missing on node $Node"
        }
    }
    Write-Host "[OK] Local images present on $Node" -ForegroundColor Green
}
