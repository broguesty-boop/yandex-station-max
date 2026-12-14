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
