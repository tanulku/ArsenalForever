-- ArsenalForever - Enemy Immunity Tracker
-- A 56x56 icon with a reverse cooldown swipe and countdown (10 -> 0) when your hostile
-- target activates a major immunity or defensive cooldown (Divine Shield, Ice Block, BoP,
-- Evasion, Deterrence, Shield Wall, Reflectors, Grounding Totem, etc.).
-- Fully secret-safe for WoW Forever (16001): uses readable auras first, then falls back to
-- Blizzard's BIG_DEFENSIVE filter + DurationObject passthrough when aura values are hidden.
-- Registers zero game events while disabled (0% CPU).

local _, ns = ...

local IM = {}
ns.Immunity = IM

local issecret = issecretvalue or function() return false end

local function Readable(v)
  return not issecret(v) and v ~= nil
end

local function CleanStr(v)
  if Readable(v) and type(v) == "string" and v ~= "" then return v end
  return nil
end

local function CleanNum(v)
  if Readable(v) and type(v) == "number" then return v end
  return nil
end

local function StripRank(name)
  if type(name) ~= "string" then return nil end
  local s = name:gsub("%s*%([^)]*%)$", "")
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  return s ~= "" and s or nil
end

local function SpellTex(id, fallback)
  if C_Spell and C_Spell.GetSpellTexture then
    local ok, tex = pcall(C_Spell.GetSpellTexture, id)
    if ok and Readable(tex) and tex ~= nil then return tex end
  end
  if GetSpellTexture then
    local ok, tex = pcall(GetSpellTexture, id)
    if ok and Readable(tex) and tex ~= nil then return tex end
  end
  return fallback
end

local function SpellName(id, fallback)
  if C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, id)
    local s = ok and CleanStr(name)
    if s then return s end
  end
  if GetSpellInfo then
    local ok, name = pcall(GetSpellInfo, id)
    local s = ok and CleanStr(name)
    if s then return s end
  end
  return fallback
end

---------------------------------------------------------------------------
-- Colors & curated Classic / Forever PvP immunity & defensive table
---------------------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\ArsenalForever\\Media\\"
local FONT = MEDIA .. "fonts\\ExpresswayFree.ttf"
local DEFAULT_FONT = "Fonts\\FRIZQT__.TTF"
local DEFAULT_Y = 130

local KIND_COLORS = {
  immune    = { 1.00, 0.78, 0.15, 1 },   -- gold: full immunity
  phys      = { 1.00, 0.45, 0.12, 1 },   -- amber-orange: physical immunity
  reflect   = { 0.35, 0.75, 1.00, 1 },   -- frost-cyan: spell absorb / reflect / CC immune
  cc        = { 0.35, 0.75, 1.00, 1 },
  defensive = { 0.90, 0.25, 0.20, 1 },   -- crimson: major dodge / DR
  ready     = { 0.30, 1.00, 0.35, 1 },   -- bright green: < 2.0s remaining
}

