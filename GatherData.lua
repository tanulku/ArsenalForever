-- ArsenalForever - GatherData: Local Mining & Herbalism node metadata catalog,
-- triple-fallback 1.60.1 profession skill reader, difficulty coloring/filtering,
-- and SavedVariables (ArsenalForeverDB.gatherNodes) CRUD with automatic deduplication.
-- Zero COMBAT_LOG usage; zero background CPU; supports custom WoW Forever nodes.

local ADDON, ns = ...

local GD = {}
ns.GatherData = GD

local issecret = ns.IsSecret or issecretvalue or function() return false end
local CleanNum = ns.CleanNum or function(v)
  if not issecret(v) and type(v) == "number" then return v end
  return nil
end
local CleanStr = ns.CleanStr or function(v)
  if not issecret(v) and type(v) == "string" and v ~= "" then return v end
  return nil
end

local ICON_PREFIX = "Interface\\Icons\\"
local DEFAULT_MINING_ICON = ICON_PREFIX .. "INV_Pick_02"
local DEFAULT_HERB_ICON = ICON_PREFIX .. "INV_Misc_Flower_02"
local DEDUP_RADIUS = 0.015
local DEDUP_RADIUS_SQ = DEDUP_RADIUS * DEDUP_RADIUS

local MINING_SKILL_ID = 186
local HERB_SKILL_ID = 182

-- Gather cast spell IDs (explicitly excludes Smelting 2656, Find Minerals 2580, Find Herbs 2383).
local MINING_SPELLS = {
  [2575] = true,
  [2576] = true,
  [3564] = true,
  [10248] = true,
  [32606] = true,
  [49383] = true,
  [49852] = true,
  [50310] = true,
  [195122] = true,
  [265839] = true,
}

local HERB_SPELLS = {
  [2366] = true,
  [2368] = true,
  [3570] = true,
  [11993] = true,
  [28695] = true,
  [50300] = true,
  [195114] = true,
  [265819] = true,
}

local function Normalize(s)
  if type(s) ~= "string" then return "" end
  return s:lower():gsub("^%s+", ""):gsub("%s+$", "")
end

local function LookupSpellName(spellID)
  if type(spellID) ~= "number" or spellID <= 0 then return nil end
  if C_Spell and C_Spell.GetSpellName then
    local ok, nm = pcall(C_Spell.GetSpellName, spellID)
    local clean = ok and CleanStr(nm) or nil
    if clean then return clean end
  end
  if GetSpellInfo then
    local ok, nm = pcall(GetSpellInfo, spellID)
    local clean = ok and CleanStr(nm) or nil
    if clean then return clean end
  end
  return nil
end

local spellTypeCache = {}

function GD:ClassifyGatherSpell(spellID)
  local id = CleanNum(spellID)
  if not id or id <= 0 then return nil end
  if MINING_SPELLS[id] then return "mining" end
  if HERB_SPELLS[id] then return "herb" end
  local cached = spellTypeCache[id]
  if cached ~= nil then return cached or nil end
  local nm = LookupSpellName(id)
  if nm then
    local low = Normalize(nm)
    if low == "mining" or low == "mine" then
      spellTypeCache[id] = "mining"
      return "mining"
    elseif low == "herb gathering" or low == "herbalism" or low == "gather herb" or low == "gathering" then
      spellTypeCache[id] = "herb"
      return "herb"
    end
  end
  spellTypeCache[id] = false
  return nil
end

