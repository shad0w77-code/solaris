@echo off
setlocal enabledelayedexpansion

rem Get Solaris root directory
for %%I in ("%~dp0\..") do set "ROOT_DIR=%%~fI"

set SERVICE_NAME=SolarisService
set "SERVICE_BIN=%ROOT_DIR%\tools\solaris-svc.exe"
set "SERVICE_CONFIG_DIR=%LOCALAPPDATA%\Solaris"
set "SERVICE_CONFIG_FILE=%SERVICE_CONFIG_DIR%\service_start_type.txt"

rem Default to demand start unless saved start type exists
set SERVICE_START_TYPE=demand

rem Remove legacy SunshineSvc and ApolloService (best-effort)
net stop sunshinesvc >nul 2>&1
sc delete sunshinesvc >nul 2>&1
net stop ApolloService >nul 2>&1
sc delete ApolloService >nul 2>&1

rem Check if SolarisService already exists
sc qc %SERVICE_NAME% > nul 2>&1
if %ERRORLEVEL%==0 (
    net stop %SERVICE_NAME% >nul 2>&1
    set SC_CMD=config
) else (
    set SC_CMD=create
)

if exist "%SERVICE_CONFIG_FILE%" (
    for /f "usebackq delims=" %%a in ("%SERVICE_CONFIG_FILE%") do (
        set "SAVED_START_TYPE=%%a"
    )
    if "!SAVED_START_TYPE!"=="2-delayed" (
        set SERVICE_START_TYPE=delayed-auto
    ) else if "!SAVED_START_TYPE!"=="2" (
        set SERVICE_START_TYPE=auto
    ) else if "!SAVED_START_TYPE!"=="3" (
        set SERVICE_START_TYPE=demand
    ) else if "!SAVED_START_TYPE!"=="4" (
        set SERVICE_START_TYPE=disabled
    )
    del "%SERVICE_CONFIG_FILE%"
)

echo Setting service start type to: [!SERVICE_START_TYPE!]
sc %SC_CMD% %SERVICE_NAME% binPath= "\"%SERVICE_BIN%\"" start= %SERVICE_START_TYPE% DisplayName= "Solaris Service"
sc description %SERVICE_NAME% "Solaris - Host de GameStream de baixa latencia para Eclipse."
net start %SERVICE_NAME%
