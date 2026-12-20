-- ArsenalForever/Nemesis - Enemy list
-- Fixed pool of row buttons over a scroll offset (cheap to refresh).

local ADDON, root = ...
local ns = root.Nemesis
local L = ns.L
local UI, Theme = ns.UI, ns.Theme

local ROW_H = 24

local function CreateRow(list, i)
  local r = CreateFrame("Button", nil, list)
  r:SetHeight(ROW_H)
  r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
  r:SetPoint("TOPRIGHT", -16, -4 - (i - 1) * ROW_H)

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
  r.name:SetPoint("LEFT", 28, 0)
  r.name:SetWidth(116)
  r.name:SetWordWrap(false)

  r.class = UI.Text(r, 11, "INK_MUTED")
  r.class:SetPoint("LEFT", r.name, "RIGHT", 4, 0)
  r.class:SetWidth(50)
  r.class:SetWordWrap(false)

  r.level = UI.Text(r, 12, "INK", false, "RIGHT")
  r.level:SetPoint("LEFT", r.class, "RIGHT", 2, 0)
  r.level:SetWidth(26)

  r.rank = UI.Text(r, 10, "INK", false, "RIGHT")
  r.rank:SetPoint("LEFT", r.level, "RIGHT", 6, 0)
  r.rank:SetPoint("RIGHT", -6, 0)
  r.rank:SetWordWrap(false)

  r:SetScript("OnClick", function(self)
    if self.rec and list.onSelect then list.onSelect(self.rec) end
  end)
  return r
end

function UI.EnemyList(parent)
  local list = UI.ParchmentPanel(parent)
  list.rows = {}
  list.data = {}
  list.offset = 0

  list.empty = UI.Text(list, 12, "INK_MUTED", false, "CENTER")
  list.empty:SetPoint("CENTER")
  list.empty:SetWidth(240)
  list.empty:SetText(L["No enemies recorded yet.\nThey will remember you. You will remember them."])

  local slider = CreateFrame("Slider", nil, list)
  slider:SetPoint("TOPRIGHT", -4, -6)
  slider:SetPoint("BOTTOMRIGHT", -4, 6)
  slider:SetWidth(10)
  slider:SetOrientation("VERTICAL")
  slider:SetThumbTexture("Interface\\Buttons\\WHITE8x8")
  local thumb = slider:GetThumbTexture()
  thumb:SetSize(8, 24)
  UI.SetColor(thumb, "PRIMARY", 0.9)
  local track = slider:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(0, 0, 0, 0.15)
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)
  slider:SetScript("OnValueChanged", function(_, v)
    local o = math.floor(v + 0.5)
    if o ~= list.offset then
      list.offset = o
      list:Render()
    end
  end)
  list.slider = slider

  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(self, delta)
    slider:SetValue(ns.Clamp(self.offset - delta * 3, 0, self:MaxOffset()))
  end)
  list:SetScript("OnSizeChanged", function(self) self:Layout() end)

  function list:VisibleRows()
    return math.max(1, math.floor((self:GetHeight() - 8) / ROW_H))
  end

  function list:MaxOffset()
    return math.max(0, #self.data - self:VisibleRows())
  end

  function list:Layout()
    local n = self:VisibleRows()
    for i = #self.rows + 1, n do self.rows[i] = CreateRow(self, i) end
    for i = n + 1, #self.rows do self.rows[i]:Hide() end
    self:Render()
  end

  function list:SetData(data)
    self.data = data
    local max = self:MaxOffset()
    slider:SetMinMaxValues(0, max)
    slider:SetShown(max > 0)
    if self.offset > max then self.offset = max end
    slider:SetValue(self.offset)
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

  return list
end