local DEFS = {
  -- Priority 1: Full Immunity
  { ids = { 642, 1020 },         name = "Divine Shield",                  tag = "IMMUNE",      kind = "immune",    prio = 1, icon = "Interface\\Icons\\Spell_Holy_DivineIntervention" },
  { ids = { 498, 5573 },         name = "Divine Protection",              tag = "IMMUNE",      kind = "immune",    prio = 1, icon = "Interface\\Icons\\Spell_Holy_Restoration" },
  { ids = { 11958, 27619, 45438 }, name = "Ice Block",                    tag = "IMMUNE",      kind = "immune",    prio = 1, icon = "Interface\\Icons\\Spell_Frost_Frost" },
  { ids = { 710, 18647 },        name = "Banish",                         tag = "IMMUNE",      kind = "immune",    prio = 1, harmful = true, icon = "Interface\\Icons\\Spell_Shadow_Cripple" },
  { ids = { 17624 },             name = "Flask of Petrification",         tag = "IMMUNE",      kind = "immune",    prio = 1, icon = "Interface\\Icons\\INV_Potion_26" },
  -- Priority 2: Physical Immunity
  { ids = { 1022, 5599, 10278 }, name = "Blessing of Protection",         tag = "PHYS IMMUNE", kind = "phys",      prio = 2, icon = "Interface\\Icons\\Spell_Holy_SealOfProtection" },
  { ids = { 3169 },              name = "Limited Invulnerability Potion", tag = "PHYS IMMUNE", kind = "phys",      prio = 2, icon = "Interface\\Icons\\INV_Potion_62" },
  -- Priority 3: Spell Absorb / Reflect / CC Immune
  { ids = { 8178 },              name = "Grounding Totem Effect",         tag = "ABSORB",      kind = "reflect",   prio = 3, icon = "Interface\\Icons\\Spell_Nature_GroundingTotem" },
  { ids = { 23097 },             name = "Gyrofreeze Ice Reflector",       tag = "REFLECT",     kind = "reflect",   prio = 3, icon = "Interface\\Icons\\Spell_Frost_FrostWard" },
  { ids = { 23131 },             name = "Hyper-Radiant Flame Reflector",  tag = "REFLECT",     kind = "reflect",   prio = 3, icon = "Interface\\Icons\\Spell_Fire_SealOfFire" },
  { ids = { 23132 },             name = "Ultra-Flash Shadow Reflector",   tag = "REFLECT",     kind = "reflect",   prio = 3, icon = "Interface\\Icons\\Spell_Shadow_AntiShadow" },
  { ids = { 6615 },              name = "Free Action",                    tag = "CC IMMUNE",   kind = "cc",        prio = 3, icon = "Interface\\Icons\\INV_Potion_04" },
  { ids = { 24364 },             name = "Living Action",                  tag = "CC IMMUNE",   kind = "cc",        prio = 3, icon = "Interface\\Icons\\INV_Potion_07" },
  -- Priority 4: Major Defensives
  { ids = { 5277 },              name = "Evasion",                        tag = "DODGE",       kind = "defensive", prio = 4, icon = "Interface\\Icons\\Spell_Shadow_ShadowWard" },
  { ids = { 19263 },             name = "Deterrence",                     tag = "DEFENSIVE",   kind = "defensive", prio = 4, icon = "Interface\\Icons\\Ability_Whirlwind" },
  { ids = { 871 },               name = "Shield Wall",                    tag = "75% DR",      kind = "defensive", prio = 4, icon = "Interface\\Icons\\Ability_Warrior_ShieldWall" },
  { ids = { 20230 },             name = "Retaliation",                    tag = "COUNTER",     kind = "defensive", prio = 4, icon = "Interface\\Icons\\Ability_Warrior_Challange" },
}

local BY_ID, BY_NAME, BY_NAME_HARMFUL = {}, {}, {}
local BY_NAME_EXACT, BY_NAME_EXACT_HARMFUL = {}, {}
local namesReady = false

local function BuildLookups()
  if namesReady then return end
  namesReady = true
  for _, def in ipairs(DEFS) do
    local map = def.harmful and BY_NAME_HARMFUL or BY_NAME
    local exact = def.harmful and BY_NAME_EXACT_HARMFUL or BY_NAME_EXACT
    exact[def.name] = def
    map[def.name:lower()] = def
    for _, id in ipairs(def.ids) do
      BY_ID[id] = def
      local loc = StripRank(SpellName(id))
      if loc then
        exact[loc] = def
        map[loc:lower()] = def
      end
    end
  end
end

local PREVIEWS = {
  { id = 642,   name = "Divine Shield",          tag = "IMMUNE",      kind = "immune",    dur = 10, icon = "Interface\\Icons\\Spell_Holy_DivineIntervention" },
  { id = 11958, name = "Ice Block",              tag = "IMMUNE",      kind = "immune",    dur = 10, icon = "Interface\\Icons\\Spell_Frost_Frost" },
  { id = 1022,  name = "Blessing of Protection", tag = "PHYS IMMUNE", kind = "phys",      dur = 10, icon = "Interface\\Icons\\Spell_Holy_SealOfProtection" },
  { id = 5277,  name = "Evasion",                tag = "DODGE",       kind = "defensive", dur = 15, icon = "Interface\\Icons\\Spell_Shadow_ShadowWard" },
  { id = 19263, name = "Deterrence",             tag = "DEFENSIVE",   kind = "defensive", dur = 10, icon = "Interface\\Icons\\Ability_Whirlwind" },
  { id = 871,   name = "Shield Wall",            tag = "75% DR",      kind = "defensive", dur = 10, icon = "Interface\\Icons\\Ability_Warrior_ShieldWall" },
}

