-- ArsenalForever - Range to a unit
-- The game never gives an addon the distance to another player, only yes/no range checks. Each
-- check is a "step": your spells (at their reach), range-check items and the two interact
-- distances. The unit lies between the largest step it is out of and the smallest it is in.
--
-- Spells with a minimum range (hunter shots, Sniper Shot) are in range only between their
-- minimum and maximum, so their "out" is ambiguous. They count at BOTH ends: "in" puts the
-- unit inside [min, max]; "out" puts it past max once another step shows it is beyond min.

local ADDON, ns = ...

local R = {}
ns.Range = R
R.attacks = {}      -- your ranged attacks, longest reach first (see Build)
R.abilities = {}    -- all known active player spells (melee, ranged, heals, utility), for Priority defaults
R.hostile = false   -- whether the last Measure unit was attackable
R.spellRange = {}   -- last Measure's target spell range answers, keyed by spell name
R.spellRangeGen = {} -- generation stamp per spell name (avoids wiping R.spellRange every tick)
R.measureGen = 0

-- Auto-attack / filler shoot & throw spells skipped when populating default Priority slots.
local AUTO_IDS = {
  [75] = true,    -- Auto Shot
  [2480] = true,  -- Shoot Bow
  [2764] = true,  -- Throw
  [3018] = true,  -- Shoot
  [5019] = true,  -- Shoot Wand
  [6603] = true,  -- Auto Attack
  [7918] = true,  -- Shoot Crossbow
  [7919] = true,  -- Shoot Gun
}

local MAX_STEP = 100   -- some spells reach "anywhere"; no attack reaches past the longest item step
local MELEE = 5        -- yd; melee abilities report range 0, their reach counts as this step
local issecret = issecretvalue or function() return false end

-- Interact distances (index -> yd), by race; from Good Range.
local INTERACT = { [3] = 8, [4] = 28 }
local INTERACT_RACE = { Tauren = { [3] = 6, [4] = 25 }, Scourge = { [3] = 7, [4] = 27 } }

local RANGE_TTL = 10   -- s; fallback refresh interval (player UNIT_AURA also marks ranges dirty)
local RANGE_MIN_REFRESH = 0.5   -- s; throttle aura-driven range rebuilds during buff/HoT storms

local steps = {}    -- { range, harmItems, friendItems, interact }
local spells = {}   -- { id, name, harm, help, pet, mn, mx } (mn, mx: the reach, refreshed on aura/TTL)
local rangesAt = -math.huge
local rangesDirty = false
local nilStepGUID
local nilStepHostile
local nilSteps = {}

local auraFrame
local auraActive = false
if CreateFrame then
  auraFrame = CreateFrame("Frame")
  if auraFrame and auraFrame.SetScript then
    auraFrame:SetScript("OnEvent", function() rangesDirty = true end)
  end
end

function R:SetActive(on)
  on = on and true or false
  if on == auraActive then return end
  auraActive = on
  if not auraFrame then return end
  if on then
    rangesDirty = true
    if auraFrame.RegisterUnitEvent then pcall(auraFrame.RegisterUnitEvent, auraFrame, "UNIT_AURA", "player") end
  else
    if auraFrame.UnregisterAllEvents then auraFrame:UnregisterAllEvents() end
  end
end

-- Spells that target your own pet: IsSpellInRange checks your pet even when you target another
-- friendly player or NPC, which would clamp that target's range to your pet's distance.
-- Matched by name (any rank, any language) from their first ranks.
local PET_SPELL_IDS = { 136, 755, 883, 982, 1002, 2641, 6991, 18708, 19028, 19574, 19577, 34026 }
local petSpells
local function IsPetSpell(name)
  if not petSpells then
    petSpells = {}
    for _, id in ipairs(PET_SPELL_IDS) do
      local info = C_Spell.GetSpellInfo(id)
      if info and not issecret(info.name) and info.name then petSpells[info.name] = true end
    end
  end
  return name ~= nil and petSpells[name] == true
end

