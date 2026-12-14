#!/system/bin/sh
O=/sdcard/rootdiag.txt
{
  echo "=== $(date) enforce=$(cat /sys/fs/selinux/enforce) ==="
  for s in rootd dropbear_svc enforce_wd; do echo "$s=$(getprop init.svc.$s)"; done
  echo "--- wd.log ---"
  tail -30 /data/local/tmp/wd.log 2>&1
  echo "--- dropbear.log ---"
  tail -10 /data/dropbear/dropbear.log 2>&1
  echo "--- ls odm ---"
  ls -la /odm/etc/init /odm/bin 2>&1 | head -30
  echo "--- init rc file ---"
  cat /odm/etc/init/zz-root.rc
} > $O 2>&1
chmod 644 $O
