#!/system/bin/sh
L=/sdcard/upd-ok.txt
{
  echo "UPD $(date) uid=$(id -u) enforce=$(cat /sys/fs/selinux/enforce)"
  mount -o remount,rw /odm || exit 1
  cp /data/local/tmp/zz-root.rc /odm/etc/init/zz-root.rc
  cp /data/local/tmp/enforce-rootwd.sh /odm/bin/enforce-rootwd.sh
  chmod 644 /odm/etc/init/zz-root.rc
  chmod 755 /odm/bin/enforce-rootwd.sh
  chcon u:object_r:vendor_configs_file:s0 /odm/etc/init/zz-root.rc 2>/dev/null
  sync
  mount -o remount,ro /odm
  echo "--- rc ---"
  cat /odm/etc/init/zz-root.rc
  echo "--- wd head ---"
  head -5 /odm/bin/enforce-rootwd.sh
} > $L 2>&1
chmod 644 $L
