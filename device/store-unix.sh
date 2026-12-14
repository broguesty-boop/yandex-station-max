#!/system/bin/sh
pid=$(pidof com.yandex.devices.appstore)
echo "== store pid: $pid =="
echo "== fd sockets =="
ls -l /proc/$pid/fd 2>/dev/null | grep -o 'socket:\[[0-9]*\]' | sort -u
echo "== unix socket matches =="
for ino in $(ls -l /proc/$pid/fd 2>/dev/null | grep -o 'socket:\[[0-9]*\]' | grep -o '[0-9]*' | sort -u); do
  grep -w "$ino" /proc/net/unix 2>/dev/null
done
echo "== io.sdk unix sockets (listen/connected) =="
iopid=$(pidof com.yandex.io.sdk)
echo "io.sdk pid: $iopid"
for ino in $(ls -l /proc/$iopid/fd 2>/dev/null | grep -o 'socket:\[[0-9]*\]' | grep -o '[0-9]*' | sort -u); do
  grep -w "$ino" /proc/net/unix 2>/dev/null
done
echo "== unix table (yandex-ish names) =="
grep -iE "iocom|io_sdk|iosdk|appstore|yandex" /proc/net/unix 2>/dev/null | head -20
echo "== abstract sockets =="
grep -E "^[0-9a-f]+: [0-9A-F]{8}" /proc/net/unix 2>/dev/null | head -30
echo DONE
