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
    param([string]$Name, [scriptblock]$Action)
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

function Test-Can {
    param([string]$Expected, [string]$Verb, [string]$Resource, [string]$Namespace, [string]$Group)
    Test-Check "RBAC $Group $Verb $Resource in $Namespace = $Expected" {
        $r = & kubectl --kubeconfig $Kubeconfig auth can-i $Verb $Resource -n $Namespace --as=test-user "--as-group=$Group" 2>$null
        if (($r | Out-String).Trim() -ne $Expected) {
            throw "expected $Expected, got $r"
        }
    }
}

Write-Host ""
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "ML SERVICES AND TEAMS - TESTS" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan

# A. ML services

foreach ($App in @("minio", "postgresql", "mlflow", "argo-workflows", "ml-workflows", "cert-manager", "kserve-crd", "kserve", "kserve-runtime-configs")) {
    Test-Check "GitOps: $App Synced and Healthy" {
        $s = (Invoke-Kube @("-n", "argocd", "get", "application", $App, "-o", "jsonpath={.status.sync.status}/{.status.health.status}")) | Out-String
        if ($s.Trim() -ne "Synced/Healthy") { throw "got $s" }
    }
}

Test-Check "KServe runtime kserve-sklearnserver available" {
    Invoke-Kube @("get", "clusterservingruntime", "kserve-sklearnserver")
}

Test-Check "WorkflowTemplate iris-train available" {
    Invoke-Kube @("-n", "team-test", "get", "workflowtemplate", "iris-train")
}

# B. Teams (discovered from Argo CD applications labelled team)

$Teams = @()
$Apps = ((Invoke-Kube @("-n", "argocd", "get", "applications", "-l", "team", "-o", "json")) | Out-String | ConvertFrom-Json).items
foreach ($a in $Apps) { $Teams += $a.metadata.labels.team }

Test-Check "At least one team onboarded" {
    if ($Teams.Count -lt 1) { throw "No team application found." }
}

foreach ($Team in $Teams) {
    $Ns = "team-$Team"
    $Grp = "team-$Team"

    Test-Check "[$Team] Application Synced and Healthy" {
        $s = (Invoke-Kube @("-n", "argocd", "get", "application", $Ns, "-o", "jsonpath={.status.sync.status}/{.status.health.status}")) | Out-String
        if ($s.Trim() -ne "Synced/Healthy") { throw "got $s" }
    }

    Test-Check "[$Team] namespace labels" {
        $l = ((Invoke-Kube @("get", "namespace", $Ns, "-o", "jsonpath={.metadata.labels}")) | Out-String) | ConvertFrom-Json
        if ($l.'mlops-security' -ne "enabled") { throw "mlops-security label missing" }
        if ($l.team -ne $Team) { throw "team label wrong" }
    }

    foreach ($Obj in @("resourcequota/team-quota", "limitrange/team-limits", "serviceaccount/team-workload", "role/team-member", "rolebinding/team-member")) {
        Test-Check "[$Team] $Obj exists" {
            Invoke-Kube @("-n", $Ns, "get", $Obj)
        }
    }

    Test-Check "[$Team] PVC team-data Bound" {
        $p = (Invoke-Kube @("-n", $Ns, "get", "pvc", "team-data", "-o", "jsonpath={.status.phase}")) | Out-String
        if ($p.Trim() -ne "Bound") { throw "got $p" }
    }

    Test-Check "[$Team] Job team-data-check Complete" {
        Invoke-Kube @("-n", $Ns, "wait", "--for=condition=complete", "job/team-data-check", "--timeout=30s")
    }

    Test-Check "[$Team] Job team-mlflow-experiment Complete" {
        Invoke-Kube @("-n", $Ns, "wait", "--for=condition=complete", "job/team-mlflow-experiment", "--timeout=30s")
    }

    Test-Check "[$Team] MLflow experiment reported ready" {
        $o = (Invoke-Kube @("-n", $Ns, "logs", "job/team-mlflow-experiment")) | Out-String
        if ($o -notmatch "team-$Team-") { throw "experiment not reported: $o" }
    }

    Test-Check "[$Team] Job bucket Complete (ml-platform)" {
        Invoke-Kube @("-n", "ml-platform", "wait", "--for=condition=complete", "job/team-$Team-bucket", "--timeout=30s")
    }

    Test-Can yes create pods $Ns $Grp
    Test-Can yes create jobs.batch $Ns $Grp
    Test-Can yes create workflows.argoproj.io $Ns $Grp
    Test-Can yes create inferenceservices.serving.kserve.io $Ns $Grp
    Test-Can no get secrets $Ns $Grp
    Test-Can no create rolebindings.rbac.authorization.k8s.io $Ns $Grp
    Test-Can no update resourcequotas $Ns $Grp
    Test-Can no list pods ml-platform $Grp
    Test-Can no get secrets ml-platform $Grp

    foreach ($Other in $Teams) {
        if ($Other -ne $Team) {
            Test-Can no list pods "team-$Other" $Grp
            Test-Can no create pods "team-$Other" $Grp
        }
    }
}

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
    Write-Host "ALL ML SERVICES AND TEAM TESTS PASSED" -ForegroundColor Green
    exit 0
}
else {
    Write-Host ""
    Write-Host "VALIDATION FAILED" -ForegroundColor Red
    exit 1
}
