<#
.SYNOPSIS
  One-shot entry point: build + deploy AnomalyVulkanAVX2.exe, then test it.

.EXAMPLE
  .\Test-Zone.ps1                        # build + smoke test (boot/shutdown only)
  .\Test-Zone.ps1 -SkipBuild             # smoke test against whatever is deployed
  .\Test-Zone.ps1 -Gameplay              # + soak: pinned real save, then test-level new game
  .\Test-Zone.ps1 -SkipBuild -Frametime -FrametimeLabel mybranch   # 3-run frametime band
#>
param(
    [switch]$SkipBuild,
    [switch]$Gameplay,
    [int]$SoakSec = 30,
    [switch]$Frametime,
    [string]$FrametimeLabel = "run",
    [string]$FrametimeBaseline,
    [int]$Port = 9000
)

$ErrorActionPreference = "Stop"

if (-not $SkipBuild) {
    & (Join-Path $PSScriptRoot "Build-Zone.ps1")
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

& (Join-Path $PSScriptRoot "Invoke-SmokeTest.ps1") -Port $Port
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if ($Gameplay) {
    # Boot/shutdown can't catch lifetime/render-graph bugs that only surface once a real
    # level ticks with NPCs, weapons and particles -- soak a real save and the test level.
    & (Join-Path $PSScriptRoot "Invoke-GameplaySoakTest.ps1") -Port $Port -SoakSec $SoakSec
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

if ($Frametime) {
    $ftArgs = @{ Port = $Port; Label = $FrametimeLabel }
    if ($FrametimeBaseline) { $ftArgs.Baseline = $FrametimeBaseline }
    & (Join-Path $PSScriptRoot "Invoke-FrametimeTest.ps1") @ftArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

exit 0
