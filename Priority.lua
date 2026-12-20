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
-- Hunter traps land at your feet and have no reach the game can check, so they only count in
-- melee range. Matched by name (any rank, any language) from their first ranks.
local TRAP_IDS = { 1499, 13795, 13809, 13813, 34600 } -- Freezing, Immolation, Frost, Explosive, Snake
local traps
local function IsTrap(name)
  if not traps then
    traps = {}
    for _, id in ipairs(TRAP_IDS) do
      local info = C_Spell.GetSpellInfo(id)
      if info and info.name then traps[info.name] = true end
    end
  end
  return name ~= nil and traps[name] == true
end

-- Spell facts that never change between rebuilds (harmful, helpful, reach), cached per ID.
local facts = {}
local function Facts(id)
  local f = facts[id]
  if f == nil then
    local info = C_Spell.GetSpellInfo(id)
    f = info and {
      name = info.name,
      harmful = C_Spell.IsSpellHarmful(id),
      helpful = C_Spell.IsSpellHelpful(id),
      maxRange = info.maxRange or 0,
      trap = IsTrap(info.name),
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
  return id or nil
end

function P:Get(i)
  return Slots()[i]
end

function P:Set(i, spellID)
  local info = spellID and C_Spell.GetSpellInfo(spellID)
  if not info then return end
  local slots = Slots()
  -- A spell sits in one slot only: dropping it again moves it.
  for j = 1, self.MAX do
    if slots[j] and slots[j].name == info.name then slots[j] = nil end
  end
  slots[i] = { name = info.name, id = spellID }
end

function P:Clear(i)
  Slots()[i] = nil
end

function P:Swap(i, j)
  local slots = Slots()
  slots[i], slots[j] = slots[j], slots[i]
end

-- Default: up to 10 of your ranged attacks that have a cooldown worth watching, longest reach
-- first (Auto Shot / Shoot repeat on their own and are left out).
function P:Reset()
  local slots = ArsenalForeverCharDB.slots
  wipe(slots)
  local hasMin = false
  for _, a in ipairs(ns.Range.attacks) do if a.min > 0 then hasMin = true end end
  local n = 0
  for _, a in ipairs(ns.Range.attacks) do
    if n < self.MAX and not a.auto and (not hasMin or a.min > 0) then
      n = n + 1
      slots[n] = { name = a.name, id = a.id }
    end
  end
end

-- Spells arrive in the spellbook after login; fill the slots once if they are still empty
-- because the spellbook wasn't ready the first time.
function P:Sync()
  for slot in pairs(resolved) do resolved[slot] = nil end
  wipe(facts)
  local slots = Slots()
  if next(slots) == nil and not ArsenalForeverCharDB.slotsTouched then self:Reset() end
end

function P:Touched()
  ArsenalForeverCharDB.slotsTouched = true
end

-- Can the spell be used on the target right now? state is the counter's colour band, so a melee
-- ability only counts in real melee range.
-- Cheapest checks first: the cooldown lookup comes last, as the game hands back a new table for it.
local function Usable(id, ready, state, hostile)
  local f = Facts(id)
  if not f then return false end
  local harmful, maxRange = f.harmful, f.maxRange
  if f.trap then
    if not (hostile and state == "melee") then return false end
  else
    if harmful and not hostile then return false end
    if f.helpful and not harmful and hostile then return false end
    local v = ns.Range and ns.Range.spellRange and ns.Range.spellRange[f.name]
    if v == nil then
      v = C_Spell.IsSpellInRange(id, "target")
      if issecret(v) then v = nil end
    end
    if v == false or v == 0 then return false end
    if v == nil then
      -- No answer: a spell with a reach can't be cast on this target; one without (a self buff)
      -- can always be used.
      if maxRange ~= 0 or harmful then return false end
    elseif harmful and maxRange == 0 and state ~= "melee" then
      -- Some melee abilities answer "in range" at any distance; trust the counter instead.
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
function P:Pick(ready, state, hostile)
  local slots = Slots()
  for i = 1, self.MAX do
    local id = self:SpellID(slots[i])
    if id and Usable(id, ready, state, hostile) then return id end
  end
end
