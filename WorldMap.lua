-- ArsenalForever - Standalone World Map, Cave & Dungeon Maps Window (/af map):
-- Clean, zero-taint floating window combining C_Map world/battleground tiles,
-- C_MapExplorationInfo explored overlays, C_AreaPoiInfo objectives, C_PvP flags
-- & vehicles, corpse marker, and native UnitPositionFrame with an integrated
-- floor-by-floor Dungeon Maps & Open-World Cave Maps (DungeonData.lua + CaveData.lua +
-- DungeonRenderer.lua). Completely isolated from Blizzard's WorldMapFrame (M)
-- and BattlefieldMapFrame. Resizable (260-440 px), draggable, opacity-adjustable
-- (10%-100%), and zero CPU / zero events while closed (unless dungeon auto-open
-- is opted in).

local ADDON, ns = ...

local WM = {}
ns.WorldMap = WM
local F = { colX = {}, rowY = {}, oColX = {}, oRowY = {} }

local CFG = {
  MIN_W = 260, MAX_W = 440, W_STEP = 40, DEFAULT_W = 440,
  MIN_ALPHA = 0.10, MAX_ALPHA = 1.00, ALPHA_STEP = 0.05,
  HEADER_H = 24, HEADER_FADE_IN = 0.16, HEADER_FADE_OUT = 0.25,
  DEFAULT_ASPECT = 668 / 1002,
  UPDATE_EVERY = 0.25, BG_LIVE_REFRESH_EVERY = 0.5, BG_POI_REFRESH_EVERY = 1.5,
  BOSS_KILL_TTL = 21600, CAVE_SMOOTH_EVERY = 0.05,
  FONT = "Interface\\AddOns\\ArsenalForever\\Media\\fonts\\ExpresswayFree.ttf",
  PLAYER_ARROW = "Interface\\Minimap\\MinimapArrow",
  DOT_TEX = "Interface\\AddOns\\ArsenalForever\\Media\\dot.tga",
  GLOW_TEX = "Interface\\AddOns\\ArsenalForever\\Media\\glow.tga",
  MAP_MASK = "Interface\\AddOns\\ArsenalForever\\Media\\map-mask.tga",
  MAP_SHADOW = "Interface\\AddOns\\ArsenalForever\\Media\\map-shadow.tga",
}

local issecret = ns.IsSecret or issecretvalue or function() return false end
local CleanNum = ns.CleanNum or function(v)
  if not issecret(v) and type(v) == "number" then return v end
  return nil
end
local CleanStr = ns.CleanStr or function(v)
  if not issecret(v) and type(v) == "string" and v ~= "" then return v end
  return nil
end

local function SafeStrCall(fn)
  if not fn then return nil end
  local ok, v = pcall(fn)
  return ok and CleanStr(v) or nil
end

local atlasExistsCache = {}
local function AtlasExists(name)
  if not (name and C_Texture and C_Texture.GetAtlasInfo) then return false end
  local cached = atlasExistsCache[name]
  if cached ~= nil then return cached end
  local ok, info = pcall(C_Texture.GetAtlasInfo, name)
  local exists = ok and not issecret(info) and info ~= nil
  atlasExistsCache[name] = exists
  return exists
end

function F.InBattleground()
  if not IsInInstance then return false end
  local ok, _, instType = pcall(IsInInstance)
  return ok and not issecret(instType) and instType == "pvp"
end

function F.SafeBool(fn, ...)
  if not fn then return false end
  local ok, v = pcall(fn, ...)
  return ok and not issecret(v) and v == true
end

local function CalcPoiSize(cw)
  return math.max(11, math.min(15, math.floor((cw or CFG.DEFAULT_W) * 0.022 + 2.5)))
end

local win, mapCanvas, mapMask, headerBar, playerPin, unitPosFrame, corpsePin, headerTitle, headerCoords, grip, parentBtn, dungeonBtn, homeBtn, evFrame
local pickerFrame, pickerScroll, pickerContent, pickerCatBtns, pickerRows = nil, nil, nil, {}, {}
local pickerCategory = "dungeons"
local autoOpenFrame = nil
local wasInDungeon = false
local bossTrackFrame = nil
local resetHooked = false
local headerAlpha, headerTarget = 0, 0
local StopTicker

-- Unified World / Cave / Dungeon state
local viewMode = "world"
local activeCave = nil
local activeCaveFloor = 1
local CAVE_UI = {
  tileCache = {},
  floorBar = nil, floorPrev = nil, floorNext = nil, floorText = nil,
  floorBarActive = false,
  smoothFrame = nil, smoothAccum = 0,
  lastPinX = nil, lastPinY = nil, lastFacing = nil,
}
local activeDungeon = nil
local activeFloor = 1
local instanceBossKills = {}
local lastInstanceKey = nil
local currentInstanceDungeonId = nil
local lastSubzone = nil

local RenderActiveDungeon
local RenderActiveCave
local UpdateCavePositions
local SetCaveSmoothActive
local CurrentPlayerCave
local ShowPlayerMap
local LayoutWindowSize
local SavePos
local ZoomToParentMap
local HandleDungeonCanvasClick

local function ApplyMapMask(tex)
  if mapMask and tex and tex.AddMaskTexture then
    pcall(tex.AddMaskTexture, tex, mapMask)
  end
end

local function ConfigureTileTexture(tex)
  if not tex then return end
  if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
  if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end
local unitPosActive = false
local unitPosErr = nil
local POOL = {
  tile = {}, overlay = {}, poi = {}, entrance = {},
  flag = {}, vehicle = {}, group = {}, gather = {},
}
local gatherRecFrame = nil
local lastGatherAttempt = nil
local RefreshCurrentGatherLayer
local lastPoiCount, lastFlagCount, lastVehicleCount = 0, 0, 0
local poiRefreshAccum = 0
local liveRefreshAccum = 0
local inBG = false
local lastCoordKey = nil
local ticker = nil
local viewingMapID = nil
local followPlayer = true
local curAspect = CFG.DEFAULT_ASPECT
local curLayerW, curLayerH = 1002, 668
local dragResize = nil

local function TargetWidth()
  local w = (ns.db and tonumber(ns.db.worldMapWidth)) or CFG.DEFAULT_W
  if w < CFG.MIN_W then w = CFG.MIN_W elseif w > CFG.MAX_W then w = CFG.MAX_W end
  return math.floor(w + 0.5)
end

local function TargetAlpha()
  local a = (ns.db and tonumber(ns.db.worldMapAlpha)) or 1.0
  if a < CFG.MIN_ALPHA then a = CFG.MIN_ALPHA elseif a > CFG.MAX_ALPHA then a = CFG.MAX_ALPHA end
  return a
end

local function NotifyUI()
  if WM.OnStateChanged then WM.OnStateChanged() end
end

local function PlayerBestMap()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local ok, id = pcall(C_Map.GetBestMapForUnit, "player")
  return ok and CleanNum(id) or nil
end

local mapInfoCache = {}
local mapHasArtCache = {}

local function MapInfo(mapID)
  if not (mapID and C_Map and C_Map.GetMapInfo) then return nil end
  local cached = mapInfoCache[mapID]
  if cached ~= nil then return cached ~= false and cached or nil end
  local ok, info = pcall(C_Map.GetMapInfo, mapID)
  if ok and not issecret(info) and type(info) == "table" then
    mapInfoCache[mapID] = info
    return info
  end
  mapInfoCache[mapID] = false
  return nil
end

local function MapHasArt(mapID)
  if not (mapID and C_Map and C_Map.GetMapArtLayers) then return false end
  local cached = mapHasArtCache[mapID]
  if cached ~= nil then return cached end
  local ok, layers = pcall(C_Map.GetMapArtLayers, mapID)
  local has = ok and not issecret(layers) and type(layers) == "table" and layers[1] ~= nil
  mapHasArtCache[mapID] = has
  return has
end

local function HideTiles()
  for _, t in ipairs(POOL.tile) do t:Hide() end
end

local function HideOverlays()
  for _, t in ipairs(POOL.overlay) do t:Hide() end
end

local function HidePOIs()
  for _, p in ipairs(POOL.poi) do p:Hide() end
  lastPoiCount = 0
end

local function HideDungeonEntrances()
  for _, p in ipairs(POOL.entrance) do p:Hide() end
end

local function HideFlags()
  for _, p in ipairs(POOL.flag) do p:Hide() end
  lastFlagCount = 0
end

local function HideVehicles()
  for _, p in ipairs(POOL.vehicle) do p:Hide() end
  lastVehicleCount = 0
end

local function HideCorpse()
  if corpsePin then corpsePin:Hide() end
end

local function HideGroupPins()
  if not F.groupPinsShown then return end
  for _, p in ipairs(POOL.group) do p:Hide() end
  F.groupPinsShown = false
end

local function HideGatherNodes()
  for _, p in ipairs(POOL.gather) do p:Hide() end
end

local function HideCaveFloorBar()
  CAVE_UI.floorBarActive = false
  if CAVE_UI.floorBar then CAVE_UI.floorBar:Hide() end
end

function F.HideWorldLayers()
  HideTiles()
  HideOverlays()
  HidePOIs()
  HideDungeonEntrances()
  HideFlags()
  HideVehicles()
  HideCorpse()
  HideGroupPins()
  HideGatherNodes()
  HideCaveFloorBar()
  SetCaveSmoothActive(false)
  if playerPin then playerPin:Hide() end
  if unitPosFrame then unitPosFrame:Hide() end
end

local function CurrentInstanceInfo()
  local instType = nil
  if IsInInstance then
    local ok, _, t = pcall(IsInInstance)
    if ok then instType = CleanStr(t) end
  end
  local instName, instID = nil, nil
  if GetInstanceInfo then
    local ok, name, t, _, _, _, _, _, id = pcall(GetInstanceInfo)
    if ok then
      instName = CleanStr(name)
      if not instType then instType = CleanStr(t) end
      instID = CleanNum(id)
    end
  end
  return instType, instName, instID
end

local function IsDungeonOrRaid(instType)
  return instType == "party" or instType == "raid"
end

local function CurrentSubzone()
  if GetSubZoneText then
    local ok, s = pcall(GetSubZoneText)
    s = ok and CleanStr(s) or nil
    if s then return s end
  end
  if GetMinimapZoneText then
    local ok, s = pcall(GetMinimapZoneText)
    s = ok and CleanStr(s) or nil
    if s then
      local z = nil
      if GetZoneText then
        local okZ, zv = pcall(GetZoneText)
        z = okZ and CleanStr(zv) or nil
      end
      if not z or s:lower() ~= z:lower() then
        return s
      end
    end
  end
  return nil
end

local function SyncDungeonHeaderAnchors()
  if not (headerTitle and headerCoords and parentBtn) then return end
  headerTitle:ClearAllPoints()
  headerTitle:SetPoint("LEFT", 8, 0)
  if viewMode == "dungeon" then
    headerCoords:Hide()
    headerTitle:SetPoint("RIGHT", parentBtn, "LEFT", -6, 0)
  else
    headerCoords:Show()
    headerTitle:SetPoint("RIGHT", headerCoords, "LEFT", -6, 0)
  end
end

local function GetDungeonKillTable(dungeonId, create)
  if not (ns.db and dungeonId) then return nil end
  if type(ns.db.bossKillsByDungeon) ~= "table" then
    if not create then return nil end
    ns.db.bossKillsByDungeon = {}
  end
  local now = (time and time()) or 0
  local rec = ns.db.bossKillsByDungeon[dungeonId]
  if type(rec) == "table" then
    local savedAt = tonumber(rec.savedAt) or 0
    if now > 0 and savedAt > 0 and (now - savedAt) > CFG.BOSS_KILL_TTL then
      ns.db.bossKillsByDungeon[dungeonId] = nil
      rec = nil
    end
  else
    rec = nil
  end
  if not rec and create then
    rec = { kills = {}, savedAt = now }
    ns.db.bossKillsByDungeon[dungeonId] = rec
  end
  if rec and type(rec.kills) ~= "table" then
    rec.kills = {}
  end
  return rec
end

local function SaveBossKills(dungeon)
  dungeon = dungeon or activeDungeon
  if not (ns.db and dungeon and dungeon.id) then return end
  local rec = GetDungeonKillTable(dungeon.id, true)
  if not rec then return end
  local killsCopy = {}
  for k, v in pairs(instanceBossKills) do
    if v then killsCopy[k] = true end
  end
  rec.kills = killsCopy
  rec.savedAt = (time and time()) or 0
end

local function LoadBossKillsForDungeon(dungeon)
  instanceBossKills = {}
  F.loadedKillsDungeonId = (dungeon and dungeon.id) or nil
  if not (ns.db and dungeon and dungeon.id) then return end
  local rec = GetDungeonKillTable(dungeon.id, false)
  if rec and type(rec.kills) == "table" then
    for k, v in pairs(rec.kills) do
      if v and type(k) == "string" then
        instanceBossKills[k] = true
      end
    end
  end
  -- Migrate legacy lastRun entry once if present and matching this dungeon.
  local legacy = ns.db.lastRun
  if type(legacy) == "table" and legacy.dungeonId == dungeon.id then
    local now = (time and time()) or 0
    local savedAt = tonumber(legacy.savedAt) or 0
    if not (now > 0 and savedAt > 0 and (now - savedAt) > CFG.BOSS_KILL_TTL) and type(legacy.bossKills) == "table" then
      for k, v in pairs(legacy.bossKills) do
        if v and type(k) == "string" then
          instanceBossKills[k] = true
        end
      end
      SaveBossKills(dungeon)
    end
    ns.db.lastRun = nil
  end
end

function F.SyncSavedInstanceKills(instName, dungeon)
  if not (GetNumSavedInstances and GetSavedInstanceInfo and GetSavedInstanceEncounterInfo and instName and dungeon and ns.DungeonData) then
    return
  end
  local okN, numS = pcall(GetNumSavedInstances)
  numS = okN and CleanNum(numS) or 0
  if not numS or numS <= 0 then return end
  local instLow = instName:lower()
  local changed = false
  for i = 1, numS do
    local okSI, sName, _, _, _, _, _, _, _, _, _, numEnc = pcall(GetSavedInstanceInfo, i)
    local sn = okSI and CleanStr(sName) or nil
    local total = okSI and CleanNum(numEnc) or 0
    if sn and sn:lower():find(instLow, 1, true) and total and total > 0 then
      for j = 1, total do
        local okE, bName, _, isKilled = pcall(GetSavedInstanceEncounterInfo, i, j)
        local bn = okE and CleanStr(bName) or nil
        if bn and not issecret(isKilled) and isKilled == true then
          local _, boss = ns.DungeonData:FindBoss(dungeon, bn)
          local key = (boss and boss.name and boss.name:lower()) or bn:lower()
          if not instanceBossKills[key] then
            instanceBossKills[key] = true
            changed = true
          end
        end
      end
      break
    end
  end
  if changed then
    SaveBossKills(dungeon)
  end
end

local function RecordBossKill(dungeon, rawName, switchFloor)
  if not (dungeon and dungeon.id and type(rawName) == "string" and rawName ~= "") then return false end
  local bfIdx, boss = nil, nil
  if ns.DungeonData then
    bfIdx, boss = ns.DungeonData:FindBoss(dungeon, rawName)
  end
  local key = (boss and boss.name and boss.name:lower()) or rawName:lower()
  local rec = GetDungeonKillTable(dungeon.id, true)
  if rec then
    rec.kills[key] = true
    rec.savedAt = (time and time()) or 0
    if F.StampRunSession then F.StampRunSession(rec) end
  end
  F.killedInThisVisit = true
  if activeDungeon and activeDungeon.id == dungeon.id then
    instanceBossKills[key] = true
    if switchFloor and bfIdx and currentInstanceDungeonId == dungeon.id and bfIdx ~= activeFloor then
      activeFloor = bfIdx
    end
    if viewMode == "dungeon" and win and win:IsShown() then
      RenderActiveDungeon()
    end
  end
  return true
end

local function ClearSavedBossKills(dungeonId)
  if ns.db then
    if dungeonId then
      if type(ns.db.bossKillsByDungeon) == "table" then
        ns.db.bossKillsByDungeon[dungeonId] = nil
      end
      if type(ns.db.lastRun) == "table" and ns.db.lastRun.dungeonId == dungeonId then
        ns.db.lastRun = nil
      end
    else
      ns.db.bossKillsByDungeon = {}
      ns.db.lastRun = nil
    end
  end
  if not dungeonId or (activeDungeon and activeDungeon.id == dungeonId) then
    instanceBossKills = {}
    F.loadedKillsDungeonId = (activeDungeon and activeDungeon.id) or nil
    if viewMode == "dungeon" and activeDungeon and win and win:IsShown() then
      RenderActiveDungeon()
    end
  end
end

function F.GetGroupMembers()
  local inRaid = false
  if IsInRaid then
    local okR, r = pcall(IsInRaid)
    if okR and not issecret(r) and r == true then inRaid = true end
  end
  local inGroup = inRaid
  if not inGroup and IsInGroup then
    local okG, g = pcall(IsInGroup)
    if okG and not issecret(g) and g == true then inGroup = true end
  end
  if not inGroup then return nil, nil, 0, false end

  local myName = nil
  if UnitName then
    local okP, p = pcall(UnitName, "player")
    myName = okP and CleanStr(p) or nil
    if myName then myName = myName:lower() end
  end

  local prefix = inRaid and "raid" or "party"
  local maxUnits = inRaid and 40 or 4
  local unknownLow = (type(UNKNOWNOBJECT) == "string" and UNKNOWNOBJECT ~= "") and UNKNOWNOBJECT:lower() or "unknown"
  local members = {}
  local list = {}
  local count = 0
  for i = 1, maxUnits do
    local okN, rawN = pcall(UnitName, prefix .. tostring(i))
    local nm = okN and CleanStr(rawN) or nil
    if nm and nm ~= "" then
      local low = nm:lower()
      if low ~= myName and low ~= "unknown" and low ~= unknownLow and not members[low] then
        members[low] = true
        count = count + 1
        list[count] = low
      end
    end
  end
  if count > 1 then table.sort(list) end
  return members, list, count, true
end

function F.GroupsOverlap(savedList, savedWasInGroup)
  local curMap, _, curCount, curInGroup = F.GetGroupMembers()
  if savedWasInGroup == nil then return true end
  if savedWasInGroup ~= curInGroup then return false end
  if not curInGroup then return true end
  if curCount == 0 or type(savedList) ~= "table" or #savedList == 0 then return true end
  for _, nm in ipairs(savedList) do
    if type(nm) == "string" and curMap[nm] then
      return true
    end
  end
  return false
end

function F.StampRunSession(rec)
  if not rec then return end
  local _, list, count, inGroup = F.GetGroupMembers()
  if not inGroup then
    rec.wasInGroup = false
    rec.group = nil
  elseif count > 0 then
    rec.wasInGroup = true
    rec.group = list
  end
  rec.completed = nil
  rec.leftGroup = nil
end

