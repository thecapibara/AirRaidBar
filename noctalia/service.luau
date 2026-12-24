--!nonstrict
-- Background polling, state machine, notifications, and audio for UA Air Raid Alert (Noctalia v5).

local lib = require("./lib.luau")

noctalia.setUpdateInterval(5000)

local API_BASE = "https://siren.pp.ua/api/v3"
local dataDir = noctalia.pluginDataDir()
local pluginDir = noctalia.pluginDir()
local selectionPath = dataDir ~= nil and (dataDir .. "/selection.json") or nil
local historyPath = dataDir ~= nil and (dataDir .. "/history.json") or nil
local regionsCachePath = dataDir ~= nil and (dataDir .. "/regions_cache.json") or nil
local regionsSnapshotPath = pluginDir .. "/regions_snapshot.json"

local defaultSounds = {
  red = pluginDir .. "/sounds/alert_red.wav",
  yellow = pluginDir .. "/sounds/alert_yellow.wav",
  clear = pluginDir .. "/sounds/all_clear.wav",
}

local status = {
  level = "offline",
  loading = true,
  regionId = "31",
  regionName = "м. Київ",
  regionOblast = "",
  regionType = "State",
  types = {},
  startedAt = nil,
  lastUpdate = nil,
  lastAllClear = nil,
  lastCheckedAt = nil,
  error = "",
  offline = false,
  summary = {
    redCount = 0,
    yellowCount = 0,
    totalAreas = 0,
    updatedAt = nil,
  },
}

local regionsIndex = {}
local lastStableLevel = nil
local initialized = false
local fetchInFlight = false
local summaryInFlight = false
local lastPollMs = 0
local lastSummaryMs = 0
local lastConfigRegionId = nil
local lastTestSetting = "off"
local loadedSounds = {} -- key -> path

local function nowSec()
  return math.floor(noctalia.nowMs() / 1000)
end

local function readJson(path)
  if path == nil or not noctalia.fileExists(path) then
    return nil
  end
  local raw = noctalia.readFile(path)
  if type(raw) ~= "string" or raw == "" then
    return nil
  end
  local ok, decoded = pcall(noctalia.json.decode, raw)
  if ok and type(decoded) == "table" then
    return decoded
  end
  return nil
end

local function writeJson(path, value)
  if path == nil then
    return
  end
  local ok, encoded = pcall(noctalia.json.encode, value)
  if ok and type(encoded) == "string" then
    noctalia.writeFile(path, encoded)
  end
end

local function loadHistory()
  local saved = readJson(historyPath)
  if saved ~= nil and saved.regionId == status.regionId then
    status.lastAllClear = tonumber(saved.lastAllClear)
  end
end

local function saveHistory()
  writeJson(historyPath, {
    regionId = status.regionId,
    lastAllClear = status.lastAllClear,
    lastLevel = lastStableLevel,
  })
end

local function indexRegions(decoded)
  local list = lib.flattenRegions(decoded)
  regionsIndex = {}
  for _, item in ipairs(list) do
    regionsIndex[item.id] = item
  end
  local info = regionsIndex[status.regionId]
  if info ~= nil then
    status.regionName = info.name
    status.regionOblast = info.parentOblast
    status.regionType = info.type
  end
end

local function loadInitialRegions()
  local cached = readJson(regionsCachePath)
  if cached ~= nil then
    indexRegions(cached)
    return
  end
  local snap = readJson(regionsSnapshotPath)
  if snap ~= nil then
    indexRegions(snap)
  end
end

local function publish()
  local showDur = noctalia.getConfig("show_duration")
  status.showDuration = showDur == true
  noctalia.state.set("ua_airraid.status", status)
end

local function resolveSoundPath(kind)
  local configKey = kind == "red" and "sound_red" or (kind == "yellow" and "sound_yellow" or "sound_clear")
  local custom = noctalia.getConfig(configKey)
  if type(custom) == "string" then
    local trimmed = noctalia.string.trim(custom)
    if trimmed ~= "" then
      local expanded = noctalia.expandPath(trimmed)
      if noctalia.fileExists(expanded) then
        return expanded
      end
    end
  end
  return defaultSounds[kind]
