-- ArsenalForever - Killing blow alert: a banner under your character and a sound when you land the
-- killing blow on an enemy player (battlegrounds, arenas, world PvP).

local ADDON, ns = ...

local KB = {}
ns.KillingBlow = KB

local HOLD, FADE = 1.5, 1.0
local ABBEY_BELL = 7256
-- The look of DaylightUI's shells: a translucent dark gray gradient background, a dark border,
-- and a faint highlight along the top and bottom edges.
local FONT = "Interface\\AddOns\\ArsenalForever\\Media\\fonts\\ExpresswayFree.ttf"
local SHELL_BORDER = { 0.024, 0.024, 0.027, 1 }
local BG_GRAD = { lo = { 0.110, 0.110, 0.118, 0.85 }, hi = { 0.040, 0.040, 0.045, 0.85 } }

local banner = CreateFrame("Frame", "ArsenalForeverKillingBlow", UIParent, "BackdropTemplate")
banner:SetSize(300, 60)
banner:SetPoint("TOP", UIParent, "CENTER", 0, -160)
banner:SetFrameStrata("FULLSCREEN_DIALOG")
banner:SetFrameLevel(100)
banner:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
banner:SetBackdropBorderColor(unpack(SHELL_BORDER))
banner:Hide()

local bg = banner:CreateTexture(nil, "BACKGROUND")
bg:SetPoint("TOPLEFT", 1, -1)
bg:SetPoint("BOTTOMRIGHT", -1, 1)
bg:SetColorTexture(1, 1, 1, 1)
bg:SetGradient("HORIZONTAL", CreateColor(unpack(BG_GRAD.lo)), CreateColor(unpack(BG_GRAD.hi)))

for _, side in ipairs({ "TOP", "BOTTOM" }) do
  local line = banner:CreateTexture(nil, "BORDER")
  line:SetColorTexture(1, 1, 1, 0.06)
  line:SetHeight(1)
  line:SetPoint(side .. "LEFT", 1, side == "TOP" and -1 or 1)
  line:SetPoint(side .. "RIGHT", -1, side == "TOP" and -1 or 1)
end

banner.title = banner:CreateFontString(nil, "OVERLAY")
banner.title:SetFont(FONT, 20, "OUTLINE")
banner.title:SetPoint("BOTTOM", banner, "CENTER", 0, -1)
banner.title:SetTextColor(1, 0.2, 0.15)
banner.title:SetText("Killing Blow!")

banner.victim = banner:CreateFontString(nil, "OVERLAY")
banner.victim:SetFont(FONT, 14, "OUTLINE")
banner.victim:SetPoint("TOP", banner, "CENTER", 0, -5)
banner.victim:SetTextColor(1, 0.85, 0.4)

local elapsed = 0
banner:SetScript("OnUpdate", function(self, dt)
  elapsed = elapsed + dt
  if elapsed >= HOLD + FADE then
    self:Hide()
  elseif elapsed > HOLD then
    self:SetAlpha(1 - (elapsed - HOLD) / FADE)
  end
end)

function KB:Show(victim)
  if victim and not (issecretvalue and issecretvalue(victim)) and Ambiguate then
    victim = Ambiguate(victim, "short")
  end
  if not pcall(banner.victim.SetText, banner.victim, victim or "") then banner.victim:SetText("") end
  elapsed = 0
  banner:SetAlpha(1)
  banner:Show()
  if ns.db.killSound then PlaySound(ABBEY_BELL, "Master") end
end

