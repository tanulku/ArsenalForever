-- ArsenalForever - Unified minimap button and AddOn compartment entry
-- Left-click: Settings | Shift+Left-click: Unlock/lock indicator
-- Right-click: Nemesis Ledger | Shift+Right-click: Add target to Nemesis Ledger

local ADDON, ns = ...

local MM = {}
ns.Minimap = MM

local ICON = "Interface\\AddOns\\ArsenalForever\\Media\\minimap"

local button

local function UpdatePosition()
  local angle = math.rad(ns.db.minimapAngle or 225)
  local radius = (Minimap:GetWidth() / 2) + 6
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function NemesisActive()
  return ns.db and ns.db.nemesisEnabled ~= false and ns.Nemesis and ns.Nemesis.char
end

local function ShowTooltip(owner, anchor)
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
  GameTooltip:AddLine("Arsenal Forever", 0.91, 0.77, 0.36)
  if NemesisActive() and ns.Nemesis.Ledger then
    local t = ns.Nemesis.Ledger:Totals()
    if t.enemies > 0 then
      if t.top then
        local c = ns.Nemesis.Theme:GetRankColor(t.top.rank)
        GameTooltip:AddDoubleLine("Top rival:", string.format("%s  %d  %s",
          ns.Nemesis.DisplayName(t.top), t.top.hateScore, ns.Nemesis.Rankings:Label(t.top.rank)),
          0.8, 0.8, 0.8, c[1], c[2], c[3])
      end
      GameTooltip:AddDoubleLine("Recorded enemies:", t.enemies, 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddDoubleLine("Killed you / Revenge:", t.deaths .. " / " .. t.revenge, 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddLine(" ")
    end
  end
  GameTooltip:AddLine("Left-click: settings", 0.8, 0.8, 0.8)
  GameTooltip:AddLine(ns:IsUnlocked() and "Shift+Left-click: lock the indicator"
    or "Shift+Left-click: unlock the indicator", 0.8, 0.8, 0.8)
  GameTooltip:AddLine("Right-click: Nemesis Ledger", 0.8, 0.8, 0.8)
  GameTooltip:AddLine("Shift+Right-click: add target to Nemesis", 0.8, 0.8, 0.8)
  GameTooltip:AddLine("Drag: move this button", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

local function HandleClick(self, btn)
  local shift = IsShiftKeyDown and IsShiftKeyDown()
  if btn == "RightButton" then
    if not (ns.db and ns.db.nemesisEnabled ~= false) then
      ns.Print("Nemesis tracking is disabled. Enable it in /af > Nemesis > Settings.")
      return
    end
    if not (ns.Nemesis and ns.Nemesis.char) then return end
    if shift then
      ns.Nemesis.Commands:AddTarget(false)
    else
      ns.Nemesis.Main:Toggle()
    end
  else
    if shift then
      ns:ToggleUnlocked()
      ShowTooltip(self)
    else
      ns:OpenSettings()
    end
  end
end

local function DragOnUpdate()
  local mx, my = Minimap:GetCenter()
  local s = Minimap:GetEffectiveScale()
  if not (mx and my and s and s > 0) then return end
  local cx, cy = GetCursorPosition()
  ns.db.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx))
  UpdatePosition()
end

local function Build()
  button = CreateFrame("Button", "ArsenalForeverMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local bg = button:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetSize(24, 24)
  bg:SetPoint("CENTER", 0, 1)
  bg:SetVertexColor(0.08, 0.06, 0.06, 1)

  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ICON, "CLAMP", "CLAMP", "TRILINEAR")
  icon:SetSize(22, 22)
  icon:SetPoint("CENTER", 0, 1)

  -- At 50px the ring's centre lines up with the button's centre (LibDBIcon layout).
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(50, 50)
  border:SetPoint("TOPLEFT")
  border:SetVertexColor(0.91, 0.77, 0.36, 1)

  button:SetScript("OnClick", HandleClick)
  button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", DragOnUpdate) end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  button:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
  button:SetScript("OnEnter", function(self) ShowTooltip(self) end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function MM:Init()
  if not button then Build() end
  UpdatePosition()
  button:SetShown(ns.db.minimapButton)
end

function ArsenalForever_OnCompartmentClick(_, btn)
  HandleClick((button and button:IsShown()) and button or Minimap, btn)
end

function ArsenalForever_OnCompartmentEnter(_, menuButton)
  ShowTooltip(menuButton, "ANCHOR_LEFT")
end

function ArsenalForever_OnCompartmentLeave()
  GameTooltip:Hide()
end
