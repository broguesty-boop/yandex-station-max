## 11. Медиа-стек: Quasar Bridge, SmartTube, Spotify, AirPlay 2

### 11.1. Зачем это всё

Станция умеет запускать системные приложения, но её голосовой сценарий
завязан на облако Яндекса. Медиа-стек расширяет:

- голосовые команды для YouTube (SmartTube), Zona, локальных фильмов;
- обход цензуры Яндекс.Музыки через F_ckCensor/SoundCloud;
- Spotify Connect;
- AirPlay 2 с iPhone/Mac;
- LLM-персону для ответов Алисы;
- управление из Telegram.

Это необязательная часть: root, OTA-блок и магазин работают без неё.

### 11.2. Как Алиса ходит в облако

```
микрофоны → io_device → user_config.dat (uniProxyUrl)
         → uniproxy.alice.yandex.net (WebSocket, Opus)
```

Адрес сервера лежит в protobuf-базе:

```
/data/data/com.yandex.io.sdk/databases/user_config.dat
```

`station-stream.py` переписывает поле `uniProxyUrl` **с сохранением длины**
(53 байта с выравниванием пробелами):

- на себя: `ws://127.0.0.1:8443/uni.ws`;
- на сервер: `ws://<SERVER_IP>:8443/uni.ws`;
- обратно на Яндекс: исходный `wss://uniproxy.alice.yandex.net/...`.

Мост слушает WebSocket, разбирает фразы и директивы, подменяет медиа-ответы
и проксирует остальное в облако.

### 11.3. Компоненты

| Компонент | Что делает | Порт/файл |
|---|---|---|
| `quasar-bridge` | WebSocket-прокси, парсинг, роутинг | 8443 |
| FkCensorData | оригиналы треков вместо цензуры | `/fkc-audio/` |
| SoundCloud | fallback для музыки | `/sc-audio/` |
| MediaDaemon/MediaSeeker | seekTo в памяти плеера | 4545 |
| LLM persona | ответы Алисы через LLM | `llm.json` |
| `station-bot` | Telegram-управление | bot.env |
| AirPlay 2 | приём аудио с Apple | mDNS/7000 |
| Spotify | librespot Connect | 4070 (пример) |

### 11.4. Вариант 1: внешний сервер

Требования: Linux (Ubuntu/Debian/Arch/Alpine), та же LAN, порт 8443,
`python3`, `adb`, `git`, `curl`.

```bash
./scripts/05_deploy_bridge.sh <TARGET_SERVER> <STATION_IP> <SERVER_IP>
```

Скрипт:

1. клонирует `quasar-bridge` и накладывает патчи
   `quasar-bridge-patches/`;
2. собирает Go-бинарник (или берёт готовый);
3. кладёт `/opt/quasar-bridge/config.json`, прописывает ADB
   `<STATION_IP>:5555`;
4. ставит systemd-юниты `quasar-bridge.service` и
   `adb-station.service`;
5. переключает станцию: `station-stream bridge <STATION_IP> <SERVER_IP>`.

Проверка:

```bash
systemctl status quasar-bridge
journalctl -u quasar-bridge -f
ss -tlpn | grep 8443
```

### 11.5. Вариант 2: standalone на станции

Бинарник ARM64 работает на самой станции:

| Что | Где |
|---|---|
| бинарник | `/odm/bin/quasar-bridge` |
| конфиг | `/data/quasar-bridge/config.json` |
| окружение | `/data/quasar-bridge/runtime.env` |
| LLM | `/data/quasar-bridge/llm.json` |
| автозапуск | `/odm/bin/start-quasar.sh` |
| флаг | `/data/quasar-bridge/enabled` |
| лог | `/data/quasar-bridge/bridge.log` |

Установка одной командой:

```bash
./scripts/deploy_standalone.sh <STATION_IP>
```

Что делает:

1. проверяет SSH 2222, `Permissive`, `/odm`;
2. настраивает DNS `77.88.8.8`, `1.1.1.1`;
3. блокирует OTA-обновлятор;
4. ставит `quasar-bridge-arm64` в `/odm/bin`, `755`,
   `u:object_r:adbd_exec:s0`;
5. ставит `config.standalone.json` с ADB `127.0.0.1:5555`;
6. запускает на 8443;
7. вызывает `station-stream bridge <STATION_IP> 127.0.0.1`.

Проверка:

```bash
ssh -p 2222 root@<STATION_IP> 'pgrep -fl quasar-bridge'
ssh -p 2222 root@<STATION_IP> 'tail -50 /data/quasar-bridge/bridge.log'
ss -tlpn | grep 8443
```

Плюсы standalone: нет зависимости от сервера, задержка ~35–50 мс, ~30 МБ
RAM. Минусы: ест CPU станции (0.5–2% при запросе), логи только на станции,
тяжёлую LLM локально не запустить.

### 11.6. Переключение и откат

Проверить:

```bash
python3 scripts/station-stream.py status <STATION_IP>
# Active Stream: Quasar Bridge (ws://127.0.0.1:8443/uni.ws)
```

Вернуть на внешний сервер:

```bash
./scripts/rollback_standalone.sh <STATION_IP> <SERVER_IP>
```

Вернуть официальное облако:

```bash
python3 scripts/station-stream.py yandex <STATION_IP>
```

**Важно:** `station-stream` меняет `user_config.dat` приложения `io.sdk`.
Обновление/сброс этого приложения может вернуть Яндекс. После каждого
обновления проверяйте `status` и при необходимости повторяйте bridge.

### 11.7. SmartTube, Zona, LazyMedia

| Приложение | Пакет | Роль |
|---|---|---|
| SmartTube | `com.teamsmart.videomanager.tv` (варианты) | YouTube без рекламы |
| Zona | `mobi.zona` | фильмы/сериалы |
| LazyMedia Deluxe | `lazycatsoftware.lmd` | локальная медиатека |

