#!/system/bin/sh
APK=/system/priv-app/YandexAppStore/YandexAppStore.apk
echo "== refs to updater package =="
grep -ac "com.yandex.launcher.updaterapp" "$APK" || true
echo "== refs to updater host =="
grep -ac "updater.mobile.yandex.net" "$APK" || true
echo "== store permissions =="
dumpsys package com.yandex.devices.appstore | grep -E "INSTALL_PACKAGES|UPDATE_PACKAGES|DELETE_PACKAGES" | head -5
echo "== store uid =="
dumpsys package com.yandex.devices.appstore | grep -E "userId=" | head -2
echo DONE
