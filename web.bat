@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
title pdf2onenote web

rem ASCII ONLY in this file. cmd.exe mis-parses UTF-8 Chinese in .bat
rem (it splits a line inside a multi-byte char and runs the tail as a
rem command: "'...' is not recognized as an internal or external command").
rem All logic and all Chinese output live in start.ps1 (UTF-8 with BOM).

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start.ps1" -Mode web %*
echo.
pause