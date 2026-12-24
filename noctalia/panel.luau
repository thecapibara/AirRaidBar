--!nonstrict
-- UA Air Raid Alert detail panel & interactive region picker (Noctalia v5).

local lib = require("./lib.luau")

local dataDir = noctalia.pluginDataDir()
local regionsCachePath = dataDir ~= nil and (dataDir .. "/regions_cache.json") or nil
local regionsSnapshotPath = noctalia.pluginDir() .. "/regions_snapshot.json"

local status = noctalia.state.get("ua_airraid.status") or {
  level = "offline",
  loading = true,
  regionId = "31",
  regionName = "м. Київ",
  regionOblast = "",
  types = {},
  startedAt = nil,
  lastAllClear = nil,
  lastCheckedAt = nil,
  error = "",
  summary = { redCount = 0, yellowCount = 0, totalAreas = 0 },
}

local pickerOpen = false
local searchQuery = ""
local allRegions = {}
local regionsLoaded = false

local function tr(key, params)
  return noctalia.tr(key, params)
end

local function loadRegionsOnce()
  if regionsLoaded then
    return
  end
  local path = nil
  if regionsCachePath ~= nil and noctalia.fileExists(regionsCachePath) then
    path = regionsCachePath
  elseif noctalia.fileExists(regionsSnapshotPath) then
    path = regionsSnapshotPath
  end
  if path ~= nil then
    local raw = noctalia.readFile(path)
    if type(raw) == "string" and raw ~= "" then
      local ok, decoded = pcall(noctalia.json.decode, raw)
      if ok and type(decoded) == "table" then
        allRegions = lib.flattenRegions(decoded)
        regionsLoaded = true
      end
    end
  end
end

local function typeLabel(regionType)
  if regionType == "State" then
    return tr("panel.type_state")
  elseif regionType == "District" then
    return tr("panel.type_district")
  elseif regionType == "Community" then
    return tr("panel.type_community")
  end
  return ""
end

local function buildRegionRows()
  loadRegionsOnce()
  local q = string.lower(noctalia.string.trim(searchQuery or ""))
  local rows = {}
  local limit = 40
  for _, item in ipairs(allRegions) do
    local match = q == "" or string.find(item.searchKey, q, 1, true) ~= nil
    if match then
      local isSelected = item.id == status.regionId
      local subtitle = typeLabel(item.type)
      if item.parentOblast ~= "" then
        subtitle = subtitle .. " · " .. item.parentOblast
      end
      if item.parentDistrict ~= "" then
        subtitle = subtitle .. " · " .. item.parentDistrict
      end
      local itemId = item.id
      table.insert(rows, ui.row({
        key = "reg-" .. itemId,
        gap = 8,
        align = "center",
        padding = 8,
        radius = 8,
        fill = isSelected and "primary/0.18" or "surface_variant/0.3",
        onClick = function()
          noctalia.state.set("ua_airraid.command", { action = "select_region", regionId = itemId })
          pickerOpen = false
          render()
        end,
      }, {
        ui.column({ gap = 1, flexGrow = 1 }, {
          ui.label({
            text = item.name,
            fontSize = 13,
            fontWeight = isSelected and "bold" or "normal",
            color = isSelected and "primary" or "on_surface",
            wrap = true,
          }),
          ui.label({
            text = subtitle,
            fontSize = 11,
            color = "on_surface_variant",
            wrap = true,
          }),
        }),
        ui.glyph({
          name = "check",
          size = 16,
          color = "primary",
          visible = isSelected,
        }),
      }))
      if #rows >= limit then
        break
      end
    end
  end
  if #rows == 0 then
    table.insert(rows, ui.label({
      text = tr("panel.no_results"),
      color = "on_surface_variant",
      fontSize = 12,
    }))
  end
  return rows
end

local function buildStatusCard(now)
  local level = status.level or "offline"
  local dotColor = lib.COLORS[level] or lib.COLORS.offline
  local stateKey = status.loading and "state.loading" or ("state." .. level)
  local descKey = status.loading and "state_desc.loading" or ("state_desc." .. level)

  local metaRows = {}
  if (level == "red" or level == "yellow") and type(status.startedAt) == "number" then
    table.insert(metaRows, ui.row({ gap = 12 }, {
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = tr("panel.started_at"), fontSize = 11, color = "on_surface_variant" }),
        ui.label({ text = lib.formatTimestamp(status.startedAt, now), fontSize = 13, fontWeight = "bold" }),
      }),
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = tr("panel.duration"), fontSize = 11, color = "on_surface_variant" }),
        ui.label({ text = lib.formatDuration(math.max(0, now - status.startedAt)), fontSize = 13, fontWeight = "bold" }),
      }),
    }))
  elseif level == "clear" and type(status.lastAllClear) == "number" then
    table.insert(metaRows, ui.row({ gap = 12 }, {
      ui.column({ gap = 1, flexGrow = 1 }, {
        ui.label({ text = tr("panel.last_clear"), fontSize = 11, color = "on_surface_variant" }),
        ui.label({ text = lib.formatTimestamp(status.lastAllClear, now), fontSize = 13, fontWeight = "bold" }),
      }),
    }))
  end

  if type(status.types) == "table" and #status.types > 0 then
    local names = {}
    for _, t in ipairs(status.types) do
      table.insert(names, tr("threat." .. t))
    end
    table.insert(metaRows, ui.label({
      text = tr("panel.threats") .. ": " .. table.concat(names, ", "),
      fontSize = 11,
      color = dotColor,
      wrap = true,
    }))
  end

  if level == "offline" and type(status.error) == "string" and status.error ~= "" then
    table.insert(metaRows, ui.label({
      text = status.error,
      fontSize = 11,
      color = "error",
      wrap = true,
    }))
  end

  local children = {
    ui.row({ gap = 10, align = "center" }, {
      ui.glyph({ name = "circle-filled", size = 18, color = dotColor }),
      ui.column({ gap = 2, flexGrow = 1 }, {
        ui.label({ text = tr(stateKey), fontSize = 15, fontWeight = "bold", color = dotColor }),
        ui.label({
          text = (status.regionName or "—") .. (status.regionOblast and status.regionOblast ~= "" and (" · " .. status.regionOblast) or ""),
          fontSize = 12,
          color = "on_surface",
          wrap = true,
        }),
      }),
    }),
    ui.label({ text = tr(descKey), fontSize = 12, color = "on_surface_variant", wrap = true }),
  }
  for _, m in ipairs(metaRows) do
    table.insert(children, m)
  end

  return ui.column({ gap = 8, padding = 12, radius = 10, fill = "surface_variant/0.35" }, children)
