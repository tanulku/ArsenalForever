-- ArsenalForever - Standalone World Map Window (World tab / /af map):
-- Clean, zero-taint floating window rendered from C_Map art layers/tiles,
-- C_MapExplorationInfo explored overlays, C_AreaPoiInfo objectives (with
-- GetPOITextureCoords cropping & textureKit atlas support for Alterac Valley,
-- Arathi Basin, etc.), C_PvP battlefield flags & vehicles, C_DeathInfo corpse
-- marker, and a bare UnitPositionFrame (Media/dot.tga circles + rotating arrow).
-- Completely isolated from Blizzard's WorldMapFrame (M) and BattlefieldMapFrame.
-- Resizable (corner drag-grip + Width stepper, preserves map aspect ratio),
-- draggable, and opacity-adjustable (30%-100%). Zero CPU and zero events while closed.

local ADDON, ns = ...

local WM = {}
ns.WorldMap = WM

local MIN_W, MAX_W, W_STEP = 260, 960, 40
local DEFAULT_W = 480
local MIN_ALPHA, MAX_ALPHA, ALPHA_STEP = 0.30, 1.00, 0.05
local HEADER_H = 24
local HEADER_FADE_IN = 0.16
local HEADER_FADE_OUT = 0.25
local DEFAULT_ASPECT = 668 / 1002
local UPDATE_EVERY = 0.25
local BG_LIVE_REFRESH_EVERY = 0.5
local BG_POI_REFRESH_EVERY = 1.5

local FONT = "Interface\\AddOns\\ArsenalForever\\Media\\fonts\\ExpresswayFree.ttf"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local PLAYER_ARROW = "Interface\\Minimap\\MinimapArrow"
local DOT_TEX = "Interface\\AddOns\\ArsenalForever\\Media\\dot.tga"
local MAP_MASK = "Interface\\AddOns\\ArsenalForever\\Media\\map-mask.tga"
local MAP_SHADOW = "Interface\\AddOns\\ArsenalForever\\Media\\map-shadow.tga"

local issecret = issecretvalue or function() return false end

local function CleanNum(v)
  if not issecret(v) and type(v) == "number" then return v end
  return nil
end

local function CleanStr(v)
  if not issecret(v) and type(v) == "string" and v ~= "" then return v end
  return nil
end

local function AtlasExists(name)
  if not (name and C_Texture and C_Texture.GetAtlasInfo) then return false end
  local ok, info = pcall(C_Texture.GetAtlasInfo, name)
  return ok and not issecret(info) and info ~= nil
end

local function InBattleground()
  if not IsInInstance then return false end
  local ok, _, instType = pcall(IsInInstance)
  return ok and not issecret(instType) and instType == "pvp"
end

local function CalcPoiSize(cw)
  return math.max(11, math.min(15, math.floor((cw or DEFAULT_W) * 0.022 + 2.5)))
end

local win, mapCanvas, mapMask, headerBar, playerPin, unitPosFrame, corpsePin, headerTitle, headerCoords, grip, parentBtn, homeBtn, evFrame
local headerAlpha, headerTarget = 0, 0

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
local tilePool = {}
local overlayPool = {}
local poiPool = {}
local flagPool = {}
local vehiclePool = {}
local groupPins = {}
local lastPoiCount, lastFlagCount, lastVehicleCount = 0, 0, 0
local lastPoiSample = "none"
local poiRefreshAccum = 0
local liveRefreshAccum = 0
local inBG = false
local lastCoordKey = nil
local ticker = nil
local viewingMapID = nil
local followPlayer = true
local curAspect = DEFAULT_ASPECT
local curLayerW, curLayerH = 1002, 668
local dragResize = nil

local function TargetWidth()
  local w = (ns.db and tonumber(ns.db.worldMapWidth)) or DEFAULT_W
  if w < MIN_W then w = MIN_W elseif w > MAX_W then w = MAX_W end
  return math.floor(w + 0.5)
end

local function TargetAlpha()
  local a = (ns.db and tonumber(ns.db.worldMapAlpha)) or 1.0
  if a < MIN_ALPHA then a = MIN_ALPHA elseif a > MAX_ALPHA then a = MAX_ALPHA end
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

local function MapInfo(mapID)
  if not (mapID and C_Map and C_Map.GetMapInfo) then return nil end
  local ok, info = pcall(C_Map.GetMapInfo, mapID)
  if ok and not issecret(info) and type(info) == "table" then return info end
  return nil
end