---------------------------------------------------------------------------
-- Visual frame: 56x56 icon, glow, reverse radial swipe & countdown
---------------------------------------------------------------------------
local holder = CreateFrame("Frame", "ArsenalForeverImmunity", UIParent, "BackdropTemplate")
holder:SetSize(56, 56)
holder:SetPoint("CENTER", UIParent, "CENTER", 0, DEFAULT_Y)
holder:SetFrameStrata("FULLSCREEN_DIALOG")
holder:SetFrameLevel(100)
holder:SetClampedToScreen(true)
holder:SetMovable(true)
holder:EnableMouse(false)
holder:RegisterForDrag("LeftButton")
holder:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
holder:SetBackdropBorderColor(unpack(KIND_COLORS.immune))
holder:Hide()

local glow = holder:CreateTexture(nil, "BACKGROUND")
glow:SetTexture(MEDIA .. "glow.tga")
glow:SetPoint("TOPLEFT", -16, 16)
glow:SetPoint("BOTTOMRIGHT", 16, -16)
glow:SetBlendMode("ADD")
glow:SetVertexColor(1, 0.78, 0.15, 0.55)

local icon = holder:CreateTexture(nil, "ARTWORK")
icon:SetPoint("TOPLEFT", 2, -2)
icon:SetPoint("BOTTOMRIGHT", -2, 2)
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

local cd = CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
cd:SetAllPoints(icon)
cd:SetReverse(true)
cd:SetDrawEdge(true)
cd:SetDrawBling(false)
if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end

local textLayer = CreateFrame("Frame", nil, holder)
textLayer:SetAllPoints()
textLayer:SetFrameLevel(cd:GetFrameLevel() + 5)

local function SetFace(fs, size, flags)
  fs:SetFont(FONT, size, flags)
  if not fs:GetFont() then fs:SetFont(DEFAULT_FONT, size, flags) end
end

local countText = textLayer:CreateFontString(nil, "OVERLAY")
SetFace(countText, 24, "THICKOUTLINE")
countText:SetPoint("CENTER", 0, 0)
countText:SetTextColor(1, 1, 1, 1)

local tagText = textLayer:CreateFontString(nil, "OVERLAY")
SetFace(tagText, 10, "OUTLINE")
tagText:SetPoint("BOTTOM", icon, "TOP", 0, 3)
tagText:SetTextColor(1, 0.78, 0.15, 1)

local nameText = textLayer:CreateFontString(nil, "OVERLAY")
SetFace(nameText, 11, "OUTLINE")
nameText:SetPoint("TOP", icon, "BOTTOM", 0, -3)
nameText:SetTextColor(1, 0.88, 0.55, 1)

local drag = CreateFrame("Frame", nil, holder, "BackdropTemplate")
drag:SetAllPoints(holder)
drag:SetFrameLevel(textLayer:GetFrameLevel() + 5)
drag:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
drag:SetBackdropColor(0.1, 0.4, 0.8, 0.35)
drag:SetBackdropBorderColor(0.4, 0.7, 1, 0.9)
drag.label = drag:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
drag.label:SetPoint("TOP", drag, "BOTTOM", 0, -18)
drag.label:SetText("Immunity icon: drag me")
drag:Hide()

---------------------------------------------------------------------------
-- State, positioning & dragging
---------------------------------------------------------------------------
local active = false
local unlocked = false
local moving = false
local previewIndex = 0
local isPreview = false
local isSecretMode = false
local activeEnd = nil
local activeDef, activeAuraInstanceID = nil, nil
local readyTint = false
local lastShownCount = nil
local onUpdateActive = false
local countdownAccum = 0
local scanPending = false
local OnUpdateCountdown

local function SetCountdownActive(on)
  on = on and true or false
  if on == onUpdateActive then return end
  onUpdateActive = on
  countdownAccum = 0
  holder:SetScript("OnUpdate", on and OnUpdateCountdown or nil)
end

local function ApplyPosition()
  local s = holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
  local p = ns.db and ns.db.immunePos
  holder:ClearAllPoints()
  if p and p[1] and p[2] then
    holder:SetPoint("CENTER", UIParent, "BOTTOMLEFT", p[1] / s, p[2] / s)
  else
    holder:SetPoint("CENTER", UIParent, "CENTER", 0, DEFAULT_Y / s)
  end
