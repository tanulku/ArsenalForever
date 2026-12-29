-- ArsenalForever - Classic Open-World Caves, Mines & Pre-Instance Micro-Dungeons
-- Uses Blizzard's native 4x3 (12-tile, 1002x668) CASC FileDataIDs and exact
-- UiMapAssignment world-coordinate bounds so live UnitPosition + GetPlayerFacing
-- project a smooth, accurate rotating player arrow inside non-instanced caves.

local _, ns = ...

local CD = {}
ns.CaveData = CD

local LIST = {
  {
    id = "the_deadmines_ext",
    name = "The Deadmines (Exterior)",
    worldMap = 0,
    parentMapID = 1436,
    parentZone = "Westfall",
    requireName = true,
    matchNames = { "deadmines" },
    floors = {
      {
        uid = 55,
        name = "Moonbrook Mines",
        minX = -11355.0000, maxX = -11055.0000,
        minY = 1342.5000, maxY = 1792.5000,
        tiles = { 646940, 646944, 646945, 646946, 646947, 646948, 646949, 646950, 646951, 646941, 646942, 646943 },
        entrances = {
          { x = 0.247, y = 0.511, dungeonId = "the_deadmines", label = "The Deadmines", note = "Instance Entrance" },
        },
      },
    },
  },
  {
    id = "gold_coast_quarry",
    name = "Gold Coast Quarry",
    worldMap = 0,
    parentMapID = 1436,
    parentZone = "Westfall",
    matchNames = { "gold coast quarry" },
    floors = {
      {
        uid = 53,
        name = "Gold Coast Quarry",
        minX = -10605.0000, maxX = -10430.0000,
        minY = 1833.7500, maxY = 2096.2500,
        tiles = { 604163, 604167, 604168, 604169, 604170, 604171, 604172, 604173, 604174, 604164, 604165, 604166 },
      },
    },
  },
  {
    id = "jangolode_mine",
    name = "Jangolode Mine",
    worldMap = 0,
    parentMapID = 1436,
    parentZone = "Westfall",
    matchNames = { "jangolode" },
    floors = {
      {
        uid = 54,
        name = "Jangolode Mine",
        minX = -9983.3330, maxX = -9798.6670,
        minY = 1293.5000, maxY = 1570.5000,
        tiles = { 604175, 604179, 604180, 604181, 604182, 604183, 604184, 604185, 604186, 604176, 604177, 604178 },
      },
    },
  },
  {
    id = "fargodeep_mine",
    name = "Fargodeep Mine",
    worldMap = 0,
    parentMapID = 1429,
    parentZone = "Elwynn Forest",
    matchNames = { "fargodeep" },
    floors = {
      {
        uid = 38,
        name = "Upper Mines",
        minX = -9860.0000, maxX = -9700.0000,
        minY = 41.7500, maxY = 281.7500,
        tiles = { 603267, 603271, 603272, 603273, 603274, 603275, 603276, 603277, 603278, 603268, 603269, 603270 },
      },
      {
        uid = 39,
        name = "Lower Mines",
        minX = -9880.0000, maxX = -9710.0000,
        minY = 34.2500, maxY = 289.2500,
        tiles = { 603279, 603283, 603284, 603285, 603286, 603287, 603288, 603289, 603290, 603280, 603281, 603282 },
      },
    },
  },
  {
    id = "jasperlode_mine",
    name = "Jasperlode Mine",
    worldMap = 0,
    parentMapID = 1429,
    parentZone = "Elwynn Forest",
    matchNames = { "jasperlode" },
    floors = {
      {
        uid = 40,
        name = "Jasperlode Mine",
        minX = -9200.5000, maxX = -8985.0000,
        minY = -769.1250, maxY = -445.8750,
        tiles = { 651675, 651679, 651680, 651681, 651682, 651683, 651684, 651685, 651686, 651676, 651677, 651678 },
      },
    },
  },
  {
    id = "echo_ridge_mine",
    name = "Echo Ridge Mine",
    worldMap = 0,
    parentMapID = 1429,
    parentZone = "Elwynn Forest",
    matchNames = { "echo ridge" },
    floors = {
      {
        uid = 426,
        name = "Echo Ridge Mine",
        minX = -8686.0000, maxX = -8500.0000,
        minY = -306.0000, maxY = -27.0000,
        tiles = { 604067, 604071, 604072, 604073, 604074, 604075, 604076, 604077, 604078, 604068, 604069, 604070 },
      },
    },
  },
  {
    id = "coldridge_pass",
    name = "Coldridge Pass",
    worldMap = 0,
    parentMapID = 1426,
    parentZone = "Dun Morogh",
    matchNames = { "coldridge pass" },
    floors = {
      {
        uid = 28,
        name = "Coldridge Pass",
        minX = -6240.0000, maxX = -6020.0000,
        minY = -85.0000, maxY = 245.0000,
        tiles = { 591993, 591997, 591998, 591999, 592000, 592001, 592002, 592003, 592004, 591994, 591995, 591996 },
      },
    },
  },
  {
    id = "the_grizzled_den",
    name = "The Grizzled Den",
    worldMap = 0,
    parentMapID = 1426,
    parentZone = "Dun Morogh",
    matchNames = { "grizzled den" },
    floors = {
      {
        uid = 29,
        name = "The Grizzled Den",
        minX = -5650.0000, maxX = -5313.0000,
        minY = -472.7500, maxY = 32.7500,
        tiles = { 604031, 604035, 604036, 604037, 604038, 604039, 604040, 604041, 604042, 604032, 604033, 604034 },
      },
    },
  },
  {
    id = "gnomeregan_ext",
    name = "Gnomeregan (Exterior)",
    worldMap = 0,
    parentMapID = 1426,
    parentZone = "Dun Morogh",
    requireName = true,
    matchNames = { "gnomeregan", "tinkertown", "loading room", "train depot", "workshop entrance" },
    floors = {
      {
        uid = 30,
        name = "Gnomeregan Approach",
        minX = -5242.5000, maxX = -4862.5000,
        minY = 500.0000, maxY = 1070.0000,
        tiles = { 592029, 592033, 592034, 592035, 592036, 592037, 592038, 592039, 592040, 592030, 592031, 592032 },
        entrances = {
          { x = 0.293, y = 0.748, dungeonId = "gnomeregan", floor = 1, label = "Gnomeregan (Main)", note = "Main Instance Entrance" },
          { x = 0.425, y = 0.129, dungeonId = "gnomeregan", floor = 3, label = "Gnomeregan (Workshop)", note = "Back Door (Workshop Key)" },
        },
      },
    },
  },
  {
    id = "golbolar_quarry",
    name = "Gol'Bolar Quarry",
    worldMap = 0,
    parentMapID = 1426,
    parentZone = "Dun Morogh",
    matchNames = { "gol'bolar", "golbolar" },
    floors = {
      {
        uid = 31,
        name = "Gol'Bolar Quarry",
        minX = -5736.1699, maxX = -5486.8301,
        minY = -1917.0049, maxY = -1542.9951,
        tiles = { 604019, 604023, 604024, 604025, 604026, 604027, 604028, 604029, 604030, 604020, 604021, 604022 },
      },
    },
  },
  {
    id = "frostmane_hovel",
    name = "Frostmane Hovel",
    worldMap = 0,
    parentMapID = 1426,
    parentZone = "Dun Morogh",
    matchNames = { "frostmane hovel" },
    floors = {
      {
        uid = 428,
        name = "Frostmane Hovel",
        minX = -6623.3301, maxX = -6445.6699,
        minY = 241.7549, maxY = 508.2451,
        tiles = { 604007, 604011, 604012, 604013, 604014, 604015, 604016, 604017, 604018, 604008, 604009, 604010 },
      },
    },
  },
  {
    id = "frostmane_hold",
    name = "Frostmane Hold",
    worldMap = 0,
    parentMapID = 1426,
    parentZone = "Dun Morogh",
    matchNames = { "frostmane hold" },
    floors = {
      {
        uid = 470,
        name = "Frostmane Hold",
        minX = -5600.0000, maxX = -5470.0000,
        minY = 584.0000, maxY = 779.0000,
        tiles = { 657188, 657192, 657193, 657194, 657195, 657196, 657197, 657198, 657199, 657189, 657190, 657191 },
      },
    },
  },
  {
    id = "uldaman_ext",
    name = "Uldaman (Exterior)",
    worldMap = 0,
    parentMapID = 1418,
    parentZone = "Badlands",
    matchNames = { "uldaman", "dig one", "excavation center", "common hall", "sealed hall" },
    floors = {
      {
        uid = 16,
        name = "Uldaman Caves",
        minX = -6330.0000, maxX = -5955.0000,
        minY = -3311.2500, maxY = -2748.7500,
        tiles = { 648889, 648893, 648894, 648895, 648896, 648897, 648898, 648899, 648900, 648890, 648891, 648892 },
        entrances = {
          { x = 0.368, y = 0.280, dungeonId = "uldaman", floor = 1, label = "Uldaman", note = "Main Instance Entrance" },
        },
      },
    },
  },
  {
    id = "blackrock_mountain",
    name = "Blackrock Mountain",
    worldMap = 0,
    parentMapID = 1428,
    parentZone = "Burning Steppes",
    matchNames = { "blackrock", "molten span", "hall of chains", "grindgear", "forgewright", "grinding quarry", "masonary" },
    floors = {
      {
        uid = 33,
        name = "Blackrock Spire",
        minX = -7800.0000, maxX = -7325.0000,
        minY = -1473.7500, maxY = -761.2500,
        tiles = { 604079, 604083, 604084, 604085, 604086, 604087, 604088, 604089, 604090, 604080, 604081, 604082 },
        entrances = {
          { x = 0.789, y = 0.328, dungeonId = "ubrs", floor = 1, label = "Upper Blackrock Spire (UBRS)", note = "Requires Seal of Ascension" },
          { x = 0.818, y = 0.437, dungeonId = "lbrs", floor = 1, label = "Lower Blackrock Spire (LBRS)", note = "Blackrock Spire Entrance" },
        },
      },
      {
        uid = 35,
        name = "Blackrock Depths",
        minX = -7593.3413, maxX = -7086.6587,
        minY = -1387.5100, maxY = -627.4860,
        tiles = { 604103, 604107, 604108, 604109, 604110, 604111, 604112, 604113, 604114, 604104, 604105, 604106 },
        entrances = {
          { x = 0.391, y = 0.179, dungeonId = "blackrock_depths", floor = 1, label = "Blackrock Depths", note = "Instance Entrance" },
        },
      },
      {
        uid = 34,
        name = "Lower Tunnels",
        minX = -7650.0000, maxX = -7480.0000,
        minY = -1400.0000, maxY = -1145.0000,
        tiles = { 604091, 604095, 604096, 604097, 604098, 604099, 604100, 604101, 604102, 604092, 604093, 604094 },
      },
    },
  },
  {
    id = "scarlet_monastery_ext",
    name = "Scarlet Monastery Entrance",
    worldMap = 0,
    parentMapID = 1420,
    parentZone = "Tirisfal Glades",
    requireName = true,
    matchNames = { "scarlet monastery" },
    floors = {
      {
        uid = 19,
        name = "Scarlet Monastery Entrance",
        minX = 2812.1699, maxX = 2948.8301,
        minY = -864.9951, maxY = -660.0049,
        tiles = { 604151, 604155, 604156, 604157, 604158, 604159, 604160, 604161, 604162, 604152, 604153, 604154 },
        entrances = {
          { x = 0.682, y = 0.211, dungeonId = "scarlet_monastery", floor = 1, label = "Scarlet Monastery: Graveyard" },
          { x = 0.783, y = 0.173, dungeonId = "scarlet_monastery", floor = 4, label = "Scarlet Monastery: Cathedral" },
          { x = 0.874, y = 0.518, dungeonId = "scarlet_monastery", floor = 3, label = "Scarlet Monastery: Armory" },
          { x = 0.793, y = 0.602, dungeonId = "scarlet_monastery", floor = 2, label = "Scarlet Monastery: Library" },
        },
      },
    },
  },
  {
    id = "night_webs_hollow",
    name = "Night Web's Hollow",
    worldMap = 0,
    parentMapID = 1420,
    parentZone = "Tirisfal Glades",
    matchNames = { "night web" },
    floors = {
      {
        uid = 466,
        name = "Night Web's Hollow",
        minX = 1976.6667, maxX = 2123.3335,
        minY = 1800.0000, maxY = 2020.0000,
        tiles = { 651194, 651198, 651199, 651200, 651201, 651202, 651203, 651204, 651205, 651195, 651196, 651197 },
      },
    },
  },
  {
    id = "wailing_caverns_ext",
    name = "Wailing Caverns (Exterior)",
    worldMap = 1,
    parentMapID = 1413,
    parentZone = "The Barrens",
    matchNames = { "wailing caverns", "cavern of mists" },
    floors = {
      {
        uid = 11,
        name = "Wailing Caverns Approach",
        minX = -870.0000, maxX = -490.0000,
        minY = -2472.5000, maxY = -1902.5000,
        tiles = { 647646, 647650, 647651, 647652, 647653, 647654, 647655, 647656, 647657, 647647, 647648, 647649 },
        entrances = {
          { x = 0.548, y = 0.670, dungeonId = "wailing_caverns", label = "Wailing Caverns", note = "Instance Entrance" },
        },
      },
    },
  },
  {
    id = "maraudon_ext",
    name = "Maraudon (Exterior)",
    worldMap = 1,
    parentMapID = 1443,
    parentZone = "Desolace",
    matchNames = { "maraudon", "wicked grotto", "foulspore", "poison falls" },
    floors = {
      {
        uid = 67,
        name = "The Wicked Grotto",
        minX = -1650.0000, maxX = -1250.0000,
        minY = 2485.5000, maxY = 3085.5000,
        tiles = { 649826, 649830, 649831, 649832, 649833, 649834, 649835, 649836, 649837, 649827, 649828, 649829 },
        entrances = {
          { x = 0.788, y = 0.628, dungeonId = "maraudon", floor = 1, label = "Maraudon (Purple)", note = "Wicked Grotto Entrance" },
        },
      },
      {
        uid = 68,
        name = "Foulspore Cavern",
        minX = -1465.6733, maxX = -1092.3267,
        minY = 2604.9900, maxY = 3165.0100,
        tiles = { 649838, 649842, 649843, 649844, 649845, 649846, 649847, 649848, 649849, 649839, 649840, 649841 },
        entrances = {
          { x = 0.580, y = 0.325, dungeonId = "maraudon", floor = 1, label = "Maraudon (Orange)", note = "Foulspore Cavern Entrance" },
        },
      },
    },
  },
  {
    id = "burning_blade_coven",
    name = "Burning Blade Coven",
    worldMap = 1,
    parentMapID = 1411,
    parentZone = "Durotar",
    matchNames = { "burning blade" },
    floors = {
      {
        uid = 2,
        name = "Burning Blade Coven",
        minX = -171.8330, maxX = 5.5003,
        minY = -4432.5000, maxY = -4166.5000,
        tiles = { 611660, 611664, 611665, 611666, 611667, 611668, 611669, 611670, 611671, 611661, 611662, 611663 },
      },
    },
  },
  {
    id = "tiragarde_keep",
    name = "Tiragarde Keep",
    worldMap = 1,
    parentMapID = 1411,
    parentZone = "Durotar",
    requireName = true,
    matchNames = { "tiragarde" },
    floors = {
      {
        uid = 3,
        name = "Tiragarde Keep",
        minX = -286.6670, maxX = -203.3330,
        minY = -5177.5005, maxY = -5052.4995,
        tiles = { 611708, 611712, 611713, 611714, 611715, 611716, 611717, 611718, 611719, 611709, 611710, 611711 },
      },
      {
        uid = 4,
        name = "Great Hall",
        minX = -286.6670, maxX = -203.3330,
        minY = -5177.5005, maxY = -5052.4995,
        tiles = { 611720, 611724, 611725, 611726, 611727, 611728, 611729, 611730, 611731, 611721, 611722, 611723 },
      },
    },
  },
  {
    id = "skull_rock",
    name = "Skull Rock",
    worldMap = 1,
    parentMapID = 1411,
    parentZone = "Durotar",
    matchNames = { "skull rock" },
    floors = {
      {
        uid = 5,
        name = "Skull Rock",
        minX = 1400.5000, maxX = 1580.5000,
        minY = -4899.0000, maxY = -4629.0000,
        tiles = { 611684, 611688, 611689, 611690, 611691, 611692, 611693, 611694, 611695, 611685, 611686, 611687 },
      },
    },
  },
  {
    id = "dustwind_cave",
    name = "Dustwind Cave",
    worldMap = 1,
    parentMapID = 1411,
    parentZone = "Durotar",
    matchNames = { "dustwind" },
    floors = {
      {
        uid = 6,
        name = "Dustwind Cave",
        minX = 799.2500, maxX = 971.2500,
        minY = -4880.5000, maxY = -4622.5000,
        tiles = { 624977, 624981, 624982, 624983, 624984, 624985, 624986, 624987, 624988, 624978, 624979, 624980 },
      },
    },
  },
  {
    id = "spitescale_cavern",
    name = "Spitescale Cavern",
    worldMap = 1,
    parentMapID = 1411,
    parentZone = "Durotar",
    matchNames = { "spitescale" },
    floors = {
      {
        uid = 464,
        name = "Spitescale Cavern",
        minX = -824.6670, maxX = -576.3330,
        minY = -5738.7505, maxY = -5366.2495,
        tiles = { 651206, 651210, 651211, 651212, 651213, 651214, 651215, 651216, 651217, 651207, 651208, 651209 },
      },
    },
  },
  {
    id = "palemane_rock",
    name = "Palemane Rock",
    worldMap = 1,
    parentMapID = 1412,
    parentZone = "Mulgore",
    matchNames = { "palemane" },
    floors = {
      {
        uid = 8,
        name = "Palemane Rock",
        minX = -2496.6699, maxX = -2263.3301,
        minY = 229.9950, maxY = 580.0050,
        tiles = { 624455, 624459, 624460, 624461, 624462, 624463, 624464, 624465, 624466, 624456, 624457, 624458 },
      },
    },
  },
  {
    id = "venture_co_mine",
    name = "The Venture Co. Mine",
    worldMap = 1,
    parentMapID = 1412,
    parentZone = "Mulgore",
    matchNames = { "venture co" },
    floors = {
      {
        uid = 9,
        name = "The Venture Co. Mine",
        minX = -1930.0000, maxX = -1436.0000,
        minY = -1559.0000, maxY = -818.0000,
        tiles = { 624467, 624471, 624472, 624473, 624474, 624475, 624476, 624477, 624478, 624468, 624469, 624470 },
      },
    },
  },
  {
    id = "shadowthread_cave",
    name = "Shadowthread Cave",
    worldMap = 1,
    parentMapID = 1438,
    parentZone = "Teldrassil",
    matchNames = { "shadowthread" },
    floors = {
      {
        uid = 58,
        name = "Shadowthread Cave",
        minX = 10715.0000, maxX = 11035.0000,
        minY = 660.0000, maxY = 1140.0000,
        tiles = { 591185, 591189, 591190, 591191, 591192, 591193, 591194, 591195, 591196, 591186, 591187, 591188 },
      },
    },
  },
  {
    id = "fel_rock",
    name = "Fel Rock",
    worldMap = 1,
    parentMapID = 1438,
    parentZone = "Teldrassil",
    matchNames = { "fel rock" },
    floors = {
      {
        uid = 59,
        name = "Fel Rock",
        minX = 10025.2998, maxX = 10211.7002,
        minY = 970.1997, maxY = 1249.8003,
        tiles = { 604139, 604143, 604144, 604145, 604146, 604147, 604148, 604149, 604150, 604140, 604141, 604142 },
      },
    },
  },
  {
    id = "banethil_barrow_den",
    name = "Ban'ethil Barrow Den",
    worldMap = 1,
    parentMapID = 1438,
    parentZone = "Teldrassil",
    matchNames = { "ban'ethil", "banethil", "barrow den" },
    floors = {
      {
        uid = 60,
        name = "Upper Den",
        minX = 9728.3301, maxX = 9881.6699,
        minY = 1454.9951, maxY = 1685.0049,
        tiles = { 604115, 604119, 604120, 604121, 604122, 604123, 604124, 604125, 604126, 604116, 604117, 604118 },
      },
      {
        uid = 61,
        name = "Lower Den",
        minX = 9678.3301, maxX = 9931.6699,
        minY = 1354.9951, maxY = 1735.0049,
        tiles = { 604127, 604131, 604132, 604133, 604134, 604135, 604136, 604137, 604138, 604128, 604129, 604130 },
      },
    },
  },
  {
    id = "the_noxious_lair",
    name = "The Noxious Lair",
    worldMap = 1,
    parentMapID = 1446,
    parentZone = "Tanaris",
    matchNames = { "noxious lair" },
    floors = {
      {
        uid = 72,
        name = "The Noxious Lair",
        minX = -8140.0000, maxX = -7640.0000,
        minY = -2940.0000, maxY = -2190.0000,
        tiles = { 611817, 611821, 611822, 611823, 611824, 611825, 611826, 611827, 611828, 611818, 611819, 611820 },
      },
    },
  },
  {
    id = "the_gaping_chasm",
    name = "The Gaping Chasm",
    worldMap = 1,
    parentMapID = 1446,
    parentZone = "Tanaris",
    matchNames = { "gaping chasm" },
    floors = {
      {
        uid = 73,
        name = "The Gaping Chasm",
        minX = -9490.0000, maxX = -8900.0000,
        minY = -4497.5000, maxY = -3612.5000,
        tiles = { 611805, 611809, 611810, 611811, 611812, 611813, 611814, 611815, 611816, 611806, 611807, 611808 },
      },
    },
  },
  {
    id = "caverns_of_time",
    name = "Caverns of Time",
    worldMap = 1,
    parentMapID = 1446,
    parentZone = "Tanaris",
    matchNames = { "caverns of time", "timeless tunnel" },
    floors = {
      {
        uid = 74,
        name = "Timeless Tunnel",
        minX = -8694.1699, maxX = -7955.8301,
        minY = -5271.2549, maxY = -4163.7451,
        tiles = { 604918, 604922, 604923, 604924, 604925, 604926, 604927, 604928, 604929, 604919, 604920, 604921 },
      },
      {
        uid = 75,
        name = "Caverns of Time",
        minX = -8907.3330, maxX = -8036.6665,
        minY = -5013.5000, maxY = -3707.5000,
        tiles = { 604930, 604934, 604935, 604936, 604937, 604938, 604939, 604940, 604941, 604931, 604932, 604933 },
      },
    },
  },
  {
    id = "twilights_run",
    name = "Twilight's Run",
    worldMap = 1,
    parentMapID = 1451,
    parentZone = "Silithus",
    matchNames = { "twilight's run", "twilights run" },
    floors = {
      {
        uid = 82,
        name = "Twilight's Run",
        minX = -6351.6699, maxX = -6183.3301,
        minY = -91.2549, maxY = 161.2550,
        tiles = { 611793, 611797, 611798, 611799, 611800, 611801, 611802, 611803, 611804, 611794, 611795, 611796 },
      },
    },
  },
  {
    id = "the_slithering_scar",
    name = "The Slithering Scar",
    worldMap = 1,
    parentMapID = 1449,
    parentZone = "Un'Goro Crater",
    matchNames = { "slithering scar" },
    floors = {
      {
        uid = 79,
        name = "The Slithering Scar",
        minX = -8185.0000, maxX = -7930.0000,
        minY = -1366.2500, maxY = -983.7500,
        tiles = { 624958, 624962, 624963, 624964, 624965, 624966, 624967, 624968, 624969, 624959, 624960, 624961 },
      },
    },
  },
}

