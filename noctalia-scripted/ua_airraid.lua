barWidget.define({
    label = "UA Air Raid Alert",
    version = "1.0.0",
    icon = "circle-filled",
    description = "Статус повітряної тривоги в Україні (червоний / жовтий / відбій) — siren.pp.ua v3",
    settings = {
        {
            key = "region_id",
            type = "select",
            label = "Регіон / район",
            default = "31",
            description = "Оберіть область, місто або район (тривога області автоматично успадковується районами).",
            options = {
            { value = "19", label = "Полтавська область" },
            { value = "108", label = "Миргородський район (Полтавська область)" },
            { value = "109", label = "Полтавський район (Полтавська область)" },
            { value = "107", label = "Кременчуцький район (Полтавська область)" },
            { value = "106", label = "Лубенський район (Полтавська область)" },
            { value = "9999", label = "Автономна Республіка Крим" },
            { value = "24", label = "Черкаська область" },
            { value = "150", label = "Звенигородський район (Черкаська область)" },
            { value = "152", label = "Черкаський район (Черкаська область)" },
            { value = "151", label = "Уманський район (Черкаська область)" },
            { value = "153", label = "Золотоніський район (Черкаська область)" },
            { value = "28", label = "Донецька область" },
            { value = "56", label = "Покровський район (Донецька область)" },
            { value = "49", label = "Кальміуський район (Донецька область)" },
            { value = "50", label = "Краматорський район (Донецька область)" },
            { value = "51", label = "Горлівський район (Донецька область)" },
            { value = "52", label = "Маріупольський район (Донецька область)" },
            { value = "53", label = "Донецький район (Донецька область)" },
            { value = "54", label = "Бахмутський район (Донецька область)" },
            { value = "55", label = "Волноваський район (Донецька область)" },
            { value = "15", label = "Кіровоградська область" },
            { value = "83", label = "Новоукраїнський район (Кіровоградська область)" },
            { value = "80", label = "Олександрійський район (Кіровоградська область)" },
            { value = "81", label = "Кропивницький район (Кіровоградська область)" },
            { value = "82", label = "Голованівський район (Кіровоградська область)" },
            { value = "17", label = "Миколаївська область" },
            { value = "96", label = "Баштанський район (Миколаївська область)" },
            { value = "95", label = "Вознесенський район (Миколаївська область)" },
            { value = "98", label = "Миколаївський район (Миколаївська область)" },
            { value = "97", label = "Первомайський район (Миколаївська область)" },
            { value = "11", label = "Закарпатська область" },
            { value = "66", label = "Ужгородський район (Закарпатська область)" },
            { value = "63", label = "Рахівський район (Закарпатська область)" },
            { value = "61", label = "Берегівський район (Закарпатська область)" },
            { value = "64", label = "Тячівський район (Закарпатська область)" },
            { value = "62", label = "Хустський район (Закарпатська область)" },
            { value = "65", label = "Мукачівський район (Закарпатська область)" },
            { value = "8", label = "Волинська область" },
            { value = "38", label = "Володимир-Волинський район (Волинська область)" },
            { value = "41", label = "Камінь-Каширський район (Волинська область)" },
            { value = "39", label = "Луцький район (Волинська область)" },
            { value = "40", label = "Ковельський район (Волинська область)" },
            { value = "20", label = "Сумська область" },
            { value = "116", label = "Роменський район (Сумська область)" },
            { value = "115", label = "Шосткинський район (Сумська область)" },
            { value = "117", label = "Конотопський район (Сумська область)" },
            { value = "114", label = "Сумський район (Сумська область)" },
            { value = "118", label = "Охтирський район (Сумська область)" },
            { value = "4", label = "Вінницька область" },
            { value = "33", label = "Могилів-Подільський район (Вінницька область)" },
            { value = "32", label = "Тульчинський район (Вінницька область)" },
            { value = "35", label = "Жмеринський район (Вінницька область)" },
            { value = "37", label = "Гайсинський район (Вінницька область)" },
            { value = "36", label = "Вінницький район (Вінницька область)" },
            { value = "34", label = "Хмільницький район (Вінницька область)" },
            { value = "23", label = "Херсонська область" },
            { value = "129", label = "Бериславський район (Херсонська область)" },
            { value = "133", label = "Генічеський район (Херсонська область)" },
            { value = "131", label = "Каховський район (Херсонська область)" },
            { value = "130", label = "Скадовський район (Херсонська область)" },
            { value = "132", label = "Херсонський район (Херсонська область)" },
            { value = "926", label = "м. Миколаїв та Миколаївська територіальна громада" },
            { value = "18", label = "Одеська область" },
            { value = "103", label = "Роздільнянський район (Одеська область)" },
            { value = "100", label = "Березівський район (Одеська область)" },
            { value = "102", label = "Білгород-Дністровський район (Одеська область)" },
            { value = "101", label = "Ізмаїльський район (Одеська область)" },
            { value = "105", label = "Болградський район (Одеська область)" },
            { value = "99", label = "Подільський район (Одеська область)" },
            { value = "104", label = "Одеський район (Одеська область)" },
            { value = "25", label = "Чернігівська область" },
            { value = "143", label = "Прилуцький район (Чернігівська область)" },
            { value = "141", label = "Новгород-Сіверський район (Чернігівська область)" },
            { value = "140", label = "Чернігівський район (Чернігівська область)" },
            { value = "142", label = "Ніжинський район (Чернігівська область)" },
            { value = "144", label = "Корюківський район (Чернігівська область)" },
            { value = "13", label = "Івано-Франківська область" },
            { value = "69", label = "Косівський район (Івано-Франківська область)" },
            { value = "71", label = "Калуський район (Івано-Франківська область)" },
            { value = "72", label = "Надвірнянський район (Івано-Франківська область)" },
            { value = "67", label = "Верховинський район (Івано-Франківська область)" },
            { value = "70", label = "Коломийський район (Івано-Франківська область)" },
            { value = "68", label = "Івано-Франківський район (Івано-Франківська область)" },
            { value = "3", label = "Хмельницька область" },
            { value = "135", label = "Кам’янець-Подільський район (Хмельницька область)" },
            { value = "136", label = "Шепетівський район (Хмельницька область)" },
            { value = "134", label = "Хмельницький район (Хмельницька область)" },
            { value = "21", label = "Тернопільська область" },
            { value = "121", label = "Чортківський район (Тернопільська область)" },
            { value = "119", label = "Тернопільський район (Тернопільська область)" },
            { value = "120", label = "Кременецький район (Тернопільська область)" },
            { value = "26", label = "Чернівецька область" },
            { value = "139", label = "Дністровський район (Чернівецька область)" },
            { value = "137", label = "Чернівецький район (Чернівецька область)" },
            { value = "138", label = "Вижницький район (Чернівецька область)" },
            { value = "14", label = "Київська область" },
            { value = "74", label = "Вишгородський район (Київська область)" },
            { value = "79", label = "Броварський район (Київська область)" },
            { value = "78", label = "Бориспільський район (Київська область)" },
            { value = "76", label = "Обухівський район (Київська область)" },
            { value = "77", label = "Фастівський район (Київська область)" },
            { value = "73", label = "Білоцерківський район (Київська область)" },
            { value = "75", label = "Бучанський район (Київська область)" },
            { value = "5", label = "Рівненська область" },
            { value = "110", label = "Вараський район (Рівненська область)" },
            { value = "113", label = "Сарненський район (Рівненська область)" },
            { value = "112", label = "Рівненський район (Рівненська область)" },
            { value = "111", label = "Дубенський район (Рівненська область)" },
            { value = "16", label = "Луганська область" },
            { value = "86", label = "Старобільський район (Луганська область)" },
            { value = "85", label = "Сватівський район (Луганська область)" },
            { value = "84", label = "Сєвєродонецький район (Луганська область)" },
            { value = "87", label = "Щастинський район (Луганська область)" },
            { value = "27", label = "Львівська область" },
            { value = "92", label = "Шептицький район (Львівська область)" },
            { value = "88", label = "Самбірський район (Львівська область)" },
            { value = "91", label = "Дрогобицький район (Львівська область)" },
            { value = "93", label = "Яворівський район (Львівська область)" },
            { value = "89", label = "Стрийський район (Львівська область)" },
            { value = "90", label = "Львівський район (Львівська область)" },
            { value = "94", label = "Золочівський район (Львівська область)" },
            { value = "10", label = "Житомирська область" },
            { value = "57", label = "Бердичівський район (Житомирська область)" },
            { value = "60", label = "Звягельський район (Житомирська область)" },
            { value = "58", label = "Коростенський район (Житомирська область)" },
            { value = "59", label = "Житомирський район (Житомирська область)" },
            { value = "9", label = "Дніпропетровська область" },
            { value = "45", label = "Павлоградський район (Дніпропетровська область)" },
            { value = "48", label = "Синельниківський район (Дніпропетровська область)" },
            { value = "43", label = "Самарівський район (Дніпропетровська область)" },
            { value = "42", label = "Кам’янський район (Дніпропетровська область)" },
            { value = "46", label = "Криворізький район (Дніпропетровська область)" },
            { value = "44", label = "Дніпровський район (Дніпропетровська область)" },
            { value = "47", label = "Нікопольський район (Дніпропетровська область)" },
            { value = "22", label = "Харківська область" },
            { value = "122", label = "Чугуївський район (Харківська область)" },
            { value = "125", label = "Ізюмський район (Харківська область)" },
            { value = "128", label = "Лозівський район (Харківська область)" },
            { value = "123", label = "Куп’янський район (Харківська область)" },
            { value = "127", label = "Красноградський район (Харківська область)" },
            { value = "124", label = "Харківський район (Харківська область)" },
            { value = "126", label = "Богодухівський район (Харківська область)" },
            { value = "12", label = "Запорізька область" },
            { value = "146", label = "Василівський район (Запорізька область)" },
            { value = "147", label = "Бердянський район (Запорізька область)" },
            { value = "145", label = "Пологівський район (Запорізька область)" },
            { value = "148", label = "Мелітопольський район (Запорізька область)" },
            { value = "149", label = "Запорізький район (Запорізька область)" },
            { value = "564", label = "м. Запоріжжя та Запорізька територіальна громада" },
            { value = "31", label = "м. Київ" },
            { value = "1293", label = "м. Харків та Харківська територіальна громада" },
            { value = "0", label = "Тестовий регіон" },
            },
        },
        {
            key = "custom_region_id",
            type = "string",
            label = "ID громади (необов'язково)",
            default = "",
            description = "Якщо заповнено, перевизначає вибір вище (зручно для конкретної громади).",
        },
        {
            key = "poll_interval",
            type = "int",
            label = "Інтервал оновлення (сек)",
            default = 15,
            min = 10,
            max = 60,
        },
        {
            key = "show_duration",
            type = "bool",
            label = "Показувати тривалість у барі",
            default = false,
            description = "Відображає поруч із кружком тривалість активної тривоги (наприклад, 14 хв).",
        },
        {
            key = "notify_enabled",
            type = "bool",
            label = "Сповіщення при зміні стану",
            default = true,
            description = "Сповіщення при тривозі (жовтий/червоний), зміні рівня та відбої.",
        },
        {
            key = "notify_critical_red",
            type = "bool",
            label = "Критичне сповіщення для червоного рівня",
            default = true,
            visible_when = { key = "notify_enabled", values = { "true" } },
        },
        {
            key = "sound_enabled",
            type = "bool",
            label = "Звукові сигнали",
            default = true,
        },
        {
            key = "sound_red",
            type = "file",
            label = "Звук червоної тривоги",
            default = "",
            description = "Залиште порожнім для вбудованого сигналу (alert_red.wav).",
            visible_when = { key = "sound_enabled", values = { "true" } },
        },
        {
            key = "sound_yellow",
            type = "file",
            label = "Звук жовтої тривоги",
            default = "",
            description = "Залиште порожнім для вбудованого сигналу (alert_yellow.wav).",
            visible_when = { key = "sound_enabled", values = { "true" } },
        },
        {
            key = "sound_clear",
            type = "file",
            label = "Звук відбою",
            default = "",
            description = "Залиште порожнім для вбудованого сигналу (all_clear.wav).",
            visible_when = { key = "sound_enabled", values = { "true" } },
        },
        {
            key = "test_notification",
            type = "select",
            label = "Тест сповіщення",
            default = "off",
            description = "Оберіть рівень для миттєвої перевірки тестового сповіщення та звуку (потім поверніть на «Вимкнено»).",
            options = {
                { value = "off", label = "Вимкнено" },
                { value = "red", label = "Тест: Червона тривога" },
                { value = "yellow", label = "Тест: Жовта тривога" },
                { value = "clear", label = "Тест: Відбій тривоги" },
            },
        },
    },
})

