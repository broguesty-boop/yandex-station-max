#!/system/bin/sh
echo "ROOTD-TRIGGER $(date) uid=$(id -u) ctx=$(cat /proc/self/attr/current 2>/dev/null)" >> /data/local/tmp/rout
echo "enforce=$(cat /sys/fs/selinux/enforce 2>/dev/null)" >> /data/local/tmp/rout
ls /odm/bin >> /data/local/tmp/rout 2>&1
echo "END" >> /data/local/tmp/rout
