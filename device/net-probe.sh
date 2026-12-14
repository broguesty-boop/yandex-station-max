#!/system/bin/sh
echo "== eth0 stats =="
for f in rx_errors tx_errors rx_dropped tx_dropped collisions; do
  printf "eth %s: " "$f"
  cat "/sys/class/net/eth0/statistics/$f"
done
echo "== netstat -s =="
netstat -s 2>/dev/null | grep -iE "retrans|segments retransmited|bad segments|reset" | head -10
echo "== dns timings =="
i=1
while [ $i -le 5 ]; do
  t0=$(date +%s%N)
  /vendor/xbin/nslookup rpc.alice.yandex.net 2>/dev/null | grep -m1 Address
  t1=$(date +%s%N)
  echo "lookup $i: $(( (t1-t0)/1000000 ))ms"
  sleep 1
  i=$((i+1))
done
echo "== app log =="
logcat -d 2>/dev/null | grep -iE "getAppCatalog|InterruptedIOException|Canceled" | tail -20
echo DONE