-- Native Noctalia v5 scripted bar widget (pre-plugin builds).
-- Calls ~/.local/share/ua-airraid/ua_airraid_helper.py asynchronously.

local HOME = noctalia.getenv("HOME") or ""
local XDG_DATA = noctalia.getenv("XDG_DATA_HOME")
if not XDG_DATA or XDG_DATA == "" then
    XDG_DATA = HOME .. "/.local/share"
end
local DATA_DIR = XDG_DATA .. "/ua-airraid"
local HELPER = DATA_DIR .. "/ua_airraid_helper.py"
local POPUP = DATA_DIR .. "/ua_airraid_popup.py"

local pollInFlight = false
local lastPollSec = 0
local lastTestSetting = nil
local lastColor = "#9ca3af"
local lastDuration = ""
local lastTooltip = "Повітряна тривога\nЗавантаження…"

local function cfg(key, default)
    local v = barWidget.getConfig(key, default)
    if v == nil then
        return default
    end
    return v
end

local function shQuote(s)
    local str = tostring(s or "")
    return "'" .. string.gsub(str, "'", "'\\''") .. "'"
end

local function activeRegionId()
    local custom = tostring(cfg("custom_region_id", "") or "")
    custom = string.gsub(custom, "^%s+", "")
    custom = string.gsub(custom, "%s+$", "")
    if custom ~= "" then
        return custom
    end
    local sel = tostring(cfg("region_id", "31") or "31")
    if sel == "" then
        return "31"
    end
    return sel
