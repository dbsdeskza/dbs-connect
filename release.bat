@echo off
rem DBS Connect release manager - double-click or run from this folder.
cd /d "%~dp0"
node dbs\scripts\release.js
pause
