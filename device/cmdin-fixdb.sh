#!/system/bin/sh
# fix dropbear service path: dropbearmulti must be invoked as 'dropbear'
set -x
BIN=/odm/bin

# start now
$BIN/dropbear -F -E -r /data/dropbear/dropbear_ed25519_host_key -r /data/dropbear/dropbear_rsa_host_key -p 2222 </dev/null >>/data/local/tmp/dropbear.out 2>&1 &

# persist corrected rc + watchdog
mount -o remount,rw /odm
cat > /odm/etc/init/zz-root.rc << 'RCEOF'
service dropbear_svc /odm/bin/dropbear -F -E -r /data/dropbear/dropbear_ed25519_host_key -r /data/dropbear/dropbear_rsa_host_key -p 2222
    class main
    user root
    group root shell
    seclabel u:r:shell:s0
    disabled

service enforce_wd /system/bin/sh /odm/bin/enforce-rootwd.sh
    class main
    user root
    group root shell
    seclabel u:r:shell:s0
    disabled

on property:sys.boot_completed=1
    start dropbear_svc
    start enforce_wd
RCEOF
cat > $BIN/enforce-rootwd.sh << 'WDE0F'
#!/system/bin/sh
LOG=/data/local/tmp/wd.log
log() { echo "$(date) $*" >> "$LOG"; }
while true; do
  e=$(cat /sys/fs/selinux/enforce 2>/dev/null)
  if [ "$e" != "0" ]; then
    /odm/bin/permissive esc-flip 0x291352c 1 0 >> "$LOG" 2>&1
    log "flip rc=$? enforce=$(cat /sys/fs/selinux/enforce 2>/dev/null)"
  fi
  port=$(getprop service.adb.tcp.port 2>/dev/null)
  [ "$port" != "5555" ] && setprop service.adb.tcp.port 5555
  if ! pidof dropbear >/dev/null 2>&1; then
    log "dropbear respawn"
    /odm/bin/dropbear -F -E -r /data/dropbear/dropbear_ed25519_host_key -r /data/dropbear/dropbear_rsa_host_key -p 2222 </dev/null >>/data/local/tmp/dropbear.out 2>&1 &
  fi
  sleep 15
done
WDE0F
chmod 755 $BIN/enforce-rootwd.sh
chmod 644 /odm/etc/init/zz-root.rc
chcon u:object_r:vendor_configs_file:s0 /odm/etc/init/zz-root.rc 2>/dev/null
sync
mount -o remount,ro /odm

sleep 2
ps -A 2>/dev/null | grep dropbear >> /data/local/tmp/rout
netstat -ln 2>/dev/null | grep 2222 >> /data/local/tmp/rout
echo FIX_DONE >> /data/local/tmp/rout
chmod 666 /data/local/tmp/rout
