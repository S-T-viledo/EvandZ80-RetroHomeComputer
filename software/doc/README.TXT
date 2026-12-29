SOFTWARE: SELF-HOSTED DEVELOPMENT TREE
=====================================

This tree is the on-target development environment for the Z80 computer.
It is designed to be copied to the CompactFlash card and used without a
modern PC: source, compiler, linker, user C library, build scripts and docs
all live on the CF card.

Layout
------
  BIN/    OS.BIN, SHELL.BIN and every .ZE tool/application
  SRC/
    COMMON/    stable ABI / hardware / error / format headers, shared ASM
    KERNEL/    kernel and SHELL sources (never includes app code)
    APP/
      COMPILER/ ASM, LINK, C80X, C80 sources and link manifests
      HELLO/    first lib80 example
      TEMPLATE/ copy this for a new program
      LEGACY/   old programs kept for reference (host-only, not in CF image)
  LIB80/  user C library (headers, C sources, ASM bridge)
  DOC/    these documents
  SH/     Z80 Shell command scripts (build/run on target)
  SCRIPT/ host-side Python helpers (NOT copied to the CF image)

Decoupling rule
---------------
KERNEL/ and APP/ never include each other. Both may include only the neutral
contract headers under SRC/COMMON/ and the user library under LIB80/.

Boot note
---------
The frozen boot ROM loads OS.BIN from the CF root, and the kernel loads
SHELL.BIN from the CF root. The image builder therefore places OS.BIN and
SHELL.BIN both in BIN/ and at the root; all other files keep the layout above.

Build the image on the host:
  python software/script/make_cf.py
Then boot with the emulator using the produced software/cf_image.img.

See LAYOUT.TXT, PROGRAM.TXT, BUILD.TXT and BASIC.TXT for details.
