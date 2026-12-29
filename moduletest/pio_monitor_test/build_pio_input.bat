@echo off
REM Build Z80 PIO input test ROM.

setlocal
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"

if not exist "%Z80ASM_EXE%" (
    echo ERROR: z80asm.exe not found:
    echo   %Z80ASM_EXE%
    exit /b 1
)

pushd "%~dp0"
echo Assembling PIO input test...
"%Z80ASM_EXE%" -b -l -m -s -o=pio_input_test.bin pio_input_test.asm
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo *** BUILD FAILED ***
    popd
    exit /b 1
)

echo.
echo Build successful: pio_input_test.bin
echo Terminal: 28800 8N1, no flow control.
echo Expected output: repeated PA=xx PB=xx lines.
popd
endlocal

