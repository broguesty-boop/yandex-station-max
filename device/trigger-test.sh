#!/system/bin/sh
echo "TRIGGER at $(date) uid=$(id -u) ctx=$(cat /proc/self/attr/current 2>/dev/null)" >> /data/local/tmp/rout
cat /sys/fs/selinux/enforce >> /data/local/tmp/rout 2>&1
ls /data/dropbear >> /data/local/tmp/rout 2>&1
