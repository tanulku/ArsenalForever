-- ArsenalForever/Nemesis - Alerts
-- Brief center-screen banners, chat lines and the "Who killed you?" prompt.
-- Wording follows the accuracy rules: "spotted nearby", never a distance;
-- "likely killer" whenever attribution was not confirmed.

local ADDON, root = ...
local ns = root.Nemesis
local L = ns.L
local C = ns.Const
local UI, Theme = ns.UI, ns.Theme

local Alerts = {}
ns.Alerts = Alerts

local banner, prompt
local queue = {}
local alertSeq, promptSeq = 0, 0

local function Build()
  banner = CreateFrame("Frame", "ArsenalForeverNemesisAlert", UIParent, "BackdropTemplate")
  banner:SetSize(440, 120)
  banner:SetPoint("TOP", UIParent, "TOP", 0, -150)
  banner:SetFrameStrata("FULLSCREEN_DIALOG")
  banner:SetFrameLevel(100)
  banner:EnableMouse(false)
  UI.Note(banner)

  banner.iconL = banner:CreateTexture(nil, "OVERLAY")
  banner.iconL:SetSize(26, 26)
  banner.iconR = banner:CreateTexture(nil, "OVERLAY")
  banner.iconR:SetSize(26, 26)

  banner.title = UI.Text(banner, 15, "RULE", true, "CENTER")
  banner.title:SetPoint("TOP", 0, -18)
  banner.title:SetWidth(356)
  banner.title:SetWordWrap(false)
  banner.iconL:SetPoint("RIGHT", banner.title, "LEFT", -8, 0)
  banner.iconR:SetPoint("LEFT", banner.title, "RIGHT", 8, 0)

  banner.name = UI.Text(banner, 24, "TITLE", true, "CENTER")
  banner.name:SetPoint("TOP", banner.title, "BOTTOM", 0, -4)
  banner.name:SetWidth(416)
  banner.name:SetWordWrap(false)

  banner.line1 = UI.Text(banner, 12, "TEXT", false, "CENTER")
  banner.line1:SetPoint("TOP", banner.name, "BOTTOM", 0, -4)
  banner.line1:SetWidth(416)
  banner.line1:SetWordWrap(false)
  banner.line2 = UI.Text(banner, 12, "TEXT_MUTED", false, "CENTER")
  banner.line2:SetPoint("TOP", banner.line1, "BOTTOM", 0, -2)
  banner.line2:SetWidth(416)
  banner.line2:SetWordWrap(false)

  local ag = banner:CreateAnimationGroup()
  local fadeIn = ag:CreateAnimation("Alpha")
  fadeIn:SetFromAlpha(0)
  fadeIn:SetToAlpha(1)
  fadeIn:SetDuration(0.25)
  fadeIn:SetOrder(1)
  banner.fadeIn = ag

  local out = banner:CreateAnimationGroup()
  local fadeOut = out:CreateAnimation("Alpha")
  fadeOut:SetFromAlpha(1)
  fadeOut:SetToAlpha(0)
  fadeOut:SetDuration(0.6)
  out:SetScript("OnFinished", function()
    banner:Hide()
    Alerts:Next()
  end)
  banner.fadeOut = out
  banner:Hide()
end

local function SetIcon(tex, kind)
  if kind == "SKULL" then
    local path = Theme:GetTexture("SKULL")
    if not pcall(tex.SetTexture, tex, path, "CLAMP", "CLAMP", "TRILINEAR") then
      tex:SetTexture(path)
    end
    tex:SetTexCoord(0, 1, 0, 1)
  else
    tex:SetTexture(Theme:GetTexture("SWORDS"))
    tex:SetTexCoord(0, 0.5, 0, 0.5)
  end
end

