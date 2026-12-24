.pragma library

var COLORS = {
    clear: "#22c55e",
    yellow: "#eab308",
    red: "#ef4444",
    offline: "#9ca3af"
};

var LEVEL_RANK = {
    clear: 0,
    yellow: 1,
    red: 2
};

var THREAT_LABELS_UK = {
    AIR: "Повітряна тривога",
    ARTILLERY: "Загроза артобстрілу",
    URBAN_FIGHTS: "Вуличні бої",
    CHEMICAL: "Хімічна загроза",
    NUCLEAR: "Радіаційна загроза"
};

function levelLabelUk(level, loading) {
    if (loading)
        return "Завантаження…";
    if (level === "red")
        return "Червоний рівень тривоги";
    if (level === "yellow")
        return "Жовтий рівень тривоги";
    if (level === "clear")
        return "Немає тривоги";
    return "Немає зв'язку";
}

function levelDescUk(level, loading) {
    if (loading)
        return "Отримуємо актуальний статус…";
    if (level === "red")
        return "Ракетна небезпека або масована атака! Негайно в укриття.";
    if (level === "yellow")
        return "Підвищена увага — загроза ударних БПЛА.";
    if (level === "clear")
        return "Активних загроз для обраної локації не зафіксовано.";
    return "Не вдалося отримати дані від siren.pp.ua.";
}

function formatThreatsUk(types) {
    if (!Array.isArray(types) || types.length === 0)
        return "";
    var out = [];
    for (var i = 0; i < types.length; i++) {
        var t = types[i];
        out.push(THREAT_LABELS_UK[t] || t);
    }
    return out.join(", ");
}

function parseIsoMs(str) {
    if (!str || typeof str !== "string")
        return 0;
    var ms = Date.parse(str);
    return isNaN(ms) ? 0 : ms;
}

function parseRegionStatus(jsonArray, fallbackName) {
    if (!Array.isArray(jsonArray) || jsonArray.length === 0)
        return null;
    var entry = jsonArray[0];
    if (!entry || typeof entry !== "object")
        return null;

    var activeAlerts = entry.activeAlerts;
    var level = "clear";
    var typesMap = {};
    var types = [];
    var startedAtMs = 0;

    if (Array.isArray(activeAlerts)) {
        for (var i = 0; i < activeAlerts.length; i++) {
            var alert = activeAlerts[i];
            if (!alert || typeof alert !== "object")
                continue;

            if (alert.type && typeof alert.type === "string" && !typesMap[alert.type]) {
                typesMap[alert.type] = true;
                types.push(alert.type);
            }

            var alertLevel = "red"; // treat missing level as red for safety
            var levels = alert.activeAlertLevels;
            if (Array.isArray(levels) && levels.length > 0) {
                var bestRank = -1;
                for (var j = 0; j < levels.length; j++) {
                    var lv = levels[j];
                    var raw = (lv && lv.alertLevel) ? String(lv.alertLevel).toLowerCase() : "";
                    var cand = raw === "yellow" ? "yellow" : "red";
                    if (LEVEL_RANK[cand] > bestRank) {
                        bestRank = LEVEL_RANK[cand];
                        alertLevel = cand;
                    }
                    var createdMs = lv ? parseIsoMs(lv.createdAt) : 0;
                    if (createdMs > 0 && (startedAtMs === 0 || createdMs < startedAtMs)) {
                        startedAtMs = createdMs;
                    }
                }
            }

            var alertUpdatedMs = parseIsoMs(alert.lastUpdate);
            if (startedAtMs === 0 && alertUpdatedMs > 0)
                startedAtMs = alertUpdatedMs;

            if (LEVEL_RANK[alertLevel] > LEVEL_RANK[level])
                level = alertLevel;
        }
    }

    types.sort();
    var lastUpdateMs = parseIsoMs(entry.lastUpdate);
    if (level !== "clear" && startedAtMs === 0)
        startedAtMs = lastUpdateMs;

    return {
        regionId: entry.regionId !== undefined ? String(entry.regionId) : "",
        regionName: (entry.regionName && String(entry.regionName).length > 0) ? String(entry.regionName) : (fallbackName || ""),
        regionType: entry.regionType ? String(entry.regionType) : "",
        level: level,
        types: types,
        startedAtMs: startedAtMs,
        lastUpdateMs: lastUpdateMs
    };
}

