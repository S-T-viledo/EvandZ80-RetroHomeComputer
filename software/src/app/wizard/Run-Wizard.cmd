@echo off
cd /d "%~dp0..\..\..\.."
python software\script\run_wizard.py --realtime
if errorlevel 1 pause
