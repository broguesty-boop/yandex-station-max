#!/system/bin/sh
# watchdog: keep SELinux permissive, adb on 5555, dropbear on 2222
LOG=/data/local/tmp/wd.log
log() { echo "$(date) $*" >> "$LOG"; }
while true; do
  e=$(cat /sys/fs/selinux/enforce 2>/dev/null)
  if [ "$e" != "0" ]; then
    timeout 25 /odm/bin/permissive esc-flip 0x291352c 1 0 >> "$LOG" 2>&1
    log "flip enforce=$(cat /sys/fs/selinux/enforce 2>/dev/null)"
  fi
  p=$(getprop service.adb.tcp.port 2>/dev/null)
  [ "$p" != "5555" ] && setprop service.adb.tcp.port 5555
  if ! pidof dropbear >/dev/null 2>&1; then
    log "dropbear down"
    /system/bin/sh /odm/bin/start-dropbear.sh >>/data/local/tmp/start-dropbear.log 2>&1 &
  fi
  sleep 15
done
