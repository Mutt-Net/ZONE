@echo off
rem Puts ZONE-report.zip on the desktop: the game log(s), crash dumps, benchmark results, settings. No saves.
cd /d "%~dp0"
powershell -NoProfile -Command ^
  "$t = Join-Path $env:TEMP 'ZONE-report'; Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory $t | Out-Null;" ^
  "Get-ChildItem 'appdata\logs' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 12 | Copy-Item -Destination $t;" ^
  "if (Test-Path 'appdata\benchmarks') { Copy-Item 'appdata\benchmarks' (Join-Path $t 'benchmarks') -Recurse -Exclude '*.route' };" ^
  "Copy-Item 'appdata\user.ltx' $t -ErrorAction SilentlyContinue; Copy-Item 'MANIFEST.txt' $t -ErrorAction SilentlyContinue;" ^
  "Get-CimInstance Win32_Processor | Select-Object -ExpandProperty Name | Out-File (Join-Path $t 'pc.txt');" ^
  "Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion, CurrentHorizontalResolution, CurrentVerticalResolution | Format-List | Out-File (Join-Path $t 'pc.txt') -Append;" ^
  "'RAM GB: ' + [int]((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB) | Out-File (Join-Path $t 'pc.txt') -Append;" ^
  "$z = Join-Path ([Environment]::GetFolderPath('Desktop')) 'ZONE-report.zip'; Compress-Archive -Path (Join-Path $t '*') -DestinationPath $z -Force; Write-Host ('Saved ' + $z)"
pause
