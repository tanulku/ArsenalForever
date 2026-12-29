-- ArsenalForever - Night Watchman's Torch relight helper (Items tab)
-- Only activates (and its settings section only appears) while the Night Watchman's Torch
-- is carried in your bags (item 280612). Registers zero gameplay events (0% CPU) when off
-- or when the torch isn't in your bags.
-- Because WoW locks on-use bag items behind real hardware clicks/keypresses even out of combat,
-- this surfaces a Shift+draggable relight button (with an optional keybind) when the torch goes
-- out, and hides it instantaneously in combat via SecureHandlerStateTemplate.

local _, ns = ...

local T = {}
ns.Torch = T

local TORCH_ITEM_ID = 280612
local TORCH_FALLBACK_NAME = "Night Watchman's Torch"
local TORCH_FALLBACK_ICON = "Interface\\Icons\\INV_Torch_Lit"
local ICON_MASK = "Interface\\AddOns\\ArsenalForever\\Media\\torch-mask.tga"
local DROP_SHADOW = "Interface\\AddOns\\ArsenalForever\\Media\\map-shadow.tga"
local PREVIEW_SECONDS = 12
local NIGHT_START = 20
local NIGHT_END = 6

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

local scanned = false
local hasTorch = false
local torchBag, torchSlot
local torchID = TORCH_ITEM_ID
local torchName = TORCH_FALLBACK_NAME
local torchIcon = TORCH_FALLBACK_ICON
local torchSpellName, torchSpellID

local dismissed = false
local previewActive = false
local previewToken = 0
local waitTimer
local optionsOpen = false
local bindingsDirty = false
local attrsDirty = false
local previewPendingSync = false
local eventsState = ""

local function NotifyUI()
  if T.OnStateChanged then T.OnStateChanged() end
end

local function MaxBagIndex()
  if NUM_TOTAL_EQUIPPED_BAG_SLOTS and NUM_TOTAL_EQUIPPED_BAG_SLOTS > 0 then
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS
  end
  if NUM_BAG_SLOTS and NUM_BAG_SLOTS > 0 then
    return NUM_BAG_SLOTS
  end
  return 4
end

local function NumSlots(bag)
  local fn = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
  if not fn then return 0 end
  local ok, n = pcall(fn, bag)
  return (ok and CleanNum(n)) or 0
end

local function SlotItemID(bag, slot)
  local fn = C_Container and C_Container.GetContainerItemID or GetContainerItemID
  if not fn then return nil end
  local ok, id = pcall(fn, bag, slot)
  return (ok and CleanNum(id)) or nil
end

local function SlotItemLink(bag, slot)
  local fn = C_Container and C_Container.GetContainerItemLink or GetContainerItemLink
  if not fn then return nil end
  local ok, link = pcall(fn, bag, slot)
  return (ok and CleanStr(link)) or nil
end

local function LinkMatchesTorch(link)
  if not link then return false end
  local lower = link:lower()
  return lower:find("night watchman's torch", 1, true) ~= nil
    or lower:find("night watch torch", 1, true) ~= nil
end

local function FetchItemMeta(id, link)
  local name, icon, spellName, spellID
  if id then
    local iconFn = C_Item and C_Item.GetItemIconByID or GetItemIcon
    if iconFn then
      local ok, tex = pcall(iconFn, id)
      if ok and Readable(tex) then icon = tex end
    end
    local infoFn = C_Item and C_Item.GetItemInfo or GetItemInfo
    if infoFn then
      local ok, n, _, _, _, _, _, _, _, _, tex = pcall(infoFn, id)
      if ok then
        name = CleanStr(n)
        if not icon and Readable(tex) then icon = tex end
      end
    end
    local spellFn = C_Item and C_Item.GetItemSpell or GetItemSpell
    if spellFn then
      local ok, sn, sid = pcall(spellFn, id)
      if ok then
        spellName = CleanStr(sn)
        spellID = CleanNum(sid)
      end
    end
  end
  if not name and link then
    name = CleanStr(link:match("%[(.-)%]"))
  end
  return name, icon, spellName, spellID
end

local notTorchID = {}

