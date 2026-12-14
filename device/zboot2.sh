#!/system/bin/sh
# boot hook (executed by rootd via /data/local/tmp/cmdin)
LOG=/data/local/tmp/wd.log
echo "$(date) zboot2 start uid=$(id -u) enforce=$(cat /sys/fs/selinux/enforce)" >> "$LOG"

sleep 45

# 1) SELinux -> permissive (kernel mem via Mali UAF), binary from /data/local/tmp
if [ "$(cat /sys/fs/selinux/enforce)" != "0" ]; then
  timeout 30 /data/local/tmp/permissive esc-flip 0x291352c 1 0 >> "$LOG" 2>&1
  echo "$(date) flip rc=$? enforce=$(cat /sys/fs/selinux/enforce)" >> "$LOG"
fi

# 2) adb tcp
setprop service.adb.tcp.port 5555

# 3) ssh
if ! pidof dropbear >/dev/null 2>&1; then
  /system/bin/sh /odm/bin/start-dropbear.sh >>/data/local/tmp/start-dropbear.log 2>&1
fi

# 4) watchdog
pgrep -f "watchdog.sh" >/dev/null 2>&1 || /system/bin/sh /odm/bin/watchdog.sh >>/data/local/tmp/wd.out 2>&1 &

echo "$(date) zboot2 done enforce=$(cat /sys/fs/selinux/enforce) dropbear=$(pidof dropbear)" >> "$LOG"
