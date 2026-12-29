-- ArsenalForever - DungeonRenderer: Renders floor-by-floor dungeon maps cleanly onto
-- WorldMap's mapCanvas using pooled UI elements: Blizzard native 12-tile art (or
-- schematic fallback), entrance/gate icons, numbered boss pins, rare boss markers,
-- defeated checkmarks, and bottom floor-switcher. No player-position tracking.

local ADDON, ns = ...

local DR = {}
ns.DungeonRenderer = DR

local FONT = "Interface\\AddOns\\ArsenalForever\\Media\\fonts\\ExpresswayFree.ttf"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local DOT_TEX = "Interface\\AddOns\\ArsenalForever\\Media\\dot.tga"
local GLOW_TEX = "Interface\\AddOns\\ArsenalForever\\Media\\glow.tga"
local READY_ICON = "Interface\\RaidFrame\\ReadyCheck-Ready"

local bgTex, wdtMask, artTex, overlayBar, floorBar, floorPrev, floorNext, floorText
local hasFloorBar = false
local issecret = ns.IsSecret or issecretvalue or function() return false end

local tilePool = {}
local gridPool = {}
local linkPool = {}
local linkFallbackPool = {}
local roomPool = {}
local entrancePool = {}
local bossPool = {}
local callbacks = nil
local atlasRatioCache = {}

local function GetAtlasRatio(name)
  if not (name and C_Texture and C_Texture.GetAtlasInfo) then return nil end
  local cached = atlasRatioCache[name]
  if cached ~= nil then
    return cached ~= false and cached or nil
  end
  local ok, info = pcall(C_Texture.GetAtlasInfo, name)
  if ok and not issecret(info) and type(info) == "table" then
    local w = (not issecret(info.width) and type(info.width) == "number") and info.width or 0
    local h = (not issecret(info.height) and type(info.height) == "number") and info.height or 0
    local ratio = (w > 0 and h > 0) and (w / h) or 1
    atlasRatioCache[name] = ratio
    return ratio
  end
  atlasRatioCache[name] = false
  return nil
end

local ENT_CANDIDATES = {
  portal  = { "portalblue", "poi-door", "Dungeon" },
  gate    = { "poi-door", "caveunderground-down", "Dungeon" },
  exit    = { "poi-door", "caveunderground-up", "Dungeon" },
  raid    = { "Raid", "poi-door" },
  dungeon = { "Dungeon", "poi-door" },
}

local function ApplyEntranceIcon(eb, dungeon, ent, size)
  local lblLow = type(ent.label) == "string" and ent.label:lower() or ""
  local candidates
  if ent.targetFloor then
    candidates = lblLow:find("portal", 1, true) and ENT_CANDIDATES.portal or ENT_CANDIDATES.gate
  elseif lblLow:find("exit", 1, true) then
    candidates = ENT_CANDIDATES.exit
  else
    candidates = (dungeon and dungeon.category == "raid") and ENT_CANDIDATES.raid or ENT_CANDIDATES.dungeon
  end

  eb:SetSize(size, size)
  eb.shadow:SetSize(size + 6, size + 6)

  if eb.icon and eb.icon.SetAtlas then
    for _, atlas in ipairs(candidates) do
      local ratio = GetAtlasRatio(atlas)
      if ratio then
        local ok = pcall(eb.icon.SetAtlas, eb.icon, atlas, false)
        if ok then
          local iw = size * math.min(1, ratio)
          local ih = size * math.min(1, 1 / ratio)
          eb.icon:SetVertexColor(1, 1, 1, 1)
          eb.icon:SetSize(iw, ih)
          eb.icon:Show()
          if eb.hl and eb.hl.SetAtlas then
            pcall(eb.hl.SetAtlas, eb.hl, atlas, false)
            eb.hl:SetSize(iw, ih)
          end
          eb.ring:Hide()
          eb.dot:Hide()
          eb.shadow:Show()
          return
        end
      end
    end
  end

  -- Fallback if no native atlas is available
  eb.icon:Hide()
  if eb.hl then eb.hl:Hide() end
  eb.shadow:Hide()
  eb.ring:Show()
  eb.dot:Show()
end

local function ApplyMask(tex, mapMask)
  if mapMask and tex and tex.AddMaskTexture then
    pcall(tex.AddMaskTexture, tex, mapMask)
  end
end

