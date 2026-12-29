-- ArsenalForever - Low-Health Execute Nameplate Marker
-- Modular, event-only overlay system for WoW Forever (Interface: 16001).
-- Highlights every visible hostile enemy nameplate below the HP threshold at once
-- using Blizzard's secret-safe C_CurveUtil.CreateCurve() + UnitHealthPercent()
-- pipeline piped directly into SetAlpha(), with a readable fallback when exposed.
-- Zero Lua comparisons/arithmetic on secret health values; 0% CPU when disabled.

local ADDON, ns = ...

local E = {}
ns.Execute = E

local issecret = issecretvalue or function() return false end

local function Readable(v)
  return not issecret(v) and v ~= nil
end

---------------------------------------------------------------------------
-- Expandable marker style registry (easy to add Skull, Star, Glow, etc.)
---------------------------------------------------------------------------
local BASE_Y = -6 -- calibrated so Height = 0 sits at the exact spot that used to be -6

local SKULL_STYLE = {
  texture = "Interface\\AddOns\\ArsenalForever\\Media\\skull",
  iconSize = 40,
  glowSize = 68,
  glowColor = { 1.0, 0.14, 0.08, 0.95 },
}

local function Threshold()
  local pct = (ns.db and tonumber(ns.db.execThreshold)) or 25
  if pct < 5 then pct = 5 elseif pct > 50 then pct = 50 end
  return pct
end

local function OffsetY()
  local y = (ns.db and tonumber(ns.db.execOffsetY)) or 0
  if y < -60 then y = -60 elseif y > 100 then y = 100 end
  return y
end

---------------------------------------------------------------------------
-- Secret-safe Step curve: 0 at dead (0%), 1 in (0%, threshold), 0 at/above threshold
---------------------------------------------------------------------------
local alphaCurve, curveThreshold

local function HasCurveAPI()
  return (C_CurveUtil and C_CurveUtil.CreateCurve
    and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step ~= nil) and true or false
end

local function EnsureCurve()
  local pct = Threshold()
  if alphaCurve and curveThreshold == pct then return alphaCurve end
  alphaCurve, curveThreshold = nil, nil
  if not HasCurveAPI() then return nil end

  local ok, curve = pcall(function()
    local c = C_CurveUtil.CreateCurve()
    c:SetType(Enum.LuaCurveType.Step)
    c:AddPoint(0.0, 0.0)
    c:AddPoint(0.0001, 1.0)
    c:AddPoint(pct / 100, 0.0)
    c:AddPoint(1.0, 0.0)
    return c
  end)
  if ok and curve then
    alphaCurve = curve
    curveThreshold = pct
  end
  return alphaCurve
end

---------------------------------------------------------------------------
-- Nameplate lookup & reusable non-interactive overlay factory
---------------------------------------------------------------------------
local activePlates = {} -- unitToken -> plate
local createdOverlays = setmetatable({}, { __mode = "k" }) -- plate -> overlay
local lastEvalMode = "idle"
local testUnit, testPlate, testSeq, testFrame = nil, nil, 0, nil

local function PlayGlow(ov)
  if ov and ov.glowAnim and not ov.glowAnim:IsPlaying() then
    ov.glowAnim:Play()
  end
end

local function StopGlow(ov)
  if ov and ov.glowAnim and ov.glowAnim:IsPlaying() then
    ov.glowAnim:Stop()
  end
end

local function SafeHidePlateMarker(plate)
  if not plate then return end
  if plate.IsForbidden then
    local forbOk, forb = pcall(plate.IsForbidden, plate)
    if forbOk and Readable(forb) and forb then return end
  end
  local ov = plate.ArsenalExecuteMarker
  if ov then
    StopGlow(ov)
    ov:SetAlpha(0)
    ov:Hide()
  end
end

local function PlateFor(unit)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
  local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  if not ok or not plate then return nil end
  if plate.IsForbidden then
    local forbOk, forb = pcall(plate.IsForbidden, plate)
    if forbOk and Readable(forb) and forb then return nil end
  end
  return plate
