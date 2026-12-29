-- ArsenalForever - Unified settings window (/af, minimap Left-click, Options > AddOns > Arsenal Forever)
-- Sleek dark-stone tab bar: Combat | World | Maps | Items | Nemesis (with top-right Ledger | Settings switch).

local ADDON, ns = ...

local O = {}
ns.Options = O

local SERIF = "Fonts\\MORPHEUS.TTF"
local SANS = "Fonts\\FRIZQT__.TTF"
local WHITE = "Interface\\Buttons\\WHITE8x8"

local C = {
  INK = { 0.14, 0.09, 0.04 },
  INK_MUTED = { 0.36, 0.27, 0.19 },
  PARCHMENT = { 0.90, 0.81, 0.61 },
  PARCHMENT_EDGE = { 0.35, 0.23, 0.09 },
  SECTION = { 0.13, 0.05, 0.05 },
  TAB_BAR = { 0.09, 0.07, 0.07 },
  TAB_ACTIVE = { 0.34, 0.08, 0.08 },
  TAB_HOVER = { 0.20, 0.12, 0.10 },
  TAB_TEXT = { 0.68, 0.61, 0.50 },
  TAB_TEXT_HOVER = { 0.90, 0.84, 0.72 },
  TAB_TEXT_ACTIVE = { 0.96, 0.84, 0.45 },
  RULE = { 0.75, 0.16, 0.13 },
  GOLD = { 0.91, 0.77, 0.36 },
  LIGHT_TITLE = { 0.91, 0.83, 0.63 },
  LIGHT_TEXT = { 0.85, 0.78, 0.63 },
}

local CHROME_LAYOUTS = { "ButtonFrameTemplateNoPortrait", "PortraitFrameTemplateMinimizable" }
local PARCHMENT_ATLASES = { "QuestBG-Parchment", "QuestDetailsBackgrounds", "Professions-Recipe-Background" }

local TAB_DEFS = {
  { label = "Combat", w = 108 },
  { label = "World", w = 96 },
  { label = "Maps", w = 96 },
  { label = "Items", w = 96 },
  { label = "Nemesis", w = 112 },
}

local NEMESIS_TAB = 5

local TAB_KEYS = {
  general = 1,
  combat = 1,
  world = 2,
  maps = 3,
  map = 3,
  worldmap = 3,
  dungeon = 3,
  dungeons = 3,
  gather = 3,
  nodes = 3,
  items = 4,
  extra = 4,
  restock = 4,
  nemesis = NEMESIS_TAB,
  ledger = NEMESIS_TAB,
  nemesissettings = NEMESIS_TAB,
  ["nemesis settings"] = NEMESIS_TAB,
}

local HAS_HUNTER = ns.Hunter and ns.Hunter:IsHunter() or false
if HAS_HUNTER then
  TAB_DEFS[#TAB_DEFS + 1] = { label = "Hunter", w = 108, align = "RIGHT" }
  TAB_KEYS.hunter = #TAB_DEFS
  TAB_KEYS.pet = #TAB_DEFS
end

local frame, selectTab, setNemView
local currentTab = 1
local nemView = "ledger"

---------------------------------------------------------------------------
-- Cached parchment atlas lookup
---------------------------------------------------------------------------
local cachedAtlas
local function FindParchmentAtlas()
  if cachedAtlas ~= nil then return cachedAtlas or nil end
  cachedAtlas = false
  if C_Texture and C_Texture.GetAtlasInfo then
    for _, name in ipairs(PARCHMENT_ATLASES) do
      local ok, info = pcall(C_Texture.GetAtlasInfo, name)
      if ok and info then
        cachedAtlas = name
        break
      end
    end
  end
  return cachedAtlas or nil
end

---------------------------------------------------------------------------
-- Small widget helpers
---------------------------------------------------------------------------
local function Text(parent, size, color, serif, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(serif and SERIF or SANS, size, "")
  fs:SetTextColor(color[1], color[2], color[3])
  fs:SetShadowOffset(0, 0)
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

local function Rule(parent, color, alpha, height)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetColorTexture(color[1], color[2], color[3], alpha or 0.6)
  if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end
  if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
  local h = height or 1
  if PixelUtil and PixelUtil.SetHeight then
    PixelUtil.SetHeight(t, h, h)
  else
    t:SetHeight(h)
  end
  return t
end

local function Window(f)
  local bg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  bg:SetPoint("TOPLEFT", 3, -3)
  bg:SetPoint("BOTTOMRIGHT", -3, 3)
  bg:SetColorTexture(0.07, 0.06, 0.06, 0.97)
  local rock = f:CreateTexture(nil, "BACKGROUND", nil, -7)
  rock:SetAllPoints(bg)
  rock:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
  rock:SetHorizTile(true)
  rock:SetVertTile(true)
  rock:SetVertexColor(0.42, 0.38, 0.38, 0.6)

  local applied = false
  if NineSliceUtil and NineSliceUtil.ApplyLayoutByName then
    local ok, border = pcall(CreateFrame, "Frame", nil, f, "NineSlicePanelTemplate")
    if ok and border then
      border:SetAllPoints()
      border:SetFrameLevel(f:GetFrameLevel() + 20)
      for _, layout in ipairs(CHROME_LAYOUTS) do
        if pcall(NineSliceUtil.ApplyLayoutByName, border, layout) then
          applied = true
          break
        end
      end
      if not applied then border:Hide() end
    end
  end
  if not applied then
    f:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 24,
      insets = { left = 6, right = 6, top = 6, bottom = 6 } })
    f:SetBackdropBorderColor(0.6, 0.58, 0.55, 1)
  end
  f.inset = applied and { top = 26, side = 8, bottom = 8 } or { top = 26, side = 10, bottom = 10 }

  local titleLayer = CreateFrame("Frame", nil, f)
  titleLayer:SetAllPoints()
  titleLayer:SetFrameLevel(f:GetFrameLevel() + 25)
  local title = Text(titleLayer, 12, C.LIGHT_TITLE, false, "CENTER")
  title:SetPoint("TOP", 0, applied and -5 or -9)
  title:SetText("Arsenal Forever")

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetFrameLevel(f:GetFrameLevel() + 30)
  close:SetPoint("TOPRIGHT", applied and 1 or -4, applied and 0 or -4)
  close:SetScript("OnClick", function() f:Hide() end)
end

local function EdgeShade(parent, point, size, vertical, flip, alpha)
  local c = C.PARCHMENT_EDGE
  local t = parent:CreateTexture(nil, "BACKGROUND", nil, 2)
  t:SetTexture(WHITE)
  if vertical then
    t:SetPoint(point .. "LEFT")
    t:SetPoint(point .. "RIGHT")
    t:SetHeight(size)
  else
    t:SetPoint("TOP" .. point)
    t:SetPoint("BOTTOM" .. point)
    t:SetWidth(size)
  end
  local dark, clear = CreateColor(c[1], c[2], c[3], alpha), CreateColor(c[1], c[2], c[3], 0)
  local ok = pcall(t.SetGradient, t, vertical and "VERTICAL" or "HORIZONTAL",
    flip and dark or clear, flip and clear or dark)
  if not ok then t:SetColorTexture(c[1], c[2], c[3], alpha * 0.4) end
end

local function Page(parent)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  f:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f:SetBackdropBorderColor(0.12, 0.09, 0.06, 1)
  local page = CreateFrame("Frame", nil, f)
  page:SetPoint("TOPLEFT", 3, -3)
  page:SetPoint("BOTTOMRIGHT", -3, 3)
  page:SetFrameLevel(math.max(0, f:GetFrameLevel()))
  local base = page:CreateTexture(nil, "BACKGROUND", nil, 0)
  base:SetAllPoints()
  base:SetColorTexture(C.PARCHMENT[1], C.PARCHMENT[2], C.PARCHMENT[3], 1)
  local atlas = FindParchmentAtlas()
  if atlas then
    local art = page:CreateTexture(nil, "BACKGROUND", nil, 1)
    art:SetAllPoints()
    pcall(art.SetAtlas, art, atlas)
  end
  EdgeShade(page, "TOP", 30, true, false, 0.55)
  EdgeShade(page, "BOTTOM", 30, true, true, 0.55)
  EdgeShade(page, "LEFT", 34, false, true, 0.6)
  EdgeShade(page, "RIGHT", 34, false, false, 0.6)
  return f
end

local function Section(parent, bgColor)
  local f = CreateFrame("Frame", nil, parent)
  local bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  bg:SetAllPoints()
  local c = bgColor or C.SECTION
  bg:SetColorTexture(c[1], c[2], c[3], 0.94)
  local top = Rule(f, C.RULE, 0.7)
  top:SetPoint("TOPLEFT")
  top:SetPoint("TOPRIGHT")
  local bottom = f:CreateTexture(nil, "ARTWORK")
  bottom:SetColorTexture(0, 0, 0, 0.8)
  bottom:SetPoint("BOTTOMLEFT")
  bottom:SetPoint("BOTTOMRIGHT")
  bottom:SetHeight(1)
  return f
end

local function Heading(parent, text, x, y, width)
  local h = Text(parent, 15, C.INK, true)
  h:SetPoint("TOPLEFT", x, y)
  h:SetText(text)
  local r = Rule(parent, C.RULE, 0.55, 2)
  if PixelUtil and PixelUtil.SetPoint then
    PixelUtil.SetPoint(r, "TOPLEFT", h, "BOTTOMLEFT", 0, -3)
    PixelUtil.SetWidth(r, width)
  else
    r:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -3)
    r:SetWidth(width)
  end
  return h
end

local function Button(parent, text, w, onClick, h)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, h or 22)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

local function SleekTab(parent, label, w, onClick, showSep)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 30)
  b.active = false

  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.bg:SetColorTexture(C.TAB_ACTIVE[1], C.TAB_ACTIVE[2], C.TAB_ACTIVE[3], 0.95)
  b.bg:Hide()

  b.topLine = b:CreateTexture(nil, "BORDER")
  b.topLine:SetHeight(1)
  b.topLine:SetPoint("TOPLEFT")
  b.topLine:SetPoint("TOPRIGHT")
  b.topLine:SetColorTexture(C.GOLD[1], C.GOLD[2], C.GOLD[3], 0.4)
  b.topLine:Hide()

  b.bar = b:CreateTexture(nil, "OVERLAY")
  b.bar:SetHeight(2)
  b.bar:SetPoint("BOTTOMLEFT")
  b.bar:SetPoint("BOTTOMRIGHT")
  b.bar:SetColorTexture(C.GOLD[1], C.GOLD[2], C.GOLD[3], 1)
  b.bar:Hide()

  if showSep then
    local sep = b:CreateTexture(nil, "ARTWORK")
    sep:SetWidth(1)
    sep:SetPoint("TOPLEFT", 0, -6)
    sep:SetPoint("BOTTOMLEFT", 0, 6)
    sep:SetColorTexture(1, 1, 1, 0.08)
  end

  b.label = Text(b, 12, C.TAB_TEXT, false, "CENTER")
  b.label:SetPoint("CENTER", 0, 0)
  b.label:SetText(label)

  function b:SetText(t) self.label:SetText(t) end
  function b:SetActive(on)
    self.active = on and true or false
    self.bg:SetShown(self.active)
    self.topLine:SetShown(self.active)
    self.bar:SetShown(self.active)
    if self.active then
      self.bg:SetColorTexture(C.TAB_ACTIVE[1], C.TAB_ACTIVE[2], C.TAB_ACTIVE[3], 0.95)
      self.label:SetTextColor(C.TAB_TEXT_ACTIVE[1], C.TAB_TEXT_ACTIVE[2], C.TAB_TEXT_ACTIVE[3])
    else
      self.label:SetTextColor(C.TAB_TEXT[1], C.TAB_TEXT[2], C.TAB_TEXT[3])
    end
  end

  b:SetScript("OnEnter", function(self)
    if not self.active then
      self.bg:SetColorTexture(C.TAB_HOVER[1], C.TAB_HOVER[2], C.TAB_HOVER[3], 0.65)
      self.bg:Show()
      self.label:SetTextColor(C.TAB_TEXT_HOVER[1], C.TAB_TEXT_HOVER[2], C.TAB_TEXT_HOVER[3])
    end
  end)
  b:SetScript("OnLeave", function(self)
    if not self.active then
      self.bg:Hide()
      self.label:SetTextColor(C.TAB_TEXT[1], C.TAB_TEXT[2], C.TAB_TEXT[3])
    end
  end)
  b:SetScript("OnClick", onClick)
  return b
end

