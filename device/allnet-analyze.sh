#!/system/bin/sh
echo "== allnet lines =="
wc -l /data/local/tmp/allnet.log
echo "== unique proto/local/remote/state/uid =="
awk 'NF>=6 {print $2, $3, $4, $5, $6}' /data/local/tmp/allnet.log | sort | uniq -c | sort -rn | head -50
echo "== uid 10033 (store) =="
awk 'NF>=6 && $6==10033 {print $3, $4, $5}' /data/local/tmp/allnet.log | sort | uniq -c | sort -rn | head -20
echo "== uid 10039 (io.sdk) =="
awk 'NF>=6 && $6==10039 {print $3, $4, $5}' /data/local/tmp/allnet.log | sort | uniq -c | sort -rn | head -30
echo "== remotes to 213.180.193.45 (2DC1B4D5) =="
grep -i "2DC1B4D5" /data/local/tmp/allnet.log | awk '{print $2, $3, $4, $5, $6}' | sort | uniq -c | sort -rn | head -20
echo "== udp lines =="
grep "/udp" /data/local/tmp/allnet.log | awk '{print $3, $4, $5, $6}' | sort | uniq -c | sort -rn | head -20
echo DONE
