@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Windows 11 Context Menu

rem ---------------------------------------------------------------------------
rem  Win11ContextMenu.cmd
rem  Command-prompt front end for Win11ContextMenu.ps1.
rem
rem  The PowerShell script does all the work. This wrapper only parses the
rem  friendly arguments and forwards them, so the tool is usable by
rem  double-clicking in Explorer, from cmd.exe and from any terminal that can
rem  run a .cmd file.
rem ---------------------------------------------------------------------------

set "SCRIPT_DIR=%~dp0"
set "PS1=%SCRIPT_DIR%Win11ContextMenu.ps1"
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

if not exist "%PS%" set "PS=powershell.exe"
if not exist "%PS1%" (
    echo [ERROR] Win11ContextMenu.ps1 was not found next to this file:
    echo         "%PS1%"
    echo.
    pause
    exit /b 1
)

set "MODE="
set "NORESTART="

:parse
if "%~1"=="" goto :parsed
if /i "%~1"=="classic" (
    set "MODE=Classic"
    shift
    goto :parse
)
if /i "%~1"=="modern" (
    set "MODE=Modern"
    shift
    goto :parse
)
if /i "%~1"=="toggle" (
    set "MODE=Toggle"
    shift
    goto :parse
)
if /i "%~1"=="status" (
    set "MODE=Status"
    shift
    goto :parse
)
if /i "%~1"=="restore" (
    set "MODE=Restore"
    shift
    goto :parse
)
if /i "%~1"=="menu" (
    set "MODE=Menu"
    shift
    goto :parse
)
if /i "%~1"=="-norestart" (
    set "NORESTART=1"
    shift
    goto :parse
)
if /i "%~1"=="--norestart" (
    set "NORESTART=1"
    shift
    goto :parse
)
if /i "%~1"=="/?" goto :usage
if /i "%~1"=="-h" goto :usage
if /i "%~1"=="--help" goto :usage
if /i "%~1"=="/help" goto :usage
goto :badarg

:parsed
if "%MODE%"=="" set "MODE=Menu"
if "%MODE%"=="menu" set "MODE=Menu"

set "ARGS=-Mode %MODE%"
if defined NORESTART set "ARGS=%ARGS% -NoRestart"

"%PS%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %ARGS%
set "RC=%ERRORLEVEL%"

echo.
if /i "%MODE%"=="Menu" pause
exit /b %RC%

:badarg
echo [ERROR] Unknown argument: "%~1"
echo.
call :print_usage
exit /b 2

:usage
call :print_usage
exit /b 0

:print_usage
echo Win11ContextMenu.cmd - switch the Windows 11 right-click menu
echo.
echo Usage:
echo   Win11ContextMenu.cmd                 Interactive menu
echo   Win11ContextMenu.cmd classic         Use the classic (native, full) menu
echo   Win11ContextMenu.cmd modern          Use the Windows 11 modern menu
echo   Win11ContextMenu.cmd toggle          Switch to the other menu
echo   Win11ContextMenu.cmd status          Show the current state
echo   Win11ContextMenu.cmd restore         Undo the last change this tool made
echo.
echo Options:
echo   -norestart                           Do not restart File Explorer
echo.  /?                                     Show this help
echo.
echo Exit codes: 0 success or nothing to do, 1 error,
echo             2 unsupported Windows version or invalid arguments.
exit /b 0
