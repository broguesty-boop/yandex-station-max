#!/system/bin/sh
# Track every socket fd of the store process for 45s (tcp/udp/unix).
OUT=/data/local/tmp/store-fdwatch.log
: > $OUT
end=$(( $(date +%s) + 45 ))
while [ $(date +%s) -lt $end ]; do
  pid=$(pidof com.yandex.devices.appstore)
  if [ -n "$pid" ]; then
    ts=$(date +%H:%M:%S)
    inodes=$(ls -l /proc/$pid/fd 2>/dev/null | grep -o 'socket:\[[0-9]*\]' | grep -o '[0-9]*' | sort -u)
    for ino in $inodes; do
      for f in /proc/net/tcp /proc/net/tcp6 /proc/net/udp /proc/net/udp6 /proc/net/unix; do
        grep -w "$ino" "$f" 2>/dev/null | while read -r line; do
          echo "$ts pid=$pid $f $line" >> $OUT
        done
      done
    done
  fi
  sleep 0.5
done
echo WATCH_DONE >> $OUT
