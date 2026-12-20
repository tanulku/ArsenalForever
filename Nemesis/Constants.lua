-- ArsenalForever/Nemesis - Constants
-- Every balancing number lives here so scoring can be tuned without touching logic.

local ADDON, root = ...
local ns = root.Nemesis

local C = {}
ns.Const = C

C.DB_VERSION = 1

C.HATE = {
  MIN = 0,
  MAX = 100,
  FIRST_DEATH = 15,          -- first confirmed world-PvP death to this player
  REPEAT_DEATH = 10,         -- each additional confirmed death
  QUICK_REPEAT_BONUS = 5,    -- killed again within QUICK_REPEAT_WINDOW
  QUICK_REPEAT_WINDOW = 30 * 60,
  SAME_ZONE_BONUS = 5,       -- killed SAME_ZONE_COUNT+ times in the same zone
  SAME_ZONE_COUNT = 3,
  SIGHTING = 1,              -- spotted again after a prior rivalry
  SIGHTING_WINDOW = 30 * 60, -- max one sighting bonus per window
  REVENGE = -5,              -- confirmed revenge kill
  MANUAL_STEP = 5,           -- Hate More / Cool Off buttons
  MANUAL_MIN = -100,        -- effectively uncapped: Cool Off can reach 0
  MANUAL_MAX = 100,         -- effectively uncapped: Hate More can reach Blood Nemesis
}

-- Ordered low -> high. `min` is the inclusive lower bound.
C.RANKS = {
  { key = "STRANGER",      min = 0,   label = "Stranger" },
  { key = "ENEMY",         min = 10,  label = "Enemy" },
  { key = "HATED",         min = 25,  label = "Hated" },
  { key = "RIVAL",         min = 45,  label = "Rival" },
  { key = "ARCHENEMY",     min = 65,  label = "Archenemy" },
  { key = "NEMESIS",       min = 85,  label = "Nemesis" },
  { key = "BLOOD_NEMESIS", min = 100, label = "Blood Nemesis" },
}

C.CONFIDENCE = {
  CONFIRMED = "CONFIRMED",
  HIGH = "HIGH",
  UNCERTAIN = "UNCERTAIN",
  UNKNOWN = "UNKNOWN",
}

C.ATTRIBUTION = {
  WINDOW = 10,          -- seconds before death that "targeting you" evidence counts
  SEEN_WINDOW = 30,     -- seconds a hostile player stays a prompt candidate after being seen
  CACHE_TTL = 120,      -- forget observed hostiles after this long
  MAX_CANDIDATES = 4,   -- buttons in the "Who killed you?" prompt
  PROMPT_TIMEOUT = 120, -- seconds before an unanswered prompt is dropped
}

C.HISTORY = {
  KIND_DEATH = "DEATH",
  KIND_REVENGE = "REVENGE",
  KIND_SEEN = "SEEN",
  KIND_ADDED = "ADDED",
}

C.UI_REFRESH_THROTTLE = 0.25

C.DEFAULT_SETTINGS = {
  proximityAlerts = true,
  alertSound = true,
  centerAlert = true,
  nameplateMarkers = true,
  trackRevenge = true,
  includeUncertain = false,  -- auto-record a lone UNCERTAIN candidate instead of prompting
  autoRecordHigh = true,     -- auto-record HIGH confidence killers (labeled "likely")
  excludeBattlegrounds = true,
  includeSpecialZones = false,
  alertCooldown = 60,
  minAlertRank = "ENEMY",
  alertDuration = 4,
  historyLimit = 50,
  strongSoundBloodNemesis = true,
  animations = true,
  uiScale = 1.0,
  debug = false,
}
