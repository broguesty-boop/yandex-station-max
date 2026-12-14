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
