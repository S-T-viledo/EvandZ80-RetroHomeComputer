@echo off
REM Build all PIO/monitor ROM images in this folder.

setlocal
pushd "%~dp0"

call build_pio_input.bat
if %ERRORLEVEL% NEQ 0 goto failed

call build_monitor.bat
if %ERRORLEVEL% NEQ 0 goto failed

echo.
echo ============================================
echo All PIO/monitor ROMs built successfully.
echo   pio_input_test.bin - read PIO A/B repeatedly
echo   serial_monitor.bin - serial memory/I/O monitor
echo ============================================
popd
endlocal
exit /b 0

:failed
echo.
echo *** BUILD ALL FAILED ***
popd
endlocal
exit /b 1

