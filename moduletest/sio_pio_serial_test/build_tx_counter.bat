@echo off
REM Build Z80 SIO A TX counter stress test.

setlocal
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"

if not exist "%Z80ASM_EXE%" (
    echo ERROR: z80asm.exe not found:
    echo   %Z80ASM_EXE%
    exit /b 1
)

pushd "%~dp0"
echo Assembling TX counter test...
"%Z80ASM_EXE%" -b -l -m -s -o=sio_tx_counter_test.bin sio_tx_counter_test.asm
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo *** BUILD FAILED ***
    popd
    exit /b 1
)

echo.
echo Build successful: sio_tx_counter_test.bin
echo Terminal: 28800 8N1, no flow control.
echo Expected output: continuous HELLO 0000, HELLO 0001, ...
popd
endlocal

