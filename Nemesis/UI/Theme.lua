-- ArsenalForever/Nemesis - Theme
-- Unified theme engine plus a small widget factory. View code only ever asks
-- for semantic tokens (PRIMARY, ACCENT, PARCHMENT...), never literal colors.

local ADDON, root = ...
local ns = root.Nemesis
local L = ns.L

local Theme = {}
ns.Theme = Theme

local UI = {}
ns.UI = UI

local function RGB(hex)
  return {
    tonumber(hex:sub(1, 2), 16) / 255,
    tonumber(hex:sub(3, 4), 16) / 255,
    tonumber(hex:sub(5, 6), 16) / 255,
  }
end

-- Only native client textures plus the Arsenal Forever emblem are referenced.
-- Style: dark metal window chrome, aged-parchment pages with dark-ink text
-- and Morpheus headings, dark crimson sections with light tan text, and gold accents.
local PALETTE = {
  colors = {
    PRIMARY = RGB("7B1E1E"),
    PRIMARY_BRIGHT = RGB("A12525"),
    ACCENT = RGB("E7C45B"),
    BUTTON_TEXT = RGB("F2DA8C"),
    RULE = RGB("7B1E1E"),
    RULE_DARK = RGB("C9A54A"),
    WINDOW_BG = RGB("141212"),
    SECTION = RGB("210D0D"),
    BORDER = RGB("4A3020"),
    PARCHMENT = RGB("E6CF9C"),
    PARCHMENT_EDGE = RGB("593B17"),
    PARCHMENT_DARK = RGB("D8BC86"),
    INK = RGB("24170B"),
    INK_MUTED = RGB("5C4630"),
    TITLE = RGB("1F130A"),
    TEXT = RGB("2E1F10"),
    TEXT_MUTED = RGB("5C4630"),
    LIGHT_TITLE = RGB("E8D4A1"),
    LIGHT_TEXT = RGB("D9C7A0"),
    LIGHT_MUTED = RGB("A08F70"),
    HOSTILE = RGB("B52B2B"),
    HIGHLIGHT = RGB("A12525"),
  },
  textures = {
    EMBLEM = "Interface\\AddOns\\ArsenalForever\\Media\\minimap",
  },
  title = "NEMESIS LEDGER",
}

-- Native parchment atlases to try (verified at runtime with C_Texture.GetAtlasInfo).
-- When none exist, a drawn parchment (base color + darkened edges) is used.
local PARCHMENT_ATLASES = { "QuestBG-Parchment", "QuestDetailsBackgrounds", "Professions-Recipe-Background" }

local SHARED_TEXTURES = {
  WHITE = "Interface\\Buttons\\WHITE8x8",
  EDGE = "Interface\\Tooltips\\UI-Tooltip-Border",
  DIALOG_EDGE = "Interface\\DialogFrame\\UI-DialogBox-Border",
  ROCK = "Interface\\FrameGeneral\\UI-Background-Rock",
  SKULL = "Interface\\AddOns\\ArsenalForever\\Media\\nemesis-skull",
  PIN = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1",
  SWORDS = "Interface\\WorldStateFrame\\CombatSwords",
  HELMET = "Interface\\AddOns\\ArsenalForever\\Media\\minimap",
}

-- Retail metal window chrome, applied with NineSliceUtil when the client has it.
local CHROME_LAYOUTS = { "ButtonFrameTemplateNoPortrait", "PortraitFrameTemplateMinimizable" }

-- Rank colors are tuned to read on both parchment and the dark hate-bar trough.
-- ENEMY borrows the hostile-faction accent from the active palette.
local RANK_COLORS = {
  STRANGER = RGB("767066"),
  HATED = RGB("C46A12"),
  RIVAL = RGB("C8461A"),
  ARCHENEMY = RGB("B52020"),
  NEMESIS = RGB("9E1212"),
  BLOOD_NEMESIS = RGB("7A0000"),
}

local SOUNDS = {
  NEMESIS_ALERT = { kit = "RAID_WARNING", id = 8959 },
  NEMESIS_ALERT_STRONG = { kit = "ALARM_CLOCK_WARNING_3", id = 12889 },
  DEATH_RECORDED = { kit = "IG_QUEST_FAILED", id = 847 },
  REVENGE = { kit = "READY_CHECK", id = 8960 },
}

