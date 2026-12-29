@echo off
call "%~dp0build_variant.bat" 36864 CLOCK_36864
exit /b %ERRORLEVEL%

