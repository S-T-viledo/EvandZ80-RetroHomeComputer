@echo off
cd /d "%~dp0..\..\..\.."
python software\script\run_slag.py --realtime
if errorlevel 1 pause
