-- ArsenalForever/Nemesis - Proximity
-- Matches legitimately visible enemy players (nameplates, target) against the
-- ledger. Never estimates distance or position: "visible" only means the
-- client chose to show us that unit.

local ADDON, root = ...
local ns = root.Nemesis

local P = {}
ns.Proximity = P

local plateKeys = {}      -- nameplate unit token -> record key
local plateKeyCounts = {} -- record key -> count of visible plates with that key
local alertAt = {}        -- record key -> GetTime() of last alert
local trackable = true

local function SetPlateKey(unit, newKey)
  local oldKey = plateKeys[unit]
  if oldKey == newKey then return end
  if oldKey then
    local c = (plateKeyCounts[oldKey] or 1) - 1
    plateKeyCounts[oldKey] = c > 0 and c or nil
  end
  plateKeys[unit] = newKey
  if newKey then
    plateKeyCounts[newKey] = (plateKeyCounts[newKey] or 0) + 1
  end
end

local function ClearPlateKeys()
  wipe(plateKeys)
  wipe(plateKeyCounts)
end

local function RefreshZone()
  trackable = ns.ZoneRules:IsTrackable()
end

local function MaybeAlert(rec)
  local s = ns.settings
  if not s.proximityAlerts or rec.muted then return end
  if not rec.pinned and not ns.Rankings:AtLeast(rec.rank, s.minAlertRank) then return end
  local now = GetTime()
  if alertAt[rec.key] and now - alertAt[rec.key] < (s.alertCooldown or 60) then return end
  alertAt[rec.key] = now
  ns:Fire("ENEMY_SPOTTED", rec)
end

-- Returns the matched record for an enemy-player unit, or nil.
function P:MatchUnit(unit)
  if not ns.char or next(ns.char.enemies) == nil or not ns.ZoneRules:IsEnemyPlayer(unit) then return nil end
  local guid = ns.Safe(UnitGUID(unit))
  local rawName, rawRealm = UnitName(unit)
  local name, realm = ns.Safe(rawName), ns.Safe(rawRealm)
  if not ns.Ledger:HasPotentialMatch(guid, name) then return nil end
  local info = ns.Ledger:InfoFromUnit(unit, guid, name, realm)
  if not info then return nil end
  return ns.Ledger:Match(info), info
end

local function PlateVisible(key, exceptUnit)
  local c = key and plateKeyCounts[key] or 0
  if c <= 0 then return false end
  if exceptUnit and plateKeys[exceptUnit] == key then
    return c > 1
  end
  return true
end

local function Seen(unit, isPlate)
  local rec, info = P:MatchUnit(unit)
  -- Arrival = absent -> visible. Targeting or a second plate for an enemy
  -- whose nameplate is already showing is not a new arrival.
  local alreadyVisible = rec and PlateVisible(rec.key, isPlate and unit or nil)
  if isPlate then
    SetPlateKey(unit, rec and rec.key or nil)
  end
  if not rec then return end
  if trackable and not rec.synthetic then
    ns.Rivalry:RecordSighting(rec, info)
    if not alreadyVisible then MaybeAlert(rec) end
  end
  if isPlate then ns:Fire("ENEMY_PLATE", unit, rec) end
end

-- Re-evaluates visible plates after the ledger changes (no alerts).
function P:Rescan()
  if not ns:IsEnabled() then return end
  if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
  for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
    if plate and not (plate.IsForbidden and plate:IsForbidden()) then
      local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
      if unit then
        local rec = self:MatchUnit(unit)
        SetPlateKey(unit, rec and rec.key or nil)
        ns:Fire(rec and "ENEMY_PLATE" or "ENEMY_PLATE_REMOVED", unit, rec)
      end
    end
  end
end

-- Known enemies the client is currently showing us.
function P:Nearby()
  local out, seen = {}, {}
  for _, key in pairs(plateKeys) do
    local rec = ns.Ledger:Get(key)
    if rec and not seen[key] then
      seen[key] = true
      out[#out + 1] = rec
    end
  end
  local trec = self:MatchUnit("target")
  if trec and not seen[trec.key] then out[#out + 1] = trec end
  table.sort(out, function(a, b) return a.hateScore > b.hateScore end)
  return out
end

ns:Listen("LOGIN", function()
  RefreshZone()
  ns:On("NAME_PLATE_UNIT_ADDED", function(unit) Seen(unit, true) end)
  ns:On("NAME_PLATE_UNIT_REMOVED", function(unit)
    SetPlateKey(unit, nil)
    ns:Fire("ENEMY_PLATE_REMOVED", unit)
  end)
  ns:On("PLAYER_TARGET_CHANGED", function() Seen("target", false) end)
  ns:On("ZONE_CHANGED_NEW_AREA", RefreshZone)
  ns:On("ZONE_CHANGED", RefreshZone)
  ns:On("ZONE_CHANGED_INDOORS", RefreshZone)
end)

ns:Listen("ENTERING_WORLD", function()
  ClearPlateKeys()
  local now = GetTime()
  local cd = (ns.settings and ns.settings.alertCooldown) or 60
  for k, at in pairs(alertAt) do
    if now - at >= cd then alertAt[k] = nil end
  end
  RefreshZone()
end)
ns:Listen("ENABLED_CHANGED", function(on)
  if not on then ClearPlateKeys() end
end)
ns:Listen("SETTINGS_CHANGED", RefreshZone)

ns:Listen("LEDGER_CHANGED", function(_, reason)
  if reason == "added" or reason == "removed" or reason == "purged" or reason == "death" then
    ns:Throttle("proximity-rescan", 0.2, function() P:Rescan() end)
  end
end)
