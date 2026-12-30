# Arsenal Forever — 1.4.6 (2026-12-30)

### Fixed
- **Default Priority Slots (`Priority.lua`):** `UnitClass` now reads the player's class token correctly (the previous `UnitClass and UnitClass("player")` form dropped the second return value), so auto-populated ready-icon slots use the Hunter range+melee defaults and `CLASS_DEFAULTS` again instead of falling back to generic ability scanning.

### Tooling
- **CI (`.luacheckrc` + cleanup):** Luacheck CI is green — declared missing WoW globals, moved `SlashCmdList`/`StaticPopupDialogs` to writable globals, and removed unused/shadowed locals with no behavior change.

# Arsenal Forever — 1.4.5 (2026-12-30)

### Fixed
- **Aggro Proximity Bar Secret-Name Taint (`Aggro.lua`):** Fixed `attempt to compare local 'nameKey' (a secret string value)` when a restricted nameplate unit becomes the active threat after a readable mob; `lastBarName` now caches plain strings only while secret nameplate names refresh via a plain integer scan sequence counter (`triggerNameSeq` / `lastBarNameSeq`), and bar sample/clear paths reset cached text state cleanly.

# Arsenal Forever — 1.4.4 (2026-12-29)

### Fixed
- **Item Lock, Gather Data & Multi-Floor Caves (`ItemLock.lua`, `GatherData.lua`, `WorldMap.lua`):** Fixed forward-local `pending` reading `_G.pending` in `ItemLock.lua` so bag-button update coalescing engages; read live `EntryX`/`EntryY` coordinates in `GatherData.lua` `PushRenderItem` so deduplicated nodes move immediately without invalidating the skill index; and fixed multi-floor cave auto-switching when walking outside the active floor's bounds (preserving manual floor clicks inside overlapping bounds).
- **Secret-Value & Combat-Lockdown Safety (`MountSwap.lua`, `Torch.lua`):** Added `issecret` guards to `MountSwap.lua` `HostileTarget()`, and tracked `attrsDirty` + `bindingsDirty` when `BAG_UPDATE_DELAYED` fires in combat so `Torch.lua` flushes secure attributes and override bindings on `PLAYER_REGEN_ENABLED`.

### Optimized
- **Combat & Display (`Display.lua`, `Range.lua`, `Aggro.lua`, `Hunter.lua`):** Replaced `Display.lua`'s continuous per-frame `OnUpdate` with a `0.1 s` `C_Timer.NewTicker` + glide-only `OnUpdate`; gated `Range.lua` `UNIT_AURA("player")` via idempotent `SetActive(on)`; hoisted `HasTarget()` in `Aggro.lua` to skip `UnitIsUnit` when untargeted and added per-scan `scanNilSteps` item skipping; converted `Hunter.lua` UI frames (`fixBtn`, `warnBanner`, `dungeonBar`) to lazy builders with hoisted `HUNTER_EVENTS` and integer bitmask settings signatures.
- **World, Maps, Items, Nemesis & Options (`World.lua`, `WorldMap.lua`, `CaveData.lua`, `DungeonData.lua`, `DungeonRenderer.lua`, `Restock.lua`, `Nemesis/*`, `Options.lua`):** Short-circuited `World.lua` `UnitQuestObjective()` tooltips on known herb/ore/quest objects with negative caching and throttled `pinged` pruning (`30 s`); cached `WorldMap.lua` `RenderDungeonEntrances` per `mapID` (versioned by `DungeonData.packVersion`) and unit-filtered `UNIT_SPELLCAST_SENT` to `"player"`; lazy-indexed `CaveData.lua` and `DungeonData.lua` with precomputed `boss.nameLow` and `ent.isPortal`; consolidated `Restock.lua` bag checks into `ClassifyBag()`; removed per-plate `pcall` closures, double `GUID`/`name` reads, `unit .. "target"` concats, sort closures, and table alert tokens in `Nemesis/*` (plus `alertAt` pruning and `Rankings:AtLeast`); and eliminated double tab refresh in `Options.lua:Show()`.

