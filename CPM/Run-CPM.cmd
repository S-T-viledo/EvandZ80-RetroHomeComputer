@echo off
setlocal
pushd "%~dp0.." || exit /b 1
set "image=CPM\build\port_test.img"
if exist "%image%" goto launch
echo Building CP/M for the first run...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "CPM\build.ps1"
if errorlevel 1 goto failed
python CPM\tools\make_cpm_cf.py --loader CPM\build\loader.bin --bios CPM\build\cbios.bin --bdos CPM\build\bdos.bin --ccp CPM\build\ccp.bin --put HELLO.COM=CPM\build\hello.bin --put ECHO.COM=CPM\build\echo.bin --put NOTE.TXT=CPM\testapps\note.txt -o "%image%"
if errorlevel 1 goto failed

:launch
echo CP/M 2.2 - Click the GPU screen to type. F12 releases the keyboard.
echo The SIO A console also accepts commands.
echo At A^> try DIR, TYPE NOTE.TXT, HELLO or ECHO.
echo Disk changes last only until you close the emulator.
python -m emulator --gui --mute --rom rom\bin\bootrom.bin --cf "%image%"
if errorlevel 1 goto failed
popd
exit /b 0

:failed
echo CP/M could not start. See the error above.
popd
pause
exit /b 1
