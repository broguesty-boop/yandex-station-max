#!/system/bin/sh
echo "== kill app (protected from am force-stop) =="
pid=$(pidof com.yandex.devices.appstore)
echo "pid=$pid"
[ -n "$pid" ] && kill -9 $pid
sleep 2
echo "pid after kill: $(pidof com.yandex.devices.appstore)"
logcat -c
echo "== start =="
am start -n com.yandex.devices.appstore/com.yandex.devices.feature.appstore.ui.presentation.main.MainActivity
echo "== monitor 24s =="
i=1
while [ $i -le 12 ]; do
  echo "--- t=$((i*2))s $(date +%H:%M:%S)"
  netstat -tn 2>/dev/null | grep -E "213\.180\.193\.45:443|2a02:6b8|141\.8\.134\.77:443" | head -8
  i=$((i+1))
  sleep 2
done
echo "== log errors =="
logcat -d 2>/dev/null | grep -iE "AppStoreCatalog|get_app_catalog|InterruptedIOException" | head -15
echo DONE
