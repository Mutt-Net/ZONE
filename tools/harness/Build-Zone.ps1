<#
.SYNOPSIS
  Build AnomalyVulkanAVX2.exe from the ZONE engine submodule and deploy it
  (exe + pdb) into the live STALKER-ZONE bin dir, where AnomalyLauncher and
  this harness both expect to find it.

.NOTES
  Build dir is _build\MSVS.MSVC.Ninja.AVX2\Binaries\RelWithDebInfo, NOT
  _build\MSVS.MSVC.Ninja (per memory: the AVX2 preset is a separate tree).
  cmake.exe is not on PATH in this environment.
#>
param(
    [string]$Config = "RelWithDebInfo",
    [switch]$KeepGoing,
    # Also compile AnomalyDX11AVX2.exe (R4) afterwards -- not deployed. Shared renderer code
    # (xrRender, xrRenderPC_R4) is built into both exes; USE_VK-only variables have broken
    # the DX11 build (C4189 as error) more than once.
    [switch]$CheckDX11
)

$ErrorActionPreference = "Stop"

$CMake      = "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
$EngineRoot = "B:\Z.O.N.E\engine"
$BuildDir   = Join-Path $EngineRoot "_build\MSVS.MSVC.Ninja.AVX2"
$BinOut     = Join-Path $BuildDir "Binaries\$Config"
$DeployDir  = "B:\STALKER-ZONE\bin"
$TargetName = "AnomalyVulkanAVX2"

if (-not (Test-Path $CMake)) { throw "cmake.exe not found at $CMake" }
if (-not (Test-Path $BuildDir)) { throw "Build dir not found: $BuildDir (has it been configured with the MSVS.MSVC.Ninja.AVX2 preset?)" }

Write-Host "Building $TargetName.exe ($Config)..." -ForegroundColor Cyan
if ($KeepGoing) {
    # Ninja stops the whole build shortly after the first failures by
    # default, with parallel jobs in flight -- that can surface only a
    # handful of real errors per run while dozens more sit unseen behind
    # files that never got far enough to compile. -k 0 (unlimited) keeps
    # going so a single run surfaces the true full error set.
    & $CMake --build $BuildDir --config $Config --target "$TargetName.exe" -- -k 0
} else {
    & $CMake --build $BuildDir --config $Config --target "$TargetName.exe"
}
if ($LASTEXITCODE -ne 0) { throw "Build failed (exit $LASTEXITCODE)" }

$exeSrc = Join-Path $BinOut "$TargetName.exe"
$pdbSrc = Join-Path $BinOut "$TargetName.pdb"
if (-not (Test-Path $exeSrc)) { throw "Build reported success but $exeSrc is missing" }

Write-Host "Deploying to $DeployDir..." -ForegroundColor Cyan
Copy-Item $exeSrc (Join-Path $DeployDir "$TargetName.exe") -Force
if (Test-Path $pdbSrc) { Copy-Item $pdbSrc (Join-Path $DeployDir "$TargetName.pdb") -Force }

Write-Host "Deployed $TargetName.exe ($((Get-Item $exeSrc).LastWriteTime))" -ForegroundColor Green

if ($CheckDX11) {
    Write-Host "Checking AnomalyDX11AVX2.exe builds (not deployed)..." -ForegroundColor Cyan
    & $CMake --build $BuildDir --config $Config --target "AnomalyDX11AVX2.exe" -- -k 0
    if ($LASTEXITCODE -ne 0) { throw "DX11 check build failed (exit $LASTEXITCODE)" }
    Write-Host "DX11 build OK" -ForegroundColor Green
}
