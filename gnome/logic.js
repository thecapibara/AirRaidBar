export const API_BASE = 'https://siren.pp.ua/api/v3';

export const COLORS = {
    clear: '#22c55e',
    yellow: '#eab308',
    red: '#ef4444',
    offline: '#9ca3af',
};

export const LEVEL_RANK = {
    clear: 0,
    yellow: 1,
    red: 2,
};

export const THREAT_LABELS_UK = {
    AIR: 'Повітряна тривога',
    ARTILLERY: 'Загроза артобстрілу',
    URBAN_FIGHTS: 'Вуличні бої',
    CHEMICAL: 'Хімічна загроза',
    NUCLEAR: 'Радіаційна загроза',
};

export const SOUND_PLAY_SH =
    'c="$1"; d="$2"; ' +
    'case "$c" in "~/"*) c="$HOME/${c#~/}" ;; esac; ' +
    'f="$d"; if [ -n "$c" ] && [ -r "$c" ]; then f="$c"; fi; ' +
    '[ -n "$f" ] && [ -r "$f" ] || exit 0; ' +
    'if command -v pw-play >/dev/null 2>&1; then pw-play "$f"; ' +
    'elif command -v paplay >/dev/null 2>&1; then paplay "$f"; ' +
    'elif command -v canberra-gtk-play >/dev/null 2>&1; then canberra-gtk-play -f "$f"; ' +
    'elif command -v aplay >/dev/null 2>&1; then aplay -q "$f"; ' +
    'elif command -v ffplay >/dev/null 2>&1; then ffplay -nodisp -autoexit -loglevel quiet "$f"; ' +
    'fi';

export function levelLabelUk(level, loading) {
    if (loading)
        return 'Завантаження…';
    if (level === 'red')
        return 'Червоний рівень тривоги';
    if (level === 'yellow')
        return 'Жовтий рівень тривоги';
    if (level === 'clear')
        return 'Немає тривоги';
    return "Немає зв'язку";
}

export function levelDescUk(level, loading) {
    if (loading)
        return 'Отримуємо актуальний статус…';
    if (level === 'red')
        return 'Ракетна небезпека або масована атака! Негайно в укриття.';
    if (level === 'yellow')
        return 'Підвищена увага — загроза ударних БПЛА.';
    if (level === 'clear')
        return 'Активних загроз для обраної локації не зафіксовано.';
    return 'Не вдалося отримати дані від siren.pp.ua.';
}

export function formatThreatsUk(types) {
    if (!Array.isArray(types) || types.length === 0)
        return '';
    return types.map(t => THREAT_LABELS_UK[t] || t).join(', ');
}

export function parseIsoMs(str) {
    if (!str || typeof str !== 'string')
        return 0;
    const ms = Date.parse(str);
    return Number.isNaN(ms) ? 0 : ms;
}

export function parseRegionStatus(jsonArray, fallbackName) {
    if (!Array.isArray(jsonArray) || jsonArray.length === 0)
        return null;
    const entry = jsonArray[0];
    if (!entry || typeof entry !== 'object')
        return null;

    const activeAlerts = entry.activeAlerts;
    let level = 'clear';
    const typesSet = new Set();
    let startedAtMs = 0;

    if (Array.isArray(activeAlerts)) {
        for (const alert of activeAlerts) {
            if (!alert || typeof alert !== 'object')
                continue;
            if (alert.type && typeof alert.type === 'string')
                typesSet.add(alert.type);

            let alertLevel = 'red';
            const levels = alert.activeAlertLevels;
            if (Array.isArray(levels) && levels.length > 0) {
                let bestRank = -1;
                for (const lv of levels) {
                    const raw = lv?.alertLevel ? String(lv.alertLevel).toLowerCase() : '';
                    const cand = raw === 'yellow' ? 'yellow' : 'red';
                    if (LEVEL_RANK[cand] > bestRank) {
                        bestRank = LEVEL_RANK[cand];
                        alertLevel = cand;
                    }
                    const createdMs = lv ? parseIsoMs(lv.createdAt) : 0;
                    if (createdMs > 0 && (startedAtMs === 0 || createdMs < startedAtMs))
                        startedAtMs = createdMs;
                }
            }

            const alertUpdatedMs = parseIsoMs(alert.lastUpdate);
            if (startedAtMs === 0 && alertUpdatedMs > 0)
                startedAtMs = alertUpdatedMs;

            if (LEVEL_RANK[alertLevel] > LEVEL_RANK[level])
                level = alertLevel;
        }
    }

    const types = Array.from(typesSet).sort();
    const lastUpdateMs = parseIsoMs(entry.lastUpdate);
    if (level !== 'clear' && startedAtMs === 0)
        startedAtMs = lastUpdateMs;

    return {
        regionId: entry.regionId !== undefined ? String(entry.regionId) : '',
        regionName: entry.regionName ? String(entry.regionName) : (fallbackName || ''),
        regionType: entry.regionType ? String(entry.regionType) : '',
        level,
        types,
        startedAtMs,
        lastUpdateMs,
    };
}

