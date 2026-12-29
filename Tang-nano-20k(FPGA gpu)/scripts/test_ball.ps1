param([string]$Bin = (Split-Path -Parent (Get-Command iverilog.exe -ErrorAction Stop).Source), [switch]$Loop)
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    python tools/ball_mesh.py
    if ($LASTEXITCODE) { throw 'Mesh generation failed' }
    python ../software/script/build_host.py ../software/src/app/gpu/BALL.C impl/ball/BALL.ZE impl/ball/MESH.C
    if ($LASTEXITCODE) { throw 'BALL build failed' }
    $options = @()
    if ($Loop) { $options += '--loop' }
    python ../software/script/test_ball.py @options
    if ($LASTEXITCODE) { throw 'BALL emulator failed' }
    $rtl = @(Select-String 'rtl/(\w+)\.v' scripts/build_unified.tcl |
        ForEach-Object { $_.Matches[0].Value })
    $rtl += 'sim/_gowin_prim_stubs.v'
    & "$Bin/iverilog.exe" -g2012 -s tb_pixel '-Ptb_pixel.BALL=1' -o impl/ball/test.vvp sim/tb_pixel.v sim/tb_gblit2.v $rtl
    if ($LASTEXITCODE) { throw 'RTL compile failed' }
    $log = & "$Bin/vvp.exe" impl/ball/test.vvp
    $log
    if ($LASTEXITCODE -or $log -notcontains 'BALL RTL PASS') { throw 'RTL replay failed' }
} finally {
    Pop-Location
}
