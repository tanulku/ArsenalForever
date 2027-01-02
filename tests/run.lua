-- Arsenal Forever unit tests (pure Lua). From the ArsenalForever root: lua5.1 tests/run.lua

local failed = 0
local function Test(name, fn)
  local ok, err = pcall(fn)
  print((ok and "ok   " or "FAIL ") .. name .. (ok and "" or ("\n     " .. tostring(err))))
  if not ok then failed = failed + 1 end
end

local function Eq(got, want, what)
  if got ~= want then error(string.format("%s: got %s, want %s", what, tostring(got), tostring(want)), 2) end
end

local function Load(file, ns)
  return assert(loadfile(file))("ArsenalForever", ns)
end

---------------------------------------------------------------------------
-- 1. Estimator & Range:Measure
---------------------------------------------------------------------------
local Estimator = Load("Estimator.lua", {})

Test("Estimator drops crossings recorded before target point is placed when target moves", function()
  local e = Estimator.new()
  e:update(0.0, 0.1, 0, 10, 0, 0, 0, true, 0)
  e:update(0.1, 0.1, 10, 15, 0, 0, 0, true, 0)
  Eq(e.tx, nil, "target point")
  Eq(e.fixes and #e.fixes, 1, "fixes while standing")
  e:update(0.2, 0.1, 10, 15, 3, 0, 0, false, 0)
  Eq(e.fixes, nil, "fixes after the target moved")
end)

local SPELLS = {
  [1] = { name = "Short Shot", minRange = 5, maxRange = 30 },
  [2] = { name = "Long Shot", minRange = 8, maxRange = 35 },
  [3] = { name = "Bolt", minRange = 0, maxRange = 20 },
}
local inRange = {}

wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
GetTime = function() return 0 end
UnitRace = function() return "Human", "Human" end
UnitCanAttack = function() return true end
InCombatLockdown = function() return false end
CheckInteractDistance = function() return nil end
Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Spell = 1 } }
C_SpellBook = {
  GetNumSpellBookSkillLines = function() return 1 end,
  GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #SPELLS } end,
  GetSpellBookItemInfo = function(i) return { itemType = 1, spellID = i } end,
}
C_Spell = {
  GetSpellInfo = function(id) return SPELLS[id] end,
  IsSpellHarmful = function() return true end,
  IsSpellHelpful = function() return false end,
  IsAutoRepeatSpell = function() return false end,
  IsSpellInRange = function(id) return inRange[id] end,
}

local rangeNs = { HARM_ITEMS = {}, FRIEND_ITEMS = {} }
Load("Range.lua", rangeNs)
rangeNs.Range:Build()

Test("Range dead zone is bounded by smallest minimum range among out-of-range shots", function()
  inRange = { [1] = false, [2] = false, [3] = true }
  local lo, hi, state = rangeNs.Range:Measure("target")
  Eq(lo, 0, "lo")
  Eq(hi, 20, "hi")
  Eq(state, "dead", "state")
  Eq(rangeNs.Range.deadMin, 5, "deadMin")
end)

Test("Range clears deadMin when no dead zone exists", function()
  inRange = { [1] = true, [2] = true, [3] = true }
  local _, _, state = rangeNs.Range:Measure("target")
  Eq(state, "use", "state")
  Eq(rangeNs.Range.deadMin, nil, "deadMin")
end)

Test("Range ignores inapplicable nil items on friendly targets and falls back cleanly", function()
  local itemAnswers = {}
  local itemCalls = 0
  local interactAnswers = {}
  C_Item = {
    IsItemDataCachedByID = function() return true end,
    RequestLoadItemDataByID = function() end,
    IsItemInRange = function(id)
      itemCalls = itemCalls + 1
      return itemAnswers[id]
    end,
  }
  CheckInteractDistance = function(_, index) return interactAnswers[index] end
  UnitCanAttack = function() return false end

  local fns = {
    HARM_ITEMS = {},
    FRIEND_ITEMS = {
      { 5, 1970, 8149 },
      { 15, 1251, 2581 },
      { 25, 13289 },
      { 100, 5418 },
    },
  }
  Load("Range.lua", fns)
  fns.Range:Build()

  itemAnswers = { [1970] = nil, [8149] = nil, [1251] = nil, [2581] = true, [13289] = nil, [5418] = nil }
  interactAnswers = { [3] = false, [4] = true }
  local lo, hi = fns.Range:Measure("target")
  Eq(lo, 8, "lo from interact 3, not poisoned by nil items")
  Eq(hi, 15, "hi from fallback working item 2581")

  itemCalls = 0
  itemAnswers[8149] = false
  lo, hi = fns.Range:Measure("target")
  Eq(lo, 8, "lo still 8")
  Eq(hi, 15, "hi still 15")
  local callsAfterPromote = itemCalls
  itemCalls = 0
  fns.Range:Measure("target")
  Eq(itemCalls < callsAfterPromote, true, "working items promoted to front")

  itemAnswers = {}
  interactAnswers = { [3] = false, [4] = false }
  lo, hi = fns.Range:Measure("target")
  Eq(lo, 28, "lo from interact 4 only")
  Eq(hi, nil, "hi nil beyond 28 yd")

  UnitCanAttack = function() return true end
  CheckInteractDistance = function() return nil end
end)

