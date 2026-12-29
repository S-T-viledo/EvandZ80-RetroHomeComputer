@echo off
call "%~dp0build_one.bat" ctc_tick_test
exit /b %ERRORLEVEL%

