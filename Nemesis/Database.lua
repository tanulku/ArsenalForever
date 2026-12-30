-- ArsenalForever/Nemesis - Database
-- SavedVariables layout and the Ledger API (enemy records + lookups).
--
-- Forever notes:
--  * Records are keyed by player GUID whenever the client exposes it. Realm
--    names can be blank on Forever and the realm slot of UnitName/UnitFullName
--    may hold a character's surname, so "Name-Realm" is not a stable identity.
--  * Manually added enemies have no GUID until they are legitimately seen; they
--    are linked to a GUID only when exactly one unlinked record has that name.

local ADDON, root = ...
local ns = root.Nemesis
local C = ns.Const
local L = ns.L

local DB = {}
ns.DB = DB

local Ledger = {}
ns.Ledger = Ledger

local byGUID = {}
local byName = {}

---------------------------------------------------------------------------
-- Init / migration
---------------------------------------------------------------------------
function DB:Init()
  ArsenalForeverDB = ArsenalForeverDB or {}
  ArsenalForeverDB.nemesis = ArsenalForeverDB.nemesis or {}
  local db = ArsenalForeverDB.nemesis
  db.version = db.version or C.DB_VERSION
  db.settings = db.settings or {}
  for k, v in pairs(C.DEFAULT_SETTINGS) do
    if db.settings[k] == nil then db.settings[k] = v end
  end
  db.settings.themeOverride = nil
  db.characters = db.characters or {}
  ns.db = db
  ns.settings = db.settings
  self:Migrate(db)
end

function DB:Migrate(db)
  -- Future schema upgrades go here, keyed on db.version.
  db.version = C.DB_VERSION
end

local function PlayerKey()
  local guid = ns.Safe(UnitGUID("player"))
  if guid then return guid end
  return ns.Safe(UnitName("player")) or "unknown"
end

function DB:InitCharacter()
  local key = PlayerKey()
  local char = ns.db.characters[key] or {}
  ns.db.characters[key] = char
  local name, suffix = UnitName("player")
  char.name = ns.Safe(name) or char.name
  char.nameSuffix = ns.Safe(suffix) or char.nameSuffix
  char.faction = ns.Safe(UnitFactionGroup("player")) or char.faction
  char.enemies = char.enemies or {}
  if char.pvpDeaths == nil then
    -- Seed from existing records (from before deaths were counted separately).
    local n = 0
    for _, rec in pairs(char.enemies) do
      if not rec.synthetic then n = n + (rec.deathsTo or 0) end
    end
    char.pvpDeaths = n
  end
  ns.char = char
  Ledger:BuildIndex()
end

function DB:RefreshFaction()
  if not ns.char then return end
  local f = ns.Safe(UnitFactionGroup("player"))
  if f and f ~= ns.char.faction then
    ns.char.faction = f
  end
end

---------------------------------------------------------------------------
-- Indexes
---------------------------------------------------------------------------
local function NameKey(name)
  return name and name:lower() or nil
end

local function IndexAdd(rec)
  if rec.guid then byGUID[rec.guid] = rec.key end
  local nk = NameKey(rec.name)
  if nk then
    byName[nk] = byName[nk] or {}
    byName[nk][rec.key] = true
  end
end

local function IndexRemove(rec)
  if rec.guid and byGUID[rec.guid] == rec.key then byGUID[rec.guid] = nil end
  local nk = NameKey(rec.name)
  if nk and byName[nk] then
    byName[nk][rec.key] = nil
    if next(byName[nk]) == nil then byName[nk] = nil end
  end
end

local totalsCache

function Ledger:BuildIndex()
  wipe(byGUID)
  wipe(byName)
  totalsCache = nil
  for _, rec in pairs(self:Enemies()) do IndexAdd(rec) end
end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------
function Ledger:Enemies()
  return ns.char and ns.char.enemies or {}
end

function Ledger:Get(key)
  return key and self:Enemies()[key] or nil
end

function Ledger:FindByGUID(guid)
  if not guid then return nil end
  return self:Get(byGUID[guid])
end

function Ledger:HasPotentialMatch(guid, name)
  if guid and byGUID[guid] then return true end
  if name then
    local nk = NameKey(name)
    if nk and byName[nk] then return true end
  end
  return false
end

