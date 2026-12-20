-- ArsenalForever/Nemesis - Encounter history
-- Per-enemy event log, capped by settings.historyLimit to bound SavedVariables size.

local ADDON, root = ...
local ns = root.Nemesis
local C = ns.Const
local L = ns.L

local H = {}
ns.History = H

local KIND_TEXT = {
  [C.HISTORY.KIND_DEATH] = "Killed you",
  [C.HISTORY.KIND_REVENGE] = "Revenge kill",
  [C.HISTORY.KIND_SEEN] = "Spotted",
  [C.HISTORY.KIND_ADDED] = "Added to ledger",
}

function H:Add(rec, kind, zone, extra)
  rec.history = rec.history or {}
  local entry = { kind = kind, at = ns.Now(), zone = zone }
  if extra then
    for k, v in pairs(extra) do entry[k] = v end
  end
  table.insert(rec.history, 1, entry)
  local cap = (ns.settings and ns.settings.historyLimit) or 50
  while #rec.history > cap do table.remove(rec.history) end
  return entry
end

local function When(ts)
  if date("%Y%m%d", ts) == date("%Y%m%d") then return date("%H:%M", ts) end
  return date("%b %d", ts)
end

function H:Describe(entry)
  local text = L[KIND_TEXT[entry.kind] or entry.kind]
  if entry.kind == C.HISTORY.KIND_DEATH and entry.confidence and entry.confidence ~= C.CONFIDENCE.CONFIRMED then
    text = text .. " " .. L["(likely)"]
  end
  if entry.group then
    text = text .. " " .. string.format(L["(group of %d)"], entry.group)
  end
  local parts = { text }
  if entry.zone then parts[#parts + 1] = entry.zone end
  parts[#parts + 1] = When(entry.at)
  return table.concat(parts, " - ")
end
