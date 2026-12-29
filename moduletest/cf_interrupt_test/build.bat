@echo off
setlocal
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"
if not exist "%Z80ASM_EXE%" (
  echo ERROR: z80asm.exe not found: %Z80ASM_EXE%
  exit /b 1
)
pushd "%~dp0"
echo Assembling cf_interrupt_test for 3.6864 MHz / 57600 baud...
"%Z80ASM_EXE%" -b -l -m -s -o=cf_interrupt_test.bin cf_interrupt_test.asm
if errorlevel 1 goto failed
echo Build successful: cf_interrupt_test.bin
popd
endlocal
exit /b 0
:failed
echo *** BUILD FAILED ***
popd
endlocal
exit /b 1

