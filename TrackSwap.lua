-- ArsenalForever - Herb & Mineral Tracking Switcher (World tab)
-- Automatically alternates between Find Herbs and Find Minerals on a configurable
-- interval when both professions are known, pausing during combat, casting, looting,
-- or whenever the player picks another tracking ability (e.g. Track Humanoids).
-- Registers zero events and zero timers (0% CPU) when disabled or when either skill is missing.

local ADDON, ns = ...

local T = {}
ns.TrackSwap = T

local HERB_SPELL = 2383
local MINE_SPELL = 2580
local HERB_ICON = 133939
local MINE_ICON = 136025
local GCD_SPELL = 61304

T.INTERVALS = { 2, 3, 4, 5, 6, 8, 10 }

local issecret = issecretvalue or function() return false end

local function Readable(v)
  return not issecret(v) and v ~= nil
end

local function SpellName(id, fallback)
  if C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, id)
    if ok and Readable(name) and type(name) == "string" and name ~= "" then return name end
  end
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, id)
    if ok and not issecret(info) and type(info) == "table" and Readable(info.name) and info.name ~= "" then
      return info.name
    end
  end
  if GetSpellInfo then
    local ok, name = pcall(GetSpellInfo, id)
    if ok and Readable(name) and type(name) == "string" and name ~= "" then return name end
  end
  return fallback
end

local function KnowsSpell(id)
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    local ok, known = pcall(C_SpellBook.IsSpellKnown, id)
    if ok and Readable(known) then return known and true or false end
  end
  if IsPlayerSpell then
    local ok, known = pcall(IsPlayerSpell, id)
    if ok and Readable(known) then return known and true or false end
  end
  if IsSpellKnown then
    local ok, known = pcall(IsSpellKnown, id)
    if ok and Readable(known) then return known and true or false end
  end
  return false
end

-- Supports both table return (Retail/Forever) and multi-return (Classic Era).
local function GetTrackingEntry(index)
  if not (C_Minimap and C_Minimap.GetTrackingInfo) then return nil end
  local ok, a, b, c, d, e, f = pcall(C_Minimap.GetTrackingInfo, index)
  if not ok then return nil end
  if not issecret(a) and type(a) == "table" then
    return
      Readable(a.name) and a.name or nil,
      Readable(a.texture) and a.texture or nil,
      Readable(a.active) and a.active == true or false,
      Readable(a.type) and a.type or nil,
      Readable(a.subType) and a.subType or nil,
      Readable(a.spellID) and a.spellID or nil
  end
  return
    Readable(a) and a or nil,
    Readable(b) and b or nil,
    Readable(c) and c == true or false,
    Readable(d) and d or nil,
    Readable(e) and e or nil,
    Readable(f) and f or nil
end

local herbName, mineName = "Find Herbs", "Find Minerals"
local herbIdx, mineIdx
local hasHerb, hasMine = false, false
local lastPick
local ticker
local tryingSwap, lastTryAt = false, -math.huge
local blockedByClient, timerUnsupported = false, false
local warnedBlocked, warnedUnsupported = false, false

local secureBtn
do
  local ok, b = pcall(CreateFrame, "Button", "ArsenalForeverTrackBtn", UIParent, "SecureActionButtonTemplate")
  if ok and b then
    b:SetAttribute("type", "macro")
    secureBtn = b
  end
end

local function RefreshSecureButton()
  if not secureBtn or InCombatLockdown() then return end
  secureBtn:SetAttribute("macrotext", "/castsequence [nocombat] " .. herbName .. ", " .. mineName)
end

local function IsHerbEntry(name, tex, spellID)
  if spellID == HERB_SPELL then return true end
  if tex == HERB_ICON then return true end
  if name and (name == herbName or name == "Find Herbs") then return true end
  return false
end

local function IsMineEntry(name, tex, spellID)
  if spellID == MINE_SPELL then return true end
  if tex == MINE_ICON then return true end
  if name and (name == mineName or name == "Find Minerals") then return true end
  return false
end