end

local function UpdateMouse()
  local want = unlocked or moving or (IsShiftKeyDown and IsShiftKeyDown() and holder:IsVisible()) or false
  holder:EnableMouse(want)
end

holder:SetScript("OnDragStart", function(self)
  if not (unlocked or (IsShiftKeyDown and IsShiftKeyDown())) then return end
  moving = true
  self:StartMoving()
end)

holder:SetScript("OnDragStop", function(self)
  if not moving then return end
  moving = false
  self:StopMovingOrSizing()
  if ns.db then
    local x, y = self:GetCenter()
    local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if x and y then
      ns.db.immunePos = { ns.SnapX(x * s), y * s }
    end
  end
  ApplyPosition()
  UpdateMouse()
end)

local shiftFrame = CreateFrame("Frame")
shiftFrame:SetScript("OnEvent", function()
  if not unlocked and not moving and not holder:IsVisible() then return end
  UpdateMouse()
end)

holder:SetScript("OnHide", function(self)
  if moving then self:GetScript("OnDragStop")(self) end
  UpdateMouse()
  if not unlocked then shiftFrame:UnregisterAllEvents() end
end)
holder:SetScript("OnShow", function()
  UpdateMouse()
  if active then pcall(shiftFrame.RegisterEvent, shiftFrame, "MODIFIER_STATE_CHANGED") end
end)

local function ApplyKindColor(kind)
  local c = KIND_COLORS[kind] or KIND_COLORS.immune
  holder:SetBackdropBorderColor(c[1], c[2], c[3], 1)
  glow:SetVertexColor(c[1], c[2], c[3], 0.55)
  tagText:SetTextColor(c[1], c[2], c[3], 1)
end

local function ClearDisplay()
  isPreview = false
  isSecretMode = false
  activeEnd = nil
  activeDef, activeAuraInstanceID = nil, nil
  readyTint = false
  lastShownCount = nil
  SetCountdownActive(false)
  cd:Clear()
  countText:SetText("")
  tagText:SetText("")
  nameText:SetText("")
  if not unlocked then
    holder:Hide()
  end
end

---------------------------------------------------------------------------
-- Live aura scanner (readable Pass 1 + Forever BIG_DEFENSIVE Pass 2)
---------------------------------------------------------------------------
local function MatchEntry(spellID, name, harmful)
  local id = CleanNum(spellID)
  if id and BY_ID[id] then
    local d = BY_ID[id]
    if (d.harmful and true or false) == (harmful and true or false) then
      return d
    end
  end
  local clean = CleanStr(name)
  if not clean then return nil end
  local exact = harmful and BY_NAME_EXACT_HARMFUL or BY_NAME_EXACT
  local hit = exact[clean]
  if hit then return hit end
  local s = clean:find("(", 1, true) and StripRank(clean) or clean
  if s then
    hit = exact[s]
    if hit then return hit end
    local map = harmful and BY_NAME_HARMFUL or BY_NAME
    return map[s:lower()]
  end
  return nil
end

local timelessAuraScratch = {}

local function ScanFilter(filter, harmful)
  local best, bestTex, bestName, bestStart, bestDur, bestEnd
  local bestSecretDef, bestSecretAura
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for i = 1, 40 do
      local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, filter)
      if not ok or aura == nil then break end
      if not issecret(aura) and type(aura) == "table" then
        local def = MatchEntry(aura.spellId, aura.name, harmful)
        if def then
          local dur = CleanNum(aura.duration)
          local exp = CleanNum(aura.expirationTime)
          if dur and exp and dur > 0 and exp > GetTime() then
            if not best or def.prio < best.prio then
              best = def
              bestTex = (Readable(aura.icon) and aura.icon) or SpellTex(def.ids[1], def.icon)
              bestName = CleanStr(aura.name) or def.name
              bestDur = dur
              bestEnd = exp
              bestStart = exp - dur
            end
          elseif not bestSecretDef or def.prio < bestSecretDef.prio then
            bestSecretDef = def
            bestSecretAura = aura
          end
        end
      end
    end
  elseif (harmful and UnitDebuff) or (not harmful and UnitBuff) then
    local fn = harmful and UnitDebuff or UnitBuff
    for i = 1, 40 do
      local ok, name, tex, _, _, dur, exp, _, _, _, spellID = pcall(fn, "target", i)
      if not ok or name == nil then break end
      local def = MatchEntry(spellID, name, harmful)
      if def and (not best or def.prio < best.prio) then
        local cDur = CleanNum(dur)
        local cExp = CleanNum(exp)
        if cDur and cExp and cDur > 0 and cExp > GetTime() then
          best = def
          bestTex = (Readable(tex) and tex) or SpellTex(def.ids[1], def.icon)
          bestName = CleanStr(name) or def.name
          bestDur = cDur
          bestEnd = cExp
          bestStart = cExp - cDur
        elseif not bestSecretDef or def.prio < bestSecretDef.prio then
          bestSecretDef = def
          timelessAuraScratch.icon = tex
          timelessAuraScratch.name = name
          timelessAuraScratch.auraInstanceID = nil
          bestSecretAura = timelessAuraScratch
        end
      end
    end
  end
  return best, bestTex, bestName, bestStart, bestDur, bestEnd, bestSecretDef, bestSecretAura
