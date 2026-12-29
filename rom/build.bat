@echo off
setlocal
rem Reproducibility check for the FROZEN V2 Boot ROM (7.3728 MHz era). The
rem sources under src\ are a self-contained freeze-era snapshot (boot.asm +
rem serial.asm + cf.asm + frozen_boot_contract.inc); they must never be
rem edited. A correct build is byte-identical to the programmed ROM and
rem verifies against the frozen SHA. The superseded V1 image (3.6864 MHz)
rem remains reproducible via build_v1.bat + src_v1_3m68\.
set "Z80ASM_EXE=%~dp0..\..\z88dk\bin\z80asm.exe"
if not exist "%Z80ASM_EXE%" (
  echo ERROR: z80asm.exe not found: %Z80ASM_EXE%
  exit /b 1
)
pushd "%~dp0"
if not exist build mkdir build
if not exist bin mkdir bin
echo Assembling frozen Z80 OS V1 Boot ROM (image V2, 7.3728 MHz)...
"%Z80ASM_EXE%" -b -l -m -s -o=build/z80_os_boot_rom_v2.bin src/boot.asm
if errorlevel 1 goto failed
if exist src\*.lis move /y src\*.lis build\ >nul
if exist src\*.o move /y src\*.o build\ >nul
if exist src\*.sym move /y src\*.sym build\ >nul
for %%F in (build\z80_os_boot_rom_v2.bin) do set "ROM_BYTES=%%~zF"
if not "%ROM_BYTES%"=="16384" (
  echo ERROR: ROM image is %ROM_BYTES% bytes; expected exactly 16384.
  goto failed
)
for /f %%H in ('powershell -NoProfile -Command "(Get-FileHash -Algorithm SHA256 'build\z80_os_boot_rom_v2.bin').Hash"') do set "ROM_SHA=%%H"
if not "%ROM_SHA%"=="0F9FC6C57B70936D383F698E0F1165CAFA74B427068DAFCDE94FF307D8B61D5C" (
  echo ERROR: ROM SHA-256 mismatch: %ROM_SHA%
  echo        Expected 0F9FC6C57B70936D383F698E0F1165CAFA74B427068DAFCDE94FF307D8B61D5C
  echo        src\ is no longer the frozen source set - do NOT program this image.
  goto failed
)
copy /y build\z80_os_boot_rom_v2.bin bin\z80_os_boot_rom_v2.bin >nul
if errorlevel 1 goto failed
echo Build successful: rom\bin\z80_os_boot_rom_v2.bin ^(16384 bytes, SHA verified^)
popd
endlocal
exit /b 0
:failed
echo *** BUILD FAILED ***
popd
endlocal
exit /b 1