export function parseNationwideSummary(jsonArray) {
    if (!Array.isArray(jsonArray))
        return null;
    let redCount = 0;
    let yellowCount = 0;
    let totalAreas = 0;

    for (const entry of jsonArray) {
        if (!entry || !Array.isArray(entry.activeAlerts) || entry.activeAlerts.length === 0)
            continue;
        let highest = 'clear';
        for (const alert of entry.activeAlerts) {
            let alertLevel = 'red';
            const levels = alert?.activeAlertLevels;
            if (Array.isArray(levels) && levels.length > 0) {
                let bestRank = -1;
                for (const lv of levels) {
                    const raw = lv?.alertLevel ? String(lv.alertLevel).toLowerCase() : '';
                    const cand = raw === 'yellow' ? 'yellow' : 'red';
                    if (LEVEL_RANK[cand] > bestRank) {
                        bestRank = LEVEL_RANK[cand];
                        alertLevel = cand;
                    }
                }
            }
            if (LEVEL_RANK[alertLevel] > LEVEL_RANK[highest])
                highest = alertLevel;
        }
        if (highest === 'red') {
            redCount++;
            totalAreas++;
        } else if (highest === 'yellow') {
            yellowCount++;
            totalAreas++;
        }
    }

    return {redCount, yellowCount, totalAreas};
}

export function formatDurationUk(ms) {
    if (typeof ms !== 'number' || Number.isNaN(ms) || ms < 0)
        return '';
    const totalSec = Math.floor(ms / 1000);
    if (totalSec < 60)
        return '<1 хв';
    const mins = Math.floor(totalSec / 60);
    if (mins < 60)
        return `${mins} хв`;
    const hours = Math.floor(mins / 60);
    const remMins = mins % 60;
    if (hours < 24)
        return remMins === 0 ? `${hours} г` : `${hours} г ${remMins} хв`;
    const days = Math.floor(hours / 24);
    const remHours = hours % 24;
    return remHours === 0 ? `${days} д` : `${days} д ${remHours} г`;
}

function pad2(n) {
    return n < 10 ? `0${n}` : String(n);
}

export function formatLocalTimeUk(ms, nowMs) {
    if (!ms || ms <= 0)
        return '—';
    const dt = new Date(ms);
    const ref = new Date(nowMs && nowMs > 0 ? nowMs : ms);
    const timeStr = `${pad2(dt.getHours())}:${pad2(dt.getMinutes())}`;
    if (dt.getFullYear() === ref.getFullYear() &&
        dt.getMonth() === ref.getMonth() &&
        dt.getDate() === ref.getDate()) {
        return timeStr;
    }
    return `${pad2(dt.getDate())}.${pad2(dt.getMonth() + 1)} ${timeStr}`;
}

