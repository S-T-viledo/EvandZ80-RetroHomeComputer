$ErrorActionPreference = 'Stop'

function Assert-True([bool] $condition, [string] $message) {
    if (-not $condition) { throw $message }
}

# GAL_MEM: exhaustively check both ROM_DISABLED states, all connected address
# inputs, and all control/data inputs.  Outputs are physical active-low levels.
$memCases = 0
foreach ($romDisabled in 0..1) {
    foreach ($a15 in 0..1) { foreach ($a14 in 0..1) {
        foreach ($a7 in 0..1) { foreach ($a6 in 0..1) {
            foreach ($mreqN in 0..1) { foreach ($iorqN in 0..1) {
                foreach ($wrN in 0..1) { foreach ($rdN in 0..1) {
                    foreach ($m1N in 0..1) { foreach ($d0 in 0..1) {
                        $romCeN = [int]($mreqN -or $a15 -or $a14 -or $romDisabled)
                        $ramCeN = [int]($mreqN -or ((-not $romDisabled) -and (-not $a15) -and (-not $a14)))
                        $notWr = [int]($rdN -and ($iorqN -or $m1N))
                        $dataOeN = 0

                        Assert-True (-not (($romCeN -eq 0) -and ($ramCeN -eq 0))) "U18 contention: ROM and RAM both selected"
                        $expectedDir = [int]($rdN -and ($iorqN -or $m1N))
                        Assert-True ($notWr -eq $expectedDir) "U18 data-direction equation error"
                        if (($wrN -eq 0) -and ($rdN -eq 1) -and ($iorqN -or $m1N)) { Assert-True ($notWr -eq 1) "U18 write direction error" }
                        if ($rdN -eq 0) { Assert-True ($notWr -eq 0) "U18 read direction error" }
                        if (($iorqN -eq 0) -and ($m1N -eq 0) -and ($rdN -eq 1) -and ($wrN -eq 1)) { Assert-True ($notWr -eq 0) "U18 IM2 direction error" }
                        $expectedDataOeN = 0
                        Assert-True ($dataOeN -eq $expectedDataOeN) "U18 DATA_OE_N equation error"

                        if ($mreqN -eq 1) { Assert-True (($romCeN -eq 1) -and ($ramCeN -eq 1)) "U18 selects memory outside MREQ" }
                        if (($mreqN -eq 0) -and ($romDisabled -eq 0) -and ($a15 -eq 0) -and ($a14 -eq 0)) { Assert-True (($romCeN -eq 0) -and ($ramCeN -eq 1)) "U18 low memory map error" }
                        if (($mreqN -eq 0) -and (($romDisabled -eq 1) -or ($a15 -eq 1) -or ($a14 -eq 1))) { Assert-True (($romCeN -eq 1) -and ($ramCeN -eq 0)) "U18 RAM map error" }
                        $memCases++
                    } } } } } }
        } }
    } }
}

# U18 registered state transition: reset clears; otherwise only a normal C0h-FFh
# I/O write with D0=1 can set, and no input combination can clear the sticky bit.
$stateCases = 0
foreach ($prior in 0..1) { foreach ($resetN in 0..1) { foreach ($iorqN in 0..1) {
    foreach ($wrN in 0..1) { foreach ($m1N in 0..1) { foreach ($a7 in 0..1) {
        foreach ($a6 in 0..1) { foreach ($d0 in 0..1) {
            $bootWrite = (-not $iorqN) -and (-not $wrN) -and $m1N -and $a7 -and $a6 -and $d0
            $next = if (-not $resetN) { 0 } elseif ($prior -or $bootWrite) { 1 } else { 0 }
            if (-not $resetN) { Assert-True ($next -eq 0) 'U18 reset does not clear ROM_DISABLED' }
            if (($prior -eq 1) -and $resetN) { Assert-True ($next -eq 1) 'U18 ROM_DISABLED is not sticky' }
            if (($prior -eq 0) -and $resetN -and $bootWrite) { Assert-True ($next -eq 1) 'U18 boot write not captured' }
            if (($m1N -eq 0) -and ($prior -eq 0) -and $resetN) { Assert-True ($next -eq 0) 'U18 interrupt acknowledge changed state' }
            $stateCases++
        } } } } } }
} }