end

local function playSound(kind, force)
  if not force and noctalia.getConfig("sound_enabled") == false then
    return
  end
  local path = resolveSoundPath(kind)
  local fallback = defaultSounds[kind]
  if type(path) ~= "string" or path == "" then
    return
  end
  if loadedSounds[kind] == path then
    noctalia.sound.play(kind)
    return
  end
  noctalia.sound.load(kind, path, function(ok, err)
    if ok then
      loadedSounds[kind] = path
      noctalia.sound.play(kind)
    else
      noctalia.log("warn", "ua/airraid: failed to load sound " .. tostring(path) .. ": " .. tostring(err))
      if fallback ~= nil and path ~= fallback then
        if loadedSounds[kind] == fallback then
          noctalia.sound.play(kind)
        else
          noctalia.sound.load(kind, fallback, function(okFallback, errFallback)
            if okFallback then
              loadedSounds[kind] = fallback
              noctalia.sound.play(kind)
            else
              noctalia.log("warn", "ua/airraid: failed to load fallback sound " .. tostring(fallback) .. ": " .. tostring(errFallback))
            end
          end)
        end
      end
    end
  end)
end

local function sendTestNotification(kind)
  local title = ""
  local body = ""
  local isRed = false

  if kind == "red" then
    isRed = true
    title = noctalia.tr("notify.test_red_title")
    body = noctalia.tr("notify.test_red_body", { region = status.regionName })
  elseif kind == "yellow" then
    title = noctalia.tr("notify.test_yellow_title")
    body = noctalia.tr("notify.test_yellow_body", { region = status.regionName })
  else
    title = noctalia.tr("notify.test_clear_title")
    body = noctalia.tr("notify.test_clear_body", { region = status.regionName })
  end

  if isRed then
    noctalia.notifyError(title, body)
    if noctalia.getConfig("notify_critical_red") ~= false and noctalia.commandExists("notify-send") then
      noctalia.runAsync({
        "notify-send",
        "-u",
        "critical",
        "-a",
        "UA Air Raid Alert",
        title,
        body,
      })
    end
  else
    noctalia.notify(title, body)
  end
end

local function notifyTransition(prevLevel, nextLevel, durationSec)
  if noctalia.getConfig("notify_enabled") == false then
    return
  end

  local title = ""
  local body = ""
  local isRed = false

  if nextLevel == "red" then
    isRed = true
    if prevLevel == "yellow" then
      title = noctalia.tr("notify.red_upgrade_title")
    else
      title = noctalia.tr("notify.red_title")
    end
    body = noctalia.tr("notify.red_body", { region = status.regionName })
  elseif nextLevel == "yellow" then
    if prevLevel == "red" then
      title = noctalia.tr("notify.yellow_downgrade_title")
    else
      title = noctalia.tr("notify.yellow_title")
    end
    body = noctalia.tr("notify.yellow_body", { region = status.regionName })
  else
    title = noctalia.tr("notify.clear_title")
    if type(durationSec) == "number" and durationSec > 0 then
      body = noctalia.tr("notify.clear_body_duration", {
        region = status.regionName,
        duration = lib.formatDuration(durationSec),
      })
    else
      body = noctalia.tr("notify.clear_body", { region = status.regionName })
    end
  end

  if isRed then
    noctalia.notifyError(title, body)
    if noctalia.getConfig("notify_critical_red") ~= false and noctalia.commandExists("notify-send") then
      noctalia.runAsync({
        "notify-send",
        "-u",
        "critical",
        "-a",
        "UA Air Raid Alert",
        title,
        body,
      })
    end
  else
    noctalia.notify(title, body)
  end
end