local function ScanTracking()
  herbName = SpellName(HERB_SPELL, "Find Herbs")
  mineName = SpellName(MINE_SPELL, "Find Minerals")
  herbIdx, mineIdx = nil, nil
  local herbActive, mineActive, otherSpellActive = false, false, false

  if C_Minimap and C_Minimap.GetNumTrackingTypes then
    local ok, n = pcall(C_Minimap.GetNumTrackingTypes)
    if ok and Readable(n) and type(n) == "number" then
      for i = 1, n do
        local name, tex, active, kind, subType, spellID = GetTrackingEntry(i)
        if IsHerbEntry(name, tex, spellID) then
          herbIdx = i
          if active then herbActive = true end
        elseif IsMineEntry(name, tex, spellID) then
          mineIdx = i
          if active then mineActive = true end
        elseif active and (kind == "spell" or subType == 1) then
          otherSpellActive = true
        end
      end
    end
  end

  if herbIdx and mineIdx then
    timerUnsupported = false
  end
  hasHerb = (herbIdx ~= nil) or KnowsSpell(HERB_SPELL)
  hasMine = (mineIdx ~= nil) or KnowsSpell(MINE_SPELL)
  return herbActive, mineActive, otherSpellActive
end

local function GCDActive()
  if not (C_Spell and C_Spell.GetSpellCooldown) then return false end
  local ok, info = pcall(C_Spell.GetSpellCooldown, GCD_SPELL)
  if not ok or issecret(info) or type(info) ~= "table" then return false end
  return Readable(info.duration) and type(info.duration) == "number" and info.duration > 0
end

local function Paused()
  if InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) then return true end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
  if UnitOnTaxi and UnitOnTaxi("player") then return true end
  if UnitCastingInfo then
    local c = UnitCastingInfo("player")
    if issecret(c) or c ~= nil then return true end
  end
  if UnitChannelInfo then
    local c = UnitChannelInfo("player")
    if issecret(c) or c ~= nil then return true end
  end
  if GetNumLootItems then
    local n = GetNumLootItems()
    if Readable(n) and type(n) == "number" and n > 0 then return true end
  end
  if GCDActive() then return true end
  return false
end

local function StopTicker()
  if ticker then
    ticker:Cancel()
    ticker = nil
  end
end

local function Step()
  if not (ns.db and ns.db.trackSwap) then return end
  if blockedByClient or timerUnsupported then
    StopTicker()
    return
  end
  if not (hasHerb and hasMine) then return end
  if Paused() then return end

  if C_Minimap and C_Minimap.SetTracking and herbIdx and mineIdx then
    local herbActive, mineActive, otherSpellActive = ScanTracking()
    if herbActive and mineActive then return end
    if not herbActive and not mineActive and otherSpellActive then return end
    local target = herbActive and mineIdx or (mineActive and herbIdx) or (lastPick == herbIdx and mineIdx or herbIdx)
    lastPick = target
    tryingSwap = true
    lastTryAt = GetTime()
    pcall(C_Minimap.SetTracking, target, true)
    tryingSwap = false
  elseif hasHerb and hasMine then
    timerUnsupported = true
    StopTicker()
    if not warnedUnsupported then
      warnedUnsupported = true
      ns.Print("This client does not expose Find Herbs / Find Minerals on the minimap tracking list; bind a macro with /click ArsenalForeverTrackBtn to swap on keypress.")
    end
  end
end

