-- ArsenalForever - Hunter Smart Pet Autocast (Hunter-only tab)
-- Completely inactive (0 frames, 0 events, 0% CPU) on non-Hunter characters.
-- WoW Forever (16001) blocks addons from flipping pet autocast from timers or events,
-- so this module performs 100% read-only detection and offers:
--   1. One-click SecureActionButtonTemplate prompt (ArsenalForeverPetFixBtn) out of combat
--      running /petautocastoff & /petautocaston directly on your click (Right-click to dismiss).
--   2. Hidden macro target (/click ArsenalForeverPetSyncBtn) kept in sync for your current zone.
--   3. Non-secure mid-combat warning banner (ArsenalForeverGrowlWarn) if Growl is ON in PvP/Dungeons.

local ADDON, ns = ...

local H = {}
ns.Hunter = H

local issecret = issecretvalue or function() return false end

local function Readable(v)
  return not issecret(v) and v ~= nil
end

local _, playerClass = UnitClass("player")
local IS_HUNTER = Readable(playerClass) and playerClass == "HUNTER" or false

function H:IsHunter()
  return IS_HUNTER
end

-- Non-Hunter fast exit: zero frames, zero event handlers, zero tables, 0% CPU.
if not IS_HUNTER then
  function H:ApplySettings() end
  function H:StatusText() return "" end
  function H:TestGrowlWarn() end
  function H:GetBindActions() return {} end
  function H:FormatKey() return "Not bound" end
  function H:GetBinding() return "" end
  function H:SetBinding() return false end
  function H:ApplyShiftScrollPreset() return false end
  function H:ClearAllBindings() return false end
  function H:BindSummary() return "" end
  function H:HelperStatusText() return "" end
  function H:PreviewDungeonBar() end
  function H:Debug()
    ns.Print("Hunter module is inactive on this class (" .. tostring(Readable(playerClass) and playerClass or "unknown") .. ").")
  end
  return
end

---------------------------------------------------------------------------
-- Constants & spell matching (ID + localized name fallback covers all ranks)
---------------------------------------------------------------------------
local GROWL_BASE = 2649
local GROWL_IDS = {
  [2649] = true, [14916] = true, [14917] = true, [14918] = true,
  [14919] = true, [14920] = true, [14921] = true,
}

local BITE_BASE = 17253
local BITE_IDS = {
  [17253] = true, [17255] = true, [17256] = true, [17257] = true,
  [17258] = true, [17259] = true, [17260] = true, [17261] = true, [27050] = true,
}

local CLAW_BASE = 16827
local CLAW_IDS = {
  [16827] = true, [16828] = true, [16829] = true, [16830] = true,
  [16831] = true, [16832] = true, [16833] = true, [16834] = true, [27049] = true,
}

local DISMISS_ID = 2641
local EYES_ID = 1002

local FONT = "Interface\\AddOns\\ArsenalForever\\Media\\fonts\\ExpresswayFree.ttf"
local URGENT_BORDER = { 0.90, 0.28, 0.12, 1 }
local URGENT_HOVER = { 1.00, 0.45, 0.22, 1 }
local URGENT_TITLE = { 1.00, 0.35, 0.15 }
local ADVISORY_BORDER = { 0.85, 0.68, 0.25, 1 }
local ADVISORY_HOVER = { 1.00, 0.85, 0.45, 1 }
local ADVISORY_TITLE = { 0.96, 0.84, 0.45 }
local BG_URGENT_LO = CreateColor(0.145, 0.070, 0.055, 0.92)
local BG_URGENT_HI = CreateColor(0.045, 0.030, 0.030, 0.92)
local BG_ADVISORY_LO = CreateColor(0.125, 0.105, 0.060, 0.92)
local BG_ADVISORY_HI = CreateColor(0.045, 0.040, 0.030, 0.92)
local WARN_HOLD, WARN_FADE = 2.2, 0.8
local WARN_COOLDOWN = 15
local MAX_RETRIES = 3

local function SpellName(id, fallback)
  if C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, id)
    if ok and Readable(name) and type(name) == "string" and name ~= "" then return name end
  end
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, id)
    if ok and not issecret(info) and type(info) == "table" and Readable(info.name) and type(info.name) == "string" and info.name ~= "" then
      return info.name
    end
  end
  if GetSpellInfo then
    local ok, name = pcall(GetSpellInfo, id)
    if ok and Readable(name) and type(name) == "string" and name ~= "" then return name end
  end
  return fallback
end

local function StripRank(name)
  if type(name) ~= "string" then return nil end
  local s = name:gsub("%s*%([^)]*%)$", "")
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  return s ~= "" and s or nil
end

local growlName, biteName, clawName = "Growl", "Bite", "Claw"
local growlLower, biteLower, clawLower = "growl", "bite", "claw"
local dismissName, eyesName = "Dismiss Pet", "Eyes of the Beast"

local spellNamesReady = false

local function RefreshSpellNames(force)
  if spellNamesReady and not force then return end
  local g = StripRank(SpellName(GROWL_BASE))
  local b = StripRank(SpellName(BITE_BASE))
  local c = StripRank(SpellName(CLAW_BASE))
  local d = StripRank(SpellName(DISMISS_ID))
  local e = StripRank(SpellName(EYES_ID))
  if g then growlName = g; growlLower = g:lower() end
  if b then biteName = b; biteLower = b:lower() end
  if c then clawName = c; clawLower = c:lower() end
  if d then dismissName = d end
  if e then eyesName = e end
  if g and b and c and d and e then spellNamesReady = true end
end

local function MatchAbility(name, spellID)
  if type(spellID) == "number" then
    if GROWL_IDS[spellID] then return "growl" end
    if BITE_IDS[spellID] then return "bite" end
    if CLAW_IDS[spellID] then return "claw" end
  end
  local base = StripRank(name)
  if base then
    local lo = base:lower()
    if lo == growlLower or lo == "growl" then return "growl" end
    if lo == biteLower or lo == "bite" then return "bite" end
    if lo == clawLower or lo == "claw" then return "claw" end
  end
  return nil
end

---------------------------------------------------------------------------
-- Zone & pet state helpers (100% read-only & secret-safe)
---------------------------------------------------------------------------
local function GetZoneKind()
  if not IsInInstance then return "world", "Open World", "none" end
  local ok, _, rawType = pcall(IsInInstance)
  if not ok or not Readable(rawType) or type(rawType) ~= "string" then
    return "world", "Open World", "unknown"
  end
  if rawType == "pvp" then return "pvp", "Battleground", rawType end
  if rawType == "arena" then return "pvp", "Arena", rawType end
  if rawType == "party" then return "instance", "Dungeon", rawType end
  if rawType == "raid" then return "instance", "Raid", rawType end
  if rawType == "scenario" then return "instance", "Instance", rawType end
  return "world", "Open World", rawType
