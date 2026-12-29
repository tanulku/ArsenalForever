-- ArsenalForever/Nemesis - Enemy list
-- Fixed pool of row buttons over a scroll offset (cheap to refresh).

local ADDON, root = ...
local ns = root.Nemesis
local L = ns.L
local UI, Theme = ns.UI, ns.Theme

local ROW_H = 24
local HEADER_H = 22
local LIST_TOP = 4 + HEADER_H + 2 -- 28px (4px top inset + 22px header + 2px gap)

local COL_NAME_X = 28
local COL_NAME_W = 116
local COL_CLASS_X = COL_NAME_X + COL_NAME_W + 4   -- 148
local COL_CLASS_W = 50
local COL_LEVEL_X = COL_CLASS_X + COL_CLASS_W + 2 -- 200
local COL_LEVEL_W = 34
local COL_RANK_X = COL_LEVEL_X + COL_LEVEL_W + 6  -- 240
local COL_RANK_RIGHT = -6

local HEADERS = {
  { key = "NAME",  label = L["Name"],  ascText = L["A-Z"],         descText = L["Z-A"],         defaultDir = "ASC",  left = 0,           width = COL_NAME_X + COL_NAME_W, textX = COL_NAME_X, justify = "LEFT" },
  { key = "CLASS", label = L["Class"], ascText = L["A-Z"],         descText = L["Z-A"],         defaultDir = "ASC",  left = COL_CLASS_X, width = COL_CLASS_W,             textX = 0,          justify = "LEFT" },
  { key = "LEVEL", label = L["Level"], ascText = L["low to high"], descText = L["high to low"], defaultDir = "DESC", left = COL_LEVEL_X, width = COL_LEVEL_W,             textX = 0,          justify = "RIGHT" },
  { key = "HATE",  label = L["Hate"],  ascText = L["low to high"], descText = L["high to low"], defaultDir = "DESC", left = COL_RANK_X,  right = COL_RANK_RIGHT,          textX = 0,          justify = "RIGHT" },
}

-- Crisp 5x3 pixel sort triangle built from plain textures (no font glyph risk).
local function CreateSortArrow(parent, label, justify)
  local a = CreateFrame("Frame", nil, parent)
  a:SetSize(5, 3)
  if justify == "RIGHT" then
    a:SetPoint("RIGHT", label, "LEFT", -4, 0)
  else
    a:SetPoint("LEFT", label, "RIGHT", 4, 0)
  end
  a.bars = {}
  for i = 1, 3 do
    local t = a:CreateTexture(nil, "ARTWORK")
    t:SetHeight(1)
    t:SetColorTexture(1, 1, 1, 1)
    t:SetPoint("TOP", a, "TOP", 0, -(i - 1))
    a.bars[i] = t
  end
  function a:SetDirection(dir, token, alpha)
    local isAsc = (dir == "ASC")
    for i = 1, 3 do
      local w = isAsc and (i * 2 - 1) or (7 - i * 2)
      self.bars[i]:SetWidth(w)
      UI.SetColor(self.bars[i], token, alpha or 0.95)
    end
  end
  a:Hide()
  return a
end

local function ApplyHeaderVisual(b, active, dir, hovered)
  local labelToken = active and (hovered and "PRIMARY_BRIGHT" or "RULE") or (hovered and "INK" or "INK_MUTED")
  UI.SetColor(b.label, labelToken)
  if active then
    UI.SetColor(b.activeBar, hovered and "PRIMARY_BRIGHT" or "RULE", hovered and 1 or 0.85)
    b.activeBar:SetHeight(2)
    b.activeBar:Show()
    b.arrow:SetDirection(dir, hovered and "PRIMARY_BRIGHT" or "RULE", hovered and 1 or 0.9)
    b.arrow:Show()
  elseif hovered then
    UI.SetColor(b.activeBar, "PARCHMENT_EDGE", 0.4)
    b.activeBar:SetHeight(1)
    b.activeBar:Show()
    b.arrow:Hide()
  else
    b.activeBar:Hide()
    b.arrow:Hide()
  end
end

