#!/system/bin/sh
# installs the boot hook into /odm and points rootd's cmdin at it
set -x
mount -o remount,rw /odm || exit 1
cp /data/local/tmp/zboot.sh /odm/bin/zboot.sh
cp /data/local/tmp/watchdog.sh /odm/bin/watchdog.sh
chmod 755 /odm/bin/zboot.sh /odm/bin/watchdog.sh
echo "/odm/bin/zboot.sh" > /data/local/tmp/cmdin
chmod 755 /data/local/tmp/cmdin
sync
mount -o remount,ro /odm
echo "--- zboot ----"
cat /odm/bin/zboot.sh
echo "--- cmdin ----"
cat /data/local/tmp/cmdin
echo INSTALL_BOOT_DONE
