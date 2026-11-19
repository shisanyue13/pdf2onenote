@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
title pdf2onenote install

rem Creates .venv (rebuilding it if the system policy blocks it),
rem installs core deps, then the optional OCR deps.
rem ASCII only - see web.bat for why.

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start.ps1" -Mode install
echo.
pause