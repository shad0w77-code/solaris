@echo off
setlocal
title Atualizador do Solaris

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Solicitando permissao de Administrador...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\solaris-update.ps1"
set "RC=%ERRORLEVEL%"
echo.
if %RC% neq 0 (
    echo [ERRO] A atualizacao terminou com codigo %RC%.
)
pause
exit /b %RC%
