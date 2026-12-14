#!/system/bin/sh
set -x
mount -o remount,rw /odm
cp /data/local/tmp/zz-root.rc /odm/etc/init/zz-root.rc
cp /data/local/tmp/enforce-rootwd.sh /odm/bin/enforce-rootwd.sh
chmod 644 /odm/etc/init/zz-root.rc
chmod 755 /odm/bin/enforce-rootwd.sh
chcon u:object_r:vendor_configs_file:s0 /odm/etc/init/zz-root.rc 2>/dev/null
sync
mount -o remount,ro /odm
echo "--- installed rc ---"
cat /odm/etc/init/zz-root.rc
killall dropbear 2>/dev/null
sleep 1
/system/bin/sh /odm/bin/start-dropbear.sh
sleep 4
echo "--- port ---"
netstat -ln 2>/dev/null | grep 2222
echo "--- enforce ---"
cat /sys/fs/selinux/enforce
echo INSTALL_FINAL_DONE
