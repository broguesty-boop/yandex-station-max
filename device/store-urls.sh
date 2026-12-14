#!/system/bin/sh
APK=/system/priv-app/YandexAppStore/YandexAppStore.apk
echo "== urls (yandex/store/updater) =="
grep -aohE "https?://[a-zA-Z0-9./_-]{6,90}" "$APK" | grep -iE "yandex|store|updater" | sort -u | head -40
echo "== store endpoints in dex strings =="
grep -aohE "https?://[a-zA-Z0-9./_?=&%:-]{6,120}" "$APK" | sort -u | head -60
echo "== updater host in store? =="
grep -ac "updater.mobile.yandex.net" "$APK" || true
echo DONE
