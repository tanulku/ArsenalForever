-- ArsenalForever - Target distance display
-- A whole-yard number above your character, your target's nameplate, or both, that counts up and
-- down as the distance changes.
-- Ten times a second the range checks give a bracket [lo, hi]; the estimator (Estimator.lua)
-- turns the stream of brackets, your speed, the target's speed and your position into a distance,
-- and the number glides to it every frame. Coloured from the game's own range answers: blue in
-- melee range, red in your shots' dead zone, green where your normal shots reach, gold where
-- only your longest shot (Sniper Shot) reaches, grey beyond, white when the game hides spell
-- ranges. The ready icon on its left is the first of your 10 slots (Priority.lua) whose spell
-- you can use on the target right now. Size, colours, glow, "yd", the icon and when it
-- shows follow the settings (Options.lua).

local _, ns = ...

local D = {}
ns.Display = D

local TICK = 0.1
local GLIDE = 14   -- 1/s; how fast the shown number catches up with the estimate
local GLOW_ALPHA = 0.2    -- strength of the coloured glow behind the number
local SIZE, LONG_SIZE = 24, 30   -- number size; bigger in gold so the longest-shot band pops
local LONG_GLOW, HALO_GLOW = 0.9, 0.45   -- gold only: strength of the glow and the wide outer halo
local GUESS_WIDTH = 10   -- yd; before the first crossing, a bracket this narrow shows its middle
local MEMORY_TTL = 60    -- s; how long the estimate of a target you switched away from is kept
local TRUST = 1          -- yd; how far a remembered estimate may sit outside the live bracket
local COLORS = {
  melee = { 0.30, 0.60, 1.00 },   -- blue: a melee attack reaches
  dead = { 1.00, 0.27, 0.20 },    -- red: inside your shots' minimum range
  use = { 0.30, 1.00, 0.35 },     -- green: your normal shots reach
  long = { 1.00, 0.70, 0.00 },    -- gold: only your longest shot (Sniper Shot) reaches
  far = { 0.60, 0.60, 0.60 },     -- grey: nothing reaches
  none = { 1.00, 1.00, 1.00 },    -- white: the game hides spell ranges
}

-- Where the counter sits (ns.db.attach): above you, above the target's nameplate, or both.
D.PLACES = {
  { key = "character", label = "Above you" },
  { key = "plateTop", label = "Above enemy" },
  { key = "both", label = "Both" },
}
local PLATE_GAP = 4

local DEFAULT_FONT = "Fonts\\FRIZQT__.TTF"

local issecret = issecretvalue or function() return false end
local est = ns.Estimator.new()
-- frame runs the updates and sets visibility and size; the counters drawn are its children:
-- me above you, onPlate above the target's nameplate. Both always show the same thing.
local frame, me, onPlate
local counters = {}
local long

local FONT = "Interface\\AddOns\\ArsenalForever\\Media\\fonts\\ExpresswayFree.ttf"

local function SetFace(fs, size, flags)
  fs:SetFont(FONT, size, flags)
  if not fs:GetFont() then fs:SetFont(DEFAULT_FONT, size, flags) end
end

local function ApplyFonts(c)
  SetFace(c.text, long and LONG_SIZE or SIZE, long and "THICKOUTLINE" or "OUTLINE")
  SetFace(c.unit, 14, "OUTLINE")
end
local clock, acc = 0, 0
local goal, shown, plus, noData = nil, nil, false, true
local shownColor, shownGlow

-- Recent targets' estimates by GUID, so switching back resumes the count (see Recall).
local memory = {}
local currentGUID, validating

local function TargetGUID()
  local g = UnitGUID("target")
  if g == nil or issecret(g) then return nil end
  return g
end

local function Remember()
  if currentGUID and est.b then memory[currentGUID] = { est = est, at = clock } end
end