-- Blizzard popups (e.g. "Release Spirit" on death) sit at the top of the
-- screen; the banner goes below the lowest visible one so nothing overlaps.
local function LowestPopup()
  local lowest, lowestBottom
  for i = 1, (STATICPOPUP_NUMDIALOGS or 4) do
    local p = _G["StaticPopup" .. i]
    local bottom = p and p:IsShown() and p:GetBottom()
    if bottom and (not lowestBottom or bottom < lowestBottom) then
      lowest, lowestBottom = p, bottom
    end
  end
  return lowest
end

local function PlaceBanner()
  if not banner then return end
  banner:ClearAllPoints()
  local popup = LowestPopup()
  if popup then
    banner:SetPoint("TOP", popup, "BOTTOM", 0, -16)
  else
    banner:SetPoint("TOP", UIParent, "TOP", 0, -150)
  end
end

local function Display(a)
  if not banner then Build() end
  banner:SetScale(ns.settings.uiScale or 1)
  banner.title:SetText(a.title)
  banner.name:SetText(a.name)
  banner.line1:SetText(a.line1 or "")
  banner.line2:SetText(a.line2 or "")
  SetIcon(banner.iconL, a.icon)
  SetIcon(banner.iconR, a.icon)
  local c = a.color or Theme:GetColor("RULE")
  banner:SetBackdropBorderColor(c[1], c[2], c[3], 1)
  banner.title:SetTextColor(c[1], c[2], c[3])
  banner.fadeOut:Stop()
  banner:SetAlpha(1)
  PlaceBanner()
  banner:Show()
  -- The death popup may appear in the same frame as our alert; re-check.
  C_Timer.After(0.1, PlaceBanner)
  if ns.settings.animations then banner.fadeIn:Play() end
  if a.sound then Theme:PlaySound(a.sound) end

  alertSeq = alertSeq + 1
  local token = alertSeq
  banner.token = token
  C_Timer.After(ns.settings.alertDuration or 4, function()
    if banner.token ~= token then return end
    if ns.settings.animations then
      banner.fadeOut:Play()
    else
      banner:Hide()
      Alerts:Next()
    end
  end)
end

function Alerts:Next()
  local a = table.remove(queue, 1)
  if a then Display(a) end
end

function Alerts:Push(a)
  if not ns.settings.centerAlert then
    if a.sound then Theme:PlaySound(a.sound) end
    return
  end
  if banner and banner:IsShown() then
    if #queue < 3 then queue[#queue + 1] = a end
    return
  end
  Display(a)
end

---------------------------------------------------------------------------
-- Event -> alert
---------------------------------------------------------------------------
local function RankLine(rec)
  return string.format(L["Hate %d - %s"], rec.hateScore, ns.Rankings:Label(rec.rank):upper())
end

function Alerts:Spotted(rec)
  local nemesis = ns.Rankings:AtLeast(rec.rank, "NEMESIS")
  local strong = rec.rank == "BLOOD_NEMESIS" and rec.pinned and ns.settings.strongSoundBloodNemesis
  ns.Print(string.format(L["%s (%s, hate %d) has been spotted nearby."],
    ns.DisplayName(rec), ns.Rankings:Label(rec.rank), rec.hateScore))
  self:Push({
    title = nemesis and L["NEMESIS SPOTTED"] or (ns.Rankings:Label(rec.rank):upper() .. " " .. L["SPOTTED"]),
    name = ns.DisplayName(rec):upper(),
    line1 = ns.Describe(rec) .. "  |  " .. RankLine(rec),
    line2 = string.format(L["Killed you: %d   Revenge kills: %d"], rec.deathsTo or 0, rec.revengeKills or 0),
    icon = nemesis and "SKULL" or "SWORDS",
    color = Theme:GetRankColor(rec.rank),
    sound = strong and "NEMESIS_ALERT_STRONG" or "NEMESIS_ALERT",
  })
end

