#!/system/bin/sh
echo "== wget rpc root =="
t0=$(date +%s%N)
toybox wget -O /dev/null -T 10 https://rpc.alice.yandex.net/ 2>&1 | tail -3
t1=$(date +%s%N)
echo "rpc root: $(( (t1-t0)/1000000 ))ms"
echo "== wget yastatic =="
t0=$(date +%s%N)
toybox wget -O /dev/null -T 10 https://yastatic.net/ 2>&1 | tail -3
t1=$(date +%s%N)
echo "yastatic: $(( (t1-t0)/1000000 ))ms"
echo "== wget quasar =="
t0=$(date +%s%N)
toybox wget -O /dev/null -T 10 https://quasar.yandex.net/ 2>&1 | tail -3
t1=$(date +%s%N)
echo "quasar: $(( (t1-t0)/1000000 ))ms"
echo "== https post to gproxy path =="
t0=$(date +%s%N)
toybox wget -O /dev/null -T 15 --post-data="x" https://rpc.alice.yandex.net/gproxy/get_app_catalog 2>&1 | tail -3
t1=$(date +%s%N)
echo "gproxy post: $(( (t1-t0)/1000000 ))ms"
echo DONE
