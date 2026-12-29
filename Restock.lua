-- ArsenalForever - Vendor Restock (Items tab):
-- Watches MERCHANT_SHOW (0% CPU when disabled) and opens a compact confirmation popup
-- showing each item's name, exact quantity, line price, and total cost before buying.
-- Hold Shift when opening a vendor to skip the popup.
--
-- Detects equipped specialty bags (Reagent Bags, Quivers, Ammo Pouches, and profession/class
-- bags), picks the highest usable tier of supported supplies without downgrading equipped
-- tiers, caps purchases to matching specialty-bag room, and moves stray purchases into them.

local ADDON, ns = ...

local R = {}
ns.Restock = R

local FONT = "Interface\\AddOns\\ArsenalForever\\Media\\fonts\\ExpresswayFree.ttf"
local MINIMAP_ICON = "Interface\\AddOns\\ArsenalForever\\Media\\minimap"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local MAX_BUY_CALLS = 60

local issecret = issecretvalue or function() return false end

local function Readable(v)
  return not issecret(v) and v ~= nil
end

local function CleanNum(v)
  if Readable(v) and type(v) == "number" then return v end
  return nil
end

local function CleanStr(v)
  if Readable(v) and type(v) == "string" and v ~= "" then return v end
  return nil
end

local function CleanBool(v)
  if Readable(v) and type(v) == "boolean" then return v end
  return nil
end

