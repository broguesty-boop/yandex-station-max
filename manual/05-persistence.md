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
