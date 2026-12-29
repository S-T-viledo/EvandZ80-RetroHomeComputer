; Read-only FAT16 service aggregator. Submodules share state.inc but expose
; only the fat16_* entry points used by the loader and syscall layer.

        include "/SRC/KERNEL/FAT16/CORE.ASM"
        include "/SRC/KERNEL/FAT16/ALLOCATE.ASM"
        include "/SRC/KERNEL/FAT16/DIR.ASM"
        include "/SRC/KERNEL/FAT16/PATH.ASM"
        include "/SRC/KERNEL/FAT16/FILE.ASM"
        include "/SRC/KERNEL/FAT16/MUTATE.ASM"
        include "/SRC/KERNEL/FAT16/WRITE.ASM"
