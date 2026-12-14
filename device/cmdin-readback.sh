#!/system/bin/sh
chmod 666 /data/local/tmp/rout 2>/dev/null
chmod 666 /data/local/tmp/rout 2>/dev/null
cp /data/local/tmp/rout /sdcard/rout.txt 2>/dev/null
chmod 644 /sdcard/rout.txt 2>/dev/null
echo "diag readback done $(date)" >> /sdcard/rout.txt
