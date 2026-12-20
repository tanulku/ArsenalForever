-- ArsenalForever/Nemesis - Rankings
-- Maps a 0-100 hate score to a named rank.

local ADDON, root = ...
local ns = root.Nemesis
local C = ns.Const
local L = ns.L

local R = {}
ns.Rankings = R

local indexByKey = {}
for i, rank in ipairs(C.RANKS) do indexByKey[rank.key] = i end

function R:ForScore(score)
  score = score or 0
  for i = #C.RANKS, 1, -1 do
    if score >= C.RANKS[i].min then return C.RANKS[i], i end
  end
  return C.RANKS[1], 1
end

function R:Get(key)
  local i = indexByKey[key] or 1
  return C.RANKS[i], i
end

function R:Index(key)
  return indexByKey[key] or 1
end

function R:Label(key)
  return L[(self:Get(key)).label]
end

function R:AtLeast(key, minKey)
  return self:Index(key) >= self:Index(minKey)
end
