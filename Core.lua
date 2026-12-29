-- ArsenalForever - Core: startup, events, movable indicator anchor, AddOns panel, and /af

local ADDON, ns = ...
_G.ArsenalForever = ns

local function Print(...)
  print("|cffe7c45bArsenal|r Forever:", ...)
end
ns.Print = Print

-- Shared WoW Forever (16001) secret-value guards
local issecret = issecretvalue or function() return false end
ns.IsSecret = issecret

function ns.CleanNum(v)
  if not issecret(v) and type(v) == "number" then return v end
  return nil
end

function ns.CleanStr(v)
  if not issecret(v) and type(v) == "string" and v ~= "" then return v end
  return nil
end

---------------------------------------------------------------------------
-- Indicator anchor: the range counter hangs from it (the cast bar has its own spot, CastBar.lua).
-- Default: just above your character (the camera keeps it at the centre of the screen).
---------------------------------------------------------------------------
local DEFAULT_Y = 60
local SNAP = 20

function ns.SnapX(x)
  local mid = UIParent:GetWidth() / 2
  if math.abs(x - mid) <= SNAP then return mid end
  return x
end

ns.DEFAULTS = {
  scale = 1.0,            -- size of the counter, icon and cast bar
  attach = "character",   -- where the counter sits: above you, above the target's nameplate, or both
  plateY = 0,             -- px; moves the counter above the target's nameplate up or down
  colors = true,          -- colour bands; off = white number
  glow = true,            -- soft coloured glow behind the number
  showYd = true,          -- "yd" after the number
  castbar = true,         -- cast bar under your character
  minimapButton = true,   -- unified Arsenal Forever button on the minimap
  minimapAngle = 225,     -- angle around the minimap
  icon = "longest",       -- "longest" (ready icon) or "off"
  friendly = true,        -- show on friendly targets
  combatOnly = false,     -- only show the counter in combat
  killAlert = false,      -- banner and sound when you land a killing blow on an enemy player
  killSound = true,       -- Northshire Abbey bell with the killing blow alert
  enemyImmune = false,    -- icon + reverse countdown when target has Divine Shield, Ice Block, BoP, etc. (Immunity.lua)
  execThreshold = 25,     -- % HP threshold for the execute marker (Execute.lua)
  execPlayers = false,    -- show execute marker on low-HP enemy players
  execNPCs = false,       -- show execute marker on low-HP hostile NPCs (both off = disabled)
  execOffsetY = 0,        -- px vertical offset from calibrated default (-6 px base) (-60 to +100, step 2)
  execLockNameplates = false, -- force enemy nameplates ON and block V / Ctrl+V toggle shortcuts while checked (Execute.lua)
  aggroGlow = false,          -- out-of-combat screen-edge vignette warning when near hostile mob aggro radius (Aggro.lua)
  aggroOpacity = 0.70,        -- max opacity for aggro screen-edge glow / proximity bar (0.20-1.00, step 0.10)
  aggroStyle = "vignette",    -- "vignette", "frame", "bar", "both", or "framebar" (Aggro.lua)
  fastLoot = false,       -- take everything from a corpse at once (Loot.lua)
  mountSwap = true,       -- wear the mount trinkets picked in the Extra tab while mounted (MountSwap.lua)
  mountSwapTarget = true, -- put your own trinkets back when you target an enemy while mounted
  itemLock = true,        -- Alt+Right-click locks bag items against selling and destroying (ItemLock.lua)
  restockEnabled = false, -- show vendor confirmation popup to restock supplies (Restock.lua)
  restockBestAmmo = true, -- buy the best usable Arrows/Bullets this vendor sells for the equipped ranged weapon
  restockAmmoTarget = 1600, -- target count for Best Usable Ammo (200-4800, step 200)
  world = true,           -- a crystal on a useful object near you (World.lua)
  worldSound = false,     -- a ping when the crystal lands on an object
  worldPingAgain = 2,     -- s; the same object pings again only after this long
  worldMapOpen = false,   -- standalone floating World Map window open state (WorldMap.lua)
  worldMapWidth = 440,    -- standalone World Map width in px (260-440)
  worldMapAlpha = 1.0,    -- standalone World Map opacity (0.10-1.00)
  autoSwitchCaves = true,       -- auto-switch to Blizzard cave/mine micro-dungeon maps indoors
  autoSwitchDungeon = true,     -- switch to matching dungeon map upon entering a dungeon or raid
  autoOpenDungeon = false,      -- opt-in auto-open floating map on entering a dungeon/raid (0% CPU when off)
  dungeonShowBosses = true,     -- show numbered boss, rare boss, and entrance markers on dungeon maps
  dungeonTrackBossKills = true, -- auto-check defeated bosses on BOSS_KILL / ENCOUNTER_END / saved lockouts
  dungeonPinsUnlocked = false,  -- unlock dungeon boss/rare/entrance pins so they can be dragged
  gatherShowMining = true,      -- show saved Mining nodes on world & cave maps
  gatherShowHerbs = true,       -- show saved Herbalism nodes on world & cave maps
  gatherRecordNodes = true,     -- auto-record nodes when mining or gathering herbs (event-only)
  gatherSkillFilter = "all",    -- "all" | "gatherable" | "skillup"
  gatherMinSkill = 0,           -- minimum node skill level shown (0-350)
  gatherMaxSkill = 350,         -- maximum node skill level shown (0-350)
  torchHelper = false,    -- relight prompt for Night Watchman's Torch when in bags (Torch.lua)
  torchNightOnly = false, -- only show torch prompt at night (20:00-06:00) or indoors
  torchKey = "",          -- optional keybind to light Night Watchman's Torch
  trackSwap = false,             -- alternate Find Herbs & Find Minerals automatically (TrackSwap.lua)
  trackSwapInterval = 3,         -- s; delay between tracking swaps
  hunterGrowlOffPvP = true,      -- auto-disable pet Growl in Battlegrounds & Arenas (Hunter.lua)
  hunterGrowlOffInstance = true, -- auto-disable pet Growl in Dungeons & Raids
  hunterGrowlOnWorld = true,     -- auto-enable pet Growl back in the Open World
  hunterBiteClawPvP = false,     -- auto-enable Bite + Claw together in PvP & Dungeons for max focus dump
  hunterGrowlWarn = true,        -- show a warning banner if Growl is active in PvP or Dungeons
  hunterKeyDefensive = "",       -- override keybind: /petdefensive (e.g. SHIFT-MOUSEWHEELUP)
  hunterKeyRecall = "",          -- override keybind: /petpassive + /petfollow (e.g. SHIFT-MOUSEWHEELDOWN)
  hunterKeyAttack = "",          -- override keybind: /petattack [@mouseover,harm,nodead][]
  hunterKeyMove = "",            -- override keybind: /petmoveto
  hunterTrainWarn = true,        -- remind when pet has unspent training points (Hunter.lua)
  hunterDungeonHelper = true,    -- show out-of-combat Dismiss Pet & Eyes of the Beast bar in Dungeons/Raids
  nemesisEnabled = true,         -- world-PvP Nemesis ledger, alerts, and nameplate markers (Nemesis/)
}

