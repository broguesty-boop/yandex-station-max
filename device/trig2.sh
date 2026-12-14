#!/system/bin/sh
{
  echo "TRIG2 $(date) uid=$(id -u) enforce=$(cat /sys/fs/selinux/enforce)"
  echo "--- scripts ---"
  ps -A -o USER,PID,PPID,ARGS 2>/dev/null | grep -E 'enforce-rootwd|start-dropbear|dropbear' | head
  echo "--- wd.log ---"
  tail -15 /data/local/tmp/wd.log 2>&1
  echo "--- dropbear.log ---"
  tail -6 /data/dropbear/dropbear.log 2>&1
  echo "--- start-dropbear.log ---"
  tail -10 /data/local/tmp/start-dropbear.log 2>&1
} > /sdcard/trig2.txt 2>&1
chmod 644 /sdcard/trig2.txt