function Alerts:Death(rec, before, after, confidence, created)
  local likely = confidence ~= C.CONFIDENCE.CONFIRMED
  local headline
  if created then
    headline = likely and L["A NEW ENEMY (LIKELY KILLER)"] or L["A NEW ENEMY"]
  else
    headline = likely and L["ANOTHER DEBT RECORDED (LIKELY KILLER)"] or L["ANOTHER DEBT RECORDED"]
  end
  local what = likely and string.format(L["Possible killer: %s"], ns.DisplayName(rec))
    or string.format(created and L["%s has killed you."] or L["%s has killed you again."], ns.DisplayName(rec))
  ns.Print(what .. "  " .. string.format(L["Hate %d -> %d"], before, after))
  self:Push({
    title = headline,
    name = ns.DisplayName(rec):upper(),
    line1 = what,
    line2 = string.format(L["Hate %d -> %d  (%s)"], before, after, ns.Rankings:Label(rec.rank)),
    icon = "SWORDS",
    color = Theme:GetRankColor(rec.rank),
    sound = "DEATH_RECORDED",
  })
end

function Alerts:Revenge(rec, before, after)
  ns.Print(string.format(L["REVENGE! %s has fallen. Rivalry %d -> %d"], ns.DisplayName(rec), before, after))
  self:Push({
    title = L["REVENGE"],
    name = ns.DisplayName(rec):upper(),
    line1 = string.format(L["%s has fallen."], ns.DisplayName(rec)),
    line2 = string.format(L["Rivalry: %d -> %d"], before, after),
    icon = "SWORDS",
    color = Theme:GetColor("RULE"),
    sound = "REVENGE",
  })
end

-- Debug: a fake banner that touches no saved data.
function Alerts:Test()
  local horde = ((ns.char and ns.char.faction) or ns.Safe((UnitFactionGroup("player")))) == "Horde"
  self:Spotted({
    key = "test", name = horde and "Valerian" or "Grimjaw",
    race = horde and "Human" or "Orc", class = horde and "PALADIN" or "WARRIOR",
    hateScore = 90, rank = "NEMESIS", deathsTo = 5, revengeKills = 2,
  })
end

