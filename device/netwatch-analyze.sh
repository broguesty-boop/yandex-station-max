#!/system/bin/sh
echo "== netwatch log size =="
wc -l /data/local/tmp/store-netwatch.log 2>/dev/null
echo "== uid 10039 remotes/state =="
awk '$5 == 10039 {print $3, $4}' /data/local/tmp/store-netwatch.log 2>/dev/null | sort | uniq -c | sort -rn | head -30
echo "== uid 10033 remotes/state =="
awk '$5 == 10033 {print $3, $4}' /data/local/tmp/store-netwatch.log 2>/dev/null | sort | uniq -c | sort -rn | head -30
echo "== current io.sdk sockets =="
awk 'NR>1 && $8 == 10039 {print $2, $3, $4}' /proc/net/tcp /proc/net/tcp6 2>/dev/null
echo "== current store sockets =="
awk 'NR>1 && $8 == 10033 {print $2, $3, $4}' /proc/net/tcp /proc/net/tcp6 2>/dev/null
echo "== current all 443 =="
awk 'NR>1 && $3 ~ /:01BB$/ {print $2, $3, $4, $8}' /proc/net/tcp /proc/net/tcp6 2>/dev/null | sort -u | head -20
echo DONE
