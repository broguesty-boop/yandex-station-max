#!/system/bin/sh
# Minimal persistent-root setup for Yandex Station Max (5000000921)
export PATH=/sbin:/system/sbin:/system/bin:/system/xbin:/vendor/bin:/vendor/xbin:/odm/bin:/data/local/tmp:$PATH

echo "[*] remount /odm rw"
mount -o remount,rw /odm || { echo "REMOUNT FAILED"; exit 1; }

mkdir -p /odm/bin /odm/etc/init

echo "[*] installing binaries"
cp /data/local/tmp/permissive /odm/bin/permissive
cp /data/local/tmp/rootd /odm/bin/rootd
cp /data/local/tmp/dropbearmulti /odm/bin/dropbearmulti
ln -sf /odm/bin/dropbearmulti /odm/bin/dropbear
ln -sf /odm/bin/dropbearmulti /odm/bin/dropbearkey
ln -sf /odm/bin/dropbearmulti /odm/bin/dbclient
ln -sf /odm/bin/dropbearmulti /odm/bin/scp

echo "[*] installing scripts"
cp /data/local/tmp/fix-enforce.sh /odm/bin/fix-enforce.sh
cp /data/local/tmp/start-dropbear.sh /odm/bin/start-dropbear.sh
cp /data/local/tmp/su /odm/bin/su
cp /data/local/tmp/adbd-watchdog.sh /odm/bin/adbd-watchdog.sh

echo "[*] installing init rc"
cp /data/local/tmp/rootd.rc /odm/etc/init/rootd.rc
cp /data/local/tmp/zz-adbd.rc /odm/etc/init/zz-adbd.rc
cp /data/local/tmp/zz-permissive.rc /odm/etc/init/zz-permissive.rc
cp /data/local/tmp/enforce-watchdog.sh /odm/etc/init/enforce-watchdog.sh

echo "blocked" > /odm/.ota_blocked

chmod 755 /odm/bin/*
chmod 644 /odm/etc/init/*.rc
chmod 755 /odm/etc/init/*.sh
chcon u:object_r:adbd_exec:s0 /odm/bin/* 2>/dev/null
chcon u:object_r:vendor_configs_file:s0 /odm/etc/init/* 2>/dev/null

sync
mount -o remount,ro /odm

echo "[*] ssh authorized_keys"
mkdir -p /data/dropbear/.ssh
cat /data/local/tmp/authorized_keys >> /data/dropbear/.ssh/authorized_keys
sort -u /data/dropbear/.ssh/authorized_keys -o /data/dropbear/.ssh/authorized_keys.tmp 2>/dev/null && mv /data/dropbear/.ssh/authorized_keys.tmp /data/dropbear/.ssh/authorized_keys
chmod 755 /data/dropbear
chmod 700 /data/dropbear/.ssh
chmod 600 /data/dropbear/.ssh/authorized_keys

echo "[*] cmdin autostart"
cat > /data/local/tmp/cmdin << 'SEOF'
/data/local/tmp/fix-enforce.sh &
/odm/bin/start-dropbear.sh &
/odm/bin/adbd-watchdog.sh &
SEOF
touch /data/local/tmp/rootd.log /data/local/tmp/rout
chmod 666 /data/local/tmp/rootd.log /data/local/tmp/rout
cp /data/local/tmp/fix-enforce.sh /data/local/tmp/fix-enforce.sh
chmod 755 /data/local/tmp/cmdin /data/local/tmp/fix-enforce.sh 2>/dev/null

echo "[*] starting services"
/odm/bin/fix-enforce.sh &
/odm/bin/start-dropbear.sh &
nohup /odm/bin/adbd-watchdog.sh </dev/null >/dev/null 2>&1 &

sleep 5
echo "[*] done"
ls -la /odm/bin | head -20
ps -A 2>/dev/null | grep -E "dropbear|rootd" | head -5
