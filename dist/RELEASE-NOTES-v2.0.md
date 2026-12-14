# Yandex Station Max — большое руководство v2.0

Расширенное инженерное руководство по рутованной Яндекс Станции Макс:
**85 страниц, 15 глав, 12 playbook’ов восстановления**. Это в 3,3 раза
больше первой версии (26 страниц) и в 5 раз больше исходного текста: теория,
точные команды, разбор логов, проверки после каждого шага, типовые поломки и
откат.

Проверено на живой станции `yandexstation_2` (YNDX-0008), прошивка
`PPR1.180610.011.5000000921` (16.10.2026), ядро 4.9.113, Android 9 (SDK 28),
Amlogic S905X2 / Mali-G31. Прошивка **не менялась**, factory reset и
даунгрейд **не выполнялись**.

## Файлы релиза

| Файл | Формат | Размер | Для чего |
|---|---|---|---|
| `Yandex-Station-Max-Manual-v2.0.pdf` | PDF, A4, 85 страниц | 2,49 МБ | читать и печатать |
| `Yandex-Station-Max-Manual-v2.0.html` | HTML + CSS | 255 КБ | браузер, быстрый поиск |
| `Yandex-Station-Max-Manual-v2.0.md` | Markdown | 153 КБ | исходник, правки, diff |
| `station-max-device-files-v2.0.zip` | ZIP, 95 файлов | 82 КБ | скрипты и конфиги для станции |

SHA256:

```text
1061E5FFD27B2D8269046CE21C14154C8299BBA1D5FC969116BE802ADDA1CE2E  Manual-v2.0.pdf
EBE533607BF64138028BF93AD561A9B41B9E161CBAABAAF2CB3CEBDFBEA5B8F4  Manual-v2.0.html
F14247D3973CB6D7BD250A629F265797695085F80898A24F816B5644B65BD210  Manual-v2.0.md
A5473D45C46FD073ED8B0E53450A9E9E8117A9D57A72219A5AD0C23AA8F10804  device-files-v2.0.zip
```

## Что нового по сравнению с v1.0

Первая версия была короткой шпаргалкой на 26 страниц. Версия 2.0 — полный
мануал, который можно читать без доступа к чату и без знания контекста.

### Новые и переработанные главы

1. **Архитектура станции и карта разделов.** Железо, dm-verity, `/odm` vs
   `/data`, boot-chain, SELinux-домены, UID пакетов, цепочки iptables, что
   переживает reboot/OTA/factory reset.
2. **Подготовка рабочего места.** Windows/Linux/macOS, platform-tools,
   рабочая папка, DHCP-резервация, baseline-копии, SSH-ключ, изоляция
   стенда.
3. **Включение ADB через lite-kit.** Схема запроса `/get_sync_info`, поля
   `remoteActivation`/`adbEnabled`, установка стенда, DHCP/ручной DNS,
   проверка `dig`/`curl`, 7 причин, почему ADB не поднялся.
4. **GPU-эксплойт Mali и root.** CVE-2022-36449, `esc-flip`, `esc-shell`,
   оффсеты `0x291352c` и `0x2a5052c`, установка в `/odm`, Dropbear,
   типичные ошибки и план отката.
5. **Постоянство root.** `zz-root.rc`, watchdog `wd2.sh`, bind
   `/system/etc`, цикл permissive/ADB/SSH/hosts/OTA, обновление watchdog,
   поведение после factory reset.
6. **SSH/Dropbear.** Каталоги и права, host keys, `/system/etc/passwd`,
   подключение, `scp`, `su`, root-консоль Gemini, 8 типовых ошибок SSH.
7. **Блокировка OTA.** Три слоя: hosts, iptables/ip6tables по uid 10034,
   appops. Удаление старого глобального SNI-правила, проверка артефактов,
   действия, если OTA уже скачался.
8. **Магазин приложений: полный разбор.** Симптомы skeleton’ов, таймаут
   `getAppCatalog`, пять ложных версий, роль `io.sdk` и Binder, DNS-подмена
   `quasar.yandex.net`, tcpdump-доказательства, `ndc`-фикс, hosts-пин,
   перезапуск protected-пакета.
9. **scrcpy.** Установка, флаги, горячие клавиши, ввод текста, ярлыки,
   скриншоты, ограничения Android 9, диагностика.
10. **Скрытое приложение Gemini.** Сборка APK, API-ключ, автоподбор модели,
    SSH-ключ root-консоли, установка, команды `!`, ротация ключей, удаление.
