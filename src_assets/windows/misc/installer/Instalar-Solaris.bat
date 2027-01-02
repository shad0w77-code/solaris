@echo off
setlocal
title Instalador do Solaris v1.1

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Solicitando permissao de Administrador...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\solaris-install-all.ps1" -SourceDir "%~dp0."
set "RC=%ERRORLEVEL%"
echo.
if %RC% neq 0 (
    echo [ERRO] A instalacao terminou com codigo %RC%.
)
pause
exit /b %RC%