local function EnsureStatic(mapCanvas, mapMask)
  if not bgTex then
    bgTex = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, -1)
    bgTex:SetAllPoints(mapCanvas)
    bgTex:SetColorTexture(0.52, 0.41, 0.21, 1.0)
    ApplyMask(bgTex, mapMask)
    bgTex:Hide()
  end

  if not artTex then
    artTex = mapCanvas:CreateTexture(nil, "ARTWORK", nil, 0)
    artTex:SetAllPoints(mapCanvas)
    ApplyMask(artTex, mapMask)
    artTex:Hide()
  end

  if not overlayBar then
    overlayBar = CreateFrame("Frame", nil, mapCanvas)
    overlayBar:SetFrameLevel(mapCanvas:GetFrameLevel() + 25)
    overlayBar:SetHeight(24)
    overlayBar:SetPoint("BOTTOMLEFT", mapCanvas, "BOTTOMLEFT", 6, 4)
    overlayBar:SetPoint("BOTTOMRIGHT", mapCanvas, "BOTTOMRIGHT", -22, 4)
    overlayBar:Hide()

    floorBar = CreateFrame("Frame", nil, overlayBar)
    floorBar:SetHeight(22)
    floorBar:SetPoint("LEFT", overlayBar, "LEFT", 0, 0)
    local fBg = floorBar:CreateTexture(nil, "BACKGROUND")
    fBg:SetAllPoints()
    fBg:SetColorTexture(0.11, 0.06, 0.06, 0.90)
    local fBorder = floorBar:CreateTexture(nil, "BORDER")
    fBorder:SetHeight(1)
    fBorder:SetPoint("TOPLEFT")
    fBorder:SetPoint("TOPRIGHT")
    fBorder:SetColorTexture(0.75, 0.16, 0.13, 0.72)

    floorPrev = CreateFrame("Button", nil, floorBar, "UIPanelButtonTemplate")
    floorPrev:SetSize(20, 18)
    floorPrev:SetPoint("LEFT", 2, 0)
    floorPrev:SetText("<")
    floorPrev:SetScript("OnClick", function()
      if callbacks and callbacks.onStepFloor then callbacks.onStepFloor(-1) end
    end)
    floorPrev:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("Previous floor / wing", 1, 1, 1)
      GameTooltip:Show()
    end)
    floorPrev:SetScript("OnLeave", function() GameTooltip:Hide() end)

    floorNext = CreateFrame("Button", nil, floorBar, "UIPanelButtonTemplate")
    floorNext:SetSize(20, 18)
    floorNext:SetPoint("RIGHT", -2, 0)
    floorNext:SetText(">")
    floorNext:SetScript("OnClick", function()
      if callbacks and callbacks.onStepFloor then callbacks.onStepFloor(1) end
    end)
    floorNext:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("Next floor / wing", 1, 1, 1)
      GameTooltip:Show()
    end)
    floorNext:SetScript("OnLeave", function() GameTooltip:Hide() end)

    floorText = floorBar:CreateFontString(nil, "OVERLAY")
    floorText:SetFont(FONT, 11, "OUTLINE")
    floorText:SetPoint("LEFT", floorPrev, "RIGHT", 4, 0)
    floorText:SetPoint("RIGHT", floorNext, "LEFT", -4, 0)
    floorText:SetWordWrap(false)
    floorText:SetJustifyH("CENTER")
    floorText:SetTextColor(0.96, 0.84, 0.45)
  end
end

local function HidePools()
  for _, t in ipairs(tilePool) do
    if t._hasWdtMask and wdtMask and t.RemoveMaskTexture then
      pcall(t.RemoveMaskTexture, t, wdtMask)
      t._hasWdtMask = nil
    end
    t:Hide()
  end
  for _, t in ipairs(gridPool) do t:Hide() end
  for _, l in ipairs(linkPool) do l:Hide() end
  for _, l in ipairs(linkFallbackPool) do l:Hide() end
  for _, r in ipairs(roomPool) do r:Hide() end
  for _, e in ipairs(entrancePool) do e:Hide() end
  for _, b in ipairs(bossPool) do b:Hide() end
end

function DR:HideAll()
  HidePools()
  hasFloorBar = false
  if bgTex then bgTex:Hide() end
  if artTex then artTex:Hide() end
  if overlayBar then overlayBar:Hide() end
end

function DR:SetFloorBarAlpha(alpha)
  if not overlayBar then return end
  if not hasFloorBar then
    overlayBar:Hide()
    return
  end
  local a = tonumber(alpha) or 0
  if a > 0.001 then
    overlayBar:SetAlpha(a)
    overlayBar:Show()
  else
    overlayBar:SetAlpha(0)
    overlayBar:Hide()
  end
end

---------------------------------------------------------------------------
-- Pin repositioning (unlock in Settings > Dungeon Maps). Dragged positions
-- persist as overrides in ArsenalForeverDB.pinOverrides[dungeonId][floorIndex],
-- keyed "b:<boss name>" for boss/rare pins and "e:<entrance label>" for
-- entrance pins (a "#n" suffix disambiguates repeats on the same floor).
-- Overrides are applied over the data coordinates at render time, so they
-- survive addon file updates.
---------------------------------------------------------------------------
local function PinsUnlocked()
  return ns.db and ns.db.dungeonPinsUnlocked and true or false
end

local function GetPinOverride(dungeonId, floorIndex, pinKey)
  local db = ns.db
  if not (db and dungeonId and pinKey and type(db.pinOverrides) == "table") then return nil end
  local byFloor = db.pinOverrides[dungeonId]
  local byPin = type(byFloor) == "table" and byFloor[floorIndex] or nil
  local ov = type(byPin) == "table" and byPin[pinKey] or nil
  if type(ov) == "table" and type(ov.x) == "number" and type(ov.y) == "number" then
    return ov
  end
  return nil
