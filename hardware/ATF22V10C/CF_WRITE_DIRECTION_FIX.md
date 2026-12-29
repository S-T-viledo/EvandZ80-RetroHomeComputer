# CF write hold timing fix (U18 revision 04)

## Evidence

The Z80 CF write/verify/restore diagnostic was intermittent with a genuine
SanDisk CompactFlash card:

- Some runs returned pattern verify error 2F; byte 0 remained the original
  value (`expected=00`, `actual=1A`) while ATA status was 50h and error 00h.
- Some runs passed completely.
- One run returned restore-compare error 31, followed by another passing run.
- The same behavior existed before the GPU card was installed.
- CF reads and Windows writes were reliable; GPU traffic through the shared
  U32 data buffer was also reliable after its FPGA-side capture fix.

This excludes a permanently read-only card and makes a broken U32 unlikely.
The intermittent edge-sensitive symptom matches a bus-direction hold violation.

## Cause

U32 SN74HCT245 has A=CPU data and B=system data. The original U18 equation was:

```text
NOT_WR = !WR_N
```

During an I/O write, `/IOWR` and CPU `/WR` deassert on the same edge. Therefore
U32 changed from A->B to B->A exactly when the CF card latches data at the
`/IOWR` rising edge. The card could complete the ATA command without ERR while
capturing unstable data or failing to commit the intended sector.

## Revision 04 equations

The PCB net remains named `NOT_WR`, but it is now a data-direction function:

```text
NOT_WR = RD_N & (IORQ_N # M1_N)
DATA_OE_N = 0
```

- Normal write and idle: A->B (CPU->system).
- Normal read: B->A.
- IM2 acknowledge (`IORQ_N=0, M1_N=0`): B->A for the interrupt vector.
- U32 remains enabled so CF write data is not cut off on `/IOWR` rising. In
  idle, the Z80 data pins are high impedance and no system device is selected.

This keeps data direction stable across the complete CF write trailing edge
without changing memory mapping, ROM disable, chip selects or interrupt logic.

## Build verification

WinCUPL 5.0a compiled and simulated `GAL_MEM.pld` revision 04 successfully.
The generated equations contain:

```text
NOT_WR = IORQ_N & RD_N # M1_N & RD_N
DATA_OE_N = 0
```

`verify_logic.ps1` exhaustively passed 2,048 combinational U18 cases, 256
registered-state transitions and 4,096 U19 cases. It checks normal read/write,
idle and IM2 direction explicitly.

Programming file:

```text
GAL_MEM.jed
size: 2,072 bytes
SHA-256: 81F6CC3330AD27EFAB4EE6646F7F4D9BBEF4B2809FB6CF48EE52694DC7593F73
JEDEC fuse checksum: 5C22
```

Program only mainboard U18 with this file. U19/GAL_IO is unchanged. In XGPro,
select the actual ATF22V10C package/device; `g22v10` is only WinCUPL's logical
target name.

## Hardware retest

1. Back up/reformat the CF as needed and copy the matched OS.BIN/SHELL.BIN.
2. Power off before reinstalling U18 and CF.
3. Run CFTEST with uppercase W several times. No 2F or 31 is acceptable.
4. Then test `MD TEST`, `DIR`, `RD TEST`, `COPY`, and Windows CHKDSK on a
   backed-up card.
5. If failures remain, capture U32 pin 1 DIR, pin 19 OE, CF `/IOWR`, `/IORD`
   and D0/D7. DIR should stay high through `/IOWR` rising; `/IORD` must remain
   high during the 512-byte write data phase.

Do not treat a PASS following error 31 as restoration of the original sector:
that later run backs up whatever contents were present at its own start.