### Changed & Hardened
- **Branding & Parity (`ArsenalForever.toc`, `Core.lua`, `Execute.lua`, `World.lua`, `ItemLock.lua`):** Standardized addon title and chat prefix to red + Forever gold (`|cffd93a3aArsenal|r |cffe7c45bForever|r`); restored `pcall` guards on `Execute.lua` `IsShown()` and added `SafeUnitBool` guards in `World.lua`; renamed `ItemLock.lua` frame properties to `arsenalForever*`; added `AggroForever`, `SpotForever`, and `NicheForever` to `LEGACY_ADDONS`; removed dead locals (`NumSlots`, `BAR_H_MIN`, `scanAcc`, `since`); and added `.luacheckrc` + GitHub Actions CI (`ci.yml`).

# Arsenal Forever — 1.4.3 (2026-12-29)

### Fixed
- **Gather Data Skill-Band Index Parity (`GatherData.lua`):** Synced compact node storage migration, O(1) deduplication, and incremental band-index inserts with standalone **Maps Forever** and **Spot Forever**.

### Optimized
- **Combat Modules (`Immunity.lua`, `KillingBlow.lua`, `Execute.lua`, `Range.lua`, `Priority.lua`, `Display.lua`, `Estimator.lua`, `CastBar.lua`):** Coalesced `Immunity` `UNIT_AURA` scans (`0.06 s`) and throttled countdown updates (`0.08 s`), built the `KillingBlow` banner lazily, synced attacker-first `OnPartyKill` and verified `BattlegroundKB` index caching, started/stopped `Execute` glow animations on demand with a `0.08 s` trailing-edge `UNIT_HEALTH` throttle (secret-value safe), generation-stamped `Range` scratch tables, added `SPELL_UPDATE_USABLE`-driven `Pick` caching, added `Estimator` early-exit/re-solve throttling, and throttled `CastBar` `SetValue` to `30 Hz`.
- **World, Maps & Aggro (`World.lua`, `TrackSwap.lua`, `WorldMap.lua`, `DungeonData.lua`, `GatherData.lua`, `Aggro.lua`):** Cached quest-name/word lookups (`200` cap), gated `TooLow` pruning (`30 s`), moved crystal lit/hold checks to a `0.15 s` ticker (fade-only `OnUpdate`), cancelled `TrackSwap` during combat/death, replaced cave smooth `OnUpdate` with a `0.1 s` ticker, added cave bbox fast path, stopped the map ticker in dungeon view, change-guarded fallback player/group pins, precomputed `d.levelNum`, migrated gather nodes to compact arrays with a `500`/map cap, and moved `Aggro` to a `C_Timer` scan ticker with PvP/Arena gating, static readable-GUID caching, and `0.008` `SetAlpha` delta guards.
- **Items, Nemesis & Options (`Torch.lua`, `ItemLock.lua`, `Restock.lua`, `Nemesis/*`, `Options.lua`):** Coalesced `Torch` `UNIT_AURA` syncs and cached non-torch item IDs; added a `1.0 s` forced-scan floor and pending fast-return in `ItemLock`; added `ItemMeta` caching, single-pass `StatusText()`, reused `bagState`, and empty-plan visit caching in `Restock`; synced all **Nemesis** sighting-cascade, nameplate-cache, UI search/sort/filter/totals, `DA:Observe`, `plateKeyCounts`, and `FindByName` optimizations; and made `/af` `Options` build tabs lazily and refresh only the active tab.

# Arsenal Forever — 1.4.2 (2026-12-29)

