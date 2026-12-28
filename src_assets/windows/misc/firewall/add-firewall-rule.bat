@echo off

rem Get Solaris root directory
for %%I in ("%~dp0\..") do set "ROOT_DIR=%%~fI"

set RULE_NAME=Solaris
set PROGRAM_BIN="%ROOT_DIR%\Solaris.exe"

rem Remove legacy rules (best-effort)
netsh advfirewall firewall delete rule name=Apollo >nul 2>&1
netsh advfirewall firewall delete rule name=%RULE_NAME% >nul 2>&1
netsh advfirewall firewall delete rule name="Solaris Net Helper (UDP 48100)" >nul 2>&1

rem Add rules for Solaris host and UDP 48100 network tester
netsh advfirewall firewall add rule name=%RULE_NAME% dir=in action=allow protocol=tcp program=%PROGRAM_BIN% enable=yes
netsh advfirewall firewall add rule name=%RULE_NAME% dir=in action=allow protocol=udp program=%PROGRAM_BIN% enable=yes
netsh advfirewall firewall add rule name="Solaris Net Helper (UDP 48100)" dir=in action=allow protocol=udp localport=48100 enable=yes