local function AttachTooltip(widget, tip)
  if not tip then return end
  widget:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(tip, 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local SCOPE_BY_KEY = {
  scale = "scale",
  friendly = "combat", combatOnly = "combat", colors = "combat", glow = "combat",
  showYd = "combat", castbar = "combat", attach = "combat", plateY = "combat",
  icon = "combat", killAlert = "combat", killSound = "combat", enemyImmune = "combat",
  execPlayers = "combat", execNPCs = "combat", execThreshold = "combat",
  execOffsetY = "combat", execLockNameplates = "combat",
  world = "world", worldSound = "world", worldPingAgain = "world",
  trackSwap = "world", trackSwapInterval = "world",
  mountSwap = "world", mountSwapTarget = "world",
  aggroGlow = "world", aggroOpacity = "world", aggroStyle = "world",
  autoSwitchCaves = "maps", gatherShowMining = "maps", gatherShowHerbs = "maps",
  gatherRecordNodes = "maps", gatherSkillFilter = "maps",
  autoSwitchDungeon = "maps", autoOpenDungeon = "maps",
  dungeonShowBosses = "maps", dungeonTrackBossKills = "maps",
  fastLoot = "items", itemLock = "items", restockEnabled = "items",
  restockBestAmmo = "items", torchHelper = "items", torchNightOnly = "items",
  nemesisEnabled = "nemesis",
  hunterGrowlOffPvP = "hunter", hunterGrowlOffInstance = "hunter",
  hunterGrowlOnWorld = "hunter", hunterBiteClawPvP = "hunter",
  hunterGrowlWarn = "hunter", hunterTrainWarn = "hunter",
  hunterDungeonHelper = "hunter",
  minimapButton = "minimap",
}

local unlockBtn

local function Set(key, value)
  ns.db[key] = value
  ns:ApplySettings(SCOPE_BY_KEY[key])
end

local function Check(parent, label, key, tip)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  cb.label = Text(cb, 12, C.INK)
  cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  cb.label:SetText(label)
  cb:SetScript("OnClick", function(self) Set(key, self:GetChecked() and true or false) end)
  AttachTooltip(cb, tip)
  function cb:Refresh() self:SetChecked(ns.db[key] and true or false) end
  return cb
end

local function LightCheck(parent, label, key, tip)
  local cb = Check(parent, label, key, tip)
  cb.label:SetTextColor(C.LIGHT_TITLE[1], C.LIGHT_TITLE[2], C.LIGHT_TITLE[3])
  return cb
end

local function NemCheck(parent, label, key, tip)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  cb.label = Text(cb, 12, C.INK)
  cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  cb.label:SetText(label)
  cb:SetScript("OnClick", function(self)
    if ns.Nemesis and ns.Nemesis.settings then
      ns.Nemesis.settings[key] = self:GetChecked() and true or false
      ns.Nemesis:Fire("SETTINGS_CHANGED")
    end
  end)
  AttachTooltip(cb, tip)
  function cb:Refresh()
    local s = ns.Nemesis and ns.Nemesis.settings
    self:SetChecked(s and s[key] and true or false)
  end
  return cb
end

local function NemStepper(parent, label, min, max, step, key, fmt, width)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(width or 310, 24)
  local lbl = Text(f, 12, C.INK)
  lbl:SetPoint("LEFT")
  lbl:SetText(label)
  local plus = Button(f, "+", 24)
  plus:SetPoint("RIGHT")
  local value = Text(f, 12, C.INK, false, "CENTER")
  value:SetWidth(76)
  value:SetPoint("RIGHT", plus, "LEFT", -6, 0)
  local minus = Button(f, "-", 24)
  minus:SetPoint("RIGHT", value, "LEFT", -6, 0)
  function f:Refresh()
    local s = ns.Nemesis and ns.Nemesis.settings
    local v = s and s[key] or min
    value:SetText(string.format(fmt or "%s", v))
  end
  local function Bump(d)
    local s = ns.Nemesis and ns.Nemesis.settings
    if not s then return end
    local v = math.max(min, math.min(max, (s[key] or min) + d))
    v = math.floor(v / step + 0.5) * step
    s[key] = v
    ns.Nemesis:Fire("SETTINGS_CHANGED")
    f:Refresh()
  end
  minus:SetScript("OnClick", function() Bump(-step) end)
  plus:SetScript("OnClick", function() Bump(step) end)
  return f
end

local STEPPER_W, STEPPER_VALUE_W = 290, 90
local STEPPER_CTRL_W = 24 + 6 + STEPPER_VALUE_W + 6 + 24

local function SizeStepper(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(STEPPER_W, 24)
  local label = Text(f, 12, C.INK)
  label:SetPoint("LEFT")
  label:SetText("Size")
  local plus = Button(f, "+", 24)
  plus:SetPoint("RIGHT")
  local value = Text(f, 12, C.INK, false, "CENTER")
  value:SetWidth(STEPPER_VALUE_W)
  value:SetPoint("RIGHT", plus, "LEFT", -6, 0)
  local minus = Button(f, "-", 24)
  minus:SetPoint("RIGHT", value, "LEFT", -6, 0)
  function f:Refresh() value:SetText(string.format("%d%%", math.floor(ns.db.scale * 100 + 0.5))) end
  local function Bump(d)
    local v = math.floor((ns.db.scale + d) * 10 + 0.5) / 10
    Set("scale", math.max(0.6, math.min(2.0, v)))
    f:Refresh()
  end
  minus:SetScript("OnClick", function() Bump(-0.1) end)
  plus:SetScript("OnClick", function() Bump(0.1) end)
  return f
end

local function PlaceStepper(parent)
  local places = ns.Display and ns.Display.PLACES or { "character" }
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(STEPPER_W, 24)
  f:EnableMouse(true)
  local label = Text(f, 12, C.INK)
  label:SetPoint("LEFT")
  label:SetText("Place")
  local nextB = Button(f, ">", 24)
  nextB:SetPoint("RIGHT")
  local value = Text(f, 12, C.INK, false, "CENTER")
  value:SetWidth(STEPPER_VALUE_W)
  value:SetPoint("RIGHT", nextB, "LEFT", -6, 0)
  local prevB = Button(f, "<", 24)
  prevB:SetPoint("RIGHT", value, "LEFT", -6, 0)
  local function Index()
    for i, p in ipairs(places) do
      if p.key == ns.db.attach then return i end
    end
    return 1
  end
  function f:Refresh() value:SetText(places[Index()].label) end
  local function Step(d)
    Set("attach", places[(Index() - 1 + d) % #places + 1].key)
    f:Refresh()
    if f.onChange then f.onChange() end
  end
  prevB:SetScript("OnClick", function() Step(-1) end)
  nextB:SetScript("OnClick", function() Step(1) end)
  AttachTooltip(f, "Where the counter shows: above you, above your target's nameplate, or both. The nameplate counter needs enemy nameplates on. While your target has no nameplate, for example beyond nameplate range, the counter shows above you.")
  return f
end

local PING_AGAIN = { 2, 5, 10, 15, 30, 60, 120, 300 }
local function PingStepper(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(STEPPER_W + 70, 24)
  f:EnableMouse(true)
  local label = Text(f, 12, C.INK)
  label:SetPoint("LEFT")
  label:SetText("Same object pings again after")
  local plus = Button(f, "+", 24)
  plus:SetPoint("RIGHT")
  local value = Text(f, 12, C.INK, false, "CENTER")
  value:SetWidth(STEPPER_VALUE_W)
  value:SetPoint("RIGHT", plus, "LEFT", -6, 0)
  local minus = Button(f, "-", 24)
  minus:SetPoint("RIGHT", value, "LEFT", -6, 0)
  local function Index()
    local v = ns.db.worldPingAgain or PING_AGAIN[1]
    for i, s in ipairs(PING_AGAIN) do
      if s >= v then return i end
    end
    return #PING_AGAIN
  end
  function f:Refresh()
    local s = PING_AGAIN[Index()]
    value:SetText(s < 60 and (s .. " s") or ((s / 60) .. " min"))
    local on = ns.db.worldSound
    minus:SetEnabled(on)
    plus:SetEnabled(on)
    f:SetAlpha(on and 1 or 0.45)
  end
  local function Step(d)
    local i = math.max(1, math.min(#PING_AGAIN, Index() + d))
    Set("worldPingAgain", PING_AGAIN[i])
    f:Refresh()
  end
  minus:SetScript("OnClick", function() Step(-1) end)
  plus:SetScript("OnClick", function() Step(1) end)
  AttachTooltip(f, "How long before the same object can ping again. Walking away and back sooner stays quiet; other objects still ping.")
  return f
end

local function TrackIntervalStepper(parent)
  local list = (ns.TrackSwap and ns.TrackSwap.INTERVALS) or { 2, 3, 4, 5, 6, 8, 10 }
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(250, 24)
  f:EnableMouse(true)
  local label = Text(f, 12, C.INK)
  label:SetPoint("LEFT")
  label:SetText("Swap every")
  local plus = Button(f, "+", 24)
  plus:SetPoint("RIGHT")
  local value = Text(f, 12, C.INK, false, "CENTER")
  value:SetWidth(60)
  value:SetPoint("RIGHT", plus, "LEFT", -6, 0)
  local minus = Button(f, "-", 24)
  minus:SetPoint("RIGHT", value, "LEFT", -6, 0)
  local function Index()
    local v = ns.db.trackSwapInterval or 3
    for i, s in ipairs(list) do
      if s >= v then return i end
    end
    return #list
  end
  function f:Refresh()
    value:SetText(list[Index()] .. " s")
    local on = ns.db.trackSwap and true or false
    minus:SetEnabled(on)
    plus:SetEnabled(on)
    f:SetAlpha(on and 1 or 0.45)
  end
  local function Step(d)
    local i = math.max(1, math.min(#list, Index() + d))
    Set("trackSwapInterval", list[i])
    f:Refresh()
    if f.onChange then f.onChange() end
  end
  minus:SetScript("OnClick", function() Step(-1) end)
  plus:SetScript("OnClick", function() Step(1) end)
  AttachTooltip(f, "Seconds between Find Herbs and Find Minerals swaps. 2–3 seconds gives the best balance while riding.")
  return f
end

local function HeightStepper(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(STEPPER_W, 24)
  f:EnableMouse(true)
  local label = Text(f, 12, C.INK)
  label:SetPoint("LEFT")
  label:SetText("Height above enemy")
  local plus = Button(f, "+", 24)
  plus:SetPoint("RIGHT")
  local value = Text(f, 12, C.INK, false, "CENTER")
  value:SetWidth(STEPPER_VALUE_W)
  value:SetPoint("RIGHT", plus, "LEFT", -6, 0)
  local minus = Button(f, "-", 24)
  minus:SetPoint("RIGHT", value, "LEFT", -6, 0)
  function f:Refresh()
    local on = ns.db.attach ~= "character"
    value:SetText(string.format("%+d", ns.db.plateY))
    minus:SetEnabled(on)
    plus:SetEnabled(on)
    f:SetAlpha(on and 1 or 0.45)
  end
  local function Bump(d)
    Set("plateY", math.max(-60, math.min(100, ns.db.plateY + d)))
    f:Refresh()
  end
  minus:SetScript("OnClick", function() Bump(-5) end)
  plus:SetScript("OnClick", function() Bump(5) end)
  AttachTooltip(f, "Moves the counter above your target's nameplate up (+) or down (-). Used by the Above enemy and Both places.")
  return f
end

local SLOT = 40
local PRIO_SLOT, SLOT_COLS, SLOT_BAR_W = 36, 5, 316
local SLOT_GAP = (SLOT_BAR_W - SLOT_COLS * PRIO_SLOT) / (SLOT_COLS - 1)
local SLOT_ROW = PRIO_SLOT + 20

local function CursorSpell()
  local kind, a, b, c = GetCursorInfo()
  if kind == "macro" then
    if type(a) == "number" and GetMacroSpell then
      local sp = GetMacroSpell(a)
      if sp ~= nil and not (issecretvalue and issecretvalue(sp)) then
        if type(sp) == "number" then return sp end
        if type(sp) == "string" then
          local info = C_Spell.GetSpellInfo(sp)
          local id = info and info.spellID
          if type(id) == "number" and not (issecretvalue and issecretvalue(id)) then return id end
        end
      end
    end
    return nil
  end
  if kind ~= "spell" then return nil end
  if type(c) == "number" then return c end
  if type(a) == "number" and C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
    local item = C_SpellBook.GetSpellBookItemInfo(a, Enum.SpellBookSpellBank.Player)
    if item and item.spellID then return item.spellID end
  end
  if type(b) == "number" then return b end
end

local function Pickup(id)
  if C_Spell.PickupSpell then C_Spell.PickupSpell(id) elseif PickupSpell then PickupSpell(id) end
end

local function SlotBar(parent)
  local maxSlots = ns.Priority and ns.Priority.MAX or 0
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(SLOT_BAR_W, math.ceil(math.max(1, maxSlots) / SLOT_COLS) * SLOT_ROW - 4)
  f.slots = {}
  local dragFrom

  local function Drop(i)
    if not ns.Priority then return end
    local id = CursorSpell()
    if not id then return end
    if dragFrom and dragFrom ~= i then
      ns.Priority:Swap(dragFrom, i)
    elseif not dragFrom then
      ns.Priority:Set(i, id)
    end
    dragFrom = nil
    ns.Priority:Touched()
    ClearCursor()
    f:Refresh()
  end

  for i = 1, maxSlots do
    local b = CreateFrame("Button", nil, f)
    b:SetSize(PRIO_SLOT, PRIO_SLOT)
    b:SetPoint("TOPLEFT", (i - 1) % SLOT_COLS * (PRIO_SLOT + SLOT_GAP), -math.floor((i - 1) / SLOT_COLS) * SLOT_ROW)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local bg = b:CreateTexture(nil, "OVERLAY")
    bg:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    local pad = math.floor(PRIO_SLOT * 11 / 40 + 0.5)
    bg:SetPoint("TOPLEFT", -pad, pad)
    bg:SetPoint("BOTTOMRIGHT", pad, -pad)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.num = Text(b, 11, C.INK, false, "CENTER")
    b.num:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b.num:SetText(i)

    b:SetScript("OnReceiveDrag", function() Drop(i) end)
    b:SetScript("OnClick", function(_, btn)
      if not ns.Priority then return end
      if btn == "RightButton" then
        ns.Priority:Clear(i)
        ns.Priority:Touched()
        f:Refresh()
      elseif GetCursorInfo() then
        Drop(i)
      end
    end)
    b:SetScript("OnDragStart", function()
      if not ns.Priority then return end
      local id = ns.Priority:SpellID(ns.Priority:Get(i))
      if not id then return end
      Pickup(id)
      if GetCursorInfo() then dragFrom = i end
    end)
    b:SetScript("OnEnter", function(self)
      local id = ns.Priority and ns.Priority:SpellID(ns.Priority:Get(i))
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if id then
        GameTooltip:SetSpellByID(id)
        GameTooltip:AddLine("Right-click to clear. Drag onto another slot to swap.", 0.6, 0.6, 0.6, true)
      else
        GameTooltip:SetText("Empty slot " .. i, 1, 1, 1)
        GameTooltip:AddLine("Drag a spell or spell macro here from your spellbook or action bars.", 0.8, 0.8, 0.8, true)
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.slots[i] = b
  end

  -- Only listen to CURSOR_CHANGED while the Combat tab is actually visible.
  f:SetScript("OnShow", function(self)
    self:RegisterEvent("CURSOR_CHANGED")
  end)
  f:SetScript("OnHide", function(self)
    self:UnregisterEvent("CURSOR_CHANGED")
    dragFrom = nil
  end)
  f:SetScript("OnEvent", function()
    if dragFrom and not GetCursorInfo() then dragFrom = nil end
  end)

  function f:Refresh()
    for i, b in ipairs(self.slots) do
      local id = ns.Priority and ns.Priority:SpellID(ns.Priority:Get(i))
      b.icon:SetTexture(id and C_Spell.GetSpellTexture(id) or nil)
      b.icon:SetShown(id ~= nil)
    end
  end
  return f
end

local function TrinketSlot(parent, slot, label)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(SLOT, SLOT)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local bg = b:CreateTexture(nil, "OVERLAY")
  bg:SetTexture("Interface\\Buttons\\UI-Quickslot2")
  local pad = math.floor(SLOT * 11 / 40 + 0.5)
  bg:SetPoint("TOPLEFT", -pad, pad)
  bg:SetPoint("BOTTOMRIGHT", pad, -pad)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 3, -3)
  b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b.label = Text(b, 12, C.INK)
  b.label:SetPoint("LEFT", b, "RIGHT", 10, 0)
  b.label:SetText(label)

  local function Drop()
    if not ns.MountSwap then return end
    local kind, id = GetCursorInfo()
    if kind ~= "item" then return end
    if not ns.MountSwap.IsTrinket(id) then
      ns.Print("only trinkets go in the mount slots.")
      return
    end
    ClearCursor()
    ns.MountSwap:Set(slot, id)
    b:Refresh()
  end
  b:SetScript("OnReceiveDrag", Drop)
  b:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then
      if ns.MountSwap then ns.MountSwap:Set(slot, nil) end
      b:Refresh()
    elseif GetCursorInfo() then
      Drop()
    end
  end)
  b:SetScript("OnEnter", function(self)
    local id = ns.MountSwap and ns.MountSwap:Get(slot)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if id then
      GameTooltip:SetItemByID(id)
      GameTooltip:AddLine("Right-click to clear.", 0.6, 0.6, 0.6, true)
    else
      GameTooltip:SetText(label, 1, 1, 1)
      GameTooltip:AddLine("Drag a trinket here from your bags or character window. Empty: this slot is left alone.", 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  function b:Refresh()
    local icon = ns.MountSwap and ns.MountSwap.Icon(ns.MountSwap:Get(slot))
    self.icon:SetTexture(icon)
    self.icon:SetShown(icon ~= nil)
  end
  return b
end

---------------------------------------------------------------------------
-- Tab helpers
---------------------------------------------------------------------------
local function ResolveTab(tabKey)
  if type(tabKey) == "number" then
    return math.max(1, math.min(#TAB_DEFS, tabKey))
  elseif type(tabKey) == "string" then
    return TAB_KEYS[tabKey:lower()] or currentTab
  end
  return currentTab
end

local function WantsNemesisSettings(tabKey)
  if type(tabKey) ~= "string" then return false end
  local k = tabKey:lower()
  return k == "nemesissettings" or k == "nemesis settings"
end

local function IsNemesisKey(tabKey)
  if type(tabKey) == "number" then return tabKey == NEMESIS_TAB end
  if type(tabKey) ~= "string" then return false end
  local k = tabKey:lower()
  return k == "nemesis" or k == "ledger"
end

---------------------------------------------------------------------------
-- Nodes panel, Maps Forever Pack popup & Maps tab (kept outside Build()
-- to stay well under Lua 5.1's 200-local limit per function)
---------------------------------------------------------------------------
local nodesFrame
local NODE_ROW_H = 22
local NODE_ROWS = 18

local function NodeTypeShown(name)
  local h = ns.db and ns.db.gatherHiddenNodes
  return not (type(h) == "table" and h[name])
end

local function BuildNodeColumn(parent, title, nodeType, x)
  local head = Heading(parent, title, x, -16, 252)
  local scroll = CreateFrame("ScrollFrame", nil, parent, "FauxScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -10)
  scroll:SetSize(227, NODE_ROWS * NODE_ROW_H)
  local col = { nodeType = nodeType, scroll = scroll, rows = {}, items = {} }
  for i = 1, NODE_ROWS do
    local row = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    row:SetSize(24, 24)
    row:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, -((i - 1) * NODE_ROW_H))
    row.label = Text(row, 12, C.INK)
    row.label:SetPoint("LEFT", row, "RIGHT", 2, 0)
    row.label:SetWidth(194)
    row.label:SetWordWrap(false)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta)
      local handler = scroll:GetScript("OnMouseWheel")
      if handler then handler(scroll, delta) end
    end)
    row:SetScript("OnClick", function(self)
      if not self.nodeName or not ns.db then return end
      if type(ns.db.gatherHiddenNodes) ~= "table" then ns.db.gatherHiddenNodes = {} end
      if self:GetChecked() then
        ns.db.gatherHiddenNodes[self.nodeName] = nil
      else
        ns.db.gatherHiddenNodes[self.nodeName] = true
      end
      ns:ApplySettings("maps")
    end)
    col.rows[i] = row
  end
  local function PopulateItems()
    local nodes = ns.GatherData and ns.GatherData.NODES
    if not nodes then return end
    if col.itemsCount == #nodes and #col.items > 0 then return end
    wipe(col.items)
    for _, n in ipairs(nodes) do
      if n.type == col.nodeType then col.items[#col.items + 1] = n end
    end
    col.itemsCount = #nodes
  end
  function col:Refresh()
    PopulateItems()
    FauxScrollFrame_Update(self.scroll, #self.items, NODE_ROWS, NODE_ROW_H)
    local offset = FauxScrollFrame_GetOffset(self.scroll)
    for i, row in ipairs(self.rows) do
      local item = self.items[offset + i]
      if item then
        row.nodeName = item.name
        row.label:SetText(item.name)
        row:SetChecked(NodeTypeShown(item.name))
        row:Show()
      else
        row.nodeName = nil
        row:Hide()
      end
    end
  end
  scroll:SetScript("OnVerticalScroll", function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, NODE_ROW_H, function() col:Refresh() end)
  end)
  return col
end

local function BuildNodesPanel()
  local f = CreateFrame("Frame", "ArsenalForeverNodes", UIParent, "BackdropTemplate")
  f:SetSize(600, 560)
  f:SetPoint("CENTER", 0, 30)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ArsenalForeverNodes")
  Window(f)
  local inset = f.inset

  local header = Section(f)
  header:SetPoint("TOPLEFT", inset.side, -inset.top)
  header:SetPoint("TOPRIGHT", -inset.side, -inset.top)
  header:SetHeight(58)

  local logo = header:CreateTexture(nil, "ARTWORK")
  logo:SetTexture("Interface\\AddOns\\ArsenalForever\\Media\\minimap", "CLAMP", "CLAMP", "TRILINEAR")
  logo:SetSize(44, 44)
  logo:SetPoint("LEFT", 10, 0)

  local title = Text(header, 22, C.LIGHT_TITLE, true)
  title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -4)
  title:SetText("NODES")

  local sub = Text(header, 11, C.LIGHT_TEXT)
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 1, -3)
  sub:SetText("Uncheck a node type to hide it on the map. Everything is shown by default.")

  local page = Page(f)
  page:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
  page:SetPoint("BOTTOMRIGHT", -inset.side, inset.bottom)

  local miningCol = BuildNodeColumn(page, "Mining", "mining", 20)
  local herbCol = BuildNodeColumn(page, "Herbalism", "herb", 316)
  f:SetScript("OnShow", function()
    miningCol:Refresh()
    herbCol:Refresh()
  end)
  f:Hide()
  return f
end

function O:ToggleNodesPanel()
  if not nodesFrame then nodesFrame = BuildNodesPanel() end
  if nodesFrame:IsShown() then nodesFrame:Hide() else nodesFrame:Show() end
end

local MAP_PACK_URL = "https://www.curseforge.com/wow/addons/maps-forever-pack"
local packFrame

local function BuildMapPackPopup()
  local f = CreateFrame("Frame", "ArsenalForeverMapPack", UIParent, "BackdropTemplate")
  f:SetSize(520, 216)
  f:SetPoint("CENTER", 0, 60)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ArsenalForeverMapPack")
  Window(f)
  local inset = f.inset

  local page = Page(f)
  page:SetPoint("TOPLEFT", inset.side, -inset.top)
  page:SetPoint("BOTTOMRIGHT", -inset.side, inset.bottom)

  local head = Heading(page, "Maps Forever Pack", 20, -16, 300)
  local info = Text(page, 12, C.INK)
  info:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -12)
  info:SetWidth(460)
  info:SetHeight(48)
  info:SetText("9 additional custom-map dungeons (8 Forever dungeons and Zul'Farrak) live in the separate Maps Forever Pack add-on — they only appear when the pack is installed. Get it on CurseForge and install it alongside Arsenal Forever (or Maps Forever).")

  local box = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
  box:SetSize(460, 24)
  box:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 0, -12)
  box:SetAutoFocus(false)
  box:SetText(MAP_PACK_URL)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
  box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)

  local hint = Text(page, 11, C.INK_MUTED)
  hint:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -8)
  hint:SetText("Click the link and press Ctrl+C to copy it, then paste it into your browser.")

  f:SetScript("OnShow", function()
    box:SetText(MAP_PACK_URL)
    box:SetFocus()
    box:HighlightText()
  end)
  f:Hide()
  return f
end

function O:ToggleMapPackPopup()
  if not packFrame then packFrame = BuildMapPackPopup() end
  if packFrame:IsShown() then packFrame:Hide() else packFrame:Show() end
end

local function BuildMapsPage(mapsPage, Track)
  local h = Heading(mapsPage, "World & Cave Map", 18, -14, 682)

  local mapToggleBtn = Button(mapsPage, "Open Map", 144, function()
    if ns.WorldMap then ns.WorldMap:Toggle() end
  end)
  mapToggleBtn:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12)
  function mapToggleBtn:Refresh()
    local open = ns.WorldMap and ns.WorldMap:IsOpen()
    self:SetText(open and "Close Map" or "Open Map")
  end
  AttachTooltip(mapToggleBtn, "Open or close Arsenal Forever's floating map window (leaves Blizzard's M map untouched). Also /af map.")
  Track(mapToggleBtn)

  local mapSize = CreateFrame("Frame", nil, mapsPage)
  mapSize:SetSize(142, 22)
  mapSize:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 227, -12)
  mapSize:EnableMouse(true)
  local mapSizeLbl = Text(mapSize, 12, C.INK)
  mapSizeLbl:SetPoint("LEFT")
  mapSizeLbl:SetText("Width")
  local mapSizePlus = Button(mapSize, "+", 24)
  mapSizePlus:SetPoint("RIGHT")
  local mapSizeVal = Text(mapSize, 12, C.INK, false, "CENTER")
  mapSizeVal:SetWidth(46)
  mapSizeVal:SetPoint("RIGHT", mapSizePlus, "LEFT", -4, 0)
  local mapSizeMinus = Button(mapSize, "-", 24)
  mapSizeMinus:SetPoint("RIGHT", mapSizeVal, "LEFT", -4, 0)
  function mapSize:Refresh()
    local w = (ns.db and tonumber(ns.db.worldMapWidth)) or 440
    mapSizeVal:SetText(math.floor(w + 0.5) .. "px")
  end
  local function BumpMapWidth(d)
    local cur = (ns.db and tonumber(ns.db.worldMapWidth)) or 440
    if ns.WorldMap then ns.WorldMap:SetWidth(cur + d) end
  end
  mapSizeMinus:SetScript("OnClick", function() BumpMapWidth(-40) end)
  mapSizePlus:SetScript("OnClick", function() BumpMapWidth(40) end)
  AttachTooltip(mapSize, "Floating map width (260-440 px). You can also drag the gold bottom-right corner grip.")
  Track(mapSize)

  local mapAlpha = CreateFrame("Frame", nil, mapsPage)
  mapAlpha:SetSize(148, 22)
  mapAlpha:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 454, -12)
  mapAlpha:EnableMouse(true)
  local mapAlphaLbl = Text(mapAlpha, 12, C.INK)
  mapAlphaLbl:SetPoint("LEFT")
  mapAlphaLbl:SetText("Opacity")
  local mapAlphaPlus = Button(mapAlpha, "+", 24)
  mapAlphaPlus:SetPoint("RIGHT")
  local mapAlphaVal = Text(mapAlpha, 12, C.INK, false, "CENTER")
  mapAlphaVal:SetWidth(42)
  mapAlphaVal:SetPoint("RIGHT", mapAlphaPlus, "LEFT", -4, 0)
  local mapAlphaMinus = Button(mapAlpha, "-", 24)
  mapAlphaMinus:SetPoint("RIGHT", mapAlphaVal, "LEFT", -4, 0)
  function mapAlpha:Refresh()
    local pct = math.floor(((ns.db and tonumber(ns.db.worldMapAlpha)) or 1.0) * 100 + 0.5)
    mapAlphaVal:SetText(pct .. "%")
  end
  local function BumpMapAlpha(d)
    local cur = math.floor(((ns.db and tonumber(ns.db.worldMapAlpha)) or 1.0) * 100 + 0.5)
    if ns.WorldMap then ns.WorldMap:SetAlphaPct(cur + d) end
  end
  mapAlphaMinus:SetScript("OnClick", function() BumpMapAlpha(-5) end)
  mapAlphaPlus:SetScript("OnClick", function() BumpMapAlpha(5) end)
  AttachTooltip(mapAlpha, "Floating map opacity (10%-100%, in 5% steps). Also adjustable with - / + in the hover header.")
  Track(mapAlpha)

  local autoCaves = Track(Check(mapsPage, "Auto-switch to open-world cave & mine maps", "autoSwitchCaves",
    "When you walk inside a Classic cave, mine, or pre-instance approach (Deadmines exterior, Fargodeep Mine, Wailing Caverns exterior, Blackrock Mountain, etc.), show its native floor map with a live rotating player arrow."))
  autoCaves:SetPoint("TOPLEFT", mapToggleBtn, "BOTTOMLEFT", -2, -10)

  -- Gathering Nodes
  h = Heading(mapsPage, "Gathering Nodes", 18, -124, 682)

  local showMining = Track(Check(mapsPage, "Show Mining", "gatherShowMining",
    "Show saved Mining nodes on the World Map and Cave & Mine maps."))
  showMining:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12)

  local showHerbs = Track(Check(mapsPage, "Show Herbalism", "gatherShowHerbs",
    "Show saved Herbalism nodes on the World Map and Cave & Mine maps."))
  showHerbs:SetPoint("LEFT", showMining, "LEFT", 170, 0)

  local recordNodes = Track(Check(mapsPage, "Auto-record when gathering", "gatherRecordNodes",
    "Automatically saves Mining and Herb nodes (including brand-new WoW Forever nodes) when you gather them. Uses event-only tracking (0% idle CPU)."))
  recordNodes:SetPoint("LEFT", showMining, "LEFT", 344, 0)

  local FILTER_MODES = { "all", "gatherable", "skillup" }
  local FILTER_LABELS = {
    all = "Skill: All",
    gatherable = "Skill: Can Gather",
    skillup = "Skill: Skill-Ups",
  }
  local skillFilterBtn = Button(mapsPage, "Skill: All", 144, function()
    local cur = (ns.db and ns.db.gatherSkillFilter) or "all"
    local nextMode = FILTER_MODES[1]
    for i, m in ipairs(FILTER_MODES) do
      if m == cur then
        nextMode = FILTER_MODES[(i % #FILTER_MODES) + 1]
        break
      end
    end
    Set("gatherSkillFilter", nextMode)
    if frame and frame:IsShown() then
      for _, c in ipairs(frame.controls) do c:Refresh() end
    end
  end)
  skillFilterBtn:SetPoint("TOPLEFT", showMining, "BOTTOMLEFT", 170, -8)
  function skillFilterBtn:Refresh()
    local cur = (ns.db and ns.db.gatherSkillFilter) or "all"
    self:SetText(FILTER_LABELS[cur] or "Skill: All")
  end
  AttachTooltip(skillFilterBtn, "Cycle difficulty filter: All shows every node, Can Gather hides Red (too high), Skill-Ups hides Red and Grey.")
  Track(skillFilterBtn)

  local rangeBox = CreateFrame("Frame", nil, mapsPage)
  rangeBox:SetSize(300, 22)
  rangeBox:SetPoint("TOPLEFT", showMining, "BOTTOMLEFT", 344, -8)

  local minLbl = Text(rangeBox, 12, C.INK)
  minLbl:SetPoint("LEFT", 0, 0)
  minLbl:SetText("Min")

  local minInput = CreateFrame("EditBox", nil, rangeBox, "InputBoxTemplate")
  minInput:SetSize(44, 20)
  minInput:SetPoint("LEFT", minLbl, "RIGHT", 10, 0)
  minInput:SetAutoFocus(false)
  minInput:SetNumeric(true)
  minInput:SetMaxLetters(3)
  minInput:SetJustifyH("CENTER")
  AttachTooltip(minInput, "Minimum required skill level (0-350). Press Enter or click outside to apply.")

  local rangeDash = Text(rangeBox, 12, C.INK_MUTED, false, "CENTER")
  rangeDash:SetWidth(14)
  rangeDash:SetPoint("LEFT", minInput, "RIGHT", 4, 0)
  rangeDash:SetText("-")

  local maxLbl = Text(rangeBox, 12, C.INK)
  maxLbl:SetPoint("LEFT", rangeDash, "RIGHT", 4, 0)
  maxLbl:SetText("Max")

  local maxInput = CreateFrame("EditBox", nil, rangeBox, "InputBoxTemplate")
  maxInput:SetSize(44, 20)
  maxInput:SetPoint("LEFT", maxLbl, "RIGHT", 10, 0)
  maxInput:SetAutoFocus(false)
  maxInput:SetNumeric(true)
  maxInput:SetMaxLetters(3)
  maxInput:SetJustifyH("CENTER")
  AttachTooltip(maxInput, "Maximum required skill level (0-350). Press Enter or click outside to apply.")

  local function RefreshSkillInputs()
    local lo = math.floor(((ns.db and tonumber(ns.db.gatherMinSkill)) or 0) + 0.5)
    local hi = math.floor(((ns.db and tonumber(ns.db.gatherMaxSkill)) or 350) + 0.5)
    minInput:SetText(tostring(lo))
    maxInput:SetText(tostring(hi))
  end

  local function CommitSkillRange()
    local lo = tonumber(minInput:GetText() or "") or 0
    local hi = tonumber(maxInput:GetText() or "") or 350
    lo = math.max(0, math.min(350, math.floor(lo + 0.5)))
    hi = math.max(0, math.min(350, math.floor(hi + 0.5)))
    if lo > hi then lo, hi = hi, lo end
    local changed = false
    if ns.db then
      if ns.db.gatherMinSkill ~= lo or ns.db.gatherMaxSkill ~= hi then
        ns.db.gatherMinSkill = lo
        ns.db.gatherMaxSkill = hi
        changed = true
      end
    end
    RefreshSkillInputs()
    if changed then ns:ApplySettings("maps") end
  end

  minInput:SetScript("OnEnterPressed", function(self) CommitSkillRange(); self:ClearFocus() end)
  minInput:SetScript("OnEscapePressed", function(self) RefreshSkillInputs(); self:ClearFocus() end)
  minInput:SetScript("OnEditFocusLost", CommitSkillRange)
  maxInput:SetScript("OnEnterPressed", function(self) CommitSkillRange(); self:ClearFocus() end)
  maxInput:SetScript("OnEscapePressed", function(self) RefreshSkillInputs(); self:ClearFocus() end)
  maxInput:SetScript("OnEditFocusLost", CommitSkillRange)

  function rangeBox:Refresh()
    local isAll = ((ns.db and ns.db.gatherSkillFilter) or "all") == "all"
    rangeBox:SetShown(isAll)
    if isAll then
      RefreshSkillInputs()
    else
      minInput:ClearFocus()
      maxInput:ClearFocus()
    end
  end
  Track(rangeBox)

  local nodesBtn = Button(mapsPage, "Nodes", 144, function() O:ToggleNodesPanel() end)
  nodesBtn:SetPoint("TOPLEFT", showMining, "BOTTOMLEFT", 0, -8)
  AttachTooltip(nodesBtn, "Choose which Mining and Herbalism node types appear on the map.")
  function nodesBtn:Refresh() end
  Track(nodesBtn)

  local gatherStats = Text(mapsPage, 11, C.INK_MUTED)
  gatherStats:SetPoint("TOPLEFT", nodesBtn, "BOTTOMLEFT", 2, -14)
  gatherStats:SetWidth(682)
  gatherStats:SetWordWrap(false)
  function gatherStats:Refresh()
    if ns.GatherData then
      local st = ns.GatherData:GetStats()
      local sk = ns.GatherData:GetPlayerSkills()
      self:SetText(string.format(
        "Saved: %d nodes (%d mining, %d herbs)  |  Skills: Mining %s, Herbs %s",
        st.total, st.mining, st.herb,
        sk.mining and tostring(sk.mining) or "none",
        sk.herb and tostring(sk.herb) or "none"
      ))
    else
      self:SetText("Gathering database unavailable.")
    end
  end
  Track(gatherStats)

  -- Dungeon Maps
  h = Heading(mapsPage, "Dungeon Maps", 18, -264, 682)

  local autoSwitch = Track(Check(mapsPage, "Auto-switch to dungeon map inside instances", "autoSwitchDungeon",
    "When you enter a Classic dungeon, WoW Forever dungeon, or live raid, automatically show its matching floor layout while the map window is open."))
  autoSwitch:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -12)

  local autoOpen = Track(Check(mapsPage, "Auto-open map on entering a dungeon/raid", "autoOpenDungeon",
    "Opt-in watcher that opens the floating map automatically when you zone into a dungeon or raid. Off by default (0% CPU watcher when unchecked)."))
  autoOpen:SetPoint("LEFT", autoSwitch, "LEFT", 344, 0)

  local showBosses = Track(Check(mapsPage, "Show boss, rare & entrance markers", "dungeonShowBosses",
    "Display numbered boss pins (red/gold), rare boss pins (silver), and entrance/gate pins (click to jump floors). Alt+Left-click any boss pin to toggle defeated."))
  showBosses:SetPoint("TOPLEFT", autoSwitch, "BOTTOMLEFT", 0, -6)

  local trackKills = Track(Check(mapsPage, "Auto-check defeated bosses", "dungeonTrackBossKills",
    "Automatically mark bosses defeated via BOSS_KILL, ENCOUNTER_END, and saved instance lockouts."))
  trackKills:SetPoint("LEFT", showBosses, "LEFT", 344, 0)

  local packBtn = Button(mapsPage, "Download Maps Forever Pack", 300, function() O:ToggleMapPackPopup() end)
  packBtn:SetPoint("TOPLEFT", showBosses, "BOTTOMLEFT", 0, -8)
  AttachTooltip(packBtn, "Show the CurseForge link for the Maps Forever Pack.")
  function packBtn:Refresh() end
  Track(packBtn)

  local mapTip = Text(mapsPage, 11, C.INK_MUTED)
  mapTip:SetPoint("TOPLEFT", packBtn, "BOTTOMLEFT", 2, -12)
  mapTip:SetWidth(682)
  mapTip:SetSpacing(2)
  mapTip:SetText("Leaves Blizzard's M map untouched (/af map, /af dungeons). Drag to move, corner grip to resize, Right-click to zoom out, Alt+Click to add a node.")

  return function()
    mapToggleBtn:Refresh()
    mapSize:Refresh()
    mapAlpha:Refresh()
    gatherStats:Refresh()
  end
end

---------------------------------------------------------------------------
-- Extracted tab builders (keeps Build() well below Lua 5.1's 200-local limit)
---------------------------------------------------------------------------
local function BuildCombatPage(combatPage, Track)
  local h = Heading(combatPage, "When to Show Range", 18, -14, 318)
  local friendly = Track(Check(combatPage, "Show on friendly targets", "friendly"))
  friendly:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
  local combat = Track(Check(combatPage, "Only in combat", "combatOnly",
    "Show the counter only while you are in combat. The cast bar still shows."))
  combat:SetPoint("TOPLEFT", friendly, "BOTTOMLEFT", 0, -2)

  h = Heading(combatPage, "Range Display & HUD", 18, -102, 318)
  local colors = Track(Check(combatPage, "Colours", "colors",
    "Blue in melee range, red in a minimum-range dead zone, green in spell/shot range, gold for your longest attack only, grey beyond. Off: a white number."))
  colors:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
  local glow = Track(Check(combatPage, "Glow", "glow", "A soft glow behind the number, in its colour."))
  glow:SetPoint("LEFT", colors, "LEFT", 160, 0)
  local yd = Track(Check(combatPage, "Show \"yd\"", "showYd"))
  yd:SetPoint("TOPLEFT", colors, "BOTTOMLEFT", 0, -2)
  local cast = Track(Check(combatPage, "Cast bar", "castbar", "A small bar under your character while you cast or channel."))
  cast:SetPoint("LEFT", yd, "LEFT", 160, 0)
  local size = Track(SizeStepper(combatPage))
  size:SetPoint("TOPLEFT", yd, "BOTTOMLEFT", 4, -6)

  h = Heading(combatPage, "Range Position", 18, -222, 318)
  local place = Track(PlaceStepper(combatPage))
  place:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 4, -8)
  local height = Track(HeightStepper(combatPage))
  height:SetPoint("TOPLEFT", place, "BOTTOMLEFT", 0, -4)
  place.onChange = function() height:Refresh() end
  local unlock = Button(combatPage, "", STEPPER_W - STEPPER_CTRL_W - 8, function(self)
    ns:ToggleUnlocked()
    self:SetText(ns:IsUnlocked() and "Lock indicator" or "Unlock to move")
  end)
  unlock:SetPoint("TOPLEFT", height, "BOTTOMLEFT", 0, -8)
  local reset = Button(combatPage, "Reset position", STEPPER_CTRL_W, function() ns:ResetPosition() end)
  reset:SetPoint("TOPRIGHT", height, "BOTTOMRIGHT", 0, -8)

  h = Heading(combatPage, "Spell Priority Icon", 374, -14, 326)
  local showIcon = CreateFrame("CheckButton", nil, combatPage, "UICheckButtonTemplate")
  showIcon:SetSize(24, 24)
  showIcon:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
  showIcon.label = Text(showIcon, 12, C.INK)
  showIcon.label:SetPoint("LEFT", showIcon, "RIGHT", 2, 0)
  showIcon.label:SetText("Show the ready icon")
  showIcon:SetScript("OnClick", function(self) Set("icon", self:GetChecked() and "longest" or "off") end)
  function showIcon:Refresh() self:SetChecked(ns.db.icon ~= "off") end
  Track(showIcon)
  local note = Text(combatPage, 11, C.INK_MUTED)
  note:SetPoint("TOPLEFT", showIcon, "BOTTOMLEFT", 2, -4)
  note:SetWidth(326)
  note:SetSpacing(2)
  note:SetText("Drag up to 10 spells or macros (Slot 1 first). Drag to swap; right-click to clear.")
  local bar = Track(SlotBar(combatPage))
  bar:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 2, -12)
  local clearSlots = Button(combatPage, "Clear all", 86, function()
    if not ns.Priority then return end
    for i = 1, ns.Priority.MAX do ns.Priority:Clear(i) end
    ns.Priority:Touched()
    bar:Refresh()
  end)
  clearSlots:SetPoint("LEFT", showIcon, "LEFT", 240, 0)

  h = Heading(combatPage, "Killing Blow Alert", 18, -346, 318)
  local kill = Track(Check(combatPage, "Killing blow alert", "killAlert",
    "A banner under your character when you land the killing blow on an enemy player."))
  kill:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
  local testKill = Button(combatPage, "Test", 74, function()
    if ns.KillingBlow then ns.KillingBlow:Show(UnitName("player")) end
  end)
  testKill:SetPoint("LEFT", kill, "LEFT", 244, 0)
  local killSound = Track(Check(combatPage, "Play Northshire bell", "killSound",
    "Ring the Northshire Abbey bell with the alert."))
  killSound:SetPoint("TOPLEFT", kill, "BOTTOMLEFT", 0, -4)

  h = Heading(combatPage, "Enemy Immunity Tracker", 374, -222, 326)
  local immuneCheck = Track(Check(combatPage, "Show immunity countdown", "enemyImmune",
    "Shows a 56x56 icon with a reverse countdown and radial swipe when your target pops Divine Shield, Ice Block, BoP, LIP, Evasion, Deterrence, Shield Wall, Reflectors, or Grounding Totem. Shift+Drag or /af unlock to move."))
  immuneCheck:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
  local testImmune = Button(combatPage, "Test", 74, function()
    if ns.Immunity then ns.Immunity:Test() end
  end)
  testImmune:SetPoint("LEFT", immuneCheck, "LEFT", 252, 0)
  AttachTooltip(testImmune, "Preview the enemy immunity icon and reverse countdown (click again to cycle Divine Shield, Ice Block, BoP, Evasion, Deterrence, Shield Wall).")
  local immuneNote = Text(combatPage, 11, C.INK_MUTED)
  immuneNote:SetPoint("TOPLEFT", immuneCheck, "BOTTOMLEFT", 2, -4)
  immuneNote:SetWidth(326)
  immuneNote:SetSpacing(2)
  immuneNote:SetText("Bubble, Ice Block, BoP, LIP, Evasion, Deterrence, Shield Wall & more.")

  h = Heading(combatPage, "Low-Health Execute Marker", 374, -346, 326)
  local execPlayers = Track(Check(combatPage, "Players", "execPlayers",
    "Show the pulsing execute skull above low-health enemy players. Uncheck both Players and NPCs to turn off (0% CPU)."))
  execPlayers:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)

  local execNPCs = Track(Check(combatPage, "NPCs", "execNPCs",
    "Show the pulsing execute skull above low-health hostile NPCs and mobs. Uncheck both Players and NPCs to turn off (0% CPU)."))
  execNPCs:SetPoint("LEFT", execPlayers, "LEFT", 96, 0)

  local execPct = CreateFrame("Frame", nil, combatPage)
  execPct:SetSize(322, 24)
  execPct:SetPoint("TOPLEFT", execPlayers, "BOTTOMLEFT", 4, -4)
  execPct:EnableMouse(true)
  local execPctLbl = Text(execPct, 12, C.INK)
  execPctLbl:SetPoint("LEFT")
  execPctLbl:SetText("HP threshold")
  local execPlus = Button(execPct, "+", 24)
  execPlus:SetPoint("RIGHT")
  local execVal = Text(execPct, 12, C.INK, false, "CENTER")
  execVal:SetWidth(76)
  execVal:SetPoint("RIGHT", execPlus, "LEFT", -6, 0)
  local execMinus = Button(execPct, "-", 24)
  execMinus:SetPoint("RIGHT", execVal, "LEFT", -6, 0)
  function execPct:Refresh()
    local v = tonumber(ns.db.execThreshold) or 25
    execVal:SetText(string.format("%d%%", v))
    local on = (ns.db.execPlayers or ns.db.execNPCs) and true or false
    execMinus:SetEnabled(on)
    execPlus:SetEnabled(on)
    self:SetAlpha(on and 1 or 0.45)
  end
  local function BumpExecPct(d)
    local cur = tonumber(ns.db.execThreshold) or 25
    local v = math.max(5, math.min(50, cur + d))
    v = math.floor(v / 5 + 0.5) * 5
    Set("execThreshold", v)
    execPct:Refresh()
  end
  execMinus:SetScript("OnClick", function() BumpExecPct(-5) end)
  execPlus:SetScript("OnClick", function() BumpExecPct(5) end)
  AttachTooltip(execPct, "Enemy health percentage where the execute skull appears (5%–50%, in 5% steps). Rebuilds the secret-safe curve immediately.")
  Track(execPct)

  local execHeight = CreateFrame("Frame", nil, combatPage)
  execHeight:SetSize(322, 24)
  execHeight:SetPoint("TOPLEFT", execPct, "BOTTOMLEFT", 0, -4)
  execHeight:EnableMouse(true)
  local execHLbl = Text(execHeight, 12, C.INK)
  execHLbl:SetPoint("LEFT")
  execHLbl:SetText("Marker height")
  local execHPlus = Button(execHeight, "+", 24)
  execHPlus:SetPoint("RIGHT")
  local execHVal = Text(execHeight, 12, C.INK, false, "CENTER")
  execHVal:SetWidth(76)
  execHVal:SetPoint("RIGHT", execHPlus, "LEFT", -6, 0)
  local execHMinus = Button(execHeight, "-", 24)
  execHMinus:SetPoint("RIGHT", execHVal, "LEFT", -6, 0)
  function execHeight:Refresh()
    local v = tonumber(ns.db.execOffsetY) or 0
    execHVal:SetText(string.format("%+d", v))
    local on = (ns.db.execPlayers or ns.db.execNPCs) and true or false
    execHMinus:SetEnabled(on)
    execHPlus:SetEnabled(on)
    self:SetAlpha(on and 1 or 0.45)
  end
  local function BumpExecHeight(d)
    local cur = tonumber(ns.db.execOffsetY) or 0
    local v = math.max(-60, math.min(100, cur + d))
    v = math.floor(v / 2 + 0.5) * 2
    Set("execOffsetY", v)
    execHeight:Refresh()
  end
  execHMinus:SetScript("OnClick", function() BumpExecHeight(-2) end)
  execHPlus:SetScript("OnClick", function() BumpExecHeight(2) end)
  AttachTooltip(execHeight, "Moves the execute skull up (+) or down (-) above enemy nameplates (-60 to +100 px, in 2 px steps). Updates live during Test.")
  Track(execHeight)

  execPlayers:HookScript("OnClick", function()
    execPct:Refresh()
    execHeight:Refresh()
  end)
  execNPCs:HookScript("OnClick", function()
    execPct:Refresh()
    execHeight:Refresh()
  end)

  local testExec = Button(combatPage, "Test", 74, function()
    if ns.Execute then ns.Execute:Test() end
  end)
  testExec:SetPoint("LEFT", execPlayers, "LEFT", 252, 0)
  AttachTooltip(testExec, "Preview the execute skull marker on your target's nameplate (or centered on screen) for 5 seconds.")

  local execLock = Track(Check(combatPage, "Lock enemy nameplates on", "execLockNameplates",
    "Forces enemy nameplates ON and blocks your V / Ctrl+V toggle shortcuts so you can't turn them off by accident. Uncheck anytime to restore normal shortcuts (changes made in combat apply right after combat)."))
  execLock:SetPoint("TOPLEFT", execHeight, "BOTTOMLEFT", -4, -6)

  return unlock
end

local function BuildWorldPage(worldPage, Track)
  local h = Heading(worldPage, "Objects near you", 18, -10, 682)
  local worldOn = Track(Check(worldPage, "Crystal on herbs, ore, chests and quest objects near me", "world",
    "A floating crystal over the object: faint from a distance, bright once you're close enough to use it."))
  worldOn:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -6)
  local worldSound = Track(Check(worldPage, "Play a sound when an object lights up", "worldSound",
    "A short ping each time the crystal lands on an object near you."))
  worldSound:SetPoint("TOPLEFT", worldOn, "BOTTOMLEFT", 0, -4)
  local pingAgain = Track(PingStepper(worldPage))
  pingAgain:SetPoint("LEFT", worldSound, "LEFT", 310, 0)
  worldSound:HookScript("OnClick", function(self)
    if self:GetChecked() and ns.World then ns.World:Ping() end
    pingAgain:Refresh()
  end)
  local worldNote = Text(worldPage, 11, C.INK_MUTED)
  worldNote:SetPoint("TOPLEFT", worldSound, "BOTTOMLEFT", 2, -5)
  worldNote:SetWidth(672)
  worldNote:SetSpacing(2)
  worldNote:SetText("Blue: usable. Red: skill too low or locked. Black: profession not learned. Hidden in combat.\nMarks the object your Interact key would use (~15 yd ahead); restores nameplate settings when turned off.")

  h = Heading(worldPage, "Herb & Mineral Tracking", 18, -130, 682)
  local trackOn = Track(Check(worldPage, "Auto-swap Find Herbs & Find Minerals", "trackSwap",
    "Automatically alternates Find Herbs and Find Minerals out of combat when both are learned. Pauses during combat, casting, looting, or when another tracking ability (such as Track Humanoids) is active. Uses 0% CPU when disabled or when either profession is missing."))
  trackOn:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -6)
  local trackStep = Track(TrackIntervalStepper(worldPage))
  trackStep:SetPoint("LEFT", trackOn, "LEFT", 340, 0)
  local trackStatus = Text(worldPage, 11, C.INK_MUTED)
  trackStatus:SetPoint("TOPLEFT", trackOn, "BOTTOMLEFT", 2, -4)
  trackStatus:SetWidth(672)
  trackStatus:SetSpacing(2)
  function trackStatus:Refresh()
    self:SetText(ns.TrackSwap and ns.TrackSwap:StatusText() or "")
  end
  Track(trackStatus)
  trackStep.onChange = function() trackStatus:Refresh() end
  trackOn:HookScript("OnClick", function()
    trackStep:Refresh()
    trackStatus:Refresh()
  end)

  h = Heading(worldPage, "Mount Trinket Swap", 18, -208, 682)
  local mountSwap = Track(Check(worldPage, "Swap trinkets when mounted", "mountSwap",
    "Puts on the trinkets below when you mount, and puts your own trinkets back when you dismount."))
  mountSwap:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -6)
  local mountTarget = Track(Check(worldPage, "Swap back when I target an enemy", "mountSwapTarget",
    "While mounted, targeting an enemy puts your own trinkets back on before the fight. The game doesn't allow trinket swaps in combat."))
  mountTarget:SetPoint("LEFT", mountSwap, "LEFT", 340, 0)
  local mountNote = Text(worldPage, 11, C.INK_MUTED)
  mountNote:SetPoint("TOPLEFT", mountSwap, "BOTTOMLEFT", 2, -4)
  mountNote:SetWidth(670)
  mountNote:SetSpacing(2)
  mountNote:SetText("Drag trinkets below; blocked swaps run right after combat, casting, or looting. Right-click to clear.")
  local upper = Track(TrinketSlot(worldPage, 13, "Upper trinket slot"))
  upper:SetPoint("TOPLEFT", mountNote, "BOTTOMLEFT", 6, -10)
  local lower = Track(TrinketSlot(worldPage, 14, "Lower trinket slot"))
  lower:SetPoint("LEFT", upper, "LEFT", 340, 0)

  -- Aggro Proximity Glow (Aggro.lua)
  h = Heading(worldPage, "Aggro Proximity Glow", 18, -348, 682)
  local aggroOn = Track(Check(worldPage, "Aggro warning", "aggroGlow",
    "Out-of-combat warning when approaching a hostile NPC's estimated aggro radius (amber approaching, pulsing red inside). Checks your target and visible enemy nameplates; hides immediately in combat. 0% CPU when off."))
  aggroOn:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)

  local aggroStyles = (ns.Aggro and ns.Aggro.STYLES) or { { key = "vignette", label = "Vignette" } }
  local aggroStyle = CreateFrame("Frame", nil, worldPage)
  aggroStyle:SetSize(204, 24)
  aggroStyle:SetPoint("LEFT", aggroOn, "LEFT", 132, 0)
  aggroStyle:EnableMouse(true)
  local aggroStyleLbl = Text(aggroStyle, 12, C.INK)
  aggroStyleLbl:SetPoint("LEFT")
  aggroStyleLbl:SetText("Style")
  local aggroStyleNext = Button(aggroStyle, ">", 24)
  aggroStyleNext:SetPoint("RIGHT")
  local aggroStyleVal = Text(aggroStyle, 12, C.INK, false, "CENTER")
  aggroStyleVal:SetWidth(108)
  aggroStyleVal:SetPoint("RIGHT", aggroStyleNext, "LEFT", -4, 0)
  local aggroStylePrev = Button(aggroStyle, "<", 24)
  aggroStylePrev:SetPoint("RIGHT", aggroStyleVal, "LEFT", -4, 0)
  local function AggroStyleIndex()
    local cur = ns.db and ns.db.aggroStyle or "vignette"
    for i, s in ipairs(aggroStyles) do
      if s.key == cur then return i end
    end
    return 1
  end
  function aggroStyle:Refresh()
    aggroStyleVal:SetText(aggroStyles[AggroStyleIndex()].label)
  end
  Track(aggroStyle)

  local aggroAlpha = CreateFrame("Frame", nil, worldPage)
  aggroAlpha:SetSize(158, 24)
  aggroAlpha:SetPoint("LEFT", aggroStyle, "RIGHT", 20, 0)
  aggroAlpha:EnableMouse(true)
  local aggroAlphaLbl = Text(aggroAlpha, 12, C.INK)
  aggroAlphaLbl:SetPoint("LEFT")
  aggroAlphaLbl:SetText("Opacity")
  local aggroAlphaPlus = Button(aggroAlpha, "+", 24)
  aggroAlphaPlus:SetPoint("RIGHT")
  local aggroAlphaVal = Text(aggroAlpha, 12, C.INK, false, "CENTER")
  aggroAlphaVal:SetWidth(40)
  aggroAlphaVal:SetPoint("RIGHT", aggroAlphaPlus, "LEFT", -4, 0)
  local aggroAlphaMinus = Button(aggroAlpha, "-", 24)
  aggroAlphaMinus:SetPoint("RIGHT", aggroAlphaVal, "LEFT", -4, 0)
  function aggroAlpha:Refresh()
    local pct = math.floor(((ns.db and tonumber(ns.db.aggroOpacity)) or 0.70) * 100 + 0.5)
    aggroAlphaVal:SetText(pct .. "%")
  end
  local function BumpAggroAlpha(d)
    local cur = (ns.db and tonumber(ns.db.aggroOpacity)) or 0.70
    local v = math.floor(math.max(0.20, math.min(1.00, cur + d)) * 10 + 0.5) / 10
    Set("aggroOpacity", v)
    aggroAlpha:Refresh()
  end
  aggroAlphaMinus:SetScript("OnClick", function() BumpAggroAlpha(-0.10) end)
  aggroAlphaPlus:SetScript("OnClick", function() BumpAggroAlpha(0.10) end)
  AttachTooltip(aggroAlpha, "Maximum opacity for the aggro warning glow or proximity bar (20%–100%, in 10% steps). Updates live during Test.")
  Track(aggroAlpha)

  local testAggro = Button(worldPage, "Test", 68, function()
    if ns.Aggro then ns.Aggro:Test() end
  end)
  testAggro:SetPoint("LEFT", aggroAlpha, "RIGHT", 20, 0)
  AttachTooltip(testAggro, "Preview the currently selected aggro warning style for 6 seconds. Works even while disabled.")

  local resetAggro = Button(worldPage, "Reset", 62, function()
    if ns.Aggro then ns.Aggro:ResetPosition() end
  end)
  resetAggro:SetPoint("LEFT", testAggro, "RIGHT", 8, 0)
  function resetAggro:Refresh()
    local k = aggroStyles[AggroStyleIndex()].key
    local usesBar = (k == "bar" or k == "both" or k == "framebar")
    self:SetEnabled(usesBar)
    self:SetAlpha(usesBar and 1 or 0.45)
  end
  AttachTooltip(resetAggro, "Reset the Proximity Bar back to its default screen position. You can also Shift+Drag the bar or use /af unlock.")
  Track(resetAggro)

  local function StepAggroStyle(d)
    local i = (AggroStyleIndex() - 1 + d) % #aggroStyles + 1
    Set("aggroStyle", aggroStyles[i].key)
    aggroStyle:Refresh()
    resetAggro:Refresh()
  end
  aggroStylePrev:SetScript("OnClick", function() StepAggroStyle(-1) end)
  aggroStyleNext:SetScript("OnClick", function() StepAggroStyle(1) end)
  AttachTooltip(aggroStyle, "Choose how the out-of-combat aggro warning appears: Vignette, Soft Frame, Proximity Bar, Vignette + Bar, or Soft Frame + Bar. Updates live during Test.")