end

local function ApplyStyleToVisual(holder)
  holder:SetSize(SKULL_STYLE.iconSize, SKULL_STYLE.iconSize)
  holder.glow:SetSize(SKULL_STYLE.glowSize, SKULL_STYLE.glowSize)
  holder.glow:SetVertexColor(unpack(SKULL_STYLE.glowColor))

  holder.icon:SetSize(SKULL_STYLE.iconSize, SKULL_STYLE.iconSize)
  if not pcall(holder.icon.SetTexture, holder.icon, SKULL_STYLE.texture, "CLAMP", "CLAMP", "TRILINEAR") then
    holder.icon:SetTexture(SKULL_STYLE.texture)
  end
  holder.icon:SetTexCoord(0, 1, 0, 1)
  holder.icon:SetVertexColor(1, 1, 1, 1)
end

local function BuildMarkerVisual(parent)
  -- Child glow pulses strictly on its own alpha so parent secret SetAlpha(0) hides everything cleanly.
  local glow = parent:CreateTexture(nil, "BACKGROUND")
  glow:SetTexture("Interface\\AddOns\\ArsenalForever\\Media\\glow")
  glow:SetBlendMode("ADD")
  glow:SetPoint("CENTER", parent, "CENTER", 0, 0)
  glow:SetAlpha(0.55)

  local ag = glow:CreateAnimationGroup()
  ag:SetLooping("REPEAT")
  local fadeUp = ag:CreateAnimation("Alpha")
  fadeUp:SetFromAlpha(0.50)
  fadeUp:SetToAlpha(1.00)
  fadeUp:SetDuration(0.45)
  fadeUp:SetOrder(1)
  local fadeDown = ag:CreateAnimation("Alpha")
  fadeDown:SetFromAlpha(1.00)
  fadeDown:SetToAlpha(0.50)
  fadeDown:SetDuration(0.45)
  fadeDown:SetOrder(2)
  -- Started on show (PlayGlow) and stopped on hide/remove/death (StopGlow).

  local icon = parent:CreateTexture(nil, "OVERLAY")
  icon:SetPoint("CENTER", parent, "CENTER", 0, 0)
  if icon.SetSnapToPixelGrid then icon:SetSnapToPixelGrid(false) end

  parent.glow = glow
  parent.glowAnim = ag
  parent.icon = icon
  ApplyStyleToVisual(parent)
end

local function GetOrCreateOverlay(plate)
  local ov = plate.ArsenalExecuteMarker
  if ov then return ov end

  ov = CreateFrame("Frame", nil, plate)
  ov:SetSize(SKULL_STYLE.iconSize, SKULL_STYLE.iconSize)
  ov:SetFrameStrata("HIGH")
  ov:SetFrameLevel(200)
  if ov.SetFixedFrameStrata then ov:SetFixedFrameStrata(true) end
  if ov.SetFixedFrameLevel then ov:SetFixedFrameLevel(true) end
  ov:EnableMouse(false)
  BuildMarkerVisual(ov)
  ov:SetAlpha(0)
  ov:Hide()

  plate.ArsenalExecuteMarker = ov
  createdOverlays[plate] = ov
  return ov
end

local function AnchorOverlay(ov, plate)
  local yOff = BASE_Y + OffsetY()
  local target = plate
  local nem = plate.NemesisForeverMarker or plate.ArsenalForeverNemesisMarker or plate.ArsenalNemesisMarker
  local rawNemShown = false
  if nem and nem.IsShown then
    local okN, ns_ = pcall(nem.IsShown, nem)
    rawNemShown = okN and ns_
  end
  if Readable(rawNemShown) and rawNemShown then
    target = nem
  else
    local name = plate.UnitFrame and plate.UnitFrame.name
    local rawNameShown = false
    if name and name.IsShown then
      local okNm, nm_ = pcall(name.IsShown, name)
      rawNameShown = okNm and nm_
    end
    if Readable(rawNameShown) and rawNameShown then
      target = name
    end
  end
  if ov.anchorRef == target and ov.anchorY == yOff then return end
  ov.anchorRef, ov.anchorY = target, yOff
  ov:ClearAllPoints()
  ov:SetPoint("BOTTOM", target, "TOP", 0, yOff)