---------------------------------------------------------------------------
-- Static Classic/Forever Node Metadata Catalog (24 Mining, 34 Herbalism)
---------------------------------------------------------------------------
local NODES = {
  -- Mining (24 incl. Classic variants & WoW Forever)
  { name = "Poor Copper Vein",              type = "mining", req = 1,   yellow = 25,  green = 50,  grey = 100, icon = "INV_Ore_Copper_01" },
  { name = "Copper Vein",                   type = "mining", req = 1,   yellow = 25,  green = 50,  grey = 100, icon = "INV_Ore_Copper_01" },
  { name = "Tin Vein",                      type = "mining", req = 65,  yellow = 90,  green = 115, grey = 165, icon = "INV_Ore_Tin_01" },
  { name = "Incendicite Mineral Vein",      type = "mining", req = 65,  yellow = 90,  green = 115, grey = 165, icon = "INV_Ore_Copper_01" },
  { name = "Silver Vein",                   type = "mining", req = 75,  yellow = 100, green = 125, grey = 175, icon = "INV_Stone_16" },
  { name = "Ooze Covered Silver Vein",      type = "mining", req = 75,  yellow = 100, green = 125, grey = 175, icon = "INV_Stone_16" },
  { name = "Lesser Bloodstone Deposit",     type = "mining", req = 75,  yellow = 100, green = 125, grey = 175, icon = "INV_Ore_Mithril_01" },
  { name = "Iron Deposit",                  type = "mining", req = 125, yellow = 150, green = 175, grey = 225, icon = "INV_Ore_Iron_01" },
  { name = "Indurium Mineral Vein",         type = "mining", req = 150, yellow = 175, green = 200, grey = 250, icon = "INV_Ore_Iron_01" },
  { name = "Gold Vein",                     type = "mining", req = 155, yellow = 180, green = 205, grey = 255, icon = "INV_Ore_Copper_01" },
  { name = "Ooze Covered Gold Vein",        type = "mining", req = 155, yellow = 180, green = 205, grey = 255, icon = "INV_Ore_Copper_01" },
  { name = "Mithril Deposit",               type = "mining", req = 175, yellow = 200, green = 225, grey = 275, icon = "INV_Ore_Mithril_02" },
  { name = "Ooze Covered Mithril Deposit",  type = "mining", req = 175, yellow = 200, green = 225, grey = 275, icon = "INV_Ore_Mithril_02" },
  { name = "Truesilver Deposit",            type = "mining", req = 230, yellow = 255, green = 280, grey = 330, icon = "INV_Ore_TrueSilver_01" },
  { name = "Ooze Covered Truesilver Deposit", type = "mining", req = 230, yellow = 255, green = 280, grey = 330, icon = "INV_Ore_TrueSilver_01" },
  { name = "Dark Iron Deposit",             type = "mining", req = 230, yellow = 255, green = 280, grey = 330, icon = "INV_Ore_Mithril_01" },
  { name = "Small Thorium Vein",            type = "mining", req = 245, yellow = 270, green = 295, grey = 345, icon = "INV_Ore_Thorium_02" },
  { name = "Ooze Covered Thorium Vein",     type = "mining", req = 245, yellow = 270, green = 295, grey = 345, icon = "INV_Ore_Thorium_02" },
  { name = "Rich Thorium Vein",             type = "mining", req = 275, yellow = 300, green = 325, grey = 375, icon = "INV_Ore_Thorium_02" },
  { name = "Ooze Covered Rich Thorium Vein", type = "mining", req = 275, yellow = 300, green = 325, grey = 375, icon = "INV_Ore_Thorium_02" },
  { name = "Hakkari Thorium Vein",          type = "mining", req = 275, yellow = 300, green = 325, grey = 375, icon = "INV_Ore_Thorium_02" },
  { name = "Small Obsidian Chunk",          type = "mining", req = 305, yellow = 330, green = 355, grey = 405, icon = "INV_Misc_StoneTablet_01" },
  { name = "Large Obsidian Chunk",          type = "mining", req = 305, yellow = 330, green = 355, grey = 405, icon = "INV_Misc_StoneTablet_01" },
  { name = "Heavy Thorium Vein",            type = "mining", req = 300, yellow = 325, green = 350, grey = 400, icon = "INV_Ore_Thorium_02" },

  -- Herbalism (34 incl. Classic variants & WoW Forever)
  { name = "Wilted Peacebloom",             type = "herb", req = 1,   yellow = 25,  green = 50,  grey = 100, icon = "INV_Misc_Flower_02" },
  { name = "Peacebloom",                    type = "herb", req = 1,   yellow = 25,  green = 50,  grey = 100, icon = "INV_Misc_Flower_02" },
  { name = "Silverleaf",                    type = "herb", req = 1,   yellow = 25,  green = 50,  grey = 100, icon = "INV_Misc_Herb_10" },
  { name = "Earthroot",                     type = "herb", req = 15,  yellow = 40,  green = 65,  grey = 115, icon = "INV_Misc_Herb_07" },
  { name = "Mageroyal",                     type = "herb", req = 50,  yellow = 75,  green = 100, grey = 150, icon = "INV_Jewelry_Talisman_03" },
  { name = "Swiftthistle",                  type = "herb", req = 50,  yellow = 75,  green = 100, grey = 150, icon = "INV_Misc_Herb_04" },
  { name = "Briarthorn",                    type = "herb", req = 70,  yellow = 95,  green = 120, grey = 170, icon = "INV_Misc_Root_01" },
  { name = "Stranglekelp",                  type = "herb", req = 85,  yellow = 110, green = 135, grey = 185, icon = "INV_Misc_Herb_11" },
  { name = "Bruiseweed",                    type = "herb", req = 100, yellow = 125, green = 150, grey = 200, icon = "INV_Misc_Herb_01" },
  { name = "Wild Steelbloom",               type = "herb", req = 115, yellow = 140, green = 165, grey = 215, icon = "INV_Misc_Flower_01" },
  { name = "Wildvine",                      type = "herb", req = 115, yellow = 140, green = 165, grey = 215, icon = "INV_Misc_Herb_03" },
  { name = "Grave Moss",                    type = "herb", req = 120, yellow = 145, green = 170, grey = 220, icon = "INV_Misc_Dust_02" },
  { name = "Kingsblood",                    type = "herb", req = 125, yellow = 150, green = 175, grey = 225, icon = "INV_Misc_Herb_03" },
  { name = "Liferoot",                      type = "herb", req = 150, yellow = 175, green = 200, grey = 250, icon = "INV_Misc_Root_02" },
  { name = "Fadeleaf",                      type = "herb", req = 160, yellow = 185, green = 210, grey = 260, icon = "INV_Misc_Herb_12" },
  { name = "Goldthorn",                     type = "herb", req = 170, yellow = 195, green = 220, grey = 270, icon = "INV_Misc_Herb_15" },
  { name = "Khadgar's Whisker",             type = "herb", req = 185, yellow = 210, green = 235, grey = 285, icon = "INV_Misc_Herb_08" },
  { name = "Wintersbite",                   type = "herb", req = 195, yellow = 220, green = 245, grey = 295, icon = "INV_Misc_Flower_03" },
  { name = "Firebloom",                     type = "herb", req = 205, yellow = 230, green = 255, grey = 305, icon = "INV_Misc_Herb_19" },
  { name = "Purple Lotus",                  type = "herb", req = 210, yellow = 235, green = 260, grey = 310, icon = "INV_Misc_Herb_17" },
  { name = "Arthas' Tears",                 type = "herb", req = 220, yellow = 245, green = 270, grey = 320, icon = "INV_Misc_Herb_13" },
  { name = "Sungrass",                      type = "herb", req = 230, yellow = 255, green = 280, grey = 330, icon = "INV_Misc_Herb_18" },
  { name = "Blindweed",                     type = "herb", req = 235, yellow = 260, green = 285, grey = 335, icon = "INV_Misc_Herb_14" },
  { name = "Ghost Mushroom",                type = "herb", req = 245, yellow = 270, green = 295, grey = 345, icon = "INV_Mushroom_08" },
  { name = "Gromsblood",                    type = "herb", req = 250, yellow = 275, green = 300, grey = 350, icon = "INV_Misc_Herb_16" },
  { name = "Golden Sansam",                 type = "herb", req = 260, yellow = 285, green = 310, grey = 360, icon = "INV_Misc_Herb_SansamRoot" },
  { name = "Dreamfoil",                     type = "herb", req = 270, yellow = 295, green = 320, grey = 370, icon = "INV_Misc_Herb_DreamFoil" },
  { name = "Mountain Silversage",           type = "herb", req = 280, yellow = 305, green = 330, grey = 380, icon = "INV_Misc_Herb_MountainSilverSage" },
  { name = "Plaguebloom",                   type = "herb", req = 285, yellow = 310, green = 335, grey = 385, icon = "INV_Misc_Herb_PlagueBloom" },
  { name = "Icecap",                        type = "herb", req = 290, yellow = 315, green = 340, grey = 390, icon = "INV_Misc_Herb_IceCap" },
  { name = "Black Lotus",                   type = "herb", req = 300, yellow = 325, green = 350, grey = 400, icon = "INV_Misc_Herb_BlackLotus" },
  { name = "Bloodvine",                     type = "herb", req = 300, yellow = 325, green = 350, grey = 400, icon = "INV_Misc_Herb_09" },
  { name = "Demonsage",                     type = "herb", req = 300, yellow = 325, green = 350, grey = 400, icon = "INV_Misc_Herb_09" },
  { name = "Marefoil",                      type = "herb", req = 300, yellow = 325, green = 350, grey = 400, icon = "INV_Misc_Herb_DreamFoil" },
}

