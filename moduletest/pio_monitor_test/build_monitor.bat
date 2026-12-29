@echo off
REM Build Z80 serial monitor ROM.

setlocal
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"

if not exist "%Z80ASM_EXE%" (
    echo ERROR: z80asm.exe not found:
    echo   %Z80ASM_EXE%
    exit /b 1
)

pushd "%~dp0"
echo Assembling serial monitor...
"%Z80ASM_EXE%" -b -l -m -s -o=serial_monitor.bin serial_monitor.asm
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo *** BUILD FAILED ***
    popd
    exit /b 1
)

echo.
echo Build successful: serial_monitor.bin
echo Terminal: 28800 8N1, no flow control.
echo Type H or ? for monitor commands.
popd
endlocal

