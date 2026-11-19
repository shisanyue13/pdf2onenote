@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
title pdf2onenote all

rem Drag a PDF onto this file: split into chapters, then import to OneNote.
rem ASCII only - see web.bat for why.

if "%~1"=="" (
  echo [pdf2onenote] Drag a PDF file onto this .bat
  echo [pdf2onenote] or run: python -m pdf2onenote all book.pdf --level 1
  pause
  exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start.ps1" -Mode all -Pdf "%~1" %2 %3 %4
echo.
pause