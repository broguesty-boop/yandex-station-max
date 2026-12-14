#!/system/bin/sh
R=/sdcard/ota-check.txt
{
echo "== /data/ota =="
ls -la /data/ota 2>&1
echo "== /cache/ota =="
ls -la /cache/ota 2>&1
echo "== /data/ota_package =="
ls -la /data/ota_package 2>&1
echo "== data/ota find zips =="
find /data -maxdepth 3 -iname "*ota*" 2>/dev/null
echo "== recovery command =="
cat /cache/recovery/command 2>&1
ls -la /cache/recovery 2>&1
echo "== misc flags? =="
ls -la /misc 2>&1
echo "== update props =="
getprop | grep -iE "ota|update|firmware"
echo "== updater package state =="
dumpsys package com.yandex.launcher.updaterapp | grep -E "enabled=|stopped="
echo "== uid =="
dumpsys package com.yandex.launcher.updaterapp | grep -E "userId=|appId="
} > $R 2>&1
chmod 666 $R
