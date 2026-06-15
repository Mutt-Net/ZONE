# dds_check.ps1 - loader-compatibility validator for the ZONE native DDS loader.
#
# Mirrors engine/src/Layers/xrRenderDX10/dx10DDSLoad.cpp parse logic exactly, so
# it answers the one question nvddsinfo cannot: would dx10DDSLoad ACCEPT this
# file, or silently reject it (offset+surfBytes > size) and fall back to D3DX11
# -> magenta? Verifies the data layout matches the header's claimed mips/pitch.
#
# Usage: tools\dds_check.ps1 <path-to.dds>
param([Parameter(Mandatory=$true)][string]$Path)

if (-not (Test-Path $Path)) { Write-Output "MISSING: $Path"; exit 2 }
$b = [IO.File]::ReadAllBytes($Path)
$size = $b.Length
function U32($o) { return [BitConverter]::ToUInt32($b, $o) }

# DXGI_FORMAT -> (name, blockBytes). 0 blockBytes = not a BC format the loader takes.
$fmt = @{
  71='BC1_UNORM/8'; 72='BC1_UNORM_SRGB/8'; 74='BC2_UNORM/16'; 75='BC2_UNORM_SRGB/16';
  77='BC3_UNORM/16'; 78='BC3_UNORM_SRGB/16'; 80='BC4_UNORM/8'; 81='BC4_SNORM/8';
  83='BC5_UNORM/16'; 84='BC5_SNORM/16'; 95='BC6H_UF16/16'; 96='BC6H_SF16/16';
  98='BC7_UNORM/16'; 99='BC7_UNORM_SRGB/16'
}

if ($size -lt 128) { Write-Output "REJECT: too small ($size bytes)"; exit 1 }
if ((U32 0) -ne 0x20534444) { Write-Output "REJECT: bad magic (not 'DDS ')"; exit 1 }
if ((U32 4) -ne 124) { Write-Output "REJECT: header size != 124"; exit 1 }

$height = U32 16; $width = U32 12; $mipMapCount = U32 28
$fourCC = U32 84            # ddspf.fourCC: header+72 (ddspf) +8 -> file offset 84
$caps2 = U32 (4+108)
if ($mipMapCount -lt 1) { $mipMapCount = 1 }

$dxt10 = (0x30315844 -eq $fourCC)  # 'DX10'
$dataOffset = 128
$dxgi = $null
if ($dxt10) {
  if ($size -lt 148) { Write-Output "REJECT: DX10 header truncated"; exit 1 }
  $dxgi = U32 128
  $resDim = U32 132; $miscFlag = U32 136; $arraySize = U32 140
  $dataOffset = 148
  if ($resDim -ne 3) { Write-Output "FALLBACK: resourceDimension=$resDim (not TEXTURE2D) -> D3DX11 path"; exit 1 }
  if ($arraySize -ne 1 -or ($miscFlag -band 0x4)) { Write-Output "FALLBACK: cube/array -> D3DX11 path"; exit 1 }
} else {
  Write-Output "NOTE: legacy FourCC (0x$("{0:X8}" -f $fourCC)) - loader maps DXT1/3/5/ATI1/2 to BC; non-BC -> D3DX11"
}
if ($caps2 -band 0x200) { Write-Output "FALLBACK: legacy cubemap caps -> D3DX11 path"; exit 1 }

if (-not $dxgi) { Write-Output "(legacy path - header OK; run only validates DXT10/BC byte layout)"; exit 0 }
if (-not $fmt.ContainsKey([int]$dxgi)) { Write-Output "FALLBACK: dxgiFormat=$dxgi not a BC format the native loader takes -> D3DX11"; exit 1 }
$parts = $fmt[[int]$dxgi] -split '/'; $fname = $parts[0]; $blockBytes = [int]$parts[1]

# Walk every mip exactly as the loader does; sum required bytes.
$w = $width; $h = $height; $need = $dataOffset
for ($lvl = 0; $lvl -lt $mipMapCount; $lvl++) {
  $bw = [Math]::Max(1, [Math]::Floor(($w + 3) / 4))
  $bh = [Math]::Max(1, [Math]::Floor(($h + 3) / 4))
  $need += $bw * $bh * $blockBytes
  if ($w -gt 1) { $w = [Math]::Floor($w / 2) }
  if ($h -gt 1) { $h = [Math]::Floor($h / 2) }
}

Write-Output ("file        : {0}" -f $Path)
Write-Output ("format      : DXGI {0} = {1}" -f $dxgi, $fname)
Write-Output ("dimensions  : {0}x{1}, {2} mips" -f $width, $height, $mipMapCount)
Write-Output ("data needs  : {0} bytes (header {1} + mip data)" -f $need, $dataOffset)
Write-Output ("file size   : {0} bytes" -f $size)
if ($fname -like '*SRGB*') { Write-Output "WARN: format is _SRGB - spec wants BC7_UNORM (gamma in shader); will look wrong" }
if ($width % 4 -ne 0 -or $height % 4 -ne 0) { Write-Output ("WARN: dims not multiple of 4 ({0}x{1})" -f $width,$height) }

if ($need -gt $size) {
  Write-Output ("REJECT: file is {0} bytes SHORT - loader rejects (truncated/wrong-pitch) -> D3DX11 -> magenta" -f ($need - $size))
  exit 1
} elseif ($need -lt $size) {
  Write-Output ("OK (with {0} trailing bytes the loader ignores)" -f ($size - $need))
  Write-Output "VERDICT: LOADER-COMPATIBLE"
  exit 0
} else {
  Write-Output "VERDICT: LOADER-COMPATIBLE (exact byte match)"
  exit 0
}
