#!/system/bin/sh
echo "=== svc props ==="
for s in rootd; do echo "$s=$(getprop init.svc.$s)"; done
echo "dropbear_svc=$(getprop init.svc.dropbear_svc)"
echo "enforce_wd=$(getprop init.svc.enforce_wd)"
echo "=== zz-root.rc ==="
cat /odm/etc/init/zz-root.rc
echo "=== init log (grep) ==="
logcat -d -b all -s init 2>/dev/null | tail -40
echo "=== dropbear keys ==="
ls -la /data/dropbear/
echo "=== manual dropbear test ==="
/odm/bin/dropbearmulti -F -E -r /data/dropbear/dropbear_ed25519_host_key -r /data/dropbear/dropbear_rsa_host_key -p 2222 </dev/null >/data/local/tmp/db-test.out 2>&1 &
sleep 3
ps -A 2>/dev/null | grep dropbear
tail -5 /data/local/tmp/db-test.out
echo "=== end ==="