local function MapHasArt(mapID)
  if not (mapID and C_Map and C_Map.GetMapArtLayers) then return false end
  local ok, layers = pcall(C_Map.GetMapArtLayers, mapID)
  return ok and not issecret(layers) and type(layers) == "table" and layers[1] ~= nil
end

local function HideTiles()
  for _, t in ipairs(tilePool) do t:Hide() end
end

local function HideOverlays()
  for _, t in ipairs(overlayPool) do t:Hide() end
end

local function HidePOIs()
  for _, p in ipairs(poiPool) do p:Hide() end
  lastPoiCount = 0
  lastPoiSample = "none"
end

local function HideFlags()
  for _, p in ipairs(flagPool) do p:Hide() end
  lastFlagCount = 0
end

local function HideVehicles()
  for _, p in ipairs(vehiclePool) do p:Hide() end
  lastVehicleCount = 0
end

local function HideCorpse()
  if corpsePin then corpsePin:Hide() end
end

local function HideGroupPins()
  for _, p in ipairs(groupPins) do p:Hide() end
end

local function RefreshZoneKind()
  inBG = InBattleground()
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

local function UpdateHeaderCoords()
  if not (headerCoords and viewingMapID) then return end
  local px, py = UnitMapXY(viewingMapID, "player")
  local key = px and py and (math.floor(px * 1000 + 0.5) * 10000 + math.floor(py * 1000 + 0.5)) or false
  if key == lastCoordKey then return end
  lastCoordKey = key
  if px and py then
    headerCoords:SetText(string.format("%.1f, %.1f", px * 100, py * 100))
  else
    headerCoords:SetText("")
  end
end

local function HeaderFadeOnUpdate(self, elapsed)
  if headerAlpha < headerTarget then
    headerAlpha = math.min(headerTarget, headerAlpha + elapsed / HEADER_FADE_IN)
  elseif headerAlpha > headerTarget then
    headerAlpha = math.max(headerTarget, headerAlpha - elapsed / HEADER_FADE_OUT)
  end
  self:SetAlpha(headerAlpha)
  if headerAlpha == headerTarget then
    self:SetScript("OnUpdate", nil)
    if headerTarget == 0 then
      self:Hide()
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
    UpdateHeaderCoords()
  end
  if headerAlpha ~= headerTarget then
    headerBar:SetScript("OnUpdate", HeaderFadeOnUpdate)
  end
end

local function LayoutWindowSize()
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
        local oColX = {}
        for k = 0, numWide do
          oColX[k] = (ox + math.min(k * TILE, ow)) * sx
        end
        local oRowY = {}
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
              local t = overlayPool[used]
              if not t then
                t = mapCanvas:CreateTexture(nil, "ARTWORK", nil, 1)
                ConfigureTileTexture(t)
                ApplyMapMask(t)
                overlayPool[used] = t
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

local function ApplyPoiCoords(tex, index)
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
        used = used + 1
        local p = poiPool[used]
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
          poiPool[used] = p
        end

        local atlas = CleanStr(info.atlasName)
        local kit = CleanStr(info.textureKit)
        local texIdx = CleanNum(info.textureIndex)

        if used == 1 then
          if atlas then
            lastPoiSample = kit and (kit .. "-" .. atlas) or atlas
          elseif texIdx then
            lastPoiSample = "idx:" .. tostring(texIdx)
          else
            lastPoiSample = "fallback"
          end
        end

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
          ApplyPoiCoords(p.tex, texIdx)
          p:SetSize(poiSize, poiSize)
        else
          p.tex:SetTexture("Interface\\Minimap\\ObjectIcons")
          p.tex:SetTexCoord(0, 1, 0, 1)
          p:SetSize(10, 10)
        end
        p.poiID = poiID
        p.poiName = CleanStr(info.name)
        p.poiDesc = CleanStr(info.description)
        p:ClearAllPoints()
        p:SetPoint("CENTER", mapCanvas, "TOPLEFT", px * cw, -py * ch)
        p:Show()
      end
    end
  end
  lastPoiCount = used
  return used
end

local function FlagLabel(token)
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
        local p = flagPool[used]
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
          flagPool[used] = p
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
        p.flagLabel = FlagLabel(token)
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
        local p = vehiclePool[used]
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
          vehiclePool[used] = p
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
  if UnitIsDeadOrGhost and not UnitIsDeadOrGhost("player") then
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

