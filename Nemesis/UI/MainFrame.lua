-- ArsenalForever/Nemesis - Embedded Nemesis Ledger view (mounted in Options.lua)

local ADDON, root = ...
local ns = root.Nemesis
local L = ns.L
local UI, Theme = ns.UI, ns.Theme

local Main = {}
ns.Main = Main

local container
local state = { search = "", sort = "RECENT", sortDir = "DESC", filter = "ALL" }

local function DefaultSortDir(sortKey)
  if sortKey == "NAME" or sortKey == "CLASS" then return "ASC" end
  return "DESC"
end

local SORTS = {
  { value = "RECENT", text = L["Most recent"] },
  { value = "HATE", text = L["Hate"] },
  { value = "DEATHS", text = L["Deaths"] },
  { value = "REVENGE", text = L["Revenge kills"] },
  { value = "SEEN", text = L["Last seen"] },
  { value = "NAME", text = L["Name"] },
  { value = "CLASS", text = L["Class"] },
  { value = "LEVEL", text = L["Level"] },
}

-- Latest thing that happened with this enemy (added, seen, killed you, revenge).
local function LastActivity(rec)
  return math.max(rec.lastSeenAt or 0, rec.lastKilledPlayerAt or 0, rec.lastRevengeAt or 0, rec.firstEncounter or 0)
end

-- Numeric sort keys, highest first. NAME and CLASS sort alphabetically instead.
local SORT_VALUE = {
  RECENT = LastActivity,
  HATE = function(r) return r.hateScore or 0 end,
  DEATHS = function(r) return r.deathsTo or 0 end,
  REVENGE = function(r) return r.revengeKills or 0 end,
  SEEN = function(r) return r.lastSeenAt or 0 end,
  LEVEL = function(r) return r.level or 0 end,
}

local function ClassSortKey(rec)
  local c = ns.ClassName(rec.class)
  return c and c:lower() or nil
end

local derivedCache = {}
local cachedFilterOpts, filterOptsDirty = nil, true
local lastSortKey, lastSortDir, lastFilterKey

local function GetDerived(rec)
  local d = derivedCache[rec]
  if not d then
    local nameLow = ns.DisplayName(rec):lower()
    local notes = rec.notes
    d = {
      nameLow = nameLow,
      hay = (notes and notes ~= "") and (nameLow .. " " .. notes:lower()) or nameLow,
    }
    derivedCache[rec] = d
  end
  return d
end

local function InvalidateDerived()
  wipe(derivedCache)
  filterOptsDirty = true
  cachedFilterOpts = nil
end