end

local function SetPinOverride(dungeonId, floorIndex, pinKey, x, y)
  local db = ns.db
  if not (db and dungeonId and floorIndex and pinKey) then return end
  if type(db.pinOverrides) ~= "table" then db.pinOverrides = {} end
  local byFloor = db.pinOverrides[dungeonId]
  if type(byFloor) ~= "table" then byFloor = {}; db.pinOverrides[dungeonId] = byFloor end
  local byPin = byFloor[floorIndex]
  if type(byPin) ~= "table" then byPin = {}; byFloor[floorIndex] = byPin end
  byPin[pinKey] = { x = x, y = y }
end

local function OnPinDragStart(self)
  if not PinsUnlocked() or not self._pinKey then return end
  self._pinDragging = true
  self._pinDragged = false
  local cx, cy = self:GetCenter()
  self._pinStartX, self._pinStartY = cx, cy
  if GameTooltip then GameTooltip:Hide() end
  self:StartMoving()
end

local function OnPinDragStop(self)
  self:StopMovingOrSizing()
  if not self._pinDragging then return end
  self._pinDragging = nil
  local canvas = self:GetParent()
  if not (canvas and self._pinKey) then return end
  local cw, ch = canvas:GetWidth(), canvas:GetHeight()
  local pcx, pcy = self:GetCenter()
  local left, top = canvas:GetLeft(), canvas:GetTop()
  if not (cw and ch and cw > 0 and ch > 0 and pcx and pcy and left and top) then return end
  local nx = math.max(0, math.min(1, (pcx - left) / cw))
  local ny = math.max(0, math.min(1, (top - pcy) / ch))
  if self._pinStartX and (math.abs(pcx - self._pinStartX) > 2 or math.abs(pcy - self._pinStartY) > 2) then
    self._pinDragged = true
  end
  SetPinOverride(self._pinDungeonId, self._pinFloor, self._pinKey, nx, ny)
  self:ClearAllPoints()
  self:SetPoint("CENTER", canvas, "TOPLEFT", nx * cw, -ny * ch)
end

local function ConfigureTile(tex, mapMask)
  if not tex then return end
  if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
  if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
  ApplyMask(tex, mapMask)
end

-- Renders Blizzard's native 4x3 (12-tile, 1002x668) dungeon map grid directly from CASC.
-- Accepts either a 12-element numeric FileDataID array (floor.tiles) or a string prefix (floor.tileBase).
-- Probes tile 1 first via GetTextureFileID so missing tiles fall back cleanly to schematic mode.
local function RenderBlizzTiles(mapCanvas, mapMask, tileSource, cw, ch)
  if not (mapCanvas and tileSource and cw > 0 and ch > 0) then return false end
  local isTable = (type(tileSource) == "table")
  if isTable and #tileSource < 12 then return false end

  local lw, lh, tw, th = 1002, 668, 256, 256
  local cols, rows = 4, 3

  local t1 = tilePool[1]
  if not t1 then
    t1 = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, 2)
    ConfigureTile(t1, mapMask)
    tilePool[1] = t1
  end
  pcall(t1.SetTexture, t1, nil)
  local firstTex = isTable and tileSource[1] or (tileSource .. "1")
  local ok1, ret1 = pcall(t1.SetTexture, t1, firstTex, "CLAMP", "CLAMP")
  if not ok1 then
    t1:Hide()
    return false
  end
  if t1.GetTextureFileID then
    local okID, fid = pcall(t1.GetTextureFileID, t1)
    if not (okID and not issecret(fid) and type(fid) == "number" and fid > 0) then
      t1:Hide()
      return false
    end
  elseif not ret1 then
    t1:Hide()
    return false
  end

  local colX = {}
  for c = 0, cols do
    colX[c] = (c == cols) and cw or ((c * tw / lw) * cw)
  end
  local rowY = {}
  for r = 0, rows do
    rowY[r] = (r == rows) and ch or ((r * th / lh) * ch)
  end

  for r = 0, rows - 1 do
    for c = 0, cols - 1 do
      local idx = r * cols + c + 1
      local t = tilePool[idx]
      if not t then
        t = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, 2)
        ConfigureTile(t, mapMask)
        tilePool[idx] = t
      end
      if idx > 1 then
        local tex = isTable and tileSource[idx] or (tileSource .. tostring(idx))
        pcall(t.SetTexture, t, tex, "CLAMP", "CLAMP")
      end
      local dw = math.min(tw, lw - c * tw)
      local dh = math.min(th, lh - r * th)
      t:SetTexCoord(0, dw / tw, 0, dh / th)
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", mapCanvas, "TOPLEFT", colX[c], -rowY[r])
      t:SetPoint("BOTTOMRIGHT", mapCanvas, "TOPLEFT", colX[c + 1], -rowY[r + 1])
      t:Show()
    end
  end
  return true
end

