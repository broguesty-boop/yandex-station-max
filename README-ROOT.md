# Yandex Station Max — root, persistence, OTA block

Проверено на Yandex Station Max `yandexstation_2` (YNDX-0008), прошивка
`PPR1.180610.011.5000000921` (16.10.2026, kernel 4.9.113), Android 9 (SDK 28),
SoC Amlogic S905X2 / Mali-G31. Ниже `<STATION_IP>` — адрес колонки в LAN.

> Это последняя публичная сборка, для которой известен рабочий оффсет
> `selinux_enforcing`. Более новые OTA меняют ядро, старый оффсет перестаёт
> работать — поэтому OTA и заблокирован.

## Как получен root

1. ADB по сети включён через подмену DNS: локальный стенд
   [lite-kit](https://github.com/krevetkqqq/lite-kit) отвечает на
   `/get_sync_info` с `adbd.remoteActivation=true` и
   `com.yandex.tv.services.platform.adbEnabled=true`, после чего колонка
   открывает `:5555`.
2. GPU-эксплойт Mali (CVE-2022-36449), бинарь `permissive` из
   [qprots/station-max](https://github.com/qprots/station-max):
   - `permissive esc-flip 0x291352c 1 0` — SELinux `enforce` → `0`;
   - `permissive esc-shell` — root shell (uid=0, полные capabilities,
     домен `shell`, поэтому `getenforce` остаётся `Permissive` только пока
     watchdog вовремя повторяет `esc-flip`).

## Что установлено на станции

- `/odm/etc/init/zz-root.rc` — init-сервис `enforce_wd`, стартует на
  `boot_completed` и запускает watchdog.
- `/data/local/tmp/wd2.sh` — watchdog:
  - держит SELinux permissive (повторяет `esc-flip` каждые 15 с);
  - поднимает ADB TCP 5555 и dropbear на 2222;
  - bind-монтирует `/data/dropbear/etc` → `/system/etc` (passwd/shells);
  - пересоздаёт `/system/etc/hosts` с блокировкой OTA;
  - возвращает правила iptables/ip6tables и appops;
  - при наличии `/data/local/tmp/gemini_authorized_key` добавляет этот ключ
    в `authorized_keys` (ключ root-консоли Gemini-приложения).
- `/odm/bin/dropbearmulti`, `/odm/bin/dropbear` (symlink), ключи в
  `/data/dropbear`.
- `/data/local/tmp/permissive` — эксплойт (chmod 755).
- `/data/local/tmp/passwd`, `/data/local/tmp/shells` — база для dropbear.

## Доступ

ADB:

```bash
adb connect <STATION_IP>:5555
adb -s <STATION_IP>:5555 shell
```

SSH root (порт 2222, ключ без пароля):

```bash
ssh -p 2222 -i /path/to/id_station root@<STATION_IP>
```

Публичный ключ станции лежит рядом с приватным (`id_station.pub`).

## Проверено

- После перезагрузки SSH доступен через ~60–80 с, `id` = `uid=0(root)`,
  `getenforce` = `Permissive`, ADB 5555 работает.
- Интернет станции не сломан.

## Блокировка OTA

Обновлятор: `com.yandex.launcher.updaterapp` (uid 10034,
`/system/priv-app/YandexUpdater`), качает с
`https://updater.mobile.yandex.net`. Пакет protected: `pm disable` и
`pm suspend` система запрещает, поэтому блокировка сделана слоями (все
переживают перезагрузку, их перевзводит `wd2.sh`):

1. **hosts** (bind поверх `/system/etc/hosts`):
   `0.0.0.0 updater.mobile.yandex.net`.
2. **iptables/ip6tables**: `REJECT` всего исходящего для uid 10034.
   Глобальное правило «REJECT по SNI на 443» из ранних версий удалено: оно
   проверяло каждый TLS-пакет на устройстве и заметно тормозило сеть.
3. **appops**: `RUN_IN_BACKGROUND ignore` + force-stop обновлятора при
   загрузке.

Проверено после ребута: `ping updater.mobile.yandex.net` → `127.0.0.1`,
правила на месте, appops `ignore`, процесс обновлятора не запущен,
`quasar.yandex.net` и остальной интернет работают.

Дополнительно можно заблокировать OTA-домены на роутере — но и без этого
загрузка обновления невозможна.

## Магазин приложений (`com.yandex.devices.appstore`)

Системный магазин открывался, но каталог висел на skeleton-заглушках ~40 с
и падал в `InterruptedIOException: timeout`. Причина — DNS-подмена
`quasar.yandex.net` стендом lite-kit (он отвечал своим IP вместо
`213.180.193.230`), через который `io.sdk` держит транспорт магазина.

Фикс: нормальный DNS (`ndc resolver setnetdns 100 77.88.8.8 1.1.1.1`) плюс
постоянный пин в `/data/local/tmp/hosts`:

```
213.180.193.230 quasar.yandex.net
```

Watchdog пересоздаёт hosts при boot, так что фикс переживает перезагрузку.
Полный разбор и проверка — [`docs/STORE-FIX.md`](docs/STORE-FIX.md),
перезапуск магазина — `store-restart.vbs` или
`sh /data/local/tmp/store-fix.sh restart`.

## Удалённое управление экраном (как VNC)

- scrcpy 5.1 (Windows x64) кладётся в `scrcpy/` рядом со скриптами
  (в репозиторий бинарники не входят, см. `tools/README.md`).
- Ярлык на рабочем столе «Yandex Station Max» → `station-control.vbs`:
  `adb connect`, будит экран и открывает окно scrcpy без консоли.
- Диагностический запуск с логами: `station-control-debug.cmd`.
- Управление: мышь = тапы/свайпы, ПКМ = Назад, СКМ = Домой, стрелки = DPAD,
  Enter = OK; `Alt+H/B/F/P` = Home/Back/полный экран/питание;
  `Alt+Shift+V` — вставить текст с ПК, `Alt+V` — синхронизация буфера.
- Звука нет: audio forwarding появился только в Android 11, здесь 9 — звук
  идёт с ТВ.
- Нужен только LAN до `<STATION_IP>:5555` (ADB держит watchdog); при обрыве
  scrcpy переподключается сам (`--tcpip`).

## Gemini на станции (скрытое приложение)

Подробности — в [`docs/GEMINI-APP.md`](../docs/GEMINI-APP.md). Кратко:

- пакет `com.station.gemini`, minSdk 28, ~25 КБ, без AndroidX;
- в манифесте нет `MAIN/LAUNCHER`, поэтому в лаунчере станции иконки нет
  (`cmd package resolve-activity -a android.intent.action.MAIN -c
  android.intent.category.LAUNCHER com.station.gemini` → `No activity found`);
- запуск с ПК: `adb shell am start -n com.station.gemini/.MainActivity
  --es prompt "вопрос"` или ярлык «Gemini Station»;
- модель подбирается в рантайме: список `/v1beta/models`, сортировка по
  свежести (Gemini 4 → 3.8 → 3.7 → 3.6 → 3.5 → 3.1), проверка реальным
  запросом с непустым ответом, кэш в `SharedPreferences` (`model_v2`),
  переискивание при 404/429/5xx;
- root-консоль: кнопка «ROOT» или сообщение с `!` в начале; команда уходит
  в локальный dropbear `127.0.0.1:2222` через `/odm/bin/dropbearmulti
  dbclient`.

## Важно

- OTA-обновление прошивки перезапишет `/odm` и убьёт root. Не давать станции
  обновляться: блокировка выше это закрывает.
- Эксплойт иногда срабатывает со второй попытки (watchdog это переживает).
- Если пропал SSH, но жив ADB:
  `adb shell "nohup sh /data/local/tmp/wd2.sh >/dev/null 2>&1 &"`.
- Полный откат: удалить `/odm/etc/init/zz-root.rc`, `/data/local/tmp/wd2.sh`,
  перезагрузить; при желании вернуть `enforce=1`
  (`echo 1 > /sys/fs/selinux/enforce`, если позволяет контекст).
