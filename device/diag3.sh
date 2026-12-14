#!/system/bin/sh
echo "enforce=$(cat /sys/fs/selinux/enforce)"
for s in rootd dropbear_svc enforce_wd; do echo "$s=$(getprop init.svc.$s)"; done
echo "--- wd.log ---"; tail -20 /data/local/tmp/wd.log 2>&1
echo "--- dropbear.log ---"; tail -8 /data/dropbear/dropbear.log 2>&1
echo "--- start-dropbear.log? ---"; ls -la /data/local/tmp/*.log 2>&1
echo DIAG3_DONE
