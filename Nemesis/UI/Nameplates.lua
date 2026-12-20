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
  m:SetFrameStrata(plate:GetFrameStrata())
  m:SetFrameLevel(plate:GetFrameLevel() + 20)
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
  if name and name.IsShown and name:IsShown() then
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

local function Apply(m, rec)
  local c = Theme:GetRankColor(rec.rank)
  UI.SetRankIcon(m.icon, rec.rank, rec.pinned)
  if not m.icon:IsShown() then
    m.icon:SetTexture(Theme:GetTexture("SWORDS"))
    m.icon:SetTexCoord(0, 0.5, 0, 0.5)
    m.icon:Show()
  end
  m.label:SetText(ns.Rankings:Label(rec.rank):upper())
  m.label:SetTextColor(WorldColor(c))
  -- Size to icon + label so the pair is centered over the name.
  m:SetWidth(16 + 3 + m.label:GetStringWidth())
  local high = ns.Rankings:AtLeast(rec.rank, "NEMESIS")
  m.glow:SetShown(high)
  m.glow:SetVertexColor(c[1], c[2], c[3], 0.35)
end

function NP:Mark(unit, rec)
  local plate = PlateFor(unit)
  if not plate then return end
  if not ns.settings.nameplateMarkers or rec.muted then
    self:Unmark(unit)
    return
  end
  local ok = pcall(function()
    local m = plate.ArsenalNemesisMarker or CreateMarker(plate)
    plate.ArsenalNemesisMarker = m
    Apply(m, rec)
    Anchor(m, plate)
    m:Show()
    active[plate] = rec.key
  end)
  if not ok then active[plate] = nil end
end

function NP:Unmark(unit)
  local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
  if plate and plate.ArsenalNemesisMarker then plate.ArsenalNemesisMarker:Hide() end
  if plate then active[plate] = nil end
end

function NP:RefreshActive()
  for plate, key in pairs(active) do
    local rec = ns.Ledger:Get(key)
    local m = plate.ArsenalNemesisMarker
    if m then
      if rec and ns.settings.nameplateMarkers and not rec.muted then
        Apply(m, rec)
        m:Show()
      else
        m:Hide()
        active[plate] = nil
      end
    end
  end
end

function NP:HideAll()
  for plate in pairs(active) do
    local m = plate.ArsenalNemesisMarker
    if m then m:Hide() end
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