end

local function ShowReadable(def, tex, name, startT, dur, expT)
  if not isSecretMode and activeDef == def and activeEnd and math.abs(activeEnd - expT) < 0.05 and holder:IsShown() then
    return
  end
  isSecretMode = false
  activeDef = def
  activeAuraInstanceID = nil
  activeEnd = expT
  readyTint = false
  lastShownCount = nil
  ApplyKindColor(def.kind)
  if not pcall(icon.SetTexture, icon, tex or def.icon) then icon:SetTexture(def.icon) end
  if not pcall(nameText.SetText, nameText, name or def.name) then nameText:SetText(def.name) end
  tagText:SetText(def.tag)
  if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
  cd:SetReverse(true)
  pcall(cd.SetCooldown, cd, startT, dur)
  local rem = expT - GetTime()
  if rem < 2.0 then
    readyTint = true
    ApplyKindColor("ready")
    countText:SetTextColor(KIND_COLORS.ready[1], KIND_COLORS.ready[2], KIND_COLORS.ready[3], 1)
    countText:SetFormattedText("%.1f", math.max(0, rem))
  elseif rem < 3.0 then
    countText:SetTextColor(1, 1, 1, 1)
    countText:SetFormattedText("%.1f", rem)
  else
    countText:SetTextColor(1, 1, 1, 1)
    countText:SetFormattedText("%d", math.ceil(rem))
  end
  SetCountdownActive(true)
  holder:Show()
end

local function ShowSecretMatched(def, aura)
  local instID = aura and Readable(aura.auraInstanceID) and aura.auraInstanceID or nil
  if isSecretMode and activeDef == def and activeAuraInstanceID == instID and holder:IsShown() then
    return
  end
  isSecretMode = true
  activeDef = def
  activeAuraInstanceID = instID
  activeEnd = nil
  readyTint = false
  lastShownCount = nil
  SetCountdownActive(false)
  ApplyKindColor(def.kind)
  local tex = (Readable(aura.icon) and aura.icon) or SpellTex(def.ids[1], def.icon)
  if not pcall(icon.SetTexture, icon, tex) then icon:SetTexture(def.icon) end
  nameText:SetText(CleanStr(aura.name) or def.name)
  tagText:SetText(def.tag)
  countText:SetText("")
  cd:Clear()
  if C_UnitAuras and C_UnitAuras.GetAuraDuration and cd.SetCooldownFromDurationObject and aura.auraInstanceID ~= nil then
    local okD, durObj = pcall(C_UnitAuras.GetAuraDuration, "target", aura.auraInstanceID)
    if okD and durObj then
      if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(false) end
      cd:SetReverse(true)
      pcall(cd.SetCooldownFromDurationObject, cd, durObj)
    end
  end
  holder:Show()
end

