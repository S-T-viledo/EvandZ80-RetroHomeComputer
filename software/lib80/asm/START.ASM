; lib80 program entry: call main(), then return main's int to the Shell as the
; application exit status (SYS_APP_EXIT_STATUS, service 41).
PUBLIC START
EXTERN _C_MAIN
START:
        CALL _C_MAIN
        LD E,L
        LD A,41
        RST 8
L80_START_HALT:
        JP L80_START_HALT