local function RenderTiles(mapID)
  HideTiles()
  HideOverlays()
  HidePOIs()
  HideFlags()
  HideVehicles()
  HideCorpse()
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

  local colX = {}
  for c = 0, cols do
    colX[c] = (c == cols) and cw or ((c * tw / lw) * cw)
  end
  local rowY = {}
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
          local t = tilePool[used]
          if not t then
            t = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, 0)
            ConfigureTileTexture(t)
            ApplyMapMask(t)
            tilePool[used] = t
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
  RenderBattlefieldFlags(mapID, cw, ch)
  RenderBattlefieldVehicles(mapID, cw, ch)
  RenderCorpse(mapID, cw, ch)
  return used > 0
end

local function SavePos()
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
  local _, cls = UnitClass(unit)
  if CleanStr(cls) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls] then
    local c = RAID_CLASS_COLORS[cls]
    return c.r or 1, c.g or 1, c.b or 1
  end
  return 0.4, 0.85, 1.0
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
  local ok, err = pcall(function()
    if unitPosFrame.SetUiMapID then unitPosFrame:SetUiMapID(mapID) end
    if unitPosFrame.ClearUnits then unitPosFrame:ClearUnits() end
    if unitPosFrame.AddUnit then
      unitPosFrame:AddUnit("player", PLAYER_ARROW, 32, 32, 1, 1, 1, 1, 7, true)
      local inRaid = IsInRaid and IsInRaid()
      local inGroup = IsInGroup and IsInGroup()
      if inRaid then
        local count = GetNumGroupMembers and CleanNum(GetNumGroupMembers()) or 0
        for i = 1, count do
          local u = "raid" .. i
          if UnitExists(u) and not UnitIsUnit(u, "player") then
            local r, g, b = ClassColor(u)
            unitPosFrame:AddUnit(u, DOT_TEX, 8, 8, r, g, b, 1, 2, false)
          end
        end
      elseif inGroup then
        for i = 1, 4 do
          local u = "party" .. i
          if UnitExists(u) and not UnitIsUnit(u, "player") then
            local r, g, b = ClassColor(u)
            unitPosFrame:AddUnit(u, DOT_TEX, 9, 9, r, g, b, 1, 2, false)
          end
        end
      end
    end
    if unitPosFrame.FinalizeUnits then unitPosFrame:FinalizeUnits() end
  end)
  unitPosActive = ok and true or false
  if unitPosActive then
    unitPosFrame:Show()
  else
    unitPosErr = tostring(err)
    unitPosFrame:Hide()
  end
end

