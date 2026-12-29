-- ArsenalForever/Nemesis - Core
-- Namespace, secret-value safety and small shared helpers.

local ADDON, root = ...
local ns = {}
root.Nemesis = ns
ns.root = root
ns.addonName = ADDON
ns.name = ADDON
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "0.1.0"

---------------------------------------------------------------------------
-- Secret-value safety
-- Forever ships the Midnight-era retail API: combat-related returns can be
-- "secret" values that error on comparison/arithmetic. Every API value that
-- feeds logic must pass through Safe() first.
---------------------------------------------------------------------------
local issecretvalue = _G.issecretvalue

function ns.IsSecret(v)
  return issecretvalue ~= nil and issecretvalue(v) or false
end

-- Secrecy must be tested before any comparison: comparing a secret errors.
function ns.Safe(v)
  if ns.IsSecret(v) then return nil end
  return v
end

local function PassResults(ok, ...)
  if not ok then return end
  return ...
end

-- Calls an optional global API (dotted path allowed) and returns its results,
-- or nothing if the function is missing or errors.
function ns.Call(path, ...)
  local fn = _G
  for part in path:gmatch("[^%.]+") do
    if type(fn) ~= "table" then return end
    fn = fn[part]
  end
  if type(fn) ~= "function" then return end
  return PassResults(pcall(fn, ...))
end

function ns.Now()
  return time()
end

function ns.Clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function ns.Trim(s)
  return (s and s:gsub("^%s+", ""):gsub("%s+$", "")) or ""
end

function ns.Plural(n, word)
  return n .. " " .. word .. (n == 1 and "" or "s")
end

-- "12 minutes ago", "3 days ago"
function ns.Ago(ts)
  if not ts or ts == 0 then return ns.L["never"] end
  local d = ns.Now() - ts
  if d < 60 then return ns.L["just now"] end
  if d < 3600 then return string.format(ns.L["%d min ago"], math.floor(d / 60)) end
  if d < 86400 then return string.format(ns.L["%d h ago"], math.floor(d / 3600)) end
  return string.format(ns.L["%d days ago"], math.floor(d / 86400))
end

function ns.Hex(c)
  return string.format("ff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

function ns.Color(text, c)
  return "|c" .. ns.Hex(c) .. tostring(text) .. "|r"
end

function ns.Print(...)
  local prefix = "|cffe7c45bArsenal|r |cffd93a3aNemesis|r:"
  print(prefix, ...)
end

function ns.CurrentZone()
  local z = ns.Safe(GetRealZoneText and GetRealZoneText()) or ns.Safe(GetZoneText and GetZoneText())
  if not z or z == "" then return ns.L["Unknown zone"] end
  return z
end

-- Forever characters have surnames, and the client returns them in the realm
-- slot of UnitName ("Grimjaw", "Bloodfang"). Display both as "Grimjaw Bloodfang".
function ns.DisplayName(rec)
  if not rec or not rec.name then return ns.L["Unknown"] end
  if rec.realm and rec.realm ~= "" then return rec.name .. " " .. rec.realm end
  return rec.name
end

local ARMORY_REGIONS = { US = "us", EU = "eu", KR = "kr", TW = "tw" }

-- Forever armory profiles are per region and slugged "first-last", with no realm.
-- Without a known surname, link to an armory search for the first name instead.
function ns.ArmoryURL(rec)
  if not rec or not rec.name or rec.name == "" then return nil end
  local region = ARMORY_REGIONS[ns.Call("GetCurrentRegionName") or ""] or "us"
  local base = "https://worldofwarcraft.blizzard.com/en-us/forever/" .. region .. "/armory"
  if rec.realm and rec.realm ~= "" then
    return base .. "/character/" .. ((rec.name .. "-" .. rec.realm):lower():gsub("%s+", "-"))
  end
  return base .. "?q=" .. (rec.name:gsub("%s+", "%%20"))
end

local classColorCache = {}
local DEFAULT_CLASS_COLOR = { 0.8, 0.8, 0.8 }
function ns.ClassColor(classFile)
  if not classFile then return DEFAULT_CLASS_COLOR end
  local cached = classColorCache[classFile]
  if cached then return cached end
  local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if c then
    cached = { c.r, c.g, c.b }
    classColorCache[classFile] = cached
    return cached
  end
  return DEFAULT_CLASS_COLOR
end

function ns.ClassName(classFile)
  if not classFile then return nil end
  local names = LOCALIZED_CLASS_NAMES_MALE
  return (names and names[classFile]) or (classFile:sub(1, 1) .. classFile:sub(2):lower())
end

-- "Level 18 Orc Warrior" using only the fields the client actually gave us.
function ns.Describe(rec, withLevel)
  local parts = {}
  if withLevel and rec.level and rec.level > 0 then
    parts[#parts + 1] = string.format(ns.L["Level %d"], rec.level)
  end
  if rec.race then parts[#parts + 1] = rec.race end
  local cls = ns.ClassName(rec.class)
  if cls then parts[#parts + 1] = cls end
  if #parts == 0 then return ns.L["Unknown"] end
  return table.concat(parts, " ")
end
