@echo off
title DBS Connect Local Build
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0dbs\run-build.ps1"
echo.
pause