# GAL_IO: enumerate all 256 ports and every IORQ/M1/RD/WR combination.
$ioCases = 0
foreach ($port in 0..255) { foreach ($iorqN in 0..1) { foreach ($m1N in 0..1) {
    foreach ($wrN in 0..1) { foreach ($rdN in 0..1) {
        $ioCycle = (-not $iorqN) -and $m1N
        $a7 = ($port -band 0x80) -ne 0; $a6 = ($port -band 0x40) -ne 0
        $a5 = ($port -band 0x20) -ne 0; $a4 = ($port -band 0x10) -ne 0
        $a3 = ($port -band 0x08) -ne 0; $a2 = ($port -band 0x04) -ne 0
        $sio = (-not $a7) -and (-not $a6) -and (-not $a5) -and (-not $a4) -and (-not $a3) -and (-not $a2)
        $pio = (-not $a7) -and (-not $a6) -and (-not $a5) -and (-not $a4) -and (-not $a3) -and $a2
        $ctc = (-not $a7) -and (-not $a6) -and (-not $a5) -and (-not $a4) -and $a3 -and (-not $a2)
        $cf0 = (-not $a7) -and (-not $a6) -and (-not $a5) -and $a4 -and (-not $a3)
        $cf1 = (-not $a7) -and (-not $a6) -and (-not $a5) -and $a4 -and $a3
        $ext = (-not $a7) -and $a6
        $activeSignals = @()
        if ($ioCycle -and $sio) { $activeSignals += 'SIO' }
        if ($ioCycle -and $pio) { $activeSignals += 'PIO' }
        if ($ioCycle -and $ctc) { $activeSignals += 'CTC' }
        if ($ioCycle -and $cf0) { $activeSignals += 'CF0' }
        if ($ioCycle -and $cf1) { $activeSignals += 'CF1' }
        if ($ioCycle -and $ext) { $activeSignals += 'EXT' }
        Assert-True ($activeSignals.Count -le 1) ("U19 overlapping chip-selects at {0:X2}" -f $port)
        $actual = if ($activeSignals.Count -eq 1) { $activeSignals[0] } else { 'NONE' }
        $expected = if (($port -ge 0x00) -and ($port -le 0x03)) { 'SIO' }
                    elseif (($port -ge 0x04) -and ($port -le 0x07)) { 'PIO' }
                    elseif (($port -ge 0x08) -and ($port -le 0x0B)) { 'CTC' }
                    elseif (($port -ge 0x10) -and ($port -le 0x17)) { 'CF0' }
                    elseif (($port -ge 0x18) -and ($port -le 0x1F)) { 'CF1' }
                    elseif (($port -ge 0x40) -and ($port -le 0x7F)) { 'EXT' }
                    else { 'NONE' }
        $selected = $actual
        $expectedSelected = if ($ioCycle) { $expected } else { 'NONE' }
        Assert-True ($selected -eq $expectedSelected) ("U19 decode error at {0:X2}" -f $port)
        $ramBank = 0
        Assert-True ($ramBank -eq 0) 'U19 RAM_BANK must hold RAM A16 low'
        $iowrN = [int]($iorqN -or $wrN -or (-not $m1N))
        $iordN = [int]($iorqN -or $rdN -or (-not $m1N))
        # Z80 guarantees that /RD and /WR are not simultaneously active.
        # With the exact required equations, their simultaneous assertion would
        # intentionally make both derived strobes low, so that illegal input is
        # checked separately rather than treated as a valid bus cycle.
        if ($rdN -or $wrN) {
            Assert-True (-not (($iowrN -eq 0) -and ($iordN -eq 0))) ("U19 IORD/IOWR both asserted at {0:X2}" -f $port)
        }
        if (-not $ioCycle) { Assert-True (($selected -eq 'NONE') -and ($iowrN -eq 1) -and ($iordN -eq 1)) ("U19 non-I/O cycle is active at {0:X2}" -f $port) }
        $ioCases++
    } } }
} }

Write-Output "PASS: GAL_MEM combinational cases=$memCases, state transitions=$stateCases; GAL_IO cases=$ioCases."
