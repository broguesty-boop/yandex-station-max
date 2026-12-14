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
