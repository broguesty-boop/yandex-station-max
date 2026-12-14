#!/system/bin/sh
set -x
# place latest wd2/rc into /odm and /data/local/tmp
mount -o remount,rw /odm || exit 1
cp /data/local/tmp/zz-root.rc /odm/etc/init/zz-root.rc
chmod 644 /odm/etc/init/zz-root.rc
chcon u:object_r:vendor_configs_file:s0 /odm/etc/init/zz-root.rc 2>/dev/null
sync
mount -o remount,ro /odm
chmod 755 /data/local/tmp/wd2.sh /data/local/tmp/permissive
echo "--- rc ---"; cat /odm/etc/init/zz-root.rc
echo INSTALL_WD2_DONE