11. **Медиа-стек.** Quasar Bridge (remote/standalone), `uniProxyUrl`,
    SmartTube/Zona/LazyMedia, MediaDaemon `:4545`, F_ckCensor/SoundCloud,
    LLM-персона, Telegram-бот, Spotify Connect, AirPlay 2.
12. **Диагностика.** logcat (main/system/crash/events), dmesg, tombstones,
    `top`, `dumpsys`, procfs, `/proc/net/tcp`, tcpdump, `curl --resolve`,
    bugreport, uiautomator.
13. **Восстановление: 12 playbook’ов.** Bootloop, потеря SSH, потеря ADB,
    серый экран SmartTube/Zona, падение Settings, возврат Enforcing,
    watchdog не стартует, зависший магазин, Gemini, root-консоль, OTA,
    потеря ключей.
14. **Безопасность, ключи и публикация.** Модель угроз, хранение секретов,
    права, цена Permissive, ADB/SSH наружу, проверка репозитория и истории
    git, GitHub-аутентификация, Gemini API, Telegram, lite-kit.
15. **Справочник.** Чек-лист из 20 проверок после перезагрузки, шпаргалка
    команд, FAQ, глоссарий, карта документации, история версий.

### Практические добавления

- Ожидаемый вывод команд и критерии «готово» почти для каждого шага.
- Отдельные таблицы «симптом → причина → решение».
- Разбор реальных логов магазина, `io.sdk` и сокетов.
- 12 сценариев восстановления, включая аварийную карту «что есть / чего
  нет».
- Чек-листы после reboot и перед публикацией репозитория.
- Полная шпаргалка команд: доступ, root, watchdog, SSH, OTA, DNS/магазин,
  диагностика, Gemini.

## Архив `station-max-device-files-v2.0.zip`

Не прошивка. Внутри — то, что раскладывается по станции:

- `device/` — `wd2.sh` (актуальная версия с hosts-пином
  `quasar.yandex.net`), `zz-root.rc`, `store-fix.sh`, install-скрипты,
  диагностика магазина, сети и OTA;
- `odm-configs/` — init-юниты и скрипты для `/odm/etc/init`, `/odm/bin`
  (adbd, dropbear, permissive watchdog, su, MediaDaemon);
- `scripts/` — host-side шаги `00`–`05`;
- `README-ROOT.md`, `docs/STORE-FIX.md`, `LICENSE`, `NOTICE.md`,
  `README-DEVICE-FILES.md`.

Чего в архиве нет: образов прошивки, бинарей `permissive`/`rootd`/
`dropbearmulti`, приватных ключей, keystore и APK. Откуда их взять — в
`README-DEVICE-FILES.md`.

## Проверенные факты

- Root переживает перезагрузку: `uid=0`, `getenforce` = `Permissive`,
  `init.svc.enforce_wd` = `running`.
- ADB `:5555` и SSH `:2222` поднимаются watchdog’ом.
- OTA заблокирован тремя слоями; `updater.mobile.yandex.net` резолвится в
  `0.0.0.0`, uid 10034 получает `REJECT`, appops = `ignore`.
- Магазин после hosts-пина грузит полный каталог; таймаутов
  `getAppCatalog` в logcat нет.
- Gemini-приложение собрано, установлено, отвечает; root-консоль выполняет
  `id` → `uid=0`.

## Важно

- **Не обновляйте прошивку.** Новое ядро = другой оффсет `selinux_enforcing`;
  anti-rollback может запретить откат. OTA-блок — часть рабочей схемы.
- **Не делайте factory reset без плана.** Он стирает `/data`: ключи,
  APK Gemini, watchdog-скрипт. `/odm` может остаться частично.
- **Не публикуйте APK Gemini, ключи, keystore, `runtime.env`, `llm.json`,
  `bot.env`, логи и pcap.** В руководстве есть чек-лист проверки перед
  публикацией.
- **ADB/SSH — только LAN.** Не пробрасывайте 5555/2222 в интернет; для
  удалённого доступа используйте VPN.
- Проект не связан с Яндексом и Google; торговые марки принадлежат их
  владельцам. Код и текст — MIT.

## Ссылки

- Репозиторий: <https://github.com/broguesty-boop/yandex-station-max>
- Исходники руководства: [`manual/`](https://github.com/broguesty-boop/yandex-station-max/tree/main/manual)
- Предыдущая версия: [v1.0.0](https://github.com/broguesty-boop/yandex-station-max/releases/tag/v1.0.0)