local function ScanBags()
  local prevHas = hasTorch
  local prevID = torchID
  local prevName = torchName
  local prevIcon = torchIcon

  local found, fBag, fSlot, fID, fLink = false, nil, nil, nil, nil
  if torchBag ~= nil and torchSlot ~= nil then
    local id = SlotItemID(torchBag, torchSlot)
    if id == TORCH_ITEM_ID then
      found, fBag, fSlot, fID, fLink = true, torchBag, torchSlot, id, SlotItemLink(torchBag, torchSlot)
    elseif id and not notTorchID[id] then
      local link = SlotItemLink(torchBag, torchSlot)
      if LinkMatchesTorch(link) then
        found, fBag, fSlot, fID, fLink = true, torchBag, torchSlot, id, link
      elseif link then
        notTorchID[id] = true
      end
    end
  end
  if not found then
    for bag = 0, MaxBagIndex() do
      local slots = NumSlots(bag)
      for slot = 1, slots do
        local id = SlotItemID(bag, slot)
        if id == TORCH_ITEM_ID then
          found, fBag, fSlot, fID, fLink = true, bag, slot, id, SlotItemLink(bag, slot)
          break
        elseif id and not notTorchID[id] then
          local link = SlotItemLink(bag, slot)
          if LinkMatchesTorch(link) then
            found, fBag, fSlot, fID, fLink = true, bag, slot, id, link
            break
          elseif link then
            notTorchID[id] = true
          end
        end
      end
      if found then break end
    end
  end

  scanned = true
  hasTorch = found
  torchBag = fBag
  torchSlot = fSlot

  if found then
    torchID = fID or TORCH_ITEM_ID
    local metaName, metaIcon, metaSpellName, metaSpellID = FetchItemMeta(torchID, fLink)
    torchName = metaName or TORCH_FALLBACK_NAME
    torchIcon = metaIcon or TORCH_FALLBACK_ICON
    torchSpellName = metaSpellName
    torchSpellID = metaSpellID
  else
    torchID = TORCH_ITEM_ID
    torchName = TORCH_FALLBACK_NAME
    torchIcon = TORCH_FALLBACK_ICON
    torchSpellName = nil
    torchSpellID = nil
  end

  return (prevHas ~= hasTorch) or (prevID ~= torchID) or (prevName ~= torchName) or (prevIcon ~= torchIcon)
end

function T:HasTorch()
  if not scanned then ScanBags() end
  return hasTorch
end

local function AuraMatches(name, icon, spellID)
  if torchSpellID and spellID and spellID == torchSpellID then return true end
  if torchIcon and icon and icon == torchIcon then return true end
  if name then
    if torchSpellName and name == torchSpellName then return true end
    if torchName and name == torchName then return true end
    local lower = name:lower()
    if lower:find("night watch", 1, true) and lower:find("torch", 1, true) then
      return true
    end
  end
  return false
end

local function HasTorchBuff()
  local now = GetTime and GetTime() or 0
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for i = 1, 40 do
      local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
      if not ok or aura == nil then break end
      if not issecret(aura) and type(aura) == "table" then
        local name = CleanStr(aura.name)
        local icon = Readable(aura.icon) and aura.icon or nil
        local spellID = CleanNum(aura.spellId)
        if AuraMatches(name, icon, spellID) then
          local exp = CleanNum(aura.expirationTime)
          local rem = (exp and exp > 0) and math.max(0, exp - now) or nil
          return true, rem
        end
      end
    end
    return false, nil
  end
  if UnitBuff then
    for i = 1, 40 do
      local ok, rawName, rawIcon, _, _, _, rawExp, _, _, _, rawSpellID = pcall(UnitBuff, "player", i)
      if not ok then break end
      if rawName == nil and not issecret(rawName) then break end
      local name = CleanStr(rawName)
      local icon = Readable(rawIcon) and rawIcon or nil
      local spellID = CleanNum(rawSpellID)
      if AuraMatches(name, icon, spellID) then
        local exp = CleanNum(rawExp)
        local rem = (exp and exp > 0) and math.max(0, exp - now) or nil
        return true, rem
      end
    end
  end
  return false, nil
end

