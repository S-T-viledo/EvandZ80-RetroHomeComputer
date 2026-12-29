# build.ps1 -- build the CP/M 2.2 system components for the 8-bits Z80 host.
#
# Assembles with the Macro Assembler AS (asl) and converts with p2bin:
#   CCP   (cpm22-asm/ccp.asm)   @ CCP_ORIGIN  -> ccp.bin
#   BDOS  (cpm22-asm/bdos.asm)  @ BDOS_ORIGIN -> bdos.bin
#   CBIOS (bios/cbios.asm)      @ BIOS_ORIGIN -> cbios.bin
#   console smoke test          @ 0000h       -> console_test.bin
#
# Source : CPM/cpm22-asm  (clone of https://github.com/brouhaha/cpm22)
# Tool   : CPM/build/asw  (Macro Assembler AS win32 precompiled, Alfred Arnold, GPL)
#
# Origins default to the P1 layout (CPM/DESIGN.md, bios/CPMCONF.INC):
#   CCP 0d800h, BDOS 0e000h, BIOS 0ee00h.  bdos.asm derives the BIOS origin
#   from the BDOS code end, so keep -BdosOrigin 0e000h unless CPMCONF changes.
#   NOTE: asl rejects a hex literal that starts with a letter unless it has a
#   leading 0 -- "e000h" fails, use "0e000h" or "0xe000".
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File CPM\build.ps1           # build all
#   powershell -ExecutionPolicy Bypass -File CPM\build.ps1 -Setup    # + fetch toolchain/source
#   powershell -ExecutionPolicy Bypass -File CPM\build.ps1 -Test     # + run console smoke test
param(
    [switch]$Setup,
    [switch]$Test,
    [string]$CcpOrigin = "0d800h",
    [string]$BdosOrigin = "0e000h"
)

$ErrorActionPreference = "Stop"
$CPM   = $PSScriptRoot
$SRC   = Join-Path $CPM "cpm22-asm"
$BUILD = Join-Path $CPM "build"
$ASW   = Join-Path $BUILD "asw"
$ASL   = Join-Path $ASW "bin\asl.exe"
$P2BIN = Join-Path $ASW "bin\p2bin.exe"
$ASW_URL = "http://john.ccac.rwth-aachen.de:8000/ftp/as/precompiled/i386-unknown-win32/aswcurr.zip"
$CPM22_URL = "https://github.com/brouhaha/cpm22.git"

New-Item -ItemType Directory -Force -Path $BUILD | Out-Null

function Ensure-Toolchain {
    if ((Test-Path $ASL) -and (Test-Path $P2BIN)) { return }
    Write-Host "[setup] Macro Assembler AS not found; downloading from $ASW_URL"
    $zip = Join-Path $BUILD "aswcurr.zip"
    Invoke-WebRequest -Uri $ASW_URL -OutFile $zip -UseBasicParsing -TimeoutSec 300
    Expand-Archive -LiteralPath $zip -DestinationPath $ASW -Force
    Write-Host "[setup] toolchain ready at $ASW\bin"
}

function Ensure-Source {
    if (Test-Path (Join-Path $SRC "bdos.asm")) { return }
    Write-Host "[setup] cloning CP/M 2.2 source from $CPM22_URL"
    git clone --depth 1 $CPM22_URL $SRC
}

if ($Setup) { Ensure-Toolchain; Ensure-Source }
Ensure-Toolchain
Ensure-Source

Write-Host "== assembling BDOS (origin=$BdosOrigin) =="
& $ASL -D "origin=$BdosOrigin" -o (Join-Path $BUILD "bdos.p") -L -olist (Join-Path $BUILD "bdos.lst") (Join-Path $SRC "bdos.asm")
if ($LASTEXITCODE -ne 0) { throw "asl failed on bdos.asm (exit $LASTEXITCODE)" }

Write-Host "== assembling CCP (origin=$CcpOrigin) =="
& $ASL -D "origin=$CcpOrigin" -o (Join-Path $BUILD "ccp.p") -L -olist (Join-Path $BUILD "ccp.lst") (Join-Path $SRC "ccp.asm")
if ($LASTEXITCODE -ne 0) { throw "asl failed on ccp.asm (exit $LASTEXITCODE)" }

Write-Host "== assembling CBIOS (bios/cbios.asm) =="
& $ASL -i (Join-Path $CPM "bios") -o (Join-Path $BUILD "cbios.p") -L -olist (Join-Path $BUILD "cbios.lst") (Join-Path $CPM "bios\cbios.asm")
if ($LASTEXITCODE -ne 0) { throw "asl failed on cbios.asm (exit $LASTEXITCODE)" }

Write-Host "== assembling console smoke test =="
& $ASL -i (Join-Path $CPM "bios") -o (Join-Path $BUILD "console_test.p") -L -olist (Join-Path $BUILD "console_test.lst") (Join-Path $CPM "bios\console_test.asm")
if ($LASTEXITCODE -ne 0) { throw "asl failed on console_test.asm (exit $LASTEXITCODE)" }

