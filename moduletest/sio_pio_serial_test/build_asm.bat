@echo off
REM Build Z80 SIO/PIO serial test (assembly version)
REM
REM This script is intentionally not run yet. It uses the z80asm.exe located
REM inside this repository's z88dk folder.
REM
REM Output:
REM   sio_pio_serial_test.bin - raw binary for AT28C256 ROM programmer,
REM                             mapped at address 0000h

setlocal
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"

if not exist "%Z80ASM_EXE%" (
    echo ERROR: z80asm.exe not found:
    echo   %Z80ASM_EXE%
    exit /b 1
)

pushd "%~dp0"
echo Assembling SIO/PIO serial test...
echo Source dir: %CD%
echo z80asm: %Z80ASM_EXE%
"%Z80ASM_EXE%" -b -l -m -s -o=sio_pio_serial_test.bin sio_pio_serial_test.asm

if %ERRORLEVEL% NEQ 0 (
    echo.
    echo *** BUILD FAILED ***
    popd
    exit /b 1
)

echo.
echo ============================================
echo Build successful!
echo.
echo Output: sio_pio_serial_test.bin
echo Burn as raw ROM image at address 0000h.
echo Terminal: 28800 baud, 8 data bits, no parity, 1 stop bit, no flow control.
echo Expected output: repeated "HELLO Z80 SIO" lines.
echo ============================================
popd
endlocal
