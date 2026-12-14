#!/system/bin/sh
echo "== store packages =="
pm list packages | grep -iE "appstore|store|market"
echo "== appstore path =="
pm path com.yandex.devices.appstore
echo "== appstore state =="
dumpsys package com.yandex.devices.appstore | grep -E "enabled=|versionName|stopped=" | head -5
echo "== appstore urls in dumpsys =="
dumpsys package com.yandex.devices.appstore | grep -iE "http" | head -5
echo "== established connections =="
netstat -tn 2>/dev/null | grep ESTABLISHED | head -15
echo "== DNS/HTTP checks =="
for h in store.yandex.net apps.yandex.net yastatic.net avatars.mds.yandex.net; do
  echo "--- $h"
  ping -c 1 -W 2 "$h" 2>&1 | head -2
done
echo PROBE_DONE
