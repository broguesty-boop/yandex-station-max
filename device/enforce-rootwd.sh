#!/system/bin/sh
# persistent watchdog: permissive (timed), adb 5555, dropbear alive
LOG=/data/local/tmp/wd.log
log() { echo "$(date) $*" >> "$LOG"; }

start_dropbear() {
  if ! pidof dropbear >/dev/null 2>&1; then
    log "starting dropbear"
    (/system/bin/sh /odm/bin/start-dropbear.sh >>/data/local/tmp/start-dropbear.log 2>&1 &)
  fi
}

log "watchdog boot"
# let the GPU/display settle before first exploitation attempt
sleep 40
start_dropbear

while true; do
  e=$(cat /sys/fs/selinux/enforce 2>/dev/null)
  if [ "$e" != "0" ]; then
    log "enforce=$e flipping"
    timeout 25 /odm/bin/permissive esc-flip 0x291352c 1 0 >> "$LOG" 2>&1
    log "flip rc=$? enforce=$(cat /sys/fs/selinux/enforce 2>/dev/null)"
  fi
  port=$(getprop service.adb.tcp.port 2>/dev/null)
  [ "$port" != "5555" ] && setprop service.adb.tcp.port 5555
  start_dropbear
  sleep 15
done