### Fixed
- **Cast Bar Shift+Drag (`CastBar.lua`):** Forward-declared `eventsOn` so `MODIFIER_STATE_CHANGED` registers reliably for Shift+Drag mid-cast.
- **Execute Marker Preview (`Execute.lua`):** Fixed repeated `Test` clicks while disabled leaving orphaned skulls on disappeared plates (`testPlate` tracking + `IsForbidden` guard + temporary unit-removed cleanup).
- **Enemy Immunity Tracker (`Immunity.lua`):** Fixed aura priority inversion where lower-priority readable auras could beat higher-priority timeless/secret auras, reused a scratch table for legacy timeless auras, and restored white countdown color on unlocked previews.

### Changed & Cleaned Up
- **Scoped Settings (`Core.lua`, `Options.lua`):** Scoped `ns:ApplySettings(scope)` so changing unrelated settings no longer resets Hunter dismissals or rebinds unrelated modules; added `O:RefreshUnlock()` and removed duplicate subtitle setup and legacy Blizzard-canvas Killing Blow checkboxes.
- **Combat, World, Maps, Items & Nemesis Cleanup:** Reused scratch tables and cached labels across `WorldMap`, `DungeonRenderer`, `GatherData`, `Estimator`, `Restock`, `MountSwap`, and `Hunter`; removed dead code (including unreachable pin-drag scaffolding, empty dungeon stubs, and unused embedded `Nemesis` helpers); aligned `Nemesis` column default sort directions and unquoted multi-word `/nemesis` name parsing; updated help text and `README.md`; upgraded CI to `actions/checkout@v5`.

# Arsenal Forever — 1.4.1 (2026-12-29)

### Changed
- **Killing Blow Alert Banner (`KillingBlow.lua`):** Matched the background and border to the Nemesis Forever alert popup with an aged-parchment fill (`QuestBG-Parchment` + darkened edges), crimson `UI-DialogBox-Border`, dark-ink victim name, crimson divider, and normal-blend crimson backing behind the flanking glowing-eye skulls so nothing washes out on parchment.
- **Paused Settings Opacity (`Options.lua`):** Removed whole-page `0.65` dimming on the **Maps** tab when standalone `MapsForever` is enabled (the gold paused status notice in the header stays intact).

### Performance & Hardening
- **Items & World (`ItemLock.lua`, `Aggro.lua`, `Torch.lua`, `Loot.lua`, `WorldMap.lua`, `GatherData.lua`, `World.lua`, `TrackSwap.lua`):** Eliminated closed-bag frame-enumeration storms in `ItemLock` (with `IsForbidden` and weak-key tables), added idle `OnUpdate` sleep and friendly-plate filtering in `Aggro`, switched `Torch` to a lazy state driver and slot cache, debounced `Loot`, and hardened `WorldMap`/`GatherData` caches and secret-value guards.
- **Combat (`Display.lua`, `Range.lua`, `CastBar.lua`, `Priority.lua`, `Immunity.lua`, `Execute.lua`, `Hunter.lua`):** Ported caches, scaling guards, font fallbacks, forbidden-plate checks, and secret-value guards across combat modules.
- **Options & Nemesis (`Options.lua`, `Nemesis/*`):** Split `Options` `Build()` well below Lua's 200-local limit, guarded `HideUIPanel`/`SetCVar` during combat lockdown, cleaned up `Minimap` drag `OnHide`, tightened embedded `Nemesis` forbidden-plate/disabled-marker guards, alert text widths/clamping, and `Database`/`Core` caches.

### Fixed
- **Keybind Capture (`Options.lua`):** Kept `OnKeyDown`/`OnMouseWheel` detached at idle on **Items** and **Hunter** tab keybind buttons so typing and movement keys are never swallowed.
- **Map & Popup Polish (`Options.lua`, `WorldMap.lua`):** Fixed single-Esc closing on the Maps Forever Pack popup and smooth map resizing.

# Arsenal Forever — 1.4.0 (2026-12-28)