-- The remembered estimator for a target, made safe to resume: the target may have stopped,
-- turned or moved while you looked elsewhere, so its motion and old bracket are dropped and the
-- distance is checked against the live bracket on the next tick (validating).
local function Recall(guid)
  local now = GetTime()
  for g, m in pairs(memory) do
    if now - m.at > MEMORY_TTL then memory[g] = nil end
  end
  local m = guid and memory[guid]
  if not m then return ns.Estimator.new(), false end
  memory[guid] = nil
  local e = m.est
  e.bRate, e.moving, e.guessed = 0, nil, nil
  e.px, e.vx, e.vy = nil, nil, nil
  e.lo, e.hi = nil, nil
  e.last, e.spSum, e.spT = nil, nil, nil
  return e, true
end

-- Cooldowns. The game can hide them from addons in combat; then the addon's own record is used:
-- when you last cast the spell (castAt) and how long its cooldown was when it could be read
-- (cdLen), or the spell's base cooldown. End times are cached until SPELL_UPDATE_COOLDOWN /
-- SPELLS_CHANGED / UNIT_SPELLCAST_SUCCEEDED to avoid GetSpellCooldown table allocations every tick.
local castAt, cdLen, cdEnd = {}, {}, {}
local cdEventsOk = false

-- Spell names by ID (they never change), so the cooldown check doesn't look them up every tick.
local names = {}
local function SpellName(id)
  local name = names[id]
  if name then return name end
  name = C_Spell.GetSpellName and C_Spell.GetSpellName(id)
  if name == nil or issecret(name) then
    local info = C_Spell.GetSpellInfo(id)
    name = info and info.name
  end
  if name == nil or issecret(name) then return nil end
  names[id] = name
  return name
end

-- Off cooldown? The global cooldown (1.5 s or less) doesn't count.
local function Ready(id)
  if cdEventsOk then
    local ends = cdEnd[id]
    if ends == 0 then return true end
    if ends and GetTime() < ends then return false end
  end
  local name = SpellName(id)
  local c = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(id)
  if c and c.isEnabled ~= nil and not issecret(c.isEnabled) and (c.isEnabled == false or c.isEnabled == 0) then
    return false
  end
  local start, duration = c and c.startTime, c and c.duration
  if not issecret(start) and not issecret(duration) and start ~= nil and duration ~= nil then
    if start == 0 or duration <= 1.5 then
      if cdEventsOk then cdEnd[id] = 0 end
      return true
    end
    if name then cdLen[name] = duration end
    local ends = start + duration
    if cdEventsOk then cdEnd[id] = ends end
    return ends - GetTime() <= 0
  end
  -- Hidden: work it out from your last cast of the spell and cache cdEnd so 10 Hz ticks skip API calls.
  local t = name and castAt[name]
  if not t then
    if cdEventsOk then cdEnd[id] = 0 end
    return true
  end
  local len = cdLen[name]
  if not len and GetSpellBaseCooldown then
    local ms = GetSpellBaseCooldown(id)
    if ms and not issecret(ms) and ms > 0 then
      len = ms / 1000
      if name then cdLen[name] = len end
    end
  end
  if not len or len <= 1.5 then
    if cdEventsOk then cdEnd[id] = 0 end
    return true
  end
  local ends = t + len
  if cdEventsOk then cdEnd[id] = ends end
  return GetTime() >= ends
end

local casts = CreateFrame("Frame")
local castEventsOn = false
local pickDirty = true
local lastPickState, lastPickHi, lastPickHostile, lastPickId
local lastPickAt = -math.huge
local function SyncCastEvents(on)
  on = on and true or false
  if on == castEventsOn then return end
  castEventsOn = on
  casts:UnregisterAllEvents()
  if not on then
    cdEventsOk = false
    pickDirty = true
    return
  end
  pcall(casts.RegisterUnitEvent, casts, "UNIT_SPELLCAST_SUCCEEDED", "player")
  cdEventsOk = pcall(casts.RegisterEvent, casts, "SPELL_UPDATE_COOLDOWN")
  pcall(casts.RegisterEvent, casts, "SPELL_UPDATE_USABLE")
  pcall(casts.RegisterEvent, casts, "SPELLS_CHANGED")
  pcall(casts.RegisterEvent, casts, "UPDATE_SHAPESHIFT_FORM")
  pickDirty = true
