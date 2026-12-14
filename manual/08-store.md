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
