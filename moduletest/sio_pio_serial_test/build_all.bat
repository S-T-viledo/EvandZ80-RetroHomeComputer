@echo off
REM Build all SIO A serial test ROM images in this folder.

setlocal
pushd "%~dp0"

call build_asm.bat
if %ERRORLEVEL% NEQ 0 goto failed

call build_tx_counter.bat
if %ERRORLEVEL% NEQ 0 goto failed

call build_echo.bat
if %ERRORLEVEL% NEQ 0 goto failed

echo.
echo ============================================
echo All SIO test ROMs built successfully.
echo   sio_pio_serial_test.bin  - slow HELLO smoke test
echo   sio_tx_counter_test.bin  - continuous TX counter test
echo   sio_echo_test.bin        - RX/TX echo test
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

