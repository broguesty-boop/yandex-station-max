#!/system/bin/sh
echo "== system resolver timing =="
for h in rpc.alice.yandex.net yastatic.net quasar.yandex.net; do
  t0=$(date +%s%N)
  ping -c 1 -W 3 "$h" >/dev/null 2>&1
  rc=$?
  t1=$(date +%s%N)
  echo "$h rc=$rc $(( (t1-t0)/1000000 ))ms"
done
echo "== netd status =="
getprop net.dns1
getprop net.dns2
dumpsys netd 2>/dev/null | head -20
echo "== uid of store =="
dumpsys package com.yandex.devices.appstore | grep userId
echo DONE
