@echo off
setlocal
set "OLDCP="
for /f "tokens=2 delims=:" %%a in ('chcp') do set "OLDCP=%%a"
chcp 65001 >nul
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS%" set "PS=powershell.exe"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0orbloop-trial.ps1"
set "RC=%ERRORLEVEL%"
if defined OLDCP chcp%OLDCP% >nul
set "TLOG=%LOCALAPPDATA%\OrbloopTrial\trial.log"
if defined ORBLOOP_TRIAL_HOME set "TLOG=%ORBLOOP_TRIAL_HOME%\trial.log"
echo.
echo [exit] %RC%
if exist "%TLOG%" (echo [log] %TLOG%) else (echo [log] not found: %TLOG%)
if not defined ORBLOOP_TRIAL_NO_PAUSE (
  echo.
  pause
)
exit /b %RC%
