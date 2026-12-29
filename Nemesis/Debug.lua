-- ArsenalForever/Nemesis - Debug
-- Ring-buffer event recorder so Forever's death/kill behaviour can be studied
-- empirically. Only records while debug mode is on.

local ADDON, root = ...
local ns = root.Nemesis
local L = ns.L

local Debug = {}
ns.Debug = Debug

local BUFFER_SIZE = 200
local SNAPSHOT_EVENTS = 40
local MAX_SNAPSHOTS = 5

local buffer = {}
local head = 0

-- Events worth watching around a death. Many are also used by detection
-- modules; registering them here just makes them visible to the recorder.
local WATCHED = {
  "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
  "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
  "PLAYER_TARGET_CHANGED", "UNIT_TARGET", "PARTY_KILL",
  "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
  "ZONE_CHANGED_NEW_AREA", "DUEL_REQUESTED", "DUEL_FINISHED",
  "CHAT_MSG_COMBAT_HONOR_GAIN",
}

-- Very chatty events are only kept when they look relevant.
local FILTERS = {
  UNIT_TARGET = function(unit)
    if not unit or ns.IsSecret(unit) then return false end
    return ns.Safe(UnitIsPlayer(unit)) and ns.Safe(UnitCanAttack("player", unit)) or false
  end,
}

function Debug:Enabled()
  return ns.settings and ns.settings.debug
end

local function Stringify(v)
  if ns.IsSecret(v) then return "<secret>" end
  local t = type(v)
  if t == "string" or t == "number" or t == "boolean" or t == "nil" then return tostring(v) end
  return "<" .. t .. ">"
end

local function Push(entry)
  head = head % BUFFER_SIZE + 1
  buffer[head] = entry
end

function Debug:Log(fmt, ...)
  if not self:Enabled() then return end
  local ok, msg = pcall(string.format, fmt, ...)
  Push({ t = GetTime(), ts = time(), event = "LOG", args = ok and msg or fmt })
end

ns.DebugTap = function(event, ...)
  if not Debug:Enabled() then return end
  local filter = FILTERS[event]
  if filter and not filter(...) then return end
  local n = select("#", ...)
  local parts = {}
  for i = 1, math.min(n, 6) do parts[i] = Stringify((select(i, ...))) end
  local extra = ""
  if event == "UNIT_TARGET" then
    local unit = ...
    local name = ns.Safe(UnitName(unit))
    local onMe = ns.Safe(UnitIsUnit(unit .. "target", "player"))
    extra = " name=" .. tostring(name) .. " targetingMe=" .. tostring(onMe)
  end
  Push({ t = GetTime(), ts = time(), event = event, args = table.concat(parts, ", ") .. extra })
end

