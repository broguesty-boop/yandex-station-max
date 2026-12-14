# Магазин приложений висит на скелетонах — разбор и фикс

Симптом: `com.yandex.devices.appstore` (Яндекс.Магазин на ТВ, системный
`/system/priv-app/YandexAppStore`, ~3.369.x) открывается мгновенно, но
каталог не грузится: бесконечные skeleton-заглушки, «Кинотеатры» пустые.
Через ~40 секунд в logcat:

```
E AppStoreCatalogRepository: exception in getAppCatalog - Request failed
E AppStoreCatalogRepository: java.io.IOException: Request failed
E AppStoreCatalogRepository: Caused by: java.io.InterruptedIOException: timeout
E AppStoreCatalogRepository: Caused by: mg.e: Request rpc.alice.yandex.net/gproxy/get_app_catalog failed.
E AppStoreCatalogRepository: Caused by: java.io.IOException: Canceled
```

## Что выяснилось

1. У процесса магазина (uid 10033) **вообще нет сетевых сокетов**. Запрос
   каталога выполняет системный `com.yandex.io.sdk` (uid 10039): магазин
   биндится к `com.yandex.io.sdk/.iocom.IoSdkIoComHostService` и ходит в сеть
   через него. Поэтому `iptables -L -v` и `ss` по uid магазина ничего не
   показывают, а виноват «чужой» процесс.
2. Пока каталог висит, `io.sdk` держит ESTABLISHED-соединение к
   `quasar.yandex.net` (213.180.193.230:443), но данные туда не идут.
3. `tcpdump` на станции показал: после старта магазина станция резолвит
   `egress.yandex.net`, затем **`quasar.yandex.net`**, но TCP-соединения к
   настоящему IP нет — io.sdk использует уже открытый (мёртвый) канал и
   упирается в таймаут.

## Корень проблемы: DNS-подмена `quasar.yandex.net`

DNS-сервер, который станция получает по DHCP (в нашем случае
`179.254.167.126`, PTR `astral.infra.otomir23.me` — VPS стенда lite-kit),
отвечает:

```
quasar.yandex.net.  A  179.254.167.126     # он сам, а не 213.180.193.230
quasar.yandex.net.  AAAA  (пусто)
```

На этом IP порт 443 закрыт — TLS-соединение падает мгновенно. Стенд lite-kit
поднимался, чтобы один раз включить ADB (`/get_sync_info`), но его DNS
продолжает подменять `quasar.yandex.net` и после этого. `io.sdk` кэширует
«мёртвый» адрес, магазин ждёт ответа каталога и через ~40 с отдаёт
`InterruptedIOException: timeout`.

Проверить то же с ПК:

```powershell
Resolve-DnsName quasar.yandex.net -Server 179.254.167.126 -Type A
# -> 179.254.167.126  (должно быть 213.180.193.230)
```

К OTA-блоку отношения не имеет: правило uid 10034 магазин не трогает.
Единственный побочный эффект — глобальное правило
`iptables ... --string "updater.mobile.yandex.net"` из ранних версий
проверяло каждый TLS-пакет на устройстве; его стоит убрать (см. `wd2.sh`),
оставив REJECT по uid.

## Фикс

### 1. Вернуть нормальный DNS (сразу)

На Android 9 синтаксис `ndc` такой: `<netid> <dns1> <dns2>` (без домена).

```sh
# как root на станции
ndc resolver setnetdns 100 77.88.8.8 1.1.1.1
ndc resolver flushnet 100
ndc resolver flushdefaultif
ping -c1 quasar.yandex.net          # -> 213.180.193.230
```

`netid` интерфейса можно посмотреть в `dumpsys connectivity` (`network{100}`
у Ethernet).

### 2. Закрепить навсегда

На станции это уже сделано: пин лежит в `/data/local/tmp/hosts` (этот файл
bind-монтируется поверх `/system/etc/hosts`):

```
213.180.193.230 quasar.yandex.net
```

Watchdog `wd2.sh` пересоздаёт hosts с этой строкой при каждом boot, поэтому
после перезагрузки подмена снова не действует. Если добавляете вручную —
правьте именно `/data/local/tmp/hosts` (или тот файл, который смонтирован
поверх `/system/etc/hosts`), иначе запись потеряется.

Проверка:

```sh
grep quasar /system/etc/hosts        # -> 213.180.193.230 quasar.yandex.net
ping -c1 quasar.yandex.net          # -> 213.180.193.230
```

Минус пина: он привязан к текущему IP Яндекса. Если `quasar.yandex.net`
когда-нибудь переедет, строку нужно обновить — правильный вариант ниже.

Вариант B (правильный) — убрать подмену на том, кто выдаёт DNS:
- в настройках станции прописать DNS вручную (`77.88.8.8`, `1.1.1.1`);
- либо на роутере/DHCP-сервере перестать отдавать `179.254.167.126`;
- либо починить стенд, чтобы он отвечал на `quasar.yandex.net` настоящим
  адресом (а не собой).

Пока подмена жива, она ломает не только магазин: любой новый резолв
`quasar.yandex.net` (включая повторную попытку root через lite-kit) уходит
на закрытый порт.

### 3. Перезапустить магазин

Магазин — protected-пакет: `am force-stop` игнорируется, а `kill` из shell
запрещён. Нужен root (dropbear на 2222):

```sh
sh /data/local/tmp/store-fix.sh restart   # kill -9 + am start
sh /data/local/tmp/store-fix.sh status
```

Скрипт лежит в `device/store-fix.sh`, ярлык для Windows —
`store-restart.vbs` (`STATION_IP`, `STATION_KEY`).

## Как проверить, что починилось

- `ping -c1 quasar.yandex.net` → `213.180.193.230`;
- магазин показывает каталог через несколько секунд после старта, без
  сорокасекундного таймаута;
- в logcat нет `getAppCatalog ... timeout`.

## Хронология (чтобы не повторять)

- 40-секундный таймаут стабильно воспроизводился после `kill -9` магазина;
- перезапуск `io.sdk` сам по себе не помогал — DNS-ответ не менялся;
- `curl` со станции с `--resolve quasar.yandex.net:443:213.180.193.230`
  работал (TLS 0.11 с), а с адресом из DNS — падал мгновенно;
- после смены DNS через `ndc` каталог начал грузиться.
