# ARB — AirRaidBar

![Version](https://img.shields.io/badge/version-v1.2.0-blue)
![License](https://img.shields.io/badge/license-MIT-green)

Нативні віджети повітряних тривог в Україні для панелей Linux (**DE / WM**) із підтримкою **червоного**, **жовтого** та **білого (відбій)** рівнів небезпеки.

![ARB — AirRaidBar](docs/screenshot.png)

Працює на **Ubuntu / Linux Mint, Fedora / RHEL, Arch Linux, openSUSE** та інших дистрибутивах Linux.

---

## Підтримувані середовища (DE / WM)

| Оболонка / WM / DE | Статус | Версія | Примітки |
|---|---|---|---|
| **Niri + Noctalia Shell v5** *(Scripted)* | ✅ Готово | `1.0.0` | Перевірено наживо (`Bar → Add Widget`, GTK4-попап) |
| **Niri + Noctalia Shell v5** *(Plugins API)* | ✅ Готово | `1.0.0` | Для збірок із `plugin_api >= 26` |
| **Niri / Hyprland + DankMaterialShell (DMS)** | ✅ Готово | `1.0.0` | DMS 1.x та 2.x (Quickshell QML) |
| **Waybar** *(Niri, Hyprland, Sway, River)* | ✅ Готово | `1.1.0` | Кастомний JSON-модуль + GTK4/zenity попап |
| **Polybar** *(X11: i3, bspwm, Openbox)* | ✅ Готово | `1.2.0` | `custom/script` (`tail = true`, `%{F}` теги, `SIGUSR1`) |
| **Eww** *(Wayland / X11)* | ✅ Готово | `1.2.0` | `deflisten` JSON + `eventbox` Yuck-віджет + SCSS |
| **Ironbar** *(Wayland)* | ✅ Готово | `1.2.0` | `custom` модуль із `{{watch:...}}` Pango-розміткою |
| **ashell** *(Wayland)* | ✅ Готово | `1.2.0` | `[[CustomModule]]` з `listen_cmd` JSON та іконками |
| **KDE Plasma 6** *(Plasmoid)* | ✅ Готово | `1.1.0` | Нативний QML-віджет панелі + Kirigami-налаштування |
| **GNOME Shell** *(Top Bar extension)* | ✅ Готово | `1.1.0` | Нативне розширення GNOME 45–48 (ESM) |
| **Cinnamon / XFCE / MATE** *(System Tray / AppIndicator)* | ✅ Готово | `1.1.0` | Універсальний трей (`AyatanaAppIndicator3` / `AppIndicator3` / `StatusIcon`) |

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

# Автовизначення встановлених оболонок / DE
./install.sh

# Або явно для конкретної панелі / DE:
./install.sh --noctalia-scripted
./install.sh --noctalia
./install.sh --dms
./install.sh --waybar
./install.sh --polybar
./install.sh --eww
./install.sh --ironbar
./install.sh --ashell
./install.sh --plasma6        # (або --kde)
./install.sh --gnome
./install.sh --tray
./install.sh --all

# Для розробки (симлінки замість копіювання):
./install.sh --dms --symlink

# Видалення:
./install.sh --uninstall
```

### Активація в Noctalia v5 (збірки без вкладки Plugins — Scripted Widget)
`./install.sh` автоматично визначає такі збірки й копіює `ua_airraid.lua` у каталог `assets/scripts` вашої Noctalia (а допоміжні скрипти й звуки — у `~/.local/share/ua-airraid/`).
1. Відкрийте **Settings → Bar: default → Add Widget**.
2. Оберіть **UA Air Raid Alert** — усі налаштування доступні прямо там.
3. **Керування:** ЛКМ — відкриває вікно статусу з пошуком громад і тестом звуку (GTK4, fallback на `zenity`), СКМ — оновити зараз, ПКМ — відкрити Settings.

### Активація в Noctalia v5 (збірки з підтримкою Plugins)
1. Відкрийте **Налаштування → Плагіни** та увімкніть **UA Air Raid Alert**.
2. Додайте `"ua/airraid:bar"` до потрібної секції бару у `~/.config/noctalia/config.toml` (або `settings.toml`):
   ```toml
   [bar.default]
   end = [ "ua/airraid:bar", "clock" ]
   ```
3. Перезавантажте конфіг: `noctalia msg config-reload`.

### Активація в DankMaterialShell / Dux Shell (DMS)
1. Відкрийте **DMS Settings → Plugins** та увімкніть **UA Air Raid Alert**.
2. Додайте віджет на панель **DankBar**.
3. Опціональні утиліти для сповіщень і звуку на мінімальних системах:
   - **Ubuntu / Mint:** `sudo apt install libnotify-bin pipewire-bin` (або `pulseaudio-utils`)
   - **Fedora / RHEL:** `sudo dnf install libnotify pipewire-utils` (або `pulseaudio-utils`)
   - **Arch Linux:** `sudo pacman -S libnotify pipewire` (або `libpulse`)
   - **openSUSE:** `sudo zypper install libnotify-tools pipewire-tools`

### Активація у Waybar (Niri, Hyprland, Sway, River)
1. Встановіть модуль: `./install.sh --waybar`
2. Додайте блок `"custom/ua-airraid"` із `~/.local/share/ua-airraid-waybar/config.jsonc.snippet` у `~/.config/waybar/config.jsonc` та додайте `"custom/ua-airraid"` у `modules-right`.
3. Додайте стилі з `~/.local/share/ua-airraid-waybar/style.css` у `~/.config/waybar/style.css`.
4. Перезавантажте Waybar: `pkill -SIGUSR2 waybar`.
5. **Керування:** ЛКМ — попап статусу та пошуку громади, СКМ — оновити зараз, ПКМ — показати/сховати тривалість у барі.

### Активація у Polybar (X11: i3, bspwm, Openbox)
1. Встановіть модуль: `./install.sh --polybar`
2. Додайте у `~/.config/polybar/config.ini`:
   ```ini
   include-file = ~/.local/share/ua-airraid-bar/polybar/module.ini
   ```
   та додайте `ua-airraid` у `modules-right`.

### Активація в Eww
1. Встановіть модуль: `./install.sh --eww`
2. Підключіть `~/.local/share/ua-airraid-bar/eww/ua_airraid.yuck` у `~/.config/eww/eww.yuck`, вставте `(ua_airraid_widget)` у бар та імпортуйте `ua_airraid.scss` у `eww.scss`.

### Активація в Ironbar
1. Встановіть модуль: `./install.sh --ironbar`
2. Скопіюйте блок із `~/.local/share/ua-airraid-bar/ironbar/module.toml` у `~/.config/ironbar/config.toml` та стилі з `style.css`.

### Активація в ashell
1. Встановіть модуль: `./install.sh --ashell`
2. Додайте `"UAAirRaid"` у `[modules]` вашого `~/.config/ashell/config.toml` та скопіюйте `[[CustomModule]]` і `[CustomModule.icons]` із `~/.local/share/ua-airraid-bar/ashell/module.toml`.

### Активація в KDE Plasma 6
1. Встановіть плазмоїд: `./install.sh --plasma6`
2. Клацніть ПКМ по панелі → **Режим редагування → Додати віджети → UA Air Raid Alert**.
3. Клацніть ПКМ по віджету → **Налаштувати**, щоб обрати область / район / громаду, інтервал, тривалість у панелі та власні звуки.

### Активація в GNOME Shell (45–48)
1. Встановіть розширення: `./install.sh --gnome` *(потрібен `glib-compile-schemas` для компіляції схеми GSettings)*.
2. Перезайдіть у сесію (на Wayland це потрібно, щоб GNOME побачив нове розширення).
3. Увімкніть: `gnome-extensions enable ua-airraid@thecapibara.github.io`
4. Налаштуйте: `gnome-extensions prefs ua-airraid@thecapibara.github.io`

### Активація у Cinnamon / XFCE / MATE (System Tray / AppIndicator)
1. Встановіть залежності трею (за потреби):
   - **Ubuntu / Mint:** `sudo apt install python3-gi gir1.2-gtk-3.0 gir1.2-ayatanaappindicator3-0.1`
   - **Fedora / RHEL:** `sudo dnf install python3-gobject gtk3 libayatana-appindicator-gtk3`
   - **Arch Linux:** `sudo pacman -S python-gobject gtk3 libayatana-appindicator`
   - **openSUSE:** `sudo zypper install python3-gobject gtk3 typelib-1_0-AyatanaAppIndicator3-0_1`
2. Встановіть аплет: `./install.sh --tray`
3. Запустіть `ua-airraid-tray` (автозапуск уже додано у `~/.config/autostart/ua-airraid-tray.desktop`).

---

## Можливості та налаштування

- **Вибір локації:** пошук серед усіх областей, районів і громад України. Тривога області автоматично успадковується районами й громадами.
- **Детальний статус:** час початку й тривалість (або час останнього відбою), типи загроз, статистика червоних/жовтих по Україні, кнопка «Оновити» та тестові кнопки.
- **Розумні сповіщення зі звуком** на переходах `відбій → жовтий`, `відбій → червоний`, `жовтий → червоний`, `червоний → жовтий` та `тривога → відбій`. Без хибних спрацьовувань при першому запуску або короткому зникненні інтернету.
- **Власні звуки:** окремі файли для червоної, жовтої тривоги та відбою (WAV/OGG/FLAC/MP3/OPUS) з автоматичним fallback на вбудовані сигнали (`alert_red.wav`, `alert_yellow.wav`, `all_clear.wav`).

---

## Структура репозиторію

```text
AirRaidBar/
├── docs/
│   └── screenshot.png            # Скріншот вікна статусу
├── install.sh                    # Крос-дистрибутивний інсталятор
├── shared/
│   ├── ua_airraid_bar.py         # Спільний streaming/polling runner (SIGUSR1)
│   ├── sounds/                   # Вбудовані WAV-сигнали (red / yellow / all-clear)
│   └── regions_snapshot.json     # Офлайн-знімок областей, районів і громад
├── noctalia-scripted/            # Скриптовий віджет для Noctalia v5 (без Plugins API)
├── noctalia/                     # Нативний плагін для Noctalia v5 (із Plugins API)
├── dms/                          # Нативний плагін для DMS 1.x / 2.x (Quickshell QML)
├── waybar/                       # Кастомний JSON-модуль для Waybar
│   ├── ua_airraid_waybar.py
│   ├── config.jsonc.snippet
│   └── style.css
├── polybar/                      # Модуль custom/script для Polybar (X11)
│   └── module.ini
├── eww/                          # Yuck-віджет + SCSS для Eww
│   ├── ua_airraid.yuck
│   └── ua_airraid.scss
├── ironbar/                      # Custom-модуль (TOML + CSS) для Ironbar
│   ├── module.toml
│   └── style.css
├── ashell/                       # CustomModule (TOML) для ashell
│   └── module.toml
├── plasma6/                      # Нативний плазмоїд для KDE Plasma 6
│   ├── metadata.json
│   └── contents/ (config/, ui/)
├── gnome/                        # Розширення для GNOME Shell 45–48 (ESM)
│   ├── metadata.json
│   ├── extension.js
│   ├── prefs.js
│   ├── logic.js
│   ├── stylesheet.css
│   └── schemas/
└── tray/                         # Універсальний System Tray / AppIndicator
    ├── ua_airraid_tray.py
    ├── ua-airraid-tray.desktop
    └── icons/
```

---

## Важливе застереження

Віджет отримує дані з відкритого сервісу `siren.pp.ua v3` і призначений для зручного інформування на робочому столі. **Він не замінює офіційні сирени чи сповіщення цивільного захисту / ДСНС.** Завжди орієнтуйтеся на офіційні канали оповіщення.

## Ліцензія

Поширюється під ліцензією [MIT](LICENSE).
