#!/system/bin/sh
set -x
mount -o remount,rw /odm || exit 1
mkdir -p /odm/bin /odm/etc/init

cp /data/local/tmp/enforce-rootwd.sh /odm/bin/enforce-rootwd.sh
cp /data/local/tmp/zz-root.rc /odm/etc/init/zz-root.rc

chmod 755 /odm/bin/enforce-rootwd.sh
chmod 644 /odm/etc/init/zz-root.rc
chcon u:object_r:vendor_configs_file:s0 /odm/etc/init/zz-root.rc 2>/dev/null

sync
mount -o remount,ro /odm
ls -la /odm/etc/init/zz-root.rc /odm/bin/enforce-rootwd.sh
echo INSTALL_DONE
