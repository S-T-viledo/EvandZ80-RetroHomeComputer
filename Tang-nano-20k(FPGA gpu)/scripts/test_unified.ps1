param([string]$Bin = (Split-Path -Parent (Get-Command iverilog.exe -ErrorAction Stop).Source),
      [string]$Commands, [string]$Frame, [string]$Photo)
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    New-Item -ItemType Directory -Force tmp/unified | Out-Null
    $rtl = @(Select-String 'rtl/(\w+)\.v' scripts/build_unified.tcl |
        ForEach-Object { $_.Matches[0].Value })
    $rtl += 'sim/_gowin_prim_stubs.v'
    & "$Bin/iverilog.exe" -g2005 -s z80_gpu_unified_top -o tmp/unified/design.vvp $rtl
    if ($LASTEXITCODE) { throw 'RTL elaboration failed' }
    $tests = @('tb_sdram_read','tb_host_v2','tb_text_mode','tb_cjk','tb_gblit2','tb_i2s_data',
               'tb_unified_top','tb_unified_media','tb_unified_spi','tb_unified_large',
               'tb_media_check','tb_unified_hdmi','tb_unified_photo','tb_unified_retry','tb_unified_rate',
               'tb_rgb565','tb_hdmi565','tb_gblit565','tb_fb565')
    [IO.File]::WriteAllBytes((Join-Path (Get-Location) 'tmp/unified/spi.img'), [byte[]]::new(9216))
    [IO.File]::WriteAllBytes((Join-Path (Get-Location) 'tmp/unified/rate.img'), [byte[]]::new(88576))
    if ($Commands -and $Frame) { $tests += 'tb_voxel' }
    foreach ($name in $tests) {
        $sources = $rtl
        if ($name -eq 'tb_gblit565') { $bench = 'sim/tb_gblit2.v' }
        elseif ($name -eq 'tb_hdmi565') { $bench = 'sim/tb_unified_hdmi.v' }
        else { $bench = "sim/$name.v" }
        if ($name -eq 'tb_sdram_read') { $sources += 'sim/sdram_model.v' }
        if ($name -in @('tb_cjk','tb_rgb565','tb_unified_top','tb_unified_media')) { $sources = $rtl -notmatch 'unified_card' }
        if ($name -in @('tb_cjk','tb_rgb565','tb_unified_top')) { $sources += 'sim/tb_unified_media.v' }
        if ($name -in @('tb_unified_spi','tb_unified_retry','tb_unified_rate')) { $sources += 'sim/sd_card_file_model.v' }
        if ($name -in @('tb_rgb565','tb_unified_top')) { $sources += 'sim/sdram_model.v' }
        $out = "tmp/unified/$name.vvp"
        & "$Bin/iverilog.exe" -g2012 -s $name -o $out $bench $sources
        if ($LASTEXITCODE) { throw "Compile failed for $name" }
        $opts = @("+CMDS=$Commands", "+FRAME=$Frame")
        if ($name -eq 'tb_rgb565' -and $Photo) { $opts += "+PHOTO=$Photo" }
        $log = & "$Bin/vvp.exe" $out $opts
        $log | Select-Object -Last 4
        if ($LASTEXITCODE -or !($log -match 'PASS') -or ($log -match 'FAIL|FATAL')) {
            throw "Simulation failed for $name"
        }
    }
} finally { Pop-Location }