local BY_NAME = {}
local CATALOG_IDX_BY_KEY = {}
for i, n in ipairs(NODES) do
  local fullIcon = ICON_PREFIX .. n.icon
  n.fullIcon = fullIcon
  n.meta = {
    type = n.type,
    name = n.name,
    icon = fullIcon,
    req = n.req,
    yellow = n.yellow,
    green = n.green,
    grey = n.grey,
    custom = false,
  }
  local key = Normalize(n.name)
  BY_NAME[key] = n
  CATALOG_IDX_BY_KEY[key] = i
end

GD.NODES = NODES

function GD:LookupNode(name, fallbackType, overrideReq)
  local key = Normalize(name)
  local base = key ~= "" and BY_NAME[key] or nil
  if base then return base.meta end
  local nodeType = fallbackType or "herb"
  local req, yellow, green, grey = nil, nil, nil, nil
  if type(overrideReq) == "number" and overrideReq > 0 then
    req = overrideReq
    yellow = overrideReq + 25
    green = overrideReq + 50
    grey = overrideReq + 100
  end
  return {
    type = nodeType,
    name = name or (nodeType == "mining" and "Ore Vein" or "Herb"),
    icon = (nodeType == "mining" and DEFAULT_MINING_ICON or DEFAULT_HERB_ICON),
    req = req,
    yellow = yellow,
    green = green,
    grey = grey,
    custom = true,
  }
