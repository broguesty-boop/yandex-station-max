#!/system/bin/sh
echo "== system dns answer =="
/vendor/xbin/nslookup rpc.alice.yandex.net 179.254.167.126 2>&1 | head -8
echo "== ipv6 addrs =="
ip -6 addr show eth0 2>&1 | head -10
echo "== ipv6 routes =="
ip -6 route 2>&1 | head -10
echo "== tcp4 connect =="
t0=$(date +%s%N)
toybox nc -w 5 213.180.193.45 443 </dev/null >/dev/null 2>&1
rc=$?
t1=$(date +%s%N)
echo "ipv4 rc=$rc $(( (t1-t0)/1000000 ))ms"
echo "== tcp6 connect =="
t0=$(date +%s%N)
toybox nc -w 8 2a02:6b8::4cf 443 </dev/null >/dev/null 2>&1
rc=$?
t1=$(date +%s%N)
echo "ipv6 rc=$rc $(( (t1-t0)/1000000 ))ms"
echo "== tcp6 google =="
t0=$(date +%s%N)
toybox nc -w 8 2a00:1450:4010:c0e::8a 443 </dev/null >/dev/null 2>&1
rc=$?
t1=$(date +%s%N)
echo "ipv6-google rc=$rc $(( (t1-t0)/1000000 ))ms"
echo DONE
