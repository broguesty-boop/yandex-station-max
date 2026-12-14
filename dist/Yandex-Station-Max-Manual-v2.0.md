# Yandex Station Max — большое руководство

**Root · постоянство · OTA · магазин · scrcpy · Gemini · медиа-стек**

Версия 2.0 (расширенная) · 14.12.2026 · прошивка
`PPR1.180610.011.5000000921` · Android 9 (SDK 28) · kernel 4.9.113 ·
Amlogic S905X2 / Mali-G31 · `yandexstation_2`, YNDX-0008 / YNDX-00052 /
YNDX-00053.

Это не короткая шпаргалка, а полный инженерный мануал: теория, точные
команды, разбор логов, проверки после каждого шага, типовые поломки и
способы отката. Он собран по живой станции, на которой root, watchdog,
Dropbear, блокировка OTA, scrcpy, скрытое Gemini-приложение и фикс магазина
работают одновременно.

---

## Для кого это

- Для владельца станции, который хочет повторить настройку с нуля.
- Для инженера, которому нужно понять, *почему* это работает, а не просто
  скопировать команды.
- Для того, кто уже всё сломал и ищет раздел «Восстановление».

Все команды проверены на указанной прошивке. На другой прошивке оффсет
эксплойта, набор пакетов и поведение системы могут отличаться — сначала
прочитайте главу 1 и раздел «Ограничения».

---

## Обозначения

| Обозначение | Значение |
|---|---|
| `<STATION_IP>` | IP-адрес станции в вашей LAN, например `192.168.1.50` |
| `<PC>` | ваш компьютер (Windows/Linux/macOS), с которого вы работаете |
| `adb` | Android Debug Bridge из platform-tools |
| `root#` | команда выполняется от uid 0 (SSH/dropbear или `su`) |
| `shell$` | обычный `adb shell` (uid 2000) |
| `⚠` | действие может привести к потере доступа или кирпичу |
| `✔` | проверка, которую нужно выполнить перед следующим шагом |

Уровни риска:

- **зелёный** — обратимо, не трогает системные разделы;
- **жёлтый** — меняет `/odm` или `/data`, требует понимания;
- **красный** — риск bootloop/потери root; только с планом отката.

---

## Содержание

1. Архитектура станции и карта разделов
2. Подготовка рабочего места
3. Включение ADB через lite-kit
4. GPU-эксплойт Mali и получение root
5. Постоянство root: init, `/odm`, watchdog
6. SSH/Dropbear и удалённый доступ
7. Блокировка OTA
8. Магазин приложений: полный разбор зависания
9. scrcpy: экран и управление с ПК
10. Скрытое приложение Gemini
11. Медиа-стек: Quasar Bridge, SmartTube, Spotify, AirPlay 2
12. Диагностика: logcat, dumpsys, procfs, tcpdump
13. Восстановление: 12 Playbook’ов
14. Безопасность, ключи и публикация
15. Чек-листы, шпаргалка, FAQ, глоссарий

---

## Что нового в версии 2.0

- 15 глав вместо 14 коротких разделов, добавлены теория эксплойта, разбор
  boot-chain, SELinux, iptables-цепочек и Binder.
- Подробные процедуры с ожидаемым выводом команд и критериями «готово».
- Отдельные большие главы по магазину, Gemini, медиа-стеку и диагностике.
- 12 сценариев восстановления, включая bootloop, потерю SSH/ADB, OTA,
  серый экран SmartTube и сброс ключей.
- Чек-листы после перезагрузки и перед публикацией репозитория.

---

## Если вы спешите

Минимальный путь: глава 2 → 3 → 4 → 5 → 6. Затем, по желанию, 7 (OTA),
9 (scrcpy), 10 (Gemini), 8 (магазин). Перед любым изменением прочитайте
главу 1 и «Красные» пункты главы 13.

---

## Лицензия и ответственность

Код и текст распространяются по MIT (см. `LICENSE`). Root и модификация
прошивки лишают гарантии, могут привести к кирпичу и потере данных.
Делайте это только на своём устройстве и в своей сети. Авторы не несут
ответственности за последствия. Торговые марки принадлежат их владельцам;
проект не связан с Яндексом и Google.

---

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

---

## 2. Подготовка рабочего места

Прежде чем что-то менять на станции, подготовьте ПК, сеть и резервные
копии. Половина «кирпичей» в таких проектах — не эксплойт, а потерянный
доступ и отсутствие плана отката.

### 2.1. Что нужно на ПК

| Компонент | Зачем | Проверка |
|---|---|---|
| `adb` (platform-tools) | установка APK, shell, scrcpy, логи | `adb version` |
| SSH-клиент | root-shell после Dropbear | `ssh -V` |
| Python 3 | сборка гайда, вспомогательные скрипты | `python --version` |
| Git | репозиторий, обновления | `git --version` |
| 7-Zip / tar | архивы, прошивки | — |
| scrcpy | экран и управление | `scrcpy --version` |

Windows: platform-tools распакуйте в `C:\station-max\tools\platform-tools`
и добавьте в `PATH` либо вызывайте `adb.exe` по полному пути. Не
устанавливайте «ADB от неизвестного сайта»: берите с
<https://developer.android.com/tools/releases/platform-tools>.

Linux:

```bash
sudo apt-get install -y android-tools-adb openssh-client python3 git
```

macOS:

```bash
brew install android-platform-tools openssh python3 git
```

### 2.2. Рабочая папка

Заведите отдельный каталог, чтобы не смешивать ключи, APK и прошивки:

```
station-max/
  tools/            # JDK, SDK, platform-tools, scrcpy, статические curl/tcpdump
  keys/             # ваши SSH-ключи (не в git!)
  backup/           # дампы props, package list, hosts, iptables
  apk/              # собранные APK
  logs/             # logcat, dmesg, tcpdump
```

Ключи и `backup/` сразу добавьте в `.gitignore`. Приватный ключ,
попавший в git или в чат, считается скомпрометированным.

### 2.3. Узнать IP станции

Варианты:

1. В роутере — DHCP leases, ищите MAC `ac:ba:c0:...` или hostname
   `yandexstation`.
2. С ПК: `ping yandexstation.local` (mDNS может не работать).
3. Сканирование LAN:

```bash
# Linux/macOS
nmap -sn 192.168.1.0/24 | grep -B2 -i yandex
# Windows PowerShell
1..254 | ForEach-Object { Test-Connection -Count 1 -Quiet "192.168.1.$_" }
arp -a | findstr /i "ac-ba-c0"
```

4. На самой станции (если есть доступ к экрану): Settings → Network →
   Ethernet → IP address.

Зафиксируйте IP в DHCP-резервации роутера. Если адрес сменится, скрипты
и scrcpy перестанут находить станцию.

### 2.4. Подготовка станции

- Подключите Ethernet. Wi-Fi на таких устройствах менее стабилен, а
  Dropbear/ADB чувствительны к потерям.
- Отключите «энергосбережение»/заставку, чтобы экран не гас во время
  работы: Settings → Device Preferences → Screen saver / Sleep.
- Проверьте дату и время: неверные часы ломают TLS (сертификат
  «ещё не действует»/«истёк»), и lite-kit не сработает.
- Запишите текущие настройки сети: IP, шлюз, DNS.

### 2.5. Резервная копия «до»

Снимите baseline. Это не полный дамп прошивки, но он позволит сравнить
состояние и восстановить конфиги:

```bash
mkdir -p backup
adb connect <STATION_IP>:5555
adb -s <STATION_IP>:5555 shell getprop > backup/props-before.txt
adb -s <STATION_IP>:5555 shell pm list packages -f > backup/packages-before.txt
adb -s <STATION_IP>:5555 shell dumpsys package > backup/dumpsys-package-before.txt
adb -s <STATION_IP>:5555 shell "mount; df -h" > backup/mounts-before.txt
adb -s <STATION_IP>:5555 shell "cat /proc/partitions" > backup/partitions-before.txt
adb -s <STATION_IP>:5555 shell "cat /system/etc/hosts" > backup/hosts-before.txt
```

После получения root добавьте:

```bash
adb shell "iptables-save; ip6tables-save" > backup/iptables-before.txt
adb shell "cmd appops get com.yandex.launcher.updaterapp RUN_IN_BACKGROUND" \
  > backup/appops-updater-before.txt
```

### 2.6. Сервер lite-kit

Для включения ADB нужен HTTPS/DNS-сервер, который отвечает станции вместо
Яндекса. Подойдёт:

- отдельная Debian/Ubuntu VM с bridged-сетью в той же LAN;
- Raspberry Pi;
- старый роутер с OpenWrt (сложнее);
- VPS — только если станция и сервер видят друг друга, а трафик не
  выходит в интернет.

Не используйте WSL2 в NAT-режиме: станция не увидит DNS/443 внутри WSL.
Нужен bridged-адаптер или отдельная машина.

Минимальные требования:

| Параметр | Значение |
|---|---|
| IP | статический, например `192.168.1.10` |
| Порты | 53/udp+tcp, 80/tcp, 443/tcp |
| Пакеты | `nginx`, `dnsmasq`, `openssl`, `curl`, `python3` |
| Сертификат | цепочка для `*.quasar.yandex.net`, которой доверяет станция |
| Файрвол | разрешить LAN → сервер; наружу ничего не публиковать |

Сертификаты в публичный репозиторий не входят (авторские права и
безопасность). В `certs/README.md` описано, что нужно; сам стенд и его
сертификаты берите из проекта lite-kit и используйте только в своей
изолированной сети.

Проверка, что DNS-сервер поднялся:

```bash
dig @192.168.1.10 quasar.yandex.net A +short
# ожидаем 192.168.1.10
curl -k -s -o /dev/null -w '%{http_code}\n' \
  --resolve quasar.yandex.net:443:192.168.1.10 \
  https://quasar.yandex.net/generate_204
# ожидаем 204
```

### 2.7. SSH-ключ для станции

Сгенерируйте отдельную пару. Не используйте свой личный ключ.

```bash
ssh-keygen -t ed25519 -a 100 -C "station-max-root" -f ~/.ssh/id_station
```

Приватный ключ (`id_station`) остаётся на ПК, публичный
(`id_station.pub`) попадёт в `/data/dropbear/.ssh/authorized_keys`.
Права:

```bash
chmod 600 ~/.ssh/id_station
chmod 644 ~/.ssh/id_station.pub
```

Windows:

```powershell
ssh-keygen -t ed25519 -C "station-max-root" -f $env:USERPROFILE\.ssh\id_station
icacls $env:USERPROFILE\.ssh\id_station /inheritance:r /grant:r "$($env:USERNAME):(R)"
```

### 2.8. Изоляция стенда

Стенд lite-kit — это доверенный HTTPS/DNS для станции. Если он доступен
из интернета, кто угодно сможет подсунуть станции конфиг. Держите его:

- только в LAN;
- без проброса портов на роутере;
- с отдельным паролем/ключами;
- выключенным после включения ADB.

### 2.9. Чек-лист подготовки

- [ ] `adb version` работает, platform-tools свежие.
- [ ] IP станции известен и зарезервирован.
- [ ] Станция на Ethernet, время верное.
- [ ] Baseline-файлы сняты в `backup/`.
- [ ] SSH-пара сгенерирована, приватный ключ не в git.
- [ ] DNS/HTTPS-стенд проверен `dig` и `curl`.
- [ ] Понятен план отката: как минимум доступ к экрану и питанию.

Дальше — глава 3, включение ADB.

---

## 3. Включение ADB через lite-kit

### 3.1. Почему нельзя просто включить «Отладку по USB»

На Station Max нет пользовательского переключателя ADB, как на телефоне.
Порт `:5555` закрыт, а `adb tcpip 5555` некуда отправить — ADB ещё не
включён. Включение делает системный сервис
`com.yandex.tv.services.platform`: он периодически запрашивает у облака
конфигурацию (`/get_sync_info`) и, если в ответе стоит
`remoteActivation: true`, поднимает сетевой ADB.

Схема:

```
Station → DNS quasar.yandex.net → lite-kit (192.168.1.10)
        → HTTPS GET /get_sync_info
        ← JSON: adbd.remoteActivation=true,
                config.system_config.com.yandex.tv.services.platform.adbEnabled=true
        → platform service запускает adbd на 0.0.0.0:5555
```

Наш стенд отдаёт модифицированный `real_sync_info.json`; в нём уже есть
оба поля:

```json
{
  "adbd": { "remoteActivation": true, "network": true,
            "fullDurationMs": 31536000000 },
  "config": { "system_config": {
    "adbd": { "remoteActivation": true },
    "com.yandex.tv.services.platform": { "adbEnabled": true }
  }}
}
```

`fullDurationMs = 31536000000` — это ~1 год в миллисекундах; таймер, после
которого ADB может отключиться, если конфиг не обновится. Мы всё равно
включаем постоянный ADB через watchdog, так что на него не полагаемся.

### 3.2. Установка стенда

На Debian/Ubuntu-машине в LAN:

```bash
git clone https://github.com/krevetkqqq/lite-kit
cd lite-kit
# следуйте README проекта: сертификаты, nginx, dnsmasq
```

Наш репозиторий содержит вспомогательные конфиги:

```bash
sudo ./scripts/00_setup_host.sh        # зависимости хоста
sudo ./scripts/01_setup_server.sh 192.168.1.10
```

`01_setup_server.sh`:

1. ставит `nginx`, `dnsmasq`, `curl`, `openssl`;
2. копирует сертификаты в `/opt/fakequasar/certs`;
3. правит `real_sync_info.json` (adb-поля + `uniProxyUrl`);
4. включает site `quasar.conf`;
5. добавляет `dnsmasq.d/station_max.conf`.

Если сертификатов нет, скрипт остановится — это ожидаемо. Без доверенной
цепочки станция отвергнет HTTPS, и конфиг не применится.

Проверка сервера:

```bash
sudo nginx -t
sudo systemctl status nginx --no-pager
sudo systemctl status dnsmasq --no-pager
ss -lntup | grep -E ':53|:80|:443'
```

### 3.3. Направить станцию на стенд

Два способа.

**A. DHCP (правильный).** В роутере укажите DNS-сервер `192.168.1.10`
для станции (DHCP option 6) или статическую аренду с этим DNS.
Перезагрузите станцию.

**B. Вручную на станции.** Settings → Network → Ethernet → выберите сеть →
IP settings → Static/Manual → DNS 1 = `192.168.1.10`. Перезагрузите.

Не оставляйте этот DNS навсегда: после включения ADB его нужно вернуть,
иначе `quasar.yandex.net` будет указывать на стенд, и магазин сломается
(глава 8).

### 3.4. Что должно произойти

После перезагрузки станция через 30–90 секунд обратится к стенду. В
логах nginx:

```bash
sudo tail -f /var/log/nginx/access.log | grep -i sync
# 192.168.1.50 - - "GET /get_sync_info HTTP/1.1" 200 ...
```

На станции (если есть экран/локальная консоль) можно проверить:

```bash
getprop | grep -i adb
# service.adb.tcp.port=5555
```

С ПК:

```bash
adb connect <STATION_IP>:5555
adb devices
# 192.168.1.50:5555   device
adb -s <STATION_IP>:5555 shell id
# uid=2000(shell) gid=2000(shell) ...
```

`uid=2000(shell)` — успех. Root на этом шаге ещё нет.

### 3.5. Если ADB не поднялся

Проверяйте по порядку.

1. **DNS.** На станции `getprop net.dns1` должен быть IP стенда.
   Если там старый DNS — перезагрузите или переключите сеть.
2. **Резолв.** С ПК:

   ```bash
   dig @192.168.1.10 quasar.yandex.net A +short
   ```

   Должен вернуться IP стенда, а не `213.180.193.230`.

3. **HTTPS.** С ПК:

   ```bash
   curl -vk --resolve quasar.yandex.net:443:192.168.1.10 \
     https://quasar.yandex.net/get_sync_info | head
   ```

   Если ошибка сертификата — станция тоже её получит. Проверьте цепочку,
   дату, SNI.