end

local function BuildItemsPage(itemsPage, Track, hostFrame)
  local h = Heading(itemsPage, "Looting", 18, -14, 682)
  local fastLoot = Track(Check(itemsPage, "Fast loot", "fastLoot",
    "Takes everything from a corpse the moment you open it, without waiting for the loot window. Hold Shift (your auto loot key) to see the loot window instead. Addons can't open several corpses at once: you still open each one."))
  fastLoot:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
  local lootNote = Text(itemsPage, 11, C.INK_MUTED)
  lootNote:SetPoint("TOPLEFT", fastLoot, "BOTTOMLEFT", 2, -4)
  lootNote:SetWidth(670)
  lootNote:SetSpacing(2)
  lootNote:SetText("Takes everything from a corpse the moment it opens, without waiting for the loot window. Hold Shift to see the loot window instead.")

  h = Heading(itemsPage, "Item Lock", 18, -122, 682)
  local itemLock = Track(Check(itemsPage, "Lock items with Alt+Right-click", "itemLock",
    "Alt+Right-click an item in your bags to lock or unlock it. A locked item can't be sold to a vendor or destroyed."))
  itemLock:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
  local lockNote = Text(itemsPage, 11, C.INK_MUTED)
  lockNote:SetPoint("TOPLEFT", itemLock, "BOTTOMLEFT", 2, -4)
  lockNote:SetWidth(670)
  lockNote:SetSpacing(2)
  lockNote:SetText("A padlock marks locked items in your bags. One sold anyway, for example by a junk seller addon, is bought back at once. Locks are saved per character and cover every copy of the item.")
  local unlockAll = Button(itemsPage, "Unlock all", 120, function()
    if ns.ItemLock then ns.ItemLock:UnlockAll() end
    if O.lockCount then O.lockCount:Refresh() end
  end)
  unlockAll:SetPoint("TOPLEFT", lockNote, "BOTTOMLEFT", 0, -8)
  local lockCount = Text(itemsPage, 12, C.INK)
  lockCount:SetPoint("LEFT", unlockAll, "RIGHT", 10, 0)
  function lockCount:Refresh()
    local n = ns.ItemLock and ns.ItemLock:Count() or 0
    self:SetText(n == 1 and "1 item locked" or (n .. " items locked"))
  end
  O.lockCount = Track(lockCount)

  h = Heading(itemsPage, "Vendor Restock", 18, -256, 682)
  local restockOn = Track(Check(itemsPage, "Vendor restock popup", "restockEnabled",
    "Opens a confirmation popup whenever you visit a vendor that stocks items you need, showing each item's name, quantity, line price, and total cost before buying. Hold Shift when opening a vendor to skip."))
  restockOn:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -10)

  local restockAmmo = Track(Check(itemsPage, "Best usable", "restockBestAmmo",
    "Automatically selects the highest usable tier of supported supplies sold by the vendor without downgrading higher-tier supplies already equipped, and auto-fills matching specialty bags to capacity."))
  restockAmmo:SetPoint("LEFT", restockOn, "LEFT", 210, 0)

  local restockStatus
  local function RefreshRestockUI()
    if restockStatus then restockStatus:Refresh() end
  end

  local testRestock = Button(itemsPage, "Test Popup", 88, function()
    if ns.Restock then ns.Restock:TestPopup() end
  end)
  testRestock:SetPoint("LEFT", restockOn, "LEFT", 594, 0)
  AttachTooltip(testRestock, "Preview the vendor confirmation popup with sample supplies, quantity, and pricing (spends no gold).")

  local restockNote = Text(itemsPage, 11, C.INK_MUTED)
  restockNote:SetPoint("TOPLEFT", restockOn, "BOTTOMLEFT", 2, -8)
  restockNote:SetWidth(676)
  restockNote:SetSpacing(2)
  restockNote:SetText("Opens a confirmation popup at vendors listing each item, quantity, and price before buying. Detects specialty bags (Reagent Bags, Quivers, Ammo Pouches, and profession bags), buys the best usable Arrows or Bullets this vendor sells (for your equipped Bow, Crossbow, or Gun), tops up only the free space so better ammo you already carry is kept, and routes purchases into matching specialty bags. Hold Shift when opening a vendor to skip.")

  restockStatus = Text(itemsPage, 11, C.INK)
  restockStatus:SetPoint("TOPLEFT", restockNote, "BOTTOMLEFT", 0, -10)
  restockStatus:SetWidth(676)
  function restockStatus:Refresh()
    self:SetText(ns.Restock and ns.Restock:StatusText() or "")
  end
  Track(restockStatus)

  restockOn:HookScript("OnClick", RefreshRestockUI)
  restockAmmo:HookScript("OnClick", RefreshRestockUI)
  if ns.Restock then
    ns.Restock.OnStateChanged = function()
      if hostFrame and hostFrame:IsShown() then
        RefreshRestockUI()
      end
    end
  end

  -- Conditional Night Watchman's Torch section (shown only while carried in bags)
  local torchSection = CreateFrame("Frame", nil, itemsPage)
  torchSection:SetSize(718, 88)
  torchSection:SetPoint("TOPLEFT", 0, -396)
  torchSection:Hide()

  h = Heading(torchSection, "Night Watchman's Torch", 18, 0, 682)

  local torchOn = Track(Check(torchSection, "Torch relight prompt", "torchHelper",
    "Shows a small Shift+draggable relight button out of combat whenever your Night Watchman's Torch goes out. WoW requires a click or keypress to use bag items."))
  torchOn:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)

  local torchNight = Track(Check(torchSection, "Night & indoors only", "torchNightOnly",
    "Only show the torch prompt at night (20:00–06:00 server time) or indoors (caves and crypts)."))
  torchNight:SetPoint("LEFT", torchOn, "LEFT", 174, 0)

  local torchKeyLbl = Text(torchSection, 12, C.INK)
  torchKeyLbl:SetPoint("LEFT", torchOn, "LEFT", 346, 0)
  torchKeyLbl:SetText("Key")

  local torchKeyBtn = Button(torchSection, "Not bound", 118, nil, 22)
  torchKeyBtn:SetPoint("LEFT", torchKeyLbl, "RIGHT", 6, 0)
  torchKeyBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  torchKeyBtn:EnableKeyboard(false)
  torchKeyBtn:EnableMouseWheel(false)
  if torchKeyBtn.SetPropagateKeyboardInput then
    pcall(torchKeyBtn.SetPropagateKeyboardInput, torchKeyBtn, true)
  end
  AttachTooltip(torchKeyBtn, "Optional keybind to light Night Watchman's Torch (or use /click ArsenalForeverTorchBtn). Left-click and press a key, mouse button, or Shift+Scroll; Esc cancels; Right-click clears.")

  local torchPreview = Button(torchSection, "Preview", 74, function()
    if ns.Torch then ns.Torch:Preview() end
  end)
  torchPreview:SetPoint("LEFT", torchOn, "LEFT", 540, 0)
  AttachTooltip(torchPreview, "Show the relight button for 12 seconds so you can Shift+Drag it to a comfortable spot (Right-click to close).")

  local torchReset = Button(torchSection, "Reset", 62, function()
    if ns.Torch then ns.Torch:ResetPosition() end
  end)
  torchReset:SetPoint("LEFT", torchPreview, "RIGHT", 6, 0)
  AttachTooltip(torchReset, "Reset the torch relight button back to its default screen position.")

  local torchStatus = Text(torchSection, 11, C.INK_MUTED)
  torchStatus:SetPoint("TOPLEFT", torchOn, "BOTTOMLEFT", 2, -6)
  torchStatus:SetWidth(676)

  local TORCH_IGNORE_KEYS = {
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true,
    LALT = true, RALT = true, LMETA = true, RMETA = true, UNKNOWN = true,
  }
  local TORCH_MOUSE_MAP = {
    MiddleButton = "BUTTON3",
    Button4 = "BUTTON4",
    Button5 = "BUTTON5",
  }
  local torchCapturing = false

  local function TorchModPrefix()
    local p = ""
    if IsAltKeyDown and IsAltKeyDown() then p = p .. "ALT-" end
    if IsControlKeyDown and IsControlKeyDown() then p = p .. "CTRL-" end
    if IsShiftKeyDown and IsShiftKeyDown() then p = p .. "SHIFT-" end
    return p
  end

  local function RefreshTorchSection()
    local has = ns.Torch and ns.Torch:HasTorch() or false
    torchSection:SetShown(has)
    if not has then return end
    local on = ns.db and ns.db.torchHelper and true or false
    torchNight:SetEnabled(on)
    torchNight:SetAlpha(on and 1 or 0.45)
    if not torchCapturing and ns.Torch then
      torchKeyBtn:SetText(ns.Torch:FormatKey(ns.Torch:GetBinding()))
    end
    torchStatus:SetText(ns.Torch and ns.Torch:StatusText() or "")
  end

  local function StopTorchCapture()
    if not torchCapturing then return end
    torchCapturing = false
    pcall(itemsPage.UnregisterEvent, itemsPage, "PLAYER_REGEN_DISABLED")
    torchKeyBtn:SetScript("OnKeyDown", nil)
    torchKeyBtn:SetScript("OnMouseWheel", nil)
    torchKeyBtn:EnableKeyboard(false)
    torchKeyBtn:EnableMouseWheel(false)
    if not InCombatLockdown() and torchKeyBtn.SetPropagateKeyboardInput then
      pcall(torchKeyBtn.SetPropagateKeyboardInput, torchKeyBtn, true)
    end
    RefreshTorchSection()
  end

  local function OnTorchKeyDown(self, key)
    if not torchCapturing then
      self:SetScript("OnKeyDown", nil)
      self:EnableKeyboard(false)
      if not InCombatLockdown() and self.SetPropagateKeyboardInput then
        pcall(self.SetPropagateKeyboardInput, self, true)
      end
      return
    end
    if key == "ESCAPE" then
      StopTorchCapture()
      return
    end
    if TORCH_IGNORE_KEYS[key] then return end
    if ns.Torch then ns.Torch:SetBinding(TorchModPrefix() .. key) end
    StopTorchCapture()
  end

  local function OnTorchMouseWheel(self, delta)
    if not torchCapturing then
      self:SetScript("OnMouseWheel", nil)
      self:EnableMouseWheel(false)
      return
    end
    local wheel = delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"
    if ns.Torch then ns.Torch:SetBinding(TorchModPrefix() .. wheel) end
    StopTorchCapture()
  end

  torchKeyBtn:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then
      if torchCapturing then
        StopTorchCapture()
      else
        if ns.Torch then ns.Torch:SetBinding("") end
        RefreshTorchSection()
      end
      return
    end
    if torchCapturing then
      StopTorchCapture()
      return
    end
    if InCombatLockdown() then
      ns.Print("Cannot change torch keybind while in combat.")
      return
    end
    torchCapturing = true
    torchKeyBtn:SetText("Press a key...")
    torchKeyBtn:SetScript("OnKeyDown", OnTorchKeyDown)
    torchKeyBtn:SetScript("OnMouseWheel", OnTorchMouseWheel)
    torchKeyBtn:EnableKeyboard(true)
    torchKeyBtn:EnableMouseWheel(true)
    if torchKeyBtn.SetPropagateKeyboardInput then
      pcall(torchKeyBtn.SetPropagateKeyboardInput, torchKeyBtn, false)
    end
    pcall(itemsPage.RegisterEvent, itemsPage, "PLAYER_REGEN_DISABLED")
  end)

  torchKeyBtn:HookScript("OnMouseDown", function(_, mouseBtn)
    if not torchCapturing then return end
    local mapped = TORCH_MOUSE_MAP[mouseBtn]
    if mapped and ns.Torch then
      ns.Torch:SetBinding(TorchModPrefix() .. mapped)
      StopTorchCapture()
    end
  end)

  torchOn:HookScript("OnClick", RefreshTorchSection)
  torchNight:HookScript("OnClick", RefreshTorchSection)

  function torchSection:Refresh()
    RefreshTorchSection()
  end
  Track(torchSection)

  itemsPage:HookScript("OnShow", function()
    if ns.Torch then ns.Torch:SetOptionsOpen(true) end
    RefreshTorchSection()
  end)
  itemsPage:HookScript("OnHide", function()
    StopTorchCapture()
    if ns.Torch then ns.Torch:SetOptionsOpen(false) end
  end)
  hostFrame:HookScript("OnHide", StopTorchCapture)
  itemsPage:HookScript("OnEvent", function(_, ev)
    if ev == "PLAYER_REGEN_DISABLED" then StopTorchCapture() end
  end)

  if ns.Torch then
    ns.Torch.OnStateChanged = function()
      if hostFrame and hostFrame:IsShown() and itemsPage:IsShown() then
        RefreshTorchSection()
      end
    end
  end