function F.CheckTargetForRunReset(found, instType, unit)
  if not (found and found.id and unit) then return false end
  if not (UnitExists and UnitCanAttack and UnitIsDead and UnitName) then return false end
  if UnitIsPlayer then
    local okPl, isPl = pcall(UnitIsPlayer, unit)
    if okPl and not issecret(isPl) and isPl == true then return false end
  end
  if UnitPlayerControlled then
    local okPc, isPc = pcall(UnitPlayerControlled, unit)
    if okPc and not issecret(isPc) and isPc == true then return false end
  end

  -- Alive-boss self-heal if an exact-match boss currently marked dead is alive
  local okE, exists = pcall(UnitExists, unit)
  if not (okE and not issecret(exists) and exists == true) then return false end
  local okA, canAtk = pcall(UnitCanAttack, "player", unit)
  if not (okA and not issecret(canAtk) and canAtk == true) then return false end
  local okD, isDead = pcall(UnitIsDead, unit)
  if not (okD and not issecret(isDead) and isDead == false) then return false end
  if UnitIsGhost then
    local okGh, isGhost = pcall(UnitIsGhost, unit)
    if okGh and not issecret(isGhost) and isGhost == true then return false end
  end
  local okN, rawN = pcall(UnitName, unit)
  local tName = okN and CleanStr(rawN) or nil
  if tName and ns.DungeonData then
    local _, boss = ns.DungeonData:FindBoss(found, tName, true)
    if boss and boss.name then
      if not activeDungeon or activeDungeon.id ~= found.id then
        LoadBossKillsForDungeon(found)
      end
      local key = boss.name:lower()
      if instanceBossKills[key] then
        if F.allowEntryReset == true and not F.killedInThisVisit then
          ClearSavedBossKills(found.id)
          F.killedInThisVisit = nil
        else
          instanceBossKills[key] = nil
          SaveBossKills(found)
          if viewMode == "dungeon" and activeDungeon and activeDungeon.id == found.id and win and win:IsShown() then
            RenderActiveDungeon()
          end
        end
        return true
      end
    end
  end
  return false
end

