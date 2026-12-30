# Arsenal Forever

**Version:** `1.4.5` (Release)  
**Target Client:** World of Warcraft Forever (`Interface: 16001`)  
**Author:** tanulku  
**License:** MIT (see [LICENSE](LICENSE))  
**Support / Donations:** [Buy me a coffee on Ko-fi](https://ko-fi.com/tanulku)  
**Status:** Release — combines all features of **Range Forever** and **Nemesis Forever** into one standalone addon.

> **Upgrading from standalone addons?** Arsenal Forever uses its own folder and SavedVariables (`ArsenalForeverDB` / `ArsenalForeverCharDB`). If you previously ran `RangeForever` or `NemesisForever`, disable them in the AddOns list to prevent duplicate overlays and alerts (Arsenal Forever will print a reminder on login if either is still loaded). If standalone `MapsForever` is also enabled, Arsenal Forever automatically pauses its built-in map, dungeon watcher, and gathering node recorder to prevent duplicates. Optional 9 custom dungeon maps are supported via **Maps Forever Pack**.

---

## What's Included

Arsenal Forever brings range combat utilities, world gathering helpers, and world-PvP rivalry tracking together under one roof — with a unified settings window (`/af`), a single minimap button, and isolated subsystems so disabled modules register zero game events.

### Combat — Range HUD & Cast Bar
- **Live Target Distance Counter**: Smoothly estimated whole-yard readout above your character, above your target's nameplate, or both.
- **Colour Bands & Glow**: Blue in melee range, red in the shot dead zone, green for normal shots, gold for your longest shot (with outer halo), grey out of range, white when the game hides spell ranges.
- **Friendly & NPC Support**: Properly ignores `nil` item checks, short-circuits secret values (`issecretvalue`), and isolates Hunter/Warlock pet-range spells so friendly players and NPCs update accurately.
- **10-Slot Ready Icon**: Works for all 9 classes (melee, ranged, casters, hybrids, and healers) with curated per-class defaults, dual-purpose spell support (*Holy Shock*, *Dispel Magic*), close-range point-blank AoE checks (*Whirlwind*, *Frost Nova*, *Consecration*, *Psychic Scream*, traps), shapeshift/stance and toggle-cooldown updates, and drag-and-drop for spells or action-bar macros. Displays the first spell usable right now (Slot 1 first). Only listens to `CURSOR_CHANGED` while the panel is visible.
- **Compact Cast Bar**: Optional cast/channel bar under the counter using the bundled Expressway font and clean textures.
- **Coordinated Nameplates**: Automatically offsets the nameplate range counter above any active Nemesis rank marker so they never overlap.
- **Killing Blow Alert**: Nemesis-matched aged-parchment banner with crimson `UI-DialogBox-Border`, Morpheus serif `KILLING BLOW!` title flanked by crimson-backed glowing-eye skulls, dark-ink victim name, and optional Northshire Abbey bell on enemy player killing blows (uses readable battleground scoreboard tracking, lifetime stat deltas paired with honourable kills, and secret-safe fallbacks to prevent false NPC triggers).
- **Enemy Immunity Tracker**: Optional `56 × 56` icon with reverse cooldown swipe and countdown (`10 → 0`, green under 2 s) when a hostile target pops *Divine Shield*, *Divine Protection*, *Ice Block*, *Banish*, *Flask of Petrification*, *Blessing of Protection*, *Limited Invulnerability Potion*, *Grounding Totem*, *Reflectors*, *Free/Living Action Potion*, *Evasion*, *Deterrence*, *Shield Wall*, or *Retaliation* (plus secret-safe `BIG_DEFENSIVE` + `GetAuraDuration` fallback in BGs). Includes a cycling **Test** button.
- **Low-Health Execute Marker**: Pulsing custom `256×256` color-harmonized glowing-eye skull overlay (`Media/skull.tga`, `TRILINEAR` filtering, transparent eye sockets letting the red pulse glow shine through) above low-HP hostile enemy nameplates (multi-enemy, event-only, secret-safe `C_CurveUtil.CreateCurve()` + `UnitHealthPercent()` piped to `SetAlpha()`, readable fallback). Independent **Players** & **NPCs** checkboxes (both off = disabled, 0% CPU), **HP** threshold (`5%–50%`), live **Height** offset (`−60` to `+100 px`, calibrated `0` baseline), and **Test** preview.

### World — Gathering, Quest Crystal, Mount Swap & Aggro Glow
- **Floating World Crystal**: Marks herbs, ore veins, chests, containers, and unfinished quest objective objects in front of you — and distant mouseover cursor marks match the same crystal colors (blue: usable, red: skill too low or locked chest, black: profession not learned).
- **Optional Sound Ping**: Configurable cooldown before the same object can ping again.
- **Compound & Quest Tooltip Matching**: Pre-tokenized quest objectives and `QuestObjective` tooltip scanning catch pickable quest items cleanly without frame-by-frame churn.
- **Mount Trinket Swap**: Automatically swaps selected trinkets on mount and restores your previous trinkets on dismount or when targeting an enemy while mounted. Defers swaps safely during combat, casting, channeling, or looting.
- **Herb & Mineral Tracking**: Optional automatic switcher (`2–10 s`, default `3 s`) that alternates *Find Herbs* and *Find Minerals* out of combat when both are known (0% CPU when off or missing either skill). Auto-pauses in combat, casting/looting, dead, or while another tracking spell (like *Track Humanoids*) is active. Includes a safe `/click ArsenalForeverTrackBtn` macro fallback if the client requires a keypress.
- **Aggro Proximity Glow (`Aggro.lua`)**: Optional out-of-combat warning when you approach a hostile NPC's estimated aggro radius: amber when close, pulsing red once inside. Watches your target and visible enemy nameplates (turn on enemy nameplates with `V` for best coverage), skips players, pets and mobs already in combat, and hides instantly in combat. Choose **Vignette**, **Soft Frame**, **Proximity Bar** (movable triangle meter that lights up green → yellow → red as you close in, with mob name and `distance / radius` yards above it), **Vignette + Bar**, or **Soft Frame + Bar**, with **Opacity** (`20%–100%`), a 6-second **Test**, and bar **Reset**. 0% CPU when off.

### Maps — World, Cave & Dungeon Maps & Gathering Nodes
- **Standalone Floating Map (`WorldMap.lua`, `CaveData.lua`)**: Clean borderless floating map window (`/af map` or **Open Map** under **Maps**) with smooth rounded corners, soft 3D drop shadow, and a fade-on-hover header, completely isolated from Blizzard's `M` map and `Shift+M` battlefield map. Supports drag-to-move, bottom-right grip resize or **Width** (`260–440 px`), **Opacity** (`10%–100%`), discovered exploration overlays, live Battleground objectives/flags/vehicles, corpse marker, open-world coordinates, rotating player arrow with class-colored party/raid dots, parent-map zoom (Right-click / back arrow), and automatic open-world cave, mine, and pre-instance micro-dungeon maps. Opens cleanly in front of `/af` on shared `MEDIUM` strata.
- **Floor-by-Floor Dungeon & Raid Maps (`DungeonData.lua`, `DungeonRenderer.lua`)**: Classic dungeons, WoW Forever dungeons, and raid maps with numbered boss pins, rare boss pins, entrance/gate floor-jump pins, and automatic defeated-boss tracking (`BOSS_KILL`, `ENCOUNTER_END`, saved lockouts; `Alt+Left-click` toggles manually). Supports the optional **Maps Forever Pack** add-on (9 additional custom dungeon maps) via the **Download Maps Forever Pack** button in **Maps** (`https://www.curseforge.com/wow/addons/maps-forever-pack`).
- **Gathering Nodes (`GatherData.lua`)**: Event-only Mining & Herbalism node recording (including new WoW Forever nodes, 0% idle CPU), per-node visibility panel (**Nodes**), difficulty cycling (`All` / `Can Gather` / `Skill-Ups`), `Min`/`Max` skill range filters, live stats, and `Alt+Left-click` manual placement.
- **Coexistence Guard**: If standalone `MapsForever` is also loaded, Arsenal Forever automatically pauses its map, dungeon watcher, and gathering node recorder to avoid duplicates (keeping the **Maps** tab readable at full opacity with a gold status notice in the header).

### Items — Fast Loot, Item Lock, Vendor Restock & Torch Helper
- **Fast Loot**: Loots everything from a corpse the moment it opens (hold Shift to view the loot window normally). Only listens to `LOOT_READY` while enabled.
- **Item Lock**: `Alt+Right-click` bag items to mark them with a padlock and guard against accidental vendor sales (auto-buyback) or destruction.
- **Vendor Restock**: Opens a confirmation popup when visiting a vendor that stocks supported supplies you need (hold Shift to skip), displaying each item's name, exact quantity, line price, and total cost before buying. **Best usable** selection and **Specialty Bags** detection cover WoW Forever (`16001`) **Reagent Bags** (`Enum.BagIndex.ReagentBag` / bag `5`), **Quivers**, **Ammo Pouches**, and profession bags — auto-filling matching specialty bags to capacity without downgrading equipped tiers (including specialty faction/crafted arrows & bullets), routing purchases into them, and offering a **Test Popup** preview.
- **Night Watchman's Torch Helper (`Torch.lua`)**: Conditional relight prompt in **Items** that stays hidden at 0% CPU unless the Night Watchman's Torch is in your bags. Displays a Shift+draggable rounded-corner icon with a soft translucent black rim and drop shadow out of combat whenever the torch goes out after combat, water, or expiration — hiding automatically in combat — with optional keybind (or `/click ArsenalForeverTorchBtn`), optional *Night & indoors only* filter, **Preview**, and **Reset**.

### Nemesis — World-PvP Rivalry Ledger & PvP Settings
- **Rivalry Ledger & Hate Meter**: Tracks enemy players who kill you in open-world PvP, calculates hate scores (`0–100`) and ranks (`Stranger` → `Blood Nemesis`), logs encounter history, and supports pinning, muting, notes, manual adjustments, forgiving, and Armory links. The enemy list features clickable **Name**, **Class**, **Level**, and **Hate** column headers synced with the **Sort** dropdown (first click uses each column's natural order — A-Z for Name/Class, high-to-low for Level/Hate — second click reverses, with a crimson direction arrow and subtle hover underline) while keeping rows clean with rank names only.
- **Top-Right `Ledger | Settings` Switch**: Switch between the two-pane Ledger and Nemesis settings right inside the **Nemesis** tab.
- **Secret-Safe Death Attribution & Revenge**: Never registers restricted `COMBAT_LOG_EVENT_UNFILTERED` or calls protected `C_DeathRecap` APIs. Uses client-visible target/nameplate evidence with confidence labels and an interactive *"Who killed you?"* prompt when ambiguous; tracks revenge kills via `PARTY_KILL`.
- **Proximity Alerts & Nameplate Markers**: Announces known rivals when the game creates a nameplate or you target them (never guesses distance to hidden enemies) and places a rank marker with the transparent Nemesis war-helm icon (`Media/nemesis-helm.tga`, `TRILINEAR` filtering) above their nameplate and in alerts.
- **Master Enable Toggle**: Disable Nemesis tracking anytime in `/af` → **Nemesis** → **Settings** to unregister all Nemesis game events and hide markers/alerts while keeping your saved ledger browsable.

### Hunter — Pet Autocast, Keybinds & Dungeon Helper (Hunter-Only Tab)
- **Standalone Class-Gated Tab**: Pinned to the far right of the tab bar only on Hunter characters — completely hidden with 0 frames, 0 events, and 0% CPU overhead on all other classes.
- **Smart Pet Autocast (Forever-Safe Read-Only Detection)**: Monitors *Growl* in Battlegrounds, Arenas, Dungeons/Raids, and the Open World (plus optional *Bite* + *Claw* focus dump in PvP and Dungeons) without fighting manual overrides. Because WoW Forever blocks flipping pet autocast from timers/events, it provides a one-click out-of-combat secure **Fix** prompt (`ArsenalForeverPetFixBtn`) and a synced `/click ArsenalForeverPetSyncBtn` macro target.
- **Mid-Combat Growl Warning**: Shows a `FULLSCREEN_DIALOG` warning banner if Growl is active in PvP or Dungeons (e.g., pet summoned mid-combat), with a **Test Warning** button.
- **Instant Pet Control Keybinds**: Combat-safe `SecureActionButtonTemplate` override bindings (`AnyDown` / `AnyUp`) for **Pet Defensive**, **Passive & Recall**, **Mouseover Pet Attack**, and **Pet Move To** — click to capture any key, mouse button, or `Shift+Scroll`, right-click to clear, plus compact **Defaults** (hover tooltip explains the `Shift+Scroll` preset) and **Clear All** buttons.
- **Pet Training & Dungeon Helper**: One-time chat reminder and live readout for unspent `GetPetTrainingPoints()` (plus pet loyalty when exposed), and an optional Shift+draggable out-of-combat **Dismiss Pet / Eyes of the Beast** bar inside Dungeons and Raids (`Preview Bar` button and `/click ArsenalForeverDismissBtn` / `/click ArsenalForeverEyesBtn` macro targets).

---

## Minimap Button & Controls

| Input | Action |
| --- | --- |
| **Left-click** | Open / close Arsenal Forever settings (`/af`) |
| **Shift + Left-click** | Unlock / lock range indicator & cast bar to drag |
| **Right-click** | Toggle Nemesis Ledger (`/nemesis`) |
| **Shift + Right-click** | Add current enemy-player target to Nemesis Ledger |
| **Drag** | Move the minimap button around the minimap |

Also registered in Blizzard's **AddOn Compartment** menu and **Options → AddOns → Arsenal Forever**.

---

## Slash Commands

### Arsenal Forever (`/af`, `/arsenal`, `/arsenalforever`)
| Command | Description |
| --- | --- |
| `/af` | Toggle the unified settings window (`Combat`, `World`, `Maps`, `Items`, `Nemesis`, plus right-aligned `Hunter`) |
| `/af maps` | Open Arsenal Forever directly to the **Maps** tab |
| `/af map` | Toggle the standalone resizable/translucent World, Cave & Dungeon Map window |
| `/af dungeons` | Open the dungeon map browser |
| `/af gather` (or `/af nodes`) | Print saved gathering node stats and current skills |
| `/af addnode <mining\|herb> <name> [req]` | Manually save a gathering node at your position |
| `/af cleargather [all\|zone]` | Clear saved gathering nodes globally or in the current zone |
| `/af mapreset` | Reset map size (`440 px`), opacity (`100%`), and position |
| `/af resetkills` | Clear saved defeated-boss checkmarks |
| `/af nemesis` (or `/af ledger`) | Open Arsenal Forever directly to the embedded **Nemesis** ledger tab |
| `/af unlock` / `/af lock` | Unlock or lock the range indicator and cast bar for dragging |
| `/af reset` | Reset indicator and cast bar back to default positions |
| `/af list` | Print every range check and answer for your current target |
| `/af hunter` | Open the Hunter-only tab directly (Hunters only) |

### Nemesis Commands (`/nemesis`, `/nf`)
| Command | Description |
| --- | --- |
| `/nemesis` | Toggle the Nemesis Ledger |
| `/nemesis settings` | Open Arsenal Forever straight to the **Settings** view inside the **Nemesis** tab |
| `/nemesis target` | Add or open your current enemy-player target |
| `/nemesis add <Name-Realm>` | Manually add a player (quote names with spaces) |
| `/nemesis nearby` | List known enemies currently visible on screen |
| `/nemesis list` | List top recorded enemies in chat |
| `/nemesis remove <name>` | Remove an enemy from your ledger |
| `/nemesis note <name> <text>` | Save a note for an enemy |
| `/nemesis pin <name>` | Pin or unpin an enemy |
| `/nemesis testalert` / `testprompt` | Preview alert banner or *"Who killed you?"* prompt |

---

## Installation

1. Copy the `ArsenalForever` folder into `World of Warcraft/_forever_/Interface/AddOns/`.
2. Disable standalone `RangeForever` and `NemesisForever` if installed.
3. Launch the game or type `/reload`.

---

## Support the Project

Arsenal Forever is free and open source. If you enjoy using it and would like to support ongoing development, you can buy me a coffee on Ko-fi:

- **Ko-fi:** [https://ko-fi.com/tanulku](https://ko-fi.com/tanulku)

---

## Release Information & CurseForge Packaging

- **Channel:** Release (`v1.4.1`)
- **SavedVariables:** `ArsenalForeverDB` (account-wide, including `ArsenalForeverDB.nemesis`), `ArsenalForeverCharDB` (per character: ready-icon slots, mount trinkets, item locks).
- **Packaging:** Configured via `.pkgmeta` (`package-as: ArsenalForever`, `manual-changelog: CHANGELOG.md`, ignoring `.github`) and `.github/workflows/release.yml` (`BigWigsMods/packager@v2` triggered on `v*` git tags).
- **Known Forever `16001` API Limits:** Because WoW Forever ships Midnight-era secret-value rules (`issecretvalue`), `COMBAT_LOG_EVENT_UNFILTERED` and `C_DeathRecap` are never used; enemy identity/target/range reads degrade cleanly when the client hides values in restricted contexts.

---

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for full release notes.

### `1.4.1` (2026-12-29) — Performance, Hardening & Unified Killing Blow Banner
- **UI:** Matched the **Killing Blow** banner background and border (`KillingBlow.lua`) to the Nemesis aged-parchment popup with a crimson dialog border, and kept the paused **Maps** tab at full opacity with the gold header status notice.
- **Performance & Hardening:** Resolved closed-bag `ItemLock` scan storms, added idle `Aggro` `OnUpdate` sleep & friendly-plate filtering, lazy `Torch` state driver, `Loot` debounce, combat/secret/forbidden-plate guards across combat, world, maps, and embedded **Nemesis**, and split `Options` `Build()` well below Lua's 200-local limit.
- **Fixed:** Detached `OnKeyDown`/`OnMouseWheel` on **Items** and **Hunter** tab keybind buttons at idle so keystrokes register normally; fixed single-Esc MapPack popup and smooth map resizing.

### `1.4.0` (2026-12-28) — Maps Tab, Custom Execute Skull, Killing Blow Banner & Nemesis War-Helm
- **Maps:** Added the dedicated **Maps** tab (`Combat | World | Maps | Items | Nemesis`) with all **Maps Forever** features — cave & mine micro-dungeon maps, floor-by-floor dungeon/raid maps with boss/rare/entrance pins & kill tracking, optional **Maps Forever Pack** support (9 custom dungeons), event-only Mining & Herbalism node recording, **Nodes** visibility panel, skill filters, `/af maps` / `/af dungeons` / `/af gather` / `/af addnode` / `/af cleargather` / `/af mapreset` / `/af resetkills`, automatic coexistence pause with standalone `MapsForever`, evenly spaced controls (no Reset button), and shared `MEDIUM` strata so the map always opens in front of `/af`.
- **Combat:** Upgraded the **Low-Health Execute Marker** to the custom `256×256` color-harmonized glowing-eye skull (`Media/skull.tga`, `TRILINEAR`) and redesigned the **Killing Blow** banner (`KillingBlow.lua`) in Forever crimson-obsidian and antique-gold styling with flanking glowing-eye skulls.
- **Nemesis:** Replaced the built-in raid skull in embedded Nemesis rank markers and alerts with the `128×128` transparent Nemesis war-helm (`Media/nemesis-helm.tga`, `TRILINEAR`).

### `1.3.1` (2026-12-25) — Nemesis Test Alert Fix
- **Nemesis:** Changed the hardcoded test alert banner `hateScore` (`Nemesis/UI/Alerts.lua`) from `91` to `90` to align with the 5-point Hate Meter increment.

### `1.3.0` (2026-12-24) — Aggro Proximity Glow
- **World:** Added **Aggro Proximity Glow** (`Aggro.lua`): an out-of-combat amber/red warning as you near a hostile NPC's aggro radius, with **Vignette**, **Soft Frame**, **Proximity Bar**, **Vignette + Bar**, and **Soft Frame + Bar** styles, **Opacity**, **Test**, and a movable bar.
- **Items:** Vendor Restock now buys the best ammo the current vendor sells even if you carry a higher tier from elsewhere, topping up only the remaining space.
- **Nemesis:** Fixed a secret-number arithmetic Lua error during nameplate rank marker refreshes (`Nemesis/UI/Nameplates.lua`) by measuring label widths off-plate and adding secret-value and forbidden-plate guards.
- **Art:** Refreshed the addon and minimap emblem artwork (`Media/icon.tga`, `Media/minimap.tga`).

### `1.2.0` (2026-12-21) — Nemesis Enemy List Headers & Synced Sorting
- **Nemesis:** Added clickable **Name**, **Class**, **Level**, and **Hate** column headers above the enemy list (keeping rows showing rank names only, not the numeric hate score) synced with the **Sort** dropdown, widened the **Level** column (`26 → 34 px`), added **Class** and **Level** sort options with ascending/descending click toggling, a crisp crimson direction arrow, refined ink/underline hover states, removed the live enemy count from the **Nemesis** tab label (totals remain in the footer bar), added an auto-hiding proportional scrollbar to **Encounter History**, and polished the **Enemy List** scrollbar.

### `1.1.0` (2026-12-21) — Night Watchman's Torch Helper & Gathering Polish
- **Items:** Added **Night Watchman's Torch Helper** (`Torch.lua`), conditional on carrying the torch in your bags (0% CPU otherwise), with a Shift+draggable rounded-corner icon, soft translucent black rim & drop shadow, optional keybind (or `/click ArsenalForeverTorchBtn`), optional *Night & indoors only* filter, **Preview**, and **Reset**.
- **World:** Distant mouseover cursor marks now match the 3D crystal colors (blue: usable, red: skill too low or locked chest, black: profession not learned), and tightened **World** tab vertical spacing so **Standalone World Map** sits higher.
- **Fixes:** Fixed the `ItemLock.lua` forbidden-object Lua error when scanning UI frames across restricted Blizzard aura frames and hardened frame/tooltip inspection helpers with `pcall` guards.

### `1.0.0` (2026-12-20) — Initial Release
- Standalone initial release combining **Range Forever** (`v0.8.3-beta` + friendly-target, retried BG killing-blow, quest-object, and performance fixes) and **Nemesis Forever** (`v0.1.0`) under `ArsenalForeverDB` / `ArsenalForeverCharDB` (`/af`, `/arsenal`, `/nemesis`, `/nf`).
- **Combat:** Target distance counter, 10-slot **Spell Priority Icon**, compact **Cast Bar**, **Killing Blow Alert** (moved to **Combat**, with 5 BG scoreboard/NPC/dedupe/HK/seeding fixes), **Enemy Immunity Tracker** (`56 × 56` `FULLSCREEN_DIALOG` icon, reverse swipe & countdown `10 → 0`, green under `2 s`, 17 PvP buffs + secret-safe `BIG_DEFENSIVE` fallback, 6-preset **Test** button), and **Low-Health Execute Marker** (pulsing **Red Skull**, secret-safe curve, **Players**/**NPCs** toggles, **HP** `5%–50%`, live **Height** `−60..+100 px`, calibrated `0` baseline, **Test**).
- **World:** **World Crystal** (herbs, ore, chests, quest objects), **Herb & Mineral Tracking** switcher (`2–10 s`, `/click ArsenalForeverTrackBtn`), **Mount Trinket Swap**, and **Standalone World Map** (`/af map`, independent from `M`, corner drag-resize `260–960 px`, **Opacity** `30%–100%`, live player/group pins & coords, **Reset**).
- **Items:** **Fast Loot** (`Shift` bypass), **Item Lock** (`Alt+Right-click` padlock, auto-buyback, destroy guard), and **Vendor Restock** (confirmation popup with item/qty/price/total, **Best usable**, **Specialty Bags**, **Test Popup**).
- **Nemesis:** Embedded two-pane Ledger with **`Ledger | Settings`** toggle, shared bottom footer bar (`Killed you / Revenge kills / Enemies`, fixed **Add Target**, **Test Alert**), secret-safe death attribution & revenge tracking, master **Enable Nemesis tracking** toggle, and coordinated nameplate offset.
- **Hunter (standalone right-aligned class tab, 0% overhead on non-Hunters):** **Smart Pet Autocast** (read-only Forever-safe detection + one-click Fix prompt + `/click ArsenalForeverPetSyncBtn` + mid-combat Growl warning), **Instant Pet Control Keybinds** (4 `AnyDown` override slots, compact **Defaults** + **Clear All**), and **Pet Training & Dungeon Helper** (`GetPetTrainingPoints()` reminder, Shift+draggable **Dismiss Pet / Eyes of the Beast** bar, **Preview Bar**).
- **UI & Packaging:** Unified `740 × 640` window with header **Minimap button** toggle, pixel-snapped uniform red section underlines, extra horizontal dividers removed, `FULLSCREEN_DIALOG` strata on all alert/test banners & prompts, unified minimap button + AddOn Compartment, and custom emblem artwork.
