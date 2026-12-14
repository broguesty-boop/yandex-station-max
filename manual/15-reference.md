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