4. **Логи станции.** Через экран/локальный shell:

   ```bash
   logcat -d | grep -iE 'quasar|sync_info|ssl|certificate|platform' | tail -50
   ```

5. **Порт 5555.** Если `adb connect` отказывает:

   ```bash
   nc -vz <STATION_IP> 5555
   ```

   Порт закрыт — конфиг не применился. Порт открыт, но `unauthorized` —
   на станции диалог «Разрешить отладку»; подтвердите пультом.

6. **Время.** Если часы станции отстают на годы, TLS не пройдёт. Проверьте
   `date` и синхронизацию.

7. **Кэш DNS.** Иногда помогает `reboot` станции, а не повторный запрос.

### 3.6. Сразу после получения ADB

1. Зафиксируйте доступ:

   ```bash
   adb -s <STATION_IP>:5555 shell getprop > backup/props-adb.txt
   adb -s <STATION_IP>:5555 shell pm list packages -f > backup/packages-adb.txt
   ```

2. **Верните нормальный DNS.** На станции (пока нет root — через Settings):
   DNS `77.88.8.8` / `1.1.1.1`, либо уберите стенд из DHCP и перезагрузите.
3. Убедитесь, что `ping quasar.yandex.net` (со станции или через
   `adb shell ping -c1`) возвращает `213.180.193.230`, а не IP стенда.
4. Выключите стенд lite-kit или изолируйте его.

### 3.7. Безопасность ADB

ADB `:5555` — это удалённый shell с правами `shell`, а после root-шагов
watchdog может оставить его включённым. В домашней LAN это удобно, но:

- любой, кто в сети, может подключиться и установить APK;
- не публикуйте 5555 в интернет;
- если ADB не нужен постоянно, отключите его после настройки
  (`setprop service.adb.tcp.port -1; stop adbd; start adbd` от root);
- ключ авторизации ADB хранится в `/data/misc/adb/adb_keys`; при
  подозрении на компрометацию удалите его и подключитесь заново.

### 3.8. Чек-лист главы

- [ ] Стенд отвечает 204 на `/generate_204` и 200 на `/get_sync_info`.
- [ ] Станция получила DNS стенда.
- [ ] `adb devices` показывает `device`.
- [ ] `adb shell id` → `uid=2000(shell)`.
- [ ] DNS возвращён на нормальный, `quasar` резолвится в Яндекс.
- [ ] Стенд выключен/изолирован.

Дальше — глава 4, эксплойт и root.

---

## 4. GPU-эксплойт Mali и получение root

### 4.1. Что такое root на этой станции

Root — это не «магическая кнопка», а набор прав:

- **uid 0** — ядро разрешает операции, закрытые для uid 2000 (`shell`) и
  uid приложений;
- **capabilities** — `CAP_SYS_ADMIN`, `CAP_DAC_OVERRIDE`,
  `CAP_SYS_PTRACE` и другие; без них даже uid 0 ограничен;
- **SELinux-домен** — процесс в домене `shell` не равен процессу в
  `init`/`system_server`; permissive снимает запреты, но контекст остаётся;
- **verity/bootloader** — `/system` и `/boot` всё равно только для чтения.

Наша цель: получить uid 0 + capabilities, перевести SELinux в permissive
и поставить persistence в `/odm`, чтобы всё переживало перезагрузку.

### 4.2. CVE-2022-36449: GPU Mali

Уязвимость в драйвере ARM Mali (kbase) для GPU G31. Драйвер доступен
обычному пользователю через `/dev/mali0`: приложения рендерят UI, поэтому
ioctl’ы драйвера не требуют root. Ошибка в обработке GPU-буферов/таблиц
страниц позволяет получить примитив чтения-записи физической памяти.

Дальше эксплойт делает три вещи:

1. Находит в физической памяти ядра байт `selinux_enforcing`.
2. Записывает туда `0` вместо `1`.
3. Для `esc-shell` — подменяет учётные данные текущего процесса на root
   (uid 0, полные capabilities) и запускает `/system/bin/sh`.

Почему это работает: `selinux_enforcing` — глобальная переменная ядра.
Пока она `1`, SELinux блокирует; после записи `0` система переходит в
permissive. Это не отключает SELinux полностью и не снимает dm-verity, но
позволяет нашим процессам делать то, что раньше запрещалось.