Write-Host "== assembling CP/M loader (boot/loader.asm) =="
& $ASL -i (Join-Path $CPM "bios") -o (Join-Path $BUILD "loader.p") -L -olist (Join-Path $BUILD "loader.lst") (Join-Path $CPM "boot\loader.asm")
if ($LASTEXITCODE -ne 0) { throw "asl failed on loader.asm (exit $LASTEXITCODE)" }

Write-Host "== assembling test .COM apps (testapps/) =="
& $ASL -o (Join-Path $BUILD "hello.p") -L -olist (Join-Path $BUILD "hello.lst") (Join-Path $CPM "testapps\hello.asm")
if ($LASTEXITCODE -ne 0) { throw "asl failed on hello.asm (exit $LASTEXITCODE)" }
& $ASL -o (Join-Path $BUILD "echo.p") -L -olist (Join-Path $BUILD "echo.lst") (Join-Path $CPM "testapps\echo.asm")
if ($LASTEXITCODE -ne 0) { throw "asl failed on echo.asm (exit $LASTEXITCODE)" }

Write-Host "== converting to binary (p2bin) =="
# p2bin -r takes "$START-$STOP" hex (no 'h' suffix); STOP is INCLUSIVE.
# Origins may be given as "9c00h", "0x9c00" or "9c00".
function ConvertTo-Int([string]$s) {
    $s = $s.Trim().ToLower()
    if ($s.StartsWith('0x')) { $s = $s.Substring(2) }
    elseif ($s.EndsWith('h')) { $s = $s.Substring(0, $s.Length - 1) }
    return [Convert]::ToInt32($s, 16)
}
function Range([int]$start, [int]$stop) {
    return '$' + ('{0:x4}' -f $start) + '-$' + ('{0:x4}' -f $stop)
}
$bdosStart = ConvertTo-Int $BdosOrigin
$ccpStart  = ConvertTo-Int $CcpOrigin
# BDOS/CCP fill their reserved region sizes (0xE00 / 0x800) in the layout.
& $P2BIN -l '$00' -r (Range $bdosStart ($bdosStart + 0xE00 - 1)) -o (Join-Path $BUILD "bdos.bin") (Join-Path $BUILD "bdos.p")
if ($LASTEXITCODE -ne 0) { throw "p2bin failed on bdos (exit $LASTEXITCODE)" }
& $P2BIN -l '$00' -r (Range $ccpStart ($ccpStart + 0x800 - 1)) -o (Join-Path $BUILD "ccp.bin") (Join-Path $BUILD "ccp.p")
if ($LASTEXITCODE -ne 0) { throw "p2bin failed on ccp (exit $LASTEXITCODE)" }
# CBIOS: let p2bin deduce the address range (EE00h..end) automatically -- robust
# as the BIOS grows with the disk driver (no hardcoded end to re-derive).
& $P2BIN -l '$00' -o (Join-Path $BUILD "cbios.bin") (Join-Path $BUILD "cbios.p")
if ($LASTEXITCODE -ne 0) { throw "p2bin failed on cbios (exit $LASTEXITCODE)" }
# CP/M loader (OS.BIN payload): D000h..end, p2bin deduces the range.
& $P2BIN -l '$00' -o (Join-Path $BUILD "loader.bin") (Join-Path $BUILD "loader.p")
if ($LASTEXITCODE -ne 0) { throw "p2bin failed on loader (exit $LASTEXITCODE)" }
# Test .COM apps: org 0100h; p2bin deduces the range -> raw .COM image.
& $P2BIN -l '$00' -o (Join-Path $BUILD "hello.bin") (Join-Path $BUILD "hello.p")
if ($LASTEXITCODE -ne 0) { throw "p2bin failed on hello (exit $LASTEXITCODE)" }
& $P2BIN -l '$00' -o (Join-Path $BUILD "echo.bin") (Join-Path $BUILD "echo.p")
if ($LASTEXITCODE -ne 0) { throw "p2bin failed on echo (exit $LASTEXITCODE)" }
# Console smoke-test ROM: 0000h..00FFh (code is ~145 bytes).
& $P2BIN -l '$00' -r (Range 0x0000 0x00FF) -o (Join-Path $BUILD "console_test.bin") (Join-Path $BUILD "console_test.p")
if ($LASTEXITCODE -ne 0) { throw "p2bin failed on console_test (exit $LASTEXITCODE)" }

if ($Test) {
    Write-Host "== running console smoke test =="
    python (Join-Path $CPM "tools\test_console.py")
    if ($LASTEXITCODE -ne 0) { throw "console smoke test failed (exit $LASTEXITCODE)" }
    python (Join-Path $CPM "tools\test_boot.py")
    if ($LASTEXITCODE -ne 0) { throw "CP/M boot test failed (exit $LASTEXITCODE)" }
}

Write-Host "== done =="
Get-ChildItem -LiteralPath $BUILD -Filter "*.bin" |
    Where-Object { $_.Name -in @('bdos.bin','ccp.bin','cbios.bin','console_test.bin','loader.bin','hello.bin','echo.bin') } |
    Select-Object Name, Length | Format-Table -AutoSize
