-- ArsenalForever - Item lock (Items tab): Alt+Right-click a bag item to lock it. A locked item can't
-- be sold to a vendor or destroyed: at a vendor a right-click on it does nothing, anything that
-- sells it anyway is bought back at once, and the delete popup for it closes and puts it back.

local ADDON, ns = ...

local L = {}
ns.ItemLock = L

local LOCK_ICON = "Interface\\Buttons\\LockButton-Locked-Up"
local LOCK_TIP = "Locked: can't be sold or destroyed. Alt+Right-click to unlock."
local issecret = issecretvalue or function() return false end
local DELETE_POPUPS = { "DELETE_ITEM", "DELETE_GOOD_ITEM", "DELETE_QUEST_ITEM", "DELETE_GOOD_QUEST_ITEM" }

local function Locks()
  ArsenalForeverCharDB = ArsenalForeverCharDB or {}
  ArsenalForeverCharDB.lockedItems = ArsenalForeverCharDB.lockedItems or {}
  return ArsenalForeverCharDB.lockedItems
end

local function On()
  return ns.db and ns.db.itemLock
end

-- Anything to mark or protect? Most of the time nothing is locked and the bag work is skipped.
local function Active()
  return On() and next(Locks()) ~= nil
end

local function ItemID(bag, slot)
  local fn = C_Container and C_Container.GetContainerItemID or GetContainerItemID
  return fn and fn(bag, slot)
end

local function ItemLink(bag, slot)
  local fn = C_Container and C_Container.GetContainerItemLink or GetContainerItemLink
  return fn and fn(bag, slot)
end

local function NumSlots(bag)
  local fn = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
  return fn and fn(bag) or 0
end

local function LinkID(link)
  if not link or issecret(link) or type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

function L:IsLocked(id)
  if not On() or id == nil or issecret(id) then return false end
  return Locks()[id] == true
end

function L:Count()
  local n = 0
  for _ in pairs(Locks()) do n = n + 1 end
  return n
end

local SyncEvents

function L:Toggle(id, link)
  local locks = Locks()
  locks[id] = not locks[id] or nil
  ns.Print((link or ("item " .. id)) .. (locks[id] and " locked." or " unlocked."))
  if ns.Options and ns.Options.lockCount then ns.Options.lockCount:Refresh() end
  if SyncEvents then SyncEvents() end
  self:Refresh()
end

function L:UnlockAll()
  wipe(Locks())
  if SyncEvents then SyncEvents() end
  self:Refresh()
end

---------------------------------------------------------------------------
-- Vendor: a right-click can't sell a locked item, and one sold anyway is bought back.
---------------------------------------------------------------------------
local held = {}
local merchantOpen = false
local lastBuyback

local function Release()
  for i, loc in ipairs(held) do
    pcall(C_Item.UnlockItem, loc)
    held[i] = nil
  end
end

local function LastBuyback()
  local n = GetNumBuybackItems()
  return n, n > 0 and GetBuybackItemLink(n) or nil
end

-- The newest buyback entry is the last one; when it changes to a locked item, buy it back.
function L:CheckBuyback()
  local n, link = LastBuyback()
  if not n or issecret(n) or issecret(link) then return end
  if link == lastBuyback then return end
  lastBuyback = link
  if n > 0 and self:IsLocked(LinkID(link)) then
    BuyBackItem(n)
    local prev = n > 1 and GetBuybackItemLink(n - 1) or nil
    lastBuyback = (prev ~= nil and not issecret(prev)) and prev or nil
    ns.Print((type(link) == "string" and link or "item") .. " is locked: bought it back.")
  end
end

---------------------------------------------------------------------------
-- Destroying: close the delete popup for a locked item and put the item back.
---------------------------------------------------------------------------
local cancelledAt

function L:CheckDelete()
  local kind, id, link = GetCursorInfo()
  if issecret(kind) or issecret(id) or kind ~= "item" or not self:IsLocked(id) then return false end
  ClearCursor()
  cancelledAt = GetTime()
  for _, which in ipairs(DELETE_POPUPS) do StaticPopup_Hide(which) end
  local label = (link ~= nil and not issecret(link) and type(link) == "string") and link or "that item"
  ns.Print(label .. " is locked: it can't be destroyed.")
  return true