end

---------------------------------------------------------------------------
-- Triple-Fallback 1.60.1 Profession Skill Reader
---------------------------------------------------------------------------
local skillCache = nil

function GD:InvalidateSkills()
  skillCache = nil
end

local function ReadSkillByID(skillID)
  if not (C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID) then return nil end
  local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, skillID)
  if not (ok and not issecret(info) and type(info) == "table") then return nil end
  local rank = CleanNum(info.rank) or CleanNum(info.skillLevel)
  local maxRank = CleanNum(info.maxRank) or CleanNum(info.maxSkillLevel)
  local mod = CleanNum(info.modifier) or CleanNum(info.skillModifier) or 0
  if (rank and rank > 0) or (maxRank and maxRank > 0) then
    return (rank or 0) + mod
  end
  return nil
end

function GD:GetPlayerSkills()
  if skillCache then return skillCache end
  local mining, herb = nil, nil

  -- Priority 1: C_SkillInfo.GetSkillLineInfoByID
  mining = ReadSkillByID(MINING_SKILL_ID)
  herb = ReadSkillByID(HERB_SKILL_ID)

  -- Priority 2: GetProfessions / GetProfessionInfo
  if (mining == nil or herb == nil) and GetProfessions and GetProfessionInfo then
    local okP, p1, p2, p3, p4, p5 = pcall(GetProfessions)
    if okP then
      local slots = { p1, p2, p3, p4, p5 }
      for i = 1, 5 do
        local idx = CleanNum(slots[i])
        if idx then
          local okI, name, _, rank, maxRank, _, _, skillLine, skillMod = pcall(GetProfessionInfo, idx)
          if okI then
            local nm = CleanStr(name)
            local nmLow = nm and nm:lower() or ""
            local sl = CleanNum(skillLine)
            local r = CleanNum(rank) or 0
            local mr = CleanNum(maxRank) or 0
            local mod = CleanNum(skillMod) or 0
            if r > 0 or mr > 0 then
              if mining == nil and (sl == MINING_SKILL_ID or nmLow == "mining") then
                mining = r + mod
              elseif herb == nil and (sl == HERB_SKILL_ID or nmLow == "herbalism") then
                herb = r + mod
              end
            end
          end
        end
      end
    end
  end

  -- Priority 3: GetNumSkillLines / GetSkillLineInfo
  if (mining == nil or herb == nil) and GetNumSkillLines and GetSkillLineInfo then
    local okN, num = pcall(GetNumSkillLines)
    num = okN and CleanNum(num) or 0
    if num and num > 0 then
      for i = 1, num do
        local okL, name, isHeader, _, rank, _, mod, maxRank = pcall(GetSkillLineInfo, i)
        if okL and not issecret(isHeader) and not isHeader then
          local nm = CleanStr(name)
          local nmLow = nm and nm:lower() or ""
          local r = CleanNum(rank) or 0
          local mr = CleanNum(maxRank) or 0
          local m = CleanNum(mod) or 0
          if r > 0 or mr > 0 then
            if mining == nil and nmLow == "mining" then
              mining = r + m
            elseif herb == nil and nmLow == "herbalism" then
              herb = r + m
            end
          end
        end
      end
    end
  end

  skillCache = { mining = mining, herb = herb }
  return skillCache