### Added
- **Maps Tab — World, Cave & Dungeon Maps + Gathering Nodes (`WorldMap.lua`, `CaveData.lua`, `DungeonData.lua`, `DungeonRenderer.lua`, `GatherData.lua`, `Options.lua`, `Core.lua`):** Full Maps Forever feature set inside a dedicated **Maps** tab (`Combat | World | Maps | Items | Nemesis` + right-aligned `Hunter`). Adds automatic open-world cave, mine, and pre-instance micro-dungeon maps with a live rotating player arrow; floor-by-floor Classic dungeon, WoW Forever dungeon, and raid maps with numbered boss, rare, and entrance pins, automatic defeated-boss tracking (`BOSS_KILL`, `ENCOUNTER_END`, saved lockouts), and optional **Maps Forever Pack** support (chained non-clobbering hook); event-only Mining & Herbalism node recording, per-node visibility panel (**Nodes**), difficulty cycling (`All` / `Can Gather` / `Skill-Ups`), and `Min`/`Max` skill range filters; new `/af` map commands (`/af maps`, `/af dungeons`, `/af gather`, `/af addnode <mining|herb> <name> [req]`, `/af cleargather [all|zone]`, `/af mapreset`, `/af resetkills`); and automatic zero-CPU coexistence pause if standalone `MapsForever` is also enabled.

### Changed
- **Low-Health Execute Marker (`Execute.lua`, `Media/skull.tga`, `Options.lua`):** Replaced the built-in raid skull with a custom `256×256` color-harmonized transparent skull featuring open eye sockets (letting the pulsing red glow shine through) and `TRILINEAR` filtering.
- **Killing Blow Alert Banner (`KillingBlow.lua`):** Redesigned the banner to match the Forever crimson-obsidian palette with rock texture, antique-gold border and divider, Morpheus serif `KILLING BLOW` title flanked by glowing-eye skulls, and victim name in antique gold.
- **Embedded Nemesis Icons (`Nemesis/UI/Theme.lua`, `Nemesis/UI/Alerts.lua`, `Media/nemesis-helm.tga`):** Replaced the built-in raid skull in embedded Nemesis rank markers and alerts with a `128×128` transparent cutout of the Nemesis war-helm with `TRILINEAR` filtering.
- **World & Maps Tab Layout (`Options.lua`):** Moved floating map settings out of **World** into the new **Maps** tab with an evenly spaced **Open Map** / **Width** (`260–440 px`) / **Opacity** (`10%–100%`) row (no Reset button; `/af mapreset` remains available) and shifted **Aggro Proximity Glow** cleanly up in **World**.

### Fixed
- **Map Window Layering (`Options.lua`, `WorldMap.lua`):** Moved `ArsenalForeverOptions` to shared `MEDIUM` strata with `SetToplevel(true)` matching `ArsenalForeverMapWindow`, plus immediate and next-frame `Raise()` on open, so clicking **Open Map** always rises cleanly in front of `/af` while modal dialogs (`Nodes`, `Maps Forever Pack`, node menus) remain above both on `DIALOG` strata.

---

# Arsenal Forever — 1.3.1 (2026-12-25)

### Fixed
- **Nemesis Test Alert (`Nemesis/UI/Alerts.lua`):** Changed the hardcoded test alert banner `hateScore` from `91` to `90` so it aligns with the 5-point Hate Meter increment.

---

# Arsenal Forever — 1.3.0 (2026-12-24)

### Added
- **Aggro Proximity Glow (`Aggro.lua`):** Optional out-of-combat warning in the **World** tab when you walk toward a hostile NPC's estimated aggro radius (`20 yd` ± level difference, clamped `5–45 yd`, reduced while stealthed). Turns amber when you get close and pulses red once you're inside the radius. Checks your current target (using the smooth yard estimate from the range counter when available) and visible hostile nameplates, ignores players, pets, neutral/unfriendly NPCs and mobs already in combat, and hides the moment you enter combat, die, or take a flight path. Five styles: **Vignette** (native screen-edge glow), **Soft Frame** (4-edge gradient), **Proximity Bar** (movable triangle meter, thin on the left and tall on the right, that lights up green → yellow → red as you approach, with mob name and `distance / radius` yards above it), **Vignette + Bar**, and **Soft Frame + Bar**. Includes **Opacity** (`20%–100%`), a 6-second **Test** preview, and **Reset** for the bar (Shift+Drag or `/af unlock` to move it). Off by default; 0% CPU when off.

