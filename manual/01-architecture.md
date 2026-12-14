## 1. Архитектура станции и карта разделов

### 1.1. Железо и платформа

| Параметр | Значение |
|---|---|
| Модели | YNDX-0008 (Max), YNDX-00052 / YNDX-00053 (Max с Zigbee) |
| SoC | Amlogic S905X2, 4× Cortex-A53 до 1.8 ГГц, G12A |
| GPU | ARM Mali-G31 MP2, драйвер `/dev/mali0` |
| RAM | 2 ГБ LPDDR4 |
| eMMC | 16 ГБ, 5.1 |
| ОС | Android TV 9 (Pie), 64-bit, kernel 4.9.113 |
| ABI | `arm64-v8a` |
| Прошивка | `PPR1.180610.011.5000000921`, сборка 16.10.2026 |
| Платформа | `ro.yndx.quasar.platform = yandexstation_2` |
| ОС-ветка | `ro.yndx.build.os = YaOS_X` |

Станция Max — это полноценный Android TV, а не Buildroot-устройство младших
моделей. Из этого следуют три важных факта:

1. Здесь есть `zygote`, `system_server`, `SurfaceFlinger`, `netd`,
   `installd`, `media_session` — почти всё, как на телефоне.
2. `/system` и `/vendor` проверяются dm-verity и залоченным bootloader’ом.
3. Единственные разделы, которые можно безопасно менять и которые
   переживают перезагрузку, — `/odm` и `/data`.

Проверить всё это можно так:

```sh
adb -s <STATION_IP>:5555 shell getprop ro.build.display.id
adb -s <STATION_IP>:5555 shell getprop ro.build.date
adb -s <STATION_IP>:5555 shell getprop ro.build.fingerprint
adb -s <STATION_IP>:5555 shell getprop ro.yndx.build.os
adb -s <STATION_IP>:5555 shell getprop ro.yndx.quasar.platform
adb -s <STATION_IP>:5555 shell uname -a
```

### 1.2. Разделы и проверка целостности

| Раздел | ФС | Доступ | Переживает reboot | Переживает OTA | Комментарий |
|---|---|---|---|---|---|
| `/system` | ext4 + dm-verity | ro | да | перезаписывается | менять нельзя |
| `/vendor` | ext4 + dm-verity | ro | да | перезаписывается | менять нельзя |
| `/boot` | boot image | ro | да | перезаписывается | не трогать |
| `/odm` | ext4 | rw (remount) | да | **нет** | сюда ставится persistence |
| `/data` | ext4 | rw | да | обычно да (wipe при reset) | здесь ключи, кэш, APK |
| `/cache` | ext4 | rw | да | может стираться | не использовать для persistence |

`/odm` — vendor-раздел без dm-verity. Именно поэтому в него кладут
init-юниты и бинарники: bootloader их не проверяет, а `init` читает
`/odm/etc/init/*.rc` на раннем этапе загрузки. После OTA раздел
перезаписывается, и root исчезает.

Проверка монтирования:

```sh
adb shell mount | grep -E ' /(system|vendor|odm|data) '
adb shell cat /proc/mounts | grep odm
```

Типичный вывод на нашей станции:

```
/dev/block/odm on /odm type ext4 (ro,seclabel,relatime,...)
/dev/block/data on /data type ext4 (rw,seclabel,nosuid,nodev,noatime,...)
```

`ro` у `/odm` — это нормально; перед установкой его перемонтируют в rw:

```sh
mount -o remount,rw /odm
# ... изменения ...
mount -o remount,ro /odm
```

### 1.3. Цепочка загрузки

Упрощённо:

```
BootROM → bootloader (locked, vbmeta) → kernel 4.9.113
   → init (Android 9)
       → монтирование /system, /vendor, /odm, /data
       → парсинг /odm/etc/init/*.rc
       → zygote → system_server
       → SurfaceFlinger, netd, installd, media, launcher
       → sys.boot_completed=1
           → наши сервисы (enforce_wd, rootd)
```

Нас интересуют два механизма:

1. **`init`-сервисы из `/odm/etc/init`.** Синтаксис как у обычных `.rc`:
   `service`, `class`, `user`, `seclabel`, `oneshot`, `on property:...`.
2. **Property-триггеры.** `on property:sys.boot_completed=1` срабатывает,
   когда система полностью поднялась и `/data` расшифрован/смонтирован.

Именно поэтому watchdog стартует не «в начале», а после `boot_completed`:
до этого `/data` может быть ещё недоступен, а SELinux — Enforcing.

### 1.4. SELinux и домены

Android 9 всегда стартует в `Enforcing`. Эксплойт переключает байт
`selinux_enforcing` в памяти ядра в `0`; после этого система работает в
`Permissive`, но **не** становится «без SELinux»: контексты и проверки
остаются, просто запреты логируются, а не блокируются.

Что важно на практике:

- `getenforce` → `Permissive` — признак, что `esc-flip` сработал.
- Процесс watchdog’а работает в домене `u:r:shell:s0` (см. `zz-root.rc`),
  поэтому ему доступны действия, которых нет у обычного приложения.
- Приложения (Gemini, магазин) остаются в своих доменах
  (`u:r:yandex_iosdk_app:s0` и т.п.); permissive лишь снимает блокировки.
