@echo off
setlocal
pushd "%~dp0.." || exit /b 1
if exist "CPM\build\library.img" goto launch
python CPM\tools\build_library.py --prebuilt
if errorlevel 1 goto failed
:launch
echo CP/M software library A: through L: - click GPU to type, F12 releases.
echo TYPE START.TXT for the drive list. TYPE INDEX.TXT in USER 0 for folders.
echo SX starts SamaruX. Disk changes are temporary.
python -m emulator --gui --mute --rom rom\bin\bootrom.bin --cf "CPM\build\library.img"
if errorlevel 1 goto failed
popd
exit /b 0
:failed
popd
pause
exit /b 1
