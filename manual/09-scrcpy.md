## 9. scrcpy: экран и управление с ПК

### 9.1. Что это даёт

scrcpy транслирует экран станции на ПК и отправляет обратно тапы, свайпы и
клавиши. Для ТВ это заменяет «VNC»:

- видно, что на экране, без переключения HDMI;
- можно вводить текст с клавиатуры ПК;
- скриншоты и запись;
- не нужен root на станции (использует ADB).

Звука нет: audio forwarding появился в scrcpy для Android 11+, здесь
Android 9. Звук идёт с колонки.

### 9.2. Установка на Windows

1. Скачайте `scrcpy-win64-vX.Y.zip`:
   <https://github.com/Genymobile/scrcpy/releases>.
2. Распакуйте в `C:\station-max\scrcpy\` — внутри `scrcpy.exe`,
   `adb.exe`, DLL.
3. Проверьте:

   ```powershell
   C:\station-max\scrcpy\scrcpy.exe --version
   ```

4. Не запускайте `adb.exe` из другой папки одновременно: две версии ADB
   конфликтуют за порт 5037.

Linux:

```bash
sudo apt-get install scrcpy
```

macOS:

```bash
brew install scrcpy
```

### 9.3. Подключение

```powershell
adb connect <STATION_IP>:5555
adb devices
# 192.168.1.50:5555  device
scrcpy -s <STATION_IP>:5555 --no-audio --stay-awake --max-fps 30
```

Если ADB-ключ ещё не подтверждён, на экране станции появится диалог
«Разрешить отладку» — подтвердите пультом/мышью.

`--tcpip=<STATION_IP>:5555` заставляет scrcpy самому переподключаться при
обрыве — удобно для ярлыка.

### 9.4. Флаги, которые реально нужны

| Флаг | Зачем |
|---|---|
| `--no-audio` | на Android 9 аудио всё равно не поддерживается |
| `--stay-awake` | не даёт экрану гаснуть во время сессии |
| `--max-fps 30` | экономит CPU/сеть; ТВ всё равно 60 Гц |
| `--window-title "..."` | понятное имя окна |
| `--tcpip=<IP>:5555` | автоматическое переподключение |
| `--bit-rate 8M` | качество/трафик, если сеть слабая |
| `--max-size 1280` | меньше нагрузки на декодер ПК |
| `--no-control` | только просмотр, без управления |
| `--record file.mp4` | запись сессии |
| `--turn-screen-off` | гасить экран станции (на ТВ не всегда работает) |

Пример сбалансированного запуска:

```powershell
scrcpy --tcpip=<STATION_IP>:5555 --no-audio --stay-awake \
  --max-fps 30 --bit-rate 8M --window-title "Yandex Station Max"
```

### 9.5. Горячие клавиши

| Клавиши | Действие |
|---|---|
| ЛКМ | тап |
| ЛКМ + перетаскивание | свайп |
| ПКМ | Назад |
| СКМ | Домой |
| Стрелки | D-pad |
| Enter | OK |
| `Alt+H` | Домой |
| `Alt+B` | Назад |
| `Alt+M` | Меню |
| `Alt+P` | Питание |
| `Alt+F` | Полный экран |
| `Alt+↑/↓` | Громкость |
| `Alt+Shift+V` | Вставить текст из буфера ПК |
| `Alt+V` | Синхронизировать буфер |
| `Alt+S` | Скриншот |
| `Alt+R` | Повернуть экран |

Если клавиши не работают, проверьте раскладку ПК и что окно scrcpy в
фокусе.

### 9.6. Ввод текста

Самый удобный способ:

1. Скопируйте текст в буфер ПК.
2. В окне scrcpy нажмите `Alt+Shift+V` (вставка) или `Alt+V`
   (синхронизация буфера и ввод).

Для поиска в YouTube/магазине: откройте поле, `Alt+Shift+V`, Enter.

### 9.7. Ярлык и скрипты

В репозитории:

- `station-control.vbs` — подключает ADB, будит экран, запускает scrcpy
  без консоли;
- `station-control-debug.cmd` — то же, но с логами и `pause`;
- `make-gemini-shortcut.ps1` — ярлык для Gemini-приложения.

Переменная `STATION_IP` задаёт адрес; по умолчанию в скриптах стоит
пример. Не хардкодьте свой IP в публичный репозиторий.

### 9.8. Проблемы

| Симптом | Причина | Решение |
|---|---|---|
| `ERROR: Could not find ADB` | adb не в PATH/рядом | положить `adb.exe` в папку scrcpy |
| `adb: device offline` | ADB-сервер завис | `adb disconnect`, `adb kill-server`, connect |
| `Connection refused` | 5555 закрыт | проверить `getprop service.adb.tcp.port`, watchdog |
| Чёрное окно | экран выключен | `adb shell input keyevent 224`, `--stay-awake` |
| «Unauthorized» | ключ не подтверждён | диалог на станции, `adb kill-server` |
| Тормозит | Wi-Fi/CPU/битрейт | Ethernet, `--max-fps 15`, `--bit-rate 4M` |
| Нет звука | Android 9 | так и должно быть |
| Окно закрывается | потеря сети | `--tcpip=...`, стабильный Ethernet |

### 9.9. Скриншоты без scrcpy

```bash
adb -s <STATION_IP>:5555 exec-out screencap -p > screen.png
```

На Windows PowerShell:

```powershell
adb -s 192.168.1.50:5555 exec-out screencap -p > screen.png
```

Если PowerShell портит PNG (`>` пишет UTF-16), используйте `cmd /c` или

```powershell
adb -s 192.168.1.50:5555 shell screencap -p /sdcard/s.png
adb -s 192.168.1.50:5555 pull /sdcard/s.png screen.png
```

### 9.10. Безопасность

ADB 5555 — это shell в вашей сети. Не оставляйте его открытым в интернет,
не подключайте станцию к гостевому Wi-Fi без изоляции. Если нужен только
просмотр — `--no-control` и отдельный ADB-ключ.

### 9.11. Чек-лист главы

- [ ] `scrcpy.exe --version` работает.
- [ ] `adb connect` и `adb devices` = `device`.
- [ ] Окно показывает экран, управление работает.
- [ ] `Alt+Shift+V` вставляет текст.
- [ ] Ярлык/скрипт запускается без консоли.
- [ ] Понятно, что звука не будет.

Дальше — глава 10: Gemini.
