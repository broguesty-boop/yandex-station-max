# Скрытое Gemini-приложение для Яндекс Станции Макс

Нативное Android-приложение (`com.station.gemini`, minSdk 28, без AndroidX,
~25 КБ), которое:

- не показывается в лаунчере станции;
- общается с Gemini API и само подбирает рабочую модель по ключу;
- умеет выполнять shell-команды от root через локальный dropbear.

Исходники: `gemini-app/`. Сборка: `gemini-app/build.ps1`.

## Скрытность

В `AndroidManifest.xml` у activity нет `MAIN/LAUNCHER` intent-filter, поэтому
система не считает приложение запускаемым:

```bash
adb shell cmd package resolve-activity --brief \
  -a android.intent.action.MAIN \
  -c android.intent.category.LAUNCHER com.station.gemini
# No activity found
```

В сетке приложений иконки нет. Запуск — только явным intent'ом или скриптом.

## Запуск

```bash
adb shell am start -n com.station.gemini/.MainActivity
adb shell am start -n com.station.gemini/.MainActivity --es prompt "твой вопрос"
```

На Windows: `gemini-station.vbs` (поднимает ADB/scrcpy, если окна нет, и
открывает приложение) + ярлык из `make-gemini-shortcut.ps1`.
Переменная `STATION_IP` задаёт адрес станции.

## Выбор модели

При старте приложение:

1. запрашивает `GET /v1beta/models`;
2. сортирует кандидатов по свежести серии: Gemini 4 (`neon` → `hydrogen` →
   `carbon` → `argon`) → 3.8 → 3.7 → 3.6 → 3.5 → 3.1, стабильные раньше
   `preview`;
3. проверяет каждого реальным `generateContent` с непустым ответом;
4. кэширует первую рабочую модель в `SharedPreferences` (`model_v2`);
5. при 404/429/5xx сбрасывает кэш и ищет заново.

На момент проверки ключу были доступны `gemini-4-hydrogen` (рабочая),
`gemini-4-neon`/`gemini-4-carbon` (429 по квоте), `gemini-4-argon` (404).
Модели 4-й серии отвечают долго — таймаут запроса 180 с.

## Root-консоль

- Кнопка **ROOT** в правом верхнем углу — диалог с полем команды и выводом.
- Или сообщение в чате, начинающееся с `!`: `!id; getenforce; uptime`.

Механика: приложение кладёт в `files/id_gemini.db` ed25519-ключ (base64 в
`SSH_KEY_B64`) и вызывает

```bash
/odm/bin/dropbearmulti dbclient -y -i <key> -p 2222 root@127.0.0.1 <cmd>
```

Публичная часть ключа должна быть в `/data/dropbear/.ssh/authorized_keys`.
Watchdog `wd2.sh` добавляет её из `/data/local/tmp/gemini_authorized_key`
при каждом boot, так что ключ переживает перезагрузку и пересоздание
`/data/dropbear`.

Служебные предупреждения `dbclient` отфильтровываются.

## Сборка

Нужны JDK 17 и Android SDK (platform 28, build-tools 34.0.0), путь — в
`STATION_TOOLS` или в `tools/` рядом с репозиторием (см. `tools/README.md`).

```powershell
$env:STATION_TOOLS = "C:\station-max\tools"
powershell -NoProfile -ExecutionPolicy Bypass -File .\gemini-app\build.ps1
```

Скрипт делает aapt2 link → javac → d8 → zipalign → apksigner и печатает
`APK ready: ...`. Подпись: `gemini-app/gemini.keystore`, пароль из
`GEMINI_KS_PASS` (по умолчанию `gemini123` — поменяйте).

### Ключ API

В `MainActivity.java`:

```java
private static final String API_KEY = "YOUR_GEMINI_API_KEY";
```

Ключ выдаётся в <https://aistudio.google.com/apikey>. Он попадает в APK —
не публикуйте собранный APK.

### Ключ root-доступа

Сгенерируйте свою пару (на станции, от root):

```sh
/odm/bin/dropbearmulti dropbearkey -t ed25519 -f /data/local/tmp/id_gemini.db
/odm/bin/dropbearmulti dropbearkey -y -f /data/local/tmp/id_gemini.db \
  | grep '^ssh-ed25519' > /data/local/tmp/gemini_authorized_key
base64 -w0 /data/local/tmp/id_gemini.db
```

Последняя строка — это `SSH_KEY_B64` в `MainActivity.java`. Публичную часть
(`gemini_authorized_key`) положите на станцию; watchdog сам добавит её в
`authorized_keys`. Пересоберите APK и установите:

```bash
adb install -r gemini-app/gemini.apk
```

## Безопасность

- APK содержит приватный ключ с root-доступом к станции. Любой, у кого есть
  APK и доступ в LAN, получает root. Не раздавайте APK.
- При утечке: удалите строку ключа из `/data/dropbear/.ssh/authorized_keys`
  и `/data/local/tmp/gemini_authorized_key`, пересоберите с новой парой.
- Приложение обычное, не системное: переживает перезагрузки, но factory
  reset его удалит. Root-функции работают, пока станция рутованa.

## Удаление

```bash
adb uninstall com.station.gemini
rm -f /data/local/tmp/gemini_authorized_key
```
