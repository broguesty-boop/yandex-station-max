#!/system/bin/sh
echo "== services =="
dumpsys package com.yandex.devices.appstore | sed -n '/Service Resolver Table/,/Receiver Resolver Table/p' | grep -E "com\.yandex\.devices\.appstore/" | sed "s/^ *//" | head -15
echo "== receivers =="
dumpsys package com.yandex.devices.appstore | sed -n '/Receiver Resolver Table/,/Activity Resolver Table/p' | grep -E "com\.yandex\.devices\.appstore/" | sed "s/^ *//" | head -15
echo "== boot / persistent =="
dumpsys package com.yandex.devices.appstore | grep -iE "BOOT_COMPLETED|persistent|startMode" | head -10
echo "== process start time =="
ps -A -o PID,STIME,ETIME,ARGS 2>/dev/null | grep com.yandex.devices.appstore | grep -v grep
echo "== enabled =="
dumpsys package com.yandex.devices.appstore | grep -E "enabled=|stopped=" | head -3
echo DONE