end

---------------------------------------------------------------------------
-- Difficulty Coloring & Filtering
---------------------------------------------------------------------------
local diffLabelCache = {}
local function DifficultyLabel(tier, req)
  local byReq = diffLabelCache[tier]
  if not byReq then
    byReq = {}
    diffLabelCache[tier] = byReq
  end
  local label = byReq[req]
  if not label then
    if tier == "unlearned" then
      label = "Req " .. tostring(req)
    elseif tier == "red" then
      label = "Req " .. tostring(req) .. " (Too High)"
    elseif tier == "orange" then
      label = "Req " .. tostring(req) .. " (Orange)"
    elseif tier == "yellow" then
      label = "Req " .. tostring(req) .. " (Yellow)"
    elseif tier == "green" then
      label = "Req " .. tostring(req) .. " (Green)"
    else
      label = "Req " .. tostring(req) .. " (Grey)"
    end
    byReq[req] = label
  end
  return label
end

function GD:NodeDifficulty(meta, playerSkill)
  if not meta or meta.req == nil then
    return "unknown", 0.91, 0.77, 0.36, "Custom / Uncatalogued"
  end
  local req = meta.req
  if type(playerSkill) ~= "number" then
    return "unlearned", 0.91, 0.77, 0.36, DifficultyLabel("unlearned", req)
  end
  if playerSkill < req then
    return "red", 0.88, 0.22, 0.20, DifficultyLabel("red", req)
  elseif playerSkill < (meta.yellow or (req + 25)) then
    return "orange", 1.00, 0.50, 0.12, DifficultyLabel("orange", req)
  elseif playerSkill < (meta.green or (req + 50)) then
    return "yellow", 0.95, 0.82, 0.20, DifficultyLabel("yellow", req)
  elseif playerSkill < (meta.grey or (req + 100)) then
    return "green", 0.28, 0.82, 0.35, DifficultyLabel("green", req)
  else
    return "grey", 0.58, 0.58, 0.58, DifficultyLabel("grey", req)
  end
end

local function IsNodeHidden(cfg, name)
  local h = cfg and cfg.gatherHiddenNodes
  if type(h) ~= "table" or type(name) ~= "string" then return false end
  if h[name] then return true end
  local n = Normalize(name)
  return n ~= name and h[n] == true
end

---------------------------------------------------------------------------
-- SavedVariables CRUD (ArsenalForeverDB.gatherNodes) + Skill-Bucket Index
-- Compact entry shape: { rx, ry, typeCode (1=mining, 2=herb), nameOrCatIdx, req? }
-- Legacy named-field entries { x, y, type, name, req, ts } migrate in place.
---------------------------------------------------------------------------
local BAND_SIZE = 25
local MAX_NODES_PER_MAP = 500
local NODE_TYPES = { "mining", "herb" }
local TYPE_TO_CODE = { mining = 1, herb = 2 }
local CODE_TO_TYPE = { [1] = "mining", [2] = "herb" }
local skillIndexByMap = {}
local nameIndexByMap = {}

local function EntryX(e)
  return type(e[1]) == "number" and e[1] or e.x
end

local function EntryY(e)
  return type(e[2]) == "number" and e[2] or e.y
end

local function EntryType(e)
  if type(e[3]) == "number" then return CODE_TO_TYPE[e[3]] end
  return e.type
end

local function EntryName(e)
  local v = e[4]
  if type(v) == "number" then
    local cat = NODES[v]
    return cat and cat.name or nil
  elseif type(v) == "string" then
    return v
  end
  return e.name
end