end

-- The popup can open after DELETE_ITEM_CONFIRM already put the item back: close that one too.
function L:OnPopup(which)
  if type(which) ~= "string" or not which:find("^DELETE_") then return end
  if not self:CheckDelete() and cancelledAt == GetTime() then StaticPopup_Hide(which) end
end

---------------------------------------------------------------------------
-- Bag slots: Alt+Right-click toggles, a padlock marks locked items.
---------------------------------------------------------------------------
-- Every bag button seen: true for the game's own bags, false for a bag addon's.
local marked = setmetatable({}, { __mode = "k" })
-- With GLOBAL_MOUSE_DOWN one handler sees Alt+Right-clicks in any bag addon; without it, only the
-- game's own bag buttons are hooked.
local hooksInstalled = false
local InstallHooks
local HookToggleGlobals
local ScanSoon
local ScanOnOpen
local hasAddonBag = false
local lastEventState = nil
local globalClicks = false
local hookedToggleFns = {}
local hookedAddonContainers = setmetatable({}, { __mode = "k" })
local confirmedBagParents = setmetatable({}, { __mode = "k" })
local seenBagOwners = setmetatable({}, { __mode = "k" })
local blizzardFrameSet = {}
local hookedBagFrames = setmetatable({}, { __mode = "k" })
local bagFrames = {}
local anyShown = false
local Mark

local function OwnedCount(id)
  local fn = C_Item and C_Item.GetItemCount or GetItemCount
  return fn and fn(id) or 0
end

local function SafeNum(v)
  if type(v) == "number" and not issecret(v) then return v end
  return nil
end

local function SafeCallID(obj, method)
  if not obj or type(obj[method]) ~= "function" then return nil end
  local ok, val = pcall(obj[method], obj)
  if ok then return SafeNum(val) end
  return nil
end

local function ValidBagSlot(bag, slot)
  if type(bag) ~= "number" or type(slot) ~= "number" then return false end
  if issecret(bag) or issecret(slot) then return false end
  return bag >= -2 and bag <= 17 and slot >= 1 and slot <= 200
end

local function IsForbidden(fr)
  if type(fr) ~= "table" then return true end
  local fn = fr.IsForbidden
  if type(fn) ~= "function" then return false end
  local ok, forb = pcall(fn, fr)
  if not ok or issecret(forb) then return true end
  return forb == true
end

local function SafeVisible(fr)
  if IsForbidden(fr) or type(fr.IsVisible) ~= "function" then return false end
  local ok, vis = pcall(fr.IsVisible, fr)
  return ok and not issecret(vis) and vis == true
end

local function SafeShown(fr)
  if IsForbidden(fr) or type(fr.IsShown) ~= "function" then return false end
  local ok, shown = pcall(fr.IsShown, fr)
  return ok and not issecret(shown) and shown == true
end

local function SafeParent(fr)
  if IsForbidden(fr) or type(fr.GetParent) ~= "function" then return nil end
  local ok, p = pcall(fr.GetParent, fr)
  if not ok or IsForbidden(p) then return nil end
  return p
end

local function HookBagFrame(bf)
  if not bf or hookedBagFrames[bf] then return end
  hookedBagFrames[bf] = true
  bf:HookScript("OnShow", function()
    if On() then L:Refresh() end
  end)
  if bf.UpdateItems then
    hooksecurefunc(bf, "UpdateItems", function()
      if On() and SafeVisible(bf) then L:Refresh() end
    end)
  end
end

