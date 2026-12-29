@echo off
call "%~dp0build_one.bat" sio_rx_interrupt_test
exit /b %ERRORLEVEL%