end
casts:SetScript("OnEvent", function(_, event, _, _, spellID)
  wipe(cdEnd)
  pickDirty = true
  if (event == "SPELLS_CHANGED" or event == "UPDATE_SHAPESHIFT_FORM")
    and ns.Priority and ns.Priority.InvalidateOverrides then
    ns.Priority:InvalidateOverrides()
  end
  if event ~= "UNIT_SPELLCAST_SUCCEEDED" then return end
  if spellID == nil or issecret(spellID) then return end
  local name = SpellName(spellID)
  if name then castAt[name] = GetTime() end
end)

-- The target's nameplate, when a counter should sit on it and the game shows one.
local function TargetPlate()
  if ns.db.attach ~= "plateTop" and ns.db.attach ~= "both" then return nil end
  local get = C_NamePlate and C_NamePlate.GetNamePlateForUnit
  local plate = get and get("target")
  if not plate or (plate.IsForbidden and plate:IsForbidden()) then return nil end
  return plate
end

-- Hangs onPlate above the target's nameplate and shows the counters the setting asks for.
-- Without a nameplate (nameplates off, beyond nameplate range) only the one above you shows.
local function Pin(noPlate)
  local plate = not noPlate and TargetPlate() or nil
  local marker = plate and plate.ArsenalNemesisMarker
  local markerShown = marker and marker.IsShown and marker:IsShown()
  local extraY = (markerShown ~= nil and not issecret(markerShown) and markerShown) and 20 or 0
  local y = PLATE_GAP + ns.db.plateY + extraY
  if plate ~= onPlate.plate or y ~= onPlate.y then
    onPlate.plate, onPlate.y = plate, y
    onPlate:ClearAllPoints()
    if plate then onPlate:SetPoint("BOTTOM", plate, "TOP", 0, y) end
  end
  local showPlate = plate ~= nil
  if onPlate:IsShown() ~= showPlate then onPlate:SetShown(showPlate) end
  local showMe = not plate or ns.db.attach == "both"
  if me:IsShown() ~= showMe then me:SetShown(showMe) end
end

local plates = CreateFrame("Frame")
local plateEventsOn = false
local function SyncPlateEvents()
  local want = (ns.db and ns.db.attach ~= "character") and true or false
  if want == plateEventsOn then return end
  plateEventsOn = want
  if want then
    pcall(plates.RegisterEvent, plates, "NAME_PLATE_UNIT_ADDED")
    pcall(plates.RegisterEvent, plates, "NAME_PLATE_UNIT_REMOVED")
  else
    plates:UnregisterAllEvents()
  end
end
plates:SetScript("OnEvent", function(_, event, unit)
  if not frame then return end
  if event == "NAME_PLATE_UNIT_ADDED" then
    Pin()
  elseif onPlate.plate and C_NamePlate.GetNamePlateForUnit(unit) == onPlate.plate then
    Pin(true)
  end
end)

local function Speed(unit)
  local v = GetUnitSpeed(unit)
  if v == nil or issecret(v) then return nil end
  return v
end

-- Your position where the game gives it (open world); nil in instances.
local function Position()
  local y, x = UnitPosition("player")
  if not y or issecret(y) or issecret(x) then return nil end
  return x, y
end

local shownIcon

local function TargetDead()
  if UnitIsDeadOrGhost then
    local v = UnitIsDeadOrGhost("target")
    if not issecret(v) and v == true then return true end
  end
  if UnitIsDead then
    local v = UnitIsDead("target")
    if not issecret(v) and v == true then return true end
  end
  if UnitIsCorpse then
    local v = UnitIsCorpse("target")
    if not issecret(v) and v == true then return true end
  end
  return false
end

