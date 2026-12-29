-- ArsenalForever/Nemesis - Hate Meter and rivalry recording
-- HateMeter holds the pure scoring rules. Rivalry applies recorded encounters
-- to a record (counters, score, history) and announces them on the bus.
-- Automatic score (autoHate) and the user's manual adjustment are stored
-- separately; hateScore is always their clamped sum.

local ADDON, root = ...
local ns = root.Nemesis
local C = ns.Const
local H = C.HATE

local HM = {}
ns.HateMeter = HM

local Rivalry = {}
ns.Rivalry = Rivalry

function HM:Recalculate(rec)
  rec.autoHate = ns.Clamp(rec.autoHate or 0, H.MIN, H.MAX)
  -- Never store more manual adjustment than it takes to reach MIN/MAX, so the
  -- opposite button always has a visible effect.
  local manualMin = math.max(H.MANUAL_MIN, H.MIN - rec.autoHate)
  local manualMax = math.min(H.MANUAL_MAX, H.MAX - rec.autoHate)
  rec.manualHateAdjustment = ns.Clamp(rec.manualHateAdjustment or 0, manualMin, manualMax)
  rec.hateScore = ns.Clamp(rec.autoHate + rec.manualHateAdjustment, H.MIN, H.MAX)
  rec.rank = ns.Rankings:ForScore(rec.hateScore).key
  return rec.hateScore
end

function HM:AddAuto(rec, delta)
  rec.autoHate = (rec.autoHate or 0) + delta
  return self:Recalculate(rec)
end

-- Score gained for one more death. `zoneCount` includes this death.
function HM:DeathDelta(rec, now, zoneCount)
  local delta = (rec.deathsTo or 0) == 0 and H.FIRST_DEATH or H.REPEAT_DEATH
  local last = rec.lastKilledPlayerAt or 0
  if last > 0 and now - last <= H.QUICK_REPEAT_WINDOW then
    delta = delta + H.QUICK_REPEAT_BONUS
  end
  if zoneCount >= H.SAME_ZONE_COUNT then
    delta = delta + H.SAME_ZONE_BONUS
  end
  return delta
end

function HM:HasRivalry(rec)
  return (rec.deathsTo or 0) > 0 or (rec.revengeKills or 0) > 0
end

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------
-- `death` = { at, zone } captured at PLAYER_DEAD; defaults to now/current zone.
-- opts.group = number of enemies sharing this death; opts.quiet skips the
-- per-enemy announcement (a group banner is shown instead).
function Rivalry:RecordDeath(info, confidence, death, opts)
  opts = opts or {}
  local rec, created = ns.Ledger:FindOrCreate(info)
  local now = death and death.at or ns.Now()
  local zone = death and death.zone or ns.CurrentZone()
  local before = rec.hateScore

  rec.zoneDeaths = rec.zoneDeaths or {}
  local zoneCount = (rec.zoneDeaths[zone] or 0) + 1
  local delta = HM:DeathDelta(rec, now, zoneCount)

  rec.zoneDeaths[zone] = zoneCount
  rec.deathsTo = (rec.deathsTo or 0) + 1
  if confidence ~= C.CONFIDENCE.CONFIRMED then
    rec.likelyDeaths = (rec.likelyDeaths or 0) + 1
  end
  rec.lastKilledPlayerAt = now
  rec.lastDeathZone = zone
  rec.firstZone = rec.firstZone or zone
  rec.lastSeenAt = now
  rec.lastSeenZone = zone
  -- Seeing your killer right after the death is not a new sighting.
  rec.lastSightingBonusAt = now

  HM:AddAuto(rec, delta)
  ns.History:Add(rec, C.HISTORY.KIND_DEATH, zone, {
    confidence = confidence, at = now, group = (opts.group or 1) > 1 and opts.group or nil,
  })
  -- Your death count goes up once per death, however many enemies shared it.
  if not info.synthetic and ns.char and not (death and death.counted) then
    if death then death.counted = true end
    ns.char.pvpDeaths = (ns.char.pvpDeaths or 0) + 1
  end
  ns.Ledger:Changed(rec, "death")
  if not opts.quiet then
    ns:Fire("DEATH_RECORDED", rec, before, rec.hateScore, confidence, created)
  end
  return rec
end

function Rivalry:RecordRevenge(rec, confidence)
  local now, zone = ns.Now(), ns.CurrentZone()
  local before = rec.hateScore
  rec.revengeKills = (rec.revengeKills or 0) + 1
  rec.lastRevengeAt = now
  rec.lastRevengeZone = zone
  HM:AddAuto(rec, H.REVENGE)
  ns.History:Add(rec, C.HISTORY.KIND_REVENGE, zone, { confidence = confidence })
  ns.Ledger:Changed(rec, "revenge")
  ns:Fire("REVENGE_RECORDED", rec, before, rec.hateScore)
  return rec
end

-- Called when a known enemy becomes legitimately visible. The bonus and the
-- history entry are rate-limited so a lingering nameplate never farms hate.
function Rivalry:RecordSighting(rec, info)
  local now, zone = ns.Now(), ns.CurrentZone()
  local infoChanged = (info and ns.Ledger:UpdateInfo(rec, info)) and true or false
  local bonusChanged = false
  rec.lastSeenAt = now
  rec.lastSeenZone = zone
  if now - (rec.lastSightingBonusAt or 0) >= H.SIGHTING_WINDOW then
    rec.lastSightingBonusAt = now
    if HM:HasRivalry(rec) then HM:AddAuto(rec, H.SIGHTING) end
    ns.History:Add(rec, C.HISTORY.KIND_SEEN, zone)
    bonusChanged = true
  end
  if infoChanged or bonusChanged then
    ns.Ledger:Changed(rec, "seen")
  end
end

function Rivalry:AdjustManual(rec, step)
  rec.manualHateAdjustment = (rec.manualHateAdjustment or 0) + step
  HM:Recalculate(rec)
  ns.Ledger:Changed(rec, "manual")
end

function Rivalry:Forgive(rec)
  rec.autoHate = 0
  rec.manualHateAdjustment = 0
  HM:Recalculate(rec)
  ns.Ledger:Changed(rec, "manual")
end

function Rivalry:TogglePin(rec)
  rec.pinned = not rec.pinned
  ns.Ledger:Changed(rec, "pin")
end

function Rivalry:ToggleMute(rec)
  rec.muted = not rec.muted
  ns.Ledger:Changed(rec, "mute")
end

function Rivalry:SetNote(rec, text)
  rec.notes = (text or ""):sub(1, 255)
  ns.Ledger:Changed(rec, "note")
end

-- Debug only: forces the displayed score on a synthetic record.
function Rivalry:SetTestScore(rec, score)
  rec.autoHate = ns.Clamp(score, H.MIN, H.MAX) - (rec.manualHateAdjustment or 0)
  HM:Recalculate(rec)
  ns.Ledger:Changed(rec, "test")
end
