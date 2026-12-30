-- ArsenalForever - Ready-icon slots (per character)
-- Up to 10 spells you drag in from your spellbook or action bars, in priority order. The icon
-- shows the first one you can use on your target right now: in range, off cooldown, usable
-- (mana, rage, form) and the right kind of target. Works for any class and any spell.
-- Saved in ArsenalForeverCharDB.slots as { [1..10] = { name = ..., id = ... } }; the name finds
-- the rank you know now, the ID is the fallback.

local ADDON, ns = ...

local P = {}
ns.Priority = P

P.MAX = 10
local SLOTS_VERSION = 2

local issecret = issecretvalue or function() return false end

local function Slots()
  ArsenalForeverCharDB = ArsenalForeverCharDB or {}
  ArsenalForeverCharDB.priority = nil   -- the old ordered list, replaced by the slots
  if not ArsenalForeverCharDB.slots then
    ArsenalForeverCharDB.slots = {}
    P:Reset()
  end
  return ArsenalForeverCharDB.slots
end

local function Clean(v)
  if v == nil or issecret(v) then return nil end
  return v
end

-- The spell ID to use for a slot: the rank you know by name, else the stored ID. Cached per slot
-- (keyed by the slot table, so a swap keeps it) and cleared on every spellbook rebuild (Sync).
local resolved = setmetatable({}, { __mode = "k" })
local overrides = {}

function P:InvalidateOverrides()
  wipe(overrides)
end
-- Point-blank AoE / trap abilities land around you and have no target reach the game can check,
-- so they only count within their effective yard radius. Matched by localized name from rank-1 IDs.
local PBAOE_IDS = {
  -- Hunter traps
  [1499] = 5,   -- Freezing Trap
  [13795] = 5,  -- Immolation Trap
  [13809] = 5,  -- Frost Trap
  [13813] = 5,  -- Explosive Trap
  [34600] = 5,  -- Snake Trap
  -- Warrior
  [1680] = 8,   -- Whirlwind
  [6343] = 8,   -- Thunder Clap
  [1160] = 10,  -- Demoralizing Shout
  [1161] = 10,  -- Challenging Shout
  [12323] = 10, -- Piercing Howl
  -- Paladin
  [26573] = 8,  -- Consecration
  [2812] = 10,  -- Holy Wrath
  -- Mage
  [122] = 10,   -- Frost Nova
  [120] = 10,   -- Cone of Cold
  [1449] = 10,  -- Arcane Explosion
  [11113] = 10, -- Blast Wave
  -- Priest
  [8122] = 8,   -- Psychic Scream
  [15237] = 10, -- Holy Nova
  -- Warlock
  [1949] = 10,  -- Hellfire
  [5484] = 10,  -- Howl of Terror
  -- Druid
  [779] = 5,    -- Swipe
  [99] = 10,    -- Demoralizing Roar
  [5209] = 10,  -- Challenging Roar
  -- Shaman
  [1535] = 10,  -- Fire Nova Totem
  [8190] = 8,   -- Magma Totem
  [2484] = 10,  -- Earthbind Totem
}
local pbaoeNames
local function PbaoeRange(name)
  if not pbaoeNames then
    pbaoeNames = {}
    for id, radius in pairs(PBAOE_IDS) do
      local info = C_Spell.GetSpellInfo(id)
      local n = info and Clean(info.name)
      if n then pbaoeNames[n] = radius end
    end
  end
  return name ~= nil and pbaoeNames[name] or nil
end

