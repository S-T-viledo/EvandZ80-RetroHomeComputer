@echo off
REM Build all tests into a clock-specific output directory.
REM Usage: build_variant.bat OUTPUT_DIR [CLOCK_DEFINE]

setlocal
set "OUTPUT_NAME=%~1"
set "CLOCK_DEFINE=%~2"
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"
set "OUTPUT_DIR=%~dp0build\%OUTPUT_NAME%"

if "%OUTPUT_NAME%"=="" (
    echo ERROR: missing output directory name.
    exit /b 2
)
if not exist "%Z80ASM_EXE%" (
    echo ERROR: z80asm.exe not found: %Z80ASM_EXE%
    exit /b 1
)
if not exist "%OUTPUT_DIR%" mkdir "%OUTPUT_DIR%"
if not exist "%OUTPUT_DIR%" (
    echo ERROR: cannot create output directory: %OUTPUT_DIR%
    exit /b 1
)

set "DEFINE_OPT="
if not "%CLOCK_DEFINE%"=="" set "DEFINE_OPT=-D=%CLOCK_DEFINE%"

pushd "%~dp0"
call :assemble ctc_tick_test
if %ERRORLEVEL% NEQ 0 goto failed
call :assemble sio_rx_interrupt_test
if %ERRORLEVEL% NEQ 0 goto failed
call :assemble ps2_keyboard_ctc_test
if %ERRORLEVEL% NEQ 0 goto failed
call :assemble ctc_sio_priority_test
if %ERRORLEVEL% NEQ 0 goto failed

echo Clock variant %OUTPUT_NAME% built successfully in:
echo   %OUTPUT_DIR%
popd
endlocal
exit /b 0

:assemble
echo Assembling %~1 [%OUTPUT_NAME%]...
"%Z80ASM_EXE%" -b -l -m -s %DEFINE_OPT% -O="%OUTPUT_DIR%" -o=%~1.bin %~1.asm
exit /b %ERRORLEVEL%

:failed
echo *** BUILD FAILED: clock variant %OUTPUT_NAME% ***
popd
endlocal
exit /b 1

