#!/system/bin/sh
pid=$(pidof com.yandex.devices.appstore)
echo "== store pid: $pid =="
echo "== fd list =="
ls -l /proc/$pid/fd 2>/dev/null | sed -n '1,40p'
echo "== all socket inodes =="
inos=$(ls -l /proc/$pid/fd 2>/dev/null | grep -o 'socket:\[[0-9]*\]' | grep -o '[0-9]*' | sort -u)
echo "$inos"
for ino in $inos; do
  echo "--- inode $ino"
  grep -w "$ino" /proc/net/tcp 2>/dev/null
  grep -w "$ino" /proc/net/tcp6 2>/dev/null
  grep -w "$ino" /proc/net/udp 2>/dev/null
  grep -w "$ino" /proc/net/udp6 2>/dev/null
  grep -w "$ino" /proc/net/unix 2>/dev/null
done
echo DONE