function Theme:Resolve() end

function Theme:Palette()
  return PALETTE
end

function Theme:GetColor(token)
  return PALETTE.colors[token] or { 1, 1, 1 }
end

function Theme:GetRankColor(rankKey)
  if rankKey == "ENEMY" then return self:GetColor("HOSTILE") end
  return RANK_COLORS[rankKey] or RANK_COLORS.STRANGER
end

function Theme:GetTexture(key)
  return PALETTE.textures[key] or SHARED_TEXTURES[key]
end

function Theme:GetTitle()
  return L[PALETTE.title]
end

function Theme:GetSound(key)
  local s = SOUNDS[key]
  if not s then return nil end
  return (SOUNDKIT and SOUNDKIT[s.kit]) or s.id
end

function Theme:PlaySound(key)
  if not ns.settings.alertSound then return end
  local id = self:GetSound(key)
  if id then pcall(PlaySound, id, "Master") end
end

---------------------------------------------------------------------------
-- Widget factory
---------------------------------------------------------------------------
local SERIF = "Fonts\\MORPHEUS.TTF"
local SANS = "Fonts\\FRIZQT__.TTF"

-- Ink on parchment has no drop shadow (quest-log look); light text on
-- dark sections and buttons keeps one for contrast.
local SHADOWED = { BUTTON_TEXT = true, LIGHT_TITLE = true, LIGHT_TEXT = true, LIGHT_MUTED = true }

local fontCache = {}
function UI.Font(size, serif, flags, shadow)
  local key = (serif and "S" or "N") .. size .. (flags or "") .. (shadow and "s" or "")
  if not fontCache[key] then
    local f = CreateFont("ArsenalForeverNemesisFont" .. key)
    f:SetFont(serif and SERIF or SANS, size, flags or "")
    if shadow then
      f:SetShadowColor(0, 0, 0, 0.85)
      f:SetShadowOffset(1, -1)
    else
      f:SetShadowOffset(0, 0)
    end
    fontCache[key] = f
  end
  return fontCache[key]
end

function UI.SetColor(region, token, alpha)
  local c = type(token) == "table" and token or Theme:GetColor(token)
  if region.SetTextColor then
    region:SetTextColor(c[1], c[2], c[3], alpha or 1)
  else
    region:SetVertexColor(c[1], c[2], c[3], alpha or 1)
  end
end

function UI.Text(parent, size, token, serif, justify, flags)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFontObject(UI.Font(size or 12, serif, flags, SHADOWED[token or "TEXT"]))
  UI.SetColor(fs, token or "TEXT")
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

function UI.Backdrop(f, bgToken, bgAlpha, borderToken, borderAlpha, edgeFile, edgeSize)
  if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
  edgeSize = edgeSize or 12
  local inset = math.floor(edgeSize / 4)
  f:SetBackdrop({
    bgFile = SHARED_TEXTURES.WHITE,
    edgeFile = edgeFile or SHARED_TEXTURES.EDGE,
    edgeSize = edgeSize,
    insets = { left = inset, right = inset, top = inset, bottom = inset },
  })
  local bg = Theme:GetColor(bgToken or "PARCHMENT")
  local border = Theme:GetColor(borderToken or "BORDER")
  f:SetBackdropColor(bg[1], bg[2], bg[3], bgAlpha or 0.95)
  f:SetBackdropBorderColor(border[1], border[2], border[3], borderAlpha or 1)
end

local parchmentAtlas
local function FindParchmentAtlas()
  if parchmentAtlas ~= nil then return parchmentAtlas or nil end
  parchmentAtlas = false
  if C_Texture and C_Texture.GetAtlasInfo then
    for _, name in ipairs(PARCHMENT_ATLASES) do
      local ok, info = pcall(C_Texture.GetAtlasInfo, name)
      if ok and info then
        parchmentAtlas = name
        break
      end
    end
  end
  return parchmentAtlas or nil
end

function Theme:ParchmentAtlas()
  return FindParchmentAtlas()
end

