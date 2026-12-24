# ARB — AirRaidBar

![Version](https://img.shields.io/badge/version-v1.0.0-blue)
![License](https://img.shields.io/badge/license-MIT-green)

Нативні віджети повітряних тривог в Україні для панелей Linux (**DE / WM**) із підтримкою **червоного**, **жовтого** та **білого (відбій)** рівнів небезпеки.

![ARB — AirRaidBar](docs/screenshot.png)

Працює на **Ubuntu / Linux Mint, Fedora / RHEL, Arch Linux, openSUSE** та інших дистрибутивах Linux.

---

## Дорожня карта (DE / WM)

| Оболонка / WM / DE | Статус | Версія | Примітки |
|---|---|---|---|
| **Niri + Noctalia Shell v5** *(Scripted)* | ✅ Готово | `1.0.0` | Перевірено наживо (`Bar → Add Widget`, GTK4-попап) |
| **Niri + Noctalia Shell v5** *(Plugins API)* | ✅ Готово | `1.0.0` | Для збірок із `plugin_api >= 26` |
| **Niri / Hyprland + DankMaterialShell (DMS)** | ✅ Готово | `1.0.0` | DMS 1.x та 2.x (Quickshell QML) |
| **Waybar** *(Niri, Hyprland, Sway, River)* | 🗓️ У планах | `1.1.0` | Кастомний JSON-модуль + попап |
| **KDE Plasma 6** *(Plasmoid)* | 🗓️ У планах | — | Нативний QML-віджет панелі |
| **GNOME Shell** *(Top Bar extension)* | 🗓️ У планах | — | Нативний індикатор у верхній панелі |
| **Cinnamon / XFCE / MATE** *(System Tray / AppIndicator)* | 🗓️ У планах | — | Універсальний системний трей |

---

## Джерело даних та рівні тривог

Використовується публічний API **`https://siren.pp.ua/api/v3`** (без реєстрації та API-токена, офіційний бекенд інтеграції *Ukraine Alarm* у Home Assistant). Підтримується трирівневе дерево локацій: **Область → Район → Громада**.

Індикатор у барі — кольоровий кружок:
- 🟢 **Зелений (`#22c55e`)** — немає тривоги / відбій (*білий колір на карті*).
- 🟡 **Жовтий (`#eab308`)** — жовтий рівень (*дронова / попередня загроза*).
- 🔴 **Червоний (`#ef4444`)** — червоний рівень (*ракетна небезпека / масована атака*).
- ⚪ **Сірий (`#9ca3af`)** — немає зв'язку з API або завантаження.

> **Про відображення тривалості в барі:** опція «Показувати тривалість тривоги в барі» (`show_duration` / `showDuration`) вимкнена за замовчуванням. Коли її увімкнути, під час активної тривоги поруч із кружком з'являється текст на кшталт `14 хв` або `1 г 20 хв`. **Це не створює додаткового навантаження на мережу чи API** — час рахується локально з різниці `зараз − час_початку`.

---

## Швидке встановлення

```bash
git clone https://github.com/thecapibara/AirRaidBar.git
cd AirRaidBar
chmod +x ./install.sh

# Автовизначення встановлених оболонок (Noctalia та/або DMS)
./install.sh

# Або явно:
./install.sh --noctalia-scripted
./install.sh --noctalia
./install.sh --dms
./install.sh --all

# Для розробки (симлінки замість копіювання):
./install.sh --all --symlink

# Видалення:
./install.sh --uninstall
```

### Активація в Noctalia v5 (збірки без вкладки Plugins — Scripted Widget)
`./install.sh` автоматично визначає такі збірки й копіює `ua_airraid.lua` у каталог `assets/scripts` вашої Noctalia (а допоміжні скрипти й звуки — у `~/.local/share/ua-airraid/`).
1. Відкрийте **Settings → Bar: default → Add Widget**.
2. Оберіть **UA Air Raid Alert** — усі налаштування (область/район, тривалість у барі, сповіщення, власні звуки, тест сповіщення) доступні прямо там.
3. **Керування:** ЛКМ — відкриває вікно статусу з пошуком громад і тестом звуку (GTK4, fallback на `zenity`), СКМ — оновити зараз, ПКМ — відкрити Settings.

### Активація в Noctalia v5 (збірки з підтримкою Plugins)
1. Відкрийте **Налаштування → Плагіни** та увімкніть **UA Air Raid Alert**.
2. Додайте `"ua/airraid:bar"` до потрібної секції бару у `~/.config/noctalia/config.toml` (або `settings.toml`):
   ```toml
   [bar.default]
   end = [ "ua/airraid:bar", "clock" ]
   ```
3. Перезавантажте конфіг:
   ```bash
   noctalia msg config-reload
   ```
> **Залежності:** нуль зовнішніх пакетів — усе працює через вбудовані `noctalia.http`, `noctalia.notify` і `noctalia.sound`.

### Активація в DankMaterialShell / Dux Shell (DMS)
1. Відкрийте **DMS Settings → Plugins** та увімкніть **UA Air Raid Alert**.
2. Додайте віджет на панель **DankBar**.
3. Залежності для сповіщень і звуку на мінімальних системах (якщо ще не встановлені):
   - **Ubuntu / Mint:** `sudo apt install libnotify-bin pipewire-bin` (або `pulseaudio-utils`)
   - **Fedora / RHEL:** `sudo dnf install libnotify pipewire-utils` (або `pulseaudio-utils`)
   - **Arch Linux:** `sudo pacman -S libnotify pipewire` (або `libpulse`)
   - **openSUSE:** `sudo zypper install libnotify-tools pipewire-tools`

---

## Можливості та налаштування

- **Вибір локації:** пошук серед усіх областей, районів і громад України (прямо у панелі Noctalia та у налаштуваннях DMS). Тривога області автоматично успадковується районами й громадами.
- **Оновлення при натисканні:** детальна картка стану, час початку й тривалість (або час останнього відбою), типи загроз, статистика червоних/жовтих по Україні, кнопка «Оновити» та тестові кнопки для перевірки звуку й сповіщень.
- **Тест сповіщення в налаштуваннях:** є окрема опція перевірки для червоної, жовтої тривоги та відбою — у сповіщенні явно написано, що це тестове сповіщення про тривогу і реальної загрози немає.
- **Розумні сповіщення зі звуком** на переходах `відбій → жовтий`, `відбій → червоний`, `жовтий → червоний`, `червоний → жовтий` та `тривога → відбій`. Немає хибних спрацьовувань при першому запуску або короткочасному зникненні інтернету.
- **Власні звуки:** окремі налаштування для червоної, жовтої тривоги та відбою (WAV/OGG/FLAC/MP3/OPUS) із вибором файлу через системний діалог (у DMS — `FileBrowserModal` з кнопками «Обрати файл», «▶» та «Скинути», у Noctalia — нативне поле `type = "file"`). Якщо файл недоступний, автоматично спрацьовує вбудований сигнал (`alert_red.wav`, `alert_yellow.wav`, `all_clear.wav`).

---

## Структура репозиторію

```text
AirRaidBar/
├── docs/
│   └── screenshot.png            # Скріншот вікна статусу
├── install.sh                    # Крос-дистрибутивний інсталятор
├── shared/
│   ├── sounds/                   # Вбудовані WAV-сигнали (red / yellow / all-clear)
│   └── regions_snapshot.json     # Офлайн-знімок областей, районів і громад
├── noctalia-scripted/            # Скриптовий віджет для Noctalia v5 (без Plugins API)
│   ├── ua_airraid.lua
│   ├── ua_airraid_helper.py
│   └── ua_airraid_popup.py
├── noctalia/                     # Нативний плагін для Noctalia v5 (із Plugins API)
│   ├── plugin.toml
│   ├── lib.luau
│   ├── service.luau
│   ├── bar.luau
│   ├── panel.luau
│   └── translations/ (uk.json, en.json)
└── dms/                          # Нативний плагін для DMS 1.x / 2.x (Quickshell QML)
    ├── plugin.json
    ├── AirRaidLogic.js
    ├── AirRaidWidget.qml
    ├── AirRaidPopout.qml
    └── AirRaidSettings.qml
```

---

## Важливе застереження

Віджет отримує дані з відкритого сервісу `siren.pp.ua v3` і призначений для зручного інформування на робочому столі. **Він не замінює офіційні сирени чи сповіщення цивільного захисту / ДСНС.** Завжди орієнтуйтеся на офіційні канали оповіщення.

## Ліцензія

Поширюється під ліцензією [MIT](LICENSE).