end

local function BuildNemesisPage(nemTab, Track)
  local nemLedgerSlot = CreateFrame("Frame", nil, nemTab)
  nemLedgerSlot:SetAllPoints()
  if ns.Nemesis and ns.Nemesis.Main then
    ns.Nemesis.Main:Mount(nemLedgerSlot)
  end

  local nemSetTop = CreateFrame("Frame", nil, nemTab)
  nemSetTop:SetPoint("TOPLEFT", 0, 0)
  nemSetTop:SetPoint("TOPRIGHT", -160, 0)
  nemSetTop:SetHeight(36)
  nemSetTop:Hide()

  local nemEnable = Track(LightCheck(nemSetTop, "Enable Nemesis tracking", "nemesisEnabled",
    "Track enemy players who kill you in world PvP, mark known rivals on nameplates, and alert you when they appear. Turning this off unregisters all Nemesis game events."))
  nemEnable:SetPoint("TOPLEFT", 8, -6)

  local nemUI = ns.Nemesis and ns.Nemesis.UI
  local nemSetFooter = nemUI and nemUI.Section and nemUI.Section(nemTab) or Section(nemTab, C.SECTION)
  nemSetFooter:SetPoint("BOTTOMLEFT", 0, 0)
  nemSetFooter:SetPoint("BOTTOMRIGHT", 0, 0)
  nemSetFooter:SetHeight(36)
  nemSetFooter:Hide()

  local nemFooterText = nemUI and nemUI.Text and nemUI.Text(nemSetFooter, 12, "LIGHT_TEXT") or Text(nemSetFooter, 12, C.LIGHT_TEXT)
  nemFooterText:SetPoint("LEFT", 12, 0)

  local addTargetNem = Button(nemSetFooter, "Add Target", 96, function()
    if ns.Nemesis and ns.Nemesis.Commands then ns.Nemesis.Commands:AddTarget(false) end
  end)
  addTargetNem:SetPoint("RIGHT", -8, 0)
  AttachTooltip(addTargetNem, "Add your current target (an enemy-faction player) to the ledger.")
  local testNem = Button(nemSetFooter, "Test Alert", 86, function()
    if ns.Nemesis and ns.Nemesis.Alerts then ns.Nemesis.Alerts:Test() end
  end)
  testNem:SetPoint("RIGHT", addTargetNem, "LEFT", -6, 0)

  local function RefreshNemesisFooter()
    if not (nemFooterText and ns.Nemesis and ns.Nemesis.char and ns.Nemesis.Ledger) then return end
    local t = ns.Nemesis.Ledger:Totals()
    local fmt = (ns.Nemesis.L and ns.Nemesis.L["Killed you: %d     Revenge kills: %d     Enemies: %d"])
      or "Killed you: %d     Revenge kills: %d     Enemies: %d"
    nemFooterText:SetText(string.format(fmt, t.deaths, t.revenge, t.enemies))
  end

  local nemSetPage = Page(nemTab)
  nemSetPage:SetPoint("TOPLEFT", 0, -38)
  nemSetPage:SetPoint("BOTTOMRIGHT", nemSetFooter, "TOPRIGHT", 0, 6)
  nemSetPage:Hide()

  local nemBody = CreateFrame("Frame", nil, nemSetPage)
  nemBody:SetAllPoints()

  local function SyncNemesisAlpha()
    local on = ns.db and ns.db.nemesisEnabled ~= false
    nemBody:SetAlpha(on and 1 or 0.45)
  end
  nemEnable:HookScript("OnClick", SyncNemesisAlpha)

  Heading(nemBody, "Alerts & Markers", 18, -14, 326)
  local leftChecks = {
    { key = "proximityAlerts", text = "Enable proximity alerts" },
    { key = "alertSound", text = "Play alert sound" },
    { key = "centerAlert", text = "Show center-screen alert" },
    { key = "nameplateMarkers", text = "Mark known enemies on nameplates" },
    { key = "strongSoundBloodNemesis", text = "Stronger sound for pinned Blood Nemesis" },
    { key = "animations", text = "Animations" },
  }
  for i, def in ipairs(leftChecks) do
    local cb = Track(NemCheck(nemBody, def.text, def.key, def.tip))
    cb:SetPoint("TOPLEFT", 18, -40 - (i - 1) * 24)
  end

  Heading(nemBody, "Tracking & Zones", 374, -14, 326)
  local rightChecks = {
    { key = "trackRevenge", text = "Track revenge kills" },
    { key = "autoRecordHigh", text = "Auto-record likely killers",
      tip = "When exactly one enemy player was targeting you as you died, record them automatically as your likely killer." },
    { key = "includeUncertain", text = "Include uncertain killer attribution",
      tip = "When only one possible killer is known but the evidence is weak, record them without asking." },
    { key = "excludeBattlegrounds", text = "Exclude battlegrounds" },
    { key = "includeSpecialZones", text = "Include special PvP zones",
      tip = "Count deaths in free-for-all or special combat zones." },
  }
  for i, def in ipairs(rightChecks) do
    local cb = Track(NemCheck(nemBody, def.text, def.key, def.tip))
    cb:SetPoint("TOPLEFT", 374, -40 - (i - 1) * 24)
  end

  Heading(nemBody, "Tuning", 18, -202, 682)
  local cdStep = Track(NemStepper(nemBody, "Alert cooldown", 10, 600, 10, "alertCooldown", "%d sec", 316))
  cdStep:SetPoint("TOPLEFT", 20, -228)
  local durStep = Track(NemStepper(nemBody, "Alert duration", 2, 10, 1, "alertDuration", "%d sec", 316))
  durStep:SetPoint("TOPLEFT", 376, -228)

  local scaleStep = Track(NemStepper(nemBody, "Alert & prompt scale", 0.7, 1.5, 0.05, "uiScale", "%.2f", 316))
  scaleStep:SetPoint("TOPLEFT", 20, -256)
  local histStep = Track(NemStepper(nemBody, "History per enemy", 10, 200, 10, "historyLimit", "%d", 316))
  histStep:SetPoint("TOPLEFT", 376, -256)

  local rankRow = CreateFrame("Frame", nil, nemBody)
  rankRow:SetSize(316, 24)
  rankRow:SetPoint("TOPLEFT", 20, -284)
  local rankLabel = Text(rankRow, 12, C.INK)
  rankLabel:SetPoint("LEFT")
  rankLabel:SetText("Minimum alert rank")
  local rankOpts = {}
  if ns.Nemesis and ns.Nemesis.Const and ns.Nemesis.Const.RANKS then
    for _, r in ipairs(ns.Nemesis.Const.RANKS) do
      rankOpts[#rankOpts + 1] = { value = r.key, text = r.label }
    end
  end
  if ns.Nemesis and ns.Nemesis.UI and ns.Nemesis.UI.Choice then
    local rank = Track(ns.Nemesis.UI.Choice(rankRow, 136, rankOpts,
      function()
        return ns.Nemesis.settings and ns.Nemesis.settings.minAlertRank or "ENEMY"
      end,
      function(v)
        if ns.Nemesis.settings then
          ns.Nemesis.settings.minAlertRank = v
          ns.Nemesis:Fire("SETTINGS_CHANGED")
        end
      end))
    rank:SetPoint("RIGHT")
  end

  local nemTip = Text(nemBody, 11, C.INK_MUTED)
  nemTip:SetPoint("TOPLEFT", 20, -322)
  nemTip:SetWidth(676)
  nemTip:SetSpacing(2)
  nemTip:SetText("Use the Ledger | Settings toggle at top-right, right-click the minimap button, or type /nemesis to view rivals.\nAlerts only fire for enemies the game itself shows you (nameplates, target). Arsenal Forever never estimates distance to hidden enemies.")

  -- Elevated top-right Ledger | Settings segmented pill
  local pill = CreateFrame("Frame", nil, nemTab, "BackdropTemplate")
  pill:SetSize(148, 24)
  pill:SetPoint("TOPRIGHT", -4, -6)
  pill:SetFrameLevel(nemTab:GetFrameLevel() + 12)
  pill:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  pill:SetBackdropColor(0.08, 0.06, 0.06, 0.95)
  pill:SetBackdropBorderColor(0.35, 0.28, 0.20, 0.9)

  local function PillBtn(text, xOffset, mode)
    local b = CreateFrame("Button", nil, pill, "BackdropTemplate")
    b:SetSize(71, 20)
    b:SetPoint("LEFT", xOffset, 0)
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    b.label = Text(b, 11, C.TAB_TEXT, false, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    function b:SetActive(on)
      if on then
        self:SetBackdropColor(C.TAB_ACTIVE[1], C.TAB_ACTIVE[2], C.TAB_ACTIVE[3], 1)
        self:SetBackdropBorderColor(C.GOLD[1], C.GOLD[2], C.GOLD[3], 0.85)
        self.label:SetTextColor(C.TAB_TEXT_ACTIVE[1], C.TAB_TEXT_ACTIVE[2], C.TAB_TEXT_ACTIVE[3])
      else
        self:SetBackdropColor(0, 0, 0, 0)
        self:SetBackdropBorderColor(0, 0, 0, 0)
        self.label:SetTextColor(C.TAB_TEXT[1], C.TAB_TEXT[2], C.TAB_TEXT[3])
      end
    end
    b:SetScript("OnClick", function() if setNemView then setNemView(mode) end end)
    return b
  end
  local pillLedger = PillBtn("Ledger", 2, "ledger")
  local pillSettings = PillBtn("Settings", 75, "settings")

  setNemView = function(mode)
    nemView = mode == "settings" and "settings" or "ledger"
    local isSet = nemView == "settings"
    nemLedgerSlot:SetShown(not isSet)
    nemSetTop:SetShown(isSet)
    nemSetPage:SetShown(isSet)
    nemSetFooter:SetShown(isSet)
    if isSet then RefreshNemesisFooter() end
    pillLedger:SetActive(not isSet)
    pillSettings:SetActive(isSet)
  end

  return SyncNemesisAlpha, RefreshNemesisFooter
end

local function BuildHunterPage(hunterPage, Track, hostFrame)
  local h = Heading(hunterPage, "Smart Pet Autocast", 18, -14, 682)

  local growlPvP = Track(Check(hunterPage, "Auto-disable Growl in Battlegrounds & Arenas", "hunterGrowlOffPvP",
    "Automatically turns Growl autocast off out of combat when you enter a Battleground or Arena, or summon a pet there."))
  growlPvP:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -10)

  local growlInst = Track(Check(hunterPage, "Auto-disable Growl in Dungeons & Raids", "hunterGrowlOffInstance",
    "Automatically turns Growl autocast off out of combat inside party, raid, or scenario instances."))
  growlInst:SetPoint("LEFT", growlPvP, "LEFT", 356, 0)

  local growlWorld = Track(Check(hunterPage, "Auto-enable Growl in Open World", "hunterGrowlOnWorld",
    "Automatically turns Growl autocast back on out of combat when returning to the Open World for solo play."))
  growlWorld:SetPoint("TOPLEFT", growlPvP, "BOTTOMLEFT", 0, -8)

  local biteClaw = Track(Check(hunterPage, "Run Bite & Claw together in PvP & Dungeons", "hunterBiteClawPvP",
    "Automatically turns both Bite and Claw autocast on in Battlegrounds, Arenas, and Dungeons for maximum focus dumping into DPS."))
  biteClaw:SetPoint("LEFT", growlWorld, "LEFT", 356, 0)

  local growlWarn = Track(Check(hunterPage, "Warn if Growl is active in PvP or Dungeons", "hunterGrowlWarn",
    "Shows a warning banner if your pet has Growl active in PvP or Dungeons (for example when summoned mid-combat, or if auto-disable is off or blocked)."))
  growlWarn:SetPoint("TOPLEFT", growlWorld, "BOTTOMLEFT", 0, -8)

  local testWarn = Button(hunterPage, "Test Warning", 110, function()
    if ns.Hunter then ns.Hunter:TestGrowlWarn() end
  end)
  testWarn:SetPoint("LEFT", growlWarn, "LEFT", 356, 0)

  local hunterStatus = Text(hunterPage, 11, C.INK_MUTED)
  hunterStatus:SetPoint("TOPLEFT", growlWarn, "BOTTOMLEFT", 2, -10)
  hunterStatus:SetWidth(672)
  hunterStatus:SetSpacing(2)
  function hunterStatus:Refresh()
    self:SetText(ns.Hunter and ns.Hunter:StatusText() or "")
  end
  Track(hunterStatus)

  local hunterNote = Text(hunterPage, 11, C.INK_MUTED)
  hunterNote:SetPoint("TOPLEFT", hunterStatus, "BOTTOMLEFT", 0, -6)
  hunterNote:SetWidth(672)
  hunterNote:SetSpacing(2)
  hunterNote:SetText("Checks pet autocast out of combat on zone or pet changes; flashes a warning in combat if Growl is on (/af hunterdebug).")

  h = Heading(hunterPage, "Instant Pet Control Keybinds", 18, -196, 682)

  local bindHint = Text(hunterPage, 11, C.INK_MUTED)
  bindHint:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 2, -8)
  bindHint:SetWidth(672)
  bindHint:SetSpacing(2)
  bindHint:SetText("Click a slot, then press any key, mouse button, or Shift+Scroll. Esc cancels; Right-click clears.")

  local IGNORE_KEYS = {
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true,
    LALT = true, RALT = true, LMETA = true, RMETA = true, UNKNOWN = true,
  }
  local MOUSE_MAP = {
    MiddleButton = "BUTTON3",
    Button4 = "BUTTON4",
    Button5 = "BUTTON5",
  }

  local activeCapture
  local bindBtns = {}
  local bindStatus

  local function ModPrefix()
    local p = ""
    if IsAltKeyDown and IsAltKeyDown() then p = p .. "ALT-" end
    if IsControlKeyDown and IsControlKeyDown() then p = p .. "CTRL-" end
    if IsShiftKeyDown and IsShiftKeyDown() then p = p .. "SHIFT-" end
    return p
  end

  local function RefreshBindUI()
    for _, b in ipairs(bindBtns) do b:Refresh() end
    if bindStatus then bindStatus:Refresh() end
  end

  local function StopCapture()
    if not activeCapture then return end
    local b = activeCapture
    activeCapture = nil
    pcall(hunterPage.UnregisterEvent, hunterPage, "PLAYER_REGEN_DISABLED")
    b:SetScript("OnKeyDown", nil)
    b:SetScript("OnMouseWheel", nil)
    b:EnableKeyboard(false)
    b:EnableMouseWheel(false)
    if not InCombatLockdown() and b.SetPropagateKeyboardInput then
      pcall(b.SetPropagateKeyboardInput, b, true)
    end
    b:Refresh()
  end

  local function OnBindKeyDown(self, key)
    if activeCapture ~= self then
      self:SetScript("OnKeyDown", nil)
      self:EnableKeyboard(false)
      if not InCombatLockdown() and self.SetPropagateKeyboardInput then
        pcall(self.SetPropagateKeyboardInput, self, true)
      end
      return
    end
    if key == "ESCAPE" then
      StopCapture()
      return
    end
    if IGNORE_KEYS[key] then return end
    if ns.Hunter then ns.Hunter:SetBinding(self.bindKey, ModPrefix() .. key) end
    StopCapture()
    RefreshBindUI()
  end

  local function OnBindMouseWheel(self, delta)
    if activeCapture ~= self then
      self:SetScript("OnMouseWheel", nil)
      self:EnableMouseWheel(false)
      return
    end
    local wheel = delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"
    if ns.Hunter then ns.Hunter:SetBinding(self.bindKey, ModPrefix() .. wheel) end
    StopCapture()
    RefreshBindUI()
  end

  local function StartCapture(btn)
    if InCombatLockdown() then
      ns.Print("Cannot change pet keybinds while in combat.")
      return
    end
    if activeCapture then StopCapture() end
    activeCapture = btn
    btn:SetText("Press a key...")
    btn:SetScript("OnKeyDown", OnBindKeyDown)
    btn:SetScript("OnMouseWheel", OnBindMouseWheel)
    btn:EnableKeyboard(true)
    btn:EnableMouseWheel(true)
    if btn.SetPropagateKeyboardInput then
      pcall(btn.SetPropagateKeyboardInput, btn, false)
    end
    pcall(hunterPage.RegisterEvent, hunterPage, "PLAYER_REGEN_DISABLED")
  end

  hunterPage:HookScript("OnHide", StopCapture)
  hostFrame:HookScript("OnHide", StopCapture)
  hunterPage:HookScript("OnEvent", function(_, ev)
    if ev == "PLAYER_REGEN_DISABLED" then StopCapture() end
  end)

  local bindPositions = {
    { 18, -246 }, { 374, -246 },
    { 18, -276 }, { 374, -276 },
  }
  local actions = ns.Hunter and ns.Hunter:GetBindActions() or {}
  for i, def in ipairs(actions) do
    local pos = bindPositions[i]
    local row = CreateFrame("Frame", nil, hunterPage)
    row:SetSize(326, 24)
    row:SetPoint("TOPLEFT", pos[1], pos[2])

    local lbl = Text(row, 12, C.INK)
    lbl:SetPoint("LEFT")
    lbl:SetText(def.label)

    local btn = Button(row, "", 144, nil, 22)
    btn:SetPoint("RIGHT")
    btn.bindKey = def.key
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:EnableKeyboard(false)
    btn:EnableMouseWheel(false)
    if btn.SetPropagateKeyboardInput then
      pcall(btn.SetPropagateKeyboardInput, btn, true)
    end
    AttachTooltip(btn, def.tip)

    function btn:Refresh()
      if activeCapture == self then return end
      self:SetText(ns.Hunter and ns.Hunter:FormatKey(ns.Hunter:GetBinding(def.key)) or "")
    end

    btn:SetScript("OnClick", function(self, mouseBtn)
      if mouseBtn == "RightButton" then
        if activeCapture == self then
          StopCapture()
        else
          if ns.Hunter then ns.Hunter:SetBinding(def.key, "") end
          RefreshBindUI()
        end
      else
        if activeCapture == self then
          StopCapture()
        else
          StartCapture(self)
        end
      end
    end)
    btn:HookScript("OnMouseDown", function(self, mouseBtn)
      if activeCapture ~= self then return end
      local mapped = MOUSE_MAP[mouseBtn]
      if mapped then
        if ns.Hunter then ns.Hunter:SetBinding(def.key, ModPrefix() .. mapped) end
        StopCapture()
        RefreshBindUI()
      end
    end)

    bindBtns[#bindBtns + 1] = Track(btn)
  end

  local clearBindsBtn = Button(hunterPage, "Clear All", 110, function()
    StopCapture()
    if ns.Hunter then ns.Hunter:ClearAllBindings() end
    RefreshBindUI()
  end)
  clearBindsBtn:SetPoint("TOPLEFT", 590, -312)

  local presetBtn = Button(hunterPage, "Defaults", 110, function()
    StopCapture()
    if ns.Hunter then ns.Hunter:ApplyShiftScrollPreset() end
    RefreshBindUI()
  end)
  presetBtn:SetPoint("RIGHT", clearBindsBtn, "LEFT", -8, 0)
  AttachTooltip(presetBtn, "Applies the Shift+Scroll preset: Pet Defensive = Shift+Scroll Up, Passive & Recall = Shift+Scroll Down.")

  bindStatus = Text(hunterPage, 11, C.INK_MUTED)
  bindStatus:SetPoint("LEFT", clearBindsBtn, "LEFT", -572, 0)
  bindStatus:SetWidth(430)
  bindStatus:SetSpacing(2)
  function bindStatus:Refresh()
    self:SetText(ns.Hunter and ns.Hunter:BindSummary() or "")
  end
  Track(bindStatus)

  h = Heading(hunterPage, "Pet Training & Dungeon Helper", 18, -358, 682)

  local trainWarn = Track(Check(hunterPage, "Remind on unspent pet training points", "hunterTrainWarn",
    "Prints a one-time chat reminder whenever your pet has unspent training points and shows live points below."))
  trainWarn:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -10)

  local dungeonHelper = Track(Check(hunterPage, "Show Dungeon Dismiss / Eyes bar", "hunterDungeonHelper",
    "Shows a compact out-of-combat Dismiss Pet & Eyes of the Beast bar inside Dungeons and Raids (Shift+Drag to move, × to hide)."))
  dungeonHelper:SetPoint("LEFT", trainWarn, "LEFT", 356, 0)

  local previewDungeonBtn = Button(hunterPage, "Preview Bar", 110, function()
    if ns.Hunter then ns.Hunter:PreviewDungeonBar() end
  end)
  previewDungeonBtn:SetPoint("TOPLEFT", 590, -418)

  local helperStatus = Text(hunterPage, 11, C.INK_MUTED)
  helperStatus:SetPoint("LEFT", previewDungeonBtn, "LEFT", -572, 0)
  helperStatus:SetWidth(556)
  helperStatus:SetSpacing(2)
  function helperStatus:Refresh()
    self:SetText(ns.Hunter and ns.Hunter:HelperStatusText() or "")
  end
  Track(helperStatus)

  local helperNote = Text(hunterPage, 11, C.INK_MUTED)
  helperNote:SetPoint("TOPLEFT", 20, -448)
  helperNote:SetWidth(676)
  helperNote:SetSpacing(2)
  helperNote:SetText("Shift+Drag the Dungeon bar to move it. Macro targets /click ArsenalForeverDismissBtn and /click ArsenalForeverEyesBtn are always available.")

  if ns.Hunter then
    ns.Hunter.OnStateChanged = function()
      if hostFrame and hostFrame:IsShown() then
        hunterStatus:Refresh()
        RefreshBindUI()
        helperStatus:Refresh()
      end
    end
  end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function Build()
  frame = CreateFrame("Frame", "ArsenalForeverOptions", UIParent, "BackdropTemplate")
  frame:SetSize(740, 640)
  frame:SetPoint("CENTER", 0, 20)
  -- Same strata as ArsenalForeverMapWindow (MEDIUM) with SetToplevel(true) so
  -- whichever window is opened or clicked last rises cleanly to the front.
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ArsenalForeverOptions")
  Window(frame)
  local inset = frame.inset

  -- Header band
  local header = Section(frame, C.SECTION)
  header:SetPoint("TOPLEFT", inset.side, -inset.top)
  header:SetPoint("TOPRIGHT", -inset.side, -inset.top)
  header:SetHeight(58)

  local logo = header:CreateTexture(nil, "ARTWORK")
  logo:SetTexture("Interface\\AddOns\\ArsenalForever\\Media\\minimap", "CLAMP", "CLAMP", "TRILINEAR")
  logo:SetSize(44, 44)
  logo:SetPoint("LEFT", 10, 0)

  local title = Text(header, 22, C.LIGHT_TITLE, true)
  title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -4)
  title:SetText("ARSENAL FOREVER")

  local sub = Text(header, 11, C.LIGHT_TEXT)
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)

  -- Sleek dark-stone tab bar: Combat | World | Maps | Items | Nemesis
  local tabBar = Section(frame, C.TAB_BAR)
  tabBar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
  tabBar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -4)
  tabBar:SetHeight(34)

  local pages = {}
  local function NewPage()
    local p = Page(frame)
    p:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -6)
    p:SetPoint("BOTTOMRIGHT", -inset.side, inset.bottom)
    p:Hide()
    pages[#pages + 1] = p
    return p
  end

  frame.controls = {}
  local headerControls = {}
  local pageControls = {}
  local builtPages = {}
  local function MakeTracker(list)
    return function(c)
      frame.controls[#frame.controls + 1] = c
      list[#list + 1] = c
      return c
    end
  end
  local TrackHeader = MakeTracker(headerControls)

  local mini = TrackHeader(LightCheck(header, "Minimap button", "minimapButton",
    "The Arsenal Forever button on the minimap. Hidden, open settings with /af or the ledger with /nemesis."))
  mini:SetPoint("RIGHT", header, "RIGHT", -114, 0)
  sub:SetPoint("RIGHT", mini, "LEFT", -12, 0)
  sub:SetWordWrap(false)
  frame.subtitle = sub

  -- Allocate lightweight empty page shells; widgets build lazily on first tab open.
  local refreshMapState, SyncNemesisAlpha, RefreshNemesisFooter
  for i = 1, #TAB_DEFS do
    if i == NEMESIS_TAB then
      local nemTab = CreateFrame("Frame", nil, frame)
      nemTab:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -4)
      nemTab:SetPoint("BOTTOMRIGHT", -inset.side, inset.bottom)
      nemTab:Hide()
      pages[i] = nemTab
    else
      NewPage()
    end
    pageControls[i] = {}
  end

  if ns.WorldMap then
    ns.WorldMap.OnStateChanged = function()
      if frame and frame:IsShown() and refreshMapState then
        refreshMapState()
      end
    end
  end

  local function EnsurePage(i)
    if builtPages[i] then return end
    builtPages[i] = true
    local TrackPage = MakeTracker(pageControls[i])
    if i == 1 then
      unlockBtn = BuildCombatPage(pages[i], TrackPage)
    elseif i == 2 then
      BuildWorldPage(pages[i], TrackPage)
    elseif i == 3 then
      refreshMapState = BuildMapsPage(pages[i], TrackPage)
    elseif i == 4 then
      BuildItemsPage(pages[i], TrackPage, frame)
    elseif i == NEMESIS_TAB then
      SyncNemesisAlpha, RefreshNemesisFooter = BuildNemesisPage(pages[i], TrackPage)
      if setNemView then setNemView(nemView) end
    elseif HAS_HUNTER and i == 6 then
      BuildHunterPage(pages[i], TrackPage, frame)
    end
  end

  local function RefreshPageControls(i)
    local list = pageControls[i]
    if list then
      for _, c in ipairs(list) do c:Refresh() end
    end
    if i == 1 and unlockBtn then
      unlockBtn:SetText(ns:IsUnlocked() and "Lock indicator" or "Unlock to move")
    elseif i == 3 and refreshMapState then
      refreshMapState()
    elseif i == NEMESIS_TAB then
      if SyncNemesisAlpha then SyncNemesisAlpha() end
      if RefreshNemesisFooter then RefreshNemesisFooter() end
      if setNemView then setNemView(nemView) end
    end
  end

  local tabs = {}
  selectTab = function(which)
    which = ResolveTab(which)
    currentTab = which
    EnsurePage(which)
    for i, p in ipairs(pages) do p:SetShown(i == which) end
    for i, b in ipairs(tabs) do b:SetActive(i == which) end
    if frame:IsShown() then
      RefreshPageControls(which)
    end
  end

  local lastLeft, lastRight
  for i, def in ipairs(TAB_DEFS) do
    local isRight = def.align == "RIGHT"
    local showSep = isRight and (lastRight ~= nil) or (not isRight and lastLeft ~= nil)
    local b = SleekTab(tabBar, def.label, def.w, function()
      if i == NEMESIS_TAB and setNemView then setNemView("ledger") end
      selectTab(i)
    end, showSep)
    if isRight then
      if not lastRight then
        b:SetPoint("RIGHT", -6, 0)
      else
        b:SetPoint("RIGHT", lastRight, "LEFT", 0, 0)
      end
      lastRight = b
    else
      if not lastLeft then
        b:SetPoint("LEFT", 6, 0)
      else
        b:SetPoint("LEFT", lastLeft, "RIGHT", 0, 0)
      end
      lastLeft = b
    end
    tabs[i] = b
  end

  if ns.Nemesis then
    ns.Nemesis:Listen("LEDGER_CHANGED", function()
      if frame and frame:IsShown() and currentTab == NEMESIS_TAB and RefreshNemesisFooter then
        RefreshNemesisFooter()
      end
    end)
  end

  selectTab(currentTab)

  frame:SetScript("OnShow", function()
    if frame.subtitle then
      if ns.mapsActive then
        frame.subtitle:SetText("Map features paused while Maps Forever is enabled.")
        frame.subtitle:SetTextColor(C.GOLD[1], C.GOLD[2], C.GOLD[3])
      else
        frame.subtitle:SetText("Combat HUD, world tools, maps, items, and PvP rivalries.")
        frame.subtitle:SetTextColor(C.LIGHT_TEXT[1], C.LIGHT_TEXT[2], C.LIGHT_TEXT[3])
      end
    end
    for _, c in ipairs(headerControls) do c:Refresh() end
    EnsurePage(currentTab)
    RefreshPageControls(currentTab)
  end)
  frame:Hide()
end

function O:RefreshUnlock()
  if frame and unlockBtn then
    unlockBtn:SetText(ns:IsUnlocked() and "Lock indicator" or "Unlock to move")
  end
end

function O:Show(tabKey)
  if not ns.db then return end
  if WantsNemesisSettings(tabKey) then
    nemView = "settings"
  elseif IsNemesisKey(tabKey) then
    nemView = "ledger"
  end
  if tabKey ~= nil then currentTab = ResolveTab(tabKey) end
  if not frame then Build() end
  local wasShown = frame:IsShown()
  if selectTab then selectTab(currentTab) end
  if wasShown and currentTab == NEMESIS_TAB and setNemView then setNemView(nemView) end
  frame:Show()
  if frame.Raise then frame:Raise() end
end

function O:Hide()
  if frame then frame:Hide() end
end

function O:IsShowing(tabKey)
  return frame and frame:IsShown() and (tabKey == nil or ResolveTab(tabKey) == currentTab) or false
end

function O:Toggle(tabKey)
  local targetTab = tabKey ~= nil and ResolveTab(tabKey) or nil
  local sameView = targetTab ~= NEMESIS_TAB
    or (WantsNemesisSettings(tabKey) and nemView == "settings")
    or (not WantsNemesisSettings(tabKey) and nemView == "ledger")
  if frame and frame:IsShown() and (tabKey == nil or (targetTab == currentTab and sameView)) then
    frame:Hide()
  else
    self:Show(tabKey)
  end
end