---------------------------------------------------------------------------
-- "Who killed you?" prompt
---------------------------------------------------------------------------
local function BuildPrompt()
  prompt = CreateFrame("Frame", "ArsenalForeverKillerPrompt", UIParent, "BackdropTemplate")
  prompt:SetSize(340, 80)
  prompt:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  prompt:SetFrameStrata("FULLSCREEN_DIALOG")
  prompt:SetToplevel(true)
  prompt:SetClampedToScreen(true)
  prompt:SetMovable(true)
  prompt:EnableMouse(true)
  prompt:RegisterForDrag("LeftButton")
  prompt:SetScript("OnDragStart", prompt.StartMoving)
  prompt:SetScript("OnDragStop", prompt.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ArsenalForeverKillerPrompt")
  UI.Note(prompt)

  prompt.title = UI.Text(prompt, 16, "TITLE", true, "CENTER")
  prompt.title:SetPoint("TOP", 0, -16)
  prompt.title:SetText(L["Who killed you?"])
  prompt.hint = UI.Text(prompt, 10, "TEXT_MUTED", false, "CENTER")
  prompt.hint:SetPoint("TOP", prompt.title, "BOTTOM", 0, -2)
  prompt.hint:SetWidth(290)
  prompt.hint:SetText(L["Select everyone who took part, then Confirm."])
  prompt.buttons = {}

  prompt.confirm = UI.Button(prompt, L["Confirm"], 126, 22)
  prompt.ignore = UI.Button(prompt, L["Ignore"], 126, 22, function() prompt:Hide() end)
  prompt:Hide()
end

-- Candidate button = toggle with a check mark; selection is held on the button.
local function CandidateButton(i)
  local b = prompt.buttons[i]
  if b then return b end
  b = UI.Button(prompt, "", 260, 22)
  b.check = b:CreateTexture(nil, "OVERLAY")
  b.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  b.check:SetSize(18, 18)
  b.check:SetPoint("LEFT", 6, 0)
  function b:SetSelected(on)
    self.selected = on
    self.check:SetShown(on)
    if on then self:LockHighlight() else self:UnlockHighlight() end
  end
  prompt.buttons[i] = b
  return b
end

function Alerts:Prompt(candidates, death)
  if not prompt then BuildPrompt() end
  prompt:SetScale(ns.settings.uiScale or 1)
  for _, b in ipairs(prompt.buttons) do b:Hide() end

  local function RefreshConfirm()
    local any = false
    for _, b in ipairs(prompt.buttons) do
      if b:IsShown() and b.selected then any = true end
    end
    prompt.confirm:SetEnabled(any)
  end

  local y = -54
  for i, info in ipairs(candidates) do
    local b = CandidateButton(i)
    b.info = info
    b:ClearAllPoints()
    b:SetPoint("TOP", 0, y)
    y = y - 26
    local cls = ns.ClassName(info.class)
    b:SetText(ns.DisplayName(info) .. (cls and ("  (" .. cls .. ")") or ""))
    -- A lone candidate starts selected so a single click on Confirm records it.
    b:SetSelected(#candidates == 1)
    b:SetScript("OnClick", function(self)
      self:SetSelected(not self.selected)
      RefreshConfirm()
    end)
    b:Show()
  end

  y = y - 6
  prompt.confirm:ClearAllPoints()
  prompt.confirm:SetPoint("TOPRIGHT", prompt, "TOP", -4, y)
  prompt.ignore:ClearAllPoints()
  prompt.ignore:SetPoint("TOPLEFT", prompt, "TOP", 4, y)
  prompt.confirm:SetScript("OnClick", function()
    local chosen = {}
    for _, b in ipairs(prompt.buttons) do
      if b:IsShown() and b.selected then chosen[#chosen + 1] = b.info end
    end
    prompt:Hide()
    ns.DeathAttribution:ConfirmCandidates(chosen, death)
  end)
  RefreshConfirm()
  y = y - 26

  prompt:SetHeight(-y + 14)
  prompt:ClearAllPoints()
  prompt:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  prompt:Show()
  Theme:PlaySound("DEATH_RECORDED")

  promptSeq = promptSeq + 1
  local token = promptSeq
  prompt.token = token
  C_Timer.After(C.ATTRIBUTION.PROMPT_TIMEOUT, function()
    if prompt.token == token then prompt:Hide() end
  end)
end

-- One banner for a death credited to several enemies.
function Alerts:GroupDeath(recs)
  local names = {}
  for i, rec in ipairs(recs) do names[i] = ns.DisplayName(rec) end
  local top = recs[1]
  for _, rec in ipairs(recs) do
    if rec.hateScore > top.hateScore then top = rec end
  end
  ns.Print(string.format(L["Killed by %d enemies: %s"], #recs, table.concat(names, ", ")))
  self:Push({
    title = L["A DEBT TO SEVERAL"],
    name = string.format(L["%d ENEMIES"], #recs),
    line1 = table.concat(names, ", "),
    line2 = string.format(L["Highest: %s  %s"], ns.DisplayName(top), RankLine(top)),
    icon = "SWORDS",
    color = Theme:GetRankColor(top.rank),
    sound = "DEATH_RECORDED",
  })
end

function Alerts:HideAll()
  wipe(queue)
  if banner then
    banner.token = nil
    banner.fadeIn:Stop()
    banner.fadeOut:Stop()
    banner:Hide()
  end
  if prompt then
    prompt.token = nil
    prompt:Hide()
  end
end

ns:Listen("ENEMY_SPOTTED", function(rec) Alerts:Spotted(rec) end)
ns:Listen("DEATH_RECORDED", function(...) Alerts:Death(...) end)
ns:Listen("REVENGE_RECORDED", function(...) Alerts:Revenge(...) end)
ns:Listen("GROUP_DEATH_RECORDED", function(recs) Alerts:GroupDeath(recs) end)
ns:Listen("KILLER_PROMPT", function(candidates, _, death) Alerts:Prompt(candidates, death) end)