local function UpdatePositions(forceLive)
  if not (win and win:IsShown() and mapCanvas and viewingMapID) then return end
  UpdateHeaderHover()
  local cw, ch = mapCanvas:GetWidth(), mapCanvas:GetHeight()
  if cw <= 0 or ch <= 0 then return end

  -- Live BG flags, vehicles, and periodic in-BG POI refresh (skipped outside BGs; zero cost when closed).
  if inBG then
    liveRefreshAccum = liveRefreshAccum + UPDATE_EVERY
    if forceLive or liveRefreshAccum >= BG_LIVE_REFRESH_EVERY then
      liveRefreshAccum = 0
      RenderBattlefieldFlags(viewingMapID, cw, ch)
      RenderBattlefieldVehicles(viewingMapID, cw, ch)
    end
    poiRefreshAccum = poiRefreshAccum + UPDATE_EVERY
    if forceLive or poiRefreshAccum >= BG_POI_REFRESH_EVERY then
      RenderPOIs(viewingMapID, cw, ch)
    end
  end
  if forceLive then
    RenderCorpse(viewingMapID, cw, ch)
  end

  local headerVisible = headerBar and headerBar:IsShown()
  local useNative = unitPosActive and unitPosFrame
  if not headerVisible and useNative then
    unitPosFrame:Show()
    playerPin:Hide()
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
    unitPosFrame:Show()
    playerPin:Hide()
    HideGroupPins()
    return
  end

  -- Fallback Lua pins (open world only when UnitPositionFrame isn't available).
  if px and py then
    playerPin:ClearAllPoints()
    playerPin:SetPoint("CENTER", mapCanvas, "TOPLEFT", px * cw, -py * ch)
    if GetPlayerFacing and playerPin.tex and playerPin.tex.SetRotation then
      local okF, facing = pcall(GetPlayerFacing)
      facing = okF and CleanNum(facing) or nil
      if facing then
        pcall(playerPin.tex.SetRotation, playerPin.tex, facing)
      end
    end
    playerPin:Show()
  else
    playerPin:Hide()
  end

  -- Party / Raid member dots (secret-safe)
  HideGroupPins()
  local inRaid = IsInRaid and IsInRaid()
  local inGroup = IsInGroup and IsInGroup()
  if not (inRaid or inGroup) then return end

  local prefix = inRaid and "raid" or "party"
  local count = inRaid and (GetNumGroupMembers and CleanNum(GetNumGroupMembers()) or 0) or 4
  local used = 0
  for i = 1, count do
    local unit = prefix .. i
    if UnitExists(unit) and not UnitIsUnit(unit, "player") then
      local ux, uy = UnitMapXY(viewingMapID, unit)
      if ux and uy then
        used = used + 1
        local p = groupPins[used]
        if not p then
          p = CreateFrame("Frame", nil, mapCanvas)
          p:SetSize(8, 8)
          p:SetFrameLevel(mapCanvas:GetFrameLevel() + 5)
          local dot = p:CreateTexture(nil, "ARTWORK")
          dot:SetAllPoints()
          dot:SetTexture(DOT_TEX)
          p.dot = dot
          groupPins[used] = p
        end
        local r, g, b = ClassColor(unit)
        p.dot:SetVertexColor(r, g, b, 1)
        p:ClearAllPoints()
        p:SetPoint("CENTER", mapCanvas, "TOPLEFT", ux * cw, -uy * ch)
        p:Show()
      end
    end
  end
end

local function SetViewingMap(mapID, isAuto)
  if not mapID then return false end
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
    HideFlags()
    HideVehicles()
    HideCorpse()
    HideGroupPins()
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

local function ZoomToParentMap()
  local info = MapInfo(viewingMapID)
  local pid = info and CleanNum(info.parentMapID) or 0
  if pid and pid > 0 then SetViewingMap(pid, false) end
end

local function ShowPlayerMap()
  local id = PlayerBestMap()
  if id then
    SetViewingMap(id, true)
  elseif viewingMapID then
    RefreshZoneKind()
    RenderTiles(viewingMapID)
    SyncUnitPositionFrame(viewingMapID)
    UpdatePositions(true)
  else
    headerTitle:SetText("No map here")
    HideTiles()
    HideOverlays()
    HidePOIs()
    HideFlags()
    HideVehicles()
    HideCorpse()
    HideGroupPins()
    playerPin:Hide()
    SyncUnitPositionFrame(nil)
  end
end

local function StopTicker()
  if ticker then
    ticker:Cancel()
    ticker = nil
  end
end

local function StartTicker()
  StopTicker()
  if C_Timer and C_Timer.NewTicker then
    ticker = C_Timer.NewTicker(UPDATE_EVERY, UpdatePositions)
  end
end

local function RegisterLiveEvents(on)
  if not evFrame then return end
  evFrame:UnregisterAllEvents()
  if not on then return end
  for _, ev in ipairs({
    "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
    "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "MAP_EXPLORATION_UPDATED",
    "AREA_POIS_UPDATED", "BATTLEGROUND_OBJECTIVES_UPDATE", "PVP_MATCH_STATE_CHANGED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
  }) do
    pcall(evFrame.RegisterEvent, evFrame, ev)
  end
end

local function CreateMapWindow()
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

  -- Hover-only overlaid header strip (smooth fade in/out, zero idle CPU when settled)
  local header = CreateFrame("Frame", nil, win)
  header:SetHeight(HEADER_H)
  header:SetFrameLevel(win:GetFrameLevel() + 40)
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
  headerTitle:SetFont(FONT, 12, "OUTLINE")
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
  homeBtn.icon:SetTexture(PLAYER_ARROW)
  homeBtn:SetScript("OnClick", function() ShowPlayerMap() end)
  homeBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Return to your current zone", 1, 1, 1)
    GameTooltip:Show()
  end)
  homeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  parentBtn = CreateFrame("Button", nil, header)
  parentBtn:SetSize(20, 20)
  parentBtn:SetPoint("RIGHT", homeBtn, "LEFT", -2, 0)
  parentBtn:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
  parentBtn:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down")
  parentBtn:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Disabled")
  parentBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  parentBtn:SetScript("OnClick", ZoomToParentMap)
  parentBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Zoom out to parent map (or Right-click map)", 1, 1, 1)
    GameTooltip:Show()
  end)
  parentBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  headerCoords = header:CreateFontString(nil, "OVERLAY")
  headerCoords:SetFont(FONT, 11, "OUTLINE")
  headerCoords:SetPoint("RIGHT", parentBtn, "LEFT", -6, 0)
  headerCoords:SetTextColor(0.86, 0.80, 0.66)
  headerTitle:SetPoint("RIGHT", headerCoords, "LEFT", -6, 0)

  -- Soft 9-slice 3D drop shadow (slight down-right elevation offset, click-through)
  local shadow = CreateFrame("Frame", nil, win)
  shadow:SetFrameLevel(win:GetFrameLevel() + 1)
  shadow:EnableMouse(false)
  shadow:SetPoint("TOPLEFT", win, "TOPLEFT", -14, 12)
  shadow:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 16, -18)
  do
    local C, S = 24, 24 / 64
    local function mk(l, r, t, b)
      local tex = shadow:CreateTexture(nil, "BACKGROUND")
      tex:SetTexture(MAP_SHADOW)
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

  -- Standalone borderless map canvas (completely independent from Blizzard's WorldMapFrame)
  mapCanvas = CreateFrame("Button", nil, win)
  mapCanvas:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
  mapCanvas:SetFrameLevel(win:GetFrameLevel() + 3)
  mapCanvas:RegisterForClicks("RightButtonUp")
  mapCanvas:RegisterForDrag("LeftButton")
  mapCanvas:SetClipsChildren(true)
  mapCanvas:SetScript("OnDragStart", function() win:StartMoving() end)
  mapCanvas:SetScript("OnDragStop", function()
    win:StopMovingOrSizing()
    SavePos()
  end)
  mapCanvas:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then
      ZoomToParentMap()
    end
  end)

  if mapCanvas.CreateMaskTexture then
    mapMask = mapCanvas:CreateMaskTexture()
    mapMask:SetAllPoints(mapCanvas)
    mapMask:SetTexture(MAP_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  end

  -- Match the header's top two corners to the same rounded curve as the map canvas.
  if header.CreateMaskTexture then
    local headerMask = header:CreateMaskTexture()
    headerMask:SetAllPoints(mapCanvas)
    headerMask:SetTexture(MAP_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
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
  playerPin.tex:SetTexture(PLAYER_ARROW)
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
  grip:SetScript("OnMouseDown", function(self, btn)
    if btn ~= "LeftButton" then return end
    local l, t = win:GetLeft(), win:GetTop()
    if not (l and t) then return end
    dragResize = { left = l, top = t }
    self.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    self:SetScript("OnUpdate", function()
      if not dragResize then
        self:SetScript("OnUpdate", nil)
        return
      end
      local cx = GetCursorPosition()
      local uiScale = UIParent:GetEffectiveScale() or 1
      local mx = cx / uiScale
      local newW = math.max(MIN_W, math.min(MAX_W, math.floor(mx - dragResize.left + 0.5)))
      if math.abs(newW - TargetWidth()) >= 2 then
        ns.db.worldMapWidth = newW
        LayoutWindowSize()
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", dragResize.left, dragResize.top)
        if viewingMapID then
          RenderTiles(viewingMapID)
          SyncUnitPositionFrame(viewingMapID)
        end
        UpdatePositions()
        NotifyUI()
      end
    end)
  end)
  grip:SetScript("OnMouseUp", function(self, btn)
    if btn ~= "LeftButton" then return end
    self:SetScript("OnUpdate", nil)
    if dragResize then
      SavePos()
      dragResize = nil
    end
    self.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    NotifyUI()
  end)

  -- Hook hover fade on the map window, canvas, header, controls, and resize grip
  for _, f in ipairs({ win, mapCanvas, header, closeBtn, opPlus, opMinus, homeBtn, parentBtn, grip }) do
    if f and f.HookScript then
      f:HookScript("OnEnter", UpdateHeaderHover)
      f:HookScript("OnLeave", UpdateHeaderHover)
    end
  end

  win:SetScript("OnShow", function()
    win:SetAlpha(TargetAlpha())
    headerTarget = 0
    headerAlpha = 0
    headerBar:SetScript("OnUpdate", nil)
    headerBar:SetAlpha(0)
    headerBar:Hide()
    ApplyPos()
    ShowPlayerMap()
    RegisterLiveEvents(true)
    StartTicker()
    UpdateHeaderHover()
    NotifyUI()
  end)
  win:SetScript("OnHide", function()
    StopTicker()
    RegisterLiveEvents(false)
    headerTarget = 0
    headerAlpha = 0
    headerBar:SetScript("OnUpdate", nil)
    headerBar:SetAlpha(0)
    headerBar:Hide()
    NotifyUI()
  end)

  evFrame = CreateFrame("Frame")
  evFrame:SetScript("OnEvent", function(_, event)
    if not (win and win:IsShown()) then return end
    if event == "GROUP_ROSTER_UPDATE" then
      if viewingMapID then SyncUnitPositionFrame(viewingMapID) end
      UpdatePositions()
    elseif event == "MAP_EXPLORATION_UPDATED" then
      if viewingMapID and mapCanvas then
        RenderOverlays(viewingMapID, curLayerW, curLayerH, mapCanvas:GetWidth(), mapCanvas:GetHeight())
      end
    elseif event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
      if viewingMapID and mapCanvas then
        RenderCorpse(viewingMapID, mapCanvas:GetWidth(), mapCanvas:GetHeight())
      end
    elseif event == "AREA_POIS_UPDATED" or event == "BATTLEGROUND_OBJECTIVES_UPDATE" or event == "PVP_MATCH_STATE_CHANGED" then
      if event == "PVP_MATCH_STATE_CHANGED" then RefreshZoneKind() end
      if viewingMapID and mapCanvas then
        local cw, ch = mapCanvas:GetWidth(), mapCanvas:GetHeight()
        RenderPOIs(viewingMapID, cw, ch)
        if inBG then
          RenderBattlefieldFlags(viewingMapID, cw, ch)
          RenderBattlefieldVehicles(viewingMapID, cw, ch)
        end
      end
    elseif followPlayer then
      if event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then RefreshZoneKind() end
      local id = PlayerBestMap()
      if id and id ~= viewingMapID then
        SetViewingMap(id, true)
      else
        UpdatePositions(event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD")
      end
    end
  end)

  return win
end

function WM:IsOpen()
  return win and win:IsShown() or false
end

function WM:SetOpen(open)
  open = open and true or false
  if ns.db then ns.db.worldMapOpen = open end
  if open then
    local w = CreateMapWindow()
    w:SetAlpha(TargetAlpha())
    w:Show()
    if w.Raise then w:Raise() end
  elseif win then
    win:Hide()
  end
  NotifyUI()
end

function WM:Toggle()
  self:SetOpen(not self:IsOpen())
end

function WM:SetWidth(w)
  w = math.max(MIN_W, math.min(MAX_W, math.floor((tonumber(w) or DEFAULT_W) / W_STEP + 0.5) * W_STEP))
  ns.db.worldMapWidth = w
  if win and win:IsShown() then
    local l, t = win:GetLeft(), win:GetTop()
    LayoutWindowSize()
    if l and t then
      win:ClearAllPoints()
      win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
      SavePos()
    end
    if viewingMapID then RenderTiles(viewingMapID) end
    UpdatePositions()
  end
  NotifyUI()
end

function WM:SetAlphaPct(pct)
  local a = math.max(MIN_ALPHA, math.min(MAX_ALPHA, (tonumber(pct) or 100) / 100))
  a = math.floor(a / ALPHA_STEP + 0.5) * ALPHA_STEP
  ns.db.worldMapAlpha = a
  if win then win:SetAlpha(a) end
  NotifyUI()
end

function WM:Reset()
  ns.db.worldMapWidth = DEFAULT_W
  ns.db.worldMapAlpha = 1.0
  ns.db.worldMapPos = nil
  if win then
    LayoutWindowSize()
    win:SetAlpha(1.0)
    ApplyPos()
    if win:IsShown() then
      if viewingMapID then RenderTiles(viewingMapID) end
      UpdatePositions()
    end
  end
  NotifyUI()
  ns.Print("standalone world map size, opacity, and position reset.")
end

function WM:ApplySettings()
  if not ns.db then return end
  if ns.db.worldMapOpen then
    self:SetOpen(true)
  elseif win and win:IsShown() then
    win:SetAlpha(TargetAlpha())
    LayoutWindowSize()
    if viewingMapID then RenderTiles(viewingMapID) end
    UpdatePositions()
  end
end

function WM:Debug()
  ns.Print(string.format("WorldMap: open=%s width=%d alpha=%.2f viewing=%s follow=%s best=%s unitPos=%s pois=%d flags=%d vehicles=%d poiSample=%s err=%s",
    tostring(self:IsOpen()), TargetWidth(), TargetAlpha(), tostring(viewingMapID), tostring(followPlayer),
    tostring(PlayerBestMap()), tostring(unitPosActive), lastPoiCount, lastFlagCount, lastVehicleCount,
    tostring(lastPoiSample), tostring(unitPosErr or "none")))
end
