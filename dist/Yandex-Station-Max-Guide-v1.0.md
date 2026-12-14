# Yandex Station Max — полное руководство v1.0

**Root · постоянство · блокировка OTA · scrcpy · скрытый Gemini · фикс магазина**

Проверено на живой колонке:

| Параметр | Значение |
|---|---|
| Модель | Yandex Station Max, `yandexstation_2`, YNDX-0008 (также YNDX-00052 / YNDX-00053) |
| Прошивка | `PPR1.180610.011.5000000921`, сборка 16.10.2026 |
| Ядро | 4.9.113 (Amlogic S905X2, Mali-G31) |
| Android | 9 (SDK 28), YaOS_X |
| Дата проверки | 14.12.2026 |

Ниже `<STATION_IP>` — адрес колонки в локальной сети. Все команды с пометкой
`root` выполняются в shell с uid=0 (через SSH или `su`).

---

## Содержание

1. [Коротко: что получится](#1-коротко-что-получится)
2. [Устройство и платформа](#2-устройство-и-платформа)
3. [Получение root](#3-получение-root)
4. [Постоянство root после перезагрузки](#4-постоянство-root-после-перезагрузки)
5. [Блокировка OTA](#5-блокировка-ota)
6. [Доступ: ADB и SSH](#6-доступ-adb-и-ssh)
7. [Управление экраном с ПК (scrcpy)](#7-управление-экраном-с-пк-scrcpy)
8. [Магазин приложений: почему висел и как починен](#8-магазин-приложений-почему-висел-и-как-починен)
9. [Скрытое приложение Gemini](#9-скрытое-приложение-gemini)
10. [Диагностика и восстановление](#10-диагностика-и-восстановление)
11. [Чек-лист после перезагрузки](#11-чек-лист-после-перезагрузки)
12. [Шпаргалка команд](#12-шпаргалка-команд)
13. [Безопасность и ограничения](#13-безопасность-и-ограничения)
14. [Лицензия и благодарности](#14-лицензия-и-благодарности)

---

## 1. Коротко: что получится

- **Root без заводского сброса и без даунгрейда.** GPU-эксплойт Mali
  (CVE-2022-36449) переключает SELinux в permissive и выдаёт root shell.
  Работает на `5000000921` и на заводской `20201111` (разные оффсеты).
- **Root переживает перезагрузку.** init-сервис в `/odm/etc/init/` запускает
  watchdog, который каждые 15 секунд возвращает permissive, поднимает ADB
  `:5555` и SSH `:2222`, чинит hosts и сетевые правила.
- **OTA заблокирован тремя слоями.** hosts, iptables/ip6tables по uid
  обновлятора, appops. Обновление не скачивается и не устанавливается.
- **Экран и управление с ПК.** scrcpy поверх ADB: мышь, клавиатура, звука нет
  (Android 9 не умеет audio forwarding).
- **Скрытое ИИ-приложение.** `com.station.gemini` без иконки в лаунчере:
  чат с Gemini, автоподбор рабочей модели, root-консоль по кнопке или
  префиксу `!`.
- **Магазин больше не висит.** Причина была не в самом магазине, а в
  DNS-подмене `quasar.yandex.net` на заглушку стенда lite-kit.

---

## 2. Устройство и платформа

Станция Макс — это Android TV (YaOS_X), а не Buildroot/quasar, как младшие
модели. Что важно для модификации:

- `ro.yndx.quasar.platform = yandexstation_2`, `ro.yndx.build.os = YaOS_X`;
- verified boot: vbmeta locked, device_state green — прямое изменение
  `system`/`boot` невозможно, нужен именно runtime-эксплойт;
- `/odm` — единственный раздел, который можно менять и который доживает до
  следующей прошивки (но **не** до OTA);
- `init` читает `*.rc` из `/odm/etc/init/` и запускает сервисы — это и есть
  точка входа для persistence;
- обновлятор `com.yandex.launcher.updaterapp` (uid 10034) — protected-
  приложение: `pm disable`/`pm suspend`/`am force-stop` системой запрещены.

Полезные свойства:

```bash
getprop ro.build.display.id        # PPR1.180610.011.5000000921
getprop ro.build.date              # Fri Oct 16 14:40:01 MSK 2026
getprop ro.build.fingerprint
getprop ro.yndx.build.os           # YaOS_X
getprop ro.yndx.quasar.platform    # yandexstation_2
```

---

## 3. Получение root

### 3.1. Шаг 1: включить ADB по сети

На Макс одного `config.system_config.adbd` недостаточно: ADB включает
`com.yandex.tv.services.platform`, читая ответ сервера на `/get_sync_info`.
Стенд [lite-kit](https://github.com/krevetkqqq/lite-kit) поднимает DNS+HTTPS
и отдаёт:

```json
{
  "adbd": { "remoteActivation": true },
  "com.yandex.tv.services.platform": { "adbEnabled": true }
}
```

После этого колонка открывает `:5555`, и появляется `adb shell` с
`uid=2000(shell)`, SELinux `Enforcing`.

> Важно: этот же стенд подменяет DNS. Если оставить его DNS-сервер в
> настройках станции, он продолжит отвечать на `quasar.yandex.net` своим
> адресом и сломает магазин (см. раздел 8). После включения ADB верните
> нормальный DNS.

### 3.2. Шаг 2: эксплойт Mali

Бинарь `permissive` собирается из
[qprots/station-max](https://github.com/qprots/station-max) (CVE-2022-36449,
несколько GPU-буферов + перезапись байта `selinux_enforcing`).

Оффсеты:

| Прошивка | Адрес |
|---|---|
| `5000000921` (наша) | `0x291352c` |
| заводская `20201111` | `0x2a5052c` |

Команды:

```bash
adb push permissive /data/local/tmp/permissive
adb shell chmod 755 /data/local/tmp/permissive
adb shell /data/local/tmp/permissive esc-flip 0x291352c 1 0   # Enforcing -> 0
adb shell /data/local/tmp/permissive esc-shell                # root shell
```

`esc-shell` даёт `uid=0`, полные capabilities, но домен `shell` — поэтому
`getenforce` показывает `Permissive` только пока watchdog повторяет
`esc-flip`. Сам по себе `esc-shell` после перезагрузки не выживает.

Проверка:

```bash
adb shell id            # uid=0(root) gid=0(root)
adb shell getenforce    # Permissive
```

Если эксплойт не сработал с первого раза — повторите: нестабильность
ожидаема, watchdog это переживает.

---

## 4. Постоянство root после перезагрузки

### 4.1. init-сервис

`/odm/etc/init/zz-root.rc`:

```
service enforce_wd /system/bin/sh /data/local/tmp/wd2.sh
    class late_start
    user root
    group root
    oneshot
    seclabel u:r:shell:s0

on property:sys.boot_completed=1
    start enforce_wd
```

Сервис стартует после `boot_completed`, когда `/data` уже смонтирован.

### 4.2. Watchdog `wd2.sh`

Что делает `/data/local/tmp/wd2.sh`:

1. **SELinux.** Читает `/sys/fs/selinux/enforce`; если `1` — повторяет
   `esc-flip` тем же оффсетом. Проверка каждые 15 секунд.
2. **ADB.** `setprop service.adb.tcp.port 5555`, перезапускает adbd при
   необходимости.
3. **Dropbear.** Поднимает `/odm/bin/dropbear` на `:2222`, готовит
   `/data/dropbear/etc` (passwd, shells) и bind-монтирует его в
   `/system/etc`, чтобы `getpwnam` работал.
4. **Ключи.** `chmod 700/600` на `.ssh`, при наличии
   `/data/local/tmp/gemini_authorized_key` добавляет строку в
   `authorized_keys`.
5. **hosts.** Пересоздаёт `/system/etc/hosts` c
   `0.0.0.0 updater.mobile.yandex.net` и bind-монтирует поверх.
6. **Сеть.** Возвращает `iptables`/`ip6tables` REJECT для uid 10034.
7. **appops.** `RUN_IN_BACKGROUND ignore` для обновлятора.

Лог: `/data/local/tmp/wd2.log` (chmod 666, чтобы читать без root).

### 4.3. Почему watchdog, а не просто `su`

Эксплойт перезаписывает байт в памяти ядра. Любой сброс SELinux в `1`
(например, `setenforce 1` от system_server или перезагрузка) отменяет
результат. Watchdog возвращает состояние и держит инфраструктуру (adb, ssh,
DNS/hosts, правила) в одном месте.

### 4.4. Проверка после ребута

```bash
adb connect <STATION_IP>:5555
adb -s <STATION_IP>:5555 shell id
adb -s <STATION_IP>:5555 shell getenforce
ssh -p 2222 -i id_station root@<STATION_IP> 'uptime; getprop init.svc.enforce_wd'
```

Ожидаемо: порты открываются через ~40–80 секунд, `uid=0`,
`Permissive`, `init.svc.enforce_wd = running`.

---

## 5. Блокировка OTA

### 5.1. Зачем

Прошивка новее `5000000921` меняет ядро. Оффсет `0x291352c` перестаёт
указывать на `selinux_enforcing` — root умирает. Плюс после 21.10.2026
Яндекс закрыл DNS-сценарий включения ADB, так что заново его не открыть.
Anti-rollback может запретить и откат. Вывод: обновляться нельзя.

### 5.2. Три слоя

**Слой 1 — hosts.**

```
127.0.0.1       localhost
::1             ip6-localhost
0.0.0.0         updater.mobile.yandex.net
```

Файл лежит в `/data/local/tmp/hosts`, bind-монтируется поверх
`/system/etc/hosts` при каждом boot.

**Слой 2 — iptables/ip6tables.**

```bash
iptables  -A OUTPUT -m owner --uid-owner 10034 -j REJECT
ip6tables -A OUTPUT -m owner --uid-owner 10034 -j REJECT
```

REJECT по uid, а не по домену: обновлятор не сможет скачать ничего, даже
если сменит хост. Глобальное правило «REJECT по строке
`updater.mobile.yandex.net` на 443» из ранних версий **удалено** — оно
проверяло каждый TLS-пакет на устройстве и заметно замедляло сеть.

**Слой 3 — appops.**

```bash
cmd appops set com.yandex.launcher.updaterapp RUN_IN_BACKGROUND ignore
```

Плюс force-stop обновлятора при загрузке.

### 5.3. Проверка

```bash
ping -c1 updater.mobile.yandex.net     # 127.0.0.1
iptables -L OUTPUT -n -v | grep 10034  # счётчик пакетов растёт
cmd appops get com.yandex.launcher.updaterapp RUN_IN_BACKGROUND
ps -A | grep updaterapp                # пусто
```

Счётчики `REJECT` на живой станции растут (обновлятор periodically
пытается достучаться) — это нормально и означает, что блок работает.

---

## 6. Доступ: ADB и SSH

### 6.1. ADB

```bash
adb connect <STATION_IP>:5555
adb -s <STATION_IP>:5555 shell
adb -s <STATION_IP>:5555 install -r app.apk
adb -s <STATION_IP>:5555 logcat -d | grep ...
```

### 6.2. SSH root

```bash
ssh -p 2222 -i id_station root@<STATION_IP>
```

Ключ — ed25519 без пароля. Публичная часть лежит в
`/data/dropbear/.ssh/authorized_keys`, приватная — только у вас
(`id_station`, в репозиторий не входит).

Полезные проверки:

```bash
ssh -p 2222 -i id_station root@<STATION_IP> 'id; getenforce; hostname'
ssh -p 2222 -i id_station root@<STATION_IP> 'cat /data/local/tmp/wd2.log'
```

### 6.3. Если SSH пропал, а ADB жив

```bash
adb shell "nohup sh /data/local/tmp/wd2.sh >/dev/null 2>&1 &"
```

Watchdog поднимет dropbear заново.

---

## 7. Управление экраном с ПК (scrcpy)

### 7.1. Установка

1. Скачайте Windows x64 сборку scrcpy:
   <https://github.com/Genymobile/scrcpy/releases>.
2. Распакуйте в `scrcpy/` рядом со скриптами (`scrcpy.exe`, `adb.exe`).
3. Запустите `station-control.vbs` (или ярлык «Yandex Station Max»).

Скрипт сам делает `adb connect`, будит экран (`KEYCODE_WAKEUP`) и открывает
окно без консоли. Диагностический вариант с логами —
`station-control-debug.cmd`.

### 7.2. Управление

| Действие | Как |
|---|---|
| Тап | ЛКМ |
| Свайп | ЛКМ + перетаскивание |
| Назад | ПКМ / `Alt+B` / `Backspace` |
| Домой | СКМ / `Alt+H` |
| Меню | `Alt+M` (если поддерживается) |
| DPAD | стрелки |
| OK | Enter |
| Громкость | `Alt+↑` / `Alt+↓` |
| Питание | `Alt+P` |
| Полный экран | `Alt+F` |
| Вставить текст с ПК | `Alt+Shift+V` |
| Синхронизировать буфер | `Alt+V` |
| Скриншот | `Alt+S` (в папку запуска) |

### 7.3. Ограничения

- **Звука нет.** Audio forwarding появился в Android 11; здесь 9. Звук идёт
  с самой колонки.
- **Задержка** 40–120 мс по Wi-Fi/Ethernet — норма для ТВ.
- При обрыве сети scrcpy переподключается сам (`--tcpip`), но окно может
  потемнеть на несколько секунд.

---

## 8. Магазин приложений: почему висел и как починен

### 8.1. Симптом

`com.yandex.devices.appstore` (системный, `/system/priv-app/YandexAppStore`,
3.369.x) открывается мгновенно, но каталог не грузится: бесконечные
skeleton-заглушки, пустые «Кинотеатры». Через ~40 секунд в logcat:

```
E AppStoreCatalogRepository: exception in getAppCatalog - Request failed
E AppStoreCatalogRepository: java.io.IOException: Request failed
E AppStoreCatalogRepository: Caused by: java.io.InterruptedIOException: timeout
E AppStoreCatalogRepository: Caused by: mg.e: Request rpc.alice.yandex.net/gproxy/get_app_catalog failed.
E AppStoreCatalogRepository: Caused by: java.io.IOException: Canceled
```

### 8.2. Кто на самом деле ходит в сеть

У процесса магазина (uid 10033) **нет сетевых сокетов**. Запрос каталога
выполняет системный `com.yandex.io.sdk` (uid 10039): магазин биндится к
`com.yandex.io.sdk/.iocom.IoSdkIoComHostService` и использует его
IoCom-транспорт. Поэтому `ss`/`/proc/net/tcp` по uid магазина пусты, а
виноват «чужой» процесс — это сильно путает диагностику.

Пока каталог висит, `io.sdk` держит ESTABLISHED-соединение к
`quasar.yandex.net` (213.180.193.230:443), но данные не идут: он использует
уже открытый мёртвый канал.

### 8.3. Корень зла: DNS-подмена

DNS-сервер, который станция получает по DHCP (`179.254.167.126`, PTR
`astral.infra.otomir23.me` — VPS стенда lite-kit), отвечает:

```
quasar.yandex.net.  A    179.254.167.126    # он сам, а не 213.180.193.230
quasar.yandex.net.  AAAA (пусто)
```

На этом IP порт 443 закрыт — TLS падает мгновенно. Стенд поднимался, чтобы
один раз включить ADB, но его DNS продолжает подменять `quasar.yandex.net`
и после этого. `io.sdk` кэширует мёртвый адрес, магазин ждёт каталог и
через ~40 секунд отдаёт `InterruptedIOException: timeout`.

Проверить с ПК:

```powershell
Resolve-DnsName quasar.yandex.net -Server 179.254.167.126 -Type A
# -> 179.254.167.126   (правильно: 213.180.193.230)
```

Проверить со станции:

```bash
ping -c1 quasar.yandex.net        # покажет 179.254.167.126, если подмена жива
```

### 8.4. Фикс

**Шаг 1. Вернуть нормальный DNS (сразу).** Android 9 `ndc` принимает
`<netid> <dns1> <dns2>` (без домена):

```bash
ndc resolver setnetdns 100 77.88.8.8 1.1.1.1
ndc resolver flushnet 100
ndc resolver flushdefaultif
ping -c1 quasar.yandex.net        # -> 213.180.193.230
```

`netid` Ethernet обычно `100` (`dumpsys connectivity` → `network{100}`).

**Шаг 2. Закрепить навсегда.** Один из вариантов:

- прописать DNS вручную в настройках станции (`77.88.8.8`, `1.1.1.1`);
- на роутере/DHCP-сервере перестать отдавать `179.254.167.126`;
- починить стенд, чтобы он отвечал на `quasar.yandex.net` настоящим адресом;
- либо hosts-пин (быстро, но привязан к IP Яндекса):

```bash
echo "213.180.193.230 quasar.yandex.net" >> /system/etc/hosts
```

**Шаг 3. Перезапустить магазин.** Пакет protected: `am force-stop`
игнорируется, `kill` из shell запрещён. Нужен root:

```bash
sh /data/local/tmp/store-fix.sh restart
sh /data/local/tmp/store-fix.sh status
```

`store-fix.sh` делает `kill -9` + `am start` (для режима `hard` ещё чистит
кэш). Ярлык для Windows — `store-restart.vbs`
(`STATION_IP`, `STATION_KEY`).

### 8.5. Как проверить

- `ping -c1 quasar.yandex.net` → `213.180.193.230`;
- магазин показывает каталог через несколько секунд, без 40-секундного
  таймаута;
- в logcat нет `getAppCatalog ... timeout`.

### 8.6. Хронология диагностики (чтобы не повторять)

1. 40-секундный таймаут стабильно воспроизводился после `kill -9` магазина.
2. Перезапуск `io.sdk` сам по себе не помогал — DNS-ответ не менялся.
3. `tcpdump` на станции: после старта магазина резолвится
   `egress.yandex.net`, затем `quasar.yandex.net`, но TCP к настоящему IP
   нет — io.sdk использует старый мёртвый канал.
4. `curl` со станции с `--resolve quasar.yandex.net:443:213.180.193.230`
   работал (TLS 0.11 с), с адресом из DNS — падал мгновенно.
5. После смены DNS через `ndc` каталог начал грузиться.

---

## 9. Скрытое приложение Gemini

### 9.1. Что это

Нативное Android-приложение `com.station.gemini`, minSdk 28, без AndroidX,
~25 КБ. Тёмный ТВ-интерфейс, чат с Gemini на русском, автоподбор модели и
root-консоль. В лаунчере иконки нет.

### 9.2. Скрытность

В манифесте у activity нет `MAIN/LAUNCHER`:

```bash
adb shell cmd package resolve-activity --brief \
  -a android.intent.action.MAIN \
  -c android.intent.category.LAUNCHER com.station.gemini
# No activity found
```

Запуск — только явным intent'ом:

```bash
adb shell am start -n com.station.gemini/.MainActivity
adb shell am start -n com.station.gemini/.MainActivity --es prompt "вопрос"
```

На Windows: `gemini-station.vbs` поднимает ADB/scrcpy (если окна нет) и
открывает приложение; ярлык создаёт `make-gemini-shortcut.ps1`.

### 9.3. Автоподбор модели

1. `GET /v1beta/models` — список доступных ключу моделей.
2. Сортировка по свежести: Gemini 4 (`neon` → `hydrogen` → `carbon` →
   `argon`) → 3.8 → 3.7 → 3.6 → 3.5 → 3.1, стабильные раньше `preview`.
3. Проверка каждого кандидата реальным `generateContent` с непустым ответом.
4. Первая рабочая модель кэшируется в `SharedPreferences` (`model_v2`).
5. При 404/429/5xx кэш сбрасывается и поиск повторяется.

На момент проверки: `gemini-4-hydrogen` — рабочая; `4-neon` и `4-carbon` —
429 по квоте; `4-argon` — 404. Модели 4-й серии думают долго, таймаут
запроса — 180 с.

### 9.4. Root-консоль

- Кнопка **ROOT** справа сверху — диалог ввода команды и вывода.
- Или сообщение в чате с `!` в начале: `!id; getenforce; uptime`.

Механика: приложение кладёт ed25519-ключ (`SSH_KEY_B64`, base64) в
`files/id_gemini.db` и вызывает:

```bash
/odm/bin/dropbearmulti dbclient -y -i <key> -p 2222 root@127.0.0.1 <cmd>
```

Публичная часть должна быть в `/data/dropbear/.ssh/authorized_keys`.
Watchdog добавляет её из `/data/local/tmp/gemini_authorized_key` при каждом
boot — ключ переживает перезагрузку и пересоздание `/data/dropbear`.
Служебные предупреждения `dbclient` отфильтровываются.

### 9.5. Сборка

Нужны JDK 17 и Android SDK (platform 28, build-tools 34.0.0). Путь — в
`STATION_TOOLS` или `tools/` рядом с репозиторием.

```powershell
$env:STATION_TOOLS = "C:\station-max\tools"
powershell -NoProfile -ExecutionPolicy Bypass -File .\gemini-app\build.ps1
```

Этапы: aapt2 link → javac → d8 → zipalign → apksigner. В конце —
`APK ready: ...`. Подпись: `gemini-app/gemini.keystore`, пароль из
`GEMINI_KS_PASS` (по умолчанию `gemini123` — поменяйте).

### 9.6. Ключи

**Gemini API** — `API_KEY` в `MainActivity.java`, выдаётся на
<https://aistudio.google.com/apikey>. Ключ попадает в APK.

**Root-ключ** — сгенерируйте свою пару на станции:

```sh
/odm/bin/dropbearmulti dropbearkey -t ed25519 -f /data/local/tmp/id_gemini.db
/odm/bin/dropbearmulti dropbearkey -y -f /data/local/tmp/id_gemini.db \
  | grep '^ssh-ed25519' > /data/local/tmp/gemini_authorized_key
base64 -w0 /data/local/tmp/id_gemini.db
```

Последняя строка — `SSH_KEY_B64`. Публичную часть положите на станцию,
watchdog сам добавит её в `authorized_keys`. Пересоберите и установите:

```bash
adb install -r gemini-app/gemini.apk
```

### 9.7. Безопасность

APK содержит приватный ключ с root-доступом. Любой, у кого есть APK и
доступ в LAN, получает root. Не раздавайте APK. При утечке удалите строку
ключа из `authorized_keys` и `gemini_authorized_key`, пересоберите с новой
парой.

---

## 10. Диагностика и восстановление

### 10.1. Watchdog не запустился

```bash
adb shell "cat /data/local/tmp/wd2.log"
adb shell "getprop init.svc.enforce_wd"
adb shell "ps -A | grep wd2"
```

Если пусто:

```bash
adb shell "nohup sh /data/local/tmp/wd2.sh >/dev/null 2>&1 &"
```

### 10.2. SELinux снова Enforcing

```bash
adb shell getenforce
adb shell /data/local/tmp/permissive esc-flip 0x291352c 1 0
adb shell getenforce
```

Если не помогает — проверьте, что прошивка всё ещё `5000000921`
(`getprop ro.build.display.id`). Другое ядро = другой оффсет.

### 10.3. ADB offline / не подключается

```bash
adb disconnect
adb connect <STATION_IP>:5555
```

Если порт закрыт:

```bash
ssh ... 'setprop service.adb.tcp.port 5555; stop adbd; start adbd'
```

### 10.4. Магазин завис

См. раздел 8: сначала DNS, потом `store-fix.sh restart`. Не пытайтесь
`am force-stop` — пакет protected.

### 10.5. Gemini не отвечает

- Проверьте статус-строку: какая модель выбрана.
- `adb logcat -d | grep -iE 'gemini|AndroidRuntime'`.
- Если 404/429/5xx — приложение переищет само; можно форсировать, очистив
  данные: `adb shell pm clear com.station.gemini` (сбросит и чат).
- Проверьте доступ станции к `generativelanguage.googleapis.com`.

### 10.6. Полный откат

```bash
rm /odm/etc/init/zz-root.rc
rm /data/local/tmp/wd2.sh
reboot
```

При желании вернуть `enforce=1`:
`echo 1 > /sys/fs/selinux/enforce` (если позволяет контекст).

Factory reset удалит приложение и ключи, но вернёт заводскую прошивку —
root придётся получать заново.

---

## 11. Чек-лист после перезагрузки

- [ ] `adb connect <STATION_IP>:5555` проходит
- [ ] `ssh -p 2222 ... 'id'` → `uid=0(root)`
- [ ] `getenforce` → `Permissive`
- [ ] `getprop init.svc.enforce_wd` → `running`
- [ ] `iptables -L OUTPUT -n -v | grep 10034` — правило на месте
- [ ] `ping -c1 updater.mobile.yandex.net` → `127.0.0.1`
- [ ] `cmd appops get com.yandex.launcher.updaterapp RUN_IN_BACKGROUND` → `ignore`
- [ ] `ping -c1 quasar.yandex.net` → `213.180.193.230`
- [ ] магазин грузит каталог
- [ ] `am start -n com.station.gemini/.MainActivity` открывает чат
- [ ] `scrcpy` показывает экран

---

## 12. Шпаргалка команд

```bash
# доступ
adb connect <STATION_IP>:5555
adb -s <STATION_IP>:5555 shell
ssh -p 2222 -i id_station root@<STATION_IP>

# root
/data/local/tmp/permissive esc-flip 0x291352c 1 0
/data/local/tmp/permissive esc-shell
getenforce; id

# watchdog
sh /data/local/tmp/wd2.sh
cat /data/local/tmp/wd2.log
getprop init.svc.enforce_wd

# OTA
ping -c1 updater.mobile.yandex.net
iptables -L OUTPUT -n -v | grep 10034
cmd appops get com.yandex.launcher.updaterapp RUN_IN_BACKGROUND

# DNS / магазин
ndc resolver setnetdns 100 77.88.8.8 1.1.1.1
ndc resolver flushnet 100
ping -c1 quasar.yandex.net
sh /data/local/tmp/store-fix.sh restart
sh /data/local/tmp/store-fix.sh status

# Gemini
adb shell am start -n com.station.gemini/.MainActivity --es prompt "привет"
adb shell cmd package resolve-activity --brief \
  -a android.intent.action.MAIN \
  -c android.intent.category.LAUNCHER com.station.gemini

# scrcpy
scrcpy --tcpip=<STATION_IP>:5555 --no-audio --stay-awake --max-fps 30
```

---

## 13. Безопасность и ограничения

- **Только своё устройство и своя сеть.** Root-доступ и модификация
  прошивки нарушают гарантию и могут превратить колонку в кирпич.
- **Не обновляйте прошивку.** OTA убивает root; anti-rollback может
  запретить откат.
- **Ключи.** Приватный SSH-ключ и API-ключ Gemini в APK — не публикуйте
  собранный APK и не коммитьте `id_station`, `gemini.keystore`,
  `gemini-app/gemini.apk`.
- **Стенд lite-kit.** После включения ADB уберите его DNS из настроек
  станции, иначе он ломает `quasar.yandex.net` и магазин.
- **SELinux permissive** снижает защиту устройства. Это осознанный
  компромисс ради root.
- **Проект не связан с Яндексом и Google.** Торговые марки принадлежат
  владельцам.

---

## 14. Лицензия и благодарности

MIT — см. `LICENSE` и `NOTICE.md`.

- [qprots/station-max](https://github.com/qprots/station-max) — эксплойт
  Mali и база знаний по Station Max;
- [krevetkqqq/lite-kit](https://github.com/krevetkqqq/lite-kit) — включение
  ADB через подмену DNS;
- [Genymobile/scrcpy](https://github.com/Genymobile/scrcpy) — экран и
  управление;
- [mkj/dropbear](https://github.com/mkj/dropbear) — SSH на станции;
- [librespot](https://github.com/librespot-org/librespot),
  [shairport-sync](https://github.com/mikebrady/shairport-sync),
  [nqptp](https://github.com/mikebrady/nqptp),
  [SmartTube](https://github.com/yuliskov/SmartTube) — медиа-часть проекта.

---

*Версия документа: 1.0 · 14.12.2026 · прошивка 5000000921*