end

---------------------------------------------------------------------------
-- Unit validation & secret-safe alpha evaluation
---------------------------------------------------------------------------
local function EvaluateAlpha(unit, ov)
  -- Path A: Secret-safe native curve piped directly to SetAlpha (no Lua reads/comparisons).
  local curve = EnsureCurve()
  if curve and UnitHealthPercent then
    local ok, alpha = pcall(UnitHealthPercent, unit, true, curve)
    if ok then
      local setOk = pcall(ov.SetAlpha, ov, alpha)
      if setOk then
        PlayGlow(ov)
        lastEvalMode = "curve"
        return true
      end
    end
  end

  -- Path B: Readable numeric fallback when curve API isn't used/available.
  local okHp, hp = pcall(UnitHealth, unit)
  local okMax, hpMax = pcall(UnitHealthMax, unit)
  if okHp and okMax and Readable(hp) and Readable(hpMax)
    and type(hp) == "number" and type(hpMax) == "number" and hpMax > 0 then
    local show = (hp > 0) and ((hp / hpMax) < (Threshold() / 100))
    if show then PlayGlow(ov) else StopGlow(ov) end
    ov:SetAlpha(show and 1 or 0)
    lastEvalMode = "readable"
    return true
  end

  StopGlow(ov)
  ov:SetAlpha(0)
  lastEvalMode = "unavailable"
  return false
end

local function IsEnabled()
  return (ns.db and (ns.db.execPlayers or ns.db.execNPCs)) and true or false
end

local function IsValidHostileLivingUnit(unit)
  if not unit then return false end
  local okEx, exists = pcall(UnitExists, unit)
  if not (okEx and Readable(exists) and exists) then return false end
  local okAtk, canAttack = pcall(UnitCanAttack, "player", unit)
  if not (okAtk and Readable(canAttack) and canAttack == true) then return false end
  local okDead, dead = pcall(UnitIsDeadOrGhost, unit)
  if okDead and Readable(dead) and dead == true then return false end

  local wantPlayers = ns.db and ns.db.execPlayers and true or false
  local wantNPCs = ns.db and ns.db.execNPCs and true or false
  if not wantPlayers and not wantNPCs then return false end
  if not (wantPlayers and wantNPCs) then
    local okPl, isPlayer = pcall(UnitIsPlayer, unit)
    if not (okPl and Readable(isPlayer)) then return false end
    if isPlayer and not wantPlayers then return false end
    if (not isPlayer) and not wantNPCs then return false end
  end
  return true
end

local function ApplyOverlay(unit, plate)
  local ov = GetOrCreateOverlay(plate)
  AnchorOverlay(ov, plate)
  if not ov:IsShown() then ov:Show() end
  EvaluateAlpha(unit, ov)
  activePlates[unit] = plate
end

local function RefreshUnit(unit)
  if not unit then return end
  if testUnit == unit then return end

  local plate = PlateFor(unit)
  if not plate then
    activePlates[unit] = nil
    return
  end

  if not IsValidHostileLivingUnit(unit) then
    if plate.ArsenalExecuteMarker then
      StopGlow(plate.ArsenalExecuteMarker)
      plate.ArsenalExecuteMarker:SetAlpha(0)
      plate.ArsenalExecuteMarker:Hide()
    end
    activePlates[unit] = nil
    return
  end

  pcall(ApplyOverlay, unit, plate)
end

