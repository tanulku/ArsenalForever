-- ArsenalForever - Distance estimator
-- Adapted from Good Range (Estimator.lua, v0.12.0) by Andrii Zolotarenko, under the MIT License below.
--
-- MIT License
--
-- Copyright (c) 2026 Andrii Zolotarenko
--
-- Permission is hereby granted, free of charge, to any person obtaining a copy
-- of this software and associated documentation files (the "Software"), to deal
-- in the Software without restriction, including without limitation the rights
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
-- copies of the Software, and to permit persons to whom the Software is
-- furnished to do so, subject to the following conditions:
--
-- The above copyright notice and this permission notice shall be included in all
-- copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
-- SOFTWARE.

-- PURE: turns a stream of range brackets [lo, hi] into distance estimates.
--   mid  the middle of the bracket (what bracket-only addons show)
--   A    trend: the closing rate from the last two boundary crossings (used by B)
--   B    where the game gives the player's position and the target stands still: the target's
--        spot, fitted to the last few crossings, and the distance to it. Otherwise A plus live speeds
--        (both stopped = freeze), a slowdown when an expected crossing does not come, and a
--        restart into the bracket when you start moving with the estimate pressed on its edge
-- Every crossing is an exact distance, so the error of each estimate is measured there.
local _, ns = ...
ns = ns or {}

local Estimator = {}
Estimator.__index = Estimator

Estimator.WINDOW = 15     -- s; an older crossing is too stale to give a rate
Estimator.DECAY = 2       -- 1/s; how fast B's rate fades while pressed against a bound
Estimator.MAX_SCALE = 3   -- B never scales its rate by more than this
Estimator.PIN = 0.15      -- yd; an estimate this close to a bracket edge counts as pressed on it
Estimator.REACH = 1.5     -- yd; range checks measure edge to edge, positions centre to centre
Estimator.SMOOTH = 0.15   -- s; smoothing of the player's velocity
Estimator.SOFT = 2        -- yd; a guessed rate slows down this close to the bracket edge ahead
Estimator.CREEP = 0.25    -- the slowest it gets there, as a part of the rate
Estimator.RUN = 7         -- yd/s; run speed, the guess when the game hides every speed
Estimator.FIXES = 6       -- crossings kept to place a standing target (see solve)
Estimator.DAMP = 0.1      -- how firmly solve keeps the target point where it was

local function mid(lo, hi)
  return hi and (lo + hi) / 2 or nil
end

function Estimator.new()
  return setmetatable({}, Estimator)
end

function Estimator:valueB(lo, hi)
  if not self.b then return mid(lo, hi) end
  return self.b
end