-- Renders a cropped cols x rows sub-grid of native Blizzard 512x512 WDT minimap
-- FileDataIDs directly from CASC (0 KB bundled art). Probes the first visible tile
-- via GetTextureFileID so missing/encrypted tiles fall back cleanly to schematic mode.
local function RenderWdtTiles(mapCanvas, mapMask, wdt, cw, ch)
  if not (mapCanvas and type(wdt) == "table" and type(wdt.tiles) == "table" and cw > 0 and ch > 0) then
    return false
  end
  local cols = tonumber(wdt.cols) or 0
  local rows = tonumber(wdt.rows) or 0
  if cols <= 0 or rows <= 0 or #wdt.tiles < (cols * rows) then return false end

  local u0 = tonumber(wdt.u0) or 0
  local v0 = tonumber(wdt.v0) or 0
  local u1 = tonumber(wdt.u1) or 1
  local v1 = tonumber(wdt.v1) or 1
  local spanU = u1 - u0
  local spanV = v1 - v0
  if spanU <= 0.001 or spanV <= 0.001 then return false end

  local probeFid = nil
  for i = 1, cols * rows do
    local fid = wdt.tiles[i]
    if type(fid) == "number" and fid > 0 then
      probeFid = fid
      break
    end
  end
  if not probeFid then return false end

  local t1 = tilePool[1]
  if not t1 then
    t1 = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, 2)
    ConfigureTile(t1, mapMask)
    tilePool[1] = t1
  end
  pcall(t1.SetTexture, t1, nil)
  local ok1, ret1 = pcall(t1.SetTexture, t1, probeFid, "CLAMP", "CLAMP")
  if not ok1 then
    t1:Hide()
    return false
  end
  if t1.GetTextureFileID then
    local okID, got = pcall(t1.GetTextureFileID, t1)
    if not (okID and not issecret(got) and type(got) == "number" and got > 0) then
      t1:Hide()
      return false
    end
  elseif not ret1 then
    t1:Hide()
    return false
  end
  t1:Hide()

  local activeWdtMask = nil
  if type(wdt.mask) == "string" and wdt.mask ~= "" and mapCanvas.CreateMaskTexture then
    if not wdtMask then
      wdtMask = mapCanvas:CreateMaskTexture()
      wdtMask:SetAllPoints(mapCanvas)
    end
    if pcall(wdtMask.SetTexture, wdtMask, wdt.mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") then
      activeWdtMask = wdtMask
    end
  end

  local used = 0
  for r = 0, rows - 1 do
    local tv0 = r / rows
    local tv1 = (r + 1) / rows
    local iv0 = math.max(tv0, v0)
    local iv1 = math.min(tv1, v1)
    if iv1 > iv0 then
      for c = 0, cols - 1 do
        local tu0 = c / cols
        local tu1 = (c + 1) / cols
        local iu0 = math.max(tu0, u0)
        local iu1 = math.min(tu1, u1)
        local fid = wdt.tiles[r * cols + c + 1]
        if iu1 > iu0 and type(fid) == "number" and fid > 0 then
          used = used + 1
          local t = tilePool[used]
          if not t then
            t = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, 2)
            ConfigureTile(t, mapMask)
            tilePool[used] = t
          end
          pcall(t.SetTexture, t, fid, "CLAMP", "CLAMP")
          if activeWdtMask and t.AddMaskTexture then
            pcall(t.AddMaskTexture, t, activeWdtMask)
            t._hasWdtMask = true
          end
          local tx0 = (iu0 - tu0) / (tu1 - tu0)
          local tx1 = (iu1 - tu0) / (tu1 - tu0)
          local ty0 = (iv0 - tv0) / (tv1 - tv0)
          local ty1 = (iv1 - tv0) / (tv1 - tv0)
          t:SetTexCoord(tx0, tx1, ty0, ty1)
          local x0 = ((iu0 - u0) / spanU) * cw
          local x1 = ((iu1 - u0) / spanU) * cw
          local y0 = ((iv0 - v0) / spanV) * ch
          local y1 = ((iv1 - v0) / spanV) * ch
          t:ClearAllPoints()
          t:SetPoint("TOPLEFT", mapCanvas, "TOPLEFT", x0, -y0)
          t:SetPoint("BOTTOMRIGHT", mapCanvas, "TOPLEFT", x1, -y1)
          t:Show()
        end
      end
    end
  end
  return used > 0
end

local function DrawGrid(mapCanvas, cw, ch)
  local used = 0
  local cols, rows = 6, 4
  for i = 1, cols - 1 do
    used = used + 1
    local t = gridPool[used]
    if not t then
      t = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, 3)
      t:SetColorTexture(0.24, 0.15, 0.06, 0.20)
      gridPool[used] = t
    end
    t:ClearAllPoints()
    t:SetWidth(1)
    t:SetPoint("TOP", mapCanvas, "TOPLEFT", (i / cols) * cw, 0)
    t:SetPoint("BOTTOM", mapCanvas, "BOTTOMLEFT", (i / cols) * cw, 0)
    t:Show()
  end
  for j = 1, rows - 1 do
    used = used + 1
    local t = gridPool[used]
    if not t then
      t = mapCanvas:CreateTexture(nil, "BACKGROUND", nil, 3)
      t:SetColorTexture(0.24, 0.15, 0.06, 0.20)
      gridPool[used] = t
    end
    t:ClearAllPoints()
    t:SetHeight(1)
    t:SetPoint("LEFT", mapCanvas, "TOPLEFT", 0, -(j / rows) * ch)
    t:SetPoint("RIGHT", mapCanvas, "TOPRIGHT", 0, -(j / rows) * ch)
    t:Show()
  end
