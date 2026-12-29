@echo off
setlocal
pushd "%~dp0.." || exit /b 1
set "image=CPM\build\samarux.img"
if exist "%image%" goto launch
echo Building CP/M + SamaruX for the first run...
if not exist "CPM\samarux\SX2.COM" (
    echo Fetching SamaruX from GitHub...
    git clone --depth 1 https://github.com/MiguelVis/samarux CPM\samarux
    if errorlevel 1 goto failed
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "CPM\build.ps1"
if errorlevel 1 goto failed
python CPM\tools\make_samarux_cf.py -o "%image%"
if errorlevel 1 goto failed

:launch
echo SamaruX on CP/M 2.2 - Click the GPU screen to type. F12 releases the keyboard.
echo At A^> type SX2 (all built-in) or SX (external commands), then log in.
echo exit returns to A^>.  Known limits: man and files ^>16 KiB hang in the
echo MESCC runtime - see CPM\README.md.
python -m emulator --gui --mute --rom rom\bin\bootrom.bin --cf "%image%"
if errorlevel 1 goto failed
popd
exit /b 0

:failed
echo SamaruX could not start. See the error above.
popd
pause
exit /b 1