local function RefreshHealthOnly(unit)
  if not unit or testUnit == unit then return end
  local plate = activePlates[unit]
  if not plate then return end
  local ov = plate.ArsenalExecuteMarker
  if not ov then return end
  local okDead, dead = pcall(UnitIsDeadOrGhost, unit)
  if okDead and Readable(dead) and dead == true then
    StopGlow(ov)
    ov:SetAlpha(0)
    return
  end
  local nem = plate.NemesisForeverMarker or plate.ArsenalForeverNemesisMarker or plate.ArsenalNemesisMarker
  local rawNemShown = false
  if nem and nem.IsShown then
    local okN, ns_ = pcall(nem.IsShown, nem)
    rawNemShown = okN and ns_
  end
  local nemShown = (Readable(rawNemShown) and rawNemShown) and true or false
  if nemShown ~= (ov.anchorRef == nem and nem ~= nil) then
    AnchorOverlay(ov, plate)
  end
  if not ov:IsShown() then ov:Show() end
  EvaluateAlpha(unit, ov)
end

local HEALTH_THROTTLE = 0.08
local healthNextAt = {}
local dirtyHealthUnits = {}
local healthFlushPending = false

local function FlushHealthUnits()
  healthFlushPending = false
  local now = GetTime()
  local hasLater = false
  for unit in pairs(dirtyHealthUnits) do
    local due = healthNextAt[unit] or 0
    if now >= due then
      dirtyHealthUnits[unit] = nil
      if activePlates[unit] then
        healthNextAt[unit] = now + HEALTH_THROTTLE
        RefreshHealthOnly(unit)
      else
        healthNextAt[unit] = nil
      end
    else
      hasLater = true
    end
  end
  if hasLater and not healthFlushPending and C_Timer and C_Timer.After then
    healthFlushPending = true
    C_Timer.After(HEALTH_THROTTLE, FlushHealthUnits)
  end
end

local function HideAll()
  for plate, ov in pairs(createdOverlays) do
    local frame = ov or (plate and not (plate.IsForbidden and plate:IsForbidden()) and plate.ArsenalExecuteMarker)
    if frame then
      StopGlow(frame)
      frame:SetAlpha(0)
      frame:Hide()
    end
  end
  wipe(activePlates)
  wipe(healthNextAt)
  wipe(dirtyHealthUnits)
end

local function RescanAll()
  if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
  local ok, plates = pcall(C_NamePlate.GetNamePlates)
  if not ok or type(plates) ~= "table" then return end
  for _, plate in ipairs(plates) do
    if plate and not (plate.IsForbidden and plate:IsForbidden()) then
      local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
      if Readable(unit) and type(unit) == "string" then
        RefreshUnit(unit)
      end
    end
  end
end

---------------------------------------------------------------------------
-- Event-only listener (0% CPU when disabled)
---------------------------------------------------------------------------
local evFrame = CreateFrame("Frame")
evFrame:SetScript("OnEvent", function(_, event, arg1)
  if event == "NAME_PLATE_UNIT_ADDED" then
    RefreshUnit(arg1)
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    if testUnit == arg1 then
      SafeHidePlateMarker(testPlate)
      testUnit, testPlate = nil, nil
      if not IsEnabled() then evFrame:UnregisterEvent("NAME_PLATE_UNIT_REMOVED") end
    end
    local plate = activePlates[arg1] or PlateFor(arg1)
    SafeHidePlateMarker(plate)
    activePlates[arg1] = nil
    healthNextAt[arg1] = nil
    dirtyHealthUnits[arg1] = nil
  elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
    if Readable(arg1) and activePlates[arg1] then
      local now = GetTime()
      if not (C_Timer and C_Timer.After) or now >= (healthNextAt[arg1] or 0) then
        healthNextAt[arg1] = now + HEALTH_THROTTLE
        dirtyHealthUnits[arg1] = nil
        RefreshHealthOnly(arg1)
      else
        dirtyHealthUnits[arg1] = true
        if not healthFlushPending then
          healthFlushPending = true
          C_Timer.After(math.max(0.01, (healthNextAt[arg1] or now) - now), FlushHealthUnits)
        end
      end
    end
  elseif event == "UNIT_FACTION" then
    if Readable(arg1) and (activePlates[arg1] or (type(arg1) == "string" and arg1:sub(1, 9) == "nameplate")) then
      RefreshUnit(arg1)
    end
  elseif event == "PLAYER_ENTERING_WORLD" then
    HideAll()
    RescanAll()
  end
end)