local function EntryReq(e)
  if type(e[1]) == "number" then return e[5] end
  return e.req
end

local function PackEntry(rx, ry, nodeType, cleanName, nameLow, reqVal)
  local code = TYPE_TO_CODE[nodeType]
  local catIdx = CATALOG_IDX_BY_KEY[nameLow]
  if catIdx and NODES[catIdx] and NODES[catIdx].type == nodeType then
    return { rx, ry, code, catIdx }
  end
  if reqVal then
    return { rx, ry, code, cleanName, reqVal }
  end
  return { rx, ry, code, cleanName }
end

local function MigrateEntry(e)
  if type(e) ~= "table" or type(e[1]) == "number" then return e end
  local x, y, t, nm = e.x, e.y, e.type, e.name
  if type(x) ~= "number" or type(y) ~= "number" or (t ~= "mining" and t ~= "herb") or type(nm) ~= "string" then
    return e
  end
  local reqVal = (type(e.req) == "number" and e.req > 0) and e.req or nil
  return PackEntry(x, y, t, nm, Normalize(nm), reqVal)
end

local function InvalidateMapIndex(mapKey)
  if mapKey ~= nil then
    skillIndexByMap[mapKey] = nil
    nameIndexByMap[mapKey] = nil
  else
    skillIndexByMap = {}
    nameIndexByMap = {}
  end
end

function GD:InvalidateIndex(mapKey)
  InvalidateMapIndex(mapKey)
end

