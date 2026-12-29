# Z80 GPU 3D implementation plan

The active 3D plan is maintained with the OS/GPU API documentation:

- [GPU3D_PLAN.md](../../z80-os/docs/GPU3D_PLAN.md)

The first target is an FPGA-assisted fixed-point column renderer. It is the
shared foundation for a driving game and a later reduced-resolution voxel
renderer; existing GPU2 commands and system calls remain unchanged.