local function TorchCooldown()
  local now = GetTime and GetTime() or 0
  local start, dur
  if torchBag ~= nil and torchSlot ~= nil then
    local fn = C_Container and C_Container.GetContainerItemCooldown or GetContainerItemCooldown
    if fn then
      local ok, a, b = pcall(fn, torchBag, torchSlot)
      if ok then
        if not issecret(a) and type(a) == "table" then
          start = CleanNum(a.startTime)
          dur = CleanNum(a.duration)
        else
          start = CleanNum(a)
          dur = CleanNum(b)
        end
      end
    end
  end
  if (not start or not dur) and torchID then
    local fn = C_Item and C_Item.GetItemCooldown or GetItemCooldown
    if fn then
      local ok, a, b = pcall(fn, torchID)
      if ok then
        if not issecret(a) and type(a) == "table" then
          start = CleanNum(a.startTime)
          dur = CleanNum(a.duration)
        else
          start = CleanNum(a)
          dur = CleanNum(b)
        end
      end
    end
  end
  if start and dur and dur > 1.5 and start > 0 then
    local rem = (start + dur) - now
    if rem > 0 then return rem end
  end
  return 0
end

local function SafeBoolCall(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, v = pcall(fn, ...)
  return ok and Readable(v) and v == true
end

local function IsNightOrIndoors()
  if SafeBoolCall(IsIndoors) then return true end
  if GetGameTime then
    local ok, hour = pcall(GetGameTime)
    hour = ok and CleanNum(hour) or nil
    if hour and (hour >= NIGHT_START or hour < NIGHT_END) then return true end
  end
  return false
end

local function BusyOrBlocked()
  if InCombatLockdown() or SafeBoolCall(UnitAffectingCombat, "player") then return "combat" end
  if SafeBoolCall(UnitIsDeadOrGhost, "player") then return "dead" end
  if SafeBoolCall(IsSwimming) then return "swimming" end
  if SafeBoolCall(IsResting) then return "city" end
  if UnitCastingInfo then
    local ok, c = pcall(UnitCastingInfo, "player")
    if ok and (issecret(c) or c ~= nil) then return "casting" end
  end
  if UnitChannelInfo then
    local ok, c = pcall(UnitChannelInfo, "player")
    if ok and (issecret(c) or c ~= nil) then return "casting" end
  end
  if GetNumLootItems then
    local ok, n = pcall(GetNumLootItems)
    if ok and CleanNum(n) and n > 0 then return "looting" end
  end
  return nil
end

---------------------------------------------------------------------------
-- Keybind helpers (same conventions as Hunter.lua)
---------------------------------------------------------------------------
local function NormalizeKey(key)
  if type(key) ~= "string" then return "" end
  return key:gsub("^%s+", ""):gsub("%s+$", ""):upper()
end

function T:FormatKey(key)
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

local function ShortKey(key)
  local k = NormalizeKey(key)
  if k == "" then return "" end
  k = k:gsub("SHIFT%-", "S-")
  k = k:gsub("CTRL%-", "C-")
  k = k:gsub("ALT%-", "A-")
  k = k:gsub("MOUSEWHEELUP", "WU")
  k = k:gsub("MOUSEWHEELDOWN", "WD")
  k = k:gsub("BUTTON", "M")
  return k
end

---------------------------------------------------------------------------
-- Two-layer combat-safe floating relight button + dedicated keybind button
---------------------------------------------------------------------------
local combatGate = CreateFrame("Frame", "ArsenalForeverTorchGate", UIParent, "SecureHandlerStateTemplate")
combatGate:SetAllPoints()
combatGate:EnableMouse(false)
local stateDriverOn = false
local function EnsureStateDriver(want)
  if InCombatLockdown() then return end
  want = want and true or false
  if want == stateDriverOn then return end
  stateDriverOn = want
  if want then
    if RegisterStateDriver then
      pcall(RegisterStateDriver, combatGate, "visibility", "[combat] hide; show")
    end
  elseif UnregisterStateDriver then
    pcall(UnregisterStateDriver, combatGate, "visibility")
    combatGate:Show()
  end
end

local holder = CreateFrame("Frame", "ArsenalForeverTorchHolder", combatGate)
holder:SetSize(44, 44)
holder:SetPoint("CENTER", UIParent, "CENTER", 0, -165)
holder:SetFrameStrata("LOW")
holder:SetFrameLevel(20)
holder:SetClampedToScreen(true)
holder:SetMovable(true)
holder:EnableMouse(false)

-- Soft drop shadow matching the Standalone World Map
local dropShadow = holder:CreateTexture(nil, "BACKGROUND", nil, -2)
dropShadow:SetTexture(DROP_SHADOW)
dropShadow:SetPoint("TOPLEFT", holder, "TOPLEFT", -11, 10)
dropShadow:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 12, -13)
dropShadow:SetAlpha(0.72)

