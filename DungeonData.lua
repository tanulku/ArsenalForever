-- ArsenalForever - DungeonData: Catalog of Classic Dungeons (19), the City of
-- Dalaran, and Onyxia's Lair, with floor schematics, real subzone match keywords,
-- entrances/stairways, and ordered boss markers.
-- Every floor exposes texture = nil, hasTexture = false as a clean drop-in hook for
-- future custom .blp/.tga artwork without ever showing a missing-texture square.

local ADDON, ns = ...

local DD = {}
ns.DungeonData = DD

local DEFAULT_ASPECT = 668 / 1002

local LIST = {
  ---------------------------------------------------------------------------
  -- Classic Dungeons (20 — LBRS & UBRS split cleanly)
  ---------------------------------------------------------------------------
  {
    id = "ragefire_chasm",
    name = "Ragefire Chasm",
    category = "classic",
    instanceID = 389,
    levels = "13-18",
    zone = "Orgrimmar",
    floors = {
      {
        name = "The Chasm",
        tileBase = "Interface\\WorldMap\\Ragefire\\Ragefire1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "entry",  label = "Entrance",       x = 0.16, y = 0.22, w = 0.18, h = 0.14, subzones = { "ragefire", "cleft" } },
          { id = "outer",  label = "Lava Bridges",   x = 0.38, y = 0.32, w = 0.20, h = 0.16, subzones = { "chasm", "bridge" } },
          { id = "ring",   label = "Seething Ring",  x = 0.56, y = 0.55, w = 0.21, h = 0.18, subzones = { "seething", "inner" } },
          { id = "altar",  label = "Jergosh's Altar",x = 0.78, y = 0.66, w = 0.19, h = 0.16, subzones = { "altar", "invoker" } },
          { id = "bazz",   label = "Bazzalan's Lair",x = 0.78, y = 0.32, w = 0.19, h = 0.15, subzones = { "bazzalan", "blade" } },
        },
        links = { { "entry", "outer" }, { "outer", "ring" }, { "ring", "altar" }, { "ring", "bazz" } },
        entrances = { { x = 0.611, y = 0.074, label = "Entrance (Orgrimmar)" } },
        bosses = {
          { num = 1, name = "Oggleflint",             x = 0.566, y = 0.384, note = "Trogg leader in upper alcove (near Maur Grimtotem)" },
          { num = 2, name = "Taragaman the Hungerer", x = 0.409, y = 0.578, note = "Central lava island" },
          { num = 3, name = "Jergosh the Invoker",    x = 0.340, y = 0.816, note = "Warlock in lower southern cavern" },
          { num = 4, name = "Bazzalan",               x = 0.420, y = 0.858, note = "Satyr in raised southern alcove" },
        },
      },
    },
  },
  {
    id = "wailing_caverns",
    name = "Wailing Caverns",
    category = "classic",
    instanceID = 43,
    levels = "17-24",
    zone = "The Barrens",
    floors = {
      {
        name = "Wailing Caverns",
        tileBase = "Interface\\WorldMap\\WailingCaverns\\WailingCaverns1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "entry",  label = "Entrance & Pool", x = 0.48, y = 0.78, w = 0.21, h = 0.14, isWater = true, subzones = { "entrance", "disciple", "cavern of mists", "wailing" } },
          { id = "west",   label = "West Wing",       x = 0.20, y = 0.62, w = 0.20, h = 0.16, subzones = { "crag", "cobrahn", "skum", "fanglord" } },
          { id = "north",  label = "Hidden Grotto",   x = 0.24, y = 0.30, w = 0.20, h = 0.16, subzones = { "anacondra", "screaming", "gully" } },
          { id = "east",   label = "East Tunnels",    x = 0.74, y = 0.58, w = 0.21, h = 0.16, isWater = true, subzones = { "kresh", "serpentis", "winding", "chasm" } },
          { id = "verd",   label = "Pit of Fangs",    x = 0.74, y = 0.28, w = 0.20, h = 0.16, subzones = { "everliving", "dreaming", "verdan", "pit of fangs" } },
          { id = "mut",    label = "Naralex's Glade", x = 0.49, y = 0.22, w = 0.19, h = 0.14, subzones = { "naralex", "glade", "mutanus", "dreamer's rock" } },
        },
        links = { { "entry", "west" }, { "west", "north" }, { "entry", "east" }, { "east", "verd" }, { "north", "mut" }, { "verd", "mut" } },
        entrances = { { x = 0.461, y = 0.591, label = "Entrance (The Barrens)" } },
        bosses = {
          { num = 1, name = "Kresh",                 x = 0.386, y = 0.350, note = "Patrols lower river cavern" },
          { num = 2, name = "Lady Anacondra",        x = 0.311, y = 0.430, note = "Fanglord 1 - western ledge" },
          { num = 3, name = "Lord Cobrahn",          x = 0.158, y = 0.566, note = "Fanglord 2 - Crag of the Everliving" },
          { num = 4, name = "Lord Pythas",           x = 0.697, y = 0.606, note = "Fanglord 3 - northern overlook" },
          { num = 5, name = "Skum",                  x = 0.623, y = 0.744, note = "Southern winding cavern" },
          { num = 6, name = "Deviate Faerie Dragon", x = 0.580, y = 0.601, note = "Rare spawn near Lord Serpentis", rare = true },
          { num = 7, name = "Lord Serpentis",        x = 0.616, y = 0.535, note = "Fanglord 4 - upper ramp" },
          { num = 8, name = "Verdan the Everliving", x = 0.551, y = 0.467, note = "Above Pit of Fangs; leap shortcut behind" },
          { num = 9, name = "Mutanus the Devourer",  x = 0.345, y = 0.131, note = "Escort Disciple of Naralex from entrance" },
        },
      },
    },
  },
  {
    id = "the_deadmines",
    name = "The Deadmines",
    category = "classic",
    instanceID = 36,
    levels = "17-26",
    zone = "Westfall",
    floors = {
      {
        name = "The Deadmines",
        tileBase = "Interface\\WorldMap\\TheDeadmines\\TheDeadmines1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "entry",        label = "Entrance",            x = 0.298, y = 0.134, w = 0.16, h = 0.14, subzones = { "mines", "moonbrook" } },
          { id = "upper_tunnel", label = "Upper Tunnels",       x = 0.266, y = 0.378, w = 0.16, h = 0.14 },
          { id = "lower_tunnel", label = "Lower Tunnels",       x = 0.292, y = 0.505, w = 0.16, h = 0.14 },
          { id = "quarry",       label = "Rhahk'Zor's Chamber", x = 0.365, y = 0.612, w = 0.17, h = 0.16, subzones = { "rhahk" } },
          { id = "junction",     label = "Foundry Junction",    x = 0.464, y = 0.602, w = 0.16, h = 0.14 },
          { id = "mill",         label = "Mast Room",           x = 0.504, y = 0.865, w = 0.18, h = 0.16, subzones = { "mast room", "mast", "lumber mill", "lumber", "sneed", "sawmill" } },
        },
        links = { { "entry", "upper_tunnel" }, { "upper_tunnel", "lower_tunnel" }, { "lower_tunnel", "quarry" }, { "quarry", "junction" }, { "junction", "mill" } },
        entrances = {
          { x = 0.298, y = 0.134, label = "Entrance (Westfall)" },
          { x = 0.6534, y = 0.6833, label = "To Ironclad Cove (Floor 2)", targetFloor = 2 },
        },
        bosses = {
          { num = 1, name = "Rhahk'Zor",     x = 0.366, y = 0.610, note = "Opens first gate" },
          { num = 2, name = "Miner Johnson",   x = 0.524, y = 0.502, note = "Rare spawn in side alcove", rare = true },
          { num = 3, name = "Sneed's Shredder", x = 0.468, y = 0.866, note = "Mechanical shredder piloted by Sneed in Mast Room" },
          { num = 4, name = "Sneed",           x = 0.502, y = 0.866, note = "Drops Shredder Master" },
        },
      },
      {
        name = "Ironclad Cove",
        tileBase = "Interface\\WorldMap\\TheDeadmines\\TheDeadmines2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "foundry",    label = "Goblin Foundry",  x = 0.125, y = 0.758, w = 0.19, h = 0.15, subzones = { "goblin foundry", "foundry", "gilnid", "smelt" } },
          { id = "cove_entry", label = "Cove Tunnel",     x = 0.285, y = 0.525, w = 0.18, h = 0.15, subzones = { "tunnel" } },
          { id = "docks",      label = "Cove Docks",      x = 0.490, y = 0.295, w = 0.18, h = 0.16 },
          { id = "cove",       label = "The Juggernaut",  x = 0.605, y = 0.380, w = 0.24, h = 0.22, subzones = { "ironclad cove", "ironclad", "ship", "juggernaut", "juggernaught" } },
        },
        links = { { "foundry", "cove_entry" }, { "cove_entry", "docks" }, { "docks", "cove" } },
        entrances = {
          { x = 0.165, y = 0.843, label = "Back to The Deadmines (Floor 1)", targetFloor = 1 },
          { x = 0.845, y = 0.427, label = "Back Exit (Westfall)" },
        },
        bosses = {
          { num = 5, name = "Gilnid",            x = 0.1242, y = 0.7592, note = "Guards cannon door" },
          { num = 6, name = "Mr. Smite",         x = 0.523, y = 0.194, note = "Dock before the ship" },
          { num = 7, name = "Captain Greenskin", x = 0.6051, y = 0.3742, note = "Main deck" },
          { num = 8, name = "Edwin VanCleef",    x = 0.6051, y = 0.4528, note = "Ship upper cabin" },
          { num = 9, name = "Cookie",            x = 0.6789, y = 0.3343, note = "Bottom deck / stern" },
        },
      },
    },
  },
  {
    id = "shadowfang_keep",
    name = "Shadowfang Keep",
    category = "classic",
    instanceID = 33,
    levels = "22-30",
    zone = "Silverpine Forest",
    floors = {
      {
        name = "The Courtyard",
        tileBase = "Interface\\WorldMap\\ShadowfangKeep\\ShadowfangKeep1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "entry",  label = "Gatehouse",     x = 0.68, y = 0.68, w = 0.18, h = 0.14, subzones = { "gatehouse", "prison", "shadowfang" } },
          { id = "court",  label = "The Courtyard", x = 0.48, y = 0.52, w = 0.20, h = 0.18, subzones = { "the courtyard", "courtyard", "stable" } },
          { id = "chapel", label = "Chapel",        x = 0.28, y = 0.60, w = 0.18, h = 0.16, subzones = { "chapel", "council", "springvale" } },
        },
        links = { { "entry", "court" }, { "court", "chapel" } },
        entrances = {
          { x = 0.705, y = 0.606, label = "Entrance (Silverpine Forest)" },
          { x = 0.365, y = 0.396, label = "To Dining Hall (Floor 2)", targetFloor = 2 },
          { x = 0.310, y = 0.635, label = "To The Wall Walk (Floor 3)", targetFloor = 3 },
        },
        bosses = {
          { num = 1, name = "Rethilgore",                 x = 0.666, y = 0.723, note = "Prison cells; frees captive to open courtyard gate" },
          { num = 2, name = "Fel Steed / Shadow Charger", aliases = { "Fel Steed", "Shadow Charger" }, x = 0.331, y = 0.568, note = "Optional mini-boss in the courtyard stables" },
          { num = 5, name = "Commander Springvale",       x = 0.281, y = 0.604, note = "Council chapel above Dining Hall" },
        },
      },
      {
        name = "Dining Hall",
        tileBase = "Interface\\WorldMap\\ShadowfangKeep\\ShadowfangKeep2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "kitchen", label = "Kitchen",     x = 0.50, y = 0.25, w = 0.18, h = 0.16, subzones = { "kitchen", "butcher", "pantry" } },
          { id = "dining",  label = "Dining Hall", x = 0.34, y = 0.64, w = 0.20, h = 0.22, subzones = { "dining hall", "dining", "banquet", "silverlaine" } },
        },
        links = { { "kitchen", "dining" } },
        entrances = {
          { x = 0.585, y = 0.130, label = "Back to The Courtyard (Floor 1)", targetFloor = 1 },
          { x = 0.435, y = 0.370, label = "Stairs to Chapel (Floor 1)", targetFloor = 1 },
        },
        bosses = {
          { num = 3, name = "Razorclaw the Butcher", x = 0.490, y = 0.250, note = "Kitchen / slaughter room" },
          { num = 4, name = "Baron Silverlaine",     x = 0.304, y = 0.774, note = "Southern end of Dining Hall" },
        },
      },
      {
        name = "The Wall Walk",
        tileBase = "Interface\\WorldMap\\ShadowfangKeep\\ShadowfangKeep3_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "wall", label = "The Wall Walk", x = 0.50, y = 0.50, w = 0.34, h = 0.34, subzones = { "the wall walk", "wall walk", "battlement", "rampart", "walkway" } },
        },
        links = {},
        entrances = {
          { x = 0.5202, y = 0.8548, label = "Back to The Courtyard (Floor 1)", targetFloor = 1 },
          { x = 0.4683, y = 0.4719, label = "To The Vacant Den (Floor 4)", targetFloor = 4 },
        },
        bosses = {
          { num = 6, name = "Deathsworn Captain", x = 0.639, y = 0.550, note = "Rare spawn on upper rampart balcony", rare = true },
        },
      },
      {
        name = "The Vacant Den",
        tileBase = "Interface\\WorldMap\\ShadowfangKeep\\ShadowfangKeep4_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "den", label = "The Vacant Den", x = 0.54, y = 0.50, w = 0.28, h = 0.34, subzones = { "vacant den", "blindwatcher", "watchtower", "odo" } },
        },
        links = {},
        entrances = {
          { x = 0.5216, y = 0.8937, label = "Back to The Wall Walk (Floor 3)", targetFloor = 3 },
          { x = 0.595, y = 0.285, label = "To Lower Observatory (Floor 5)", targetFloor = 5 },
        },
        bosses = {
          { num = 7, name = "Odo the Blindwatcher", x = 0.5437, y = 0.5321, note = "Side chamber inside main keep" },
        },
      },
      {
        name = "Lower Observatory",
        tileBase = "Interface\\WorldMap\\ShadowfangKeep\\ShadowfangKeep5_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "low_obs", label = "Lower Observatory", x = 0.52, y = 0.52, w = 0.28, h = 0.30, subzones = { "lower observatory", "observatory", "fenrus" } },
        },
        links = {},
        entrances = {
          { x = 0.500, y = 0.750, label = "Back to The Vacant Den (Floor 4)", targetFloor = 4 },
          { x = 0.610, y = 0.305, label = "To Upper Observatory (Floor 6)", targetFloor = 6 },
        },
        bosses = {
          { num = 8, name = "Fenrus the Devourer", x = 0.545, y = 0.537, note = "Lower Observatory; triggers voidwalker ambush" },
          { num = 9, name = "Arugal's Voidwalker", x = 0.593, y = 0.539, note = "Optional voidwalker boss summoned after Fenrus the Devourer" },
        },
      },
      {
        name = "Upper Observatory",
        tileBase = "Interface\\WorldMap\\ShadowfangKeep\\ShadowfangKeep6_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "up_obs", label = "Upper Observatory", x = 0.52, y = 0.52, w = 0.28, h = 0.30, subzones = { "upper observatory", "wolf master", "nandos", "gallery" } },
        },
        links = {},
        entrances = {
          { x = 0.490, y = 0.745, label = "Back to Lower Observatory (Floor 5)", targetFloor = 5 },
          { x = 0.600, y = 0.320, label = "To Arugal's Sanctum (Floor 7)", targetFloor = 7 },
        },
        bosses = {
          { num = 10, name = "Wolf Master Nandos", x = 0.564, y = 0.622, note = "Upper Observatory; opens door to Arugal" },
        },
      },
      {
        name = "Arugal's Sanctum",
        tileBase = "Interface\\WorldMap\\ShadowfangKeep\\ShadowfangKeep7_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "sanctum", label = "Arugal's Sanctum", x = 0.64, y = 0.40, w = 0.26, h = 0.28, subzones = { "arugal", "sanctum", "godfrey", "tower", "parapet" } },
        },
        links = {},
        entrances = {
          { x = 0.485, y = 0.855, label = "Back to Upper Observatory (Floor 6)", targetFloor = 6 },
        },
        bosses = {
          { num = 11, name = "Archmage Arugal", x = 0.5958, y = 0.8218, note = "Final boss at top of Shadowfang Keep" },
        },
      },
    },
  },
  {
    id = "blackfathom_deeps",
    name = "Blackfathom Deeps",
    category = "classic",
    instanceID = 48,
    levels = "24-32",
    zone = "Ashenvale",
    floors = {
      {
        name = "The Pool of Ask'ar",
        tileBase = "Interface\\WorldMap\\BlackfathomDeeps\\BlackfathomDeeps1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "pool",  label = "The Pool of Ask'ar", x = 0.36, y = 0.56, w = 0.22, h = 0.20, isWater = true, subzones = { "pool of ask'ar", "ask'ar", "blackfathom", "ghamoo" } },
          { id = "ruins", label = "Moonshrine Ruins",   x = 0.22, y = 0.42, w = 0.20, h = 0.18, subzones = { "moonshrine ruins", "sarevess", "gelihast" } },
          { id = "ledge", label = "The Iron Ledge",     x = 0.56, y = 0.54, w = 0.20, h = 0.18, isWater = true, subzones = { "iron ledge", "lorgus", "aquanis" } },
        },
        links = { { "pool", "ruins" }, { "pool", "ledge" } },
        entrances = {
          { x = 0.455, y = 0.112, label = "Entrance (Ashenvale)" },
          { x = 0.659, y = 0.603, label = "To Moonshrine Sanctum (Floor 2)", targetFloor = 2 },
          { x = 0.617, y = 0.7316, label = "To The Forgotten Pool (Floor 3)", targetFloor = 3 },
        },
        bosses = {
          { num = 1, name = "Ghamoo-ra",     x = 0.330, y = 0.604, note = "Giant turtle in Pool of Ask'ar" },
          { num = 2, name = "Lady Sarevess", x = 0.1132, y = 0.3973, note = "Western naga ledge" },
          { num = 3, name = "Gelihast",      x = 0.5453, y = 0.5679, note = "Murloc shrine" },
        },
      },
      {
        name = "Moonshrine Sanctum",
        tileBase = "Interface\\WorldMap\\BlackfathomDeeps\\BlackfathomDeeps2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "sanctum", label = "Moonshrine Sanctum", x = 0.60, y = 0.72, w = 0.32, h = 0.28, subzones = { "moonshrine sanctum", "sanctum", "twilight", "kelris", "aku'mai" } },
        },
        links = {},
        entrances = {
          { x = 0.388, y = 0.255, label = "Back to Pool of Ask'ar (Floor 1)", targetFloor = 1 },
          { x = 0.8921, y = 0.856, label = "Exit Portal (Ashenvale)" },
        },
        bosses = {
          { num = 4, name = "Lorgus Jett",          x = 0.326, y = 0.700, note = "Optional Twilight Hammer leader" },
          { num = 5, name = "Baron Aquanis",        x = 0.407, y = 0.721, note = "Summoned at Strange Water Globe (Horde)" },
          { num = 6, name = "Twilight Lord Kelris", x = 0.5282, y = 0.8213, note = "Light the 4 candles carefully after killing" },
          { num = 8, name = "Aku'mai",              x = 0.8592, y = 0.8632, note = "Final hydra chamber" },
        },
      },
      {
        name = "The Forgotten Pool",
        tileBase = "Interface\\WorldMap\\BlackfathomDeeps\\BlackfathomDeeps3_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "forgotten", label = "The Forgotten Pool", x = 0.52, y = 0.44, w = 0.28, h = 0.26, isWater = true, subzones = { "forgotten pool", "serra'kis", "forlorn" } },
        },
        links = {},
        entrances = {
          { x = 0.4096, y = 0.625, label = "Back to Pool of Ask'ar (Floor 1)", targetFloor = 1 },
        },
        bosses = {
          { num = 7, name = "Old Serra'kis", x = 0.589, y = 0.305, note = "Underwater thresher in The Forgotten Pool" },
        },
      },
    },
  },
  {
    id = "the_stockade",
    name = "The Stockade",
    category = "classic",
    instanceID = 34,
    levels = "24-32",
    zone = "Stormwind City",
    floors = {
      {
        name = "The Stockade",
        tileBase = "Interface\\WorldMap\\TheStockade\\TheStockade1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "entry",  label = "Entry Hub",    x = 0.50, y = 0.80, w = 0.20, h = 0.14, subzones = { "stockade", "entrance" } },
          { id = "west",   label = "West Wing",    x = 0.22, y = 0.52, w = 0.22, h = 0.24, subzones = { "west", "dextren" } },
          { id = "north",  label = "Center Block", x = 0.50, y = 0.30, w = 0.22, h = 0.22, subzones = { "center", "targorr" } },
          { id = "east",   label = "East Wing",    x = 0.78, y = 0.52, w = 0.22, h = 0.24, subzones = { "east", "kam", "hamhock", "bazil", "bruegal" } },
        },
        links = { { "entry", "west" }, { "entry", "north" }, { "entry", "east" } },
        entrances = { { x = 0.500, y = 0.812, label = "Entrance (Stormwind City)" } },
        bosses = {
          { num = 1, name = "Targorr the Dread",   x = 0.501, y = 0.214, note = "Northern center room (can also spawn in central/west cells)" },
          { num = 2, name = "Kam Deepfury",        x = 0.692, y = 0.309, note = "East wing north cell" },
          { num = 3, name = "Hamhock",             x = 0.782, y = 0.457, note = "East wing octagonal hall" },
          { num = 4, name = "Dextren Ward",        x = 0.219, y = 0.262, note = "West wing hub (spawns in one of the 3 adjoining cells)" },
          { num = 5, name = "Bazil Thredd",        x = 0.857, y = 0.510, note = "Far southeast cell behind East wing hall" },
          { num = 6, name = "Bruegal Ironknuckle", x = 0.608, y = 0.469, note = "Rare spawn (random inner cell in west or east wing)", rare = true },
        },
      },
    },
  },
  {
    id = "gnomeregan",
    name = "Gnomeregan",
    category = "classic",
    instanceID = 90,
    levels = "29-38",
    zone = "Dun Morogh",
    floors = {
      {
        name = "The Hall of Gears",
        tileBase = "Interface\\WorldMap\\Gnomeregan\\Gnomeregan1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "hall",  label = "The Hall of Gears", x = 0.50, y = 0.50, w = 0.24, h = 0.24, subzones = { "the hall of gears", "hall of gears", "the clockwerk run", "clockwerk", "grubbis" } },
          { id = "clean", label = "The Clean Zone",    x = 0.36, y = 0.67, w = 0.16, h = 0.16, subzones = { "the clean zone", "clean zone" } },
        },
        links = { { "hall", "clean" } },
        entrances = {
          { x = 0.642, y = 0.275, label = "Front Entrance (Dun Morogh)" },
          { x = 0.475, y = 0.875, label = "To The Dormitory (Floor 2)", targetFloor = 2 },
        },
        bosses = {
          { num = 1, name = "Grubbis", x = 0.772, y = 0.666, note = "Side cavern escort event with Blastmaster Emi Shortfuse" },
        },
      },
      {
        name = "The Dormitory",
        tileBase = "Interface\\WorldMap\\Gnomeregan\\Gnomeregan2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "dorm", label = "The Dormitory", x = 0.76, y = 0.73, w = 0.22, h = 0.20, subzones = { "the dormitory", "dormitory", "viscous", "electrocutioner" } },
        },
        links = {},
        entrances = {
          { x = 0.758, y = 0.618, label = "Back to The Hall of Gears (Floor 1)", targetFloor = 1 },
          { x = 0.431, y = 0.833, label = "To Launch Bay (Floor 3)", targetFloor = 3 },
        },
        bosses = {
          { num = 2, name = "Viscous Fallout",      x = 0.759, y = 0.464, note = "Irradiated pool in lower Hall of Gears" },
          { num = 3, name = "Electrocutioner 6000", x = 0.242, y = 0.679, note = "Central platform; drops Workshop Key" },
        },
      },
      {
        name = "Launch Bay",
        tileBase = "Interface\\WorldMap\\Gnomeregan\\Gnomeregan3_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "bay",  label = "Launch Bay",       x = 0.27, y = 0.28, w = 0.20, h = 0.22, subzones = { "launch bay", "workshop" } },
          { id = "labs", label = "Engineering Labs", x = 0.44, y = 0.76, w = 0.20, h = 0.22, subzones = { "engineering labs", "engineering", "crowd pummeler" } },
        },
        links = { { "bay", "labs" } },
        entrances = {
          { x = 0.868, y = 0.479, label = "Back Entrance (Workshop Key)" },
          { x = 0.228, y = 0.521, label = "Back to The Dormitory (Floor 2)", targetFloor = 2 },
          { x = 0.515, y = 0.685, label = "To Tinkers' Court (Floor 4)", targetFloor = 4 },
        },
        bosses = {
          { num = 4, name = "Crowd Pummeler 9-60", x = 0.430, y = 0.877, note = "Southern upper walkway of Engineering Labs" },
        },
      },
      {
        name = "Tinkers' Court",
        tileBase = "Interface\\WorldMap\\Gnomeregan\\Gnomeregan4_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "tinker", label = "Tinkers' Court", x = 0.31, y = 0.30, w = 0.24, h = 0.28, subzones = { "tinkers' court", "tinkers", "dark iron", "thermaplugg" } },
        },
        links = {},
        entrances = {
          { x = 0.713, y = 0.773, label = "Back to Launch Bay (Floor 3)", targetFloor = 3 },
        },
        bosses = {
          { num = 5, name = "Dark Iron Ambassador", x = 0.278, y = 0.565, note = "Rare spawn patrolling hallway south of Tinkers' Court", rare = true },
          { num = 6, name = "Mekgineer Thermaplugg", x = 0.315, y = 0.299, note = "Final boss; click bomb dispenser buttons!" },
        },
      },
    },
  },
  {
    id = "razorfen_kraul",
    name = "Razorfen Kraul",
    category = "classic",
    instanceID = 47,
    levels = "29-38",
    zone = "The Barrens",
    floors = {
      {
        name = "Razorfen Kraul",
        tileBase = "Interface\\WorldMap\\RazorfenKraul\\RazorfenKraul1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "entry",  label = "Entry Tunnel",    x = 0.65, y = 0.72, w = 0.18, h = 0.16, subzones = { "razorfen kraul", "roogug" } },
          { id = "east",   label = "Eastern Alcoves", x = 0.82, y = 0.46, w = 0.18, h = 0.20, subzones = { "aggem", "jargba" } },
          { id = "north",  label = "Overlord's Ridge", x = 0.54, y = 0.36, w = 0.20, h = 0.18, subzones = { "ramtusk", "halmgar" } },
          { id = "west",   label = "Bat Caves & Mound", x = 0.18, y = 0.46, w = 0.22, h = 0.30, subzones = { "agathelos", "blind hunter", "charlga" } },
        },
        links = { { "entry", "east" }, { "east", "north" }, { "north", "west" } },
        entrances = { { x = 0.714, y = 0.837, label = "Entrance (The Barrens)" } },
        bosses = {
          { num = 1, name = "Roogug",               x = 0.435, y = 0.580, note = "Optional side ramp immediately left of entrance" },
          { num = 2, name = "Aggem Thorncurse",     x = 0.807, y = 0.519, note = "Eastern thorn alcove" },
          { num = 3, name = "Death Speaker Jargba", x = 0.875, y = 0.415, note = "Far eastern alcove past Aggem" },
          { num = 4, name = "Overlord Ramtusk",     x = 0.576, y = 0.313, note = "Northern ridge" },
          { num = 5, name = "Earthcaller Halmgar",  x = 0.487, y = 0.459, note = "Rare spawn on central elevated ridge", rare = true },
          { num = 6, name = "Agathelos the Raging", x = 0.083, y = 0.687, note = "Southwestern boar pit" },
          { num = 7, name = "Blind Hunter",         x = 0.087, y = 0.487, note = "Rare spawn in southwestern bat caves", rare = true },
          { num = 8, name = "Charlga Razorflank",   x = 0.219, y = 0.310, note = "Final boss on northwestern mound" },
        },
      },
    },
  },
  {
    id = "scarlet_monastery",
    name = "Scarlet Monastery",
    category = "classic",
    instanceID = 189,
    levels = "26-45",
    zone = "Tirisfal Glades",
    floors = {
      {
        name = "Graveyard",
        tileBase = "Interface\\WorldMap\\ScarletMonastery\\ScarletMonastery1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "gy_chamber",  label = "Chamber of Atonement", x = 0.70, y = 0.60, w = 0.16, h = 0.18, subzones = { "chamber of atonement", "atonement", "interrogator", "vishas" } },
          { id = "gy_cloister", label = "Forlorn Cloister",     x = 0.42, y = 0.56, w = 0.30, h = 0.28, subzones = { "forlorn cloister", "forlorn", "graveyard" } },
          { id = "gy_tomb",     label = "Honor's Tomb",         x = 0.24, y = 0.56, w = 0.12, h = 0.16, subzones = { "honor's tomb", "tomb", "thalnos" } },
        },
        links = { { "gy_chamber", "gy_cloister" }, { "gy_cloister", "gy_tomb" } },
        entrances = { { x = 0.843, y = 0.827, label = "Graveyard Wing Entrance" } },
        bosses = {
          { num = 1, name = "Interrogator Vishas", x = 0.721, y = 0.597, note = "Chamber of Atonement" },
          { num = 2, name = "Azshir the Sleepless", x = 0.280, y = 0.472, note = "Rare spawn in Forlorn Cloister (shares spawn with Fallen Champion & Ironspine)", rare = true },
          { num = 3, name = "Fallen Champion",      x = 0.393, y = 0.479, note = "Rare spawn in Forlorn Cloister (shares spawn with Azshir & Ironspine)", rare = true },
          { num = 4, name = "Ironspine",            x = 0.319, y = 0.681, note = "Rare spawn in Forlorn Cloister (shares spawn with Azshir & Fallen Champion)", rare = true },
          { num = 5, name = "Bloodmage Thalnos",    x = 0.243, y = 0.563, note = "Final boss in Honor's Tomb" },
        },
      },
      {
        name = "Library",
        tileBase = "Interface\\WorldMap\\ScarletMonastery\\ScarletMonastery2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "lib_cloister", label = "Huntsman's Cloister",  x = 0.32, y = 0.60, w = 0.20, h = 0.26, subzones = { "huntsman's cloister", "huntsman", "loksey" } },
          { id = "lib_gallery",  label = "Gallery of Treasures", x = 0.48, y = 0.26, w = 0.22, h = 0.20, subzones = { "gallery of treasures", "treasures" } },
          { id = "lib_athenaeum", label = "Athenaeum",           x = 0.83, y = 0.54, w = 0.18, h = 0.34, subzones = { "athenaeum", "library", "doan" } },
        },
        links = { { "lib_cloister", "lib_gallery" }, { "lib_gallery", "lib_athenaeum" } },
        entrances = { { x = 0.133, y = 0.248, label = "Library Wing Entrance" } },
        bosses = {
          { num = 1, name = "Houndmaster Loksey", x = 0.294, y = 0.842, note = "Kennel south of Huntsman's Cloister" },
          { num = 2, name = "Arcanist Doan",      x = 0.834, y = 0.745, note = "Athenaeum rotunda; chest holds The Scarlet Key" },
        },
      },
      {
        name = "Armory",
        tileBase = "Interface\\WorldMap\\ScarletMonastery\\ScarletMonastery3_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "arm_train", label = "Training Grounds",  x = 0.66, y = 0.80, w = 0.14, h = 0.18, subzones = { "the grand vestibule", "vestibule", "training grounds", "training" } },
          { id = "arm_halls", label = "Crusader's Armory", x = 0.74, y = 0.44, w = 0.14, h = 0.34, subzones = { "footman's armory", "crusader's armory", "armory" } },
          { id = "arm_champ", label = "Hall of Champions", x = 0.78, y = 0.11, w = 0.12, h = 0.12, subzones = { "hall of champions", "champions", "herod" } },
        },
        links = { { "arm_train", "arm_halls" }, { "arm_halls", "arm_champ" } },
        entrances = { { x = 0.609, y = 0.955, label = "Armory Entrance (Scarlet Key)" } },
        bosses = {
          { num = 1, name = "Herod", x = 0.788, y = 0.109, note = "Hall of Champions; watch for Whirlwind" },
        },
      },
      {
        name = "Cathedral",
        tileBase = "Interface\\WorldMap\\ScarletMonastery\\ScarletMonastery4_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "cat_gardens", label = "Chapel Gardens",    x = 0.49, y = 0.64, w = 0.18, h = 0.30, subzones = { "chapel gardens", "gardens", "fountain" } },
          { id = "cat_chapel",  label = "Crusader's Chapel", x = 0.49, y = 0.27, w = 0.20, h = 0.24, subzones = { "crusader's chapel", "cathedral", "fairbanks", "mograine", "whitemane" } },
        },
        links = { { "cat_gardens", "cat_chapel" } },
        entrances = { { x = 0.620, y = 0.919, label = "Cathedral Entrance (Scarlet Key)" } },
        bosses = {
          { num = 1, name = "High Inquisitor Fairbanks",  x = 0.555, y = 0.251, note = "Hidden behind torch lever on right wall" },
          { num = 2, name = "Scarlet Commander Mograine", x = 0.491, y = 0.276, note = "Main altar; triggers Whitemane" },
          { num = 3, name = "High Inquisitor Whitemane",  x = 0.492, y = 0.169, note = "Inner sanctum behind Mograine" },
        },
      },
    },
  },
  {
    id = "razorfen_downs",
    name = "Razorfen Downs",
    category = "classic",
    instanceID = 129,
    levels = "37-46",
    zone = "The Barrens",
    floors = {
      {
        name = "Razorfen Downs",
        tileBase = "Interface\\WorldMap\\RazorfenDowns\\RazorfenDowns1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "caller", label = "The Caller's Chamber", x = 0.59, y = 0.34, w = 0.16, h = 0.16, subzones = { "the caller's chamber", "caller", "tuten" } },
          { id = "pens",   label = "The Murder Pens",      x = 0.75, y = 0.14, w = 0.16, h = 0.14, subzones = { "the murder pens", "murder pens", "plaguemaw" } },
          { id = "bone",   label = "The Bone Pile",        x = 0.85, y = 0.47, w = 0.18, h = 0.18, subzones = { "the bone pile", "bone pile", "mordresh" } },
          { id = "spiral", label = "Spiral of Thorns",     x = 0.44, y = 0.62, w = 0.26, h = 0.26, subzones = { "spiral of thorns", "spiral", "glutton", "amnennar", "ragglesnout" } },
        },
        links = { { "caller", "pens" }, { "caller", "bone" }, { "caller", "spiral" } },
        entrances = { { x = 0.237, y = 0.189, label = "Entrance (The Barrens)" } },
        bosses = {
          { num = 1, name = "Tuten'kash",               x = 0.590, y = 0.343, note = "Sound the gong in The Caller's Chamber" },
          { num = 2, name = "Plaguemaw the Rotting",    x = 0.465, y = 0.228, note = "Belnistrasz escort finale in The Murder Pens" },
          { num = 3, name = "Mordresh Fire Eye",        x = 0.861, y = 0.467, note = "The Bone Pile" },
          { num = 4, name = "Ragglesnout",              x = 0.335, y = 0.555, note = "Rare spawn along the Spiral of Thorns huts", rare = true },
          { num = 5, name = "Glutton",                  x = 0.345, y = 0.664, note = "Upper ramp of Spiral of Thorns" },
          { num = 6, name = "Amnennar the Coldbringer", x = 0.445, y = 0.606, note = "Final lich boss atop Spiral of Thorns" },
        },
      },
    },
  },
  {
    id = "uldaman",
    name = "Uldaman",
    category = "classic",
    instanceID = 70,
    levels = "41-51",
    zone = "Badlands",
    floors = {
      {
        name = "Hall of the Keepers",
        tileBase = "Interface\\WorldMap\\Uldaman\\Uldaman1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "keepers", label = "Hall of the Keepers", x = 0.58, y = 0.74, w = 0.22, h = 0.22, subzones = { "hall of the keepers", "dig one", "dig two", "map chamber" } },
          { id = "echomok", label = "Echomok Cavern",      x = 0.28, y = 0.46, w = 0.18, h = 0.32, subzones = { "echomok cavern", "echomok", "dig three", "the stone vault", "stone vault" } },
          { id = "temple",  label = "Temple Hall",         x = 0.46, y = 0.34, w = 0.18, h = 0.28, subzones = { "temple hall", "hall of the crafters", "crafters" } },
        },
        links = { { "keepers", "echomok" }, { "keepers", "temple" }, { "echomok", "temple" } },
        entrances = {
          { x = 0.681, y = 0.729, label = "Front Entrance (Badlands)" },
          { x = 0.285, y = 0.692, label = "Back Entrance (Badlands)" },
          { x = 0.476, y = 0.216, label = "To Khaz'goroth's Seat (Floor 2)", targetFloor = 2 },
        },
        bosses = {
          { num = 1, name = "Revelosh",             x = 0.534, y = 0.726, note = "Western room off Hall of the Keepers" },
          { num = 2, name = "The Lost Dwarves",     x = 0.584, y = 0.920, note = "Dig Two (Horde encounter)" },
          { num = 3, name = "Ironaya",              x = 0.372, y = 0.739, note = "Map Chamber; activate Staff of Prehistoria" },
          { num = 4, name = "Obsidian Sentinel",    x = 0.287, y = 0.602, note = "Echomok Cavern north of Back Entrance" },
          { num = 5, name = "Ancient Stone Keeper", x = 0.475, y = 0.440, note = "Temple Hall" },
          { num = 6, name = "Galgann Firehammer",   x = 0.268, y = 0.328, note = "Dig Three" },
          { num = 7, name = "Grimlok",              x = 0.219, y = 0.257, note = "The Stone Vault" },
        },
      },
      {
        name = "Khaz'goroth's Seat",
        tileBase = "Interface\\WorldMap\\Uldaman\\Uldaman2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "seat", label = "Khaz'goroth's Seat", x = 0.55, y = 0.50, w = 0.24, h = 0.28, subzones = { "khaz'goroth's seat", "khaz'goroth", "archaedas", "norgannon" } },
        },
        links = {},
        entrances = {
          { x = 0.644, y = 0.403, label = "Back to Hall of the Keepers (Floor 1)", targetFloor = 1 },
        },
        bosses = {
          { num = 8, name = "Archaedas", x = 0.553, y = 0.504, note = "Final titan boss; Discs of Norgannon lie north" },
        },
      },
    },
  },
  {
    id = "maraudon",
    name = "Maraudon",
    category = "classic",
    instanceID = 349,
    levels = "46-55",
    zone = "Desolace",
    floors = {
      {
        name = "Caverns of Maraudon",
        tileBase = "Interface\\WorldMap\\Maraudon\\Maraudon1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "foulspore", label = "Foulspore Cavern",  x = 0.28, y = 0.24, w = 0.24, h = 0.26, subzones = { "foulspore cavern", "foulspore", "the noxious hollow", "noxious hollow", "noxxion", "razorlash" } },
          { id = "poison",    label = "Poison Falls",      x = 0.30, y = 0.58, w = 0.22, h = 0.24, isWater = true, subzones = { "poison falls", "poison", "gizlock" } },
          { id = "wicked",    label = "The Wicked Grotto", x = 0.54, y = 0.72, w = 0.26, h = 0.20, subzones = { "the wicked grotto", "wicked grotto", "vyletongue seat", "vyletongue" } },
        },
        links = { { "foulspore", "poison" }, { "wicked", "poison" } },
        entrances = {
          { x = 0.621, y = 0.282, label = "Orange Entrance (Foulspore Cavern)" },
          { x = 0.766, y = 0.657, label = "Purple Entrance (The Wicked Grotto)" },
          { x = 0.258, y = 0.900, label = "To Zaetar's Grave (Floor 2)", targetFloor = 2 },
        },
        bosses = {
          { num = 1, name = "Noxxion",               x = 0.358, y = 0.103, note = "The Noxious Hollow (Orange wing)" },
          { num = 2, name = "Razorlash",             x = 0.163, y = 0.340, note = "Foulspore Cavern (Orange wing)" },
          { num = 3, name = "Meshlok the Harvester", x = 0.247, y = 0.874, note = "Rare bog beast patrolling Poison Falls", rare = true },
          { num = 4, name = "Lord Vyletongue",       x = 0.3758, y = 0.7066, note = "Vyletongue Seat (Purple wing)" },
        },
      },
      {
        name = "Zaetar's Grave",
        tileBase = "Interface\\WorldMap\\Maraudon\\Maraudon2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "falls", label = "Earth Song Falls", x = 0.30, y = 0.44, w = 0.24, h = 0.28, isWater = true, subzones = { "earth song falls", "earth song", "celebras", "landslide" } },
          { id = "grave", label = "Zaetar's Grave",   x = 0.34, y = 0.78, w = 0.26, h = 0.22, isWater = true, subzones = { "zaetar's grave", "zaetar", "rotgrip", "theradras" } },
        },
        links = { { "falls", "grave" } },
        entrances = {
          { x = 0.275, y = 0.068, label = "Back to Caverns of Maraudon (Floor 1)", targetFloor = 1 },
          { x = 0.287, y = 0.452, label = "Scepter of Celebras Portal (Back to Floor 1)", targetFloor = 1 },
        },
        bosses = {
          { num = 6, name = "Celebras the Cursed", x = 0.246, y = 0.139, note = "Crafts Scepter of Celebras" },
          { num = 7, name = "Landslide",           x = 0.409, y = 0.487, note = "Stone cavern east of Earth Song Falls" },
          { num = 5, name = "Tinkerer Gizlock",    x = 0.485, y = 0.686, note = "Central pool cavern" },
          { num = 8, name = "Rotgrip",             x = 0.414, y = 0.817, note = "Underwater channel in Zaetar's Grave" },
          { num = 9, name = "Princess Theradras",  x = 0.259, y = 0.788, note = "Final boss on Zaetar's Grave island" },
        },
      },
    },
  },
  {
    id = "sunken_temple",
    name = "The Temple of Atal'Hakkar",
    category = "classic",
    instanceID = 109,
    aliases = { "Sunken Temple" },
    levels = "50-56",
    zone = "Swamp of Sorrows",
    floors = {
      {
        name = "The Temple of Atal'Hakkar",
        tileBase = "Interface\\WorldMap\\TheTempleofAtalHakkar\\TheTempleofAtalHakkar1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "pit",     label = "The Pit of Sacrifice",      x = 0.50, y = 0.46, w = 0.22, h = 0.26, subzones = { "the pit of sacrifice", "the pit of refuse", "hall of serpents", "hall of the cursed", "hall of masks", "hall of ritual", "hall of bones", "hall of faces", "chamber of blood", "the broken hall", "atal'alarion" } },
          { id = "hakkar",  label = "Sanctum of the Fallen God", x = 0.24, y = 0.46, w = 0.14, h = 0.20, subzones = { "sanctum of the fallen god", "hakkar" } },
          { id = "chosen",  label = "Lair of the Chosen",        x = 0.76, y = 0.46, w = 0.14, h = 0.20, subzones = { "lair of the chosen", "jammal", "ogom" } },
          { id = "dreamer", label = "Chamber of the Dreamer",    x = 0.58, y = 0.87, w = 0.28, h = 0.14, subzones = { "chamber of the dreamer", "dreamscythe", "morphaz", "eranikus" } },
        },
        links = { { "pit", "hakkar" }, { "pit", "chosen" }, { "pit", "dreamer" } },
        entrances = {
          { x = 0.500, y = 0.104, label = "Entrance (Swamp of Sorrows)" },
        },
        bosses = {
          { num = 1, name = "Atal'alarion",          x = 0.502, y = 0.456, note = "Lower Pit of Refuse beneath center; activate 6 Troll statues" },
          { num = 2, name = "Avatar of Hakkar",      x = 0.241, y = 0.453, note = "Sanctum of the Fallen God; summon with Egg of Hakkar" },
          { num = 3, name = "Jammal'an the Prophet", x = 0.761, y = 0.454, note = "Lair of the Chosen; unlocks after killing the 6 balcony trolls (Gasher, Hukku, Loro, Mijan, Zolo, Zul'Lor)" },
          { num = 4, name = "Ogom the Wretched",     x = 0.790, y = 0.396, note = "Lair of the Chosen; fought alongside Jammal'an the Prophet" },
          { num = 5, name = "Dreamscythe & Weaver",  x = 0.4698, y = 0.3475, note = "Southern dragon hall" },
          { num = 6, name = "Morphaz & Hazzas",      x = 0.499, y = 0.866, note = "Eastern dragon corridor before Chamber of the Dreamer" },
          { num = 7, name = "Shade of Eranikus",     x = 0.667, y = 0.873, note = "Chamber of the Dreamer; final dragon boss" },
        },
      },
    },
  },
  {
    id = "blackrock_depths",
    name = "Blackrock Depths",
    category = "classic",
    instanceID = 230,
    levels = "52-60",
    zone = "Blackrock Mountain",
    floors = {
      {
        name = "Detention Block",
        tileBase = "Interface\\WorldMap\\BlackrockDepths\\BlackrockDepths1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "detention", label = "Detention Block",   x = 0.49, y = 0.76, w = 0.22, h = 0.28, subzones = { "detention block", "halls of the law", "ring of the law", "gerstahn", "roccor", "grebmar" } },
          { id = "highway",   label = "Dark Iron Highway", x = 0.34, y = 0.54, w = 0.22, h = 0.16, subzones = { "dark iron highway", "bael'gar", "baelgar" } },
          { id = "crafting",  label = "Hall of Crafting",  x = 0.60, y = 0.26, w = 0.18, h = 0.18, subzones = { "hall of crafting", "incendius", "fineous", "black anvil" } },
        },
        links = { { "detention", "highway" }, { "highway", "crafting" } },
        entrances = {
          { x = 0.330, y = 0.793, label = "Entrance (Blackrock Mountain)" },
          { x = 0.435, y = 0.635, label = "To Shadowforge City (Floor 2)", targetFloor = 2 },
        },
        bosses = {
          { num = 1, name = "High Interrogator Gerstahn", x = 0.474, y = 0.922, note = "Detention Block cell" },
          { num = 2, name = "Lord Roccor",                x = 0.557, y = 0.670, note = "Patrols outer ring of Detention Block" },
          { num = 3, name = "Houndmaster Grebmar",        x = 0.536, y = 0.573, note = "Northern Ring of the Law kennel" },
          { num = 4, name = "Ring of the Law",            aliases = { "Gorosh the Dervish", "Grizzle", "Eviscerator", "Ok'thor the Breaker", "Anub'shiah", "Hedrum the Creeper" }, x = 0.518, y = 0.650, note = "Arena wave boss (Gorosh / Grizzle / Eviscerator / Ok'thor / Anub'shiah / Hedrum)" },
          { num = 5, name = "Theldren",                   x = 0.482, y = 0.662, note = "T0.5 quest event summoned in Ring of the Law with Banner of Provocation", rare = true },
          { num = 6, name = "Bael'Gar",                   x = 0.256, y = 0.530, note = "Western end of Dark Iron Highway" },
          { num = 7, name = "Lord Incendius",             x = 0.565, y = 0.312, note = "Black Anvil bridge north of Shadowforge City" },
          { num = 8, name = "Fineous Darkvire",           x = 0.635, y = 0.211, note = "Hall of Crafting" },
        },
      },
      {
        name = "Shadowforge City",
        tileBase = "Interface\\WorldMap\\BlackrockDepths\\BlackrockDepths2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "garrison", label = "West & East Garrison", x = 0.42, y = 0.80, w = 0.24, h = 0.24, subzones = { "east garrison", "west garrison", "shrine of thaurissan", "the manufactory", "loregrain", "angerforge", "argelmach" } },
          { id = "city",     label = "Shadowforge City",     x = 0.54, y = 0.64, w = 0.22, h = 0.22, subzones = { "shadowforge city", "the domicile", "the black vault", "the iron hall", "the grim guzzler", "stilgiss", "phalanx" } },
          { id = "foundry",  label = "Mold Foundry",         x = 0.52, y = 0.42, w = 0.20, h = 0.20, subzones = { "chamber of enchantment", "mold foundry", "the molten bridge", "the molten core", "flamelash", "panzor" } },
          { id = "throne",   label = "The Imperial Seat",    x = 0.72, y = 0.16, w = 0.36, h = 0.18, subzones = { "summoners' tomb", "the lyceum", "the imperial seat", "the seven", "magmus", "thaurissan" } },
        },
        links = { { "garrison", "city" }, { "city", "foundry" }, { "foundry", "throne" } },
        entrances = {
          { x = 0.439, y = 0.905, label = "Back to Detention Block (Floor 1)", targetFloor = 1 },
        },
        bosses = {
          { num = 9,  name = "Pyromancer Loregrain",      x = 0.550, y = 0.948, note = "Shrine of Thaurissan" },
          { num = 10, name = "Warder Stilgiss",           x = 0.595, y = 0.657, note = "The Black Vault / Domicile" },
          { num = 11, name = "General Angerforge",        x = 0.365, y = 0.829, note = "West Garrison" },
          { num = 12, name = "Golem Lord Argelmach",      x = 0.367, y = 0.647, note = "The Manufactory" },
          { num = 13, name = "Hurley Blackbreath",        x = 0.470, y = 0.597, note = "The Grim Guzzler; smash the Thunderbrew kegs" },
          { num = 14, name = "Ribbly Screwspigot",        x = 0.483, y = 0.587, note = "The Grim Guzzler tavern brawl" },
          { num = 15, name = "Plugger Spazzring",         x = 0.498, y = 0.634, note = "The Grim Guzzler bartender; steals Dark Iron Ale Mug" },
          { num = 16, name = "Phalanx",                   x = 0.522, y = 0.629, note = "The Grim Guzzler bar bouncer" },
          { num = 17, name = "Ambassador Flamelash",      x = 0.538, y = 0.486, note = "Chamber of Enchantment" },
          { num = 18, name = "Panzor the Invincible",     x = 0.486, y = 0.348, note = "Rare golem in Mold Foundry", rare = true },
          { num = 19, name = "The Seven",                 x = 0.539, y = 0.248, note = "Summoners' Tomb gauntlet" },
          { num = 20, name = "Magmus",                    x = 0.803, y = 0.116, note = "Flame hall east of The Lyceum" },
          { num = 21, name = "Emperor Dagran Thaurissan", x = 0.918, y = 0.116, note = "Final boss in The Imperial Seat (with Princess Moira)" },
          { num = 22, name = "Princess Moira Bronzebeard", x = 0.949, y = 0.119, note = "The Imperial Seat; fought alongside Emperor Dagran Thaurissan" },
        },
      },
    },
  },
  {
    id = "lbrs",
    name = "Lower Blackrock Spire",
    category = "classic",
    instanceID = 229,
    wingMatch = { "hordemar", "skitterweb", "tazz'alor", "tazz", "mok'doom", "mok", "halycon", "storehouse", "chamber of battle", "lower" },
    levels = "55-60",
    zone = "Blackrock Mountain",
    floors = {
      {
        name = "Hall of Blackhand",
        tileBase = "Interface\\WorldMap\\BlackrockSpire\\BlackrockSpire4_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "entry", label = "Hall of Blackhand", x = 0.44, y = 0.46, w = 0.22, h = 0.22, subzones = { "hall of blackhand", "blackrock spire", "urok" } },
        },
        links = {},
        entrances = {
          { x = 0.2428, y = 0.3908, label = "Entrance (Blackrock Mountain)" },
          { x = 0.490, y = 0.385, label = "Drop to Hordemar City (Floor 2)", targetFloor = 2 },
        },
        bosses = {
          { num = 6, name = "Urok Doomhowl", x = 0.5249, y = 0.5483, note = "Summoned at Urok's Tribute Pile using Omokk's Head" },
        },
      },
      {
        name = "Hordemar City",
        tileBase = "Interface\\WorldMap\\BlackrockSpire\\BlackrockSpire3_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "hordemar", label = "Hordemar City", x = 0.52, y = 0.54, w = 0.28, h = 0.24, subzones = { "hordemar city", "hordemar", "mok'doom", "omokk" } },
        },
        links = {},
        entrances = {
          { x = 0.495, y = 0.455, label = "Back to Hall of Blackhand (Floor 1)", targetFloor = 1 },
          { x = 0.615, y = 0.545, label = "To Tazz'Alor (Floor 3)", targetFloor = 3 },
        },
        bosses = {
          { num = 1, name = "Highlord Omokk",         x = 0.387, y = 0.591, note = "Mok'Doom ogre ledge; drops Omokk's Head" },
          { num = 2, name = "Spirestone Butcher",     x = 0.499, y = 0.582, note = "Rare Spirestone ogre in Hordemar City", rare = true },
          { num = 3, name = "Spirestone Battle Lord", x = 0.356, y = 0.576, note = "Rare Spirestone ogre near Highlord Omokk", rare = true },
          { num = 4, name = "Spirestone Lord Magus",  x = 0.378, y = 0.632, note = "Rare Spirestone ogre caster near Highlord Omokk", rare = true },
          { num = 5, name = "Burning Felguard",       x = 0.539, y = 0.407, note = "Rare demon summoned by Scarshield Warlocks", rare = true },
        },
      },
      {
        name = "Tazz'Alor",
        tileBase = "Interface\\WorldMap\\BlackrockSpire\\BlackrockSpire1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "tazz", label = "Tazz'Alor", x = 0.58, y = 0.56, w = 0.22, h = 0.20, subzones = { "tazz'alor", "tazz", "voone", "bannok" } },
        },
        links = {},
        entrances = {
          { x = 0.545, y = 0.465, label = "Back to Hordemar City (Floor 2)", targetFloor = 2 },
          { x = 0.610, y = 0.720, label = "To Skitterweb Tunnels (Floor 4)", targetFloor = 4 },
        },
        bosses = {
          { num = 7, name = "War Master Voone", x = 0.525, y = 0.545, note = "Tazz'Alor troll chamber" },
          { num = 8, name = "Mor Grayhoof",     x = 0.525, y = 0.600, note = "T0.5 quest boss summoned in War Master Voone's chamber", rare = true },
        },
      },
      {
        name = "Skitterweb Tunnels",
        tileBase = "Interface\\WorldMap\\BlackrockSpire\\BlackrockSpire2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "web", label = "Skitterweb Tunnels", x = 0.58, y = 0.70, w = 0.22, h = 0.18, subzones = { "skitterweb tunnels", "skitterweb", "vosh'gajin", "smolderweb", "crystal fang" } },
        },
        links = {},
        entrances = {
          { x = 0.545, y = 0.555, label = "Back to Tazz'Alor (Floor 3)", targetFloor = 3 },
          { x = 0.510, y = 0.755, label = "To Halycon's Lair (Floor 5)", targetFloor = 5 },
        },
        bosses = {
          { num = 9,  name = "Bannok Grimaxe",           x = 0.525, y = 0.752, note = "Rare orc spawn in Tazz'Alor / Skitterweb Tunnels", rare = true },
          { num = 10, name = "Shadow Hunter Vosh'gajin", x = 0.554, y = 0.693, note = "Upper bridge before spider cavern" },
          { num = 11, name = "Mother Smolderweb",        x = 0.621, y = 0.742, note = "Skitterweb Tunnels spider cavern" },
          { num = 12, name = "Crystal Fang",             x = 0.665, y = 0.712, note = "Rare spider spawn in Skitterweb Tunnels", rare = true },
        },
      },
      {
        name = "Halycon's Lair",
        tileBase = "Interface\\WorldMap\\BlackrockSpire\\BlackrockSpire5_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "lair", label = "Halycon's Lair", x = 0.46, y = 0.82, w = 0.26, h = 0.14, subzones = { "halycon's lair", "halycon", "the storehouse", "storehouse", "zigris", "gizrul", "ghok" } },
        },
        links = {},
        entrances = {
          { x = 0.555, y = 0.745, label = "Back to Skitterweb Tunnels (Floor 4)", targetFloor = 4 },
          { x = 0.365, y = 0.745, label = "To Chamber of Battle (Floor 6)", targetFloor = 6 },
        },
        bosses = {
          { num = 13, name = "Quartermaster Zigris", x = 0.540, y = 0.845, note = "The Storehouse orc camp" },
          { num = 14, name = "Halycon",              x = 0.380, y = 0.841, note = "Halycon's Lair worg arena" },
          { num = 15, name = "Gizrul the Slavener",  x = 0.393, y = 0.800, note = "Spawns immediately after Halycon is defeated" },
        },
      },
      {
        name = "Chamber of Battle",
        tileBase = "Interface\\WorldMap\\BlackrockSpire\\BlackrockSpire6_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "wyrm", label = "Chamber of Battle", x = 0.57, y = 0.60, w = 0.14, h = 0.14, subzones = { "chamber of battle", "wyrmthalak" } },
        },
        links = {},
        entrances = {
          { x = 0.455, y = 0.600, label = "Back to Halycon's Lair (Floor 5)", targetFloor = 5 },
        },
        bosses = {
          { num = 16, name = "Ghok Bashguud",       x = 0.358, y = 0.600, note = "Rare orc spawn near Chamber of Battle", rare = true },
          { num = 17, name = "Overlord Wyrmthalak", x = 0.578, y = 0.607, note = "Final boss in Chamber of Battle" },
        },
      },
    },
  },
  {
    id = "ubrs",
    name = "Upper Blackrock Spire",
    category = "classic",
    instanceID = 229,
    wingMatch = { "hall of binding", "dragonspire", "rookery", "blackrock stadium", "the furnace", "spire throne", "hall of ascension" },
    levels = "55-60",
    zone = "Blackrock Mountain",
    floors = {
      {
        name = "Dragonspire Hall & Spire Throne",
        tileBase = "Interface\\WorldMap\\BlackrockSpire\\BlackrockSpire7_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "binding", label = "Hall of Binding",  x = 0.32, y = 0.27, w = 0.16, h = 0.16, subzones = { "hall of binding", "dragonspire hall", "dragonspire", "emberseer" } },
          { id = "rookery", label = "The Rookery",      x = 0.37, y = 0.38, w = 0.14, h = 0.12, subzones = { "the rookery", "rookery", "solakar", "jed", "goraluk" } },
          { id = "stadium", label = "Blackrock Stadium", x = 0.49, y = 0.25, w = 0.14, h = 0.18, subzones = { "blackrock stadium", "stadium", "rend", "gyth" } },
          { id = "furnace", label = "The Furnace",      x = 0.64, y = 0.34, w = 0.12, h = 0.22, subzones = { "the furnace", "furnace", "beast" } },
          { id = "throne",  label = "Spire Throne",     x = 0.35, y = 0.50, w = 0.16, h = 0.14, subzones = { "spire throne", "hall of ascension", "drakkisath" } },
        },
        links = { { "binding", "rookery" }, { "binding", "stadium" }, { "stadium", "furnace" }, { "furnace", "throne" } },
        entrances = {
          { x = 0.3239, y = 0.1789, label = "Entrance (Seal of Ascension)" },
        },
        bosses = {
          { num = 1, name = "Pyroguard Emberseer",     x = 0.303, y = 0.2579, note = "Hall of Binding; clear Blackhand Incarcerators" },
          { num = 2, name = "Solakar Flamewreath",     x = 0.366, y = 0.381, note = "The Rookery wave event" },
          { num = 3, name = "Jed Runewatcher",         x = 0.425, y = 0.255, note = "Rare spawn patrolling Dragonspire Hall", rare = true },
          { num = 4, name = "Goraluk Anvilcrack",      x = 0.425, y = 0.345, note = "Optional armorsmith in Dragonspire Hall" },
          { num = 5, name = "Gyth",                    x = 0.487, y = 0.220, note = "Blackrock Stadium; Rend Blackhand's black drake mount" },
          { num = 6, name = "Warchief Rend Blackhand", x = 0.4881, y = 0.2572, note = "Blackrock Stadium waves + Gyth" },
          { num = 7, name = "The Beast",               x = 0.643, y = 0.311, note = "The Furnace; watch knockback & fear" },
          { num = 8, name = "Lord Valthalak",          x = 0.625, y = 0.365, note = "T0.5 quest boss summoned in The Beast's hall", rare = true },
          { num = 9, name = "General Drakkisath",      x = 0.350, y = 0.500, note = "Final boss in Spire Throne" },
        },
      },
    },
  },
  {
    id = "dire_maul",
    name = "Dire Maul",
    category = "classic",
    instanceID = 429,
    levels = "55-60",
    zone = "Feralas",
    floors = {
      {
        name = "East: Warpwood Quarter",
        tileBase = "Interface\\WorldMap\\DireMaul\\DireMaul5_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "e_warp", label = "Warpwood Quarter", x = 0.34, y = 0.50, w = 0.34, h = 0.44, subzones = { "warpwood quarter", "warpwood", "hidden reach", "pusillin", "lethtendris" } },
        },
        links = {},
        entrances = {
          { x = 0.0705, y = 0.3898, label = "East Entrance (West Door)" },
          { x = 0.1639, y = 0.8505, label = "East Entrance (South Door)" },
          { x = 0.9551, y = 0.5067, label = "Back Exit (After Alzzin)" },
          { x = 0.4402, y = 0.565, label = "To Shrine of Eldretharr (Floor 2)", targetFloor = 2 },
        },
        bosses = {
          { num = 1, name = "Pusillin",    x = 0.7397, y = 0.3587, note = "Chase imp from entrance to Conservatory for Crescent Key" },
          { num = 2, name = "Lethtendris", x = 0.4399, y = 0.4765, note = "Upper central platform (with Pimgib)" },
        },
      },
      {
        name = "East: Shrine of Eldretharr",
        tileBase = "Interface\\WorldMap\\DireMaul\\DireMaul6_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "e_shrine", label = "The Shrine of Eldretharr", x = 0.54, y = 0.52, w = 0.32, h = 0.48, subzones = { "shrine of eldretharr", "eldretharr", "conservatory", "zevrim", "hydrospawn", "alzzin" } },
        },
        links = {},
        entrances = {
          { x = 0.28, y = 0.5521, label = "East Courtyard Entrance" },
          { x = 0.4675, y = 0.2834, label = "Back to Warpwood Quarter (Floor 1)", targetFloor = 1 },
        },
        bosses = {
          { num = 3, name = "Zevrim Thornhoof",      x = 0.538, y = 0.7115, note = "Sacrifice altar" },
          { num = 4, name = "Hydrospawn",            x = 0.5792, y = 0.7428, note = "Lower water pool" },
          { num = 5, name = "Alzzin the Wildshaper", x = 0.5661, y = 0.2864, note = "The Shrine of Eldretharr; opens exit tunnel" },
          { num = 6, name = "Isalien",               x = 0.5897, y = 0.3181, note = "T0.5 quest boss summoned in Alzzin the Wildshaper's hall", rare = true },
        },
      },
      {
        name = "West: Capital Gardens",
        tileBase = "Interface\\WorldMap\\DireMaul\\DireMaul2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "w_gard", label = "Capital Gardens", x = 0.46, y = 0.52, w = 0.50, h = 0.50, subzones = { "capital gardens", "tendris", "illyanna", "tsu'zee" } },
        },
        links = {},
        entrances = {
          { x = 0.9367, y = 0.5099, label = "West Entrance (North Door)" },
          { x = 0.9356, y = 0.7169, label = "West Entrance (South Door)" },
          { x = 0.245, y = 0.195, label = "Up to Court of the Highborne (Floor 4)", targetFloor = 4 },
          { x = 0.1472, y = 0.5302, label = "To Prison of Immol'thar (Floor 5)", targetFloor = 5 },
        },
        bosses = {
          { num = 7, name = "Tendris Warpwood",  x = 0.3363, y = 0.5312, note = "Protector ancient in central plaza" },
          { num = 8, name = "Illyanna Ravenoak", x = 0.2053, y = 0.7834, note = "Southwestern terrace (with Ferra)" },
        },
      },
      {
        name = "West: Court of the Highborne",
        tileBase = "Interface\\WorldMap\\DireMaul\\DireMaul3_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "w_court", label = "Court of the Highborne", x = 0.40, y = 0.48, w = 0.28, h = 0.46, subzones = { "court of the highborne", "highborne", "kalendris" } },
        },
        links = {},
        entrances = {
          { x = 0.3838, y = 0.1203, label = "Down to Capital Gardens (Floor 3)", targetFloor = 3 },
        },
        bosses = {
          { num = 9,  name = "Tsu'zee",            x = 0.323, y = 0.143, note = "Rare spawn in Court of the Highborne", rare = true },
          { num = 10, name = "Magister Kalendris", x = 0.3366, y = 0.4473, note = "Upper balcony" },
        },
      },
      {
        name = "West: Prison of Immol'thar",
        tileBase = "Interface\\WorldMap\\DireMaul\\DireMaul4_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "w_pris", label = "Prison of Immol'thar", x = 0.46, y = 0.46, w = 0.44, h = 0.48, subzones = { "prison of immol'thar", "immol'thar", "athenaeum", "tortheldrin" } },
        },
        links = {},
        entrances = {
          { x = 0.7654, y = 0.2348, label = "Back to Capital Gardens (Floor 3)", targetFloor = 3 },
        },
        bosses = {
          { num = 11, name = "Immol'thar",         x = 0.3486, y = 0.5738, note = "Disable 5 arcane pylons to drop forcefield" },
          { num = 12, name = "Lord Hel'nurath",    x = 0.3712, y = 0.5111, note = "Warlock Dreadsteed quest boss summoned in Immol'thar's prison", rare = true },
          { num = 13, name = "Prince Tortheldrin", x = 0.6222, y = 0.2329, note = "The Athenaeum library throne" },
        },
      },
      {
        name = "North: Gordok Commons",
        tileBase = "Interface\\WorldMap\\DireMaul\\DireMaul1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "n_gordok", label = "Gordok Commons", x = 0.48, y = 0.56, w = 0.48, h = 0.50, subzones = { "gordok commons", "gordok", "halls of destruction", "mol'dar", "slip'kik", "kromcrush", "cho'rush" } },
        },
        links = {},
        entrances = {
          { x = 0.7195, y = 0.9228, label = "North Entrance (Crescent Key)" },
        },
        bosses = {
          { num = 14, name = "Guard Mol'dar",         x = 0.6129, y = 0.6841, note = "Optional for Tribute run" },
          { num = 15, name = "Stomper Kreeg",         x = 0.6954, y = 0.7559, note = "Optional for Tribute run" },
          { num = 16, name = "Guard Fengus",          x = 0.496, y = 0.7792, note = "Courtyard guard; drops Gordok Courtyard Key" },
          { num = 17, name = "Guard Slip'kik",        x = 0.2656, y = 0.5686, note = "Trapable in ice for Tribute run" },
          { num = 18, name = "Captain Kromcrush",     x = 0.3196, y = 0.4988, note = "Optional for Tribute run" },
          { num = 19, name = "Cho'Rush the Observer", x = 0.2936, y = 0.284, note = "Ogre mage fought alongside King Gordok" },
          { num = 20, name = "King Gordok",           x = 0.3187, y = 0.2635, note = "Final boss on Gordok's Seat (with Cho'Rush the Observer)" },
        },
      },
    },
  },
  {
    id = "stratholme",
    name = "Stratholme",
    category = "classic",
    instanceID = 329,
    levels = "58-60",
    zone = "Eastern Plaguelands",
    floors = {
      {
        name = "Crusaders' Square (Live)",
        tileBase = "Interface\\WorldMap\\Stratholme\\Stratholme1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "l_sq",   label = "King's Square",     x = 0.66, y = 0.46, w = 0.26, h = 0.34, subzones = { "main gate", "king's square", "market row", "festival lane", "alonsus chapel", "forresten", "unforgiven", "skul" } },
          { id = "l_crus", label = "Crusaders' Square", x = 0.44, y = 0.26, w = 0.22, h = 0.18, subzones = { "crusaders' square", "crusader's square", "timmy" } },
          { id = "l_bast", label = "The Scarlet Bastion", x = 0.22, y = 0.62, w = 0.26, h = 0.36, subzones = { "the scarlet bastion", "the hall of lights", "the hoard", "the crimson throne", "malor", "willey", "galford", "balnazzar" } },
        },
        links = { { "l_sq", "l_crus" }, { "l_crus", "l_bast" } },
        entrances = {
          { x = 0.640, y = 0.878, label = "Main Gate Entrance (West)" },
          { x = 0.687, y = 0.879, label = "Main Gate Entrance (East)" },
          { x = 0.892, y = 0.332, label = "To The Gauntlet / Undead Side (Floor 2)", targetFloor = 2 },
        },
        bosses = {
          { num = 1,  name = "The Unforgiven",         x = 0.735, y = 0.205, note = "Festival Lane / Market Row corner" },
          { num = 2,  name = "Hearthsinger Forresten", x = 0.606, y = 0.328, note = "Rare patrol in King's Square / Market Row", rare = true },
          { num = 3,  name = "Skul",                   x = 0.575, y = 0.652, note = "Rare spawn patrolling King's Square", rare = true },
          { num = 4,  name = "Ezra Grimm",             aliases = { "Fras Siabi" }, x = 0.558, y = 0.684, note = "Optional tobacco shop boss in King's Square" },
          { num = 5,  name = "Postmaster Malown",      x = 0.800, y = 0.440, note = "Summoned by opening 3 Stratholme Postboxes" },
          { num = 6,  name = "Timmy the Cruel",        x = 0.387, y = 0.359, note = "Crusaders' Square (spawns after clearing courtyard)" },
          { num = 7,  name = "Malor the Zealous",      x = 0.298, y = 0.409, note = "Entrance to The Scarlet Bastion" },
          { num = 8,  name = "Crimson Hammersmith",    x = 0.127, y = 0.483, note = "Optional forge boss inside The Scarlet Bastion" },
          { num = 9,  name = "Cannon Master Willey",   x = 0.043, y = 0.511, note = "The Hoard armory" },
          { num = 10, name = "Archivist Galford",      x = 0.273, y = 0.750, note = "Scarlet Bastion hall" },
          { num = 11, name = "Balnazzar",              x = 0.204, y = 0.819, note = "The Crimson Throne (Grand Crusader Dathrohan)" },
          { num = 12, name = "Jarien and Sothos",      aliases = { "Jarien", "Sothos" }, x = 0.236, y = 0.838, note = "T0.5 quest bosses summoned in Balnazzar's Crimson Throne", rare = true },
        },
      },
      {
        name = "The Gauntlet (Undead)",
        tileBase = "Interface\\WorldMap\\Stratholme\\Stratholme2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "u_elders", label = "Elders' Square", x = 0.62, y = 0.70, w = 0.18, h = 0.22, subzones = { "service entrance", "elders' square", "elders" } },
          { id = "u_gaunt",  label = "The Gauntlet",   x = 0.64, y = 0.38, w = 0.24, h = 0.28, subzones = { "the gauntlet", "gauntlet", "anastari", "nerub", "maleki", "stonespine" } },
          { id = "u_slaugh", label = "Slaughter Square", x = 0.44, y = 0.20, w = 0.22, h = 0.18, subzones = { "slaughter square", "the slaughter house", "barthilas", "ramstein", "rivendare" } },
        },
        links = { { "u_elders", "u_gaunt" }, { "u_gaunt", "u_slaugh" } },
        entrances = {
          { x = 0.658, y = 0.905, label = "Service Entrance (Key to the City)" },
          { x = 0.586, y = 0.766, label = "Back to Crusaders' Square / Live Side (Floor 1)", targetFloor = 1 },
        },
        bosses = {
          { num = 13, name = "Stonespine",             x = 0.650, y = 0.490, note = "Rare gargoyle patrolling The Gauntlet", rare = true },
          { num = 14, name = "Baroness Anastari",      x = 0.744, y = 0.465, note = "Eastern Ziggurat" },
          { num = 15, name = "Black Guard Swordsmith", x = 0.751, y = 0.517, note = "Optional forge boss near Baroness Anastari" },
          { num = 16, name = "Nerub'enkan",            x = 0.573, y = 0.462, note = "Western Ziggurat" },
          { num = 17, name = "Maleki the Pallid",      x = 0.674, y = 0.217, note = "Northern Ziggurat" },
          { num = 18, name = "Magistrate Barthilas",   x = 0.568, y = 0.154, note = "Guards Slaughter Square gate" },
          { num = 19, name = "Ramstein the Gorger",    x = 0.456, y = 0.198, note = "Slaughter Square; opens Baron's door" },
          { num = 20, name = "Baron Rivendare",        x = 0.391, y = 0.204, note = "The Slaughter House; 45-min bonus timer" },
        },
      },
    },
  },
  {
    id = "scholomance",
    name = "Scholomance",
    category = "classic",
    instanceID = 289,
    levels = "58-60",
    zone = "Western Plaguelands",
    floors = {
      {
        name = "The Reliquary",
        tileBase = "Interface\\WorldMap\\Scholomance\\Scholomance1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "rel", label = "The Reliquary", x = 0.60, y = 0.58, w = 0.32, h = 0.38, subzones = { "the reliquary", "reliquary", "blood steward" } },
        },
        links = {},
        entrances = {
          { x = 0.1802, y = 0.7100, label = "Entrance (Skeleton Key)" },
          { x = 0.7965, y = 0.2352, label = "To Chamber of Summoning (Floor 2)", targetFloor = 2 },
        },
        bosses = {
          { num = 15, name = "Blood Steward of Kirtonos", x = 0.6549, y = 0.5971, note = "The Reliquary; drops Blood of Innocents to summon Kirtonos", rare = true },
        },
      },
      {
        name = "Chamber of Summoning",
        tileBase = "Interface\\WorldMap\\Scholomance\\Scholomance2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "summon", label = "Chamber of Summoning", x = 0.50, y = 0.46, w = 0.32, h = 0.50, subzones = { "chamber of summoning", "the viewing room", "kirtonos", "marduk", "vectus" } },
        },
        links = {},
        entrances = {
          { x = 0.507, y = 0.139, label = "Back to The Reliquary (Floor 1)", targetFloor = 1 },
          { x = 0.2308, y = 0.5451, label = "Down to Jandice's Crypt (Floor 3)", targetFloor = 3 },
          { x = 0.4843, y = 0.8872, label = "Down to The Great Ossuary (Floor 3)", targetFloor = 3 },
          { x = 0.5589, y = 0.682, label = "Up to The Upper Study (Floor 3)", targetFloor = 3 },
          { x = 0.5757, y = 0.8901, label = "Down to The Laboratory (Floor 4)", targetFloor = 4 },
        },
        bosses = {
          { num = 1, name = "Kirtonos the Herald", x = 0.6044, y = 0.1821, note = "Summon on Chamber of Summoning porch with Blood of Innocents" },
          { num = 4, name = "Marduk Blackpool",    x = 0.4657, y = 0.7026, note = "The Viewing Room" },
          { num = 5, name = "Vectus",              x = 0.5172, y = 0.7348, note = "The Viewing Room" },
        },
      },
      {
        name = "The Upper Study & Ossuary",
        tileBase = "Interface\\WorldMap\\Scholomance\\Scholomance3_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "upper", label = "The Upper Study & Ossuary", x = 0.50, y = 0.44, w = 0.54, h = 0.48, subzones = { "the great ossuary", "hall of secrets", "hall of the damned", "the coven", "jandice", "rattlegore", "darkreaver", "polkelt", "krastinov", "malicia" } },
        },
        links = {},
        entrances = {
          { x = 0.4932, y = 0.5682, label = "Back to Chamber of Summoning (Floor 2)", targetFloor = 2 },
          { x = 0.4975, y = 0.1235, label = "Down to Headmaster's Study (Floor 4)", targetFloor = 4 },
        },
        bosses = {
          { num = 2,  name = "Jandice Barov",            x = 0.557, y = 0.182, note = "Hidden crypt beneath Chamber of Summoning" },
          { num = 3,  name = "Rattlegore",               x = 0.4985, y = 0.2535, note = "The Great Ossuary; drops Viewing Room Key" },
          { num = 16,  name = "Death Knight Darkreaver",  x = 0.455, y = 0.280, note = "Paladin mount quest boss summoned in The Great Ossuary", rare = true },
          { num = 10,  name = "Lorekeeper Polkelt",       x = 0.2288, y = 0.3189, note = "Hall of Secrets (Upper North room)" },
          { num = 9, name = "Doctor Theolen Krastinov", x = 0.7913, y = 0.3218, note = "Hall of the Damned (Upper East room — The Butcher)" },
          { num = 8, name = "Instructor Malicia",       x = 0.5008, y = 0.6772, note = "The Coven (Upper South room)" },
        },
      },
      {
        name = "Headmaster's Study & Laboratory",
        tileBase = "Interface\\WorldMap\\Scholomance\\Scholomance4_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "study", label = "Headmaster's Study & Laboratory", x = 0.50, y = 0.42, w = 0.52, h = 0.48, subzones = { "headmaster's study", "the headmaster's study", "the laboratory", "the shadow vault", "barov family vault", "vault of the ravenian", "ras", "kormok", "illucia", "alexei", "ravenian", "gandling" } },
        },
        links = {},
        entrances = {
          { x = 0.6057, y = 0.3184, label = "Up to Chamber of Summoning (Floor 2)", targetFloor = 2 },
          { x = 0.4999, y = 0.1822, label = "Up to The Upper Study (Floor 3)", targetFloor = 3 },
        },
        bosses = {
          { num = 7,  name = "Ras Frostwhisper",    x = 0.2994, y = 0.3362, note = "The Laboratory" },
          { num = 6,  name = "Kormok",              x = 0.3507, y = 0.3648, note = "T0.5 quest boss summoned in The Laboratory", rare = true },
          { num = 13, name = "Lady Illucia Barov",  x = 0.242, y = 0.198, note = "The Shadow Vault (Lower North room; watch Mind Control)" },
          { num = 12, name = "Lord Alexei Barov",   x = 0.7202, y = 0.336, note = "Barov Family Vault (Lower East room)" },
          { num = 11, name = "The Ravenian",        x = 0.4989, y = 0.7295, note = "Vault of the Ravenian (Lower South room)" },
          { num = 14, name = "Darkmaster Gandling", x = 0.5048, y = 0.3204, note = "Headmaster's Study; spawns after clearing all 6 side rooms" },
        },
      },
    },
  },

  ---------------------------------------------------------------------------
  -- Live Raids (3: Onyxia's Lair + 2 WoW Forever Raids)
  ---------------------------------------------------------------------------
  {
    id = "onyxias_lair",
    name = "Onyxia's Lair",
    category = "raid",
    instanceID = 249,
    levels = "60",
    zone = "Dustwallow Marsh",
    floors = {
      {
        name = "Onyxia's Lair",
        tileBase = "Interface\\WorldMap\\OnyxiasLair\\OnyxiasLair1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "entry", label = "Guard Tunnel", x = 0.42, y = 0.52, w = 0.24, h = 0.40, subzones = { "onyxia's lair", "tunnel" } },
          { id = "pit",   label = "Onyxia's Pit", x = 0.67, y = 0.38, w = 0.24, h = 0.34, subzones = { "onyxia", "brood", "whelp" } },
        },
        links = { { "entry", "pit" } },
        entrances = { { x = 0.339, y = 0.206, label = "Entrance (Drakefire Amulet)" } },
        bosses = {
          { num = 1, name = "Onyxia", x = 0.676, y = 0.310, note = "Watch tail sweep, whelp caves & Deep Breath" },
        },
      },
    },
  },
  {
    id = "city_of_dalaran",
    name = "City of Dalaran",
    category = "forever",
    customForever = true,
    instanceID = 2959,
    aliases = { "city of dalaran", "dalaran" },
    levels = "28-35",
    zone = "Alterac Mountains",
    floors = {
      {
        name = "The Underbelly (Sewers)",
        tileBase = "Interface\\WorldMap\\DalaranCity\\DalaranCity2_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "sewer_in",   label = "Sewer Entrance",   x = 0.22, y = 0.50, w = 0.22, h = 0.24, isWater = true, subzones = { "sewer", "cantrips & crows" } },
          { id = "underbelly", label = "The Underbelly",   x = 0.55, y = 0.50, w = 0.28, h = 0.28, isWater = true, subzones = { "the underbelly", "underbelly", "atrexis", "lyn" } },
          { id = "ascent",     label = "Ascent to Streets", x = 0.84, y = 0.50, w = 0.18, h = 0.22, subzones = { "underbelly stairs" } },
        },
        links = { { "sewer_in", "underbelly" }, { "underbelly", "ascent" } },
        entrances = {
          { x = 0.07, y = 0.50, label = "Sewer Entrance (Alterac Mountains)" },
          { x = 0.683, y = 0.508, label = "Up to City of Dalaran Streets (Floor 2)", targetFloor = 2 },
        },
        bosses = {
          { num = 1, name = "Atrexis the Grave Knight", x = 0.4911, y = 0.452, note = "Ritual circle in The Underbelly with Kirin Tor Necromancers (disarms)" },
          { num = 2, name = "Lyn the Ignored",          x = 0.6197, y = 0.1522, rare = true, note = "Rare elite in The Underbelly" },
        },
      },
      {
        name = "City of Dalaran (Streets)",
        tileBase = "Interface\\WorldMap\\DalaranCity\\DalaranCity1_",
        texture = nil,
        hasTexture = false,
        aspect = DEFAULT_ASPECT,
        rooms = {
          { id = "terrace",  label = "Runeweaver Square",    x = 0.20, y = 0.50, w = 0.22, h = 0.24, subzones = { "city of dalaran", "dalaran", "runeweaver square", "runeweaver lounge", "trade district", "the violet gate", "arcane anomaly" } },
          { id = "grove",    label = "Fel Grove & Enclaves", x = 0.50, y = 0.24, w = 0.26, h = 0.22, subzones = { "fel grove", "the silver enclave", "the sky enclave", "path of renewal", "fel ancient", "arcanic enigma", "mana wraith" } },
          { id = "exchange", label = "Magus Exchange",       x = 0.50, y = 0.76, w = 0.26, h = 0.22, subzones = { "magus commerce exchange", "presage plaza", "the atrium of fortune", "the violet hold", "forge of fate", "unstable sentinel", "mana devourer" } },
          { id = "citadel",  label = "The Violet Citadel",   x = 0.81, y = 0.50, w = 0.22, h = 0.26, subzones = { "the violet citadel", "the purple parlor", "purple parlor", "shade of the archmage" } },
        },
        links = {
          { "terrace", "grove" },
          { "terrace", "exchange" },
          { "grove", "citadel" },
          { "exchange", "citadel" },
        },
        entrances = {
          { x = 0.6063, y = 0.5013, label = "Down to The Underbelly Sewers (Floor 1)", targetFloor = 1 },
        },
        bosses = {
          { num = 3, name = "Arcane Anomaly",        x = 0.7284, y = 0.4568, note = "Round terrace past sewer exit; Arcane Bolt & Focal Blast" },
          { num = 4, name = "Fel Ancient",           x = 0.4971, y = 0.4707, note = "Fel-touched treant in Fel Grove" },
          { num = 5, name = "Arcanic Enigma",        aliases = { "Mana Wraith", "Mana Elemental" }, x = 0.4746, y = 0.2179, note = "Arcane spirit patrolling Dalaran streets" },
          { num = 6, name = "Unstable Sentinel",     x = 0.4075, y = 0.3376, note = "Arcane golem by Magus Commerce Exchange; 25 yd Malfunction" },
          { num = 7, name = "Mana Devourer",         aliases = { "Mana Elemental" }, x = 0.6442, y = 0.6529, note = "Magus Commerce Exchange / Arcane District" },
          { num = 8, name = "Shade of the Archmage", x = 0.2255, y = 0.4664, note = "Final boss in the Purple Parlor of The Violet Citadel; stay inside room" },
        },
      },
    },
  },
}

