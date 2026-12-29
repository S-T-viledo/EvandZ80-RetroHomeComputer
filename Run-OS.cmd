@echo off
setlocal
pushd "%~dp0" || exit /b 1
python -m emulator --gui
set "rc=%errorlevel%"
popd
if not "%rc%"=="0" pause
exit /b %rc%
