@echo off
REM Assemble one standalone CTC/interrupt test ROM.

setlocal
set "TEST_NAME=%~1"
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"

if "%TEST_NAME%"=="" (
    echo ERROR: missing test base name.
    exit /b 2
)

if not exist "%Z80ASM_EXE%" (
    echo ERROR: z80asm.exe not found:
    echo   %Z80ASM_EXE%
    exit /b 1
)

if not exist "%~dp0%TEST_NAME%.asm" (
    echo ERROR: source not found: %TEST_NAME%.asm
    exit /b 1
)

pushd "%~dp0"
echo Assembling %TEST_NAME%...
"%Z80ASM_EXE%" -b -l -m -s -o=%TEST_NAME%.bin %TEST_NAME%.asm
if %ERRORLEVEL% NEQ 0 (
    echo *** BUILD FAILED: %TEST_NAME% ***
    popd
    endlocal
    exit /b 1
)

echo Build successful: %TEST_NAME%.bin
popd
endlocal
exit /b 0