end

local function DrawLink(mapCanvas, x1, y1, x2, y2, usedLine, usedFb)
  if mapCanvas.CreateLine then
    local l = linkPool[usedLine + 1]
    if not l then
      local ok, created = pcall(mapCanvas.CreateLine, mapCanvas, nil, "ARTWORK")
      if ok and created then
        l = created
        linkPool[usedLine + 1] = l
      end
    end
    if l then
      local okCfg = pcall(function()
        l:SetColorTexture(0.20, 0.12, 0.05, 0.88)
        l:SetThickness(3)
        l:ClearAllPoints()
        l:SetStartPoint("TOPLEFT", mapCanvas, x1, -y1)
        l:SetEndPoint("TOPLEFT", mapCanvas, x2, -y2)
        l:Show()
      end)
      if okCfg then
        return usedLine + 1, usedFb
      end
      pcall(l.Hide, l)
    end
  end

  -- Fallback orthogonal connector using thin WHITE8x8 bars
  local midX = (x1 + x2) * 0.5
  local segs = {
    { x1, y1, midX, y1 },
    { midX, y1, midX, y2 },
    { midX, y2, x2, y2 },
  }
  for _, s in ipairs(segs) do
    usedFb = usedFb + 1
    local t = linkFallbackPool[usedFb]
    if not t then
      t = mapCanvas:CreateTexture(nil, "ARTWORK", nil, 1)
      t:SetTexture(WHITE)
      t:SetVertexColor(0.20, 0.12, 0.05, 0.88)
      linkFallbackPool[usedFb] = t
    end
    t:ClearAllPoints()
    local minX, maxX = math.min(s[1], s[3]), math.max(s[1], s[3])
    local minY, maxY = math.min(s[2], s[4]), math.max(s[2], s[4])
    t:SetPoint("TOPLEFT", mapCanvas, "TOPLEFT", minX - 1.5, -minY + 1.5)
    t:SetPoint("BOTTOMRIGHT", mapCanvas, "TOPLEFT", maxX + 1.5, -maxY - 1.5)
    t:Show()
  end
  return usedLine, usedFb
end

local function SetBorderColor(roomFrame, r, g, b, a)
  for _, edge in ipairs(roomFrame.edges) do
    edge:SetColorTexture(r, g, b, a)
  end
end

local function EnsureRoomFrame(mapCanvas, idx)
  local rf = roomPool[idx]
  if rf then return rf end
  rf = CreateFrame("Button", nil, mapCanvas)
  rf:SetFrameLevel(mapCanvas:GetFrameLevel() + 5)
  rf:EnableMouse(true)
  rf:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  rf:RegisterForDrag("LeftButton")
  rf:SetScript("OnClick", function(_, btn)
    if callbacks and callbacks.onCanvasClick then
      callbacks.onCanvasClick(btn)
    end
  end)
  rf:SetScript("OnDragStart", function()
    if callbacks and callbacks.onDragStart then
      callbacks.onDragStart()
    end
  end)
  rf:SetScript("OnDragStop", function()
    if callbacks and callbacks.onDragStop then
      callbacks.onDragStop()
    end
  end)

  rf.glow = rf:CreateTexture(nil, "BACKGROUND", nil, 0)
  rf.glow:SetTexture(GLOW_TEX)
  rf.glow:SetVertexColor(0.95, 0.62, 0.18, 0.6)
  rf.glow:SetPoint("TOPLEFT", -18, 18)
  rf.glow:SetPoint("BOTTOMRIGHT", 18, -18)
  rf.glow:Hide()

  rf.fill = rf:CreateTexture(nil, "BACKGROUND", nil, 2)
  rf.fill:SetAllPoints()
  rf.fill:SetColorTexture(0.64, 0.52, 0.31, 0.90)

  local top = rf:CreateTexture(nil, "BORDER")
  top:SetHeight(1)
  top:SetPoint("TOPLEFT")
  top:SetPoint("TOPRIGHT")
  local bot = rf:CreateTexture(nil, "BORDER")
  bot:SetHeight(1)
  bot:SetPoint("BOTTOMLEFT")
  bot:SetPoint("BOTTOMRIGHT")
  local left = rf:CreateTexture(nil, "BORDER")
  left:SetWidth(1)
  left:SetPoint("TOPLEFT")
  left:SetPoint("BOTTOMLEFT")
  local right = rf:CreateTexture(nil, "BORDER")
  right:SetWidth(1)
  right:SetPoint("TOPRIGHT")
  right:SetPoint("BOTTOMRIGHT")
  rf.edges = { top, bot, left, right }

  rf.label = rf:CreateFontString(nil, "OVERLAY")
  rf.label:SetFont(FONT, 10, "")
  rf.label:SetShadowOffset(0, 0)
  rf.label:SetPoint("TOPLEFT", 4, -4)
  rf.label:SetPoint("BOTTOMRIGHT", -4, 4)
  rf.label:SetJustifyH("CENTER")
  rf.label:SetJustifyV("MIDDLE")
  rf.label:SetWordWrap(true)
  rf.label:SetTextColor(0.10, 0.05, 0.02)

  rf:SetScript("OnEnter", function(self)
    if self.roomLabel then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.roomLabel, 0.96, 0.84, 0.45)
      GameTooltip:Show()
    end
  end)
  rf:SetScript("OnLeave", function() GameTooltip:Hide() end)

  roomPool[idx] = rf
  return rf
