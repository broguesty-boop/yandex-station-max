#!/system/bin/sh
R=/data/local/tmp/wd2.log
log() { echo "$(date) $*" >> $R; }
echo "=== WD2 $(date) uid=$(id -u) enforce=$(cat /sys/fs/selinux/enforce) ===" > $R
chmod 666 $R

# ---- dropbear auth base ----
mkdir -p /data/dropbear/etc /data/dropbear/.ssh
[ -f /data/dropbear/etc/passwd ] || cp /data/local/tmp/passwd /data/dropbear/etc/passwd
[ -f /data/dropbear/etc/shells ] || cp /data/local/tmp/shells /data/dropbear/etc/shells
chmod 700 /data/dropbear/.ssh 2>/dev/null
chmod 600 /data/dropbear/.ssh/authorized_keys 2>/dev/null
# Optional: extra authorized key for client apps (e.g. the Gemini root console).
# Put one "ssh-ed25519 ..." line into /data/local/tmp/gemini_authorized_key;
# it is re-added on every boot and survives /data/dropbear re-creation.
if [ -f /data/local/tmp/gemini_authorized_key ]; then
  KEY=$(cat /data/local/tmp/gemini_authorized_key)
  grep -qF "$KEY" /data/dropbear/.ssh/authorized_keys 2>/dev/null || \
    echo "$KEY" >> /data/dropbear/.ssh/authorized_keys
fi
mount | grep -q "on /system/etc " || mount --bind /data/dropbear/etc /system/etc 2>>$R

# ---- OTA guard: hosts override for the update host ----
H=/data/local/tmp/hosts
if [ ! -f $H ]; then
  {
    echo "127.0.0.1       localhost"
    echo "::1             ip6-localhost"
    echo "0.0.0.0         updater.mobile.yandex.net"
  } > $H
fi
grep -q "updater.mobile.yandex.net" $H || echo "0.0.0.0         updater.mobile.yandex.net" >> $H
# The lite-kit DNS used to enable ADB keeps hijacking quasar.yandex.net to
# its own (closed) IP. Pin the real frontend so the store/io.sdk keep working
# even if DHCP hands out that DNS again after a reboot.
grep -q "quasar.yandex.net" $H || echo "213.180.193.230 quasar.yandex.net" >> $H
chmod 644 $H
mount | grep -q "on /system/etc/hosts " || mount --bind $H /system/etc/hosts 2>>$R

# ---- OTA guard: network rules ----
# legacy global SNI rule (pre-14.12) inspected every TLS packet; the updater uid
# reject below covers it, so drop it once if present.
while iptables -D OUTPUT -p tcp --dport 443 -m string --string "updater.mobile.yandex.net" --algo bm -j REJECT 2>/dev/null; do :; done

arm_ota() {
  iptables -C OUTPUT -m owner --uid-owner 10034 -j REJECT 2>/dev/null || \
    iptables -A OUTPUT -m owner --uid-owner 10034 -j REJECT 2>/dev/null
  ip6tables -C OUTPUT -m owner --uid-owner 10034 -j REJECT 2>/dev/null || \
    ip6tables -A OUTPUT -m owner --uid-owner 10034 -j REJECT 2>/dev/null
}
arm_ota
# one-shot: stop the updater at boot (network is blocked anyway; do not loop-kill to avoid churn)
am force-stop com.yandex.launcher.updaterapp 2>/dev/null

while true; do
  e=$(cat /sys/fs/selinux/enforce 2>/dev/null)
  if [ "$e" != "0" ]; then
    log "enforce=$e -> flip"
    timeout 30 /data/local/tmp/permissive esc-flip 0x291352c 1 0 >>$R 2>&1
    log "flip rc=$? enforce=$(cat /sys/fs/selinux/enforce 2>/dev/null)"
  fi
  p=$(getprop service.adb.tcp.port 2>/dev/null)
  [ "$p" != "5555" ] && setprop service.adb.tcp.port 5555
  if ! pidof dropbear >/dev/null 2>&1; then
    log "dropbear start"
    mount | grep -q "on /system/etc " || mount --bind /data/dropbear/etc /system/etc 2>>$R
    /odm/bin/dropbear -F -E -r /data/dropbear/dropbear_ed25519_host_key -r /data/dropbear/dropbear_rsa_host_key -p 2222 </dev/null >>/data/local/tmp/dropbear.out 2>&1 &
  fi
  # re-arm OTA protections (chains/hosts may be flushed on network changes)
  mount | grep -q "on /system/etc/hosts " || mount --bind $H /system/etc/hosts 2>>$R
  arm_ota
  sleep 15
done
