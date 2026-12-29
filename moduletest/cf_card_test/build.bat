@echo off
setlocal
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"
if not exist "%Z80ASM_EXE%" (
  echo ERROR: z80asm.exe not found: %Z80ASM_EXE%
  exit /b 1
)
pushd "%~dp0"
echo Assembling cf_card_test...
"%Z80ASM_EXE%" -b -l -m -s -o=cf_card_test.bin cf_card_test.asm
if errorlevel 1 goto failed
echo Build successful: cf_card_test.bin
popd
endlocal
exit /b 0
:failed
echo *** BUILD FAILED ***
popd
endlocal
exit /b 1

