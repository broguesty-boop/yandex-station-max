#!/system/bin/sh
{
  echo "ZB2LOG $(date) uid=$(id -u) enforce=$(cat /sys/fs/selinux/enforce)"
  echo "--- wd.log ---"
  tail -40 /data/local/tmp/wd.log 2>&1
  echo "--- start-dropbear.log ---"
  tail -20 /data/local/tmp/start-dropbear.log 2>&1
  echo "--- processes ---"
  ps -A -o USER,PID,PPID,ARGS 2>/dev/null | grep -E 'zboot|watchdog|dropbear|permissive' | head -15
  echo "--- files ---"
  ls -la /data/local/tmp/zboot2.sh /data/local/tmp/cmdin /odm/bin/zboot.sh /odm/bin/watchdog.sh 2>&1
} > /sdcard/zb2.txt 2>&1
chmod 644 /sdcard/zb2.txt