local function EdgeShade(parent, point, size, orientation, flip, c, alpha)
  local t = parent:CreateTexture(nil, "BACKGROUND", nil, 2)
  t:SetTexture(SHARED_TEXTURES.WHITE)
  if point == "TOP" or point == "BOTTOM" then
    t:SetPoint(point .. "LEFT")
    t:SetPoint(point .. "RIGHT")
    t:SetHeight(size)
  else
    t:SetPoint("TOP" .. point)
    t:SetPoint("BOTTOM" .. point)
    t:SetWidth(size)
  end
  local dark = CreateColor(c[1], c[2], c[3], alpha)
  local clear = CreateColor(c[1], c[2], c[3], 0)
  -- Gradient min is bottom/left; darken toward the outer edge.
  local ok = pcall(t.SetGradient, t, orientation, flip and dark or clear, flip and clear or dark)
  if not ok then t:SetColorTexture(c[1], c[2], c[3], alpha * 0.4) end
  return t
end

-- Fills `f` (inside `inset` px) with an aged-parchment page: native quest
-- parchment when the client has it, else base color with darkened edges.
function UI.Parchment(f, inset)
  inset = inset or 0
  local page = CreateFrame("Frame", nil, f)
  page:SetPoint("TOPLEFT", inset, -inset)
  page:SetPoint("BOTTOMRIGHT", -inset, inset)
  page:SetFrameLevel(math.max(0, f:GetFrameLevel()))

  local base = page:CreateTexture(nil, "BACKGROUND", nil, 0)
  base:SetAllPoints()
  base:SetColorTexture(1, 1, 1, 1)
  UI.SetColor(base, "PARCHMENT", 1)

  local atlas = FindParchmentAtlas()
  if atlas then
    local art = page:CreateTexture(nil, "BACKGROUND", nil, 1)
    art:SetAllPoints()
    pcall(art.SetAtlas, art, atlas)
  end

  local edge = Theme:GetColor("PARCHMENT_EDGE")
  EdgeShade(page, "TOP", 34, "VERTICAL", false, edge, 0.6)
  EdgeShade(page, "BOTTOM", 34, "VERTICAL", true, edge, 0.6)
  EdgeShade(page, "LEFT", 40, "HORIZONTAL", true, edge, 0.65)
  EdgeShade(page, "RIGHT", 40, "HORIZONTAL", false, edge, 0.65)
  f.page = page
  return page
end

-- Dark window body with retail metal chrome (or a dark dialog border when
-- the NineSlice layouts are unavailable). Sets f.inset = { top, side, bottom }
-- for content placement and returns the title FontString in the title bar.
function UI.Window(f)
  local bg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  bg:SetPoint("TOPLEFT", 3, -3)
  bg:SetPoint("BOTTOMRIGHT", -3, 3)
  bg:SetColorTexture(1, 1, 1, 1)
  UI.SetColor(bg, "WINDOW_BG", 0.97)
  local rock = f:CreateTexture(nil, "BACKGROUND", nil, -7)
  rock:SetAllPoints(bg)
  rock:SetTexture(SHARED_TEXTURES.ROCK, "REPEAT", "REPEAT")
  rock:SetHorizTile(true)
  rock:SetVertTile(true)
  rock:SetVertexColor(0.45, 0.42, 0.40, 0.6)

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

  if applied then
    f.inset = { top = 26, side = 8, bottom = 8 }
  else
    UI.Backdrop(f, "WINDOW_BG", 0, nil, 1, SHARED_TEXTURES.DIALOG_EDGE, 24)
    f:SetBackdropBorderColor(0.6, 0.58, 0.55, 1)
    f.inset = { top = 26, side = 10, bottom = 10 }
  end
  f.chrome = applied

  -- Title lives on its own layer so the chrome border never covers it.
  local titleLayer = CreateFrame("Frame", nil, f)
  titleLayer:SetAllPoints()
  titleLayer:SetFrameLevel(f:GetFrameLevel() + 25)
  local title = UI.Text(titleLayer, 12, "LIGHT_TITLE", false, "CENTER")
  title:SetPoint("TOP", 0, applied and -5 or -9)
  title:SetPoint("LEFT", 40, 0)
  title:SetPoint("RIGHT", -40, 0)
  f.titleText = title
  return title