end

local function PetAlive()
  if not UnitExists then return false end
  local ok, exists = pcall(UnitExists, "pet")
  if not ok or not Readable(exists) or not exists then return false end
  if UnitIsDead then
    local okD, dead = pcall(UnitIsDead, "pet")
    if okD and Readable(dead) and dead == true then return false end
  end
  return true
end

local function CurrentPetKey()
  if not UnitExists then return nil end
  local ok, exists = pcall(UnitExists, "pet")
  if not ok or not Readable(exists) or not exists then return nil end
  if UnitIsDead then
    local okD, dead = pcall(UnitIsDead, "pet")
    if okD and Readable(dead) and dead == true then return "dead" end
  end
  if UnitGUID then
    local okG, guid = pcall(UnitGUID, "pet")
    if okG and Readable(guid) and type(guid) == "string" then return guid end
  end
  if UnitName then
    local okN, name = pcall(UnitName, "pet")
    if okN and Readable(name) and type(name) == "string" then return "pet:" .. name end
  end
  return "pet:secret"
end

local function CleanBool(v)
  if Readable(v) and type(v) == "boolean" then return v end
  return nil
end

local function CleanStr(v)
  if Readable(v) and type(v) == "string" and v ~= "" then return v end
  return nil
end

local function CleanNum(v)
  if Readable(v) and type(v) == "number" then return v end
  return nil
end

local function Str(v)
  if v == nil then return "nil" end
  if issecret(v) then return "<secret>" end
  return tostring(v)
end

---------------------------------------------------------------------------
-- 1. Hidden macro button: /click ArsenalForeverPetSyncBtn
---------------------------------------------------------------------------
local syncBtn = CreateFrame("Button", "ArsenalForeverPetSyncBtn", UIParent, "SecureActionButtonTemplate")
syncBtn:RegisterForClicks("AnyDown", "AnyUp")
syncBtn:SetAttribute("type", "macro")
syncBtn:SetAttribute("macrotext", "")

---------------------------------------------------------------------------
-- 2. On-screen one-click Fix prompt (SecureActionButtonTemplate)
--    Left-click executes /petautocastoff & /petautocaston directly.
--    Right-click dismisses for the current zone + pet.
--    Every Show / Hide / SetAttribute / SetScale is guarded by not InCombatLockdown().
---------------------------------------------------------------------------
local fixBtn, fixBg
local ScheduleSync
local lastZone, lastPetKey
local dismissedZone, dismissedPetKey

local function StyleFixBtn(urgent)
  if not fixBtn then return end
  fixBtn.isUrgent = urgent and true or false
  local border = fixBtn.isUrgent and URGENT_BORDER or ADVISORY_BORDER
  local titleC = fixBtn.isUrgent and URGENT_TITLE or ADVISORY_TITLE
  fixBtn:SetBackdropBorderColor(unpack(border))
  fixBtn.title:SetTextColor(unpack(titleC))
  if fixBtn.isUrgent then
    fixBg:SetGradient("HORIZONTAL", BG_URGENT_LO, BG_URGENT_HI)
  else
    fixBg:SetGradient("HORIZONTAL", BG_ADVISORY_LO, BG_ADVISORY_HI)
  end
end

local function EnsureFixBtn()
  if fixBtn then return fixBtn end
  if InCombatLockdown() then return nil end
  fixBtn = CreateFrame("Button", "ArsenalForeverPetFixBtn", UIParent, "SecureActionButtonTemplate, BackdropTemplate")
  fixBtn:SetSize(350, 58)
  fixBtn:SetPoint("TOP", UIParent, "CENTER", 0, -90)
  fixBtn:SetFrameStrata("FULLSCREEN_DIALOG")
  fixBtn:SetFrameLevel(100)
  fixBtn:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  fixBtn:SetBackdropBorderColor(unpack(URGENT_BORDER))
  fixBtn:RegisterForClicks("AnyDown", "AnyUp")
  fixBtn:SetAttribute("type1", "macro")
  fixBtn:SetAttribute("macrotext1", "")
  fixBtn:Hide()

  fixBg = fixBtn:CreateTexture(nil, "BACKGROUND")
  fixBg:SetPoint("TOPLEFT", 1, -1)
  fixBg:SetPoint("BOTTOMRIGHT", -1, 1)
  fixBg:SetColorTexture(1, 1, 1, 1)
  fixBg:SetGradient("HORIZONTAL", BG_URGENT_LO, BG_URGENT_HI)

  for _, side in ipairs({ "TOP", "BOTTOM" }) do
    local line = fixBtn:CreateTexture(nil, "BORDER")
    line:SetColorTexture(1, 1, 1, 0.08)
    line:SetHeight(1)
    line:SetPoint(side .. "LEFT", 1, side == "TOP" and -1 or 1)
    line:SetPoint(side .. "RIGHT", -1, side == "TOP" and -1 or 1)
  end

  fixBtn.title = fixBtn:CreateFontString(nil, "OVERLAY")
  fixBtn.title:SetFont(FONT, 17, "OUTLINE")
  if not fixBtn.title:GetFont() then fixBtn.title:SetFont("Fonts\\FRIZQT__.TTF", 17, "OUTLINE") end
  fixBtn.title:SetPoint("BOTTOM", fixBtn, "CENTER", 0, -1)
  fixBtn.title:SetTextColor(unpack(URGENT_TITLE))

  fixBtn.sub = fixBtn:CreateFontString(nil, "OVERLAY")
  fixBtn.sub:SetFont(FONT, 11, "OUTLINE")
  if not fixBtn.sub:GetFont() then fixBtn.sub:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE") end
  fixBtn.sub:SetPoint("TOP", fixBtn, "CENTER", 0, -4)
  fixBtn.sub:SetTextColor(1, 0.88, 0.55)

  fixBtn.isUrgent = true

  fixBtn:SetScript("OnEnter", function(self)
    self:SetBackdropBorderColor(unpack(self.isUrgent and URGENT_HOVER or ADVISORY_HOVER))
  end)
  fixBtn:SetScript("OnLeave", function(self)
    self:SetBackdropBorderColor(unpack(self.isUrgent and URGENT_BORDER or ADVISORY_BORDER))
  end)
  fixBtn:SetScript("PostClick", function(self, button, down)
    if down then return end
    if button == "RightButton" then
      if not InCombatLockdown() then
        dismissedZone = lastZone
        dismissedPetKey = lastPetKey
        self:Hide()
        if H.OnStateChanged then H.OnStateChanged() end
      end
    elseif button == "LeftButton" then
      ScheduleSync(0.25)
    end
  end)
  if ns.db then fixBtn:SetScale(ns.db.scale or 1) end
  return fixBtn
