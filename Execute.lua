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

local DEFAULT_STYLE = "skull"
local STYLES = {
  skull = {
    label = "Execute Skull",
    texture = "Interface\\AddOns\\ArsenalForever\\Media\\skull",
    texCoord = { 0, 1, 0, 1 },
    iconSize = 40,
    glowSize = 68,
    glowColor = { 1.0, 0.14, 0.08, 0.95 },
  },
  cross = {
    label = "Red X",
    texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcons",
    raidIndex = 7, -- Raid Cross (Red X)
    texCoord = { 0.5, 0.75, 0.5, 1.0 },
    iconSize = 32,
    glowSize = 54,
    glowColor = { 1.0, 0.18, 0.12, 0.75 },
  },
}

local function ActiveStyle()
  local key = (ns.db and ns.db.execStyle) or DEFAULT_STYLE
  return STYLES[key] or STYLES[DEFAULT_STYLE], STYLES[key] and key or DEFAULT_STYLE
end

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
local testUnit, testSeq, testFrame = nil, 0, nil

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

local function ApplyStyleToVisual(holder, style)
  holder:SetSize(style.iconSize, style.iconSize)
  holder.glow:SetSize(style.glowSize, style.glowSize)
  holder.glow:SetVertexColor(unpack(style.glowColor))

  holder.icon:SetSize(style.iconSize, style.iconSize)
  if not pcall(holder.icon.SetTexture, holder.icon, style.texture, "CLAMP", "CLAMP", "TRILINEAR") then
    holder.icon:SetTexture(style.texture)
  end
  local applied = false
  if style.raidIndex and SetRaidTargetIconTexture then
    applied = pcall(SetRaidTargetIconTexture, holder.icon, style.raidIndex)
  end
  if not applied then
    if style.texCoord then
      holder.icon:SetTexCoord(unpack(style.texCoord))
    else
      holder.icon:SetTexCoord(0, 1, 0, 1)
    end
  end
  local ic = style.iconColor
  if ic then
    holder.icon:SetVertexColor(ic[1], ic[2], ic[3], ic[4] or 1)
  else
    holder.icon:SetVertexColor(1, 1, 1, 1)
  end
end

local function BuildMarkerVisual(parent, style)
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
  ag:Play()

  local icon = parent:CreateTexture(nil, "OVERLAY")
  icon:SetPoint("CENTER", parent, "CENTER", 0, 0)
  if icon.SetSnapToPixelGrid then icon:SetSnapToPixelGrid(false) end

  parent.glow = glow
  parent.glowAnim = ag
  parent.icon = icon
  ApplyStyleToVisual(parent, style)
end

local function GetOrCreateOverlay(plate)
  local style, styleKey = ActiveStyle()
  local ov = plate.ArsenalExecuteMarker
  if ov then
    if ov.appliedStyle ~= styleKey then
      ApplyStyleToVisual(ov, style)
      ov.appliedStyle = styleKey
    end
    return ov
  end

  ov = CreateFrame("Frame", nil, plate)
  ov:SetSize(style.iconSize, style.iconSize)
  ov:SetFrameStrata("HIGH")
  ov:SetFrameLevel(200)
  if ov.SetFixedFrameStrata then ov:SetFixedFrameStrata(true) end
  if ov.SetFixedFrameLevel then ov:SetFixedFrameLevel(true) end
  ov:EnableMouse(false)
  BuildMarkerVisual(ov, style)
  ov.appliedStyle = styleKey
  ov:SetAlpha(0)
  ov:Hide()

  plate.ArsenalExecuteMarker = ov
  createdOverlays[plate] = ov
  return ov
end

local function AnchorOverlay(ov, plate)
  local yOff = BASE_Y + OffsetY()
  local target = plate
  local nem = plate.ArsenalNemesisMarker
  local nemShown = nem and nem.IsShown and nem:IsShown()
  if Readable(nemShown) and nemShown then
    target = nem
  else
    local name = plate.UnitFrame and plate.UnitFrame.name
    local nameShown = name and name.IsShown and name:IsShown()
    if Readable(nameShown) and nameShown then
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
    local show = (hp > 0) and ((hp / hpMax) <= (Threshold() / 100))
    ov:SetAlpha(show and 1 or 0)
    lastEvalMode = "readable"
    return true
  end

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
    ov:SetAlpha(0)
    return
  end
  local nem = plate.ArsenalNemesisMarker
  local rawNemShown = nem and nem.IsShown and nem:IsShown()
  local nemShown = (Readable(rawNemShown) and rawNemShown) and true or false
  if nemShown ~= (ov.anchorRef == nem and nem ~= nil) then
    AnchorOverlay(ov, plate)
  end
  if not ov:IsShown() then ov:Show() end
  EvaluateAlpha(unit, ov)
end