-- One tick. lo: largest range known to be out (0 if none), hi: smallest range known to be in
-- (nil if none). sp: combined speed of player and target in yd/s, or nil where the game hides
-- it (dungeons): then the estimate stands until a crossing shows something moves, and from there
-- keeps the rate of the last crossings, easing into the next edge. px, py: the player's world
-- position, or nil where the game hides it. still: the target is not moving. mine: the player's
-- own part of sp, or nil if unknown.
function Estimator:update(now, dt, lo, hi, sp, px, py, still, mine)
  local known = sp ~= nil
  -- Inside the smallest step, a target that has stopped is next to you (in melee): when it moves
  -- again it mostly steps around you, not away, so from then on only your own movement moves the
  -- estimate, until it leaves that step.
  if known and mine and sp - mine >= 0.1 then self.targetMovedAt = now end
  if known and mine and lo == 0 and hi then
    if not self.parked and sp - mine < 0.1 then
      self.parked = true
      -- One that ran up to you stops wherever it can hit you from, and its run in is too short
      -- to time: the estimate would stay on whatever it reached, the bottom of the step or its
      -- top alike. Nothing says where in the step it stands, so take the middle.
      if self.b and not self.tx and self.targetMovedAt and now - self.targetMovedAt < 1 then
        self.b = mid(lo, hi)
      end
    end
    if self.parked then sp = mine end
  else
    self.parked = nil
  end
  sp = sp or 0
  if known then
    self.evidence = nil
  elseif self.evidence == nil then
    self.evidence = false   -- speed just went unknown: nothing has shown movement yet
  end
  self:track(dt, px, py)
  if not px or not still then self.tx, self.ty, self.fixes = nil, nil, nil end

  if self.tx then
    -- Position mode: the target stands at (tx, ty); the range is the distance to it.
    local dx, dy = px - self.tx, py - self.ty
    self.b = math.max(0, math.sqrt(dx * dx + dy * dy) - Estimator.REACH)
  elseif self.b then
    local moving = known and sp > 0.05 or not known and self.evidence
    if known and moving and not self.moving then
      -- Starting from rest: if the estimate sits on an edge of the bracket, the only way it can
      -- change is back into the bracket, so start moving that way.
      if self.b <= lo + Estimator.PIN then
        self.bRate, self.refSpeed, self.guessed = sp, sp, true
      elseif hi and self.b >= hi - Estimator.PIN then
        self.bRate, self.refSpeed, self.guessed = -sp, sp, true
      end
    end
    local rate = 0
    if moving then
      rate = self.bRate
      if known and self.refSpeed and self.refSpeed > 0.5 then
        rate = rate * math.min(sp / self.refSpeed, Estimator.MAX_SCALE)
      end
      -- A guessed rate (straight at the target at full speed) is often too fast: rather than
      -- run into the next edge and stop dead there until the game confirms the crossing, ease
      -- in over the last SOFT yards.
      local edge = rate > 0 and hi or rate < 0 and lo or nil
      if (self.guessed or not known) and edge then
        local gap = math.abs(edge - self.b)
        if gap < Estimator.SOFT then rate = rate * math.max(Estimator.CREEP, gap / Estimator.SOFT) end
      end
    end
    self.b = self.b + rate * dt
  end
  self.moving = known and sp > 0.05 or not known and self.evidence
  if known then
    self.spSum = (self.spSum or 0) + sp * dt
    self.spT = (self.spT or 0) + dt
  end

  local oldLo, oldHi = self.lo, self.hi
  local at, dir
  if oldLo then
    if hi and oldLo > 0 and hi <= oldLo then
      at, dir = hi, -1
    elseif oldHi and lo >= oldHi then
      at, dir = lo, 1
    end
  end

  if at then
    -- it happened between the last check and this one: on average half a tick ago
    local t = now - dt / 2
    local last = self.last
    local fresh = last and t - last.t < Estimator.WINDOW and t > last.t
    -- B: the measured rate when it agrees with this crossing's direction, otherwise assume
    -- we are moving straight along the line at the current combined speed.
    local measured = fresh and (at - last.at) / (t - last.t)
    if measured and measured * dir > 0 then
      self.bRate = measured
      self.refSpeed = (self.spT or 0) > 0 and self.spSum / self.spT or nil
      self.guessed = false
      self.pace = math.abs(measured)
    else
      -- with no speed to go by, the pace measured last time (or a run)
      local guess = known and math.max(sp, 1) or self.pace or Estimator.RUN
      self.bRate = dir * guess
      self.refSpeed = known and guess or nil
      self.guessed = true
    end
    -- and it has moved on since: by half a tick at the rate it moves now
    self.b = at + ((known and sp > 0.05 or not known and self.evidence) and self.bRate * dt / 2 or 0)
    if not known then self.evidence = true end
    self.spSum, self.spT = 0, 0
    local lastRec = self._last
    if not lastRec then
      lastRec = {}
      self._last = lastRec
    end
    lastRec.t, lastRec.at = t, at
    self.last = lastRec

    if px and still then
      -- where you stood at the crossing, half a tick back
      local cx, cy = px - (self.vx or 0) * dt / 2, py - (self.vy or 0) * dt / 2
      local fixes = self.fixes
      if not fixes then
        fixes = {}
        self.fixes = fixes
      end
      if #fixes >= Estimator.FIXES then
        local recycled = table.remove(fixes, 1)
        recycled[1], recycled[2], recycled[3] = cx, cy, at + Estimator.REACH
        fixes[#fixes + 1] = recycled
      else
        fixes[#fixes + 1] = { cx, cy, at + Estimator.REACH }
      end
      if self.tx then
        if #self.fixes > 1 then
          if not self.lastSolveT or (t - self.lastSolveT) >= 0.5 then
            self.lastSolveT = t
            self:solve()
          else
            self:pin(px, py, at)
          end
        else
          self:pin(px, py, at)
        end
      elseif self.vx then
        -- First fix: we cross the boundary moving straight along the line, so the target is
        -- ahead of us when we close in and behind us when we back off.
        local v = math.sqrt(self.vx * self.vx + self.vy * self.vy)
        if v > 0.5 then
          local r = (at + Estimator.REACH) * -dir / v
          self.tx, self.ty = px + self.vx * r, py + self.vy * r
        end
      end
    end
  end

  if self.b then
    if self.b < lo then
      self.b = lo
      if self.tx then self:pin(px, py, lo) end
      if self.bRate < 0 then self.bRate = self.bRate * math.max(0, 1 - Estimator.DECAY * dt) end
    elseif hi and self.b > hi then
      self.b = hi
      if self.tx then self:pin(px, py, hi) end
      if self.bRate > 0 then self.bRate = self.bRate * math.max(0, 1 - Estimator.DECAY * dt) end
    end
  end

  self.lo, self.hi = lo, hi
end

-- Smoothed player velocity from position deltas.
function Estimator:track(dt, px, py)
  if not px then
    self.px, self.vx, self.vy = nil, nil, nil
    return
  end
  if self.px and dt > 0 then
    local ivx, ivy = (px - self.px) / dt, (py - self.py) / dt
    local k = math.min(1, dt / Estimator.SMOOTH)
    self.vx = (self.vx or ivx) + (ivx - (self.vx or ivx)) * k
    self.vy = (self.vy or ivy) + (ivy - (self.vy or ivy)) * k
  end
  self.px, self.py = px, py
end

-- Places the target point to fit the kept crossings best: each says the target is on a circle
-- (its range plus REACH) around where you stood. A few damped Gauss-Newton steps from the current
-- point, so a straight run, which says nothing about left or right, keeps the point's side. A
-- point on the line you ran along can't move off it that way, so the solve also starts from a
-- point to each side of it and from its mirror image across that line, and keeps the best fit.
local function fit(fixes, tx, ty)
  local err, prevErr
  for step = 1, 6 do
    local a, b, c, gx, gy = Estimator.DAMP, 0, Estimator.DAMP, 0, 0
    err = 0
    for _, f in ipairs(fixes) do
      local dx, dy = tx - f[1], ty - f[2]
      local len = math.sqrt(dx * dx + dy * dy)
      if len > 1e-6 then
        local ux, uy, r = dx / len, dy / len, len - f[3]
        a, b, c = a + ux * ux, b + ux * uy, c + uy * uy
        gx, gy = gx + ux * r, gy + uy * r
        err = err + r * r
      end
    end
    local det = a * c - b * b
    if step == 6 or det < 1e-9 then break end
    if prevErr and math.abs(prevErr - err) < 1e-4 then break end
    prevErr = err
    local sx, sy = (c * gx - b * gy) / det, (a * gy - b * gx) / det
    tx, ty = tx - sx, ty - sy
    if (sx * sx + sy * sy) < 1e-8 then break end
  end
  return tx, ty, err
end

local solveOffsets = { 0, 2, -2 }

function Estimator:solve()
  local tx, ty = self.tx, self.ty
  local bx, by, best = fit(self.fixes, tx, ty)
  local v = self.vx and math.sqrt(self.vx * self.vx + self.vy * self.vy) or 0
  if v > 0.5 and self.px then
    -- the same point mirrored across the line you run along, and a nudge to each side of it
    local ux, uy = self.vx / v, self.vy / v
    local side = (tx - self.px) * -uy + (ty - self.py) * ux
    solveOffsets[1] = -2 * side
    for _, off in ipairs(solveOffsets) do
      local x, y, err = fit(self.fixes, tx - uy * off, ty + ux * off)
      if err < best - 1e-6 then bx, by, best = x, y, err end
    end
  end
  self.tx, self.ty = bx, by
end

-- Moves the target point along its bearing so that its range is exactly d.
function Estimator:pin(px, py, d)
  local dx, dy = self.tx - px, self.ty - py
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 1e-6 then return end
  local r = (d + Estimator.REACH) / len
  self.tx, self.ty = px + dx * r, py + dy * r
end

ns.Estimator = Estimator
return Estimator