Test("Range pet spells do not clamp friendly non-pet targets, but measure your own pet", function()
  local petSpells = {
    [2641] = { name = "Dismiss Pet", minRange = 0, maxRange = 10 },
    [136] = { name = "Mend Pet", minRange = 0, maxRange = 20 },
  }
  local petList = { 2641, 136 }
  local origSB, origSpell, origAttack, origInteract = C_SpellBook, C_Spell, UnitCanAttack, CheckInteractDistance
  C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #petList } end,
    GetSpellBookItemInfo = function(i) return { itemType = 1, spellID = petList[i] } end,
  }
  C_Spell = {
    GetSpellInfo = function(id) return petSpells[id] end,
    IsSpellHarmful = function() return false end,
    IsSpellHelpful = function() return true end,
    IsAutoRepeatSpell = function() return false end,
    IsSpellInRange = function() return true end,
  }
  UnitCanAttack = function() return false end
  CheckInteractDistance = function(_, idx) return idx == 4 end
  local targetIsPet = false
  UnitIsUnit = function(_, other) return other == "pet" and targetIsPet end
  UnitInRange = function() return true, true end

  local pns = { HARM_ITEMS = {}, FRIEND_ITEMS = {} }
  Load("Range.lua", pns)
  pns.Range:Build()

  local lo, hi, state = pns.Range:Measure("target")
  Eq(lo, 8, "friendly non-pet lo")
  Eq(hi, 28, "friendly non-pet hi not clamped by Dismiss Pet")
  Eq(state, "none", "pet spells don't colour non-pet friendly target green")

  targetIsPet = true
  lo, hi, state = pns.Range:Measure("target")
  Eq(lo, 8, "pet lo")
  Eq(hi, 10, "pet hi from Dismiss Pet")
  Eq(state, "use", "pet state")

  targetIsPet = false
  InCombatLockdown = function() return true end
  lo, hi = pns.Range:Measure("target")
  Eq(lo, 0, "combat friendly lo")
  Eq(hi, 40, "combat friendly hi from UnitInRange")
  InCombatLockdown = function() return false end

  C_SpellBook, C_Spell, UnitCanAttack, CheckInteractDistance = origSB, origSpell, origAttack, origInteract
  UnitIsUnit, UnitInRange = nil, nil
end)

---------------------------------------------------------------------------
-- 2. GatherData, CaveData & DungeonData
---------------------------------------------------------------------------
local mapNs = {
  db = {
    gatherNodes = {},
    gatherShowMining = true,
    gatherShowHerbs = true,
    gatherSkillFilter = "all",
    gatherMinSkill = 0,
    gatherMaxSkill = 350,
  },
}
Load("GatherData.lua", mapNs)
Load("CaveData.lua", mapNs)
Load("DungeonData.lua", mapNs)

Test("GatherData dedup updates live rendered coordinates without index staleness", function()
  local _, isNew1 = mapNs.GatherData:RecordNode(1429, "herb", "Peacebloom", 0.500, 0.500)
  Eq(isNew1, true, "first insert is new")
  local list, total = mapNs.GatherData:GetNodesForRender(1429, mapNs.db, { herb = 1 })
  Eq(total, 1, "total nodes")
  Eq(list[1].x, 0.5, "initial x")
  Eq(list[1].y, 0.5, "initial y")

  local _, isNew2 = mapNs.GatherData:RecordNode(1429, "herb", "Peacebloom", 0.506, 0.504)
  Eq(isNew2, false, "second insert deduplicated")
  local list2, total2 = mapNs.GatherData:GetNodesForRender(1429, mapNs.db, { herb = 1 })
  Eq(total2, 1, "total still 1")
  Eq(list2[1].x, 0.506, "updated x")
  Eq(list2[1].y, 0.504, "updated y")
end)

