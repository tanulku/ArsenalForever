-- ArsenalForever - World (World tab): a floating crystal on a useful object near you (a herb, an ore vein,
-- an object for an unfinished quest objective, a chest). Faint from a distance; bright once you're close
-- enough to use it. Blue: usable; red: your skill is too low; black: a herb or ore whose profession you
-- haven't learned.
-- The object is the one the game picks for your Interact key ("softinteract"); the crystal is pinned to
-- its nameplate. Only events wake this up (an object picked or dropped, its nameplate, the quest log),
-- plus a light range check while an object is lit. Animations are the game's own (no per-frame Lua).

local ADDON, ns = ...

local W = {}
ns.World = W

local UNIT = "softinteract"
local issecret = issecretvalue or function() return false end

-- What the game needs to pick objects in front of you up to 30 yd (it stops sooner, at about 15), before
-- you're in reach, and give
-- them a nameplate. With the Interact key always on, the game would also mark the NPC it picks with
-- its interact icon: that icon is turned off. Your own values are saved, and put back on logout or when
-- this is turned off.
local WANT = {
  SoftTargetInteract = "3",
  SoftTargetInteractArc = "2",
  SoftTargetInteractRange = "30",
  SoftTargetInteractOnlyInRange = "0",
  SoftTargetIconGameObject = "1",
  SoftTargetIconInteract = "0",
}
-- Mouseover mark styles matching the 3 crystal colors:
-- Blue: usable; Red: skill too low; Black: profession not learned.
-- glow.tga is white RGB with an 8-bit radial alpha mask, so BLEND renders a smooth black halo
-- while star4 stays ADD (subtle obsidian-silver glint) so it never draws a square box.
local HOVER_STYLES = {
  blue = {
    ring = { 0.28, 0.68, 1.00 }, ringAlpha = 0.95, ringBlend = "ADD",
    star = { 0.50, 0.85, 1.00 }, starAlpha = 1.00,
    alpha = 0.50,
  },
  red = {
    ring = { 0.98, 0.22, 0.20 }, ringAlpha = 0.95, ringBlend = "ADD",
    star = { 1.00, 0.34, 0.30 }, starAlpha = 1.00,
    alpha = 0.50,
  },
  black = {
    ring = { 0.04, 0.04, 0.06 }, ringAlpha = 0.95, ringBlend = "BLEND",
    star = { 0.42, 0.45, 0.52 }, starAlpha = 0.50,
    alpha = 0.80,
  },
}
-- Chests have no cursor of their own: known by a word in their name.
local CHEST_WORDS = { "chest", "box", "crate", "strongbox", "coffer", "footlocker", "cache", "trunk", "lockbox" }
local CHEST_PATTERNS = {}
for i, word in ipairs(CHEST_WORDS) do
  CHEST_PATTERNS[i] = "%f[%a]" .. word .. "%f[%A]"
end
local GLOW = "Interface\\AddOns\\ArsenalForever\\Media\\glow"
local STAR = "Interface\\Cooldown\\star4"
local SIZE = 110
local DROP = -45          -- px; from the nameplate down onto the object
-- The crystal: the game's own floating jewel (World\Goober\G_JewelBlue, the "DANGER! Do Not Open!" trap
-- on the way to Ravenholdt), red while you can't use the object yet. Drawn in a small scene of its own,
-- its centre on the scene's origin. The jewel is 2 units tall, but its glow and stars swing out to about
-- 7 by 7 units: the scene shows JEWEL_SPAN units so they fade out before its edges and never draw a box.
local JEWEL_BLUE, JEWEL_RED, JEWEL_BLACK = 201054, 201056, 201053   -- model file IDs
-- The profession a herb or ore vein needs (its skill line); without it, the crystal is black.
local SKILL_LINE = { herb = 182, ore = 186 }
local JEWEL_SIZE = 420                          -- px, square: the jewel itself is about 105 px tall
local JEWEL_SPAN = 8
local JEWEL_FOV = math.rad(30)
local JEWEL_DISTANCE = JEWEL_SPAN / 2 / math.tan(JEWEL_FOV / 2)
local JEWEL_RISE = 75                           -- px; the jewel's middle above the object
local CHECK_EVERY = 0.15  -- s; the range check while an object is lit
local HOLD = 0.6          -- s; how long the crystal stays put after the game drops its object
local TWO_PI = math.pi * 2
local HOLD_TURN_LIMIT = 0.035 -- rad (~2 deg); release held crystal as soon as facing changes
local FADE = 0.8          -- s; how long the crystal takes to fade out once its object is looted
local PING = 3175         -- the map ping, where the game's own name for it is missing
-- The same object pings again only after ns.db.worldPingAgain seconds (World tab); never sooner than
-- this, which guards against a double ping when the game re-picks the same object.
local PING_MIN = 2

---------------------------------------------------------------------------
-- Game settings
---------------------------------------------------------------------------
local pending = false
local SyncWorldEvents

local function Saved()
  ArsenalForeverDB.worldSaved = ArsenalForeverDB.worldSaved or {}
  return ArsenalForeverDB.worldSaved
end

-- true once the game holds the value (a change can be refused, for example in combat).
local function SetTo(name, value)
  pcall(SetCVar, name, value)
  return tonumber(GetCVar(name)) == tonumber(value)
end

function W:Restore()
  local saved = Saved()
  for name, value in pairs(saved) do
    if SetTo(name, value) then saved[name] = nil end
  end
end

function W:Apply()
  if not ns.db then return end
  if InCombatLockdown() then
    pending = true
    if not ns.db.world then
      if W.HideHover then W.HideHover() end
      if SyncWorldEvents then SyncWorldEvents(false, true) end
      self:Evaluate()
    end
    return
  end
  pending = false
  if not ns.db.world then
    self:Restore()
    if W.HideHover then W.HideHover() end
  else
    local saved = Saved()
    for name, value in pairs(WANT) do
      local current = GetCVar(name)
      if current ~= nil and tonumber(current) ~= tonumber(value) then
        if saved[name] == nil then saved[name] = current end
        SetTo(name, value)
      end
    end
  end
  if SyncWorldEvents then SyncWorldEvents(ns.db.world and true or false, pending) end
  self:Evaluate()
end

