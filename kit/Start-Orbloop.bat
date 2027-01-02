@echo off
setlocal
set "OLDCP="
for /f "tokens=2 delims=:" %%a in ('chcp') do set "OLDCP=%%a"
chcp 65001 >nul
title orbloop 启动器
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS%" set "PS=powershell.exe"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0launcher.ps1"
set "RC=%ERRORLEVEL%"
if defined OLDCP chcp%OLDCP% >nul
set "TBASE="
if exist "%APPDATA%\orbloop-field-kit\root.txt" set /p TBASE=<"%APPDATA%\orbloop-field-kit\root.txt"
if defined TBASE (set "TBASE=%TBASE%\program") else (set "TBASE=%LOCALAPPDATA%\OrbloopTrial")
if defined ORBFIELD_HOME set "TBASE=%ORBFIELD_HOME%"
set "TLOG="
for /f "delims=" %%f in ('dir /b /o-d "%TBASE%\launcher-*.log" 2^>nul') do if not defined TLOG set "TLOG=%TBASE%\%%f"
echo.
echo [exit] %RC%
if defined TLOG (echo [log] %TLOG%) else (echo [log] not found: %TBASE%\launcher-*.log)
if not defined ORBFIELD_NO_PAUSE (
  echo.
  pause
)
exit /b %RC%