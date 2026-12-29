#!/usr/bin/env python3
"""Rebuild BASIC.ZE from modified source on-target, then run expression tests."""
import struct
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO))

ROM = (REPO / "z80-os/rom/bin/z80_os_boot_rom_v2.bin").read_bytes()
CF_IMG = (REPO / "software/cf_image.img").read_bytes()

from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend


def stage_a():
    """Rebuild BASIC from modified source on-target. Returns the payload bytes."""
    m = Machine(rom=ROM, cf_image=bytearray(CF_IMG))
    b = ScriptedBackend()
    m.set_serial_backend(b)
    m.run_ticks(14_000_000)  # boot to shell
    for line in [
        "CD /SRC/APP/BASIC",
        "DEL TESTB.RAW",
        "RUN /BIN/ASM.ZE BASIC.ASM TESTB.RAW",
        "DEL TESTB.NEW",
        "RUN /BIN/LINK.ZE BASIC.LST TESTB.NEW",
    ]:
        b.push_line(line)
        m.run_ticks(90_000_000)
    out = b.text()
    print("===== Stage A console output (tail) =====")
    print(out[-3000:])
    print("==========================================")
    # The linker wrote TESTB.NEW (a .ZE) into /SRC/APP/BASIC. Read it back.
    ze = read_file_from_cf(m.cf._media, "TESTB.NEW")
    m.close()
    if ze[:4] != b"Z8AP":
        raise RuntimeError(f"TESTB.NEW is not a ZE: {ze[:16]!r}")
    psize = struct.unpack_from("<H", ze, 8)[0]
    payload = ze[16:16 + psize]
    return payload


