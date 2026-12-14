#!/system/bin/sh
R=/data/local/tmp/rout
{
  echo "=== CH $(date) uid=$(id -u) ctx=$(cat /proc/self/attr/current) ==="
  echo "--- /data/dropbear ---"
  ls -la /data/dropbear
  echo "--- authorized_keys ---"
  cat /data/dropbear/.ssh/authorized_keys 2>&1
  echo "--- init svc ---"
  for s in rootd dropbear_svc enforce_wd; do echo "$s=$(getprop init.svc.$s)"; done
  echo "--- init log ---"
  logcat -d -b all -s init 2>/dev/null | tail -25
  echo "--- enforce ---"
  cat /sys/fs/selinux/enforce
  echo "=== END ==="
} > $R 2>&1