end

local function EnsureEntranceBtn(mapCanvas, idx)
  local eb = entrancePool[idx]
  if eb then return eb end
  eb = CreateFrame("Button", nil, mapCanvas)
  eb:SetSize(20, 20)
  eb:SetFrameLevel(mapCanvas:GetFrameLevel() + 10)
  eb:RegisterForClicks("LeftButtonUp")
  eb:SetMovable(true)
  eb:RegisterForDrag("LeftButton")
  eb:SetScript("OnDragStart", OnPinDragStart)
  eb:SetScript("OnDragStop", OnPinDragStop)

  eb.shadow = eb:CreateTexture(nil, "BACKGROUND")
  eb.shadow:SetSize(28, 28)
  eb.shadow:SetPoint("CENTER")
  eb.shadow:SetTexture(GLOW_TEX)
  eb.shadow:SetVertexColor(0, 0, 0, 0.58)
  eb.shadow:Hide()

  eb.ring = eb:CreateTexture(nil, "BACKGROUND")
  eb.ring:SetSize(14, 14)
  eb.ring:SetPoint("CENTER")
  eb.ring:SetTexture(DOT_TEX)
  eb.ring:SetVertexColor(0.05, 0.14, 0.14, 0.95)

  eb.dot = eb:CreateTexture(nil, "OVERLAY")
  eb.dot:SetSize(9, 9)
  eb.dot:SetPoint("CENTER")
  eb.dot:SetTexture(DOT_TEX)
  eb.dot:SetVertexColor(0.24, 0.88, 0.78, 1)

  eb.icon = eb:CreateTexture(nil, "OVERLAY")
  eb.icon:SetPoint("CENTER")
  eb.icon:Hide()

  eb.hl = eb:CreateTexture(nil, "OVERLAY", nil, 2)
  eb.hl:SetPoint("CENTER")
  eb.hl:SetBlendMode("ADD")
  eb.hl:SetVertexColor(1, 1, 1, 0.35)
  eb.hl:Hide()

  eb:SetScript("OnClick", function(self)
    if self._pinDragged then
      self._pinDragged = false
      return
    end
    if self.targetFloor and callbacks and callbacks.onSelectFloor then
      callbacks.onSelectFloor(self.targetFloor)
    end
  end)
  eb:SetScript("OnEnter", function(self)
    if self.icon and self.icon:IsShown() and self.hl then
      self.hl:Show()
    end
    if self.entLabel then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.entLabel, 0.96, 0.84, 0.45)
      if self.targetFloor then
        GameTooltip:AddLine("Click to switch to floor " .. tostring(self.targetFloor) .. ".", 0.9, 0.9, 0.9)
      end
      if PinsUnlocked() then
        GameTooltip:AddLine("Pins unlocked: drag to reposition.", 0.65, 0.85, 1.0)
      end
      GameTooltip:Show()
    end
  end)
  eb:SetScript("OnLeave", function(self)
    if self.hl then self.hl:Hide() end
    GameTooltip:Hide()
  end)

  entrancePool[idx] = eb
  return eb
end

