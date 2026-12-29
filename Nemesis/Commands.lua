-- ArsenalForever/Nemesis - Slash commands (/nemesis, /nf)

local ADDON, root = ...
local ns = root.Nemesis
local L = ns.L
local C = ns.Const

local Commands = {}
ns.Commands = Commands

-- Splits off a leading name. Quote names that contain spaces: "First Last".
local function TakeName(rest)
  rest = ns.Trim(rest or "")
  if rest:sub(1, 1) == '"' then
    local name, after = rest:match('^"([^"]+)"%s*(.*)$')
    if name then return ns.Trim(name), after end
  end
  local name, after = rest:match("^(%S+)%s*(.*)$")
  return name, after or ""
end

local function CleanSingleName(rest)
  local s = ns.Trim(rest or "")
  if s == "" then return nil end
  return ns.Trim(s:match('^"([^"]+)"$') or s)
end

local function Resolve(text)
  if not text or text == "" then
    ns.Print(L["Name required."])
    return nil
  end
  local matches = ns.Ledger:FindByName(text)
  if #matches == 1 then return matches[1] end
  if #matches == 0 then
    ns.Print(string.format(L["No enemy named %s in your ledger."], text))
  else
    ns.Print(string.format(L["%s matches several enemies; use the full key:"], text))
    for _, rec in ipairs(matches) do print("  " .. rec.key .. "  (" .. ns.Describe(rec, true) .. ")") end
  end
  return nil
end

local function Line(rec)
  local c = ns.Theme:GetRankColor(rec.rank)
  return string.format("%s%s%s  %s  %d  %s  |  killed you %d, revenge %d",
    rec.synthetic and (L["[TEST]"] .. " ") or "", rec.pinned and "* " or "", ns.DisplayName(rec),
    ns.ClassName(rec.class) or "?", rec.hateScore,
    ns.Color(ns.Rankings:Label(rec.rank):upper(), c), rec.deathsTo or 0, rec.revengeKills or 0)
end

-- Prints to chat and flashes the message at the top of the screen.
local function Notify(text, ok)
  ns.Print(text)
  if UIErrorsFrame and UIErrorsFrame.AddMessage then
    if ok then
      UIErrorsFrame:AddMessage(text, 1, 0.82, 0)
    else
      UIErrorsFrame:AddMessage(text, 1, 0.3, 0.3)
    end
  end
end

-- Adds the current enemy target. `openLedger` shows the window afterwards;
-- the minimap right-click passes false so nothing gets in the way.
function Commands:AddTarget(openLedger)
  if not ns.ZoneRules:IsEnemyPlayer("target") then
    Notify(L["Target an enemy-faction player first."], false)
    return
  end
  local info = ns.Ledger:InfoFromUnit("target")
  if not info then
    Notify(L["The game is not exposing that player's identity right now."], false)
    return
  end
  local rec, created = ns.Ledger:FindOrCreate(info)
  if created then
    ns.History:Add(rec, C.HISTORY.KIND_ADDED, ns.CurrentZone())
    ns.Ledger:Changed(rec, "added")
    Notify(string.format(L["%s added to your ledger."], ns.DisplayName(rec)), true)
  else
    Notify(string.format(L["%s is already in your ledger."], ns.DisplayName(rec)), true)
  end
  if openLedger ~= false then
    ns.Main:Show(rec.key)
  elseif ns.Main.Select then
    ns.Main:Select(rec.key)
  end
end

-- Manual add never invents race/class/level: only the name (and realm) typed.
-- Accepts "Name-Realm" or a Forever full name "First Last" (the client reports
-- the surname in the realm slot, so it is stored there to match sightings).
function Commands:Add(text)
  text = ns.Trim(text)
  local name, realm = text:match("^([^%-]+)%-(.+)$")
  if not name then name, realm = text:match("^(%S+)%s+(.+)$") end
  name = ns.Trim(name or text)
  if name == "" then
    ns.Print(L["Usage: /nemesis add <Name-Realm>"])
    return
  end
  local info = { name = name, realm = realm and ns.Trim(realm) or nil }
  local existing = ns.Ledger:FindByName(ns.DisplayName(info))
  if #existing > 0 then
    ns.Print(string.format(L["%s is already in your ledger."], ns.DisplayName(existing[1])))
    return
  end
  local rec = ns.Ledger:FindOrCreate(info)
  ns.History:Add(rec, C.HISTORY.KIND_ADDED, ns.CurrentZone())
  ns.Ledger:Changed(rec, "added")
  ns.Print(string.format(L["%s added to your ledger."], ns.DisplayName(rec)))
end

local function Help()
  ns.Print(L["commands:"])
  local lines = {
    "/nemesis - toggle the ledger",
    "/nemesis show | hide | list | settings",
    "/nemesis nearby - known enemies the game is showing you",
    "/nemesis target - add/show your current target",
    "/nemesis add <Name-Realm>",
    "/nemesis remove <name>",
    "/nemesis note <name> <text>",
    "/nemesis pin <name>",
    "/nemesis debug on | off | events | plates | api | deaths | purge",
    "/nemesis testalert | testprompt | testdeath <name> | testhate <name> <score>",
  }
  for _, l in ipairs(lines) do print("  " .. L[l]) end
end

