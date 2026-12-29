-- ArsenalForever/Nemesis - Revenge
-- Records a revenge kill when the player (or their pet) lands the killing blow
-- on a known enemy.
--
-- Forever: PARTY_KILL(attackerGUID, targetGUID) exists but is marked
-- SecretWhenUnitIdentityRestricted. When either GUID is secret the kill is
-- simply not recorded (degraded, never guessed).

local ADDON, root = ...
local ns = root.Nemesis
local C = ns.Const

local Revenge = {}
ns.Revenge = Revenge

local recent = {} -- targetGUID -> GetTime(), guards against duplicate events

local function IsMine(guid)
  return guid == ns.Safe(UnitGUID("player")) or guid == ns.Safe(UnitGUID("pet"))
end

function Revenge:OnPartyKill(attackerGUID, targetGUID)
  if not ns.settings.trackRevenge then return end
  attackerGUID, targetGUID = ns.Safe(attackerGUID), ns.Safe(targetGUID)
  if not attackerGUID or not targetGUID then
    ns.Debug:Log("PARTY_KILL with hidden identities ignored")
    return
  end
  if not IsMine(attackerGUID) or not targetGUID:find("^Player%-") then return end

  local now = GetTime()
  if recent[targetGUID] and now - recent[targetGUID] < 10 then return end
  for g, t in pairs(recent) do
    if now - t >= 10 then recent[g] = nil end
  end
  recent[targetGUID] = now

  local trackable, reason = ns.ZoneRules:IsTrackable()
  if not trackable then
    ns.Debug:Log("kill ignored (%s)", reason)
    return
  end

  local rec = ns.Ledger:FindByGUID(targetGUID)
  if not rec then
    local info = ns.Ledger:InfoFromGUID(targetGUID)
    if info and info.name then rec = ns.Ledger:Match(info) end
  end
  if rec and not rec.synthetic then
    ns.Rivalry:RecordRevenge(rec, C.CONFIDENCE.CONFIRMED)
  end
end

ns:Listen("DB_READY", function()
  ns:On("PARTY_KILL", function(...) Revenge:OnPartyKill(...) end)
end)
