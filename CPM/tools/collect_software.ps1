# tools/collect_software.ps1 -- collect the runnable CP/M software tree into a
# manifest the volume packer consumes.
#
# CPM/software mixes Z80 CP/M binaries with 16-bit / other-CPU tooling
# (COMPUPRO, 8086, 68K, CDOS, MPM, ...) and many names are too long or carry
# characters CP/M cannot represent.  This script:
#   1. walks CPM/software recursively, skipping every *_originals directory;
#   2. keeps only runnable extensions (.COM .CMD .SUB .OVL .OVR);
#   3. normalises each name to 8.3, keeping the largest file per name;
#   4. drops non-Z80 tooling, then back-fills names lost by that filter;
#   5. writes a tab-separated manifest + totals to build/software_manifest.txt.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File CPM\tools\collect_software.ps1
param(
    [string]$Root = (Join-Path $PSScriptRoot "..\software"),
    [string]$Out  = (Join-Path $PSScriptRoot "..\build\software_manifest.txt"),
    [switch]$IncludeZeroLength
)
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path -LiteralPath $Root).Path
$RunExts = @(".com", ".cmd", ".sub", ".ovl", ".ovr")
$BlockSize  = 2048     # DSK_BSH=4
$ExtentSize = 16384    # DSK_EXM=0 -> 8 blocks per extent
$NonZ80 = ('compupro|tools86|8086|68K|816|CPM86|CCPM86|CDOS|MPM|' +
           'DIS8086|DIS68|DIS8048|DIS6502|DIS6803|RASM86|LINK86|LIB86|LU\.CMD|INDEXER')

function Get-N83 {
    param([string]$Name)
    $p = $Name.Split(".")
    $b = $p[0]
    $e = if ($p.Count -gt 1) { $p[-1] } else { "" }
    $b = ($b -replace "[^A-Za-z0-9]", "")
    $e = ($e -replace "[^A-Za-z0-9]", "")
    if ($b.Length -gt 8) { $b = $b.Substring(0, 8) }
    if ($e.Length -gt 3) { $e = $e.Substring(0, 3) }
    ($b.ToUpper() + "." + $e.ToUpper()).TrimEnd(".")
}

$all = Get-ChildItem -LiteralPath $Root -Recurse -File -Force |
       Where-Object { $_.FullName -notlike "*_originals*" }
$run = @($all | Where-Object { $RunExts -contains $_.Extension.ToLower() })
$keep = @($run | Group-Object { Get-N83 $_.Name } |
          ForEach-Object { $_.Group | Sort-Object Length -Descending | Select-Object -First 1 })
$z80 = @($keep | Where-Object { $_.FullName -notmatch $NonZ80 })
$z80Keys = @{}
$z80 | ForEach-Object { $z80Keys[(Get-N83 $_.Name)] = $true }

$lostKeys = @{}
$keep | Where-Object { $_.FullName -like "$Root\systems\compupro*" } |
       ForEach-Object { Get-N83 $_.Name } |
       Where-Object { -not $z80Keys.ContainsKey($_) } |
       Sort-Object -Unique | ForEach-Object { $lostKeys[$_] = $true }

$backfilled = @()
if ($lostKeys.Count -gt 0) {
    $alt = @($run | Where-Object {
            $lostKeys.ContainsKey((Get-N83 $_.Name)) -and $_.FullName -notmatch $NonZ80 } |
            Sort-Object Length -Descending)
    $seen = @{}
    foreach ($f in $alt) {
        $k = Get-N83 $f.Name
        if (-not $seen.ContainsKey($k)) { $seen[$k] = $true; $z80 += $f; $backfilled += $f }
    }
}

$final = @($z80) | Sort-Object { Get-N83 $_.Name }
$zeroLen = @($final | Where-Object { $_.Length -eq 0 })
if (-not $IncludeZeroLength) { $final = @($final | Where-Object { $_.Length -gt 0 }) }

$rows = foreach ($f in $final) {
    $n = Get-N83 $f.Name
    $d = $n.IndexOf(".")
    [pscustomobject]@{
        Name = $n.Substring(0, $d); Ext = $n.Substring($d + 1)
        Size = $f.Length
        Blocks = [math]::Ceiling($f.Length / $BlockSize)
        Extents = [math]::Max(1, [math]::Ceiling($f.Length / $ExtentSize))
        Path = $f.FullName
    }
}
$tb = ($rows | Measure-Object Size -Sum).Sum
$bl = ($rows | Measure-Object Blocks -Sum).Sum
$ex = ($rows | Measure-Object Extents -Sum).Sum
if (-not $tb) { $tb = 0 }; if (-not $bl) { $bl = 0 }; if (-not $ex) { $ex = 0 }

$L = New-Object System.Collections.Generic.List[string]
$L.Add("# CP/M software manifest")
$L.Add("# generated : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
$L.Add("# root      : $Root")
$L.Add("# blocksize : $BlockSize  (DSK_BSH=4)")
$L.Add("# extent    : $ExtentSize  (DSK_EXM=0, 8 blocks per extent)")
$L.Add("# columns   : name<TAB>ext<TAB>size<TAB>blocks<TAB>extents<TAB>path")
foreach ($r in $rows) {
    $L.Add(("{0}`t{1}`t{2}`t{3}`t{4}`t{5}" -f $r.Name,$r.Ext,$r.Size,$r.Blocks,$r.Extents,$r.Path))
}
$L.Add("# files     : $($rows.Count)")
$L.Add("# bytes     : $tb")
$L.Add("# blocks    : $bl")
$L.Add("# dirents   : $ex")
$L.Add("# backfilled: $($backfilled.Count)")
if ($zeroLen.Count -gt 0) {
    $L.Add("# skipped zero-length files: $($zeroLen.Count)")
    foreach ($z in $zeroLen) { $L.Add("#   " + $z.FullName) }
}
$outDir = Split-Path -Parent $Out
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
}
[System.IO.File]::WriteAllLines($Out, $L, (New-Object System.Text.UTF8Encoding($false)))
Write-Host "wrote $Out"
Write-Host ("  files={0} bytes={1} blocks={2} dirents={3} backfilled={4}" -f $rows.Count,$tb,$bl,$ex,$backfilled.Count)
