@echo off
setlocal
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"
if not exist "%Z80ASM_EXE%" (
  echo ERROR: z80asm.exe not found: %Z80ASM_EXE%
  exit /b 1
)
pushd "%~dp0"
echo Assembling CF-loaded GPU text test at D000h...
"%Z80ASM_EXE%" -b -l -m -s -o=gpu_text_test.bin gpu_text_test.asm
if errorlevel 1 goto failed
python "%~dp0pack_os.py" "%~dp0gpu_text_test.bin" "%~dp0OS.BIN"
if errorlevel 1 goto failed
echo Build successful: copy this directory's OS.BIN to the CF root.
popd
endlocal
exit /b 0
:failed
echo *** GPU TEXT TEST BUILD FAILED - do not deploy OS.BIN ***
popd
endlocal
exit /b 1