local function EnsureBossBtn(mapCanvas, idx)
  local bb = bossPool[idx]
  if bb then return bb end
  bb = CreateFrame("Button", nil, mapCanvas)
  bb:SetSize(18, 18)
  bb:SetFrameLevel(mapCanvas:GetFrameLevel() + 14)
  bb:RegisterForClicks("LeftButtonUp")
  bb:SetMovable(true)
  bb:RegisterForDrag("LeftButton")
  bb:SetScript("OnDragStart", OnPinDragStart)
  bb:SetScript("OnDragStop", OnPinDragStop)

  bb.ring = bb:CreateTexture(nil, "BACKGROUND")
  bb.ring:SetAllPoints()
  bb.ring:SetTexture(DOT_TEX)
  bb.ring:SetVertexColor(0.95, 0.78, 0.34, 0.98)

  bb.fill = bb:CreateTexture(nil, "ARTWORK")
  bb.fill:SetSize(14, 14)
  bb.fill:SetPoint("CENTER")
  bb.fill:SetTexture(DOT_TEX)
  bb.fill:SetVertexColor(0.66, 0.14, 0.12, 1)

  bb.num = bb:CreateFontString(nil, "OVERLAY")
  bb.num:SetFont(FONT, 9, "OUTLINE")
  bb.num:SetJustifyH("CENTER")
  bb.num:SetJustifyV("MIDDLE")
  bb.num:SetPoint("CENTER", bb, "CENTER", 1.5, 0)
  bb.num:SetTextColor(1, 0.94, 0.78)

  bb.check = bb:CreateTexture(nil, "OVERLAY")
  bb.check:SetSize(12, 12)
  bb.check:SetPoint("CENTER", 0, 0)
  bb.check:SetTexture(READY_ICON)
  bb.check:Hide()

  bb:SetScript("OnClick", function(self)
    if self._pinDragged then
      self._pinDragged = false
      return
    end
    if IsAltKeyDown and IsAltKeyDown() and self.bossName and callbacks and callbacks.onToggleBoss then
      callbacks.onToggleBoss(self.bossName)
    end
  end)
  bb:SetScript("OnEnter", function(self)
    if self.bossName then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      local title = self.bossNum and ("#" .. tostring(self.bossNum) .. "  " .. self.bossName) or self.bossName
      if self.bossRare then
        GameTooltip:SetText(title .. " (Rare)", 0.86, 0.90, 0.96)
      else
        GameTooltip:SetText(title, 0.96, 0.84, 0.45)
      end
      if self.bossNote and self.bossNote ~= "" then
        GameTooltip:AddLine(self.bossNote, 0.95, 0.95, 0.95, true)
      end
      if self.defeated then
        GameTooltip:AddLine("Defeated  (Alt+Left-click to mark alive)", 0.45, 0.92, 0.55)
      else
        GameTooltip:AddLine("Alive  (Alt+Left-click to mark defeated)", 0.85, 0.65, 0.62)
      end
      if PinsUnlocked() then
        GameTooltip:AddLine("Pins unlocked: drag to reposition.", 0.65, 0.85, 1.0)
      end
      GameTooltip:Show()
    end
  end)
  bb:SetScript("OnLeave", function() GameTooltip:Hide() end)

  bossPool[idx] = bb
  return bb
end