local function FilterOptions()
  if cachedFilterOpts and not filterOptsDirty then
    return cachedFilterOpts
  end
  local opts = {
    { value = "ALL", text = L["All"] },
    { value = "NEMESIS", text = L["Nemesis+"] },
    { value = "PINNED", text = L["Pinned"] },
    { value = "ZONE", text = L["Seen in this zone"] },
  }
  local classes = {}
  for _, rec in pairs(ns.Ledger:Enemies()) do
    if rec.class then classes[rec.class] = true end
  end
  local sorted = {}
  for cls in pairs(classes) do sorted[#sorted + 1] = cls end
  table.sort(sorted)
  for _, cls in ipairs(sorted) do
    opts[#opts + 1] = { value = "CLASS:" .. cls, text = ns.ClassName(cls) }
  end
  cachedFilterOpts = opts
  filterOptsDirty = false
  return opts
end

local function Passes(rec, zone)
  local q = state.search
  if q ~= "" then
    if not GetDerived(rec).hay:find(q, 1, true) then return false end
  end
  local f = state.filter
  if f == "NEMESIS" then return ns.Rankings:AtLeast(rec.rank, "NEMESIS") end
  if f == "PINNED" then return rec.pinned end
  if f == "ZONE" then return rec.lastSeenZone == zone or rec.lastDeathZone == zone end
  local cls = f:match("^CLASS:(.+)$")
  if cls then return rec.class == cls end
  return true
end

local function Sorted()
  local zone = ns.CurrentZone()
  local value = SORT_VALUE[state.sort]
  local byClass = state.sort == "CLASS"
  local asc = state.sortDir == "ASC"
  local isLevel = state.sort == "LEVEL"
  local isName = state.sort == "NAME"
  local decorated = {}
  for _, rec in pairs(ns.Ledger:Enemies()) do
    if Passes(rec, zone) then
      decorated[#decorated + 1] = {
        rec = rec,
        pinned = rec.pinned and true or false,
        val = value and value(rec) or nil,
        cls = byClass and ClassSortKey(rec) or nil,
        hate = rec.hateScore or 0,
        nameLow = GetDerived(rec).nameLow,
        key = rec.key,
      }
    end
  end
  table.sort(decorated, function(a, b)
    if a.pinned ~= b.pinned then return a.pinned end
    if value then
      if a.val ~= b.val then
        if isLevel then
          if a.val <= 0 then return false end
          if b.val <= 0 then return true end
        end
        if asc then return a.val < b.val else return a.val > b.val end
      end
      if a.hate ~= b.hate then return a.hate > b.hate end
    elseif byClass then
      if a.cls ~= b.cls then
        if not a.cls then return false end
        if not b.cls then return true end
        if asc then return a.cls < b.cls else return a.cls > b.cls end
      end
      if a.hate ~= b.hate then return a.hate > b.hate end
    end
    if a.nameLow ~= b.nameLow then
      if isName and not asc then return a.nameLow > b.nameLow end
      return a.nameLow < b.nameLow
    end
    return a.key < b.key
  end)
  local out = {}
  for i = 1, #decorated do out[i] = decorated[i].rec end
  return out
end

function Main:Mount(parent)
  if container then return end
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetAllPoints(parent)
  container = holder

  -- Toolbar (on the dark window body; leaves ~175px clear on the right for sleek mode toggles)
  local searchLabel = UI.Text(holder, 12, "LIGHT_TEXT")
  searchLabel:SetPoint("TOPLEFT", 8, -10)
  searchLabel:SetText(L["Search:"])
  local search = UI.EditBox(holder, 146, 22, 40)
  search:SetPoint("LEFT", searchLabel, "RIGHT", 6, 0)
  search:SetScript("OnTextChanged", function(self)
    state.search = ns.Trim(self:GetText()):lower()
    ns:Throttle("main-refresh", 0.2, function() Main:Refresh() end)
  end)
  search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

  local sortLabel = UI.Text(holder, 12, "LIGHT_TEXT")
  sortLabel:SetPoint("LEFT", search, "RIGHT", 10, 0)
  sortLabel:SetText(L["Sort:"])
  local sort = UI.Choice(holder, 110, SORTS, function() return state.sort end, function(v)
    state.sort = v
    state.sortDir = DefaultSortDir(v)
    Main:Refresh()
  end)
  sort:SetPoint("LEFT", sortLabel, "RIGHT", 5, 0)
  holder.sortButton = sort

  local filterLabel = UI.Text(holder, 12, "LIGHT_TEXT")
  filterLabel:SetPoint("LEFT", sort, "RIGHT", 10, 0)
  filterLabel:SetText(L["Show:"])
  local filter = UI.Choice(holder, 126, FilterOptions, function() return state.filter end, function(v)
    state.filter = v
    Main:Refresh()
  end)
  filter:SetPoint("LEFT", filterLabel, "RIGHT", 5, 0)
  holder.filterButton = filter

  -- Footer: dark section with totals and actions
  local footerBand = UI.Section(holder)
  footerBand:SetPoint("BOTTOMLEFT", 0, 0)
  footerBand:SetPoint("BOTTOMRIGHT", 0, 0)
  footerBand:SetHeight(36)

  local footer = UI.Text(footerBand, 12, "LIGHT_TEXT")
  footer:SetPoint("LEFT", 12, 0)
  holder.footer = footer

  local addBtn = UI.Button(footerBand, L["Add Target"], 96, 22, function() ns.Commands:AddTarget() end)
  addBtn:SetPoint("RIGHT", -8, 0)
  addBtn.tooltip = L["Add your current target (an enemy-faction player) to the ledger."]

  -- Body: two parchment pages, list and details
  local list = UI.EnemyList(holder)
  list:SetPoint("TOPLEFT", 0, -38)
  list:SetPoint("BOTTOMLEFT", footerBand, "TOPLEFT", 0, 6)
  list:SetWidth(356)
  list.onSelect = function(rec) Main:Select(rec.key) end
  list.onSort = function(sortKey)
    if state.sort == sortKey then
      state.sortDir = (state.sortDir == "ASC") and "DESC" or "ASC"
    else
      state.sort = sortKey
      state.sortDir = DefaultSortDir(sortKey)
    end
    Main:Refresh()
  end
  holder.list = list

  local details = UI.EnemyDetails(holder)
  details:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
  details:SetPoint("BOTTOMRIGHT", footerBand, "TOPRIGHT", 0, 6)
  holder.details = details

  holder:SetScript("OnShow", function() Main:Refresh() end)
end

function Main:Select(key)
  self.selected = key
  if container then
    container.list:SetSelected(key)
    container.details:SetRecord(ns.Ledger:Get(key))
  end
end

function Main:Refresh()
  if not container or not container:IsVisible() or not ns.char then return end
  local data = Sorted()
  if self.selected and not ns.Ledger:Get(self.selected) then self.selected = nil end
  if not self.selected and data[1] then self.selected = data[1].key end
  container.list:SetData(data)
  container.list:SetSelected(self.selected)
  container.list:SetSort(state.sort, state.sortDir)
  container.details:SetRecord(ns.Ledger:Get(self.selected))
  if lastSortKey ~= state.sort or lastSortDir ~= state.sortDir then
    lastSortKey, lastSortDir = state.sort, state.sortDir
    container.sortButton:Refresh(false)
  end
  if lastFilterKey ~= state.filter or filterOptsDirty then
    local needRebuild = filterOptsDirty
    lastFilterKey = state.filter
    container.filterButton:Refresh(needRebuild)
  end

  local t = ns.Ledger:Totals()
  container.footer:SetText(string.format(L["Killed you: %d     Revenge kills: %d     Enemies: %d"],
    t.deaths, t.revenge, t.enemies))
end

function Main:Show(key)
  if not ns.char then return end
  if key then self.selected = key end
  local wasVisible = container and container:IsVisible()
  if root.Options then root.Options:Show("nemesis") end
  if wasVisible and key then
    self:Select(key)
  elseif wasVisible then
    self:Refresh()
  end
end

function Main:Hide()
  if root.Options and root.Options:IsShowing("nemesis") then root.Options:Hide() end
end

function Main:Toggle()
  if not ns.char then return end
  if root.Options then root.Options:Toggle("nemesis") end
end

ns:Listen("LEDGER_CHANGED", function()
  InvalidateDerived()
  if container and container:IsVisible() then
    ns:Throttle("main-refresh", ns.Const.UI_REFRESH_THROTTLE, function() Main:Refresh() end)
  end
end)
ns:Listen("SETTINGS_CHANGED", function()
  if container and container:IsVisible() then Main:Refresh() end
end)