function parseNationwideSummary(jsonArray) {
    if (!Array.isArray(jsonArray))
        return null;
    var redCount = 0;
    var yellowCount = 0;
    var totalAreas = 0;

    for (var i = 0; i < jsonArray.length; i++) {
        var entry = jsonArray[i];
        if (!entry || !Array.isArray(entry.activeAlerts) || entry.activeAlerts.length === 0)
            continue;

        var highest = "clear";
        for (var j = 0; j < entry.activeAlerts.length; j++) {
            var alert = entry.activeAlerts[j];
            var alertLevel = "red";
            var levels = alert ? alert.activeAlertLevels : null;
            if (Array.isArray(levels) && levels.length > 0) {
                var bestRank = -1;
                for (var k = 0; k < levels.length; k++) {
                    var raw = (levels[k] && levels[k].alertLevel) ? String(levels[k].alertLevel).toLowerCase() : "";
                    var cand = raw === "yellow" ? "yellow" : "red";
                    if (LEVEL_RANK[cand] > bestRank) {
                        bestRank = LEVEL_RANK[cand];
                        alertLevel = cand;
                    }
                }
            }
            if (LEVEL_RANK[alertLevel] > LEVEL_RANK[highest])
                highest = alertLevel;
        }

        if (highest === "red") {
            redCount++;
            totalAreas++;
        } else if (highest === "yellow") {
            yellowCount++;
            totalAreas++;
        }
    }

    return {
        redCount: redCount,
        yellowCount: yellowCount,
        totalAreas: totalAreas
    };
}

function formatDurationUk(ms) {
    if (typeof ms !== "number" || isNaN(ms) || ms < 0)
        return "";
    var totalSec = Math.floor(ms / 1000);
    if (totalSec < 60)
        return "<1 хв";
    var mins = Math.floor(totalSec / 60);
    if (mins < 60)
        return mins + " хв";
    var hours = Math.floor(mins / 60);
    var remMins = mins % 60;
    if (hours < 24)
        return remMins === 0 ? (hours + " г") : (hours + " г " + remMins + " хв");
    var days = Math.floor(hours / 24);
    var remHours = hours % 24;
    return remHours === 0 ? (days + " д") : (days + " д " + remHours + " г");
}

function pad2(n) {
    return n < 10 ? ("0" + n) : String(n);
}

function formatLocalTimeUk(ms, nowMs) {
    if (!ms || ms <= 0)
        return "—";
    var dt = new Date(ms);
    var ref = new Date((nowMs && nowMs > 0) ? nowMs : ms);
    var timeStr = pad2(dt.getHours()) + ":" + pad2(dt.getMinutes());
    if (dt.getFullYear() === ref.getFullYear()
            && dt.getMonth() === ref.getMonth()
            && dt.getDate() === ref.getDate()) {
        return timeStr;
    }
    return pad2(dt.getDate()) + "." + pad2(dt.getMonth() + 1) + " " + timeStr;
}

var SOUND_PLAY_SH = 'c="$1"; d="$2"; '
    + 'case "$c" in "~/"*) c="$HOME/${c#~/}" ;; esac; '
    + 'f="$d"; if [ -n "$c" ] && [ -r "$c" ]; then f="$c"; fi; '
    + '[ -n "$f" ] && [ -r "$f" ] || exit 0; '
    + 'if command -v pw-play >/dev/null 2>&1; then pw-play "$f"; '
    + 'elif command -v paplay >/dev/null 2>&1; then paplay "$f"; '
    + 'elif command -v canberra-gtk-play >/dev/null 2>&1; then canberra-gtk-play -f "$f"; '
    + 'elif command -v aplay >/dev/null 2>&1; then aplay -q "$f"; '
    + 'elif command -v ffplay >/dev/null 2>&1; then ffplay -nodisp -autoexit -loglevel quiet "$f"; '
    + 'fi';

