@echo off
title DBS Connect — pull latest code from git
cd /d "%~dp0"
node dbs\scripts\sync.js pull
echo.
pause
