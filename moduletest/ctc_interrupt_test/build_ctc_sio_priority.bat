@echo off
call "%~dp0build_one.bat" ctc_sio_priority_test
exit /b %ERRORLEVEL%