local anchor = CreateFrame("Frame", "ArsenalForeverAnchor", UIParent, "BackdropTemplate")
anchor:SetSize(160, 28)
anchor:SetPoint("CENTER", UIParent, "CENTER", 0, DEFAULT_Y)
anchor:SetClampedToScreen(true)
anchor:SetMovable(true)
anchor:EnableMouse(false)
anchor:RegisterForDrag("LeftButton")
anchor:SetFrameStrata("HIGH")
anchor.label = anchor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
anchor.label:SetPoint("BOTTOM", anchor, "TOP", 0, 2)
anchor.label:SetText("Arsenal Forever: drag me, then lock")
anchor.label:Hide()
ns.anchor = anchor

local function SavePosition()
  local x, y = anchor:GetCenter()
  local s = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
  x, y = ns.SnapX(x * s), y * s
  ns.db.pos = { "CENTER", "BOTTOMLEFT", x, y }
  anchor:ClearAllPoints()
  anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
end

local function ApplyPosition()
  anchor:ClearAllPoints()
  local p = ns.db and ns.db.pos
  if p then
    anchor:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    anchor:SetPoint("CENTER", UIParent, "CENTER", 0, DEFAULT_Y)
  end
end

anchor:SetScript("OnDragStart", anchor.StartMoving)
anchor:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  SavePosition()
end)