local function CreateRow(list, i)
  local r = CreateFrame("Button", nil, list)
  r:SetHeight(ROW_H)
  r:SetPoint("TOPLEFT", 4, -LIST_TOP - (i - 1) * ROW_H)
  r:SetPoint("TOPRIGHT", -16, -LIST_TOP - (i - 1) * ROW_H)

  r.sel = r:CreateTexture(nil, "BACKGROUND")
  r.sel:SetAllPoints()
  r.sel:SetColorTexture(1, 1, 1, 1)
  UI.SetColor(r.sel, "HIGHLIGHT", 0.25)
  r.sel:Hide()

  r.hl = r:CreateTexture(nil, "HIGHLIGHT")
  r.hl:SetAllPoints()
  r.hl:SetColorTexture(1, 1, 1, 1)
  UI.SetColor(r.hl, "ACCENT", 0.15)

  r.classBar = r:CreateTexture(nil, "ARTWORK")
  r.classBar:SetSize(4, ROW_H - 6)
  r.classBar:SetPoint("LEFT", 2, 0)
  r.classBar:SetColorTexture(1, 1, 1, 1)

  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(14, 14)
  r.icon:SetPoint("LEFT", 10, 0)

  r.name = UI.Text(r, 12, "INK")
  r.name:SetPoint("LEFT", COL_NAME_X, 0)
  r.name:SetWidth(COL_NAME_W)
  r.name:SetWordWrap(false)

  r.class = UI.Text(r, 11, "INK_MUTED")
  r.class:SetPoint("LEFT", COL_CLASS_X, 0)
  r.class:SetWidth(COL_CLASS_W)
  r.class:SetWordWrap(false)

  r.level = UI.Text(r, 12, "INK", false, "RIGHT")
  r.level:SetPoint("LEFT", COL_LEVEL_X, 0)
  r.level:SetWidth(COL_LEVEL_W)
  r.level:SetWordWrap(false)

  r.rank = UI.Text(r, 10, "INK", false, "RIGHT")
  r.rank:SetPoint("LEFT", COL_RANK_X, 0)
  r.rank:SetPoint("RIGHT", COL_RANK_RIGHT, 0)
  r.rank:SetWordWrap(false)

  r:SetScript("OnClick", function(self)
    if self.rec and list.onSelect then list.onSelect(self.rec) end
  end)
  return r
end

local function CreateHeader(list)
  local header = CreateFrame("Frame", nil, list)
  header:SetPoint("TOPLEFT", 4, -4)
  header:SetPoint("TOPRIGHT", -4, -4)
  header:SetHeight(HEADER_H)

  local bg = header:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(1, 1, 1, 1)
  UI.SetColor(bg, "PARCHMENT_EDGE", 0.14)

  local rule = UI.Divider(header, "PARCHMENT_EDGE", 0.55)
  rule:SetPoint("BOTTOMLEFT", 2, 0)
  rule:SetPoint("BOTTOMRIGHT", -2, 0)

  local cols = CreateFrame("Frame", nil, header)
  cols:SetPoint("TOPLEFT", 0, 0)
  cols:SetPoint("BOTTOMRIGHT", -12, 0)

  local buttons = {}
  for i, def in ipairs(HEADERS) do
    local b = CreateFrame("Button", nil, cols)
    b.sortKey = def.key
    b.def = def
    b.hovered = false
    b:SetPoint("TOPLEFT", def.left, 0)
    if def.right then
      b:SetPoint("BOTTOMRIGHT", def.right, 1)
    else
      b:SetPoint("BOTTOMLEFT", def.left, 1)
      b:SetWidth(def.width)
    end

    local label = UI.Text(b, 10, "INK_MUTED", false, def.justify)
    if def.justify == "RIGHT" then
      label:SetPoint("RIGHT", 0, 0)
    else
      label:SetPoint("LEFT", def.textX, 0)
    end
    label:SetWordWrap(false)
    label:SetText(def.label)
    b.label = label

    local activeBar = b:CreateTexture(nil, "ARTWORK")
    activeBar:SetHeight(2)
    activeBar:SetPoint("TOPLEFT", label, "BOTTOMLEFT", -1, -2)
    activeBar:SetPoint("TOPRIGHT", label, "BOTTOMRIGHT", 1, -2)
    activeBar:SetColorTexture(1, 1, 1, 1)
    UI.SetColor(activeBar, "RULE", 0.85)
    activeBar:Hide()
    b.activeBar = activeBar

    b.arrow = CreateSortArrow(b, label, def.justify)

    local function ShowTooltip(self)
      local active = (list.activeSort == def.key)
      GameTooltip:SetOwner(self, "ANCHOR_TOP", 0, 2)
      if active then
        local order = (list.activeSortDir == "ASC") and def.ascText or def.descText
        GameTooltip:SetText(string.format(L["Sorted by %s (%s)\nClick to reverse order."], def.label, order), 1, 1, 1, 1, true)
      else
        local order = (def.defaultDir == "DESC") and def.descText or def.ascText
        GameTooltip:SetText(string.format(L["Sort by %s (%s)"], def.label, order), 1, 1, 1, 1, true)
      end
      GameTooltip:Show()
    end

    b:SetScript("OnClick", function(self)
      if list.onSort then list.onSort(def.key) end
      if self.hovered then ShowTooltip(self) end
    end)
    b:SetScript("OnEnter", function(self)
      self.hovered = true
      ApplyHeaderVisual(self, list.activeSort == def.key, list.activeSortDir, true)
      ShowTooltip(self)
    end)
    b:SetScript("OnLeave", function(self)
      self.hovered = false
      ApplyHeaderVisual(self, list.activeSort == def.key, list.activeSortDir, false)
      GameTooltip:Hide()
    end)

    buttons[i] = b
  end

  list.header = header
  list.headers = buttons
end