end

local function unescapeKv(s)
    local out = string.gsub(s or "", "\\n", "\n")
    out = string.gsub(out, "\\\\", "\\")
    return out
end

local function parseKv(stdout)
    local map = {}
    if type(stdout) ~= "string" then
        return map
    end
    for line in string.gmatch(stdout, "[^\n]+") do
        local eq = string.find(line, "=", 1, true)
        if eq then
            local k = string.sub(line, 1, eq - 1)
            local v = string.sub(line, eq + 1)
            map[k] = unescapeKv(v)
        end
    end
    return map
end

local function applyDisplay()
    barWidget.setGlyph("circle-filled")
    barWidget.setGlyphColor(lastColor, "script")
    local showDur = cfg("show_duration", false) == true
    if showDur and lastDuration ~= "" then
        barWidget.setText(lastDuration)
        barWidget.setColor(lastColor, "script")
    else
        barWidget.setText("")
    end
    barWidget.setTooltip(lastTooltip)
end

local function boolArg(v)
    return v and "1" or "0"
end

local function runTest(kind)
    local cmd = "python3 " .. shQuote(HELPER)
        .. " test"
        .. " --kind " .. shQuote(kind)
        .. " --region-id " .. shQuote(activeRegionId())
        .. " --data-dir " .. shQuote(DATA_DIR)
        .. " --critical-red " .. boolArg(cfg("notify_critical_red", true) == true)
        .. " --sound-red " .. shQuote(cfg("sound_red", ""))
        .. " --sound-yellow " .. shQuote(cfg("sound_yellow", ""))
        .. " --sound-clear " .. shQuote(cfg("sound_clear", ""))
    noctalia.runAsync(cmd, function(res)
        if not res or type(res.stdout) ~= "string" then
            return
        end
        local kv = parseKv(res.stdout)
        -- Fallback to Noctalia's built-in notification if notify-send wasn't found.
        if kv.NOTIFY_SEND ~= "1" and kv.TITLE and kv.BODY then
            if kind == "red" then
                noctalia.notifyError(kv.TITLE, kv.BODY)
            else
                noctalia.notify(kv.TITLE, kv.BODY)
            end
        end
    end, 10000)
