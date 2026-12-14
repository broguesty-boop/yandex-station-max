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