end

function UI.WindowClose(f, onClick)
  local b = UI.CloseButton(f, onClick)
  b:SetFrameLevel(f:GetFrameLevel() + 30)
  if f.chrome then b:SetPoint("TOPRIGHT", 1, 0) else b:SetPoint("TOPRIGHT", -4, -4) end
  return b
end

-- Aged-parchment page with a thin dark frame (quest-log text area).
function UI.Page(parent)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  f:SetBackdrop({ edgeFile = SHARED_TEXTURES.EDGE, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f:SetBackdropBorderColor(0.12, 0.09, 0.06, 1)
  UI.Parchment(f, 3)
  return f
end

UI.ParchmentPanel = UI.Page

-- Free-standing parchment note with a dark dialog edge (alerts, prompts).
function UI.Note(f)
  if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
  f:SetBackdrop({ edgeFile = SHARED_TEXTURES.DIALOG_EDGE, edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 } })
  f:SetBackdropBorderColor(0.6, 0.58, 0.55, 1)
  UI.Parchment(f, 6)
end

-- Dark band like the quest log's "Rewards" section.
function UI.Section(parent)
  local f = CreateFrame("Frame", nil, parent)
  local bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  bg:SetAllPoints()
  bg:SetColorTexture(1, 1, 1, 1)
  UI.SetColor(bg, "SECTION", 0.92)
  local top = f:CreateTexture(nil, "ARTWORK")
  top:SetColorTexture(1, 1, 1, 1)
  UI.SetColor(top, "RULE_DARK", 0.55)
  top:SetPoint("TOPLEFT")
  top:SetPoint("TOPRIGHT")
  top:SetHeight(1)
  local bottom = f:CreateTexture(nil, "ARTWORK")
  bottom:SetColorTexture(0, 0, 0, 0.8)
  bottom:SetPoint("BOTTOMLEFT")
  bottom:SetPoint("BOTTOMRIGHT")
  bottom:SetHeight(1)
  return f
end

local function AddTooltip(b)
  b:HookScript("OnEnter", function(self)
    if self.tooltip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.tooltip, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Native red panel button (gold text), with a themed fallback.
function UI.Button(parent, text, width, height, onClick)
  local ok, native = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
  if ok and native then
    native:SetSize(width or 100, height or 22)
    native:SetText(text)
    AddTooltip(native)
    if onClick then native:SetScript("OnClick", function(self, ...) onClick(self, ...) end) end
    return native
  end

  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(width or 100, height or 22)
  UI.Backdrop(b, "PRIMARY", 1, "ACCENT", 0.8, nil, 10)
  b.label = UI.Text(b, 11, "BUTTON_TEXT", false, "CENTER")
  b.label:SetPoint("CENTER", 0, 0)
  b.label:SetText(text)
  b:SetScript("OnEnter", function(self)
    local c = Theme:GetColor("PRIMARY_BRIGHT")
    self:SetBackdropColor(c[1], c[2], c[3], 1)
  end)
  b:SetScript("OnLeave", function(self)
    local c = Theme:GetColor("PRIMARY")
    self:SetBackdropColor(c[1], c[2], c[3], 1)
  end)
  AddTooltip(b)
  b:SetScript("OnClick", function(self, ...) if onClick then onClick(self, ...) end end)
  function b:SetText(t) self.label:SetText(t) end
  return b
end

function UI.CloseButton(parent, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelCloseButton")
  b:SetScript("OnClick", onClick or function() parent:Hide() end)
  return b
end

function UI.CheckBox(parent, label, get, set)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  cb.text = UI.Text(cb, 12, "INK")
  cb.text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
  cb.text:SetText(label)
  cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
  function cb:Refresh() self:SetChecked(get() and true or false) end
  cb:Refresh()
  return cb
end

-- Native input box, with a parchment-styled fallback.
function UI.EditBox(parent, width, height, maxLetters)
  local ok, e = pcall(CreateFrame, "EditBox", nil, parent, "InputBoxTemplate")
  if ok and e then
    e:SetSize(width, height or 22)
    e:SetAutoFocus(false)
    e:SetMaxLetters(maxLetters or 255)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return e
  end
  e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  e:SetSize(width, height or 22)
  UI.Backdrop(e, "PARCHMENT_DARK", 1, "BORDER", 0.9, nil, 10)
  e:SetFontObject(UI.Font(12))
  e:SetTextInsets(6, 6, 2, 2)
  e:SetAutoFocus(false)
  e:SetMaxLetters(maxLetters or 255)
  UI.SetColor(e, "INK")
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  return e
end

-- "<label>  [-] value [+]" numeric control.
function UI.Stepper(parent, label, min, max, step, get, set, fmt)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(260, 24)
  f.label = UI.Text(f, 12, "INK")
  f.label:SetPoint("LEFT")
  f.label:SetText(label)
  f.value = UI.Text(f, 12, "INK", false, "CENTER")
  f.value:SetWidth(64)
  local minus = UI.Button(f, "-", 24, 22)
  local plus = UI.Button(f, "+", 24, 22)
  plus:SetPoint("RIGHT")
  f.value:SetPoint("RIGHT", plus, "LEFT", -10, 0)
  minus:SetPoint("RIGHT", f.value, "LEFT", -10, 0)
  function f:Refresh() self.value:SetText(string.format(fmt or "%s", get())) end
  local function Bump(d)
    local v = ns.Clamp(get() + d, min, max)
    v = math.floor(v / step + 0.5) * step
    set(v)
    f:Refresh()
  end
  minus:SetScript("OnClick", function() Bump(-step) end)
  plus:SetScript("OnClick", function() Bump(step) end)
  f:Refresh()
  return f
end

-- Choice control: the native retail dropdown (arrow + menu anchored below the
-- button). Falls back to a button that cycles through the options.
-- options = { { value = x, text = "..." }, ... } or a function returning that.
function UI.Choice(parent, width, options, get, set)
  local function Opts()
    return type(options) == "function" and options() or options
  end

  local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  if ok and dd and dd.SetupMenu then
    dd:SetWidth(width)
    dd:SetupMenu(function(_, root)
      for _, o in ipairs(Opts()) do
        root:CreateRadio(o.text, function() return get() == o.value end, function() set(o.value) end)
      end
    end)
    -- Regenerates the menu so the shown text (and dynamic options) stay current.
    function dd:Refresh()
      if self.GenerateMenu then self:GenerateMenu() end
    end
    return dd
  end

  local b = UI.Button(parent, "", width, 22)
  local function TextFor(v)
    for _, o in ipairs(Opts()) do if o.value == v then return o.text end end
    return tostring(v)
  end
  function b:Refresh() self:SetText(TextFor(get())) end
  b:SetScript("OnClick", function(self)
    local opts = Opts()
    local idx = 1
    for i, o in ipairs(opts) do if o.value == get() then idx = i end end
    set(opts[idx % #opts + 1].value)
    self:Refresh()
  end)
  b:Refresh()
  return b
end

function UI.Divider(parent, token, alpha)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetColorTexture(1, 1, 1, 1)
  UI.SetColor(t, token or "RULE", alpha or 0.6)
  t:SetHeight(1)
  return t
end

-- Icon texture for a rank: skull for Nemesis+, crossed swords for Rival/Archenemy.
function UI.SetRankIcon(tex, rankKey, pinned)
  local idx = ns.Rankings:Index(rankKey)
  if idx >= ns.Rankings:Index("NEMESIS") then
    local path = Theme:GetTexture("SKULL")
    if not pcall(tex.SetTexture, tex, path, "CLAMP", "CLAMP", "TRILINEAR") then
      tex:SetTexture(path)
    end
    tex:SetTexCoord(0, 1, 0, 1)
    tex:Show()
  elseif idx >= ns.Rankings:Index("RIVAL") then
    tex:SetTexture(Theme:GetTexture("SWORDS"))
    tex:SetTexCoord(0, 0.5, 0, 0.5)
    tex:Show()
  elseif pinned then
    tex:SetTexture(Theme:GetTexture("PIN"))
    tex:SetTexCoord(0, 1, 0, 1)
    tex:Show()
  else
    tex:Hide()
  end
end