end

---------------------------------------------------------------------------
-- 3. Non-secure mid-combat Growl warning banner (safe to Show/Hide in combat)
---------------------------------------------------------------------------
local warnBanner
local warnElapsed = 0

local function EnsureWarnBanner()
  if warnBanner then return warnBanner end
  warnBanner = CreateFrame("Frame", "ArsenalForeverGrowlWarn", UIParent, "BackdropTemplate")
  warnBanner:SetSize(340, 54)
  warnBanner:SetPoint("TOP", UIParent, "CENTER", 0, -90)
  warnBanner:SetFrameStrata("FULLSCREEN_DIALOG")
  warnBanner:SetFrameLevel(100)
  warnBanner:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  warnBanner:SetBackdropBorderColor(unpack(URGENT_BORDER))
  warnBanner:Hide()

  local warnBg = warnBanner:CreateTexture(nil, "BACKGROUND")
  warnBg:SetPoint("TOPLEFT", 1, -1)
  warnBg:SetPoint("BOTTOMRIGHT", -1, 1)
  warnBg:SetColorTexture(1, 1, 1, 1)
  warnBg:SetGradient("HORIZONTAL", BG_URGENT_LO, BG_URGENT_HI)

  for _, side in ipairs({ "TOP", "BOTTOM" }) do
    local line = warnBanner:CreateTexture(nil, "BORDER")
    line:SetColorTexture(1, 1, 1, 0.08)
    line:SetHeight(1)
    line:SetPoint(side .. "LEFT", 1, side == "TOP" and -1 or 1)
    line:SetPoint(side .. "RIGHT", -1, side == "TOP" and -1 or 1)
  end

  warnBanner.title = warnBanner:CreateFontString(nil, "OVERLAY")
  warnBanner.title:SetFont(FONT, 18, "OUTLINE")
  if not warnBanner.title:GetFont() then warnBanner.title:SetFont("Fonts\\FRIZQT__.TTF", 18, "OUTLINE") end
  warnBanner.title:SetPoint("BOTTOM", warnBanner, "CENTER", 0, -1)
  warnBanner.title:SetTextColor(unpack(URGENT_TITLE))
  warnBanner.title:SetText("GROWL IS ON!")

  warnBanner.sub = warnBanner:CreateFontString(nil, "OVERLAY")
  warnBanner.sub:SetFont(FONT, 11, "OUTLINE")
  if not warnBanner.sub:GetFont() then warnBanner.sub:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE") end
  warnBanner.sub:SetPoint("TOP", warnBanner, "CENTER", 0, -4)
  warnBanner.sub:SetTextColor(1, 0.88, 0.55)

  warnBanner:SetScript("OnUpdate", function(self, dt)
    warnElapsed = warnElapsed + dt
    if warnElapsed >= WARN_HOLD + WARN_FADE then
      self:Hide()
    elseif warnElapsed > WARN_HOLD then
      self:SetAlpha(1 - (warnElapsed - WARN_HOLD) / WARN_FADE)
    end
  end)
  if ns.db then warnBanner:SetScale(ns.db.scale or 1) end
  return warnBanner
end

local function ShowGrowlBanner(subtitle)
  local wb = EnsureWarnBanner()
  wb.sub:SetText(subtitle or "")
  warnElapsed = 0
  wb:SetAlpha(1)
  wb:Show()
end

function H:TestGrowlWarn()
  ShowGrowlBanner("Preview — flashes in combat; one-click Fix button shows out of combat")
end

---------------------------------------------------------------------------
-- 4. Instant Pet Control Keybinds (SecureActionButtonTemplate + overrides)
---------------------------------------------------------------------------
local function NotifyUI()
  if H.OnStateChanged then H.OnStateChanged() end
end

local BIND_ACTIONS = {
  {
    key = "hunterKeyDefensive",
    label = "Pet Defensive",
    btnName = "ArsenalForeverPetDefBtn",
    macro = "/petdefensive",
    tip = "Sets your pet to Defensive stance immediately (/petdefensive). Click to bind, right-click to clear.",
  },
  {
    key = "hunterKeyRecall",
    label = "Passive & Recall",
    btnName = "ArsenalForeverPetRecallBtn",
    macro = "/petpassive\n/petfollow",
    tip = "Switches your pet to Passive and recalls it to your side (/petpassive + /petfollow). Stops pets from breaking traps or sheep.",
  },
  {
    key = "hunterKeyAttack",
    label = "Mouseover Pet Attack",
    btnName = "ArsenalForeverPetAttackBtn",
    macro = "/petattack [@mouseover,harm,nodead][]",
    tip = "Sends your pet to attack your mouseover enemy, or your current target if none (/petattack [@mouseover,harm,nodead][]).",
  },
  {
    key = "hunterKeyMove",
    label = "Pet Move To",
    btnName = "ArsenalForeverPetMoveBtn",
    macro = "/petmoveto",
    tip = "Activates Pet Move To cursor targeting (/petmoveto). Click to bind, right-click to clear.",
  },
}

local bindOwner = CreateFrame("Frame", "ArsenalForeverPetBindOwner", UIParent)
for _, def in ipairs(BIND_ACTIONS) do
  local b = CreateFrame("Button", def.btnName, UIParent, "SecureActionButtonTemplate")
  b:RegisterForClicks("AnyDown", "AnyUp")
  b:SetAttribute("type", "macro")
  b:SetAttribute("macrotext", def.macro)
end

local function NormalizeKey(key)
  if type(key) ~= "string" then return "" end
  local s = key:gsub("^%s+", ""):gsub("%s+$", ""):upper()
  return s
end

function H:FormatKey(key)
  local k = NormalizeKey(key)
  if k == "" then return "Not bound" end
  k = k:gsub("SHIFT%-", "Shift+")
  k = k:gsub("CTRL%-", "Ctrl+")
  k = k:gsub("ALT%-", "Alt+")
  k = k:gsub("MOUSEWHEELUP", "Scroll Up")
  k = k:gsub("MOUSEWHEELDOWN", "Scroll Down")
  k = k:gsub("BUTTON3", "Middle Mouse")
  k = k:gsub("BUTTON4", "Mouse 4")
  k = k:gsub("BUTTON5", "Mouse 5")
  return k
end

