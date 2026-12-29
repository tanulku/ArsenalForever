-- ArsenalForever - Mount swap (World tab): puts on the trinkets you picked when you mount, and the
-- trinkets you wore back on when you dismount. The game blocks gear swaps in combat and while dead,
-- so a swap that has to wait happens the moment it can. It also refuses them while you cast or loot
-- (clicking a herb from your mount dismounts you straight into gathering): those swaps wait for the
-- cast and the loot to end.

local ADDON, ns = ...

local M = {}
ns.MountSwap = M

-- Upper and lower trinket slots on the character window.
M.SLOTS = { 13, 14 }
local MAX_TRIES = 3
local WAIT_EVERY = 0.5   -- s; how often a swap waiting for a cast or loot to end looks again

local issecret = issecretvalue or function() return false end

local function CharDB()
  ArsenalForeverCharDB = ArsenalForeverCharDB or {}
  local c = ArsenalForeverCharDB
  c.mountTrinkets = c.mountTrinkets or {}
  -- [slot] = { worn = the item to put back (nil: the slot was empty), put = the mount trinket }.
  -- Saved, so a /reload or logout while mounted still puts your trinkets back.
  c.mountSaved = c.mountSaved or {}
  return c
end

local function Count(id)
  local fn = C_Item and C_Item.GetItemCount or GetItemCount
  return fn and fn(id) or 0
end

local function Equip(id, slot)
  local fn = C_Item and C_Item.EquipItemByName or EquipItemByName
  fn(id, slot)
end

function M.IsTrinket(id)
  local fn = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  if not (fn and id) then return false end
  return select(4, fn(id)) == "INVTYPE_TRINKET"
end

function M.Icon(id)
  if not id then return nil end
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
  return GetItemIcon and GetItemIcon(id)
end

local SyncEvents

function M:Get(slot)
  return CharDB().mountTrinkets[slot]
end

function M:Set(slot, id)
  CharDB().mountTrinkets[slot] = id
  if SyncEvents then SyncEvents() end
  self:Update()
end

local function HostileTarget()
  local ex = UnitExists("target")
  if issecret(ex) or not ex then return false end
  local atk = UnitCanAttack("player", "target")
  if issecret(atk) or atk ~= true then return false end
  local dead = UnitIsDead("target")
  if not issecret(dead) and dead == true then return false end
  return true
end

function M:Wanted()
  if not (ns.db and ns.db.mountSwap) or not IsMounted() then return false end
  if ns.db.mountSwapTarget and HostileTarget() then return false end
  return true
end

local lastWant, tries, retrying, waiting = nil, 0, false, false

-- Casting, channelling or looting: the game refuses gear swaps.
local function Occupied()
  local cast = UnitCastingInfo and UnitCastingInfo("player")
  if issecret(cast) or cast then return true end
  local channel = UnitChannelInfo and UnitChannelInfo("player")
  if issecret(channel) or channel then return true end
  local loot = GetNumLootItems and GetNumLootItems()
  return type(loot) == "number" and loot > 0
end

local function WaitDone()
  waiting = false
  M:Update()
end

local function RetryDone()
  retrying = false
  M:Update()
end

function M:Update()
  if not ns.db then return end
  if SyncEvents then SyncEvents() end
  -- PLAYER_REGEN_ENABLED and PLAYER_UNGHOST / PLAYER_ALIVE call back once a swap can happen.
  if InCombatLockdown() or UnitIsDeadOrGhost("player") then return end
  local want = self:Wanted()
  if want ~= lastWant then lastWant, tries = want, 0 end
  local c = CharDB()
  if not want and next(c.mountSaved) == nil then return end
  if want and next(c.mountTrinkets) == nil and next(c.mountSaved) == nil then return end
  local cursor = GetCursorInfo and GetCursorInfo()
  local busy = cursor ~= nil
  local occupied, wait = Occupied(), false
  for _, slot in ipairs(M.SLOTS) do
    local put, saved = c.mountTrinkets[slot], c.mountSaved[slot]
    local worn = GetInventoryItemID("player", slot)
    if issecret(worn) or issecret(put) or issecret(saved and saved.put) or issecret(saved and saved.worn) then
      return
    end
    if busy or (IsInventoryItemLocked and IsInventoryItemLocked(slot)) then
      busy = true
    elseif want and put then
      if worn ~= put and Count(put) > 0 then
        if occupied then
          wait = true
        else
          if saved then saved.put = put else c.mountSaved[slot] = { worn = worn, put = put } end
          Equip(put, slot)
          busy = true
        end
      end
    elseif saved then
      if worn == saved.put and saved.worn and Count(saved.worn) > 0 then
        if occupied then
          wait = true
        else
          Equip(saved.worn, slot)
          busy = true
        end
      else
        -- Put back, swapped by hand, or the item is gone: nothing left to restore.
        c.mountSaved[slot] = nil
      end
    end
  end
  -- A swap waiting for a cast or loot to end: look again shortly, with its tries untouched.
  if wait then
    tries = 0
    if not waiting then
      waiting = true
      C_Timer.After(WAIT_EVERY, WaitDone)
    end
  end
  -- Swaps land a moment later: check again to confirm them, or retry one that didn't happen.
  if busy and not retrying and tries < MAX_TRIES then
    tries, retrying = tries + 1, true
    C_Timer.After(1, RetryDone)
  end
  if SyncEvents then SyncEvents() end
end

local MOUNT_EVENTS = { "PLAYER_ENTERING_WORLD", "PLAYER_MOUNT_DISPLAY_CHANGED",
  "PLAYER_REGEN_ENABLED", "PLAYER_UNGHOST", "PLAYER_ALIVE", "LOOT_CLOSED", "BAG_UPDATE_DELAYED" }
local MOUNT_UNIT_EVENTS = { "UNIT_AURA", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
  "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_STOP" }
local mounted
local eventsOn, targetEvOn = false, false
local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(_, event)
  if event == "BAG_UPDATE_DELAYED" and not (waiting or retrying or IsMounted() or next(CharDB().mountSaved) ~= nil) then
    return
  end
  if event == "UNIT_AURA" or event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
    local now = IsMounted() and true or false
    if now == mounted then return end
    mounted = now
  end
  M:Update()
end)
SyncEvents = function()
  local c = CharDB()
  local hasSaved = next(c.mountSaved) ~= nil
  local hasTrinkets = next(c.mountTrinkets) ~= nil
  local wantEvents = ((ns.db and ns.db.mountSwap and hasTrinkets) or hasSaved) and true or false
  local wantTarget = (wantEvents and ns.db and ns.db.mountSwap and ns.db.mountSwapTarget and hasTrinkets) and true or false
  if wantEvents == eventsOn and wantTarget == targetEvOn then return end
  eventsOn, targetEvOn = wantEvents, wantTarget
  f:UnregisterAllEvents()
  if not wantEvents then return end
  for _, ev in ipairs(MOUNT_EVENTS) do
    pcall(f.RegisterEvent, f, ev)
  end
  for _, ev in ipairs(MOUNT_UNIT_EVENTS) do
    pcall(f.RegisterUnitEvent, f, ev, "player")
  end
  if wantTarget then
    pcall(f.RegisterEvent, f, "PLAYER_TARGET_CHANGED")
  end
end
