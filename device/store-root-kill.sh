#!/system/bin/sh
echo "== kill via root =="
pid=$(pidof com.yandex.devices.appstore)
echo "pid=$pid"
if [ -n "$pid" ]; then kill -9 $pid; fi
sleep 2
echo "pid after kill: $(pidof com.yandex.devices.appstore)"
logcat -c
echo "== start =="
am start -n com.yandex.devices.appstore/com.yandex.devices.feature.appstore.ui.presentation.main.MainActivity
echo "== monitor 30s =="
i=1
while [ $i -le 15 ]; do
  echo "--- t=$((i*2))s $(date +%H:%M:%S) pid=$(pidof com.yandex.devices.appstore)"
  netstat -tn 2>/dev/null | grep -E "213\.180\.193\.45:443|2a02:6b8|141\.8\.134\.77:443|213\.180\.204\.179:443" | head -8
  i=$((i+1))
  sleep 2
done
echo "== log errors =="
logcat -d 2>/dev/null | grep -iE "AppStoreCatalog|get_app_catalog|InterruptedIOException|Canceled" | head -12
echo DONE
