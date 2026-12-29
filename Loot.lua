-- ArsenalForever - Fast loot (Items tab): takes everything from a corpse the moment it opens.
-- Hold the auto loot key (Shift by default) to see the loot window instead.

local ADDON, ns = ...

local L = {}
ns.Loot = L

local issecret = issecretvalue or function() return false end
local lastAt, lastSource = 0, nil

-- The corpse (or object) being looted, so a repeat event for it can be told from a new corpse.
local function Source()
  local guid = GetLootSourceInfo and GetLootSourceInfo(1)
  if issecret(guid) or guid == nil then return nil end
  return guid
end

local f = CreateFrame("Frame")
f:SetScript("OnEvent", function()
  if not (ns.db and ns.db.fastLoot) or IsModifiedClick("AUTOLOOTTOGGLE") then return end
  local n = GetNumLootItems()
  if not n or issecret(n) or n <= 0 then return end
  -- LOOT_READY can fire twice for one corpse.
  local now, source = GetTime(), Source()
  if source ~= nil and source == lastSource and now - lastAt < 0.3 then return end
  if source == nil and lastSource == nil and now - lastAt < 0.3 then return end
  lastAt, lastSource = now, source
  for i = n, 1, -1 do LootSlot(i) end
end)

function L:ApplySettings()
  if ns.db and ns.db.fastLoot then
    f:RegisterEvent("LOOT_READY")
  else
    f:UnregisterEvent("LOOT_READY")
  end
end
