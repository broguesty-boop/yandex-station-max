#!/system/bin/sh
echo "== before =="
iptables -S OUTPUT
echo "== delete global string rule (redundant with uid 10034 reject) =="
while iptables -D OUTPUT -p tcp --dport 443 -m string --string "updater.mobile.yandex.net" --algo bm -j REJECT 2>/dev/null; do
  echo "deleted one"
done
echo "== after =="
iptables -S OUTPUT
echo "== hosts still blocked =="
grep updater /system/etc/hosts
echo "== updater uid rule test info =="
iptables -L OUTPUT -n -v | grep 10034
echo DONE
