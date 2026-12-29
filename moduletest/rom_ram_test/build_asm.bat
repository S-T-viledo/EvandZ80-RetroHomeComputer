@echo off
REM Build minimal Z80 memory map test (assembly version)
REM Suitable for very slow clocks (1Hz+) — no CRT/library overhead
REM
REM Requires: z80asm in PATH (from D:\z88dk\bin)
REM Output: memtest_asm.bin (raw binary for ROM programmer)

setlocal
set "Z88DK_BIN=D:\z88dk\bin"

if not exist "%Z88DK_BIN%\z80asm.exe" (
    echo ERROR: z80asm.exe not found at %Z88DK_BIN%
    echo Run D:\z88dk\set_env.bat first, or set PATH correctly.
    exit /b 1
)

echo Assembling memory map test...
"%Z88DK_BIN%\z80asm.exe" -b -o=memtest_asm.bin memtest.asm

if %ERRORLEVEL% NEQ 0 (
    echo.
    echo *** BUILD FAILED ***
    exit /b 1
)

echo.
echo ============================================
echo Build successful!
echo.
echo Output: memtest_asm.bin  (raw binary, burn to ROM at 0x0000)
echo.
echo Program size: ~340 bytes (fits easily in 16KB ROM)
echo.
echo LED Result Codes (at 1Hz, LEDs stay lit for seconds):
echo   PASS      - address 0x0003 (mostly dark LEDs)
echo   FAIL T1   - address 0x0100 (A8 lit)
echo   FAIL T2   - address 0x0110 (A8 + A4 lit)
echo   FAIL T3   - address 0x0120 (A8 + A5 lit)
echo   FAIL T4   - address 0x0130 (A8 + A4 + A5 lit)
echo   FAIL T5   - address 0x0140 (A8 + A6 lit)
echo   FAIL T6   - address 0x0150 (A8 + A4 + A6 lit)
echo.
echo At 1Hz clock, full test takes ~15 minutes.
echo At 1kHz clock, full test takes ~1 second.
endlocal
