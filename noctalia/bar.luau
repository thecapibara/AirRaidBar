--!nonstrict
-- UA Air Raid Alert bar widget (Noctalia v5): colored status circle + optional duration.

local lib = require("./lib.luau")

noctalia.setUpdateInterval(15000)

local current = noctalia.state.get("ua_airraid.status") or {
  level = "offline",
  loading = true,
  regionName = "м. Київ",
  regionOblast = "",
  types = {},
  startedAt = nil,
  lastAllClear = nil,
  lastCheckedAt = nil,
  error = "",
  showDuration = false,
}

local function render()
  local level = current.level or "offline"
  local color = lib.COLORS[level] or lib.COLORS.offline
  local now = math.floor(noctalia.nowMs() / 1000)

  barWidget.setGlyph("circle-filled")
  barWidget.setGlyphColor(color, "script")

  local showDur = current.showDuration == true or noctalia.getConfig("show_duration") == true
  if showDur and (level == "red" or level == "yellow") and type(current.startedAt) == "number" then
    local durText = lib.formatDuration(math.max(0, now - current.startedAt))
    barWidget.setText(durText)
    barWidget.setColor(color, "script")
  else
    barWidget.setText("")
  end

  local stateKey = current.loading and "state.loading" or ("state." .. level)
  local lines = {
    (current.regionName or "—") .. (current.regionOblast and current.regionOblast ~= "" and (" (" .. current.regionOblast .. ")") or ""),
    noctalia.tr(stateKey),
  }
  if (level == "red" or level == "yellow") and type(current.startedAt) == "number" then
    table.insert(lines, noctalia.tr("tooltip.started", { time = lib.formatTimestamp(current.startedAt, now) }))
    table.insert(lines, noctalia.tr("tooltip.duration", { duration = lib.formatDuration(math.max(0, now - current.startedAt)) }))
  elseif level == "clear" and type(current.lastAllClear) == "number" then
    table.insert(lines, noctalia.tr("tooltip.last_clear", { time = lib.formatTimestamp(current.lastAllClear, now) }))
  elseif level == "offline" and type(current.error) == "string" and current.error ~= "" then
    table.insert(lines, noctalia.tr("tooltip.offline", { error = current.error }))
  end
  if type(current.lastCheckedAt) == "number" then
    table.insert(lines, noctalia.tr("tooltip.updated", { time = lib.formatTimestamp(current.lastCheckedAt, now) }))
  end
  barWidget.setTooltip(table.concat(lines, "\n"))
end

noctalia.state.watch("ua_airraid.status", function(value)
  if type(value) == "table" then
    current = value
    render()
  end
end)

function onClick()
  noctalia.togglePanel("ua/airraid:panel")
end

function onRightClick()
  noctalia.openSettings()
end

function onConfigChanged()
  render()
end

function update()
  render()
end

render()
