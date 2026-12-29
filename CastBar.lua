-- ArsenalForever - Cast bar
-- A small bar under your character's feet while you cast or channel: it fills during a cast (Sniper Shot,
-- Aimed Shot) and empties during a channel. Instant abilities have no cast time and show nothing.
-- It shows the spell's name and the time left.

local _, ns = ...

local issecret = issecretvalue or function() return false end

local MEDIA = "Interface\\AddOns\\ArsenalForever\\Media\\"
local FONT = MEDIA .. "fonts\\ExpresswayFree.ttf"
local BAR_FILL, BAR_BACK = MEDIA .. "bar-plain.tga", MEDIA .. "bar-back.tga"
-- Cast and channel gradients (dark to bright), and the shell colours.
local CAST_GRAD = { lo = { 0.082, 0.000, 0.392 }, hi = { 0.475, 0.463, 0.812 } }
local CHANNEL_GRAD = CAST_GRAD
local SHELL_BG, SHELL_BORDER = { 0.055, 0.039, 0.008, 1 }, { 0, 0, 0, 1 }
local BORDER = 2

local holder = CreateFrame("Frame", "ArsenalForeverCastBar", UIParent, "BackdropTemplate")
holder:SetSize(152, 9)
holder:SetClampedToScreen(true)
holder:SetMovable(true)
holder:EnableMouse(false)
holder:RegisterForDrag("LeftButton")
holder:Hide()

-- Below the centre of the screen, under your character's feet (the camera keeps your character
-- there); how far depends on the camera zoom, so it can be dragged while unlocked (/af unlock).
local CAST_Y = -170

-- Saved by its centre in UIParent units, so the size setting doesn't move it.
local function Position()
  local s = holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
  local p = ns.db and ns.db.castPos
  holder:ClearAllPoints()
  if p then
    holder:SetPoint("CENTER", UIParent, "BOTTOMLEFT", p[1] / s, p[2] / s)
  else
    holder:SetPoint("CENTER", UIParent, "CENTER", 0, CAST_Y / s)
  end
end

local unlocked, moving

-- Catches the mouse only while unlocked, or while Shift is held over a visible bar (Shift + drag
-- moves it mid-cast), so it never blocks clicks on the ground under your feet.
local function UpdateMouse()
  holder:EnableMouse(unlocked or moving or (IsShiftKeyDown() and holder:IsVisible()) or false)
end

holder:SetScript("OnDragStart", function(self)
  if not (unlocked or IsShiftKeyDown()) then return end
  moving = true
  self:StartMoving()
end)
holder:SetScript("OnDragStop", function(self)
  if not moving then return end
  moving = false
  self:StopMovingOrSizing()
  local x, y = self:GetCenter()
  local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
  ns.db.castPos = { ns.SnapX(x * s), y * s }
  Position()
  UpdateMouse()
end)

local shift = CreateFrame("Frame")
shift:SetScript("OnEvent", function()
  if not unlocked and not moving and not holder:IsVisible() then return end
  UpdateMouse()
end)

-- A cast that ends mid-drag hides the bar; keep where it was dropped.
holder:SetScript("OnHide", function(self)
  if moving then self:GetScript("OnDragStop")(self) end
  UpdateMouse()
  if not unlocked then shift:UnregisterAllEvents() end
end)
holder:SetScript("OnShow", function()
  UpdateMouse()
  if eventsOn then pcall(shift.RegisterEvent, shift, "MODIFIER_STATE_CHANGED") end
end)

-- The blue box shown while unlocked.
local drag = CreateFrame("Frame", nil, holder, "BackdropTemplate")
drag:SetAllPoints(holder)
drag:SetFrameLevel(holder:GetFrameLevel() + 10)
drag:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
drag:SetBackdropColor(0.1, 0.4, 0.8, 0.35)
drag:SetBackdropBorderColor(0.4, 0.7, 1, 0.9)
drag.label = drag:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
drag.label:SetPoint("TOP", drag, "BOTTOM", 0, -2)
drag.label:SetText("Arsenal Forever cast bar: drag me")
drag:Hide()

local bar
local startT, endT, channel
local timerAt = 0

-- Colour objects per gradient, made once (Paint runs on every cast event).
local gradients = {}
local function Gradient(g)
  local c = gradients[g]
  if not c then
    c = { CreateColor(unpack(g.lo)), CreateColor(unpack(g.hi)) }
    gradients[g] = c
  end
  return c
end

local function Paint()
  local c = Gradient(channel and CHANNEL_GRAD or CAST_GRAD)
  bar:GetStatusBarTexture():SetGradient("HORIZONTAL", c[1], c[2])
end