local function Tick(dt)
  -- Real time, so a remembered or paused estimate ages while the counter is hidden.
  clock = GetTime()
  if ns.db.attach ~= "character" then Pin() end
  local lo, hi, state = ns.Range:Measure("target")
  local pickId
  if ns.db.icon ~= "off" and not TargetDead() then
    local hostile = ns.Range.hostile
    if pickDirty or state ~= lastPickState or hi ~= lastPickHi or hostile ~= lastPickHostile
        or (clock - lastPickAt) >= 0.5 then
      pickDirty = false
      lastPickState, lastPickHi, lastPickHostile, lastPickAt = state, hi, hostile, clock
      lastPickId = ns.Priority:Pick(Ready, state, hostile, hi)
    end
    pickId = lastPickId
  else
    lastPickId = nil
    pickDirty = true
  end
  if pickId ~= shownIcon then
    shownIcon = pickId
    for _, f in ipairs(counters) do
      if not pickId then
        f.icon:Hide()
      else
        if pickId ~= f.icon.spellId then
          f.icon.spellId = pickId
          f.icon:SetTexture(C_Spell.GetSpellTexture(pickId))
        end
        f.icon:Show()
      end
    end
  end
  local ps = Speed("player")
  if ps == nil and IsPlayerMoving then
    -- Speeds are hidden in instances: moving or not is enough to start and stop the estimate.
    local m = IsPlayerMoving()
    if not issecret(m) then ps = m and ns.Estimator.RUN or 0 end
  end
  local ts = Speed("target")
  -- Combined speed; unknown unless both are known or only you move.
  local sp = ps and ts and ps + ts or ps and ps > 0.05 and ps or nil
  local px, py = Position()
  if validating and (hi or lo > 0) then
    validating = false
    -- A standing target placed by position: its distance from where you are now.
    local b = est.b
    if est.tx and px then
      local dx, dy = px - est.tx, py - est.ty
      b = math.max(0, math.sqrt(dx * dx + dy * dy) - ns.Estimator.REACH)
    end
    if not b or b < lo - TRUST or (hi and b > hi + TRUST) then
      est = ns.Estimator.new()
    else
      est.b = b
    end
  end
  est:update(clock, dt, lo, hi, sp, px, py, not ts or ts < 0.1, ps)

  noData = not hi and lo == 0
  if noData then
    goal, shown = nil, nil
  elseif est.b then
    goal, plus = est:valueB(lo, hi), false
  elseif hi and hi - lo <= GUESS_WIDTH then
    -- No crossing yet, but the bracket is narrow: its middle is close enough.
    goal, plus = (lo + hi) / 2, false
  else
    -- No crossing yet in a wide bracket (Forever has no checks between ~50 and 100 yd): the
    -- middle would be a made-up number, so show the lower bound until an edge is crossed.
    goal, plus = lo, true
  end
  -- In the dead zone the number stays under your shots' minimum range, so it never reads "8"
  -- in red while some checks already call it 8 yards.
  if state == "dead" and goal and ns.Range.deadMin and goal >= ns.Range.deadMin then
    goal = ns.Range.deadMin - 0.05
  end
  local c = ns.db.colors and COLORS[state] or COLORS.none
  if c ~= shownColor then
    shownColor = c
    for _, f in ipairs(counters) do
      f.text:SetTextColor(c[1], c[2], c[3])
      f.unit:SetTextColor(c[1], c[2], c[3])
      f.glow:SetVertexColor(c[1], c[2], c[3])
    end
  end
  local isLong = ns.db.colors and state == "long" and not noData
  -- No glow while the game hides ranges (white) or there is no reading; gold always glows.
  local glow = isLong or ns.db.glow and state ~= "none" and not noData
  if glow ~= shownGlow then
    shownGlow = glow
    for _, f in ipairs(counters) do f.glow:SetShown(glow) end
  end
  if isLong ~= long then
    long = isLong
    for _, f in ipairs(counters) do
      ApplyFonts(f)
      f.glow:SetSize(long and 130 or 90, long and 70 or 50)
      f.glow:SetAlpha(long and LONG_GLOW or GLOW_ALPHA)
      f.halo:SetShown(long)
    end
  end
end

local shownText, shownWhole, shownPlus

