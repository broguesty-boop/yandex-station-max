#!/system/bin/sh
# boot hook executed by rootd at boot (single line in /data/local/tmp/cmdin)
LOG=/data/local/tmp/wd.log
echo "$(date) zboot start" >> "$LOG"

# wait for android + GPU to settle
sleep 45

# make SELinux permissive (kernel memory via Mali UAF)
if [ "$(cat /sys/fs/selinux/enforce)" != "0" ]; then
  timeout 25 /odm/bin/permissive esc-flip 0x291352c 1 0 >> "$LOG" 2>&1
  echo "$(date) flip rc=$? enforce=$(cat /sys/fs/selinux/enforce)" >> "$LOG"
fi

# adb tcp
setprop service.adb.tcp.port 5555

# ssh
pidof dropbear >/dev/null 2>&1 || /system/bin/sh /odm/bin/start-dropbear.sh >>/data/local/tmp/start-dropbear.log 2>&1

# watchdog loop
pgrep -f "watchdog.sh" >/dev/null 2>&1 || /system/bin/sh /odm/bin/watchdog.sh >>/data/local/tmp/wd.out 2>&1 &

echo "$(date) zboot done" >> "$LOG"