local function ShowSecretBigDefensive(aura)
  local instID = aura and Readable(aura.auraInstanceID) and aura.auraInstanceID or nil
  if isSecretMode and activeDef == "BIG_DEFENSIVE" and instID ~= nil and activeAuraInstanceID == instID and holder:IsShown() then
    return
  end
  isSecretMode = true
  activeDef = "BIG_DEFENSIVE"
  activeAuraInstanceID = instID
  activeEnd = nil
  readyTint = false
  lastShownCount = nil
  SetCountdownActive(false)
  ApplyKindColor("defensive")
  if not pcall(icon.SetTexture, icon, aura.icon) then icon:SetTexture("Interface\\Icons\\Spell_Holy_DivineIntervention") end
  if not pcall(nameText.SetText, nameText, aura.name) then nameText:SetText("") end
  tagText:SetText("DEFENSIVE")
  countText:SetText("")
  cd:Clear()
  if C_UnitAuras and C_UnitAuras.GetAuraDuration and cd.SetCooldownFromDurationObject and aura.auraInstanceID ~= nil then
    local okD, durObj = pcall(C_UnitAuras.GetAuraDuration, "target", aura.auraInstanceID)
    if okD and durObj then
      if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(false) end
      cd:SetReverse(true)
      pcall(cd.SetCooldownFromDurationObject, cd, durObj)
    end
  end
  holder:Show()
end

local function ShowUnlockedPreview()
  local p = PREVIEWS[1]
  icon:SetTexture(SpellTex(p.id, p.icon))
  tagText:SetText(p.tag)
  nameText:SetText(p.name)
  countText:SetTextColor(1, 1, 1, 1)
  countText:SetText("10")
  ApplyKindColor(p.kind)
  holder:Show()
end

local function TargetHostile()
  if not UnitExists then return false end
  local okE, exists = pcall(UnitExists, "target")
  if not okE or not Readable(exists) or not exists then return false end
  if UnitCanAttack then
    local okA, hostile = pcall(UnitCanAttack, "player", "target")
    if okA and Readable(hostile) and hostile then return true end
  end
  if UnitIsEnemy then
    local okN, enemy = pcall(UnitIsEnemy, "player", "target")
    if okN and Readable(enemy) and enemy then return true end
  end
  return false
end

local BIG_DEF_FILTERS = { "HELPFUL|BIG_DEFENSIVE", "BIG_DEFENSIVE" }

local function FindBigDefensiveAura()
  if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
  for _, filter in ipairs(BIG_DEF_FILTERS) do
    for i = 1, 10 do
      local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, filter)
      if not ok or aura == nil then break end
      if not issecret(aura) and type(aura) == "table" then
        return aura
      end
    end
  end
  return nil
end

local function Scan()
  if isPreview or unlocked then return end
  if not (ns.db and ns.db.enemyImmune) or not TargetHostile() then
    ClearDisplay()
    return
  end
  BuildLookups()
  local d1, t1, n1, s1, du1, e1, sd1, sa1 = ScanFilter("HELPFUL", false)
  if not (d1 and d1.prio == 1) then
    local d2, t2, n2, s2, du2, e2, sd2, sa2 = ScanFilter("HARMFUL", true)
    if d2 and (not d1 or d2.prio < d1.prio) then
      d1, t1, n1, s1, du1, e1 = d2, t2, n2, s2, du2, e2
    end
    if sd2 and (not sd1 or sd2.prio < sd1.prio) then
      sd1, sa1 = sd2, sa2
    end
  end
  if d1 and (not sd1 or d1.prio <= sd1.prio) then
    ShowReadable(d1, t1, n1, s1, du1, e1)
    return
  end
  if sd1 and sa1 then
    ShowSecretMatched(sd1, sa1)
    return
  end
  -- WoW Forever secret-safe fallback for instanced PvP (BGs/Arenas)
  local bigAura = FindBigDefensiveAura()
  if bigAura then
    local matched = MatchEntry(bigAura.spellId, bigAura.name, false)
    if matched then
      ShowSecretMatched(matched, bigAura)
    else
      ShowSecretBigDefensive(bigAura)
    end
    return
  end
  ClearDisplay()
end

OnUpdateCountdown = function(_, elapsed)
  if isSecretMode or not activeEnd then
    SetCountdownActive(false)
    return
  end
  countdownAccum = countdownAccum + (elapsed or 0)
  if countdownAccum < 0.08 then return end
  countdownAccum = 0
  local rem = activeEnd - GetTime()
  if rem <= 0 then
    ClearDisplay()
    if unlocked then
      ShowUnlockedPreview()
    elseif active then
      Scan()
    end
    return
  end
  if rem < 2.0 then
    if not readyTint then
      readyTint = true
      ApplyKindColor("ready")
      countText:SetTextColor(KIND_COLORS.ready[1], KIND_COLORS.ready[2], KIND_COLORS.ready[3], 1)
    end
    local key = math.floor(rem * 10 + 0.5)
    if key ~= lastShownCount then
      lastShownCount = key
      countText:SetFormattedText("%.1f", rem)
    end
  elseif rem < 3.0 then
    local key = math.floor(rem * 10 + 0.5)
    if key ~= lastShownCount then
      lastShownCount = key
      countText:SetFormattedText("%.1f", rem)
    end
  else
    local key = math.ceil(rem)
    if key ~= lastShownCount then
      lastShownCount = key
      countText:SetFormattedText("%d", key)
    end
  end
