@echo off
setlocal
set "OLDCP="
for /f "tokens=2 delims=:" %%a in ('chcp') do set "OLDCP=%%a"
chcp 65001 >nul
title orbloop 反馈采集
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS%" set "PS=powershell.exe"
echo 要把哪些东西打包？
echo   1 = 只打包结构摘要（默认，推荐；不含你的对话正文）
echo   2 = 先在本机预览要看什么（不生成 zip）
echo   3 = 预览 deep-debug（含你的对话与元数据原文，自己先看一遍）
echo   4 = 打包 deep-debug（含原文；没看过 3 之前别选这个）
set "CHOICE=1"
set /p "CHOICE=输入 1、2、3、4 后回车（直接回车 = 1）："
if "%CHOICE%"=="2" (
  "%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0collect-feedback.ps1" -Preview
) else if "%CHOICE%"=="3" (
  "%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0collect-feedback.ps1" -DeepDebug -Preview
) else if "%CHOICE%"=="4" (
  "%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0collect-feedback.ps1" -DeepDebug -Pack
) else (
  "%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0collect-feedback.ps1"
)
set "RC=%ERRORLEVEL%"
if defined OLDCP chcp%OLDCP%>nul
if not defined ORBFIELD_NO_PAUSE (
  echo.
  pause
)
exit /b %RC%