-- The frame grows by the border around a fill of a fixed size.
local function Inset()
  local t, w, h = BORDER, 200, 16
  holder:SetSize(w + 2 * t, h + 2 * t)
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", t, -t)
  bar:SetPoint("BOTTOMRIGHT", -t, t)
end

-- Made on the first ApplySettings (PLAYER_LOGIN).
local function Build()
  holder:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = BORDER })
  holder:SetBackdropColor(unpack(SHELL_BG))
  holder:SetBackdropBorderColor(unpack(SHELL_BORDER))
  bar = CreateFrame("StatusBar", nil, holder)
  bar:SetStatusBarTexture(BAR_FILL)
  bar:SetMinMaxValues(0, 1)
  local back = bar:CreateTexture(nil, "BACKGROUND")
  back:SetTexture(BAR_BACK)
  back:SetAllPoints(bar)
  local overlay = CreateFrame("Frame", nil, holder)
  overlay:SetAllPoints(bar)
  overlay:SetFrameLevel(bar:GetFrameLevel() + 3)
  holder.time = overlay:CreateFontString(nil, "OVERLAY")
  holder.time:SetFont(FONT, 10, "OUTLINE")
  if not holder.time:GetFont() then holder.time:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE") end
  holder.time:SetPoint("RIGHT", -4, 0)
  holder.spell = overlay:CreateFontString(nil, "OVERLAY")
  holder.spell:SetFont(FONT, 10, "OUTLINE")
  if not holder.spell:GetFont() then holder.spell:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE") end
  holder.spell:SetPoint("LEFT", 4, 0)
  holder.spell:SetPoint("RIGHT", holder.time, "LEFT", -4, 0)
  holder.spell:SetWordWrap(false)
  Inset()
end

-- Your current cast or channel; while unlocked a half-full sample to drag, else hidden.
local function Read()
  local name, _, _, startMS, endMS = UnitCastingInfo("player")
  local hasName = name ~= nil and (issecret(name) or name ~= "")
  channel = false
  if not hasName then
    name, _, _, startMS, endMS = UnitChannelInfo("player")
    hasName = name ~= nil and (issecret(name) or name ~= "")
    channel = hasName
  end
  if not bar or not ns.db or not ns.db.castbar or not hasName
    or startMS == nil or endMS == nil or issecret(startMS) or issecret(endMS) then
    startT = nil
    if unlocked and bar and ns.db and ns.db.castbar then
      channel = false
      if holder.spell then holder.spell:SetText("Cast bar") end
      if holder.time then holder.time:SetText("") end
      bar:SetValue(0.5)
      Paint()
      holder:Show()
    else
      holder:Hide()
    end
    return
  end
  startT, endT = startMS / 1000, endMS / 1000
  timerAt = 0
  if holder.spell then holder.spell:SetText(issecret(name) and "" or name) end
  Paint()
  holder:Show()
end

holder:SetScript("OnUpdate", function(self)
  if not startT then return end
  local now = GetTime()
  local p = (now - startT) / math.max(0.001, endT - startT)
  if p >= 1 then
    if unlocked then Read() else self:Hide() end
    return
  end
  bar:SetValue(channel and 1 - p or p)
  -- The timer shows one decimal, so it only needs redrawing 10 times a second.
  if self.time and now >= timerAt then
    timerAt = now + 0.1
    self.time:SetFormattedText("%.1f", math.max(0, endT - now))
  end
end)

local CAST_EVENTS = {
  "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
  "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
  "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_CHANNEL_UPDATE",
}
local events = CreateFrame("Frame")
events:SetScript("OnEvent", Read)

local eventsOn = false
local function SyncEvents(on)
  on = on and true or false
  if on == eventsOn then return end
  eventsOn = on
  events:UnregisterAllEvents()
  shift:UnregisterAllEvents()
  if not on then return end
  for _, ev in ipairs(CAST_EVENTS) do
    pcall(events.RegisterUnitEvent, events, ev, "player")
  end
  if unlocked or holder:IsShown() then
    pcall(shift.RegisterEvent, shift, "MODIFIER_STATE_CHANGED")
  end
end

ns.CastBar = {}
function ns.CastBar:ApplySettings()
  if not bar then Build() end
  SyncEvents(ns.db and ns.db.castbar)
  holder:SetScale(ns.db.scale)
  Inset()
  Position()
  Read()
end

function ns.CastBar:SetUnlocked(on)
  unlocked = on
  if on then
    pcall(shift.RegisterEvent, shift, "MODIFIER_STATE_CHANGED")
  elseif not holder:IsShown() then
    shift:UnregisterAllEvents()
  end
  UpdateMouse()
  drag:SetShown(on)
  Read()
end

function ns.CastBar:ResetPosition()
  ns.db.castPos = nil
  Position()
end