def read_file_from_cf(media, name):
    """Walk the FAT16 volume in `media` and return the first file named `name`."""
    SECTOR = 512
    boot = media.find(b"MSDOS5.0")
    if boot < 0:
        raise RuntimeError("FAT16 boot sector not found")
    vol0 = (boot // SECTOR) * SECTOR
    bpb = media[vol0:vol0 + SECTOR]
    spc = bpb[13]
    reserved = struct.unpack_from("<H", bpb, 14)[0]
    num_fats = bpb[16]
    root_entries = struct.unpack_from("<H", bpb, 17)[0]
    fat_size = struct.unpack_from("<H", bpb, 22)[0]
    root_sec = reserved + num_fats * fat_size
    data_sec = root_sec + (root_entries * 32 + SECTOR - 1) // SECTOR

    def fat(cluster):
        off = vol0 + root_sec * SECTOR + cluster * 2
        return struct.unpack_from("<H", media, off)[0]

    def read_cluster(cluster):
        off = vol0 + (data_sec + (cluster - 2) * spc) * SECTOR
        return media[off:off + SECTOR]

    def collect(first_cluster):
        data = bytearray()
        fc = first_cluster
        while fc < 0xFF0:
            data += read_cluster(fc)
            fc = fat(fc)
        return bytes(data)

    def scan_dir(dcluster, depth=0):
        if depth > 8:
            return None
        entries = []
        c = dcluster
        while c < 0xFF0:
            sec = read_cluster(c)
            for i in range(SECTOR // 32):
                e = sec[i * 32:(i + 1) * 32]
                if e[0] in (0x00, 0xE5):
                    continue
                entries.append(e)
            c = fat(c)
        for e in entries:
            attr = e[11]
            stem = e[0:8].rstrip(b"\x00")
            ext = e[8:11].rstrip(b"\x00")
            full = (stem + (b"." + ext if ext else b"")).decode("ascii", "replace")
            fc = struct.unpack_from("<H", e, 26)[0]
            if attr & 0x10:
                sub = scan_dir(fc, depth + 1)
                if sub is not None:
                    return sub
            elif full.upper() == name.upper():
                return collect(fc)
        return None

    dirs = []
    for i in range(root_entries):
        base = vol0 + root_sec * SECTOR + i * 32
        e = media[base:base + 32]
        if e[0] in (0x00, 0xE5):
            continue
        if e[11] & 0x10:
            dirs.append(struct.unpack_from("<H", e, 26)[0])
    for dcluster in dirs:
        found = scan_dir(dcluster)
        if found is not None:
            return found
    raise RuntimeError(f"{name} not found on CF")


def stage_b(payload):
    """Run the rebuilt payload against the mocked console with expression tests."""
    from z80 import Z80Machine

    APP_BASE = 0x1000
    APP_STACK = 0xC800
    DISPATCH = 0x0200
    SENTINEL = 0x0070
    SCRIPT = 0x0400
    SCRIPT_PTR = 0x00F0
    CAPTURE = 0x0800
    CAPTURE_PTR = 0x00F2
    SYS_PUTC, SYS_PUTS, SYS_GETC, SYS_EXIT = 0, 1, 2, 32

    def le(v):
        return struct.pack("<H", v)

    def mock_image(script):
        image = bytearray(0x1000)
        image[8:11] = b"\xc3" + le(DISPATCH)
        image[0x70:0x73] = b"\xc3" + le(SENTINEL)

        def emit(at, code):
            image[at:at + len(code)] = code

        putc = 0x0280
        emit(putc, b"\xe5\x2a" + le(CAPTURE_PTR) + b"\x7b\x77\x23\x22" + le(CAPTURE_PTR) + b"\xe1\xaf\xc9")
        puts = 0x0290
        emit(puts, b"\xe5\x7e\xb7\x28\x0e\xf5\x2a" + le(CAPTURE_PTR) + b"\xf1\x77\x23\x22" + le(CAPTURE_PTR) + b"\xe1\x23\x18\xed\xe1\xaf\xc9")
        getc = 0x02B0
        emit(getc, b"\x2a" + le(SCRIPT_PTR) + b"\x7e\x23\x22" + le(SCRIPT_PTR) + b"\x6f\xaf\xc9")
        exit_app = 0x02C0
        emit(exit_app, b"\xc3" + le(SENTINEL))
        dispatch = bytearray()
        targets = []
        for svc in (SYS_PUTC, SYS_PUTS, SYS_GETC, SYS_EXIT):
            dispatch += b"\xfe" + bytes([svc]) + b"\xca\x00\x00"
            targets.append(len(dispatch) - 2)
        dispatch += b"\xaf\x37\xc9"
        handlers = [putc, puts, getc, exit_app]
        for offset, target in zip(targets, handlers):
            dispatch[offset:offset + 2] = le(target)
        emit(DISPATCH, dispatch)
        emit(SCRIPT, script)
        emit(SCRIPT_PTR, le(SCRIPT))
        emit(CAPTURE_PTR, le(CAPTURE))
        return image

    session = (
        b'PRINT 2+3\r'
        b'PRINT 10*4\r'
        b'PRINT 20/4\r'
        b'LET A=7\r'
        b'PRINT A\r'
        b'PRINT 2+3*4\r'
        b'PRINT (2+3)*4\r'
        b'PRINT 10-4-3\r'
        b'PRINT SQR(16)\r'
        b'PRINT ABS(5)\r'
        b'PRINT INT(7)\r'
        b'PRINT 3.14\r'
        b'PRINT 1+1.5\r'
        b'LET X$="HI"\r'
        b'PRINT LEN(X$)\r'
        b'PRINT CHR$(65)\r'
        b'NEW\r'
        b'Q\r'
    )

    cpu = Z80Machine()
    cpu.set_memory_block(0, mock_image(session))
    cpu.set_memory_block(APP_BASE, payload)
    cpu.sp = APP_STACK
    cpu.pc = APP_BASE
    cpu.ticks_to_stop = 20_000_000
    for _ in range(100):
        cpu.run()
        if cpu.pc == SENTINEL:
            break
    end = cpu.memory[CAPTURE_PTR] | (cpu.memory[CAPTURE_PTR + 1] << 8)
    output = bytes(cpu.memory[CAPTURE:end])
    print("===== Stage B console output =====")
    print(output.decode("ascii", "replace"))
    print("=================================")
    return output.decode("ascii", "replace")


if __name__ == "__main__":
    import time
    t0 = time.time()
    print("Stage A: rebuilding BASIC from modified source on-target...")
    payload = stage_a()
    print(f"[{time.time()-t0:.1f}s] Rebuilt payload: {len(payload)} bytes")
    print("Stage B: running expression tests...")
    out = stage_b(payload)
    checks = [
        ("addition 2+3 -> 5", "\r\n5\r\n" in out),
        ("multiplication 10*4 -> 40", "\r\n40\r\n" in out),
        ("division 20/4 -> 5", "\r\n5\r\n" in out),
        ("precedence 2+3*4 -> 14", "\r\n14\r\n" in out),
        ("parens (2+3)*4 -> 20", "\r\n20\r\n" in out),
        ("variable A -> 7", "\r\n7\r\n" in out),
        ("no ?SYNTAX", "?SYNTAX" not in out),
    ]
    print("\n===== Results =====")
    ok = True
    for name, passed in checks:
        print(f"  [{'PASS' if passed else 'FAIL'}] {name}")
        ok = ok and passed
    sys.exit(0 if ok else 1)