local function AddBagFrame(bf)
  if not IsForbidden(bf) and not blizzardFrameSet[bf] then
    blizzardFrameSet[bf] = true
    bagFrames[#bagFrames + 1] = bf
    if hooksInstalled then HookBagFrame(bf) end
  end
end

local function GetBagFrames()
  for i = 1, NUM_CONTAINER_FRAMES or 13 do AddBagFrame(_G["ContainerFrame" .. i]) end
  if ContainerFrameContainer and ContainerFrameContainer.ContainerFrames then
    for _, bf in ipairs(ContainerFrameContainer.ContainerFrames) do AddBagFrame(bf) end
  end
  AddBagFrame(ContainerFrameCombinedBags)
  return bagFrames
end

local function IsBlizzardBagFrame(frame)
  return frame ~= nil and blizzardFrameSet[frame] == true
end

local function IsBlizzardButton(button)
  local p = SafeParent(button)
  if not p then return false end
  if blizzardFrameSet[p] then return true end
  local gp = SafeParent(p)
  if gp and blizzardFrameSet[gp] then return true end
  return false
end

local function AnyBlizzardBagShown()
  for _, frame in ipairs(GetBagFrames()) do
    if frame and SafeVisible(frame) then return true end
  end
  return false
end

local function AnyMarkedAddonVisible()
  for b, blizzard in pairs(marked) do
    if not blizzard and SafeVisible(b) then return true end
  end
  return false
end

local function ForEachBagButton(fn)
  for _, frame in ipairs(GetBagFrames()) do
    if frame and SafeVisible(frame) then
      if frame.EnumerateValidItems then
        for a, b in frame:EnumerateValidItems() do
          local btn = type(b) == "table" and b or (type(a) == "table" and a)
          if btn and SafeVisible(btn) then fn(btn) end
        end
      elseif type(frame.GetName) == "function" then
        local ok, name = pcall(frame.GetName, frame)
        if ok and type(name) == "string" and not issecret(name) then
          for j = 1, 40 do
            local b = _G[name .. "Item" .. j]
            if not b then break end
            if SafeVisible(b) then fn(b) end
          end
        end
      end
    end
  end
end

local function HookAddonContainer(button)
  if IsForbidden(button) or type(button.GetParent) ~= "function" then return end
  local ok, cur = pcall(button.GetParent, button)
  if not ok then return end
  local top = nil
  local steps = 0
  while cur and cur ~= UIParent and cur ~= WorldFrame and steps < 20 do
    steps = steps + 1
    if IsForbidden(cur) or IsBlizzardBagFrame(cur) then return end
    top = cur
    if type(cur.GetParent) ~= "function" then break end
    ok, cur = pcall(cur.GetParent, cur)
    if not ok then return end
  end
  if not top or hookedAddonContainers[top] then return end
  hookedAddonContainers[top] = true
  pcall(top.HookScript, top, "OnShow", ScanOnOpen)
end

-- Bag and slot of an item button across Blizzard bags and common custom bag addons.
local function BagSlot(button, blizzard)
  if IsForbidden(button) then return end
  local slotFallback = SafeCallID(button, "GetID")
  local slotField = SafeNum(button.SlotID) or SafeNum(button.slotID) or SafeNum(button.slotId) or SafeNum(button.slot)

  -- 1. button:GetBagID()
  if type(button.GetBagID) == "function" then
    local bag = SafeCallID(button, "GetBagID")
    local slot = slotFallback or slotField
    if ValidBagSlot(bag, slot) then return bag, slot end
  end

  -- 2. Baganator (button.BGR)
  if type(button.BGR) == "table" then
    local bgr = button.BGR
    local bag = SafeNum(bgr.bagID) or SafeNum(bgr.bag)
    local slot = SafeNum(bgr.slotID) or SafeNum(bgr.slot) or slotFallback
    if ValidBagSlot(bag, slot) then return bag, slot end
  end

  -- 3. BetterBags (button.data)
  if type(button.data) == "table" then
    local d = button.data
    local bag = SafeNum(d.bagid) or SafeNum(d.bagID)
    local slot = SafeNum(d.slotid) or SafeNum(d.slotID)
    if ValidBagSlot(bag, slot) then return bag, slot end
  end

  -- 4. ArkInventory (button.ARK_Data)
  if type(button.ARK_Data) == "table" then
    local ark = button.ARK_Data
    local bag = SafeNum(ark.blizzard_id)
    local slot = SafeNum(ark.slot_id)
    if ValidBagSlot(bag, slot) then return bag, slot end
  end

  -- 5. Bagnon / Combuctor (button:GetBag())
  if type(button.GetBag) == "function" then
    local bag = SafeCallID(button, "GetBag")
    local slot = slotFallback or SafeNum(button.slot)
    if ValidBagSlot(bag, slot) then return bag, slot end
  end

  -- 6. Bagnon / AdiBags / Inventorian (button.bag)
  local rawBag = SafeNum(button.bag)
  if rawBag ~= nil then
    local slot = SafeNum(button.slot) or SafeNum(button.slotID) or slotFallback
    if ValidBagSlot(rawBag, slot) then return rawBag, slot end
  end

  -- 7. ElvUI / NDui / generic (button.BagID / bagID / bagId)
  local fieldBag = SafeNum(button.BagID) or SafeNum(button.bagID) or SafeNum(button.bagId)
  if fieldBag ~= nil then
    local slot = slotField or slotFallback
    if ValidBagSlot(fieldBag, slot) then return fieldBag, slot end
  end

  -- 8. Parent:GetBagID()
  local parent = SafeParent(button)
  if parent then
    if type(parent.GetBagID) == "function" then
      local bag = SafeCallID(parent, "GetBagID")
      if ValidBagSlot(bag, slotFallback) then return bag, slotFallback end
    end
    -- 9. Blizzard container or parent confirmed via GameTooltip:SetBagItem
    if blizzard or confirmedBagParents[parent] then
      local bag = SafeCallID(parent, "GetID")
      if ValidBagSlot(bag, slotFallback) then return bag, slotFallback end
    end
  end
end

local function ResolveMouseButton()
  if GetMouseFoci then
    local ok, foci = pcall(GetMouseFoci)
    if ok and type(foci) == "table" then
      for i = 1, #foci do
        local fr = foci[i]
        if not IsForbidden(fr) then
          if BagSlot(fr, marked[fr] or IsBlizzardButton(fr)) ~= nil then return fr end
          local p = SafeParent(fr)
          if p and BagSlot(p, marked[p] or IsBlizzardButton(p)) ~= nil then
            return p
          end
        end
      end
      return foci[1]
    end
  end
  if GetMouseFocus then
    local ok, fr = pcall(GetMouseFocus)
    if ok and fr then return fr end
  end
end

-- At a vendor, a locked item is held with the game's item lock only while the right mouse button is
-- down on it, so the click can't sell it. The rest of the time it moves freely, to the bank too.
local function HoldAt(button)
  if not (button and merchantOpen and On() and C_Item and C_Item.LockItem and ItemLocation) then return end
  if IsForbidden(button) then return end
  local bag, slot = BagSlot(button, marked[button] or IsBlizzardButton(button))
  if not (bag and L:IsLocked(ItemID(bag, slot))) then return end
  local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
  if pcall(C_Item.LockItem, loc) then held[#held + 1] = loc end
end

local function ToggleAt(button)
  if not (button and On() and IsAltKeyDown()) then return end
  if IsForbidden(button) then return end
  local isBliz = marked[button] or IsBlizzardButton(button)
  local id, link
  local bag, slot = BagSlot(button, isBliz)
  if bag then id, link = ItemID(bag, slot), ItemLink(bag, slot) end
  -- A bag addon button without recognized bag/slot: the item in its tooltip, if it is in your bags.
  if not id and SafeShown(GameTooltip) and type(GameTooltip.GetOwner) == "function" then
    local okOwner, owner = pcall(GameTooltip.GetOwner, GameTooltip)
    if okOwner and owner == button and type(GameTooltip.GetItem) == "function" then
      local okItem, _, tipLink = pcall(GameTooltip.GetItem, GameTooltip)
      if okItem then
        local tipID = LinkID(tipLink)
        if tipID and OwnedCount(tipID) > 0 then id, link = tipID, tipLink end
      end
    end
  end
  if not id then return end
  L:Toggle(id, link)
  if bag then Mark(button, isBliz) end
end

function Mark(button, blizzard)
  if IsForbidden(button) then return end
  local isBliz = (blizzard or marked[button] or IsBlizzardButton(button)) and true or false
  if isBliz and not globalClicks and not button.rangeForeverHooked then
    button.rangeForeverHooked = true
    button:HookScript("OnClick", function(self, btn)
      if btn == "RightButton" then ToggleAt(self) end
    end)
  end
  local ov = button.rangeForeverLock
  if not ov then
    ov = CreateFrame("Frame", nil, button)
    ov:SetAllPoints(button)
    ov:EnableMouse(false)
    local t = ov:CreateTexture(nil, "OVERLAY", nil, 7)
    t:SetTexture(LOCK_ICON)
    t:SetSize(30, 30)
    t:SetPoint("TOPLEFT", -4, 4)
    ov.icon = t
    button.rangeForeverLock = ov
  end
  marked[button] = isBliz
  if not isBliz then
    hasAddonBag = true
    HookAddonContainer(button)
  end
  local bag, slot = BagSlot(button, isBliz)
  local show = bag ~= nil and L:IsLocked(ItemID(bag, slot))
  if show then
    anyShown = true
    ov:SetFrameLevel((SafeCallID(button, "GetFrameLevel") or 0) + 10)
    if ov.icon then ov.icon:Show() end
    ov:Show()
  else
    ov:Hide()
  end
end

local function MarkBlizzard(button)
  Mark(button, true)
end

local function OnItemButtonUpdate(button)
  if not (button and Active()) then return end
  if IsForbidden(button) then return end
  if marked[button] ~= nil then
    if pending then return end
    L:Refresh()
    return
  end
  if BagSlot(button, false) ~= nil then
    Mark(button, IsBlizzardButton(button))
    L:Refresh()
  end
end

-- Bag addons build their own item buttons: find the visible ones recognized by BagSlot. This walks
-- every frame in the UI, so it runs when bags open, and after bag changes (each Auto Shot uses
-- ammo) at most every SCAN_EVERY seconds, out of combat, while something is locked.
local SCAN_EVERY = 5
local FORCE_SCAN_MIN = 1.0
local lastScan = -math.huge

local function Scan(force)
  if not (EnumerateFrames and Active()) or AnyBlizzardBagShown() then return end
  local now = GetTime()
  if not force and InCombatLockdown() then return end
  if now - lastScan < (force and FORCE_SCAN_MIN or SCAN_EVERY) then return end
  lastScan = now
  local frame = EnumerateFrames()
  while frame do
    if marked[frame] == nil and SafeVisible(frame) then
      if BagSlot(frame, false) ~= nil and not IsBlizzardButton(frame) then
        Mark(frame, false)
      end
    end
    frame = EnumerateFrames(frame)
  end
end

local scanPending, scanForce = false, false
local function RunScan()
  scanPending = false
  Scan(scanForce)
  scanForce = false
  L:Refresh()
end

ScanSoon = function(force)
  scanForce = scanForce or force
  if scanPending then return end
  scanPending = true
  C_Timer.After(0.2, RunScan)
end

ScanOnOpen = function()
  ScanSoon(true)
end

local pending = false
local function RunRefresh()
  pending = false
  local active = Active()
  -- Without GLOBAL_MOUSE_DOWN the game's bag buttons need their click hook, locks or not.
  if active or not globalClicks then ForEachBagButton(MarkBlizzard) end
  if not active then
    if anyShown then
      anyShown = false
      for b in pairs(marked) do
        if not IsForbidden(b) and b.rangeForeverLock then b.rangeForeverLock:Hide() end
      end
    end
    return
  end
  -- Hidden buttons are marked again when they show (bag OnShow hooks, ScanOnOpen).
  for b, blizzard in pairs(marked) do
    if not blizzard and SafeVisible(b) then
      Mark(b, false)
    end
  end
end

function L:Refresh()
  if not hooksInstalled and InstallHooks and IsLoggedIn and IsLoggedIn() then
    InstallHooks()
  end
  if SyncEvents then SyncEvents() end
  if not Active() and not anyShown and globalClicks then return end
  if pending then return end
  pending = true
  C_Timer.After(0, RunRefresh)
end

local function TooltipHasLockLine(tip)
  if IsForbidden(tip) or type(tip.NumLines) ~= "function" or type(tip.GetName) ~= "function" then return false end
  local okName, name = pcall(tip.GetName, tip)
  if not okName or type(name) ~= "string" or issecret(name) then return false end
  local okNum, n = pcall(tip.NumLines, tip)
  if not okNum or type(n) ~= "number" or issecret(n) or n <= 0 then return false end
  local first = n - 3
  if first < 1 then first = 1 end
  for i = first, n do
    local line = _G[name .. "TextLeft" .. i]
    if line and not IsForbidden(line) and type(line.GetText) == "function" then
      local okText, text = pcall(line.GetText, line)
      if okText and type(text) == "string" and not issecret(text) and text == LOCK_TIP then
        return true
      end
    end
  end
  return false
end

local function AddLockTip(tip, id)
  if IsForbidden(tip) or not L:IsLocked(id) or TooltipHasLockLine(tip) then return false end
  tip:AddLine(LOCK_TIP, 0.91, 0.77, 0.36, true)
  return true
end

local function ExtractTooltipItemID(tip, data)
  if type(data) == "table" then
    local did = data.id
    if issecret(did) then
      did = nil
    elseif did == nil and TooltipUtil and TooltipUtil.SurfaceArgs then
      pcall(TooltipUtil.SurfaceArgs, data)
      did = data.id
    end
    if type(did) == "number" and not issecret(did) then
      return did
    end
  end
  if tip and tip.GetItem then
    local ok, _, link, itemID = pcall(tip.GetItem, tip)
    if ok then
      if type(itemID) == "number" and not issecret(itemID) then return itemID end
      local id = LinkID(link)
      if id then return id end
    end
  end
  return nil
end

HookToggleGlobals = function()
  for _, name in ipairs({
    "ToggleAllBags", "OpenAllBags", "ToggleBackpack", "OpenBackpack",
    "ToggleBag", "OpenBag", "OpenAllBagsMatchingContext",
  }) do
    local fn = _G[name]
    if type(fn) == "function" and not hookedToggleFns[fn] then
      hooksecurefunc(name, ScanOnOpen)
      hookedToggleFns[fn] = true
      local wrapped = _G[name]
      if type(wrapped) == "function" then hookedToggleFns[wrapped] = true end
    end
  end
end

InstallHooks = function()
  if hooksInstalled then return end
  hooksInstalled = true
  local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  if On() and loaded and loaded("BagItemLock") then
    ns.Print("BagItemLock is also installed and locks items with Alt+Right-click too. Turn off Item lock in /af > Items, or disable BagItemLock, so one click doesn't lock in both.")
  end
  for _, bf in ipairs(GetBagFrames()) do
    HookBagFrame(bf)
  end
  if ContainerFrame_Update then hooksecurefunc("ContainerFrame_Update", function() L:Refresh() end) end
  HookToggleGlobals()
  for _, name in ipairs({ "SetItemButtonTexture", "SetItemButtonQuality", "SetItemButtonCount" }) do
    if _G[name] then hooksecurefunc(name, OnItemButtonUpdate) end
  end
  if StaticPopup_Show then
    hooksecurefunc("StaticPopup_Show", function(which) L:OnPopup(which) end)
  end
  if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
      AddLockTip(tip, ExtractTooltipItemID(tip, data))
    end)
  elseif GameTooltip and GameTooltip:HasScript("OnTooltipSetItem") then
    GameTooltip:HookScript("OnTooltipSetItem", function(tip)
      AddLockTip(tip, ExtractTooltipItemID(tip))
    end)
  end
  if GameTooltip and GameTooltip.SetBagItem then
    hooksecurefunc(GameTooltip, "SetBagItem", function(tip, bag, slot)
      if not Active() or not ValidBagSlot(bag, slot) then return end
      if AddLockTip(tip, ItemID(bag, slot)) and tip.Show then
        tip:Show()
      end
      if not (tip and type(tip.GetOwner) == "function") or IsForbidden(tip) then return end
      local okOwner, owner = pcall(tip.GetOwner, tip)
      if not okOwner or IsForbidden(owner) then return end
      if marked[owner] == nil and not IsBlizzardButton(owner) and not seenBagOwners[owner] then
        local parent = SafeParent(owner)
        if parent and not IsBlizzardBagFrame(parent)
          and type(parent.GetID) == "function" and type(owner.GetID) == "function"
          and SafeCallID(parent, "GetID") == bag and SafeCallID(owner, "GetID") == slot then
          confirmedBagParents[parent] = true
        end
        if BagSlot(owner, false) ~= nil then
          Mark(owner, false)
          HookAddonContainer(owner)
          ScanSoon(true)
        else
          seenBagOwners[owner] = true
          HookAddonContainer(owner)
        end
      end
    end)
  end
end

local function FrameName(fr)
  if not fr then return "nil" end
  if IsForbidden(fr) then return "<forbidden>" end
  if type(fr.GetName) ~= "function" then return "<unnamed>" end
  local ok, name = pcall(fr.GetName, fr)
  if ok and type(name) == "string" and not issecret(name) and name ~= "" then return name end
  return "<unnamed>"
end

function L:Debug()
  local total, blizCount, addonCount, shownLocks = 0, 0, 0, 0
  for b, isBliz in pairs(marked) do
    total = total + 1
    if isBliz then blizCount = blizCount + 1 else addonCount = addonCount + 1 end
    if not IsForbidden(b) and b.rangeForeverLock and SafeShown(b.rangeForeverLock) then
      shownLocks = shownLocks + 1
    end
  end
  local containerNames, cCount = {}, 0
  for c in pairs(hookedAddonContainers) do
    cCount = cCount + 1
    if #containerNames < 6 then containerNames[#containerNames + 1] = FrameName(c) end
  end
  ns.Print(string.format(
    "ItemLock debug: on=%s active=%s count=%d hooks=%s globalClicks=%s blizVisible=%s hasAddonBag=%s",
    tostring(On() and true or false),
    tostring(Active() and true or false),
    self:Count(),
    tostring(hooksInstalled),
    tostring(globalClicks),
    tostring(AnyBlizzardBagShown()),
    tostring(hasAddonBag)
  ))
  ns.Print(string.format(
    "  marked=%d (bliz=%d addon=%d shownLocks=%d) hookedContainers=%d [%s]",
    total, blizCount, addonCount, shownLocks, cCount, table.concat(containerNames, ", ")
  ))
  local ids, shownIDs = {}, 0
  for id in pairs(Locks()) do
    shownIDs = shownIDs + 1
    if shownIDs <= 12 then
      ids[#ids + 1] = tostring(id) .. "(x" .. tostring(OwnedCount(id)) .. ")"
    end
  end
  if #ids > 0 then
    ns.Print("  locks: " .. table.concat(ids, ", ") .. (shownIDs > 12 and (" +" .. (shownIDs - 12)) or ""))
  end
  local rawFocus
  if GetMouseFoci then
    local ok, foci = pcall(GetMouseFoci)
    if ok and type(foci) == "table" then rawFocus = foci[1] end
  elseif GetMouseFocus then
    local ok, fr = pcall(GetMouseFocus)
    if ok then rawFocus = fr end
  end
  local btn = ResolveMouseButton()
  local tipText = "none"
  if GameTooltip and GameTooltip.GetItem then
    local ok, _, link, itemID = pcall(GameTooltip.GetItem, GameTooltip)
    if ok then
      tipText = tostring(SafeNum(itemID) or LinkID(link) or "nil")
    end
  end
  ns.Print("  rawFocus=" .. FrameName(rawFocus) .. " btn=" .. FrameName(btn) .. " tipItem=" .. tipText)
  if not IsForbidden(btn) then
    local p = SafeParent(btn)
    local isBliz = marked[btn] or IsBlizzardButton(btn)
    local bag, slot = BagSlot(btn, isBliz)
    local itemID = bag and ItemID(bag, slot) or nil
    local ov = btn.rangeForeverLock
    local fields = {}
    if type(btn.GetBagID) == "function" then fields[#fields + 1] = "GetBagID" end
    if type(btn.GetBag) == "function" then fields[#fields + 1] = "GetBag" end
    if btn.bag ~= nil then fields[#fields + 1] = "bag" end
    if btn.BagID ~= nil then fields[#fields + 1] = "BagID" end
    if btn.bagID ~= nil then fields[#fields + 1] = "bagID" end
    if type(btn.BGR) == "table" then fields[#fields + 1] = "BGR" end
    if type(btn.data) == "table" then fields[#fields + 1] = "data" end
    if type(btn.ARK_Data) == "table" then fields[#fields + 1] = "ARK_Data" end
    ns.Print(string.format(
      "  parent=%s vis=%s id=%s pid=%s fields=[%s]",
      FrameName(p),
      tostring(SafeVisible(btn)),
      tostring(SafeCallID(btn, "GetID")),
      tostring(SafeCallID(p, "GetID")),
      table.concat(fields, ",")
    ))
    ns.Print(string.format(
      "  resolved=%s,%s item=%s locked=%s marked=%s ovShown=%s ovLvl=%s btnLvl=%s",
      tostring(bag),
      tostring(slot),
      tostring(issecret(itemID) and "<secret>" or itemID),
      tostring(self:IsLocked(itemID)),
      tostring(marked[btn]),
      tostring(SafeShown(ov)),
      tostring(SafeCallID(ov, "GetFrameLevel")),
      tostring(SafeCallID(btn, "GetFrameLevel"))
    ))
  end
end

local f = CreateFrame("Frame")
SyncEvents = function()
  local on = On() and true or false
  local active = Active() and true or false
  local wantMouseUp = on and merchantOpen
  local wantExtra = on and (active or not globalClicks)
  local state = (on and "1" or "0") .. (wantMouseUp and "1" or "0") .. (wantExtra and "1" or "0")
  if state == lastEventState then return end
  lastEventState = state
  f:UnregisterAllEvents()
  if not on then
    Release()
    if anyShown then
      anyShown = false
      for b in pairs(marked) do
        if not IsForbidden(b) and b.rangeForeverLock then b.rangeForeverLock:Hide() end
      end
    end
    return
  end
  globalClicks = pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN")
  if not globalClicks and not wantExtra then
    wantExtra = true
  end
  pcall(f.RegisterEvent, f, "MERCHANT_SHOW")
  pcall(f.RegisterEvent, f, "MERCHANT_CLOSED")
  if wantMouseUp then pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_UP") end
  if wantExtra then
    pcall(f.RegisterEvent, f, "MERCHANT_UPDATE")
    pcall(f.RegisterEvent, f, "DELETE_ITEM_CONFIRM")
    pcall(f.RegisterEvent, f, "BAG_UPDATE_DELAYED")
  end
end

f:SetScript("OnEvent", function(_, event, arg)
  if event == "MERCHANT_SHOW" then
    merchantOpen = true
    lastBuyback = select(2, LastBuyback())
    SyncEvents()
    L:Refresh()
    if Active() and not AnyBlizzardBagShown() then ScanSoon(true) end
  elseif event == "MERCHANT_CLOSED" then
    merchantOpen = false
    Release()
    SyncEvents()
  elseif event == "MERCHANT_UPDATE" then
    if On() then L:CheckBuyback() end
  elseif event == "GLOBAL_MOUSE_DOWN" then
    -- Also fires for every right-click that turns the camera: return early.
    if arg == "RightButton" and On() then
      local alt = IsAltKeyDown()
      if alt or merchantOpen then
        local focus = ResolveMouseButton()
        if alt then ToggleAt(focus) else HoldAt(focus) end
      end
    end
  elseif event == "GLOBAL_MOUSE_UP" then
    if held[1] then C_Timer.After(0.2, Release) end
  elseif event == "DELETE_ITEM_CONFIRM" then
    L:CheckDelete()
  else
    if InCombatLockdown() and not AnyBlizzardBagShown() and not AnyMarkedAddonVisible() then return end
    L:Refresh()
    if event == "BAG_UPDATE_DELAYED" and not InCombatLockdown() and Active() and hasAddonBag and AnyMarkedAddonVisible() then
      ScanSoon(false)
    end
  end
end)

local loginFrame = CreateFrame("Frame")
loginFrame:RegisterEvent("PLAYER_LOGIN")
loginFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
loginFrame:SetScript("OnEvent", function(self, event)
  self:UnregisterEvent(event)
  if event == "PLAYER_LOGIN" then
    if On() then InstallHooks() end
    SyncEvents()
    L:Refresh()
  elseif event == "PLAYER_ENTERING_WORLD" then
    if On() then
      InstallHooks()
      HookToggleGlobals()
      if C_Timer and C_Timer.After then
        C_Timer.After(2, HookToggleGlobals)
      end
    end
    SyncEvents()
    L:Refresh()
  end
end)