end

function render()
  local now = math.floor(noctalia.nowMs() / 1000)
  local summary = status.summary or { redCount = 0, yellowCount = 0, totalAreas = 0 }

  local body = {
    ui.row({ align = "center", gap = 8 }, {
      ui.glyph({ name = "alert-triangle", size = 18, color = "primary" }),
      ui.label({ text = tr("title"), fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
      ui.button({ glyph = "refresh", variant = "ghost", onClick = function()
        noctalia.state.set("ua_airraid.command", { action = "refresh" })
      end }),
      ui.button({ glyph = "settings", variant = "ghost", onClick = function()
        noctalia.openSettings()
      end }),
      ui.button({ glyph = "close", variant = "ghost", onClick = function()
        panel.close()
      end }),
    }),
    buildStatusCard(now),
    ui.row({ gap = 8 }, {
      ui.column({ gap = 2, padding = 8, radius = 8, fill = "surface_variant/0.25", flexGrow = 1 }, {
        ui.label({ text = tr("panel.summary_red"), fontSize = 11, color = "on_surface_variant" }),
        ui.label({ text = tostring(summary.redCount or 0), fontSize = 15, fontWeight = "bold", color = lib.COLORS.red }),
      }),
      ui.column({ gap = 2, padding = 8, radius = 8, fill = "surface_variant/0.25", flexGrow = 1 }, {
        ui.label({ text = tr("panel.summary_yellow"), fontSize = 11, color = "on_surface_variant" }),
        ui.label({ text = tostring(summary.yellowCount or 0), fontSize = 15, fontWeight = "bold", color = lib.COLORS.yellow }),
      }),
      ui.column({ gap = 2, padding = 8, radius = 8, fill = "surface_variant/0.25", flexGrow = 1 }, {
        ui.label({ text = tr("panel.updated_at"), fontSize = 11, color = "on_surface_variant" }),
        ui.label({
          text = type(status.lastCheckedAt) == "number" and lib.formatTimestamp(status.lastCheckedAt, now) or "—",
          fontSize = 13,
          fontWeight = "bold",
        }),
      }),
    }),
    ui.separator({}),
    ui.row({ align = "center", justify = "space_between" }, {
      ui.label({ text = tr("panel.region_title"), fontSize = 13, fontWeight = "bold" }),
      ui.button({
        text = pickerOpen and tr("panel.region_hide") or tr("panel.region_change"),
        glyph = pickerOpen and "chevron-up" or "map-pin",
        variant = "outline",
        onClick = function()
          pickerOpen = not pickerOpen
          render()
        end,
      }),
    }),
  }

  if pickerOpen then
    table.insert(body, ui.input({
      key = "region-search",
      value = searchQuery,
      placeholder = tr("panel.search_placeholder"),
      onChange = function(text)
        searchQuery = text or ""
        render()
      end,
    }))
    table.insert(body, ui.scroll({ flexGrow = 1, gap = 4 }, buildRegionRows()))
  else
    table.insert(body, ui.label({ text = tr("panel.test_sound_title"), fontSize = 12, color = "on_surface_variant" }))
    table.insert(body, ui.row({ gap = 6 }, {
      ui.button({ text = tr("panel.test_red"), variant = "outline", flexGrow = 1, onClick = function()
        noctalia.state.set("ua_airraid.command", { action = "test_sound", kind = "red" })
      end }),
      ui.button({ text = tr("panel.test_yellow"), variant = "outline", flexGrow = 1, onClick = function()
        noctalia.state.set("ua_airraid.command", { action = "test_sound", kind = "yellow" })
      end }),
      ui.button({ text = tr("panel.test_clear"), variant = "outline", flexGrow = 1, onClick = function()
        noctalia.state.set("ua_airraid.command", { action = "test_sound", kind = "clear" })
      end }),
    }))
    table.insert(body, ui.spacer({ flexGrow = 1 }))
  end

  table.insert(body, ui.label({
    text = tr("panel.disclaimer"),
    fontSize = 10,
    color = "on_surface_variant",
    wrap = true,
  }))

  panel.render(ui.column({ flexGrow = 1, gap = 10, padding = 12 }, body))
end

function onOpen(_context)
  local latest = noctalia.state.get("ua_airraid.status")
  if type(latest) == "table" then
    status = latest
  end
  noctalia.state.set("ua_airraid.command", { action = "load_summary" })
  render()
end

noctalia.state.watch("ua_airraid.status", function(value)
  if type(value) == "table" then
    status = value
    render()
  end
end)