local bindingsDirty = false
local lastBindSig
local function CurrentBindSig()
  local db = ns.db
  return table.concat({
    NormalizeKey(db and db.hunterKeyDefensive),
    NormalizeKey(db and db.hunterKeyRecall),
    NormalizeKey(db and db.hunterKeyAttack),
    NormalizeKey(db and db.hunterKeyMove),
  }, ":")
end
local function ApplyBindings()
  if InCombatLockdown() then
    bindingsDirty = true
    return false
  end
  bindingsDirty = false
  lastBindSig = CurrentBindSig()
  if ClearOverrideBindings then
    pcall(ClearOverrideBindings, bindOwner)
  end
  if ns.db and SetOverrideBindingClick then
    for _, def in ipairs(BIND_ACTIONS) do
      local k = NormalizeKey(ns.db[def.key])
      if k ~= "" then
        pcall(SetOverrideBindingClick, bindOwner, true, k, def.btnName, "LeftButton")
      end
    end
  end
  return true
end

function H:GetBindActions()
  return BIND_ACTIONS
end

function H:GetBinding(dbKey)
  return NormalizeKey(ns.db and ns.db[dbKey])
end

function H:SetBinding(dbKey, key)
  if InCombatLockdown() then
    ns.Print("Cannot change pet keybinds while in combat.")
    return false
  end
  local k = NormalizeKey(key)
  if ns.db then
    if k ~= "" then
      for _, def in ipairs(BIND_ACTIONS) do
        if def.key ~= dbKey and NormalizeKey(ns.db[def.key]) == k then
          ns.db[def.key] = ""
        end
      end
    end
    ns.db[dbKey] = k
  end
  ApplyBindings()
  NotifyUI()
  return true
end

function H:ApplyShiftScrollPreset()
  if InCombatLockdown() then
    ns.Print("Cannot change pet keybinds while in combat.")
    return false
  end
  if ns.db then
    for _, def in ipairs(BIND_ACTIONS) do
      local cur = NormalizeKey(ns.db[def.key])
      if (cur == "SHIFT-MOUSEWHEELUP" or cur == "SHIFT-MOUSEWHEELDOWN")
        and def.key ~= "hunterKeyDefensive" and def.key ~= "hunterKeyRecall" then
        ns.db[def.key] = ""
      end
    end
    ns.db.hunterKeyDefensive = "SHIFT-MOUSEWHEELUP"
    ns.db.hunterKeyRecall = "SHIFT-MOUSEWHEELDOWN"
  end
  ApplyBindings()
  NotifyUI()
  return true
end

function H:ClearAllBindings()
  if InCombatLockdown() then
    ns.Print("Cannot change pet keybinds while in combat.")
    return false
  end
  if ns.db then
    for _, def in ipairs(BIND_ACTIONS) do
      ns.db[def.key] = ""
    end
  end
  ApplyBindings()
  NotifyUI()
  return true
end

function H:BindSummary()
  local n = 0
  if ns.db then
    for _, def in ipairs(BIND_ACTIONS) do
      if NormalizeKey(ns.db[def.key]) ~= "" then n = n + 1 end
    end
  end
  if n == 0 then
    return "No pet keybinds set — click a slot or Defaults."
  end
  return string.format("%d pet keybind%s active (instant in combat).", n, n == 1 and "" or "s")
end

---------------------------------------------------------------------------
-- 5. Pet Training reminder & Dungeon Quick Bar (Dismiss Pet / Eyes)
---------------------------------------------------------------------------
-- (lastZone, lastPetKey declared near EnsureFixBtn)
local dismissedDungeonZone, dismissedDungeonPetKey
local dungeonPreviewActive = false
local previewTimer
local lastNotifiedTrainPet, lastNotifiedTrainPts
local Sync

