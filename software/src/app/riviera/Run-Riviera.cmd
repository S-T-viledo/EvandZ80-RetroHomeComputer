@echo off
cd /d "%~dp0..\..\..\.."
python software\script\run_riviera.py
if errorlevel 1 pause
