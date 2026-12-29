@echo off
REM Build both supported oscillator variants.

setlocal
pushd "%~dp0"

call build_all_18432.bat
if %ERRORLEVEL% NEQ 0 goto failed
call build_all_36864.bat
if %ERRORLEVEL% NEQ 0 goto failed

echo.
echo ============================================
echo All CTC/interrupt clock variants built successfully.
echo   build\18432  - 1.8432 MHz, serial 28800
echo   build\36864  - 3.6864 MHz, serial 57600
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