local function applyRegionSelection(regionId, persistSelection)
  local id = noctalia.string.trim(tostring(regionId or ""))
  if id == "" then
    id = "31"
  end
  local changed = id ~= status.regionId
  status.regionId = id
  local info = regionsIndex[id]
  if info ~= nil then
    status.regionName = info.name
    status.regionOblast = info.parentOblast
    status.regionType = info.type
  elseif changed then
    status.regionName = "ID " .. id
    status.regionOblast = ""
    status.regionType = ""
  end

  if changed then
    initialized = false
    lastStableLevel = nil
    status.loading = true
    status.types = {}
    status.startedAt = nil
    status.lastAllClear = nil
    status.error = ""
    loadHistory()
  end

  if persistSelection then
    writeJson(selectionPath, {
      regionId = status.regionId,
      regionName = status.regionName,
      regionOblast = status.regionOblast,
      updatedAt = nowSec(),
    })
  end
  publish()
end

local function initRegion()
  local cfgId = noctalia.getConfig("region_id")
  if type(cfgId) == "string" then
    cfgId = noctalia.string.trim(cfgId)
  else
    cfgId = ""
  end
  lastConfigRegionId = cfgId

  local saved = readJson(selectionPath)
  if saved ~= nil and type(saved.regionId) == "string" and saved.regionId ~= "" then
    applyRegionSelection(saved.regionId, false)
  elseif cfgId ~= "" then
    applyRegionSelection(cfgId, false)
  else
    applyRegionSelection("31", false)
  end
end

local function fetchSummary(force)
  if summaryInFlight then
    return
  end
  if noctalia.getSetting("shell.offline_mode") == true then
    return
  end
  local now = noctalia.nowMs()
  if not force and lastSummaryMs > 0 and (now - lastSummaryMs) < 60000 then
    return
  end
  summaryInFlight = true
  lastSummaryMs = now
  local accepted = noctalia.http({
    url = API_BASE .. "/alerts",
    method = "GET",
    headers = { "Accept: application/json", "User-Agent: ua-airraid-noctalia/1.0" },
  }, function(res)
    summaryInFlight = false
    if not res or not res.ok or res.status ~= 200 or type(res.body) ~= "string" then
      return
    end
    local ok, decoded = pcall(noctalia.json.decode, res.body)
    if not ok then
      return
    end
    local summary = lib.parseNationwideSummary(decoded)
    if summary ~= nil then
      summary.updatedAt = nowSec()
      status.summary = summary
      publish()
    end
  end)
  if not accepted then
    summaryInFlight = false
  end
end

local function refreshRegionsFromApi()
  if noctalia.getSetting("shell.offline_mode") == true then
    return
  end
  noctalia.http({
    url = API_BASE .. "/regions",
    method = "GET",
    headers = { "Accept: application/json", "User-Agent: ua-airraid-noctalia/1.0" },
  }, function(res)
    if not res or not res.ok or res.status ~= 200 or type(res.body) ~= "string" then
      return
    end
    local ok, decoded = pcall(noctalia.json.decode, res.body)
    if ok and type(decoded) == "table" and type(decoded.states) == "table" then
      noctalia.writeFile(regionsCachePath, res.body)
      indexRegions(decoded)
      publish()
    end
  end)
end