---------------------------------------------------------------------------
-- What the object is
---------------------------------------------------------------------------
-- The kind of object (nil when it's nothing useful to you), and whether you can't use it yet.
-- cursor: the name of its interact cursor ("Crosshair_GatherHerbs_64"; "Unable..." when your skill is
-- too low). objective: the unfinished quest objective naming it.
function W.Kind(name, cursor, objective)
  cursor = type(cursor) == "string" and cursor:lower() or ""
  local blocked = cursor:find("unable", 1, true) ~= nil
  if objective then return "quest", blocked end
  if cursor:find("gatherherbs", 1, true) then return "herb", blocked end
  if cursor:find("mine", 1, true) then return "ore", blocked end
  if cursor:find("quest", 1, true) then return "quest", blocked end
  local lower = type(name) == "string" and name:lower() or ""
  for _, pat in ipairs(CHEST_PATTERNS) do
    if lower:find(pat) then return "chest", blocked end
  end
  return nil
end

local probe
local function CursorName()
  probe = probe or UIParent:CreateTexture()
  probe:Hide()
  if not (SetUnitCursorTexture and pcall(SetUnitCursorTexture, probe, UNIT)) then return nil end
  local t = probe:GetTexture()
  if issecret(t) then return nil end
  return t
end

-- The texts and pre-tokenized words of your unfinished quest objectives, read again only after the
-- quest log changed (the game hands back new tables for every quest, so not on every look).
local objectiveTexts, objectiveWords, objectiveClean, questTitles, objectivesDirty = {}, {}, {}, {}, true
local missedName

local Words

local function TrimLower(text)
  return (text:lower():gsub("^%s+", ""):gsub("%s+$", ""))
end

local function StripObjectiveCount(text)
  local s = TrimLower(text)
  s = s:gsub("^%d+%s*/%s*%d+%s+", "")
  s = s:gsub("%s*:%s*%d+%s*/%s*%d+%s*$", "")
  s = s:gsub("%s*%(%s*%d+%s*/%s*%d+%s*%)%s*$", "")
  s = s:gsub("%s+%d+%s*/%s*%d+%s*$", "")
  s = s:gsub("%s+%-%s+.*$", "")
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  if #s < 4 then return "" end
  return s
end

local function AddObjective(text)
  local n = #objectiveTexts + 1
  objectiveTexts[n] = text
  objectiveWords[n] = Words(text)
  objectiveClean[n] = StripObjectiveCount(text)
end

local questNameCache = {}
local questNameCacheCount = 0
local unitTooltipMissCache = {}
local unitTooltipMissCount = 0
local cleanWordsCache = {}
local cleanWordsCacheCount = 0
local QUEST_CACHE_MAX = 200

local function ReadObjectives()
  objectivesDirty = false
  missedName = nil
  wipe(objectiveTexts)
  wipe(objectiveWords)
  wipe(objectiveClean)
  wipe(questTitles)
  wipe(questNameCache)
  wipe(unitTooltipMissCache)
  wipe(cleanWordsCache)
  questNameCacheCount = 0
  unitTooltipMissCount = 0
  cleanWordsCacheCount = 0
  local QL = C_QuestLog
  local count = QL and QL.GetNumQuestLogEntries and QL.GetNumQuestLogEntries()
    or GetNumQuestLogEntries and GetNumQuestLogEntries() or 0
  for i = 1, count do
    local questID, title, isHeader, isComplete
    if QL and QL.GetInfo then
      local info = QL.GetInfo(i)
      if type(info) == "table" and not issecret(info) then
        if not issecret(info.isHeader) then isHeader = info.isHeader end
        if not issecret(info.questID) then questID = info.questID end
        if not issecret(info.title) and type(info.title) == "string" then title = info.title end
        if not issecret(info.isComplete) then isComplete = info.isComplete end
      end
    end
    if not isHeader then
      if not questID and QL and QL.GetQuestIDForLogIndex then
        local qid = QL.GetQuestIDForLogIndex(i)
        if not issecret(qid) then questID = qid end
      end
      if (not questID or not title) and GetQuestLogTitle then
        local t, _, _, hdr, _, comp, _, qid = GetQuestLogTitle(i)
        if not issecret(hdr) and hdr then isHeader = true end
        if not questID and not issecret(qid) then questID = qid end
        if not title and not issecret(t) and type(t) == "string" then title = t end
        if isComplete == nil and not issecret(comp) then isComplete = (comp == 1 or comp == true) end
      end
    end
    if not isHeader then
      if isComplete == nil and type(questID) == "number" and questID > 0 and QL and QL.IsComplete then
        local okC, comp = pcall(QL.IsComplete, questID)
        if okC and not issecret(comp) then isComplete = comp == true end
      end
      local hasObjectives, hasUnfinished = false, false
      local objectives = type(questID) == "number" and questID > 0 and QL and QL.GetQuestObjectives
        and QL.GetQuestObjectives(questID)
      if objectives and #objectives > 0 then
        hasObjectives = true
        for _, o in ipairs(objectives) do
          if type(o.text) == "string" and not issecret(o.text) and not o.finished then
            hasUnfinished = true
            AddObjective(o.text)
          end
        end
      elseif GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
        local num = GetNumQuestLeaderBoards(i)
        if type(num) == "number" and num > 0 then
          hasObjectives = true
          for j = 1, num do
            local text, _, done = GetQuestLogLeaderBoard(j, i)
            if type(text) == "string" and not issecret(text) and not done then
              hasUnfinished = true
              AddObjective(text)
            end
          end
        end
      end
      if title and title ~= "" and (hasUnfinished or (not hasObjectives and not isComplete)) then
        questTitles[TrimLower(title)] = title
      end
    end
  end
end

local SKIP_WORDS = { ["the"] = true, ["of"] = true, ["and"] = true }
-- What holds the thing an objective asks for: "Bundle of Wood" gives "Wood: 0/10".
local HOLDER_WORDS = {
  bundle = true, pile = true, sack = true, bag = true, crate = true, box = true, barrel = true, basket = true,
  stack = true, heap = true, cluster = true, patch = true, bush = true, mound = true, jar = true, cask = true,
  keg = true, bale = true, clump = true, pouch = true, satchel = true, cart = true, wagon = true,
  chest = true, coffer = true, trunk = true, case = true, urn = true, pot = true, jug = true, cache = true,
  stash = true, pack = true, rack = true, shelf = true, plant = true, shrub = true, sprout = true, nest = true,
  wreckage = true, debris = true, remains = true,
}

-- Generic adjectives WoW commonly adds to quest object names but omits from objective lines.
local MODIFIER_WORDS = {
  small = true, large = true, old = true, ancient = true, glowing = true, mysterious = true, suspicious = true,
  abandoned = true, broken = true, damaged = true, cracked = true, loose = true, fresh = true, rotten = true,
  weathered = true, dusty = true, hidden = true, buried = true, fallen = true, shattered = true, stolen = true,
  discarded = true, forgotten = true, sealed = true, locked = true, burned = true, charred = true,
}

function Words(text)
  local words = {}
  for word in text:lower():gmatch("[^%s%p%d]+") do
    if #word >= 2 and not SKIP_WORDS[word] then words[#words + 1] = word end
  end
  return words
end

local function CleanWords(name)
  local mine = {}
  for word in name:lower():gmatch("[^%s%p%d]+") do
    if #word >= 2 and not SKIP_WORDS[word] and not HOLDER_WORDS[word] and not MODIFIER_WORDS[word] then
      mine[#mine + 1] = word
    end
  end
  return mine
end

-- "crystal" stands for "crystallized", "crystals": the shorter word starts the longer one. Plurals
-- count as well: "egg" for "eggs", "berry" for "berries", "leaf" for "leaves".
local function SameWord(a, b)
  if a == b then return true end
  if #a > #b then a, b = b, a end
  local la, lb = #a, #b
  if lb == la + 1 and b == a .. "s" then return true end
  if lb == la + 2 and b == a .. "es" then return true end
  if lb == la + 2 and la >= 2 and a:sub(-1) == "y" and b == a:sub(1, -2) .. "ies" then return true end
  if lb == la + 2 and la >= 2 and a:sub(-1) == "f" and b == a:sub(1, -2) .. "ves" then return true end
  if lb == la + 1 and la >= 3 and a:sub(-2) == "fe" and b == a:sub(1, -3) .. "ves" then return true end
  return la >= 5 and b:sub(1, la) == a
end

local function HasWord(word, theirs)
  for j = 1, #theirs do
    if SameWord(word, theirs[j]) then return true end
    if j < #theirs and SameWord(word, theirs[j] .. theirs[j + 1]) then return true end
  end
  return false
end

local function MatchWords(mine, theirs)
  local i, n = 1, #mine
  while i <= n do
    if HasWord(mine[i], theirs) then
      i = i + 1
    elseif i < n and HasWord(mine[i] .. mine[i + 1], theirs) then
      i = i + 2
    else
      return false
    end
  end
  return true
end

-- Does this objective text name the object? Either its whole name ("5/6 Scarlet Dart Tuber"), or every
-- word of it in some form: the object "Crystallized Fel-Slime" gives "Fel-Slime Crystal: 0/8". Words for
-- what holds it ("Bundle of") don't need to be there, as long as another word is.
function W.Names(name, text)
  if text:find(name, 1, true) then return true end
  local mine = CleanWords(name)
  if #mine == 0 then return false end
  return MatchWords(mine, Words(text))
end

-- The unfinished quest objective that names this object, or nil.
local function QuestObjective(name)
  if objectivesDirty then ReadObjectives() end
  if name == missedName then return nil end
  local cached = questNameCache[name]
  if cached ~= nil then return cached or nil end
  for i = 1, #objectiveTexts do
    local text = objectiveTexts[i]
    if text:find(name, 1, true) then
      if questNameCacheCount < QUEST_CACHE_MAX then
        questNameCache[name] = text
        questNameCacheCount = questNameCacheCount + 1
      end
      return text
    end
  end
  local mine = cleanWordsCache[name]
  if not mine then
    mine = CleanWords(name)
    if cleanWordsCacheCount < QUEST_CACHE_MAX then
      cleanWordsCache[name] = mine
      cleanWordsCacheCount = cleanWordsCacheCount + 1
    end
  end
  if #mine > 0 then
    for i = 1, #objectiveWords do
      if MatchWords(mine, objectiveWords[i]) then
        local text = objectiveTexts[i]
        if questNameCacheCount < QUEST_CACHE_MAX then
          questNameCache[name] = text
          questNameCacheCount = questNameCacheCount + 1
        end
        return text
      end
    end
  end
  missedName = name
  if questNameCacheCount < QUEST_CACHE_MAX then
    questNameCache[name] = false
    questNameCacheCount = questNameCacheCount + 1
  end
  return nil
end

local function SurfaceTooltip(data)
  if not (TooltipUtil and TooltipUtil.SurfaceArgs and type(data) == "table") then return end
  pcall(TooltipUtil.SurfaceArgs, data)
  if type(data.lines) == "table" then
    for i = 1, #data.lines do
      pcall(TooltipUtil.SurfaceArgs, data.lines[i])
    end
  end
end

-- Blizzard puts unfinished quest objectives directly in object tooltips, even when the object name
-- shares no words with the objective text (e.g. "Suspicious Barrel" -> "Stolen Supplies: 0/6").
local function TooltipQuest(lines)
  if type(lines) ~= "table" then return nil end
  local QO = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.QuestObjective
  local QT = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.QuestTitle
  if objectivesDirty then ReadObjectives() end
  for i = 2, #lines do
    local line = lines[i]
    if line and not issecret(line) then
      local text = line.leftText
      if QO and not issecret(line.type) and line.type == QO and not issecret(line.completed) and line.completed ~= true then
        return (not issecret(text) and type(text) == "string") and text or true
      end
      if QT and not issecret(line.type) and line.type == QT and not issecret(text) and type(text) == "string" then
        local t = TrimLower(text)
        if questTitles[t] or next(questTitles) == nil then
          return text
        end
      end
      if not issecret(text) and type(text) == "string" then
        local lower = TrimLower(text)
        if questTitles[lower] then return questTitles[lower] end
        for j = 1, #objectiveTexts do
          if text:find(objectiveTexts[j], 1, true) then return objectiveTexts[j] end
          local clean = objectiveClean[j]
          if clean and clean ~= "" and lower:find(clean, 1, true) then return objectiveTexts[j] end
        end
      end
    end
  end
  return nil
end

local function UnitQuestObjective(name)
  if objectivesDirty then ReadObjectives() end
  if name and unitTooltipMissCache[name] then return nil end
  if not (C_TooltipInfo and C_TooltipInfo.GetUnit) then return nil end
  local ok, data = pcall(C_TooltipInfo.GetUnit, UNIT)
  if not ok or issecret(data) or type(data) ~= "table" or type(data.lines) ~= "table" or not data.lines[1] then return nil end
  SurfaceTooltip(data)
  local res = TooltipQuest(data.lines)
  if not res and name and unitTooltipMissCount < QUEST_CACHE_MAX then
    unitTooltipMissCache[name] = true
    unitTooltipMissCount = unitTooltipMissCount + 1
  end
  return res
end

local function UnitIsQuestRelated()
  if C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest then
    local ok, yes = pcall(C_QuestLog.UnitIsRelatedToActiveQuest, UNIT)
    if ok and not issecret(yes) and yes == true then return true end
  end
  return false
end

---------------------------------------------------------------------------
-- The glow
---------------------------------------------------------------------------
local glow, driver
local plate, kind, blocked, inRange, seen
-- While held: the crystal stays where it was until holdUntil (GetTime()); litGUID is the object lit,
-- heldGUID the one held, heldPlate the nameplate it stays pinned to.
local holdUntil, litGUID, heldGUID, heldPlate, lootedGUID
local holdFacing, holdZoom, holdMouseX, holdMouseY
local waitingPlate = false
local function SafeUnitBool(fn)
  if not fn then return false end
  local ok, v = pcall(fn, UNIT)
  return ok and not issecret(v) and v == true
end
-- Fading out (a looted object): when it began and the jewel's alpha then.
local fadeStart, fadeFrom
local jewelAlpha = 1
local Release, Moving, CaptureView, ViewChanged
-- /af worlddebug also turns on a trace in chat of what the glow does, as it happens.
local trace = false
local polls, lastRaw = 0, nil   -- range checks run, and the game's last answer (for /af worlddebug)
local pinged = {}               -- object GUID -> when it last pinged
local nextPingPrune = 0
-- Objects you were in reach of and could use, by GUID -> when. While you pick a herb the game shows
-- the "unable" cursor for a moment; one you could use stays usable (your skill doesn't drop).
local usable = {}
local USABLE_KEEP = 600         -- s; how long an object is remembered as usable

-- Whether the object you're at is one your skill is too low for, from what the cursor says (unable)
-- and whether you're in reach.
local nextUsablePrune = 0
local function TooLow(unable, near)
  if not near then return false end
  local who = UnitGUID(UNIT)
  if who == nil or issecret(who) then return unable end
  local now = GetTime()
  if not unable then
    if now >= nextUsablePrune then
      nextUsablePrune = now + 30
      for guid, at in pairs(usable) do
        if now - at >= USABLE_KEEP then usable[guid] = nil end
      end
    end
    usable[who] = now
    return false
  end
  return usable[who] == nil
end
local function Trace(fmt, ...)
  if trace then ns.Print(string.format("|cff999999[world %s]|r ", date("%H:%M:%S")) .. string.format(fmt, ...)) end
end

local function Layer(parent, file, layer, sub, w, h)
  local t = parent:CreateTexture(nil, layer, nil, sub)
  t:SetTexture(file)
  t:SetBlendMode("ADD")
  t:SetSize(w, h)
  return t
end

-- The crystal; nil when the game can't draw it here.
-- The scene stays fully opaque: below that, the game draws its whole box. Only the jewel itself
-- fades; its own glow is its only pulse.
local function BuildCrystal()
  local crystal = CreateFrame("Frame", nil, glow)
  crystal:SetSize(JEWEL_SIZE, JEWEL_SIZE)
  crystal:SetPoint("CENTER", glow, "CENTER", 0, JEWEL_RISE)
  local ok = pcall(function()
    local scene = CreateFrame("ModelScene", nil, crystal)
    scene:SetAllPoints()
    scene:EnableMouse(false)
    scene:SetLightVisible(true)
    scene:SetLightType(0)
    scene:SetLightDirection(-0.707, -0.309, -0.636)
    scene:SetLightAmbientColor(0.8, 0.8, 0.8)
    scene:SetLightDiffuseColor(0.66, 0.66, 0.66)
    scene:SetCameraFieldOfView(JEWEL_FOV)
    scene:SetCameraNearClip(0.1)
    scene:SetCameraFarClip(100)
    scene:SetCameraOrientationByYawPitchRoll(math.pi, 0, 0)
    -- Back from the origin along the way the camera looks, so it looks at the jewel.
    local fx, fy, fz = scene:GetCameraForward()
    if type(fx) ~= "number" or type(fy) ~= "number" or type(fz) ~= "number" then fx, fy, fz = -1, 0, 0 end
    scene:SetCameraPosition(-fx * JEWEL_DISTANCE, -fy * JEWEL_DISTANCE, -fz * JEWEL_DISTANCE)
    local actor = scene:CreateActor()
    actor:SetUseCenterForOrigin(true, true, true)
    actor:SetPosition(0, 0, 0)
    crystal.actor = actor
  end)
  if not ok or not crystal.actor then
    crystal:Hide()
    return nil
  end
  return crystal
end

local function Build()
  glow = CreateFrame("Frame", "ArsenalForeverWorldGlow", UIParent)
  glow:SetSize(SIZE, SIZE)
  if glow.SetIgnoreParentAlpha then glow:SetIgnoreParentAlpha(true) end
  glow.crystal = BuildCrystal()
  glow:Hide()

  driver = CreateFrame("Frame", nil, UIParent)
  driver:Hide()
  driver.FadeOnUpdate = function()
    if not fadeStart then
      driver:SetScript("OnUpdate", nil)
      driver:Hide()
      return
    end
    if Moving() or ViewChanged() then
      fadeStart = nil
      return Release("view changed during fade")
    end
    local t = (GetTime() - fadeStart) / FADE
    if t >= 1 then
      fadeStart = nil
      return Release()
    end
    pcall(glow.crystal.actor.SetAlpha, glow.crystal.actor, fadeFrom * (1 - t))
  end
end

local checkTicker = nil
local function StopCheckTicker()
  if checkTicker then
    checkTicker:Cancel()
    checkTicker = nil
  end
end

local function OnCheckTick()
  if holdUntil then
    W:CheckHold()
    return
  end
  if plate then
    W:CheckRange()
  else
    StopCheckTicker()
  end
end

local function StartCheckTicker()
  if checkTicker then return end
  if C_Timer and C_Timer.NewTicker then
    checkTicker = C_Timer.NewTicker(CHECK_EVERY, OnCheckTick)
  end
end

-- why: for the /af worlddebug trace, what made the light go off (a format, with its values).
-- While fading, the crystal stays on screen until the fade is over.
function Release(why, ...)
  if trace and (plate or holdUntil) then Trace("light off: " .. (why or "?"), ...) end
  StopCheckTicker()
  plate, kind, blocked, inRange, seen = nil, nil, nil, nil, nil
  holdUntil, litGUID, heldGUID, heldPlate, lootedGUID = nil, nil, nil, nil, nil
  holdFacing, holdZoom, holdMouseX, holdMouseY = nil, nil, nil, nil
  if glow and not fadeStart then
    glow:Hide()
    glow:ClearAllPoints()
    driver:SetScript("OnUpdate", nil)
    driver:Hide()
  end
end

local function JewelAlpha(a)
  jewelAlpha = a
  pcall(glow.crystal.actor.SetAlpha, glow.crystal.actor, a)
end

-- The object was looted: the crystal fades out where it was, rather than going at once.
local function Fade(why, ...)
  if fadeStart or not (plate or holdUntil) or not (glow and glow:IsShown()) then return Release(why, ...) end
  fadeStart, fadeFrom = GetTime(), jewelAlpha
  Release(why, ...)
  CaptureView()
  driver:SetScript("OnUpdate", driver.FadeOnUpdate)
  driver:Show()
end

-- Walking, jumping, falling, swimming or flying.
Moving = function()
  local m = IsPlayerMoving and IsPlayerMoving()
  if m ~= nil and not issecret(m) and m then return true end
  local f = IsFalling and IsFalling()
  return f ~= nil and not issecret(f) and f and true or false
end

local function PlayerFacing()
  if not GetPlayerFacing then return nil end
  local ok, f = pcall(GetPlayerFacing)
  if ok and type(f) == "number" and not issecret(f) then return f end
  return nil
end

local function CameraZoom()
  if not GetCameraZoom then return nil end
  local ok, z = pcall(GetCameraZoom)
  if ok and type(z) == "number" and not issecret(z) then return z end
  return nil
end

local function AngleDiff(a, b)
  local d = (a - b) % TWO_PI
  if d > math.pi then d = d - TWO_PI end
  return math.abs(d)
end

CaptureView = function()
  holdFacing = PlayerFacing()
  holdZoom = CameraZoom()
  holdMouseX, holdMouseY = nil, nil
  if IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then
    holdMouseX, holdMouseY = GetCursorPosition()
  end
end

ViewChanged = function()
  if IsMouselooking and IsMouselooking() then return true, "camera turning" end
  local f = PlayerFacing()
  if holdFacing and f and AngleDiff(f, holdFacing) > HOLD_TURN_LIMIT then
    return true, "you turned"
  end
  local z = CameraZoom()
  if holdZoom and z and math.abs(z - holdZoom) > 0.05 then
    return true, "camera zoomed"
  end
  if IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then
    local mx, my = GetCursorPosition()
    if not holdMouseX then
      holdMouseX, holdMouseY = mx, my
    elseif mx and my and (math.abs(mx - holdMouseX) > 2 or math.abs(my - holdMouseY) > 2) then
      return true, "camera orbiting"
    end
  else
    holdMouseX, holdMouseY = nil, nil
  end
  return false
end

-- The game dropped the object (you turned away, its nameplate went): the crystal stays where it was,
-- faint, for HOLD s, as long as you stand still and don't turn/drag/zoom the camera. The same object
-- back in that time takes it again without a ping.
-- The game won't tell addons where a nameplate is, so the crystal stays pinned to the hidden nameplate,
-- which keeps its last spot on screen; once you move or rotate, that spot is no longer over the object.
local function Hold(why, ...)
  if holdUntil then return end
  if not (plate and glow and glow:IsShown()) then return Release(why, ...) end
  if litGUID and litGUID == lootedGUID then return Fade("object was looted") end
  if Moving() then return Release(why .. ", while you move", ...) end
  if IsMouselooking and IsMouselooking() then return Release(why .. ", camera turning", ...) end
  if trace then Trace("held: " .. why, ...) end
  heldPlate, plate, inRange, seen = plate, nil, nil, nil
  heldGUID, holdUntil = litGUID, GetTime() + HOLD
  CaptureView()
  JewelAlpha(0.35)
end

function W:CheckHold()
  if not holdUntil then return end
  if Moving() then return Release("you moved") end
  local changed, reason = ViewChanged()
  if changed then return Release(reason) end
  if GetTime() >= holdUntil then Release("not picked again within %.1f s", HOLD) end
end

local function Tint(t, c, a)
  t:SetVertexColor(c[1], c[2], c[3], a or 1)
end

-- false when you haven't learned the profession this kind of object needs; true when it needs none,
-- or the game doesn't say. Cached until SKILL_LINES_CHANGED (W:Repaint).
local trainedCache = {}
local function HasSkillLine(line, ...)
  for i = 1, select("#", ...) do
    local index = select(i, ...)
    if index then
      local skillLine = select(7, GetProfessionInfo(index))
      if issecret(skillLine) or skillLine == line then return true end
    end
  end
  return false
end

local function Trained(k)
  local line = SKILL_LINE[k]
  if not line or not (GetProfessions and GetProfessionInfo) then return true end
  local cached = trainedCache[k]
  if cached ~= nil then return cached end
  local ok = HasSkillLine(line, GetProfessions())
  trainedCache[k] = ok
  return ok
end

-- Blue: you can use it. Red: your skill is too low (the game says so once you're in reach).
-- Black: a herb or ore vein whose profession you haven't learned.
local function Paint()
  local crystal = glow.crystal
  local file, name = JEWEL_BLUE, "blue"
  if not Trained(kind) then
    file, name = JEWEL_BLACK, "black (not trained)"
  elseif blocked then
    file, name = JEWEL_RED, "red (skill too low)"
  end
  if crystal.file ~= file then
    crystal.file = file
  if trace then Trace("crystal: %s", name) end
    pcall(crystal.actor.SetModelByFileID, crystal.actor, file)
  end
end

-- After you learn or drop a profession, the crystal on screen follows.
function W:Repaint()
  wipe(trainedCache)
  if glow and glow.crystal and glow:IsShown() and not fadeStart then Paint() end
  if W.RefreshHover then W.RefreshHover() end
end

-- The map ping: by the game's name for it, its number, or its file.
function W:Ping()
  local id = SOUNDKIT and SOUNDKIT.MAP_PING or PING
  local ok, played = pcall(PlaySound, id, "Master")
  if ok and played then return end
  if PlaySoundFile then pcall(PlaySoundFile, "Sound\\Interface\\MapPing.ogg", "Master") end
end

-- Far: faint. In reach: bright; the size never changes. One you can't use yet stays red.
local function Look(near)
  local lit = near and not blocked
  local alpha = lit and 1 or 0.35
  if trace then Trace("%s%s", near and "in reach" or "out of reach", blocked and ", can't use it yet" or "") end
  JewelAlpha(alpha)
end

-- A change shows once two checks in a row agree, so standing on the edge of reach doesn't flicker.
function W:CheckRange()
  local now = SafeUnitBool(UnitIsInInteractRange)
  polls = polls + 1
  if now ~= lastRaw then
    lastRaw = now
  if trace then Trace("game says: %s", now and "in reach" or "not in reach") end
  end
  if now == inRange then
    seen = nil
    return
  end
  if seen ~= now then
    seen = now
    return
  end
  seen = nil
  inRange = now
  -- In reach the cursor tells whether you can use it; out of reach it can't tell.
  local cursor = now and CursorName()
  local nowBlocked = TooLow(type(cursor) == "string" and cursor:lower():find("unable", 1, true) ~= nil, now)
  if nowBlocked ~= blocked then
    blocked = nowBlocked
    Paint()
  end
  Look(now)
end

local function Attach(newPlate, newKind, newBlocked)
  if not glow then Build() end
  fadeStart = nil
  -- The game can't draw the crystal here: nothing to show.
  if not glow.crystal then return Release("the game can't draw the crystal") end
  -- Already lit just like this (another event, same object): nothing changes.
  if newPlate == plate and newKind == kind and newBlocked == blocked and inRange ~= nil then return end
  if newPlate ~= plate then
    -- Pinned to the nameplate, not inside it: a nameplate hides when the game drops its object, and
    -- would take the crystal with it.
    if newPlate.GetFrameStrata then glow:SetFrameStrata(newPlate:GetFrameStrata()) end
    glow:SetFrameLevel(math.max(newPlate:GetFrameLevel() - 1, 0))
    glow:ClearAllPoints()
    glow:SetPoint("CENTER", newPlate, "CENTER", 0, DROP)
    plate, inRange, seen = newPlate, nil, nil
  end
  local back = holdUntil ~= nil
  holdUntil, heldPlate = nil, nil
  local changed = newKind ~= kind or newBlocked ~= blocked
  if changed or inRange == nil then
    -- The light lands on an object: it pings, unless that object pinged less than worldPingAgain s ago
    -- or it's the held one, back.
    local ping = ns.db.worldSound
    local who = UnitGUID(UNIT)
    if issecret(who) then who = nil end
    if who ~= litGUID then lootedGUID = nil end
    back = back and who ~= nil and who == heldGUID
    litGUID, heldGUID = who, nil
    local now = GetTime()
    local again = math.max(PING_MIN, ns.db.worldPingAgain or PING_MIN)
    if now >= nextPingPrune then
      nextPingPrune = now + 30
      for guid, at in pairs(pinged) do
        if now - at >= again then pinged[guid] = nil end
      end
    end
    if ping and who then
      local prev = pinged[who]
      if (prev and now - prev < again) or back then ping = false else pinged[who] = now end
    end
    if trace then
      local rawName = UnitName(UNIT)
      Trace("light on %s (%s%s)%s", issecret(rawName) and "<secret>" or tostring(rawName), newKind, newBlocked and ", skill too low" or "",
        back and ": back" or ping and ": sound" or ns.db.worldSound and ": (pinged a moment ago)" or ": (sound is off)")
    end
    if ping then W:Ping() end
  end
  kind, blocked = newKind, newBlocked
  if changed or not glow:IsShown() then Paint() end
  glow:Show()
  if inRange == nil or changed then
    -- First look: straight to its state.
    inRange = SafeUnitBool(UnitIsInInteractRange)
    Look(inRange)
  end
  if driver then
    driver:SetScript("OnUpdate", nil)
    driver:Hide()
  end
  StartCheckTicker()
end

-- The object the game picked for your Interact key changed (or its nameplate, the quest log, combat).
function W:Evaluate()
  waitingPlate = false
  if not (ns.db and ns.db.world) or InCombatLockdown() then
    fadeStart = nil
    return Release("turned off, or in combat")
  end
  if not SafeUnitBool(UnitIsGameObject) then
    if not (plate or holdUntil) then return Release() end
    local other = UnitName(UNIT)
    if other == nil then return Hold("the game picked nothing") end
    return Release("the game picked %s (not an object)", issecret(other) and "a unit" or tostring(other))
  end
  local name = UnitName(UNIT)
  if type(name) ~= "string" or issecret(name) then return Release("the object has no name") end
  local cursor = CursorName()
  local baseKind = W.Kind(name, cursor, nil)
  local objective = UnitIsQuestRelated() or QuestObjective(name)
  if not objective and not (baseKind == "quest" or ((baseKind == "herb" or baseKind == "ore") and Trained(baseKind))) then
    objective = UnitQuestObjective(name)
  end
  local newKind, newBlocked = W.Kind(name, cursor, objective)
  -- The cursor says "unable" for an object that is only too far away as well: it means you can't
  -- use it (skill too low) only once you're in reach.
  newBlocked = TooLow(newBlocked, SafeUnitBool(UnitIsInInteractRange))
  local newPlate = newKind and C_NamePlate and C_NamePlate.GetNamePlateForUnit(UNIT)
  -- A useful object without its nameplate yet: NAME_PLATE_UNIT_ADDED comes back here when it arrives.
  waitingPlate = newKind ~= nil and not newPlate
  if not newKind then return Release("the game picked %s (nothing to light)", name) end
  -- Held, and an object comes back without its nameplate yet: hold on until it arrives.
  if not newPlate and holdUntil then return end
  if not newPlate then return Release("%s has no nameplate yet", name) end
  if newPlate.IsForbidden and newPlate:IsForbidden() then return Release("%s's nameplate is off limits", name) end
  Attach(newPlate, newKind, newBlocked)
end

---------------------------------------------------------------------------
-- Mouseover: a useful object under your mouse, however far, gets a mark at the cursor: a soft ring
-- with a slowly turning star matching the crystal colors (blue: usable; red: skill too low or locked;
-- black: profession not learned). The game tells what the mouse is over through the world cursor
-- tooltip (WORLD_CURSOR_TOOLTIP_UPDATE); a herb or ore vein shows "Herbalism" / "Mining" there, in
-- red when your skill is too low.
---------------------------------------------------------------------------
local hover
local hoverName
local hoverCheck = 0

local function IsRedColor(c)
  return c
    and type(c.r) == "number" and not issecret(c.r)
    and type(c.g) == "number" and not issecret(c.g)
    and type(c.b) == "number" and not issecret(c.b)
    and c.r > 0.9 and c.g < 0.35 and c.b < 0.35
end

-- The kind of object a world cursor tooltip shows, whether you can't use it yet, and its name.
function W.HoverKind(lines)
  local name = lines and lines[1] and lines[1].leftText
  if type(name) ~= "string" or issecret(name) then return nil end
  if QuestObjective(name) or TooltipQuest(lines) then return "quest", false, name end
  for i = 2, #lines do
    local text = lines[i].leftText
    if type(text) == "string" and not issecret(text) then
      local lower = text:lower()
      local k = lower:find("herbalism", 1, true) and "herb" or lower:find("mining", 1, true) and "ore"
      if k then
        local red = IsRedColor(lines[i].leftColor)
        return k, red and true or false, name
      end
    end
  end
  local nodeKind = W.Kind(name)
  if nodeKind == "chest" then
    for i = 2, #lines do
      local text = lines[i].leftText
      if type(text) == "string" and not issecret(text) and IsRedColor(lines[i].leftColor) then
        local lower = text:lower()
        if lower:find("locked", 1, true) or lower:find("requires", 1, true) then
          return nodeKind, true, name
        end
      end
    end
  end
  return nodeKind, false, name
end

local function WorldCursorLines()
  if not (C_TooltipInfo and C_TooltipInfo.GetWorldCursor) then return nil end
  local ok, data = pcall(C_TooltipInfo.GetWorldCursor)
  if not ok or type(data) ~= "table" or type(data.lines) ~= "table" or not data.lines[1] then return nil end
  if Enum and Enum.TooltipDataType and data.type == Enum.TooltipDataType.Unit then return nil end
  SurfaceTooltip(data)
  return data.lines
end

-- Is the mouse over the object the crystal is on? Several objects can share a name (every Scarlet Dart
-- Tuber), so the name alone can't tell: the cursor must also be on the crystal's spot on screen.
local OVER_LIT = 80   -- px (UI scale); how close to the lit object the cursor counts as on it
local function OverLit(name)
  if not (glow and glow:IsShown() and name and not issecret(name)) then return false end
  local curName = UnitName(UNIT)
  if issecret(curName) or curName ~= name then return false end
  local ok, x, y = pcall(glow.GetCenter, glow)
  if not ok or issecret(x) or issecret(y) or not x or not y then return false end
  local ui = UIParent:GetEffectiveScale()
  local r = glow:GetEffectiveScale() / ui
  local cx, cy = GetCursorPosition()
  local dx, dy = cx / ui - x * r, cy / ui - y * r
  return dx * dx + dy * dy <= OVER_LIT * OVER_LIT
end

local function HideHover()
  hoverName = nil
  if hover then
    hover.spin:Stop()
    hover:Hide()
  end
end

local function BuildHover()
  hover = CreateFrame("Frame", "ArsenalForeverWorldHover", UIParent)
  hover:SetSize(64, 64)
  hover:SetFrameStrata("HIGH")
  hover:SetAlpha(HOVER_STYLES.blue.alpha)
  hover.ring = Layer(hover, GLOW, "ARTWORK", 0, 64, 64)
  hover.ring:SetPoint("CENTER")
  hover.star = Layer(hover, STAR, "OVERLAY", 0, 46, 46)
  hover.star:SetPoint("CENTER")
  hover.spin = hover.star:CreateAnimationGroup()
  hover.spin:SetLooping("REPEAT")
  local turn = hover.spin:CreateAnimation("Rotation")
  turn:SetDegrees(-360)
  turn:SetDuration(4)
  hover:Hide()
  -- Follows the cursor; every quarter second makes sure the mouse is still on that object.
  local lastX, lastY
  hover:SetScript("OnUpdate", function(self, elapsed)
    local x, y = GetCursorPosition()
    if x ~= lastX or y ~= lastY then
      lastX, lastY = x, y
      local s = UIParent:GetEffectiveScale()
      self:ClearAllPoints()
      self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    end
    hoverCheck = hoverCheck + elapsed
    if hoverCheck >= 0.25 then
      hoverCheck = 0
      local lines = WorldCursorLines()
      local line1 = lines and lines[1] and lines[1].leftText
      if not line1 or issecret(line1) or line1 ~= hoverName or OverLit(hoverName) then HideHover() end
    end
  end)
end

W.HideHover = HideHover

local function HoverStyle(hoverKind, hoverBlocked)
  if not Trained(hoverKind) then return HOVER_STYLES.black end
  if hoverBlocked then return HOVER_STYLES.red end
  return HOVER_STYLES.blue
end

function W:Hover()
  if not (ns.db and ns.db.world) or InCombatLockdown() then return HideHover() end
  local lines = WorldCursorLines()
  local line1 = lines and lines[1] and lines[1].leftText
  if line1 and not issecret(line1) and hoverName and line1 == hoverName and hover and hover:IsShown() then return end
  local hoverKind, hoverBlocked, name = W.HoverKind(lines)
  -- Nothing useful, or the mouse is on the object the crystal is already on.
  if not hoverKind or OverLit(name) then return HideHover() end
  if not hover then BuildHover() end
  local style = HoverStyle(hoverKind, hoverBlocked)
  hover:SetAlpha(style.alpha)
  hover.ring:SetBlendMode(style.ringBlend)
  Tint(hover.ring, style.ring, style.ringAlpha)
  Tint(hover.star, style.star, style.starAlpha)
  hoverName, hoverCheck = name, 0
  hover:Show()
  if not hover.spin:IsPlaying() then hover.spin:Play() end
end

function W.RefreshHover()
  if hover and hover:IsShown() then
    hoverName = nil
    W:Hover()
  end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local WORLD_EVENTS = { "PLAYER_SOFT_INTERACT_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "LOOT_READY",
  "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
  "WORLD_CURSOR_TOOLTIP_UPDATE", "SKILL_LINES_CHANGED", "PLAYER_STARTED_MOVING" }
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "PLAYER_LOGOUT")
local worldEventsState = "off"
SyncWorldEvents = function(want, needCombatEnd)
  local state = want and "on" or (needCombatEnd and "combat" or "off")
  if state == worldEventsState then return end
  worldEventsState = state
  events:UnregisterAllEvents()
  pcall(events.RegisterEvent, events, "PLAYER_LOGOUT")
  if want then
    for _, ev in ipairs(WORLD_EVENTS) do
      pcall(events.RegisterEvent, events, ev)
    end
  elseif needCombatEnd then
    pcall(events.RegisterEvent, events, "PLAYER_REGEN_ENABLED")
  end
end
-- The quest log changes in bursts (looting, every objective tick): one look after the burst.
local questLookSoon = false
local function QuestLook()
  questLookSoon = false
  if plate or SafeUnitBool(UnitIsGameObject) then W:Evaluate() end
end

local function HasLootSource(guid, ...)
  for j = 1, select("#", ...), 2 do
    local s = select(j, ...)
    if not issecret(s) and s == guid then return true end
  end
  return false
end

events:SetScript("OnEvent", function(_, event, unit)
  if event == "PLAYER_LOGOUT" then
    if ns.db then W:Restore() end
  elseif event == "WORLD_CURSOR_TOOLTIP_UPDATE" then
    W:Hover()
  elseif event == "LOOT_READY" then
    local guid = heldGUID or litGUID
    local count = GetNumLootItems and GetNumLootItems()
    if guid and GetLootSourceInfo and not issecret(count) and type(count) == "number" then
      for i = 1, count do
        if HasLootSource(guid, GetLootSourceInfo(i)) then
          lootedGUID = guid
          if holdUntil then Fade("object was looted") end
          return
        end
      end
    end
  elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
    objectivesDirty = true
    missedName = nil
    if not questLookSoon then
      questLookSoon = true
      C_Timer.After(0.5, QuestLook)
    end
  elseif event == "NAME_PLATE_UNIT_ADDED" then
    -- Every unit's nameplate comes here: only the one the glow waits for matters, and the held one:
    -- given to something else, it would carry the crystal away.
    local reused = holdUntil and heldPlate and C_NamePlate.GetNamePlateForUnit(unit) == heldPlate
    if waitingPlate or reused then W:Evaluate() end
    if reused and holdUntil then Release("its nameplate went to something else") end
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    if plate and C_NamePlate.GetNamePlateForUnit(unit) == plate then Hold("its nameplate went away") end
  elseif event == "PLAYER_STARTED_MOVING" then
    if holdUntil then Release("you moved") end
  elseif event == "SKILL_LINES_CHANGED" then
    W:Repaint()
  elseif event == "PLAYER_REGEN_ENABLED" and pending then
    W:Apply()
  else
    if event == "PLAYER_REGEN_DISABLED" then HideHover() end
    W:Evaluate()
  end
end)

---------------------------------------------------------------------------
-- /af worlddebug
---------------------------------------------------------------------------
local function Show(v)
  if issecret(v) then return "secret" end
  return tostring(v)
end

function W:Debug()
  trace = not trace
  ns.Print("world: " .. (ns.db.world and "on" or "off") .. (pending and " (waiting for combat to end)" or "")
    .. ((glow and not glow.crystal) and "; the game can't draw the crystal here" or "")
    .. "; sound " .. (ns.db.worldSound and "on" or "off") .. "; live trace " .. (trace and "on (type /af worlddebug again to stop)" or "off"))
  local values = {}
  for name in pairs(WANT) do values[#values + 1] = name .. "=" .. Show(GetCVar(name)) end
  table.sort(values)
  print("  " .. table.concat(values, ", "))
  local lines = WorldCursorLines()
  if lines then
    local hk, hb, hn = W.HoverKind(lines)
    print("  mouse over: " .. Show(hn) .. ", kind: " .. Show(hk)
      .. ((hk and not Trained(hk)) and " (not trained)" or hb and " (can't use yet)" or "")
      .. ", marked: " .. Show(hover and hover:IsShown()))
  end
  if not SafeUnitBool(UnitIsGameObject) then
    print("  no object picked right now.")
    return
  end
  local name = UnitName(UNIT)
  local cursor = CursorName()
  local questRelated = UnitIsQuestRelated()
  local objective = type(name) == "string" and not issecret(name) and (QuestObjective(name) or UnitQuestObjective(name)) or nil
  print("  object: " .. Show(name) .. ", cursor: " .. Show(cursor) .. ", questRelated: " .. Show(questRelated) .. ", objective: " .. Show(objective))
  local k, b = W.Kind(name, cursor, questRelated or objective)
  print("  kind: " .. Show(k) .. (b and " (can't use yet)" or "") .. ", nameplate: "
    .. Show(C_NamePlate and C_NamePlate.GetNamePlateForUnit(UNIT) ~= nil)
    .. ", in reach: " .. Show(SafeUnitBool(UnitIsInInteractRange))
    .. ", lit: " .. Show(glow and glow:IsShown()) .. (holdUntil and " (held)" or ""))
  print("  range checks run: " .. polls .. ", checking now: " .. Show(driver and driver:IsVisible())
    .. ", shown as: " .. (inRange == nil and "-" or inRange and "in reach" or "out of reach"))
end
