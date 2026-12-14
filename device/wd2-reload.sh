#!/system/bin/sh
echo "== syntax =="
sh -n /data/local/tmp/wd2.sh && echo SYNTAX_OK
echo "== old =="
ps -A -o PID,ARGS 2>/dev/null | grep "wd2.sh" | grep -v grep
old=$(ps -A -o PID,ARGS 2>/dev/null | grep "sh /data/local/tmp/wd2.sh" | grep -v grep | awk '{print $1}' | head -1)
echo "old=$old"
[ -n "$old" ] && kill -9 $old
sleep 6
echo "== after kill (init may restart it) =="
ps -A -o PID,ARGS 2>/dev/null | grep "wd2.sh" | grep -v grep
echo "init state: $(getprop init.svc.enforce_wd)"
if ! ps -A -o ARGS 2>/dev/null | grep -q "sh /data/local/tmp/wd2.sh"; then
  echo "not running -> starting manually"
  nohup /system/bin/sh /data/local/tmp/wd2.sh >/dev/null 2>&1 &
  sleep 2
fi
echo "== final =="
ps -A -o PID,ARGS 2>/dev/null | grep "wd2.sh" | grep -v grep
echo "== rules =="
iptables -S OUTPUT
echo "== log =="
tail -6 /data/local/tmp/wd2.log
echo DONE
