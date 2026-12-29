@echo off
setlocal
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"
if not exist "%Z80ASM_EXE%" (
  echo ERROR: z80asm.exe not found: %Z80ASM_EXE%
  exit /b 1
)
pushd "%~dp0"
echo Assembling C000h RAM payload...
"%Z80ASM_EXE%" -b -l -m -s -r0xC000 -o=rom_disable_ram.bin rom_disable_ram.asm
if errorlevel 1 goto failed
echo Assembling boot ROM with embedded payload...
"%Z80ASM_EXE%" -b -l -m -s -o=rom_disable_test.bin rom_disable_test.asm
if errorlevel 1 goto failed
echo Build successful: rom_disable_test.bin
popd
endlocal
exit /b 0
:failed
echo *** BUILD FAILED ***
popd
endlocal
exit /b 1