local function Debug(arg)
  arg = (arg or ""):lower()
  local s = ns.settings
  if arg == "" then
    s.debug = not s.debug
    if ns.Debug then ns.Debug:SetActive(s.debug and ns:IsEnabled()) end
    ns.Print(L["Debug mode"] .. ": " .. (s.debug and "ON" or "OFF"))
  elseif arg == "on" or arg == "off" then
    s.debug = arg == "on"
    if ns.Debug then ns.Debug:SetActive(s.debug and ns:IsEnabled()) end
    ns.Print(L["Debug mode"] .. ": " .. (s.debug and "ON" or "OFF"))
  elseif arg == "events" then
    ns.Debug:PrintEvents(30)
  elseif arg == "plates" then
    ns.Debug:DiagnosePlates()
  elseif arg == "api" then
    ns.Debug:ApiReport()
  elseif arg == "deaths" then
    ns.Debug:PrintSnapshots()
  elseif arg == "last" then
    for _, l in ipairs(ns.DeathAttribution.lastEvidence or { "no death this session" }) do print("  " .. l) end
  elseif arg == "purge" then
    ns.Print(string.format(L["Removed %d synthetic test records."], ns.Ledger:PurgeSynthetic()))
  else
    Help()
  end
end

local function TestRecord(name)
  local rec = ns.Ledger:FindOrCreate({ name = name, synthetic = true })
  return rec
end

local handlers = {
  [""] = function() ns.Main:Toggle() end,
  show = function() ns.Main:Show() end,
  hide = function() ns.Main:Hide() end,
  settings = function() if root.Options then root.Options:Show("nemesisSettings") end end,
  config = function() if root.Options then root.Options:Show("nemesisSettings") end end,
  help = Help,
  list = function()
    local list = ns.Ledger:List()
    table.sort(list, function(a, b) return a.hateScore > b.hateScore end)
    if #list == 0 then ns.Print(L["Your ledger is empty."]) return end
    ns.Print(string.format(L["%d recorded enemies:"], #list))
    for i = 1, math.min(15, #list) do print("  " .. Line(list[i])) end
  end,
  nearby = function()
    local list = ns.Proximity:Nearby()
    if #list == 0 then
      ns.Print(L["No known enemies are currently visible."])
      return
    end
    ns.Print(L["Known enemies the game is showing you:"])
    for _, rec in ipairs(list) do print("  " .. Line(rec)) end
  end,
  target = function()
    local rec = ns.Proximity:MatchUnit("target")
    if rec then ns.Main:Show(rec.key) else Commands:AddTarget() end
  end,
  add = function(rest)
    local name = CleanSingleName(rest)
    if not name then ns.Print(L["Usage: /nemesis add <Name-Realm>"]) return end
    Commands:Add(name)
  end,
  remove = function(rest)
    local rec = Resolve(CleanSingleName(rest))
    if rec and ns.Ledger:Remove(rec.key) then
      ns.Print(string.format(L["%s removed from your ledger."], ns.DisplayName(rec)))
    end
  end,
  note = function(rest)
    local name, text = TakeName(rest)
    local rec = Resolve(name)
    if rec then
      ns.Rivalry:SetNote(rec, text)
      ns.Print(string.format(L["Note saved for %s."], ns.DisplayName(rec)))
    end
  end,
  pin = function(rest)
    local rec = Resolve(CleanSingleName(rest))
    if rec then
      ns.Rivalry:TogglePin(rec)
      ns.Print(string.format(rec.pinned and L["%s pinned."] or L["%s unpinned."], ns.DisplayName(rec)))
    end
  end,
  debug = function(rest) Debug(ns.Trim(rest)) end,
  testalert = function() ns.Alerts:Test() end,
  testprompt = function()
    -- Fake candidates of the opposing faction; picking one records a [TEST] death.
    local horde = ((ns.char and ns.char.faction) or ns.Safe((UnitFactionGroup("player")))) == "Horde"
    local candidates = horde and {
      { name = "Valerian", realm = "Brightblade", race = "Human", class = "PALADIN", synthetic = true },
      { name = "Elyra", realm = "Dawnwhisper", race = "Night Elf", class = "HUNTER", synthetic = true },
    } or {
      { name = "Grimjaw", realm = "Bloodfang", race = "Orc", class = "WARRIOR", synthetic = true },
      { name = "Sneakstab", realm = "Duskmire", race = "Undead", class = "ROGUE", synthetic = true },
    }
    ns.Alerts:Prompt(candidates, { at = ns.Now(), zone = ns.CurrentZone() })
  end,
  testdeath = function(rest)
    local name = CleanSingleName(rest)
    if not name then ns.Print(L["Usage: /nemesis testdeath <name>"]) return end
    ns.Rivalry:RecordDeath({ name = name, synthetic = true }, C.CONFIDENCE.CONFIRMED)
    ns.Print(L["Synthetic test death recorded (marked [TEST]; purge with /nemesis debug purge)."])
  end,
  testhate = function(rest)
    local name, score = TakeName(rest)
    score = tonumber(score)
    if not name or not score then ns.Print(L["Usage: /nemesis testhate <name> <score>"]) return end
    ns.Rivalry:SetTestScore(TestRecord(name), score)
    ns.Print(L["Synthetic test record updated (marked [TEST])."])
  end,
}

SLASH_ARSENALNEMESIS1 = "/nemesis"
SLASH_ARSENALNEMESIS2 = "/nf"
SlashCmdList.ARSENALNEMESIS = function(msg)
  if not ns.char then
    ns.Print(L["Still loading, try again in a moment."])
    return
  end
  msg = ns.Trim(msg or "")
  local cmd, rest = msg:match("^(%S*)%s*(.*)$")
  local fn = handlers[(cmd or ""):lower()]
  if fn then fn(rest) else Help() end
end
