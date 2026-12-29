# C80 Graphics Library Demo

`MAIN.C` includes the C80 memory/string, `z8_*`, and FPGA GPU2 graphics sources
from `/SRC/C80/LIB`. `Z8C80.ASM` and `GFXC80.ASM` provide the C80 caller-cleanup
bridge to existing OS services and GPU2. The sample executes each API and
returns a nonzero RUN status if a helper or GPU command fails.

Build on the CF with:

```text
RUN /SRC/C80/GFXDEMO/BUILD.SH
RUN /SRC/C80/GFXDEMO/GFXDEMO.ZE
RUN /SRC/C80/GFXDEMO/DRAW.SH
RUN /SRC/C80/GFXDEMO/DRAW.ZE
```

The host equivalent is `apps\build_c80_clib.bat`. It runs C80X, C80, ASM and
LINK as Z80 applications and executes the linked demo against the real OS
kernel and FPGA GPU port/raster model.

Primitive calls demonstrated: `gfx_init`, `gfx_clear`, `gfx_fill_rect`,
`gfx_pixel`, `gfx_line`, `gfx_char`, `gfx_text`, `gfx_outline_rect`, `gfx_diamond`,
`gfx_stream`, `gfx_blit`, `gfx_blit_keyed`, `gfx_present`, and `gfx_shutdown`. The demo also
checks `memcpy`, overlap-safe `memmove`, `memset`, `strcpy`, `strlen`, `strcmp`,
`z8_diff80`, and clipped `z8_write_at`.

`DRAW.ASM` is an assembly-only client using `GFX_INIT`, `GFX_CLEAR`,
`GFX_FILL`, `GFX_LINE`, `GFX_CHAR`, `GFX_STREAM`, `GFX_BLIT_T`, `GFX_PRESENT`
and `GFX_SHUTDOWN`. It uses the same assembly backend and checks Carry.
The host verification also compiles/runs syscall, overlap/boundary, multi-packet
upload and GPU-error cases; cf files do not need those host test fixtures.
