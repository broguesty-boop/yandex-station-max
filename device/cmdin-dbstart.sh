#!/system/bin/sh
cp /data/dropbear/dropbear.log /sdcard/dropbear.log 2>/dev/null
chmod 644 /sdcard/dropbear.log 2>/dev/null
cp /data/local/tmp/dropbear.out /sdcard/dropbear.out 2>/dev/null
chmod 644 /sdcard/dropbear.out 2>/dev/null
echo "=== manual start $(date) ===" >> /sdcard/dropbear.out
/odm/bin/dropbearmulti -F -E -r /data/dropbear/dropbear_ed25519_host_key -r /data/dropbear/dropbear_rsa_host_key -p 2222 </dev/null >>/sdcard/dropbear.out 2>&1 &
sleep 2
ps -A 2>/dev/null | grep dropbear >> /sdcard/dropbear.out
netstat -ln 2>/dev/null | grep 2222 >> /sdcard/dropbear.out
echo READY >> /data/local/tmp/rout