local function UpdateTestPreviewVisual()
  if testUnit then
    local plate = testPlate or PlateFor(testUnit)
    if plate and not (plate.IsForbidden and plate:IsForbidden()) and plate.ArsenalExecuteMarker then
      AnchorOverlay(plate.ArsenalExecuteMarker, plate)
    end
  end
  if testFrame and testFrame:IsShown() then
    local yShift = math.max(-20, math.min(36, OffsetY()))
    if testFrame.marker then
      testFrame.marker:ClearAllPoints()
      testFrame.marker:SetPoint("CENTER", testFrame, "CENTER", 0, 6 + yShift)
    end
    if testFrame.caption then
      testFrame.caption:SetText(string.format("Execute Marker Preview (<%d%% HP, %+d px)", Threshold(), OffsetY()))
    end
  end
end

---------------------------------------------------------------------------
-- Optional Enemy Nameplate Lock (only active when execLockNameplates is checked)
---------------------------------------------------------------------------
local LOCK_COMMANDS = { "NAMEPLATES", "ALLNAMEPLATES" } -- leave FRIENDNAMEPLATES (Shift+V) alone
local lockOwner = CreateFrame("Frame", "ArsenalForeverNameplateLockOwner", UIParent)
local lockNoopBtn = CreateFrame("Button", "ArsenalForeverNameplateLockBtn", UIParent, "SecureActionButtonTemplate")
lockNoopBtn:RegisterForClicks("AnyDown", "AnyUp")
lockNoopBtn:Hide()

local lockEvFrame = CreateFrame("Frame")
local lockPending = false
local lockEventState = nil
local applyingLock = false

local function IsLockEnabled()
  return (ns.db and ns.db.execLockNameplates) and true or false
end

local function GetEnemyPlatesCVar()
  local get = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not get then return nil end
  local ok, val = pcall(get, "nameplateShowEnemies")
  if ok and Readable(val) then return tostring(val) end
  return nil
end

local function ForceEnemyPlatesOn()
  local cur = GetEnemyPlatesCVar()
  if cur == "1" then return end
  local set = (C_CVar and C_CVar.SetCVar) or SetCVar
  if set then pcall(set, "nameplateShowEnemies", "1") end
end

local function BindKeysForCommand(cmd)
  if not (GetBindingKey and SetOverrideBindingClick) then return end
  local keys = { GetBindingKey(cmd) }
  for i = 1, #keys do
    local k = keys[i]
    if Readable(k) and type(k) == "string" and k ~= "" then
      pcall(SetOverrideBindingClick, lockOwner, true, k, "ArsenalForeverNameplateLockBtn", "LeftButton")
    end
  end
end

local function SyncLockEvents(want, needCombatEnd)
  local state = (want and "1" or "0") .. (needCombatEnd and "1" or "0")
  if state == lockEventState then return end
  lockEventState = state
  lockEvFrame:UnregisterAllEvents()
  if want then
    pcall(lockEvFrame.RegisterEvent, lockEvFrame, "UPDATE_BINDINGS")
    pcall(lockEvFrame.RegisterEvent, lockEvFrame, "CVAR_UPDATE")
    pcall(lockEvFrame.RegisterEvent, lockEvFrame, "PLAYER_ENTERING_WORLD")
  end
  if needCombatEnd then
    pcall(lockEvFrame.RegisterEvent, lockEvFrame, "PLAYER_REGEN_ENABLED")
  end
end

