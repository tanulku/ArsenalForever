-- ArsenalForever/Nemesis - Hate bar
-- 0-100 meter whose intensity rises with rank. The rank name is always shown
-- as text, so rank is never communicated by color alone.

local ADDON, root = ...
local ns = root.Nemesis
local L = ns.L
local UI, Theme = ns.UI, ns.Theme

function UI.HateBar(parent, width)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(width, 46)

  f.caption = UI.Text(f, 11, "INK_MUTED")
  f.caption:SetPoint("TOPLEFT")
  f.caption:SetText(L["HATE"])

  f.value = UI.Text(f, 12, "INK", false, "RIGHT")
  f.value:SetPoint("TOPRIGHT")

  local frame = CreateFrame("Frame", nil, f, "BackdropTemplate")
  frame:SetPoint("TOPLEFT", 0, -15)
  frame:SetPoint("TOPRIGHT", 0, -15)
  frame:SetHeight(16)
  UI.Backdrop(frame, "INK", 1, "BORDER", 1, nil, 8)
  f.frame = frame

  local bar = CreateFrame("StatusBar", nil, frame)
  bar:SetPoint("TOPLEFT", 3, -3)
  bar:SetPoint("BOTTOMRIGHT", -3, 3)
  bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  bar:SetMinMaxValues(0, 100)
  f.bar = bar

  f.rankIcon = f:CreateTexture(nil, "OVERLAY")
  f.rankIcon:SetSize(14, 14)
  f.rankIcon:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -2)
  f.rank = UI.Text(f, 13, "INK", true)
  f.rank:SetPoint("LEFT", f.rankIcon, "RIGHT", 4, 0)

  function f:SetRecord(rec)
    local score = rec and rec.hateScore or 0
    local rankKey = rec and rec.rank or "STRANGER"
    local c = Theme:GetRankColor(rankKey)
    local idx = ns.Rankings:Index(rankKey)

    self.bar:SetValue(score)
    self.bar:SetStatusBarColor(c[1], c[2], c[3])
    self.value:SetText(string.format("%d / 100", score))
    self.rank:SetText(ns.Rankings:Label(rankKey):upper())
    UI.SetColor(self.rank, c)

    UI.SetRankIcon(self.rankIcon, rankKey, rec and rec.pinned)
    if not self.rankIcon:IsShown() then
      self.rank:SetPoint("LEFT", self.rankIcon, "LEFT", 0, 0)
    else
      self.rank:SetPoint("LEFT", self.rankIcon, "RIGHT", 4, 0)
    end

    -- Intensity: bar color by rank, rank-tinted border from Hated upward.
    if idx >= ns.Rankings:Index("HATED") then
      self.frame:SetBackdropBorderColor(c[1], c[2], c[3], 1)
    else
      local b = Theme:GetColor("BORDER")
      self.frame:SetBackdropBorderColor(b[1], b[2], b[3], 1)
    end
  end

  return f
end
