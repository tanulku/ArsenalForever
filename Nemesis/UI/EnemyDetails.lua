-- ArsenalForever/Nemesis - Enemy detail panel

local ADDON, root = ...
local ns = root.Nemesis
local L = ns.L
local C = ns.Const
local UI, Theme = ns.UI, ns.Theme

StaticPopupDialogs["ARSENALFOREVER_NEMESIS_REMOVE"] = {
  text = L["Remove %s from your Nemesis Ledger?\nAll rivalry history with them will be lost."],
  button1 = YES or "Yes",
  button2 = NO or "No",
  OnAccept = function(_, key) ns.Ledger:Remove(key) end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

-- Addons cannot open a browser, so the link is shown pre-selected for copying.
StaticPopupDialogs["ARSENALFOREVER_NEMESIS_ARMORY"] = {
  text = L["Armory link for %s\nCopy it and paste it into your browser."],
  button1 = CLOSE or "Close",
  hasEditBox = true,
  editBoxWidth = 560,
  maxLetters = 512,
  OnShow = function(self, data)
    local eb = (self.GetEditBox and self:GetEditBox()) or self.editBox or self.EditBox
    if not eb then return end
    eb:SetText(data or self.data or "")
    eb:SetFocus()
    eb:HighlightText()
  end,
  EditBoxOnEnterPressed = function() StaticPopup_Hide("ARSENALFOREVER_NEMESIS_ARMORY") end,
  EditBoxOnEscapePressed = function() StaticPopup_Hide("ARSENALFOREVER_NEMESIS_ARMORY") end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

local function StatLine(parent, anchor, label)
  local l = UI.Text(parent, 11, "INK_MUTED")
  l:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
  l:SetText(label)
  local v = UI.Text(parent, 11, "INK", false, "RIGHT")
  v:SetPoint("LEFT", l, "LEFT", 100, 0)
  v:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
  v:SetWordWrap(false)
  return l, v
end

local function Where(zone, ts)
  if not zone then return L["Unknown"] end
  if ts and ts > 0 then return zone .. "  (" .. ns.Ago(ts) .. ")" end
  return zone
end

function UI.EnemyDetails(parent)
  local d = UI.ParchmentPanel(parent)

  d.empty = UI.Text(d, 12, "INK_MUTED", false, "CENTER")
  d.empty:SetPoint("CENTER")
  d.empty:SetText(L["Select an enemy."])

  local body = CreateFrame("Frame", nil, d)
  body:SetAllPoints()
  d.body = body

  d.armory = UI.Button(body, L["ARMORY"], 72, 20, function()
    local rec = ns.Ledger:Get(d.key)
    local url = rec and ns.ArmoryURL(rec)
    if url then StaticPopup_Show("ARSENALFOREVER_NEMESIS_ARMORY", ns.DisplayName(rec), nil, url) end
  end)
  d.armory:SetPoint("TOPRIGHT", -12, -12)
  d.armory.tooltip = L["Get a link to this player's Armory profile."]

  d.name = UI.Text(body, 22, "TITLE", true)
  d.name:SetPoint("TOPLEFT", 14, -12)
  d.name:SetPoint("RIGHT", d.armory, "LEFT", -6, 0)
  d.name:SetWordWrap(false)

  d.sub = UI.Text(body, 12, "TEXT")
  d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -2)
  d.sub:SetPoint("RIGHT", -12, 0)

  d.bar = UI.HateBar(body, 310)
  d.bar:SetPoint("TOPLEFT", d.sub, "BOTTOMLEFT", 0, -8)
  d.bar:SetPoint("RIGHT", body, "RIGHT", -12, 0)

  d.manual = UI.Text(body, 10, "INK_MUTED")
  d.manual:SetPoint("TOPLEFT", d.sub, "BOTTOMLEFT", 0, -78)

  local l
  l, d.first = StatLine(body, d.manual, L["First encounter:"])
  l, d.lastDeath = StatLine(body, l, L["Last killed you:"])
  l, d.lastSeen = StatLine(body, l, L["Last seen:"])
  l, d.deaths = StatLine(body, l, L["Killed you:"])
  l, d.revenge = StatLine(body, l, L["Revenge kills:"])

  local function Act(fn)
    return function()
      local rec = ns.Ledger:Get(d.key)
      if rec then fn(rec) end
    end
  end

  local BW, BH = 104, 22
  local hateMore = UI.Button(body, L["HATE MORE"], BW, BH, Act(function(r) ns.Rivalry:AdjustManual(r, C.HATE.MANUAL_STEP) end))
  hateMore:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -8)
  hateMore.tooltip = string.format(L["+%d manual hate"], C.HATE.MANUAL_STEP)
  local coolOff = UI.Button(body, L["COOL OFF"], BW, BH, Act(function(r) ns.Rivalry:AdjustManual(r, -C.HATE.MANUAL_STEP) end))
  coolOff:SetPoint("LEFT", hateMore, "RIGHT", 4, 0)
  coolOff.tooltip = string.format(L["-%d manual hate"], C.HATE.MANUAL_STEP)
  local forgive = UI.Button(body, L["FORGIVE"], BW, BH, Act(function(r) ns.Rivalry:Forgive(r) end))
  forgive:SetPoint("LEFT", coolOff, "RIGHT", 4, 0)
  forgive.tooltip = L["Reset this enemy's hate to 0. Death and revenge counts and history are kept."]

  d.pin = UI.Button(body, L["PIN"], BW, BH, Act(function(r) ns.Rivalry:TogglePin(r) end))
  d.pin:SetPoint("TOPLEFT", hateMore, "BOTTOMLEFT", 0, -4)
  d.pin.tooltip = L["Pinned enemies always trigger alerts, whatever their rank."]
  d.mute = UI.Button(body, L["MUTE"], BW, BH, Act(function(r) ns.Rivalry:ToggleMute(r) end))
  d.mute:SetPoint("LEFT", d.pin, "RIGHT", 4, 0)
  d.mute.tooltip = L["Muted enemies never trigger alerts."]
  local remove = UI.Button(body, L["REMOVE"], BW, BH, Act(function(r)
    StaticPopup_Show("ARSENALFOREVER_NEMESIS_REMOVE", ns.DisplayName(r), nil, r.key)
  end))
  remove:SetPoint("LEFT", d.mute, "RIGHT", 4, 0)

  local notesLabel = UI.Text(body, 11, "TEXT_MUTED")
  notesLabel:SetPoint("TOPLEFT", d.pin, "BOTTOMLEFT", 0, -8)
  notesLabel:SetText(L["Notes (Enter to save):"])
  d.notes = UI.EditBox(body, 314, 22, 255)
  d.notes:SetPoint("TOPLEFT", notesLabel, "BOTTOMLEFT", 6, -2)
  -- The edit box is bound to the record whose note it loaded, not the current selection.
  local function SaveNote(self)
    local rec = ns.Ledger:Get(d.notesKey)
    if rec and self:GetText() ~= (rec.notes or "") then ns.Rivalry:SetNote(rec, self:GetText()) end
  end
  d.notes:SetScript("OnEnterPressed", function(self) SaveNote(self); self:ClearFocus() end)
  d.notes:SetScript("OnEditFocusLost", SaveNote)

  -- Encounter history sits in a dark section, like the quest log's Rewards.
  local section = UI.Section(body)
  -- d.notes sits 20px from the page's left edge; the section spans the page width.
  section:SetPoint("TOPLEFT", d.notes, "BOTTOMLEFT", -17, -10)
  section:SetPoint("BOTTOMRIGHT", -3, 3)

  local histLabel = UI.Text(section, 16, "LIGHT_TITLE", true, "CENTER")
  histLabel:SetPoint("TOP", 0, -6)
  histLabel:SetText(L["Encounter History"])

  local scroll = CreateFrame("ScrollFrame", nil, section)
  scroll:SetPoint("TOPLEFT", 12, -28)
  scroll:SetPoint("BOTTOMRIGHT", -18, 6)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(326, 10)
  scroll:SetScrollChild(child)
  d.history = UI.Text(child, 11, "LIGHT_TEXT")
  d.history:SetPoint("TOPLEFT")
  d.history:SetWidth(326)
  d.history:SetSpacing(2)

  local slider = CreateFrame("Slider", nil, section)
  slider:SetPoint("TOPRIGHT", -6, -28)
  slider:SetPoint("BOTTOMRIGHT", -6, 6)
  slider:SetWidth(8)
  slider:SetOrientation("VERTICAL")
  slider:SetThumbTexture("Interface\\Buttons\\WHITE8x8")
  local thumb = slider:GetThumbTexture()
  thumb:SetSize(6, 24)
  UI.SetColor(thumb, "RULE_DARK", 0.65)
  local track = slider:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(0, 0, 0, 0.35)
  slider:SetValueStep(1)
  slider:SetMinMaxValues(0, 0)
  slider:SetValue(0)
  slider:Hide()
  slider:SetScript("OnEnter", function() UI.SetColor(thumb, "ACCENT", 0.95) end)
  slider:SetScript("OnLeave", function() UI.SetColor(thumb, "RULE_DARK", 0.65) end)
  slider:SetScript("OnValueChanged", function(_, v)
    scroll:SetVerticalScroll(math.floor(v + 0.5))
  end)

  local function HistoryMaxScroll()
    local viewH = scroll:GetHeight() or 0
    if viewH <= 0 then return 0 end
    return math.max(0, math.ceil((child:GetHeight() or 0) - viewH))
  end

  local function ScrollHistoryBy(delta)
    local max = HistoryMaxScroll()
    if max <= 0 then return end
    slider:SetValue(ns.Clamp((scroll:GetVerticalScroll() or 0) - delta * 24, 0, max))
  end

  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(_, delta) ScrollHistoryBy(delta) end)
  slider:EnableMouseWheel(true)
  slider:SetScript("OnMouseWheel", function(_, delta) ScrollHistoryBy(delta) end)
  d.scroll, d.scrollChild, d.historySlider = scroll, child, slider

  function d:UpdateHistoryScroll(resetTop)
    local viewW = math.floor((scroll:GetWidth() or 0) + 0.5)
    if viewW > 40 then
      child:SetWidth(viewW)
      self.history:SetWidth(viewW)
    end
    local contentH = math.max(10, math.ceil((self.history:GetStringHeight() or 0) + 6))
    child:SetHeight(contentH)
    local viewH = scroll:GetHeight() or 0
    local max = (viewH > 0) and math.max(0, math.ceil(contentH - viewH)) or 0
    slider:SetMinMaxValues(0, max)
    slider:SetShown(max > 0)
    if max > 0 then
      local trackH = slider:GetHeight()
      if not trackH or trackH <= 0 then trackH = viewH end
      thumb:SetHeight(ns.Clamp(math.floor(trackH * (viewH / contentH) + 0.5), 20, trackH))
    end
    local cur = resetTop and 0 or ns.Clamp(scroll:GetVerticalScroll() or 0, 0, max)
    slider:SetValue(cur)
    scroll:SetVerticalScroll(cur)
  end

  scroll:SetScript("OnSizeChanged", function() d:UpdateHistoryScroll(false) end)
  section:SetScript("OnShow", function() d:UpdateHistoryScroll(false) end)

  function d:SetRecord(rec)
    local newKey = rec and rec.key or nil
    local prevKey = self.key
    if newKey ~= self.notesKey and self.notes:HasFocus() then
      self.notes:ClearFocus() -- saves to the previous record via OnEditFocusLost
    end
    self.key = newKey
    self.body:SetShown(rec ~= nil)
    self.empty:SetShown(rec == nil)
    if not rec then
      self.notesKey = nil
      return
    end

    self.name:SetText((rec.synthetic and (L["[TEST]"] .. " ") or "") .. ns.DisplayName(rec):upper())
    local sub = ns.Describe(rec, true)
    if rec.muted then sub = sub .. "  " .. L["(muted)"] end
    self.sub:SetText(sub)
    self.bar:SetRecord(rec)

    local m = rec.manualHateAdjustment or 0
    self.manual:SetText(string.format(L["Recorded rivalry %d  |  Your adjustment %+d"], rec.autoHate or 0, m))

    self.first:SetText(Where(rec.firstZone, nil))
    self.lastDeath:SetText((rec.lastKilledPlayerAt or 0) > 0 and Where(rec.lastDeathZone, rec.lastKilledPlayerAt) or L["Never"])
    self.lastSeen:SetText((rec.lastSeenAt or 0) > 0 and Where(rec.lastSeenZone, rec.lastSeenAt) or L["Never"])
    local deaths = tostring(rec.deathsTo or 0)
    if (rec.likelyDeaths or 0) > 0 then
      deaths = deaths .. "  " .. string.format(L["(%d likely)"], rec.likelyDeaths)
    end
    self.deaths:SetText(deaths)
    self.revenge:SetText(rec.revengeKills or 0)

    self.armory:SetEnabled(not rec.synthetic and ns.ArmoryURL(rec) ~= nil)
    self.pin:SetText(rec.pinned and L["UNPIN"] or L["PIN"])
    self.mute:SetText(rec.muted and L["UNMUTE"] or L["MUTE"])
    if not self.notes:HasFocus() then
      self.notes:SetText(rec.notes or "")
      self.notesKey = rec.key
    end

    local lines = {}
    for i, e in ipairs(rec.history or {}) do
      lines[i] = "- " .. ns.History:Describe(e)
    end
    self.history:SetText(#lines > 0 and table.concat(lines, "\n") or L["No encounters yet."])
    self:UpdateHistoryScroll(newKey ~= prevKey)
  end

  d:SetRecord(nil)
  return d
end