local function ApplyNameplateLock()
  if applyingLock then return end
  applyingLock = true
  local want = IsLockEnabled()
  if InCombatLockdown() then
    lockPending = true
    SyncLockEvents(want, true)
    applyingLock = false
    return
  end
  lockPending = false
  if ClearOverrideBindings then
    pcall(ClearOverrideBindings, lockOwner)
  end
  if want then
    ForceEnemyPlatesOn()
    for i = 1, #LOCK_COMMANDS do
      BindKeysForCommand(LOCK_COMMANDS[i])
    end
    SyncLockEvents(true, false)
  else
    SyncLockEvents(false, false)
  end
  applyingLock = false
end

lockEvFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
  if event == "PLAYER_REGEN_ENABLED" then
    if lockPending then ApplyNameplateLock() end
  elseif event == "UPDATE_BINDINGS" or event == "PLAYER_ENTERING_WORLD" then
    if IsLockEnabled() then ApplyNameplateLock() end
  elseif event == "CVAR_UPDATE" then
    if IsLockEnabled() and Readable(arg1)
      and (arg1 == "nameplateShowEnemies" or arg1 == "NAMEPLATE_SHOW_ENEMIES")
      and Readable(arg2) and tostring(arg2) ~= "1" then
      if InCombatLockdown() then
        lockPending = true
        SyncLockEvents(true, true)
      else
        ForceEnemyPlatesOn()
      end
    end
  end
end)

local lastExecSig, lastLockEnabled
function E:ApplySettings()
  local db = ns.db
  local lockOn = IsLockEnabled()
  local sig = table.concat({
    tostring(db and db.execPlayers and true or false),
    tostring(db and db.execNPCs and true or false),
    tostring(Threshold()),
    tostring(OffsetY()),
  }, ":")
  local changed = (sig ~= lastExecSig)
  local lockChanged = (lockOn ~= lastLockEnabled)
  lastExecSig = sig
  lastLockEnabled = lockOn
  EnsureCurve()
  UpdateTestPreviewVisual()
  if lockChanged or lockPending then
    ApplyNameplateLock()
  end
  if IsEnabled() then
    evFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    evFrame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    evFrame:RegisterEvent("UNIT_HEALTH")
    evFrame:RegisterEvent("UNIT_MAXHEALTH")
    evFrame:RegisterEvent("UNIT_FACTION")
    evFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    if changed then RescanAll() end
  elseif changed then
    evFrame:UnregisterAllEvents()
    SafeHidePlateMarker(testPlate)
    testUnit, testPlate = nil, nil
    HideAll()
    lastEvalMode = "disabled"
  end
end

---------------------------------------------------------------------------
-- 5-second preview: real target nameplate if visible, otherwise sample frame
---------------------------------------------------------------------------
local function EnsureTestFrame()
  if testFrame then return testFrame end
  local f = CreateFrame("Frame", "ArsenalForeverExecutePreview", UIParent)
  f:SetSize(180, 56)
  f:SetPoint("TOP", UIParent, "CENTER", 0, 120)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetFrameLevel(100)
  f:EnableMouse(false)

  local markerHolder = CreateFrame("Frame", nil, f)
  markerHolder:SetSize(SKULL_STYLE.iconSize, SKULL_STYLE.iconSize)
  markerHolder:SetPoint("CENTER", f, "CENTER", 0, 6)
  BuildMarkerVisual(markerHolder)
  f.marker = markerHolder

  local caption = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  caption:SetPoint("TOP", markerHolder, "BOTTOM", 0, -6)
  caption:SetTextColor(1, 0.88, 0.55)
  f.caption = caption

  f:Hide()
  testFrame = f
  return f
end