local function ClampInterval(v)
  v = tonumber(v) or 3
  for _, opt in ipairs(T.INTERVALS) do
    if opt >= v then return opt end
  end
  return T.INTERVALS[#T.INTERVALS]
end

local function StartTickerIfNeeded()
  StopTicker()
  if not (ns.db and ns.db.trackSwap) then return end
  if blockedByClient or timerUnsupported then return end
  if not (hasHerb and hasMine) then return end
  if InCombatLockdown and InCombatLockdown() then return end
  if UnitIsDeadOrGhost then
    local ok, dead = pcall(UnitIsDeadOrGhost, "player")
    if ok and Readable(dead) and dead == true then return end
  end
  if not (C_Timer and C_Timer.NewTicker) then return end
  local interval = ClampInterval(ns.db.trackSwapInterval)
  ticker = C_Timer.NewTicker(interval, Step)
end

local events = CreateFrame("Frame")
local function SyncTrackEvents()
  events:UnregisterAllEvents()
  if not (ns.db and ns.db.trackSwap) then return end
  if blockedByClient then return end
  pcall(events.RegisterEvent, events, "SPELLS_CHANGED")
  pcall(events.RegisterEvent, events, "SKILL_LINES_CHANGED")
  if hasHerb and hasMine then
    pcall(events.RegisterEvent, events, "MINIMAP_UPDATE_TRACKING")
    pcall(events.RegisterEvent, events, "ADDON_ACTION_BLOCKED")
    pcall(events.RegisterEvent, events, "PLAYER_ENTERING_WORLD")
    pcall(events.RegisterEvent, events, "PLAYER_REGEN_DISABLED")
    pcall(events.RegisterEvent, events, "PLAYER_REGEN_ENABLED")
    pcall(events.RegisterEvent, events, "PLAYER_DEAD")
    pcall(events.RegisterEvent, events, "PLAYER_ALIVE")
    pcall(events.RegisterEvent, events, "PLAYER_UNGHOST")
  end
end

events:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_ACTION_BLOCKED" then
    if (tryingSwap or (GetTime() - lastTryAt < 0.15)) and Readable(arg1) and arg1 == ADDON then
      blockedByClient = true
      StopTicker()
      SyncTrackEvents()
      if not warnedBlocked then
        warnedBlocked = true
        ns.Print("WoW Forever requires a keypress for tracking swaps here; automatic timer paused. You can bind a macro with /click ArsenalForeverTrackBtn instead.")
      end
    end
    return
  end
  if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_DEAD" then
    StopTicker()
    return
  end
  if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
    StartTickerIfNeeded()
    return
  end
  if event == "MINIMAP_UPDATE_TRACKING" and GetTime() - lastTryAt < 0.2 then
    return
  end
  local prevBoth = hasHerb and hasMine
  ScanTracking()
  RefreshSecureButton()
  if (hasHerb and hasMine) ~= prevBoth then
    SyncTrackEvents()
  end
  if event ~= "MINIMAP_UPDATE_TRACKING" then
    StartTickerIfNeeded()
  end
end)

function T:ApplySettings()
  StopTicker()
  ScanTracking()
  RefreshSecureButton()
  SyncTrackEvents()
  if not (ns.db and ns.db.trackSwap) then return end
  StartTickerIfNeeded()
end

function T:StatusText()
  if blockedByClient or timerUnsupported then
    return "Timer blocked by client — use macro /click ArsenalForeverTrackBtn to swap on keypress."
  end
  if hasHerb and hasMine then
    if ns.db and ns.db.trackSwap then
      return string.format("Active: swapping %s & %s every %d s out of combat (pauses for other tracking).",
        herbName, mineName, ClampInterval(ns.db.trackSwapInterval))
    end
    return string.format("Both %s and %s detected — enable to alternate automatically.", herbName, mineName)
  end
  if hasHerb then
    return string.format("Only %s detected — idle (0%% CPU) until %s is also learned.", herbName, mineName)
  end
  if hasMine then
    return string.format("Only %s detected — idle (0%% CPU) until %s is also learned.", mineName, herbName)
  end
  return string.format("Neither %s nor %s detected — idle (0%% CPU).", herbName, mineName)
end

function T:Debug()
  ScanTracking()
  ns.Print(string.format("TrackSwap: enabled=%s interval=%ds ticker=%s hasHerb=%s (idx=%s) hasMine=%s (idx=%s) blocked=%s unsupported=%s",
    tostring(ns.db and ns.db.trackSwap or false),
    ClampInterval(ns.db and ns.db.trackSwapInterval),
    tostring(ticker ~= nil),
    tostring(hasHerb), tostring(herbIdx),
    tostring(hasMine), tostring(mineIdx),
    tostring(blockedByClient), tostring(timerUnsupported)))
  if C_Minimap and C_Minimap.GetNumTrackingTypes then
    local ok, n = pcall(C_Minimap.GetNumTrackingTypes)
    if ok and Readable(n) and type(n) == "number" then
      print(string.format("  C_Minimap tracking entries: %d", n))
      for i = 1, n do
        local name, tex, active, kind, subType, spellID = GetTrackingEntry(i)
        print(string.format("  [%d] %s  active=%s  type=%s  sub=%s  tex=%s  spell=%s",
          i, tostring(name), tostring(active), tostring(kind), tostring(subType), tostring(tex), tostring(spellID)))
      end
    else
      print("  C_Minimap.GetNumTrackingTypes() returned hidden/error")
    end
  else
    print("  C_Minimap tracking API not available")
  end
end