function ns:IsUnlocked()
  return anchor:IsMouseEnabled()
end

function ns:SetUnlocked(on)
  anchor:EnableMouse(on)
  anchor.label:SetShown(on)
  if on then
    anchor:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    anchor:SetBackdropColor(0.1, 0.4, 0.8, 0.35)
    anchor:SetBackdropBorderColor(0.4, 0.7, 1, 0.9)
  else
    anchor:SetBackdrop(nil)
  end
  ns.CastBar:SetUnlocked(on)
  if ns.Immunity then ns.Immunity:SetUnlocked(on) end
  if ns.Aggro then ns.Aggro:SetUnlocked(on) end
  Print(on and "indicator unlocked: drag it, then /af lock (or Shift+Left-click the minimap button)."
    or "indicator locked.")
end

function ns:ToggleUnlocked()
  self:SetUnlocked(not self:IsUnlocked())
end

function ns:ResetPosition()
  ns.db.pos = nil
  ApplyPosition()
  ns.CastBar:ResetPosition()
  if ns.Immunity then ns.Immunity:ResetPosition() end
  if ns.Aggro then ns.Aggro:ResetPosition() end
  Print("indicator, cast bar, immunity icon, and aggro bar reset to their default positions.")
end

function ns:ApplySettings()
  local s = ns.db.scale
  anchor:SetSize(160 * s, 28 * s)
  ns.Display:ApplySettings()
  ns.CastBar:ApplySettings()
  ns.KillingBlow:ApplySettings()
  if ns.Immunity then ns.Immunity:ApplySettings() end
  if ns.Execute then ns.Execute:ApplySettings() end
  if ns.Aggro then ns.Aggro:ApplySettings() end
  ns.Minimap:Init()
  ns.MountSwap:Update()
  ns.ItemLock:Refresh()
  if ns.Loot then ns.Loot:ApplySettings() end
  if ns.Restock then ns.Restock:ApplySettings() end
  ns.World:Apply()
  if ns.WorldMap then ns.WorldMap:ApplySettings() end
  if ns.Torch then ns.Torch:ApplySettings() end
  if ns.TrackSwap then ns.TrackSwap:ApplySettings() end
  if ns.Hunter then ns.Hunter:ApplySettings() end
  if ns.Nemesis then ns.Nemesis:SetEnabled(ns.db.nemesisEnabled) end
end