-- All records whose name (or name+realm, or key) matches `text`, case-insensitive.
-- Synthetic test records only match when `synthetic` is true.
function Ledger:FindByName(text, synthetic)
  local out = {}
  if not text or text == "" then return out end
  local q = text:lower()
  local base = q:match("^([^%-]+)%-") or q
  local function MatchRec(rec)
    if not rec then return false end
    local sameSynthetic = (rec.synthetic and true or false) == (synthetic and true or false)
    local n = sameSynthetic and rec.name and rec.name:lower()
    local full = rec.realm and rec.realm ~= "" and n and (n .. "-" .. rec.realm:lower()) or nil
    local spaced = rec.realm and rec.realm ~= "" and n and (n .. " " .. rec.realm:lower()) or nil
    return rec.key:lower() == q or q == full or q == spaced or (n == q) or (n == base and not full)
  end
  local seen = {}
  local indexed = byName[base]
  if indexed then
    for key in pairs(indexed) do
      local rec = self:Get(key)
      if MatchRec(rec) then
        seen[key] = true
        out[#out + 1] = rec
      end
    end
  end
  local direct = self:Get(text)
  if direct and not seen[direct.key] and MatchRec(direct) then
    seen[direct.key] = true
    out[#out + 1] = direct
  end
  -- Fallback scan only if indexed lookup missed and query could match a key/realm/prefix form.
  if #out == 0 and (q:find("-", 1, true) or q:find(":", 1, true) or q:find(" ", 1, true)) then
    for key, rec in pairs(self:Enemies()) do
      if not seen[key] and MatchRec(rec) then
        out[#out + 1] = rec
      end
    end
  end
  return out
end

local function NewRecord(key, info)
  local now = ns.Now()
  return {
    key = key,
    guid = info.guid,
    name = info.name or L["Unknown"],
    realm = info.realm,
    faction = info.faction,
    race = info.race,
    class = info.class,
    level = info.level,

    deathsTo = 0,
    likelyDeaths = 0,
    revengeKills = 0,

    firstEncounter = now,
    lastKilledPlayerAt = 0,
    lastSeenAt = 0,
    lastRevengeAt = 0,
    lastSightingBonusAt = 0,

    firstZone = nil,
    lastDeathZone = nil,
    lastSeenZone = nil,
    zoneDeaths = {},

    autoHate = 0,
    hateScore = 0,
    manualHateAdjustment = 0,
    rank = C.RANKS[1].key,

    notes = "",
    muted = false,
    pinned = false,
    synthetic = info.synthetic or nil,
    history = {},
  }
end

local INFO_FIELDS = { "faction", "race", "class", "level" }
-- Fills only the fields the client actually provided; never erases data.
-- Returns true if any field on the record actually changed.
function Ledger:UpdateInfo(rec, info)
  local changed = false
  for _, f in ipairs(INFO_FIELDS) do
    if info[f] ~= nil and rec[f] ~= info[f] then
      rec[f] = info[f]
      changed = true
    end
  end
  if info.realm and info.realm ~= "" and (not rec.realm or rec.realm == "") then
    rec.realm = info.realm
    changed = true
  end
  if info.guid and not rec.guid then
    rec.guid = info.guid
    byGUID[info.guid] = rec.key
    changed = true
  end
  return changed
end

-- Finds the record that corresponds to legitimately observed `info`
-- (from a unit or GUID). Links a single unlinked manual record by name.
function Ledger:Match(info)
  if info.guid then
    local rec = self:FindByGUID(info.guid)
    if rec then return rec end
  end
  local keys = info.name and byName[NameKey(info.name)]
  if not keys then return nil end
  local candidate
  for key in pairs(keys) do
    local rec = self:Get(key)
    if rec and not rec.guid and not rec.synthetic then
      -- An explicit realm on the record must be matched, never wildcarded.
      local hasRealm = rec.realm and rec.realm ~= ""
      local realmOk = not hasRealm or (info.realm and rec.realm:lower() == info.realm:lower())
      if realmOk then
        if candidate then return nil end -- ambiguous: never merge by name alone
        candidate = rec
      end
    end
  end
  if candidate then self:UpdateInfo(candidate, info) end
  return candidate
end

function Ledger:FindOrCreate(info)
  local rec = not info.synthetic and self:Match(info) or nil
  if rec then
    self:UpdateInfo(rec, info)
    return rec, false
  end
  local key
  if info.synthetic then
    key = "test:" .. info.name
  elseif info.guid then
    key = info.guid
  else
    key = "name:" .. info.name .. ((info.realm and info.realm ~= "") and ("-" .. info.realm) or "")
  end
  local existing = self:Get(key)
  if existing then
    self:UpdateInfo(existing, info)
    return existing, false
  end
  rec = NewRecord(key, info)
  self:Enemies()[key] = rec
  IndexAdd(rec)
  ns.HateMeter:Recalculate(rec)
  return rec, true
end

function Ledger:Remove(key)
  local rec = self:Get(key)
  if not rec then return false end
  IndexRemove(rec)
  self:Enemies()[key] = nil
  totalsCache = nil
  ns:Fire("LEDGER_CHANGED", key, "removed")
  return true
end

function Ledger:Changed(rec, reason)
  totalsCache = nil
  ns:Fire("LEDGER_CHANGED", rec and rec.key, reason)
end

function Ledger:List()
  local out = {}
  for _, rec in pairs(self:Enemies()) do out[#out + 1] = rec end
  return out
end

-- Totals exclude synthetic test records. `deaths` counts your deaths, not
-- per-enemy credits, so a 3-player gank adds one.
function Ledger:Totals()
  if not totalsCache then
    local t = { enemies = 0, deaths = 0, revenge = 0, top = nil }
    for _, rec in pairs(self:Enemies()) do
      if not rec.synthetic then
        t.enemies = t.enemies + 1
        t.revenge = t.revenge + (rec.revengeKills or 0)
        if not t.top or rec.hateScore > t.top.hateScore then t.top = rec end
      end
    end
    totalsCache = t
  end
  totalsCache.deaths = ns.char and ns.char.pvpDeaths or 0
  return totalsCache
end

function Ledger:PurgeSynthetic()
  local n = 0
  for key, rec in pairs(self:Enemies()) do
    if rec.synthetic then
      IndexRemove(rec)
      self:Enemies()[key] = nil
      n = n + 1
    end
  end
  if n > 0 then
    totalsCache = nil
    ns:Fire("LEDGER_CHANGED", nil, "purged")
  end
  return n
end

---------------------------------------------------------------------------
-- Reading identity from the client (secret-safe)
---------------------------------------------------------------------------
local function PositiveLevel(lvl)
  lvl = ns.Safe(lvl)
  if type(lvl) == "number" and lvl > 0 then return lvl end
  return nil
end

function Ledger:InfoFromUnit(unit, preGuid, preName, preRealm)
  if not unit or (preName == nil and (not ns.Safe(UnitExists(unit)) or not ns.Safe(UnitIsPlayer(unit)))) then
    return nil
  end
  local name, realm
  if preName ~= nil then
    name, realm = preName, preRealm
  else
    name, realm = UnitName(unit)
    name, realm = ns.Safe(name), ns.Safe(realm)
  end
  if not name or name == "" or name == UNKNOWNOBJECT then return nil end
  local guid = preGuid
  if guid == nil then guid = ns.Safe(UnitGUID(unit)) end
  local race = ns.Safe((UnitRace(unit)))
  local _, classFile = UnitClass(unit)
  return {
    guid = guid,
    name = name,
    realm = (realm and realm ~= "") and realm or nil,
    faction = ns.Safe((UnitFactionGroup(unit))),
    race = race,
    class = ns.Safe(classFile),
    level = PositiveLevel(UnitLevel(unit)),
  }
end

function Ledger:InfoFromGUID(guid)
  guid = ns.Safe(guid)
  if not guid or not guid:find("^Player%-") then return nil end
  local _, classFile, race, _, _, name, realm = ns.Call("GetPlayerInfoByGUID", guid)
  name = ns.Safe(name)
  if not name or name == "" then return { guid = guid } end
  realm = ns.Safe(realm)
  return {
    guid = guid,
    name = name,
    realm = (realm and realm ~= "") and realm or nil,
    race = ns.Safe(race),
    class = ns.Safe(classFile),
  }
end

ns:Listen("ENTERING_WORLD", function() DB:RefreshFaction() end)
