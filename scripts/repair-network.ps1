
$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$Kubeconfig = Join-Path $Root "infra\cluster.kubeconfig"

$Timer = [System.Diagnostics.Stopwatch]::StartNew()

function Invoke-Kube {
    param([string[]]$Arguments)

    & kubectl --kubeconfig $Kubeconfig @Arguments

    if ($LASTEXITCODE -ne 0) {
        throw "Kubernetes command failed: $Arguments"
    }
}

try {
    Write-Host "Checking Kubernetes API..." -ForegroundColor Cyan

    Invoke-Kube @("get", "--raw=/readyz")

    Write-Host "`nRestarting kube-proxy..." -ForegroundColor Cyan

    Invoke-Kube @(
        "-n", "kube-system",
        "rollout", "restart",
        "daemonset/kube-proxy"
    )

    Invoke-Kube @(
        "-n", "kube-system",
        "rollout", "status",
        "daemonset/kube-proxy",
        "--timeout=180s"
    )

    Write-Host "Restarting kindnet..." -ForegroundColor Cyan

    Invoke-Kube @(
        "-n", "kube-system",
        "rollout", "restart",
        "daemonset/kindnet"
    )

    Invoke-Kube @(
        "-n", "kube-system",
        "rollout", "status",
        "daemonset/kindnet",
        "--timeout=180s"
    )

    Write-Host "Restarting CoreDNS..." -ForegroundColor Cyan

    Invoke-Kube @(
        "-n", "kube-system",
        "rollout", "restart",
        "deployment/coredns"
    )

    Invoke-Kube @(
        "-n", "kube-system",
        "rollout", "status",
        "deployment/coredns",
        "--timeout=180s"
    )

    Write-Host "Testing DNS resolution..." -ForegroundColor Cyan

    $TestPod = "dns-test-" + (Get-Random)

    Invoke-Kube @(
        "-n", "argocd",
        "run", $TestPod,
        "--image=busybox:1.36",
        "--restart=Never",
        "--rm", "-i",
        "--",
        "nslookup",
        "argocd-repo-server.argocd.svc.cluster.local"
    )

    Write-Host "Restarting Argo CD controller..." -ForegroundColor Cyan

    Invoke-Kube @(
        "-n", "argocd",
        "rollout", "restart",
        "statefulset/argocd-application-controller"
    )

    Invoke-Kube @(
        "-n", "argocd",
        "rollout", "status",
        "statefulset/argocd-application-controller",
        "--timeout=180s"
    )

    Write-Host "Refreshing GitOps applications..." -ForegroundColor Cyan

    Invoke-Kube @(
        "-n", "argocd",
        "annotate", "applications", "--all",
        "argocd.argoproj.io/refresh=hard",
        "--overwrite"
    )

    Invoke-Kube @(
        "-n", "argocd",
        "get", "applications"
    )

    $Timer.Stop()

    Write-Host "`nNETWORK REPAIR PROCEDURE COMPLETED" -ForegroundColor Green
    Write-Host "Duration: $($Timer.Elapsed)"
    Write-Host "Check application synchronization status."

}
catch {
    Write-Host "[ERROR] $_" -ForegroundColor Red
    exit 1
}