-- Returns recent entries oldest -> newest.
function Debug:Recent(count)
  local out = {}
  count = math.min(count or BUFFER_SIZE, BUFFER_SIZE)
  for i = count - 1, 0, -1 do
    local idx = (head - i - 1) % BUFFER_SIZE + 1
    local e = buffer[idx]
    if e then out[#out + 1] = e end
  end
  return out
end

-- Saves the events leading up to a death so they survive /reload.
function Debug:Snapshot(label, evidence)
  if not self:Enabled() or not ns.db then return end
  ns.db.debugSnapshots = ns.db.debugSnapshots or {}
  local snaps = ns.db.debugSnapshots
  local events = {}
  for _, e in ipairs(self:Recent(SNAPSHOT_EVENTS)) do
    events[#events + 1] = string.format("%.2f %s %s", e.t, e.event, e.args or "")
  end
  table.insert(snaps, 1, { at = time(), zone = ns.CurrentZone(), label = label, evidence = evidence, events = events })
  while #snaps > MAX_SNAPSHOTS do table.remove(snaps) end
end

function Debug:PrintEvents(count)
  local list = self:Recent(count or 25)
  if #list == 0 then
    ns.Print(L["Debug buffer is empty. Turn debug on with /nemesis debug on."])
    return
  end
  for _, e in ipairs(list) do
    print(string.format("|cff999999%.1f|r |cffe7c45b%s|r %s", e.t, e.event, e.args or ""))
  end
end

function Debug:PrintSnapshots()
  local snaps = ns.db and ns.db.debugSnapshots or {}
  if #snaps == 0 then
    ns.Print(L["No death snapshots recorded yet."])
    return
  end
  for i, s in ipairs(snaps) do
    print(string.format("|cffe7c45b#%d|r %s  %s  %s", i, date("%m-%d %H:%M", s.at), s.zone or "?", s.label or ""))
    for _, line in ipairs(s.evidence or {}) do print("   evidence: " .. line) end
  end
end

-- /nemesis debug plates: what the addon can see on visible nameplates.
function Debug:DiagnosePlates()
  if not (C_NamePlate and C_NamePlate.GetNamePlates) then
    ns.Print(L["C_NamePlate is not available on this client."])
    return
  end
  local plates = C_NamePlate.GetNamePlates() or {}
  ns.Print(string.format(L["%d nameplates visible."], #plates))
  for _, cv in ipairs({ "nameplateShowEnemies", "nameplateShowEnemyPlayers" }) do
    local ok, v = pcall(GetCVar, cv)
    if ok and v ~= nil then print("  " .. cv .. " = " .. tostring(v)) end
  end
  for _, plate in ipairs(plates) do
    if plate and plate.IsForbidden and plate:IsForbidden() then
      print("  - <forbidden plate>")
    else
      local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
      if not unit then
        print("  - plate without unit token")
      else
        local name = ns.Safe(UnitName(unit))
        local guid = ns.Safe(UnitGUID(unit))
        local isPlayer = ns.Safe(UnitIsPlayer(unit))
        local hostile = ns.Safe(UnitCanAttack("player", unit))
        local rec = guid and ns.Ledger:FindByGUID(guid)
        print(string.format("  - %s name=%s player=%s attackable=%s guid=%s known=%s",
          unit, tostring(name), tostring(isPlayer), tostring(hostile),
          guid and "yes" or "hidden", rec and ns.DisplayName(rec) or "no"))
      end
    end
  end
end

-- Reports which candidate APIs exist on this client. Never calls protected APIs.
function Debug:ApiReport()
  local function has(path)
    local v = _G
    for part in path:gmatch("[^%.]+") do
      if type(v) ~= "table" then return false end
      v = v[part]
    end
    return v ~= nil
  end
  local apis = {
    "issecretvalue", "UnitGUID", "UnitFullName", "UnitFactionGroup", "UnitIsUnit",
    "GetPlayerInfoByGUID", "C_NamePlate.GetNamePlateForUnit", "C_DeathRecap.GetRecapEvents",
    "C_DeathRecap.HasRecapEvents", "C_PvP.IsBattleground", "C_PvP.IsActiveBattlefield",
    "Settings.RegisterCanvasLayoutCategory", "MenuUtil.CreateContextMenu",
    "NineSliceUtil.ApplyLayoutByName", "C_Texture.GetAtlasInfo",
  }
  ns.Print(L["API availability on this client:"])
  for _, p in ipairs(apis) do
    print(string.format("  %s: %s", p, has(p) and "|cff55ff55yes|r" or "|cffff5555no|r"))
  end
  if ns.unsupportedEvents then
    for ev in pairs(ns.unsupportedEvents) do print("  event " .. ev .. ": |cffff5555unsupported|r") end
  end
  local build, _, _, iface = GetBuildInfo()
  print(string.format("  build %s, interface %s", tostring(build), tostring(iface)))
  print("  parchment atlas: " .. tostring(ns.Theme:ParchmentAtlas() or "none (drawn parchment)"))
end

local debugFrame = CreateFrame("Frame")
debugFrame:SetScript("OnEvent", function(_, event, ...)
  if ns.DebugTap then ns.DebugTap(event, ...) end
end)

local debugActive = false
function Debug:IsActive()
  return debugActive
end
function Debug:SetActive(on)
  on = on and true or false
  if on == debugActive then return end
  debugActive = on
  debugFrame:UnregisterAllEvents()
  if not on then return end
  for _, ev in ipairs(WATCHED) do
    local ok = pcall(debugFrame.RegisterEvent, debugFrame, ev)
    if not ok then
      ns.unsupportedEvents = ns.unsupportedEvents or {}
      ns.unsupportedEvents[ev] = true
    end
  end
end
