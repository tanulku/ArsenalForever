-- ArsenalForever - Item lock (Extra tab): Alt+Right-click a bag item to lock it. A locked item can't
-- be sold to a vendor or destroyed: at a vendor a right-click on it does nothing, anything that
-- sells it anyway is bought back at once, and the delete popup for it closes and puts it back.

local ADDON, ns = ...

local L = {}
ns.ItemLock = L

local LOCK_ICON = "Interface\\Buttons\\LockButton-Locked-Up"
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
  return link and tonumber(link:match("item:(%d+)"))
end

function L:IsLocked(id)
  return On() and id ~= nil and Locks()[id] == true
end

function L:Count()
  local n = 0
  for _ in pairs(Locks()) do n = n + 1 end
  return n
end

function L:Toggle(id, link)
  local locks = Locks()
  locks[id] = not locks[id] or nil
  ns.Print((link or ("item " .. id)) .. (locks[id] and " locked." or " unlocked."))
  if ns.Options and ns.Options.lockCount then ns.Options.lockCount:Refresh() end
  self:Refresh()
end

function L:UnlockAll()
  wipe(Locks())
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
  if link == lastBuyback then return end
  lastBuyback = link
  if n > 0 and self:IsLocked(LinkID(link)) then
    BuyBackItem(n)
    lastBuyback = n > 1 and GetBuybackItemLink(n - 1) or nil
    ns.Print(link .. " is locked: bought it back.")
  end
end

---------------------------------------------------------------------------
-- Destroying: close the delete popup for a locked item and put the item back.
---------------------------------------------------------------------------
local cancelledAt

function L:CheckDelete()
  local kind, id, link = GetCursorInfo()
  if kind ~= "item" or not self:IsLocked(id) then return false end
  ClearCursor()
  cancelledAt = GetTime()
  for _, which in ipairs(DELETE_POPUPS) do StaticPopup_Hide(which) end
  ns.Print((link or "that item") .. " is locked: it can't be destroyed.")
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
local marked = {}
-- With GLOBAL_MOUSE_DOWN one handler sees Alt+Right-clicks in any bag addon; without it, only the
-- game's own bag buttons are hooked.
local globalClicks = false

local function OwnedCount(id)
  local fn = C_Item and C_Item.GetItemCount or GetItemCount
  return fn and fn(id) or 0
end

-- Bag and slot of an item button. The game's bag buttons and those of most bag addons, which build
-- on them, have GetBagID.
local function BagSlot(button, blizzard)
  if not (button and button.GetID) then return end
  if button.GetBagID then
    local ok, bag = pcall(button.GetBagID, button)
    if ok and type(bag) == "number" then return bag, button:GetID() end
  end
  if blizzard then return button:GetParent():GetID(), button:GetID() end
end