local function AttachBarTooltip(widget, text)
  widget:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(text, 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local dungeonBar, dismissBtn, eyesBtn
local dungeonBarMoving = false

local function ApplyDungeonBarPos()
  if not dungeonBar or InCombatLockdown() then return end
  local s = dungeonBar:GetEffectiveScale() / UIParent:GetEffectiveScale()
  if not s or s <= 0 then s = 1 end
  dungeonBar:ClearAllPoints()
  local p = ns.db and ns.db.hunterDungeonPos
  if p and p[1] and p[2] and p[3] and p[4] then
    dungeonBar:SetPoint(p[1], UIParent, p[2], p[3] / s, p[4] / s)
  else
    dungeonBar:SetPoint("TOP", UIParent, "CENTER", 0, -210 / s)
  end
end

local function EnsureDungeonBar()
  if dungeonBar then return dungeonBar end
  if InCombatLockdown() then return nil end
  dungeonBar = CreateFrame("Frame", "ArsenalForeverDungeonBar", UIParent, "BackdropTemplate")
  dungeonBar:SetSize(264, 34)
  dungeonBar:SetPoint("TOP", UIParent, "CENTER", 0, -210)
  dungeonBar:SetFrameStrata("FULLSCREEN_DIALOG")
  dungeonBar:SetFrameLevel(100)
  dungeonBar:SetClampedToScreen(true)
  dungeonBar:SetMovable(true)
  dungeonBar:EnableMouse(true)
  dungeonBar:RegisterForDrag("LeftButton")
  dungeonBar:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  dungeonBar:SetBackdropBorderColor(unpack(ADVISORY_BORDER))
  dungeonBar:Hide()

  local dBg = dungeonBar:CreateTexture(nil, "BACKGROUND")
  dBg:SetPoint("TOPLEFT", 1, -1)
  dBg:SetPoint("BOTTOMRIGHT", -1, 1)
  dBg:SetColorTexture(1, 1, 1, 1)
  dBg:SetGradient("HORIZONTAL", BG_ADVISORY_LO, BG_ADVISORY_HI)

  for _, side in ipairs({ "TOP", "BOTTOM" }) do
    local line = dungeonBar:CreateTexture(nil, "BORDER")
    line:SetColorTexture(1, 1, 1, 0.08)
    line:SetHeight(1)
    line:SetPoint(side .. "LEFT", 1, side == "TOP" and -1 or 1)
    line:SetPoint(side .. "RIGHT", -1, side == "TOP" and -1 or 1)
  end

  dungeonBar:SetScript("OnDragStart", function(self)
    if IsShiftKeyDown and IsShiftKeyDown() and not InCombatLockdown() then
      dungeonBarMoving = true
      self:StartMoving()
    end
  end)
  dungeonBar:SetScript("OnDragStop", function(self)
    if not dungeonBarMoving then return end
    dungeonBarMoving = false
    if InCombatLockdown() then return end
    self:StopMovingOrSizing()
    if ns.db then
      local x, y = self:GetCenter()
      local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
      if x and y and s and s > 0 then
        x, y = x * s, y * s
        ns.db.hunterDungeonPos = { "CENTER", "BOTTOMLEFT", x, y }
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
      end
    end
  end)

  dismissBtn = CreateFrame("Button", "ArsenalForeverDismissBtn", dungeonBar, "SecureActionButtonTemplate, UIPanelButtonTemplate")
  dismissBtn:SetSize(104, 22)
  dismissBtn:SetPoint("LEFT", 6, 0)
  dismissBtn:SetText("Dismiss Pet")
  dismissBtn:RegisterForClicks("AnyDown", "AnyUp")
  dismissBtn:SetAttribute("type", "macro")
  dismissBtn:SetAttribute("macrotext", "/cast " .. dismissName)
  AttachBarTooltip(dismissBtn, "Dismiss Pet — use before dungeon ledge jumps so your pet doesn't pull mobs. Shift+Drag bar to move.")

  eyesBtn = CreateFrame("Button", "ArsenalForeverEyesBtn", dungeonBar, "SecureActionButtonTemplate, UIPanelButtonTemplate")
  eyesBtn:SetSize(124, 22)
  eyesBtn:SetPoint("LEFT", dismissBtn, "RIGHT", 4, 0)
  eyesBtn:SetText("Eyes of the Beast")
  eyesBtn:RegisterForClicks("AnyDown", "AnyUp")
  eyesBtn:SetAttribute("type", "macro")
  eyesBtn:SetAttribute("macrotext", "/cast " .. eyesName)
  AttachBarTooltip(eyesBtn, "Eyes of the Beast — control your pet directly for pulls or safe ledge jumps. Shift+Drag bar to move.")

  local closeDungeonBtn = CreateFrame("Button", nil, dungeonBar, "UIPanelButtonTemplate")
  closeDungeonBtn:SetSize(20, 22)
  closeDungeonBtn:SetPoint("RIGHT", -5, 0)
  closeDungeonBtn:SetText("x")
  AttachBarTooltip(closeDungeonBtn, "Hide until next zone or pet summon.")
  closeDungeonBtn:SetScript("OnClick", function()
    if not InCombatLockdown() then
      dismissedDungeonZone = lastZone
      dismissedDungeonPetKey = lastPetKey
      dungeonPreviewActive = false
      if previewTimer then
        previewTimer:Cancel()
        previewTimer = nil
      end
      dungeonBar:Hide()
      NotifyUI()
    end
  end)
  if ns.db then dungeonBar:SetScale(ns.db.scale or 1) end
  ApplyDungeonBarPos()
  return dungeonBar
end

local function ScanTrainingPoints()
  local unspent, spent, total, loyalty
  if GetPetTrainingPoints then
    local ok, rawTotal, rawSpent = pcall(GetPetTrainingPoints)
    if ok then
      total = CleanNum(rawTotal)
      spent = CleanNum(rawSpent)
      if total and spent then
        unspent = math.max(0, total - spent)
      end
    end
  end
  if GetPetLoyalty then
    local ok, rawLoyalty = pcall(GetPetLoyalty)
    if ok then loyalty = CleanStr(rawLoyalty) end
  end
  return unspent, spent, total, loyalty
end

local function CheckTrainingAndDungeon(zone, petKey)
  local alive = PetAlive()
  if ns.db and ns.db.hunterTrainWarn and alive and not InCombatLockdown() then
    local unspent, spent, total = ScanTrainingPoints()
    if unspent and unspent > 0 then
      if petKey ~= lastNotifiedTrainPet or unspent > (lastNotifiedTrainPts or 0) then
        lastNotifiedTrainPet = petKey
        lastNotifiedTrainPts = unspent
        ns.Print(string.format("Your pet has %d unspent training point%s (%d/%d spent) — open Beast Training.",
          unspent, unspent == 1 and "" or "s", spent or 0, total or 0))
      end
    elseif unspent == 0 and petKey == lastNotifiedTrainPet then
      lastNotifiedTrainPts = 0
    end
  end

  if InCombatLockdown() then
    if dungeonBar and dungeonBar:IsShown() then dungeonBar:SetAlpha(0.35) end
    return
  end

  local wantShow = dungeonPreviewActive
    or (ns.db and ns.db.hunterDungeonHelper and zone == "instance" and alive
      and not (dismissedDungeonZone == zone and dismissedDungeonPetKey == petKey))
  if wantShow then
    local bar = EnsureDungeonBar()
    if bar then
      RefreshSpellNames()
      dismissBtn:SetAttribute("macrotext", "/cast " .. dismissName)
      eyesBtn:SetAttribute("macrotext", "/cast " .. eyesName)
      bar:SetAlpha(1)
      ApplyDungeonBarPos()
      bar:Show()
    end
  elseif dungeonBar then
    dungeonBar:SetAlpha(1)
    dungeonBar:Hide()
  end
end

function H:PreviewDungeonBar()
  if InCombatLockdown() then
    ns.Print("Cannot preview the Dungeon helper bar while in combat.")
    return
  end
  local bar = EnsureDungeonBar()
  if not bar then return end
  RefreshSpellNames()
  dismissBtn:SetAttribute("macrotext", "/cast " .. dismissName)
  eyesBtn:SetAttribute("macrotext", "/cast " .. eyesName)
  dungeonPreviewActive = true
  dungeonBar:SetScale((ns.db and ns.db.scale) or 1)
  ApplyDungeonBarPos()
  dungeonBar:SetAlpha(1)
  dungeonBar:Show()
  if previewTimer then
    previewTimer:Cancel()
    previewTimer = nil
  end
  if C_Timer and C_Timer.NewTimer then
    previewTimer = C_Timer.NewTimer(6, function()
      previewTimer = nil
      dungeonPreviewActive = false
      if Sync then Sync() end
    end)
  end
  NotifyUI()
end

function H:HelperStatusText()
  local db = ns.db
  if not db or (not db.hunterTrainWarn and not db.hunterDungeonHelper) then
    return "Pet Training reminder and Dungeon helper bar are both off."
  end
  local _, zoneLabel = GetZoneKind()
  if not PetAlive() then
    return "No living pet summoned — checks automatically when summoned."
  end
  local parts = {}
  if db.hunterTrainWarn then
    local unspent, spent, total, loyalty = ScanTrainingPoints()
    if unspent ~= nil then
      parts[#parts + 1] = string.format("Training: %d unspent (%d/%d)", unspent, spent or 0, total or 0)
    else
      parts[#parts + 1] = "Training: unavailable"
    end
    if loyalty then parts[#parts + 1] = "Loyalty: " .. loyalty end
  end
  if db.hunterDungeonHelper then
    local state = (dungeonBar and dungeonBar:IsShown()) and "shown" or "standby"
    parts[#parts + 1] = string.format("Dungeon bar: %s (%s)", state, zoneLabel)
  end
  return table.concat(parts, "  •  ")
end

---------------------------------------------------------------------------
-- Read-only Pet Action Bar + Pet Spellbook scanner
---------------------------------------------------------------------------
local function ScanPetSpells()
  RefreshSpellNames()
  local found = {}
  local anySpell = false

  -- Pass 1: Pet Action Bar.
  if GetPetActionInfo then
    local slots = NUM_PET_ACTION_SLOTS or 10
    for slot = 1, slots do
      local ok, rawName, _, rawToken, _, rawAllowed, rawEnabled, rawID = pcall(GetPetActionInfo, slot)
      if ok then
        local isToken = CleanBool(rawToken)
        if isToken ~= true then
          local name = CleanStr(rawName)
          local spellID = CleanNum(rawID)
          if name or spellID then anySpell = true end
          local key = MatchAbility(name, spellID)
          if key and not found[key] then
            found[key] = {
              key = key,
              name = name or (key == "growl" and growlName or key == "bite" and biteName or clawName),
              spellID = spellID,
              actionSlot = slot,
              allowed = CleanBool(rawAllowed) == true,
              enabled = CleanBool(rawEnabled),
            }
          end
        end
      end
    end
  end

  -- Pass 2: Pet Spellbook fallback for abilities not placed on the Pet Action Bar.
  if HasPetSpells and not (found.growl and found.bite and found.claw) then
    local okCount, rawCount = pcall(HasPetSpells)
    local numSpells = okCount and CleanNum(rawCount) or nil
    if numSpells and numSpells > 0 then
      local petBank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
      local petBookType = BOOKTYPE_PET or "pet"
      for i = 1, numSpells do
        local name, spellID, allowed, enabled
        if C_SpellBook and C_SpellBook.GetSpellBookItemInfo and petBank then
          local okInfo, info = pcall(C_SpellBook.GetSpellBookItemInfo, i, petBank)
          if okInfo and not issecret(info) and type(info) == "table" then
            name = CleanStr(info.name)
            spellID = CleanNum(info.spellID or info.actionID)
          end
        elseif GetSpellBookItemName then
          local okName, rawName, _, rawID = pcall(GetSpellBookItemName, i, petBookType)
          if okName then
            name = CleanStr(rawName)
            spellID = CleanNum(rawID)
          end
        end

        if name or spellID then anySpell = true end
        local key = MatchAbility(name, spellID)
        if key and not found[key] then
          if C_SpellBook and C_SpellBook.GetSpellBookItemAutoCast and petBank then
            local okAuto, rawAllowed, rawEnabled = pcall(C_SpellBook.GetSpellBookItemAutoCast, i, petBank)
            if okAuto then
              allowed = CleanBool(rawAllowed) == true
              enabled = CleanBool(rawEnabled)
            end
          elseif GetSpellAutocast then
            local okAuto, rawAllowed, rawEnabled = pcall(GetSpellAutocast, i, petBookType)
            if okAuto then
              allowed = CleanBool(rawAllowed) == true
              enabled = CleanBool(rawEnabled)
            end
          end
          found[key] = {
            key = key,
            name = name or (key == "growl" and growlName or key == "bite" and biteName or clawName),
            spellID = spellID,
            bookSlot = i,
            allowed = allowed == true,
            enabled = enabled,
          }
        end
      end
    end
  end

  return found, anySpell
end

---------------------------------------------------------------------------
-- Policy planner & sync state machine
---------------------------------------------------------------------------
local lastSyncMacro = ""
local lastMismatchCount = 0
local pendingPostCombat = false
local retryCount = 0
local syncTimer
local lastWarnAt = -math.huge

local function AnyFeatureEnabled()
  local db = ns.db
  if not db then return false end
  return (db.hunterGrowlOffPvP or db.hunterGrowlOffInstance or db.hunterGrowlOnWorld
    or db.hunterBiteClawPvP or db.hunterGrowlWarn
    or db.hunterTrainWarn or db.hunterDungeonHelper) and true or false
end

local function BuildPlan(zone, found)
  local db = ns.db
  local wantGrowlOff = (zone == "pvp" and db.hunterGrowlOffPvP) or (zone == "instance" and db.hunterGrowlOffInstance)
  local wantGrowlOn = (zone == "world" and db.hunterGrowlOnWorld)
  local wantBiteClaw = ((zone == "pvp" or zone == "instance") and db.hunterBiteClawPvP)

  local mismatchLines = {}
  local fullZoneLines = {}
  local actionLabels = {}
  local growlDanger = false

  local growl, bite, claw = found.growl, found.bite, found.claw

  if wantGrowlOff and growl then
    fullZoneLines[#fullZoneLines + 1] = "/petautocastoff " .. growl.name
    if growl.enabled == true then
      mismatchLines[#mismatchLines + 1] = "/petautocastoff " .. growl.name
      actionLabels[#actionLabels + 1] = growl.name .. " OFF"
      growlDanger = true
    end
  elseif wantGrowlOn and growl then
    fullZoneLines[#fullZoneLines + 1] = "/petautocaston " .. growl.name
    if growl.enabled == false then
      mismatchLines[#mismatchLines + 1] = "/petautocaston " .. growl.name
      actionLabels[#actionLabels + 1] = growl.name .. " ON"
    end
  end

  if wantBiteClaw then
    if bite then
      fullZoneLines[#fullZoneLines + 1] = "/petautocaston " .. bite.name
      if bite.enabled == false then
        mismatchLines[#mismatchLines + 1] = "/petautocaston " .. bite.name
        actionLabels[#actionLabels + 1] = bite.name .. " ON"
      end
    end
    if claw then
      fullZoneLines[#fullZoneLines + 1] = "/petautocaston " .. claw.name
      if claw.enabled == false then
        mismatchLines[#mismatchLines + 1] = "/petautocaston " .. claw.name
        actionLabels[#actionLabels + 1] = claw.name .. " ON"
      end
    end
  end

  return mismatchLines, fullZoneLines, actionLabels, growlDanger
end

-- (ScheduleSync declared near EnsureFixBtn)

Sync = function()
  if not AnyFeatureEnabled() then
    if warnBanner then warnBanner:Hide() end
    if not InCombatLockdown() then
      syncBtn:SetAttribute("macrotext", "")
      if fixBtn then fixBtn:Hide() end
      if dungeonBar and not dungeonPreviewActive then dungeonBar:Hide() end
    end
    NotifyUI()
    return
  end

  local zone, zoneLabel = GetZoneKind()
  if not PetAlive() then
    dismissedPetKey = nil
    lastPetKey = nil
    lastMismatchCount = 0
    retryCount = 0
    if warnBanner then warnBanner:Hide() end
    if not InCombatLockdown() then
      if fixBtn then fixBtn:Hide() end
      syncBtn:SetAttribute("macrotext", "")
      if dungeonBar and not dungeonPreviewActive then dungeonBar:Hide() end
    end
    NotifyUI()
    return
  end

  local petKey = CurrentPetKey()
  lastZone = zone
  lastPetKey = petKey
  CheckTrainingAndDungeon(zone, petKey)
  local found, anySpell = ScanPetSpells()
  if not anySpell then
    if retryCount < MAX_RETRIES then
      retryCount = retryCount + 1
      ScheduleSync(0.8)
    end
    NotifyUI()
    return
  end
  retryCount = 0

  local mismatchLines, fullZoneLines, actionLabels, growlDanger = BuildPlan(zone, found)
  lastSyncMacro = table.concat(fullZoneLines, "\n")
  lastMismatchCount = #mismatchLines

  if not InCombatLockdown() then
    syncBtn:SetAttribute("macrotext", lastSyncMacro)
    if warnBanner then warnBanner:Hide() end
    local dismissed = (dismissedZone == zone and dismissedPetKey == petKey)
    if #mismatchLines > 0 and not dismissed then
      local fb = EnsureFixBtn()
      if fb then
        fb:SetAttribute("macrotext1", table.concat(mismatchLines, "\n"))
        StyleFixBtn(growlDanger)
        fb.title:SetText(growlDanger and "GROWL IS ON! — Click to Fix" or "PET AUTOCAST — Click to Sync")
        fb.sub:SetText(zoneLabel .. ": " .. table.concat(actionLabels, ", ") .. "  •  Right-click to dismiss")
        fb:Show()
      end
    else
      if fixBtn then fixBtn:Hide() end
      if #mismatchLines == 0 then lastWarnAt = -math.huge end
    end
  else
    pendingPostCombat = true
    if growlDanger then
      if ns.db.hunterGrowlWarn and not (fixBtn and fixBtn:IsShown()) then
        local now = GetTime()
        if now - lastWarnAt >= WARN_COOLDOWN then
          lastWarnAt = now
          ShowGrowlBanner(zoneLabel .. " — right-click Growl or fix after combat")
        end
      end
    else
      lastWarnAt = -math.huge
    end
  end

  NotifyUI()
end

ScheduleSync = function(delay)
  if syncTimer then
    syncTimer:Cancel()
    syncTimer = nil
  end
  if not (C_Timer and C_Timer.NewTimer) then
    Sync()
    return
  end
  syncTimer = C_Timer.NewTimer(delay, function()
    syncTimer = nil
    Sync()
  end)
end

local HUNTER_EVENTS = {
  "PLAYER_ENTERING_WORLD",
  "ZONE_CHANGED_NEW_AREA",
  "PET_BAR_UPDATE",
  "PET_UI_UPDATE",
  "PLAYER_REGEN_ENABLED",
  "PLAYER_REGEN_DISABLED",
}

---------------------------------------------------------------------------
-- Events (registered only while at least one Hunter option is enabled)
---------------------------------------------------------------------------
local pendingDisableCleanup = false
local scalePending = false
local lastGrowlSig, lastDungeonSig, lastHunterScale
local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    dismissedZone = nil
    dismissedDungeonZone = nil
    retryCount = 0
    lastWarnAt = -math.huge
    ScheduleSync(0.6)
  elseif event == "UNIT_PET" then
    dismissedPetKey = nil
    dismissedDungeonPetKey = nil
    retryCount = 0
    ScheduleSync(0.35)
  elseif event == "PET_BAR_UPDATE" then
    ScheduleSync(0.25)
  elseif event == "PET_UI_UPDATE" or event == "UNIT_LEVEL" then
    ScheduleSync(0.3)
  elseif event == "PLAYER_REGEN_ENABLED" then
    pendingPostCombat = false
    if dungeonBar then dungeonBar:SetAlpha(1) end
    if scalePending and ns.db then
      local s = ns.db.scale or 1
      scalePending = false
      lastHunterScale = s
      if fixBtn then fixBtn:SetScale(s) end
      if dungeonBar then
        dungeonBar:SetScale(s)
        ApplyDungeonBarPos()
      end
    end
    if bindingsDirty then ApplyBindings() end
    if pendingDisableCleanup and not AnyFeatureEnabled() then
      pendingDisableCleanup = false
      if fixBtn then fixBtn:Hide() end
      syncBtn:SetAttribute("macrotext", "")
      if dungeonBar and not dungeonPreviewActive then dungeonBar:Hide() end
    end
    if not AnyFeatureEnabled() and not bindingsDirty and not pendingDisableCleanup and not scalePending then
      events:UnregisterEvent("PLAYER_REGEN_ENABLED")
      return
    end
    ScheduleSync(0.15)
  elseif event == "PLAYER_REGEN_DISABLED" then
    if dungeonBarMoving and dungeonBar then
      dungeonBarMoving = false
      dungeonBar:StopMovingOrSizing()
    end
    if dungeonBar and dungeonBar:IsShown() then dungeonBar:SetAlpha(0.35) end
    ScheduleSync(0.1)
  end
end)

function H:ApplySettings()
  local db = ns.db
  local s = (db and db.scale) or 1
  local growlSig = (db and db.hunterGrowlOffPvP and 1 or 0)
    + (db and db.hunterGrowlOffInstance and 2 or 0)
    + (db and db.hunterGrowlOnWorld and 4 or 0)
    + (db and db.hunterBiteClawPvP and 8 or 0)
    + (db and db.hunterGrowlWarn and 16 or 0)
  local dungeonSig = (db and db.hunterTrainWarn and 1 or 0)
    + (db and db.hunterDungeonHelper and 2 or 0)
  local bindSig = CurrentBindSig()

  if s ~= lastHunterScale or scalePending then
    if warnBanner then warnBanner:SetScale(s) end
    if not InCombatLockdown() then
      scalePending = false
      lastHunterScale = s
      if fixBtn then fixBtn:SetScale(s) end
      if dungeonBar then
        dungeonBar:SetScale(s)
        ApplyDungeonBarPos()
      end
    else
      scalePending = true
      pcall(events.RegisterEvent, events, "PLAYER_REGEN_ENABLED")
    end
  end

  local growlChanged = (growlSig ~= lastGrowlSig)
  local dungeonChanged = (dungeonSig ~= lastDungeonSig)
  local bindChanged = (bindSig ~= lastBindSig)
  if not (growlChanged or dungeonChanged or bindChanged) then
    return
  end
  lastGrowlSig = growlSig
  lastDungeonSig = dungeonSig

  if growlChanged then
    dismissedZone = nil
    dismissedPetKey = nil
    pendingPostCombat = false
  end
  if dungeonChanged then
    dismissedDungeonZone = nil
    dismissedDungeonPetKey = nil
  end

  events:UnregisterAllEvents()
  if syncTimer then
    syncTimer:Cancel()
    syncTimer = nil
  end

  if not AnyFeatureEnabled() then
    if warnBanner then warnBanner:Hide() end
    if bindChanged or bindingsDirty then ApplyBindings() end
    if not InCombatLockdown() then
      pendingDisableCleanup = false
      if fixBtn then fixBtn:Hide() end
      syncBtn:SetAttribute("macrotext", "")
      if dungeonBar and not dungeonPreviewActive then dungeonBar:Hide() end
    else
      pendingDisableCleanup = true
    end
    if bindingsDirty or pendingDisableCleanup or scalePending then
      pcall(events.RegisterEvent, events, "PLAYER_REGEN_ENABLED")
    end
    NotifyUI()
    return
  end

  pendingDisableCleanup = false
  if dungeonBar and not InCombatLockdown() and not db.hunterDungeonHelper and not dungeonPreviewActive then
    dungeonBar:Hide()
  end

  if bindChanged or bindingsDirty then ApplyBindings() end

  for _, ev in ipairs(HUNTER_EVENTS) do
    pcall(events.RegisterEvent, events, ev)
  end
  pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
  pcall(events.RegisterUnitEvent, events, "UNIT_LEVEL", "pet")
  ScheduleSync(0.15)
end

---------------------------------------------------------------------------
-- Live UI status & /af hunterdebug
---------------------------------------------------------------------------
local function EntryLabel(entry, fallbackName)
  if not entry then return fallbackName .. " not found" end
  if entry.enabled == true then return entry.name .. " ON" end
  if entry.enabled == false then return entry.name .. " OFF" end
  return entry.name .. " ?"
end

function H:StatusText()
  if not AnyFeatureEnabled() then
    return "Idle (0% CPU) — all Smart Pet Autocast options are turned off."
  end
  local zone, zoneLabel = GetZoneKind()
  if not PetAlive() then
    return zoneLabel .. "  •  No living pet summoned — will check when you summon one."
  end
  local found, anySpell = ScanPetSpells()
  if not anySpell then
    return zoneLabel .. "  •  Waiting for pet bar to load..."
  end
  local mismatchLines = BuildPlan(zone, found)
  local parts = {
    zoneLabel,
    EntryLabel(found.growl, growlName),
    EntryLabel(found.bite, biteName),
    EntryLabel(found.claw, clawName),
    #mismatchLines > 0
      and "mismatch ready (click Fix prompt or /click ArsenalForeverPetSyncBtn)"
      or "in sync",
  }
  return table.concat(parts, "  •  ")
end

function H:Debug()
  local zone, zoneLabel, rawType = GetZoneKind()
  local found, anySpell = ScanPetSpells()
  local dismissed = (dismissedZone == zone and dismissedPetKey == CurrentPetKey())
  ns.Print(string.format("Hunter: class=%s zone=%s (%s, raw=%s) combat=%s petAlive=%s petKey=%s",
    Str(playerClass), zone, zoneLabel, Str(rawType),
    tostring(InCombatLockdown()), tostring(PetAlive()), Str(CurrentPetKey())))
  print(string.format("  State: fixBtnShown=%s dismissed=%s pendingPostCombat=%s mismatches=%d anySpell=%s",
    tostring(fixBtn ~= nil and fixBtn:IsShown() or false), tostring(dismissed), tostring(pendingPostCombat), lastMismatchCount, tostring(anySpell)))
  print(string.format("  SyncMacro: %s", lastSyncMacro ~= "" and lastSyncMacro:gsub("\n", "; ") or "<empty>"))
  local bindParts = {}
  for _, def in ipairs(BIND_ACTIONS) do
    bindParts[#bindParts + 1] = string.format("%s=%s", def.label, H:FormatKey(H:GetBinding(def.key)))
  end
  print(string.format("  Keybinds (dirty=%s): %s", tostring(bindingsDirty), table.concat(bindParts, ", ")))
  local unspent, spent, total, loyalty = ScanTrainingPoints()
  print(string.format("  Training: unspent=%s spent=%s total=%s loyalty=%s dungeonBarShown=%s",
    Str(unspent), Str(spent), Str(total), Str(loyalty), tostring(dungeonBar ~= nil and dungeonBar:IsShown() or false)))
  print(string.format("  Matched: growl=%s bite=%s claw=%s",
    found.growl and string.format("%s(slot=%s/book=%s allowed=%s on=%s)", found.growl.name, tostring(found.growl.actionSlot), tostring(found.growl.bookSlot), tostring(found.growl.allowed), tostring(found.growl.enabled)) or "nil",
    found.bite and string.format("%s(slot=%s/book=%s allowed=%s on=%s)", found.bite.name, tostring(found.bite.actionSlot), tostring(found.bite.bookSlot), tostring(found.bite.allowed), tostring(found.bite.enabled)) or "nil",
    found.claw and string.format("%s(slot=%s/book=%s allowed=%s on=%s)", found.claw.name, tostring(found.claw.actionSlot), tostring(found.claw.bookSlot), tostring(found.claw.allowed), tostring(found.claw.enabled)) or "nil"))
  if GetPetActionInfo then
    local slots = NUM_PET_ACTION_SLOTS or 10
    print(string.format("  PetActionBar (%d slots):", slots))
    for slot = 1, slots do
      local ok, name, _, isToken, _, allowed, enabled, spellID = pcall(GetPetActionInfo, slot)
      if ok then
        print(string.format("    [%d] %s  token=%s  allowed=%s  on=%s  spell=%s",
          slot, Str(name), Str(isToken), Str(allowed), Str(enabled), Str(spellID)))
      else
        print(string.format("    [%d] <error>", slot))
      end
    end
  end
  if HasPetSpells then
    local okCount, count = pcall(HasPetSpells)
    print(string.format("  HasPetSpells: %s", okCount and Str(count) or "<error>"))
  end
end
