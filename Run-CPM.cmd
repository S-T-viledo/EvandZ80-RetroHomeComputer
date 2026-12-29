@echo off
setlocal
pushd "%~dp0" || exit /b 1
call CPM\Run-Library.cmd
set "rc=%errorlevel%"
popd
exit /b %rc%