export function buildTestNotification(soundKey, regionName) {
    const name = regionName || 'Обраний регіон';
    if (soundKey === 'red') {
        return {
            title: 'Тестове сповіщення про тривогу (Червоний рівень)',
            body: `Це тестове сповіщення про повітряну тривогу для ${name}. Реальної загрози немає — перевірка сповіщення та звуку.`,
            urgency: 'critical',
            soundKey: 'red',
        };
    }
    if (soundKey === 'yellow') {
        return {
            title: 'Тестове сповіщення про тривогу (Жовтий рівень)',
            body: `Це тестове сповіщення про жовтий рівень тривоги для ${name}. Реальної загрози немає — перевірка сповіщення та звуку.`,
            urgency: 'normal',
            soundKey: 'yellow',
        };
    }
    return {
        title: 'Тестове сповіщення про відбій тривоги',
        body: `Це тестове сповіщення про відбій повітряної тривоги для ${name}. Перевірка сповіщення та звуку.`,
        urgency: 'normal',
        soundKey: 'clear',
    };
}

export function classifyTransition(prevLevel, nextLevel, regionName, durationMs) {
    if (!prevLevel || prevLevel === 'offline' || nextLevel === 'offline' || prevLevel === nextLevel)
        return {shouldNotify: false};
    const name = regionName || 'Обраний регіон';
    if (nextLevel === 'red') {
        return {
            shouldNotify: true,
            title: prevLevel === 'yellow' ? 'Підвищення: ЧЕРВОНА ТРИВОГА' : 'ЧЕРВОНИЙ РІВЕНЬ ТРИВОГИ',
            body: `${name} — ракетна небезпека або масована атака. Негайно прямуйте в укриття.`,
            urgency: 'critical',
            soundKey: 'red',
        };
    }
    if (nextLevel === 'yellow') {
        return {
            shouldNotify: true,
            title: prevLevel === 'red' ? 'Рівень знижено до жовтого' : 'Жовтий рівень тривоги',
            body: `${name} — загроза ударних БПЛА. Будьте пильними.`,
            urgency: 'normal',
            soundKey: 'yellow',
        };
    }
    let body = `${name} — тривогу скасовано.`;
    if (durationMs && durationMs > 0)
        body = `${name} — тривогу скасовано (тривала ${formatDurationUk(durationMs)}).`;
    return {
        shouldNotify: true,
        title: 'Відбій тривоги',
        body,
        urgency: 'normal',
        soundKey: 'clear',
    };
}

export function flattenRegions(regionsObj) {
    const list = [];
    if (!regionsObj || !Array.isArray(regionsObj.states))
        return list;
    for (const st of regionsObj.states) {
        if (!st || st.regionId === undefined || !st.regionName)
            continue;
        const stId = String(st.regionId);
        const stName = String(st.regionName);
        list.push({
            id: stId,
            name: stName,
            type: 'State',
            parentOblast: '',
            parentDistrict: '',
            label: stName,
            searchKey: stName.toLowerCase(),
        });
        if (Array.isArray(st.regionChildIds)) {
            for (const dist of st.regionChildIds) {
                if (!dist || dist.regionId === undefined || !dist.regionName)
                    continue;
                const dId = String(dist.regionId);
                const dName = String(dist.regionName);
                list.push({
                    id: dId,
                    name: dName,
                    type: 'District',
                    parentOblast: stName,
                    parentDistrict: '',
                    label: `${dName} (${stName})`,
                    searchKey: `${dName} ${stName}`.toLowerCase(),
                });
                if (Array.isArray(dist.regionChildIds)) {
                    for (const comm of dist.regionChildIds) {
                        if (!comm || comm.regionId === undefined || !comm.regionName)
                            continue;
                        const cId = String(comm.regionId);
                        const cName = String(comm.regionName);
                        list.push({
                            id: cId,
                            name: cName,
                            type: 'Community',
                            parentOblast: stName,
                            parentDistrict: dName,
                            label: `${cName} (${dName}, ${stName})`,
                            searchKey: `${cName} ${dName} ${stName}`.toLowerCase(),
                        });
                    }
                }
            }
        }
    }
    return list;
}

export function filterRegions(regions, query, limit = 40) {
    const q = String(query || '').trim().toLowerCase();
    const out = [];
    for (const item of regions) {
        if (!q || item.searchKey.includes(q) || item.id === q) {
            out.push(item);
            if (out.length >= limit)
                break;
        }
    }
    return out;
}