---------------------------------------------------------------------------
-- Options > AddOns > Arsenal Forever
---------------------------------------------------------------------------
local function RegisterSettings()
  if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
  local canvas = CreateFrame("Frame")
  local title = canvas:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("Arsenal Forever")
  local desc = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
  desc:SetText("Range tools, world helpers, World, Cave & Dungeon Maps, and PvP Nemesis ledger for WoW Forever.")

  local open = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
  open:SetSize(230, 24)
  open:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
  open:SetText("Open Arsenal Forever settings")
  open:SetScript("OnClick", function()
    if SettingsPanel and SettingsPanel:IsShown() and not InCombatLockdown() then HideUIPanel(SettingsPanel) end
    ns.Options:Show()
  end)

  local ledger = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
  ledger:SetSize(180, 24)
  ledger:SetPoint("LEFT", open, "RIGHT", 8, 0)
  ledger:SetText("Open Nemesis Ledger")
  ledger:SetScript("OnClick", function()
    if SettingsPanel and SettingsPanel:IsShown() and not InCombatLockdown() then HideUIPanel(SettingsPanel) end
    if ns.Nemesis and ns.Nemesis.Main then ns.Nemesis.Main:Show() end
  end)

  local mapBtn = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
  mapBtn:SetSize(120, 24)
  mapBtn:SetPoint("LEFT", ledger, "RIGHT", 8, 0)
  mapBtn:SetText("Toggle Map")
  mapBtn:SetScript("OnClick", function()
    if SettingsPanel and SettingsPanel:IsShown() and not InCombatLockdown() then HideUIPanel(SettingsPanel) end
    if ns.WorldMap then ns.WorldMap:Toggle() end
  end)

  local kill = CreateFrame("CheckButton", nil, canvas, "UICheckButtonTemplate")
  kill:SetSize(26, 26)
  kill:SetPoint("TOPLEFT", open, "BOTTOMLEFT", -2, -16)
  local killLabel = kill:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  killLabel:SetPoint("LEFT", kill, "RIGHT", 2, 0)
  killLabel:SetText("Killing blow alert (banner when you kill an enemy player)")
  kill:SetScript("OnClick", function(self)
    ns.db.killAlert = self:GetChecked() and true or false
    ns:ApplySettings()
  end)

  local sound = CreateFrame("CheckButton", nil, canvas, "UICheckButtonTemplate")
  sound:SetSize(26, 26)
  sound:SetPoint("TOPLEFT", kill, "BOTTOMLEFT", 0, -2)
  local soundLabel = sound:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  soundLabel:SetPoint("LEFT", sound, "RIGHT", 2, 0)
  soundLabel:SetText("Play a bell with the alert")
  sound:SetScript("OnClick", function(self)
    ns.db.killSound = self:GetChecked() and true or false
  end)

  local test = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
  test:SetSize(80, 22)
  test:SetPoint("TOPLEFT", sound, "BOTTOMLEFT", 2, -6)
  test:SetText("Test")
  test:SetScript("OnClick", function() ns.KillingBlow:Show(UnitName("player")) end)

  canvas:SetScript("OnShow", function()
    kill:SetChecked(ns.db.killAlert and true or false)
    sound:SetChecked(ns.db.killSound and true or false)
  end)
  local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, canvas, "Arsenal Forever")
  if ok and cat then pcall(Settings.RegisterAddOnCategory, cat) end
end

function ns:OpenSettings(tab)
  ns.Options:Toggle(tab)
end

---------------------------------------------------------------------------
-- Legacy standalone addon check
---------------------------------------------------------------------------
local function IsAddonLoadedByName(name, globalRef)
  if globalRef ~= nil then return true end
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, name)
    if ok and loaded then return true end
  elseif IsAddOnLoaded then
    local ok, loaded = pcall(IsAddOnLoaded, name)
    if ok and loaded then return true end
  end
  return false
end

local LEGACY_ADDONS = {
  { name = "RangeForever", global = "RangeForever" },
  { name = "NemesisForever", global = "NemesisForever" },
  { name = "LastHitForever", global = "LastHitForever" },
}

