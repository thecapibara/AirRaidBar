--!nonstrict
-- Pure Luau helpers for UA Air Raid Alert plugin (Noctalia v5).

local M = {}

M.COLORS = {
  clear = "#22c55e",
  yellow = "#eab308",
  red = "#ef4444",
  offline = "#9ca3af",
}

local LEVEL_RANK = {
  clear = 0,
  yellow = 1,
  red = 2,
}

-- Howard Hinnant's days-from-civil algorithm: returns UTC days since 1970-01-01.
local function daysFromCivil(year, month, day)
  local y = year
  if month <= 2 then
    y = y - 1
  end
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local m = month
  if m > 2 then
    m = m - 3
  else
    m = m + 9
  end
  local doy = math.floor((153 * m + 2) / 5) + day - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

-- Parse ISO-8601 UTC timestamp like "2026-12-22T08:26:24.555256Z" into Unix seconds.
function M.parseIsoUtc(str)
  if type(str) ~= "string" or str == "" then
    return nil
  end
  local y, mo, d, h, mi, s = string.match(str, "^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d):(%d%d)")
  if y == nil then
    return nil
  end
  local days = daysFromCivil(tonumber(y), tonumber(mo), tonumber(d))
  return days * 86400 + tonumber(h) * 3600 + tonumber(mi) * 60 + tonumber(s)
end

-- Format duration in seconds to compact human-readable form.
function M.formatDuration(seconds)
  if type(seconds) ~= "number" or seconds < 0 then
    return ""
  end
  local total = math.floor(seconds)
  if total < 60 then
    return "<1 хв"
  end
  local mins = math.floor(total / 60)
  if mins < 60 then
    return tostring(mins) .. " хв"
  end
  local hours = math.floor(mins / 60)
  local remMins = mins % 60
  if hours < 24 then
    if remMins == 0 then
      return tostring(hours) .. " г"
    end
    return tostring(hours) .. " г " .. tostring(remMins) .. " хв"
  end
  local days = math.floor(hours / 24)
  local remHours = hours % 24
  if remHours == 0 then
    return tostring(days) .. " д"
  end
  return tostring(days) .. " д " .. tostring(remHours) .. " г"
end

-- Format Unix seconds as HH:MM (today) or DD.MM HH:MM (other day).
function M.formatTimestamp(epoch, nowEpoch)
  if type(epoch) ~= "number" then
    return ""
  end
  local ref = nowEpoch or epoch
  local dayKey = noctalia.formatTime("%Y-%m-%d", epoch)
  local refKey = noctalia.formatTime("%Y-%m-%d", ref)
  if dayKey == refKey then
    return noctalia.formatTime("%H:%M", epoch)
  end
  return noctalia.formatTime("%d.%m %H:%M", epoch)
end

-- Normalize response from GET https://siren.pp.ua/api/v3/alerts/{regionId}
function M.parseRegionStatus(decoded, fallbackName)
  if type(decoded) ~= "table" or #decoded == 0 then
    return nil
  end
  local entry = decoded[1]
  if type(entry) ~= "table" then
    return nil
  end

  local activeAlerts = entry.activeAlerts
  local level = "clear"
  local typesMap = {}
  local types = {}
  local startedAt = nil

  if type(activeAlerts) == "table" then
    for _, alert in ipairs(activeAlerts) do
      if type(alert) == "table" then
        local aType = alert.type
        if type(aType) == "string" and aType ~= "" and not typesMap[aType] then
          typesMap[aType] = true
          table.insert(types, aType)
        end

        local alertLevel = "red" -- treat missing level as red for safety
        local levels = alert.activeAlertLevels
        if type(levels) == "table" and #levels > 0 then
          local bestRank = -1
          for _, lv in ipairs(levels) do
            local rawLevel = type(lv) == "table" and string.lower(tostring(lv.alertLevel or "")) or ""
            local candidate = "red"
            if rawLevel == "yellow" then
              candidate = "yellow"
            elseif rawLevel == "red" then
              candidate = "red"
            end
            if LEVEL_RANK[candidate] > bestRank then
              bestRank = LEVEL_RANK[candidate]
              alertLevel = candidate
            end
            local created = type(lv) == "table" and M.parseIsoUtc(lv.createdAt) or nil
            if created ~= nil and (startedAt == nil or created < startedAt) then
              startedAt = created
            end
          end
        end

        local updated = M.parseIsoUtc(alert.lastUpdate)
        if startedAt == nil and updated ~= nil then
          startedAt = updated
        end

        if LEVEL_RANK[alertLevel] > LEVEL_RANK[level] then
          level = alertLevel
        end
      end
    end
  end

  table.sort(types)
  local lastUpdate = M.parseIsoUtc(entry.lastUpdate)
  if level ~= "clear" and startedAt == nil then
    startedAt = lastUpdate
  end

  return {
    regionId = tostring(entry.regionId or ""),
    regionName = type(entry.regionName) == "string" and entry.regionName ~= "" and entry.regionName or (fallbackName or ""),
    regionType = tostring(entry.regionType or ""),
    level = level,
    types = types,
    startedAt = startedAt,
    lastUpdate = lastUpdate,
  }