Test("GatherData migrates legacy named-field nodes and filters by skill band", function()
  mapNs.db.gatherNodes[1430] = {
    { x = 0.25, y = 0.75, type = "mining", name = "Copper Vein" },
    { x = 0.40, y = 0.60, type = "mining", name = "Rich Thorium Vein" },
  }
  local filtDb = {
    gatherShowMining = true,
    gatherShowHerbs = false,
    gatherSkillFilter = "gatherable",
    gatherMinSkill = 0,
    gatherMaxSkill = 350,
  }
  local list, total = mapNs.GatherData:GetNodesForRender(1430, filtDb, { mining = 50 })
  Eq(total, 2, "two total nodes")
  Eq(#list, 1, "only copper vein gatherable at skill 50")
  Eq(list[1].name, "Copper Vein", "filtered node name")
  Eq(type(mapNs.db.gatherNodes[1430][1][1]), "number", "migrated to compact tuple")
end)

Test("CaveData FindCave resolves multi-floor Blackrock Mountain floor 2 outside floor 1 bounds", function()
  local cave, floorIdx = mapNs.CaveData:FindCave(0, -7150, -680, true, "Blackrock Mountain", "Blackrock Depths", "", 2)
  Eq(cave ~= nil, true, "matched cave")
  Eq(cave.id, "blackrock_mountain", "cave id")
  Eq(floorIdx, 2, "floor 2 matched")
end)

Test("DungeonData lazy indexes, resolves shared instanceID 229, and registers external pack data", function()
  local lbrs = mapNs.DungeonData:FindByInstance(229, "Blackrock Spire", "Hordemar City")
  Eq(lbrs ~= nil, true, "found LBRS/UBRS")
  local beforeVer = mapNs.DungeonData.packVersion
  MapsForever_RegisterPackDungeons({
    {
      id = "test_pack_dungeon",
      name = "Test Pack Dungeon",
      category = "forever",
      levels = "58-60",
      floors = {
        {
          name = "Floor 1",
          entrances = {
            { x = 0.1, y = 0.2, label = "Dungeon Entrance" },
            { x = 0.3, y = 0.4, label = "Exit" },
          },
          bosses = {
            { num = 1, name = "Test Boss", x = 0.5, y = 0.5 },
          },
        },
      },
    },
  }, {
    [1429] = { { x = 0.5, y = 0.5, dungeonId = "test_pack_dungeon" } },
  })
  Eq(mapNs.DungeonData.packVersion > beforeVer, true, "packVersion incremented")
  local d = mapNs.DungeonData:GetById("test_pack_dungeon")
  Eq(d ~= nil, true, "registered dungeon found")
  Eq(d.floors[1].bosses[1].nameLow, "test boss", "precomputed boss.nameLow")
  Eq(d.floors[1].entrances[1].isPortal, true, "precomputed entrance isPortal=true")
  Eq(d.floors[1].entrances[2].isPortal, false, "precomputed exit isPortal=false")
end)

---------------------------------------------------------------------------
-- 3. Embedded Nemesis (Rankings, HateMeter, EncounterHistory)
---------------------------------------------------------------------------
local nemNs = {
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Clamp = function(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
  end,
  Now = function() return 10000 end,
  CurrentZone = function() return "Stranglethorn Vale" end,
  settings = { historyLimit = 3 },
  char = { pvpDeaths = 0, enemies = {} },
  Fire = function() end,
}
local nemRoot = { Nemesis = nemNs }

Load("Nemesis/Constants.lua", nemRoot)
Load("Nemesis/Rivalry/Rankings.lua", nemRoot)
Load("Nemesis/Rivalry/EncounterHistory.lua", nemRoot)
Load("Nemesis/Rivalry/HateMeter.lua", nemRoot)

Test("Nemesis Rankings AtLeast and ForScore match threshold definitions", function()
  Eq(nemNs.Rankings:ForScore(0).key, "STRANGER", "score 0")
  Eq(nemNs.Rankings:ForScore(45).key, "RIVAL", "score 45")
  Eq(nemNs.Rankings:ForScore(100).key, "BLOOD_NEMESIS", "score 100")
  Eq(nemNs.Rankings:AtLeast("NEMESIS", "RIVAL"), true, "NEMESIS >= RIVAL")
  Eq(nemNs.Rankings:AtLeast("ENEMY", "RIVAL"), false, "ENEMY < RIVAL")
end)

Test("Nemesis HateMeter clamps score and computes repeat + same-zone bonuses", function()
  local rec = {
    deathsTo = 0,
    lastKilledPlayerAt = 0,
    autoHate = 0,
    manualHateAdjustment = 0,
    hateScore = 0,
    rank = "STRANGER",
  }
  Eq(nemNs.HateMeter:DeathDelta(rec, 10000, 1), nemNs.Const.HATE.FIRST_DEATH, "first death")
  rec.deathsTo = 2
  rec.lastKilledPlayerAt = 9500
  local expected = nemNs.Const.HATE.REPEAT_DEATH + nemNs.Const.HATE.QUICK_REPEAT_BONUS + nemNs.Const.HATE.SAME_ZONE_BONUS
  Eq(nemNs.HateMeter:DeathDelta(rec, 10000, 3), expected, "repeat + quick + same zone")
  nemNs.HateMeter:AddAuto(rec, 200)
  Eq(rec.hateScore, nemNs.Const.HATE.MAX, "clamped at max")
  Eq(rec.rank, "BLOOD_NEMESIS", "rank updated to BLOOD_NEMESIS")
end)

Test("Nemesis EncounterHistory enforces settings.historyLimit cap", function()
  local rec = { history = {} }
  for i = 1, 5 do
    nemNs.History:Add(rec, nemNs.Const.HISTORY.KIND_SEEN, "Zone " .. i)
  end
  Eq(#rec.history, 3, "history capped at 3")
  Eq(rec.history[1].zone, "Zone 5", "newest entry first")
end)

if failed > 0 then
  print(failed .. " failed")
  os.exit(1)
end
print("all passed")