local function WarnLegacyAddons()
  local found = {}
  for _, info in ipairs(LEGACY_ADDONS) do
    if IsAddonLoadedByName(info.name, _G[info.global]) then
      found[#found + 1] = info.name
    end
  end
  if #found > 0 then
    Print("Arsenal Forever already includes " .. table.concat(found, ", ")
      .. ". They auto-pause to avoid duplicates, but you can disable the standalone addon(s) to save load time.")
  end
end

---------------------------------------------------------------------------
-- Startup and events
---------------------------------------------------------------------------
local rebuildPending
local function RebuildSoon()
  if rebuildPending then return end
  rebuildPending = true
  C_Timer.After(1, function()
    rebuildPending = false
    ns.Range:Build()
  end)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, arg, arg2)
  if event == "ADDON_LOADED" then
    if arg == ADDON then
      ArsenalForeverDB = ArsenalForeverDB or {}
      ns.db = ArsenalForeverDB
      for k, v in pairs(ns.DEFAULTS) do
        if ns.db[k] == nil then ns.db[k] = v end
      end
      if type(ns.db.pinOverrides) ~= "table" then ns.db.pinOverrides = {} end
      if type(ns.db.gatherHiddenNodes) ~= "table" then ns.db.gatherHiddenNodes = {} end
      if type(ns.db.worldMapWidth) == "number" and ns.db.worldMapWidth > 440 then
        ns.db.worldMapWidth = 440
      end
      if ns.db.icon ~= "off" then ns.db.icon = "longest" end
      if type(ns.db.killSound) ~= "boolean" then ns.db.killSound = true end
      if not ns.db.execOffsetCalibrated then
        ns.db.execOffsetY = 0
        ns.db.execOffsetCalibrated = true
      end
      ArsenalForeverCharDB = ArsenalForeverCharDB or {}
      ApplyPosition()
      if ns.Nemesis then ns.Nemesis:InitDB() end
    end
  elseif event == "PLAYER_LOGIN" then
    -- Register before Build so synchronous ITEM_DATA_LOAD_RESULT / GET_ITEM_INFO_RECEIVED events aren't missed.
    for _, ev in ipairs({ "SPELLS_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "PLAYER_TALENT_UPDATE" }) do
      pcall(frame.RegisterEvent, frame, ev)
    end
    ns.Range:Build()
    frame:RegisterEvent("PLAYER_TARGET_CHANGED")
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    if ns.Nemesis then ns.Nemesis:Login() end
    ns.mapsActive = IsAddonLoadedByName("MapsForever", _G.MapsForever)
    ns.mapPaused = ns.mapsActive and true or false
    pcall(RegisterSettings)
    ns:ApplySettings()
    ns.Display:Refresh()
    WarnLegacyAddons()
    frame:UnregisterEvent("ADDON_LOADED")
    frame:UnregisterEvent("PLAYER_LOGIN")
    if ns.mapsActive then
      Print("Maps Forever is also enabled. Pausing Arsenal Forever's map, dungeon watcher, and gathering node recorder to avoid duplicates — disable standalone Maps Forever to use Arsenal Forever's built-in Maps tab.")
    end
  elseif event == "PLAYER_TARGET_CHANGED" then
    ns.Display:Refresh()
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    ns.Display:UpdateVisibility()
  elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
    if arg2 ~= false and ns.Range:IsRequestedItem(arg) then RebuildSoon() end
  else
    RebuildSoon()
  end
end)

---------------------------------------------------------------------------
-- /af, /arsenal, /arsenalforever
---------------------------------------------------------------------------
local function List()
  if not UnitExists("target") then
    Print("target something first.")
    return
  end
  local lo, hi, state, detail = ns.Range:Measure("target", true)
  Print(string.format("%s  (%s)", ns.Range.Text(lo, hi), state))
  for _, d in ipairs(detail) do
    local r = d[2] == true and "|cff4dff59in|r" or d[2] == false and "|cffff4433out|r" or "-"
    print(string.format("  %5g yd  %s  %s", d[1], r, d[3]))
  end
end

SLASH_ARSENALFOREVER1 = "/af"
SLASH_ARSENALFOREVER2 = "/arsenal"
SLASH_ARSENALFOREVER3 = "/arsenalforever"
SlashCmdList.ARSENALFOREVER = function(msg)
  local rawMsg = strtrim(msg or "")
  msg = rawMsg:lower()
  if msg == "list" then
    List()
  elseif msg == "unlock" then
    ns:SetUnlocked(true)
  elseif msg == "lock" then
    ns:SetUnlocked(false)
  elseif msg == "reset" then
    ns:ResetPosition()
  elseif msg == "nemesis" or msg == "ledger" then
    if ns.Nemesis and ns.Nemesis.Main then ns.Nemesis.Main:Toggle() end
  elseif msg == "kbdebug" then
    ns.KillingBlow:ToggleDebug()
  elseif msg == "immunedebug" then
    if ns.Immunity then ns.Immunity:Debug() end
  elseif msg == "executedebug" then
    if ns.Execute then ns.Execute:Debug() end
  elseif msg == "aggrodebug" then
    if ns.Aggro then ns.Aggro:Debug() end
  elseif msg == "worlddebug" then
    ns.World:Debug()
  elseif msg == "maps" then
    ns.Options:Show("maps")
  elseif msg == "map" or msg == "worldmap" then
    if ns.WorldMap then ns.WorldMap:Toggle() end
  elseif msg == "dungeons" or msg == "dungeon" or msg == "browse" then
    if ns.WorldMap then ns.WorldMap:OpenDungeonPicker() end
  elseif msg == "mapreset" then
    if ns.WorldMap then ns.WorldMap:Reset() end
  elseif msg == "resetkills" or msg == "clearkills" then
    if ns.WorldMap and ns.WorldMap.ResetBossKills then ns.WorldMap:ResetBossKills() end
  elseif msg == "gather" or msg == "nodes" then
    if ns.WorldMap and ns.WorldMap.PrintGatherStats then ns.WorldMap:PrintGatherStats() end
  elseif msg:match("^addnode") then
    local kind, rest = rawMsg:match("^[Aa][Dd][Dd][Nn][Oo][Dd][Ee]%s+(%S+)%s+(.+)$")
    local name, reqStr = rest, nil
    if rest then
      local nPart, rPart = rest:match("^(.+)%s+(%d+)$")
      if nPart and rPart then name, reqStr = nPart, rPart end
    end
    if ns.WorldMap and ns.WorldMap.AddGatherNodeAtPlayer then
      ns.WorldMap:AddGatherNodeAtPlayer(kind, name, reqStr)
    end
  elseif msg == "cleargather" or msg == "cleargather all" then
    if ns.WorldMap and ns.WorldMap.ClearGatherNodes then ns.WorldMap:ClearGatherNodes(false) end
  elseif msg == "cleargather zone" then
    if ns.WorldMap and ns.WorldMap.ClearGatherNodes then ns.WorldMap:ClearGatherNodes(true) end
  elseif msg == "mapdebug" then
    if ns.WorldMap then ns.WorldMap:Debug() end
  elseif msg == "torchdebug" then
    if ns.Torch then ns.Torch:Debug() end
  elseif msg == "trackdebug" then
    if ns.TrackSwap then ns.TrackSwap:Debug() end
  elseif msg == "hunter" then
    if ns.Hunter and ns.Hunter:IsHunter() then
      ns.Options:Toggle("hunter")
    else
      Print("Hunter settings are only shown on Hunter characters.")
    end
  elseif msg == "hunterdebug" then
    if ns.Hunter then ns.Hunter:Debug() end
  elseif msg == "restockdebug" then
    if ns.Restock then ns.Restock:Debug() end
  elseif msg == "lockdebug" then
    if ns.ItemLock then ns.ItemLock:Debug() end
  elseif msg == "" or msg == "settings" or msg == "options" then
    ns.Options:Toggle()
  else
    Print("range tools, world helpers, maps, and PvP Nemesis ledger.")
    print("  /af - settings   /af maps - Maps tab   /af map - toggle World/Cave/Dungeon Map   /af dungeons - browse dungeons   /af nemesis - open Nemesis Ledger   /af hunter - Hunter tab")
    print("  /af unlock / lock / reset - move indicator   /af gather - node stats   /af addnode <mining|herb> <name> [req]   /af cleargather [zone]   /af mapreset - reset map   /af resetkills - clear boss kills")
    print("  /af list - every range check for your target   /af kbdebug - killing blow trace   /af immunedebug - immunity tracker info   /af executedebug - execute marker info   /af aggrodebug - aggro glow info   /af worlddebug - world crystal trace   /af mapdebug - world map info   /af torchdebug - torch helper info   /af trackdebug - tracking switcher info   /af restockdebug - vendor restock info   /af lockdebug - item lock info   /af hunterdebug - Hunter pet info")
    print("  /nemesis (or /nf) - Nemesis commands (add, target, nearby, list, settings, debug)")
  end
end
