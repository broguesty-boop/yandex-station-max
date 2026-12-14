## 13. Восстановление: 12 Playbook’ов

Каждый playbook — симптом → причина → действия → проверка. Не выполняйте
«красные» шаги без чтения главы 1.

---

### Playbook 1. Станция не грузится (bootloop)

**Симптом:** логотип/чёрный экран, цикл ребутов, ADB/SSH не поднимаются.

**Причины:** неудачный эксплойт (запись в ядро), повреждённый `/odm` rc,
нехватка места, сбой eMMC.

**Действия:**

1. Отключите питание на 30 с, включите. Иногда одного цикла хватает.
2. Проверьте, появляется ли ADB хотя бы на секунды:

   ```bash
   while true; do adb devices; sleep 1; done
   ```

3. Если ADB есть — `adb shell getprop ro.build.display.id`, `dmesg`,
   `logcat -b crash`.
4. Если ADB нет — recovery: зажмите кнопку/питание по инструкции
   производителя (обычно удерживать при включении). В recovery сделайте
   wipe cache (не data), попробуйте reboot.
5. Если не помогает — перепрошивка официальным образом (потеря данных и
   root). Это крайний случай.

**Проверка:** `getprop sys.boot_completed=1`, экран домашний, ADB/SSH.

**Профилактика:** не писать в `/system`, проверять `sh -n` перед
установкой rc, держать резервную копию `/odm`.

---

### Playbook 2. Пропал SSH (2222), ADB жив

**Симптом:** `ssh: connect to host ... port 2222: Connection refused`.

**Причины:** Dropbear не стартовал, упал, права, host key, bind
`/system/etc`.

**Действия:**

```bash
adb -s <STATION_IP>:5555 shell \
  'nohup sh /data/local/tmp/wd2.sh >/dev/null 2>&1 &'
sleep 5
adb -s <STATION_IP>:5555 shell 'pidof dropbear; cat /data/local/tmp/dropbear.out'
```

Если пусто:

```bash
adb shell 'mount | grep " /system/etc "; \
  ls -ld /data/dropbear /data/dropbear/.ssh /data/dropbear/etc; \
  /odm/bin/dropbear -F -E -p 2222 \
    -r /data/dropbear/dropbear_ed25519_host_key \
    -r /data/dropbear/dropbear_rsa_host_key'
```

Права:

```sh
chmod 755 /data/dropbear /data/dropbear/etc
find /data/dropbear/etc -type d -exec chmod 755 {} +
chmod 700 /data/dropbear/.ssh
chmod 600 /data/dropbear/.ssh/authorized_keys
```

**Проверка:** `ssh -p 2222 ... 'id'`.

---

### Playbook 3. ADB 5555 не подключается

**Симптом:** `cannot connect ... 10061`, `Connection refused`, `offline`.

**Действия:**

1. `adb kill-server; adb start-server; adb connect <IP>:5555`.
2. Пинг: `ping <IP>`.
3. Порт: `nc -vz <IP> 5555` (Windows: `Test-NetConnection`).
4. Если порт закрыт, а SSH есть:

   ```sh
   setprop service.adb.tcp.port 5555
   stop adbd; start adbd
   getprop init.svc.adbd
   ```

5. Если SSH нет, но экран есть — включите отладку через настройки
   (может быть скрыто) или повторите lite-kit (глава 3).
6. `offline`: `adb disconnect <IP>:5555`, переподключение; на станции
   `adb kill-server` нет, но можно `stop adbd; start adbd`.

**Проверка:** `adb devices` = `device`.

---

### Playbook 4. Серый или чёрный экран в SmartTube/Zona

**Симптом:** приложение открывается, UI не рисуется, звук может быть.

**Причина:** снят `+x` с каталогов `/data/dropbear/etc` — zygote не читает
SELinux-контексты, приложение падает в домен `zygote`, SurfaceFlinger
отказывает в слоях.

**Действия:**

```sh
chmod 755 /data/dropbear /data/dropbear/etc
find /data/dropbear/etc -type d -exec chmod 755 {} +
find /data/dropbear/etc -type f -exec chmod 644 {} +
am force-stop com.teamsmart.videomanager.tv
am force-stop mobi.zona
```

**Проверка:** приложения рисуют UI. Если нет — `logcat` на `avc: denied` и
`SurfaceFlinger`.

---

### Playbook 5. Settings падает на «Разрешениях»

**Причина:** та же, что Playbook 4: libc не может прочитать
`/system/etc/passwd`/группы после bind.

**Действия:** как в Playbook 4. Дополнительно:

```sh
mount | grep ' /system/etc '
cat /system/etc/passwd
ls -ld /system/etc
```

Если bind не смонтирован — `mount --bind /data/dropbear/etc /system/etc`.
Если файла `passwd` нет — создайте/скопируйте из `/data/local/tmp/passwd`.

**Проверка:** Settings → Apps → Permissions открывается без падения.

---

### Playbook 6. SELinux снова Enforcing

**Симптом:** `getenforce` = `Enforcing`, root-команды отказывают.

**Действия:**

```sh
/data/local/tmp/permissive esc-flip 0x291352c 1 0
cat /sys/fs/selinux/enforce
```

Если не помогло — повторить 5 раз (глава 4). Если после ребута не
поднимается watchdog:

```sh
adb shell 'nohup sh /data/local/tmp/wd2.sh >/dev/null 2>&1 &'
```

Проверьте `getprop ro.build.display.id` — если прошивка изменилась,
оффсет другой.

