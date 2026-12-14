## 10. Скрытое приложение Gemini

### 10.1. Что это

`com.station.gemini` — нативное Android-приложение (minSdk 28, без
AndroidX, ~25 КБ). Умеет:

- чат с Gemini API на русском;
- сам подбирать рабочую модель по вашему ключу;
- выполнять root-команды на станции через локальный Dropbear.

В лаунчере станции иконки нет: у activity нет `MAIN/LAUNCHER`
intent-filter. Запуск — только явным `am start` или скриптом.

### 10.2. Скрытность

Проверка:

```bash
adb -s <STATION_IP>:5555 shell cmd package resolve-activity --brief \
  -a android.intent.action.MAIN \
  -c android.intent.category.LAUNCHER com.station.gemini
# No activity found
```

При этом activity экспортирована и запускается:

```bash
adb -s <STATION_IP>:5555 shell am start -n com.station.gemini/.MainActivity
```

В настройках приложение видно в списке установленных, но не в сетке ТВ.

### 10.3. Сборка

Нужны JDK 17 и Android SDK (platform 28, build-tools 34.0.0).

```powershell
$env:STATION_TOOLS = "C:\station-max\tools"
powershell -NoProfile -ExecutionPolicy Bypass -File .\gemini-app\build.ps1
```

Этапы:

1. `aapt2 compile/link` — ресурсы и манифест;
2. `javac` — Java 8 source/target, classpath `android.jar`;
3. `d8` — dex;
4. `zipalign`;
5. `apksigner` — подпись.

Итог: `gemini-app/gemini.apk`.

Keystore: `gemini-app/gemini.keystore`, пароль `GEMINI_KS_PASS`
(по умолчанию `gemini123`). **Смените пароль** и не коммитьте keystore.

### 10.4. Ключ Gemini API

В `MainActivity.java`:

```java
private static final String API_KEY = "YOUR_GEMINI_API_KEY";
```

Ключ выдаётся в <https://aistudio.google.com/apikey>. Он попадает в APK:
не публикуйте собранный APK и не коммитьте ключ. При утечке — отозвать и
пересобрать.

Приложение ходит на:

```
https://generativelanguage.googleapis.com/v1beta
```

Модели:

- `GET /models` (таймаут 30 с) — список;
- `POST /models/<name>:generateContent` (таймаут 60 с на пробу, 180 с на
  ответ) — генерация.

### 10.5. Автоподбор модели

Логика:

1. Запросить список моделей.
2. Оставить те, у которых есть метод `generateContent`.
3. Отсортировать по «свежести» серии: Gemini 4 (`neon` → `hydrogen` →
   `carbon` → `argon`) → 3.8 → 3.7 → 3.6 → 3.5 → 3.1; стабильные раньше
   `preview`.
4. Проверить каждую реальным `generateContent` с непустым ответом.
5. Первую рабочую сохранить в `SharedPreferences` (`model_v2`).
6. При 404/429/5xx сбросить кэш и искать заново.

На момент проверки: `gemini-4-hydrogen` — рабочая; `4-neon`/`4-carbon` —
429 по квоте; `4-argon` — 404. Модели 4-й серии отвечают долго, поэтому
таймаут 180 с — нормально.

Если ответы идут слишком долго, проверьте:

```bash
adb -s <STATION_IP>:5555 shell \
  'ping -c1 generativelanguage.googleapis.com'
adb logcat -d | grep -iE 'gemini|AndroidRuntime|timeout' | tail -20
```

### 10.6. SSH-ключ для root-консоли

Приложение хранит ed25519-ключ в `files/id_gemini.db` (base64 в
`SSH_KEY_B64`) и вызывает:

```bash
/odm/bin/dropbearmulti dbclient -y -i <key> -p 2222 root@127.0.0.1 <cmd>
```

Сгенерируйте **свою** пару на станции (root):

