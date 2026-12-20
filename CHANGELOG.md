# Arsenal Forever — 0.1.0-beta (2026-12-20)

## Initial Beta Feature List

First standalone beta release bringing **Range Forever** (including latest battleground killing-blow, friendly-target, quest-object, and performance fixes) and **Nemesis Forever** together into one lightweight addon for **World of Warcraft Forever (`Interface: 16001`)**, alongside new World, Combat, and Hunter-only utilities.

### Combat
- **Target Distance Counter:** Smooth whole-yard range readout above your character, above your target's nameplate, or both, with colour bands, outer long-range glow, optional `"yd"` suffix, and friendly player / NPC support (`issecretvalue`-safe, pet-spell isolated).
- **Spell Priority Icon:** 10-slot drag-and-drop bar showing the first spell usable right now (in range, off cooldown, usable), listening to `CURSOR_CHANGED` only while visible.
- **Cast Bar:** Compact optional cast/channel bar under the counter using the bundled Expressway font.
- **Killing Blow Alert:** On-screen banner and optional Northshire Abbey bell on enemy player killing blows — now located under **Combat**, with retried battleground scoreboard polling, separate NPC/pet death filtering, rapid multi-kill support, and early honourable-kill pairing.
- **Enemy Immunity Tracker (`Immunity.lua`):** Optional `56 × 56` `FULLSCREEN_DIALOG` icon with reverse radial swipe and reverse countdown (`10 → 0`, tenths under `3 s`, bright green under `2 s`) tracking 17 Classic/Forever PvP buffs across 4 priority tiers (*Divine Shield*, *Divine Protection*, *Ice Block*, *Banish*, *Flask of Petrification*, *Blessing of Protection*, *Limited Invulnerability Potion*, *Grounding Totem*, *Reflectors*, *Free/Living Action Potion*, *Evasion*, *Deterrence*, *Shield Wall*, *Retaliation*), plus WoW Forever secret-safe `BIG_DEFENSIVE` + `GetAuraDuration` fallback. Movable with `Shift+Drag` or `/af unlock`, with a 6-preset cycling **Test** button.
- **Low-Health Execute Marker (`Execute.lua`):** Pulsing **Red Skull** overlay above low-HP hostile enemy nameplates (tracks multiple enemies simultaneously, event-only, 0% CPU when off) using WoW Forever's secret-safe `C_CurveUtil.CreateCurve()` + `UnitHealthPercent()` pipeline piped straight into `SetAlpha()` (readable fallback included). Independent **Players** & **NPCs** checkboxes (both unchecked = off), **HP** threshold (`5%–50%`, `5%` steps), live **Height** offset (`−60` to `+100 px`, `2 px` steps, calibrated `0` baseline, stacks above Nemesis markers), and **Test** preview.

### World
- **World Crystal (`World.lua`):** Floating marker on herbs, ore veins, chests, containers, and unfinished quest objective objects in front of you (compound-word & `QuestObjective` tooltip detection) with optional sound ping and per-object cooldown.
- **Herb & Mineral Tracking (`TrackSwap.lua`):** Optional out-of-combat auto-switcher (`2–10 s`, default `3 s`) alternating *Find Herbs* and *Find Minerals* when both are known (0% CPU when off or missing either skill). Auto-pauses in combat, casting/channeling, looting, dead, on a taxi, or while another tracking ability is active. Includes `ADDON_ACTION_BLOCKED` circuit-breaker and `/click ArsenalForeverTrackBtn` macro fallback.
- **Mount Trinket Swap (`MountSwap.lua`):** Automatically wears selected trinkets while mounted and restores your own trinkets on dismount or when targeting an enemy while mounted (safely deferred during combat, casting, channeling, or looting).

### Items
- **Fast Loot (`Loot.lua`):** Loots corpses instantly on open (hold `Shift` to bypass); listens to `LOOT_READY` only while enabled.
- **Item Lock (`ItemLock.lua`):** `Alt+Right-click` bag items to padlock them against accidental vendor sales (auto-buyback) and destruction.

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
