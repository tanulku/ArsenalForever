-- ArsenalForever - Out-of-Combat Aggro Proximity Warning
-- Standalone, modular warning overlay for WoW Forever (Interface: 16001).
-- Supports five selectable styles:
--   "vignette" - Blizzard's native LowHealth screen-edge glow (amber near, pulsing red inside)
--   "frame"    - Clean 4-edge gradient fade
--   "bar"      - Movable segmented triangle meter (5 blocks light up green -> yellow -> red)
--   "both"     - Native Vignette + Proximity Bar together
--   "framebar" - Soft Frame + Proximity Bar together
-- Evaluates your current target (smooth yard estimate from Display.lua when available)
-- and visible hostile out-of-combat nameplates (level-scaled bracket checks via Items.lua).
-- Zero global leaks, strict issecretvalue safety, and 0% CPU when disabled, in combat,
-- dead/ghost, on a taxi, or with no hostile units to watch.

local _, ns = ...

local AG = {}
ns.Aggro = AG

AG.STYLES = {
  { key = "vignette", label = "Vignette" },
  { key = "frame",    label = "Soft Frame" },
  { key = "bar",      label = "Proximity Bar" },
  { key = "both",     label = "Vignette + Bar" },
  { key = "framebar", label = "Soft Frame + Bar" },
}

local STYLE_VALID = {}
for _, s in ipairs(AG.STYLES) do STYLE_VALID[s.key] = true end

local issecret = issecretvalue or function() return false end

local function Readable(v)
  return not issecret(v) and v ~= nil
end

local function Clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function Bool(v)
  if not Readable(v) then return nil end
  if v == true or v == 1 then return true end
  if v == false or v == 0 then return false end
  return nil
end

local function ActiveStyle()
  local k = ns.db and ns.db.aggroStyle
  if type(k) == "string" and STYLE_VALID[k] then return k end
  return "vignette"
end

local function UsesVignette(style)
  return style == "vignette" or style == "both"
end

local function UsesSoftFrame(style)
  return style == "frame" or style == "framebar"
end

local function UsesBar(style)
  return style == "bar" or style == "both" or style == "framebar"
end

---------------------------------------------------------------------------
-- Constants & standard Classic/Forever aggro radius formula
---------------------------------------------------------------------------
local SCAN_INTERVAL = 0.20      -- s; 5 Hz scan while active out of combat
local CAUTION_BUFFER = 5        -- yd; amber warning begins this far outside pull radius
local BAR_APPROACH_BUFFER = 10  -- yd; proximity bar begins filling this far outside pull radius
local MAX_RANGE_STEP = 50       -- yd; covers max 45 yd cap + buffer
local STEALTH_FACTOR = 0.45     -- conservative stealth radius reduction factor

local MEDIA = "Interface\\AddOns\\ArsenalForever\\Media\\"
local FONT = MEDIA .. "fonts\\ExpresswayFree.ttf"
local DEFAULT_FONT = "Fonts\\FRIZQT__.TTF"
local VIGNETTE_TEX = "Interface\\FullScreenTextures\\LowHealth"
local WHITE = "Interface\\Buttons\\WHITE8x8"

-- Segmented triangle (wedge) proximity meter: separate blocks with gaps, rising
-- from a thin left tip to a tall right end; unlit blocks are soft grey.
local SEGMENTS = 5         -- blocks: green, lime, yellow, orange, red (3 also works)
local SEG_W = 36           -- px per block
local SEG_GAP = 4          -- px gap between blocks
local BAR_W = SEGMENTS * SEG_W + (SEGMENTS - 1) * SEG_GAP -- 196 px
local BAR_H_MAX = 24       -- px height at the right end
local SEG_TEX = MEDIA .. "aggro-seg%d.tga" -- baked rounded, anti-aliased blocks (top: fill, bottom: rim)
local SEG_PAD = 2          -- px padding baked around each block in SEG_TEX
local BAR_OUTLINE = 1      -- px faint dark edge so blocks read on bright ground
local BAR_TEXT_H = 13      -- px row for mob name + yards above the wedge
local BAR_DEFAULT_Y = -124 -- just above CastBar (-170)
local UNLIT = { 0.80, 0.80, 0.80, 0.42 } -- light grey, translucent

-- Block colours along the wedge: green (far) -> yellow (caution) -> red (pull).
local RAMP_GREEN  = { 0.20, 0.80, 0.20 }
local RAMP_YELLOW = { 1.00, 0.84, 0.10 }
local RAMP_RED    = { 0.95, 0.14, 0.10 }

local function RampColor(t)
  local a, b, f
  if t <= 0.5 then
    a, b, f = RAMP_GREEN, RAMP_YELLOW, t / 0.5
  else
    a, b, f = RAMP_YELLOW, RAMP_RED, (t - 0.5) / 0.5
  end
  return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f
end

local INTERACT = { [3] = 8, [4] = 28 }
local INTERACT_RACE = {
  Tauren = { [3] = 6, [4] = 25 },
  Scourge = { [3] = 7, [4] = 27 },
}

local function PlayerLevel()
  if UnitLevel then
    local ok, lv = pcall(UnitLevel, "player")
    if ok and Readable(lv) and type(lv) == "number" and lv > 0 then
      return lv
    end
  end
  return 60
end

local function IsPlayerStealthed()
  if not IsStealthed then return false end
  local ok, st = pcall(IsStealthed)
  return (ok and Readable(st) and st == true) and true or false
end

local unitCache = {}
local unitCacheCount = 0
local unitGuidByToken = {}
local UNIT_CACHE_MAX = 250
local inPvPInstance = false

local function ClearUnitCache()
  wipe(unitCache)
  wipe(unitGuidByToken)
  unitCacheCount = 0
end

local function RefreshInstanceState()
  if not IsInInstance then
    inPvPInstance = false
    return
  end
  local ok, _, instType = pcall(IsInInstance)
  inPvPInstance = (ok and Readable(instType) and (instType == "pvp" or instType == "arena")) and true or false
end

local function GetUnitCache(unit)
  if not UnitGUID then return nil end
  local ok, guid = pcall(UnitGUID, unit)
  if not (ok and Readable(guid) and type(guid) == "string") then return nil end
  local prevGuid = unitGuidByToken[unit]
  if prevGuid and prevGuid ~= guid then
    unitGuidByToken[unit] = guid
  elseif not prevGuid then
    unitGuidByToken[unit] = guid
  end
  local c = unitCache[guid]
  if not c then
    if unitCacheCount >= UNIT_CACHE_MAX then
      wipe(unitCache)
      unitCacheCount = 0
    end
    c = {}
    unitCache[guid] = c
    unitCacheCount = unitCacheCount + 1
  end
  return c
end

local function EstimatedAggroRadius(unit, pLevel, pStealth)
  local c = GetUnitCache(unit)
  local mobLevel = c and c.level or nil
  if mobLevel == nil then
    if not UnitLevel then return nil end
    local ok, lv = pcall(UnitLevel, unit)
    if not (ok and Readable(lv) and type(lv) == "number") then
      return nil
    end
    mobLevel = lv
    if c then c.level = lv end
  end
  local radius
  if mobLevel < 0 then
    -- Skull (??) mobs are 10+ levels above you; WoW returns -1 so cap conservatively at 45 yd.
    radius = 45
  else
    radius = Clamp(20 + (mobLevel - (pLevel or PlayerLevel())), 5, 45)
  end
  local stealthed = pStealth
  if stealthed == nil then stealthed = IsPlayerStealthed() end
  if stealthed then
    radius = math.max(5, radius * STEALTH_FACTOR)
  end
  return radius
