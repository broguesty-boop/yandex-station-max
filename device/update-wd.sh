#!/system/bin/sh
set -x
echo "== system rw test =="
mount -o remount,rw /system; echo "remount rc=$?"
touch /system/etc/.wtest && echo SYSTEM_WRITE_OK && rm -f /system/etc/.wtest
ls -la /system/etc/passwd 2>&1
echo "== odm update =="
mount -o remount,rw /odm
cp /data/local/tmp/zz-root.rc /odm/etc/init/zz-root.rc
cp /data/local/tmp/enforce-rootwd.sh /odm/bin/enforce-rootwd.sh
chmod 644 /odm/etc/init/zz-root.rc
chmod 755 /odm/bin/enforce-rootwd.sh
sync
mount -o remount,ro /odm
echo "== restart wd =="
killall -9 enforce-rootwd.sh 2>/dev/null
killall -9 sh 2>/dev/null
sleep 1
# restart wd under init via property? just start detached
(/system/bin/sh /odm/bin/enforce-rootwd.sh >>/data/local/tmp/wd.out 2>&1 &)
sleep 2
ps -A 2>/dev/null | grep -E 'dropbear|enforce-rootwd'
cat /sys/fs/selinux/enforce
echo UPDATE_DONE