local function SyncDungeonFloorFromSubzone(dungeon, sub)
  if not (dungeon and dungeon.floors and #dungeon.floors > 1) then return false end
  local fIdx = nil
  if sub and ns.DungeonData then
    fIdx = ns.DungeonData:MatchSubzoneFloor(dungeon, sub)
  end
  -- Fallback when walking back up from Floor 2+ into Floor 1 where GetSubZoneText() is empty.
  if not fIdx and (not sub or sub == "") then
    local mini = SafeStrCall(GetMinimapZoneText)
    local zone = SafeStrCall(GetZoneText)
    local f1 = dungeon.floors[1]
    if mini and zone and mini:lower() == zone:lower() and f1 and f1.name and f1.name:lower() == mini:lower() then
      fIdx = 1
    end
  end
  if fIdx and fIdx ~= activeFloor then
    activeFloor = fIdx
    if viewMode == "dungeon" and activeDungeon and activeDungeon.id == dungeon.id and win and win:IsShown() then
      RenderActiveDungeon()
    end
    return true
  end
  return false
end

local dungeonCallbacks = {
  onStepFloor = function(delta)
    if not (activeDungeon and activeDungeon.floors and #activeDungeon.floors > 1) then return end
    local n = #activeDungeon.floors
    activeFloor = ((activeFloor - 1 + delta) % n) + 1
    if RenderActiveDungeon then RenderActiveDungeon() end
  end,
  onSelectFloor = function(floorIndex)
    if not (activeDungeon and activeDungeon.floors) then return end
    local f = math.max(1, math.min(#activeDungeon.floors, floorIndex or 1))
    activeFloor = f
    if RenderActiveDungeon then RenderActiveDungeon() end
  end,
  onSelectDungeon = function(dungeonId)
    if dungeonId and WM.ShowDungeon then WM:ShowDungeon(dungeonId, 1) end
  end,
  onToggleBoss = function(bossName)
    if WM.ToggleBossDefeated then WM:ToggleBossDefeated(bossName) end
  end,
  onCanvasClick = function(btn)
    if HandleDungeonCanvasClick then HandleDungeonCanvasClick(btn) end
  end,
  onDragStart = function()
    if win then win:StartMoving() end
  end,
  onDragStop = function()
    if win then
      win:StopMovingOrSizing()
      if SavePos then SavePos() end
    end
  end,
}

local dungeonRenderState = { bossKills = nil, inThisDungeon = false }

RenderActiveDungeon = function()
  if not (win and mapCanvas and ns.DungeonRenderer and activeDungeon) then return end
  viewMode = "dungeon"
  activeCave = nil
  if StopTicker then StopTicker() end
  F.HideWorldLayers()
  local floor = activeDungeon.floors and activeDungeon.floors[activeFloor]
  curAspect = (floor and floor.aspect) or CFG.DEFAULT_ASPECT
  LayoutWindowSize()

  local inThis = (currentInstanceDungeonId ~= nil and currentInstanceDungeonId == activeDungeon.id)

  if headerTitle then
    headerTitle:SetText(activeDungeon.name or "Dungeon")
  end
  if parentBtn then
    parentBtn:SetEnabled(true)
  end
  if homeBtn then
    homeBtn:SetAlpha(inThis and 1.0 or 0.65)
  end
  SyncDungeonHeaderAnchors()

  if activeDungeon and activeDungeon.id and F.loadedKillsDungeonId ~= activeDungeon.id then
    LoadBossKillsForDungeon(activeDungeon)
  end

  dungeonRenderState.bossKills = instanceBossKills
  dungeonRenderState.inThisDungeon = inThis
  dungeonRenderState.hoverAlpha = headerAlpha
  ns.DungeonRenderer:Render(mapCanvas, mapMask, activeDungeon, activeFloor, dungeonRenderState, dungeonCallbacks)
end

local function RefreshZoneKind()
  inBG = F.InBattleground()
  if not inBG and (lastFlagCount > 0 or lastVehicleCount > 0) then
    HideFlags()
    HideVehicles()
  end
end

local function UnitMapXY(mapID, unit)
  if not (mapID and C_Map and C_Map.GetPlayerMapPosition) then return nil, nil end
  local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, unit)
  if not (ok and not issecret(pos) and pos and pos.GetXY) then return nil, nil end
  local okXY, x, y = pcall(pos.GetXY, pos)
  if not okXY then return nil, nil end
  x, y = CleanNum(x), CleanNum(y)
  if x and y and x > 0 and x < 1 and y > 0 and y < 1 then
    return x, y
  end
  return nil, nil
end

function F.UpdateHeaderCoords()
  if not headerCoords then return end
  local px, py = nil, nil
  if viewMode == "cave" and activeCave and ns.CaveData and UnitPosition then
    local fl = activeCave.floors and activeCave.floors[activeCaveFloor]
    if fl then
      local okP, wX, wY, _, wMap = pcall(UnitPosition, "player")
      wX = okP and CleanNum(wX) or nil
      wY = okP and CleanNum(wY) or nil
      wMap = okP and CleanNum(wMap) or nil
      if wX and wY and wMap == activeCave.worldMap then
        local u, v = ns.CaveData:WorldToMap(fl, wX, wY)
        if u and v and u >= 0 and u <= 1 and v >= 0 and v <= 1 then
          px, py = u, v
        end
      end
    end
  elseif viewingMapID then
    px, py = UnitMapXY(viewingMapID, "player")
  end
  local key = px and py and (math.floor(px * 1000 + 0.5) * 10000 + math.floor(py * 1000 + 0.5)) or false
  if key == lastCoordKey then return end
  lastCoordKey = key
  if px and py then
    headerCoords:SetText(string.format("%.1f, %.1f", px * 100, py * 100))
  else
    headerCoords:SetText("")
  end
end

function F.SyncFloorBarHover(alpha)
  local a = tonumber(alpha) or 0
  if viewMode == "dungeon" and ns.DungeonRenderer and ns.DungeonRenderer.SetFloorBarAlpha then
    ns.DungeonRenderer:SetFloorBarAlpha(a)
  end
  if viewMode == "cave" and CAVE_UI.floorBar and CAVE_UI.floorBarActive then
    if a > 0.001 then
      CAVE_UI.floorBar:SetAlpha(a)
      CAVE_UI.floorBar:Show()
    else
      CAVE_UI.floorBar:SetAlpha(0)
      CAVE_UI.floorBar:Hide()
    end
  end
end

function F.HeaderFadeOnUpdate(self, elapsed)
  if headerAlpha < headerTarget then
    headerAlpha = math.min(headerTarget, headerAlpha + elapsed / CFG.HEADER_FADE_IN)
  elseif headerAlpha > headerTarget then
    headerAlpha = math.max(headerTarget, headerAlpha - elapsed / CFG.HEADER_FADE_OUT)
  end
  self:SetAlpha(headerAlpha)
  F.SyncFloorBarHover(headerAlpha)
  if headerAlpha == headerTarget then
    self:SetScript("OnUpdate", nil)
    if headerTarget == 0 then
      self:Hide()
      F.SyncFloorBarHover(0)
    end
  end
end

local function UpdateHeaderHover()
  if not (win and headerBar) then return end
  local want = (win:IsShown() and (dragResize ~= nil or (win.IsMouseOver and win:IsMouseOver()))) and 1 or 0
  if want == headerTarget then return end
  headerTarget = want
  if want == 1 and not headerBar:IsShown() then
    headerBar:SetAlpha(headerAlpha)
    headerBar:Show()
    lastCoordKey = nil
    F.UpdateHeaderCoords()
  end
  if want == 1 then
    F.SyncFloorBarHover(headerAlpha)
  end
  if headerAlpha ~= headerTarget then
    headerBar:SetScript("OnUpdate", F.HeaderFadeOnUpdate)
  end
end

LayoutWindowSize = function()
  if not win then return end
  local w = TargetWidth()
  local mapH = math.max(160, math.floor(w * curAspect + 0.5))
  win:SetSize(w, mapH)
  if mapCanvas then
    mapCanvas:SetSize(w, mapH)
  end
end

local function RenderOverlays(mapID, lw, lh, cw, ch)
  HideOverlays()
  if not (C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures) then return 0 end
  local ok, overlays = pcall(C_MapExplorationInfo.GetExploredMapTextures, mapID)
  if not (ok and not issecret(overlays) and type(overlays) == "table") then return 0 end

  local TILE = 256
  local sx, sy = cw / lw, ch / lh
  local used = 0
  for _, info in ipairs(overlays) do
    if not issecret(info) and type(info) == "table" and type(info.fileDataIDs) == "table" then
      local ow = CleanNum(info.textureWidth) or 0
      local oh = CleanNum(info.textureHeight) or 0
      local ox = CleanNum(info.offsetX) or 0
      local oy = CleanNum(info.offsetY) or 0
      if ow > 0 and oh > 0 then
        local numWide = math.ceil(ow / TILE)
        local numTall = math.ceil(oh / TILE)
        local subLayer = (info.isDrawOnTopLayer and 3) or 1
        local oColX = F.oColX
        for k = 0, numWide do
          oColX[k] = (ox + math.min(k * TILE, ow)) * sx
        end
        local oRowY = F.oRowY
        for j = 0, numTall do
          oRowY[j] = (oy + math.min(j * TILE, oh)) * sy
        end
        for j = 1, numTall do
          local pxH, fileH
          if j < numTall then
            pxH, fileH = TILE, TILE
          else
            pxH = oh % TILE
            if pxH == 0 then pxH = TILE end
            fileH = 16
            while fileH < pxH do fileH = fileH * 2 end
          end
          for k = 1, numWide do
            local pxW, fileW
            if k < numWide then
              pxW, fileW = TILE, TILE
            else
              pxW = ow % TILE
              if pxW == 0 then pxW = TILE end
              fileW = 16
              while fileW < pxW do fileW = fileW * 2 end
            end
            local fileID = info.fileDataIDs[((j - 1) * numWide) + k]
            if fileID and not issecret(fileID) then
              used = used + 1
              local t = POOL.overlay[used]
              if not t then
                t = mapCanvas:CreateTexture(nil, "ARTWORK", nil, 1)
                ConfigureTileTexture(t)
                ApplyMapMask(t)
                POOL.overlay[used] = t
              end
              t:SetDrawLayer("ARTWORK", subLayer)
              t:SetTexture(fileID, "CLAMP", "CLAMP")
              t:SetTexCoord(0, pxW / fileW, 0, pxH / fileH)
              t:ClearAllPoints()
              t:SetPoint("TOPLEFT", mapCanvas, "TOPLEFT", oColX[k - 1], -oRowY[j - 1])
              t:SetPoint("BOTTOMRIGHT", mapCanvas, "TOPLEFT", oColX[k], -oRowY[j])
              t:Show()
            end
          end
        end
      end
    end
  end
  return used
end

function F.ApplyPoiCoords(tex, index)
  local fn = (C_Minimap and C_Minimap.GetPOITextureCoords) or GetPOITextureCoords
  if fn then
    local ok, x1, x2, y1, y2 = pcall(fn, index)
    if ok then
      x1, x2, y1, y2 = CleanNum(x1), CleanNum(x2), CleanNum(y1), CleanNum(y2)
      if x1 and x2 and y1 and y2 then
        tex:SetTexCoord(x1, x2, y1, y2)
        return
      end
    end
  end
  -- Fallback 16x16 grid math if GetPOITextureCoords is unavailable.
  local col = index % 16
  local row = math.floor(index / 16)
  tex:SetTexCoord(col / 16, (col + 1) / 16, row / 16, (row + 1) / 16)
end

local UNRELEASED_RAID_PATTERNS = {
  "molten core",
  "blackwing lair",
  "zul'gurub",
  "ahn'qiraj",
  "naxxramas",
}

local function IsUnreleasedRaidName(name)
  if type(name) ~= "string" or name == "" then return false end
  local low = name:lower()
  for _, pat in ipairs(UNRELEASED_RAID_PATTERNS) do
    if low:find(pat, 1, true) then
      return true
    end
  end
  return false
end

local function RenderPOIs(mapID, cw, ch)
  HidePOIs()
  poiRefreshAccum = 0
  if not (mapCanvas and mapID and C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap and C_AreaPoiInfo.GetAreaPOIInfo) then
    return 0
  end
  local okL, ids = pcall(C_AreaPoiInfo.GetAreaPOIForMap, mapID)
  if not (okL and not issecret(ids) and type(ids) == "table") then return 0 end

  local poiSize = CalcPoiSize(cw)
  local used = 0
  for _, poiID in ipairs(ids) do
    local okI, info = pcall(C_AreaPoiInfo.GetAreaPOIInfo, mapID, poiID)
    if okI and not issecret(info) and type(info) == "table" and info.position and info.position.GetXY then
      local okXY, px, py = pcall(info.position.GetXY, info.position)
      px, py = okXY and CleanNum(px) or nil, okXY and CleanNum(py) or nil
      if px and py and px >= 0 and px <= 1 and py >= 0 and py <= 1 then
        local poiName = CleanStr(info.name)
        if not IsUnreleasedRaidName(poiName) then
        used = used + 1
        local p = POOL.poi[used]
        if not p then
          p = CreateFrame("Frame", nil, mapCanvas)
          p:SetSize(poiSize, poiSize)
          p:SetFrameLevel(mapCanvas:GetFrameLevel() + 4)
          p:EnableMouse(true)
          p.tex = p:CreateTexture(nil, "OVERLAY")
          p.tex:SetAllPoints()
          p:SetScript("OnEnter", function(self)
            if self.poiName then
              GameTooltip:SetOwner(self, "ANCHOR_TOP")
              GameTooltip:SetText(self.poiName, 1, 0.85, 0.35)
              if self.poiDesc then GameTooltip:AddLine(self.poiDesc, 1, 1, 1, true) end
              if self.poiID and C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOISecondsLeft then
                local okT, secs = pcall(C_AreaPoiInfo.GetAreaPOISecondsLeft, self.poiID)
                secs = okT and CleanNum(secs) or nil
                if secs and secs > 0 then
                  local m = math.floor(secs / 60)
                  local s = math.floor(secs % 60)
                  GameTooltip:AddLine(string.format("Time left: %d:%02d", m, s), 0.75, 0.90, 1.0)
                end
              end
              GameTooltip:Show()
            end
          end)
          p:SetScript("OnLeave", function() GameTooltip:Hide() end)
          POOL.poi[used] = p
        end

        local atlas = CleanStr(info.atlasName)
        local kit = CleanStr(info.textureKit)
        local texIdx = CleanNum(info.textureIndex)

        if atlas and p.tex.SetAtlas then
          local finalAtlas = atlas
          if kit and AtlasExists(kit .. "-" .. atlas) then
            finalAtlas = kit .. "-" .. atlas
          end
          p.tex:SetTexCoord(0, 1, 0, 1)
          pcall(p.tex.SetAtlas, p.tex, finalAtlas, false)
          p:SetSize(poiSize, poiSize)
        elseif texIdx then
          p.tex:SetTexture("Interface\\Minimap\\POIIcons")
          F.ApplyPoiCoords(p.tex, texIdx)
          p:SetSize(poiSize, poiSize)
        else
          p.tex:SetTexture("Interface\\Minimap\\ObjectIcons")
          p.tex:SetTexCoord(0, 1, 0, 1)
          p:SetSize(10, 10)
        end
        p.poiID = poiID
        p.poiName = poiName
        p.poiDesc = CleanStr(info.description)
        p:ClearAllPoints()
        p:SetPoint("CENTER", mapCanvas, "TOPLEFT", px * cw, -py * ch)
        p:Show()
        end
      end
    end
  end
  lastPoiCount = used
  return used
end

local atlasRatioCache = {}

function F.GetAtlasRatio(name)
  if not (name and C_Texture and C_Texture.GetAtlasInfo) then return nil end
  local cached = atlasRatioCache[name]
  if cached ~= nil then
    return cached ~= false and cached or nil
  end
  local ok, info = pcall(C_Texture.GetAtlasInfo, name)
  if ok and not issecret(info) and type(info) == "table" then
    local w = CleanNum(info.width) or 0
    local h = CleanNum(info.height) or 0
    local ratio = (w > 0 and h > 0) and (w / h) or 1
    atlasRatioCache[name] = ratio
    return ratio
  end
  atlasRatioCache[name] = false
  return nil
end

local function RenderEntranceList(entries, cw, ch, iconSize)
  if not (mapCanvas and entries and #entries > 0 and cw > 0 and ch > 0) then return 0 end
  local size = iconSize or math.max(18, math.min(30, math.floor(cw * 0.040)))
  local used = 0
  for _, entry in ipairs(entries) do
    used = used + 1
    local p = POOL.entrance[used]
    if not p then
      p = CreateFrame("Button", nil, mapCanvas)
      p:SetFrameLevel(mapCanvas:GetFrameLevel() + 6)
      p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      p:RegisterForDrag("LeftButton")

      p.shadow = p:CreateTexture(nil, "BACKGROUND")
      p.shadow:SetPoint("CENTER")
      p.shadow:SetTexture(CFG.GLOW_TEX)
      p.shadow:SetVertexColor(0, 0, 0, 0.55)

      p.tex = p:CreateTexture(nil, "OVERLAY")
      p.tex:SetPoint("CENTER")

      p.hl = p:CreateTexture(nil, "OVERLAY", nil, 2)
      p.hl:SetPoint("CENTER")
      p.hl:SetBlendMode("ADD")
      p.hl:SetVertexColor(1, 1, 1, 0.35)
      p.hl:Hide()

      p:SetScript("OnClick", function(self, btn)
        if btn == "LeftButton" and self.dungeonId then
          WM:ShowDungeon(self.dungeonId, self.dungeonFloor or 1)
        elseif btn == "RightButton" then
          ZoomToParentMap()
        end
      end)
      p:SetScript("OnDragStart", function()
        if win then win:StartMoving() end
      end)
      p:SetScript("OnDragStop", function()
        if win then
          win:StopMovingOrSizing()
          SavePos()
        end
      end)
      p:SetScript("OnEnter", function(self)
        if self.hl then self.hl:Show() end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.entName or "Instance", 0.96, 0.84, 0.45)
        local kind = self.isRaid and "Raid" or "Dungeon"
        if self.levels and self.levels ~= "" then
          GameTooltip:AddLine(kind .. "  |  Lv " .. self.levels, 0.82, 0.88, 0.98)
        else
          GameTooltip:AddLine(kind, 0.82, 0.88, 0.98)
        end
        if self.entNote and self.entNote ~= "" then
          GameTooltip:AddLine(self.entNote, 0.90, 0.90, 0.90, true)
        end
        if self.dungeonId then
          GameTooltip:AddLine("Click to open dungeon map", 0.55, 0.95, 0.65)
        end
        GameTooltip:Show()
      end)
      p:SetScript("OnLeave", function(self)
        if self.hl then self.hl:Hide() end
        GameTooltip:Hide()
      end)

      POOL.entrance[used] = p
    end

    p:SetSize(size, size)
    p.shadow:SetSize(size + 6, size + 6)
    p.entName = entry.name
    p.entNote = entry.note
    p.isRaid = entry.isRaid
    p.dungeonId = entry.dungeonId
    p.dungeonFloor = entry.floor or 1
    p.levels = entry.levels

    local candidates = {}
    if entry.atlas and AtlasExists(entry.atlas) then
      candidates[#candidates + 1] = entry.atlas
    end
    candidates[#candidates + 1] = entry.isRaid and "Raid" or "Dungeon"
    candidates[#candidates + 1] = "poi-door"

    local applied = false
    if p.tex.SetAtlas then
      for _, atlas in ipairs(candidates) do
        local ratio = F.GetAtlasRatio(atlas)
        if ratio then
          local ok = pcall(p.tex.SetAtlas, p.tex, atlas, false)
          if ok then
            local iw = size * math.min(1, ratio)
            local ih = size * math.min(1, 1 / ratio)
            p.tex:SetTexCoord(0, 1, 0, 1)
            p.tex:SetVertexColor(1, 1, 1, 1)
            p.tex:SetSize(iw, ih)
            if p.hl and p.hl.SetAtlas then
              pcall(p.hl.SetAtlas, p.hl, atlas, false)
              p.hl:SetSize(iw, ih)
            end
            applied = true
            break
          end
        end
      end
    end
    if not applied then
      p.tex:SetTexture(CFG.DOT_TEX)
      p.tex:SetTexCoord(0, 1, 0, 1)
      p.tex:SetVertexColor(0.24, 0.88, 0.78, 1)
      p.tex:SetSize(12, 12)
      if p.hl then
        p.hl:SetTexture(CFG.DOT_TEX)
        p.hl:SetSize(12, 12)
      end
    end

    p:ClearAllPoints()
    p:SetPoint("CENTER", mapCanvas, "TOPLEFT", entry.x * cw, -entry.y * ch)
    p:Show()
  end
  return used
end

local entranceCache = {}
local entranceCachePackVer = -1

function F.RenderDungeonEntrances(mapID, cw, ch)
  HideDungeonEntrances()
  if not (mapCanvas and mapID and cw > 0 and ch > 0) then return 0 end

  local pv = (ns.DungeonData and ns.DungeonData.packVersion) or 0
  if pv ~= entranceCachePackVer then
    wipe(entranceCache)
    entranceCachePackVer = pv
  end

  local entries = entranceCache[mapID]
  if entries == nil then
    entries = {}

  -- 1. Prefer dynamic C_EncounterJournal entrances when available.
  if C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap then
    local okE, list = pcall(C_EncounterJournal.GetDungeonEntrancesForMap, mapID)
    if okE and not issecret(list) and type(list) == "table" then
      for _, info in ipairs(list) do
        if not issecret(info) and type(info) == "table" and info.position and info.position.GetXY then
          local okXY, px, py = pcall(info.position.GetXY, info.position)
          px, py = okXY and CleanNum(px) or nil, okXY and CleanNum(py) or nil
          if px and py and px >= 0 and px <= 1 and py >= 0 and py <= 1 then
            local name = CleanStr(info.name)
            if not IsUnreleasedRaidName(name) then
              local atlas = CleanStr(info.atlasName)
              local isRaid = (not issecret(info.isRaid) and info.isRaid == true)
                or (atlas ~= nil and atlas:lower():find("raid", 1, true) ~= nil)
              local matched = (ns.DungeonData and name) and ns.DungeonData:FindByName(name) or nil
              entries[#entries + 1] = {
                x = px,
                y = py,
                name = name or (matched and matched.name) or (isRaid and "Raid" or "Dungeon"),
                note = CleanStr(info.description),
                atlas = atlas,
                isRaid = isRaid or (matched and matched.category == "raid") or false,
                dungeonId = matched and matched.id or nil,
                levels = matched and matched.levels or nil,
              }
            end
          end
        end
      end
    end
  end

  -- 2. Merge static Classic dungeon/raid entrances (deduplicated against dynamic entries).
  local staticList = ns.DungeonData and ns.DungeonData:GetWorldEntrances(mapID) or nil
  if staticList then
    for _, s in ipairs(staticList) do
      local sx, sy = s.x, s.y
      if type(sx) == "number" and type(sy) == "number" then
        local dup = false
        for _, e in ipairs(entries) do
          if (math.abs(e.x - sx) < 0.04 and math.abs(e.y - sy) < 0.04)
            or (s.dungeonId and e.dungeonId == s.dungeonId and (s.floor or 1) == (e.floor or 1)) then
            dup = true
            break
          end
        end
        if not dup then
          local d = (ns.DungeonData and s.dungeonId) and ns.DungeonData:GetById(s.dungeonId) or nil
          local isRaid = s.isRaid
          if isRaid == nil then
            isRaid = (d and d.category == "raid") or false
          end
          entries[#entries + 1] = {
            x = sx,
            y = sy,
            name = s.label or (d and d.name) or (isRaid and "Raid" or "Dungeon"),
            note = s.note,
            atlas = nil,
            isRaid = isRaid,
            dungeonId = s.dungeonId,
            floor = s.floor or 1,
            levels = d and d.levels or nil,
          }
        end
      end
    end
  end

    entranceCache[mapID] = entries
  end

  if #entries == 0 then return 0 end
  return RenderEntranceList(entries, cw, ch, math.max(18, math.min(30, math.floor(cw * 0.040))))
end

function F.FlagLabel(token)
  if type(token) == "string" then
    local lower = token:lower()
    if lower:find("alliance") then return "Alliance Flag" end
    if lower:find("horde") then return "Horde Flag" end
  end
  return "Battleground Flag"
end

local function RenderBattlefieldFlags(mapID, cw, ch)
  HideFlags()
  if not (mapCanvas and mapID) then return 0 end
  local getPos = (C_PvP and C_PvP.GetBattlefieldFlagPosition) or GetBattlefieldFlagPosition
  if not getPos then return 0 end
  local useMapArg = (C_PvP and C_PvP.GetBattlefieldFlagPosition ~= nil)

  local getNum = (C_PvP and C_PvP.GetNumBattlefieldFlagPositions) or GetNumBattlefieldFlagPositions
  local numFlags = 3
  if getNum then
    local okN, n = pcall(getNum)
    n = okN and CleanNum(n) or 0
    if not n or n <= 0 then return 0 end
    numFlags = n
  end

  local size = math.max(13, math.min(17, CalcPoiSize(cw) + 2))
  local used = 0
  for i = 1, numFlags do
    local okF, fx, fy, token
    if useMapArg then
      okF, fx, fy, token = pcall(getPos, i, mapID)
    else
      okF, fx, fy, token = pcall(getPos, i)
    end
    if okF then
      fx, fy = CleanNum(fx), CleanNum(fy)
      if fx and fy and fx > 0 and fx < 1 and fy > 0 and fy < 1 and token ~= nil and not issecret(token) then
        used = used + 1
        local p = POOL.flag[used]
        if not p then
          p = CreateFrame("Frame", nil, mapCanvas)
          p:SetSize(size, size)
          p:SetFrameLevel(mapCanvas:GetFrameLevel() + 8)
          p:EnableMouse(true)
          p.tex = p:CreateTexture(nil, "OVERLAY")
          p.tex:SetAllPoints()
          p:SetScript("OnEnter", function(self)
            if self.flagLabel then
              GameTooltip:SetOwner(self, "ANCHOR_TOP")
              GameTooltip:SetText(self.flagLabel, 1, 0.85, 0.35)
              GameTooltip:Show()
            end
          end)
          p:SetScript("OnLeave", function() GameTooltip:Hide() end)
          POOL.flag[used] = p
        end
        p:SetSize(size, size)
        p.tex:SetTexCoord(0, 1, 0, 1)
        if type(token) == "number" then
          p.tex:SetTexture(token)
        elseif type(token) == "string" and (token:find("\\") or token:find("/")) then
          p.tex:SetTexture(token)
        elseif type(token) == "string" and p.tex.SetAtlas and AtlasExists(token) then
          pcall(p.tex.SetAtlas, p.tex, token, false)
        elseif type(token) == "string" and token ~= "" then
          local texName = token:find("Flag$") and token or (token .. "Flag")
          p.tex:SetTexture("Interface\\WorldStateFrame\\" .. texName)
        end
        p.flagLabel = F.FlagLabel(token)
        p:ClearAllPoints()
        p:SetPoint("CENTER", mapCanvas, "TOPLEFT", fx * cw, -fy * ch)
        p:Show()
      end
    end
  end
  lastFlagCount = used
  return used
end

local function RenderBattlefieldVehicles(mapID, cw, ch)
  HideVehicles()
  if not (mapCanvas and mapID and C_PvP and C_PvP.GetBattlefieldVehicles) then return 0 end
  local okV, vehicles = pcall(C_PvP.GetBattlefieldVehicles, mapID)
  if not (okV and not issecret(vehicles) and type(vehicles) == "table") then return 0 end

  local used = 0
  for _, v in ipairs(vehicles) do
    if not issecret(v) and type(v) == "table" and v.isAlive ~= false then
      local vx, vy = CleanNum(v.x), CleanNum(v.y)
      if vx and vy and vx > 0 and vx < 1 and vy > 0 and vy < 1 then
        used = used + 1
        local p = POOL.vehicle[used]
        if not p then
          p = CreateFrame("Frame", nil, mapCanvas)
          p:SetSize(12, 12)
          p:SetFrameLevel(mapCanvas:GetFrameLevel() + 7)
          p:EnableMouse(true)
          p.tex = p:CreateTexture(nil, "OVERLAY")
          p.tex:SetAllPoints()
          p:SetScript("OnEnter", function(self)
            if self.vehName then
              GameTooltip:SetOwner(self, "ANCHOR_TOP")
              GameTooltip:SetText(self.vehName, 1, 0.85, 0.35)
              GameTooltip:Show()
            end
          end)
          p:SetScript("OnLeave", function() GameTooltip:Hide() end)
          POOL.vehicle[used] = p
        end
        p.tex:SetTexCoord(0, 1, 0, 1)
        local atlas = CleanStr(v.atlas)
        local tex = CleanNum(v.texture) or CleanStr(v.texture)
        if atlas and p.tex.SetAtlas then
          pcall(p.tex.SetAtlas, p.tex, atlas, false)
        elseif tex then
          p.tex:SetTexture(tex)
        end
        local facing = CleanNum(v.facing)
        if facing and p.tex.SetRotation then
          pcall(p.tex.SetRotation, p.tex, facing)
        end
        p.vehName = CleanStr(v.name)
        p:ClearAllPoints()
        p:SetPoint("CENTER", mapCanvas, "TOPLEFT", vx * cw, -vy * ch)
        p:Show()
      end
    end
  end
  lastVehicleCount = used
  return used
end

local function RenderCorpse(mapID, cw, ch)
  if UnitIsDeadOrGhost and not F.SafeBool(UnitIsDeadOrGhost, "player") then
    HideCorpse()
    return
  end
  if not (mapCanvas and mapID and C_DeathInfo and C_DeathInfo.GetCorpseMapPosition) then
    HideCorpse()
    return
  end
  local okC, pos = pcall(C_DeathInfo.GetCorpseMapPosition, mapID)
  if not (okC and not issecret(pos) and pos and pos.GetXY) then
    HideCorpse()
    return
  end
  local okXY, cx, cy = pcall(pos.GetXY, pos)
  cx, cy = okXY and CleanNum(cx) or nil, okXY and CleanNum(cy) or nil
  if not (cx and cy and cx > 0 and cx < 1 and cy > 0 and cy < 1) then
    HideCorpse()
    return
  end
  if not corpsePin then
    corpsePin = CreateFrame("Frame", nil, mapCanvas)
    corpsePin:SetSize(12, 12)
    corpsePin:SetFrameLevel(mapCanvas:GetFrameLevel() + 6)
    corpsePin:EnableMouse(true)
    corpsePin.tex = corpsePin:CreateTexture(nil, "OVERLAY")
    corpsePin.tex:SetAllPoints()
    if corpsePin.tex.SetAtlas and AtlasExists("Corpse") then
      pcall(corpsePin.tex.SetAtlas, corpsePin.tex, "Corpse", false)
    else
      corpsePin.tex:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
    end
    corpsePin:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("Your Corpse", 1, 0.85, 0.35)
      GameTooltip:Show()
    end)
    corpsePin:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  corpsePin:ClearAllPoints()
  corpsePin:SetPoint("CENTER", mapCanvas, "TOPLEFT", cx * cw, -cy * ch)
  corpsePin:Show()
end

function F.HideNodeContextMenu()
  if F.nodeMenu then F.nodeMenu:Hide() end
end

function F.ShowNodeContextMenu(pin)
  if not pin then return end
  if not F.nodeMenu then
    local m = CreateFrame("Frame", "ArsenalForeverNodeMenu", UIParent, "BackdropTemplate")
    m:SetSize(148, 86)
    m:SetFrameStrata("DIALOG")
    m:SetToplevel(true)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
    m:SetBackdropColor(0.08, 0.06, 0.05, 0.96)
    m:SetBackdropBorderColor(0.75, 0.58, 0.28, 0.90)
    tinsert(UISpecialFrames, "ArsenalForeverNodeMenu")

    m.title = m:CreateFontString(nil, "OVERLAY")
    m.title:SetFont(CFG.FONT, 10, "OUTLINE")
    m.title:SetPoint("TOPLEFT", 8, -7)
    m.title:SetPoint("TOPRIGHT", -8, -7)
    m.title:SetJustifyH("LEFT")
    m.title:SetWordWrap(false)
    m.title:SetTextColor(0.96, 0.84, 0.45)

    m.delBtn = CreateFrame("Button", nil, m, "UIPanelButtonTemplate")
    m.delBtn:SetSize(132, 20)
    m.delBtn:SetPoint("TOP", 0, -24)
    m.delBtn:SetText("Delete Node")
    m.delBtn:SetScript("OnClick", function()
      local mk, ix, nm = m.mapKey, m.nodeIdx, m.nodeName
      m:Hide()
      if mk and ix and ns.GatherData and ns.GatherData:RemoveNode(mk, ix) then
        RefreshCurrentGatherLayer()
        NotifyUI()
        ns.Print("removed gathering node: " .. tostring(nm or "node"))
      end
    end)

    m.zoomBtn = CreateFrame("Button", nil, m, "UIPanelButtonTemplate")
    m.zoomBtn:SetSize(132, 20)
    m.zoomBtn:SetPoint("TOP", m.delBtn, "BOTTOM", 0, -2)
    m.zoomBtn:SetText("Zoom Out")
    m.zoomBtn:SetScript("OnClick", function()
      m:Hide()
      ZoomToParentMap()
    end)

    m.cancelBtn = CreateFrame("Button", nil, m, "UIPanelButtonTemplate")
    m.cancelBtn:SetSize(132, 20)
    m.cancelBtn:SetPoint("TOP", m.zoomBtn, "BOTTOM", 0, -2)
    m.cancelBtn:SetText("Cancel")
    m.cancelBtn:SetScript("OnClick", function() m:Hide() end)

    F.nodeMenu = m
  end

  local m = F.nodeMenu
  m.mapKey = pin.gatherMapKey
  m.nodeIdx = pin.gatherIdx
  m.nodeName = pin.gatherName
  m.title:SetText(pin.gatherName or "Node")
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", pin, "BOTTOMRIGHT", 4, 4)
  m:Show()
  if m.Raise then m:Raise() end
end

function F.ShowAddNodeDialog(mapKey, x, y)
  if not (mapKey and x and y) then return end
  if not F.addNodeFrame then
    local d = CreateFrame("Frame", "ArsenalForeverAddNode", UIParent, "BackdropTemplate")
    d:SetSize(272, 168)
    d:SetPoint("CENTER", 0, 40)
    d:SetFrameStrata("DIALOG")
    d:SetToplevel(true)
    d:SetClampedToScreen(true)
    d:SetMovable(true)
    d:EnableMouse(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    d:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
    d:SetBackdropColor(0.09, 0.07, 0.06, 0.96)
    d:SetBackdropBorderColor(0.75, 0.58, 0.28, 0.92)
    tinsert(UISpecialFrames, "ArsenalForeverAddNode")

    local title = d:CreateFontString(nil, "OVERLAY")
    title:SetFont(CFG.FONT, 12, "OUTLINE")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("Add Gathering Node")
    title:SetTextColor(0.96, 0.84, 0.45)

    d.coordTxt = d:CreateFontString(nil, "OVERLAY")
    d.coordTxt:SetFont(CFG.FONT, 10, "OUTLINE")
    d.coordTxt:SetPoint("TOPRIGHT", -12, -12)
    d.coordTxt:SetTextColor(0.78, 0.84, 0.92)

    d.nodeType = "herb"
    local function SyncTypeBtns()
      if d.nodeType == "herb" then
        d.herbBtn:LockHighlight()
        d.mineBtn:UnlockHighlight()
      else
        d.mineBtn:LockHighlight()
        d.herbBtn:UnlockHighlight()
      end
    end

    d.herbBtn = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    d.herbBtn:SetSize(118, 22)
    d.herbBtn:SetPoint("TOPLEFT", 12, -32)
    d.herbBtn:SetText("Herbalism")
    d.herbBtn:SetScript("OnClick", function()
      d.nodeType = "herb"
      SyncTypeBtns()
    end)

    d.mineBtn = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    d.mineBtn:SetSize(118, 22)
    d.mineBtn:SetPoint("TOPRIGHT", -12, -32)
    d.mineBtn:SetText("Mining")
    d.mineBtn:SetScript("OnClick", function()
      d.nodeType = "mining"
      SyncTypeBtns()
    end)
    d.SyncTypeBtns = SyncTypeBtns

    local nameLbl = d:CreateFontString(nil, "OVERLAY")
    nameLbl:SetFont(CFG.FONT, 10, "OUTLINE")
    nameLbl:SetPoint("TOPLEFT", 12, -62)
    nameLbl:SetText("Node name (any Classic or WoW Forever node)")
    nameLbl:SetTextColor(0.88, 0.84, 0.76)

    d.nameBox = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
    d.nameBox:SetSize(242, 22)
    d.nameBox:SetPoint("TOPLEFT", 16, -77)
    d.nameBox:SetAutoFocus(false)
    d.nameBox:SetMaxLetters(64)

    local reqLbl = d:CreateFontString(nil, "OVERLAY")
    reqLbl:SetFont(CFG.FONT, 10, "OUTLINE")
    reqLbl:SetPoint("TOPLEFT", 12, -108)
    reqLbl:SetText("Req skill (optional):")
    reqLbl:SetTextColor(0.88, 0.84, 0.76)

    d.reqBox = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
    d.reqBox:SetSize(64, 22)
    d.reqBox:SetPoint("LEFT", reqLbl, "RIGHT", 10, 0)
    d.reqBox:SetAutoFocus(false)
    d.reqBox:SetNumeric(true)
    d.reqBox:SetMaxLetters(3)

    local function Submit()
      local rawName = strtrim and strtrim(d.nameBox:GetText() or "") or (d.nameBox:GetText() or "")
      if rawName == "" then
        ns.Print("enter a node name before adding.")
        return
      end
      local reqVal = tonumber(d.reqBox:GetText() or "")
      if reqVal and reqVal <= 0 then reqVal = nil end
      if ns.GatherData then
        ns.GatherData:RecordNode(d.mapKey, d.nodeType, rawName, d.nx, d.ny, reqVal)
        RefreshCurrentGatherLayer()
        NotifyUI()
        local kindLbl = (d.nodeType == "mining") and "Mining" or "Herbalism"
        ns.Print(string.format("added %s (%s) at %.1f, %.1f.", rawName, kindLbl, d.nx * 100, d.ny * 100))
      end
      d:Hide()
    end

    d.nameBox:SetScript("OnEnterPressed", Submit)
    d.nameBox:SetScript("OnEscapePressed", function() d:Hide() end)
    d.reqBox:SetScript("OnEnterPressed", Submit)
    d.reqBox:SetScript("OnEscapePressed", function() d:Hide() end)

    local addBtn = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    addBtn:SetSize(116, 22)
    addBtn:SetPoint("BOTTOMLEFT", 12, 10)
    addBtn:SetText("Add Node")
    addBtn:SetScript("OnClick", Submit)

    local cancelBtn = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    cancelBtn:SetSize(116, 22)
    cancelBtn:SetPoint("BOTTOMRIGHT", -12, 10)
    cancelBtn:SetText("Cancel")
    cancelBtn:SetScript("OnClick", function() d:Hide() end)

    F.addNodeFrame = d
  end

  local d = F.addNodeFrame
  d.mapKey = mapKey
  d.nx = x
  d.ny = y
  d.coordTxt:SetText(string.format("Coords: %.1f, %.1f", x * 100, y * 100))
  d.nameBox:SetText("")
  d.reqBox:SetText("")
  d.SyncTypeBtns()
  d:Show()
  if d.Raise then d:Raise() end
  d.nameBox:SetFocus()
end

function F.OpenAddNodeAtCursor()
  if not (win and mapCanvas and win:IsShown()) then return end
  local mapKey = nil
  if viewMode == "cave" and activeCave then
    mapKey = "cave:" .. activeCave.id .. ":" .. activeCaveFloor
  elseif viewMode == "world" and viewingMapID then
    mapKey = viewingMapID
  else
    return
  end
  local okW, cw = pcall(mapCanvas.GetWidth, mapCanvas)
  local okH, ch = pcall(mapCanvas.GetHeight, mapCanvas)
  local okL, left = pcall(mapCanvas.GetLeft, mapCanvas)
  local okT, top = pcall(mapCanvas.GetTop, mapCanvas)
  local okS, scale = false, 1
  if mapCanvas.GetEffectiveScale then
    okS, scale = pcall(mapCanvas.GetEffectiveScale, mapCanvas)
  end
  cw = okW and CleanNum(cw) or nil
  ch = okH and CleanNum(ch) or nil
  left = okL and CleanNum(left) or nil
  top = okT and CleanNum(top) or nil
  scale = (okS and CleanNum(scale)) or (not mapCanvas.GetEffectiveScale and 1) or nil
  if not (cw and ch and cw > 0 and ch > 0 and left and top and scale and scale > 0 and GetCursorPosition) then return end
  local okC, cx, cy = pcall(GetCursorPosition)
  cx = okC and CleanNum(cx) or nil
  cy = okC and CleanNum(cy) or nil
  if not (cx and cy) then return end
  local mx = (cx / scale) - left
  local my = top - (cy / scale)
  local nx = math.max(0.005, math.min(0.995, mx / cw))
  local ny = math.max(0.005, math.min(0.995, my / ch))
  F.HideNodeContextMenu()
  F.ShowAddNodeDialog(mapKey, nx, ny)
end

local function RenderGatherNodes(mapKey, cw, ch)
  HideGatherNodes()
  F.HideNodeContextMenu()
  if not (mapCanvas and mapKey and ns.GatherData and cw > 0 and ch > 0) then return 0 end

  local skills = ns.GatherData:GetPlayerSkills()
  local items
  if ns.GatherData.GetNodesForRender then
    items = ns.GatherData:GetNodesForRender(mapKey, ns.db or {}, skills)
  else
    return 0
  end
  if not (items and #items > 0) then return 0 end

  local pinSize = math.max(12, math.min(17, math.floor(cw * 0.025 + 2)))
  local used = 0

  for _, item in ipairs(items) do
    local entry, meta, r, g, b, diffLbl = item.entry, item.meta, item.r, item.g, item.b, item.label
    if entry and meta then
      used = used + 1
      local p = POOL.gather[used]
      if not p then
        p = CreateFrame("Button", nil, mapCanvas)
        p:SetFrameLevel(mapCanvas:GetFrameLevel() + 3)
        p:RegisterForClicks("RightButtonUp")
        p:RegisterForDrag("LeftButton")

        p.shadow = p:CreateTexture(nil, "BACKGROUND")
        p.shadow:SetPoint("CENTER")
        p.shadow:SetTexture(CFG.DOT_TEX)
        p.shadow:SetVertexColor(0, 0, 0, 0.70)

        p.ring = p:CreateTexture(nil, "ARTWORK")
        p.ring:SetPoint("CENTER")
        p.ring:SetTexture(CFG.DOT_TEX)

        p.icon = p:CreateTexture(nil, "OVERLAY")
        p.icon:SetPoint("CENTER")
        p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        p.hl = p:CreateTexture(nil, "OVERLAY", nil, 2)
        p.hl:SetAllPoints()
        p.hl:SetTexture(CFG.DOT_TEX)
        p.hl:SetBlendMode("ADD")
        p.hl:SetVertexColor(1, 1, 1, 0.25)
        p.hl:Hide()

        p:SetScript("OnClick", function(self, btn)
          if btn == "RightButton" then
            if IsAltKeyDown and IsAltKeyDown() and self.gatherMapKey and self.gatherIdx and ns.GatherData then
              local removedName = self.gatherName
              ns.GatherData:RemoveNode(self.gatherMapKey, self.gatherIdx)
              RefreshCurrentGatherLayer()
              NotifyUI()
              ns.Print("removed gathering node: " .. tostring(removedName or "node"))
            else
              F.ShowNodeContextMenu(self)
            end
          end
        end)
        p:SetScript("OnDragStart", function()
          if win then win:StartMoving() end
        end)
        p:SetScript("OnDragStop", function()
          if win then
            win:StopMovingOrSizing()
            SavePos()
          end
        end)
        p:SetScript("OnEnter", function(self)
          if self.hl then self.hl:Show() end
          GameTooltip:SetOwner(self, "ANCHOR_TOP")
          GameTooltip:SetText(self.gatherName or "Node", self.gatherR or 1, self.gatherG or 0.85, self.gatherB or 0.35)
          local kindLbl = (self.gatherType == "mining") and "Mining" or "Herbalism"
          GameTooltip:AddLine(kindLbl .. "  |  " .. (self.gatherDiff or ""), 0.90, 0.90, 0.90)
          if self.gatherX and self.gatherY then
            GameTooltip:AddLine(string.format("Coords: %.1f, %.1f", self.gatherX * 100, self.gatherY * 100), 0.78, 0.84, 0.92)
          end
          GameTooltip:AddLine("Right-click: menu  |  Alt+Right-click: delete", 0.65, 0.65, 0.65)
          GameTooltip:Show()
        end)
        p:SetScript("OnLeave", function(self)
          if self.hl then self.hl:Hide() end
          GameTooltip:Hide()
        end)

        POOL.gather[used] = p
      end

      p:SetSize(pinSize, pinSize)
      p.shadow:SetSize(pinSize + 3, pinSize + 3)
      p.ring:SetSize(pinSize + 1, pinSize + 1)
      p.ring:SetVertexColor(r, g, b, 0.98)
      p.icon:SetSize(math.max(8, pinSize - 4), math.max(8, pinSize - 4))
      p.icon:SetTexture(meta.icon)

      p.gatherMapKey = mapKey
      p.gatherIdx = item.idx
      p.gatherName = meta.name
      p.gatherType = meta.type
      p.gatherDiff = diffLbl
      p.gatherR, p.gatherG, p.gatherB = r, g, b
      local ex, ey = item.x or entry.x, item.y or entry.y
      p.gatherX, p.gatherY = ex, ey

      p:ClearAllPoints()
      p:SetPoint("CENTER", mapCanvas, "TOPLEFT", ex * cw, -ey * ch)
      p:Show()
    end
  end
  return used
end

RefreshCurrentGatherLayer = function()
  if not (win and win:IsShown() and mapCanvas) then return end
  local cw, ch = mapCanvas:GetWidth(), mapCanvas:GetHeight()
  if cw <= 0 or ch <= 0 then return end
  if viewMode == "cave" and activeCave then
    RenderGatherNodes("cave:" .. activeCave.id .. ":" .. activeCaveFloor, cw, ch)
  elseif viewMode == "world" and viewingMapID then
    RenderGatherNodes(viewingMapID, cw, ch)
  end
end

local function RenderTiles(mapID)
  HideTiles()
  HideOverlays()
  HidePOIs()
  HideDungeonEntrances()
  HideFlags()
  HideVehicles()
  HideCorpse()
  HideGatherNodes()
  if not (mapCanvas and mapID and C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures) then
    return false
  end
  local okL, layers = pcall(C_Map.GetMapArtLayers, mapID)
  if not (okL and not issecret(layers) and type(layers) == "table" and layers[1]) then
    return false
  end
  local layer = layers[1]
  local lw = CleanNum(layer.layerWidth) or 1002
  local lh = CleanNum(layer.layerHeight) or 668
  local tw = CleanNum(layer.tileWidth) or 256
  local th = CleanNum(layer.tileHeight) or 256
  if lw <= 0 or lh <= 0 or tw <= 0 or th <= 0 then return false end

  curLayerW, curLayerH = lw, lh
  curAspect = lh / lw
  LayoutWindowSize()

  local okT, textures = pcall(C_Map.GetMapArtLayerTextures, mapID, 1)
  if not (okT and not issecret(textures) and type(textures) == "table") then
    return false
  end

  local cols = math.ceil(lw / tw)
  local rows = math.ceil(lh / th)
  local cw = mapCanvas:GetWidth()
  local ch = mapCanvas:GetHeight()
  if cw <= 0 or ch <= 0 then return false end

  local colX = F.colX
  for c = 0, cols do
    colX[c] = (c == cols) and cw or ((c * tw / lw) * cw)
  end
  local rowY = F.rowY
  for r = 0, rows do
    rowY[r] = (r == rows) and ch or ((r * th / lh) * ch)
  end

  local used = 0
  for r = 0, rows - 1 do
    for c = 0, cols - 1 do
      local entry = textures[r * cols + c + 1]
      local file = nil
      if type(entry) == "table" then
        file = entry.fileDataID or entry.file
      else
        file = entry
      end
      if file and not issecret(file) then
        local x = c * tw
        local y = r * th
        local dw = math.min(tw, lw - x)
        local dh = math.min(th, lh - y)
        if dw > 0 and dh > 0 then
          used = used + 1
          local t = POOL.tile[used]
          if not t then
            t = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, 0)
            ConfigureTileTexture(t)
            ApplyMapMask(t)
            POOL.tile[used] = t
          end
          t:SetTexture(file, "CLAMP", "CLAMP")
          t:SetTexCoord(0, dw / tw, 0, dh / th)
          t:ClearAllPoints()
          t:SetPoint("TOPLEFT", mapCanvas, "TOPLEFT", colX[c], -rowY[r])
          t:SetPoint("BOTTOMRIGHT", mapCanvas, "TOPLEFT", colX[c + 1], -rowY[r + 1])
          t:Show()
        end
      end
    end
  end
  RenderOverlays(mapID, lw, lh, cw, ch)
  RenderPOIs(mapID, cw, ch)
  F.RenderDungeonEntrances(mapID, cw, ch)
  RenderBattlefieldFlags(mapID, cw, ch)
  RenderBattlefieldVehicles(mapID, cw, ch)
  RenderCorpse(mapID, cw, ch)
  RenderGatherNodes(mapID, cw, ch)
  return used > 0
end

SavePos = function()
  if not (win and win.GetLeft and win.GetTop) then return end
  local l, t = win:GetLeft(), win:GetTop()
  if l and t then
    ns.db.worldMapPos = { l, t }
  end
end

local function ApplyPos()
  if not win then return end
  win:ClearAllPoints()
  local pos = ns.db and ns.db.worldMapPos
  if pos and pos[1] and pos[2] then
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
  else
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
  end
end

local function ClassColor(unit)
  if UnitClass then
    local ok, _, cls = pcall(UnitClass, unit)
    cls = ok and CleanStr(cls) or nil
    if cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls] then
      local c = RAID_CLASS_COLORS[cls]
      return c.r or 1, c.g or 1, c.b or 1
    end
  end
  return 0.4, 0.85, 1.0
end

function F.ApplyUnitPositionFrame(mapID)
  if unitPosFrame.SetUiMapID then unitPosFrame:SetUiMapID(mapID) end
  if unitPosFrame.ClearUnits then unitPosFrame:ClearUnits() end
  if unitPosFrame.AddUnit then
    unitPosFrame:AddUnit("player", CFG.PLAYER_ARROW, 32, 32, 1, 1, 1, 1, 7, true)
    local inRaid = F.SafeBool(IsInRaid)
    local inGroup = F.SafeBool(IsInGroup)
    if inRaid then
      local count = GetNumGroupMembers and CleanNum(GetNumGroupMembers()) or 0
      for i = 1, count do
        local u = "raid" .. i
        if F.SafeBool(UnitExists, u) and not F.SafeBool(UnitIsUnit, u, "player") then
          local r, g, b = ClassColor(u)
          unitPosFrame:AddUnit(u, CFG.DOT_TEX, 8, 8, r, g, b, 1, 2, false)
        end
      end
    elseif inGroup then
      for i = 1, 4 do
        local u = "party" .. i
        if F.SafeBool(UnitExists, u) and not F.SafeBool(UnitIsUnit, u, "player") then
          local r, g, b = ClassColor(u)
          unitPosFrame:AddUnit(u, CFG.DOT_TEX, 9, 9, r, g, b, 1, 2, false)
        end
      end
    end
  end
  if unitPosFrame.FinalizeUnits then unitPosFrame:FinalizeUnits() end
end

local function SyncUnitPositionFrame(mapID)
  if not unitPosFrame then
    unitPosActive = false
    return
  end
  if not mapID then
    unitPosActive = false
    unitPosErr = nil
    unitPosFrame:Hide()
    return
  end
  unitPosErr = nil
  local ok, err = pcall(F.ApplyUnitPositionFrame, mapID)
  unitPosActive = ok and true or false
  if unitPosActive then
    unitPosFrame:Show()
  else
    unitPosErr = tostring(err)
    unitPosFrame:Hide()
  end
end

function F.RenderCaveEntrances(floor, cw, ch)
  HideDungeonEntrances()
  if not (mapCanvas and floor and floor.entrances and #floor.entrances > 0 and cw > 0 and ch > 0) then
    return 0
  end
  local entries = {}
  for _, e in ipairs(floor.entrances) do
    if type(e.x) == "number" and type(e.y) == "number" then
      local d = (ns.DungeonData and e.dungeonId) and ns.DungeonData:GetById(e.dungeonId) or nil
      local isRaid = e.isRaid
      if isRaid == nil then
        isRaid = (d and d.category == "raid") or false
      end
      entries[#entries + 1] = {
        x = e.x,
        y = e.y,
        name = e.label or (d and d.name) or (isRaid and "Raid" or "Dungeon"),
        note = e.note,
        isRaid = isRaid,
        dungeonId = e.dungeonId,
        floor = e.floor or 1,
        levels = d and d.levels or nil,
      }
    end
  end
  if #entries == 0 then return 0 end
  return RenderEntranceList(entries, cw, ch, math.max(26, math.min(46, math.floor(cw * 0.056))))
end

function F.CaveFloorHasArt(floor)
  if not (floor and floor.uid and floor.tiles and floor.tiles[1]) then return false end
  local cached = CAVE_UI.tileCache[floor.uid]
  if cached ~= nil then return cached end
  if not WM._probeTex then
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(1, 1)
    f:Hide()
    WM._probeTex = f:CreateTexture(nil, "BACKGROUND")
  end
  local tex = WM._probeTex
  pcall(tex.SetTexture, tex, nil)
  pcall(tex.SetTexture, tex, floor.tiles[1])
  local ok = false
  if tex.GetTextureFileID then
    local okID, fid = pcall(tex.GetTextureFileID, tex)
    local fidN = okID and CleanNum(fid) or nil
    if fidN and fidN > 0 then ok = true end
  elseif tex.GetTexture then
    local okG, got = pcall(tex.GetTexture, tex)
    if okG and not issecret(got) and got ~= nil and got ~= 0 and got ~= "" then ok = true end
  end
  CAVE_UI.tileCache[floor.uid] = ok
  return ok
end

function F.FindPlayerCaveAt(wMap, wX, wY)
  if not (ns.CaveData and wX and wY and (wMap == 0 or wMap == 1)) then return nil, nil end
  if not ns.CaveData:HasCaveAtPoint(wMap, wX, wY) then return nil, nil end
  local isIndoors = F.SafeBool(IsIndoors)
  local zTxt = SafeStrCall(GetZoneText)
  local sTxt = SafeStrCall(GetSubZoneText)
  local mTxt = SafeStrCall(GetMinimapZoneText)
  local best = PlayerBestMap()
  local bestInfo = best and MapInfo(best) or nil
  local bestType = bestInfo and CleanNum(bestInfo.mapType) or nil
  return ns.CaveData:FindCave(wMap, wX, wY, isIndoors, zTxt, sTxt, mTxt, bestType)
end

CurrentPlayerCave = function()
  if ns.db and ns.db.autoSwitchCaves == false then return nil, nil, false end
  if not (ns.CaveData and UnitPosition) then return nil, nil, false end
  if IsInInstance then
    local okI, _, instType = pcall(IsInInstance)
    if okI and not issecret(instType) and (instType == "party" or instType == "raid" or instType == "pvp" or instType == "arena") then
      return nil, nil, false
    end
  end
  local okP, wX, wY, _, wMap = pcall(UnitPosition, "player")
  wX = okP and CleanNum(wX) or nil
  wY = okP and CleanNum(wY) or nil
  wMap = okP and CleanNum(wMap) or nil
  if not (wX and wY and (wMap == 0 or wMap == 1)) then
    return nil, nil, false
  end
  local cave, fIdx = F.FindPlayerCaveAt(wMap, wX, wY)
  if not cave then return nil, nil, false end
  local fl = cave.floors and cave.floors[fIdx or 1]
  local hasArt = F.CaveFloorHasArt(fl)
  return cave, fIdx or 1, hasArt
end

function F.EnsureCaveFloorBar()
  if CAVE_UI.floorBar or not mapCanvas then return CAVE_UI.floorBar end
  local bar = CreateFrame("Frame", nil, mapCanvas)
  bar:SetHeight(20)
  bar:SetWidth(196)
  bar:SetPoint("BOTTOMLEFT", mapCanvas, "BOTTOMLEFT", 6, 6)
  bar:SetFrameLevel(mapCanvas:GetFrameLevel() + 28)
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.08, 0.06, 0.05, 0.88)

  local prev = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
  prev:SetSize(20, 18)
  prev:SetPoint("LEFT", 2, 0)
  prev:SetText("<")
  prev:SetScript("OnClick", function()
    if not (activeCave and activeCave.floors and #activeCave.floors > 1) then return end
    local n = #activeCave.floors
    activeCaveFloor = ((activeCaveFloor - 2) % n) + 1
    RenderActiveCave()
  end)
  prev:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Previous cave floor", 1, 1, 1)
    GameTooltip:Show()
  end)
  prev:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local nextBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
  nextBtn:SetSize(20, 18)
  nextBtn:SetPoint("RIGHT", -2, 0)
  nextBtn:SetText(">")
  nextBtn:SetScript("OnClick", function()
    if not (activeCave and activeCave.floors and #activeCave.floors > 1) then return end
    local n = #activeCave.floors
    activeCaveFloor = (activeCaveFloor % n) + 1
    RenderActiveCave()
  end)
  nextBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Next cave floor", 1, 1, 1)
    GameTooltip:Show()
  end)
  nextBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local lbl = bar:CreateFontString(nil, "OVERLAY")
  lbl:SetFont(CFG.FONT, 11, "OUTLINE")
  lbl:SetPoint("LEFT", prev, "RIGHT", 4, 0)
  lbl:SetPoint("RIGHT", nextBtn, "LEFT", -4, 0)
  lbl:SetWordWrap(false)
  lbl:SetJustifyH("CENTER")
  lbl:SetTextColor(0.96, 0.84, 0.45)

  CAVE_UI.floorBar = bar
  CAVE_UI.floorPrev = prev
  CAVE_UI.floorNext = nextBtn
  CAVE_UI.floorText = lbl
  bar:Hide()
  return bar
end

function F.UpdateCaveFloorBar()
  if not (activeCave and activeCave.floors and #activeCave.floors > 1) then
    HideCaveFloorBar()
    return
  end
  F.EnsureCaveFloorBar()
  if not CAVE_UI.floorBar then return end
  local fl = activeCave.floors[activeCaveFloor] or activeCave.floors[1]
  CAVE_UI.floorText:SetText(string.format("%s (%d/%d)", fl.name or "Floor", activeCaveFloor, #activeCave.floors))
  CAVE_UI.floorBarActive = true
  F.SyncFloorBarHover(headerAlpha)
end

function F.RenderCaveTiles(floor)
  HideTiles()
  HideOverlays()
  HidePOIs()
  HideDungeonEntrances()
  HideFlags()
  HideVehicles()
  HideCorpse()
  HideGroupPins()
  HideGatherNodes()
  if ns.DungeonRenderer then ns.DungeonRenderer:HideAll() end
  SyncUnitPositionFrame(nil)
  if not (mapCanvas and floor and floor.tiles) then return false end

  local lw, lh, tw, th = 1002, 668, 256, 256
  curLayerW, curLayerH = lw, lh
  curAspect = lh / lw
  LayoutWindowSize()

  local cols, rows = 4, 3
  local cw = mapCanvas:GetWidth()
  local ch = mapCanvas:GetHeight()
  if cw <= 0 or ch <= 0 then return false end

  local colX = F.colX
  for c = 0, cols do
    colX[c] = (c == cols) and cw or ((c * tw / lw) * cw)
  end
  local rowY = F.rowY
  for r = 0, rows do
    rowY[r] = (r == rows) and ch or ((r * th / lh) * ch)
  end

  local used = 0
  for r = 0, rows - 1 do
    for c = 0, cols - 1 do
      local fid = floor.tiles[r * cols + c + 1]
      if fid then
        local dw = math.min(tw, lw - c * tw)
        local dh = math.min(th, lh - r * th)
        if dw > 0 and dh > 0 then
          used = used + 1
          local t = POOL.tile[used]
          if not t then
            t = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, 0)
            ConfigureTileTexture(t)
            ApplyMapMask(t)
            POOL.tile[used] = t
          end
          t:SetTexture(fid, "CLAMP", "CLAMP")
          t:SetTexCoord(0, dw / tw, 0, dh / th)
          t:ClearAllPoints()
          t:SetPoint("TOPLEFT", mapCanvas, "TOPLEFT", colX[c], -rowY[r])
          t:SetPoint("BOTTOMRIGHT", mapCanvas, "TOPLEFT", colX[c + 1], -rowY[r + 1])
          t:Show()
        end
      end
    end
  end
  F.RenderCaveEntrances(floor, cw, ch)
  if activeCave then
    RenderGatherNodes("cave:" .. activeCave.id .. ":" .. activeCaveFloor, cw, ch)
  end
  return used > 0
end

local function UpdateCavePlayerPinOnly()
  if not (win and win:IsShown() and viewMode == "cave" and activeCave and ns.CaveData and mapCanvas and playerPin) then
    return nil, nil
  end
  local fl = activeCave.floors and (activeCave.floors[activeCaveFloor] or activeCave.floors[1])
  if not fl then return nil, nil end
  local cw, ch = mapCanvas:GetWidth(), mapCanvas:GetHeight()
  if cw <= 0 or ch <= 0 then return nil, nil end

  local px, py = nil, nil
  if UnitPosition then
    local okP, wX, wY, _, wMap = pcall(UnitPosition, "player")
    wX = okP and CleanNum(wX) or nil
    wY = okP and CleanNum(wY) or nil
    wMap = okP and CleanNum(wMap) or nil
    if wX and wY and wMap == activeCave.worldMap then
      local u, v = ns.CaveData:WorldToMap(fl, wX, wY)
      if u and v and u >= 0 and u <= 1 and v >= 0 and v <= 1 then
        px, py = u, v
      end
    end
  end

  if px and py then
    local moved = (CAVE_UI.lastPinX == nil or CAVE_UI.lastPinY == nil)
      or math.abs(px - CAVE_UI.lastPinX) > 0.0005
      or math.abs(py - CAVE_UI.lastPinY) > 0.0005
    if moved or not playerPin:IsShown() then
      CAVE_UI.lastPinX, CAVE_UI.lastPinY = px, py
      playerPin:ClearAllPoints()
      playerPin:SetPoint("CENTER", mapCanvas, "TOPLEFT", px * cw, -py * ch)
      playerPin:Show()
    end
    if GetPlayerFacing and playerPin.tex and playerPin.tex.SetRotation then
      local okF, facing = pcall(GetPlayerFacing)
      facing = okF and CleanNum(facing) or nil
      if facing and (CAVE_UI.lastFacing == nil or math.abs(facing - CAVE_UI.lastFacing) > 0.015) then
        CAVE_UI.lastFacing = facing
        pcall(playerPin.tex.SetRotation, playerPin.tex, facing)
      end
    end
  else
    CAVE_UI.lastPinX, CAVE_UI.lastPinY = nil, nil
    if playerPin:IsShown() then playerPin:Hide() end
  end
  return px, py
end

function F.CaveSmoothOnUpdate(_, elapsed)
  CAVE_UI.smoothAccum = CAVE_UI.smoothAccum + elapsed
  if CAVE_UI.smoothAccum < CFG.CAVE_SMOOTH_EVERY then return end
  CAVE_UI.smoothAccum = 0
  UpdateCavePlayerPinOnly()
end

local function StopCaveSmoothTicker()
  if CAVE_UI.smoothTicker then
    CAVE_UI.smoothTicker:Cancel()
    CAVE_UI.smoothTicker = nil
  end
  if CAVE_UI.smoothFrame then
    CAVE_UI.smoothFrame:SetScript("OnUpdate", nil)
  end
end

SetCaveSmoothActive = function(on)
  StopCaveSmoothTicker()
  if on then
    if C_Timer and C_Timer.NewTicker then
      CAVE_UI.smoothTicker = C_Timer.NewTicker(0.1, UpdateCavePlayerPinOnly)
    else
      if not CAVE_UI.smoothFrame then
        CAVE_UI.smoothFrame = CreateFrame("Frame")
      end
      CAVE_UI.smoothAccum = 0
      CAVE_UI.smoothFrame:SetScript("OnUpdate", F.CaveSmoothOnUpdate)
    end
  else
    CAVE_UI.lastPinX, CAVE_UI.lastPinY, CAVE_UI.lastFacing = nil, nil, nil
  end
end

local lastPlayerPinX, lastPlayerPinY, lastPlayerPinCW, lastPlayerPinCH, lastPlayerPinRot

local function UpdateGroupPin(idx, unit, ux, uy, cw, ch, size)
  local p = POOL.group[idx]
  if not p then
    p = CreateFrame("Frame", nil, mapCanvas)
    p:SetSize(size, size)
    p:SetFrameLevel(mapCanvas:GetFrameLevel() + 5)
    local dot = p:CreateTexture(nil, "ARTWORK")
    dot:SetAllPoints()
    dot:SetTexture(CFG.DOT_TEX)
    p.dot = dot
    POOL.group[idx] = p
  elseif p._gsize ~= size then
    p:SetSize(size, size)
  end
  p._gsize = size
  local r, g, b = ClassColor(unit)
  if p._gr ~= r or p._gg ~= g or p._gb ~= b then
    p._gr, p._gg, p._gb = r, g, b
    p.dot:SetVertexColor(r, g, b, 1)
  end
  local qx = math.floor(ux * 2000 + 0.5)
  local qy = math.floor(uy * 2000 + 0.5)
  local qcw = math.floor(cw + 0.5)
  local qch = math.floor(ch + 0.5)
  if p._gx ~= qx or p._gy ~= qy or p._gcw ~= qcw or p._gch ~= qch then
    p._gx, p._gy, p._gcw, p._gch = qx, qy, qcw, qch
    p:ClearAllPoints()
    p:SetPoint("CENTER", mapCanvas, "TOPLEFT", ux * cw, -uy * ch)
  end
  if not p:IsShown() then p:Show() end
end

local function HideUnusedGroupPins(used)
  for i = used + 1, #POOL.group do
    local p = POOL.group[i]
    if p and p:IsShown() then p:Hide() end
  end
  F.groupPinsShown = used > 0
end

RenderActiveCave = function()
  if not (win and mapCanvas and activeCave and activeCave.floors) then return end
  local fl = activeCave.floors[activeCaveFloor] or activeCave.floors[1]
  if not fl then return end
  viewMode = "cave"
  lastCoordKey = nil
  CAVE_UI.lastPinX, CAVE_UI.lastPinY, CAVE_UI.lastFacing = nil, nil, nil
  lastPlayerPinX, lastPlayerPinY, lastPlayerPinCW, lastPlayerPinCH, lastPlayerPinRot = nil, nil, nil, nil, nil
  if playerPin then playerPin:SetSize(28, 28) end
  if headerTitle then
    if #activeCave.floors > 1 and fl.name and fl.name ~= activeCave.name then
      headerTitle:SetText(activeCave.name .. " - " .. fl.name)
    else
      headerTitle:SetText(activeCave.name or "Cave")
    end
  end
  if parentBtn then
    parentBtn:SetEnabled(activeCave.parentMapID ~= nil and MapHasArt(activeCave.parentMapID))
  end
  if homeBtn then
    homeBtn:SetAlpha(followPlayer and 1.0 or 0.65)
  end
  SyncDungeonHeaderAnchors()
  F.RenderCaveTiles(fl)
  F.UpdateCaveFloorBar()
  SetCaveSmoothActive(true)
  if win:IsShown() and not ticker then F.StartTicker() end
  UpdateCavePositions(true)
end

UpdateCavePositions = function(skipAutoCheck)
  if not (win and win:IsShown() and mapCanvas and activeCave and ns.CaveData) then return end
  local curFl = activeCave.floors and (activeCave.floors[activeCaveFloor] or activeCave.floors[1])
  if not skipAutoCheck and followPlayer then
    local stillInside = false
    if curFl and UnitPosition then
      local okP, pX, pY, _, pMap = pcall(UnitPosition, "player")
      pX = okP and CleanNum(pX) or nil
      pY = okP and CleanNum(pY) or nil
      pMap = okP and CleanNum(pMap) or nil
      if pX and pY and pMap == activeCave.worldMap
          and curFl.minX and curFl.maxX and curFl.minY and curFl.maxY
          and pX >= curFl.minX and pX <= curFl.maxX and pY >= curFl.minY and pY <= curFl.maxY then
        stillInside = true
      end
    end
    if not stillInside then
      local cave, cFloor, hasArt = CurrentPlayerCave()
      if not cave or not hasArt then
        activeCave = nil
        HideCaveFloorBar()
        SetCaveSmoothActive(false)
        ShowPlayerMap()
        return
      elseif cave ~= activeCave or (cFloor and cFloor ~= activeCaveFloor) then
        activeCave = cave
        activeCaveFloor = cFloor or 1
        RenderActiveCave()
        return
      end
    end
  end

  local fl = activeCave.floors and (activeCave.floors[activeCaveFloor] or activeCave.floors[1])
  if not fl then return end
  local cw, ch = mapCanvas:GetWidth(), mapCanvas:GetHeight()
  if cw <= 0 or ch <= 0 then return end

  local px, py
  if skipAutoCheck or not (CAVE_UI.smoothTicker ~= nil or (CAVE_UI.smoothFrame and CAVE_UI.smoothFrame:GetScript("OnUpdate"))) then
    px, py = UpdateCavePlayerPinOnly()
  else
    px, py = CAVE_UI.lastPinX, CAVE_UI.lastPinY
  end

  if headerBar and headerBar:IsShown() then
    local key = px and py and (math.floor(px * 1000 + 0.5) * 10000 + math.floor(py * 1000 + 0.5)) or false
    if key ~= lastCoordKey then
      lastCoordKey = key
      if px and py then
        headerCoords:SetText(string.format("%.1f, %.1f", px * 100, py * 100))
      else
        headerCoords:SetText("")
      end
    end
  end

  -- Live party / raid member dots inside the same open-world cave
  local inRaid = F.SafeBool(IsInRaid)
  local inGroup = F.SafeBool(IsInGroup)
  if not (inRaid or inGroup) or not UnitPosition then
    HideUnusedGroupPins(0)
    return
  end

  local prefix = inRaid and "raid" or "party"
  local count = inRaid and (GetNumGroupMembers and CleanNum(GetNumGroupMembers()) or 0) or 4
  local used = 0
  for i = 1, count do
    local unit = prefix .. i
    if F.SafeBool(UnitExists, unit) and not F.SafeBool(UnitIsUnit, unit, "player") then
      local okU, uX, uY, _, uMap = pcall(UnitPosition, unit)
      uX = okU and CleanNum(uX) or nil
      uY = okU and CleanNum(uY) or nil
      uMap = okU and CleanNum(uMap) or nil
      if uX and uY and uMap == activeCave.worldMap then
        local ux, uy = ns.CaveData:WorldToMap(fl, uX, uY)
        if ux and uy and ux >= 0 and ux <= 1 and uy >= 0 and uy <= 1 then
          used = used + 1
          UpdateGroupPin(used, unit, ux, uy, cw, ch, 9)
        end
      end
    end
  end
  HideUnusedGroupPins(used)
end

local function UpdatePositions(forceLive)
  if not (win and win:IsShown() and mapCanvas) then return end
  UpdateHeaderHover()

  if viewMode == "dungeon" then
    return
  end

  if viewMode == "cave" then
    UpdateCavePositions(false)
    return
  end

  -- Auto-switch into an open-world cave/mine micro-dungeon when walking indoors
  -- (or on a continent map where Classic drops mapID at cave thresholds).
  if followPlayer and not inBG then
    local info = viewingMapID and MapInfo(viewingMapID)
    if F.SafeBool(IsIndoors) or (info and info.mapType == 2) then
      local cave, cFloor, hasArt = CurrentPlayerCave()
      if cave and hasArt then
        activeCave = cave
        activeCaveFloor = cFloor or 1
        RenderActiveCave()
        return
      end
    end
  end

  if not viewingMapID then return end
  local cw, ch = mapCanvas:GetWidth(), mapCanvas:GetHeight()
  if cw <= 0 or ch <= 0 then return end

  -- Live BG flags, vehicles, and periodic in-BG POI refresh (skipped outside BGs; zero cost when closed).
  if inBG then
    liveRefreshAccum = liveRefreshAccum + CFG.UPDATE_EVERY
    if forceLive or liveRefreshAccum >= CFG.BG_LIVE_REFRESH_EVERY then
      liveRefreshAccum = 0
      RenderBattlefieldFlags(viewingMapID, cw, ch)
      RenderBattlefieldVehicles(viewingMapID, cw, ch)
    end
    poiRefreshAccum = poiRefreshAccum + CFG.UPDATE_EVERY
    if forceLive or poiRefreshAccum >= CFG.BG_POI_REFRESH_EVERY then
      RenderPOIs(viewingMapID, cw, ch)
    end
  end
  if forceLive then
    RenderCorpse(viewingMapID, cw, ch)
  end

  local headerVisible = headerBar and headerBar:IsShown()
  local useNative = unitPosActive and unitPosFrame
  if not headerVisible and useNative then
    if not unitPosFrame:IsShown() then unitPosFrame:Show() end
    if playerPin:IsShown() then playerPin:Hide() end
    HideGroupPins()
    return
  end

  -- Read raw coords only when header is visible or fallback pins need them.
  local px, py = UnitMapXY(viewingMapID, "player")
  if headerVisible then
    local key = px and py and (math.floor(px * 1000 + 0.5) * 10000 + math.floor(py * 1000 + 0.5)) or false
    if key ~= lastCoordKey then
      lastCoordKey = key
      if px and py then
        headerCoords:SetText(string.format("%.1f, %.1f", px * 100, py * 100))
      else
        headerCoords:SetText("")
      end
    end
  end

  -- Bare native UnitPositionFrame renders rotating player arrow + circular friend dots
  -- inside Battlegrounds (Alterac Valley, etc.), Dungeons, Raids, and Open World.
  if useNative then
    if not unitPosFrame:IsShown() then unitPosFrame:Show() end
    if playerPin:IsShown() then playerPin:Hide() end
    HideGroupPins()
    return
  end

  -- Fallback Lua pins (open world only when UnitPositionFrame isn't available).
  if px and py then
    local qx = math.floor(px * 2000 + 0.5)
    local qy = math.floor(py * 2000 + 0.5)
    local qcw = math.floor(cw + 0.5)
    local qch = math.floor(ch + 0.5)
    if lastPlayerPinX ~= qx or lastPlayerPinY ~= qy or lastPlayerPinCW ~= qcw or lastPlayerPinCH ~= qch then
      lastPlayerPinX, lastPlayerPinY, lastPlayerPinCW, lastPlayerPinCH = qx, qy, qcw, qch
      playerPin:ClearAllPoints()
      playerPin:SetPoint("CENTER", mapCanvas, "TOPLEFT", px * cw, -py * ch)
    end
    if GetPlayerFacing and playerPin.tex and playerPin.tex.SetRotation then
      local okF, facing = pcall(GetPlayerFacing)
      facing = okF and CleanNum(facing) or nil
      if facing then
        local qr = math.floor(facing * 50 + 0.5)
        if lastPlayerPinRot ~= qr then
          lastPlayerPinRot = qr
          pcall(playerPin.tex.SetRotation, playerPin.tex, facing)
        end
      end
    end
    if not playerPin:IsShown() then playerPin:Show() end
  else
    lastPlayerPinX, lastPlayerPinY, lastPlayerPinCW, lastPlayerPinCH, lastPlayerPinRot = nil, nil, nil, nil, nil
    if playerPin:IsShown() then playerPin:Hide() end
  end

  -- Party / Raid member dots (secret-safe)
  local inRaid = F.SafeBool(IsInRaid)
  local inGroup = F.SafeBool(IsInGroup)
  if not (inRaid or inGroup) then
    HideUnusedGroupPins(0)
    return
  end

  local prefix = inRaid and "raid" or "party"
  local count = inRaid and (GetNumGroupMembers and CleanNum(GetNumGroupMembers()) or 0) or 4
  local used = 0
  for i = 1, count do
    local unit = prefix .. i
    if F.SafeBool(UnitExists, unit) and not F.SafeBool(UnitIsUnit, unit, "player") then
      local ux, uy = UnitMapXY(viewingMapID, unit)
      if ux and uy then
        used = used + 1
        UpdateGroupPin(used, unit, ux, uy, cw, ch, 8)
      end
    end
  end
  HideUnusedGroupPins(used)
end

local function SetViewingMap(mapID, isAuto)
  if not mapID then return false end
  viewMode = "world"
  activeCave = nil
  lastPlayerPinX, lastPlayerPinY, lastPlayerPinCW, lastPlayerPinCH, lastPlayerPinRot = nil, nil, nil, nil, nil
  HideCaveFloorBar()
  SetCaveSmoothActive(false)
  if win and win:IsShown() and not ticker then F.StartTicker() end
  if ns.DungeonRenderer then ns.DungeonRenderer:HideAll() end
  SyncDungeonHeaderAnchors()
  local candidate = mapID
  local guard = 0
  while candidate and guard < 6 do
    if MapHasArt(candidate) then break end
    local info = MapInfo(candidate)
    candidate = info and CleanNum(info.parentMapID) or nil
    if candidate == 0 then candidate = nil end
    guard = guard + 1
  end
  if not candidate then
    headerTitle:SetText("Map unavailable")
    HideTiles()
    HideOverlays()
    HidePOIs()
    HideDungeonEntrances()
    HideFlags()
    HideVehicles()
    HideCorpse()
    HideGroupPins()
    HideGatherNodes()
    F.HideNodeContextMenu()
    playerPin:Hide()
    SyncUnitPositionFrame(nil)
    return false
  end

  viewingMapID = candidate
  followPlayer = isAuto and true or false
  lastCoordKey = nil
  liveRefreshAccum = 0
  RefreshZoneKind()
  local info = MapInfo(candidate)
  local name = (info and CleanStr(info.name)) or ("Map " .. tostring(candidate))
  headerTitle:SetText(name)
  if parentBtn then
    local pid = info and CleanNum(info.parentMapID) or 0
    parentBtn:SetEnabled(pid and pid > 0 and MapHasArt(pid) or false)
  end
  if homeBtn then
    homeBtn:SetAlpha(followPlayer and 1.0 or 0.65)
  end

  RenderTiles(candidate)
  SyncUnitPositionFrame(candidate)
  UpdatePositions(true)
  return true
end

ZoomToParentMap = function()
  if viewMode == "cave" and activeCave and activeCave.parentMapID then
    local pid = activeCave.parentMapID
    activeCave = nil
    HideCaveFloorBar()
    SetCaveSmoothActive(false)
    SetViewingMap(pid, false)
    return
  end
  local info = MapInfo(viewingMapID)
  local pid = info and CleanNum(info.parentMapID) or 0
  if pid and pid > 0 then SetViewingMap(pid, false) end
end

ShowPlayerMap = function()
  activeCave = nil
  HideCaveFloorBar()
  SetCaveSmoothActive(false)
  local cave, cFloor, hasArt = CurrentPlayerCave()
  if cave and hasArt then
    activeCave = cave
    activeCaveFloor = cFloor or 1
    followPlayer = true
    RenderActiveCave()
    return
  end

  viewMode = "world"
  if ns.DungeonRenderer then ns.DungeonRenderer:HideAll() end
  SyncDungeonHeaderAnchors()
  local id = PlayerBestMap()
  -- If a matched cave lacks CASC art and Classic dropped bestMap to continent (type 2), use the cave's parent zone instead.
  if cave and not hasArt and cave.parentMapID then
    local bInfo = id and MapInfo(id) or nil
    if not id or (bInfo and CleanNum(bInfo.mapType) == 2) then
      id = cave.parentMapID
    end
  end
  if id then
    SetViewingMap(id, true)
  elseif viewingMapID then
    RefreshZoneKind()
    RenderTiles(viewingMapID)
    SyncUnitPositionFrame(viewingMapID)
    UpdatePositions(true)
  else
    if IsDungeonOrRaid(CurrentInstanceInfo()) then
      headerTitle:SetText("Unmapped instance")
    else
      headerTitle:SetText("No map here")
    end
    LayoutWindowSize()
    HideTiles()
    HideOverlays()
    HidePOIs()
    HideDungeonEntrances()
    HideFlags()
    HideVehicles()
    HideCorpse()
    HideGroupPins()
    HideGatherNodes()
    F.HideNodeContextMenu()
    playerPin:Hide()
    SyncUnitPositionFrame(nil)
  end
end

StopTicker = function()
  if ticker then
    ticker:Cancel()
    ticker = nil
  end
end

function F.StartTicker()
  StopTicker()
  if viewMode == "dungeon" or not (win and win:IsShown()) then return end
  if C_Timer and C_Timer.NewTicker then
    ticker = C_Timer.NewTicker(CFG.UPDATE_EVERY, UpdatePositions)
  end
end

local function CheckInstanceContext(forceSwitch, refreshOnly)
  local instType, instName, instID = CurrentInstanceInfo()
  local inInst = IsDungeonOrRaid(instType)
  local sub = CurrentSubzone()
  lastSubzone = sub

  if not inInst then
    currentInstanceDungeonId = nil
    lastInstanceKey = nil
    F.killedInThisVisit = nil
    if not refreshOnly and viewMode == "dungeon" and followPlayer and win and win:IsShown() then
      ShowPlayerMap()
    end
    return false
  end

  local key = tostring(instID or 0) .. ":" .. tostring(instName or "")
  local enteredNew = (key ~= lastInstanceKey) or (F.allowEntryReset == true and F.pendingLfgReset == true)
  if enteredNew then
    lastInstanceKey = key
  end

  local found = ns.DungeonData and ns.DungeonData:FindByInstance(instID, instName, sub) or nil
  currentInstanceDungeonId = found and found.id or nil
  if refreshOnly then return found ~= nil end

  if found and (forceSwitch or (ns.db and ns.db.autoSwitchDungeon ~= false)) then
    local switchedDungeon = (activeDungeon ~= found)
    activeDungeon = found
    followPlayer = true
    if enteredNew then
      F.killedInThisVisit = nil
      if instType == "party" and F.allowEntryReset == true then
        local prev = GetDungeonKillTable(found.id, false)
        local shouldReset = (F.pendingLfgReset == true)
          or (prev and (prev.completed == true or prev.leftGroup == true or not F.GroupsOverlap(prev.group, prev.wasInGroup)))
        F.pendingLfgReset = nil
        if shouldReset then
          ClearSavedBossKills(found.id)
        end
      elseif F.allowEntryReset == true then
        F.pendingLfgReset = nil
      end
      local fIdx = ns.DungeonData:MatchSubzoneFloor(found, sub)
      activeFloor = fIdx or 1
      LoadBossKillsForDungeon(found)
      F.SyncSavedInstanceKills(instName, found)
    else
      if switchedDungeon or F.loadedKillsDungeonId ~= found.id then
        LoadBossKillsForDungeon(found)
      end
      SyncDungeonFloorFromSubzone(found, sub)
    end
    if win and win:IsShown() then
      RenderActiveDungeon()
    end
    return true
  end

  -- Fallback if inside an instance that happens to expose native C_Map art
  if forceSwitch and win and win:IsShown() then
    local best = PlayerBestMap()
    if best and MapHasArt(best) then
      SetViewingMap(best, true)
      return true
    end
  end
  return false
end

local function RefreshPicker()
  if not (pickerFrame and pickerScroll and pickerContent and ns.DungeonData) then return end
  local counts = ns.DungeonData:CategoryCounts()
  local labels = {
    { key = "dungeons", text = "Dungeons (" .. (counts.dungeons or (counts.classic + counts.forever)) .. ")" },
    { key = "raid",     text = "Raids (" .. counts.raid .. ")" },
  }
  for i, def in ipairs(labels) do
    local b = pickerCatBtns[i]
    if b then
      b:SetText(def.text)
      if pickerCategory == def.key then
        b:SetAlpha(1.0)
        b:LockHighlight()
      else
        b:SetAlpha(0.75)
        b:UnlockHighlight()
      end
    end
  end

  local items = ns.DungeonData:GetByCategory(pickerCategory)
  local rowH = 22
  local cw = math.max(180, (pickerScroll:GetWidth() or 260) - 8)
  pickerContent:SetWidth(cw)
  pickerContent:SetHeight(math.max(1, #items * rowH))

  for _, r in ipairs(pickerRows) do r:Hide() end
  for i, d in ipairs(items) do
    local row = pickerRows[i]
    if not row then
      row = CreateFrame("Button", nil, pickerContent)
      row:SetHeight(rowH)
      row:RegisterForClicks("LeftButtonUp")
      row.hl = row:CreateTexture(nil, "HIGHLIGHT")
      row.hl:SetAllPoints()
      row.hl:SetColorTexture(0.91, 0.77, 0.36, 0.16)
      row.bg = row:CreateTexture(nil, "BACKGROUND")
      row.bg:SetAllPoints()
      row.name = row:CreateFontString(nil, "OVERLAY")
      row.name:SetFont(CFG.FONT, 11, "OUTLINE")
      row.name:SetPoint("LEFT", 6, 0)
      row.name:SetJustifyH("LEFT")
      row.name:SetWordWrap(false)
      row.lvl = row:CreateFontString(nil, "OVERLAY")
      row.lvl:SetFont(CFG.FONT, 10, "OUTLINE")
      row.lvl:SetPoint("RIGHT", -6, 0)
      row.lvl:SetJustifyH("RIGHT")
      row.name:SetPoint("RIGHT", row.lvl, "LEFT", -6, 0)
      row:SetScript("OnClick", function(self)
        if self.dungeon then
          pickerFrame:Hide()
          WM:ShowDungeon(self.dungeon, 1)
        end
      end)
      pickerRows[i] = row
    end
    row.dungeon = d
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", pickerContent, "TOPLEFT", 0, -(i - 1) * rowH)
    row:SetPoint("TOPRIGHT", pickerContent, "TOPRIGHT", 0, -(i - 1) * rowH)
    local isHere = (currentInstanceDungeonId ~= nil and currentInstanceDungeonId == d.id)
    if isHere then
      row.bg:SetColorTexture(0.45, 0.18, 0.12, 0.65)
      row.name:SetTextColor(1, 0.88, 0.42)
      row.lvl:SetTextColor(1, 0.88, 0.42)
    else
      row.bg:SetColorTexture(0.10, 0.08, 0.07, (i % 2 == 0) and 0.65 or 0.40)
      row.name:SetTextColor(0.92, 0.86, 0.72)
      row.lvl:SetTextColor(0.75, 0.68, 0.56)
    end
    row.name:SetText(d.name or d.id)
    row.lvl:SetText(d.levels or "")
    row:Show()
  end
end

function F.BuildPicker()
  if pickerFrame or not mapCanvas then return pickerFrame end
  pickerFrame = CreateFrame("Frame", nil, mapCanvas)
  pickerFrame:SetFrameLevel(mapCanvas:GetFrameLevel() + 35)
  pickerFrame:SetPoint("TOPLEFT", mapCanvas, "TOPLEFT", 10, -(CFG.HEADER_H + 4))
  pickerFrame:SetPoint("BOTTOMRIGHT", mapCanvas, "BOTTOMRIGHT", -10, 26)
  pickerFrame:EnableMouse(true)
  pickerFrame:Hide()

  local bg = pickerFrame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.08, 0.06, 0.06, 0.96)
  local topRule = pickerFrame:CreateTexture(nil, "BORDER")
  topRule:SetHeight(1)
  topRule:SetPoint("TOPLEFT")
  topRule:SetPoint("TOPRIGHT")
  topRule:SetColorTexture(0.75, 0.16, 0.13, 0.9)
  local botRule = pickerFrame:CreateTexture(nil, "BORDER")
  botRule:SetHeight(1)
  botRule:SetPoint("BOTTOMLEFT")
  botRule:SetPoint("BOTTOMRIGHT")
  botRule:SetColorTexture(0.75, 0.16, 0.13, 0.7)

  local closeP = CreateFrame("Button", nil, pickerFrame, "UIPanelCloseButton")
  closeP:SetSize(20, 20)
  closeP:SetPoint("TOPRIGHT", -1, -1)
  closeP:SetScript("OnClick", function() pickerFrame:Hide() end)

  local cats = {
    { key = "dungeons", w = 108 },
    { key = "raid",     w = 76 },
  }
  local prev = nil
  for i, def in ipairs(cats) do
    local b = CreateFrame("Button", nil, pickerFrame, "UIPanelButtonTemplate")
    b:SetHeight(20)
    b:SetWidth(def.w)
    if prev then
      b:SetPoint("LEFT", prev, "RIGHT", 3, 0)
    else
      b:SetPoint("TOPLEFT", 4, -3)
    end
    b:SetScript("OnClick", function()
      pickerCategory = def.key
      RefreshPicker()
    end)
    pickerCatBtns[i] = b
    prev = b
  end

  local scroll = CreateFrame("ScrollFrame", "ArsenalForeverDungeonScroll", pickerFrame, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 4, -27)
  scroll:SetPoint("BOTTOMRIGHT", -24, 4)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(240, 100)
  scroll:SetScrollChild(content)
  scroll:SetScript("OnSizeChanged", function()
    if pickerFrame:IsShown() then RefreshPicker() end
  end)
  pickerScroll = scroll
  pickerContent = content

  pickerFrame:SetScript("OnShow", RefreshPicker)
  return pickerFrame
end

local function TogglePicker(forceOpen)
  if not mapCanvas then return end
  if not pickerFrame then F.BuildPicker() end
  if forceOpen == true then
    pickerFrame:Show()
  elseif forceOpen == false then
    pickerFrame:Hide()
  elseif pickerFrame:IsShown() then
    pickerFrame:Hide()
  else
    pickerFrame:Show()
  end
end

HandleDungeonCanvasClick = function(btn)
  if not (mapCanvas and activeDungeon) then return end
  if btn == "RightButton" then
    TogglePicker()
  end
end

function F.EnsureAutoOpenWatcher()
  if not autoOpenFrame then
    autoOpenFrame = CreateFrame("Frame")
    autoOpenFrame:SetScript("OnEvent", function()
      local instType = CurrentInstanceInfo()
      local inNow = IsDungeonOrRaid(instType)
      if inNow and not wasInDungeon then
        wasInDungeon = true
        if ns.db and ns.db.autoOpenDungeon then
          WM:SetOpen(true)
        end
      elseif not inNow then
        wasInDungeon = false
      end
    end)
  end
  autoOpenFrame:UnregisterAllEvents()
  if (not ns.mapPaused) and ns.db and ns.db.autoOpenDungeon then
    local instType = CurrentInstanceInfo()
    wasInDungeon = IsDungeonOrRaid(instType)
    pcall(autoOpenFrame.RegisterEvent, autoOpenFrame, "PLAYER_ENTERING_WORLD")
    pcall(autoOpenFrame.RegisterEvent, autoOpenFrame, "ZONE_CHANGED_NEW_AREA")
  end
end

local BOSS_INSTANCE_EVENTS = {
  "BOSS_KILL", "ENCOUNTER_START", "ENCOUNTER_END",
  "PLAYER_TARGET_CHANGED", "LOOT_OPENED", "PLAYER_REGEN_ENABLED",
}

local function SyncBossTrackInstanceEvents()
  if not bossTrackFrame then return end
  if ns.db and ns.db.dungeonTrackBossKills == false then return end
  local inInst = IsDungeonOrRaid(CurrentInstanceInfo())
  if inInst then
    for _, ev in ipairs(BOSS_INSTANCE_EVENTS) do
      pcall(bossTrackFrame.RegisterEvent, bossTrackFrame, ev)
    end
  else
    for _, ev in ipairs(BOSS_INSTANCE_EVENTS) do
      pcall(bossTrackFrame.UnregisterEvent, bossTrackFrame, ev)
    end
  end
end

function F.EnsureBossTracker()
  if ns.mapPaused then
    if bossTrackFrame then bossTrackFrame:UnregisterAllEvents() end
    return
  end
  if not resetHooked and ResetInstances and hooksecurefunc then
    resetHooked = true
    hooksecurefunc("ResetInstances", function()
      ClearSavedBossKills(nil)
    end)
  end
  if not bossTrackFrame then
    bossTrackFrame = CreateFrame("Frame")
    bossTrackFrame:SetScript("OnEvent", function(_, event, arg1, arg2, _, _, arg5)
      if event == "PLAYER_ENTERING_WORLD" then
        local isLogin = (not issecret(arg1) and arg1 == true)
        local isReload = (not issecret(arg2) and arg2 == true)
        if not isLogin and not isReload then
          F.allowEntryReset = true
        end
        if ns.GatherData and ns.GatherData.InvalidateSkills then ns.GatherData:InvalidateSkills() end
        SyncBossTrackInstanceEvents()
        return
      end
      if event == "ZONE_CHANGED_NEW_AREA" then
        SyncBossTrackInstanceEvents()
        return
      end
      if event == "LFG_PROPOSAL_SUCCEEDED" then
        F.pendingLfgReset = true
        return
      end
      if event == "LFG_COMPLETION_REWARD" then
        local instType, instName, instID = CurrentInstanceInfo()
        if IsDungeonOrRaid(instType) and instType == "party" then
          local found = ns.DungeonData and ns.DungeonData:FindByInstance(instID, instName, CurrentSubzone()) or nil
          if found and found.id then
            local rec = GetDungeonKillTable(found.id, false)
            if rec then rec.completed = true end
          end
        end
        return
      end
      if event == "GROUP_LEFT" then
        if ns.db and type(ns.db.bossKillsByDungeon) == "table" then
          for did, rec in pairs(ns.db.bossKillsByDungeon) do
            local d = ns.DungeonData and ns.DungeonData:GetById(did)
            if type(rec) == "table" and (not d or d.category ~= "raid") then
              rec.leftGroup = true
            end
          end
        end
        return
      end
      if event == "CHAT_MSG_SYSTEM" then
        local msg = CleanStr(arg1)
        if msg and msg:lower():find("has been reset", 1, true) then
          local name = msg:match("^(.+) has been reset")
          local d = (name and ns.DungeonData) and ns.DungeonData:FindByName(name) or nil
          if d then
            ClearSavedBossKills(d.id)
          else
            ClearSavedBossKills(nil)
          end
        end
        return
      end

      local instType, instName, instID = CurrentInstanceInfo()
      if not IsDungeonOrRaid(instType) then return end
      local found = ns.DungeonData and ns.DungeonData:FindByInstance(instID, instName, CurrentSubzone()) or nil
      if not found then return end

      if event == "ENCOUNTER_START" then
        local encName = CleanStr(arg2)
        if encName and ns.DungeonData then
          local _, boss = ns.DungeonData:FindBoss(found, encName, true)
          if boss and boss.name and instanceBossKills[boss.name:lower()] then
            if F.allowEntryReset == true and not F.killedInThisVisit then
              ClearSavedBossKills(found.id)
              F.killedInThisVisit = nil
            else
              instanceBossKills[boss.name:lower()] = nil
              SaveBossKills(found)
              if viewMode == "dungeon" and activeDungeon and activeDungeon.id == found.id and win and win:IsShown() then
                RenderActiveDungeon()
              end
            end
          end
        end
        SyncDungeonFloorFromSubzone(found, CurrentSubzone())
      elseif event == "BOSS_KILL" then
        local bossName = CleanStr(arg2)
        if bossName then RecordBossKill(found, bossName, true) end
      elseif event == "ENCOUNTER_END" then
        local encName = CleanStr(arg2)
        local success = CleanNum(arg5)
        if encName and success == 1 then RecordBossKill(found, encName, true) end
      elseif event == "PLAYER_TARGET_CHANGED" or event == "LOOT_OPENED" or event == "PLAYER_REGEN_ENABLED" then
        if event == "PLAYER_TARGET_CHANGED" then
          F.CheckTargetForRunReset(found, instType, "target")
        end
        if not (UnitExists and UnitIsDead and UnitName) then return end
        local okE, exists = pcall(UnitExists, "target")
        if not (okE and not issecret(exists) and exists == true) then return end
        local okD, isDead = pcall(UnitIsDead, "target")
        if not (okD and not issecret(isDead) and isDead == true) then return end
        local okN, rawN = pcall(UnitName, "target")
        local tName = okN and CleanStr(rawN) or nil
        if tName and ns.DungeonData then
          local _, boss = ns.DungeonData:FindBoss(found, tName, true)
          if boss and boss.name then
            RecordBossKill(found, boss.name, false)
          end
        end
      end
    end)
  end
  bossTrackFrame:UnregisterAllEvents()
  if not (ns.db and ns.db.dungeonTrackBossKills == false) then
    for _, ev in ipairs({
      "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "CHAT_MSG_SYSTEM",
      "LFG_PROPOSAL_SUCCEEDED", "LFG_COMPLETION_REWARD", "GROUP_LEFT",
    }) do
      pcall(bossTrackFrame.RegisterEvent, bossTrackFrame, ev)
    end
    SyncBossTrackInstanceEvents()
  end
end

function F.EnsureGatherRecorder()
  if not ns.GatherData then return end
  if ns.mapPaused then
    if gatherRecFrame then gatherRecFrame:UnregisterAllEvents() end
    return
  end
  if not gatherRecFrame then
    gatherRecFrame = CreateFrame("Frame")
    gatherRecFrame:SetScript("OnEvent", function(_, event, arg1, arg2, _, arg4)
      if event == "SKILL_LINES_CHANGED" or event == "TRADE_SKILL_UPDATE" then
        ns.GatherData:InvalidateSkills()
        RefreshCurrentGatherLayer()
        return
      end

      if event == "UI_ERROR_MESSAGE" then
        if not (lastGatherAttempt and GetTime) then return end
        if (GetTime() - lastGatherAttempt.at) > 2.5 then return end
        local msg = CleanStr(arg2) or CleanStr(arg1)
        if not msg then return end
        local reqStr = msg:match("Requires Mining %((%d+)%)") or msg:match("Requires Herbalism %((%d+)%)")
        local reqNum = reqStr and tonumber(reqStr) or nil
        if reqNum and reqNum > 0 then
          local changed = false
          if lastGatherAttempt.mapKey and ns.GatherData:UpdateNodeReq(lastGatherAttempt.mapKey, lastGatherAttempt.nodeName, reqNum) then
            changed = true
          end
          if lastGatherAttempt.caveKey and ns.GatherData:UpdateNodeReq(lastGatherAttempt.caveKey, lastGatherAttempt.nodeName, reqNum) then
            changed = true
          end
          if changed then
            RefreshCurrentGatherLayer()
          end
        end
        return
      end

      if event == "UNIT_SPELLCAST_SENT" then
        if ns.db and ns.db.gatherRecordNodes == false then return end
        local unit = CleanStr(arg1)
        if unit ~= "player" then return end
        local spellID = CleanNum(arg4)
        local nodeType = spellID and ns.GatherData:ClassifyGatherSpell(spellID) or nil
        if not nodeType then return end
        if IsInInstance then
          local okI, _, instType = pcall(IsInInstance)
          if okI and not issecret(instType) and (instType == "party" or instType == "raid" or instType == "pvp" or instType == "arena") then
            return
          end
        end

        local nodeName = CleanStr(arg2)
        if not nodeName and GameTooltipTextLeft1 and GameTooltipTextLeft1.GetText then
          local okT, tt = pcall(GameTooltipTextLeft1.GetText, GameTooltipTextLeft1)
          nodeName = okT and CleanStr(tt) or nil
        end
        if not nodeName then return end

        local anyNew = false
        local savedMapKey, savedCaveKey = nil, nil

        local best = PlayerBestMap()
        if best then
          local mx, my = UnitMapXY(best, "player")
          if mx and my then
            savedMapKey = best
            local _, isNew = ns.GatherData:RecordNode(best, nodeType, nodeName, mx, my)
            if isNew then anyNew = true end
          end
        end

        if ns.CaveData and UnitPosition then
          local okP, wX, wY, _, wMap = pcall(UnitPosition, "player")
          wX = okP and CleanNum(wX) or nil
          wY = okP and CleanNum(wY) or nil
          wMap = okP and CleanNum(wMap) or nil
          if wX and wY and (wMap == 0 or wMap == 1) then
            local cave, cFloor = F.FindPlayerCaveAt(wMap, wX, wY)
            if cave and cave.floors then
              local fl = cave.floors[cFloor or 1] or cave.floors[1]
              local cx, cy = nil, nil
              if fl then
                cx, cy = ns.CaveData:WorldToMap(fl, wX, wY)
              end
              if cx and cy and cx >= 0 and cx <= 1 and cy >= 0 and cy <= 1 then
                savedCaveKey = "cave:" .. cave.id .. ":" .. (cFloor or 1)
                local _, isNew = ns.GatherData:RecordNode(savedCaveKey, nodeType, nodeName, cx, cy)
                if isNew then anyNew = true end
              end
            end
          end
        end

        if savedMapKey or savedCaveKey then
          lastGatherAttempt = {
            mapKey = savedMapKey,
            caveKey = savedCaveKey,
            nodeName = nodeName,
            at = (GetTime and GetTime()) or 0,
          }
        end
        if anyNew then
          RefreshCurrentGatherLayer()
          NotifyUI()
        end
      end
    end)
  end

  gatherRecFrame:UnregisterAllEvents()
  pcall(gatherRecFrame.RegisterEvent, gatherRecFrame, "SKILL_LINES_CHANGED")
  pcall(gatherRecFrame.RegisterEvent, gatherRecFrame, "TRADE_SKILL_UPDATE")
  if not (ns.db and ns.db.gatherRecordNodes == false) then
    if gatherRecFrame.RegisterUnitEvent then
      pcall(gatherRecFrame.RegisterUnitEvent, gatherRecFrame, "UNIT_SPELLCAST_SENT", "player")
    else
      pcall(gatherRecFrame.RegisterEvent, gatherRecFrame, "UNIT_SPELLCAST_SENT")
    end
    pcall(gatherRecFrame.RegisterEvent, gatherRecFrame, "UI_ERROR_MESSAGE")
  end
end

local function RegisterLiveEvents(on)
  if not evFrame then return end
  evFrame:UnregisterAllEvents()
  if not on then return end
  for _, ev in ipairs({
    "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "GROUP_ROSTER_UPDATE",
    "PLAYER_ENTERING_WORLD", "MAP_EXPLORATION_UPDATED", "AREA_POIS_UPDATED",
    "BATTLEGROUND_OBJECTIVES_UPDATE", "PVP_MATCH_STATE_CHANGED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "ENCOUNTER_START",
  }) do
    pcall(evFrame.RegisterEvent, evFrame, ev)
  end
end

function F.BuildMapHeader(parent)
  -- Hover-only overlaid header strip (smooth fade in/out, zero idle CPU when settled)
  local header = CreateFrame("Frame", nil, parent)
  header:SetHeight(CFG.HEADER_H)
  header:SetFrameLevel(parent:GetFrameLevel() + 40)
  header:SetPoint("TOPLEFT", 0, 0)
  header:SetPoint("TOPRIGHT", 0, 0)
  header:SetAlpha(0)
  header:Hide()
  headerBar = header
  local hbg = header:CreateTexture(nil, "BACKGROUND")
  hbg:SetAllPoints()
  hbg:SetColorTexture(0.13, 0.06, 0.06, 0.90)
  local hRule = header:CreateTexture(nil, "ARTWORK")
  hRule:SetHeight(1)
  hRule:SetPoint("BOTTOMLEFT")
  hRule:SetPoint("BOTTOMRIGHT")
  hRule:SetColorTexture(0.75, 0.16, 0.13, 0.75)

  headerTitle = header:CreateFontString(nil, "OVERLAY")
  headerTitle:SetFont(CFG.FONT, 12, "OUTLINE")
  headerTitle:SetPoint("LEFT", 8, 0)
  headerTitle:SetTextColor(0.96, 0.84, 0.45)
  headerTitle:SetWordWrap(false)
  headerTitle:SetJustifyH("LEFT")
  headerTitle:SetText("World Map")

  local closeBtn = CreateFrame("Button", nil, header, "UIPanelCloseButton")
  closeBtn:SetSize(22, 22)
  closeBtn:SetPoint("RIGHT", -1, 0)
  closeBtn:SetScript("OnClick", function() WM:SetOpen(false) end)

  local opPlus = CreateFrame("Button", nil, header, "UIPanelButtonTemplate")
  opPlus:SetSize(18, 18)
  opPlus:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
  opPlus:SetText("+")
  opPlus:SetScript("OnClick", function()
    WM:SetAlphaPct(math.floor(TargetAlpha() * 100 + 0.5) + 5)
  end)

  local opMinus = CreateFrame("Button", nil, header, "UIPanelButtonTemplate")
  opMinus:SetSize(18, 18)
  opMinus:SetPoint("RIGHT", opPlus, "LEFT", -1, 0)
  opMinus:SetText("-")
  opMinus:SetScript("OnClick", function()
    WM:SetAlphaPct(math.floor(TargetAlpha() * 100 + 0.5) - 5)
  end)

  homeBtn = CreateFrame("Button", nil, header, "UIPanelButtonTemplate")
  homeBtn:SetSize(20, 18)
  homeBtn:SetPoint("RIGHT", opMinus, "LEFT", -3, 0)
  homeBtn.icon = homeBtn:CreateTexture(nil, "OVERLAY")
  homeBtn.icon:SetSize(14, 14)
  homeBtn.icon:SetPoint("CENTER", 0, 0)
  homeBtn.icon:SetTexture(CFG.PLAYER_ARROW)
  homeBtn:SetScript("OnClick", function()
    if pickerFrame then pickerFrame:Hide() end
    if not CheckInstanceContext(true) then
      ShowPlayerMap()
    end
  end)
  homeBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Return to your current zone or dungeon", 1, 1, 1)
    GameTooltip:Show()
  end)
  homeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  dungeonBtn = CreateFrame("Button", nil, header, "UIPanelButtonTemplate")
  dungeonBtn:SetSize(20, 18)
  dungeonBtn:SetPoint("RIGHT", homeBtn, "LEFT", -2, 0)
  dungeonBtn:SetText("D")
  dungeonBtn:SetScript("OnClick", function() TogglePicker() end)
  dungeonBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Browse Dungeon & Raid Maps", 0.96, 0.84, 0.45)
    GameTooltip:AddLine("Browse built-in and pack dungeon maps", 0.85, 0.85, 0.85)
    GameTooltip:Show()
  end)
  dungeonBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- Hidden for release; keep picker logic & /af dungeons available for debugging
  dungeonBtn:Hide()

  parentBtn = CreateFrame("Button", nil, header)
  parentBtn:SetSize(20, 20)
  parentBtn:SetPoint("RIGHT", homeBtn, "LEFT", -2, 0)
  parentBtn:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
  parentBtn:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down")
  parentBtn:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Disabled")
  parentBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  parentBtn:SetScript("OnClick", function()
    if pickerFrame then pickerFrame:Hide() end
    if viewMode == "dungeon" then
      ShowPlayerMap()
    else
      ZoomToParentMap()
    end
  end)
  parentBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if viewMode == "dungeon" then
      GameTooltip:SetText("Return to World Map", 1, 1, 1)
    elseif viewMode == "cave" and activeCave then
      GameTooltip:SetText("Return to " .. (activeCave.parentZone or "Zone Map") .. " (or Right-click map)", 1, 1, 1)
    else
      GameTooltip:SetText("Zoom out to parent map (or Right-click map)", 1, 1, 1)
    end
    GameTooltip:Show()
  end)
  parentBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  headerCoords = header:CreateFontString(nil, "OVERLAY")
  headerCoords:SetFont(CFG.FONT, 11, "OUTLINE")
  headerCoords:SetPoint("RIGHT", parentBtn, "LEFT", -6, 0)
  headerCoords:SetTextColor(0.86, 0.80, 0.66)
  headerTitle:SetPoint("RIGHT", headerCoords, "LEFT", -6, 0)

  return header, hbg, hRule, closeBtn, opPlus, opMinus
end

function F.BuildMapShadow(parent)
  -- Soft 9-slice 3D drop shadow (slight down-right elevation offset, click-through)
  local shadow = CreateFrame("Frame", nil, parent)
  shadow:SetFrameLevel(parent:GetFrameLevel() + 1)
  shadow:EnableMouse(false)
  shadow:SetPoint("TOPLEFT", parent, "TOPLEFT", -14, 12)
  shadow:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 16, -18)
  local C, S = 24, 24 / 64
  local function mk(l, r, t, b)
    local tex = shadow:CreateTexture(nil, "BACKGROUND")
    tex:SetTexture(CFG.MAP_SHADOW)
    tex:SetTexCoord(l, r, t, b)
    return tex
  end
  local tl = mk(0, S, 0, S)
  tl:SetSize(C, C)
  tl:SetPoint("TOPLEFT")
  local tr = mk(1 - S, 1, 0, S)
  tr:SetSize(C, C)
  tr:SetPoint("TOPRIGHT")
  local bl = mk(0, S, 1 - S, 1)
  bl:SetSize(C, C)
  bl:SetPoint("BOTTOMLEFT")
  local br = mk(1 - S, 1, 1 - S, 1)
  br:SetSize(C, C)
  br:SetPoint("BOTTOMRIGHT")
  local top = mk(S, 1 - S, 0, S)
  top:SetPoint("TOPLEFT", tl, "TOPRIGHT")
  top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
  local bot = mk(S, 1 - S, 1 - S, 1)
  bot:SetPoint("TOPLEFT", bl, "TOPRIGHT")
  bot:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
  local left = mk(0, S, S, 1 - S)
  left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
  left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
  local right = mk(1 - S, 1, S, 1 - S)
  right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT")
  right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
  local center = mk(S, 1 - S, S, 1 - S)
  center:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT")
  center:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
end

function F.GripResizeOnUpdate(self, elapsed)
  if not dragResize then
    self:SetScript("OnUpdate", nil)
    return
  end
  if not GetCursorPosition then return end
  dragResize.acc = (dragResize.acc or 0) + (elapsed or 0)
  local okC, cx = pcall(GetCursorPosition)
  cx = okC and CleanNum(cx) or nil
  local okS, uiScale = true, 1
  if UIParent and UIParent.GetEffectiveScale then
    okS, uiScale = pcall(UIParent.GetEffectiveScale, UIParent)
  end
  uiScale = okS and CleanNum(uiScale) or nil
  if not (cx and uiScale and uiScale > 0) then return end
  local mx = cx / uiScale
  local newW = math.max(CFG.MIN_W, math.min(CFG.MAX_W, math.floor(mx - dragResize.left + 0.5)))
  if math.abs(newW - TargetWidth()) >= 2 then
    ns.db.worldMapWidth = newW
    LayoutWindowSize()
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", dragResize.left, dragResize.top)
    if dragResize.acc >= 0.08 or math.abs(newW - (dragResize.lastRenderW or 0)) >= 12 then
      dragResize.acc = 0
      dragResize.lastRenderW = newW
      if viewMode == "dungeon" and activeDungeon then
        RenderActiveDungeon()
      elseif viewMode == "cave" and activeCave then
        RenderActiveCave()
      elseif viewingMapID then
        RenderTiles(viewingMapID)
        SyncUnitPositionFrame(viewingMapID)
      end
      UpdatePositions()
    end
  end
end

function F.OnGripMouseDown(self, btn)
  if btn ~= "LeftButton" then return end
  local l, t = win:GetLeft(), win:GetTop()
  if not (l and t) then return end
  dragResize = { left = l, top = t, acc = 0, lastRenderW = TargetWidth() }
  self.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  self:SetScript("OnUpdate", F.GripResizeOnUpdate)
end

function F.OnGripHide(self)
  self:SetScript("OnUpdate", nil)
  dragResize = nil
  if self.tex then
    self.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  end
end

function F.OnGripMouseUp(self, btn)
  if btn ~= "LeftButton" then return end
  self:SetScript("OnUpdate", nil)
  if dragResize then
    SavePos()
    dragResize = nil
    if viewMode == "dungeon" and activeDungeon then
      RenderActiveDungeon()
    elseif viewMode == "cave" and activeCave then
      RenderActiveCave()
    elseif viewingMapID then
      RenderTiles(viewingMapID)
      SyncUnitPositionFrame(viewingMapID)
    end
    UpdatePositions()
  end
  self.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  NotifyUI()
end

function F.OnMapShow()
  win:SetAlpha(TargetAlpha())
  headerTarget = 0
  headerAlpha = 0
  headerBar:SetScript("OnUpdate", nil)
  headerBar:SetAlpha(0)
  headerBar:Hide()
  ApplyPos()
  LayoutWindowSize()
  if viewMode == "dungeon" and activeDungeon then
    CheckInstanceContext(false, true)
    RenderActiveDungeon()
  elseif not CheckInstanceContext(false) then
    ShowPlayerMap()
  end
  RegisterLiveEvents(true)
  F.StartTicker()
  UpdateHeaderHover()
  NotifyUI()
end

function F.OnMapHide()
  StopTicker()
  RegisterLiveEvents(false)
  F.HideNodeContextMenu()
  if grip then F.OnGripHide(grip) end
  if pickerFrame then pickerFrame:Hide() end
  if ns.DungeonRenderer then ns.DungeonRenderer:HideAll() end
  HideCaveFloorBar()
  SetCaveSmoothActive(false)
  headerTarget = 0
  headerAlpha = 0
  headerBar:SetScript("OnUpdate", nil)
  headerBar:SetAlpha(0)
  headerBar:Hide()
  NotifyUI()
end

local function PlayerInsideCaveFloor(cave, floorIdx)
  local fl = cave and cave.floors and cave.floors[floorIdx]
  if not (fl and UnitPosition and fl.minX and fl.maxX and fl.minY and fl.maxY) then return false end
  local okP, pX, pY, _, pMap = pcall(UnitPosition, "player")
  pX = okP and CleanNum(pX) or nil
  pY = okP and CleanNum(pY) or nil
  pMap = okP and CleanNum(pMap) or nil
  return pX and pY and pMap == cave.worldMap
    and pX >= fl.minX and pX <= fl.maxX and pY >= fl.minY and pY <= fl.maxY
end

function F.SyncFollowPlayerMap(forceLive)
  if (viewMode ~= "world" and viewMode ~= "cave") or not followPlayer then return end
  local cave, cFloor, hasArt = CurrentPlayerCave()
  if cave and hasArt then
    if viewMode ~= "cave" or activeCave ~= cave then
      activeCave = cave
      activeCaveFloor = cFloor or 1
      RenderActiveCave()
    elseif cFloor and cFloor ~= activeCaveFloor and not PlayerInsideCaveFloor(activeCave, activeCaveFloor) then
      activeCaveFloor = cFloor
      RenderActiveCave()
    else
      UpdateCavePositions(true)
    end
    return
  elseif viewMode == "cave" then
    ShowPlayerMap()
    return
  end
  local id = PlayerBestMap()
  if id and id ~= viewingMapID then
    SetViewingMap(id, true)
  else
    UpdatePositions(forceLive)
  end
end

function F.OnMapEvent(_, event, arg1, arg2, _, _, arg5)
  if not (win and win:IsShown()) then return end
  local inDungeonView = (viewMode == "dungeon")
  if event == "ENCOUNTER_START" then
    if inDungeonView and activeDungeon and currentInstanceDungeonId == activeDungeon.id and ns.DungeonData then
      local encName = CleanStr(arg2)
      local bfIdx = encName and ns.DungeonData:FindBoss(activeDungeon, encName) or nil
      if bfIdx and bfIdx ~= activeFloor then
        activeFloor = bfIdx
        RenderActiveDungeon()
      end
    end
  elseif event == "GROUP_ROSTER_UPDATE" then
    if viewMode == "world" and viewingMapID then SyncUnitPositionFrame(viewingMapID) end
    UpdatePositions()
  elseif event == "MAP_EXPLORATION_UPDATED" then
    if viewMode == "world" and viewingMapID and mapCanvas then
      RenderOverlays(viewingMapID, curLayerW, curLayerH, mapCanvas:GetWidth(), mapCanvas:GetHeight())
    end
  elseif event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
    if viewMode == "world" and viewingMapID and mapCanvas then
      RenderCorpse(viewingMapID, mapCanvas:GetWidth(), mapCanvas:GetHeight())
    end
  elseif event == "AREA_POIS_UPDATED" or event == "BATTLEGROUND_OBJECTIVES_UPDATE" or event == "PVP_MATCH_STATE_CHANGED" then
    if event == "PVP_MATCH_STATE_CHANGED" then RefreshZoneKind() end
    if viewMode == "world" and viewingMapID and mapCanvas then
      local cw, ch = mapCanvas:GetWidth(), mapCanvas:GetHeight()
      RenderPOIs(viewingMapID, cw, ch)
      if inBG then
        RenderBattlefieldFlags(viewingMapID, cw, ch)
        RenderBattlefieldVehicles(viewingMapID, cw, ch)
      end
    end
  elseif event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
    if event == "PLAYER_ENTERING_WORLD" then
      local isLogin = (not issecret(arg1) and arg1 == true)
      local isReload = (not issecret(arg2) and arg2 == true)
      if not isLogin and not isReload then
        F.allowEntryReset = true
      end
      if ns.GatherData and ns.GatherData.InvalidateSkills then ns.GatherData:InvalidateSkills() end
    end
    RefreshZoneKind()
    if CheckInstanceContext(false) then return end
    F.SyncFollowPlayerMap(true)
  elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
    if viewMode == "dungeon" and activeDungeon and currentInstanceDungeonId == activeDungeon.id then
      local sub = CurrentSubzone()
      lastSubzone = sub
      SyncDungeonFloorFromSubzone(activeDungeon, sub)
      return
    end
    F.SyncFollowPlayerMap(false)
  end
end

function F.CreateMapWindow()
  if win then return win end

  win = CreateFrame("Frame", "ArsenalForeverMapWindow", UIParent)
  win:SetSize(TargetWidth(), math.max(160, math.floor(TargetWidth() * curAspect + 0.5)))
  win:SetFrameStrata("MEDIUM")
  win:SetToplevel(true)
  win:SetClampedToScreen(true)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetAlpha(TargetAlpha())
  win:Hide()

  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePos()
  end)

  local header, hbg, hRule, closeBtn, opPlus, opMinus = F.BuildMapHeader(win)
  F.BuildMapShadow(win)

  -- Standalone borderless map canvas (completely independent from Blizzard's WorldMapFrame)
  mapCanvas = CreateFrame("Button", nil, win)
  mapCanvas:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
  mapCanvas:SetFrameLevel(win:GetFrameLevel() + 3)
  mapCanvas:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  mapCanvas:RegisterForDrag("LeftButton")
  mapCanvas:SetClipsChildren(true)
  LayoutWindowSize()
  mapCanvas:SetScript("OnDragStart", function() win:StartMoving() end)
  mapCanvas:SetScript("OnDragStop", function()
    win:StopMovingOrSizing()
    SavePos()
  end)
  mapCanvas:SetScript("OnClick", function(_, btn)
    F.HideNodeContextMenu()
    if pickerFrame and pickerFrame:IsShown() then
      if btn == "RightButton" then pickerFrame:Hide() end
      return
    end
    if viewMode == "dungeon" then
      HandleDungeonCanvasClick(btn)
    elseif btn == "LeftButton" and IsAltKeyDown and IsAltKeyDown() then
      F.OpenAddNodeAtCursor()
    elseif btn == "RightButton" then
      ZoomToParentMap()
    end
  end)

  if mapCanvas.CreateMaskTexture then
    mapMask = mapCanvas:CreateMaskTexture()
    mapMask:SetAllPoints(mapCanvas)
    mapMask:SetTexture(CFG.MAP_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  end

  -- Match the header's top two corners to the same rounded curve as the map canvas.
  if header.CreateMaskTexture then
    local headerMask = header:CreateMaskTexture()
    headerMask:SetAllPoints(mapCanvas)
    headerMask:SetTexture(CFG.MAP_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    pcall(hbg.AddMaskTexture, hbg, headerMask)
    pcall(hRule.AddMaskTexture, hRule, headerMask)
  end

  local mapBg = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, -2)
  mapBg:SetAllPoints()
  mapBg:SetColorTexture(0.03, 0.03, 0.04, 1)
  ApplyMapMask(mapBg)

  -- Fallback Lua player arrow pin (used only if UnitPositionFrame is unavailable)
  playerPin = CreateFrame("Frame", nil, mapCanvas)
  playerPin:SetSize(26, 26)
  playerPin:SetFrameLevel(mapCanvas:GetFrameLevel() + 10)
  playerPin.tex = playerPin:CreateTexture(nil, "OVERLAY")
  playerPin.tex:SetAllPoints()
  playerPin.tex:SetTexture(CFG.PLAYER_ARROW)
  playerPin:Hide()

  -- Bare native UnitPositionFrame (no UnitPositionFrameTemplate, no SetPinSize/SetAppearanceField)
  -- so Blizzard's WorldMapFrame (M) is never touched; SyncUnitPositionFrame passes explicit args.
  local okUPF, upf = pcall(CreateFrame, "UnitPositionFrame", nil, mapCanvas)
  if okUPF and upf then
    upf:SetAllPoints(mapCanvas)
    upf:SetFrameLevel(mapCanvas:GetFrameLevel() + 12)
    upf:EnableMouse(false)
    upf:Hide()
    unitPosFrame = upf
  end

  -- Bottom-right resize grip (smooth aspect-locked resize, top-left pinned)
  grip = CreateFrame("Button", nil, win)
  grip:SetSize(18, 18)
  grip:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel(win:GetFrameLevel() + 50)
  grip:EnableMouse(true)
  grip:RegisterForClicks("RightButtonUp")
  grip.tex = grip:CreateTexture(nil, "OVERLAY")
  grip.tex:SetAllPoints()
  grip.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip.tex:SetVertexColor(0.96, 0.84, 0.45, 0.92)

  grip:SetScript("OnEnter", function(self)
    self.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:SetText("Drag to resize", 1, 1, 1)
    GameTooltip:AddLine("Right-click to reset size, opacity & position.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function(self)
    self.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    GameTooltip:Hide()
  end)
  grip:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then WM:Reset() end
  end)
  grip:SetScript("OnMouseDown", F.OnGripMouseDown)
  grip:SetScript("OnMouseUp", F.OnGripMouseUp)
  grip:SetScript("OnHide", F.OnGripHide)

  -- Hook hover fade on the map window, canvas, header, controls, and resize grip
  for _, f in ipairs({ win, mapCanvas, header, closeBtn, opPlus, opMinus, homeBtn, dungeonBtn, parentBtn, grip }) do
    if f and f.HookScript then
      f:HookScript("OnEnter", UpdateHeaderHover)
      f:HookScript("OnLeave", UpdateHeaderHover)
    end
  end

  win:SetScript("OnShow", F.OnMapShow)
  win:SetScript("OnHide", F.OnMapHide)

  evFrame = CreateFrame("Frame")
  evFrame:SetScript("OnEvent", F.OnMapEvent)

  return win
end

function WM:IsOpen()
  return win and win:IsShown() or false
end

function WM:SetOpen(open)
  open = open and true or false
  if open and ns.mapPaused then
    ns.Print("Maps are paused while standalone Maps Forever is enabled.")
    return
  end
  if ns.db then ns.db.worldMapOpen = open end
  if open then
    local w = F.CreateMapWindow()
    w:SetAlpha(TargetAlpha())
    w:Show()
    if w.Raise then w:Raise() end
    if C_Timer and C_Timer.After then
      C_Timer.After(0, function()
        if w and w:IsShown() and w.Raise then w:Raise() end
      end)
    end
  elseif win then
    win:Hide()
  end
  NotifyUI()
end

function WM:Toggle()
  self:SetOpen(not self:IsOpen())
end

function WM:SetWidth(w)
  w = math.max(CFG.MIN_W, math.min(CFG.MAX_W, math.floor((tonumber(w) or CFG.DEFAULT_W) / CFG.W_STEP + 0.5) * CFG.W_STEP))
  ns.db.worldMapWidth = w
  if win and win:IsShown() then
    local l, t = win:GetLeft(), win:GetTop()
    LayoutWindowSize()
    if l and t then
      win:ClearAllPoints()
      win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
      SavePos()
    end
    if viewMode == "dungeon" and activeDungeon then
      RenderActiveDungeon()
    elseif viewMode == "cave" and activeCave then
      RenderActiveCave()
    elseif viewingMapID then
      RenderTiles(viewingMapID)
    end
    UpdatePositions()
  end
  NotifyUI()
end

function WM:SetAlphaPct(pct)
  local a = math.max(CFG.MIN_ALPHA, math.min(CFG.MAX_ALPHA, (tonumber(pct) or 100) / 100))
  a = math.floor(a / CFG.ALPHA_STEP + 0.5) * CFG.ALPHA_STEP
  ns.db.worldMapAlpha = a
  if win then win:SetAlpha(a) end
  NotifyUI()
end

function WM:Reset()
  ns.db.worldMapWidth = CFG.DEFAULT_W
  ns.db.worldMapAlpha = 1.0
  ns.db.worldMapPos = nil
  if win then
    LayoutWindowSize()
    win:SetAlpha(1.0)
    ApplyPos()
    if win:IsShown() then
      if viewMode == "dungeon" and activeDungeon then
        RenderActiveDungeon()
      elseif viewMode == "cave" and activeCave then
        RenderActiveCave()
      elseif viewingMapID then
        RenderTiles(viewingMapID)
      end
      UpdatePositions()
    end
  end
  NotifyUI()
  ns.Print("map size, opacity, and position reset.")
end

function WM:ShowDungeon(dungeon, floorIndex)
  if ns.mapPaused then
    ns.Print("Maps are paused while standalone Maps Forever is enabled.")
    return false
  end
  if type(dungeon) == "string" and ns.DungeonData then
    dungeon = ns.DungeonData:GetById(dungeon)
  end
  if not dungeon then return false end
  activeDungeon = dungeon
  activeFloor = math.max(1, math.min((dungeon.floors and #dungeon.floors) or 1, floorIndex or 1))
  LoadBossKillsForDungeon(dungeon)
  followPlayer = false
  viewMode = "dungeon"
  if not self:IsOpen() then
    self:SetOpen(true)
  else
    RenderActiveDungeon()
    if win.Raise then win:Raise() end
  end
  if pickerFrame then pickerFrame:Hide() end
  NotifyUI()
  return true
end

function WM:ShowWorld()
  if ns.mapPaused then
    ns.Print("Maps are paused while standalone Maps Forever is enabled.")
    return
  end
  viewMode = "world"
  followPlayer = true
  if pickerFrame then pickerFrame:Hide() end
  if ns.DungeonRenderer then ns.DungeonRenderer:HideAll() end
  HideCaveFloorBar()
  SetCaveSmoothActive(false)
  if self:IsOpen() then
    ShowPlayerMap()
  else
    self:SetOpen(true)
  end
  NotifyUI()
end

function WM:OpenDungeonPicker()
  if ns.mapPaused then
    ns.Print("Maps are paused while standalone Maps Forever is enabled.")
    return
  end
  if not self:IsOpen() then
    self:SetOpen(true)
  end
  if win and win.Raise then win:Raise() end
  TogglePicker(true)
  NotifyUI()
end

function WM:ToggleBossDefeated(bossName)
  if not (bossName and bossName ~= "") then return end
  local key = bossName:lower()
  if instanceBossKills[key] then
    instanceBossKills[key] = nil
  else
    instanceBossKills[key] = true
  end
  SaveBossKills(activeDungeon)
  if viewMode == "dungeon" and activeDungeon and win and win:IsShown() then
    RenderActiveDungeon()
  end
end

function WM:ResetBossKills(dungeonId)
  ClearSavedBossKills(dungeonId)
  ns.Print("cleared saved boss kills.")
end

function WM:ApplySettings()
  if not ns.db then return end
  F.EnsureAutoOpenWatcher()
  F.EnsureBossTracker()
  F.EnsureGatherRecorder()
  if ns.mapPaused then
    if win and win:IsShown() then win:Hide() end
    return
  end
  if ns.db.worldMapOpen and not self:IsOpen() then
    self:SetOpen(true)
  elseif win and win:IsShown() then
    win:SetAlpha(TargetAlpha())
    LayoutWindowSize()
    if viewMode == "dungeon" and activeDungeon then
      RenderActiveDungeon()
    elseif viewMode == "cave" and activeCave then
      if ns.db.autoSwitchCaves == false then
        ShowPlayerMap()
      else
        RenderActiveCave()
      end
    elseif viewingMapID then
      RenderTiles(viewingMapID)
    end
    UpdatePositions()
  end
end

function WM:PrintGatherStats()
  if not ns.GatherData then
    ns.Print("gathering database unavailable.")
    return
  end
  local st = ns.GatherData:GetStats()
  local sk = ns.GatherData:GetPlayerSkills()
  local filt = (ns.db and ns.db.gatherSkillFilter) or "all"
  local lo = (ns.db and tonumber(ns.db.gatherMinSkill)) or 0
  local hi = (ns.db and tonumber(ns.db.gatherMaxSkill)) or 350
  ns.Print(string.format(
    "Nodes saved: %d total (%d mining, %d herbs across %d maps) | Skills: Mining=%s, Herbalism=%s | Filter=%s (%d-%d)",
    st.total, st.mining, st.herb, st.maps,
    sk.mining and tostring(sk.mining) or "none",
    sk.herb and tostring(sk.herb) or "none",
    filt, lo, hi
  ))
end

function WM:ClearGatherNodes(zoneOnly)
  if ns.mapPaused then
    ns.Print("Maps are paused while standalone Maps Forever is enabled.")
    return
  end
  if not ns.GatherData then return end
  local target = nil
  if zoneOnly then
    if viewMode == "cave" and activeCave then
      target = "cave:" .. activeCave.id .. ":" .. activeCaveFloor
    else
      target = viewingMapID or PlayerBestMap()
    end
  end
  local removed = ns.GatherData:ClearNodes(target)
  RefreshCurrentGatherLayer()
  NotifyUI()
  if zoneOnly then
    ns.Print(string.format("cleared %d saved gathering node(s) from current map.", removed))
  else
    ns.Print(string.format("cleared %d saved gathering node(s) from all maps.", removed))
  end
end

function WM:AddGatherNodeAtPlayer(nodeType, nodeName, reqSkill)
  if ns.mapPaused then
    ns.Print("Maps are paused while standalone Maps Forever is enabled.")
    return false
  end
  if not ns.GatherData then
    ns.Print("gathering database unavailable.")
    return false
  end
  local tLow = type(nodeType) == "string" and nodeType:lower() or ""
  local normType
  if tLow == "mining" or tLow == "mine" or tLow == "ore" then
    normType = "mining"
  elseif tLow == "herb" or tLow == "herbalism" or tLow == "herbs" then
    normType = "herb"
  end
  local cleanName = strtrim and strtrim(nodeName or "") or (nodeName or "")
  if not (normType and cleanName ~= "") then
    ns.Print("Usage: /af addnode <mining|herb> <name> [reqSkill]  (or Alt+Left-click anywhere on the map)")
    return false
  end
  if IsInInstance then
    local okI, _, instType = pcall(IsInInstance)
    if okI and not issecret(instType) and (instType == "party" or instType == "raid" or instType == "pvp" or instType == "arena") then
      ns.Print("cannot add gathering nodes inside instanced dungeons, raids, or battlegrounds.")
      return false
    end
  end

  local reqVal = tonumber(reqSkill)
  if reqVal and reqVal <= 0 then reqVal = nil end
  local savedWhere = {}

  local best = PlayerBestMap()
  if best then
    local mx, my = UnitMapXY(best, "player")
    if mx and my then
      ns.GatherData:RecordNode(best, normType, cleanName, mx, my, reqVal)
      savedWhere[#savedWhere + 1] = string.format("zone %.1f, %.1f", mx * 100, my * 100)
    end
  end

  if ns.CaveData and UnitPosition then
    local okP, wX, wY, _, wMap = pcall(UnitPosition, "player")
    wX = okP and CleanNum(wX) or nil
    wY = okP and CleanNum(wY) or nil
    wMap = okP and CleanNum(wMap) or nil
    if wX and wY and (wMap == 0 or wMap == 1) then
      local cave, cFloor = F.FindPlayerCaveAt(wMap, wX, wY)
      if cave and cave.floors then
        local fl = cave.floors[cFloor or 1] or cave.floors[1]
        local cx, cy = nil, nil
        if fl then cx, cy = ns.CaveData:WorldToMap(fl, wX, wY) end
        if cx and cy and cx >= 0 and cx <= 1 and cy >= 0 and cy <= 1 then
          ns.GatherData:RecordNode("cave:" .. cave.id .. ":" .. (cFloor or 1), normType, cleanName, cx, cy, reqVal)
          savedWhere[#savedWhere + 1] = string.format("cave %.1f, %.1f", cx * 100, cy * 100)
        end
      end
    end
  end

  if #savedWhere == 0 then
    ns.Print("could not determine your open-world coordinates.")
    return false
  end
  RefreshCurrentGatherLayer()
  NotifyUI()
  local kindLbl = (normType == "mining") and "Mining" or "Herbalism"
  ns.Print(string.format("added %s (%s) at %s.", cleanName, kindLbl, table.concat(savedWhere, " & ")))
  return true
end

function WM:Debug()
  ns.Print(string.format("ArsenalForever Map: mode=%s open=%s width=%d alpha=%.2f viewing=%s cave=%s dungeon=%s floor=%d follow=%s best=%s unitPos=%s pois=%d err=%s",
    tostring(viewMode), tostring(self:IsOpen()), TargetWidth(), TargetAlpha(), tostring(viewingMapID),
    tostring(activeCave and activeCave.id or "none"),
    tostring(activeDungeon and activeDungeon.id or "none"), activeFloor,
    tostring(followPlayer), tostring(PlayerBestMap()), tostring(unitPosActive), lastPoiCount, tostring(unitPosErr or "none")))
end
