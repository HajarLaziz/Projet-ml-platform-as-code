
param(
    [switch]$RequireApplicationSet
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$Kubeconfig = Join-Path $Root "infra\cluster.kubeconfig"

$script:Passed = 0
$script:Failed = 0

$Timer = [System.Diagnostics.Stopwatch]::StartNew()

function Invoke-Kube {
    param([string[]]$Arguments)

    $Output = & kubectl --kubeconfig $Kubeconfig @Arguments

    if ($LASTEXITCODE -ne 0) {
        throw "Kubernetes command failed: $Arguments"
    }

    return $Output
}

function Test-Check {
    param(
        [string]$Name,
        [scriptblock]$Action
    )

    try {
        & $Action | Out-Null

        Write-Host "[PASS] $Name" -ForegroundColor Green
        $script:Passed++
    }
    catch {
        Write-Host "[FAIL] $Name" -ForegroundColor Red
        Write-Host "       $_"
        $script:Failed++
    }
}

Write-Host ""
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "ML PLATFORM - AUTOMATED TESTS" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan

# 1. Kubernetes API

Test-Check "Kubernetes API" {

    $Status = Invoke-Kube @(
        "get", "--raw=/readyz"
    )

    if ($Status -ne "ok") {
        throw "Kubernetes API not ready."
    }
}

# 2. Kubernetes nodes

Test-Check "Kubernetes nodes Ready" {

    $Nodes = (
        (Invoke-Kube @("get", "nodes", "-o", "json")) `
        -join "`n" | ConvertFrom-Json
    ).items

    if ($Nodes.Count -lt 2) {
        throw "Expected at least two nodes."
    }

    Invoke-Kube @(
        "wait", "--for=condition=Ready",
        "nodes", "--all", "--timeout=60s"
    )
}

# 3. Argo CD components

Test-Check "Argo CD repo server" {

    Invoke-Kube @(
        "-n", "argocd", "rollout", "status",
        "deployment/argocd-repo-server",
        "--timeout=60s"
    )
}

Test-Check "Argo CD application controller" {

    Invoke-Kube @(
        "-n", "argocd", "rollout", "status",
        "statefulset/argocd-application-controller",
        "--timeout=60s"
    )
}

Test-Check "ApplicationSet controller" {

    Invoke-Kube @(
        "-n", "argocd", "rollout", "status",
        "deployment/argocd-applicationset-controller",
        "--timeout=60s"
    )
}

# 4. GitOps synchronization

$ExpectedApps = @(
    "platform-root",
    "sealed-secrets",
    "kyverno",
    "kyverno-policies"
)

foreach ($AppName in $ExpectedApps) {

    Test-Check "GitOps: $AppName" {

        $App = (
            (Invoke-Kube @(
                "-n", "argocd", "get",
                "application", $AppName,
                "-o", "json"
            )) -join "`n" | ConvertFrom-Json
        )

        if ($App.status.sync.status -ne "Synced") {
            throw "Application is not Synced."
        }

        if ($App.status.health.status -ne "Healthy") {
            throw "Application is not Healthy."
        }
    }
}

# 5. Sealed Secrets

Test-Check "Sealed Secrets CRD" {

    Invoke-Kube @(
        "get", "crd",
        "sealedsecrets.bitnami.com"
    )
}

Test-Check "Sealed Secrets controller" {

    Invoke-Kube @(
        "-n", "security", "rollout", "status",
        "deployment/sealed-secrets",
        "--timeout=60s"
    )
}

Test-Check "Sealed Secrets keys available" {

    $Keys = Invoke-Kube @(
        "-n", "security",
        "get", "secrets",
        "-l", "sealedsecrets.bitnami.com/sealed-secrets-key",
        "-o", "name"
    )

    if (-not $Keys) {
        throw "No sealing keys found."
    }
}

# 6. Kyverno policies

$Policies = @(
    "disallow-privileged",
    "disallow-latest-tag",
    "require-resource-limits",
    "require-team-label"
)

foreach ($Policy in $Policies) {

    Test-Check "Kyverno: $Policy" {

        $PolicyData = (
            (Invoke-Kube @(
                "get",
                "validatingpolicies.policies.kyverno.io",
                $Policy,
                "-o", "json"
            )) -join "`n" | ConvertFrom-Json
        )

        if ($PolicyData.status.conditionStatus.ready -ne $true) {
            throw "Policy is not Ready: $Policy"
        }

        if ($PolicyData.spec.validationActions -notcontains "Deny") {
            throw "Policy is not in Deny mode: $Policy"
        }
    }
}

# 7. Kyverno admission tests

$ValidPod = Join-Path $Root "tests\kyverno\valid-pod.yaml"
$InvalidPod = Join-Path $Root "tests\kyverno\invalid-pod.yaml"

$NamespaceReady = $false

Test-Check "Security test namespace" {

    $Namespace = & kubectl --kubeconfig $Kubeconfig `
        create namespace policy-test --dry-run=client -o yaml

    if ($LASTEXITCODE -ne 0) {
        throw "Namespace manifest generation failed."
    }

    $Namespace | & kubectl --kubeconfig $Kubeconfig apply -f -

    if ($LASTEXITCODE -ne 0) {
        throw "Namespace creation failed."
    }

    Invoke-Kube @(
        "label", "namespace", "policy-test",
        "mlops-security=enabled", "--overwrite"
    )

    $script:NamespaceReady = $true
}

Test-Check "Kyverno accepts valid Pod" {

    if (-not $NamespaceReady) {
        throw "Security test namespace unavailable."
    }

    Invoke-Kube @(
        "-n", "policy-test",
        "apply", "--dry-run=server",
        "-f", $ValidPod
    )
}

Test-Check "Kyverno rejects invalid Pod" {

    if (-not $NamespaceReady) {
        throw "Security test namespace unavailable."
    }

    if (-not (Test-Path $InvalidPod)) {
        throw "Invalid Pod fixture missing."
    }

    $PreviousPreference = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        $Result = & kubectl --kubeconfig $Kubeconfig `
            -n policy-test apply --dry-run=server `
            -f $InvalidPod 2>&1

        $ExitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $PreviousPreference
    }

    if ($ExitCode -eq 0) {
        throw "Invalid Pod was accepted."
    }

    $Message = $Result -join "`n"

    foreach ($Policy in $Policies) {
        if ($Message -notmatch [regex]::Escape($Policy)) {
            throw "Expected policy rejection missing: $Policy"
        }
    }
}

# 8. ApplicationSet

if ($RequireApplicationSet) {

    Test-Check "Team ApplicationSet deployed" {

        Invoke-Kube @(
            "-n", "argocd",
            "get", "applicationset", "mlops-teams"
        )
    }
}
else {
    Write-Host "[SKIP] Team ApplicationSet deployment" `
        -ForegroundColor Yellow
}

# 9. Final report

$Timer.Stop()

$Total = $script:Passed + $script:Failed

Write-Host ""
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "TEST SUMMARY" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan

Write-Host "Total tests : $Total"
Write-Host "Passed      : $script:Passed" -ForegroundColor Green
Write-Host "Failed      : $script:Failed"
Write-Host "Duration    : $($Timer.Elapsed)"

if ($script:Failed -eq 0) {

    Write-Host ""
    Write-Host "ALL PLATFORM TESTS PASSED" -ForegroundColor Green

    exit 0
}
else {

    Write-Host ""
    Write-Host "PLATFORM VALIDATION FAILED" -ForegroundColor Red

    exit 1
}
