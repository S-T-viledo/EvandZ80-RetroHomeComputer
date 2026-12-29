# 8-bits Z80 SBC Hardware Emulator

A functional emulator of the 8-bits Z80 single-board computer. The Z80 runs
the board ROM, kernel, shell and applications. Peripherals advance in batches
of CPU T-states. Timing-sensitive measurements still require the board.

## Why hardware-only?

The emulator is written against the physical hardware (the GAL `.pld` source,
the schematics, the FPGA RTL, and the chip datasheets), not against the OS.
This means:

* Change the kernel? The emulator still works.
* Rewrite the shell? The emulator still works.
* Change the system-call ABI? The emulator still works.
* Run a different OS entirely? The emulator still works.

The same way an x86 emulator runs both Windows and Linux, this emulator runs
whatever software you put on the CF card -- as long as it talks to the hardware
the same way.

## Architecture

```
emulator/
  core/
    z80cpu.py       Z80 CPU wrapper (IM2, ticks, register access)
    bus.py          GAL_MEM + GAL_IO decode, ROM/RAM, I/O dispatch, INT line
    machine.py      Wires CPU + bus + devices + backends; run/step/reset
  devices/
    base.py         Peripheral base class
    ctc.py          Z8430 CTC (ports 08h-0Bh) -- 100 Hz tick, PS/2 clock
    sio.py          Z8430 SIO (ports 00h-03h) -- serial console
    pio.py          Z8431 PIO (ports 04h-07h) -- PS/2 keyboard, parallel I/O
    compact_flash.py ATA/PIF CF (ports 10h-1Fh) -- OS.BIN boot media
    gpu.py          Tang Nano 20K GPU (ports 40h-4Fh) -- text + 640x480x8
    w5100s.py       W5100S NIC (ports 50h-53h) -- 8-bit indirect bus
  backends/
    serial_backend.py  Host side of the SIO console (serial/stdio/file/scripted)
  ui/
    vga.py          GPU framebuffer renderer (headless PPM / PIL window)
    screen.py       GPU screen renderer (8x16 font text + RGB332 graphics)
    window.py       GUI window: screen + console + debugger panels
  debugger/
    core.py         Front-end agnostic debug session (step/break/regs/mem/disasm)
    cli.py          Interactive terminal debugger
  tests/
    test_gal_decode.py  GAL_MEM/GAL_IO truth-table tests
    test_boot.py        ROM boot smoke test
    test_devices.py     Peripheral register tests
    run_tests.py        Test runner
  __main__.py       CLI entry point (--gui / --debug / plain run)
```

## Debugging

Two front-ends share the same :mod:`emulator.debugger.core` session, so
breakpoints, stepping, registers, memory and disassembly behave identically in
both.

### Terminal debugger (for non-graphical programs)

Best for compilers, interpreters, daemons -- anything that doesn't need the
screen.  Runs in the console; the serial console can be wired to stdio at the
same time.

```bash
python -m emulator --debug
```

Commands at the `(z80)` prompt:

| Command | Meaning |
|---|---|
| `s` / `step` | single-step one instruction |
| `n` / `next` | step over (a CALL returns in one step) |
| `c` / `continue` | run until a breakpoint |
| `run [ticks]` | run N T-states (default: until breakpoint) |
| `b [addr]` | set / list breakpoints |
| `d addr` / `db` | delete one / all breakpoints |
| `r` / `registers` | show the register file |
| `x [addr] [count]` | hex dump memory (default: PC, 16 bytes) |
| `dis [addr] [count]` | disassemble (default: PC, 8 instructions) |
| `p expr` | evaluate an expression (regs, `[mem]`, `+ - * / & \| ^ << >>`) |
| `io` | show recent I/O port activity |
| `rom` | show ROM-enable / RAM state |
| `reset` | hardware reset |
| `q` | quit |

### GUI window (hardware-unified-v1)

Run from the repository root with a Python build that includes Tk.

```powershell
python -m pip install z80 Pillow sounddevice
python -m emulator --gui
```

The window loads `rom/bin/bootrom.bin` and builds an in-memory FAT16 card with
`software/bin/OS.BIN`, `SHELL.BIN` and the ZE files under `/BIN`. Restarting
discards changes. Supply your own images with the following options.

```powershell
python -m emulator --gui --rom rom/bin/bootrom.bin --cf cf.img --sd sd.img
```

* Click the GPU panel to capture the keyboard and mouse. The first click
  only captures. F12 releases both and focuses the debugger. Focus loss
  releases held keys and buttons. Use a US keyboard layout for punctuation.