function UI.EnemyList(parent)
  local list = UI.ParchmentPanel(parent)
  list.rows = {}
  list.data = {}
  list.offset = 0

  CreateHeader(list)

  list.empty = UI.Text(list, 12, "INK_MUTED", false, "CENTER")
  list.empty:SetPoint("CENTER", 0, -math.floor(HEADER_H / 2))
  list.empty:SetWidth(240)
  list.empty:SetText(L["No enemies recorded yet.\nThey will remember you. You will remember them."])

  local slider = CreateFrame("Slider", nil, list)
  slider:SetPoint("TOPRIGHT", -4, -LIST_TOP)
  slider:SetPoint("BOTTOMRIGHT", -4, 6)
  slider:SetWidth(10)
  slider:SetOrientation("VERTICAL")
  slider:SetThumbTexture("Interface\\Buttons\\WHITE8x8")
  local thumb = slider:GetThumbTexture()
  thumb:SetSize(8, 24)
  UI.SetColor(thumb, "PRIMARY", 0.85)
  local track = slider:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(1, 1, 1, 1)
  UI.SetColor(track, "PARCHMENT_EDGE", 0.18)
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)
  slider:SetMinMaxValues(0, 0)
  slider:SetValue(0)
  slider:Hide()
  slider:SetScript("OnEnter", function() UI.SetColor(thumb, "PRIMARY_BRIGHT", 1) end)
  slider:SetScript("OnLeave", function() UI.SetColor(thumb, "PRIMARY", 0.85) end)
  slider:SetScript("OnValueChanged", function(_, v)
    local o = math.floor(v + 0.5)
    if o ~= list.offset then
      list.offset = o
      list:Render()
    end
  end)
  list.slider = slider

  local function ScrollListBy(delta)
    local max = list:MaxOffset()
    if max <= 0 then return end
    slider:SetValue(ns.Clamp(list.offset - delta * 3, 0, max))
  end

  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta) ScrollListBy(delta) end)
  slider:EnableMouseWheel(true)
  slider:SetScript("OnMouseWheel", function(_, delta) ScrollListBy(delta) end)
  list:SetScript("OnSizeChanged", function(self) self:Layout() end)

  function list:VisibleRows()
    return math.max(1, math.floor((self:GetHeight() - LIST_TOP - 4) / ROW_H))
  end

  function list:MaxOffset()
    return math.max(0, #self.data - self:VisibleRows())
  end

  function list:SyncScroll()
    local total = #self.data
    local max = self:MaxOffset()
    slider:SetMinMaxValues(0, max)
    slider:SetShown(max > 0)
    if max > 0 and total > 0 then
      local trackH = slider:GetHeight()
      if not trackH or trackH <= 0 then trackH = math.max(0, (self:GetHeight() or 0) - LIST_TOP - 6) end
      if trackH > 0 then
        thumb:SetHeight(ns.Clamp(math.floor(trackH * (self:VisibleRows() / total) + 0.5), 24, trackH))
      end
    end
    if self.offset > max then self.offset = max end
    slider:SetValue(self.offset)
  end

  function list:Layout()
    local n = self:VisibleRows()
    for i = #self.rows + 1, n do self.rows[i] = CreateRow(self, i) end
    for i = n + 1, #self.rows do self.rows[i]:Hide() end
    self:SyncScroll()
    self:Render()
  end

  function list:SetData(data)
    self.data = data
    self:Layout()
  end

  function list:Render()
    local n = self:VisibleRows()
    self.empty:SetShown(#self.data == 0)
    for i = 1, math.min(n, #self.rows) do
      local row = self.rows[i]
      local rec = self.data[i + self.offset]
      row.rec = rec
      if rec then
        local cc = ns.ClassColor(rec.class)
        row.classBar:SetVertexColor(cc[1], cc[2], cc[3], rec.class and 1 or 0.25)
        UI.SetRankIcon(row.icon, rec.rank, rec.pinned)
        local name = ns.DisplayName(rec)
        if rec.synthetic then name = L["[TEST]"] .. " " .. name end
        if rec.pinned and row.icon:IsShown() and ns.Rankings:Index(rec.rank) >= ns.Rankings:Index("RIVAL") then
          name = name .. " *"
        end
        row.name:SetText(name)
        UI.SetColor(row.name, rec.muted and "INK_MUTED" or "INK")
        row.class:SetText(ns.ClassName(rec.class) or "?")
        row.level:SetText((rec.level and rec.level > 0) and rec.level or "?")
        row.rank:SetText(ns.Rankings:Label(rec.rank):upper())
        UI.SetColor(row.rank, Theme:GetRankColor(rec.rank))
        row.sel:SetShown(rec.key == self.selected)
        row:Show()
      else
        row:Hide()
      end
    end
  end

  function list:SetSelected(key)
    self.selected = key
    self:Render()
  end

  function list:SetSort(sortKey, sortDir)
    self.activeSort = sortKey
    self.activeSortDir = sortDir or "ASC"
    for _, b in ipairs(self.headers or {}) do
      ApplyHeaderVisual(b, b.sortKey == sortKey, self.activeSortDir, b.hovered)
    end
  end

  return list
end
