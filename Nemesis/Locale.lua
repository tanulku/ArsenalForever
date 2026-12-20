-- ArsenalForever/Nemesis - Locale
-- Keys are the enUS strings. Missing translations fall back to the key, so a
-- new locale only needs to override the strings it translates.

local ADDON, root = ...
local ns = root.Nemesis

local L = setmetatable({}, {
  __index = function(t, k)
    rawset(t, k, k)
    return k
  end,
})
ns.L = L

local translations = {
  -- Example for future locales:
  -- deDE = { ["Killed you"] = "Hat dich getötet" },
}

local locale = GetLocale and GetLocale() or "enUS"
for k, v in pairs(translations[locale] or {}) do
  L[k] = v
end
