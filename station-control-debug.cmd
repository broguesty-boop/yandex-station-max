@echo off
setlocal
rem Station IP: set STATION_IP or edit the default below.
if "%STATION_IP%"=="" set "STATION_IP=192.168.1.50"
set "ADB=%~dp0scrcpy\adb.exe"
set "DEV=%STATION_IP%:5555"
title Station Max control
"%ADB%" connect %DEV%
"%ADB%" -s %DEV% shell input keyevent 224
"%~dp0scrcpy\scrcpy.exe" --tcpip=%DEV% --no-audio --stay-awake --max-fps 30 --window-title "Yandex Station Max"
echo.
echo scrcpy exited with code %errorlevel%.
pause