end

-- Normalize response from GET https://siren.pp.ua/api/v3/alerts
function M.parseNationwideSummary(decoded)
  if type(decoded) ~= "table" then
    return nil
  end
  local redCount = 0
  local yellowCount = 0
  local total = 0
  for _, entry in ipairs(decoded) do
    if type(entry) == "table" and type(entry.activeAlerts) == "table" and #entry.activeAlerts > 0 then
      local highest = "clear"
      for _, alert in ipairs(entry.activeAlerts) do
        local levels = type(alert) == "table" and alert.activeAlertLevels or nil
        local alertLevel = "red"
        if type(levels) == "table" and #levels > 0 then
          local bestRank = -1
          for _, lv in ipairs(levels) do
            local raw = type(lv) == "table" and string.lower(tostring(lv.alertLevel or "")) or ""
            local cand = raw == "yellow" and "yellow" or "red"
            if LEVEL_RANK[cand] > bestRank then
              bestRank = LEVEL_RANK[cand]
              alertLevel = cand
            end
          end
        end
        if LEVEL_RANK[alertLevel] > LEVEL_RANK[highest] then
          highest = alertLevel
        end
      end
      if highest == "red" then
        redCount = redCount + 1
        total = total + 1
      elseif highest == "yellow" then
        yellowCount = yellowCount + 1
        total = total + 1
      end
    end
  end
  return {
    redCount = redCount,
    yellowCount = yellowCount,
    totalAreas = total,
  }
end

-- Flatten regions JSON tree into searchable flat array.
function M.flattenRegions(decoded)
  local list = {}
  if type(decoded) ~= "table" or type(decoded.states) ~= "table" then
    return list
  end
  for _, state in ipairs(decoded.states) do
    if type(state) == "table" and state.regionId ~= nil and type(state.regionName) == "string" then
      local stateId = tostring(state.regionId)
      local stateName = state.regionName
      table.insert(list, {
        id = stateId,
        name = stateName,
        type = "State",
        parentOblast = "",
        parentDistrict = "",
        searchKey = string.lower(stateName),
      })
      if type(state.regionChildIds) == "table" then
        for _, dist in ipairs(state.regionChildIds) do
          if type(dist) == "table" and dist.regionId ~= nil and type(dist.regionName) == "string" then
            local distId = tostring(dist.regionId)
            local distName = dist.regionName
            table.insert(list, {
              id = distId,
              name = distName,
              type = "District",
              parentOblast = stateName,
              parentDistrict = "",
              searchKey = string.lower(distName .. " " .. stateName),
            })
            if type(dist.regionChildIds) == "table" then
              for _, comm in ipairs(dist.regionChildIds) do
                if type(comm) == "table" and comm.regionId ~= nil and type(comm.regionName) == "string" then
                  table.insert(list, {
                    id = tostring(comm.regionId),
                    name = comm.regionName,
                    type = "Community",
                    parentOblast = stateName,
                    parentDistrict = distName,
                    searchKey = string.lower(comm.regionName .. " " .. distName .. " " .. stateName),
                  })
                end
              end
            end
          end
        end
      end
    end
  end
  return list
end

return M