local BY_ID = {}
local BY_WORLD = { [0] = {}, [1] = {} }
local indexed = false
local function EnsureIndexed()
  if indexed then return end
  indexed = true
  for _, c in ipairs(LIST) do
    BY_ID[c.id] = c
    local bucket = BY_WORLD[c.worldMap]
    if bucket then bucket[#bucket + 1] = c end
  end
end

function CD:GetAll() return LIST end
function CD:GetById(id)
  EnsureIndexed()
  return id and BY_ID[id] or nil
end

local function TextMatches(cave, zLow, sLow, mLow)
  if not cave.matchNames then return false end
  for _, kw in ipairs(cave.matchNames) do
    if (zLow and zLow:find(kw, 1, true))
      or (sLow and sLow:find(kw, 1, true))
      or (mLow and mLow:find(kw, 1, true)) then
      return true
    end
  end
  return false
end

-- Project WoW world coordinates (wX = UnitPosition #1 North-South, wY = #2 West-East)
-- onto normalized 0..1 map coordinates (u = left->right, v = top->bottom).
function CD:WorldToMap(floor, wX, wY)
  if not (floor and wX and wY) then return nil, nil end
  local spanY = floor.maxY - floor.minY
  local spanX = floor.maxX - floor.minX
  if spanY == 0 or spanX == 0 then return nil, nil end
  local u = (floor.maxY - wY) / spanY
  local v = (floor.maxX - wX) / spanX
  return u, v
end

-- Fast zero-allocation bounding-box check used before querying zone/subzone strings.
function CD:HasCaveAtPoint(worldMap, wX, wY)
  if not (worldMap and wX and wY) then return false end
  EnsureIndexed()
  local bucket = BY_WORLD[worldMap]
  if not bucket then return false end
  for _, cave in ipairs(bucket) do
    for _, fl in ipairs(cave.floors) do
      if wX >= fl.minX and wX <= fl.maxX and wY >= fl.minY and wY <= fl.maxY then
        return true
      end
    end
  end
  return false
end

-- Find the matching open-world cave/mine for the player's live position.
-- Returns (cave, floorIndex) or (nil, nil).
function CD:FindCave(worldMap, wX, wY, isIndoors, zoneText, subzoneText, miniText, bestMapType)
  if not (worldMap and wX and wY) then return nil, nil end
  EnsureIndexed()
  local bucket = BY_WORLD[worldMap]
  if not bucket then return nil, nil end

  local zLow, sLow, mLow, lowered = nil, nil, nil, false
  local isContinentDrop = (bestMapType == 2)

  local bestCave, bestFloor, bestScore = nil, nil, -1
  for _, cave in ipairs(bucket) do
    local matchedFloor = nil
    for fIdx, fl in ipairs(cave.floors) do
      if wX >= fl.minX and wX <= fl.maxX and wY >= fl.minY and wY <= fl.maxY then
        matchedFloor = fIdx
        break
      end
    end

    if matchedFloor then
      if not lowered then
        lowered = true
        zLow = (type(zoneText) == "string" and zoneText ~= "") and zoneText:lower() or nil
        sLow = (type(subzoneText) == "string" and subzoneText ~= "") and subzoneText:lower() or nil
        mLow = (type(miniText) == "string" and miniText ~= "") and miniText:lower() or nil
      end
      local nameMatch = TextMatches(cave, zLow, sLow, mLow)
      local allowed = false
      if isIndoors then
        if nameMatch or isContinentDrop or not cave.requireName then
          allowed = true
        end
      elseif isContinentDrop and nameMatch then
        allowed = true
      end

      if allowed then
        local fl = cave.floors[matchedFloor]
        local u, v = self:WorldToMap(fl, wX, wY)
        local innerOK = nameMatch or isContinentDrop or (u >= 0.04 and u <= 0.96 and v >= 0.04 and v <= 0.96)
        if innerOK then
          local score = (nameMatch and 100 or 0) + (isContinentDrop and 40 or 0) + (matchedFloor == 1 and 5 or 0)
          if score > bestScore then
            bestCave = cave
            bestFloor = matchedFloor
            bestScore = score
          end
        end
      end
    end
  end
  return bestCave, bestFloor
end
