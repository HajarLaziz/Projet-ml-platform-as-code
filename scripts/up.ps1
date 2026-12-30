
param(
    [string]$Revision = "main",
    [string]$KeyBackup = ""
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$Infra = Join-Path $Root "infra"
$Kubeconfig = Join-Path $Infra "cluster.kubeconfig"
$RootApp = Join-Path $Root "platform\root-app.yaml"

$Timer = [System.Diagnostics.Stopwatch]::StartNew()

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

function Write-Step {
    param([string]$Message)

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host $Message -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
}

try {

    Write-Step "STEP 1 - Checking prerequisites"

    foreach ($Tool in @("docker", "tofu", "kubectl", "helm", "kind")) {
        if (-not (Get-Command $Tool -ErrorAction SilentlyContinue)) {
            throw "Missing required tool: $Tool"
        }

        Write-Host "[OK] $Tool" -ForegroundColor Green
    }

    Invoke-Checked "docker" @("info", "--format", "{{.ServerVersion}}")

    Write-Step "STEP 2 - Initializing OpenTofu"

    Invoke-Checked "tofu" @("-chdir=$Infra", "init", "-input=false")

    Write-Step "STEP 3 - Validating infrastructure"

    Invoke-Checked "tofu" @("-chdir=$Infra", "validate")

   
    Write-Step "STEP 4 - Provisioning infrastructure"

    & tofu "-chdir=$Infra" apply -auto-approve -input=false -json |
        ForEach-Object {
            $Event = $_ | ConvertFrom-Json

            if ($Event.type -in @(
                "apply_start",
                "apply_progress",
                "apply_complete",
                "change_summary"
            )) {
                Write-Host $Event.'@message'
            }
        }

    if ($LASTEXITCODE -ne 0) {
        throw "Infrastructure provisioning failed."
    }


    Write-Step "STEP 5 - Checking Kubernetes"

    Invoke-Checked "kubectl" @(
        "--kubeconfig", $Kubeconfig,
        "get", "--raw=/readyz"
    )

    Invoke-Checked "kubectl" @(
        "--kubeconfig", $Kubeconfig,
        "wait", "--for=condition=Ready",
        "nodes", "--all", "--timeout=300s"
    )

    Write-Step "STEP 6 - Checking Argo CD"

    Invoke-Checked "kubectl" @(
        "--kubeconfig", $Kubeconfig,
        "-n", "argocd",
        "rollout", "status",
        "deployment/argocd-repo-server",
        "--timeout=300s"
    )

    Invoke-Checked "kubectl" @(
        "--kubeconfig", $Kubeconfig,
        "-n", "argocd",
        "rollout", "status",
        "statefulset/argocd-application-controller",
        "--timeout=300s"
    )

   
    Write-Step "STEP 7 - Optional key restoration"

    if ($KeyBackup -ne "") {

        if (-not (Test-Path $KeyBackup -PathType Leaf)) {
            throw "Key backup file not found."
        }

        if (-not (Select-String -Path $KeyBackup `
            -Pattern '^\s+tls.key:' -Quiet)) {
            throw "Invalid key backup."
        }

        # Create the namespace before checking existing keys

        $Namespace = & kubectl --kubeconfig $Kubeconfig `
            create namespace security --dry-run=client -o yaml

        if ($LASTEXITCODE -ne 0) {
            throw "Namespace manifest generation failed."
        }

        $Namespace | & kubectl --kubeconfig $Kubeconfig apply -f -

        if ($LASTEXITCODE -ne 0) {
            throw "Security namespace creation failed."
        }

        # Check for existing sealing keys

        $ExistingKeys = & kubectl --kubeconfig $Kubeconfig `
            -n security get secrets `
            -l sealedsecrets.bitnami.com/sealed-secrets-key `
            -o name

        if ($LASTEXITCODE -ne 0) {
            throw "Unable to inspect existing keys."
        }

        if ($ExistingKeys) {
            throw "Existing sealing keys found. Restoration refused."
        }

        # Restore keys before GitOps bootstrap

        Invoke-Checked "kubectl" @(
            "--kubeconfig", $Kubeconfig,
            "create", "-f", $KeyBackup
        )

        $RestoredKeys = & kubectl --kubeconfig $Kubeconfig `
            -n security get secrets `
            -l sealedsecrets.bitnami.com/sealed-secrets-key `
            -o name

        if ($LASTEXITCODE -ne 0 -or -not $RestoredKeys) {
            throw "Key restoration verification failed."
        }

        Write-Host "[OK] Sealed Secrets keys restored" `
            -ForegroundColor Green
    }
    else {
        Write-Host "No key backup requested."
    }



    Write-Step "STEP 7b - Building and loading local images"

    Invoke-Checked "powershell" @(
        "-NoProfile", "-ExecutionPolicy", "Bypass",
        "-File", (Join-Path $PSScriptRoot "load-images.ps1")
    )
    Write-Step "STEP 8 - Bootstrapping GitOps"

    Invoke-Checked "kubectl" @(
        "--kubeconfig", $Kubeconfig,
        "apply", "-f", $RootApp
    )

    $Patch = @{
        spec = @{
            source = @{
                targetRevision = $Revision
            }
        }
    } | ConvertTo-Json -Depth 5

    $PatchFile = [System.IO.Path]::GetTempFileName()

    try {
        [System.IO.File]::WriteAllText($PatchFile, $Patch)

        Invoke-Checked "kubectl" @(
            "--kubeconfig", $Kubeconfig,
            "-n", "argocd",
            "patch", "application", "platform-root",
            "--type=merge",
            "--patch-file", $PatchFile
        )
    }
    finally {
        Remove-Item $PatchFile -Force
    }

    Write-Step "STEP 9 - Platform status"

    Invoke-Checked "kubectl" @(
        "--kubeconfig", $Kubeconfig,
        "get", "nodes"
    )

    Invoke-Checked "kubectl" @(
        "--kubeconfig", $Kubeconfig,
        "-n", "argocd",
        "get", "applications"
    )

    $Timer.Stop()

    Write-Host ""
    Write-Host "BOOTSTRAP COMPLETED" -ForegroundColor Green
    Write-Host "Git revision: $Revision"
    Write-Host "Duration: $($Timer.Elapsed)"
    Write-Host "Application synchronization may still be in progress."

}
catch {
    Write-Host ""
    Write-Host "[ERROR] $_" -ForegroundColor Red
    exit 1
}