- Файлам в `/odm` нужно правильное selinux-контекстное значение
  (`u:object_r:vendor_configs_file:s0` для `.rc`,
  `u:object_r:adbd_exec:s0` для бинарников). Иначе `init` их не увидит или
  не сможет запустить.

Проверки:

```sh
adb shell getenforce
adb shell cat /sys/fs/selinux/enforce      # 0 = permissive
adb shell ls -Z /odm/etc/init/zz-root.rc
adb shell ls -Z /odm/bin/permissive
adb shell dmesg | grep -i avc | tail -20
```

### 1.5. Сеть, DNS и iptables

Станция получает адрес по DHCP на `eth0`. DNS приходит от DHCP-сервера
(обычно роутера) и передаётся в `netd`. Android 9 хранит настройки
резолвера по `netid`; у Ethernet в наших тестах это `network{100}`.

Посмотреть:

```sh
adb shell dumpsys connectivity | grep -E 'NetworkAgentInfo|DnsAddresses|network\{'
adb shell getprop net.dns1
adb shell ip addr show eth0
adb shell ip route
```

Исходящие правила фильтруются цепочками:

```
OUTPUT → oem_out
       → fw_OUTPUT
       → st_OUTPUT
       → bw_OUTPUT
```

Наша OTA-блокировка добавляет правило прямо в `OUTPUT`:

```
-A OUTPUT -m owner --uid-owner 10034 -j REJECT
```

Важно: `REJECT` по uid срабатывает для пакетов, созданных процессом с этим
uid, независимо от домена/порта. Это надёжнее, чем блокировка по строке
SNI, которая заставляла ядро проверять каждый TLS-пакет.

DNS-подмена со стороны стенда lite-kit — отдельная проблема. Она отвечает
на `quasar.yandex.net` своим IP, на котором закрыт 443. Магазин и `io.sdk`
ходят через этот хост, поэтому получают мёртвый адрес и таймаутят. Лечится
нормальным DNS + пином в hosts (глава 8).

### 1.6. Пакеты, UID и роли

UID в Android назначаются при установке; на разных прошивках могут
отличаться. Не хардкодьте их без проверки.

| Пакет | Роль | UID на нашей станции |
|---|---|---|
| `com.yandex.devices.appstore` | системный магазин | 10033 |
| `com.yandex.launcher.updaterapp` | OTA-обновлятор | 10034 |
| `com.yandex.io.sdk` | IoCom/io.sdk, сетевой транспорт | 10039 |
| `com.station.gemini` | наше скрытое приложение | назначается при установке |
| `com.yandex.tv.services.platform` | платформенные сервисы, ADB | системный |
| `com.yandex.tv.alice` | Алиса | системный |

Проверка:

```sh
adb shell dumpsys package com.yandex.devices.appstore | grep -m1 userId=
adb shell dumpsys package com.yandex.launcher.updaterapp | grep -m1 userId=
adb shell dumpsys package com.yandex.io.sdk | grep -m1 userId=
adb shell cmd package list packages | grep -i yandex
```

Магазин — **protected**-пакет: `pm disable`, `pm suspend`, `am force-stop`
система игнорирует. Остановить его можно только `kill -9` от root.

### 1.7. Что переживает что

| Изменение | Reboot | OTA | Factory reset |
|---|---|---|---|
| `/odm/etc/init/*.rc` | да | **нет** | нет |
| `/odm/bin/*` | да | **нет** | нет |
| `/data/local/tmp/wd2.sh` | да | да | **нет** |
| `/data/dropbear` | да | да | **нет** |
| hosts-пин в `/data/local/tmp/hosts` | да | да | нет |
| iptables-правила | нет (watchdog возвращает) | нет | нет |
| `ndc resolver` | нет | нет | нет |
| APK `com.station.gemini` | да | да | **нет** |

Отсюда правило: всё, что должно выжить перезагрузку, кладём в `/odm` или
`/data`; всё, что должно выжить OTA, — только в `/data` (но OTA мы всё
равно блокируем); после factory reset восстанавливаем вручную.

### 1.8. Ресурсы и почему станция «тормозит»

2 ГБ RAM и 4 слабых ядра — это мало для Android TV. В покое load average
может быть 2–4, свободной памяти ~90 МБ, `audioserver` и `io.sdk` греют
CPU. Это не поломка, а норма для данной платформы. Но при диагностике
важно отличать «медленно из-за нехватки CPU» от «висит из-за сети»:

```sh
adb shell uptime
adb shell cat /proc/meminfo | head -5
adb shell top -n 1 -b | head -20
adb shell dumpsys cpuinfo | head -20
```

Если магазин не грузится, а `top` показывает 90% idle — проблема не в
производительности, а в сети/DNS. Если load 8+ и `iowait` высокий —
смотрите `logcat` на таймауты и `dmesg` на ошибки eMMC.

### 1.9. Главные инварианты

1. **Не писать в `/system`, `/vendor`, `/boot`.** Это dm-verity и
   bootloop.
2. **Не снимать `+x` с каталогов `/data/dropbear/etc`.** Иначе zygote не
   прочитает контексты, приложения получат серый экран, Settings упадёт.
3. **Не оставлять DNS стенда lite-kit после включения ADB.** Иначе
   магазин и `quasar.yandex.net` ломаются.
4. **Не удалять `wd2.sh` и `zz-root.rc` «на время».** После ребута root
   пропадёт, а вернуть его без ADB будет сложно.
5. **OTA не включать.** Новое ядро = другой оффсет = потеря root.
