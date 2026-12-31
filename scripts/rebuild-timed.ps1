param(
    [string]$Label = "unlabeled",
    [string]$Revision = "main",
    [int]$ExpectedApps = 18,
    [int]$TimeoutMinutes = 60,
    [string]$ResultsFile = ""
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
if ($ResultsFile -eq "") { $ResultsFile = Join-Path $Root "docs\rebuild-timings.csv" }
$Kubeconfig = Join-Path $Root "infra\cluster.kubeconfig"
$Rebuild = Join-Path $PSScriptRoot "rebuild.ps1"
$TestFull = Join-Path $PSScriptRoot "test.ps1"
$TestTeams = Join-Path $PSScriptRoot "test-teams.ps1"
$Inv = [Globalization.CultureInfo]::InvariantCulture

$Total = [System.Diagnostics.Stopwatch]::StartNew()

Write-Host "STEP A - rebuild (destroy + provision + base platform)" -ForegroundColor Cyan
& powershell -NoProfile -ExecutionPolicy Bypass -File $Rebuild -Execute -Revision $Revision
if ($LASTEXITCODE -ne 0) { throw "rebuild.ps1 failed (exit $LASTEXITCODE)" }
$TRebuild = $Total.Elapsed.TotalSeconds

Write-Host "`nSTEP B - waiting for all Argo CD applications (expected: $ExpectedApps)" -ForegroundColor Cyan
$Deadline = (Get-Date).AddMinutes($TimeoutMinutes)
$Ok = $false
do {
    try {
        $Raw = & kubectl --kubeconfig $Kubeconfig -n argocd get applications -o json 2>$null
        $Apps = @(($Raw -join "`n" | ConvertFrom-Json).items)
        $Bad = @($Apps | Where-Object { $_.status.sync.status -ne "Synced" -or $_.status.health.status -ne "Healthy" })
        $Ok = ($Apps.Count -ge $ExpectedApps -and $Bad.Count -eq 0)
        if (-not $Ok) {
            $Names = ($Bad | ForEach-Object { $_.metadata.name }) -join ", "
            Write-Host ("[{0:N0}s] {1} apps, not ready: {2}" -f $Total.Elapsed.TotalSeconds, $Apps.Count, $Names)
        }
    }
    catch { $Ok = $false; Write-Host "(cluster not answering yet)" }
    if (-not $Ok) { Start-Sleep -Seconds 15 }
} while (-not $Ok -and (Get-Date) -lt $Deadline)
if (-not $Ok) { throw "Applications not all Synced/Healthy within $TimeoutMinutes minutes." }
$TApps = $Total.Elapsed.TotalSeconds

Write-Host "`nSTEP C - tests" -ForegroundColor Cyan
& powershell -NoProfile -ExecutionPolicy Bypass -File $TestFull -RequireApplicationSet
$RcFull = $LASTEXITCODE
& powershell -NoProfile -ExecutionPolicy Bypass -File $TestTeams
$RcTeams = $LASTEXITCODE
$Total.Stop()
$TTotal = $Total.Elapsed.TotalSeconds

if (-not (Test-Path $ResultsFile)) {
    Set-Content -Path $ResultsFile -Value "date,label,revision,rebuild_s,all_apps_s,total_s,test_full_exit,test_teams_exit" -Encoding ascii
}
$Line = [string]::Format($Inv, "{0},{1},{2},{3:F1},{4:F1},{5:F1},{6},{7}",
    (Get-Date -Format "yyyy-MM-dd HH:mm"), $Label, $Revision, $TRebuild, $TApps, $TTotal, $RcFull, $RcTeams)
Add-Content -Path $ResultsFile -Value $Line -Encoding ascii

Write-Host "`n=====================================" -ForegroundColor Cyan
Write-Host "TIMED REBUILD RESULT ($Label)" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host ([string]::Format($Inv, "Base platform rebuilt : {0:F1} s", $TRebuild))
Write-Host ([string]::Format($Inv, "All apps healthy      : {0:F1} s", $TApps))
Write-Host ([string]::Format($Inv, "Tests finished        : {0:F1} s", $TTotal))
Write-Host "test-full exit: $RcFull   test-teams exit: $RcTeams"
Write-Host "Saved to $ResultsFile"
if ($RcFull -ne 0 -or $RcTeams -ne 0) { exit 1 }
exit 0
