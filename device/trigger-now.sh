#!/system/bin/sh
echo "TRIGGER $(date) uid=$(id -u) enforce=$(cat /sys/fs/selinux/enforce)" > /sdcard/rootd-ok.txt
chmod 644 /sdcard/rootd-ok.txt