---------------------------------------------------------------------------
-- Formatting & safe item API wrappers (Forever 16001 / Retail + Classic)
---------------------------------------------------------------------------
local function FormatMoney(copper)
  copper = math.max(0, math.floor(tonumber(copper) or 0))
  if GetCoinTextureString then
    local ok, str = pcall(GetCoinTextureString, copper)
    if ok and CleanStr(str) then return str end
  end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = string.format("|cffffd100%dg|r", g) end
  if s > 0 or g > 0 then parts[#parts + 1] = string.format("|cffc7c7cf%ds|r", s) end
  parts[#parts + 1] = string.format("|cffeda55f%dc|r", c)
  return table.concat(parts, " ")
end
R.FormatMoney = FormatMoney

local function FormatCount(n)
  local s = tostring(math.floor(tonumber(n) or 0))
  local left, num, right = s:match("^([^%d]*%d)(%d*)(.-)$")
  if not left then return s end
  return left .. (num:reverse():gsub("(%d%d%d)", "%1,"):reverse()) .. right
end

local function QualityColor(quality)
  if quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
    local c = ITEM_QUALITY_COLORS[quality]
    if c.r and c.g and c.b then return c.r, c.g, c.b end
  end
  return 0.94, 0.90, 0.80
end

local function PlayerLevel()
  local lv = UnitLevel and UnitLevel("player")
  return CleanNum(lv) or 1
end

local function PlayerMoney()
  local m = GetMoney and GetMoney()
  return CleanNum(m) or 0
end

function R.ItemCount(id)
  if not id then return 0 end
  local fn = C_Item and C_Item.GetItemCount or GetItemCount
  if not fn then return 0 end
  local ok, count = pcall(fn, id, false, false, false)
  return (ok and CleanNum(count)) or 0
end

function R.ItemIcon(id)
  if not id then return nil end
  if C_Item and C_Item.GetItemIconByID then
    local ok, tex = pcall(C_Item.GetItemIconByID, id)
    if ok and Readable(tex) then return tex end
  end
  if GetItemIcon then
    local ok, tex = pcall(GetItemIcon, id)
    if ok and Readable(tex) then return tex end
  end
  local fn = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  if fn then
    local ok, _, _, _, _, icon = pcall(fn, id)
    if ok and Readable(icon) then return icon end
  end
  return nil
end

function R.ItemName(id)
  if not id then return nil end
  if C_Item and C_Item.GetItemNameByID then
    local ok, name = pcall(C_Item.GetItemNameByID, id)
    if ok and CleanStr(name) then return name end
  end
  local fn = C_Item and C_Item.GetItemInfo or GetItemInfo
  if fn then
    local ok, name = pcall(fn, id)
    if ok and CleanStr(name) then return name end
  end
  return "Item " .. tostring(id)
end

local itemMetaCache = {}

-- Returns: classID, subClassID, maxStack, minLevel, itemLevel, quality, name, icon
function R.ItemMeta(id)
  if not id then return nil end
  local cached = itemMetaCache[id]
  if cached then
    return cached[1], cached[2], cached[3], cached[4], cached[5], cached[6], cached[7], cached[8]
  end
  local classID, subClassID, icon, maxStack, minLevel, itemLevel, quality, name
  local instantFn = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  if instantFn then
    local ok, _, _, _, _, ic, cID, sID = pcall(instantFn, id)
    if ok then
      icon = Readable(ic) and ic or nil
      classID = CleanNum(cID)
      subClassID = CleanNum(sID)
    end
  end
  local infoFn = C_Item and C_Item.GetItemInfo or GetItemInfo
  if infoFn then
    local ok, n, _, q, ilvl, reqLvl, _, _, stack, _, tex = pcall(infoFn, id)
    if ok and CleanStr(n) then
      name = n
      quality = CleanNum(q)
      itemLevel = CleanNum(ilvl)
      minLevel = CleanNum(reqLvl)
      maxStack = CleanNum(stack)
      if not icon and Readable(tex) then icon = tex end
    end
  end
  if not icon then icon = R.ItemIcon(id) end
  if not name and C_Item and C_Item.GetItemNameByID then
    local ok, n = pcall(C_Item.GetItemNameByID, id)
    if ok and CleanStr(n) then name = n end
  end
  if name and minLevel ~= nil and itemLevel ~= nil and maxStack ~= nil then
    itemMetaCache[id] = { classID, subClassID, maxStack, minLevel, itemLevel, quality, name, icon }
  end
  return classID, subClassID, maxStack, minLevel, itemLevel, quality, name, icon
end

local function ItemFamily(id, classID, subClassID)
  local fn = C_Item and C_Item.GetItemFamily or GetItemFamily
  if fn and id then
    local ok, fam = pcall(fn, id)
    fam = ok and CleanNum(fam) or nil
    if fam and fam ~= 0 then return fam end
  end
  -- Fallback bitmasks for Classic/Forever ammo bags: bit 0 (1) = Arrow Quiver, bit 1 (2) = Ammo Pouch
  if classID == 6 then
    if subClassID == 2 then return 1 end
    if subClassID == 3 then return 2 end
  end
  return 0
end

local function BitMatches(bagType, itemFam)
  if not bagType or bagType == 0 or not itemFam or itemFam == 0 then return false end
  if bit and bit.band then
    return bit.band(bagType, itemFam) ~= 0
  end
  return bagType == itemFam
end

local function ContainerInvID(bag)
  local fn = (C_Container and C_Container.ContainerIDToInventoryID) or ContainerIDToInventoryID
  if not fn then return nil end
  local ok, invID = pcall(fn, bag)
  return ok and CleanNum(invID) or nil
end

local function ReadSlotItem(bag, slot)
  local infoFn = C_Container and C_Container.GetContainerItemInfo
  if infoFn then
    local ok, info = pcall(infoFn, bag, slot)
    if ok and not issecret(info) and type(info) == "table" then
      return CleanNum(info.itemID), CleanNum(info.stackCount), CleanBool(info.isLocked) == true
    end
  elseif GetContainerItemInfo then
    local ok, _, c, locked, _, _, _, _, _, _, itemID = pcall(GetContainerItemInfo, bag, slot)
    if ok then
      return CleanNum(itemID), CleanNum(c), CleanBool(locked) == true
    end
  end
  return nil, nil, false
end

local function NumBagSlots(bag)
  local fn = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  if not fn then return 0 end
  local ok, s = pcall(fn, bag)
  return ok and CleanNum(s) or 0
end

local function ScannedFreeSlots(bag, slots)
  local empty = 0
  for slot = 1, slots do
    local id = ReadSlotItem(bag, slot)
    if id == nil then empty = empty + 1 end
  end
  return empty
end

local function FreeBagSlots(bag)
  local fn = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  local f, bt = nil, 0
  if fn then
    local ok, rf, rbt = pcall(fn, bag)
    if ok then
      f = CleanNum(rf)
      bt = CleanNum(rbt) or 0
    end
  end
  if f == nil then
    local slots = NumBagSlots(bag)
    f = (slots > 0) and ScannedFreeSlots(bag, slots) or 0
  end
  return f, bt
end

local function MaxBagIndex()
  if NUM_TOTAL_EQUIPPED_BAG_SLOTS and NUM_TOTAL_EQUIPPED_BAG_SLOTS > 0 then
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS
  end
  local base = (NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0)
  local rb = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if rb and rb > base then return rb end
  return base
end

local function IsReagentBag(bag, bagType)
  if bag == 0 then return false end
  local rb = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if rb and bag == rb then return true end
  if bagType and BitMatches(bagType, 2048) then return true end
  local invID = ContainerInvID(bag)
  if invID and GetInventoryItemID then
    local bagItemID = CleanNum(GetInventoryItemID("player", invID))
    if bagItemID then
      local classID, subClassID = R.ItemMeta(bagItemID)
      if classID == 3 and subClassID == 11 then return true end
    end
  end
  return false
end

local function IsCraftingReagent(itemID)
  if not itemID then return false end
  local infoFn = C_Item and C_Item.GetItemInfo or GetItemInfo
  if not infoFn then return false end
  local ok, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, flag = pcall(infoFn, itemID)
  return ok and CleanBool(flag) == true
end

-- Returns ammoSubClass (2 = Arrows/Quiver, 3 = Bullets/Ammo Pouch), display label, or nil.
local function SpecialtyAmmoBag(bag, bagType)
  if bag == 0 then return nil, nil end
  local invID = ContainerInvID(bag)
  if invID and GetInventoryItemID then
    local bagItemID = CleanNum(GetInventoryItemID("player", invID))
    if bagItemID then
      local classID, subClassID = R.ItemMeta(bagItemID)
      if classID == 11 then
        if subClassID == 2 then return 2, "Quiver" end
        if subClassID == 3 then return 3, "Ammo Pouch" end
      end
    end
  end
  if bagType and bagType ~= 0 then
    if BitMatches(bagType, 1) then return 2, "Quiver" end
    if BitMatches(bagType, 2) then return 3, "Ammo Pouch" end
  end
  return nil, nil
end

local SPECIALTY_CONTAINER_LABELS = {
  [1] = "Soul Bag",
  [2] = "Herb Bag",
  [3] = "Enchanting Bag",
  [4] = "Engineering Bag",
  [6] = "Mining Bag",
  [11] = "Reagent Bag",
}

local function SpecialtyBagLabel(bag, bagType)
  if bag == 0 then return nil end
  local ammoSub, ammoLabel = SpecialtyAmmoBag(bag, bagType)
  if ammoSub then return ammoLabel end
  if IsReagentBag(bag, bagType) then return "Reagent Bag" end
  local invID = ContainerInvID(bag)
  if invID and GetInventoryItemID then
    local bagItemID = CleanNum(GetInventoryItemID("player", invID))
    if bagItemID then
      local classID, subClassID = R.ItemMeta(bagItemID)
      if classID == 3 and SPECIALTY_CONTAINER_LABELS[subClassID] then
        return SPECIALTY_CONTAINER_LABELS[subClassID]
      end
    end
  end
  if bagType and bagType ~= 0 then return "Specialty Bag" end
  return nil
end

local function AllSpecialtyBagsSummary()
  local parts = {}
  local maxBag = MaxBagIndex()
  for bag = 1, maxBag do
    local free, bt = FreeBagSlots(bag)
    local label = SpecialtyBagLabel(bag, bt)
    if label then
      local slots = NumBagSlots(bag)
      if slots > 0 then
        parts[#parts + 1] = string.format("%s (%d/%d free)", label, free, slots)
      end
    end
  end
  if #parts > 0 then
    return table.concat(parts, ", ")
  end
  return nil
end

local function NotifyUI()
  if R.OnStateChanged then R.OnStateChanged() end
end

---------------------------------------------------------------------------
-- Equipped weapon -> supported ranged supply type
---------------------------------------------------------------------------
function R:EquippedAmmoType()
  local slotID = INVSLOT_RANGED or 18
  local itemID = GetInventoryItemID and GetInventoryItemID("player", slotID)
  if not CleanNum(itemID) then return nil end
  local classID, subClassID = R.ItemMeta(itemID)
  if classID ~= 2 then return nil end
  if subClassID == 2 then return 2, "Arrows", "Bow" end
  if subClassID == 18 then return 2, "Arrows", "Crossbow" end
  if subClassID == 3 then return 3, "Bullets", "Gun" end
  return nil
end

local function EquippedAmmoBagCapacity(wantedSub, maxStack)
  if not wantedSub then return nil, 0, 0, nil end
  maxStack = math.max(1, maxStack or 200)
  local totalSlots, freeSlots, label = 0, 0, nil
  local maxBag = MaxBagIndex()
  for bag = 1, maxBag do
    local free, bt = FreeBagSlots(bag)
    local ammoSub, bagLabel = SpecialtyAmmoBag(bag, bt)
    if ammoSub == wantedSub then
      label = bagLabel
      totalSlots = totalSlots + NumBagSlots(bag)
      freeSlots = freeSlots + free
    end
  end
  if totalSlots > 0 then
    return totalSlots * maxStack, totalSlots, freeSlots, label
  end
  return nil, 0, 0, nil
end

local function InspectSpecialtyBags(wantedSub, maxStack)
  local parts = {}
  local totalSlots, ammoLabel = 0, nil
  local maxBag = MaxBagIndex()
  for bag = 1, maxBag do
    local free, bt = FreeBagSlots(bag)
    local aSub, aLabel = SpecialtyAmmoBag(bag, bt)
    local label = aLabel
    if not label then
      if IsReagentBag(bag, bt) then
        label = "Reagent Bag"
      else
        local invID = ContainerInvID(bag)
        if invID and GetInventoryItemID then
          local bagItemID = CleanNum(GetInventoryItemID("player", invID))
          if bagItemID then
            local classID, subClassID = R.ItemMeta(bagItemID)
            if classID == 3 and SPECIALTY_CONTAINER_LABELS[subClassID] then
              label = SPECIALTY_CONTAINER_LABELS[subClassID]
            end
          end
        end
        if not label and bt and bt ~= 0 then label = "Specialty Bag" end
      end
    end
    local slots = label and NumBagSlots(bag) or 0
    if label and slots > 0 then
      parts[#parts + 1] = string.format("%s (%d/%d free)", label, free, slots)
    end
    if wantedSub and aSub == wantedSub then
      ammoLabel = aLabel
      totalSlots = totalSlots + (slots > 0 and slots or NumBagSlots(bag))
    end
  end
  local summary = (#parts > 0) and table.concat(parts, ", ") or nil
  local cap = (totalSlots > 0) and (totalSlots * math.max(1, maxStack or 200)) or nil
  return summary, cap, ammoLabel
end

function R:StatusText()
  local sub, ammoName = self:EquippedAmmoType()
  local bagSummary, cap, bagLabel = InspectSpecialtyBags(sub, 200)
  if sub then
    local bagPart = bagSummary and ("  •  Specialty bags: " .. bagSummary) or "  •  Specialty bags: none"
    if ns.db and ns.db.restockBestAmmo ~= false then
      if cap and bagLabel then
        return string.format("Best usable: %s (auto-fill %s, %s max)%s", ammoName, bagLabel, FormatCount(cap), bagPart)
      end
      return string.format("Best usable: %s (auto %s)%s", ammoName, FormatCount(1600), bagPart)
    end
    return "Best usable off" .. bagPart
  end
  if bagSummary then
    return "Specialty bags: " .. bagSummary
  end
  return "Ready (using regular bags; specialty bags auto-detected when equipped)"
end

---------------------------------------------------------------------------
-- Merchant API helpers
---------------------------------------------------------------------------
local function MerchantNumItems()
  local fn = GetMerchantNumItems
  if not fn then return 0 end
  local ok, n = pcall(fn)
  return (ok and CleanNum(n)) or 0
end

local function MerchantItemID(index)
  if GetMerchantItemID then
    local ok, id = pcall(GetMerchantItemID, index)
    if ok and CleanNum(id) then return id end
  end
  if GetMerchantItemLink then
    local ok, link = pcall(GetMerchantItemLink, index)
    if ok and CleanStr(link) then
      local parsed = tonumber(link:match("item:(%d+)"))
      if parsed then return parsed end
    end
  end
  return nil
end

local function MerchantInfo(index)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local ok, info = pcall(C_MerchantFrame.GetItemInfo, index)
    if ok and not issecret(info) and type(info) == "table" then
      local price = CleanNum(info.price) or 0
      local stackCount = math.max(1, CleanNum(info.stackCount) or 1)
      local numAvailable = CleanNum(info.numAvailable)
      if numAvailable == nil then numAvailable = -1 end
      local id = CleanNum(info.itemID) or MerchantItemID(index)
      return {
        index = index,
        id = id,
        name = CleanStr(info.name),
        texture = Readable(info.texture) and info.texture or nil,
        price = price,
        stackCount = stackCount,
        numAvailable = numAvailable,
        isPurchasable = CleanBool(info.isPurchasable) ~= false,
        isUsable = CleanBool(info.isUsable) ~= false,
        hasExtendedCost = CleanBool(info.hasExtendedCost) == true,
      }
    end
  end
  if GetMerchantItemInfo then
    local ok, name, tex, price, stackCount, numAvailable, a6, a7, a8 = pcall(GetMerchantItemInfo, index)
    if ok then
      -- Classic returns 7 values (isUsable, extendedCost); 10.x/11.x returns 8 (isPurchasable, isUsable, extendedCost).
      local isPurchasable, isUsable, hasExtendedCost
      if a8 ~= nil then
        isPurchasable = CleanBool(a6) ~= false
        isUsable = CleanBool(a7) ~= false
        hasExtendedCost = CleanBool(a8) == true
      else
        isPurchasable = true
        isUsable = CleanBool(a6) ~= false
        hasExtendedCost = CleanBool(a7) == true
      end
      return {
        index = index,
        id = MerchantItemID(index),
        name = CleanStr(name),
        texture = Readable(tex) and tex or nil,
        price = CleanNum(price) or 0,
        stackCount = math.max(1, CleanNum(stackCount) or 1),
        numAvailable = CleanNum(numAvailable) or -1,
        isPurchasable = isPurchasable,
        isUsable = isUsable,
        hasExtendedCost = hasExtendedCost,
      }
    end
  end
  return nil
end

local function MerchantMaxStack(index, itemMaxStack)
  if GetMerchantItemMaxStack then
    local ok, m = pcall(GetMerchantItemMaxStack, index)
    m = ok and CleanNum(m) or nil
    if m and m >= 1 then return m end
  end
  if itemMaxStack and itemMaxStack >= 1 then return itemMaxStack end
  return 1
end

---------------------------------------------------------------------------
-- Bag & quiver/ammo pouch free-space snapshot
---------------------------------------------------------------------------
local function SnapshotBags()
  local freeGeneral = 0
  local specFree = {}    -- [bagType] = count
  local partialRoom = {} -- [itemID] = extra units that fit in existing partial stacks (non-reagent bags)
  local bagCounts = {}   -- [itemID] = exact total across all bags 0..MaxBagIndex() (incl. quivers, pouches & Reagent Bag)
  local ammoBags = {}    -- [2|3] = { label, totalSlots, freeSlots, partialRoom = {}, bags = {} }
  local reagentBags = { totalSlots = 0, freeSlots = 0, partialRoom = {}, bags = {} }
  local maxStackCache = {}

  local maxBag = MaxBagIndex()
  for bag = 0, maxBag do
    local free, bagType = FreeBagSlots(bag)
    local ammoSub, ammoBagLabel = SpecialtyAmmoBag(bag, bagType)
    local isReagent = (not ammoSub) and IsReagentBag(bag, bagType)
    local slots = NumBagSlots(bag)

    if ammoSub then
      local entry = ammoBags[ammoSub]
      if not entry then
        entry = { label = ammoBagLabel, totalSlots = 0, freeSlots = 0, partialRoom = {}, bags = {} }
        ammoBags[ammoSub] = entry
      end
      entry.totalSlots = entry.totalSlots + slots
      entry.freeSlots = entry.freeSlots + free
      entry.bags[#entry.bags + 1] = bag
    elseif isReagent then
      reagentBags.totalSlots = reagentBags.totalSlots + slots
      reagentBags.freeSlots = reagentBags.freeSlots + free
      reagentBags.bags[#reagentBags.bags + 1] = bag
    elseif free > 0 then
      if bagType == 0 then
        freeGeneral = freeGeneral + free
      else
        specFree[bagType] = (specFree[bagType] or 0) + free
      end
    end

    for slot = 1, slots do
      local id, count = ReadSlotItem(bag, slot)
      if id and count and count > 0 then
        bagCounts[id] = (bagCounts[id] or 0) + count
        local maxStack = maxStackCache[id]
        if maxStack == nil then
          local _, _, ms = R.ItemMeta(id)
          maxStack = ms or 0
          maxStackCache[id] = maxStack
        end
        if maxStack > count then
          local room = maxStack - count
          if isReagent then
            reagentBags.partialRoom[id] = (reagentBags.partialRoom[id] or 0) + room
          else
            partialRoom[id] = (partialRoom[id] or 0) + room
            if ammoSub and ammoBags[ammoSub] then
              local p = ammoBags[ammoSub].partialRoom
              p[id] = (p[id] or 0) + room
            end
          end
        end
      end
    end
  end

  return freeGeneral, specFree, partialRoom, bagCounts, ammoBags, reagentBags
end

-- Returns how many units of itemID fit, plus a consume(usedUnits) closure so later items
-- in the same shopping plan don't double-count the same empty bag slot.
-- When a matching Quiver / Ammo Pouch is equipped for ammo, limits purchases to its room
-- so newly bought arrows/bullets go into the specialty bag instead of overflowing regular bags.
-- Reagent Bags (Enum.BagIndex.ReagentBag / bag 5) are reserved strictly for crafting reagents.
local function ComputeCapacity(itemID, classID, subClassID, maxStack, bagState)
  maxStack = math.max(1, maxStack or 1)
  if classID == 6 and bagState.ammoBags and bagState.ammoBags[subClassID] then
    local ab = bagState.ammoBags[subClassID]
    local partial = ab.partialRoom[itemID] or 0
    local maxFit = partial + ab.freeSlots * maxStack
    local fullReason = "specialty bag full"
    return maxFit, function(qty)
      local left = qty
      if partial > 0 then
        local take = math.min(left, partial)
        ab.partialRoom[itemID] = partial - take
        left = left - take
      end
      if left > 0 then
        local needSlots = math.ceil(left / maxStack)
        ab.freeSlots = math.max(0, ab.freeSlots - needSlots)
      end
    end, fullReason
  end

  local fam = ItemFamily(itemID, classID, subClassID)
  local partial = bagState.partialRoom[itemID] or 0
  local rb = bagState.reagentBags
  local rbPartial = (rb and rb.partialRoom[itemID]) or 0
  local canUseReagent = rb ~= nil and rb.totalSlots > 0 and (IsCraftingReagent(itemID) or rbPartial > 0)
  local reagentSlots = canUseReagent and rb.freeSlots or 0
  local totalPartial = partial + (canUseReagent and rbPartial or 0)
  local specSlots = 0
  if fam ~= 0 then
    for bt, cnt in pairs(bagState.specFree) do
      if cnt > 0 and BitMatches(bt, fam) then
        specSlots = specSlots + cnt
      end
    end
  end
  local maxFit = totalPartial + (specSlots + reagentSlots + bagState.freeGeneral) * maxStack
  return maxFit, function(qty)
    local left = qty
    if canUseReagent and rbPartial > 0 then
      local take = math.min(left, rbPartial)
      rb.partialRoom[itemID] = rbPartial - take
      left = left - take
    end
    if left > 0 and partial > 0 then
      local take = math.min(left, partial)
      bagState.partialRoom[itemID] = partial - take
      left = left - take
    end
    if left <= 0 then return end
    local needSlots = math.ceil(left / maxStack)
    if fam ~= 0 and needSlots > 0 then
      for bt, cnt in pairs(bagState.specFree) do
        if needSlots <= 0 then break end
        if cnt > 0 and BitMatches(bt, fam) then
          local take = math.min(cnt, needSlots)
          bagState.specFree[bt] = cnt - take
          needSlots = needSlots - take
        end
      end
    end
    if canUseReagent and needSlots > 0 and rb.freeSlots > 0 then
      local take = math.min(rb.freeSlots, needSlots)
      rb.freeSlots = rb.freeSlots - take
      needSlots = needSlots - take
    end
    if needSlots > 0 then
      bagState.freeGeneral = math.max(0, bagState.freeGeneral - needSlots)
    end
  end, "bag space"
end

-- Safety sweep after buying ammo: if Forever placed any newly purchased stack in a normal bag
-- while the matching Quiver / Ammo Pouch still has room, move it into the specialty bag.
local function MoveAmmoToSpecialtyBag(itemID, wantedSub, cachedAmmoBags, cachedReagentBags)
  if not (itemID and wantedSub) or InCombatLockdown() then return end
  if GetCursorInfo and GetCursorInfo() then return end
  local pickupFn = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem
  if not pickupFn then return end

  local maxBag = MaxBagIndex()
  local isSpec = {}
  local skipSource = {}
  local dstBags = {}
  if cachedAmmoBags and cachedAmmoBags[wantedSub] and cachedAmmoBags[wantedSub].bags then
    for _, bag in ipairs(cachedAmmoBags[wantedSub].bags) do
      isSpec[bag] = true
      skipSource[bag] = true
      dstBags[#dstBags + 1] = bag
    end
    if cachedReagentBags and cachedReagentBags.bags then
      for _, bag in ipairs(cachedReagentBags.bags) do
        skipSource[bag] = true
      end
    end
  else
    for bag = 1, maxBag do
      local _, bt = FreeBagSlots(bag)
      local ammoSub = SpecialtyAmmoBag(bag, bt)
      if ammoSub == wantedSub then
        isSpec[bag] = true
        skipSource[bag] = true
        dstBags[#dstBags + 1] = bag
      elseif IsReagentBag(bag, bt) then
        skipSource[bag] = true
      end
    end
  end
  if #dstBags == 0 then return end

  local _, _, maxStack = R.ItemMeta(itemID)
  maxStack = maxStack or 200

  local targets = {}
  for _, bag in ipairs(dstBags) do
    local slots = NumBagSlots(bag)
    for slot = 1, slots do
      local id, count, locked = ReadSlotItem(bag, slot)
      if not locked and (id == nil or (id == itemID and count and count < maxStack)) then
        targets[#targets + 1] = { bag = bag, slot = slot, count = count or 0 }
      end
    end
  end
  -- Prefer topping off existing partial stacks first, then empty slots.
  table.sort(targets, function(a, b) return a.count > b.count end)
  if #targets == 0 then return end

  local ti = 1
  for bag = 0, maxBag do
    if not skipSource[bag] then
      local slots = NumBagSlots(bag)
      for slot = 1, slots do
        if ti > #targets then return end
        local id, count, locked = ReadSlotItem(bag, slot)
        if id == itemID and count and count > 0 and not locked then
          local dst = targets[ti]
          pickupFn(bag, slot)
          pickupFn(dst.bag, dst.slot)
          if GetCursorInfo and GetCursorInfo() then
            -- Put back safely if partial merge left remainder on cursor.
            pickupFn(bag, slot)
          end
          ti = ti + 1
        end
      end
    end
  end
end

---------------------------------------------------------------------------
-- Shopping plan builder
---------------------------------------------------------------------------
local merchantOpen = false
local handledThisVisit = false
local retryCount = 0
local pendingCheck = false
local MAX_RETRIES = 3

local lastBagState = nil

local function BuildPlan(collectDebug)
  local dbg = collectDebug and {} or nil
  if not merchantOpen or not (ns.db and ns.db.restockEnabled) then
    return {}, 0, false, dbg
  end

  local numItems = MerchantNumItems()
  local ammoEntries = {}
  local wantedSub, ammoLabel = R:EquippedAmmoType()
  local needsRetry = (numItems == 0)

  for i = 1, numItems do
    local info = MerchantInfo(i)
    if not info then
      needsRetry = true
    elseif not info.id then
      needsRetry = true
      if dbg then
        dbg[#dbg + 1] = string.format("Slot %d (%s): missing itemID (waiting for vendor data).", i, info.name or "?")
      end
    else
      local classID, subClassID, maxStack, minLevel, itemLevel, quality, metaName, metaIcon = R.ItemMeta(info.id)
      info.classID = classID
      info.subClassID = subClassID
      info.maxStack = maxStack or 1
      info.minLevel = minLevel
      info.itemLevel = itemLevel
      info.quality = quality
      if not info.name then info.name = metaName or ("Item " .. info.id) end
      if not info.texture then info.texture = metaIcon end

      local standardCoin = (info.price > 0) and (not info.hasExtendedCost) and info.isPurchasable and (info.numAvailable ~= 0)
      if wantedSub and classID == 6 and subClassID == wantedSub then
        if dbg then
          dbg[#dbg + 1] = string.format("Projectile [%d] %s (id=%d): coin=%s purch=%s usable=%s ext=%s price=%d stack=%d avail=%d req=%s ilvl=%s q=%s",
            i, info.name, info.id, tostring(standardCoin), tostring(info.isPurchasable), tostring(info.isUsable),
            tostring(info.hasExtendedCost), info.price, info.stackCount, info.numAvailable,
            tostring(info.minLevel), tostring(info.itemLevel), tostring(info.quality))
        end
        if standardCoin and info.isUsable then
          if info.minLevel == nil or info.itemLevel == nil then
            needsRetry = true
            if C_Item and C_Item.RequestLoadItemDataByID then
              pcall(C_Item.RequestLoadItemDataByID, info.id)
            end
          end
          ammoEntries[#ammoEntries + 1] = info
        end
      end
    end
  end

  local freeGeneral, specFree, partialRoom, bagCounts, ammoBags, reagentBags = SnapshotBags()
  local bagState = {
    freeGeneral = freeGeneral,
    specFree = specFree,
    partialRoom = partialRoom,
    bagCounts = bagCounts,
    ammoBags = ammoBags,
    reagentBags = reagentBags,
  }

  lastBagState = bagState
  local candidates = {}

  -- Best usable matching supply (ranks specialty/higher-iLvl projectiles first, then quality, minLevel, unit price).
  if ns.db.restockBestAmmo ~= false and wantedSub and #ammoEntries > 0 then
    local pLevel = PlayerLevel()
    local best = nil
    for _, m in ipairs(ammoEntries) do
      if m.minLevel ~= nil and m.minLevel <= pLevel then
        local mIlvl = m.itemLevel or 0
        local mQual = m.quality or 1
        local mUnit = m.price / m.stackCount
        if not best then
          best = m
        else
          local bIlvl = best.itemLevel or 0
          local bQual = best.quality or 1
          local bMin = best.minLevel or 0
          local bUnit = best.price / best.stackCount
          if mIlvl > bIlvl
            or (mIlvl == bIlvl and mQual > bQual)
            or (mIlvl == bIlvl and mQual == bQual and m.minLevel > bMin)
            or (mIlvl == bIlvl and mQual == bQual and m.minLevel == bMin and mUnit > bUnit) then
            best = m
          end
        end
      end
    end

    if best then
      -- Always buy the best supply THIS vendor offers, even if you already carry
      -- (or have equipped) a higher tier from elsewhere. Other projectiles of the
      -- same type you're holding count toward the fill target, so better arrows
      -- are never crowded out; we just top up the remaining space.
      local stackCap = math.max(1, best.maxStack or 200)
      local fullTarget
      if bagState.ammoBags and bagState.ammoBags[wantedSub] then
        fullTarget = bagState.ammoBags[wantedSub].totalSlots * stackCap
      else
        fullTarget = 8 * stackCap
      end
      local otherHave = 0
      for id, n in pairs(bagCounts or {}) do
        if id ~= best.id and n and n > 0 then
          local cls, sub = R.ItemMeta(id)
          if cls == 6 and sub == wantedSub then otherHave = otherHave + n end
        end
      end
      local eqAmmoID = GetInventoryItemID and GetInventoryItemID("player", INVSLOT_AMMO or 0)
      if CleanNum(eqAmmoID) and eqAmmoID ~= best.id and not (bagCounts and bagCounts[eqAmmoID]) then
        local cls, sub = R.ItemMeta(eqAmmoID)
        if cls == 6 and sub == wantedSub then otherHave = otherHave + R.ItemCount(eqAmmoID) end
      end
      local target = math.max(0, fullTarget - otherHave)
      if dbg then
        dbg[#dbg + 1] = string.format("Best from vendor: %s (ilvl %d, req %d). Fill target %d - other %s held %d = %d.",
          best.name, best.itemLevel or 0, best.minLevel or 0, fullTarget, ammoLabel, otherHave, target)
      end
      if target > 0 then
        candidates[#candidates + 1] = {
          itemID = best.id,
          target = target,
          isBestAmmo = true,
          merchant = best,
        }
      end
    elseif dbg then
      dbg[#dbg + 1] = string.format("No usable %s found at/below level %d.", ammoLabel, pLevel)
    end
  end

  local plan = {}
  local totalCost = 0

  for _, c in ipairs(candidates) do
    local m = c.merchant
    local have = math.max(R.ItemCount(c.itemID), bagCounts[c.itemID] or 0)
    local needed = c.target - have
    if needed <= 0 then
      if dbg then
        dbg[#dbg + 1] = string.format("%s: skipped (have %d >= target %d).", m.name, have, c.target)
      end
    else
      local pack = m.stackCount
      local packs = math.floor(needed / pack)
      if have == 0 and c.target > 0 and needed < pack then
        packs = 1
      end
      if packs <= 0 then
        if dbg then
          dbg[#dbg + 1] = string.format("%s: skipped (shortfall %d < vendor pack %d).", m.name, needed, pack)
        end
      else
        local limitedBy
        if m.numAvailable > 0 and packs > m.numAvailable then
          packs = m.numAvailable
          limitedBy = "vendor stock"
        end
        local maxFit, consume, fullReason = ComputeCapacity(c.itemID, m.classID, m.subClassID, m.maxStack, bagState)
        local fitPacks = math.floor(maxFit / pack)
        if fitPacks < packs then
          packs = fitPacks
          limitedBy = fullReason or "bag space"
        end
        if packs <= 0 then
          if dbg then
            dbg[#dbg + 1] = string.format("%s: skipped (not enough %s).", m.name, limitedBy or "bag space")
          end
        else
          local buyQty = packs * pack
          local cost = packs * m.price
          local mMaxStack = MerchantMaxStack(m.index, m.maxStack)
          consume(buyQty)
          totalCost = totalCost + cost
          plan[#plan + 1] = {
            index = m.index,
            itemID = c.itemID,
            subClassID = m.subClassID,
            name = m.name,
            texture = m.texture,
            quality = m.quality,
            have = have,
            target = c.target,
            pack = pack,
            packs = packs,
            buyQty = buyQty,
            maxStack = mMaxStack,
            unitPrice = m.price,
            cost = cost,
            isBestAmmo = c.isBestAmmo,
            limitedBy = limitedBy,
          }
          if dbg then
            dbg[#dbg + 1] = string.format("%s: BUY x%d (%d pack(s) of %d) for %d copper%s.",
              m.name, buyQty, packs, pack, cost, limitedBy and (" [" .. limitedBy .. "]") or "")
          end
        end
      end
    end
  end

  return plan, totalCost, needsRetry, dbg
end

---------------------------------------------------------------------------
-- Purchase execution
---------------------------------------------------------------------------
local function FindMerchantSlotFor(entry)
  if MerchantItemID(entry.index) == entry.itemID then return entry.index end
  local n = MerchantNumItems()
  for i = 1, n do
    if MerchantItemID(i) == entry.itemID then return i end
  end
  return nil
end

local popup

local function ExecutePlan(plan, totalCost)
  if not merchantOpen then
    ns.Print("vendor window is closed; nothing purchased.")
    if popup then popup:Hide() end
    return
  end
  if PlayerMoney() < totalCost then
    ns.Print("not enough gold to restock (" .. FormatMoney(totalCost) .. " needed).")
    return
  end

  local summary = {}
  local purchasedAmmo = {}
  local actualSpent = 0
  for _, entry in ipairs(plan) do
    local idx = FindMerchantSlotFor(entry)
    if idx then
      if entry.pack > 1 then
        local calls = math.min(entry.packs, MAX_BUY_CALLS)
        for _ = 1, calls do
          BuyMerchantItem(idx)
        end
        local bought = calls * entry.pack
        actualSpent = actualSpent + calls * entry.unitPrice
        summary[#summary + 1] = string.format("%s x%s", entry.name, FormatCount(bought))
      else
        local remaining = entry.buyQty
        local step = math.max(1, entry.maxStack or 1)
        local calls = 0
        while remaining > 0 and calls < MAX_BUY_CALLS do
          local chunk = math.min(remaining, step)
          BuyMerchantItem(idx, chunk)
          remaining = remaining - chunk
          calls = calls + 1
        end
        local bought = entry.buyQty - remaining
        actualSpent = actualSpent + bought * entry.unitPrice
        summary[#summary + 1] = string.format("%s x%s", entry.name, FormatCount(bought))
      end
      if entry.isBestAmmo and entry.subClassID then
        purchasedAmmo[#purchasedAmmo + 1] = { id = entry.itemID, sub = entry.subClassID }
      end
    end
  end

  handledThisVisit = true
  if popup then popup:Hide() end
  if #summary > 0 then
    ns.Print("restocked " .. table.concat(summary, ", ") .. " (" .. FormatMoney(actualSpent) .. ").")
  end
  local sweepAmmo = lastBagState and lastBagState.ammoBags or nil
  local sweepReagent = lastBagState and lastBagState.reagentBags or nil
  if #purchasedAmmo > 0 then
    C_Timer.After(0.45, function()
      for _, a in ipairs(purchasedAmmo) do
        MoveAmmoToSpecialtyBag(a.id, a.sub, sweepAmmo, sweepReagent)
      end
      NotifyUI()
    end)
  else
    C_Timer.After(0.3, NotifyUI)
  end
end

---------------------------------------------------------------------------
-- Confirmation popup (ArsenalForeverRestockPopup)
---------------------------------------------------------------------------
local MAX_ROWS = 4
local POPUP_W = 400
local ROW_H = 40

local function CreatePopup()
  if popup then return popup end

  local f = CreateFrame("Frame", "ArsenalForeverRestockPopup", UIParent, "BackdropTemplate")
  f:SetSize(POPUP_W, 180)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetFrameLevel(120)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
  f:SetBackdropBorderColor(0.85, 0.68, 0.25, 0.95)
  f:Hide()

  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(1, 1, 1, 1)
  if CreateColor and bg.SetGradient then
    pcall(bg.SetGradient, bg, "VERTICAL",
      CreateColor(0.11, 0.08, 0.08, 0.97), CreateColor(0.05, 0.04, 0.04, 0.98))
  else
    bg:SetColorTexture(0.08, 0.06, 0.06, 0.97)
  end

  local logo = f:CreateTexture(nil, "ARTWORK")
  if not pcall(logo.SetTexture, logo, MINIMAP_ICON, "CLAMP", "CLAMP", "TRILINEAR") then
    logo:SetTexture(MINIMAP_ICON)
  end
  logo:SetSize(22, 22)
  logo:SetPoint("TOPLEFT", 12, -10)

  local title = f:CreateFontString(nil, "OVERLAY")
  title:SetFont(FONT, 15, "OUTLINE")
  title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
  title:SetTextColor(0.96, 0.84, 0.45)
  title:SetText("Restock Supplies")
  f.title = title

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetSize(24, 24)
  close:SetPoint("TOPRIGHT", -4, -4)
  close:SetScript("OnClick", function()
    if not f.isPreview then handledThisVisit = true end
    f:Hide()
  end)

  local topRule = f:CreateTexture(nil, "ARTWORK")
  topRule:SetColorTexture(0.75, 0.16, 0.13, 0.75)
  topRule:SetHeight(1)
  topRule:SetPoint("TOPLEFT", 10, -38)
  topRule:SetPoint("TOPRIGHT", -10, -38)

  f.rows = {}
  for i = 1, MAX_ROWS do
    local row = CreateFrame("Frame", nil, f, "BackdropTemplate")
    row:SetSize(POPUP_W - 24, ROW_H - 2)
    row:SetPoint("TOPLEFT", 12, -44 - (i - 1) * ROW_H)
    row:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    row:SetBackdropColor(0.14, 0.10, 0.09, 0.65)
    row:SetBackdropBorderColor(0.32, 0.24, 0.14, 0.55)
    row:EnableMouse(true)
    row:Hide()

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("LEFT", 7, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local name = row:CreateFontString(nil, "OVERLAY")
    name:SetFont(FONT, 12, "OUTLINE")
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    name:SetWidth(196)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    row.name = name

    local sub = row:CreateFontString(nil, "OVERLAY")
    sub:SetFont(FONT, 10, "")
    sub:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 0)
    sub:SetWidth(196)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(false)
    sub:SetTextColor(0.75, 0.68, 0.56)
    row.sub = sub

    local price = row:CreateFontString(nil, "OVERLAY")
    price:SetFont(FONT, 11, "OUTLINE")
    price:SetPoint("BOTTOMRIGHT", -8, 6)
    price:SetJustifyH("RIGHT")
    row.price = price

    local qty = row:CreateFontString(nil, "OVERLAY")
    qty:SetFont(FONT, 12, "OUTLINE")
    qty:SetPoint("TOPRIGHT", -8, -5)
    qty:SetJustifyH("RIGHT")
    qty:SetTextColor(0.96, 0.84, 0.45)
    row.qty = qty

    row:SetScript("OnEnter", function(self)
      if self.itemID then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
        GameTooltip:Show()
      end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.rows[i] = row
  end

  local botRule = f:CreateTexture(nil, "ARTWORK")
  botRule:SetColorTexture(0.75, 0.16, 0.13, 0.75)
  botRule:SetHeight(1)
  botRule:SetPoint("BOTTOMLEFT", 10, 68)
  botRule:SetPoint("BOTTOMRIGHT", -10, 68)

  local totalLbl = f:CreateFontString(nil, "OVERLAY")
  totalLbl:SetFont(FONT, 12, "OUTLINE")
  totalLbl:SetPoint("BOTTOMLEFT", 14, 44)
  totalLbl:SetTextColor(0.90, 0.82, 0.66)
  totalLbl:SetText("Total cost")
  f.totalLbl = totalLbl

  local totalVal = f:CreateFontString(nil, "OVERLAY")
  totalVal:SetFont(FONT, 12, "OUTLINE")
  totalVal:SetPoint("BOTTOMRIGHT", -14, 44)
  totalVal:SetJustifyH("RIGHT")
  f.totalVal = totalVal

  local buyBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  buyBtn:SetSize(148, 24)
  buyBtn:SetPoint("BOTTOMLEFT", 14, 12)
  buyBtn:SetText("Buy Supplies")
  buyBtn:SetScript("OnClick", function()
    if f.isPreview then
      ns.Print("restock popup preview closed (no gold spent).")
      f:Hide()
      return
    end
    if f.plan then ExecutePlan(f.plan, f.totalCost or 0) end
  end)
  f.buyBtn = buyBtn

  local skipBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  skipBtn:SetSize(100, 24)
  skipBtn:SetPoint("BOTTOMRIGHT", -14, 12)
  skipBtn:SetText("Skip")
  skipBtn:SetScript("OnClick", function()
    if not f.isPreview then handledThisVisit = true end
    f:Hide()
  end)
  f.skipBtn = skipBtn

  popup = f
  return f
end

local function AnchorPopup(f)
  f:ClearAllPoints()
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
end

local function ShowPopup(plan, totalCost, isPreview)
  local f = CreatePopup()
  f.plan = plan
  f.totalCost = totalCost
  f.isPreview = isPreview and true or false
  f.title:SetText(isPreview and "Restock Supplies (Preview)" or "Restock Supplies")

  local count = math.min(#plan, MAX_ROWS)
  for i = 1, MAX_ROWS do
    local row = f.rows[i]
    local entry = plan[i]
    if entry and i <= count then
      row.itemID = entry.itemID
      row.icon:SetTexture(entry.texture or R.ItemIcon(entry.itemID) or "Interface\\Icons\\INV_Misc_QuestionMark")
      local r, g, b = QualityColor(entry.quality)
      row.name:SetTextColor(r, g, b)
      row.name:SetText(entry.name .. (entry.isBestAmmo and " |cffffd100[Best]|r" or ""))
      local subText = string.format("Have %s -> Target %s", FormatCount(entry.have), FormatCount(entry.target))
      if entry.limitedBy then
        subText = subText .. " |cffffa040(" .. entry.limitedBy .. ")|r"
      end
      row.sub:SetText(subText)
      row.qty:SetText("x" .. FormatCount(entry.buyQty))
      row.price:SetText(FormatMoney(entry.cost))
      row:Show()
    else
      row.itemID = nil
      row:Hide()
    end
  end

  local h = 44 + count * ROW_H + 78
  f:SetHeight(h)

  local affordable = isPreview or (PlayerMoney() >= totalCost)
  if affordable then
    f.totalLbl:SetText("Total cost")
    f.totalLbl:SetTextColor(0.90, 0.82, 0.66)
    f.totalVal:SetText(FormatMoney(totalCost))
    f.buyBtn:SetEnabled(true)
    f.buyBtn:SetText(isPreview and "Buy Supplies (Test)" or "Buy Supplies")
  else
    f.totalLbl:SetText("Not enough gold")
    f.totalLbl:SetTextColor(1.0, 0.32, 0.25)
    f.totalVal:SetText(FormatMoney(totalCost))
    f.buyBtn:SetEnabled(false)
    f.buyBtn:SetText("Buy Supplies")
  end

  AnchorPopup(f)
  f:Show()
  if f.Raise then f:Raise() end
end

function R:TestPopup()
  local sub = self:EquippedAmmoType()
  local sampleAmmo = (sub == 3) and "Mithril Gyro-Shot" or "Jagged Arrow"
  local cap = EquippedAmmoBagCapacity(sub, 200) or 1600
  local sampleHave = math.max(0, cap - 600)
  local sampleBuy = cap - sampleHave
  local ammoCost = math.floor(sampleBuy / 200) * 1500
  local plan = {
    {
      itemID = (sub == 3) and 10512 or 11285,
      name = sampleAmmo,
      texture = (sub == 3) and "Interface\\Icons\\INV_Ammo_Bullet_02" or "Interface\\Icons\\INV_Ammo_Arrow_02",
      quality = 1,
      have = sampleHave,
      target = cap,
      buyQty = sampleBuy,
      cost = ammoCost,
      isBestAmmo = true,
    },
  }
  ShowPopup(plan, ammoCost, true)
end

---------------------------------------------------------------------------
-- Events (zero CPU when disabled)
---------------------------------------------------------------------------
local emptyCheckedThisVisit = false
local lastMerchantCount = nil

local function CheckMerchant()
  pendingCheck = false
  if not merchantOpen or handledThisVisit or not (ns.db and ns.db.restockEnabled) then return end
  if popup and popup:IsShown() then return end
  local plan, totalCost, needsRetry = BuildPlan(false)
  if needsRetry and retryCount < MAX_RETRIES then
    retryCount = retryCount + 1
    pendingCheck = true
    C_Timer.After(0.35, CheckMerchant)
    return
  end
  if #plan > 0 then
    emptyCheckedThisVisit = false
    ShowPopup(plan, totalCost, false)
  elseif not needsRetry then
    emptyCheckedThisVisit = true
    lastMerchantCount = MerchantNumItems()
  end
end

local function ScheduleCheck(delay)
  if pendingCheck then return end
  pendingCheck = true
  C_Timer.After(delay or 0.15, CheckMerchant)
end

local evFrame = CreateFrame("Frame")
evFrame:SetScript("OnEvent", function(_, event)
  if event == "MERCHANT_SHOW" then
    merchantOpen = true
    handledThisVisit = false
    emptyCheckedThisVisit = false
    lastMerchantCount = nil
    retryCount = 0
    pcall(evFrame.RegisterEvent, evFrame, "BAG_UPDATE_DELAYED")
    if IsShiftKeyDown() then return end
    ScheduleCheck(0.15)
  elseif event == "MERCHANT_UPDATE" then
    if merchantOpen and not handledThisVisit and not (popup and popup:IsShown()) and not IsShiftKeyDown() then
      if emptyCheckedThisVisit and MerchantNumItems() == lastMerchantCount then return end
      ScheduleCheck(0.15)
    end
  elseif event == "BAG_UPDATE_DELAYED" then
    if merchantOpen then
      emptyCheckedThisVisit = false
    end
  elseif event == "MERCHANT_CLOSED" then
    merchantOpen = false
    handledThisVisit = false
    emptyCheckedThisVisit = false
    lastMerchantCount = nil
    lastBagState = nil
    retryCount = 0
    pendingCheck = false
    pcall(evFrame.UnregisterEvent, evFrame, "BAG_UPDATE_DELAYED")
    if popup then popup:Hide() end
  end
end)

function R:ApplySettings()
  if ns.db and ns.db.restockEnabled then
    pcall(evFrame.RegisterEvent, evFrame, "MERCHANT_SHOW")
    pcall(evFrame.RegisterEvent, evFrame, "MERCHANT_UPDATE")
    pcall(evFrame.RegisterEvent, evFrame, "MERCHANT_CLOSED")
  else
    evFrame:UnregisterAllEvents()
    if popup and not popup.isPreview then popup:Hide() end
  end
end

---------------------------------------------------------------------------
-- Developer debug command (/af restockdebug)
---------------------------------------------------------------------------
function R:Debug()
  local on = ns.db and ns.db.restockEnabled and true or false
  local bestOn = ns.db and ns.db.restockBestAmmo ~= false
  local sub, ammoName, weaponName = self:EquippedAmmoType()
  local cap = EquippedAmmoBagCapacity(sub, 200)
  ns.Print(string.format("Restock: enabled=%s bestUsable=%s autoTarget=%s merchantOpen=%s retries=%d",
    tostring(on), tostring(bestOn), tostring(cap or 1600), tostring(merchantOpen), retryCount))
  print("  Weapon:", weaponName or "none", "| Supply type:", ammoName or "none", "(sub=" .. tostring(sub) .. ")",
    "| Specialty bags:", AllSpecialtyBagsSummary() or "none")
  for bag = 0, MaxBagIndex() do
    local slots = NumBagSlots(bag)
    local free, bt = FreeBagSlots(bag)
    local scanFree = (slots > 0) and ScannedFreeSlots(bag, slots) or 0
    local kind = bag == 0 and "Backpack" or SpecialtyBagLabel(bag, bt) or "Regular"
    print(string.format("  Bag %d: %s (%d/%d free, scanFree=%d, type=%d)", bag, kind, free, slots, scanFree, bt))
  end
  if merchantOpen then
    local _, total, retry, dbg = BuildPlan(true)
    print(string.format("  Merchant items=%d needsRetry=%s totalCost=%d copper", MerchantNumItems(), tostring(retry), total))
    if dbg then
      for _, line in ipairs(dbg) do print("   - " .. line) end
    end
  end
end