```sh
/odm/bin/dropbearkey -t ed25519 -f /data/local/tmp/id_gemini.db
/odm/bin/dropbearkey -y -f /data/local/tmp/id_gemini.db \
  | grep '^ssh-ed25519' > /data/local/tmp/gemini_authorized_key
base64 -w0 /data/local/tmp/id_gemini.db
```

Последняя строка — значение `SSH_KEY_B64`. Публичную часть
(`gemini_authorized_key`) положите на станцию: watchdog добавит её в
`authorized_keys` при boot.

```sh
chmod 600 /data/local/tmp/gemini_authorized_key
grep -qF "$(cat /data/local/tmp/gemini_authorized_key)" \
  /data/dropbear/.ssh/authorized_keys || \
  cat /data/local/tmp/gemini_authorized_key >> /data/dropbear/.ssh/authorized_keys
```

Пересоберите APK с новым `SSH_KEY_B64` и установите.

### 10.7. Установка

```bash
adb -s <STATION_IP>:5555 install -r gemini-app/gemini.apk
adb -s <STATION_IP>:5555 shell am start \
  -n com.station.gemini/.MainActivity --es prompt "привет"
```

Первая установка может потребовать разрешения (обычно нет: APK
подписан, установка через ADB разрешена).

### 10.8. Использование

- Поле ввода внизу, кнопка отправки.
- **ROOT** справа сверху — диалог команды и вывода.
- Сообщение, начинающееся с `!`, уходит в root-shell:

  ```
  !id; getenforce; uptime
  ```

Ответ приходит в чат. Служебные предупреждения `dbclient`
отфильтровываются.

Примеры:

```
!cat /data/local/tmp/wd2.log | tail -20
!ping -c1 quasar.yandex.net
!iptables -S OUTPUT | grep 10034
!sh /data/local/tmp/store-fix.sh restart
```

### 10.9. Запуск с ПК

`gemini-station.vbs`:

1. `adb connect`;
2. если окна scrcpy нет — запускает;
3. `am start` приложения.

Ярлык: `make-gemini-shortcut.ps1` → «Gemini Station» на рабочем столе.

### 10.10. Безопасность и ротация

- APK содержит приватный ключ с root-доступом. Не раздавайте APK.
- Ключ API — в APK; не выкладывайте собранный файл.
- При утечке ключа SSH: удалить строку из
  `/data/dropbear/.ssh/authorized_keys`, удалить
  `/data/local/tmp/gemini_authorized_key`, сгенерировать новую пару,
  пересобрать APK.
- При утечке API-ключа: отозвать в AI Studio, вписать новый, пересобрать.
- `allowBackup="false"` — ключ не уходит в облачный бэкап; но `adb backup`
  на Android 9 может работать, если разрешён разработчик. Не включайте.

### 10.11. Удаление

```bash
adb -s <STATION_IP>:5555 uninstall com.station.gemini
adb -s <STATION_IP>:5555 shell rm -f /data/local/tmp/gemini_authorized_key
```

После удаления ключ в `authorized_keys` останется, пока вы его не уберёте.
Если приложению больше не нужен root — удалите строку:

```sh
KEY=$(cat /data/local/tmp/gemini_authorized_key 2>/dev/null)
[ -n "$KEY" ] && grep -vF "$KEY" /data/dropbear/.ssh/authorized_keys \
  > /data/dropbear/.ssh/authorized_keys.new && \
  mv /data/dropbear/.ssh/authorized_keys.new /data/dropbear/.ssh/authorized_keys
```

### 10.12. Чек-лист главы

- [ ] `resolve-activity` не находит LAUNCHER.
- [ ] APK установлен, `am start` открывает чат.
- [ ] Модель выбрана, ответ приходит.
- [ ] Кнопка ROOT выполняет `id` → `uid=0`.
- [ ] Ключ в `authorized_keys`, `SSH_KEY_B64` совпадает.
- [ ] Собранный APK и ключи не в git.

Дальше — глава 11: медиа-стек.
