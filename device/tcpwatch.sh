#!/system/bin/sh
# Watch every TCP socket that touches port 443 (remote) for 90 seconds.
# Prints unique (remote, state) pairs with timestamps.
OUT=/data/local/tmp/tcpwatch.log
: > $OUT
end=$(( $(date +%s) + 90 ))
while [ $(date +%s) -lt $end ]; do
  ts=$(date +%H:%M:%S)
  {
    grep -H "" /proc/net/tcp /proc/net/tcp6 2>/dev/null | grep -E ":01BB " 
  } | while read -r line; do
    echo "$ts $line"
  done >> $OUT
  sleep 0.3
done
# compress: unique remote+state with first/last time
echo "== summary (remote state count) =="
awk '{print $1, $5, $6}' $OUT | sort | uniq -c | sort -rn | head -40
echo DONE