local function AddToSkillIndex(idx, nameIdx, rawIdx, entry, nodeType, name, nameLow, reqOverride)
  local sub = idx[nodeType]
  if not sub then return end
  local meta = GD:LookupNode(name, nodeType, reqOverride)
  local rec = {
    idx = rawIdx,
    entry = entry,
    x = EntryX(entry),
    y = EntryY(entry),
    name = name,
    meta = meta,
    req = meta.req,
  }
  if type(meta.req) == "number" then
    local b = math.floor(meta.req / BAND_SIZE)
    local list = sub.bands[b]
    if not list then
      list = {}
      sub.bands[b] = list
    end
    list[#list + 1] = rec
    if sub.minBand == nil or b < sub.minBand then sub.minBand = b end
    if sub.maxBand == nil or b > sub.maxBand then sub.maxBand = b end
  else
    sub.custom[#sub.custom + 1] = rec
  end
  local byType = nameIdx[nodeType]
  if byType and nameLow ~= "" then
    local hitList = byType[nameLow]
    if not hitList then
      hitList = {}
      byType[nameLow] = hitList
    end
    hitList[#hitList + 1] = rawIdx
  end
end

local function BuildMapSkillIndex(mapKey, bucket)
  local idx = {
    total = #bucket,
    mining = { bands = {}, custom = {}, minBand = nil, maxBand = nil },
    herb = { bands = {}, custom = {}, minBand = nil, maxBand = nil },
  }
  local nameIdx = { mining = {}, herb = {} }
  for rawIdx = 1, #bucket do
    local entry = MigrateEntry(bucket[rawIdx])
    bucket[rawIdx] = entry
    local nodeType = EntryType(entry)
    local name = EntryName(entry)
    if nodeType and name then
      AddToSkillIndex(idx, nameIdx, rawIdx, entry, nodeType, name, Normalize(name), EntryReq(entry))
    end
  end
  skillIndexByMap[mapKey] = idx
  nameIndexByMap[mapKey] = nameIdx
  return idx, nameIdx
end

local renderOut = {}
local renderItemPool = {}

local function PushRenderItem(count, rec, tier, r, g, bCol, label)
  local item = renderItemPool[count]
  if not item then
    item = {}
    renderItemPool[count] = item
  end
  item.idx = rec.idx
  item.entry = rec.entry
  item.x = rec.x
  item.y = rec.y
  item.name = rec.name
  item.meta = rec.meta
  item.tier = tier
  item.r = r
  item.g = g
  item.b = bCol
  item.label = label
  renderOut[count] = item
end

-- Returns only the nodes matching active type, profession, difficulty, and
-- min/max skill range by scanning only overlapping 25-point skill bands.
function GD:GetNodesForRender(mapKey, db, skills)
  local bucket = self:GetNodes(mapKey)
  if not (bucket and #bucket > 0) then return nil, 0, 0 end

  local idx = skillIndexByMap[mapKey]
  if not idx or idx.total ~= #bucket then
    idx = BuildMapSkillIndex(mapKey, bucket)
  end

  local cfg = db or {}
  local sk = skills or {}
  local userMin = tonumber(cfg.gatherMinSkill) or 0
  local userMax = tonumber(cfg.gatherMaxSkill) or 350
  local filt = cfg.gatherSkillFilter or "all"

  wipe(renderOut)
  local outCount = 0
  local scanned = 0

  for _, t in ipairs(NODE_TYPES) do
    local typeEnabled = (t == "mining") and (cfg.gatherShowMining ~= false) or (cfg.gatherShowHerbs ~= false)
    local pSkill = sk[t]
    if typeEnabled then
      local sub = idx[t]
      -- Compute tight effective skill bracket for this profession.
      local effMin = (filt == "all") and userMin or 0
      local effMax = (filt == "all") and userMax or 350
      if type(pSkill) == "number" then
        if filt == "gatherable" then
          if pSkill < effMax then effMax = pSkill end
        elseif filt == "skillup" then
          if pSkill < effMax then effMax = pSkill end
          local floorSkill = pSkill - 99
          if floorSkill > effMin then effMin = floorSkill end
        end
      end

      if effMin <= effMax and sub.minBand ~= nil then
        local bStart = math.max(sub.minBand, math.floor(effMin / BAND_SIZE))
        local bEnd = math.min(sub.maxBand, math.floor(effMax / BAND_SIZE))
        for b = bStart, bEnd do
          local list = sub.bands[b]
          if list then
            for _, rec in ipairs(list) do
              scanned = scanned + 1
              local req = rec.req
              if req >= effMin and req <= effMax then
                local tier, r, g, bCol, label = self:NodeDifficulty(rec.meta, pSkill)
                local pass = true
                if filt == "gatherable" and tier == "red" then
                  pass = false
                elseif filt == "skillup" and (tier == "red" or tier == "grey") then
                  pass = false
                end
                if pass and IsNodeHidden(cfg, rec.name) then
                  pass = false
                end
                if pass then
                  outCount = outCount + 1
                  PushRenderItem(outCount, rec, tier, r, g, bCol, label)
                end
              end
            end
          end
        end
      end

      -- Include uncatalogued custom WoW Forever nodes unless explicitly hidden.
      for _, rec in ipairs(sub.custom) do
        if not IsNodeHidden(cfg, rec.name) then
          scanned = scanned + 1
          local tier, r, g, bCol, label = self:NodeDifficulty(rec.meta, pSkill)
          outCount = outCount + 1
          PushRenderItem(outCount, rec, tier, r, g, bCol, label)
        end
      end
    end
  end

  return renderOut, idx.total, scanned
end

local function EnsureStore()
  if not ns.db then return nil end
  if type(ns.db.gatherNodes) ~= "table" then
    ns.db.gatherNodes = {}
  end
  return ns.db.gatherNodes
end

function GD:GetNodes(mapKey)
  if not (mapKey and ns.db and type(ns.db.gatherNodes) == "table") then return nil end
  return ns.db.gatherNodes[mapKey]
end

local function Round3(v)
  return math.floor(v * 1000 + 0.5) / 1000
end

function GD:RecordNode(mapKey, nodeType, nodeName, x, y, reqSkill)
  if not (mapKey and (nodeType == "mining" or nodeType == "herb")) then return nil, false end
  local cleanName = CleanStr(nodeName)
  if not cleanName then return nil, false end
  if type(x) ~= "number" or type(y) ~= "number" or x < 0 or x > 1 or y < 0 or y > 1 then
    return nil, false
  end

  local store = EnsureStore()
  if not store then return nil, false end
  local bucket = store[mapKey]
  if not bucket then
    bucket = {}
    store[mapKey] = bucket
  end

  local rx, ry = Round3(x), Round3(y)
  local nameLow = Normalize(cleanName)
  local reqVal = (type(reqSkill) == "number" and reqSkill > 0) and reqSkill or nil

  local idx = skillIndexByMap[mapKey]
  local nameIdx = nameIndexByMap[mapKey]
  if not idx or not nameIdx or idx.total ~= #bucket then
    idx, nameIdx = BuildMapSkillIndex(mapKey, bucket)
  end

  local candidates = nameIdx[nodeType] and nameIdx[nodeType][nameLow]
  if candidates then
    for _, rawIdx in ipairs(candidates) do
      local existing = bucket[rawIdx]
      if existing then
        local ex = EntryX(existing)
        local ey = EntryY(existing)
        if ex and ey then
          local dx = ex - rx
          local dy = ey - ry
          if (dx * dx + dy * dy) <= DEDUP_RADIUS_SQ then
            if type(existing[1]) == "number" then
              existing[1] = rx
              existing[2] = ry
              if reqVal and type(existing[4]) ~= "number" and not existing[5] then
                existing[5] = reqVal
                InvalidateMapIndex(mapKey)
              end
            else
              existing.x = rx
              existing.y = ry
              if reqVal and not existing.req then
                existing.req = reqVal
                InvalidateMapIndex(mapKey)
              end
            end
            return existing, false
          end
        end
      end
    end
  end

  local entry = PackEntry(rx, ry, nodeType, cleanName, nameLow, reqVal)
  if #bucket >= MAX_NODES_PER_MAP then
    table.remove(bucket, 1)
    bucket[#bucket + 1] = entry
    InvalidateMapIndex(mapKey)
    return entry, true
  end

  local newIdx = #bucket + 1
  bucket[newIdx] = entry
  idx.total = newIdx
  AddToSkillIndex(idx, nameIdx, newIdx, entry, nodeType, cleanName, nameLow, EntryReq(entry))
  return entry, true
end

function GD:UpdateNodeReq(mapKey, nodeName, reqSkill)
  if not (mapKey and type(reqSkill) == "number" and reqSkill > 0) then return false end
  local bucket = self:GetNodes(mapKey)
  if not bucket then return false end
  local nameLow = Normalize(nodeName)
  if nameLow == "" then return false end

  local idx = skillIndexByMap[mapKey]
  local nameIdx = nameIndexByMap[mapKey]
  if not idx or not nameIdx or idx.total ~= #bucket then
    idx, nameIdx = BuildMapSkillIndex(mapKey, bucket)
  end

  local changed = false
  for _, t in ipairs(NODE_TYPES) do
    local candidates = nameIdx[t] and nameIdx[t][nameLow]
    if candidates then
      for _, rawIdx in ipairs(candidates) do
        local entry = bucket[rawIdx]
        if entry then
          if type(entry[1]) == "number" then
            if type(entry[4]) ~= "number" and not entry[5] then
              entry[5] = reqSkill
              changed = true
            end
          elseif not entry.req then
            entry.req = reqSkill
            changed = true
          end
        end
      end
    end
  end
  if changed then
    InvalidateMapIndex(mapKey)
  end
  return changed
end

function GD:RemoveNode(mapKey, index)
  local store = EnsureStore()
  if not (store and mapKey and type(index) == "number") then return false end
  local bucket = store[mapKey]
  if not (bucket and bucket[index]) then return false end
  table.remove(bucket, index)
  if #bucket == 0 then
    store[mapKey] = nil
  end
  InvalidateMapIndex(mapKey)
  return true
end

function GD:ClearNodes(mapKey)
  local store = EnsureStore()
  if not store then return 0 end
  local removed = 0
  if mapKey ~= nil then
    local bucket = store[mapKey]
    if bucket then
      removed = #bucket
      store[mapKey] = nil
    end
    InvalidateMapIndex(mapKey)
  else
    for k, bucket in pairs(store) do
      if type(bucket) == "table" then
        removed = removed + #bucket
      end
      store[k] = nil
    end
    InvalidateMapIndex(nil)
  end
  return removed
end

function GD:GetStats()
  local total, mining, herb, maps = 0, 0, 0, 0
  if ns.db and type(ns.db.gatherNodes) == "table" then
    for _, bucket in pairs(ns.db.gatherNodes) do
      if type(bucket) == "table" and #bucket > 0 then
        maps = maps + 1
        for i = 1, #bucket do
          local entry = MigrateEntry(bucket[i])
          bucket[i] = entry
          total = total + 1
          local t = EntryType(entry)
          if t == "mining" then
            mining = mining + 1
          elseif t == "herb" then
            herb = herb + 1
          end
        end
      end
    end
  end
  return { total = total, mining = mining, herb = herb, maps = maps }
end
