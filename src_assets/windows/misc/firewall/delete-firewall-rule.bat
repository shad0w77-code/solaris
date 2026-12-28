@echo off

rem Delete Solaris and legacy Apollo firewall rules
netsh advfirewall firewall delete rule name=Solaris
netsh advfirewall firewall delete rule name="Solaris Net Helper (UDP 48100)"
netsh advfirewall firewall delete rule name=Apollo >nul 2>&1
