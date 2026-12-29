@echo off
REM Build memory mapping test for Z80 system
REM ROM: 0x0000-0x3FFF, RAM: 0x4000-0xFFFF
REM
REM Prerequisites: run D:\z88dk\set_env.bat first, or set:
REM   PATH = D:\z88dk\bin;%PATH%
REM   ZCCCFG = D:\z88dk\lib\config

setlocal

REM Locate z88dk root (adjust if needed)
if "%Z88DK_ROOT%"=="" (
    set "Z88DK_ROOT=D:\z88dk"
    set "PATH=%Z88DK_ROOT%\bin;%PATH%"
    set "ZCCCFG=%Z88DK_ROOT%\lib\config"
)

echo Building memory map test for Z80...
echo Target: +z80 (embedded Z80)
echo ROM:   0x0000 - 0x3FFF
echo RAM:   0x4000 - 0xFFFF
echo Stack: 0xFFF0
echo.

REM Clean previous build
if exist memtest.bin del memtest.bin
if exist memtest.ihx del memtest.ihx
if exist memtest.map del memtest.map

REM Compile
zcc +z80 -subtype=default -clib=classic ^
    -pragma-define:CRT_ORG_CODE=0x0000 ^
    -pragma-define:REGISTER_SP=0xFFF0 ^
    -pragma-define:CRT_ORG_BSS=0x5000 ^
    -pragma-define:CRT_MODEL=1 ^
    -m ^
    -o memtest ^
    -create-app ^
    -Cz--ihex ^
    memtest.c

if %ERRORLEVEL% NEQ 0 (
    echo.
    echo *** BUILD FAILED ***
    exit /b 1
)

echo.
echo ============================================
echo Build successful!
echo.

REM Show output files
dir memtest.* 2>nul

echo.
echo Output files:
echo   memtest.bin  - Raw binary for ROM programmer
echo   memtest.ihx  - Intel HEX format (if generated)
echo   memtest.map  - Memory map (if --list was used)
echo.
echo Test result addresses (probe at RAM base):
echo   0x4000-0x4001: Status (0xAAAA = all tests passed)
echo   0x4002-0x4003: Failing address
echo   0x4004:        Expected value
echo   0x4005:        Actual value
echo   0x4006:        Failing test ID

endlocal