local function Draw(elapsed)
  if noData or not goal then
    if shownText ~= "?" then
      shownText = "?"
      shownWhole = nil
      for _, f in ipairs(counters) do
        f.text:SetText("?")
        f.unit:Hide()
      end
    end
    return
  end
  shown = shown and shown + (goal - shown) * math.min(1, elapsed * GLIDE) or goal
  if math.abs(goal - shown) < 0.01 then shown = goal end
  -- Two digits at most; "+" when only a lower bound is known.
  local whole = math.min(99, math.floor(shown))
  if whole ~= shownWhole or plus ~= shownPlus then
    shownWhole, shownPlus, shownText = whole, plus, nil
    local text = whole >= 99 and "99+" or (plus and (whole .. "+") or tostring(whole))
    for _, f in ipairs(counters) do
      f.text:SetText(text)
      f.unit:SetShown(ns.db.showYd)
    end
  end
end

-- One counter: the number, "yd", glow, gold halo and ready icon.
local function NewCounter()
  local f = CreateFrame("Frame", nil, frame)
  f:SetSize(160, 28)
  f.text = f:CreateFontString(nil, "OVERLAY")
  -- Expressway Free, with a thin outline and a soft drop shadow.
  f.text:SetShadowColor(0, 0, 0, 0.9)
  f.text:SetShadowOffset(1, -1)
  f.text:SetPoint("CENTER")

  -- "yd" in a smaller size, on the number's baseline.
  f.unit = f:CreateFontString(nil, "OVERLAY")
  ApplyFonts(f)
  f.unit:SetShadowColor(0, 0, 0, 0.9)
  f.unit:SetShadowOffset(1, -1)
  f.unit:SetPoint("BOTTOMLEFT", f.text, "BOTTOMRIGHT", 3, 2)
  f.unit:SetText("yd")
  f.unit:Hide()

  -- Soft glow behind the number, tinted with its colour.
  f.glow = f:CreateTexture(nil, "BACKGROUND")
  f.glow:SetTexture("Interface\\AddOns\\ArsenalForever\\Media\\glow")
  f.glow:SetBlendMode("ADD")
  f.glow:SetSize(90, 50)
  f.glow:SetPoint("CENTER", f.text, "CENTER")
  f.glow:SetAlpha(GLOW_ALPHA)

  -- A wide gold halo around the glow, shown only in the longest-shot band.
  f.halo = f:CreateTexture(nil, "BACKGROUND", nil, -1)
  f.halo:SetTexture("Interface\\AddOns\\ArsenalForever\\Media\\glow")
  f.halo:SetBlendMode("ADD")
  f.halo:SetSize(220, 110)
  f.halo:SetPoint("CENTER", f.text, "CENTER")
  f.halo:SetVertexColor(COLORS.long[1], COLORS.long[2], COLORS.long[3])
  f.halo:SetAlpha(HALO_GLOW)
  f.halo:Hide()

  -- The ready icon: the first of your slots whose spell you can use on the target right now.
  f.icon = f:CreateTexture(nil, "OVERLAY")
  f.icon:SetSize(26, 26)
  f.icon:SetPoint("RIGHT", f.text, "LEFT", -8, 0)
  f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.icon:Hide()
  counters[#counters + 1] = f
  return f
end

local tickTimer
local animActive = false
local lastTickAt = 0

local function NeedsDraw()
  return (noData and shownText ~= "?")
    or (not noData and goal and (shown ~= goal or shownWhole == nil or plus ~= shownPlus))
end

local function AnimOnUpdate(self, elapsed)
  if NeedsDraw() then
    Draw(elapsed)
  end
  if not NeedsDraw() then
    animActive = false
    self:SetScript("OnUpdate", nil)
  end
end

local function SyncAnim()
  if not frame then return end
  if NeedsDraw() then
    if not animActive then
      animActive = true
      frame:SetScript("OnUpdate", AnimOnUpdate)
    end
  elseif animActive then
    animActive = false
    frame:SetScript("OnUpdate", nil)
  end
end

local function OnTick()
  local now = GetTime()
  local dt = lastTickAt > 0 and math.max(0, now - lastTickAt) or TICK
  lastTickAt = now
  Tick(dt)
  if noData or not goal or shown == nil then
    Draw(1)
  end
  SyncAnim()
end

local function FallbackOnUpdate(_, elapsed)
  acc = acc + elapsed
  if acc >= TICK then
    Tick(acc)
    acc = 0
  end
  if NeedsDraw() then
    Draw(elapsed)
  end
end

local function StartTickLoop()
  lastTickAt = GetTime()
  acc = 0
  if ns.Range and ns.Range.SetActive then ns.Range:SetActive(true) end
  if tickTimer then
    tickTimer:Cancel()
    tickTimer = nil
  end
  if C_Timer and C_Timer.NewTicker then
    tickTimer = C_Timer.NewTicker(TICK, OnTick)
    SyncAnim()
  else
    animActive = false
    frame:SetScript("OnUpdate", FallbackOnUpdate)
  end
end

local function StopTickLoop()
  if tickTimer then
    tickTimer:Cancel()
    tickTimer = nil
  end
  animActive = false
  if frame then frame:SetScript("OnUpdate", nil) end
  if ns.Range and ns.Range.SetActive then ns.Range:SetActive(false) end
end

local function Build()
  frame = CreateFrame("Frame", "ArsenalForeverDisplay", UIParent)
  frame:SetSize(1, 1)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("MEDIUM")
  me = NewCounter()
  -- On the movable anchor (Core.lua): above your character unless you dragged it.
  me:SetPoint("CENTER", ns.anchor, "CENTER")
  onPlate = NewCounter()
  onPlate:Hide()

  frame:SetScript("OnShow", StartTickLoop)
  frame:SetScript("OnHide", StopTickLoop)
  frame:Hide()
end

-- Shown for a target that isn't you, if the settings allow it (friendly targets, combat only).
local function Wanted()
  local ex = UnitExists("target")
  if issecret(ex) or not ex then return false end
  local isSelf = UnitIsUnit("target", "player")
  if not issecret(isSelf) and isSelf then return false end
  if not ns.db.friendly then
    local atk = UnitCanAttack("player", "target")
    if issecret(atk) or not atk then return false end
  end
  if ns.db.combatOnly then
    local inC = InCombatLockdown()
    if not inC then
      local ac = UnitAffectingCombat("player")
      if issecret(ac) or not ac then return false end
    end
  end
  return true
end

-- Shows or hides the counter (combat start / end, settings). Coming back, the estimate resumes
-- like a target you switch back to: its motion is dropped and it is checked against the live bracket.
function D:UpdateVisibility()
  if not frame then Build() end
  local show = Wanted()
  if show and not frame:IsShown() then
    self:Refresh()
  elseif not show then
    frame:Hide()
  end
end

-- Settings that change the look: size and the parts that are switched off.
function D:ApplySettings()
  if not frame then Build() end
  SyncCastEvents(ns.db and ns.db.icon ~= "off")
  SyncPlateEvents()
  pickDirty = true
  frame:SetScale(ns.db.scale)
  local showYd = ns.db.showYd and not noData and shownText ~= "?"
  for _, f in ipairs(counters) do f.unit:SetShown(showYd) end
  Pin()
  self:UpdateVisibility()
end

function D:Refresh()
  if not frame then Build() end
  -- Keep the old target's estimate; resume the new one's if it was seen recently, otherwise
  -- start from nothing (no glide from the old target's distance).
  Remember()
  currentGUID = TargetGUID()
  est, validating = Recall(currentGUID)
  goal, shown, noData, acc, shownWhole = nil, nil, true, 0, nil
  pickDirty = true
  local show = Wanted()
  Pin()
  frame:SetShown(show)
  if show then
    lastTickAt = GetTime()
    Tick(0)
    Draw(1)
    SyncAnim()
  else
    StopTickLoop()
  end
end

-- Read-only target distance getter used by Aggro.lua when estimating pull proximity.
function D:GetTargetDistance()
  if not frame or not frame:IsShown() or noData then return nil, false end
  local d = shown or goal
  if type(d) ~= "number" then return nil, false end
  return d, plus and true or false
end
