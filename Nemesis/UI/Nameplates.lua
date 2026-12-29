-- ArsenalForever/Nemesis - Nameplate markers
-- Adds a tiny rank marker above a known enemy's nameplate. Does not replace or
-- restyle the nameplate, so it coexists with nameplate addons. Forbidden
-- plates (protected by the game, e.g. in instances) are skipped. The marker
-- is not mouse-enabled so it can never steal clicks from the plate.

local ADDON, root = ...
local ns = root.Nemesis
local UI, Theme = ns.UI, ns.Theme

local NP = {}
ns.Nameplates = NP

local active = {} -- plate -> record key

local function PlateFor(unit)
  local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
  if not plate or (plate.IsForbidden and plate:IsForbidden()) then return nil end
  return plate
end

local function CreateMarker(plate)
  local m = CreateFrame("Frame", nil, plate)
  m:SetSize(16, 16)
  local strata = plate.GetFrameStrata and ns.Safe(plate:GetFrameStrata())
  if strata then m:SetFrameStrata(strata) end
  local level = plate.GetFrameLevel and ns.Safe(plate:GetFrameLevel())
  if type(level) == "number" then m:SetFrameLevel(level + 20) end
  m:EnableMouse(false)

  m.glow = m:CreateTexture(nil, "BACKGROUND")
  m.glow:SetTexture("Interface\\Buttons\\WHITE8x8")
  m.glow:SetBlendMode("ADD")

  m.icon = m:CreateTexture(nil, "OVERLAY")
  m.icon:SetSize(16, 16)
  m.icon:SetPoint("LEFT")
  m.glow:SetPoint("TOPLEFT", m.icon, -3, 3)
  m.glow:SetPoint("BOTTOMRIGHT", m.icon, 3, -3)

  m.label = m:CreateFontString(nil, "OVERLAY")
  m.label:SetFontObject(UI.Font(10, false, "OUTLINE"))
  m.label:SetPoint("LEFT", m.icon, "RIGHT", 3, 0)
  return m
end

-- Sits just above the player's name on Blizzard plates; falls back to the
-- plate's top edge when another addon replaces the default unit frame.
local function Anchor(m, plate)
  m:ClearAllPoints()
  local name = plate.UnitFrame and plate.UnitFrame.name
  local nameShown = name and name.IsShown and ns.Safe(name:IsShown())
  if nameShown then
    m:SetPoint("BOTTOM", name, "TOP", 0, 2)
  else
    m:SetPoint("BOTTOM", plate, "TOP", 0, 2)
  end
end

-- Rank colors are tuned for parchment; lighten them for the 3D world.
local function WorldColor(c)
  local k = 0.45
  return c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k
end

local measureFS
local labelWidths = {}

-- Measure rank labels off the nameplate so Blizzard's secret nameplate geometry
-- cannot taint arithmetic on GetStringWidth().
local function MeasureLabelWidth(text, fallbackFS)
  local cached = labelWidths[text]
  if cached then return cached end

  if not measureFS and UIParent and UIParent.CreateFontString then
    measureFS = UIParent:CreateFontString(nil, "OVERLAY")
    measureFS:SetFontObject(UI.Font(10, false, "OUTLINE"))
    measureFS:Hide()
  end

  if measureFS then
    measureFS:SetText(text)
    local w = ns.Safe(measureFS:GetStringWidth())
    if type(w) == "number" and w > 0 then
      labelWidths[text] = w
      return w
    end
  end

  if fallbackFS and fallbackFS.GetStringWidth then
    local w = ns.Safe(fallbackFS:GetStringWidth())
    if type(w) == "number" and w > 0 then
      labelWidths[text] = w
      return w
    end
  end

  return #text * 7
end

local function Apply(m, rec)
  local pinned = rec.pinned and true or false
  if m._nkRank == rec.rank and m._nkPinned == pinned then return end
  m._nkRank = rec.rank
  m._nkPinned = pinned
  local c = Theme:GetRankColor(rec.rank)
  UI.SetRankIcon(m.icon, rec.rank, rec.pinned)
  local iconShown = m.icon:IsShown()
  if ns.IsSecret(iconShown) then
    iconShown = rec.pinned or ns.Rankings:AtLeast(rec.rank, "RIVAL")
  end
  if not iconShown then
    m.icon:SetTexture(Theme:GetTexture("SWORDS"))
    m.icon:SetTexCoord(0, 0.5, 0, 0.5)
    m.icon:Show()
  end
  local text = ns.Rankings:Label(rec.rank):upper()
  m.label:SetText(text)
  m.label:SetTextColor(WorldColor(c))
  -- Size to icon + label so the pair is centered over the name.
  m:SetWidth(16 + 3 + MeasureLabelWidth(text, m.label))
  local high = ns.Rankings:AtLeast(rec.rank, "NEMESIS")
  m.glow:SetShown(high)
  m.glow:SetVertexColor(c[1], c[2], c[3], 0.35)
end

local function ApplyMark(plate, rec)
  local m = plate.ArsenalNemesisMarker or CreateMarker(plate)
  plate.ArsenalNemesisMarker = m
  Apply(m, rec)
  Anchor(m, plate)
  m:Show()
  active[plate] = rec.key
end

function NP:Mark(unit, rec)
  if not ns:IsEnabled() then return end
  local plate = PlateFor(unit)
  if not plate then return end
  if not ns.settings.nameplateMarkers or rec.muted then
    self:Unmark(unit)
    return
  end
  if not pcall(ApplyMark, plate, rec) then active[plate] = nil end
end

function NP:Unmark(unit)
  local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
  if not plate then return end
  if not (plate.IsForbidden and plate:IsForbidden()) then
    local m = plate.ArsenalNemesisMarker
    if m then pcall(m.Hide, m) end
  end
  active[plate] = nil
end

local function RefreshActivePlate(plate, m, rec)
  if rec and ns.settings.nameplateMarkers and not rec.muted then
    Apply(m, rec)
    m:Show()
  else
    m:Hide()
    active[plate] = nil
  end
end

function NP:RefreshActive()
  for plate, key in pairs(active) do
    if plate.IsForbidden and plate:IsForbidden() then
      active[plate] = nil
    else
      local m = plate.ArsenalNemesisMarker
      if not m then
        active[plate] = nil
      else
        local rec = ns.Ledger:Get(key)
        if not pcall(RefreshActivePlate, plate, m, rec) then active[plate] = nil end
      end
    end
  end
end

function NP:HideAll()
  for plate in pairs(active) do
    if not (plate.IsForbidden and plate:IsForbidden()) then
      local m = plate.ArsenalNemesisMarker
      if m then pcall(m.Hide, m) end
    end
  end
  wipe(active)
end

ns:Listen("ENEMY_PLATE", function(unit, rec) NP:Mark(unit, rec) end)
ns:Listen("ENEMY_PLATE_REMOVED", function(unit) NP:Unmark(unit) end)
ns:Listen("LEDGER_CHANGED", function()
  ns:Throttle("plates-refresh", ns.Const.UI_REFRESH_THROTTLE, function() NP:RefreshActive() end)
end)
ns:Listen("SETTINGS_CHANGED", function()
  if ns:IsEnabled() and ns.settings.nameplateMarkers then
    ns.Proximity:Rescan()
  else
    NP:HideAll()
  end
end)
ns:Listen("ENABLED_CHANGED", function(on)
  if on and ns.settings.nameplateMarkers then
    ns.Proximity:Rescan()
  else
    NP:HideAll()
  end
end)
