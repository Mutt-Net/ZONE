@echo off
rem Z.O.N.E - DirectX 11 renderer, if the Vulkan one will not start. Switches the renderer setting, then launches.
cd /d "%~dp0"
powershell -NoProfile -Command "$f='%~dp0appdata\user.ltx'; if (Test-Path $f) { (Get-Content $f) -replace '^renderer .*','renderer renderer_r4' | Set-Content $f -Encoding ascii }"
start "" "%~dp0bin\AnomalyDX11AVX2.exe"