-- Soft semi-transparent rounded black rim (2px around the 40x40 icon)
local borderBg = holder:CreateTexture(nil, "BACKGROUND", nil, -1)
borderBg:SetAllPoints(holder)
borderBg:SetColorTexture(0.02, 0.02, 0.03, 0.65)
if holder.CreateMaskTexture then
  local holderMask = holder:CreateMaskTexture()
  holderMask:SetAllPoints(holder)
  holderMask:SetTexture(ICON_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  pcall(borderBg.AddMaskTexture, borderBg, holderMask)
end

holder:Hide()

local promptBtn = CreateFrame("Button", "ArsenalForeverTorchBtn", holder, "SecureActionButtonTemplate")
promptBtn:SetPoint("TOPLEFT", 2, -2)
promptBtn:SetPoint("BOTTOMRIGHT", -2, 2)
promptBtn:RegisterForClicks("AnyUp", "AnyDown")
promptBtn:RegisterForDrag("LeftButton")
promptBtn:SetAttribute("useOnKeyDown", false)
promptBtn:SetAttribute("type1", "item")
promptBtn:SetAttribute("shift-type1", "")
promptBtn:SetAttribute("item1", "item:" .. tostring(TORCH_ITEM_ID))

local btnIcon = promptBtn:CreateTexture(nil, "ARTWORK")
btnIcon:SetAllPoints()
btnIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
btnIcon:SetTexture(TORCH_FALLBACK_ICON)

local hoverTex = promptBtn:CreateTexture(nil, "HIGHLIGHT")
hoverTex:SetAllPoints()
hoverTex:SetColorTexture(1, 1, 1, 0.14)
hoverTex:SetBlendMode("ADD")

if promptBtn.CreateMaskTexture then
  local iconMask = promptBtn:CreateMaskTexture()
  iconMask:SetAllPoints(promptBtn)
  iconMask:SetTexture(ICON_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  pcall(btnIcon.AddMaskTexture, btnIcon, iconMask)
  pcall(hoverTex.AddMaskTexture, hoverTex, iconMask)
end

local keyTag = promptBtn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
keyTag:SetPoint("TOPRIGHT", -1, -1)
keyTag:SetTextColor(0.96, 0.84, 0.45)

local bindOwner = CreateFrame("Frame", "ArsenalForeverTorchBindOwner", UIParent)
local keyBtn = CreateFrame("Button", "ArsenalForeverTorchKeyBtn", UIParent, "SecureActionButtonTemplate")
keyBtn:RegisterForClicks("AnyDown", "AnyUp")
keyBtn:SetAttribute("useOnKeyDown", true)
keyBtn:SetAttribute("type", "item")
keyBtn:SetAttribute("item", "item:" .. tostring(TORCH_ITEM_ID))

local function ApplyHolderPos()
  if InCombatLockdown() then return end
  holder:ClearAllPoints()
  local p = ns.db and ns.db.torchPos
  if p and p[1] and p[2] and p[3] and p[4] then
    holder:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    holder:SetPoint("CENTER", UIParent, "CENTER", 0, -165)
  end
end

local function ApplyHolderLayer()
  if InCombatLockdown() then return end
  if previewActive then
    -- Float above the Options window while previewing so the default centered
    -- position stays visible to Shift+Drag, while remaining below FULLSCREEN
    -- frames like the maximized World Map.
    local level = 100
    local opts = _G.ArsenalForeverOptions
    if opts and opts.GetFrameLevel then
      local ol = opts:GetFrameLevel()
      if type(ol) == "number" and ol + 50 > level then
        level = ol + 50
      end
    end
    holder:SetFrameStrata("DIALOG")
    holder:SetFrameLevel(level)
  else
    -- Standard HUD layer: stays behind Blizzard's World Map (FULLSCREEN/HIGH/MEDIUM),
    -- the Standalone World Map (MEDIUM), and standard UI panels.
    holder:SetFrameStrata("LOW")
    holder:SetFrameLevel(20)
  end
end

local function RefreshSecureAttrs()
  if InCombatLockdown() then
    attrsDirty = true
    return
  end
  attrsDirty = false
  local itemAttr = (torchBag ~= nil and torchSlot ~= nil)
    and (tostring(torchBag) .. " " .. tostring(torchSlot))
    or ("item:" .. tostring(torchID or TORCH_ITEM_ID))
  promptBtn:SetAttribute("item1", itemAttr)
  keyBtn:SetAttribute("item", itemAttr)
  btnIcon:SetTexture(torchIcon or TORCH_FALLBACK_ICON)
  keyTag:SetText(ShortKey(ns.db and ns.db.torchKey))
end

local function ApplyBindings()
  if InCombatLockdown() then
    bindingsDirty = true
    return false
  end
  bindingsDirty = false
  if ClearOverrideBindings then
    pcall(ClearOverrideBindings, bindOwner)
  end
  local enabled = ns.db and ns.db.torchHelper and hasTorch
  local key = NormalizeKey(ns.db and ns.db.torchKey)
  if enabled and key ~= "" and SetOverrideBindingClick then
    pcall(SetOverrideBindingClick, bindOwner, true, key, "ArsenalForeverTorchKeyBtn", "LeftButton")
  end
  keyTag:SetText(ShortKey(key))
  return true
end

local Sync, SyncEvents

local function CancelWait()
  if waitTimer then
    waitTimer:Cancel()
    waitTimer = nil
  end
end

local function ScheduleWait(delay)
  CancelWait()
  if not (C_Timer and C_Timer.NewTimer) then return end
  waitTimer = C_Timer.NewTimer(delay, function()
    waitTimer = nil
    Sync()
  end)
end

promptBtn:SetScript("OnDragStart", function()
  if IsShiftKeyDown and IsShiftKeyDown() and not InCombatLockdown() then
    holder:StartMoving()
  end
end)

promptBtn:SetScript("OnDragStop", function()
  holder:StopMovingOrSizing()
  if not InCombatLockdown() and ns.db then
    local x, y = holder:GetCenter()
    local s = holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if x and y then
      x, y = x * s, y * s
      ns.db.torchPos = { "CENTER", "BOTTOMLEFT", x, y }
      holder:ClearAllPoints()
      holder:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    end
  end
end)

promptBtn:HookScript("OnMouseUp", function(_, btn)
  if btn == "RightButton" and not InCombatLockdown() then
    if previewActive then
      previewActive = false
      previewToken = previewToken + 1
    else
      dismissed = true
    end
    Sync()
  end
end)

promptBtn:HookScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(torchName or TORCH_FALLBACK_NAME, 0.96, 0.84, 0.45)
  local key = NormalizeKey(ns.db and ns.db.torchKey)
  if key ~= "" then
    GameTooltip:AddLine("Left-click or press " .. T:FormatKey(key) .. " to light.", 1, 1, 1, true)
  else
    GameTooltip:AddLine("Left-click to light.", 1, 1, 1, true)
  end
  GameTooltip:AddLine("Shift+Drag to move. Right-click to dismiss.", 0.78, 0.72, 0.60, true)
  GameTooltip:Show()
end)

promptBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------------------
-- Evaluation & dynamic event lifecycle (0% CPU when off or without torch)
---------------------------------------------------------------------------
Sync = function()
  CancelWait()
  if InCombatLockdown() then return end
  previewPendingSync = false

  if not scanned then ScanBags() end
  RefreshSecureAttrs()
  ApplyHolderLayer()

  if previewActive then
    ApplyHolderPos()
    holder:Show()
    NotifyUI()
    return
  end

  if not (ns.db and ns.db.torchHelper and hasTorch) then
    holder:Hide()
    NotifyUI()
    return
  end

  local isLit = HasTorchBuff()
  if isLit then
    dismissed = false
    holder:Hide()
    NotifyUI()
    return
  end

  if dismissed then
    holder:Hide()
    NotifyUI()
    return
  end

  if ns.db.torchNightOnly and not IsNightOrIndoors() then
    holder:Hide()
    NotifyUI()
    return
  end

  local reason = BusyOrBlocked()
  if reason then
    holder:Hide()
    if reason == "swimming" then
      ScheduleWait(1.0)
    end
    NotifyUI()
    return
  end

  local cdRem = TorchCooldown()
  if cdRem > 0 then
    holder:Hide()
    ScheduleWait(cdRem + 0.15)
    NotifyUI()
    return
  end

  ApplyHolderPos()
  holder:Show()
  NotifyUI()
end

local activeEvents = {
  "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
  "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN",
  "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED",
  "PLAYER_UPDATE_RESTING", "PLAYER_ALIVE", "PLAYER_UNGHOST", "LOOT_CLOSED",
}
local activeUnitEvents = { "UNIT_AURA", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP" }

local syncPending = false
local function ScheduleSync()
  if syncPending then return end
  if not (C_Timer and C_Timer.After) then
    Sync()
    return
  end
  syncPending = true
  C_Timer.After(0.1, function()
    syncPending = false
    if ns.db and ns.db.torchHelper then
      Sync()
    end
  end)
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_ENABLED" then
    dismissed = false
    previewPendingSync = false
    if attrsDirty then RefreshSecureAttrs() end
    if bindingsDirty then ApplyBindings() end
    SyncEvents()
    syncPending = false
    Sync()
  elseif event == "PLAYER_REGEN_DISABLED" then
    syncPending = false
    CancelWait()
  elseif event == "BAG_UPDATE_DELAYED" then
    local changed = ScanBags()
    if changed then
      if not InCombatLockdown() then
        RefreshSecureAttrs()
        ApplyBindings()
      else
        bindingsDirty = true
        attrsDirty = true
      end
      SyncEvents()
      NotifyUI()
    end
    if ns.db and ns.db.torchHelper then
      syncPending = false
      Sync()
    end
  elseif event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED" then
    dismissed = false
    syncPending = false
    Sync()
  elseif event == "UNIT_AURA" then
    ScheduleSync()
  else
    syncPending = false
    Sync()
  end
end)

SyncEvents = function()
  local enabled = (ns.db and ns.db.torchHelper) and true or false
  local wantFull = enabled and hasTorch
  EnsureStateDriver(wantFull or previewActive)
  local wantBagOnly = (not wantFull) and (enabled or optionsOpen)
  local wantRegen = (not wantFull) and (bindingsDirty or attrsDirty or previewPendingSync)
  local state = (wantFull and "F" or "0") .. (wantBagOnly and "B" or "0") .. (wantRegen and "R" or "0")
  if state == eventsState then return end
  eventsState = state
  events:UnregisterAllEvents()
  if wantFull then
    for _, ev in ipairs(activeEvents) do
      pcall(events.RegisterEvent, events, ev)
    end
    for _, ev in ipairs(activeUnitEvents) do
      pcall(events.RegisterUnitEvent, events, ev, "player")
    end
  else
    if wantBagOnly then
      pcall(events.RegisterEvent, events, "BAG_UPDATE_DELAYED")
    end
    if wantRegen then
      pcall(events.RegisterEvent, events, "PLAYER_REGEN_ENABLED")
    end
  end
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function T:GetBinding()
  return NormalizeKey(ns.db and ns.db.torchKey)
end

function T:SetBinding(key)
  if InCombatLockdown() then
    ns.Print("Cannot change torch keybind while in combat.")
    return false
  end
  if ns.db then
    ns.db.torchKey = NormalizeKey(key)
  end
  ApplyBindings()
  SyncEvents()
  NotifyUI()
  return true
end

function T:Preview()
  if InCombatLockdown() then
    ns.Print("Cannot preview the torch button while in combat.")
    return
  end
  if not scanned then ScanBags() end
  previewActive = true
  EnsureStateDriver(true)
  previewPendingSync = false
  previewToken = previewToken + 1
  local tok = previewToken
  RefreshSecureAttrs()
  ApplyHolderLayer()
  ApplyHolderPos()
  holder:Show()
  NotifyUI()
  if C_Timer and C_Timer.After then
    C_Timer.After(PREVIEW_SECONDS, function()
      if previewActive and previewToken == tok then
        previewActive = false
        if InCombatLockdown() then
          previewPendingSync = true
          SyncEvents()
        else
          Sync()
        end
      end
    end)
  end
end

function T:ResetPosition()
  if InCombatLockdown() then
    ns.Print("Cannot reset the torch button position while in combat.")
    return
  end
  if ns.db then ns.db.torchPos = nil end
  ApplyHolderPos()
  ns.Print("Torch button position reset to default.")
end

function T:SetOptionsOpen(open)
  optionsOpen = open and true or false
  if optionsOpen then
    local changed = ScanBags()
    if changed and not InCombatLockdown() then
      RefreshSecureAttrs()
      ApplyBindings()
    end
  end
  SyncEvents()
  if optionsOpen then NotifyUI() end
end

function T:StatusText()
  if not self:HasTorch() then
    return "Torch not found in your bags."
  end
  if not (ns.db and ns.db.torchHelper) then
    return "Torch detected in your bags — enable to prompt when it goes out (0% CPU when off)."
  end
  if previewActive then
    return "Preview active — Shift+Drag the torch button to move it, or Right-click to close."
  end
  local isLit, rem = HasTorchBuff()
  if isLit then
    if rem and rem > 0 then
      return string.format("Lit (%d:%02d remaining).", math.floor(rem / 60), math.floor(rem % 60))
    end
    return "Lit."
  end
  if ns.db.torchNightOnly and not IsNightOrIndoors() then
    return "Waiting for night (20:00–06:00) or indoors."
  end
  local reason = BusyOrBlocked()
  if reason == "combat" then return "Paused (in combat)." end
  if reason == "swimming" then return "Paused (swimming)." end
  if reason == "city" then return "Paused (city/inn)." end
  if reason == "dead" then return "Paused (dead)." end
  if reason == "casting" then return "Paused (casting)." end
  if reason == "looting" then return "Paused (looting)." end
  local cdRem = TorchCooldown()
  if cdRem > 0 then
    return string.format("On cooldown (%ds remaining).", math.ceil(cdRem))
  end
  if dismissed then
    return "Dismissed — will re-appear after combat or zone change."
  end
  local key = NormalizeKey(ns.db and ns.db.torchKey)
  if key ~= "" then
    return string.format("Ready — click the prompt or press %s to light.", self:FormatKey(key))
  end
  return "Ready — click the torch prompt to light (or bind a key above)."
end

function T:ApplySettings()
  if not ns.db then return end
  if not scanned then ScanBags() end
  dismissed = false
  if not InCombatLockdown() then
    local s = ns.db.scale or 1
    holder:SetScale(s)
    RefreshSecureAttrs()
    ApplyHolderLayer()
    ApplyHolderPos()
    ApplyBindings()
  else
    bindingsDirty = true
  end
  SyncEvents()
  Sync()
end

function T:Debug()
  ScanBags()
  local isLit, rem = HasTorchBuff()
  local cdRem = TorchCooldown()
  local useKeyDown = GetCVar and GetCVar("ActionButtonUseKeyDown") or "?"
  ns.Print(string.format(
    "Torch: enabled=%s nightOnly=%s hasTorch=%s (bag=%s slot=%s id=%s itemAttr=%s useKeyDown=%s) lit=%s (rem=%s) cd=%.1fs reason=%s dismissed=%s preview=%s shown=%s strata=%s(%d) key=%s",
    tostring(ns.db and ns.db.torchHelper or false),
    tostring(ns.db and ns.db.torchNightOnly or false),
    tostring(hasTorch), tostring(torchBag), tostring(torchSlot), tostring(torchID),
    tostring(promptBtn:GetAttribute("item1")),
    tostring(issecret(useKeyDown) and "secret" or useKeyDown),
    tostring(isLit), tostring(rem),
    cdRem,
    tostring(BusyOrBlocked()),
    tostring(dismissed),
    tostring(previewActive),
    tostring(holder:IsShown()),
    tostring(holder:GetFrameStrata()),
    holder:GetFrameLevel() or 0,
    tostring(NormalizeKey(ns.db and ns.db.torchKey))
  ))
end