local function pollAlert(force)
  if fetchInFlight then
    return
  end
  if noctalia.getSetting("shell.offline_mode") == true then
    status.offline = true
    status.level = "offline"
    status.loading = false
    status.error = noctalia.tr("panel.offline_mode")
    publish()
    return
  end

  local pollSec = noctalia.getConfig("poll_interval")
  if type(pollSec) ~= "number" or pollSec < 10 then
    pollSec = 15
  end
  local now = noctalia.nowMs()
  if not force and lastPollMs > 0 and (now - lastPollMs) < (pollSec * 1000) then
    return
  end

  fetchInFlight = true
  lastPollMs = now
  local requestedRegion = status.regionId

  local accepted = noctalia.http({
    url = API_BASE .. "/alerts/" .. noctalia.string.urlEncode(requestedRegion),
    method = "GET",
    headers = { "Accept: application/json", "User-Agent: ua-airraid-noctalia/1.0" },
  }, function(res)
    fetchInFlight = false
    -- Ignore stale response if user switched region mid-flight.
    if requestedRegion ~= status.regionId then
      return
    end

    if not res or not res.ok or res.status ~= 200 or type(res.body) ~= "string" then
      status.offline = true
      status.loading = false
      if res and res.status and res.status > 0 then
        status.error = "HTTP " .. tostring(res.status)
      else
        status.error = noctalia.tr("state_desc.offline")
      end
      status.level = "offline"
      publish()
      return
    end

    local ok, decoded = pcall(noctalia.json.decode, res.body)
    local parsed = ok and lib.parseRegionStatus(decoded, status.regionName) or nil
    if parsed == nil then
      status.offline = true
      status.loading = false
      status.error = "Invalid API response"
      status.level = "offline"
      publish()
      return
    end

    local prevStable = lastStableLevel
    local prevStartedAt = status.startedAt
    local checkedNow = nowSec()

    status.offline = false
    status.loading = false
    status.error = ""
    status.lastCheckedAt = checkedNow
    status.regionName = parsed.regionName ~= "" and parsed.regionName or status.regionName
    status.types = parsed.types
    status.startedAt = parsed.startedAt
    status.lastUpdate = parsed.lastUpdate
    status.level = parsed.level

    if parsed.level == "clear" and parsed.lastUpdate ~= nil then
      status.lastAllClear = parsed.lastUpdate
    end

    if not initialized then
      initialized = true
      lastStableLevel = parsed.level
      saveHistory()
    elseif prevStable ~= nil and prevStable ~= parsed.level then
      local durationSec = nil
      if parsed.level == "clear" then
        local refStart = prevStartedAt
        if type(refStart) == "number" then
          durationSec = math.max(0, checkedNow - refStart)
        end
        status.lastAllClear = parsed.lastUpdate or checkedNow
      end
      lastStableLevel = parsed.level
      saveHistory()
      notifyTransition(prevStable, parsed.level, durationSec)
      playSound(parsed.level, false)
    else
      lastStableLevel = parsed.level
    end

    publish()
  end)

  if not accepted then
    fetchInFlight = false
  end
end

noctalia.state.watch("ua_airraid.command", function(cmd)
  if type(cmd) ~= "table" then
    return
  end
  noctalia.state.set("ua_airraid.command", nil)
  if cmd.action == "refresh" then
    pollAlert(true)
    fetchSummary(true)
  elseif cmd.action == "select_region" and cmd.regionId ~= nil then
    applyRegionSelection(cmd.regionId, true)
    pollAlert(true)
    fetchSummary(false)
  elseif cmd.action == "test_sound" and cmd.kind ~= nil then
    local kind = tostring(cmd.kind)
    if kind == "red" or kind == "yellow" or kind == "clear" then
      playSound(kind, true)
      sendTestNotification(kind)
    end
  elseif cmd.action == "load_summary" then
    fetchSummary(true)
  end
end)

function onConfigChanged()
  local testVal = noctalia.getConfig("test_notification")
  if type(testVal) ~= "string" then
    testVal = "off"
  end
  if testVal ~= lastTestSetting then
    lastTestSetting = testVal
    if testVal == "red" or testVal == "yellow" or testVal == "clear" then
      playSound(testVal, true)
      sendTestNotification(testVal)
    end
  end

  local cfgId = noctalia.getConfig("region_id")
  if type(cfgId) == "string" then
    cfgId = noctalia.string.trim(cfgId)
  else
    cfgId = ""
  end
  if cfgId ~= "" and cfgId ~= lastConfigRegionId then
    lastConfigRegionId = cfgId
    applyRegionSelection(cfgId, true)
    pollAlert(true)
  else
    publish()
  end
end

function update()
  pollAlert(false)
  fetchSummary(false)
end

-- Startup sequence
lastTestSetting = tostring(noctalia.getConfig("test_notification") or "off")
loadInitialRegions()
initRegion()
loadHistory()
publish()
pollAlert(true)
fetchSummary(true)
refreshRegionsFromApi()
