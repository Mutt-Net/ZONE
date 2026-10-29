Z.O.N.E - playtest build
========================

Thanks for testing. This is an early build of Z.O.N.E: S.T.A.L.K.E.R. Anomaly with the GAMMA modpack, running
on our own fork of the engine with a new Vulkan renderer. It is a complete standalone game - you don't need
Anomaly or GAMMA installed. Please don't pass it on.


REQUIREMENTS
------------
- Windows 10 or 11, 64-bit
- A CPU with AVX2 (Intel 4th gen / Haswell or newer, AMD Ryzen or newer)
- A graphics card and driver with Vulkan 1.3 - update your GPU driver before playing
- About 90 GB free disk space (an SSD strongly recommended)
- Two free Microsoft runtimes - install both if you have not already (they are safe to re-run):
    1. Visual C++ Redistributable 2015-2022 (x64):
       https://aka.ms/vs/17/release/vc_redist.x64.exe
    2. DirectX End-User Runtime (June 2010) - needed even on Windows 10/11:
       https://www.microsoft.com/en-us/download/details.aspx?id=35
       (run it, choose a temporary folder to unpack into, then run DXSETUP.exe from that folder)


INSTALL
-------
1. Keep all the parts of the download together in one folder.
2. Self-extracting download (.part01.exe, .part02.rar, ...): run the .part01.exe, pick the folder to install
   into, Install. Archive download (.7z.001, .7z.002, ...): extract with 7-Zip (https://www.7-zip.org) -
   right-click the .7z.001 file > 7-Zip > Extract Here.
3. Use a short path you own, e.g. D:\Games - NOT inside "Program Files" (the game writes its settings,
   saves and logs next to itself).
4. Optional: SHA256SUMS.txt lists a checksum for every part, if you want to check the download.


PLAY
----
- Double-click  "Play Z.O.N.E.bat"  (the Vulkan renderer - this is the one we want tested).
- If that will not start or looks broken, try  "Play Z.O.N.E (DX11 fallback).bat"  and tell us.
- The first launch, and the first visit to each area, are slower while shaders are built and cached.
  Please start a new game.
- Fullscreen-borderless at your desktop resolution by default. FSR 2 upscaling is on (render scale 0.67):
  Options > Video > Quality. FSR 2 / render-scale changes apply on the next save load.


SETTINGS
--------
Options > Video is organised into Display, Quality, Lighting & Shadows, Effects, HDR and Benchmark. Hover an
option for what it does. Some options say "takes effect after a game restart" - that is real: quit and relaunch.
HDR: turn on "Use HDR" in Windows display settings first, then Options > Video > HDR > Enable, and restart.
Screen Space Shaders effects (AO, reflections, fog, ...) are in the Mod Configuration Menu (MCM).


BENCHMARK (please run it once and send us the result)
---------
Load your save, stand somewhere outdoors, then Options > Video > Benchmark > Run Benchmark. The camera turns
around for 30 s with the HUD hidden; a results window appears afterwards (Esc closes it).
- "Measure Setting Costs" (about 5 minutes) shows how many milliseconds each graphics setting costs on your PC.
- "Record Route" records your own camera path to benchmark instead of the turn in place.
Results are saved in  appdata\benchmarks  and screenshots in  appdata\screenshots.


REPORTING PROBLEMS
------------------
Double-click  "Collect logs for report.bat"  - it puts  ZONE-report.zip  on your desktop (the game log,
crash dumps, benchmark results; no saves). Send it to us with:
- what you were doing, roughly when, and whether it happens again
- your CPU, GPU, RAM and screen resolution
Crashes: the game writes a log and a crash dump automatically; the zip includes them.


KNOWN ISSUES
------------
- First visits to new areas can stutter briefly while shaders compile.
- HDR10 has only been tested on one display; benchmark screenshots taken with HDR on are converted to SDR.