### Fixed
- **Vendor Restock (`Restock.lua`):** Best-usable ammo now buys the best Arrows (Bow/Crossbow) or Bullets (Gun) the *current vendor* sells, even when you already carry or have equipped a higher tier from elsewhere (previously it skipped the purchase entirely). Other projectiles of the same type you hold count toward the fill target, so better ammo is never crowded out.
- **Nemesis Nameplate Markers (`Nemesis/UI/Nameplates.lua`):** Fixed a secret-number arithmetic Lua error on `GetStringWidth()` during nameplate refreshes on WoW Forever (`16001`) by measuring rank labels off the nameplate on a cached `UIParent` FontString, guarding nameplate strata, frame level, and visibility reads against secret values, and adding forbidden-plate and `pcall` guards to `RefreshActive`, `Unmark`, and `HideAll`.

### Changed
- **World Tab Layout (`Options.lua`):** Tightened spacing and shortened the World Crystal and Mount Trinket Swap notes to make room for the new **Aggro Proximity Glow** row.
- **Addon & Minimap Icon (`Media/icon.tga`, `Media/minimap.tga`):** Refreshed the Arsenal Forever emblem artwork.

---

# Arsenal Forever — 1.2.0 (2026-12-21)

### Changed
- **Nemesis Enemy List (`Nemesis/UI/EnemyList.lua`, `Nemesis/UI/MainFrame.lua`):** Added clickable **Name**, **Class**, **Level**, and **Hate** column headers in a subtle tinted header bar with a bottom divider above the enemy list so the enemy's character level is never mistaken for the hate score. List rows continue to show rank names only (`ARCHENEMY`, `ENEMY`, etc.), with the **Level** column widened (`26 → 34 px`) and shared column constants keeping headers and rows aligned pixel-for-pixel.
- **Synced Sorting (`Nemesis/UI/MainFrame.lua`):** Added **Class** (alphabetical, unknown classes last) and **Level** (unknown levels last) to the **Sort** dropdown alongside **Name**, **Hate**, **Most recent**, **Deaths**, **Revenge kills**, and **Last seen**. Clicking any column header sorts ascending on the first click (`A–Z` / `low to high`) and toggles to descending on the next click (`Z–A` / `high to low`), updates the **Sort** dropdown, and shows a crimson label, underline, and crisp direction arrow (no column is highlighted for non-column sort modes). Header hover uses subtle ink darkening and a thin bottom rule instead of a boxy highlight fill.
- **Nemesis Tab Label (`Options.lua`):** Removed the enemy count suffix from the **Nemesis** tab (now always displays `Nemesis`, since totals already live in the footer bar).
- **Encounter History & Enemy List Scrollbars (`Nemesis/UI/EnemyDetails.lua`, `Nemesis/UI/EnemyList.lua`):** Added an auto-hiding antique-gold scrollbar to **Encounter History** (proportional thumb, hover highlight, wheel + drag support, dynamic width/height syncing on resize/show, and scroll reset when switching enemies) and polished the **Enemy List** scrollbar (starts hidden, proportional thumb, hover brightening, wheel scrolling over the track, and resize-safe range updates).

---

# Arsenal Forever — 1.1.0 (2026-12-21)

### Added
- **Night Watchman's Torch Helper (`Torch.lua`):** Optional relight prompt in the **Items** tab that only appears when you carry the Night Watchman's Torch in your bags (0% CPU otherwise). Surfaces a Shift+draggable rounded-corner icon with a soft translucent black rim and drop shadow (`Media/torch-mask.tga`, `Media/map-shadow.tga`) out of combat whenever the torch goes out after combat, water, or expiration, with optional keybind (or `/click ArsenalForeverTorchBtn`), optional *Night & indoors only* filter, **Preview**, and **Reset**, and hides automatically in combat.