local function HideAll()
  for plate, ov in pairs(createdOverlays) do
    local frame = ov or (plate and not (plate.IsForbidden and plate:IsForbidden()) and plate.ArsenalExecuteMarker)
    if frame then
      frame:SetAlpha(0)
      frame:Hide()
    end
  end
  wipe(activePlates)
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
    if testUnit == arg1 then testUnit = nil end
    local plate = activePlates[arg1] or PlateFor(arg1)
    if plate and plate.ArsenalExecuteMarker then
      plate.ArsenalExecuteMarker:SetAlpha(0)
      plate.ArsenalExecuteMarker:Hide()
    end
    activePlates[arg1] = nil
  elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
    if Readable(arg1) and activePlates[arg1] then
      RefreshHealthOnly(arg1)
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
  local style, styleKey = ActiveStyle()
  if testUnit then
    local plate = PlateFor(testUnit)
    if plate and plate.ArsenalExecuteMarker then
      ApplyStyleToVisual(plate.ArsenalExecuteMarker, style)
      plate.ArsenalExecuteMarker.appliedStyle = styleKey
      AnchorOverlay(plate.ArsenalExecuteMarker, plate)
    end
  end
  if testFrame and testFrame:IsShown() then
    local yShift = math.max(-20, math.min(36, OffsetY()))
    if testFrame.marker then
      ApplyStyleToVisual(testFrame.marker, style)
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

local lastExecSig
function E:ApplySettings()
  local db = ns.db
  local sig = table.concat({
    tostring(db and db.execPlayers and true or false),
    tostring(db and db.execNPCs and true or false),
    tostring(Threshold()),
    tostring(OffsetY()),
    tostring(IsLockEnabled()),
    tostring((db and db.execStyle) or DEFAULT_STYLE),
  }, ":")
  local changed = (sig ~= lastExecSig)
  lastExecSig = sig
  EnsureCurve()
  UpdateTestPreviewVisual()
  if changed or lockPending then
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
  else
    evFrame:UnregisterAllEvents()
    testUnit = nil
    HideAll()
    lastEvalMode = "disabled"
  end
end

---------------------------------------------------------------------------
-- 5-second preview: real target nameplate if visible, otherwise sample frame
---------------------------------------------------------------------------
local function EnsureTestFrame()
  if testFrame then return testFrame end
  local style = ActiveStyle()
  local f = CreateFrame("Frame", "ArsenalForeverExecutePreview", UIParent)
  f:SetSize(180, 56)
  f:SetPoint("TOP", UIParent, "CENTER", 0, 120)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetFrameLevel(100)
  f:EnableMouse(false)

  local markerHolder = CreateFrame("Frame", nil, f)
  markerHolder:SetSize(style.iconSize, style.iconSize)
  markerHolder:SetPoint("CENTER", f, "CENTER", 0, 6)
  BuildMarkerVisual(markerHolder, style)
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
  local style = ActiveStyle()

  -- Hide previous standalone preview before showing a new one.
  if testFrame then testFrame:Hide() end
  if testUnit then
    local oldUnit = testUnit
    testUnit = nil
    if IsEnabled() then
      RefreshUnit(oldUnit)
    else
      local oldPlate = PlateFor(oldUnit)
      if oldPlate and oldPlate.ArsenalExecuteMarker then
        oldPlate.ArsenalExecuteMarker:SetAlpha(0)
        oldPlate.ArsenalExecuteMarker:Hide()
      end
    end
  end

  local targetPlate = PlateFor("target")
  if targetPlate then
    local tUnit = targetPlate.namePlateUnitToken or (targetPlate.UnitFrame and targetPlate.UnitFrame.unit)
    testUnit = (Readable(tUnit) and type(tUnit) == "string") and tUnit or "target"
    local ov = GetOrCreateOverlay(targetPlate)
    AnchorOverlay(ov, targetPlate)
    ov:Show()
    ov:SetAlpha(1)
    C_Timer.After(5, function()
      if seq ~= testSeq then return end
      local prev = testUnit
      testUnit = nil
      if IsEnabled() then
        RefreshUnit(prev)
      elseif targetPlate.ArsenalExecuteMarker then
        targetPlate.ArsenalExecuteMarker:SetAlpha(0)
        targetPlate.ArsenalExecuteMarker:Hide()
      end
    end)
    return
  end

  local f = EnsureTestFrame()
  ApplyStyleToVisual(f.marker, style)
  f:Show()
  UpdateTestPreviewVisual()
  C_Timer.After(5, function()
    if seq ~= testSeq then return end
    f:Hide()
  end)
end

---------------------------------------------------------------------------
-- Diagnostics (/af executedebug)
---------------------------------------------------------------------------
function E:Debug()
  local _, styleKey = ActiveStyle()
  local tracked = 0
  for _ in pairs(activePlates) do tracked = tracked + 1 end
  local hasCreateCurve = (C_CurveUtil and C_CurveUtil.CreateCurve) and true or false
  local hasStep = (Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step ~= nil) and true or false
  local hasPct = UnitHealthPercent and true or false
  local curveBuilt = EnsureCurve() and true or false

  ns.Print(string.format(
    "Execute: enabled=%s threshold=%d%% offsetY=%+d players=%s npcs=%s lockPlates=%s enemyPlates=%s style=%s mode=%s tracked=%d",
    tostring(IsEnabled()),
    Threshold(),
    OffsetY(),
    tostring(ns.db and ns.db.execPlayers and true or false),
    tostring(ns.db and ns.db.execNPCs and true or false),
    tostring(IsLockEnabled()),
    tostring(GetEnemyPlatesCVar() or "?"),
    styleKey,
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