end

---------------------------------------------------------------------------
-- Range step builder (reuses ns.HARM_ITEMS from Items.lua)
---------------------------------------------------------------------------
local steps = {}
local requested = {}
local stepsDirty = true
local lastSecret = false

local function PickItems(ids)
  local out
  for i = 2, #ids do
    local id = ids[i]
    if C_Item and C_Item.IsItemDataCachedByID then
      local ok, cached = pcall(C_Item.IsItemDataCachedByID, id)
      if ok and Readable(cached) and cached then
        if not out then out = {} end
        out[#out + 1] = id
      elseif not requested[id] then
        requested[id] = true
        if C_Item.RequestLoadItemDataByID then
          pcall(C_Item.RequestLoadItemDataByID, id)
        end
      end
    end
  end
  return out
end

local function GetOrCreateStep(map, range)
  local s = map[range]
  if not s then
    s = { range = range }
    map[range] = s
    steps[#steps + 1] = s
  end
  return s
end

local function BuildSteps()
  wipe(steps)
  local byRange = {}
  if ns.HARM_ITEMS then
    for _, ids in ipairs(ns.HARM_ITEMS) do
      local r = ids[1]
      if type(r) == "number" and r <= MAX_RANGE_STEP then
        local items = PickItems(ids)
        if items then
          GetOrCreateStep(byRange, r).items = items
        end
      end
    end
  end
  local race
  if UnitRace then
    local ok, _, r = pcall(UnitRace, "player")
    if ok and Readable(r) and type(r) == "string" then race = r end
  end
  local interactMap = (race and INTERACT_RACE[race]) or INTERACT
  for idx, r in pairs(interactMap) do
    if r <= MAX_RANGE_STEP then
      GetOrCreateStep(byRange, r).interact = idx
    end
  end
  table.sort(steps, function(a, b) return a.range < b.range end)
  stepsDirty = false
end

local scanNilSteps = {}

local function CheckStep(step, unit)
  local items = step.items
  if items and not scanNilSteps[step] and C_Item and C_Item.IsItemInRange then
    local sawSecret, sawErr = false, false
    for i = 1, #items do
      local id = items[i]
      local ok, raw = pcall(C_Item.IsItemInRange, id, unit)
      if not ok then
        sawErr = true
        break
      end
      if issecret(raw) then
        sawSecret = true
        lastSecret = true
        return "secret"
      end
      local v = Bool(raw)
      if v ~= nil then
        if i > 1 then items[1], items[i] = id, items[1] end
        return v
      end
    end
    if not sawSecret and not sawErr then
      scanNilSteps[step] = true
    end
  end
  if step.interact and CheckInteractDistance then
    local ok, raw = pcall(CheckInteractDistance, unit, step.interact)
    if ok then
      if issecret(raw) then
        lastSecret = true
        return "secret"
      end
      return Bool(raw)
    end
  end
  return nil
end

---------------------------------------------------------------------------
-- Unit eligibility & threshold-first evaluation
---------------------------------------------------------------------------
local function InCombatNow()
  if InCombatLockdown and InCombatLockdown() then return true end
  if UnitAffectingCombat then
    local ok, c = pcall(UnitAffectingCombat, "player")
    if ok and Readable(c) and c == true then return true end
  end
  return false
end

local function IsBlockedPlayerState()
  if inPvPInstance then return true end
  if InCombatNow() then return true end
  if UnitIsDeadOrGhost then
    local ok, dead = pcall(UnitIsDeadOrGhost, "player")
    if ok and Readable(dead) and dead == true then return true end
  end
  if UnitOnTaxi then
    local ok, taxi = pcall(UnitOnTaxi, "player")
    if ok and Readable(taxi) and taxi == true then return true end
  end
  return false
end

local function IsAggroCandidate(unit)
  if not unit then return false end
  local okEx, exists = pcall(UnitExists, unit)
  if not (okEx and Readable(exists) and exists == true) then return false end

  if UnitIsUnit then
    local okSelf, same = pcall(UnitIsUnit, unit, "player")
    if okSelf and Readable(same) and same == true then return false end
  end

  local c = GetUnitCache(unit)
  local isPlayer = c and c.isPlayer
  if isPlayer == nil then
    if UnitIsPlayer then
      local okPl, rawPl = pcall(UnitIsPlayer, unit)
      if not (okPl and Readable(rawPl)) then return false end
      isPlayer = (rawPl == true)
      if c then c.isPlayer = isPlayer end
    end
  end
  if isPlayer == true then return false end

  local pc = c and c.pc
  if pc == nil then
    if UnitPlayerControlled then
      local okPc, rawPc = pcall(UnitPlayerControlled, unit)
      if okPc and Readable(rawPc) then
        pc = (rawPc == true)
        if c then c.pc = pc end
      end
    end
  end
  if pc == true then return false end

  if UnitCanAttack then
    local okAtk, canAtk = pcall(UnitCanAttack, "player", unit)
    if not (okAtk and Readable(canAtk) and canAtk == true) then return false end
  else
    return false
  end

  if UnitIsDeadOrGhost then
    local okDead, dead = pcall(UnitIsDeadOrGhost, unit)
    if okDead and Readable(dead) and dead == true then return false end
  end

  if UnitAffectingCombat then
    local okC, inC = pcall(UnitAffectingCombat, unit)
    if okC and Readable(inC) and inC == true then return false end
  end

  if UnitReaction then
    local okRx, rx = pcall(UnitReaction, "player", unit)
    -- 1 = Hated, 2 = Hostile; skip 3 (Unfriendly) and 4+ (Neutral/Friendly).
    if not (okRx and Readable(rx) and type(rx) == "number" and rx <= 2) then
      return false
    end
  else
    return false
  end

  return true
end

local function ApproachFill(dist, radius, lvl, wantApproach)
  if lvl == 2 then return 1.0 end
  if wantApproach and dist and dist < radius + BAR_APPROACH_BUFFER then
    return Clamp(1 - (dist - radius) / BAR_APPROACH_BUFFER, 0.08, 0.99)
  end
  return 0
end

-- Returns level (0=safe, 1=caution, 2=danger), radius, dist, mode, exactDist, fill (0..1).
local function EvaluateUnit(unit, useDisplayEst, wantApproach, pLevel, pStealth)
  local radius = EstimatedAggroRadius(unit, pLevel, pStealth)
  if not radius then return 0, nil, nil, "no-level", false, 0 end
  local cautionR = radius + CAUTION_BUFFER
  local outerTarget = wantApproach and math.min(MAX_RANGE_STEP, radius + BAR_APPROACH_BUFFER) or cautionR

  -- Path A: reuse smooth yard estimate from Display.lua for the current target.
  if useDisplayEst and ns.Display and ns.Display.GetTargetDistance then
    local dist, isPlus = ns.Display:GetTargetDistance()
    if Readable(dist) and type(dist) == "number" and not isPlus then
      local lvl = 0
      if dist <= radius then
        lvl = 2
      elseif dist <= cautionR then
        lvl = 1
      end
      return lvl, radius, dist, "target-est", true, ApproachFill(dist, radius, lvl, wantApproach)
    end
  end

  -- Path B: threshold-first bracket checks for nameplates (or target fallback).
  if stepsDirty or #steps == 0 then BuildSteps() end
  local n = #steps
  if n == 0 then return 0, radius, nil, "no-steps", false, 0 end

  local startIdx
  for i = 1, n do
    if steps[i].range >= outerTarget then
      startIdx = i
      break
    end
  end

  if startIdx then
    local outerAns, outerRange
    for i = startIdx, n do
      local ans = CheckStep(steps[i], unit)
      if ans == "secret" then
        return 0, radius, nil, "secret", false, 0
      elseif ans ~= nil then
        outerAns = ans
        outerRange = steps[i].range
        startIdx = i
        break
      end
    end

    if outerAns == false then
      -- Fast exit: mob is beyond the outer approach/caution step.
      return 0, radius, outerRange, "bracket-out", false, 0
    elseif outerAns == true then
      local lo, hi = 0, outerRange
      for i = startIdx - 1, 1, -1 do
        local r = steps[i].range
        local ans = CheckStep(steps[i], unit)
        if ans == "secret" then
          break
        elseif ans == true then
          hi = r
          if hi <= radius then
            return 2, radius, hi, "bracket", false, 1.0
          end
        elseif ans == false then
          lo = r
          break
        end
      end

      local mid = (lo + hi) * 0.5
      local lvl = 0
      if hi <= radius then
        lvl = 2
      elseif hi - lo <= 10 and mid <= radius then
        lvl = 2
      elseif hi <= cautionR then
        lvl = 1
      elseif hi - lo <= 10 and mid <= cautionR then
        lvl = 1
      end
      local effDist = (hi <= radius) and hi or ((hi - lo <= 10) and mid or hi)
      return lvl, radius, effDist, "bracket", false, ApproachFill(effDist, radius, lvl, wantApproach)
    end
  end

  -- Fallback when no step >= outerTarget gave a boolean answer (e.g., cautionR=50 yd with items up to 40 yd).
  for i = n, 1, -1 do
    local r = steps[i].range
    if r < outerTarget then
      local ans = CheckStep(steps[i], unit)
      if ans == "secret" then
        return 0, radius, nil, "secret", false, 0
      elseif ans == true then
        local lvl = 0
        if r <= radius then
          lvl = 2
        elseif r <= cautionR then
          lvl = 1
        end
        return lvl, radius, r, "bracket-fb", false, ApproachFill(r, radius, lvl, wantApproach)
      elseif ans == false then
        return 0, radius, r, "bracket-fb", false, 0
      end
    end
  end

  return 0, radius, nil, "no-answer", false, 0
end

---------------------------------------------------------------------------
-- Renderer 1: Native LowHealth screen-edge vignette
---------------------------------------------------------------------------
local vignette = CreateFrame("Frame", "ArsenalForeverAggroVignette", UIParent)
vignette:SetAllPoints(UIParent)
vignette:SetFrameStrata("LOW")
vignette:SetFrameLevel(0)
vignette:EnableMouse(false)
vignette:Hide()

local dangerTex = vignette:CreateTexture(nil, "BACKGROUND")
dangerTex:SetTexture(VIGNETTE_TEX)
dangerTex:SetAllPoints(true)
dangerTex:SetBlendMode("ADD")
dangerTex:SetVertexColor(1.0, 0.16, 0.12)
dangerTex:SetAlpha(0)

-- Two stacked desaturated additive layers compensate for red-channel luminance loss
-- so Caution renders as a vivid warm amber glow with the exact native silhouette.
local cautionTex1 = vignette:CreateTexture(nil, "BACKGROUND")
cautionTex1:SetTexture(VIGNETTE_TEX)
cautionTex1:SetAllPoints(true)
cautionTex1:SetBlendMode("ADD")
pcall(cautionTex1.SetDesaturated, cautionTex1, true)
cautionTex1:SetVertexColor(1.0, 0.68, 0.10)
cautionTex1:SetAlpha(0)

local cautionTex2 = vignette:CreateTexture(nil, "BACKGROUND")
cautionTex2:SetTexture(VIGNETTE_TEX)
cautionTex2:SetAllPoints(true)
cautionTex2:SetBlendMode("ADD")
pcall(cautionTex2.SetDesaturated, cautionTex2, true)
cautionTex2:SetVertexColor(1.0, 0.68, 0.10)
cautionTex2:SetAlpha(0)

---------------------------------------------------------------------------
-- Renderer 2: Clean 4-edge gradient Soft Frame
---------------------------------------------------------------------------
local softFrame = CreateFrame("Frame", "ArsenalForeverAggroSoftFrame", UIParent)
softFrame:SetAllPoints(UIParent)
softFrame:SetFrameStrata("LOW")
softFrame:SetFrameLevel(0)
softFrame:EnableMouse(false)
softFrame:SetAlpha(0)
softFrame:Hide()

local function MakeEdgeTex(point1, point2, w, h)
  local t = softFrame:CreateTexture(nil, "BACKGROUND")
  t:SetTexture(WHITE)
  t:SetBlendMode("ADD")
  t:SetPoint(point1)
  t:SetPoint(point2)
  if w then t:SetWidth(w) end
  if h then t:SetHeight(h) end
  return t
end

local SOFT_EDGE_H = 30 -- px depth of top/bottom fade (was 84, then 42)
local SOFT_EDGE_W = 34 -- px depth of left/right fade (was 96, then 48)
-- Edges stop short of the corners so the additive strips never overlap (that
-- overlap showed as brighter squares). Each corner gets a baked fade
-- (Media/aggro-corner.tga, alpha = 1 - u*v) that blends seamlessly into both
-- neighbouring edges.
local softTop = MakeEdgeTex("TOPLEFT", "TOPRIGHT", nil, SOFT_EDGE_H)
softTop:SetPoint("TOPLEFT", SOFT_EDGE_W, 0)
softTop:SetPoint("TOPRIGHT", -SOFT_EDGE_W, 0)
local softBottom = MakeEdgeTex("BOTTOMLEFT", "BOTTOMRIGHT", nil, SOFT_EDGE_H)
softBottom:SetPoint("BOTTOMLEFT", SOFT_EDGE_W, 0)
softBottom:SetPoint("BOTTOMRIGHT", -SOFT_EDGE_W, 0)
local softLeft = MakeEdgeTex("TOPLEFT", "BOTTOMLEFT", SOFT_EDGE_W, nil)
softLeft:SetPoint("TOPLEFT", 0, -SOFT_EDGE_H)
softLeft:SetPoint("BOTTOMLEFT", 0, SOFT_EDGE_H)
local softRight = MakeEdgeTex("TOPRIGHT", "BOTTOMRIGHT", SOFT_EDGE_W, nil)
softRight:SetPoint("TOPRIGHT", 0, -SOFT_EDGE_H)
softRight:SetPoint("BOTTOMRIGHT", 0, SOFT_EDGE_H)

local CORNER_TEX = MEDIA .. "aggro-corner.tga"
local function MakeCornerTex(point, l, r, t, b)
  local c = softFrame:CreateTexture(nil, "BACKGROUND")
  c:SetTexture(CORNER_TEX, "CLAMP", "CLAMP", "TRILINEAR")
  c:SetBlendMode("ADD")
  c:SetTexCoord(l, r, t, b)
  c:SetPoint(point)
  c:SetSize(SOFT_EDGE_W, SOFT_EDGE_H)
  return c
end
local softCorners = {
  MakeCornerTex("TOPLEFT", 0, 1, 0, 1),
  MakeCornerTex("TOPRIGHT", 1, 0, 0, 1),
  MakeCornerTex("BOTTOMLEFT", 0, 1, 1, 0),
  MakeCornerTex("BOTTOMRIGHT", 1, 0, 1, 0),
}

local SOFT_COLORS = CreateColor and {
  amber = { solid = CreateColor(1.0, 0.65, 0.08, 1), clear = CreateColor(1.0, 0.65, 0.08, 0) },
  red   = { solid = CreateColor(1.0, 0.14, 0.10, 1), clear = CreateColor(1.0, 0.14, 0.10, 0) },
} or nil
local lastSoftMode

local function PaintSoftFrame(mode)
  if mode == lastSoftMode then return end
  local pal = SOFT_COLORS and SOFT_COLORS[mode]
  if not pal then return end
  lastSoftMode = mode
  pcall(softTop.SetGradient, softTop, "VERTICAL", pal.clear, pal.solid)
  pcall(softBottom.SetGradient, softBottom, "VERTICAL", pal.solid, pal.clear)
  pcall(softLeft.SetGradient, softLeft, "HORIZONTAL", pal.solid, pal.clear)
  pcall(softRight.SetGradient, softRight, "HORIZONTAL", pal.clear, pal.solid)
  local c = pal.solid
  for _, t in ipairs(softCorners) do
    t:SetVertexColor(c.r, c.g, c.b, 1)
  end
end

---------------------------------------------------------------------------
-- Renderer 3: Movable segmented wedge Proximity Bar
---------------------------------------------------------------------------
local barHolder = CreateFrame("Frame", "ArsenalForeverAggroBar", UIParent)
barHolder:SetSize(BAR_W + 2 * BAR_OUTLINE, BAR_TEXT_H + 2 + BAR_H_MAX + 2 * BAR_OUTLINE)
barHolder:SetFrameStrata("MEDIUM")
barHolder:SetClampedToScreen(true)
barHolder:SetMovable(true)
barHolder:EnableMouse(false)
barHolder:RegisterForDrag("LeftButton")
barHolder:SetAlpha(0)
barHolder:Hide()

-- Wedge built from separate blocks. Each block is a pre-baked rounded trapezoid
-- (Media/aggro-seg1..5.tga) with anti-aliased edges and a soft dark rim, all
-- following one continuous slope so the top edge stays a clean diagonal across
-- the gaps. Blocks light up whole, left to right; the red block only lights once
-- you're inside the aggro radius.
local wedge = CreateFrame("Frame", nil, barHolder)
wedge:SetSize(BAR_W, BAR_H_MAX)
wedge:SetPoint("BOTTOMLEFT", barHolder, "BOTTOMLEFT", BAR_OUTLINE, BAR_OUTLINE)

local segments = {}
for s = 1, SEGMENTS do
  local r, g, b = RampColor((SEGMENTS > 1) and ((s - 1) / (SEGMENTS - 1)) or 1)
  local seg = { r = r, g = g, b = b, face = nil }
  local x0 = (s - 1) * (SEG_W + SEG_GAP)
  local tex = string.format(SEG_TEX, s)
  local w, h = SEG_W + 2 * SEG_PAD, BAR_H_MAX + 2 * SEG_PAD

  local rim = wedge:CreateTexture(nil, "BACKGROUND")
  rim:SetTexture(tex, "CLAMP", "CLAMP", "TRILINEAR")
  rim:SetTexCoord(0, 1, 0.5, 1)
  rim:SetVertexColor(0, 0, 0, 0.45)
  rim:SetPoint("BOTTOMLEFT", wedge, "BOTTOMLEFT", x0 - SEG_PAD, -SEG_PAD)
  rim:SetSize(w, h)

  local face = wedge:CreateTexture(nil, "ARTWORK")
  face:SetTexture(tex, "CLAMP", "CLAMP", "TRILINEAR")
  face:SetTexCoord(0, 1, 0, 0.5)
  face:SetPoint("BOTTOMLEFT", wedge, "BOTTOMLEFT", x0 - SEG_PAD, -SEG_PAD)
  face:SetSize(w, h)
  face:SetVertexColor(UNLIT[1], UNLIT[2], UNLIT[3], UNLIT[4])

  seg.face = face
  segments[s] = seg
end

local litCount = 0
local function LightSegment(s, on)
  local seg = segments[s]
  if on then
    seg.face:SetVertexColor(seg.r, seg.g, seg.b, 1)
  else
    seg.face:SetVertexColor(UNLIT[1], UNLIT[2], UNLIT[3], UNLIT[4])
  end
end

-- Fill 0..0.99 spreads over the first SEGMENTS-1 blocks (green -> orange);
-- fill 1.0 (inside the aggro radius) lights the final red block too.
local function SegmentsFor(v)
  if v >= 1 then return SEGMENTS end
  if v <= 0 then return 0 end
  return Clamp(math.ceil(v * (SEGMENTS - 1) - 1e-6), 1, SEGMENTS - 1)
end

-- Minimal StatusBar-like shim so the rest of the module keeps calling bar:SetValue().
local bar = {}
function bar:SetValue(v)
  local n = SegmentsFor(Clamp(tonumber(v) or 0, 0, 1))
  if n == litCount then return end
  if n > litCount then
    for s = litCount + 1, n do LightSegment(s, true) end
  else
    for s = n + 1, litCount do LightSegment(s, false) end
  end
  litCount = n
end

local barOverlay = CreateFrame("Frame", nil, barHolder)
barOverlay:SetPoint("TOPLEFT", barHolder, "TOPLEFT", 0, 0)
barOverlay:SetPoint("TOPRIGHT", barHolder, "TOPRIGHT", 0, 0)
barOverlay:SetHeight(BAR_TEXT_H)
barOverlay:SetFrameLevel(wedge:GetFrameLevel() + 3)

local function SetBarFont(fs, size)
  fs:SetFont(FONT, size, "OUTLINE")
  if not fs:GetFont() then fs:SetFont(DEFAULT_FONT, size, "OUTLINE") end
end

local barDist = barOverlay:CreateFontString(nil, "OVERLAY")
SetBarFont(barDist, 11)
barDist:SetPoint("RIGHT", 0, 0)
barDist:SetJustifyH("RIGHT")
barDist:SetText("")

local barName = barOverlay:CreateFontString(nil, "OVERLAY")
SetBarFont(barName, 11)
barName:SetTextColor(0.94, 0.89, 0.75)
barName:SetPoint("LEFT", 0, 0)
barName:SetPoint("RIGHT", barDist, "LEFT", -4, 0)
barName:SetJustifyH("LEFT")
barName:SetWordWrap(false)
barName:SetText("")

local dragOverlay = CreateFrame("Frame", nil, barHolder, "BackdropTemplate")
dragOverlay:SetAllPoints(barHolder)
dragOverlay:SetFrameLevel(barHolder:GetFrameLevel() + 10)
dragOverlay:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
dragOverlay:SetBackdropColor(0.1, 0.4, 0.8, 0.35)
dragOverlay:SetBackdropBorderColor(0.4, 0.7, 1, 0.9)
dragOverlay.label = dragOverlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
dragOverlay.label:SetPoint("TOP", dragOverlay, "BOTTOM", 0, -2)
dragOverlay.label:SetText("Aggro proximity bar: drag me")
dragOverlay:Hide()

-- Yards readout matches the threat tier: green approaching, yellow caution, red inside.
local TIER_TEXT = {
  [0] = RAMP_GREEN,
  [1] = RAMP_YELLOW,
  [2] = RAMP_RED,
}
local lastBarTier

local function PaintBar(tier)
  if tier == lastBarTier then return end
  lastBarTier = tier
  local c = TIER_TEXT[tier] or TIER_TEXT[0]
  barDist:SetTextColor(c[1], c[2], c[3])
end

local function PositionBar()
  local s = barHolder:GetEffectiveScale() / UIParent:GetEffectiveScale()
  if s <= 0 then s = 1 end
  local p = ns.db and ns.db.aggroBarPos
  barHolder:ClearAllPoints()
  if p then
    barHolder:SetPoint("CENTER", UIParent, "BOTTOMLEFT", p[1] / s, p[2] / s)
  else
    barHolder:SetPoint("CENTER", UIParent, "CENTER", 0, BAR_DEFAULT_Y / s)
  end
end

local unlocked, moving = false, false
local shiftFrame = CreateFrame("Frame")
local shiftEventOn = false

local function UpdateBarMouse()
  local shiftDown = IsShiftKeyDown and IsShiftKeyDown() or false
  barHolder:EnableMouse(unlocked or moving or (shiftDown and barHolder:IsShown()) or false)
end

local function SyncShiftEvent()
  local want = (unlocked or moving or barHolder:IsShown()) and true or false
  if want == shiftEventOn then return end
  shiftEventOn = want
  if want then
    pcall(shiftFrame.RegisterEvent, shiftFrame, "MODIFIER_STATE_CHANGED")
  else
    shiftFrame:UnregisterAllEvents()
  end
end

shiftFrame:SetScript("OnEvent", function()
  if not unlocked and not moving and not barHolder:IsShown() then
    SyncShiftEvent()
    return
  end
  UpdateBarMouse()
end)

barHolder:SetScript("OnDragStart", function(self)
  if not (unlocked or (IsShiftKeyDown and IsShiftKeyDown())) then return end
  moving = true
  self:StartMoving()
end)

barHolder:SetScript("OnDragStop", function(self)
  if not moving then return end
  moving = false
  self:StopMovingOrSizing()
  local x, y = self:GetCenter()
  local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
  if s <= 0 then s = 1 end
  if ns.db then
    local sx = (ns.SnapX and ns.SnapX(x * s)) or (x * s)
    ns.db.aggroBarPos = { sx, y * s }
  end
  PositionBar()
  UpdateBarMouse()
  SyncShiftEvent()
end)

barHolder:SetScript("OnHide", function(self)
  if moving then self:GetScript("OnDragStop")(self) end
  UpdateBarMouse()
  SyncShiftEvent()
end)

barHolder:SetScript("OnShow", function()
  UpdateBarMouse()
  SyncShiftEvent()
end)

---------------------------------------------------------------------------
-- State, scanning, and smooth animation loop (auto-sleeps when idle)
---------------------------------------------------------------------------
local trackedPlates = {}   -- unitToken -> true
local evFrame = CreateFrame("Frame")
local targetLevel, targetFill, targetExact = 0, 0, false
local curDanger, curCaution, curSoft = 0, 0, 0
local curBarFill, curBarAlpha = 0, 0
local testMode, testStart = 0, 0
local onUpdateActive = false

local triggerUnit, triggerName, triggerLevel, triggerRadius, triggerDist, triggerMode
-- Secret mob names (restricted nameplate units) can't be compared or concatenated,
-- but FontString:SetText may still render them. Keep the raw value + a plain flag
-- so we never boolean-test the secret itself.
local triggerNameRaw, triggerNameSecret, triggerNameSeq = nil, false, 0
local FALLBACK_NAME = "Hostile mob"

local function SafeUnitName(unit)
  if not UnitName then return "?" end
  local ok, name = pcall(UnitName, unit)
  if ok and Readable(name) and type(name) == "string" and name ~= "" then
    return name
  end
  return ok and issecret(name) and "secret" or "?"
end

-- Display variant: returns (plainName, rawSecretOrNil, isSecret).
local function DisplayUnitName(unit)
  if not UnitName then return FALLBACK_NAME, nil, false end
  local ok, name = pcall(UnitName, unit)
  if not ok then return FALLBACK_NAME, nil, false end
  if issecret(name) then return FALLBACK_NAME, name, true end
  if type(name) == "string" and name ~= "" then return name, nil, false end
  return FALLBACK_NAME, nil, false
end

local function SetBarNameText(fs, plain, raw, isSecret)
  if isSecret then
    local ok = pcall(fs.SetText, fs, raw)
    if ok then return end
  end
  fs:SetText(plain or FALLBACK_NAME)
end

local function ClearTrigger()
  triggerUnit, triggerName, triggerLevel, triggerRadius, triggerDist, triggerMode = nil, nil, 0, nil, nil, "idle"
  triggerNameRaw, triggerNameSecret = nil, false
end

local function IsEnabled()
  return (ns.db and ns.db.aggroGlow) and true or false
end

local function HasTarget()
  if not UnitExists then return false end
  local ok, ex = pcall(UnitExists, "target")
  return (ok and Readable(ex) and ex == true) and true or false
end

local lastVigDanger, lastVigCaution, lastSoftAlpha, lastBarAlpha = -1, -1, -1, -1
local lastBarName, lastBarNameSeq, lastBarDistRound, lastBarRadRound, lastBarExact

local function AlphaChanged(newVal, oldVal)
  if newVal == oldVal then return false end
  if newVal == 0 or newVal >= 0.995 then return true end
  return math.abs(newVal - oldVal) >= 0.008
end

local function SetVignetteAlphas(d, c)
  if AlphaChanged(d, lastVigDanger) then
    lastVigDanger = d
    dangerTex:SetAlpha(d)
  end
  if AlphaChanged(c, lastVigCaution) then
    lastVigCaution = c
    cautionTex1:SetAlpha(c)
    cautionTex2:SetAlpha(c)
  end
  local show = (d > 0.005 or c > 0.005)
  if vignette:IsShown() ~= show then
    vignette:SetShown(show)
  end
end

local function SetSoftAlpha(a)
  if AlphaChanged(a, lastSoftAlpha) then
    lastSoftAlpha = a
    softFrame:SetAlpha(a)
  end
  local show = a > 0.005
  if softFrame:IsShown() ~= show then
    softFrame:SetShown(show)
  end
end

local function ShowBarSample()
  lastBarName, lastBarNameSeq, lastBarDistRound, lastBarRadRound, lastBarExact = nil, nil, nil, nil, nil
  local opacity = Clamp((ns.db and tonumber(ns.db.aggroOpacity)) or 0.70, 0.20, 1.00)
  barName:SetText("Aggro proximity bar")
  barDist:SetText("23 / 20 yd")
  PaintBar(1)
  bar:SetValue(0.65)
  curBarFill = 0.65
  curBarAlpha = opacity
  if AlphaChanged(opacity, lastBarAlpha) then
    lastBarAlpha = opacity
    barHolder:SetAlpha(opacity)
  end
  if not barHolder:IsShown() then barHolder:Show() end
end

local function ClearBarNow()
  if unlocked and UsesBar(ActiveStyle()) then
    ShowBarSample()
    return
  end
  lastBarName, lastBarNameSeq, lastBarDistRound, lastBarRadRound, lastBarExact = nil, nil, nil, nil, nil
  curBarFill, curBarAlpha = 0, 0
  bar:SetValue(0)
  if lastBarAlpha ~= 0 then
    lastBarAlpha = 0
    barHolder:SetAlpha(0)
  end
  if barHolder:IsShown() then barHolder:Hide() end
end

local function ClearAllVisualsNow()
  curDanger, curCaution, curSoft = 0, 0, 0
  targetLevel, targetFill, targetExact = 0, 0, false
  ClearTrigger()
  SetVignetteAlphas(0, 0)
  SetSoftAlpha(0)
  ClearBarNow()
end

local function ScanThreats()
  if not IsEnabled() or IsBlockedPlayerState() then
    targetLevel, targetFill, targetExact = 0, 0, false
    ClearTrigger()
    return
  end

  lastSecret = false
  wipe(scanNilSteps)
  local wantApproach = UsesBar(ActiveStyle())
  local pLevel = PlayerLevel()
  local pStealth = IsPlayerStealthed()
  local bestLevel, bestFill, bestExact = 0, 0, false
  local bestUnit, bestRadius, bestDist, bestMode

  if IsAggroCandidate("target") then
    local lvl, rad, dist, mode, exact, fill = EvaluateUnit("target", true, wantApproach, pLevel, pStealth)
    if lvl > bestLevel or (lvl == bestLevel and fill > bestFill) then
      bestLevel, bestFill, bestExact = lvl, fill, exact
      bestUnit, bestRadius, bestDist, bestMode = "target", rad, dist, mode
    end
  end

  if not (bestLevel >= 2 and bestFill >= 1) then
    local hasTarget = HasTarget()
    for unit in pairs(trackedPlates) do
      local isTarget = false
      if hasTarget and UnitIsUnit then
        local ok, same = pcall(UnitIsUnit, unit, "target")
        isTarget = (ok and Readable(same) and same == true) and true or false
      end
      if not isTarget and IsAggroCandidate(unit) then
        local lvl, rad, dist, mode, exact, fill = EvaluateUnit(unit, false, wantApproach, pLevel, pStealth)
        if lvl > bestLevel or (lvl == bestLevel and fill > bestFill) then
          bestLevel, bestFill, bestExact = lvl, fill, exact
          bestUnit, bestRadius, bestDist, bestMode = unit, rad, dist, mode
          if bestLevel >= 2 and bestFill >= 1 then break end
        end
      end
    end
  end

  targetLevel = bestLevel
  targetFill = bestFill
  targetExact = bestExact
  if bestUnit and (bestLevel > 0 or bestFill > 0) then
    triggerUnit = bestUnit
    triggerName, triggerNameRaw, triggerNameSecret = DisplayUnitName(bestUnit)
    triggerNameSeq = triggerNameSeq + 1
    triggerLevel = bestLevel
    triggerRadius = bestRadius
    triggerDist = bestDist
    triggerMode = bestMode
  else
    ClearTrigger()
  end
end

local scanTicker = nil
local EnsureAnim, EnsureScanTicker

local function StopAnim()
  if onUpdateActive then
    onUpdateActive = false
    evFrame:SetScript("OnUpdate", nil)
  end
end

local function StopScanTicker()
  if scanTicker then
    scanTicker:Cancel()
    scanTicker = nil
  end
end

local function StopUpdate()
  StopScanTicker()
  StopAnim()
end

local function OnScanTick()
  if testMode > 0 then
    EnsureAnim()
    return
  end
  if not IsEnabled() or IsBlockedPlayerState() or (not HasTarget() and not next(trackedPlates)) then
    targetLevel, targetFill, targetExact = 0, 0, false
    ClearTrigger()
    StopScanTicker()
    return
  end
  ScanThreats()
  if targetLevel > 0 or targetFill > 0 or curDanger > 0 or curCaution > 0 or curSoft > 0 or curBarAlpha > 0 then
    EnsureAnim()
  end
end

local function OnUpdate(_, elapsed)
  local dt = math.min(elapsed or 0, 0.1)
  local now = GetTime()
  local style = ActiveStyle()
  local useVig = UsesVignette(style)
  local useSoft = UsesSoftFrame(style)
  local useBar = UsesBar(style)
  local opacity = Clamp((ns.db and tonumber(ns.db.aggroOpacity)) or 0.70, 0.20, 1.00)

  local desiredLevel, desiredFill = 0, 0
  local dName, dDist, dRadius, dExact = nil, nil, nil, false
  local dNameRaw, dNameSecret, dNameSeq = nil, false, 0

  if testMode > 0 then
    local t = now - testStart
    if t >= 6.0 then
      testMode = 0
      if IsEnabled() and not IsBlockedPlayerState() and (HasTarget() or next(trackedPlates)) then
        EnsureScanTicker(true)
      end
    elseif useBar then
      dName = "Timber Wolf"
      dRadius = 20
      dExact = true
      if t < 1.2 then
        local f = t / 1.2
        desiredLevel = 0
        desiredFill = 0.15 + f * 0.35
        dDist = 29 - f * 4
      elseif t < 3.0 then
        local f = (t - 1.2) / 1.8
        desiredLevel = 1
        desiredFill = 0.50 + f * 0.42
        dDist = 25 - f * 4
      else
        desiredLevel = 2
        desiredFill = 1.0
        dDist = 18
      end
    else
      if t < 2.5 then
        desiredLevel = 1
      else
        desiredLevel = 2
      end
    end
  elseif IsEnabled() then
    desiredLevel = targetLevel
    desiredFill = targetFill
    dName = triggerName
    dNameRaw, dNameSecret, dNameSeq = triggerNameRaw, triggerNameSecret, triggerNameSeq
    dDist = triggerDist
    dRadius = triggerRadius
    dExact = targetExact
  end

  -- Completely idle & invisible: skip sin(), alpha, gradient, and text calls.
  if testMode == 0 and desiredLevel == 0 and desiredFill == 0
    and curDanger == 0 and curCaution == 0 and curSoft == 0 and curBarAlpha == 0
    and not (useBar and unlocked) then
    StopAnim()
    if not IsEnabled() or IsBlockedPlayerState() or (not HasTarget() and not next(trackedPlates)) then
      StopScanTicker()
    end
    return
  end

  local pulseDanger = opacity * (0.65 + 0.35 * (0.5 + 0.5 * math.sin(now * 5.6)))
  local pulseCaution = opacity * 0.65 * (0.78 + 0.22 * (0.5 + 0.5 * math.sin(now * 2.6)))

  -- Renderer 1: Native Vignette
  local dangerGoal, cautionGoal = 0, 0
  if useVig then
    if desiredLevel == 2 then
      dangerGoal = pulseDanger
    elseif desiredLevel == 1 then
      cautionGoal = pulseCaution
    end
    local dSpeed = (dangerGoal > curDanger) and 7 or 5
    local cSpeed = (cautionGoal > curCaution) and 7 or 5
    curDanger = curDanger + (dangerGoal - curDanger) * math.min(1, dt * dSpeed)
    curCaution = curCaution + (cautionGoal - curCaution) * math.min(1, dt * cSpeed)
    if dangerGoal == 0 and curDanger < 0.005 then curDanger = 0 end
    if cautionGoal == 0 and curCaution < 0.005 then curCaution = 0 end
    SetVignetteAlphas(curDanger, curCaution)
  elseif curDanger > 0 or curCaution > 0 or vignette:IsShown() then
    curDanger, curCaution = 0, 0
    SetVignetteAlphas(0, 0)
  end

  -- Renderer 2: Soft Frame
  local softGoal = 0
  if useSoft then
    if desiredLevel == 2 then
      PaintSoftFrame("red")
      softGoal = pulseDanger
    elseif desiredLevel == 1 then
      PaintSoftFrame("amber")
      softGoal = pulseCaution
    end
    local sSpeed = (softGoal > curSoft) and 7 or 5
    curSoft = curSoft + (softGoal - curSoft) * math.min(1, dt * sSpeed)
    if softGoal == 0 and curSoft < 0.005 then curSoft = 0 end
    SetSoftAlpha(curSoft)
  elseif curSoft > 0 or softFrame:IsShown() then
    curSoft = 0
    SetSoftAlpha(0)
  end

  -- Renderer 3: Proximity Bar
  local barActive = false
  if useBar then
    if testMode == 0 and unlocked and desiredFill == 0 and desiredLevel == 0 then
      lastBarName, lastBarNameSeq, lastBarDistRound, lastBarRadRound, lastBarExact = nil, nil, nil, nil, nil
      ShowBarSample()
    else
      local barAlphaGoal = 0
      if desiredFill > 0 or desiredLevel > 0 then
        barActive = true
        if desiredLevel == 2 then
          barAlphaGoal = opacity * (0.78 + 0.22 * (0.5 + 0.5 * math.sin(now * 5.6)))
        else
          barAlphaGoal = opacity
        end
        PaintBar(desiredLevel)
        if dNameSecret then
          if dNameSeq ~= lastBarNameSeq then
            lastBarName = nil
            lastBarNameSeq = dNameSeq
            SetBarNameText(barName, dName, dNameRaw, true)
          end
        elseif dName and dName ~= lastBarName then
          lastBarName = dName
          lastBarNameSeq = nil
          SetBarNameText(barName, dName, nil, false)
        end
        if dDist and dRadius then
          local dr = math.floor(dDist + 0.5)
          local rr = math.floor(dRadius + 0.5)
          if dr ~= lastBarDistRound or rr ~= lastBarRadRound or dExact ~= lastBarExact then
            lastBarDistRound, lastBarRadRound, lastBarExact = dr, rr, dExact
            barDist:SetFormattedText(dExact and "%d / %d yd" or "~%d / %d yd", dr, rr)
          end
        elseif lastBarDistRound ~= nil then
          lastBarDistRound, lastBarRadRound, lastBarExact = nil, nil, nil
          barDist:SetText("")
        end
      end
      local fSpeed = 8
      curBarFill = curBarFill + (desiredFill - curBarFill) * math.min(1, dt * fSpeed)
      if desiredFill == 0 and curBarFill < 0.005 then curBarFill = 0 end
      local aSpeed = (barAlphaGoal > curBarAlpha) and 8 or 5
      curBarAlpha = curBarAlpha + (barAlphaGoal - curBarAlpha) * math.min(1, dt * aSpeed)
      if barAlphaGoal == 0 and curBarAlpha < 0.005 then curBarAlpha = 0 end

      bar:SetValue(curBarFill)
      if AlphaChanged(curBarAlpha, lastBarAlpha) then
        lastBarAlpha = curBarAlpha
        barHolder:SetAlpha(curBarAlpha)
      end
      local showBar = curBarAlpha > 0.005
      if barHolder:IsShown() ~= showBar then
        barHolder:SetShown(showBar)
      end
    end
  elseif curBarAlpha > 0 or barHolder:IsShown() then
    lastBarName, lastBarNameSeq, lastBarDistRound, lastBarRadRound, lastBarExact = nil, nil, nil, nil, nil
    ClearBarNow()
  end

  if testMode == 0 and curDanger == 0 and curCaution == 0 and curSoft == 0
      and (not useBar or (not barActive and (unlocked or curBarAlpha == 0))) then
    StopAnim()
    if not IsEnabled() or IsBlockedPlayerState() or (not HasTarget() and not next(trackedPlates)) then
      StopScanTicker()
    end
  end
end

EnsureAnim = function()
  if not onUpdateActive then
    onUpdateActive = true
    evFrame:SetScript("OnUpdate", OnUpdate)
  end
end

EnsureScanTicker = function(runNow)
  if testMode > 0 then
    EnsureAnim()
    return
  end
  if not IsEnabled() or IsBlockedPlayerState() or (not HasTarget() and not next(trackedPlates)) then
    StopScanTicker()
    return
  end
  if not scanTicker and C_Timer and C_Timer.NewTicker then
    scanTicker = C_Timer.NewTicker(SCAN_INTERVAL, OnScanTick)
  elseif not scanTicker then
    -- Fallback if C_Timer is unavailable.
    EnsureAnim()
  end
  if runNow then OnScanTick() end
end

local function EnsureRunning(runNow)
  EnsureScanTicker(runNow)
end

local function IsTrackablePlateUnit(unit)
  if UnitIsPlayer then
    local okPl, isPl = pcall(UnitIsPlayer, unit)
    if okPl and Readable(isPl) and isPl == true then return false end
  end
  if UnitCanAttack then
    local okAtk, atk = pcall(UnitCanAttack, "player", unit)
    if okAtk and Readable(atk) and atk == false then return false end
  end
  return true
end

local function RescanPlates()
  wipe(trackedPlates)
  if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
  local ok, plates = pcall(C_NamePlate.GetNamePlates)
  if not ok or type(plates) ~= "table" then return end
  for _, plate in ipairs(plates) do
    if plate and not (plate.IsForbidden and plate:IsForbidden()) then
      local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
      if Readable(unit) and type(unit) == "string" and IsTrackablePlateUnit(unit) then
        trackedPlates[unit] = true
      end
    end
  end
end

---------------------------------------------------------------------------
-- Events (registered strictly while ns.db.aggroGlow is true)
---------------------------------------------------------------------------
evFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
  if event == "NAME_PLATE_UNIT_ADDED" then
    if Readable(arg1) and type(arg1) == "string" and IsTrackablePlateUnit(arg1) then
      trackedPlates[arg1] = true
      if not IsBlockedPlayerState() then EnsureRunning(false) end
    end
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    if Readable(arg1) and type(arg1) == "string" then
      trackedPlates[arg1] = nil
      local guid = unitGuidByToken[arg1]
      if guid then
        unitGuidByToken[arg1] = nil
        if unitCache[guid] then
          unitCache[guid] = nil
          unitCacheCount = math.max(0, unitCacheCount - 1)
        end
      end
    end
  elseif event == "UNIT_LEVEL" then
    if Readable(arg1) and type(arg1) == "string" then
      local guid = unitGuidByToken[arg1]
      if guid and unitCache[guid] then
        unitCache[guid].level = nil
      end
    end
  elseif event == "UNIT_FACTION" then
    if Readable(arg1) and type(arg1) == "string" and arg1:sub(1, 9) == "nameplate" then
      if IsTrackablePlateUnit(arg1) then
        trackedPlates[arg1] = true
        if not IsBlockedPlayerState() then
          EnsureRunning(true)
        end
      else
        trackedPlates[arg1] = nil
      end
    end
  elseif event == "PLAYER_TARGET_CHANGED" then
    if not IsBlockedPlayerState() and HasTarget() then
      EnsureRunning(true)
    end
  elseif event == "PLAYER_REGEN_DISABLED" then
    if testMode == 0 then
      ClearAllVisualsNow()
      StopUpdate()
    end
  elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
    if not IsBlockedPlayerState() and (HasTarget() or next(trackedPlates)) then
      EnsureRunning(true)
    end
  elseif event == "PLAYER_ENTERING_WORLD" then
    ClearUnitCache()
    RefreshInstanceState()
    RescanPlates()
    if not IsBlockedPlayerState() and (HasTarget() or next(trackedPlates)) then
      EnsureRunning(true)
    elseif testMode == 0 then
      ClearAllVisualsNow()
      StopUpdate()
    end
  elseif event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
    if arg2 ~= false and requested[arg1] then
      stepsDirty = true
    end
  end
end)

local EVENTS = {
  "NAME_PLATE_UNIT_ADDED",
  "NAME_PLATE_UNIT_REMOVED",
  "UNIT_FACTION",
  "UNIT_LEVEL",
  "PLAYER_TARGET_CHANGED",
  "PLAYER_REGEN_DISABLED",
  "PLAYER_REGEN_ENABLED",
  "PLAYER_ENTERING_WORLD",
  "PLAYER_ALIVE",
  "PLAYER_UNGHOST",
  "ITEM_DATA_LOAD_RESULT",
  "GET_ITEM_INFO_RECEIVED",
}

function AG:ApplySettings()
  local style = ActiveStyle()
  barHolder:SetScale((ns.db and ns.db.scale) or 1.0)
  PositionBar()

  if not UsesVignette(style) then
    curDanger, curCaution = 0, 0
    SetVignetteAlphas(0, 0)
  end
  if not UsesSoftFrame(style) then
    curSoft = 0
    SetSoftAlpha(0)
  end
  if not UsesBar(style) then
    ClearBarNow()
  elseif unlocked and testMode == 0 and targetFill == 0 and targetLevel == 0 then
    ShowBarSample()
  end

  if IsEnabled() then
    BuildSteps()
    RefreshInstanceState()
    for _, ev in ipairs(EVENTS) do
      pcall(evFrame.RegisterEvent, evFrame, ev)
    end
    RescanPlates()
    if testMode > 0 then
      EnsureAnim()
    elseif not IsBlockedPlayerState() and (HasTarget() or next(trackedPlates)) then
      EnsureRunning(true)
    else
      ClearAllVisualsNow()
      StopUpdate()
    end
  else
    evFrame:UnregisterAllEvents()
    wipe(trackedPlates)
    ClearUnitCache()
    targetLevel, targetFill, targetExact = 0, 0, false
    ClearTrigger()
    if testMode == 0 then
      ClearAllVisualsNow()
      StopUpdate()
    end
  end
end

function AG:SetUnlocked(on)
  unlocked = on and true or false
  dragOverlay:SetShown(unlocked)
  UpdateBarMouse()
  SyncShiftEvent()
  if unlocked and UsesBar(ActiveStyle()) and testMode == 0 and targetFill == 0 and targetLevel == 0 then
    ShowBarSample()
  elseif not unlocked and testMode == 0 then
    -- Drop the "drag me" sample immediately, unless the bar is already showing a
    -- live threat (OnUpdate keeps that one). A fresh scan re-checks nearby mobs.
    local liveBar = (scanTicker ~= nil or onUpdateActive) and (targetFill > 0 or targetLevel > 0)
    if not liveBar then ClearBarNow() end
    if IsEnabled() and not IsBlockedPlayerState() and (HasTarget() or next(trackedPlates)) then
      EnsureRunning(true)
    end
  end
end

function AG:ResetPosition()
  if ns.db then ns.db.aggroBarPos = nil end
  PositionBar()
end

---------------------------------------------------------------------------
-- 6-second preview of the active style (works even while disabled)
---------------------------------------------------------------------------
function AG:Test()
  testStart = GetTime()
  testMode = 1
  EnsureAnim()
end

---------------------------------------------------------------------------
-- Diagnostics (/af aggrodebug)
---------------------------------------------------------------------------
local STATE_NAMES = { [0] = "SAFE", [1] = "CAUTION", [2] = "DANGER" }

local function ProbeUnit(unit, wantApproach)
  local okEx, ex = pcall(UnitExists, unit)
  if not (okEx and Readable(ex) and ex == true) then return end
  local cand = IsAggroCandidate(unit)
  local rx = "?"
  if UnitReaction then
    local okRx, v = pcall(UnitReaction, "player", unit)
    rx = okRx and (Readable(v) and tostring(v) or "secret") or "err"
  end
  local lv = "?"
  if UnitLevel then
    local okLv, v = pcall(UnitLevel, unit)
    lv = okLv and (Readable(v) and tostring(v) or "secret") or "err"
  end
  local rad = EstimatedAggroRadius(unit)
  local lvl, _, dist, mode, exact, fill = EvaluateUnit(unit, unit == "target", wantApproach)
  print(string.format(
    "  %s (%s): cand=%s rx=%s lv=%s rad=%s -> %s dist=%s%s fill=%.2f mode=%s",
    unit,
    SafeUnitName(unit),
    tostring(cand),
    rx,
    lv,
    rad and string.format("%.1f", rad) or "nil",
    STATE_NAMES[lvl] or tostring(lvl),
    exact and "" or "~",
    dist and string.format("%.1f", dist) or "nil",
    fill or 0,
    tostring(mode)
  ))
end

function AG:Debug()
  if stepsDirty or #steps == 0 then BuildSteps() end
  local stepList = {}
  for i = 1, #steps do stepList[i] = tostring(steps[i].range) end
  local plateCount = 0
  for _ in pairs(trackedPlates) do plateCount = plateCount + 1 end
  local opacity = Clamp((ns.db and tonumber(ns.db.aggroOpacity)) or 0.70, 0.20, 1.00)
  local style = ActiveStyle()
  local wantApproach = UsesBar(style)

  ns.Print(string.format(
    "Aggro: enabled=%s style=%s opacity=%d%% inCombat=%s stealthed=%s pLvl=%d state=%s fill=%.2f plates=%d running=%s lastSecret=%s",
    tostring(IsEnabled()),
    style,
    math.floor(opacity * 100 + 0.5),
    tostring(InCombatNow()),
    tostring(IsPlayerStealthed()),
    PlayerLevel(),
    STATE_NAMES[triggerLevel or 0] or "SAFE",
    targetFill or 0,
    plateCount,
    tostring(scanTicker ~= nil or onUpdateActive),
    tostring(lastSecret)
  ))
  print(string.format("  steps(%d): %s", #stepList, table.concat(stepList, ", ")))
  if triggerUnit then
    print(string.format(
      "  trigger: %s (%s) rad=%s dist=%s fill=%.2f mode=%s",
      tostring(triggerUnit),
      tostring(triggerName) .. (triggerNameSecret and " (secret)" or ""),
      triggerRadius and string.format("%.1f", triggerRadius) or "nil",
      triggerDist and string.format("%.1f", triggerDist) or "nil",
      targetFill or 0,
      tostring(triggerMode)
    ))
  end

  if HasTarget() then ProbeUnit("target", wantApproach) end
  local probed = 0
  for unit in pairs(trackedPlates) do
    ProbeUnit(unit, wantApproach)
    probed = probed + 1
    if probed >= 3 then break end
  end
end
