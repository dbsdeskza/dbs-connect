@echo off
title DBS Connect — push work to git (for the other machine)
cd /d "%~dp0"
node dbs\scripts\sync.js push
echo.
pause