-- Scratch lists for Measure, emptied on each call. Their entry tables are kept in pools and reused,
-- so a tick doesn't allocate a table for every check.
local plain, mins, attacks, ties = {}, {}, {}, {}
local pools = { plain = {}, mins = {}, attacks = {} }
-- Shots with a minimum range and the same reach answer alike (a hunter's 8-35 yd shots), so each
-- reach is checked once per tick; keyed by min * 1024 + max.
local shared = {}
local sharedGen = {}
local measureGen = 0
local function Add(list, pool, a, b, c, d)
  local n = #list + 1
  local e = pool[n]
  if not e then e = {}; pool[n] = e end
  e[1], e[2], e[3], e[4] = a, b, c, d
  list[n] = e
end

-- true / false, or nil when the game gives no (or a hidden) answer.
local function Bool(v)
  if issecret(v) or v == nil then return nil end
  if v == true or v == 1 then return true end
  if v == false or v == 0 then return false end
  return nil
end

---------------------------------------------------------------------------
-- Pure part: the bracket from check results (tested outside the game).
---------------------------------------------------------------------------
-- plain: { {range, inRange}, ... } for checks without a minimum range.
-- mins:  { {min, max, inRange}, ... } for spells with a minimum range.
-- Returns lo (largest range it is past, 0 if none) and hi (smallest range it is within, or nil).
function R.Bracket(plainList, minList)
  local lo, hi = 0, nil
  for _, c in ipairs(plainList) do
    if c[2] then
      if not hi or c[1] < hi then hi = c[1] end
    elseif c[1] > lo then
      lo = c[1]
    end
  end
  -- Checks that measure slightly differently can disagree at an edge: trust the "in" answers.
  if hi and lo >= hi then
    lo = 0
    for _, c in ipairs(plainList) do
      if not c[2] and c[1] < hi and c[1] > lo then lo = c[1] end
    end
  end
  -- Twice, because one min-range answer can settle another.
  for _ = 1, 2 do
    for _, m in ipairs(minList or {}) do
      local mn, mx, v = m[1], m[2], m[3]
      if v then
        if mn > lo and (not hi or mn < hi) then lo = mn end
        if not hi or mx < hi then hi = mx end
      elseif lo >= mn and mx > lo and (not hi or mx < hi) then
        lo = mx
      end
    end
  end
  return lo, hi
end

---------------------------------------------------------------------------
-- Building the steps from your spellbook and the item lists.
---------------------------------------------------------------------------
local function Spellbook()
  local out = {}
  local SB = C_SpellBook
  if SB and SB.GetNumSpellBookSkillLines then
    local bank = Enum.SpellBookSpellBank.Player
    for line = 1, SB.GetNumSpellBookSkillLines() do
      local info = SB.GetSpellBookSkillLineInfo(line)
      if info and not info.shouldHide then
        for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
          local item = SB.GetSpellBookItemInfo(i, bank)
          if item and item.itemType == Enum.SpellBookItemType.Spell and not item.isPassive
              and not item.isOffSpec and item.spellID then
            out[#out + 1] = item.spellID
          end
        end
      end
    end
  end
  return out
end

-- Items this addon has asked the game to load (each asked once, so a missing item can't keep
-- the cache events coming).
local requested = {}

local function PickItems(ids)
  local out
  for i = 2, #ids do
    local id = ids[i]
    if C_Item.IsItemDataCachedByID(id) then
      if not out then out = {} end
      out[#out + 1] = id
    elseif not requested[id] then
      requested[id] = true
      C_Item.RequestLoadItemDataByID(id)
    end
  end
  return out
end

-- Did the game just finish loading an item this addon asked for? (Core.lua rebuilds then.)
function R:IsRequestedItem(id)
  return requested[id] == true
end

local function ReadRanges(sp)
  local info = C_Spell.GetSpellInfo(sp.id)
  local mn = info and info.minRange
  local mx = info and info.maxRange
  sp.mn = (mn ~= nil and not issecret(mn)) and mn or 0
  sp.mx = (mx ~= nil and not issecret(mx)) and mx or 0
end

local function Step(range)
  for _, s in ipairs(steps) do
    if s.range == range then return s end
  end
  local s = { range = range }
  steps[#steps + 1] = s
  return s
end

function R:Build()
  wipe(steps)
  wipe(spells)
  for _, ids in ipairs(ns.HARM_ITEMS) do Step(ids[1]).harmItems = PickItems(ids) end
  for _, ids in ipairs(ns.FRIEND_ITEMS) do Step(ids[1]).friendItems = PickItems(ids) end
  local _, race = UnitRace("player")
  for index, range in pairs(INTERACT_RACE[race] or INTERACT) do Step(range).interact = index end
  for i = #steps, 1, -1 do
    local s = steps[i]
    if not s.harmItems and not s.friendItems and not s.interact then table.remove(steps, i) end
  end
  table.sort(steps, function(a, b) return a.range < b.range end)

  -- Forever keeps every rank of a spell in the spellbook; ranks share one range, so check each
  -- spell once. Melee abilities report a range of 0 ("Melee Range"); they are kept too, and
  -- spells with no unit target simply never give a range answer.
  local seen = {}
  local seenAb = {}
  wipe(R.abilities)
  for _, id in ipairs(Spellbook()) do
    local info = C_Spell.GetSpellInfo(id)
    if info then
      local name = info.name
      if name and not issecret(name) then
        local harm, help
        if not seen[name] then
          seen[name] = true
          -- Only harmful and helpful spells are ever checked (see Measure).
          local rawHarm = C_Spell.IsSpellHarmful(id)
          local rawHelp = C_Spell.IsSpellHelpful(id)
          harm = (rawHarm ~= nil and not issecret(rawHarm)) and rawHarm or false
          help = (rawHelp ~= nil and not issecret(rawHelp)) and rawHelp or false
          local mn = info.minRange
          local mx = info.maxRange
          if harm or help then
            spells[#spells + 1] = {
              id = id, name = name, harm = harm, help = help,
              pet = IsPetSpell(name),
              mn = (mn ~= nil and not issecret(mn)) and mn or 0,
              mx = (mx ~= nil and not issecret(mx)) and mx or 0,
            }
          end
        end
        if harm == nil then
          local rawHarm = C_Spell.IsSpellHarmful(id)
          harm = (rawHarm ~= nil and not issecret(rawHarm)) and rawHarm or false
        end
        if help == nil then
          local rawHelp = C_Spell.IsSpellHelpful(id)
          help = (rawHelp ~= nil and not issecret(rawHelp)) and rawHelp or false
        end
        local auto = AUTO_IDS[id] and true or false
        if not auto and C_Spell.IsAutoRepeatSpell then
          local a = C_Spell.IsAutoRepeatSpell(id)
          if a and not issecret(a) then auto = true end
        end
        if not auto and C_Spell.IsAutoAttackSpell then
          local a = C_Spell.IsAutoAttackSpell(id)
          if a and not issecret(a) then auto = true end
        end
        local mn = info.minRange
        local mx = info.maxRange
        local ab = seenAb[name]
        if ab then
          ab.id = id
          if harm then ab.harm = true end
          if help then ab.help = true end
          if auto then ab.auto = true end
        else
          ab = {
            id = id,
            name = name,
            harm = harm and true or false,
            help = help and true or false,
            pet = IsPetSpell(name),
            min = (mn ~= nil and not issecret(mn)) and mn or 0,
            max = (mx ~= nil and not issecret(mx)) and mx or 0,
            auto = auto,
          }
          seenAb[name] = ab
          R.abilities[#R.abilities + 1] = ab
        end
      end
    end
  end
  rangesAt = GetTime()
  rangesDirty = false
  nilStepGUID = nil
  wipe(nilSteps)

  -- Your ranged attacks, for the ready-icon slots' defaults: harmful, a real reach (not melee,
  -- not a 100 yd mark). Auto Shot / Shoot repeat on their own and never have a cooldown.
  wipe(R.attacks)
  for _, sp in ipairs(spells) do
    local info = sp.harm and C_Spell.GetSpellInfo(sp.id)
    local mx = info and info.maxRange or 0
    if mx > 0 and mx < MAX_STEP then
      local auto = C_Spell.IsAutoRepeatSpell and C_Spell.IsAutoRepeatSpell(sp.id)
      R.attacks[#R.attacks + 1] = {
        id = sp.id, name = sp.name, min = info.minRange or 0, max = mx,
        auto = (auto and not issecret(auto)) and true or false,
      }
    end
  end
  table.sort(R.attacks, function(a, b)
    if a.max ~= b.max then return a.max > b.max end
    return a.name < b.name
  end)
  if ns.Priority then ns.Priority:Sync() end
end

---------------------------------------------------------------------------
-- Measuring a unit.
---------------------------------------------------------------------------
-- Returns lo, hi, state, detail (only when wanted).
-- state, from the game's own answers (so talents and buffs move the bands):
--   "melee" a melee attack reaches it
--   "dead"  inside the minimum range of your shots, and no melee attack reaches it
--   "use"   one of your attacks other than the longest reaches it (heals, on a friendly target)
--   "long"  only your longest attack reaches it
--   "far"   nothing reaches it
--   "none"  the game gave no spell answers
function R:Measure(unit, wantDetail)
  local now = GetTime()
  if (rangesDirty and now - rangesAt >= RANGE_MIN_REFRESH) or now - rangesAt >= RANGE_TTL then
    rangesDirty = false
    rangesAt = now
    for _, sp in ipairs(spells) do
      if sp.mx > 0 then ReadRanges(sp) end
    end
  end
  local rawHostile = UnitCanAttack("player", unit)
  local hostile = (rawHostile ~= nil and not issecret(rawHostile) and rawHostile) and true or false
  R.hostile = hostile
  -- The game blocks item and interact checks on friendly units in combat.
  local restricted = InCombatLockdown() and not hostile
  wipe(plain)
  wipe(mins)
  wipe(attacks)   -- { id, min, max, inRange } for enemy attacks with a real range
  measureGen = measureGen + 1
  R.measureGen = measureGen
  local detail = wantDetail and {} or nil
  local answered, meleeIn, helpIn = false, false, false

  local useNilCache = false
  if not detail and UnitGUID then
    local guid = UnitGUID(unit)
    if not issecret(guid) and guid ~= nil then
      useNilCache = true
      if guid ~= nilStepGUID or hostile ~= nilStepHostile then
        nilStepGUID = guid
        nilStepHostile = hostile
        wipe(nilSteps)
      end
    end
  end

  local itemSecret = false
  for _, s in ipairs(steps) do
    local items = hostile and s.harmItems or (not hostile and s.friendItems)
    local v, why
    if items and not restricted and not itemSecret and not (useNilCache and nilSteps[s]) then
      for i = 1, #items do
        local id = items[i]
        local raw = C_Item.IsItemInRange(id, unit)
        if issecret(raw) then
          itemSecret = true
          if detail then why = "secret" end
          break
        end
        v = Bool(raw)
        if v ~= nil then
          if i > 1 then items[1], items[i] = id, items[1] end
          if detail then why = "item " .. id end
          break
        end
      end
      if useNilCache and v == nil and not itemSecret then
        nilSteps[s] = true
      end
    end
    if v == nil and s.interact and not restricted then
      v = Bool(CheckInteractDistance(unit, s.interact))
      if detail then why = "interact " .. s.interact end
    end
    if v ~= nil then Add(plain, pools.plain, s.range, v) end
    if detail then detail[#detail + 1] = { s.range, v, why or "-" } end
  end

  -- Party and raid members give a 40 yd answer via UnitInRange even in combat.
  if not hostile and UnitInRange then
    local in40, checked = UnitInRange(unit)
    if not issecret(checked) and checked == true then
      local v = Bool(in40)
      if v ~= nil then
        Add(plain, pools.plain, 40, v)
        if detail then detail[#detail + 1] = { 40, v, "UnitInRange" } end
      end
    end
  end

  local isPet = false
  if not hostile and UnitIsUnit then
    local p = UnitIsUnit(unit, "pet")
    isPet = not issecret(p) and p == true
  end

  -- Ranges are cached on sp.mn/sp.mx and refreshed on UNIT_AURA("player") or RANGE_TTL so talents
  -- (Hawk Eye) and buffs (Sniper Shot's +10 yd on your next shots) stay up to date.
  for _, sp in ipairs(spells) do
    if ((hostile and sp.harm) or (not hostile and sp.help)) and (not sp.pet or isPet) then
      local mn, mx = sp.mn, sp.mx
      if mx <= MAX_STEP and (detail or not meleeIn or mx ~= 0) then
        local v
        if not detail and mx > 0 then
          local key = mn * 1024 + mx
          if sharedGen[key] == measureGen then
            v = shared[key]
            if v ~= nil and unit == "target" then
              R.spellRange[sp.name] = v
              R.spellRangeGen[sp.name] = measureGen
            end
          else
            v = Bool(C_Spell.IsSpellInRange(sp.id, unit))
            if v ~= nil then
              shared[key] = v
              sharedGen[key] = measureGen
              if unit == "target" then
                R.spellRange[sp.name] = v
                R.spellRangeGen[sp.name] = measureGen
              end
            end
          end
        else
          v = Bool(C_Spell.IsSpellInRange(sp.id, unit))
          if v ~= nil and unit == "target" then
            R.spellRange[sp.name] = v
            R.spellRangeGen[sp.name] = measureGen
          end
        end
        local melee = mx == 0
        if melee then mx = MELEE end
        if v ~= nil then
          answered = true
          if melee then
            -- Range-0 abilities include some that answer "in range" at any distance, so they
            -- never move the bracket (the 5 yd item already gives that edge); they only colour
            -- the number blue when the bracket agrees (see below).
            if v then meleeIn = true end
          else
            if mn > 0 then Add(mins, pools.mins, mn, mx, v) else Add(plain, pools.plain, mx, v) end
            if hostile and mx < MAX_STEP then
              -- Marks and other "anywhere" utility spells say nothing about being able to attack.
              Add(attacks, pools.attacks, sp.id, mn, mx, v)
            elseif v and mx < MAX_STEP then
              helpIn = true
            end
          end
        end
        if detail and (v ~= nil or not melee) then
          detail[#detail + 1] = { mx, v, sp.name .. (melee and " (melee)" or mn > 0 and (" (min " .. mn .. ")") or "") }
        end
      end
    end
  end

  local lo, hi = R.Bracket(plain, mins)
  -- A melee "in" only counts while nothing shows the target is past melee range.
  if lo >= MELEE then meleeIn = false end

  -- Your longest attack. On a tie (a buff lifting other shots to its range) keep the one
  -- that was longest on its own so the "long" band stays stable.
  local longest = 0
  wipe(ties)
  for _, a in ipairs(attacks) do
    if a[3] > longest then
      longest = a[3]
      wipe(ties)
      ties[1] = a
    elseif a[3] == longest then
      ties[#ties + 1] = a
    end
  end
  local pick = ties[1]
  if #ties == 1 then
    R.longestId = pick[1]
  else
    for _, a in ipairs(ties) do
      if a[1] == R.longestId then pick = a end
    end
  end
  local snipe = pick and pick[4]

  local otherIn, dead, deadMin = false, false, nil
  for _, a in ipairs(attacks) do
    if a ~= pick and a[4] then otherIn = true end
    -- A shot with a minimum range that says "out" while the target is within its reach must be
    -- too close: the dead zone. Its own answer is the one to trust here, since other checks
    -- (interact distance, a shot with a slightly smaller minimum) can disagree at the 8 yd edge.
    -- With several such shots, the smallest minimum is the tightest bound.
    if a[2] > 0 and not a[4] and hi and hi <= a[3] then
      dead = true
      if not deadMin or a[2] < deadMin then deadMin = a[2] end
    end
  end
  R.deadMin = deadMin

  local state
  if not answered then
    state = "none"
  elseif meleeIn then
    state = "melee"
  elseif dead then
    state = "dead"
  elseif otherIn or helpIn then
    state = "use"
  elseif snipe then
    state = "long"
  else
    state = "far"
  end
  return lo, hi, state, detail
end

-- "45-51 yd", "100+ yd", "0-5 yd" or "?".
function R.Text(lo, hi)
  if not hi then
    return lo > 0 and string.format("%g+ yd", lo) or "?"
  end
  return string.format("%g-%g yd", lo, hi)
end
