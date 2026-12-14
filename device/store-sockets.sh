#!/system/bin/sh
echo "== store processes/uid =="
ps -A -o PID,USER,UID,ARGS 2>/dev/null | grep -i appstore | grep -v grep
echo "== sockets owned by uid 10033 =="
grep -H " 10033 " /proc/net/tcp /proc/net/tcp6 2>/dev/null
echo "== count =="
grep -c " 10033 " /proc/net/tcp /proc/net/tcp6 2>/dev/null
echo "== all sockets snapshot (remote:state:uid) =="
awk 'NR>1 && $4 ~ /:01BB$/ {print $3, $4, $8}' /proc/net/tcp 2>/dev/null | sort -u
echo "== store threads =="
pid=$(pidof com.yandex.devices.appstore)
if [ -n "$pid" ]; then
  ls /proc/$pid/task 2>/dev/null | wc -l
  grep -E "State|Threads" /proc/$pid/status 2>/dev/null
fi
echo DONE