function E:Test()
  testSeq = testSeq + 1
  local seq = testSeq

  -- Hide previous standalone preview or plate overlay before showing a new one.
  if testFrame then
    if testFrame.marker then StopGlow(testFrame.marker) end
    testFrame:Hide()
  end
  if testUnit or testPlate then
    local oldUnit, oldPlate = testUnit, testPlate
    testUnit, testPlate = nil, nil
    if IsEnabled() and oldUnit then
      RefreshUnit(oldUnit)
    else
      SafeHidePlateMarker(oldPlate)
      if not IsEnabled() then evFrame:UnregisterEvent("NAME_PLATE_UNIT_REMOVED") end
    end
  end

  local targetPlate = PlateFor("target")
  if targetPlate then
    local tUnit = targetPlate.namePlateUnitToken or (targetPlate.UnitFrame and targetPlate.UnitFrame.unit)
    testUnit = (Readable(tUnit) and type(tUnit) == "string") and tUnit or "target"
    testPlate = targetPlate
    local ov = GetOrCreateOverlay(targetPlate)
    AnchorOverlay(ov, targetPlate)
    PlayGlow(ov)
    ov:Show()
    ov:SetAlpha(1)
    if not IsEnabled() then evFrame:RegisterEvent("NAME_PLATE_UNIT_REMOVED") end
    C_Timer.After(5, function()
      if seq ~= testSeq then return end
      local prev, prevPlate = testUnit, testPlate
      testUnit, testPlate = nil, nil
      if IsEnabled() then
        if prev then RefreshUnit(prev) end
      else
        SafeHidePlateMarker(prevPlate)
        evFrame:UnregisterEvent("NAME_PLATE_UNIT_REMOVED")
      end
    end)
    return
  end

  local f = EnsureTestFrame()
  if f.marker then PlayGlow(f.marker) end
  f:Show()
  UpdateTestPreviewVisual()
  C_Timer.After(5, function()
    if seq ~= testSeq then return end
    if f.marker then StopGlow(f.marker) end
    f:Hide()
  end)
end

---------------------------------------------------------------------------
-- Diagnostics (/af executedebug)
---------------------------------------------------------------------------
function E:Debug()
  local tracked = 0
  for _ in pairs(activePlates) do tracked = tracked + 1 end
  local hasCreateCurve = (C_CurveUtil and C_CurveUtil.CreateCurve) and true or false
  local hasStep = (Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step ~= nil) and true or false
  local hasPct = UnitHealthPercent and true or false
  local curveBuilt = EnsureCurve() and true or false

  ns.Print(string.format(
    "Execute: enabled=%s threshold=%d%% offsetY=%+d players=%s npcs=%s lockPlates=%s enemyPlates=%s mode=%s tracked=%d",
    tostring(IsEnabled()),
    Threshold(),
    OffsetY(),
    tostring(ns.db and ns.db.execPlayers and true or false),
    tostring(ns.db and ns.db.execNPCs and true or false),
    tostring(IsLockEnabled()),
    tostring(GetEnemyPlatesCVar() or "?"),
    lastEvalMode,
    tracked
  ))
  print(string.format(
    "  API: CreateCurve=%s Step=%s UnitHealthPercent=%s curveBuilt=%s",
    tostring(hasCreateCurve), tostring(hasStep), tostring(hasPct), tostring(curveBuilt)
  ))

  if UnitExists("target") then
    local okAtk, canAtk = pcall(UnitCanAttack, "player", "target")
    local okDead, dead = pcall(UnitIsDeadOrGhost, "target")
    local okHp, hp = pcall(UnitHealth, "target")
    local hpSecret = okHp and issecret(hp) or false
    local pctSecret = false
    if hasPct then
      local okPct, p = pcall(UnitHealthPercent, "target")
      pctSecret = okPct and issecret(p) or false
    end
    local okPl, isPlayer = pcall(UnitIsPlayer, "target")
    local hasPlate = PlateFor("target") and true or false
    print(string.format(
      "  target: canAttack=%s dead=%s isPlayer=%s hpSecret=%s pctSecret=%s hasPlate=%s",
      okAtk and Readable(canAtk) and tostring(canAtk) or "secret",
      okDead and Readable(dead) and tostring(dead) or "secret",
      okPl and Readable(isPlayer) and tostring(isPlayer) or "secret",
      tostring(hpSecret), tostring(pctSecret), tostring(hasPlate)
    ))
  else
    print("  target: none")
  end
end