function DR:Render(mapCanvas, mapMask, dungeon, floorIndex, state, cbs)
  callbacks = cbs
  if not (mapCanvas and dungeon and dungeon.floors and #dungeon.floors > 0) then
    self:HideAll()
    return
  end

  EnsureStatic(mapCanvas, mapMask)
  HidePools()

  local totalFloors = #dungeon.floors
  local fIdx = math.max(1, math.min(totalFloors, floorIndex or 1))
  local floor = dungeon.floors[fIdx]
  local cw, ch = mapCanvas:GetWidth(), mapCanvas:GetHeight()
  if cw <= 0 or ch <= 0 then return end

  local showBosses = ns.db and ns.db.dungeonShowBosses ~= false
  local bossKills = state and state.bossKills or {}

  -- Solid base backdrop under full-canvas dungeon maps
  bgTex:Show()

  -- Native Blizzard WDT minimap tiles (0 KB), 12-tile dungeon art (0 KB), custom texture, or blueprint schematic
  local hasArt = false
  local tileSource = floor.tiles or floor.tileBase
  if floor.wdtMap then
    artTex:Hide()
    hasArt = RenderWdtTiles(mapCanvas, mapMask, floor.wdtMap, cw, ch)
  elseif tileSource then
    artTex:Hide()
    hasArt = RenderBlizzTiles(mapCanvas, mapMask, tileSource, cw, ch)
  elseif floor.hasTexture and floor.texture then
    artTex:SetTexture(floor.texture)
    artTex:Show()
    hasArt = true
  else
    artTex:Hide()
  end

  if not hasArt then
    DrawGrid(mapCanvas, cw, ch)
  end

  -- Corridors (only on schematic mode)
  if not hasArt and floor.links then
    local roomById = {}
    if floor.rooms then
      for _, room in ipairs(floor.rooms) do
        roomById[room.id] = room
      end
    end
    local usedLine, usedFb = 0, 0
    for _, pair in ipairs(floor.links) do
      local a, b = roomById[pair[1]], roomById[pair[2]]
      if a and b then
        usedLine, usedFb = DrawLink(mapCanvas, a.x * cw, a.y * ch, b.x * cw, b.y * ch, usedLine, usedFb)
      end
    end
  end

  -- Room plates (only on schematic mode)
  local fontPx = math.max(8, math.min(12, math.floor(cw * 0.020)))
  if not hasArt and floor.rooms then
    for i, room in ipairs(floor.rooms) do
      local rf = EnsureRoomFrame(mapCanvas, i)
      local rw = math.max(46, room.w * cw)
      local rh = math.max(26, room.h * ch)
      rf:SetSize(rw, rh)
      rf:ClearAllPoints()
      rf:SetPoint("CENTER", mapCanvas, "TOPLEFT", room.x * cw, -room.y * ch)
      rf.label:SetFont(FONT, fontPx, "")
      rf.label:SetShadowOffset(0, 0)
      rf.label:SetText(room.label or "")
      rf.roomLabel = room.label
      if room.isWater then
        rf.fill:SetColorTexture(0.42, 0.56, 0.60, 0.90)
        SetBorderColor(rf, 0.15, 0.25, 0.29, 0.96)
        rf.label:SetTextColor(0.09, 0.05, 0.02)
      else
        rf.fill:SetColorTexture(0.64, 0.52, 0.31, 0.90)
        SetBorderColor(rf, 0.20, 0.12, 0.05, 0.96)
        rf.label:SetTextColor(0.10, 0.05, 0.02)
      end
      rf.glow:Hide()
      rf:Show()
    end
  end

  -- Entrances / stairways
  if showBosses and floor.entrances then
    local portalSize = math.max(22, math.min(40, math.floor(cw * 0.042)))
    local gateSize = math.max(18, math.min(26, math.floor(cw * 0.032)))
    local entSeen = {}
    for i, ent in ipairs(floor.entrances) do
      local eb = EnsureEntranceBtn(mapCanvas, i)
      local lblLow = type(ent.label) == "string" and ent.label:lower() or ""
      local isPortal = (not ent.targetFloor and not lblLow:find("exit", 1, true))
      eb.entLabel = ent.label
      eb.targetFloor = ent.targetFloor
      local baseKey = "e:" .. (ent.label or ("entrance " .. i))
      local seenN = (entSeen[baseKey] or 0) + 1
      entSeen[baseKey] = seenN
      eb._pinKey = seenN > 1 and (baseKey .. "#" .. seenN) or baseKey
      eb._pinDungeonId = dungeon.id
      eb._pinFloor = fIdx
      eb._pinDragged = false
      local ov = GetPinOverride(dungeon.id, fIdx, eb._pinKey)
      local ex, ey = ent.x, ent.y
      if ov then ex, ey = ov.x, ov.y end
      ApplyEntranceIcon(eb, dungeon, ent, isPortal and portalSize or gateSize)
      eb:ClearAllPoints()
      eb:SetPoint("CENTER", mapCanvas, "TOPLEFT", ex * cw, -ey * ch)
      eb:Show()
    end
  end

  -- Boss markers
  if showBosses and floor.bosses then
    local bSize = math.max(15, math.min(20, math.floor(cw * 0.032)))
    local bossSeen = {}
    for i, boss in ipairs(floor.bosses) do
      local bb = EnsureBossBtn(mapCanvas, i)
      local killed = boss.name and bossKills[boss.name:lower()] == true
      local baseKey = "b:" .. (boss.name or ("boss " .. tostring(boss.num or i)))
      local seenN = (bossSeen[baseKey] or 0) + 1
      bossSeen[baseKey] = seenN
      bb._pinKey = seenN > 1 and (baseKey .. "#" .. seenN) or baseKey
      bb._pinDungeonId = dungeon.id
      bb._pinFloor = fIdx
      bb._pinDragged = false
      local pinOv = GetPinOverride(dungeon.id, fIdx, bb._pinKey)
      local pinX, pinY = boss.x, boss.y
      if pinOv then pinX, pinY = pinOv.x, pinOv.y end
      bb:SetSize(bSize, bSize)
      bb.fill:SetSize(bSize - 4, bSize - 4)
      bb.bossNum = boss.num
      bb.bossName = boss.name
      bb.bossNote = boss.note
      bb.bossRare = boss.rare and true or false
      bb.defeated = killed
      if killed then
        bb.ring:SetVertexColor(0.35, 0.78, 0.45, 0.92)
        bb.fill:SetVertexColor(0.14, 0.28, 0.18, 0.96)
        bb.num:SetText("")
        bb.check:Show()
      elseif boss.rare then
        bb.ring:SetVertexColor(0.92, 0.95, 1.0, 0.98)
        bb.fill:SetVertexColor(0.62, 0.67, 0.74, 1)
        bb.num:SetText(tostring(boss.num or i))
        bb.check:Hide()
      else
        bb.ring:SetVertexColor(0.95, 0.78, 0.34, 0.98)
        bb.fill:SetVertexColor(0.68, 0.15, 0.12, 1)
        bb.num:SetText(tostring(boss.num or i))
        bb.check:Hide()
      end
      bb:ClearAllPoints()
      bb:SetPoint("CENTER", mapCanvas, "TOPLEFT", pinX * cw, -pinY * ch)
      bb:Show()
    end
  end

  -- Bottom overlay bar (revealed on hover): floor switcher (multi-floor only)
  local availW = math.max(120, cw - 28)
  if totalFloors > 1 then
    local fbW = math.min(math.floor(availW * 0.56), 210)
    fbW = math.max(124, fbW)
    floorBar:SetWidth(fbW)
    floorText:SetText(string.format("%d/%d: %s", fIdx, totalFloors, floor.name or ""))
    floorBar:Show()
  else
    floorBar:Hide()
  end
  hasFloorBar = totalFloors > 1
  self:SetFloorBarAlpha(state and state.hoverAlpha or 0)
end
