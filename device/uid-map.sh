#!/system/bin/sh
echo "== uid map =="
for u in 10017 10039 10052 10033; do
  echo "-- uid $u"
  ps -A -o USER,PID,ARGS 2>/dev/null | awk -v u="$u" '$1=="u0_a"substr(u,4)'
done
echo "== io.sdk package =="
dumpsys package com.yandex.io.sdk 2>/dev/null | grep -E "versionName|codePath|firstInstallTime" | head -4
echo "== io.sdk services =="
dumpsys package com.yandex.io.sdk 2>/dev/null | sed -n "/Service Resolver Table/,/Provider Resolver Table/p" | grep -E "com.yandex.io.sdk/" | head -12
echo "== store deps (shared libs / used packages) =="
dumpsys package com.yandex.devices.appstore 2>/dev/null | grep -iE "sharedLibraries|usesLibrary" | head -5
echo DONE