* Type `RUN /BIN/PIXEL3.ZE` at the Shell prompt, drag a title bar, then press
  Q. Try `RUN /BIN/VOXEL.ZE` for relative mouse movement and WASD. The optional
  SD image is read-only. The SIO A entry sends a separate serial line on Enter.
* Text and graphics use a 640×480 RGB332 display. Keep the FPGA source tree
  alongside the emulator for the normal and bold 8×16 font ROM.
* Guest PSG writes drive the default audio device at 48 kHz. Use `--mute`
  to skip opening it. Missing sounddevice or a failed device open leaves
  the GUI usable. The host samples register state once per 512-frame block.
  Very short writes, phase, timing and audio/video sync can differ from the
  board. The mixer adds mono SD PCM at half gain.
* Break pauses execution. Use Step, StepOver, Run or Reset (then Run).
  The debugger accepts commands such as `b 0x1000`, `d 0x1000`, `r` and
  `dump 0xd000 64`. The CPU targets 7.3728 MHz subject to host performance.
  Keyboard bits use IM2 vector 44h and the mouse uses timed remote-mode
  exchanges on PIO A. These are functional models of the baseline drivers.

### Pack and mount a read-only SD image

All modes use the same launcher. Without --sd the slot is empty, even if
sd.img exists. The ROM and CF defaults are shared across GUI, debugger and
batch mode. Use --no-cf for a bare ROM boot. Custom CF images are used as-is.

~~~powershell
# Pack the local board fixtures once, then explicitly attach the image.
python -m emulator.tools.make_sd_image --board -o sd.img
python -m emulator --gui --sd sd.img
python -m emulator --debug --sd sd.img
python -m emulator --step --sd sd.img

# Alternatively, pack a flat directory of ASCII 8.3 files.
python -m emulator.tools.make_sd_image --source D:/TF -o custom.img
python -m emulator --gui --sd custom.img
~~~

The packer writes an MBR, a FAT32 partition, two FAT copies, FSInfo and a
backup boot sector. Files are contiguous. Choose an output outside the source
folder. Existing outputs are protected unless --force is given. Repack after
changing files or mount a folder directly with --sd D:/TF. The virtual CF
and the SD image are independent.

### Board media demo

With the local FPGA test outputs present, the default GUI card adds
`impl/gpu-v2-rgb565/CF/UNIFIED.ZE` unless software/bin already supplies it.
The explicit --board packer combines `impl/board320/TF` (RGB, AV and PCM),
`impl/gpu-v2-rgb565/TF/PHOTO.565` and `assets/cjk/hzk16_gb2312.bin`
as HZK16.FNT. All paths here are relative to the FPGA project.
Test binaries and media may be absent in a clean checkout.

Run `RUN /BIN/UNIFIED.ZE` from the guest shell. Use lowercase s to stop
and report the last picture or video frame check. Lowercase q exits.

| Key | SD root file | Format |
|---|---|---|
| 1 | PHOTO.RGB | 640×480 RGB332 |
| 2 | MOVIE.AV | 15 fps, each block has 320×240 RGB332, 3200 mono samples and 256 padding bytes |
| 3 | MUSIC.PCM | 48 kHz signed 16-bit little-endian mono, 4096-byte blocks |
| 4 | None | Guest PSG registers, can mix with PCM |
| 5 | PHOTO.565 | 640×480 RGB565 little-endian |

Use `--sd path/to/card.img` for a read-only FAT32 image with an MBR or
volume boot sector. Use `--sd path/to/folder` for a sparse virtual card
containing up to 127 root files with ASCII 8.3 names. Subdirectories and
long names are rejected to avoid silently omitting data. Use an image for a full directory tree.
Files are memory mapped. Close the emulator before replacing them.
Media lookup expects a contiguous file in the first root cluster. The
sector command also exposes arbitrary in-range LBAs to guest applications.
A 282752-byte HZK16.FNT sets the font-loaded bit. The built-in fallback
remains available without the file.

The audio callback advances the movie and PCM. Muted and headless runs use
emulated time. The emulator checks frame bytes in memory at simulated vblank.
It does not simulate SPI latency, SDRAM contention or HDMI signal integrity.

### Performance and verification

The GUI uses flat Z80 memory after ROM disable, reattaching the decoded
bus on reset. The status line shows CPU speed relative to the board,
changed images presented per second (low when idle), rasterizer, SD state
and audio. Native triangle, voxel and keyed sprite kernels compile on first
import with MSVC x64 Build Tools on Windows or cc on Unix. The library is
cached by source hash in emulator/devices/__pycache__. Without a compiler
the Python reference runs. Set `Z80_PURE_PYTHON=1` to force that renderer.