DD.LIST = LIST

local BY_ID = {}
local EnsureIndexed

function DD:GetById(id)
  EnsureIndexed()
  return id and BY_ID[id] or nil
end

function DD:GetByCategory(category)
  EnsureIndexed()
  local out = {}
  if category == "dungeons" then
    for _, d in ipairs(LIST) do
      if d.category == "classic" or d.category == "forever" then
        out[#out + 1] = d
      end
    end
    table.sort(out, function(a, b)
      local la = a.levelNum or 999
      local lb = b.levelNum or 999
      if la ~= lb then return la < lb end
      return (a.nameLow or "") < (b.nameLow or "")
    end)
  else
    for _, d in ipairs(LIST) do
      if d.category == category then
        out[#out + 1] = d
      end
    end
  end
  return out
end

function DD:CategoryCounts()
  EnsureIndexed()
  local c = { classic = 0, forever = 0, raid = 0, dungeons = 0 }
  for _, d in ipairs(LIST) do
    if c[d.category] ~= nil then
      c[d.category] = c[d.category] + 1
    end
  end
  c.dungeons = c.classic + c.forever
  return c
end

local function Normalize(s)
  if type(s) ~= "string" then return "" end
  return s:lower():gsub("^%s+", ""):gsub("%s+$", "")
end

-- Pre-normalize keywords, aliases, labels, boss index, and instanceID lookup once at load
-- so runtime matching does zero :lower() or table allocations.
local BY_INSTANCE_ID = {}

local function IndexDungeon(d)
  BY_ID[d.id] = d
  d.nameLow = Normalize(d.name)
  d.levelNum = tonumber(tostring(d.levels or ""):match("^(%d+)")) or 999
  if d.instanceID and d.instanceID > 0 then
    local bucket = BY_INSTANCE_ID[d.instanceID]
    if not bucket then
      bucket = {}
      BY_INSTANCE_ID[d.instanceID] = bucket
    end
    bucket[#bucket + 1] = d
  end
  if d.aliases then
    local aLow = {}
    for i, a in ipairs(d.aliases) do
      local n = Normalize(a)
      if n ~= "" then aLow[#aLow + 1] = n end
    end
    d.aliasesLow = aLow
  end
  if d.wingMatch then
    local wLow = {}
    for i, kw in ipairs(d.wingMatch) do
      local n = Normalize(kw)
      if n ~= "" then wLow[#wLow + 1] = n end
    end
    d.wingMatchLow = wLow
  end
  local bossIndex = {}
  if d.floors then
    for fIdx, floor in ipairs(d.floors) do
      if floor.rooms then
        for _, room in ipairs(floor.rooms) do
          room.labelLow = Normalize(room.label)
          if room.subzones then
            local sLow = {}
            for _, kw in ipairs(room.subzones) do
              local n = Normalize(kw)
              if n ~= "" then sLow[#sLow + 1] = n end
            end
            room.subzonesLow = sLow
          end
        end
      end
      if floor.entrances then
        for _, ent in ipairs(floor.entrances) do
          local lblLow = type(ent.label) == "string" and ent.label:lower() or ""
          ent.isPortal = (not ent.targetFloor and not lblLow:find("exit", 1, true))
        end
      end
      if floor.bosses then
        for _, boss in ipairs(floor.bosses) do
          local bn = Normalize(boss.name)
          boss.nameLow = (type(boss.name) == "string") and boss.name:lower() or nil
          if bn ~= "" then
            bossIndex[#bossIndex + 1] = { floorIdx = fIdx, boss = boss, nameLow = bn }
          end
          if boss.aliases then
            for _, alias in ipairs(boss.aliases) do
              local an = Normalize(alias)
              if an ~= "" then
                bossIndex[#bossIndex + 1] = { floorIdx = fIdx, boss = boss, nameLow = an }
              end
            end
          end
        end
      end
    end
  end
  d._bossIndex = bossIndex
end

DD.packVersion = 0
local indexed = false
local pendingExternal = {}
local ApplyExternal

EnsureIndexed = function()
  if indexed then return end
  indexed = true
  for _, d in ipairs(LIST) do IndexDungeon(d) end
  if #pendingExternal > 0 then
    for _, pack in ipairs(pendingExternal) do
      ApplyExternal(pack[1], pack[2])
    end
    for i = #pendingExternal, 1, -1 do pendingExternal[i] = nil end
  end
end

function DD:FindByInstance(instanceID, instanceName, subzoneText)
  EnsureIndexed()
  local sub = Normalize(subzoneText)
  local nameLow = Normalize(instanceName)

  -- 1. Match by numeric instanceID (handling shared LBRS/UBRS ID 229 via pre-lowered wingMatchLow).
  if type(instanceID) == "number" and instanceID > 0 then
    local matches = BY_INSTANCE_ID[instanceID]
    if matches then
      if #matches == 1 then
        return matches[1]
      end
      if sub ~= "" then
        for _, d in ipairs(matches) do
          if d.wingMatchLow then
            for _, kw in ipairs(d.wingMatchLow) do
              if sub:find(kw, 1, true) then
                return d
              end
            end
          end
        end
      end
      if nameLow ~= "" then
        for _, d in ipairs(matches) do
          if d.nameLow ~= "" and nameLow:find(d.nameLow, 1, true) then
            return d
          end
        end
      end
      return matches[1]
    end
  end

  -- 2. Fallback: pre-normalized name / alias matching (covers custom Forever dungeons).
  if nameLow ~= "" then
    for _, d in ipairs(LIST) do
      local dLow = d.nameLow
      if dLow ~= "" and (dLow == nameLow or nameLow:find(dLow, 1, true) or dLow:find(nameLow, 1, true)) then
        return d
      end
      if d.aliasesLow then
        for _, aLow in ipairs(d.aliasesLow) do
          if aLow == nameLow or nameLow:find(aLow, 1, true) then
            return d
          end
        end
      end
    end
  end

  return nil
end

function DD:MatchSubzoneFloor(dungeon, subzoneText)
  EnsureIndexed()
  if not (dungeon and dungeon.floors) then return nil, nil end
  local sub = Normalize(subzoneText)
  if sub == "" then return nil, nil end

  -- First pass: pre-normalized room.subzonesLow keywords
  for fIdx, floor in ipairs(dungeon.floors) do
    if floor.rooms then
      for _, room in ipairs(floor.rooms) do
        if room.subzonesLow then
          for _, kw in ipairs(room.subzonesLow) do
            if sub:find(kw, 1, true) then
              return fIdx, room
            end
          end
        end
      end
    end
  end

  -- Second pass: pre-normalized room.labelLow
  for fIdx, floor in ipairs(dungeon.floors) do
    if floor.rooms then
      for _, room in ipairs(floor.rooms) do
        local lbl = room.labelLow
        if lbl and lbl ~= "" and (sub:find(lbl, 1, true) or lbl:find(sub, 1, true)) then
          return fIdx, room
        end
      end
    end
  end

  return nil, nil
end

function DD:FindBoss(dungeon, bossName, exactOnly)
  EnsureIndexed()
  if not (dungeon and dungeon._bossIndex and type(bossName) == "string") then return nil, nil end
  local target = Normalize(bossName)
  if target == "" then return nil, nil end
  for _, entry in ipairs(dungeon._bossIndex) do
    if entry.nameLow == target then
      return entry.floorIdx, entry.boss
    end
  end
  if exactOnly or #target < 4 then return nil, nil end
  for _, entry in ipairs(dungeon._bossIndex) do
    local bn = entry.nameLow
    if #bn >= 4 and (bn:find(target, 1, true) or target:find(bn, 1, true)) then
      return entry.floorIdx, entry.boss
    end
  end
  return nil, nil
end

---------------------------------------------------------------------------
-- Open-world dungeon & raid entrance coordinates keyed by Classic uiMapID
---------------------------------------------------------------------------
local WORLD_ENTRANCES = {
  [1454] = { -- Orgrimmar
    { x = 0.526, y = 0.490, dungeonId = "ragefire_chasm" },
  },
  [1413] = { -- The Barrens
    { x = 0.460, y = 0.357, dungeonId = "wailing_caverns" },
    { x = 0.415, y = 0.896, dungeonId = "razorfen_kraul" },
    { x = 0.490, y = 0.946, dungeonId = "razorfen_downs" },
  },
  [1436] = { -- Westfall
    { x = 0.425, y = 0.718, dungeonId = "the_deadmines" },
  },
  [1421] = { -- Silverpine Forest
    { x = 0.448, y = 0.678, dungeonId = "shadowfang_keep" },
  },
  [1440] = { -- Ashenvale
    { x = 0.145, y = 0.135, dungeonId = "blackfathom_deeps" },
  },
  [1453] = { -- Stormwind City
    { x = 0.504, y = 0.662, dungeonId = "the_stockade" },
  },
  [1426] = { -- Dun Morogh
    { x = 0.244, y = 0.398, dungeonId = "gnomeregan" },
  },
  [1420] = { -- Tirisfal Glades
    { x = 0.851, y = 0.314, dungeonId = "scarlet_monastery" },
  },
  [1416] = { -- Alterac Mountains
    { x = 0.085, y = 0.593, dungeonId = "city_of_dalaran", label = "City of Dalaran", note = "Enter through the city sewers (requires attunement)" },
  },
  [1418] = { -- Badlands
    { x = 0.431, y = 0.133, dungeonId = "uldaman" },
  },
  [1443] = { -- Desolace
    { x = 0.292, y = 0.625, dungeonId = "maraudon" },
  },
  [1435] = { -- Swamp of Sorrows
    { x = 0.696, y = 0.532, dungeonId = "sunken_temple" },
  },
  [1427] = { -- Searing Gorge
    { x = 0.348, y = 0.854, dungeonId = "blackrock_depths", label = "Blackrock Mountain (BRD / LBRS / UBRS)", note = "Blackrock Depths, Lower & Upper Blackrock Spire" },
  },
  [1428] = { -- Burning Steppes
    { x = 0.294, y = 0.382, dungeonId = "blackrock_depths", label = "Blackrock Mountain (BRD / LBRS / UBRS)", note = "Blackrock Depths, Lower & Upper Blackrock Spire" },
  },
  [1444] = { -- Feralas
    { x = 0.603, y = 0.318, dungeonId = "dire_maul" },
  },
  [1423] = { -- Eastern Plaguelands
    { x = 0.271, y = 0.116, dungeonId = "stratholme", floor = 1, label = "Stratholme: Main Gate (Live)", note = "Crusaders' Square — Main Gate Entrance" },
    { x = 0.440, y = 0.174, dungeonId = "stratholme", floor = 2, label = "Stratholme: Service Entrance (Undead)", note = "The Gauntlet — Eastwall Service Entrance (Key to the City)" },
  },
  [1422] = { -- Western Plaguelands
    { x = 0.692, y = 0.728, dungeonId = "scholomance" },
  },
  [1445] = { -- Dustwallow Marsh
    { x = 0.525, y = 0.765, dungeonId = "onyxias_lair", isRaid = true },
  },
}

function DD:GetWorldEntrances(mapID)
  EnsureIndexed()
  if type(mapID) ~= "number" then return nil end
  return WORLD_ENTRANCES[mapID]
end

function DD:FindByName(name)
  EnsureIndexed()
  local target = Normalize(name)
  if target == "" then return nil end
  for _, d in ipairs(LIST) do
    local dLow = d.nameLow
    if dLow and dLow ~= "" and (dLow == target or target:find(dLow, 1, true) or dLow:find(target, 1, true)) then
      return d
    end
    if d.aliasesLow then
      for _, aLow in ipairs(d.aliasesLow) do
        if aLow == target or target:find(aLow, 1, true) then
          return d
        end
      end
    end
  end
  return nil
end

---------------------------------------------------------------------------
-- External dungeon registration (maps-forever-pack)
-- The nine custom-map dungeons live entirely in the pack addon -- artwork
-- and data together -- and register themselves from there at load. Without
-- the pack they do not exist here at all: unlisted, unpinned, unrendered.
---------------------------------------------------------------------------
ApplyExternal = function(dungeons, entrances)
  if type(dungeons) == "table" then
    for _, d in ipairs(dungeons) do
      if type(d) == "table" and d.id and not BY_ID[d.id] then
        LIST[#LIST + 1] = d
        IndexDungeon(d)
      end
    end
  end
  if type(entrances) == "table" then
    for mapID, entries in pairs(entrances) do
      if type(entries) == "table" then
        local zone = WORLD_ENTRANCES[mapID]
        if not zone then
          zone = {}
          WORLD_ENTRANCES[mapID] = zone
        end
        for _, e in ipairs(entries) do
          local dup = false
          for _, existing in ipairs(zone) do
            if existing.dungeonId == e.dungeonId and existing.x == e.x and existing.y == e.y then
              dup = true
              break
            end
          end
          if not dup then zone[#zone + 1] = e end
        end
      end
    end
  end
end

function DD:RegisterExternalDungeons(dungeons, entrances)
  DD.packVersion = DD.packVersion + 1
  if indexed then
    ApplyExternal(dungeons, entrances)
  else
    pendingExternal[#pendingExternal + 1] = { dungeons, entrances }
  end
end

-- Chain safely onto MapsForever_RegisterPackDungeons so maps-forever-pack
-- registers its 9 custom dungeons into ArsenalForever without clobbering
-- MapsForever (or any other Forever addon) regardless of load order.
local prevReg = _G.MapsForever_RegisterPackDungeons
_G.MapsForever_RegisterPackDungeons = function(dungeons, entrances)
  _G.MapsForeverPackPayload = { dungeons = dungeons, entrances = entrances }
  if prevReg then pcall(prevReg, dungeons, entrances) end
  DD:RegisterExternalDungeons(dungeons, entrances)
end
if type(_G.MapsForeverPackPayload) == "table" then
  DD:RegisterExternalDungeons(_G.MapsForeverPackPayload.dungeons, _G.MapsForeverPackPayload.entrances)
end