Голосовые сценарии моста:

- «включи на ютубе X» → deep link `youtube://search?query=...` или
  `vnd.youtube://`;
- «найди в зоне X» → Kinopoisk Suggest API
  (`https://suggest-kinopoisk.../film/<id>`) → deep link Zona;
- пауза/перемотка → intents/MediaDaemon (`:4545`), а не только keyevent.

Проверка MediaDaemon:

```bash
ssh -p 2222 root@<STATION_IP> 'netstat -tlpn | grep 4545'
# пусто → /odm/bin/start-mediadaemon.sh
```

Если SmartTube открывается серым экраном — почти всегда права на
`/data/dropbear/etc` (нет `+x`). Исправление:

```sh
chmod 755 /data/dropbear /data/dropbear/etc
find /data/dropbear/etc -type d -exec chmod 755 {} +
find /data/dropbear/etc -type f -exec chmod 644 {} +
am force-stop com.teamsmart.videomanager.tv
```

### 11.8. Музыка: F_ckCensor и SoundCloud

Мост перехватывает ответы Яндекс.Музыки:

- если трек цензурирован/удалён — подставляет оригинал из FkCensorData
  (`/fkc-audio/`);
- если оригинала нет/ошибка — SoundCloud (`/sc-audio/`);
- обычные треки идут в облако без изменений.

Ключи/прокси — в `runtime.env` и конфиге моста. Не публикуйте
`runtime.env`, `llm.json` с ключами: в репозитории лежат только
`.example`/плейсхолдеры.

### 11.9. LLM-персона

`/data/quasar-bridge/llm.json`:

```json
{
  "llm_base_url": "https://api.openai.com/v1",
  "llm_model": "gpt-4o",
  "llm_api": "chat_completions",
  "llm_api_key": "YOUR_LLM_API_KEY",
  "llm_max_output_tokens": 1000
}
```

Поддерживается OpenAI-совместимый API. Для локального сервера:
`http://<SERVER_IP>:11434/v1` (Ollama) и т.п. Ключ — только на станции, не
в git. Hot-reload описан в `docs/FULL-GUIDE.md` §8.2; проверка —
`scripts/test-llm-stream.py`.

### 11.10. Telegram-бот (`station-bot`)

Go-бот в `station-bot/`, systemd-юнит на сервере. Конфиг:

```
/opt/station-bot/bot.env
TELEGRAM_BOT_TOKEN=...
ALLOWED_USER_IDS=...
STATION_IP=...
QUASAR_BRIDGE_URL=http://...
```

Сборка:

```bash
cd station-bot
go build -o station-bot .
```

Установка юнита и запуск:

```bash
sudo cp station-bot.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now station-bot
journalctl -u station-bot -f
```

Бот умеет: статус станции, перезапуск моста, скриншоты, команды. Токен —
секрет; при утечке отозвать у @BotFather.

### 11.11. Spotify Connect

`spotify/` — обвязка librespot:

- `install.sh` — сборка/установка;
- `spotify_control.py` — управление;
- `station-max-spotify.service.in` — unit;
- `test_spotify_control.py` — тесты.

Требуется Spotify Premium (librespot). Установка:

```bash
./spotify/install.sh --station <STATION_IP>
```

Проверка:

```bash
systemctl status station-max-spotify
python3 spotify/spotify_control.py status
```

### 11.12. AirPlay 2

Компоненты: `shairport-sync` + `ya-nqptp` (патченный) + supervisor.
Станция появляется в списке AirPlay на iPhone/Mac.

Установка:

```bash
python3 airplay2/install.py --model YNDX-00052 --root su --voice on
```

Проверка mDNS:

```bash
# на Mac/Linux с avahi
dns-sd -B _airplay._tcp local
avahi-browse -rt _airplay._tcp
```

Типичные проблемы:

| Симптом | Причина | Решение |
|---|---|---|
| Нет в списке AirPlay | mDNS не отвечает/демон упал | `ps`, `install.py --restart` |
| Высокий CPU | busy-loop `ya-nqptp` | патченный бинарник, рестарт |
| Треск/паузы | Wi-Fi/буфер | Ethernet, увеличить буфер |
| Устройство видно, звука нет | вывод не на ТВ | проверить `--voice on`, маршрут аудио |
| После ребута пропало | нет автозапуска | `start-airplay2.sh` в `/odm/bin`, linked service |

Подробности — `AIRPLAY2.md`, `airplay2/TROUBLESHOOTING.md`,
`airplay2/BUILD.md`.

### 11.13. `update.sh`

Дифференциальный апдейтер для сервера/станции:

```bash
./scripts/update.sh home 192.168.1.50 --bridge
./scripts/update.sh home 192.168.1.50 --station --apps
./scripts/update.sh 192.168.1.50 --airplay
./scripts/update.sh -b        # быстрый rebuild/restart по .station_env
```

Он обновляет код, конфиги, права (`chmod 755`), перезапускает сервисы.
Используйте после `git pull`; сначала проверьте `--dry-run`, если
поддерживается, и держите резервную копию `/odm`.

### 11.14. Чек-лист главы

- [ ] `station-stream.py status` показывает нужный режим.
- [ ] `ss -tlpn | grep 8443` — мост слушает.
- [ ] SmartTube/Zona запускаются без серого экрана.
- [ ] MediaDaemon 4545 доступен (если нужен seek).
- [ ] LLM отвечает, ключ не в git.
- [ ] Бот в Telegram отвечает.
- [ ] AirPlay виден на iPhone (если установлен).
- [ ] `runtime.env`/`llm.json` с ключами не опубликованы.

Дальше — глава 12: диагностика.
