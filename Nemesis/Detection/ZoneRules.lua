-- ArsenalForever/Nemesis - Zone rules
-- Decides whether a death/kill here counts as open-world PvP, and whether a
-- unit is an enemy-faction player.

local ADDON, root = ...
local ns = root.Nemesis

local Z = {}
ns.ZoneRules = Z

local function ZonePvPType()
  local pvpType = ns.Call("C_PvP.GetZonePVPInfo")
  if pvpType == nil then pvpType = ns.Call("GetZonePVPInfo") end
  return ns.Safe(pvpType)
end

-- Returns trackable(bool), reason(string)
function Z:IsTrackable()
  local s = ns.settings or {}
  local inInstance, instanceType = IsInInstance()
  inInstance, instanceType = ns.Safe(inInstance), ns.Safe(instanceType)

  local battlefield = ns.Safe(ns.Call("C_PvP.IsActiveBattlefield")) == true
  if instanceType == "arena" or ns.Safe(ns.Call("IsActiveBattlefieldArena")) == true then
    return false, "arena"
  end
  if instanceType == "pvp" or battlefield or ns.Safe(ns.Call("C_PvP.IsBattleground")) == true then
    if s.excludeBattlegrounds ~= false then return false, "battleground" end
    return true, "battleground (allowed by settings)"
  end
  if inInstance then return false, "instance:" .. tostring(instanceType) end

  local pvpType = ZonePvPType()
  if pvpType == "sanctuary" then return false, "sanctuary" end
  if pvpType == "arena" or pvpType == "combat" then
    if s.includeSpecialZones then return true, "special pvp zone (allowed by settings)" end
    return false, "special pvp zone:" .. pvpType
  end
  return true, "world:" .. tostring(pvpType or "unknown")
end

function Z:IsEnemyPlayer(unit)
  if not unit or not ns.Safe(UnitExists(unit)) then return false end
  if not ns.Safe(UnitIsPlayer(unit)) then return false end
  if ns.Safe(UnitIsUnit(unit, "player")) then return false end
  local theirs = ns.Safe((UnitFactionGroup(unit)))
  local mine = ns.char and ns.char.faction
  if theirs and mine and theirs ~= "Neutral" and mine ~= "Neutral" then
    return theirs ~= mine
  end
  return (ns.Safe(UnitIsEnemy("player", unit)) and ns.Safe(UnitCanAttack("player", unit))) and true or false
end