```powershell
python -m emulator.tools.benchmark
python -m unittest discover -s emulator/tests -q
python -m unittest emulator.tests.test_media -v
```

The board demo regression uses keyboard input and the local binary, checks
media status, frame checks and exit, and never opens an audio stream.
Unavailable local fixtures cause a skip. Synthetic media tests cover the
PCM boundary between frames, sector reads, FAT errors and format changes.

## Hardware contract (from `z80-os/common/hw.inc` and the GAL `.pld` files)

| Item | Value |
|---|---|
| CPU clock | 7.3728 MHz |
| ROM | 0000h-3FFFh (AT28C256), disabled by I/O write to C0h-FFh with D0=1 |
| RAM | 4000h-FFFFh (64 KiB, A16 tied low) |
| SIO | 00h-03h (console, 115200 8N1) |
| PIO | 04h-07h (PS/2 keyboard) |
| CTC | 08h-0Bh (100 Hz tick, PS/2 clock) |
| CF | 10h-1Fh (ATA/PIF, 8-bit) |
| GPU | 40h-4Fh (SLOT0, Tang Nano 20K) |
| W5100S | 50h-53h (SLOT1, 8-bit indirect bus) |
| Interrupts | IM2, daisy chain CTC(0x40) > SIO(0x50) > PIO(0x60), table at FE00h |

## Usage

### Run the emulator

```bash
# Boot the real ROM with a CF image, console on stdio:
python -m emulator --cf cf_image.img --stdio

# With a real serial port:
python -m emulator --rom rom.bin --cf cf.img --serial COM7

# Single-step (debug):
python -m emulator --rom rom.bin --cf cf.img --step
```

### Use as a library

```python
from emulator import Machine

rom = open("rom/bin/bootrom.bin", "rb").read()
cf  = open("cf_image.img", "rb").read()

m = Machine(rom=rom, cf_image=cf)
m.reset()
m.run()  # run forever
# or:
m.run_ticks(1_000_000)  # run 1M T-states
m.step()                # single-step one instruction
```

### Run the tests

```bash
python emulator/tests/run_tests.py
```

## Tools

### CF image builder

Builds a FAT16 CF disk image from the `z80-os/CFCONTENT/` directory tree.
The image includes the MBR, BPB, FAT16, root directory, and all files
(including the source tree under `/SRC/` for on-board compilation).

```bash
python -m emulator.tools.make_cf_image
```

Output: `z80-os/CFCONTENT/cf_image.img` (64 MiB).

### On-board kernel/shell build

Compiles the kernel and shell *on the emulated hardware* using the on-board
ASM.ZE and LINK.ZE, then replaces OS.BIN/SHELL.BIN in the CF image and
reboots to verify.

```bash
# 1. Prepare the kernel source in CFCONTENT (rewrites include paths):
python -m emulator.tools.prep_kernel_src

# 2. Rebuild the CF image:
python -m emulator.tools.make_cf_image

# 3. Build on-board and verify:
python -m emulator.tools.build_kernel_onboard
```

### App compilation test

Boots the OS and compiles each app with ASM.ZE + LINK.ZE to verify the
on-board toolchain works:

```bash
python -m emulator.tools.test_compile
```

### Bare-metal module tests

Runs all the `moduletest/` bare-metal tests (ROM disable, SIO, CTC, CF, etc.):

```bash
python -m emulator.tools.run_moduletests
```

### Interactive test runner

Runs a specific moduletest with scripted serial input:

```bash
python -m emulator.tools.run_interactive
```

### OS boot / shell drivers

```bash
# Boot and save serial output:
python -m emulator.tools.run_os_boot [ticks]

# Boot and drive the shell with commands:
python -m emulator.tools.run_os_shell [ticks_per_chunk] [num_chunks]
```

## Files

* `rom/bin/bootrom.bin` -- the frozen boot ROM (16 KiB)
* `z80-os/CFCONTENT/cf_image.img` -- the FAT16 CF disk image (built)
* `z80-os/CFCONTENT/OS.BIN` -- the kernel (loaded from CF at boot)
* `z80-os/CFCONTENT/SHELL.BIN` -- the shell (loaded by the kernel)
* `z80-os/CFCONTENT/APP/*.ZE` -- applications (loaded by the kernel from CF)
* `z80-os/CFCONTENT/SRC/` -- source tree (for on-board ASM.ZE compilation)
* `z80-os/CFCONTENT/KERNEL/` -- kernel source (for on-board build)
* `z80-os/CFCONTENT/COMMON/` -- common includes (for on-board build)