-- Curated rank-1 default spell IDs per class (resolved against the character's known spellbook).
local CLASS_DEFAULTS = {
  WARRIOR = { 5308, 7384, 6572, 12294, 23881, 23922, 1680, 100, 20252, 6552, 72, 1715, 772, 78, 7386, 355 },
  ROGUE = { 1833, 408, 1766, 1776, 14251, 53, 8676, 16511, 14278, 1752, 2098, 1943, 8647, 2094 },
  PALADIN = { 24275, 853, 20473, 20271, 879, 26573, 4987, 1152, 19750, 635, 1022, 633 },
  PRIEST = { 8092, 589, 2944, 15407, 14914, 585, 527, 8122, 17, 2061, 139, 2060, 2054, 2050 },
  SHAMAN = { 8042, 17364, 421, 8050, 8056, 403, 370, 8004, 1064, 331, 526, 2870 },
  MAGE = { 2136, 2139, 120, 122, 11366, 11113, 2948, 116, 133, 5143, 1449, 475 },
  WARLOCK = { 17877, 6789, 17962, 172, 348, 980, 18265, 5676, 686, 1120, 689, 5782 },
  DRUID = { 16979, 9005, 6785, 5221, 22568, 1079, 1822, 1082, 6807, 779, 5211, 16857, 8921, 5570, 2912, 5176, 18562, 774, 8936, 5185 },
}
local HUNTER_MELEE = { 1495, 19306, 2974, 2973 }

-- Spell facts that never change between rebuilds (harmful, helpful, reach), cached per ID.
local facts = {}
local function Facts(id)
  local f = facts[id]
  if f == nil then
    local info = C_Spell.GetSpellInfo(id)
    local name = info and Clean(info.name)
    local harm = Clean(C_Spell.IsSpellHarmful(id))
    local help = Clean(C_Spell.IsSpellHelpful(id))
    local mx = info and Clean(info.maxRange)
    f = info and {
      name = name,
      harmful = harm and true or false,
      helpful = help and true or false,
      maxRange = type(mx) == "number" and mx or 0,
      pbaoe = PbaoeRange(name),
    } or false
    facts[id] = f
  end
  return f or nil
end

function P:SpellID(slot)
  if not slot then return nil end
  local id = resolved[slot]
  if id == nil then
    local info = slot.name and C_Spell.GetSpellInfo(slot.name)
    id = (info and Clean(info.spellID)) or slot.id or false
    resolved[slot] = id
  end
  if not id then return nil end
  local cached = overrides[id]
  if cached ~= nil then return cached end
  local res = id
  if C_Spell.GetOverrideSpell then
    local ok, ov = pcall(C_Spell.GetOverrideSpell, id)
    ov = ok and Clean(ov) or nil
    if type(ov) == "number" and ov > 0 then res = ov end
  end
  overrides[id] = res
  return res
end

function P:Get(i)
  return Slots()[i]
end

function P:Set(i, spellID)
  local info = spellID and C_Spell.GetSpellInfo(spellID)
  local name = info and Clean(info.name)
  if not name then return end
  local slots = Slots()
  -- A spell sits in one slot only: dropping it again moves it.
  for j = 1, self.MAX do
    if slots[j] and slots[j].name == name then slots[j] = nil end
  end
  slots[i] = { name = name, id = spellID }
end

function P:Clear(i)
  Slots()[i] = nil
end

function P:Swap(i, j)
  local slots = Slots()
  slots[i], slots[j] = slots[j], slots[i]
end

-- Default: curated combat spells for your class from your known spellbook (preserving Hunter's
-- longest-reach shot order), topped up with remaining known harmful/helpful abilities.
function P:Reset()
  ArsenalForeverCharDB = ArsenalForeverCharDB or {}
  ArsenalForeverCharDB.slots = ArsenalForeverCharDB.slots or {}
  local slots = ArsenalForeverCharDB.slots
  wipe(slots)

  local abilities = (ns.Range and ns.Range.abilities) or {}
  local knownByName = {}
  for _, ab in ipairs(abilities) do
    if ab.name then knownByName[ab.name] = ab end
  end

  local used = {}
  local n = 0
  local function Add(name, id)
    if n >= self.MAX or not name or not id or used[name] then return end
    used[name] = true
    n = n + 1
    slots[n] = { name = name, id = id }
  end

  local function AddFromIDs(ids)
    if not ids then return end
    for _, defId in ipairs(ids) do
      if n >= self.MAX then return end
      local info = C_Spell.GetSpellInfo(defId)
      local defName = info and Clean(info.name)
      local ab = defName and knownByName[defName]
      if ab then Add(ab.name, ab.id) end
    end
  end

  local _, classToken
  if UnitClass then _, classToken = UnitClass("player") end
  if classToken == "HUNTER" then
    local attacks = (ns.Range and ns.Range.attacks) or {}
    local hasMin = false
    for _, a in ipairs(attacks) do if a.min > 0 then hasMin = true end end
    if hasMin then
      for _, a in ipairs(attacks) do
        if not a.auto and a.min > 0 then Add(a.name, a.id) end
      end
    end
    for _, a in ipairs(attacks) do
      if not a.auto then Add(a.name, a.id) end
    end
    AddFromIDs(HUNTER_MELEE)
    for _, ab in ipairs(abilities) do
      if not ab.auto and not ab.pet and ab.harm and ab.max < 100 then
        Add(ab.name, ab.id)
      end
    end
  else
    AddFromIDs(CLASS_DEFAULTS[classToken])
    for _, ab in ipairs(abilities) do
      if n >= self.MAX then break end
      if not ab.auto and not ab.pet and ab.harm and ab.max < 100 then
        Add(ab.name, ab.id)
      end
    end
    for _, ab in ipairs(abilities) do
      if n >= self.MAX then break end
      if not ab.auto and not ab.pet and ab.help and ab.max > 0 and ab.max < 100 then
        Add(ab.name, ab.id)
      end
    end
  end

  if n > 0 or next(knownByName) ~= nil then
    ArsenalForeverCharDB.slotsVersion = SLOTS_VERSION
  end
end

-- Spells arrive in the spellbook after login; fill the slots once if they are still empty
-- or upgrade untouched characters once to the multi-class default set.
function P:Sync()
  for slot in pairs(resolved) do resolved[slot] = nil end
  wipe(overrides)
  wipe(facts)
  local slots = Slots()
  if not ArsenalForeverCharDB.slotsTouched
      and (next(slots) == nil or ArsenalForeverCharDB.slotsVersion ~= SLOTS_VERSION) then
    self:Reset()
  end
end

function P:Touched()
  ArsenalForeverCharDB.slotsTouched = true
end

local function InCloseRange(radius, state, hi)
  if state == "melee" then return true end
  if hi ~= nil and hi <= radius then return true end
  if radius >= 8 and state == "dead" then return true end
  return false
end

-- Can the spell be used on the target right now? state is the counter's colour band and hi is
-- the measured upper yard bound, so melee and point-blank AoE abilities work on every class.
-- Cheapest checks first: the cooldown lookup comes last, as the game hands back a new table for it.
local function Usable(id, ready, state, hostile, hi)
  local f = Facts(id)
  if not f then return false end
  local harmful, maxRange = f.harmful, f.maxRange
  if f.pbaoe then
    if not (hostile or f.helpful) then return false end
    if not InCloseRange(f.pbaoe, state, hi) then return false end
  else
    if harmful and not f.helpful and not hostile then return false end
    if f.helpful and not harmful and hostile then return false end
    local R = ns.Range
    local v
    if R and R.spellRange and R.spellRangeGen and R.spellRangeGen[f.name] == R.measureGen then
      v = R.spellRange[f.name]
    end
    if v == nil then
      v = C_Spell.IsSpellInRange(id, "target")
      if issecret(v) then v = nil end
    end
    if v == false or v == 0 then return false end
    if v == nil then
      -- No answer: a spell with a reach can't be cast on this target; a harmful range-0 spell
      -- (unknown PBAoE) needs close range; a self buff (non-harmful, range 0) is always usable.
      if maxRange ~= 0 then return false end
      if harmful and not InCloseRange(5, state, hi) then return false end
    elseif harmful and maxRange == 0 and not InCloseRange(5, state, hi) then
      -- Some melee abilities answer "in range" at any distance; trust the range reading instead.
      return false
    end
  end
  if C_Spell.IsSpellUsable then
    local ok = C_Spell.IsSpellUsable(id)
    if ok ~= nil and not issecret(ok) and not ok then return false end
  end
  return ready(id) and true or false
end

-- The spell ID to show: the first slot you can use on the target right now.
function P:Pick(ready, state, hostile, hi)
  local slots = Slots()
  for i = 1, self.MAX do
    local id = self:SpellID(slots[i])
    if id and Usable(id, ready, state, hostile, hi) then return id end
  end
end