Эксплойт собран в бинарь `permissive` из проекта
[qprots/station-max](https://github.com/qprots/station-max). У нас он
проверен на прошивке `5000000921`; sha256:

```
53d9aa327156066c994ae18e842619adbf9072e14b7ab12b8deb2c9e3b7baa74  permissive
```

`rootd`, `dropbearmulti` и остальные бинарники — отдельные утилиты, не
часть эксплойта; их хеши приведены в главе 14.

### 4.3. Оффсеты

Адрес `selinux_enforcing` зависит от ядра. На наших сборках:

| Прошивка | `ro.build.display.id` | Оффсет |
|---|---|---|
| Заводская | `PPR1.180610.011.20201111` | `0x2a5052c` |
| Наша | `PPR1.180610.011.5000000921` | `0x291352c` |

Проверка сборки **до** эксплойта:

```bash
adb -s <STATION_IP>:5555 shell getprop ro.build.display.id
adb -s <STATION_IP>:5555 shell getprop ro.board.platform
adb -s <STATION_IP>:5555 shell uname -r
adb -s <STATION_IP>:5555 shell ls -l /dev/mali0
```

Ожидаем `5000000921`, `g12a`, `4.9.113`, `crw-rw---- ... mali0`.

Если сборка другая — **не запускайте** эксплойт с этим оффсетом. Запись
по неверному адресу повредит случайную структуру ядра: паника, bootloop
или тихая порча. Новые прошивки требуют нового исследования.

### 4.4. Подготовка

1. ADB работает, `adb devices` = `device`, uid 2000.
2. Станция на Ethernet и питании, экран включён.
3. Нет активной OTA-загрузки (после root мы её заблокируем).
4. Скачайте бинарники:

   ```bash
   # из релиза/репозитория проекта
   ls -l permissive rootd dropbearmulti
   ```

5. Сделайте baseline (глава 2).

Эксплойт лучше запускать на «холодной» станции: сразу после загрузки,
когда GPU не загружен тяжёлым приложением. Закройте YouTube/игры,
вернитесь на домашний экран.

### 4.5. Запуск

```bash
adb -s <STATION_IP>:5555 push permissive /data/local/tmp/permissive
adb -s <STATION_IP>:5555 shell chmod 755 /data/local/tmp/permissive
adb -s <STATION_IP>:5555 shell cat /sys/fs/selinux/enforce
# 1 — Enforcing, ожидаемо
```

Первый шаг — `esc-flip`:

```bash
adb -s <STATION_IP>:5555 shell \
  '/data/local/tmp/permissive esc-flip 0x291352c 1 0'
adb -s <STATION_IP>:5555 shell cat /sys/fs/selinux/enforce
# 0 — Permissive
```

Скрипт проекта делает до 5 попыток: эксплойт нестабилен, особенно если
GPU занят. Одиночный запуск может «не сработать» — это нормально.

Если `enforce` всё ещё `1`:

```bash
for i in 1 2 3 4 5; do
  adb -s <STATION_IP>:5555 shell \
    '/data/local/tmp/permissive esc-flip 0x291352c 1 0' 2>/dev/null
  adb -s <STATION_IP>:5555 shell cat /sys/fs/selinux/enforce
  sleep 2
done
```

Второй шаг — root shell:

```bash
adb -s <STATION_IP>:5555 shell /data/local/tmp/permissive esc-shell
```

Внутри должен быть `uid=0`. Это интерактивный shell; для скриптов
используйте stdin:

```bash
adb -s <STATION_IP>:5555 shell \
  '/data/local/tmp/permissive esc-shell < /data/local/tmp/setup_root.sh'
```

`esc-shell` — one-shot инструмент: он поднимает root в своём процессе и
запускает `sh`. Сам по себе он не создаёт постоянного демона и не
переживает перезагрузку. Постоянство — глава 5.

### 4.6. Установка в `/odm` и Dropbear

Пока root shell открыт, выполните (или запустите `scripts/03_exploit_root.sh`):

```sh
mount -o remount,rw /odm
mkdir -p /odm/bin /odm/etc/init
cp /data/local/tmp/permissive      /odm/bin/permissive
cp /data/local/tmp/rootd           /odm/bin/rootd
cp /data/local/tmp/dropbearmulti   /odm/bin/dropbearmulti
ln -sf /odm/bin/dropbearmulti /odm/bin/dropbear
ln -sf /odm/bin/dropbearmulti /odm/bin/dropbearkey
ln -sf /odm/bin/dropbearmulti /odm/bin/dbclient
ln -sf /odm/bin/dropbearmulti /odm/bin/scp
cp /data/local/tmp/zz-root.rc      /odm/etc/init/zz-root.rc
chmod 755 /odm/bin/*
chmod 644 /odm/etc/init/zz-root.rc
chcon u:object_r:adbd_exec:s0 /odm/bin/* 2>/dev/null
chcon u:object_r:vendor_configs_file:s0 /odm/etc/init/zz-root.rc 2>/dev/null
sync
mount -o remount,ro /odm
```

Dropbear-ключи и авторизация:

```sh
mkdir -p /data/dropbear/.ssh
# публичный ключ с ПК уже в /data/local/tmp/id_station.pub
cat /data/local/tmp/id_station.pub >> /data/dropbear/.ssh/authorized_keys
sort -u /data/dropbear/.ssh/authorized_keys -o /data/dropbear/.ssh/authorized_keys
chmod 755 /data/dropbear
chmod 700 /data/dropbear/.ssh
chmod 600 /data/dropbear/.ssh/authorized_keys
```

Хост-ключи Dropbear создаст watchdog при первом старте; можно заранее:

```sh
/odm/bin/dropbearkey -t ed25519 -f /data/dropbear/dropbear_ed25519_host_key
/odm/bin/dropbearkey -t rsa -s 2048 -f /data/dropbear/dropbear_rsa_host_key
```

Запуск и проверка:

```sh
/odm/bin/dropbear -F -E -p 2222 \
  -r /data/dropbear/dropbear_ed25519_host_key \
  -r /data/dropbear/dropbear_rsa_host_key &
```

С ПК:

```bash
ssh -p 2222 -i ~/.ssh/id_station \
  -o StrictHostKeyChecking=no root@<STATION_IP> 'id; getenforce; uptime'
```

Ожидаем `uid=0(root)` и `Permissive`.

### 4.7. Почему Dropbear, а не `adbd root`

`adbd` на станции запускается от `shell`; `adb root` на пользовательской
сборке запрещён (`adbd cannot run as root in production builds`). Свой
SSH-демон проще: он слушает 2222, работает от root, принимает ключи и
живёт в `/data`, независимо от ADB.

Минус: это ещё один сетевой сервис. Держите его только в LAN, с ключом
без пароля и без пересылки портов наружу.

### 4.8. Типичные ошибки

| Симптом | Причина | Что делать |
|---|---|---|
| `esc-flip` завершается, `enforce` = 1 | GPU занят, попытка не удалась | повторить 5 раз, перезагрузить |
| `Permission denied` на `/dev/mali0` | процесс не в нужной группе/домене | запускать из `adb shell`, не из приложения |
| `Killed` / `Segmentation fault` | несовместимая сборка/оффсет | остановиться, проверить `ro.build.display.id` |
| `enforce` стал 0, но `id` = 2000 | запускали `esc-flip`, а не `esc-shell` | запустить `esc-shell` |
| SSH `Connection refused` | Dropbear не стартовал/порт занят | `ps | grep dropbear`, лог `/data/local/tmp/dropbear.out` |
| SSH `Permission denied (publickey)` | ключ не в `authorized_keys` или права | проверить `600`, `700`, хеш ключа |
| После ребута root пропал | нет persistence | глава 5 |

### 4.9. Риски и план отката

- **Kernel panic/bootloop.** Эксплойт пишет в память ядра. Если что-то
  пошло не так, станция может не загрузиться. План: питание, ожидание,
  повтор; в худшем случае — recovery/перепрошивка (потеря данных).
- **Случайная порча структур.** Не запускайте эксплойт с оффсетом от
  другой прошивки и не «подбирайте» адрес.
- **OTA во время работы.** Не включайте обновление, пока не завершите
  настройку и блокировку.
- **Потеря ключа.** Если приватный ключ утерян, а root-доступ нужен —
  снова ADB + `esc-shell` + новый ключ. Держите копию ключа в надёжном
  месте.

### 4.10. Чек-лист главы

- [ ] `getprop ro.build.display.id` = `...5000000921`.
- [ ] `getenforce` = `Permissive`.
- [ ] `esc-shell` даёт `uid=0(root)`.
- [ ] `/odm/bin/dropbearmulti`, `/odm/bin/rootd` на месте, `ls -Z` корректен.
- [ ] `ssh -p 2222 ... 'id'` работает.
- [ ] Ключ и `authorized_keys` с правами `600/700`.
- [ ] Есть план, что делать при bootloop.

Дальше — глава 5: сделать root постоянным.

---

## 5. Постоянство root: init, `/odm`, watchdog

### 5.1. Задача

После перезагрузки:

- SELinux снова `Enforcing` (system_server/init пишут `1`);
- `adbd` может не слушать 5555;
- Dropbear не запущен;
- hosts, iptables и DNS-фикс могут быть сброшены.

Нужен механизм, который стартует от `init` **от root**, возвращает
permissive, поднимает ADB/SSH и перевзводит защиту. На этой станции это
`/odm/etc/init/zz-root.rc` + `/data/local/tmp/wd2.sh`.

### 5.2. Почему `/odm`, а не `/system`

`/system` защищён dm-verity: любое изменение ломает загрузку. `/odm` —
vendor-раздел, который `init` читает и который не проверяется verity.
`/data` тоже rw, но `init` не парсит оттуда `.rc` (по соображениям
безопасности). Поэтому:

- `.rc` и бинарники — в `/odm`;
- скрипт watchdog и логи — в `/data/local/tmp` (проще обновлять; но
  factory reset его удалит);
- ключи — в `/data/dropbear`.

### 5.3. `zz-root.rc`

Файл `/odm/etc/init/zz-root.rc` (проверен на станции):

```
service enforce_wd /system/bin/sh /data/local/tmp/wd2.sh
    class main
    user root
    group root shell
    seclabel u:r:shell:s0
    disabled

on property:sys.boot_completed=1
    start enforce_wd
```

Разбор:

- `service enforce_wd ...` — имя сервиса и команда;
- `class main` — класс, запускается в основной фазе;
- `user root`, `group root shell` — uid/gid;
- `seclabel u:r:shell:s0` — домен shell; в permissive ему доступно
  больше, чем приложениям;
- `disabled` — не запускать автоматически сам по себе;
- `on property:sys.boot_completed=1` — старт после полной загрузки,
  когда `/data` уже доступен;
- `start enforce_wd` — собственно запуск.

Проверить после установки:

```sh
ls -lZ /odm/etc/init/zz-root.rc
# -rw-r--r-- root root u:object_r:vendor_configs_file:s0
getprop init.svc.enforce_wd
# running
```

### 5.4. Установка `/odm`

```sh
mount -o remount,rw /odm
mkdir -p /odm/etc/init /odm/bin
cp /data/local/tmp/zz-root.rc /odm/etc/init/zz-root.rc
chmod 644 /odm/etc/init/zz-root.rc
chcon u:object_r:vendor_configs_file:s0 /odm/etc/init/zz-root.rc
sync
mount -o remount,ro /odm
```

Если `chcon` недоступен, проверьте контекст через `ls -Z`. Неправильный
контекст — частая причина, почему `init` «не видит» файл.

### 5.5. `wd2.sh`: что делает watchdog

Скрипт `/data/local/tmp/wd2.sh` (наш, версия с quasar-пином):

```sh
#!/system/bin/sh
R=/data/local/tmp/wd2.log
log() { echo "$(date) $*" >> $R; }

# Dropbear auth
mkdir -p /data/dropbear/etc /data/dropbear/.ssh
[ -f /data/dropbear/etc/passwd ] || cp /data/local/tmp/passwd /data/dropbear/etc/passwd
[ -f /data/dropbear/etc/shells ] || cp /data/local/tmp/shells /data/dropbear/etc/shells
...
```

Полный порядок:

1. **Лог.** `wd2.log`, `chmod 666`, чтобы читать без root.
2. **Dropbear auth.** Копирует `passwd`/`shells` в `/data/dropbear/etc`,
   права `700/600`, добавляет ключ Gemini из
   `/data/local/tmp/gemini_authorized_key`.
3. **Bind `/system/etc`.** `mount --bind /data/dropbear/etc /system/etc`,
   чтобы `getpwnam`/`getpwnam_r` в libc находили пользователей (иначе
   Dropbear не аутентифицирует).
4. **hosts.** Создаёт `/data/local/tmp/hosts` (если нет) с
   `localhost`, `updater.mobile.yandex.net → 0.0.0.0` и
   `quasar.yandex.net → 213.180.193.230`; затем bind-монтирует поверх
   `/system/etc/hosts`.
5. **OTA.** Удаляет устаревшее глобальное SNI-правило (если осталось),
   добавляет `REJECT` по uid 10034 в `iptables` и `ip6tables`,
   force-stop обновлятора один раз.
6. **Цикл каждые 15 секунд:**
   - `enforce != 0` → `permissive esc-flip 0x291352c 1 0`;
   - `service.adb.tcp.port != 5555` → `setprop`;
   - Dropbear не запущен → bind `/system/etc`, запуск
     `/odm/bin/dropbear -F -E -p 2222 ...`;
   - hosts не смонтирован → bind;
   - `arm_ota` повторно;
   - `sleep 15`.

Проверить вручную:

```sh
ssh -p 2222 -i ~/.ssh/id_station root@<STATION_IP> \
  'cat /data/local/tmp/wd2.log | tail -30'
adb -s <STATION_IP>:5555 shell getprop init.svc.enforce_wd
adb -s <STATION_IP>:5555 shell ps -A | grep wd2
```

`ps` может не показывать `wd2.sh` как отдельное имя — `init` запускает
`/system/bin/sh /data/local/tmp/wd2.sh`; ищите `sh` с этим аргументом:

```sh
adb shell ps -A -o PID,NAME,ARGS | grep wd2
```

### 5.6. Почему нужен именно loop

`esc-flip` меняет байт в памяти ядра. Некоторые события возвращают
`enforce=1`:

- перезагрузка;
- `setenforce 1` от system_server при смене политики;
- обновление конфигурации SELinux;
- выход из сна/смена режима.

Один раз выполненный `esc-flip` не гарантирует permissive навсегда. Цикл
каждые 15 секунд возвращает состояние. Это компромисс: небольшой CPU-расход
и повторные попытки эксплойта, зато root не «отваливается».

### 5.7. Другие init-сервисы

Кроме основного watchdog в проекте есть:

| Файл | Что делает |
|---|---|
| `rootd.rc` | запускает `/odm/bin/rootd` после boot |
| `zz-adbd.rc` | `service.adb.tcp.port=5555`, `stop/start adbd` |
| `zz-permissive.rc` | пишет `enforce=0`, грузит policy, стартует `enforce-watchdog.sh` |
| `enforce-watchdog.sh` | цикл каждые 5 с: `echo 0 > enforce`, ADB |
| `fix-enforce.sh` | esc-flip loop + запуск Dropbear |
| `start-dropbear.sh` | подготовка `/system/etc`, запуск Dropbear |
| `adbd-watchdog.sh` | держит ADB 5555 и перезапускает adbd |
| `su` | обёртка над `dbclient` для локального root |

Не ставьте все сразу «на всякий случай»: несколько watchdog’ов,
дергающих `esc-flip`, повышают риск паники. На нашей станции основной —
`wd2.sh`; остальные — совместимость/диагностика.

### 5.8. Обновление watchdog

```sh
# с ПК
scp -P 2222 -i ~/.ssh/id_station device/wd2.sh \
  root@<STATION_IP>:/data/local/tmp/wd2.sh.new
ssh -p 2222 -i ~/.ssh/id_station root@<STATION_IP> '
  sed -i "s/\r$//" /data/local/tmp/wd2.sh.new
  chmod 755 /data/local/tmp/wd2.sh.new
  mv /data/local/tmp/wd2.sh.new /data/local/tmp/wd2.sh
  stop enforce_wd; start enforce_wd
  sleep 2; getprop init.svc.enforce_wd
'
```

Не удаляйте старый файл до перемещения нового: если `mv` не сработает,
watchdog останется без скрипта до следующей перезагрузки.

### 5.9. Проверка после перезагрузки

```bash
adb connect <STATION_IP>:5555
adb -s <STATION_IP>:5555 shell id
adb -s <STATION_IP>:5555 shell getenforce
adb -s <STATION_IP>:5555 shell getprop init.svc.enforce_wd
ssh -p 2222 -i ~/.ssh/id_station root@<STATION_IP> \
  'id; getenforce; uptime; tail -5 /data/local/tmp/wd2.log'
```

Ожидаемо через 40–90 секунд:

```
uid=0(root) gid=0(root) ...
Permissive
running
```

Если SSH не поднялся, а ADB работает:

```bash
adb -s <STATION_IP>:5555 shell \
  'nohup sh /data/local/tmp/wd2.sh >/dev/null 2>&1 &'
```

### 5.10. Factory reset и `/odm`

Factory reset стирает `/data`, но `/odm` обычно остаётся. Следствие:

- `zz-root.rc` останется и будет пытаться запустить
  `/data/local/tmp/wd2.sh`, которого нет;
- Dropbear-ключи и `authorized_keys` исчезнут;
- APK Gemini исчезнет.

После reset нужен снова ADB (глава 3), затем положить `wd2.sh`, ключи и
запустить сервис. Не рассчитывайте, что reset «вернёт всё как было»:
root-инфраструктура в `/odm` останется частично.

### 5.11. Чек-лист главы

- [ ] `zz-root.rc` в `/odm/etc/init`, контекст
      `u:object_r:vendor_configs_file:s0`.
- [ ] `wd2.sh` в `/data/local/tmp`, `755`, без CRLF.
- [ ] `getprop init.svc.enforce_wd` = `running`.
- [ ] `getenforce` = `Permissive`.
- [ ] ADB 5555 и SSH 2222 работают после перезагрузки.
- [ ] `/data/local/tmp/wd2.log` пополняется.
- [ ] hosts содержит quasar-пин, `/system/etc/hosts` его показывает.
- [ ] `iptables -S OUTPUT | grep 10034` — правило на месте.

Дальше — глава 6: SSH, ключи, доступ.

---

## 6. SSH/Dropbear и удалённый доступ

### 6.1. Зачем отдельный SSH

ADB `:5555` даёт `uid=2000(shell)`. Root-команды через него недоступны, а
`adb root` на пользовательской сборке запрещён:

```
adbd cannot run as root in production builds
```

Dropbear решает это: лёгкий SSH-сервер (бинарник ~700 КБ), слушает 2222,
запускается от root и не зависит от ADB. Через него работают скрипты,
`scp`, root-консоль Gemini и удалённая диагностика.

### 6.2. Каталоги и права

```
/data/dropbear/
  dropbear_ed25519_host_key     600  # host key сервера
  dropbear_ed25519_host_key.pub
  dropbear_rsa_host_key         600
  .ssh/authorized_keys          600  # ваши публичные ключи
  .ssh/                         700
  etc/passwd                    644  # bind в /system/etc
  etc/shells                    644
  etc/ (каталоги)               755  # +x обязателен!
  dropbear.log                  666  # лог
```

Главное правило: **у каталогов должен остаться `x`.** Если сделать
`chmod -R 644 /data/dropbear/etc`, то `zygote`/libc не смогут обойти
каталоги, приложения получат серый экран, Settings упадёт на «Разрешениях»,
а Dropbear не найдёт пользователей. Правильно:

```sh
find /data/dropbear/etc -type d -exec chmod 755 {} +
find /data/dropbear/etc -type f -exec chmod 644 {} +
chcon -R u:object_r:system_file:s0 /data/dropbear/etc
```

### 6.3. Почему bind `/system/etc`

Android libc (`bionic`) читает пользователей через `getpwnam` из
`/system/etc/passwd`, а не из `/etc` в chroot. В Android 9 `/system/etc`
обычно **не содержит** `passwd`/`shadow`. Поэтому Dropbear стартует с
bind-монтированием:

```sh
mount --bind /data/dropbear/etc /system/etc
```

Это же лечит приложения: они видят нормальные passwd/shadow/группы.
Минус: любое изменение `/data/dropbear/etc` сразу видно системе; следите
за правами.

Проверить:

```sh
mount | grep ' /system/etc '
cat /system/etc/passwd
getent passwd root 2>/dev/null || grep '^root:' /system/etc/passwd
```

### 6.4. Ключи

Сгенерировать пару на ПК (глава 2) и положить публичную часть:

```sh
cat ~/.ssh/id_station.pub
# ssh-ed25519 AAAAC3... station-max-root
```

На станции (root):

```sh
mkdir -p /data/dropbear/.ssh
grep -qF "$(cat /data/local/tmp/id_station.pub)" \
  /data/dropbear/.ssh/authorized_keys 2>/dev/null || \
  cat /data/local/tmp/id_station.pub >> /data/dropbear/.ssh/authorized_keys
chmod 700 /data/dropbear/.ssh
chmod 600 /data/dropbear/.ssh/authorized_keys
```

Дополнительный ключ для приложения Gemini кладётся отдельно:

```sh
# /data/local/tmp/gemini_authorized_key — одна строка "ssh-ed25519 ..."
# watchdog добавит её в authorized_keys при каждом boot
```

### 6.5. Host keys

Dropbear host keys генерируются один раз:

```sh
/odm/bin/dropbearkey -t ed25519 -f /data/dropbear/dropbear_ed25519_host_key
/odm/bin/dropbearkey -t rsa -s 2048 -f /data/dropbear/dropbear_rsa_host_key
chmod 600 /data/dropbear/dropbear_*_host_key
```

Если host key потерян, клиент увидит `REMOTE HOST IDENTIFICATION HAS
CHANGED`. Удалите старую запись на ПК:

```bash
ssh-keygen -R '[<STATION_IP>]:2222'
```

и подключитесь заново.

### 6.6. Запуск Dropbear

Вручную (для теста):

```sh
/odm/bin/dropbear -F -E -p 2222 \
  -r /data/dropbear/dropbear_ed25519_host_key \
  -r /data/dropbear/dropbear_rsa_host_key
```

`-F` — foreground, `-E` — лог в stderr, `-p 2222` — порт, `-r` — host keys.
Watchdog запускает его в фоне:

```sh
/odm/bin/dropbear -F -E -r ... -r ... -p 2222 \
  </dev/null >>/data/local/tmp/dropbear.out 2>&1 &
```

Проверка:

```sh
netstat -lnpt 2>/dev/null | grep 2222
# или
ss -lntp | grep 2222
pidof dropbear
```

### 6.7. Подключение

С ПК:

```bash
ssh -p 2222 -i ~/.ssh/id_station \
  -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new \
  root@<STATION_IP> 'id; getenforce; uptime'
```

Ожидаемо:

```
uid=0(root) gid=0(root) groups=0(root) context=u:r:shell:s0
Permissive
 12:00:00 up 1:23, 0 users, load average: 2.5, 3.1, 3.4
```

`context=u:r:shell:s0` — нормально: мы root в домене shell, не в `init`.

`scp`:

```bash
scp -P 2222 -i ~/.ssh/id_station file.sh \
  root@<STATION_IP>:/data/local/tmp/
scp -P 2222 -i ~/.ssh/id_station \
  root@<STATION_IP>:/data/local/tmp/wd2.log ./wd2.log
```

Проброс портов (например, к web-интерфейсу на станции):

```bash
ssh -p 2222 -i ~/.ssh/id_station -N -L 8080:127.0.0.1:8080 root@<STATION_IP>
```

### 6.8. `su` для локальных приложений

В `/odm/bin/su` лежит обёртка, которая вызывает локальный Dropbear:

```sh
su -c 'id'
# uid=0(root)
```

Она использует ключ `/data/dropbear/id_su` и `dbclient` на `127.0.0.1:2222`.
Это удобно для приложений, которым нужен root, но не хочется хранить
приватный ключ в APK: ключ уже на станции. Минус: `su` зависит от
работающего Dropbear; если он упал, `su` не сработает.

### 6.9. Root-консоль из Gemini

Приложение кладёт свой ed25519-ключ в `files/id_gemini.db` и вызывает:

```sh
/odm/bin/dropbearmulti dbclient -y -i <key> -p 2222 root@127.0.0.1 <cmd>
```

Публичная часть — в `authorized_keys`. Watchdog добавляет её из
`/data/local/tmp/gemini_authorized_key` при boot. Подробности — глава 10.

### 6.10. Типичные проблемы SSH

| Симптом | Причина | Решение |
|---|---|---|
| `Connection refused` | Dropbear не запущен | `ps`, `/data/local/tmp/dropbear.out`, запустить вручную |
| `Connection timed out` | порт/сеть/файрвол | `nc -vz IP 2222`, проверить LAN |
| `Permission denied (publickey)` | ключ/права | `authorized_keys` 600, `.ssh` 700, ключ в списке |
| `No user exists for uid 0` | нет `/system/etc/passwd` | bind `/data/dropbear/etc`, перезапуск |
| `Server refused our key` | host key/ключ | сравнить `ssh-keygen -lf`, логи |
| `REMOTE HOST IDENTIFICATION CHANGED` | сменился host key | `ssh-keygen -R '[IP]:2222'` |
| Команда «зависает» | нет stdin/пароля | `-o BatchMode=yes`, `</dev/null` |
| `dbclient` пишет предупреждения | служебный вывод | фильтровать `2>/dev/null` |

### 6.11. Безопасность

- Порт 2222 — только LAN; не пробрасывайте на роутере.
- Ключ без пароля — удобно, но копия ключа = root. Храните в менеджере
  секретов/зашифрованном диске.
- Не включайте `PermitRootLogin` с паролем: Dropbear и так пускает root
  по ключу.
- Ротация: новый ключ → добавить в `authorized_keys` → проверить →
  удалить старый. Не удаляйте единственный ключ, пока не проверили новый.

### 6.12. Чек-лист главы

- [ ] Dropbear слушает 2222, `pidof dropbear` не пуст.
- [ ] `ssh -p 2222 ... 'id'` → `uid=0(root)`.
- [ ] `authorized_keys` 600, `.ssh` 700, каталоги `etc` 755.
- [ ] `/system/etc/passwd` существует (bind).
- [ ] `scp` в обе стороны работает.
- [ ] Известно, как восстановить SSH при падении (глава 13).

Дальше — глава 7: OTA.

---

## 7. Блокировка OTA

### 7.1. Почему обновление недопустимо

Root получен через GPU-эксплойт, который пишет по фиксированному адресу
`selinux_enforcing` (`0x291352c` на `5000000921`). Новая прошивка:

- меняет ядро → адрес переменной другой → `esc-flip` пишет не туда;
- может включить anti-rollback → откат на старую прошивку запрещён;
- перезаписывает `/odm` → init-сервис и бинарники исчезают;
- закрывает DNS-сценарий включения ADB (уже после первого включения он
  может быть недоступен).

Итог: OTA = потеря root без гарантии вернуть его. Поэтому блокируем
обновление тремя независимыми слоями и проверяем после каждой перезагрузки.

### 7.2. Кто обновляет

| Компонент | Пакет | UID | Путь |
|---|---|---|---|
| OTA-обновлятор | `com.yandex.launcher.updaterapp` | 10034 | `/system/priv-app/YandexUpdater` |
| Проверка обновлений | `com.yandex.tv.services.platform` | системный | — |
| Загрузка | `updater.mobile.yandex.net` | — | HTTPS |

`com.yandex.launcher.updaterapp` — **protected**-пакет: `pm disable`,
`pm suspend`, `am force-stop` система игнорирует. Поэтому:

- hosts блокирует имя;
- iptables блокирует uid;
- appops запрещает фоновую активность;
- force-stop делается от root.

### 7.3. Слой 1: hosts

Файл `/system/etc/hosts` на станции — bind-монтирование
`/data/local/tmp/hosts`. Содержимое:

```
127.0.0.1       localhost
::1             ip6-localhost
0.0.0.0         updater.mobile.yandex.net
213.180.193.230 quasar.yandex.net
```

Первые две строки — стандарт. Третья блокирует обновлятор. Четвёртая —
пин магазина (глава 8), не часть OTA, но живёт в том же файле.

Применение:

```sh
H=/data/local/tmp/hosts
printf '%s\n' \
  '127.0.0.1       localhost' \
  '::1             ip6-localhost' \
  '0.0.0.0         updater.mobile.yandex.net' \
  '213.180.193.230 quasar.yandex.net' > $H
chmod 644 $H
mount --bind $H /system/etc/hosts
```

Проверка:

```sh
cat /system/etc/hosts
ping -c1 updater.mobile.yandex.net
# PING updater.mobile.yandex.net (127.0.0.1)
```

### 7.4. Слой 2: iptables/ip6tables по uid

```sh
iptables  -C OUTPUT -m owner --uid-owner 10034 -j REJECT 2>/dev/null || \
  iptables  -A OUTPUT -m owner --uid-owner 10034 -j REJECT
ip6tables -C OUTPUT -m owner --uid-owner 10034 -j REJECT 2>/dev/null || \
  ip6tables -A OUTPUT -m owner --uid-owner 10034 -j REJECT
```

Почему по uid:

- обновлятор не сможет скачать ничего, даже если сменит домен/IP;
- не нужно проверять содержимое пакетов;
- правило дешёвое: ядро сравнивает uid, а не ищет строку в каждом
  TLS-пакете.

Проверка и счётчики:

```sh
iptables -S OUTPUT
# -A OUTPUT -m owner --uid-owner 10034 -j REJECT
iptables -L OUTPUT -n -v | grep 10034
# pkts bytes target prot opt in out source destination
# 508 30480 REJECT all -- * * 0.0.0.0/0 0.0.0.0/0 owner UID match 10034
```

Растущий счётчик — нормально: обновлятор периодически пытается
достучаться и получает отказ. Это подтверждает, что слой работает.

IPv6:

```sh
ip6tables -S OUTPUT
ip6tables -L OUTPUT -n -v | grep 10034
```

### 7.5. Слой 3: appops

```sh
cmd appops set com.yandex.launcher.updaterapp RUN_IN_BACKGROUND ignore
cmd appops get com.yandex.launcher.updaterapp RUN_IN_BACKGROUND
# RUN_IN_BACKGROUND: ignore
```

Дополнительно force-stop при загрузке:

```sh
am force-stop com.yandex.launcher.updaterapp 2>/dev/null
```

Проверка, что процесс не висит:

```sh
ps -A | grep updaterapp
# пусто
```

### 7.6. Удалённое глобальное правило

В ранних версиях использовалось правило:

```
-A OUTPUT -p tcp --dport 443 -m string \
   --string "updater.mobile.yandex.net" --algo bm -j REJECT
```

Оно заставляло `iptables` искать строку в **каждом** TLS-пакете на
устройстве. На 4 ядрах и 2 ГБ RAM это заметно замедляло сеть и магазин.
Правило удалено; вместо него — REJECT по uid. Если оно осталось:

```sh
while iptables -D OUTPUT -p tcp --dport 443 -m string \
  --string "updater.mobile.yandex.net" --algo bm -j REJECT 2>/dev/null; do
  echo deleted
done
iptables -S OUTPUT | grep -c 'string --string'
# 0
```

Скрипт для чистки — `device/ota-rule-clean.sh`.

### 7.7. Автоматика: watchdog

`wd2.sh` при каждом boot и раз в 15 секунд:

- создаёт/дополняет `/data/local/tmp/hosts` (updater + quasar);
- bind-монтирует его на `/system/etc/hosts`;
- добавляет REJECT по uid 10034 в iptables и ip6tables;
- force-stop обновлятора;
- проверяет appops (если сбросился — ставит снова).

Потому что после смены сети/перезагрузки ядро может сбросить правила, а
`/system/etc/hosts` — перемонтироваться. Watchdog возвращает всё.

### 7.8. Проверка «обновление невозможно»

```sh
# 1. Имя
ping -c1 updater.mobile.yandex.net

# 2. UID
iptables -L OUTPUT -n -v | grep 10034
ip6tables -L OUTPUT -n -v | grep 10034

# 3. appops
cmd appops get com.yandex.launcher.updaterapp RUN_IN_BACKGROUND

# 4. Процесс
ps -A | grep updaterapp

# 5. Артефакты OTA
ls -la /data/ota /data/ota_package /cache/ota 2>/dev/null
cat /cache/recovery/command 2>/dev/null
```

Скрипт `device/ota-check.sh` собирает всё это в `/sdcard/ota-check.txt`.

Если в `/data/ota_package` или `/cache/ota` лежит ZIP — удалите
(`rm -f`), это скачанный пакет. Убедитесь, что в `/cache/recovery/command`
нет `--update_package`.

### 7.9. Дополнительные меры (по желанию)

- На роутере заблокировать `updater.mobile.yandex.net`,
  `ota.yandex.net`, `updates.yandex.net`, `firmware.yandex.net`.
- В DHCP/DNS отдавать «чёрную дыру» для этих имён.
- Не устанавливать «обновления системы» из настроек.
- Проверять `getprop ro.build.display.id` раз в месяц: если изменился —
  OTA всё-таки прошёл.

### 7.10. Что делать, если OTA уже скачался

1. Не перезагружаться.
2. Удалить пакет и команды recovery:

   ```sh
   rm -rf /data/ota_package /cache/ota
   rm -f /cache/recovery/command
   ```
3. Проверить `/data/ota`, `/misc` (если доступен).
4. Убедиться, что `ro.build.display.id` не изменился.
5. Перезагрузиться и проверить root/SSH.

Если прошивка уже установилась — оффсет недействителен, root потерян;
потребуется новое исследование под новое ядро (вне этого руководства).

### 7.11. Чек-лист главы

- [ ] `cat /system/etc/hosts` содержит `0.0.0.0 updater...`.
- [ ] `iptables -S OUTPUT` содержит `--uid-owner 10034 -j REJECT`.
- [ ] `ip6tables -S OUTPUT` тоже.
- [ ] `appops` = `ignore`.
- [ ] Глобального SNI-правила нет.
- [ ] `ps` не показывает updaterapp.
- [ ] Нет скачанных OTA-пакетов.
- [ ] `getprop ro.build.display.id` = `...5000000921`.

Дальше — глава 8: магазин.

---

## 8. Магазин приложений: полный разбор зависания

### 8.1. Симптомы

`com.yandex.devices.appstore` («Магазин» на ТВ, системный
`/system/priv-app/YandexAppStore`, версия 3.369.x) запускается мгновенно,
но каталог не появляется:

- на экране бесконечные skeleton-заглушки (серые прямоугольники);
- вкладка «Кинотеатры» пустая;
- через ~37–40 секунд в logcat:

```
E AppStoreCatalogRepository: exception in getAppCatalog - Request failed
E AppStoreCatalogRepository: java.io.IOException: Request failed
E AppStoreCatalogRepository: Caused by: java.io.InterruptedIOException: timeout
E AppStoreCatalogRepository: Caused by: mg.e: Request rpc.alice.yandex.net/gproxy/get_app_catalog failed.
E AppStoreCatalogRepository: Caused by: java.io.IOException: Canceled
```

Через несколько минут иногда каталог всё же появляется (кэш/повтор), но
холодный старт стабильно занимает десятки секунд и выглядит как поломка.

### 8.2. Первые ложные версии

Мы проверили и отбросили:

1. **«Магазин тормозит из-за CPU».** Load average 2.7–3.9, 2 ГБ RAM,
   `audioserver`/`io.sdk` едят CPU. Но таймаут ровно ~37 с — это сетевой
   таймаут, а не нехватка CPU.
2. **«Виновато глобальное SNI-правило iptables».** Правило
   `--string updater.mobile.yandex.net` действительно было и замедляло
   сеть; мы его удалили. Магазин продолжил таймаутить. Не корень.
3. **«Нужна AOT-компиляция магазина».** `cmd package compile -m speed -f
   com.yandex.devices.appstore` ускоряет старт UI, но не убирает 37-секундный
   таймаут. Полезно, но не лечение.
4. **«Надо перезапустить `io.sdk`».** Перезапуск сам по себе не помогал:
   DNS-ответ не менялся, `io.sdk` снова получал мёртвый адрес.
5. **«Магазин сам ходит в сеть».** Нет: у uid 10033 **вообще нет**
   сетевых сокетов. Запрос делает другой процесс.

### 8.3. Кто на самом деле грузит каталог

Магазин — клиент `com.yandex.io.sdk` (IoCom/io.sdk). Он биндится к:

```
com.yandex.io.sdk/.iocom.IoSdkIoComHostService
action ru.yandex.quasar.services.iocom.HOST
```

и передаёт запросы через Binder. Сеть открывает `io.sdk` (uid 10039).

Доказательства:

```sh
# у магазина нет tcp/udp сокетов
ssh ... 'pid=$(pidof com.yandex.devices.appstore); \
  ls -l /proc/$pid/fd | grep socket'
# только unix/binder, ни одного tcp

# у io.sdk есть ESTABLISHED к quasar
ssh ... 'awk "\$8==10039" /proc/net/tcp /proc/net/tcp6'
# 0800A8C0:xxxx  D586088D:01BB  01  10039
```

`01BB` = 443, `01` = ESTABLISHED, `08` = CLOSE_WAIT.

`dumpsys activity services` показывает связку:

```
ServiceRecord{... com.yandex.io.sdk/.iocom.IoSdkIoComHostService}
  app=ProcessRecord{... 4435:com.yandex.io.sdk/u0a39}
    Client AppBindRecord{... com.yandex.devices.appstore/u0a33}
```

Поэтому диагностика «по uid магазина» вводит в заблуждение: виноват
`io.sdk`, а вернее — адрес, который он получил по DNS.

### 8.4. Корень: DNS-подмена `quasar.yandex.net`

Станция получает DNS по DHCP. В нашей сети DHCP отдавал
`179.254.167.126` — VPS стенда lite-kit (PTR
`astral.infra.otomir23.me`). Этот DNS отвечал:

```
quasar.yandex.net.  A     179.254.167.126   # он сам!
quasar.yandex.net.  AAAA  (пусто)
```

На `179.254.167.126:443` закрыт порт. `io.sdk` резолвит `quasar.yandex.net`,
получает IP стенда, пытается установить TLS — соединение падает/висит.
Магазин ждёт ответ каталога и через ~37 секунд отдаёт
`InterruptedIOException: timeout`.

Проверка с ПК:

```powershell
Resolve-DnsName quasar.yandex.net -Server 179.254.167.126 -Type A
# 179.254.167.126  (должно быть 213.180.193.230)
```

Проверка со станции:

```sh
ping -c1 quasar.yandex.net
# PING quasar.yandex.net (179.254.167.126) — плохо
```

С нормальным DNS:

```sh
ping -c1 quasar.yandex.net
# 213.180.193.230 — хорошо
```

Почему это осталось после включения ADB: стенд lite-kit поднимался, чтобы
однократно отдать `/get_sync_info` с `adbEnabled=true`. После этого его DNS
нужно было убрать из DHCP/настроек. Если не убрать — он продолжает
подменять и ломает магазин.

### 8.5. Доказательства из tcpdump

На станции запускали:

```sh
/data/local/tmp/tcpdump -i eth0 -n -s 0 -w /data/local/tmp/cap.pcap \
  'udp port 53 or (tcp[tcpflags] & tcp-syn != 0)'
```

Во время холодного старта магазина:

1. резолв `egress.yandex.net` — нормально;
2. затем `quasar.yandex.net` — ответ `179.254.167.126`;
3. SYN к настоящему `213.180.193.230:443` **не появляется**;
4. `io.sdk` использует уже открытый мёртвый канал.

Это подтверждает: проблема не в TLS, не в сертификатах и не в SNI, а в
адресе, который вернул DNS.

### 8.6. Фикс: шаг 1 — нормальный DNS

Android 9 `ndc`:

```
ndc resolver setnetdns <netid> <dns1> <dns2>
```

`netid` Ethernet — обычно `100`. Проверить:

```sh
dumpsys connectivity | grep -E 'network\{|DnsAddresses'
# network{100} ... DnsAddresses: [179.254.167.126,]
```

Применить (root):

```sh
ndc resolver setnetdns 100 77.88.8.8 1.1.1.1
ndc resolver flushnet 100
ndc resolver flushdefaultif
sleep 1
ping -c1 quasar.yandex.net
# 213.180.193.230
```

Важно: синтаксис для Android 9 — `<netid> <dns1> <dns2>` (без имени
домена). В других версиях синтаксис другой — проверяйте `ndc resolver`
и документацию.

### 8.7. Фикс: шаг 2 — закрепить

`ndc`-настройка живёт до перезагрузки/смены сети. Чтобы фикс пережил
reboot, добавляем пин в hosts:

```
213.180.193.230 quasar.yandex.net
```

Файл — `/data/local/tmp/hosts`, он bind-монтируется на
`/system/etc/hosts`:

```sh
H=/data/local/tmp/hosts
grep -q 'quasar.yandex.net' $H || \
  echo '213.180.193.230 quasar.yandex.net' >> $H
chmod 644 $H
mount --bind $H /system/etc/hosts
grep quasar /system/etc/hosts
```

Watchdog `wd2.sh` пересоздаёт hosts при boot и добавляет эту строку, так
что после перезагрузки пин на месте.

Минус пина: он привязан к текущему IP Яндекса. Если frontend переедет,
магазин снова сломается — тогда обновить строку. Правильное решение —
убрать подмену на DHCP/DNS-сервере:

- в настройках станции прописать DNS вручную (`77.88.8.8`, `1.1.1.1`);
- на роутере перестать отдавать `179.254.167.126`;
- починить стенд, чтобы он отвечал настоящим IP.

### 8.8. Фикс: шаг 3 — перезапустить магазин

Магазин protected: `am force-stop` игнорируется, `kill` из shell
запрещён. Нужен root:

```sh
sh /data/local/tmp/store-fix.sh restart
sh /data/local/tmp/store-fix.sh status
```

`store-fix.sh`:

```sh
PKG=com.yandex.devices.appstore
ACT=$PKG/com.yandex.devices.feature.appstore.ui.presentation.main.MainActivity
pid=$(pidof $PKG)
kill -9 $pid
sleep 2
am start -n $ACT
```

Режим `hard` дополнительно чистит `/data/data/$PKG/cache/*`:

```sh
sh /data/local/tmp/store-fix.sh hard
```

С ПК: `store-restart.vbs` (переменные `STATION_IP`, `STATION_KEY`).

### 8.9. Проверка

1. `ping -c1 quasar.yandex.net` → `213.180.193.230`.
2. После `store-fix.sh restart` каталог появляется за несколько секунд.
3. В logcat нет `getAppCatalog ... timeout`:

   ```sh
   adb shell "logcat -d | grep -iE 'AppStoreCatalog|getAppCatalog' | tail"
   ```

4. Скриншот: `adb exec-out screencap -p > store.png` — видны разделы
   «Кинотеатры», «ТВ», «Развлечения», «Игры».

На нашей станции после фикса магазин открылся с полным каталогом без
40-секундного ожидания.

### 8.10. Если не помогло

| Симптом | Проверка | Действие |
|---|---|---|
| Таймаут остался | `ping quasar` | DNS всё ещё подменён |
| `ping` верный, таймаут | `logcat` на `rpc.alice` | проверить `curl` к endpoint |
| `curl` падает по TLS | `date`, сертификаты | исправить время/CA |
| `curl` быстрый, магазин висит | `io.sdk` кэш | kill `io.sdk`, перезапуск магазина |
| Каталог пустой, ошибок нет | сеть/аккаунт | проверить `io.sdk`, логи |
| Скелетоны после сна | DNS/сеть | повторить `ndc`, рестарт |

Проверка endpoint со станции статическим curl:

```sh
/data/local/tmp/curl --resolve rpc.alice.yandex.net:443:213.180.193.45 \
  -s -o /dev/null -w 'http=%{http_code} tls=%{time_appconnect}s total=%{time_total}s\n' \
  --max-time 20 https://rpc.alice.yandex.net/ 
```

Ожидаемо `http=400` (без gRPC-запроса), TLS ~0.1 с.

### 8.11. Почему нельзя просто «очистить данные»

`pm clear com.yandex.devices.appstore` — protected-пакет, команда может
быть запрещена. Даже если сработает, это удалит настройки магазина и
потребует заново войти. Начинайте с DNS; данные чистите только если
кэш явно битый.

### 8.12. Хронология (сокращённо)

1. Воспроизвели: cold start → skeleton → timeout ~37 с.
2. Убрали глобальное SNI-правило → не помогло.
3. AOT-компиляция → UI быстрее, таймаут остался.
4. Наблюдение сокетов: у uid 10033 нет TCP; у 10039 — ESTABLISHED к
   `quasar.yandex.net`.
5. `dumpsys activity services` — Binder-связка магазина с `io.sdk`.
6. `tcpdump` — резолв `quasar.yandex.net` в IP стенда, SYN к Яндексу нет.
7. `curl --resolve` с правильным IP — TLS 0.11 с; с DNS-адресом — падение.
8. `ndc resolver setnetdns 100 77.88.8.8 1.1.1.1` + hosts-пин → каталог
   грузится.

### 8.13. Чек-лист главы

- [ ] `dumpsys connectivity` показывает нормальный DNS (или hosts-пин).
- [ ] `ping quasar.yandex.net` → `213.180.193.230`.
- [ ] `/system/etc/hosts` содержит quasar-пин.
- [ ] `store-fix.sh restart` перезапускает магазин.
- [ ] Каталог виден на экране.
- [ ] В logcat нет `getAppCatalog timeout`.
- [ ] DNS стенда lite-kit не остался в DHCP.

Дальше — глава 9: scrcpy.

---

## 9. scrcpy: экран и управление с ПК

### 9.1. Что это даёт

scrcpy транслирует экран станции на ПК и отправляет обратно тапы, свайпы и
клавиши. Для ТВ это заменяет «VNC»:

- видно, что на экране, без переключения HDMI;
- можно вводить текст с клавиатуры ПК;
- скриншоты и запись;
- не нужен root на станции (использует ADB).

Звука нет: audio forwarding появился в scrcpy для Android 11+, здесь
Android 9. Звук идёт с колонки.

### 9.2. Установка на Windows

1. Скачайте `scrcpy-win64-vX.Y.zip`:
   <https://github.com/Genymobile/scrcpy/releases>.
2. Распакуйте в `C:\station-max\scrcpy\` — внутри `scrcpy.exe`,
   `adb.exe`, DLL.
3. Проверьте:

   ```powershell
   C:\station-max\scrcpy\scrcpy.exe --version
   ```

4. Не запускайте `adb.exe` из другой папки одновременно: две версии ADB
   конфликтуют за порт 5037.

Linux:

```bash
sudo apt-get install scrcpy
```

macOS:

```bash
brew install scrcpy
```

### 9.3. Подключение

```powershell
adb connect <STATION_IP>:5555
adb devices
# 192.168.1.50:5555  device
scrcpy -s <STATION_IP>:5555 --no-audio --stay-awake --max-fps 30
```

Если ADB-ключ ещё не подтверждён, на экране станции появится диалог
«Разрешить отладку» — подтвердите пультом/мышью.

`--tcpip=<STATION_IP>:5555` заставляет scrcpy самому переподключаться при
обрыве — удобно для ярлыка.

### 9.4. Флаги, которые реально нужны

| Флаг | Зачем |
|---|---|
| `--no-audio` | на Android 9 аудио всё равно не поддерживается |
| `--stay-awake` | не даёт экрану гаснуть во время сессии |
| `--max-fps 30` | экономит CPU/сеть; ТВ всё равно 60 Гц |
| `--window-title "..."` | понятное имя окна |
| `--tcpip=<IP>:5555` | автоматическое переподключение |
| `--bit-rate 8M` | качество/трафик, если сеть слабая |
| `--max-size 1280` | меньше нагрузки на декодер ПК |
| `--no-control` | только просмотр, без управления |
| `--record file.mp4` | запись сессии |
| `--turn-screen-off` | гасить экран станции (на ТВ не всегда работает) |

Пример сбалансированного запуска:

```powershell
scrcpy --tcpip=<STATION_IP>:5555 --no-audio --stay-awake \
  --max-fps 30 --bit-rate 8M --window-title "Yandex Station Max"
```

### 9.5. Горячие клавиши

| Клавиши | Действие |
|---|---|
| ЛКМ | тап |
| ЛКМ + перетаскивание | свайп |
| ПКМ | Назад |
| СКМ | Домой |
| Стрелки | D-pad |
| Enter | OK |
| `Alt+H` | Домой |
| `Alt+B` | Назад |
| `Alt+M` | Меню |
| `Alt+P` | Питание |
| `Alt+F` | Полный экран |
| `Alt+↑/↓` | Громкость |
| `Alt+Shift+V` | Вставить текст из буфера ПК |
| `Alt+V` | Синхронизировать буфер |
| `Alt+S` | Скриншот |
| `Alt+R` | Повернуть экран |

Если клавиши не работают, проверьте раскладку ПК и что окно scrcpy в
фокусе.

### 9.6. Ввод текста

Самый удобный способ:

1. Скопируйте текст в буфер ПК.
2. В окне scrcpy нажмите `Alt+Shift+V` (вставка) или `Alt+V`
   (синхронизация буфера и ввод).

Для поиска в YouTube/магазине: откройте поле, `Alt+Shift+V`, Enter.

### 9.7. Ярлык и скрипты

В репозитории:

- `station-control.vbs` — подключает ADB, будит экран, запускает scrcpy
  без консоли;
- `station-control-debug.cmd` — то же, но с логами и `pause`;
- `make-gemini-shortcut.ps1` — ярлык для Gemini-приложения.

Переменная `STATION_IP` задаёт адрес; по умолчанию в скриптах стоит
пример. Не хардкодьте свой IP в публичный репозиторий.

### 9.8. Проблемы

| Симптом | Причина | Решение |
|---|---|---|
| `ERROR: Could not find ADB` | adb не в PATH/рядом | положить `adb.exe` в папку scrcpy |
| `adb: device offline` | ADB-сервер завис | `adb disconnect`, `adb kill-server`, connect |
| `Connection refused` | 5555 закрыт | проверить `getprop service.adb.tcp.port`, watchdog |
| Чёрное окно | экран выключен | `adb shell input keyevent 224`, `--stay-awake` |
| «Unauthorized» | ключ не подтверждён | диалог на станции, `adb kill-server` |
| Тормозит | Wi-Fi/CPU/битрейт | Ethernet, `--max-fps 15`, `--bit-rate 4M` |
| Нет звука | Android 9 | так и должно быть |
| Окно закрывается | потеря сети | `--tcpip=...`, стабильный Ethernet |

### 9.9. Скриншоты без scrcpy

```bash
adb -s <STATION_IP>:5555 exec-out screencap -p > screen.png
```

На Windows PowerShell:

```powershell
adb -s 192.168.1.50:5555 exec-out screencap -p > screen.png
```

Если PowerShell портит PNG (`>` пишет UTF-16), используйте `cmd /c` или

```powershell
adb -s 192.168.1.50:5555 shell screencap -p /sdcard/s.png
adb -s 192.168.1.50:5555 pull /sdcard/s.png screen.png
```

### 9.10. Безопасность

ADB 5555 — это shell в вашей сети. Не оставляйте его открытым в интернет,
не подключайте станцию к гостевому Wi-Fi без изоляции. Если нужен только
просмотр — `--no-control` и отдельный ADB-ключ.

### 9.11. Чек-лист главы

- [ ] `scrcpy.exe --version` работает.
- [ ] `adb connect` и `adb devices` = `device`.
- [ ] Окно показывает экран, управление работает.
- [ ] `Alt+Shift+V` вставляет текст.
- [ ] Ярлык/скрипт запускается без консоли.
- [ ] Понятно, что звука не будет.

Дальше — глава 10: Gemini.

---

## 10. Скрытое приложение Gemini

### 10.1. Что это

`com.station.gemini` — нативное Android-приложение (minSdk 28, без
AndroidX, ~25 КБ). Умеет:

- чат с Gemini API на русском;
- сам подбирать рабочую модель по вашему ключу;
- выполнять root-команды на станции через локальный Dropbear.

В лаунчере станции иконки нет: у activity нет `MAIN/LAUNCHER`
intent-filter. Запуск — только явным `am start` или скриптом.

### 10.2. Скрытность

Проверка:

```bash
adb -s <STATION_IP>:5555 shell cmd package resolve-activity --brief \
  -a android.intent.action.MAIN \
  -c android.intent.category.LAUNCHER com.station.gemini
# No activity found
```

При этом activity экспортирована и запускается:

```bash
adb -s <STATION_IP>:5555 shell am start -n com.station.gemini/.MainActivity
```

В настройках приложение видно в списке установленных, но не в сетке ТВ.

### 10.3. Сборка

Нужны JDK 17 и Android SDK (platform 28, build-tools 34.0.0).

```powershell
$env:STATION_TOOLS = "C:\station-max\tools"
powershell -NoProfile -ExecutionPolicy Bypass -File .\gemini-app\build.ps1
```

Этапы:

1. `aapt2 compile/link` — ресурсы и манифест;
2. `javac` — Java 8 source/target, classpath `android.jar`;
3. `d8` — dex;
4. `zipalign`;
5. `apksigner` — подпись.

Итог: `gemini-app/gemini.apk`.

Keystore: `gemini-app/gemini.keystore`, пароль `GEMINI_KS_PASS`
(по умолчанию `gemini123`). **Смените пароль** и не коммитьте keystore.

### 10.4. Ключ Gemini API

В `MainActivity.java`:

```java
private static final String API_KEY = "YOUR_GEMINI_API_KEY";
```

Ключ выдаётся в <https://aistudio.google.com/apikey>. Он попадает в APK:
не публикуйте собранный APK и не коммитьте ключ. При утечке — отозвать и
пересобрать.

Приложение ходит на:

```
https://generativelanguage.googleapis.com/v1beta
```

Модели:

- `GET /models` (таймаут 30 с) — список;
- `POST /models/<name>:generateContent` (таймаут 60 с на пробу, 180 с на
  ответ) — генерация.

### 10.5. Автоподбор модели

Логика:

1. Запросить список моделей.
2. Оставить те, у которых есть метод `generateContent`.
3. Отсортировать по «свежести» серии: Gemini 4 (`neon` → `hydrogen` →
   `carbon` → `argon`) → 3.8 → 3.7 → 3.6 → 3.5 → 3.1; стабильные раньше
   `preview`.
4. Проверить каждую реальным `generateContent` с непустым ответом.
5. Первую рабочую сохранить в `SharedPreferences` (`model_v2`).
6. При 404/429/5xx сбросить кэш и искать заново.

На момент проверки: `gemini-4-hydrogen` — рабочая; `4-neon`/`4-carbon` —
429 по квоте; `4-argon` — 404. Модели 4-й серии отвечают долго, поэтому
таймаут 180 с — нормально.

Если ответы идут слишком долго, проверьте:

```bash
adb -s <STATION_IP>:5555 shell \
  'ping -c1 generativelanguage.googleapis.com'
adb logcat -d | grep -iE 'gemini|AndroidRuntime|timeout' | tail -20
```

### 10.6. SSH-ключ для root-консоли

Приложение хранит ed25519-ключ в `files/id_gemini.db` (base64 в
`SSH_KEY_B64`) и вызывает:

```bash
/odm/bin/dropbearmulti dbclient -y -i <key> -p 2222 root@127.0.0.1 <cmd>
```

Сгенерируйте **свою** пару на станции (root):

```sh
/odm/bin/dropbearkey -t ed25519 -f /data/local/tmp/id_gemini.db
/odm/bin/dropbearkey -y -f /data/local/tmp/id_gemini.db \
  | grep '^ssh-ed25519' > /data/local/tmp/gemini_authorized_key
base64 -w0 /data/local/tmp/id_gemini.db
```

Последняя строка — значение `SSH_KEY_B64`. Публичную часть
(`gemini_authorized_key`) положите на станцию: watchdog добавит её в
`authorized_keys` при boot.

```sh
chmod 600 /data/local/tmp/gemini_authorized_key
grep -qF "$(cat /data/local/tmp/gemini_authorized_key)" \
  /data/dropbear/.ssh/authorized_keys || \
  cat /data/local/tmp/gemini_authorized_key >> /data/dropbear/.ssh/authorized_keys
```

Пересоберите APK с новым `SSH_KEY_B64` и установите.

### 10.7. Установка

```bash
adb -s <STATION_IP>:5555 install -r gemini-app/gemini.apk
adb -s <STATION_IP>:5555 shell am start \
  -n com.station.gemini/.MainActivity --es prompt "привет"
```

Первая установка может потребовать разрешения (обычно нет: APK
подписан, установка через ADB разрешена).

### 10.8. Использование

- Поле ввода внизу, кнопка отправки.
- **ROOT** справа сверху — диалог команды и вывода.
- Сообщение, начинающееся с `!`, уходит в root-shell:

  ```
  !id; getenforce; uptime
  ```

Ответ приходит в чат. Служебные предупреждения `dbclient`
отфильтровываются.

Примеры:

```
!cat /data/local/tmp/wd2.log | tail -20
!ping -c1 quasar.yandex.net
!iptables -S OUTPUT | grep 10034
!sh /data/local/tmp/store-fix.sh restart
```

### 10.9. Запуск с ПК

`gemini-station.vbs`:

1. `adb connect`;
2. если окна scrcpy нет — запускает;
3. `am start` приложения.

Ярлык: `make-gemini-shortcut.ps1` → «Gemini Station» на рабочем столе.

### 10.10. Безопасность и ротация

- APK содержит приватный ключ с root-доступом. Не раздавайте APK.
- Ключ API — в APK; не выкладывайте собранный файл.
- При утечке ключа SSH: удалить строку из
  `/data/dropbear/.ssh/authorized_keys`, удалить
  `/data/local/tmp/gemini_authorized_key`, сгенерировать новую пару,
  пересобрать APK.
- При утечке API-ключа: отозвать в AI Studio, вписать новый, пересобрать.
- `allowBackup="false"` — ключ не уходит в облачный бэкап; но `adb backup`
  на Android 9 может работать, если разрешён разработчик. Не включайте.

### 10.11. Удаление

```bash
adb -s <STATION_IP>:5555 uninstall com.station.gemini
adb -s <STATION_IP>:5555 shell rm -f /data/local/tmp/gemini_authorized_key
```

После удаления ключ в `authorized_keys` останется, пока вы его не уберёте.
Если приложению больше не нужен root — удалите строку:

```sh
KEY=$(cat /data/local/tmp/gemini_authorized_key 2>/dev/null)
[ -n "$KEY" ] && grep -vF "$KEY" /data/dropbear/.ssh/authorized_keys \
  > /data/dropbear/.ssh/authorized_keys.new && \
  mv /data/dropbear/.ssh/authorized_keys.new /data/dropbear/.ssh/authorized_keys
```

### 10.12. Чек-лист главы

- [ ] `resolve-activity` не находит LAUNCHER.
- [ ] APK установлен, `am start` открывает чат.
- [ ] Модель выбрана, ответ приходит.
- [ ] Кнопка ROOT выполняет `id` → `uid=0`.
- [ ] Ключ в `authorized_keys`, `SSH_KEY_B64` совпадает.
- [ ] Собранный APK и ключи не в git.

Дальше — глава 11: медиа-стек.

---

## 11. Медиа-стек: Quasar Bridge, SmartTube, Spotify, AirPlay 2

### 11.1. Зачем это всё

Станция умеет запускать системные приложения, но её голосовой сценарий
завязан на облако Яндекса. Медиа-стек расширяет:

- голосовые команды для YouTube (SmartTube), Zona, локальных фильмов;
- обход цензуры Яндекс.Музыки через F_ckCensor/SoundCloud;
- Spotify Connect;
- AirPlay 2 с iPhone/Mac;
- LLM-персону для ответов Алисы;
- управление из Telegram.

Это необязательная часть: root, OTA-блок и магазин работают без неё.

### 11.2. Как Алиса ходит в облако

```
микрофоны → io_device → user_config.dat (uniProxyUrl)
         → uniproxy.alice.yandex.net (WebSocket, Opus)
```

Адрес сервера лежит в protobuf-базе:

```
/data/data/com.yandex.io.sdk/databases/user_config.dat
```

`station-stream.py` переписывает поле `uniProxyUrl` **с сохранением длины**
(53 байта с выравниванием пробелами):

- на себя: `ws://127.0.0.1:8443/uni.ws`;
- на сервер: `ws://<SERVER_IP>:8443/uni.ws`;
- обратно на Яндекс: исходный `wss://uniproxy.alice.yandex.net/...`.

Мост слушает WebSocket, разбирает фразы и директивы, подменяет медиа-ответы
и проксирует остальное в облако.

### 11.3. Компоненты

| Компонент | Что делает | Порт/файл |
|---|---|---|
| `quasar-bridge` | WebSocket-прокси, парсинг, роутинг | 8443 |
| FkCensorData | оригиналы треков вместо цензуры | `/fkc-audio/` |
| SoundCloud | fallback для музыки | `/sc-audio/` |
| MediaDaemon/MediaSeeker | seekTo в памяти плеера | 4545 |
| LLM persona | ответы Алисы через LLM | `llm.json` |
| `station-bot` | Telegram-управление | bot.env |
| AirPlay 2 | приём аудио с Apple | mDNS/7000 |
| Spotify | librespot Connect | 4070 (пример) |

### 11.4. Вариант 1: внешний сервер

Требования: Linux (Ubuntu/Debian/Arch/Alpine), та же LAN, порт 8443,
`python3`, `adb`, `git`, `curl`.

```bash
./scripts/05_deploy_bridge.sh <TARGET_SERVER> <STATION_IP> <SERVER_IP>
```

Скрипт:

1. клонирует `quasar-bridge` и накладывает патчи
   `quasar-bridge-patches/`;
2. собирает Go-бинарник (или берёт готовый);
3. кладёт `/opt/quasar-bridge/config.json`, прописывает ADB
   `<STATION_IP>:5555`;
4. ставит systemd-юниты `quasar-bridge.service` и
   `adb-station.service`;
5. переключает станцию: `station-stream bridge <STATION_IP> <SERVER_IP>`.

Проверка:

```bash
systemctl status quasar-bridge
journalctl -u quasar-bridge -f
ss -tlpn | grep 8443
```

### 11.5. Вариант 2: standalone на станции

Бинарник ARM64 работает на самой станции:

| Что | Где |
|---|---|
| бинарник | `/odm/bin/quasar-bridge` |
| конфиг | `/data/quasar-bridge/config.json` |
| окружение | `/data/quasar-bridge/runtime.env` |
| LLM | `/data/quasar-bridge/llm.json` |
| автозапуск | `/odm/bin/start-quasar.sh` |
| флаг | `/data/quasar-bridge/enabled` |
| лог | `/data/quasar-bridge/bridge.log` |

Установка одной командой:

```bash
./scripts/deploy_standalone.sh <STATION_IP>
```

Что делает:

1. проверяет SSH 2222, `Permissive`, `/odm`;
2. настраивает DNS `77.88.8.8`, `1.1.1.1`;
3. блокирует OTA-обновлятор;
4. ставит `quasar-bridge-arm64` в `/odm/bin`, `755`,
   `u:object_r:adbd_exec:s0`;
5. ставит `config.standalone.json` с ADB `127.0.0.1:5555`;
6. запускает на 8443;
7. вызывает `station-stream bridge <STATION_IP> 127.0.0.1`.

Проверка:

```bash
ssh -p 2222 root@<STATION_IP> 'pgrep -fl quasar-bridge'
ssh -p 2222 root@<STATION_IP> 'tail -50 /data/quasar-bridge/bridge.log'
ss -tlpn | grep 8443
```

Плюсы standalone: нет зависимости от сервера, задержка ~35–50 мс, ~30 МБ
RAM. Минусы: ест CPU станции (0.5–2% при запросе), логи только на станции,
тяжёлую LLM локально не запустить.

### 11.6. Переключение и откат

Проверить:

```bash
python3 scripts/station-stream.py status <STATION_IP>
# Active Stream: Quasar Bridge (ws://127.0.0.1:8443/uni.ws)
```

Вернуть на внешний сервер:

```bash
./scripts/rollback_standalone.sh <STATION_IP> <SERVER_IP>
```

Вернуть официальное облако:

```bash
python3 scripts/station-stream.py yandex <STATION_IP>
```

**Важно:** `station-stream` меняет `user_config.dat` приложения `io.sdk`.
Обновление/сброс этого приложения может вернуть Яндекс. После каждого
обновления проверяйте `status` и при необходимости повторяйте bridge.

### 11.7. SmartTube, Zona, LazyMedia

| Приложение | Пакет | Роль |
|---|---|---|
| SmartTube | `com.teamsmart.videomanager.tv` (варианты) | YouTube без рекламы |
| Zona | `mobi.zona` | фильмы/сериалы |
| LazyMedia Deluxe | `lazycatsoftware.lmd` | локальная медиатека |

Голосовые сценарии моста:

- «включи на ютубе X» → deep link `youtube://search?query=...` или
  `vnd.youtube://`;
- «найди в зоне X» → Kinopoisk Suggest API
  (`https://suggest-kinopoisk.../film/<id>`) → deep link Zona;
- пауза/перемотка → intents/MediaDaemon (`:4545`), а не только keyevent.

Проверка MediaDaemon:

```bash
ssh -p 2222 root@<STATION_IP> 'netstat -tlpn | grep 4545'
# пусто → /odm/bin/start-mediadaemon.sh
```

Если SmartTube открывается серым экраном — почти всегда права на
`/data/dropbear/etc` (нет `+x`). Исправление:

```sh
chmod 755 /data/dropbear /data/dropbear/etc
find /data/dropbear/etc -type d -exec chmod 755 {} +
find /data/dropbear/etc -type f -exec chmod 644 {} +
am force-stop com.teamsmart.videomanager.tv
```

### 11.8. Музыка: F_ckCensor и SoundCloud

Мост перехватывает ответы Яндекс.Музыки:

- если трек цензурирован/удалён — подставляет оригинал из FkCensorData
  (`/fkc-audio/`);
- если оригинала нет/ошибка — SoundCloud (`/sc-audio/`);
- обычные треки идут в облако без изменений.

Ключи/прокси — в `runtime.env` и конфиге моста. Не публикуйте
`runtime.env`, `llm.json` с ключами: в репозитории лежат только
`.example`/плейсхолдеры.

### 11.9. LLM-персона

`/data/quasar-bridge/llm.json`:

```json
{
  "llm_base_url": "https://api.openai.com/v1",
  "llm_model": "gpt-4o",
  "llm_api": "chat_completions",
  "llm_api_key": "YOUR_LLM_API_KEY",
  "llm_max_output_tokens": 1000
}
```

Поддерживается OpenAI-совместимый API. Для локального сервера:
`http://<SERVER_IP>:11434/v1` (Ollama) и т.п. Ключ — только на станции, не
в git. Hot-reload описан в `docs/FULL-GUIDE.md` §8.2; проверка —
`scripts/test-llm-stream.py`.

### 11.10. Telegram-бот (`station-bot`)

Go-бот в `station-bot/`, systemd-юнит на сервере. Конфиг:

```
/opt/station-bot/bot.env
TELEGRAM_BOT_TOKEN=...
ALLOWED_USER_IDS=...
STATION_IP=...
QUASAR_BRIDGE_URL=http://...
```

Сборка:

```bash
cd station-bot
go build -o station-bot .
```

Установка юнита и запуск:

```bash
sudo cp station-bot.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now station-bot
journalctl -u station-bot -f
```

Бот умеет: статус станции, перезапуск моста, скриншоты, команды. Токен —
секрет; при утечке отозвать у @BotFather.

### 11.11. Spotify Connect

`spotify/` — обвязка librespot:

- `install.sh` — сборка/установка;
- `spotify_control.py` — управление;
- `station-max-spotify.service.in` — unit;
- `test_spotify_control.py` — тесты.

Требуется Spotify Premium (librespot). Установка:

```bash
./spotify/install.sh --station <STATION_IP>
```

Проверка:

```bash
systemctl status station-max-spotify
python3 spotify/spotify_control.py status
```

### 11.12. AirPlay 2

Компоненты: `shairport-sync` + `ya-nqptp` (патченный) + supervisor.
Станция появляется в списке AirPlay на iPhone/Mac.

Установка:

```bash
python3 airplay2/install.py --model YNDX-00052 --root su --voice on
```

Проверка mDNS:

```bash
# на Mac/Linux с avahi
dns-sd -B _airplay._tcp local
avahi-browse -rt _airplay._tcp
```

Типичные проблемы:

| Симптом | Причина | Решение |
|---|---|---|
| Нет в списке AirPlay | mDNS не отвечает/демон упал | `ps`, `install.py --restart` |
| Высокий CPU | busy-loop `ya-nqptp` | патченный бинарник, рестарт |
| Треск/паузы | Wi-Fi/буфер | Ethernet, увеличить буфер |
| Устройство видно, звука нет | вывод не на ТВ | проверить `--voice on`, маршрут аудио |
| После ребута пропало | нет автозапуска | `start-airplay2.sh` в `/odm/bin`, linked service |

Подробности — `AIRPLAY2.md`, `airplay2/TROUBLESHOOTING.md`,
`airplay2/BUILD.md`.

### 11.13. `update.sh`

Дифференциальный апдейтер для сервера/станции:

```bash
./scripts/update.sh home 192.168.1.50 --bridge
./scripts/update.sh home 192.168.1.50 --station --apps
./scripts/update.sh 192.168.1.50 --airplay
./scripts/update.sh -b        # быстрый rebuild/restart по .station_env
```

Он обновляет код, конфиги, права (`chmod 755`), перезапускает сервисы.
Используйте после `git pull`; сначала проверьте `--dry-run`, если
поддерживается, и держите резервную копию `/odm`.

### 11.14. Чек-лист главы

- [ ] `station-stream.py status` показывает нужный режим.
- [ ] `ss -tlpn | grep 8443` — мост слушает.
- [ ] SmartTube/Zona запускаются без серого экрана.
- [ ] MediaDaemon 4545 доступен (если нужен seek).
- [ ] LLM отвечает, ключ не в git.
- [ ] Бот в Telegram отвечает.
- [ ] AirPlay виден на iPhone (если установлен).
- [ ] `runtime.env`/`llm.json` с ключами не опубликованы.

Дальше — глава 12: диагностика.

---

## 12. Диагностика: logcat, dumpsys, procfs, tcpdump

### 12.1. Принцип

Сначала соберите факты, потом меняйте. Большинство «поломок» на станции —
это одно из четырёх:

1. сеть/DNS (таймауты, TLS);
2. права/SELinux (серый экран, отказы);
3. память/CPU (ANR, медленный UI);
4. питание/железо (спонтанные ребуты, eMMC).

Диагностика должна ответить, какая из четырёх, а не «попробуем ещё
перезапуск».

### 12.2. logcat

Базовое:

```bash
adb -s <STATION_IP>:5555 logcat -d > logcat.txt
adb -s <STATION_IP>:5555 logcat -c          # очистить
adb -s <STATION_IP>:5555 logcat -v threadtime | tee live.log
```

По процессу:

```bash
pid=$(adb -s <STATION_IP>:5555 shell pidof com.yandex.devices.appstore | tr -d '\r')
adb -s <STATION_IP>:5555 logcat -d --pid=$pid > store.log
```

Фильтры:

```bash
adb logcat -d | grep -iE 'AndroidRuntime|FATAL EXCEPTION|ANR in'
adb logcat -d | grep -iE 'avc: denied|selinux'
adb logcat -d | grep -iE 'timeout|InterruptedIOException|Canceled'
adb logcat -d | grep -iE 'certificate|SSLHandshake|TrustAnchor'
adb logcat -d | grep -iE 'Choreographer|Skipped .* frames'
adb logcat -d | grep -iE 'lowmemorykiller|onTrimMemory'
```

Буферы:

```bash
adb logcat -d -b main,system,crash,events
adb logcat -d -b crash | tail -100
```

`-b crash` — падения; `events` — activity/process events (кто умер, кто
стартовал).

### 12.3. dmesg и tombstones

```bash
adb shell dmesg | tail -100
adb shell dmesg | grep -iE 'mali|kbase|oom|panic|watchdog|mmc|ext4'
adb shell ls -l /data/tombstones
adb shell cat /data/tombstones/tombstone_00 | head -80
```

Ищите:

- `mali`/`kbase` — эксплойт/GPU;
- `oom` — нехватка памяти;
- `mmc`/`ext4` — проблемы eMMC;
- `panic` — паника ядра (ребут).

### 12.4. Процессы и ресурсы

```bash
adb shell uptime
adb shell top -n 1 -b -o PID,USER,PR,NI,VIRT,RES,SHR,S,%CPU,%MEM,ARGS | head -25
adb shell dumpsys cpuinfo | head -30
adb shell cat /proc/meminfo | head -8
adb shell dumpsys meminfo com.yandex.devices.appstore
adb shell ps -A -o PID,PPID,USER,NAME,ARGS | head -40
```

Потоки процесса:

```bash
pid=$(adb shell pidof com.yandex.devices.appstore | tr -d '\r')
adb shell ls /proc/$pid/task
adb shell for t in /proc/$pid/task/*; do \
  echo "$t $(cat $t/comm) $(cat $t/wchan)"; done
```

Ищите `binder_thread_read` (ждёт Binder) и `futex_wait` (ждёт
блокировку/ответ). Если все потоки в Binder — проблема в сервисе, к
которому биндится приложение.

### 12.5. dumpsys

| Команда | Что показывает |
|---|---|
| `dumpsys activity activities` | какой Activity на экране (`mResumedActivity`) |
| `dumpsys activity services` | сервисы, Binder-клиенты, процессы |
| `dumpsys package <pkg>` | версия, uid, enabled, permissions |
| `dumpsys connectivity` | сеть, DNS, netid |
| `dumpsys wifi` | Wi-Fi (если используется) |
| `dumpsys power` | сон, wakelock |
| `dumpsys battery` | питание |
| `dumpsys meminfo` | память |
| `dumpsys window` | фокус, окна, размер |
| `dumpsys SurfaceFlinger` | слои, GPU |
| `dumpsys media.audio_flinger` | аудиовыход |
| `dumpsys alarm` | будильники/пробуждения |

Полезные срезы:

```bash
adb shell dumpsys activity activities | grep -m1 mResumedActivity
adb shell dumpsys activity services | grep -A3 'appstore\|io.sdk'
adb shell dumpsys connectivity | grep -E 'network\{|DnsAddresses'
adb shell dumpsys package com.yandex.devices.appstore | grep -E 'versionName|userId|enabled='
```

### 12.6. procfs и сокеты

```bash
# все TCP-сокеты с uid
adb shell cat /proc/net/tcp /proc/net/tcp6
# слушающие порты
adb shell netstat -ltnp 2>/dev/null
adb shell ss -lntup 2>/dev/null
# сокеты процесса
pid=$(adb shell pidof com.yandex.io.sdk | tr -d '\r')
adb shell ls -l /proc/$pid/fd | grep socket
```

`/proc/net/tcp` в hex: `01BB` = 443, `01` = ESTABLISHED, `0A` = LISTEN,
`08` = CLOSE_WAIT. UID — восьмое поле.

### 12.7. tcpdump

Статический tcpdump для aarch64 кладётся в `/data/local/tmp`:

```bash
# DNS + SYN
tcpdump -i eth0 -n -s 0 -w /data/local/tmp/cap.pcap \
  'udp port 53 or (tcp[tcpflags] & tcp-syn != 0)'

# только 443
tcpdump -i eth0 -n -s 0 -w /data/local/tmp/cap443.pcap 'port 443'

# читать на станции
tcpdump -nr /data/local/tmp/cap.pcap | head -50
```

С ПК:

```bash
adb pull /data/local/tmp/cap.pcap .
# Wireshark → Statistics → Conversations
# tshark -r cap.pcap -Y 'dns' -T fields -e dns.qry.name
```

Что искать:

- DNS-ответы на `quasar.yandex.net` (какой IP);
- SYN без SYN-ACK (фаервол/порт);
- repeated retransmissions (потери/MTU);
- TLS Alert (сертификат/протокол).

### 12.8. curl

Статический curl с `--resolve` обходит DNS:

```bash
curl -sv --max-time 20 --resolve host:443:IP https://host/ 2>&1 | grep -E 'SSL|ALPN|HTTP|error'
curl -s -o /dev/null -w 'http=%{http_code} tls=%{time_appconnect}s total=%{time_total}s ip=%{remote_ip}\n' ...
```

Проверка TLS без DNS:

```bash
curl -s -o /dev/null -w '%{http_code} %{time_appconnect}\n' \
  --resolve quasar.yandex.net:443:213.180.193.230 \
  https://quasar.yandex.net/generate_204
# 204 0.11
```

### 12.9. Bugreport

Полный снимок (большой, минуты):

```bash
adb bugreport bugreport.zip
```

Внутри: `bugreport-*.txt` (props, dumpsys, logcat, netstat), `FS/`,
`proto/`. Используйте, когда нужно отдать разработчику, а не для быстрой
диагностики.

### 12.10. Скриншоты и иерархия UI

```bash
adb exec-out screencap -p > screen.png
adb shell uiautomator dump /sdcard/ui.xml
adb pull /sdcard/ui.xml .
```

`uiautomator dump` показывает тексты/кнопки и помогает понять, на каком
экране застряло приложение.

### 12.11. Сеть

```bash
adb shell ip addr
adb shell ip route
adb shell getprop | grep -i dns
adb shell ping -c1 -W3 77.88.8.8
adb shell ping -c1 -W3 quasar.yandex.net
adb shell 'toybox wget -O - http://connectivitycheck.gstatic.com/generate_204'
```

Если ping по IP идёт, а по имени нет — DNS. Если по имени идёт, а HTTPS
нет — TLS/время/фаервол.

### 12.12. OTA-артефакты

```bash
ls -la /data/ota /data/ota_package /cache/ota /cache/recovery 2>/dev/null
cat /cache/recovery/command 2>/dev/null
getprop | grep -iE 'ota|update'
```

`device/ota-check.sh` собирает отчёт в `/sdcard/ota-check.txt`.

### 12.13. Что приложить к вопросу

Минимум:

1. `getprop ro.build.display.id`, `getprop ro.build.date`;
2. `getenforce`, `id`;
3. `logcat -d` вокруг момента;
4. `dumpsys activity services` (если Binder);
5. `cat /proc/net/tcp*` и DNS;
6. что уже пробовали и что изменилось.

Без этого диагностика превращается в угадывание.

### 12.14. Чек-лист главы

- [ ] Умеете снять logcat по pid и по буферу crash.
- [ ] Умеете посмотреть DNS/netid.
- [ ] Умеете найти сокеты процесса и расшифровать `/proc/net/tcp`.
- [ ] Умеете снять tcpdump и открыть его в Wireshark.
- [ ] Умеете проверить TLS через `curl --resolve`.
- [ ] Знаете, где OTA-артефакты.
- [ ] Собираете bugreport при сложном случае.

Дальше — глава 13: восстановление.

---

## 13. Восстановление: 12 Playbook’ов

Каждый playbook — симптом → причина → действия → проверка. Не выполняйте
«красные» шаги без чтения главы 1.

---

### Playbook 1. Станция не грузится (bootloop)

**Симптом:** логотип/чёрный экран, цикл ребутов, ADB/SSH не поднимаются.

**Причины:** неудачный эксплойт (запись в ядро), повреждённый `/odm` rc,
нехватка места, сбой eMMC.

**Действия:**

1. Отключите питание на 30 с, включите. Иногда одного цикла хватает.
2. Проверьте, появляется ли ADB хотя бы на секунды:

   ```bash
   while true; do adb devices; sleep 1; done
   ```

3. Если ADB есть — `adb shell getprop ro.build.display.id`, `dmesg`,
   `logcat -b crash`.
4. Если ADB нет — recovery: зажмите кнопку/питание по инструкции
   производителя (обычно удерживать при включении). В recovery сделайте
   wipe cache (не data), попробуйте reboot.
5. Если не помогает — перепрошивка официальным образом (потеря данных и
   root). Это крайний случай.

**Проверка:** `getprop sys.boot_completed=1`, экран домашний, ADB/SSH.

**Профилактика:** не писать в `/system`, проверять `sh -n` перед
установкой rc, держать резервную копию `/odm`.

---

### Playbook 2. Пропал SSH (2222), ADB жив

**Симптом:** `ssh: connect to host ... port 2222: Connection refused`.

**Причины:** Dropbear не стартовал, упал, права, host key, bind
`/system/etc`.

**Действия:**

```bash
adb -s <STATION_IP>:5555 shell \
  'nohup sh /data/local/tmp/wd2.sh >/dev/null 2>&1 &'
sleep 5
adb -s <STATION_IP>:5555 shell 'pidof dropbear; cat /data/local/tmp/dropbear.out'
```

Если пусто:

```bash
adb shell 'mount | grep " /system/etc "; \
  ls -ld /data/dropbear /data/dropbear/.ssh /data/dropbear/etc; \
  /odm/bin/dropbear -F -E -p 2222 \
    -r /data/dropbear/dropbear_ed25519_host_key \
    -r /data/dropbear/dropbear_rsa_host_key'
```

Права:

```sh
chmod 755 /data/dropbear /data/dropbear/etc
find /data/dropbear/etc -type d -exec chmod 755 {} +
chmod 700 /data/dropbear/.ssh
chmod 600 /data/dropbear/.ssh/authorized_keys
```

**Проверка:** `ssh -p 2222 ... 'id'`.

---

### Playbook 3. ADB 5555 не подключается

**Симптом:** `cannot connect ... 10061`, `Connection refused`, `offline`.

**Действия:**

1. `adb kill-server; adb start-server; adb connect <IP>:5555`.
2. Пинг: `ping <IP>`.
3. Порт: `nc -vz <IP> 5555` (Windows: `Test-NetConnection`).
4. Если порт закрыт, а SSH есть:

   ```sh
   setprop service.adb.tcp.port 5555
   stop adbd; start adbd
   getprop init.svc.adbd
   ```

5. Если SSH нет, но экран есть — включите отладку через настройки
   (может быть скрыто) или повторите lite-kit (глава 3).
6. `offline`: `adb disconnect <IP>:5555`, переподключение; на станции
   `adb kill-server` нет, но можно `stop adbd; start adbd`.

**Проверка:** `adb devices` = `device`.

---

### Playbook 4. Серый или чёрный экран в SmartTube/Zona

**Симптом:** приложение открывается, UI не рисуется, звук может быть.

**Причина:** снят `+x` с каталогов `/data/dropbear/etc` — zygote не читает
SELinux-контексты, приложение падает в домен `zygote`, SurfaceFlinger
отказывает в слоях.

**Действия:**

```sh
chmod 755 /data/dropbear /data/dropbear/etc
find /data/dropbear/etc -type d -exec chmod 755 {} +
find /data/dropbear/etc -type f -exec chmod 644 {} +
am force-stop com.teamsmart.videomanager.tv
am force-stop mobi.zona
```

**Проверка:** приложения рисуют UI. Если нет — `logcat` на `avc: denied` и
`SurfaceFlinger`.

---

### Playbook 5. Settings падает на «Разрешениях»

**Причина:** та же, что Playbook 4: libc не может прочитать
`/system/etc/passwd`/группы после bind.

**Действия:** как в Playbook 4. Дополнительно:

```sh
mount | grep ' /system/etc '
cat /system/etc/passwd
ls -ld /system/etc
```

Если bind не смонтирован — `mount --bind /data/dropbear/etc /system/etc`.
Если файла `passwd` нет — создайте/скопируйте из `/data/local/tmp/passwd`.

**Проверка:** Settings → Apps → Permissions открывается без падения.

---

### Playbook 6. SELinux снова Enforcing

**Симптом:** `getenforce` = `Enforcing`, root-команды отказывают.

**Действия:**

```sh
/data/local/tmp/permissive esc-flip 0x291352c 1 0
cat /sys/fs/selinux/enforce
```

Если не помогло — повторить 5 раз (глава 4). Если после ребута не
поднимается watchdog:

```sh
adb shell 'nohup sh /data/local/tmp/wd2.sh >/dev/null 2>&1 &'
```

Проверьте `getprop ro.build.display.id` — если прошивка изменилась,
оффсет другой.

**Проверка:** `Permissive`, `id` root.

---

### Playbook 7. Watchdog не запускается

**Симптом:** `getprop init.svc.enforce_wd` = `stopped`/пусто, `wd2.log` не
обновляется.

**Действия:**

1. Проверить rc:

   ```sh
   ls -lZ /odm/etc/init/zz-root.rc
   cat /odm/etc/init/zz-root.rc
   ```

2. Проверить синтаксис/контекст: `u:object_r:vendor_configs_file:s0`.
3. `start enforce_wd`; `dmesg | grep init`.
4. Запустить вручную:

   ```sh
   sh /data/local/tmp/wd2.sh &
   ```

5. Проверить CRLF: `file /data/local/tmp/wd2.sh`; при необходимости
   `sed -i 's/\r$//'`.

**Проверка:** `running`, лог растёт.

---

### Playbook 8. Магазин висит на skeleton’ах

**Причина:** DNS-подмена `quasar.yandex.net` (глава 8).

**Действия:**

```sh
ping -c1 quasar.yandex.net      # должен быть 213.180.193.230
cat /system/etc/hosts | grep quasar
# если нет — добавить пин и перезапустить магазин
H=/data/local/tmp/hosts
grep -q quasar $H || echo '213.180.193.230 quasar.yandex.net' >> $H
mount --bind $H /system/etc/hosts
sh /data/local/tmp/store-fix.sh restart
```

Если пинг правильный, а таймаут остался — проверить `curl` к endpoint,
`logcat`, `io.sdk`.

**Проверка:** каталог на экране, нет `getAppCatalog timeout`.

---

### Playbook 9. Gemini не отвечает

**Симптом:** «ошибка», пустой ответ, вечная загрузка.

**Действия:**

1. `logcat`:

   ```bash
   adb logcat -d | grep -iE 'gemini|AndroidRuntime|timeout|HTTP'
   ```

2. Проверить сеть и время.
3. Проверить ключ: не `YOUR_GEMINI_API_KEY`, не отозван, лимиты.
4. Очистить кэш модели:

   ```bash
   adb shell pm clear com.station.gemini
   ```

   (удалит и чат).
5. Переустановить APK с новым ключом.
6. Если 429 — подождать/сменить модель/ключ.

**Проверка:** ответ приходит, модель в статусе не `none`.

---

### Playbook 10. Root-консоль Gemini не работает

**Симптом:** `!id` возвращает ошибку/пусто.

**Действия:**

1. Проверить Dropbear:

   ```sh
   adb shell 'pidof dropbear; netstat -ltnp | grep 2222'
   ```

2. Проверить ключ:

   ```sh
   adb shell 'cat /data/dropbear/.ssh/authorized_keys'
   ```

   Публичная часть должна совпадать с `SSH_KEY_B64` в APK.

3. Проверить, что `SSH_KEY_B64` — base64 **приватного** ключа Dropbear
   (`id_gemini.db`), а не публичного.
4. Проверить, что `/data/local/tmp/gemini_authorized_key` существует и
   watchdog его добавил.
5. Перезапустить Dropbear и приложение.

**Проверка:** `dbclient -y -i ... -p 2222 root@127.0.0.1 id` → `uid=0`.

---

### Playbook 11. OTA всё-таки скачался

**Симптом:** в `/data/ota_package`/`/cache/ota` ZIP, в
`/cache/recovery/command` — `--update_package`.

**Действия:**

```sh
rm -rf /data/ota_package /cache/ota
rm -f /cache/recovery/command
iptables -S OUTPUT | grep 10034
ip6tables -S OUTPUT | grep 10034
cmd appops get com.yandex.launcher.updaterapp RUN_IN_BACKGROUND
ps -A | grep updaterapp
```

Не перезагружайтесь, пока не удалили пакет/команду. После — reboot и
проверка root/SSH/магазина.

**Проверка:** `ro.build.display.id` не изменился.

---

### Playbook 12. После сброса/потери ключей нет доступа

**Симптом:** SSH `Permission denied`, ADB `unauthorized`, ключ утерян.

**Действия:**

1. ADB: удалить старый ключ на ПК, `adb kill-server`, подключиться,
   подтвердить диалог на станции.
2. SSH: если ADB есть, положить новый публичный ключ:

   ```sh
   adb shell 'mkdir -p /data/dropbear/.ssh; \
     echo "ssh-ed25519 ..." >> /data/dropbear/.ssh/authorized_keys; \
     chmod 700 /data/dropbear/.ssh; \
     chmod 600 /data/dropbear/.ssh/authorized_keys'
   ```

3. Если root потерян после OTA/reset — нужен новый ADB + эксплойт
   (глава 3–4), оффсет под новую прошивку.

**Проверка:** `ssh` и `adb` работают, `id` root.

---

### 13.1. Аварийная карта

| Есть доступ | Нет SSH | Нет ADB | Нет обоих |
|---|---|---|---|
| ADB | Playbook 2 | — | экран/recovery |
| SSH | Playbook 3 | Playbook 12 | экран/recovery |
| Только экран | lite-kit (гл. 3) | lite-kit | recovery |

### 13.2. Что не делать

- Не `wipe data` «на всякий случай»: потеряете ключи и приложение.
- Не форматировать `/odm` без копии rc/бинарников.
- Не отключать watchdog «пока тестирую» на ночь.
- Не менять оффсет без проверки сборки.
- Не публиковать логи с ключами/токенами.

---

## 14. Безопасность, ключи и публикация

### 14.1. Модель угроз

Станция с root, включёнными ADB 5555 и SSH 2222 — это полноценный
Linux-компьютер в вашей сети с доступом к аккаунту Яндекса и умному дому.
Реалистичные риски:

1. **Кража приватного ключа** → root на станции, доступ к данным.
2. **Кража API-ключа Gemini** → расход вашей квоты/биллинга.
3. **Публикация APK** → ключ и SSH-доступ уходят всем.
4. **ADB/SSH в интернете** → автоматический брутфорс/эксплуатация.
5. **OTA** → потеря root и контроля (anti-rollback).
6. **Стенд lite-kit в интернете** → подмена конфигов/сертификатов.

### 14.2. Ключи и пароли

| Секрет | Где лежит | Как хранить |
|---|---|---|
| Приватный SSH станции | ПК, `id_station` | менеджер паролей/шифрованный диск, `600` |
| Публичный SSH | `/data/dropbear/.ssh/authorized_keys` | не секрет, но не публикуйте список |
| Ключ Gemini | APK/`MainActivity.java` | не коммитить, отзывать при утечке |
| Keystore APK | `gemini-app/gemini.keystore` | пароль отдельно, не в git |
| Токен Telegram-бота | `bot.env` | `600`, не в git |
| LLM/API ключи | `runtime.env`, `llm.json` | `600`, не в git |
| Токен GitHub | `gh`/credential helper | device flow, не PAT в чат |

Правила:

- один ключ = одно устройство/приложение;
- пароль на приватный ключ (при возможности) + `ssh-agent`;
- ротация при подозрении, а не «когда сломается»;
- `authorized_keys` — только свои ключи, без `command=`-строк от
  неизвестных.

### 14.3. Права на станции

```sh
chmod 700 /data/dropbear/.ssh
chmod 600 /data/dropbear/.ssh/authorized_keys
chmod 755 /data/dropbear /data/dropbear/etc
chmod 600 /data/dropbear/*_host_key
chmod 644 /data/dropbear/etc/passwd
chmod 666 /data/local/tmp/wd2.log   # только если нужно читать без root
chmod 600 /data/local/tmp/gemini_authorized_key 2>/dev/null
```

Не ставьте `777` на `/data/local/tmp` целиком: там ключи/скрипты. Лог
`wd2.log` с `666` — компромисс для чтения без root; не пишите туда
секреты.

### 14.4. SELinux Permissive: цена

`Permissive` не отключает SELinux, но перестаёт блокировать нарушения.
Любая уязвимость в приложении/сервисе может дать больше, чем на
`Enforcing`. На этой станции это осознанный компромисс ради root;
минимизируйте поверхность:

- не устанавливайте APK из неизвестных источников;
- не держите ADB/SSH в интернете;
- не запускайте неизвестные скрипты от root;
- обновляйте приложения, которые сами не тянут OTA прошивки;
- проверяйте `ps`/`netstat` на незнакомые процессы.

### 14.5. ADB и SSH наружу

- ADB `5555` — только LAN, лучше статический DHCP + firewall.
- SSH `2222` — только LAN, ключи, `BatchMode`.
- Не делайте port-forward на роутере «чтобы из отпуска».
- Если нужен удалённый доступ — VPN (WireGuard/Tailscale) до LAN, а не
  открытый порт.
- После настройки можно отключить ADB и оставить только SSH; watchdog
  вернёт ADB после ребута, если это нужно.

### 14.6. Публикация репозитория

Перед `git push` проверьте:

1. **Список файлов.** Нет `id_*`, `*.key`, `*.pem`, `*.keystore`,
   `*.apk`, `*.pcap`, `.env`, `*.db`, `authorized_keys`, логов.
2. **Содержимое.** Поиск секретов, а не только имён:

   ```bash
   grep -RInE 'BEGIN (RSA |OPENSSH )?PRIVATE KEY|ghp_[A-Za-z0-9]{20,}|AIza[0-9A-Za-z_-]{30,}|AQ\.[A-Za-z0-9_-]{20,}' .
   ```

3. **История.** `git log -p` не содержит удалённый секрет. Удаление файла
   в новом коммите не убирает его из истории.
4. **Релизы.** Ассеты не содержат ключей/APK.
5. **README/доки.** IP, MAC, имена, пути с вашим username.

Инструменты:

```bash
pip install detect-secrets
detect-secrets scan > .secrets.baseline
gitleaks detect --source .
trufflehog filesystem .
```

Если секрет уже в истории:

1. отозвать/сменить секрет **сначала**;
2. почистить историю (`git filter-repo --invert-paths --path ...`);
3. force-push и попросить всех переклонировать;
4. проверить форки/кэш GitHub (секрет мог быть проиндексирован).

### 14.7. GitHub-аутентификация

Правильно:

```bash
gh auth login --hostname github.com --git-protocol https --web
# код на https://github.com/login/device
```

Токен хранится в credential helper/keyring. Не вставляйте PAT в чат, в
URL remote, в `.git/config`, в скрипты. Если PAT уже утёк — отозвать
немедленно: <https://github.com/settings/tokens>.

Права токена: минимальные (`repo` достаточно для репозитория; `workflow`
нужен для Actions). Не выдавайте `admin:org`, `delete_repo`, `admin:enterprise`
без необходимости.

SSH-доступ к GitHub:

```bash
ssh-keygen -t ed25519 -C "github"
# публичный ключ → GitHub Settings → SSH keys
ssh -T git@github.com
```

### 14.8. Gemini API-ключ

- Ключ в APK — это **не** безопасно: APK легко распаковать.
- Не публикуйте собранный APK.
- Ограничьте ключ в AI Studio (если доступны ограничения по API/Referer).
- Следите за квотами; при 429 — не «долбить», а подождать/сменить ключ.
- При утечке: отозвать, выпустить новый, пересобрать APK, обновить на
  станции.

### 14.9. Telegram-бот

- Токен — только в `bot.env` с `600`.
- `ALLOWED_USER_IDS` — ваш ID, не «все».
- Бот выполняет команды на станции: считайте его root-доступом.
- При утечке токена — `/revoke` у @BotFather, новый токен, рестарт.

### 14.10. Стенд lite-kit

- Только LAN, без проброса портов.
- Отдельные сертификаты/ключи, не переиспользуйте свои.
- Выключить после включения ADB.
- Не оставлять его DNS в DHCP (иначе магазин/`quasar` ломаются).
- Логи nginx могут содержать IP станции — не публикуйте.

### 14.11. OTA и anti-rollback

OTA — не только потеря root. Anti-rollback может запретить возврат на
`5000000921`, а новая прошивка может закрыть сценарий ADB. Поэтому
блокировка — часть security-модели, а не «чтобы не обновлялось».
Проверяйте `ro.build.display.id` и артефакты OTA (глава 7).

### 14.12. Приватность

- Логи (`logcat`, `dumpsys`) содержат SSID, IP, аккаунты, токены
  приложений. Не публикуйте без редакции.
- tcpdump может содержать DNS-запросы и SNI — тоже персональные данные.
- Скриншоты могут показать аккаунт/подписки.
- В репозиторий не кладите `backup/`, `logs/`, `*.pcap`, `.station_env`.

### 14.13. Чек-лист перед публикацией

- [ ] `git ls-files` не содержит ключей/APK/keystore/логов.
- [ ] `grep` по секретам чист.
- [ ] История не содержит удалённых секретов.
- [ ] Ассеты релиза проверены (PDF/HTML/ZIP без ключей).
- [ ] README не содержит ваших IP/MAC/username.
- [ ] Токены GitHub/Telegram/API не в чате и не в git.
- [ ] Патчи/скрипты не содержат зашитых паролей.
- [ ] Лицензии сторонних компонентов указаны (`NOTICE.md`).

Дальше — глава 15: справочник.

---

## 15. Чек-листы, шпаргалка, FAQ, глоссарий

### 15.1. Полный чек-лист после перезагрузки

Выполняйте по порядку, каждый пункт — с ожидаемым результатом.

| # | Проверка | Ожидаемо |
|---|---|---|
| 1 | `adb connect <IP>:5555` | connected |
| 2 | `adb devices` | `device` |
| 3 | `adb shell id` | `uid=2000(shell)` |
| 4 | `ssh -p 2222 ... 'id'` | `uid=0(root)` |
| 5 | `ssh ... getenforce` | `Permissive` |
| 6 | `getprop init.svc.enforce_wd` | `running` |
| 7 | `cat /data/local/tmp/wd2.log` | свежие записи |
| 8 | `iptables -S OUTPUT \| grep 10034` | REJECT |
| 9 | `ip6tables -S OUTPUT \| grep 10034` | REJECT |
| 10 | `cat /system/etc/hosts` | updater + quasar |
| 11 | `ping -c1 updater.mobile.yandex.net` | 127.0.0.1 |
| 12 | `ping -c1 quasar.yandex.net` | 213.180.193.230 |
| 13 | `cmd appops get ...updaterapp RUN_IN_BACKGROUND` | ignore |
| 14 | `ps -A \| grep updaterapp` | пусто |
| 15 | магазин | каталог за секунды |
| 16 | `am start -n com.station.gemini/.MainActivity` | чат открыт |
| 17 | `!id` в Gemini | uid=0 |
| 18 | scrcpy | экран и управление |
| 19 | `getprop ro.build.display.id` | `...5000000921` |
| 20 | `/data/ota*`, `/cache/ota` | пусто |

### 15.2. Шпаргалка команд

**Доступ**

```bash
adb connect <IP>:5555
adb -s <IP>:5555 shell
ssh -p 2222 -i ~/.ssh/id_station root@<IP>
scp -P 2222 -i ~/.ssh/id_station file root@<IP>:/data/local/tmp/
```

**Root и SELinux**

```bash
getenforce
/data/local/tmp/permissive esc-flip 0x291352c 1 0
/data/local/tmp/permissive esc-shell
```

**Watchdog**

```bash
sh /data/local/tmp/wd2.sh
cat /data/local/tmp/wd2.log
getprop init.svc.enforce_wd
stop enforce_wd; start enforce_wd
```

**SSH/Dropbear**

```bash
pidof dropbear
netstat -ltnp | grep 2222
/odm/bin/dropbear -F -E -p 2222 -r ...ed25519 -r ...rsa
cat /data/dropbear/.ssh/authorized_keys
```

**OTA**

```bash
iptables -S OUTPUT
ip6tables -S OUTPUT
iptables -L OUTPUT -n -v | grep 10034
cmd appops get com.yandex.launcher.updaterapp RUN_IN_BACKGROUND
ls -la /data/ota /data/ota_package /cache/ota 2>/dev/null
```

**DNS/магазин**

```bash
ndc resolver setnetdns 100 77.88.8.8 1.1.1.1
ndc resolver flushnet 100
ping -c1 quasar.yandex.net
sh /data/local/tmp/store-fix.sh restart
sh /data/local/tmp/store-fix.sh status
```

**Диагностика**

```bash
logcat -d --pid=$(pidof com.yandex.devices.appstore)
dumpsys activity services | grep -A3 appstore
dumpsys connectivity | grep -E 'network\{|DnsAddresses'
cat /proc/net/tcp /proc/net/tcp6
tcpdump -i eth0 -n -s 0 -w cap.pcap 'udp port 53 or tcp[tcpflags] & tcp-syn != 0'
```

**Gemini**

```bash
adb shell am start -n com.station.gemini/.MainActivity --es prompt "привет"
adb shell cmd package resolve-activity --brief \
  -a android.intent.action.MAIN \
  -c android.intent.category.LAUNCHER com.station.gemini
```

### 15.3. Частые вопросы

**Это точно не «прошивка»?**

Да. Прошивка `5000000921` уже стояла. Root — runtime-эксплойт GPU. В
репозитории нет образов прошивки; в релизе — скрипты и гайд.

**Можно ли обновить прошивку и потом снова получить root?**

На момент проверки — нет гарантии: новый kernel = новый оффсет, anti-rollback
может запретить откат. Не обновляйте.

**Почему у магазина нет сокетов?**

Запрос каталога делает `com.yandex.io.sdk` через Binder. Магазин —
клиент IoCom, его uid 10033 сеть не открывает. Диагностируйте uid 10039.

**Почему после ребута DNS снова плохой?**

DHCP отдаёт DNS стенда lite-kit. `ndc`-настройка живёт до ребута; hosts-пин
и watchdog возвращают `quasar`, но правильнее убрать стенд из DHCP.

**Можно ли поставить обычный SSH-сервер (OpenSSH)?**

Можно, но Dropbear легче и уже проверен. `dropbearmulti` содержит
`dbclient`, `scp`, `dropbearkey` — один бинарник на всё.

**Почему `getenforce` = Permissive, но `id` не root?**

`esc-flip` только снимает SELinux. Root даёт `esc-shell` (uid 0). И
наоборот: `esc-shell` без watchdog не переживёт ребут.

**APK Gemini пропал после сброса?**

Factory reset стирает `/data`, включая APK и ключи. `/odm` может остаться.
Нужно заново установить APK, ключ и проверить rc/watchdog.

**Сколько RAM ест мост?**

~30 МБ standalone; внешний сервер — 0 на станции.

**Можно ли без scrcpy?**

Да: ADB-команды, `screencap`, `uiautomator`. scrcpy — удобство.

**Что делать, если станция греется/шумит?**

Проверьте `top`: `audioserver`, `io.sdk`, SurfaceFlinger. 2 ГБ RAM — мало;
закрывайте тяжёлые приложения, не ставьте «оптимизаторы». Температура —
`cat /sys/class/thermal/thermal_zone*/temp`.

### 15.4. Глоссарий

| Термин | Значение |
|---|---|
| ADB | Android Debug Bridge, отладочный интерфейс |
| Binder | IPC-механизм Android, через него клиент вызывает сервис |
| dm-verity | проверка целостности разделов `/system`/`/vendor` |
| Dropbear | компактный SSH-сервер/клиент |
| gproxy | gRPC-прокси Яндекс (`rpc.alice.yandex.net/gproxy/...`) |
| io.sdk / IoCom | системный транспорт Яндекса, держит сеть за магазин |
| kbase | драйвер Mali GPU |
| Mali-G31 | GPU Amlogic S905X2 |
| mDNS | multicast DNS, обнаружение AirPlay |
| netd | сетевой демон Android, DNS/iptables |
| netid | идентификатор сети в Android (`100` для Ethernet) |
| OTA | over-the-air обновление прошивки |
| permissive | SELinux логирует, но не блокирует |
| skeleton | заглушка UI до загрузки данных |
| uniproxy | WebSocket-протокол голосового облака Яндекса |
| watchdog | цикл, возвращающий состояние (permissive/ADB/SSH/OTA) |
| zygote | процесс, от которого форкаются приложения |

### 15.5. Карта документации

| Документ | О чём |
|---|---|
| `README.md` | витрина проекта, быстрый старт |
| `README-ROOT.md` | root, persistence, OTA, scrcpy |
| `docs/STORE-FIX.md` | магазин: DNS/io.sdk/фикс |
| `docs/GEMINI-APP.md` | сборка Gemini, ключи, root-консоль |
| `docs/FULL-GUIDE.md` | исходный полный гайд проекта |
| `AGENT.md` | инженерный мануал для агентов |
| `QUASAR_GUIDE.md` | Quasar Bridge remote/standalone |
| `AIRPLAY2.md` | AirPlay 2 архитектура/сборка |
| `RESEARCH_TV_APPS.md` | SmartTube/Zona/LazyMedia |
| `RESEARCH_WHISPER_VOICE.md` | Whisper/TTS |
| `HOME_ASSISTANT_PLAN.md` | план интеграции |
| `NOTICE.md` | лицензии/происхождение |

### 15.6. История версий гайда

| Версия | Что |
|---|---|
| 1.0 | 26 страниц: root, OTA, магазин, Gemini, scrcpy |
| 2.0 | расширенное руководство: архитектура, подготовка, эксплойт, SSH, медиа-стек, диагностика, 12 playbook’ов, безопасность, FAQ |

### 15.7. Финальный чек-лист «всё работает»

- [ ] Root после ребута, `Permissive`.
- [ ] ADB 5555 и SSH 2222.
- [ ] OTA заблокирован тремя слоями, артефактов нет.
- [ ] Магазин грузит каталог быстро.
- [ ] scrcpy показывает экран.
- [ ] Gemini отвечает, root-консоль работает.
- [ ] Ключи не в git, токены не в чате.
- [ ] Есть резервная копия `/odm` и план восстановления.
- [ ] Прошивка не изменилась: `...5000000921`.

Если все пункты отмечены — станция настроена полностью и переживает
перезагрузку. Дальше только обслуживание: проверять OTA-артефакты,
ротировать ключи, не обновлять прошивку и читать логи после изменений.