function buildTestNotification(soundKey, regionName) {
    var name = regionName || "Обраний регіон";
    if (soundKey === "red") {
        return {
            title: "Тестове сповіщення про тривогу (Червоний рівень)",
            body: "Це тестове сповіщення про повітряну тривогу для " + name + ". Реальної загрози немає — перевірка сповіщення та звуку.",
            urgency: "critical",
            soundKey: "red"
        };
    }
    if (soundKey === "yellow") {
        return {
            title: "Тестове сповіщення про тривогу (Жовтий рівень)",
            body: "Це тестове сповіщення про жовтий рівень тривоги для " + name + ". Реальної загрози немає — перевірка сповіщення та звуку.",
            urgency: "normal",
            soundKey: "yellow"
        };
    }
    return {
        title: "Тестове сповіщення про відбій тривоги",
        body: "Це тестове сповіщення про відбій повітряної тривоги для " + name + ". Перевірка сповіщення та звуку.",
        urgency: "normal",
        soundKey: "clear"
    };
}

function classifyTransition(prevLevel, nextLevel, regionName, durationMs) {
    if (!prevLevel || prevLevel === "offline" || nextLevel === "offline" || prevLevel === nextLevel) {
        return { shouldNotify: false };
    }
    var name = regionName || "Обраний регіон";
    if (nextLevel === "red") {
        return {
            shouldNotify: true,
            title: prevLevel === "yellow" ? "Підвищення: ЧЕРВОНА ТРИВОГА" : "ЧЕРВОНИЙ РІВЕНЬ ТРИВОГИ",
            body: name + " — ракетна небезпека або масована атака. Негайно прямуйте в укриття.",
            urgency: "critical",
            soundKey: "red"
        };
    }
    if (nextLevel === "yellow") {
        return {
            shouldNotify: true,
            title: prevLevel === "red" ? "Рівень знижено до жовтого" : "Жовтий рівень тривоги",
            body: name + " — загроза ударних БПЛА. Будьте пильними.",
            urgency: "normal",
            soundKey: "yellow"
        };
    }
    var body = name + " — тривогу скасовано.";
    if (durationMs && durationMs > 0)
        body = name + " — тривогу скасовано (тривала " + formatDurationUk(durationMs) + ").";
    return {
        shouldNotify: true,
        title: "Відбій тривоги",
        body: body,
        urgency: "normal",
        soundKey: "clear"
    };
}

function flattenRegions(regionsObj) {
    var list = [];
    if (!regionsObj || !Array.isArray(regionsObj.states))
        return list;
    for (var i = 0; i < regionsObj.states.length; i++) {
        var st = regionsObj.states[i];
        if (!st || st.regionId === undefined || !st.regionName)
            continue;
        var stId = String(st.regionId);
        var stName = String(st.regionName);
        list.push({
            id: stId,
            name: stName,
            type: "State",
            parentOblast: "",
            parentDistrict: "",
            label: stName,
            searchKey: stName.toLowerCase()
        });
        if (Array.isArray(st.regionChildIds)) {
            for (var j = 0; j < st.regionChildIds.length; j++) {
                var dist = st.regionChildIds[j];
                if (!dist || dist.regionId === undefined || !dist.regionName)
                    continue;
                var dId = String(dist.regionId);
                var dName = String(dist.regionName);
                list.push({
                    id: dId,
                    name: dName,
                    type: "District",
                    parentOblast: stName,
                    parentDistrict: "",
                    label: dName + " (" + stName + ")",
                    searchKey: (dName + " " + stName).toLowerCase()
                });
                if (Array.isArray(dist.regionChildIds)) {
                    for (var k = 0; k < dist.regionChildIds.length; k++) {
                        var comm = dist.regionChildIds[k];
                        if (!comm || comm.regionId === undefined || !comm.regionName)
                            continue;
                        var cId = String(comm.regionId);
                        var cName = String(comm.regionName);
                        list.push({
                            id: cId,
                            name: cName,
                            type: "Community",
                            parentOblast: stName,
                            parentDistrict: dName,
                            label: cName + " (" + dName + ", " + stName + ")",
                            searchKey: (cName + " " + dName + " " + stName).toLowerCase()
                        });
                    }
                }
            }
        }
    }
    return list;
}
