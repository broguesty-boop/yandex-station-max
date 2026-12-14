#!/system/bin/sh
# Watch all TCP/UDP sockets touching port 443 for 45s after a store restart.
OUT=/data/local/tmp/allnet.log
: > $OUT
end=$(( $(date +%s) + 45 ))
while [ $(date +%s) -lt $end ]; do
  ts=$(date +%H:%M:%S)
  for f in /proc/net/tcp /proc/net/tcp6 /proc/net/udp /proc/net/udp6; do
    awk -v ts="$ts" -v f="$f" 'NR>1 && (($8==10033)||($8==10039)||($3 ~ /:01BB$/)) {print ts, f, $2, $3, $4, $8}' "$f" >> $OUT 2>/dev/null
  done
  sleep 0.4
done
echo DONE >> $OUT
