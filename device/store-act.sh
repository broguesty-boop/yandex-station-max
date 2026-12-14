#!/system/bin/sh
echo "== main activity =="
cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER com.yandex.devices.appstore 2>&1
echo "== activities =="
dumpsys package com.yandex.devices.appstore | sed -n "/Activity Resolver Table/,/Receiver Resolver Table/p" | grep -E "com.yandex.devices.appstore/" | sed "s/^ *[0-9a-f]* //" | head -10
