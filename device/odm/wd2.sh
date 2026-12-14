#!/system/bin/sh
ROOT=/odm/root
R=/data/local/tmp/wd2.log
log() { echo "$(date) $*" >> $R; }
echo "=== WD2 $(date) uid=$(id -u) enforce=$(cat /sys/fs/selinux/enforce) ===" > $R
chmod 666 $R

mkdir -p /data/dropbear/etc /data/dropbear/.ssh
[ -f /data/dropbear/etc/passwd ] || cp $ROOT/passwd /data/dropbear/etc/passwd
[ -f /data/dropbear/etc/shells ] || cp $ROOT/shells /data/dropbear/etc/shells
[ -f /data/dropbear/dropbear_ed25519_host_key ] || /odm/bin/dropbearmulti dropbearkey -t ed25519 -f /data/dropbear/dropbear_ed25519_host_key >/dev/null 2>&1
[ -f /data/dropbear/dropbear_rsa_host_key ] || /odm/bin/dropbearmulti dropbearkey -t rsa -s 2048 -f /data/dropbear/dropbear_rsa_host_key >/dev/null 2>&1
cp $ROOT/authorized_keys /data/dropbear/.ssh/authorized_keys
chmod 755 /data/dropbear
chmod 700 /data/dropbear/.ssh
chmod 600 /data/dropbear/.ssh/authorized_keys
mount | grep -q "on /system/etc " || mount --bind /data/dropbear/etc /system/etc 2>>$R

H=$ROOT/hosts
mount | grep -q "on /system/etc/hosts " || mount --bind $H /system/etc/hosts 2>>$R

arm_ota() {
  iptables -C OUTPUT -m owner --uid-owner 10034 -j REJECT 2>/dev/null || \
    iptables -A OUTPUT -m owner --uid-owner 10034 -j REJECT 2>/dev/null
  iptables -C OUTPUT -p tcp --dport 443 -m string --string "updater.mobile.yandex.net" --algo bm -j REJECT 2>/dev/null || \
    iptables -A OUTPUT -p tcp --dport 443 -m string --string "updater.mobile.yandex.net" --algo bm -j REJECT 2>/dev/null
  ip6tables -C OUTPUT -m owner --uid-owner 10034 -j REJECT 2>/dev/null || \
    ip6tables -A OUTPUT -m owner --uid-owner 10034 -j REJECT 2>/dev/null
}
arm_ota
am force-stop com.yandex.launcher.updaterapp 2>/dev/null

while true; do
  e=$(cat /sys/fs/selinux/enforce 2>/dev/null)
  if [ "$e" != "0" ]; then
    timeout 30 $ROOT/permissive esc-flip 0x291352c 1 0 >>$R 2>&1
    log "flip rc=$? enforce=$(cat /sys/fs/selinux/enforce 2>/dev/null)"
  fi
  p=$(getprop service.adb.tcp.port 2>/dev/null)
  [ "$p" != "5555" ] && setprop service.adb.tcp.port 5555
  if ! pidof dropbear >/dev/null 2>&1; then
    log "dropbear start"
    mount | grep -q "on /system/etc " || mount --bind /data/dropbear/etc /system/etc 2>>$R
    /odm/bin/dropbear -F -E -r /data/dropbear/dropbear_ed25519_host_key -r /data/dropbear/dropbear_rsa_host_key -p 2222 </dev/null >>/data/local/tmp/dropbear.out 2>&1 &
  fi
  mount | grep -q "on /system/etc/hosts " || mount --bind $H /system/etc/hosts 2>>$R
  arm_ota
  sleep 15
done