-- At a vendor, a locked item is held with the game's item lock only while the right mouse button is
-- down on it, so the click can't sell it. The rest of the time it moves freely, to the bank too.
local function HoldAt(button)
  if not (button and merchantOpen and On() and C_Item and C_Item.LockItem and ItemLocation) then return end
  local bag, slot = BagSlot(button, marked[button])
  if not (bag and L:IsLocked(ItemID(bag, slot))) then return end
  local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
  if pcall(C_Item.LockItem, loc) then held[#held + 1] = loc end
end

local Mark
local anyShown = false

local function ToggleAt(button)
  if not (button and On() and IsAltKeyDown()) then return end
  local id, link
  local bag, slot = BagSlot(button, marked[button])
  if bag then id, link = ItemID(bag, slot), ItemLink(bag, slot) end
  -- A bag addon button without GetBagID: the item in its tooltip, if it is in your bags.
  if not id and GameTooltip:IsShown() and GameTooltip:GetOwner() == button then
    local _, tipLink = GameTooltip:GetItem()
    local tipID = LinkID(tipLink)
    if tipID and OwnedCount(tipID) > 0 then id, link = tipID, tipLink end
  end
  if not id then return end
  L:Toggle(id, link)
  if bag then Mark(button, marked[button] or false) end
end

function Mark(button, blizzard)
  if blizzard and not globalClicks and not button.rangeForeverHooked then
    button.rangeForeverHooked = true
    button:HookScript("OnClick", function(self, btn)
      if btn == "RightButton" then ToggleAt(self) end
    end)
  end
  if not button.rangeForeverLock then
    local t = button:CreateTexture(nil, "OVERLAY", nil, 7)
    t:SetTexture(LOCK_ICON)
    t:SetSize(30, 30)
    t:SetPoint("TOPLEFT", -4, 4)
    button.rangeForeverLock = t
  end
  marked[button] = marked[button] or blizzard
  local bag, slot = BagSlot(button, marked[button])
  local show = bag ~= nil and L:IsLocked(ItemID(bag, slot))
  if show then anyShown = true end
  button.rangeForeverLock:SetShown(show)
end

local function MarkBlizzard(button)
  Mark(button, true)
end

local bagFrames
local function GetBagFrames()
  if not bagFrames then
    bagFrames = {}
    for i = 1, NUM_CONTAINER_FRAMES or 13 do bagFrames[#bagFrames + 1] = _G["ContainerFrame" .. i] end
    bagFrames[#bagFrames + 1] = ContainerFrameCombinedBags
  end
  return bagFrames
end

local function AnyBlizzardBagShown()
  for _, frame in ipairs(GetBagFrames()) do
    if frame and frame:IsShown() then return true end
  end
  return false
end

local function AnyMarkedAddonVisible()
  for b, blizzard in pairs(marked) do
    if not blizzard and b:IsVisible() then return true end
  end
  return false
end

local function ForEachBagButton(fn)
  for _, frame in ipairs(GetBagFrames()) do
    if frame and frame:IsShown() then
      if frame.EnumerateValidItems then
        for _, b in frame:EnumerateValidItems() do fn(b) end
      else
        local name = frame:GetName()
        for j = 1, 40 do
          local b = _G[name .. "Item" .. j]
          if not b then break end
          if b:IsShown() then fn(b) end
        end
      end
    end
  end
end

-- Bag addons build their own item buttons: find the visible ones that have GetBagID. This walks
-- every frame in the UI, so it runs when bags open, and after bag changes (each Auto Shot uses
-- ammo) at most every SCAN_EVERY seconds, out of combat, while something is locked.
local SCAN_EVERY = 5
local lastScan = -math.huge

local function Scan(force)
  if not (EnumerateFrames and Active()) or AnyBlizzardBagShown() then return end
  if not force and (InCombatLockdown() or GetTime() - lastScan < SCAN_EVERY) then return end
  lastScan = GetTime()
  local frame = EnumerateFrames()
  while frame do
    if not marked[frame] and not (frame.IsForbidden and frame:IsForbidden())
      and frame.GetBagID and frame:IsVisible() then
      local ok, bag = pcall(frame.GetBagID, frame)
      if ok and type(bag) == "number" then Mark(frame, false) end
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

local function ScanSoon(force)
  scanForce = scanForce or force
  if scanPending then return end
  scanPending = true
  C_Timer.After(0.2, RunScan)
end

local function ScanOnOpen()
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
      for b in pairs(marked) do b.rangeForeverLock:Hide() end
    end
    return
  end
  -- Hidden buttons are marked again when they show (bag OnShow hooks, ScanOnOpen).
  for b, blizzard in pairs(marked) do
    if not blizzard and b:IsVisible() then Mark(b, false) end
  end
end

function L:Refresh()
  if not Active() and not anyShown and globalClicks then return end
  if pending then return end
  pending = true
  C_Timer.After(0, RunRefresh)
end

local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(_, event, arg)
  if event == "MERCHANT_SHOW" then
    merchantOpen = true
    lastBuyback = select(2, LastBuyback())
    L:Refresh()
  elseif event == "MERCHANT_CLOSED" then
    merchantOpen = false
    Release()
  elseif event == "MERCHANT_UPDATE" then
    if On() then L:CheckBuyback() end
  elseif event == "GLOBAL_MOUSE_DOWN" then
    -- Also fires for every right-click that turns the camera: return early.
    if arg == "RightButton" and On() then
      local alt = IsAltKeyDown()
      if alt or merchantOpen then
        local focus = GetMouseFoci and GetMouseFoci()[1] or GetMouseFocus and GetMouseFocus()
        if alt then ToggleAt(focus) else HoldAt(focus) end
      end
    end
  elseif event == "GLOBAL_MOUSE_UP" then
    if held[1] then C_Timer.After(0.2, Release) end
  elseif event == "DELETE_ITEM_CONFIRM" then
    L:CheckDelete()
  elseif event == "PLAYER_LOGIN" then
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if On() and loaded and loaded("BagItemLock") then
      ns.Print("BagItemLock is also installed and locks items with Alt+Right-click too. Turn off Item lock in /af > Items, or disable BagItemLock, so one click doesn't lock in both.")
    end
    for i = 1, NUM_CONTAINER_FRAMES or 13 do
      local frame = _G["ContainerFrame" .. i]
      if frame then frame:HookScript("OnShow", function() L:Refresh() end) end
    end
    if ContainerFrameCombinedBags then
      ContainerFrameCombinedBags:HookScript("OnShow", function() L:Refresh() end)
    end
    if ContainerFrame_Update then hooksecurefunc("ContainerFrame_Update", function() L:Refresh() end) end
    for _, name in ipairs({ "ToggleAllBags", "OpenAllBags", "ToggleBackpack", "OpenBackpack", "ToggleBag", "OpenBag" }) do
      if _G[name] then hooksecurefunc(name, ScanOnOpen) end
    end
    if StaticPopup_Show then
      hooksecurefunc("StaticPopup_Show", function(which) L:OnPopup(which) end)
    end
    local function Tip(tip, id)
      if L:IsLocked(id) then
        tip:AddLine("Locked: can't be sold or destroyed. Alt+Right-click to unlock.", 0.91, 0.77, 0.36, true)
      end
    end
    if TooltipDataProcessor and Enum.TooltipDataType then
      TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        if data and data.id then Tip(tip, data.id) end
      end)
    elseif GameTooltip:HasScript("OnTooltipSetItem") then
      GameTooltip:HookScript("OnTooltipSetItem", function(tip)
        local _, link = tip:GetItem()
        Tip(tip, LinkID(link))
      end)
    end
  else
    if InCombatLockdown() and not AnyBlizzardBagShown() and not AnyMarkedAddonVisible() then return end
    L:Refresh()
    if event == "BAG_UPDATE_DELAYED" and not InCombatLockdown() and Active() and not AnyBlizzardBagShown() then
      ScanSoon(false)
    end
  end
end)
for _, ev in ipairs({ "PLAYER_LOGIN", "MERCHANT_SHOW", "MERCHANT_CLOSED", "MERCHANT_UPDATE",
  "DELETE_ITEM_CONFIRM", "BAG_UPDATE_DELAYED" }) do
  pcall(f.RegisterEvent, f, ev)
end
globalClicks = pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN")
pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_UP")
