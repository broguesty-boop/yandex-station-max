#!/system/bin/sh
# Store restart helper for Yandex Station Max.
# The store is a protected package: am force-stop is ignored and even shell
# uid cannot kill it. This script must run as root (dropbear 127.0.0.1:2222).
PKG=com.yandex.devices.appstore
ACT=$PKG/com.yandex.devices.feature.appstore.ui.presentation.main.MainActivity
mode="${1:-restart}"
pid=$(pidof $PKG)

case "$mode" in
  status)
    echo "store pid: ${pid:-not running}"
    [ -n "$pid" ] && cat /proc/$pid/stat 2>/dev/null | awk '{print "state:", $3, "utime:", $14}'
    exit 0
    ;;
  hard)
    echo "hard restart: kill + clear cache"
    [ -n "$pid" ] && kill -9 $pid
    sleep 2
    rm -rf /data/data/$PKG/cache/*
    am start -n $ACT >/dev/null 2>&1
    echo "started"
    ;;
  *)
    echo "restart: kill ${pid:-none}"
    [ -n "$pid" ] && kill -9 $pid
    sleep 2
    am start -n $ACT >/dev/null 2>&1
    echo "started"
    ;;
esac
exit 0
