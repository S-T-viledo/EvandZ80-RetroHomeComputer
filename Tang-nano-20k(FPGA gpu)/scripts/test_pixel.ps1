param([string]$Bin = (Split-Path -Parent (Get-Command iverilog.exe -ErrorAction Stop).Source))
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    python ../software/script/build_host.py ../software/src/app/gpu/PIXEL.C impl/desk/PIXEL3.ZE ../software/src/app/gpu/FILES.C
    if ($LASTEXITCODE) { throw 'PIXEL build failed' }
    python ../software/script/test_pixel.py
    if ($LASTEXITCODE) { throw 'PIXEL emulator failed' }
    python ../software/script/test_pixel_keyboard.py
    if ($LASTEXITCODE) { throw 'PIXEL PS/2 failed' }
    $rtl = @(Select-String 'rtl/(\w+)\.v' scripts/build_unified.tcl |
        ForEach-Object { $_.Matches[0].Value })
    $rtl += 'sim/_gowin_prim_stubs.v'
    $media = @($rtl -notmatch 'unified_card')
    & "$Bin/iverilog.exe" -g2012 -s tb_sector -o impl/desk/sector.vvp sim/tb_sector.v sim/tb_unified_media.v $media
    if ($LASTEXITCODE) { throw 'Sector compile failed' }
    & "$Bin/vvp.exe" impl/desk/sector.vvp
    if ($LASTEXITCODE) { throw 'Sector test failed' }
    & "$Bin/iverilog.exe" -g2012 -s tb_scroll -o impl/desk/scroll.vvp sim/tb_scroll.v $rtl
    if ($LASTEXITCODE) { throw 'Scanout compile failed' }
    & "$Bin/vvp.exe" impl/desk/scroll.vvp
    if ($LASTEXITCODE) { throw 'Scanout failed' }
    & "$Bin/iverilog.exe" -g2012 -s tb_pixel -o impl/desk/test.vvp sim/tb_pixel.v sim/tb_gblit2.v $rtl
    if ($LASTEXITCODE) { throw 'RTL compile failed' }
    $log = & "$Bin/vvp.exe" impl/desk/test.vvp
    $log
    if ($LASTEXITCODE -or !($log -match 'PIXEL RTL PASS')) { throw 'RTL replay failed' }
} finally { Pop-Location }