### Fixed
- **Item Lock (`ItemLock.lua`):** Fixed a Lua error (`calling 'IsVisible' on bad self — Attempt to access forbidden object`) when scanning UI frames for custom bag-addon buttons across restricted Blizzard aura frames, and hardened frame and tooltip inspection helpers with `pcall` guards.

### Changed
- **World Crystal (`World.lua`):** Distant mouseover cursor marks now match the crystal colors — blue when usable, red when your skill is too low (or a chest is locked), and black when the gathering profession isn't learned.
- **World Tab Layout (`Options.lua`):** Tightened vertical spacing around **Herb & Mineral Tracking** and **Mount Trinket Swap** so **Standalone World Map** sits higher with cleaner bottom padding.

---

# Arsenal Forever — 1.0.0 (2026-12-20)

## Initial Release Feature List

First standalone release bringing **Range Forever** (including latest battleground killing-blow, friendly-target, quest-object, and performance fixes) and **Nemesis Forever** together into one lightweight addon for **World of Warcraft Forever (`Interface: 16001`)**, alongside new World, Combat, and Hunter-only utilities.

### Combat
- **Target Distance Counter:** Smooth whole-yard range readout above your character, above your target's nameplate, or both, with colour bands, outer long-range glow, optional `"yd"` suffix, and friendly player / NPC support (`issecretvalue`-safe, pet-spell isolated).
- **Spell Priority Icon:** 10-slot drag-and-drop bar for all 9 classes (melee, ranged, casters, hybrids, and healers) with curated per-class defaults resolved from your known spellbook (preserving Hunter's longest-reach shot order), dual-purpose spell support (*Holy Shock*, *Dispel Magic*), close-range point-blank AoE checks (*Whirlwind*, *Frost Nova*, *Consecration*, *Psychic Scream*, traps), shapeshift/stance and toggle-cooldown updates (`isEnabled` / `UPDATE_SHAPESHIFT_FORM`), spell override resolution, action-bar macro drag support, and automatic hiding when targeting dead NPCs or corpses. Only listens to `CURSOR_CHANGED` while visible.
- **Cast Bar:** Compact optional cast/channel bar under the counter using the bundled Expressway font.
- **Killing Blow Alert:** On-screen banner and optional Northshire Abbey bell on enemy player killing blows — now located under **Combat**, with retried battleground scoreboard polling, separate NPC/pet death filtering, rapid multi-kill support, and early honourable-kill pairing.
- **Enemy Immunity Tracker (`Immunity.lua`):** Optional `56 × 56` `FULLSCREEN_DIALOG` icon with reverse radial swipe and reverse countdown (`10 → 0`, tenths under `3 s`, bright green under `2 s`) tracking 17 Classic/Forever PvP buffs across 4 priority tiers (*Divine Shield*, *Divine Protection*, *Ice Block*, *Banish*, *Flask of Petrification*, *Blessing of Protection*, *Limited Invulnerability Potion*, *Grounding Totem*, *Reflectors*, *Free/Living Action Potion*, *Evasion*, *Deterrence*, *Shield Wall*, *Retaliation*), plus WoW Forever secret-safe `BIG_DEFENSIVE` + `GetAuraDuration` fallback. Movable with `Shift+Drag` or `/af unlock`, with a 6-preset cycling **Test** button.
- **Low-Health Execute Marker (`Execute.lua`):** Pulsing **Red Skull** overlay above low-HP hostile enemy nameplates (tracks multiple enemies simultaneously, event-only, 0% CPU when off, high-strata z-order above nameplate labels) using WoW Forever's secret-safe `C_CurveUtil.CreateCurve()` + `UnitHealthPercent()` pipeline piped straight into `SetAlpha()` (readable fallback included). Independent **Players** & **NPCs** checkboxes (both unchecked = off), **HP** threshold (`5%–50%`, `5%` steps), live **Height** offset (`−60` to `+100 px`, `2 px` steps, calibrated `0` baseline, stacks above Nemesis markers), optional **Lock enemy nameplates on** toggle (prevents accidental `V`/`Ctrl+V` toggling while checked), and **Test** preview.

### World
- **World Crystal (`World.lua`):** Floating marker on herbs, ore veins, chests, containers, and unfinished quest objective objects in front of you (native `C_QuestLog.UnitIsRelatedToActiveQuest`, quest-cursor, compound-word & `QuestObjective` tooltip detection) with optional sound ping, per-object cooldown, and rotation/camera-aware instant release to prevent drift when turning away.
- **Herb & Mineral Tracking (`TrackSwap.lua`):** Optional out-of-combat auto-switcher (`2–10 s`, default `3 s`) alternating *Find Herbs* and *Find Minerals* when both are known (0% CPU when off or missing either skill). Auto-pauses in combat, casting/channeling, looting, dead, on a taxi, or while another tracking ability is active. Includes `ADDON_ACTION_BLOCKED` circuit-breaker and `/click ArsenalForeverTrackBtn` macro fallback.
- **Mount Trinket Swap (`MountSwap.lua`):** Automatically wears selected trinkets while mounted and restores your own trinkets on dismount or when targeting an enemy while mounted (safely deferred during combat, casting, channeling, or looting).
- **Standalone World Map (`WorldMap.lua`):** Clean, zero-taint borderless floating map card (`/af map` or **Open Map** in **World**) with smooth rounded corners (`Media/map-mask.tga`), a 9-slice soft 3D drop shadow (`Media/map-shadow.tga`), seam-free pixel-aligned tile rendering at partial opacity, and a smooth hover-only overlaid header (left-aligned zone title, native player-arrow and back-arrow buttons, `-`/`+` opacity, and close), completely isolated from Blizzard's `M` map and `Shift+M` battlefield map. Renders discovered exploration overlays, live **Battleground & Open-World Objectives** (correctly cropped spritesheet POIs and `textureKit` atlases showing Alliance/Horde ownership, contested states, destroyed bunkers/towers/graveyards/nodes, and capture timers across Alterac Valley, Arathi Basin, and more), live **Battleground flags** (WSG/EotS), **BG vehicles/carts**, your **corpse marker**, and a rotating player arrow with circular class-colored party/raid dots (`Media/dot.tga`). Supports drag-to-move, aspect-locked corner drag-resize and **Width** stepper (`260–960 px`), **Opacity** (`30%–100%` in settings and header `-`/`+`), open-world coordinates, parent-map zoom (Right-click / back arrow), return-to-zone, and **Reset**. Zero CPU and zero events while closed.

### Items
- **Fast Loot (`Loot.lua`):** Loots corpses instantly on open (hold `Shift` to bypass); listens to `LOOT_READY` only while enabled.
- **Item Lock (`ItemLock.lua`):** `Alt+Right-click` bag items to padlock them against accidental vendor sales (auto-buyback) and destruction, with custom bag addon layout support (protected padlock overlay frame, pooled-button refresh, and tooltip fallback).
- **Vendor Restock (`Restock.lua`):** Zero idle CPU when disabled. Opens a confirmation popup on `MERCHANT_SHOW` / `MERCHANT_UPDATE` (hold `Shift` to bypass) displaying each item's name, exact quantity, line price, and total cost before buying. **Best usable** selection and **Specialty Bags** detection support WoW Forever (`16001`) **Reagent Bags** (`Enum.BagIndex.ReagentBag` / bag `5`), **Quivers**, **Ammo Pouches**, and profession bags — auto-filling matching specialty bags to capacity without downgrading equipped tiers (prioritizing specialty/higher-iLvl projectiles by `itemLevel` -> `quality` -> `minLevel`), keeping Reagent Bag slots reserved for crafting reagents, routing matching supplies into specialty bags, and including vendor stock caps, gold check, and **Test Popup** preview.

### Nemesis
- **Embedded Rivalry Ledger & Hate Meter:** Full two-pane Ledger inside the **Nemesis** tab (live count shown on tab label) with hate scores (`0–100`), ranks (`Stranger` → `Blood Nemesis`), encounter history, pinning, muting, notes, forgiving, and Armory links, plus a top-right **`Ledger | Settings`** segmented toggle.
- **Shared Footer Bar:** Matching dark-crimson and antique-gold footer shown across both Ledger and Settings views with live `Killed you / Revenge kills / Enemies` counts, fixed bottom-right **Add Target**, and **Test Alert** beside it.
- **Secret-Safe Death Attribution & Revenge:** Uses client-visible target/nameplate evidence (never registers `COMBAT_LOG_EVENT_UNFILTERED` or calls `C_DeathRecap`), an interactive *"Who killed you?"* prompt when ambiguous, revenge tracking via `PARTY_KILL`, proximity alerts, and nameplate rank markers (coordinated vertical offset with the range counter).
- **Master Toggle:** **Enable Nemesis tracking** unregisters all Nemesis game events and hides markers/alerts when off while keeping the ledger browsable.

### Hunter (Standalone Class Tab)
- **Class-Gated Isolation (`Hunter.lua`):** Pinned standalone to the far right of the tab bar — completely hidden with 0 frames, 0 events, and 0% CPU on all non-Hunter classes.
- **Smart Pet Autocast:** Forever-safe read-only detection for *Growl* (PvP, Dungeons/Raids, Open World) and optional *Bite* + *Claw* focus dump, with a one-click out-of-combat secure **Fix** prompt (`ArsenalForeverPetFixBtn`), `/click ArsenalForeverPetSyncBtn` macro target, mid-combat `"GROWL IS ON!"` warning banner, and **Test Warning** button.
- **Instant Pet Control Keybinds:** 4 combat-safe `SecureActionButtonTemplate` `AnyDown` override slots (**Pet Defensive**, **Passive & Recall**, **Mouseover Pet Attack**, **Pet Move To**) supporting keys, mouse buttons, and `Shift+Scroll`, with compact **Defaults** (hover tooltip) and **Clear All** buttons and deferred re-apply after combat.
- **Pet Training & Dungeon Helper:** `GetPetTrainingPoints()` + loyalty scanner with one-time anti-spam chat reminder and live status readout, plus an optional Shift+draggable out-of-combat **Dismiss Pet / Eyes of the Beast** bar (`Preview Bar`, `/click ArsenalForeverDismissBtn`, `/click ArsenalForeverEyesBtn`).

### UI, Performance & Packaging
- **Unified Settings Window (`/af`):** `740 × 640` dark-stone window with gold-underlined tabs (`Combat | World | Items | Nemesis` and standalone right-aligned `Hunter`), header **Minimap button** toggle visible from every tab, pixel-snapped uniform red section underlines, clean spacing with extra horizontal dividers removed, and unified crimson/gold/parchment styling.
- **Overlay Layering:** All alert/warning banners and test popups use `FULLSCREEN_DIALOG` strata so previews always render cleanly on top of the `/af` window.
- **Unified Minimap Button & AddOn Compartment:** Left-click Settings, Shift+Left-click Unlock/lock, Right-click Nemesis Ledger, Shift+Right-click Add target, and Drag.
- **Standalone Isolation & Artwork:** Separate `ArsenalForeverDB` / `ArsenalForeverCharDB` SavedVariables, login warning if legacy `RangeForever` or `NemesisForever` are still enabled, and custom high-contrast emblem artwork (`icon.tga`, `minimap.tga`, `400×400` and `1024×1024` CurseForge PNGs).
- **Performance Optimizations:** Zero-allocation execute health updates, deduplicated range and spell-override lookups, zone-gated Nemesis tracking, slowed idle World Map ticker, throttled immunity countdown text, and dynamic event registration/unregistration when optional modules are disabled.
