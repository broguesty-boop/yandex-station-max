# Yandex Station Max — полное руководство v1.0

Большой текстовый гайд по рутованной Яндекс Станции Макс: от включения ADB и
GPU-эксплойта Mali до постоянного root, блокировки OTA, scrcpy, скрытого
Gemini-приложения и починки зависшего магазина приложений.

Проверено на живой колонке: `yandexstation_2` (YNDX-0008), прошивка
`PPR1.180610.011.5000000921` (16.10.2026), ядро 4.9.113, Android 9 (SDK 28),
SoC Amlogic S905X2 / Mali-G31.

## Файлы

| Файл | Формат | Для чего |
|---|---|---|
| `Yandex-Station-Max-Guide-v1.0.pdf` | PDF, A4 | читать с телефона/планшета, печать |
| `Yandex-Station-Max-Guide-v1.0.html` | HTML + CSS | читать в браузере, тёмная типографика, таблицы |
| `Yandex-Station-Max-Guide-v1.0.md` | Markdown | исходник, удобно править и диффать |
| `station-max-device-files-v1.0.zip` | ZIP, 95 файлов | скрипты и конфиги, которые ставятся на станцию |

SHA256 архива с файлами:

```
48812E95E0231528CC46480A60E63365B8683C75F8A3D4EC5B4D64F4C440483D
```

## Архив `station-max-device-files-v1.0.zip`

Не прошивка. Внутри — то, что реально раскладывается по станции:

- `device/` — `wd2.sh`, `zz-root.rc`, `store-fix.sh`, install-скрипты,
  диагностика магазина и сети;
- `odm-configs/` — init-юниты и скрипты для `/odm/etc/init`, `/odm/bin`
  (adbd, dropbear, permissive watchdog, su);
- `scripts/` — host-side шаги `00`–`05` (downgrade, exploit, apps, bridge);
- `README-ROOT.md`, `docs/STORE-FIX.md`, `LICENSE`, `NOTICE.md`,
  `README-DEVICE-FILES.md`.

Чего в архиве нет: образов прошивки, бинарей `permissive`/`rootd`/
`dropbearmulti`, приватных ключей, keystore и APK. Откуда их взять —
написано в `README-DEVICE-FILES.md`.

## Содержание

1. Коротко: что получится
2. Устройство и платформа (YaOS_X, разделы, verified boot)
3. Получение root: ADB через lite-kit, Mali CVE-2022-36449, оффсеты
4. Постоянство root: `zz-root.rc`, watchdog `wd2.sh`, проверка после ребута
5. Блокировка OTA: hosts, iptables/ip6tables по uid 10034, appops
6. Доступ: ADB `:5555`, SSH `:2222`, восстановление
7. Управление экраном с ПК: scrcpy, горячие клавиши, ограничения
8. Магазин: почему висел 40 секунд (DNS-подмена `quasar.yandex.net`,
   транспорт через `io.sdk`) и как починен
9. Скрытое приложение Gemini: скрытность, автоподбор модели, root-консоль,
   сборка, ключи
10. Диагностика и восстановление: watchdog, SELinux, ADB, магазин, Gemini,
    полный откат
11. Чек-лист после перезагрузки
12. Шпаргалка команд
13. Безопасность и ограничения
14. Лицензия и благодарности

## Что важно помнить

- Обновлять прошивку нельзя: новый kernel ломает оффсет `0x291352c`, root
  умирает, anti-rollback может запретить откат.
- Стенд lite-kit нужен только чтобы один раз включить ADB; его DNS-сервер
  (`179.254.167.126`) нельзя оставлять в настройках станции — он подменяет
  `quasar.yandex.net` и вешает магазин.
- Приватные ключи, `gemini.keystore` и собранный APK в репозиторий не входят;
  в исходниках стоят плейсхолдеры.

Исходники и остальные разборы — в репозитории:
<https://github.com/broguesty-boop/yandex-station-max>
