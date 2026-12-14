#!/system/bin/sh
echo "ctx=$(cat /proc/self/attr/current 2>/dev/null)"
echo "enforce=$(cat /sys/fs/selinux/enforce 2>/dev/null)"
echo "=== cmdin.log ==="
cat /data/local/tmp/cmdin.log 2>&1
echo "=== rootd.log (tail) ==="
tail -20 /data/local/tmp/rootd.log 2>&1
echo "=== ls ==="
ls -la /data/local/tmp/cmdin.log /data/local/tmp/rootd.log 2>&1
chmod 644 /data/local/tmp/cmdin.log /data/local/tmp/rootd.log 2>/dev/null
echo "=== ls after ==="
ls -la /data/local/tmp/cmdin.log /data/local/tmp/rootd.log 2>&1
echo DONE