end

local function runPoll(force)
    if pollInFlight then
        return
    end
    local now = os.time()
    local interval = tonumber(cfg("poll_interval", 15)) or 15
    if interval < 10 then
        interval = 10
    end
    if not force and lastPollSec > 0 and (now - lastPollSec) < interval then
        return
    end

    pollInFlight = true
    lastPollSec = now

    local cmd = "python3 " .. shQuote(HELPER)
        .. " poll"
        .. " --region-id " .. shQuote(activeRegionId())
        .. " --data-dir " .. shQuote(DATA_DIR)
        .. " --notify " .. boolArg(cfg("notify_enabled", true) == true)
        .. " --critical-red " .. boolArg(cfg("notify_critical_red", true) == true)
        .. " --sound " .. boolArg(cfg("sound_enabled", true) == true)
        .. " --sound-red " .. shQuote(cfg("sound_red", ""))
        .. " --sound-yellow " .. shQuote(cfg("sound_yellow", ""))
        .. " --sound-clear " .. shQuote(cfg("sound_clear", ""))
    if force then
        cmd = cmd .. " --force-summary"
    end

    local ok = noctalia.runAsync(cmd, function(res)
        pollInFlight = false
        if not res or res.exitCode ~= 0 or type(res.stdout) ~= "string" then
            lastColor = "#9ca3af"
            lastDuration = ""
            lastTooltip = "Повітряна тривога\nПомилка запуску helper-скрипта"
            applyDisplay()
            return
        end
        local kv = parseKv(res.stdout)
        lastColor = kv.COLOR or "#9ca3af"
        lastDuration = kv.DURATION or ""
        lastTooltip = kv.TOOLTIP or "Повітряна тривога"
        applyDisplay()
    end, 15000)

    if not ok then
        pollInFlight = false
    end