end

---------------------------------------------------------------------------
-- Events (registered only while enemyImmune is enabled)
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
  if isPreview or unlocked then return end
  if event == "UNIT_AURA" then
    if scanPending then return end
    if C_Timer and C_Timer.After then
      scanPending = true
      C_Timer.After(0.06, function()
        scanPending = false
        if active and not isPreview and not unlocked then Scan() end
      end)
    else
      Scan()
    end
  else
    scanPending = false
    Scan()
  end
end)

local function Register(on)
  on = on and true or false
  if on == active then return end
  active = on
  scanPending = false
  events:UnregisterAllEvents()
  shiftFrame:UnregisterAllEvents()
  if not on then return end
  pcall(events.RegisterUnitEvent, events, "UNIT_AURA", "target")
  pcall(events.RegisterEvent, events, "PLAYER_TARGET_CHANGED")
  if unlocked or holder:IsShown() then
    pcall(shiftFrame.RegisterEvent, shiftFrame, "MODIFIER_STATE_CHANGED")
  end
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function IM:Test()
  previewIndex = (previewIndex % #PREVIEWS) + 1
  local p = PREVIEWS[previewIndex]
  local now = GetTime()
  isPreview = true
  holder:SetScale((ns.db and ns.db.scale) or 1)
  ApplyPosition()
  local tex = SpellTex(p.id, p.icon)
  local label = StripRank(SpellName(p.id, p.name)) or p.name
  ShowReadable(p, tex, label, now, p.dur, now + p.dur)
end

function IM:SetUnlocked(on)
  unlocked = on and true or false
  drag:SetShown(unlocked)
  if unlocked then
    pcall(shiftFrame.RegisterEvent, shiftFrame, "MODIFIER_STATE_CHANGED")
    holder:SetScale((ns.db and ns.db.scale) or 1)
    ApplyPosition()
    if not activeEnd then
      ShowUnlockedPreview()
    else
      holder:Show()
    end
  else
    if not active then shiftFrame:UnregisterAllEvents() end
    if isPreview then
      UpdateMouse()
    else
      ClearDisplay()
      if active then Scan() end
    end
  end
  UpdateMouse()
end

function IM:ResetPosition()
  if ns.db then ns.db.immunePos = nil end
  ApplyPosition()
end

function IM:ApplySettings()
  holder:SetScale((ns.db and ns.db.scale) or 1)
  ApplyPosition()
  Register(ns.db and ns.db.enemyImmune)
  if not (ns.db and ns.db.enemyImmune) then
    if not isPreview and not unlocked then ClearDisplay() end
  else
    Scan()
  end
end

function IM:Debug()
  local hostile = TargetHostile()
  local readable, secret = 0, 0
  if hostile and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for i = 1, 40 do
      local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HELPFUL")
      if not ok or aura == nil then break end
      if issecret(aura) or type(aura) ~= "table" then
        secret = secret + 1
      elseif issecret(aura.spellId) or issecret(aura.expirationTime) then
        secret = secret + 1
      else
        readable = readable + 1
      end
    end
  end
  local bigDef = "none"
  if hostile and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for _, filter in ipairs(BIG_DEF_FILTERS) do
      local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", 1, filter)
      if ok and aura ~= nil then
        bigDef = filter .. ":" .. (issecret(aura) and "<secret>" or (CleanStr(aura.name) or "present"))
        break
      end
    end
  end
  ns.Print(string.format("Immunity: enabled=%s hostileTarget=%s readableBuffs=%d secretBuffs=%d bigDefensive=%s preview=%s",
    tostring(ns.db and ns.db.enemyImmune or false), tostring(hostile), readable, secret, bigDef, tostring(isPreview)))
end
