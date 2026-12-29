param([string]$Bin = (Split-Path -Parent (Get-Command iverilog.exe -ErrorAction Stop).Source),[switch]$Loop)
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    python tools/sky_mesh.py
    if ($LASTEXITCODE) { throw 'Mesh generation failed' }
    python ../software/script/build_host.py ../software/src/app/gpu/VIEW.C impl/sky/JET.ZE ../software/src/app/gpu/JET.C impl/sky/AIRFRAME.C
    if ($LASTEXITCODE) { throw 'JET build failed' }
    python ../software/script/build_host.py ../software/src/app/gpu/VIEW.C impl/sky/SOLAR.ZE ../software/src/app/gpu/SOLAR.C impl/sky/ORBITS.C
    if ($LASTEXITCODE) { throw 'SOLAR build failed' }
    foreach ($app in @('BACH','ZTEST')) {
        python ../software/script/build_host.py "../software/src/app/gpu/$app.C" "impl/sky/$app.ZE"
        if ($LASTEXITCODE) { throw "$app build failed" }
    }
    python -u ../software/script/test_bach.py
    if ($LASTEXITCODE) { throw 'PSG application failed' }
    $options = @()
    if ($Loop) { $options += '--loop' }
    python -u ../software/script/test_sky.py @options
    if ($LASTEXITCODE) { throw 'Emulator failed' }
    python -u ../software/script/test_sky.py --depth
    if ($LASTEXITCODE) { throw 'Depth emulator failed' }
    $rtl = @(Select-String 'rtl/(\w+)\.v' scripts/build_unified.tcl |
        ForEach-Object { $_.Matches[0].Value })
    $rtl += 'sim/_gowin_prim_stubs.v'
    & "$Bin/iverilog.exe" -g2012 -s tb_wave -o impl/sky/wave.vvp sim/tb_wave.v rtl/mini_psg.v
    if ($LASTEXITCODE) { throw 'PSG compile failed' }
    & "$Bin/vvp.exe" impl/sky/wave.vvp
    if ($LASTEXITCODE) { throw 'PSG regression failed' }
    & "$Bin/iverilog.exe" -g2012 -s tb_pixel '-Ptb_pixel.BALL=2' -o impl/sky/test.vvp sim/tb_pixel.v sim/tb_gblit2.v $rtl
    if ($LASTEXITCODE) { throw 'RTL compile failed' }
    $log = & "$Bin/vvp.exe" impl/sky/test.vvp
    $log
    if ($LASTEXITCODE -or $log -notcontains 'SKY RTL PASS') { throw 'RTL replay failed' }
    & "$Bin/iverilog.exe" -g2012 -s tb_pixel '-Ptb_pixel.BALL=3' -o impl/sky/depth.vvp sim/tb_pixel.v sim/tb_gblit2.v $rtl
    if ($LASTEXITCODE) { throw 'Depth compile failed' }
    $log = & "$Bin/vvp.exe" impl/sky/depth.vvp
    $log
    if ($LASTEXITCODE -or $log -notcontains 'DEPTH RTL PASS') { throw 'Depth replay failed' }
} finally {
    Pop-Location
}
