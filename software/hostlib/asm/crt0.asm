; Z8AP RAM startup: inherit the loader's SP/IM2/I/interrupt state.
; Application stack is C400h-C7FFh (1 KiB); SP starts at C800h.
; No serial initialization, heap, stdio, atexit, or alternate registers.
        module z8_crt0
        include "zcc_opt.def"
        defc crt0 = 1
        defc __crt_model = 0
        defc __crt_org_bss = 0
        defc __crt_org_graphics = 0
        defc __crt_org_far = 0
        org 0x1000
        extern _main, _h_exit
        public __Exit, l_dcal
        call _main
__Exit:
        jp _h_exit
l_dcal:
        jp (hl)

        ; Standard section ordering only. The loader zeroes the declared BSS;
        ; pack_c_app.py derives its exact size from the linker map.
        include "crt/classic/crt_section_standard.inc"
