@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Tweak4Windows

rem ---------------------------------------------------------------------------
rem  Start Tweak4Windows.cmd
rem  Normal use: double-click Tweak4Windows.exe for a silent launch. When the
rem  EXE is present this script starts it; both the launcher and app stay hidden.
rem  Diagnostics: run this file with arguments, for example:
rem      "Start Tweak4Windows.cmd" -SelfTest
rem      "Start Tweak4Windows.cmd" -UiSelfTest
rem  Arguments are passed to Tweak4Windows.ps1 and the console stays visible.
rem ---------------------------------------------------------------------------

set "APP=%~dp0Tweak4Windows.ps1"
set "EXE=%~dp0Tweak4Windows.exe"
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

if not exist "%PS%" set "PS=powershell.exe"

if not exist "%APP%" (
    echo [ERROR] Tweak4Windows.ps1 was not found next to this launcher:
    echo         "%APP%"
    echo.
    pause
    exit /b 1
)

if not "%~1"=="" (
    "%PS%" -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File "%APP%" %*
    set "RC=%ERRORLEVEL%"
    echo.
    pause
    exit /b %RC%
)

if exist "%EXE%" (
    start "" "%EXE%"
    exit /b 0
)

start "" "%PS%" -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%APP%"
exit /b 0