**Проверка:** `Permissive`, `id` root.

---

### Playbook 7. Watchdog не запускается

**Симптом:** `getprop init.svc.enforce_wd` = `stopped`/пусто, `wd2.log` не
обновляется.

**Действия:**

1. Проверить rc:

   ```sh
   ls -lZ /odm/etc/init/zz-root.rc
   cat /odm/etc/init/zz-root.rc
   ```

2. Проверить синтаксис/контекст: `u:object_r:vendor_configs_file:s0`.
3. `start enforce_wd`; `dmesg | grep init`.
4. Запустить вручную:

   ```sh
   sh /data/local/tmp/wd2.sh &
   ```

5. Проверить CRLF: `file /data/local/tmp/wd2.sh`; при необходимости
   `sed -i 's/\r$//'`.

**Проверка:** `running`, лог растёт.

---

### Playbook 8. Магазин висит на skeleton’ах

**Причина:** DNS-подмена `quasar.yandex.net` (глава 8).

**Действия:**

```sh
ping -c1 quasar.yandex.net      # должен быть 213.180.193.230
cat /system/etc/hosts | grep quasar
# если нет — добавить пин и перезапустить магазин
H=/data/local/tmp/hosts
grep -q quasar $H || echo '213.180.193.230 quasar.yandex.net' >> $H
mount --bind $H /system/etc/hosts
sh /data/local/tmp/store-fix.sh restart
```

Если пинг правильный, а таймаут остался — проверить `curl` к endpoint,
`logcat`, `io.sdk`.

**Проверка:** каталог на экране, нет `getAppCatalog timeout`.

---

### Playbook 9. Gemini не отвечает

**Симптом:** «ошибка», пустой ответ, вечная загрузка.

**Действия:**

1. `logcat`:

   ```bash
   adb logcat -d | grep -iE 'gemini|AndroidRuntime|timeout|HTTP'
   ```

2. Проверить сеть и время.
3. Проверить ключ: не `YOUR_GEMINI_API_KEY`, не отозван, лимиты.
4. Очистить кэш модели:

   ```bash
   adb shell pm clear com.station.gemini
   ```

   (удалит и чат).
5. Переустановить APK с новым ключом.
6. Если 429 — подождать/сменить модель/ключ.

**Проверка:** ответ приходит, модель в статусе не `none`.

---

### Playbook 10. Root-консоль Gemini не работает

**Симптом:** `!id` возвращает ошибку/пусто.

**Действия:**

1. Проверить Dropbear:

   ```sh
   adb shell 'pidof dropbear; netstat -ltnp | grep 2222'
   ```

2. Проверить ключ:

   ```sh
   adb shell 'cat /data/dropbear/.ssh/authorized_keys'
   ```

   Публичная часть должна совпадать с `SSH_KEY_B64` в APK.

3. Проверить, что `SSH_KEY_B64` — base64 **приватного** ключа Dropbear
   (`id_gemini.db`), а не публичного.
4. Проверить, что `/data/local/tmp/gemini_authorized_key` существует и
   watchdog его добавил.
5. Перезапустить Dropbear и приложение.

**Проверка:** `dbclient -y -i ... -p 2222 root@127.0.0.1 id` → `uid=0`.

---

### Playbook 11. OTA всё-таки скачался

**Симптом:** в `/data/ota_package`/`/cache/ota` ZIP, в
`/cache/recovery/command` — `--update_package`.

**Действия:**

```sh
rm -rf /data/ota_package /cache/ota
rm -f /cache/recovery/command
iptables -S OUTPUT | grep 10034
ip6tables -S OUTPUT | grep 10034
cmd appops get com.yandex.launcher.updaterapp RUN_IN_BACKGROUND
ps -A | grep updaterapp
```

Не перезагружайтесь, пока не удалили пакет/команду. После — reboot и
проверка root/SSH/магазина.

**Проверка:** `ro.build.display.id` не изменился.

---

### Playbook 12. После сброса/потери ключей нет доступа

**Симптом:** SSH `Permission denied`, ADB `unauthorized`, ключ утерян.

**Действия:**

1. ADB: удалить старый ключ на ПК, `adb kill-server`, подключиться,
   подтвердить диалог на станции.
2. SSH: если ADB есть, положить новый публичный ключ:

   ```sh
   adb shell 'mkdir -p /data/dropbear/.ssh; \
     echo "ssh-ed25519 ..." >> /data/dropbear/.ssh/authorized_keys; \
     chmod 700 /data/dropbear/.ssh; \
     chmod 600 /data/dropbear/.ssh/authorized_keys'
   ```

3. Если root потерян после OTA/reset — нужен новый ADB + эксплойт
   (глава 3–4), оффсет под новую прошивку.

**Проверка:** `ssh` и `adb` работают, `id` root.

---

### 13.1. Аварийная карта

| Есть доступ | Нет SSH | Нет ADB | Нет обоих |
|---|---|---|---|
| ADB | Playbook 2 | — | экран/recovery |
| SSH | Playbook 3 | Playbook 12 | экран/recovery |
| Только экран | lite-kit (гл. 3) | lite-kit | recovery |

### 13.2. Что не делать

- Не `wipe data` «на всякий случай»: потеряете ключи и приложение.
- Не форматировать `/odm` без копии rc/бинарников.
- Не отключать watchdog «пока тестирую» на ночь.
- Не менять оффсет без проверки сборки.
- Не публиковать логи с ключами/токенами.
