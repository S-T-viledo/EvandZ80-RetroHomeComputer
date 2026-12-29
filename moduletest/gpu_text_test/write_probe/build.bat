@echo off
setlocal
set "Z80ASM_EXE=%~dp0..\..\..\z88dk\bin\z80asm.exe"
if not exist "%Z80ASM_EXE%" (
  echo ERROR: z80asm.exe not found: %Z80ASM_EXE%
  exit /b 1
)
pushd "%~dp0"
"%Z80ASM_EXE%" -I.. -b -l -m -s -o=write_probe.bin write_probe.asm
if errorlevel 1 goto failed
python "%~dp0../pack_os.py" "%~dp0write_probe.bin" "%~dp0OS.BIN"
if errorlevel 1 goto failed
echo Build successful: write_probe\OS.BIN
popd
endlocal
exit /b 0
:failed
echo *** WRITE PROBE BUILD FAILED - do not deploy OS.BIN ***
popd
endlocal
exit /b 1
