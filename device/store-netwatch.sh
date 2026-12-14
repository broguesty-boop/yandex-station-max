#!/system/bin/sh
# Watch sockets owned by the store process for 90s and summarize remotes.
OUT=/data/local/tmp/store-netwatch.log
: > $OUT
end=$(( $(date +%s) + 90 ))
while [ $(date +%s) -lt $end ]; do
  ts=$(date +%H:%M:%S)
  awk -v ts="$ts" 'NR>1 {print ts, $2, $3, $4, $8}' /proc/net/tcp /proc/net/tcp6 2>/dev/null \
    | awk '$5=="10033" || $5=="10039"' >> $OUT
  sleep 0.25
done
echo "== unique local remote state uid =="
awk '{print $2, $3, $4, $5}' $OUT | sort | uniq -c | sort -rn | head -60
echo DONE
