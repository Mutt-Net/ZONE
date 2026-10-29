@echo off
rem Z.O.N.E - Vulkan renderer. Runs from this folder (the game finds its data relative to it); sets the renderer
rem back to Vulkan in case the DX11 fallback was used.
cd /d "%~dp0"
powershell -NoProfile -Command "$f='%~dp0appdata\user.ltx'; if (Test-Path $f) { (Get-Content $f) -replace '^renderer .*','renderer renderer_r5vk' | Set-Content $f -Encoding ascii }"
start "" "%~dp0bin\AnomalyVulkanAVX2.exe"