-- Forever keeps the combat log (and its "You killed X" lines) for the Blizzard UI, and PARTY_KILL
-- hides who killed whom in battlegrounds. In PvP instances we prefer the readable BG scoreboard
-- killing-blow counter (enemy players only), retrying throttled or stale score requests over a
-- short window so a final kill is never stranded. Outside BGs (or before the scoreboard seeds),
-- we check your lifetime "Total Killing Blows" statistic paired with an honourable kill
-- (PLAYER_PVP_KILLS_CHANGED for you) at or after PARTY_KILL within PAIR seconds so enemy pets
-- don't trigger false alerts while delayed stat updates still catch an early HK.
-- Where the statistic is missing, a hidden attacker whose unit token comes back nil in a
-- battleground counts as you (your kills read nil, teammates' secret).
-- /af kbdebug prints what the game delivers, with times, to check against the combat log.
local TOTAL_KB_ACHIEVEMENT = 1487
local RECHECK = { 0, 0.5, 1.5 }   -- s; the statistic can update a moment after the event
local NAME_TTL = 5                -- s; how long a kill's victim name is kept for the alert
local DEDUPE = 0.25               -- s; fallback-only dedupe (counter rises are already unique)
local PAIR = 1.5                  -- s; how long after a killing blow its honourable kill may come
local SCORE_POLL = 1.1            -- s; minimum interval between RequestBattlefieldScoreData calls
local SCORE_WINDOW = 3.5          -- s; keep retrying BG score requests after a kill
local SEED_WINDOW = 8.0           -- s; keep polling on BG entry until knownBGKB is seeded

local issecret = issecretvalue or function() return false end

local function Readable(v)
  return not issecret(v) and v ~= nil
end

local debug = false
local function Dbg(fmt, ...)
  if debug then ns.Print(string.format("|cff999999[kb %s]|r ", date("%H:%M:%S")) .. string.format(fmt, ...)) end
end
local function Str(v)
  if v == nil then return "nil" end
  if issecret(v) then return "<secret>" end
  return tostring(v)
end

local function InPvPInstance()
  local _, kind = IsInInstance()
  return kind == "pvp" or kind == "arena"
end

local active = false
local knownKB, knownBGKB, knownBGKBAt = nil, nil, nil
local lastKill          -- the latest PARTY_KILL: { at, isPlayer, name }
local lastPlayerKill    -- the latest non-NPC PARTY_KILL (isPlayer ~= false): { at, isPlayer, name }
local pending           -- killing blow waiting for its honourable kill: { at, name, confirmed }
local lastHK            -- timestamp of the latest unconsumed PLAYER_PVP_KILLS_CHANGED("player")
local lastScoreReq = -math.huge
local scoreCheckUntil = -math.huge
local scoreSeedOnly = false
local scoreTimerScheduled = false
local lastAlert = -math.huge

-- Your lifetime killing blows, or nil when this client doesn't track them.
local function TotalKB()
  if GetStatistic then
    local ok, v = pcall(GetStatistic, TOTAL_KB_ACHIEVEMENT)
    v = ok and Readable(v) and tonumber(v) or nil
    if v then return v end
  end
  return nil
end

-- Your battleground killing blows from the scoreboard (enemy players only), or nil if unavailable.
local function BattlegroundKB()
  if not InPvPInstance() then return nil end
  local myGUID = UnitGUID and UnitGUID("player") or nil
  if not Readable(myGUID) then myGUID = nil end
  if C_PvP and C_PvP.GetScoreInfoByPlayerGuid and myGUID then
    local ok, info = pcall(C_PvP.GetScoreInfoByPlayerGuid, myGUID)
    if ok and not issecret(info) and type(info) == "table" and Readable(info.killingBlows) and type(info.killingBlows) == "number" then
      return info.killingBlows
    end
  end
  if C_PvP and C_PvP.GetScoreInfo and GetNumBattlefieldScores and myGUID then
    local count = GetNumBattlefieldScores()
    if Readable(count) and type(count) == "number" then
      for i = 1, count do
        local ok, info = pcall(C_PvP.GetScoreInfo, i)
        if ok and not issecret(info) and type(info) == "table" and Readable(info.guid) and info.guid == myGUID
          and Readable(info.killingBlows) and type(info.killingBlows) == "number" then
          return info.killingBlows
        end
      end
    end
  end
  if GetNumBattlefieldScores and GetBattlefieldScore and UnitName then
    local myName = UnitName("player")
    if Readable(myName) then
      local myFull
      if UnitFullName then
        local n, r = UnitFullName("player")
        if Readable(n) and Readable(r) and r ~= "" then myFull = n .. "-" .. r end
      end
      local count = GetNumBattlefieldScores()
      if Readable(count) and type(count) == "number" then
        local shortMy = Ambiguate and Ambiguate(myName, "short") or myName
        local fallbackKB
        for i = 1, count do
          local name, kb = GetBattlefieldScore(i)
          if Readable(name) and Readable(kb) and type(kb) == "number" then
            if name == myFull or name == myName then
              return kb
            elseif fallbackKB == nil and Ambiguate and Ambiguate(name, "short") == shortMy then
              fallbackKB = kb
            end
          end
        end
        if fallbackKB ~= nil then return fallbackKB end
      end
    end
  end
  return nil
end

local function DoScoreRequest()
  if not (active and InPvPInstance() and RequestBattlefieldScoreData) then return false end
  lastScoreReq = GetTime()
  pcall(RequestBattlefieldScoreData)
  return true
end

local PumpBGScore
local function ScheduleScorePump(wait)
  if scoreTimerScheduled then return end
  scoreTimerScheduled = true
  C_Timer.After(wait, PumpBGScore)
end

PumpBGScore = function()
  scoreTimerScheduled = false
  if not (active and InPvPInstance() and RequestBattlefieldScoreData) then
    scoreCheckUntil = -math.huge
    scoreSeedOnly = false
    return
  end
  if scoreSeedOnly and knownBGKB ~= nil then
    scoreCheckUntil = -math.huge
    scoreSeedOnly = false
    return
  end
  local now = GetTime()
  if now > scoreCheckUntil then
    scoreSeedOnly = false
    return
  end
  local since = now - lastScoreReq
  if since >= SCORE_POLL then
    DoScoreRequest()
    since = 0
  end
  if not (scoreSeedOnly and knownBGKB ~= nil) then
    local wait = math.max(0.1, SCORE_POLL - since)
    if now + wait <= scoreCheckUntil then
      ScheduleScorePump(wait)
    end
  end
end

local function RequestBGScoreSoon(seedOnly)
  if not (active and InPvPInstance() and RequestBattlefieldScoreData) then return end
  if seedOnly and knownBGKB ~= nil then return end
  local now = GetTime()
  local window = seedOnly and SEED_WINDOW or SCORE_WINDOW
  if not seedOnly then
    scoreSeedOnly = false
  elseif now > scoreCheckUntil then
    scoreSeedOnly = true
  end
  if now + window > scoreCheckUntil then
    scoreCheckUntil = now + window
  end
  local since = now - lastScoreReq
  if since >= SCORE_POLL then
    DoScoreRequest()
    since = 0
  end
  if not (scoreSeedOnly and knownBGKB ~= nil) then
    local wait = math.max(0.1, SCORE_POLL - since)
    if now + wait <= scoreCheckUntil then
      ScheduleScorePump(wait)
    end
  end
end

local function Alert(name, confirmed)
  local now = GetTime()
  if not confirmed and now - lastAlert < DEDUPE then return end
  lastAlert = now
  Dbg("ALERT killing blow")
  if ns.db.killAlert then KB:Show(name) end
end

-- Is the victim a player? true / false from a readable GUID or unit token, nil when it is secret.
local function VictimIsPlayer(guid)
  if Readable(guid) then return guid:find("^Player%-") ~= nil end
  if UnitTokenFromGUID and UnitIsPlayer then
    local ok, token = pcall(UnitTokenFromGUID, guid)
    if ok and Readable(token) then
      local isP = UnitIsPlayer(token)
      if Readable(isP) then return isP and true or false end
    end
  end
  if debug and GetPlayerInfoByGUID then
    local ok, class = pcall(GetPlayerInfoByGUID, guid)
    Dbg("  victim player info: %s", ok and Str(class) or "error")
  end
  return nil
end

local function PlayerNameByGUID(g)
  local _, _, _, _, _, n = GetPlayerInfoByGUID(g)
  return n
end

-- The victim's name. A secret name can still be shown, just not read.
local function VictimName(guid)
  local fn = Readable(guid) and PlayerNameByGUID or UnitNameFromGUID
  if not fn then return nil end
  local ok, name = pcall(fn, guid)
  return ok and name or nil
end

local function QueuePending(name, confirmed)
  local p = { at = GetTime(), name = name, confirmed = confirmed }
  pending = p
  C_Timer.After(PAIR, function()
    if pending == p then
      Dbg("no honourable kill followed (pet or NPC): no alert")
      pending = nil
    end
  end)
end

-- Notes a killing blow if your total went up since last time.
local function CheckTotal()
  local n = TotalKB()
  if not n then return end
  local now = GetTime()
  local rose = knownKB and n > knownKB
  if rose then Dbg("total killing blows %d -> %d", knownKB, n) end
  knownKB = n
  if not rose then return end
  local kill = lastKill and now - lastKill.at < NAME_TTL and lastKill or nil
  -- When the BG scoreboard was already seeded before this kill, it tracks enemy player killing blows exclusively.
  if knownBGKB ~= nil and (not kill or (knownBGKBAt and knownBGKBAt <= kill.at)) then return end
  if kill and kill.isPlayer == false then
    Dbg("victim isn't a player (pet or NPC): no alert")
    return
  end
  local name = kill and kill.name
  if lastHK and ((kill and lastHK >= kill.at and lastHK - kill.at <= PAIR) or (not kill and now - lastHK <= PAIR)) then
    lastHK = nil
    pending = nil
    Alert(name, true)
    return
  end
  QueuePending(name, true)
end

local function OnBattlefieldScore()
  local n = BattlegroundKB()
  Dbg("UPDATE_BATTLEFIELD_SCORE bg=%s known=%s", Str(n), Str(knownBGKB))
  if not n then return end
  local now = GetTime()
  if knownBGKB == nil then
    knownBGKB = n
    knownBGKBAt = now
    return
  end
  local rose = n > knownBGKB
  if rose then Dbg("BG killing blows %d -> %d", knownBGKB, n) end
  knownBGKB = n
  if not rose then return end
  pending = nil
  lastHK = nil
  local kill = lastPlayerKill and now - lastPlayerKill.at < NAME_TTL and lastPlayerKill or nil
  Alert(kill and kill.name, true)
end

local recheckPending = {}
local function CheckSoon()
  for _, delay in ipairs(RECHECK) do
    if delay == 0 then
      CheckTotal()
    elseif not recheckPending[delay] then
      recheckPending[delay] = true
      C_Timer.After(delay, function()
        recheckPending[delay] = nil
        CheckTotal()
      end)
    end
  end
end

local function OnHonourableKill()
  local now = GetTime()
  Dbg("honourable kill, total=%s bg=%s", Str(TotalKB()), Str(knownBGKB))
  lastHK = now
  if InPvPInstance() then RequestBGScoreSoon(false) end
  if knownBGKB == nil and TotalKB() then
    CheckSoon()
  else
    CheckTotal()
  end
  if pending and now - pending.at <= PAIR then
    local name, confirmed = pending.name, pending.confirmed
    pending = nil
    lastHK = nil
    Alert(name, confirmed)
  end
end

-- Fallback without the statistic: is this (possibly secret) attacker GUID you?
local function IsMe(guid)
  if Readable(guid) then return guid == UnitGUID("player") end
  local ok, token = pcall(UnitTokenFromGUID or error, guid)
  Dbg("  attacker token=%s", ok and Str(token) or "error")
  if ok and Readable(token) then
    local me = UnitIsUnit(token, "player")
    return Readable(me) and me or false
  end
  return ok and token == nil and InPvPInstance()
end

local function OnPartyKill(attackerGUID, targetGUID)
  if attackerGUID == nil or targetGUID == nil then return end
  local now = GetTime()
  local isPlayer = VictimIsPlayer(targetGUID)
  Dbg("PARTY_KILL attacker=%s target=%s player=%s total=%s bg=%s", Str(attackerGUID), Str(targetGUID),
    Str(isPlayer), Str(TotalKB()), Str(knownBGKB))
  local name = isPlayer ~= false and VictimName(targetGUID) or nil
  lastKill = { at = now, isPlayer = isPlayer, name = name }
  if isPlayer == false then return end
  lastPlayerKill = lastKill
  if InPvPInstance() then RequestBGScoreSoon(false) end
  if knownBGKB ~= nil then
    return
  elseif TotalKB() then
    CheckSoon()
  elseif (isPlayer or InPvPInstance()) and IsMe(attackerGUID) then
    if isPlayer == true then
      Alert(lastPlayerKill.name, false)
    elseif lastHK and lastHK >= now and now - lastHK <= PAIR then
      lastHK = nil
      Alert(lastPlayerKill.name, false)
    else
      QueuePending(lastPlayerKill.name, false)
    end
  end
end

local function ResetState()
  knownKB = TotalKB()
  knownBGKB = BattlegroundKB()
  knownBGKBAt = knownBGKB ~= nil and GetTime() or nil
  lastKill, lastPlayerKill, pending, lastHK = nil, nil, nil, nil
  scoreCheckUntil = -math.huge
  scoreSeedOnly = false
  if InPvPInstance() and knownBGKB == nil then
    RequestBGScoreSoon(true)
  end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, a, b)
  if event == "PARTY_KILL" then
    OnPartyKill(a, b)
  elseif event == "PLAYER_PVP_KILLS_CHANGED" then
    if a == "player" then OnHonourableKill() end
  elseif event == "UPDATE_BATTLEFIELD_SCORE" then
    OnBattlefieldScore()
  else
    ResetState()
  end
end)

-- Only (un)registers when the alert is switched on or off, so changing another setting doesn't
-- re-read the total between a kill and its statistic update.
local function Register(on)
  on = on and true or false
  if on == active then return end
  active = on
  events:UnregisterAllEvents()
  if not on then
    scoreCheckUntil = -math.huge
    scoreSeedOnly = false
    pending = nil
    return
  end
  for _, ev in ipairs({ "PARTY_KILL", "PLAYER_PVP_KILLS_CHANGED", "PLAYER_ENTERING_WORLD", "UPDATE_BATTLEFIELD_SCORE" }) do
    pcall(events.RegisterEvent, events, ev)
  end
  ResetState()
end

function KB:ToggleDebug()
  debug = not debug
  ns.Print("killing blow debug " .. (debug and "on: details print here during kills." or "off."))
  Register(debug or ns.db.killAlert)
  Dbg("total=%s bg=%s", Str(TotalKB()), Str(BattlegroundKB()))
end

function KB:ApplySettings()
  banner:SetScale(ns.db.scale)
  Register(ns.db.killAlert or debug)
  if not ns.db.killAlert then banner:Hide() end
end
