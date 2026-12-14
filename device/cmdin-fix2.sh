#!/system/bin/sh
R=/data/local/tmp/rout
{
  echo "=== FIX2 $(date) enforce=$(cat /sys/fs/selinux/enforce) ==="
  if [ "$(cat /sys/fs/selinux/enforce)" != "0" ]; then
    /odm/bin/permissive esc-flip 0x291352c 1 0 >/dev/null 2>&1
    echo "flipped enforce=$(cat /sys/fs/selinux/enforce)"
  fi
  mount -o remount,rw /odm
  cp /data/local/tmp/zz-root.rc /odm/etc/init/zz-root.rc
  cp /data/local/tmp/enforce-rootwd.sh /odm/bin/enforce-rootwd.sh
  chmod 644 /odm/etc/init/zz-root.rc
  chmod 755 /odm/bin/enforce-rootwd.sh
  chcon u:object_r:vendor_configs_file:s0 /odm/etc/init/zz-root.rc 2>/dev/null
  sync
  mount -o remount,ro /odm
  echo "installed:"
  tail -3 /odm/etc/init/zz-root.rc
  killall dropbear 2>/dev/null
  /system/bin/sh /odm/bin/start-dropbear.sh >>/data/local/tmp/wd.log 2>&1 &
  sleep 6
  echo "--- port ---"
  netstat -ln 2>/dev/null | grep 2222
  echo "--- passwd ---"
  head -2 /etc/passwd
  echo "--- authkeys ---"
  cat /data/dropbear/.ssh/authorized_keys
  echo "FIX2_DONE"
} > $R 2>&1
chmod 666 $R
