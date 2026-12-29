# EvandZ80 Retro Home Computer

Standalone source and firmware snapshot of the Z80 computer with Tang Nano 20K GPU.
Based on main 522392b and feature/cpm-port 2dd87b5 including the local CP/M library and BIOS updates.

## Run on a PC

Use Python 3.11+ with Pillow and Tk. From the repository root run
`python software/script/run_wizard.py --realtime` or launch `CPM/Run-Library.cmd` on Windows.
The latter builds the A-L disk image locally using the bundled binaries.
For a headless check run these commands in order.

    python software/script/run_wizard.py --test
    python CPM/tools/build_library.py --prebuilt
    python CPM/tools/test_library.py

## Hardware and software

- [Board baseline](HARDWARE-BASELINE.md) and [GAL logic](hardware/ATF22V10C). The original baseline tag and archive paths refer to the development repository.
- [Gowin FPGA](firmware) contains the board-tested native .fs and corresponding raw .bin. The .hex files are Intel HEX encodings of the binary files starting at address zero. Use .fs for Gowin programming.
- [Boot ROM](rom/bin) and [CF files](software/bin). Place OS.BIN and SHELL.BIN at the CF root and ZE programs with their DAT resources in BIN.
- [System and applications](software/README.md) with host prototypes under software/src/app. Install z88dk under z88dk/ for host builds. Supply FFmpeg separately for media conversion.
- [CP/M](CPM/README.md) includes the software library and SamaruX. For source builds run `powershell -ExecutionPolicy Bypass -File CPM/build.ps1 -Setup` then `python CPM/tools/build_library.py`.
- [Emulator](emulator/README.md) and [module tests](moduletest).

Third-party programs, archives, fonts and assets retain their respective licenses and rights. The repository MIT license applies only to original project contributions.