end

function update()
    local curTest = tostring(cfg("test_notification", "off") or "off")
    if lastTestSetting == nil then
        lastTestSetting = curTest
    elseif curTest ~= lastTestSetting then
        lastTestSetting = curTest
        if curTest == "red" or curTest == "yellow" or curTest == "clear" then
            runTest(curTest)
        end
    end

    applyDisplay()
    runPoll(false)
end

function onClick()
    local cmd = "python3 " .. shQuote(POPUP)
        .. " --region-id " .. shQuote(activeRegionId())
        .. " --data-dir " .. shQuote(DATA_DIR)
        .. " --notify " .. boolArg(cfg("notify_enabled", true) == true)
        .. " --critical-red " .. boolArg(cfg("notify_critical_red", true) == true)
        .. " --sound " .. boolArg(cfg("sound_enabled", true) == true)
        .. " --sound-red " .. shQuote(cfg("sound_red", ""))
        .. " --sound-yellow " .. shQuote(cfg("sound_yellow", ""))
        .. " --sound-clear " .. shQuote(cfg("sound_clear", ""))
    noctalia.runAsync(cmd)
end

function onMiddleClick()
    runPoll(true)
end

function onRightClick()
    noctalia.runAsync("noctalia msg settings-toggle")
end

barWidget.setUpdateInterval(5000)
lastTestSetting = tostring(cfg("test_notification", "off") or "off")
applyDisplay()
runPoll(true)
