# Yandex Station Max — root, OTA block, hidden Gemini & store fix

Toolkit for a rooted **Yandex Station Max** (`yandexstation_2`, YNDX-0008 /
YNDX-00052 / YNDX-00053) on firmware **`PPR1.180610.011.5000000921`**
(Android 9, Amlogic S905X2). The device keeps root across reboots, refuses OTA
updates, exposes a scrcpy "VNC" from a PC, runs a hidden Gemini chat app and
has the stuck YaOS app store fixed.

Проверено на живой станции с прошивкой `5000000921` (16.10.2026, kernel
4.9.113). Более новые OTA меняют ядро, и оффсет эксплойта перестаёт
работать — поэтому обновления и заблокированы.

## Что внутри

| Возможность | Как |
|---|---|
| Root без заводского сброса и даунгрейда | GPU-эксплойт Mali CVE-2022-36449 (`esc-flip` + `esc-shell`) |
| Root переживает перезагрузку | init-сервис `/odm/etc/init/zz-root.rc` + watchdog `/data/local/tmp/wd2.sh` (permissive, adb 5555, dropbear 2222, hosts, iptables, appops) |
| OTA заблокирован | hosts (`updater.mobile.yandex.net` → 0.0.0.0), iptables/ip6tables REJECT по uid 10034, appops `RUN_IN_BACKGROUND ignore` |
| Управление экраном с ПК, как VNC | scrcpy поверх ADB TCP 5555 (`station-control.vbs`, ярлык) |
| Скрытое ИИ-приложение | `com.station.gemini`: без `MAIN/LAUNCHER`, само выбирает рабочую модель Gemini, root-консоль |
| Магазин не висит на скелетонах | убрана DNS-подмена `quasar.yandex.net`, восстановлен реальный DNS + hosts-пин |

## Документация

- [**Release v2.0.0 — большое руководство, 85 страниц**](https://github.com/broguesty-boop/yandex-station-max/releases/tag/v2.0.0) —
  15 глав, 12 playbook’ов восстановления, диагностика, справочник команд:
  PDF, HTML, Markdown + архив файлов для станции.
- [`manual/`](manual/) — исходники руководства по главам (Markdown).
- [`README-ROOT.md`](README-ROOT.md) — root, persistence, OTA-блок, доступ,
  scrcpy, общий порядок.
- [`docs/STORE-FIX.md`](docs/STORE-FIX.md) — почему магазин висел 40 секунд:
  DNS-подмена `quasar.yandex.net`, `io.sdk`-транспорт, `ndc`-фикс.
- [`docs/GEMINI-APP.md`](docs/GEMINI-APP.md) — сборка скрытого приложения,
  ключи API/SSH, root-консоль, ограничения безопасности.
- [`docs/FULL-GUIDE.md`](docs/FULL-GUIDE.md) — полный исходный гайд по
  проекту (доп. приложения, voice bridge, AirPlay, Spotify, station-bot).
- [Release v1.0.0](https://github.com/broguesty-boop/yandex-station-max/releases/tag/v1.0.0) —
  предыдущая версия руководства: PDF (26 страниц), HTML и Markdown.
- [`AGENT.md`](AGENT.md) — инженерный мануал для агентов/автоматизации.
- Прочие разборы: [`QUASAR_GUIDE.md`](QUASAR_GUIDE.md),
  [`AIRPLAY2.md`](AIRPLAY2.md), [`RESEARCH_TV_APPS.md`](RESEARCH_TV_APPS.md),
  [`RESEARCH_WHISPER_VOICE.md`](RESEARCH_WHISPER_VOICE.md),
  [`HOME_ASSISTANT_PLAN.md`](HOME_ASSISTANT_PLAN.md).

## Быстрый старт

1. **ADB по сети.** Включите `:5555` через локальный стенд с подменой DNS
   ([lite-kit](https://github.com/krevetkqqq/lite-kit)) — колонка отдаёт
   `uid=2000(shell)`.
2. **Root.** Соберите/возьмите `permissive` из
   [qprots/station-max](https://github.com/qprots/station-max) и выполните
   `permissive esc-flip 0x291352c 1 0`, затем `permissive esc-shell`.
   Оффсет `0x291352c` — для `5000000921`; для заводской `20201111` —
   `0x2a5052c`.
3. **Persistence.** Скопируйте `device/wd2.sh` в `/data/local/tmp/wd2.sh`,
   init-юнит — в `/odm/etc/init/`, `configs/odm/*` — по назначению
   (см. `README-ROOT.md`). Проверьте после `reboot`: `id` = root,
   `getenforce` = Permissive, порты 5555/2222 открыты.
4. **OTA-блок.** Watchdog поднимает hosts, iptables и appops сам; проверьте
   `ping updater.mobile.yandex.net` → `127.0.0.1`.
5. **Экран.** Положите scrcpy в `scrcpy/` (см. `tools/README.md`), запустите
   `station-control.vbs` (IP — в `STATION_IP`).
6. **Gemini.** Впишите свой API-ключ и SSH-ключ, соберите
   `gemini-app/build.ps1`, установите APK, запустите
   `gemini-station.vbs`. Детали — `docs/GEMINI-APP.md`.
7. **Магазин.** Если каталог не грузится — `docs/STORE-FIX.md`; перезапуск:
   `store-restart.vbs` или `sh /data/local/tmp/store-fix.sh restart`.

## Структура репозитория

```
device/      watchdog и сервисные скрипты для станции (wd2.sh, store-fix.sh, ...)
configs/     dnsmasq/nginx/odm/quasar-bridge конфиги
scripts/     хостовые скрипты установки/обновления (00_setup_host.sh ...)
manual/      исходники большого руководства (16 глав, Markdown)
gemini-app/  исходники скрытого приложения + build.ps1
station-bot/ Telegram-бот управления станцией (Go)
spotify/     Spotify Connect (librespot) обвязка
airplay2/    AirPlay 2 (shairport-sync/nqptp) обвязка
quasar-bridge-patches/  патчи голосового моста
tests/       проверки
docs/        разборы и гайды
```

Бинарники, APK, SDK и scrcpy в репозиторий не входят — см.
[`tools/README.md`](tools/README.md). Ключи, `id_station`, keystore и
`gemini-app/gemini.apk` исключены через `.gitignore`: **никогда не коммитьте
их**.

## Требования и предупреждения

- Только своё устройство и своя сеть. Factory reset удалит root и
  приложение; неудачная прошивка может превратить колонку в кирпич.
- Root достигается GPU-эксплойтом; после OTA оффсет недействителен. Не
  включайте обновления.
- API-ключ Gemini и приватный SSH-ключ в APK дают доступ к вашему аккаунту и
  root на станции — не публикуйте собранный APK.
- Проект не связан с Яндексом и Google; все торговые марки принадлежат их
  владельцам.

## Благодарности

- [qprots/station-max](https://github.com/qprots/station-max) — эксплойт
  Mali и база знаний по Station Max.
- [krevetkqqq/lite-kit](https://github.com/krevetkqqq/lite-kit) — включение
  ADB через подмену DNS.
- [Genymobile/scrcpy](https://github.com/Genymobile/scrcpy) — экран и
  управление.
- [dropbear](https://github.com/mkj/dropbear) — SSH на станции.

## Лицензия

MIT — см. [`LICENSE`](LICENSE) и [`NOTICE.md`](NOTICE.md).
