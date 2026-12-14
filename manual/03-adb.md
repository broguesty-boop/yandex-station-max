## 3. Включение ADB через lite-kit

### 3.1. Почему нельзя просто включить «Отладку по USB»

На Station Max нет пользовательского переключателя ADB, как на телефоне.
Порт `:5555` закрыт, а `adb tcpip 5555` некуда отправить — ADB ещё не
включён. Включение делает системный сервис
`com.yandex.tv.services.platform`: он периодически запрашивает у облака
конфигурацию (`/get_sync_info`) и, если в ответе стоит
`remoteActivation: true`, поднимает сетевой ADB.

Схема:

```
Station → DNS quasar.yandex.net → lite-kit (192.168.1.10)
        → HTTPS GET /get_sync_info
        ← JSON: adbd.remoteActivation=true,
                config.system_config.com.yandex.tv.services.platform.adbEnabled=true
        → platform service запускает adbd на 0.0.0.0:5555
```

Наш стенд отдаёт модифицированный `real_sync_info.json`; в нём уже есть
оба поля:

```json
{
  "adbd": { "remoteActivation": true, "network": true,
            "fullDurationMs": 31536000000 },
  "config": { "system_config": {
    "adbd": { "remoteActivation": true },
    "com.yandex.tv.services.platform": { "adbEnabled": true }
  }}
}
```

`fullDurationMs = 31536000000` — это ~1 год в миллисекундах; таймер, после
которого ADB может отключиться, если конфиг не обновится. Мы всё равно
включаем постоянный ADB через watchdog, так что на него не полагаемся.

### 3.2. Установка стенда

На Debian/Ubuntu-машине в LAN:

```bash
git clone https://github.com/krevetkqqq/lite-kit
cd lite-kit
# следуйте README проекта: сертификаты, nginx, dnsmasq
```

Наш репозиторий содержит вспомогательные конфиги:

```bash
sudo ./scripts/00_setup_host.sh        # зависимости хоста
sudo ./scripts/01_setup_server.sh 192.168.1.10
```

`01_setup_server.sh`:

1. ставит `nginx`, `dnsmasq`, `curl`, `openssl`;
2. копирует сертификаты в `/opt/fakequasar/certs`;
3. правит `real_sync_info.json` (adb-поля + `uniProxyUrl`);
4. включает site `quasar.conf`;
5. добавляет `dnsmasq.d/station_max.conf`.

Если сертификатов нет, скрипт остановится — это ожидаемо. Без доверенной
цепочки станция отвергнет HTTPS, и конфиг не применится.

Проверка сервера:

```bash
sudo nginx -t
sudo systemctl status nginx --no-pager
sudo systemctl status dnsmasq --no-pager
ss -lntup | grep -E ':53|:80|:443'
```

### 3.3. Направить станцию на стенд

Два способа.

**A. DHCP (правильный).** В роутере укажите DNS-сервер `192.168.1.10`
для станции (DHCP option 6) или статическую аренду с этим DNS.
Перезагрузите станцию.

**B. Вручную на станции.** Settings → Network → Ethernet → выберите сеть →
IP settings → Static/Manual → DNS 1 = `192.168.1.10`. Перезагрузите.

Не оставляйте этот DNS навсегда: после включения ADB его нужно вернуть,
иначе `quasar.yandex.net` будет указывать на стенд, и магазин сломается
(глава 8).

### 3.4. Что должно произойти

После перезагрузки станция через 30–90 секунд обратится к стенду. В
логах nginx:

```bash
sudo tail -f /var/log/nginx/access.log | grep -i sync
# 192.168.1.50 - - "GET /get_sync_info HTTP/1.1" 200 ...
```

На станции (если есть экран/локальная консоль) можно проверить:

```bash
getprop | grep -i adb
# service.adb.tcp.port=5555
```

С ПК:

```bash
adb connect <STATION_IP>:5555
adb devices
# 192.168.1.50:5555   device
adb -s <STATION_IP>:5555 shell id
# uid=2000(shell) gid=2000(shell) ...
```

`uid=2000(shell)` — успех. Root на этом шаге ещё нет.

### 3.5. Если ADB не поднялся

Проверяйте по порядку.

1. **DNS.** На станции `getprop net.dns1` должен быть IP стенда.
   Если там старый DNS — перезагрузите или переключите сеть.
2. **Резолв.** С ПК:

   ```bash
   dig @192.168.1.10 quasar.yandex.net A +short
   ```

   Должен вернуться IP стенда, а не `213.180.193.230`.

3. **HTTPS.** С ПК:

   ```bash
   curl -vk --resolve quasar.yandex.net:443:192.168.1.10 \
     https://quasar.yandex.net/get_sync_info | head
   ```

   Если ошибка сертификата — станция тоже её получит. Проверьте цепочку,
   дату, SNI.

4. **Логи станции.** Через экран/локальный shell:

   ```bash
   logcat -d | grep -iE 'quasar|sync_info|ssl|certificate|platform' | tail -50
   ```

5. **Порт 5555.** Если `adb connect` отказывает:

   ```bash
   nc -vz <STATION_IP> 5555
   ```

   Порт закрыт — конфиг не применился. Порт открыт, но `unauthorized` —
   на станции диалог «Разрешить отладку»; подтвердите пультом.

6. **Время.** Если часы станции отстают на годы, TLS не пройдёт. Проверьте
   `date` и синхронизацию.

7. **Кэш DNS.** Иногда помогает `reboot` станции, а не повторный запрос.

### 3.6. Сразу после получения ADB

1. Зафиксируйте доступ:

   ```bash
   adb -s <STATION_IP>:5555 shell getprop > backup/props-adb.txt
   adb -s <STATION_IP>:5555 shell pm list packages -f > backup/packages-adb.txt
   ```

2. **Верните нормальный DNS.** На станции (пока нет root — через Settings):
   DNS `77.88.8.8` / `1.1.1.1`, либо уберите стенд из DHCP и перезагрузите.
3. Убедитесь, что `ping quasar.yandex.net` (со станции или через
   `adb shell ping -c1`) возвращает `213.180.193.230`, а не IP стенда.
4. Выключите стенд lite-kit или изолируйте его.

### 3.7. Безопасность ADB

ADB `:5555` — это удалённый shell с правами `shell`, а после root-шагов
watchdog может оставить его включённым. В домашней LAN это удобно, но:

- любой, кто в сети, может подключиться и установить APK;
- не публикуйте 5555 в интернет;
- если ADB не нужен постоянно, отключите его после настройки
  (`setprop service.adb.tcp.port -1; stop adbd; start adbd` от root);
- ключ авторизации ADB хранится в `/data/misc/adb/adb_keys`; при
  подозрении на компрометацию удалите его и подключитесь заново.

### 3.8. Чек-лист главы

- [ ] Стенд отвечает 204 на `/generate_204` и 200 на `/get_sync_info`.
- [ ] Станция получила DNS стенда.
- [ ] `adb devices` показывает `device`.
- [ ] `adb shell id` → `uid=2000(shell)`.
- [ ] DNS возвращён на нормальный, `quasar` резолвится в Яндекс.
- [ ] Стенд выключен/изолирован.

Дальше — глава 4, эксплойт и root.
