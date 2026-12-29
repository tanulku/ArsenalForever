-- ArsenalForever/Nemesis - Death attribution
-- The highest-risk module: decides who (if anyone) killed the player.
--
-- Forever constraints (verified against the Midnight-era API Forever ships):
--  * COMBAT_LOG_EVENT_UNFILTERED is not available to addons; registering it
--    can trigger ADDON_ACTION_BLOCKED, so this addon never touches it.
--  * C_DeathRecap is protected for addon code, so it is not called here.
--    (/nemesis debug api only reports whether it exists.)
--  * Unit identity/target information can be secret in restricted contexts;
--    every read goes through ns.Safe and missing data degrades to UNKNOWN.
--
-- What remains is legitimate, client-visible evidence: enemy players the
-- client showed us (nameplates, target, focus, mouseover) and whether they
-- were targeting the player shortly before death. Confidence levels:
--  CONFIRMED  reserved for a future reliable source (or the user's own answer)
--  HIGH       exactly one enemy player was targeting you at/just before death
--  UNCERTAIN  several enemies were targeting you, or only enemies you were
--             fighting (your target) are known
--  UNKNOWN    no enemy-player evidence: nothing is recorded

local ADDON, root = ...
local ns = root.Nemesis
local C = ns.Const
local CONF = C.CONFIDENCE
local A = C.ATTRIBUTION

local DA = {}
ns.DeathAttribution = DA

-- key (guid or "n:name") -> { info, seenAt, targetingMeAt, myTargetAt }
local observed = {}
local lastPrune = 0
local lastDeathAt = 0
local trackable = true
local UNIT_TARGET = {}

local function UnitTargetToken(unit)
  local t = UNIT_TARGET[unit]
  if not t then
    t = unit .. "target"
    UNIT_TARGET[unit] = t
  end
  return t
end

local function RefreshZone()
  trackable = ns.ZoneRules:IsTrackable()
end

local function EntryKey(info)
  return info.guid or ("n:" .. info.name .. (info.realm and ("-" .. info.realm) or ""))
end

local function Prune(now)
  if now - lastPrune < 30 then return end
  lastPrune = now
  for k, e in pairs(observed) do
    if now - e.seenAt > A.CACHE_TTL then observed[k] = nil end
  end
end

-- Records what the client legitimately shows about an enemy player unit.
function DA:Observe(unit, isMyTarget)
  if not trackable then return end
  local now = GetTime()
  local guid = ns.Safe(UnitGUID(unit))
  local existing = guid and observed[guid]
  if existing and now - existing.seenAt < 10 then
    existing.seenAt = now
    if ns.Safe(UnitIsUnit(UnitTargetToken(unit), "player")) then existing.targetingMeAt = now end
    if isMyTarget then existing.myTargetAt = now end
    Prune(now)
    return
  end
  if not ns.ZoneRules:IsEnemyPlayer(unit) then return end
  local info = ns.Ledger:InfoFromUnit(unit)
  if not info then return end
  local key = EntryKey(info)
  local e = observed[key]
  if not e then
    e = {}
    observed[key] = e
  end
  e.info = info
  e.seenAt = now
  if ns.Safe(UnitIsUnit(UnitTargetToken(unit), "player")) then e.targetingMeAt = now end
  if isMyTarget then e.myTargetAt = now end
  Prune(now)
end

local function ScanVisible()
  DA:Observe("target", true)
  DA:Observe("focus")
  DA:Observe("mouseover")
  if C_NamePlate and C_NamePlate.GetNamePlates then
    for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
      if plate and not (plate.IsForbidden and plate:IsForbidden()) then
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit then DA:Observe(unit) end
      end
    end
  end
end

local function SortByTargetingMe(a, b)
  return (a.targetingMeAt or 0) > (b.targetingMeAt or 0)
end

local function SortByMyTarget(a, b)
  return (a.myTargetAt or 0) > (b.myTargetAt or 0)
end

-- Returns killerInfo|nil, confidence, evidence (list of strings), candidates (list of info)
function DA:GetLikelyKiller()
  local now = GetTime()
  local targeting, fighting = {}, {}
  local evidence = {}

  for _, e in pairs(observed) do
    if e.targetingMeAt and now - e.targetingMeAt <= A.WINDOW then
      targeting[#targeting + 1] = e
    elseif e.myTargetAt and now - e.myTargetAt <= A.WINDOW then
      fighting[#fighting + 1] = e
    end
  end
  table.sort(targeting, SortByTargetingMe)
  table.sort(fighting, SortByMyTarget)

  for _, e in ipairs(targeting) do
    evidence[#evidence + 1] = string.format("%s targeting you %.1fs before death", ns.DisplayName(e.info), now - e.targetingMeAt)
  end
  for _, e in ipairs(fighting) do
    evidence[#evidence + 1] = string.format("%s was your target %.1fs before death", ns.DisplayName(e.info), now - e.myTargetAt)
  end

  local candidates = {}
  for _, list in ipairs({ targeting, fighting }) do
    for _, e in ipairs(list) do
      if #candidates < A.MAX_CANDIDATES then candidates[#candidates + 1] = e.info end
    end
  end

  -- HIGH needs a single enemy targeting you and no other enemy involved.
  if #targeting == 1 and #fighting == 0 then
    return targeting[1].info, CONF.HIGH, evidence, candidates
  elseif #candidates > 0 then
    return nil, CONF.UNCERTAIN, evidence, candidates
  end
  evidence[#evidence + 1] = "no enemy player evidence"
  return nil, CONF.UNKNOWN, evidence, candidates
end

function DA:ClearDeathEvidence()
  for _, e in pairs(observed) do
    e.targetingMeAt = nil
    e.myTargetAt = nil
  end
end

---------------------------------------------------------------------------
-- Death handling
---------------------------------------------------------------------------
local function OnPlayerDead()
  local now = GetTime()
  if now - lastDeathAt < 5 then return end
  lastDeathAt = now

  local isTrackable, reason = ns.ZoneRules:IsTrackable()
  trackable = isTrackable
  if isTrackable then ScanVisible() end
  local killer, conf, evidence, candidates = DA:GetLikelyKiller()
  table.insert(evidence, 1, "zone rule: " .. reason)
  ns.Debug:Log("death: confidence=%s trackable=%s", conf, tostring(isTrackable))
  ns.Debug:Snapshot("death " .. conf .. (killer and (" " .. ns.DisplayName(killer)) or ""), evidence)
  DA.lastEvidence = evidence
  DA:ClearDeathEvidence()

  if not isTrackable then return end
  local s = ns.settings
  -- Time and zone are captured now, so a late prompt answer records this death correctly.
  local death = { at = ns.Now(), zone = ns.CurrentZone() }

  if conf == CONF.CONFIRMED or (conf == CONF.HIGH and s.autoRecordHigh) then
    ns.Rivalry:RecordDeath(killer, conf, death)
  elseif conf == CONF.UNCERTAIN and s.includeUncertain and #candidates == 1 then
    ns.Rivalry:RecordDeath(candidates[1], CONF.UNCERTAIN, death)
  elseif #candidates > 0 then
    ns:Fire("KILLER_PROMPT", candidates, conf, death)
  end
end

-- The player's own answer to "Who killed you?" is treated as confirmed.
-- Several players can share one death (a gank); each gets the death credited,
-- one banner announces them together. A death context is consumed only once.
function DA:ConfirmCandidates(list, death)
  if not list or #list == 0 or not death or death.recorded then return end
  death.recorded = true
  local group = #list
  local recs = {}
  for _, info in ipairs(list) do
    recs[#recs + 1] = ns.Rivalry:RecordDeath(info, CONF.CONFIRMED, death, { group = group, quiet = group > 1 })
  end
  if group > 1 then ns:Fire("GROUP_DEATH_RECORDED", recs) end
end

ns:Listen("LOGIN", RefreshZone)
ns:Listen("ENTERING_WORLD", RefreshZone)
ns:Listen("SETTINGS_CHANGED", RefreshZone)

ns:Listen("DB_READY", function()
  ns:On("PLAYER_DEAD", OnPlayerDead)
  ns:On("ZONE_CHANGED_NEW_AREA", RefreshZone)
  ns:On("ZONE_CHANGED", RefreshZone)
  ns:On("ZONE_CHANGED_INDOORS", RefreshZone)
  ns:On("NAME_PLATE_UNIT_ADDED", function(unit) DA:Observe(unit) end)
  ns:On("PLAYER_TARGET_CHANGED", function() DA:Observe("target", true) end)
  ns:On("UPDATE_MOUSEOVER_UNIT", function() DA:Observe("mouseover") end)
  ns:On("PLAYER_FOCUS_CHANGED", function() DA:Observe("focus") end)
  ns:On("UNIT_TARGET", function(unit)
    if not unit or ns.IsSecret(unit) then return end
    -- Party/raid units are allies; only these tokens can be enemy players.
    if unit == "target" or unit == "focus" or unit == "mouseover" or unit:find("^nameplate") then
      DA:Observe(unit, unit == "target")
    end
  end)
end)
