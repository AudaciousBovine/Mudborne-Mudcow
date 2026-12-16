# Mudcow design ideas and plans

Decisions and ideas from planning sessions. Stable facts live in `CLAUDE.md`; current state and next steps in `STATUS.md`.

## Plans and open items

- **Approach (decided 2026-12-11): ship small, add little by little.** Shrink Core's first release to what already exists, review what's built, and adjust; then add the bigger ideas one small update at a time instead of building everything first.
  - **Core review (evening 2026-12-11):** current QoL mod.lua (~1580 lines) holds exactly four features: (1) second keybinds (Controls menu second column, Ribbit + Tongue rows, Reset Mappings save fix), (2) mod settings registry (gear in the widened Modding menu), (3) shop foundation (tabs, Craft/Buy/Sell modes, shop API, `shops/*.json`), (4) Crafting Bench. None of the later ideas are in it yet, so v1 is already the right size.
  - **Core v1 (first cut, to confirm after reviewing the code):** the rename to MudcowCore, the settings registry, the shop foundation, the second keybinds and the Crafting Bench, released alongside Renovation.
  - **Later Core updates, one at a time:** hopping, movable UI / upward hotbar, inventory-first pickups, hotbar auto-refill, bug release, 6-ingredient shop layout + Buy/Sell/Craft button, book registry + growing/reorderable book bar, Mudcow Handbook.

- **Decided 2026-12-11:** QoL has only the shop foundation and sorting. It makes no recipe or cost changes. The price questions below are dropped.
- **Balancing overhaul mod (planned, 2026-12-11; was the parked content mod):** a separate mod that changes all crafting and gathering as a full balancing overhaul, and uses the shop API to turn on Buy and Sell and set prices. Follows the rule that everything is both craftable and buyable. Working name: **MudcowDeeperMud** ("Mudcow: Deeper Mud"), meant to read like a 2.0 subtitle for the game. She avoided Respawned/Metamorphosis because they sound like new mechanics.
  - **Deeper Mud scope (2026-12-11):** it changes everything about crafting, gathering and progression, and rewrites vanilla recipes as needed.
    - **Wood types:** split the single 'log' into a different wood per tree type. Each wood can be crushed into its own product, e.g. crushing logs from the salt tree that grows on water gives salt (vanilla trees already drop salt when chopped, e.g. tree2 drops log, acorn, salt and leaves); others could give resin or sap. Vanilla recipes that ask for plain 'log' get rewritten by Deeper Mud.
    - **Crusher takes more inputs:** beyond mushrooms → powder, e.g. mudstone → gravel/grit, flint nodules → sharp flakes for tool heads, Ribbidium ore → a powder to smelt or mix, wood types → their products. Her first draft of prices, kept for reference (Buy / Craft / Sell):

  | Item | Buy | Craft | Sell |
  |---|---|---|---|
  | Bug Net | free | 1 log, 5 reeds | no |
  | Magnifying Glass | 1 Marshfly | 1 log, 1 "Memory Crystal" (unclear which item) | no |
  | Logging Axe | 1 Speckled Empress | 5 log, 2 reeds | no |
  | Carpenter's Hammer | 1 Pond Skater | 5 log, 2 reeds | no |
  | Gardener's Shovel | 1 Speckled Empress | 5 log, 2 reeds | no |
  | Bucket ×5 | 1 Marshfly | 1 log, 1 waterproof | no |
  | Bed | 2 Pond Skater | 5 log, 10 reeds | 1 Pond Skater |
  | Small Crate | 1 Pond Skater | 2 log, 1 waterproof | 1 Pond Skater |
  | Large Crate | 1 Marshfly (cheaper than the small crate; she hasn't confirmed this) | 5 log, 2 waterproof | 1 Marshfly |
  | Composter | 2 Marshfly | 5 log, 1 bucket of mud | 1 Marshfly |
  | Cultivator ×3 | 1 Marshfly | 1 log, 1 waterproof | 1 Marshfly |
  | Crusher | 2 Speckled Empress | 5 log, 1 bucket | 1 Speckled Empress |

- **PersistentNature frogs (checked 2026-12-11): not needed.** Vanilla frogs already persist. In `cl_frog.lua`, `deactivate` only pauses the hop timer. In `md_world.lua`, the dream/awake swap destroys critters but only hides frogs (`dream_only`/`awake_only`), and frogs are saved and loaded with the world. Frogs are only removed when they land in deep water or ocean (they respawn elsewhere with the same traits via `spawnFrog`), go into a zen slot, or are used on a pressure plate, minidoor or gearbox. New wild frogs trickle in every 30s through `spawnFrogs`.
- **Presets cleanup (checked evening 2026-12-11): mostly done.** mod.lua already reads `shops/<vendor>.json`, the `shops/` folder and `tools/gen_shops.py` exist. Leftovers to delete: `src/MudcowQoL/presets/` (mudcow, mudcow_overhaul, vanilla_sorted) and `tools/gen_shop_presets.py`; check the tests don't still reference them.
- **Renovation "Use vanilla tools" toggle (decided 2026-12-11, not built yet):** off by default. When on, vanilla shovel1/2 and hammer1/2 get the prop-pickup ability, Renovation registers no shop recipes, and the vanilla tools are renamed to reflect it (names to confirm). Prop tools already owned keep working. Needs a hook so QoL rebuilds shops when it's toggled mid-game. Also: remove the F8 give-all function now that the tools are in shops.
- **Tool materials + mining idea (2026-12-11, brainstorm only):** vanilla tools have no material recipe (each is bought for one bug) and the game has no stone item. Ribbidium (metal1–5, the shipments traded to Kroaka, who also sells the Reinforced tools) is the game's only metal, which lore-wise implies a mineable ore. Idea: add stone outcroppings built on the tree code, mined with the vanilla ice pick (`icepick`, currently only for ice) repurposed as a pickaxe. To decide: which mod it lives in, what outcroppings drop (stone, rare Ribbidium ore?), and whether they regrow like trees. Spawning: she wants mushroom-style spawning. Vanilla mushrooms aren't fully random: the map places fixed `spawn` hint objects (`cl_spawn.lua`, collected in `game.g.mushspawns`), and `spawnMushrooms` randomly fills them, capped per type. For rocks, candidate spots could come from the map's `stone` tile layer (`game.g.tilesets.stone`, read per tile in md_world's tile loop), with random ones filled up to a cap.
  - **Decided spawning approach:** spawn outcroppings only at the foot of plateau cliffs. `md_collision.lua` has a local `_stone_tile_ids` list ("walls block + bottom of stairs"), with one row of IDs per region, read from the `stone` tile layer; the lower ground reads as 'stone' via `getTile(x, y, 0)`. The mod keeps its own copy of the IDs, finds walkable lower-level tiles next to a wall tile, and randomly fills them up to a cap (mushroom-style). Next step: go through the ID lists together and whitelist which wall IDs are spawnable in each region, leaving out stair bottoms.
- **Leveling + XP mod idea (2026-12-11):** another Mudcow mod with leveling and XP, with four separate skills: **Health** (XP from eating bugs), **Foraging** (gathering natural resources), **Cultivating** (gathering grown resources, and breeding), and **Engineering** (working name) for machinery and crafting (using machines and crafting at the Crafting Bench). Health covers things like movement speed and hunger rate. Talents has no trading perks. Levels themselves give no bonuses: each level up gives perk points to spend in a perk tree, where perks cost different amounts. Level only scales how much XP the next level needs. Each skill levels up separately and has its own tree (Health points go into the Health tree, and so on). 1 perk point per level. Perk choices are permanent (no respec), but every perk can eventually be unlocked, so choices only decide the order. XP keeps going after a tree is complete: each tree gets one or a few repeatable "infinite" perks to sink extra points into.
  - Name for the skills mod: leaning towards **MudcowTalents** (not locked in yet).
- **Naming rule for the suite (2026-12-11):** keep mod names simple and plain (like QoL, PersistentNature, Renovation); avoid stylized or punny names.
- **MudcowFamiliars (named 2026-12-11, idea only):** a separate mod from the skills mod. The frog equipped in the player's slot (frogs already follow the player in vanilla) boosts the player's stats, abilities or effects based on its ANURS stats (each 1–7), so you equip a frog to suit what you plan to do, like a form of equipment. Which stat affects what is still to be worked out; she'll look into it.
  - **Frog traits (checked in re_locale.csv):** seven, spelling ANOURES: Amplitude (a), Nobility (n), Odour (o), Umbrage (u), Ribbit (r), Edacity (e), Saturation (s). Each is 1–7; in code they're `frog.props.traits.a` etc.
  - **Buff rule (decided 2026-12-11):** 4 is neutral, no buff. Each trait has two different effects, one for the low side (below 4) and one for the high side (above 4). Each side has a percentage boost plus a perk, so 14 boosts and 14 perks in total. The scale:
    - 4: no effect
    - 3 or 5: small percentage boost
    - 2 or 6: medium percentage boost **plus that side's perk**
    - 1 or 7: biggest percentage boost, **no perk**
    So at the extremes it's a trade-off: max boost (1/7) or a slightly smaller boost plus the perk (2/6).
  - **Amplitude** (size and weight):
    - Low (small frog): boost = faster movement; perk at 2 = faster gathering (quicker tool swings and pickups; need to check how the game times swings).
    - High (big frog): boost = chance for a tool swing to count as two hits (trees take whole hits, 3–5); perk at 6 = an extra inventory row. Decided: the extra row is part of the player's own inventory (lore: the frog is carrying it for you), not a separate backpack-style container, so hotbar auto-refill and other inventory features use it too. When the frog is unequipped (or drops below 6 Amplitude), items in that row drop on the ground at the player (decided; vanilla spawns ground items with `game.class.item:new(x, y, item, count, stats)`). Inventory layout (checked cl_player.lua): 30 slots in rows of 10 (23 px apart): slots 1–10 = hotbar (y 6), 11–20 and 21–30 = inventory rows (y 35, 58), hidden until opened; slots are individual `game.class.slot` objects added to `player.menu.slots`. Menu is 239 px wide, 45 px tall closed. So partial rows work: the extra slots can be any count from 1 to 10 (idea: a tunable number of extra slots, e.g. 1, 2, 3… rather than a full row), and it becomes another tweakable stat. Item stacks are already capped at 999, so bigger stacks are out.
  - **Nobility** (class):
    - Low (commoner): boost = chance for one extra item when gathering; perk at 2 = chance for the whole gathering drop to be doubled.
    - High (noble): boost = chance for a shop purchase to be free (most prices are only 1–2 bugs, so a discount wouldn't do much); perk at 6 = chance to get double items from a purchase.
  - **Odour** (smell; bugs love stinky frogs):
    - High (stinky): boost = more bugs spawn around you; perk at 6 = chance to catch double bugs.
    - Low (clean): boost = mushrooms and all plants grow more readily around you; perk at 2 = chance of a double harvest from mushrooms (for now).
  - **Umbrage** (grumpiness; low = cool, high = hot):
    - High (hot frog): boost = slower hunger drain in cold areas; perk at 6 = movement speed boost in cold areas.
    - Low (cool frog): boost = slower hunger drain in hot areas; perk at 2 = movement speed boost in hot areas.
  - **Ribbit** (loudness): not designed yet. Idea: make the player's ribbit a real action that costs hunger (possibly in QoL), then loud vs quiet frogs change what it does or costs. Vanilla ribbit (checked `events/ev_key.lua`, SPACE): plays a frog sound; wild frogs within 64 px ribbit back; for the first 3 ribbits in a row, one nearby frog hops towards you (progress action 'chase'); and once the conduits progress is unlocked, 3 ribbits in quick succession (counter resets after 1 s) swap between the awake and dream worlds. Any new ribbit effect must not break the triple-ribbit world swap. Croakwork machines (`croak = true` menus) are powered by loud frogs, not by the player's ribbit.
    - Base ribbit (any frog, even at 4), decided 2026-12-11: a way to farm bugs as currency, with hunger as the price. Each ribbit has only a chance to spawn bugs: a random assortment of 1–3 that fly out around you. Bug AI (checked `classes/cl_critter.lua`): bugs never travel. Each one stays tethered to the point it spawned at (`props.ox/oy`) and, on a random timer, flips, lands, or flies to a random spot within about 16–32 px of that point, at a per-species speed. That's why they barely move. A 'fly out' effect would need its own short movement before the bug settles on a new home point.
    - Ribbit "rustle" (decided 2026-12-11): a ribbit has a chance to rustle bugs out of their spawn spots nearby. How vanilla spawning works (`game.world.spawnCritters`, md_world.lua): the candidate bug types depend on region and awake/dream world; each type spawns only on specific objects (`conditions[1]`), at a time of day (`conditions[2]`), with a random amount (`spawn`) up to a per-type cap (`spawn_max`), and only on objects currently on screen. Examples: Speckled Empress (critter2) on flowers by day, cap 5; Marshfly (critter3) on lilypads at dawn, cap 30; Pond Skater (critter4) on reed-type plants at dusk, cap 10. Decided: a ribbit ignores time of day (that's its edge over finding bugs naturally). Each ribbit spawns 0–3 bugs from nearby matching spawn objects, and the frog's Ribbit stat affects how far the ribbit reaches to find spawn spots (distance, not bug count). Open: should rustled bugs count toward the caps? Also revisit how PersistentNature counts bugs toward caps (to do later).
    - Vanilla bug caps (spawn_max), amount per spawn, time, spawn objects:

      | Bug | Cap | Per spawn | Time | Spawns on |
      |---|---|---|---|---|
      | critter1 Dracofly | 15 | 2–3 | day | reeds |
      | critter2 Speckled Empress | 5 | 1–2 | day | flower1/2 |
      | critter3 Marshfly | 30 | 3–4 | dawn | lilypads |
      | critter4 Pond Skater | 10 | 1–3 | dusk | reed-type plants |
      | critter5 Dreamfly | 10 | 2–3 | day | reeds (dream) |
      | critter6 Forgotten Wish | 5 | 1–2 | day | flower3/4 |
      | critter7 Firefly | 20 | 3–4 | night | lilypads (dream) |
      | critter8 Moon Jelly | 5 | 1–3 | dawn | jelly |
      | critter9 Pink Dasher | 15 | 2–3 | dawn | tree10 |
      | critter10 Bush Cricket | 10 | 3–5 | night | shrub2 |
      | critter11 Orchard Bee | 10 | 1–3 | day | beehive |
      | critter12 Swamp Glider | 10 | 1–3 | day | plants17 |
      | critter13 Dreamcutter Bee | 10 | 1–3 | night | beehive |
      | critter14 Radiant Skipper | 10 | 1–3 | night | flower7 |
      | critter15 Seven-spotted Lady | 15 | 1–2 | dawn | shrub3 |
      | critter16 Purple Watchman | 15 | 2–3 | night | stonelight5/6 |
      | critter17 Frosted Weevil | 15 | 2–3 | day | shrub4 |
      | critter18 Icy Gale | 15 | 2–3 | dawn | flower9/10 |
      | critter19 Dream Weaver | 5 | 2–3 | night | door7/8 |
      | critter20 Memory Tumbler | 15 | 1–2 | day | void |
      | critter21 Spotted Daydream | 5 | 2–3 | night | gateway10 |

      With PersistentNature on, the caps only count bugs near the player.
    - High (loud): boost = larger ribbit reach (finds spawn spots further away); perk at 6 = a ribbit shockwave that damages nearby trees and rocks, so you can harvest by ribbiting.
    - Low (quiet, a gentle 'song' ribbit): undecided; ideas only (longer tongue moved to high Edacity's perk): lullaby that calms nearby frogs so they follow you or are easier to catch, plants grow a little when you sing (overlaps low Odour), cheaper ribbit (less hunger), rustled bugs stay put instead of flying off, a dream-world song effect.
  - **Edacity** (appetite):
    - High (hungry frog): boost = bigger hunger bar, so you can eat more bugs and stay full longer. In vanilla (cl_player.lua) hunger is `player.props.hp`, max 600 (`max_hp`), drains by 1 about every second (alarm 9) while above 0, so a full bar lasts ~10 min, and each bug eaten adds 30 (~30 s); at 0 the player slows (speed 85 → 70). Perk at 6 = longer tongue reach (tongue graphic stretched to match).
    - Low (lazy frog): boost = slower hunger drain, as a percentage (still being worked out). Two ways: a % chance each tick that hunger doesn't drain, or a longer interval between ticks. Leaning towards the longer interval, since it's smooth and predictable. Note the maths differs slightly: a 25% skip chance makes the bar last ~1.33x, a 25% longer interval ~1.25x. Perk at 2 = when hunger is empty, keep half the normal speed bonus (vanilla 85 fed vs 70 hungry, so ~77.5 instead of 70).
  - **Saturation** (dampness; an environment trait; Mudborne has no plant watering):
    - High (wet frog): boost = faster movement while you're wet, i.e. on water tiles or while it's raining. Perk at 6 not decided.
    - Low (dry frog): boost = faster movement on dry land while it isn't raining. Perk at 2 not decided.
    - Hooks: the game tracks rain in `game.g.weather` and the ground type via `game.collision.getTile` ('water' etc.).
    - Note: speed now shows up in several places (low Amplitude, Umbrage perks, Saturation boosts); these are conditional, so they stack additively per the stacking rule.
  - **Frog homes as area buffs (idea, 2026-12-11):** a frog placed in a frog home gives an area buff based on its traits (same low/high trait effects, applied to the area around the home). Vanilla frog homes (checked `mobjs/mo_zen.lua`): `zen1`–`zen20+`, each holding up to 3 frogs in slots; placing a frog spawns a display frog carrying the slot's stats (a, n, o, u, r, e, s, variant, gen). Decided: auras use effects similar to the worn familiar effects; home auras stack with the equipped familiar; more frogs in a home with the same affinity (e.g. three high-Odour frogs) increase the aura's radius. Still being worked out: how the strength is picked when a home's frogs differ (highest vs lowest stat), and the base radius.
  - **Stacking with Talents (decided 2026-12-11):** intentional and additive. A 15% frog boost plus a 10% Talents boost = 25%. Overlap only happens where both cover the same area (e.g. Foraging + low Nobility's extra drops, Cultivating + low Odour's growth). Chance-based effects should be capped (at 100% or lower). Trading effects (free purchases) only come from frogs, since Talents has none.
- **Machine perks idea (2026-12-11, for Engineering/Talents):** Crusher (`grinder`, `mobjs/mo_grinder.lua` + `ui/ui_mech2.lua`, checked): it's manual. Each full pull of the lever takes 1 mushroom from each of the 3 input slots (so up to 3 per pull) and gives a random 1–2 powder per mushroom (`love.math.random(1, 2)`). The lever's pull speed is in `move_down`. Perk ideas: process more per slot per pull (e.g. 5 per slot instead of 1), and more powder per mushroom (raise the 1–2 range). Other machines (checked `mobjs/*.lua`): most share one pattern, a progress counter `p_start` that rises each tick (by `progamount`/`spd`) until it reaches `p_end`, then produces output. So one hook (scale the per-tick progress, or the output count) covers most machines.
      - Crusher (grinder): manual lever; 1 per slot per pull, 1–2 powder each.
      - Masher (automated crusher, croakwork): p_end 10; 1–2 powder per mushroom.
      - Composter: p_end 60; 1 compost per cycle.
      - Farmer (auto-grows/harvests renewables): p_end 60; uses the normal drop ranges, plus a 1–2 bonus in some cases.
      - Cultivator: blooms on a random 10–20 s timer (5–10 s with compost8); harvest 2–3 mushrooms (+1–2 bonus in some cases); spores 3–5.
      - Super cultivator (scultivator): 1–2 per harvest (+1–2 bonus).
      - Spawner (frogspawn from frogs): p_end 60; 2–4 frogspawn.
      - Feeder (tadpoles → frogs): p_end 10 per tadpole hp, so 30–50 s per tadpole.
      - Condenser (memory from jelly/polyps): p_end 120; 1 per cycle.
      - Filler (croakwork, fills buckets): p_end 3; 1 bucket per cycle.
      - Harvester (croakwork, harvests cultivator blooms): p_end 10.
      - Bug trap: 10% chance per check to catch a bug.
      - Croakwork machines (masher, filler, harvester) run on loud frogs; a perk could speed their cycles.
    - **Machine branches (decided 2026-12-11):** machines are grouped by type into branches inside the Talents trees: **Mechanical** and **Mixing** branches in Engineering; **Breeding** branch in Cultivating.
    - Draft sorting by Claude (not approved yet): Mechanical = crusher, masher, filler, harvester, composter, condenser; Mixing = cauldron, alchemist, spore printer, dauber; Breeding (Cultivating) = spawner, breeder, nursery, feeder, cloner, revertor; Growing (Cultivating?) = cultivator, super cultivator, farmer; Climate = heater, cooler, humidifier, dehydrator, precipitators, stagnator.
    - **Rule (decided 2026-12-11):** anything to do with machine effectiveness goes in the Engineering tree, so climate machines go in Engineering. Clarified: "machine" for Engineering means equipment that would logically have mechanical parts inside (lore-based, not the game's own 'machine' label). Breeding structures (spawner, breeder, nursery, feeder, cloner, revertor) are just structures that support breeding, so everything about them, speed and output included, goes in Cultivating's Breeding branch. Borderline ones to sort by this rule later: composter, condenser, cultivator, super cultivator, farmer, the climate machines.
- **Hunger as the core resource (decided 2026-12-11):** there's no health in Mudborne; the player's `hp` is hunger, so it acts as the stamina-like resource that mod actions (like ribbiting) spend. At 0 hunger: slower movement (vanilla) and no ribbiting (new). Decided: at 0 hunger all ribbiting is blocked, including the vanilla triple-ribbit awake/dream world swap (intentional; bugs exist in both worlds, so the player can still eat). Safety net, checked in `events/ev_tock.lua`: holding RESPAWN (R, or both gamepad triggers) for a few ticks teleports the player to their respawn point, which is the last spawning pool they used to swap worlds (set in ev_mouse.lua / cl_player.lua alarm 3), or the map default (228, 453 in tiles) if none. It's not the bed, it doesn't change world, and it doesn't restore hunger.
- **Player hop idea (2026-12-11):** a new hop action for traversal, mainly quick movement bursts and jumping up and down ledges. Costs hunger (like ribbiting). Vanilla already has a player hop: clicking a stepping stone/pad moves the player along a bezier curve (`game.g.player.props.curve`, `hopping`, in ev_mouse.lua), which a new hop could reuse. Ledges = moving between layer 0 (lower ground) and layer 1 (plateaus); a hop up/down would need to switch `player.layer` and `props.floor_map` (floor0_col / floor1_col) and check the landing tile is walkable. Lives in **MudcowCore** (formerly QoL; decided). Watch: hopping ledges could let players skip areas gated behind cliffs, so it may need limits (small drops, certain spots). Open: the sound (the frog water landing 'splish' exists; a land sound is TBD) and the animation.
- **Core UI layout idea (2026-12-11):** let players move UI pieces: hotbar to the bottom of the screen; book selection to the right of the hotbar, or the left/right edge of the screen. Hook (checked `modules/md_ui.lua`): every position is set in one function, `game.ui.updatePositions()` (called on resize): hotbar = `game.g.player.menu` at top centre (x centred on 239 px width, y 2); book selection = `game.g.player.library` at bottom centre; backpack/trash = `player.utility` just right of the hotbar; steam-deck `minimenu` on the left. Wrapping that function and re-applying our own positions should be enough. Watch: the hotbar expands downward into the full inventory when opened (nubbin up/down in cl_player.lua), so at the bottom it would need to open upward; tooltips and help text may assume the top too. Agreed approach: don't flip the whole thing; lay the rows out upward (hotbar row at the bottom, inventory rows stacked above). Icons are drawn per slot so they stay upright; only the background frame art might need flipping.
- **Item use and eating (checked ev_mouse.lua, cl_slot.lua, cl_player.lua):** vanilla has a "use" only for `pocket` items (backpacks): left-click in the world while it's the selected hotbar item, or right-click its slot in the inventory, calls `game.ui.openBindex`. Eating (`player.scripts.eat`, right-click/tongue when no menu is open) only eats live bugs in the world within 16 px in front of the frog's mouth; bugs in the inventory can't be eaten in vanilla. Decided (Core): no eating straight from the inventory. Instead, left-click in the world with a bug selected in the hotbar **releases** it as a live bug (as the bug hotel does: `game.class.critter:new(x, y, item)` in mo_bughotel.lua), and you eat it with the tongue like any wild bug. This avoids clashing with vanilla right-click (pick up half a stack).
- **Core: hotbar auto-refill (2026-12-11):** when a hotbar item runs out (a tool breaks, or a stack is used up) and the inventory has another of the same item, move it into that hotbar slot automatically (e.g. axe breaks → spare axe pops in). Hooks (checked `classes/cl_slot.lua`): a tool losing its last durability goes through slot `use` → `clear`; a stack running out goes through slot `decr`. Wrap both on the player's hotbar slots (1–10): remember the item id before, and if the slot ends up empty, pull a matching item from the inventory slots. Slots are UI objects whose methods were copied at creation, so patch the player menu's slot instances (and re-patch after a save reloads). Decided: only the exact same item id is swapped in (a basic axe is never replaced by a reinforced one).
- **Core: pickups go to inventory before hotbar (2026-12-11):** new items should fill the main inventory first, then the hotbar. Hook (checked `game.ui.addSlot` in md_ui.lua): it first tops up existing matching stacks anywhere in the menu, then fills the first empty slot starting from slot 1 (the hotbar, keys 1–0 = slots 1–10). Wrap it for the player menu so the empty-slot search runs over the inventory slots first, then the hotbar; topping up existing hotbar stacks can stay as is.
- **How backpacks work (checked mo_backpack.lua, md_ui.openBindex, re_dictionary):** five colours (Blue, Green, Brown, Grey, Black; backpack1–5), each a 20-slot (5x4) storage item. The item in your inventory holds an ID (`stats.bindex`); the first time you use it, the game creates a hidden storage object with that ID that invisibly follows the player, and using the item opens/closes its menu (centred on screen, or a pinned position). The contents live in that hidden object and are saved with the world, not inside the item. A backpack can't be shift-clicked into itself. Blue backpack recipe: 10 reeds, 5 waterproof, 10 Dracoflies.
- **Quest book as a framework (idea + code check, 2026-12-11):** she wants to reuse the quest book's category → web-of-chapters layout for (1) a Mudcow tutorial section covering all the mods and (2) the Talents perk trees.
  - How books work (checked `events/ev_load.lua`, `classes/cl_book.lua`, `resources/re_quests.lua`, `md_progress.lua`): four books, `game.g.books.book1..book4`. book1 = the quest book, loaded from re_quests.lua; book2 = frogs/mushrooms/critters encyclopedia; book3/4 others. Each book is a list of categories: `{ title/title_key, type ('quests', 'frogs', 'mushrooms', 'critters', 'notes', 'map_marker', ...), hidden, sketches = {{sprite, x, y}}, chapters = {{ index, icon, req_icon, req_code, positions = {x, y}, offset_y, connections = {other chapter indexes} }} }`. The web is just each chapter's `positions` plus `connections` lines.
  - Progress lives in `game.g.progress.quests['<category>-<chapter>']` (unlocked/read/complete), set up in md_progress.lua by looping book1. Chapter text comes from locale keys `quest<category><chapter>`, so mod pages need their own locale strings added to `game.g.locale`.
  - The book UI objects (`player.book1..4`) build their category/chapter widgets from `game.g.books` when created, so a mod must add its categories before that, or rebuild the book.
  - **Talents: one book per skill (her plan):** Health, Foraging, Cultivating and Engineering books next to the vanilla ones. Adding new books (checked cl_player.lua, ev_mouse.lua, md_ui.lua, ev_tock.lua): doable, but 4 is hardcoded in a few places, so Core needs to patch each:
    - Book objects: `player.book1..4 = game.class.book:new(0, 0, 'bookN')`, built from `game.g.books.bookN`, so define `game.g.books.book5+` and create `player.book5+` the same way.
    - Library row: `player.library` menu, 87x28 px, `sp_menu6`, with a hardcoded `for b=1,4` loop making 16 px buttons 17 px apart (`sp_button_bookN` sprites) whose click opens `player['bookN']`. Add buttons for the new books and widen the menu (about 17 px per book, so ~155 px for 8). Needs her button sprites.
    - Buttons only open if `game.progress.isDiscovered('bookN')`, and the draw reads `game.g['total_bookN']` for the 'new' ping; set/patch both for new books.
    - `cl_book` sets `scroll_max` per book id (book1–4 only); new books need a value.
    - The language refresh in md_ui.lua loops `for b=1,4`; patch it to include new books.
    - **Reorderable book row (idea, 2026-12-11):** let players drag the library's book buttons to change their order. Feasible: the buttons are plain `tn.class.ui` objects; the engine supports `ui.draggable = true` plus a `drag` script (used by the crusher lever in ui_mech2.lua). On drop, work out the new slot from x, re-place all buttons at `10 + (i-1)*17`, and save the order in mods/data. Needs click vs drag told apart (a short click still opens the book).
    - **Book items (checked):** the four books are key items (`key = true`, `singular`, category 'books'): book1 Compendium, book2 Encyclopedia, book3 Scrapbook, book4 Atlas. New games start with book1 and book2 in hotbar slots 9–10. A library button unlocks permanently once `game.progress.discoverItem('bookN')` has fired (the first time you hold the item; `isDiscovered` reads a cache in md_progress.lua). After that, the item's only use is opening the book when it's selected in the hotbar and you left-click the world (ev_mouse.lua), which the bar button already does, so the item is mostly dead weight. Decided: the book bar grows with however many books are installed, so any mod can add a book (likely via a Core registry in `game.g.mudcow`, like the shop and settings registries; the bar widens by ~17 px per book). Her idea: book items live in the book bar itself (picking one up places it in the bar instead of the inventory), and reordering the bar = moving the book items between its slots.
    - Equipping a book item and left-clicking also opens `game.g.player[equipped]` for any item starting with 'book', so book items for new books would work.
  - **Mudcow Handbook (idea, 2026-12-11):** Core ships its own book, the Mudcow Handbook, as the tutorial for the whole suite, instead of adding a category to the quest book. Each mod would register its own pages/categories in it.
  - Feasibility: a tutorial category in book1 (type 'quests') reuses almost everything. Talents fits the visual web, but buying perks with points needs a new category type (custom click/unlock and display), since quest chapters complete from `req_code` checks. Watch: some code assumes book1's order (md_ui.lua indexes `book1[q+1]`, achievements check quest '8'/'9'), so append new categories at the end.
- **Day length (checked md_globals.lua / ev_tick.lua / md_world.setLightLevel):** 1 real second = 1 game minute, so a full day is 24 real minutes. Dawn 05:00–07:00 (2 min), day 07:00–19:00 (12 min), dusk 19:00–21:00 (2 min), night 21:00–05:00 (8 min). New games start at 07:00. The clock stops while paused, and runs about 10x faster while the player is sitting. Time vars: `game.g.time` (0–1440), `game.g.tod`, `time_*_start`.
- **Moddable stats list (for Talents + Familiars, 2026-12-11):**
  - Her list: drop rate, growth rate, spawn chance, spawn interval, spawn rate, speed, hunger, hunger drain rate.
  - Confirmed in code: tool durability (dictionary `durability`, 300 basic / 1000 reinforced, used per action); hits needed to break things (`hp` range); drop amounts (min–max per drop entry); hunger gained per bug (30); hunger max (600); move speed (85 fed / 70 hungry); interaction/tool reach (`game.g.mouse.props.in_range`); ribbit cooldown (alarm 10, 0.2–0.3 s) and the triple-ribbit window (1 s); bug spawn amount, cap and movement speed per species; mushroom spawn chance (20%), bloom chance (20%) and cap (20 per type); new wild frog spawn every 30 s; shop prices.
  - Also tweakable: number of extra inventory slots (partial rows of 1–10).
  - Likely, not checked yet: machine processing times, tadpole/breeding growth time and trait inheritance (md_genetics.lua, cl_tadpole.lua), weather chance, day/night length, climate temperature/moisture used by mushrooms.
  - **Stone types (decided 2026-12-11):** no linear tiers; stones are side-grades, each good at something different, so players choose by playstyle (and region). **Mudstone** is the first stone: soft and plentiful, good for building materials or cheap low-durability tool heads (real mudstone is too crumbly for good tools). Mudstone outcrops grow **in mud** (the game already knows mud tiles, `getTile` 'mud'), and mining them has a chance to drop a **flint nodule** (realistic: chert/flint forms inside mud layers) for proper tools. **Both** spawning methods are kept: mudstone in mud, and harder stone at cliff feet. Ideas for other stones: a tougher stone (slower to gather, longer-lasting tools), a dream-only stone with odd effects (e.g. faster swings, less durability); possibly one stone per region. Ribbidium ore stays a rare find.
- **Design rule (2026-12-11):** everything should be both craftable and purchasable, so players can pick their route.
- **The Crafting Bench art** is a placeholder she may redraw. The bench's own price is a placeholder too.
- **Steam workshop descriptions** may need writing later; she asked about formatting once.

- **Shop API gaps (noted 2026-12-11, tackle when a mod actually needs them):** no new vendors (fixed list); no get/list to read stock; items must already exist in the dictionary; no on-trade hook; max 4 tabs and 24 slots per tab (extras silently hidden); max 3 ingredients (6 planned); no tab ordering; bench recipes ignore unlocks; `remove` only takes the first match while `set` changes all; errors in a mod's shop function are swallowed silently by `pcall` (cheapest fix: log them).

- **PersistentNature: cultivator mushrooms (idea, 2026-12-12, not wanted yet):** vanilla `mo_cultivator.lua` un-blooms when conditions stop matching and clears the spore 60 s later (`alarm104`), losing the species. A "Cultivator mushrooms stay" toggle could skip that clear so the same species re-blooms when conditions return; compost and harvesting stay vanilla. Check `mo_scultivator.lua` (second cultivator type) before designing.
- **Core: Gamepad keybinds (decided 2026-12-12, built 2026-12-12; see CLAUDE.md "Gamepad binds"):** rename the Settings tab "Controls" to **Keybinds** (banner "Keybinds Settings") and add a **Gamepad** tab right under it, built like Keybinds (subtabs General / Gameplay / Inventory along the top, slots showing the game's own button icons for the controller type, `sp_gp_<button><type>`). Every gamepad job is rebindable on its own, and one button may hold several jobs. Core checks each job's situation with the game's own conditions (ev_gamepad.lua) and hands the game only the jobs bound to the pressed button. Jobs (defaults = the game's buttons): Interact / click (A), Close / back (B), Eat (X), Quick-move slot / drop half (X), Claim quest (X), Shop trade (X), Quick Store (Y), Ribbit (right-stick click), Sort slot / use pocket item (right-stick click), Trash item (left-stick click), Pause (View/Back), Inventory (Start), Hotbar left / right (LB / RB), Snap/Transfer (LB held), Expand tooltips (LT / RT), Books (d-pad, in the world). Stay fixed: menu navigation (d-pad, A, B in menus), both sticks' movement. Lily pad stones are already on the d-pad (built). Needs a Gamepad tab icon (placeholder in mudcow_icons.png row 1, for her to draw).

## Code structure plan: separate systems like C# (proposed 2026-12-15, not built)

Goal: keep each system independent so it can be worked on alone, the way she does it in C#.

**Now (checked 2026-12-15):** Core's `mod.lua` is ~5,300 lines, already split into class-like tables inside the one file, each section its own `do ... end` block: `U` (shared helpers), `GLYPH` (input pictures), `ACT` (the action table), `PAD` (gamepad), `KEYS` (dispatcher, handlers, buttons / prompts; `KEYS.BUTTON`), `HOP` (Hop, Croak, Tongue), `MODMENU` (Modding menu, settings registry), `SHOP` (shops + Crafting Bench), `INV` (inventory), `PAUSE` (pause menu), `SET` (tabbed Settings). Shop JSONs and tests are already separate files.

**Proposed: source files + a build step** (like many .cs files compiling into one DLL):
- Each system gets its own file in the repo, e.g. `src/MudcowCore/modules/controls.lua`, `shops.lua`, `bench.lua`, `settings.lua`, `hop.lua`.
- A small build script stitches them, in a fixed order, into the single `mod.lua` the game loads. `tools/install.bat` runs it before copying, so the game still only ever sees one file.
- The built `mod.lua` is generated: never edit it by hand. Each section could start with a `-- ==== controls.lua ====` marker so error line numbers can be traced back to the source file.
- Tests run against the built file, as now.

**Rules for each module** (keeps them independent):
- **Private by default:** each module wraps its own state in its own table; nothing global except what it exports.
- **Small public API:** each module exposes one table (like a C# class's public methods), e.g. `CTRL.isDown(action)`. Other modules use only that.
- **Events, not direct calls:** modules talk through a small Core event bus (`on('hop', fn)` / `emit('hop', ...)`) instead of reaching into each other. E.g. the hunger cost listens for `hop` and `ribbit` rather than Hop knowing about hunger. Later mods (Talents, Familiars) hook the same events.
- **One owner per game hook:** only one module wraps each vanilla function (e.g. `updatePositions`, `addSlot`), and others subscribe through it, so patches don't fight.
- Cross-mod stays as now: the shared `game.g.mudcow` table is the public layer between mods.

**Decided (2026-12-15):** after Core 1.1 is uploaded; the build script is **Python** (like the other tools and tests).

**Plan (Claude's proposal):** two passes. (1) A plain split + build script, no behaviour change (the tests prove it); the build wraps each file in its own `do ... end` (keeps the 200-locals limit away) and writes a line map so game error lines trace back to the source file. (2) The event bus and single hook owners, a bit at a time. Notes: some links need an answer back (the dispatcher's "first action that acts takes the press", Hop asking whether hunger can pay), so the bus needs a "first handler that says yes wins" mode, and some links stay direct API calls. Several sections wrap the same game functions today (getTooltip, `tn.draw.sprite`, mouse), so each needs one owner that the others subscribe through.

**Open:** module order and names.

## Controls redesign (planned 2026-12-13, not built)

Her whole new control scheme, planned action by action. Nothing here is built yet. Where a default differs from today's, the new one is the default.

**Priority rule: Menu > Gameplay > Interface, except that Interface comes before Gameplay while an interface is hovered / focused** (a menu or slot under the cursor or the gamepad highlight). Menu actions always come first, and they swallow the press **only when they act** (e.g. Proceed only when the window has a Proceed button). So one key can hold a menu action and a gameplay action (Q = Menu Back in a menu, Quickstack in the world).

**Build approach (agreed 2026-12-14):** one action table (new `ACT` section: id, group, locked, defaults, hold/tap, `can()`, `run()`), one dispatcher for every key / mouse / gamepad token (sorted by the priority rule, first that acts swallows), the game's own key reading taken over (Core calls the game's functions; held checks via the `input.held` patch), slot mouse actions re-dispatched to the slot's click with the game's expected button, the gamepad on the same dispatcher (replaces `PAD.JOBS` / `translate`), Keybinds / Gamepad tabs built from the table (replaces `CTRL.ROWS`), one binds file replacing `dual_binds.json` / `gamepad_binds.json`. Steps: 1 table + binds file, 2 dispatcher + Core's actions, 3 the game's actions, 4 interface / slot actions, 5 gamepad + Swap Sticks + book bar, 6 Settings tabs from the table, 7 Hop.
- **Old saved binds are reset to the new defaults** (her call, 2026-12-14).
- **The first usable action in priority order swallows the press**; lower-priority actions on that key don't run (her call, 2026-12-14).
- **Two keyboard binds per action, one gamepad button** (her call, 2026-12-14).
- **Keybinds / Gamepad subtabs = the groups: Menu, Gameplay, Interface** (General renamed Menu, Inventory renamed Interface; her call, 2026-12-14).
- **Mouse wheel:** one bind (`wheel`) for Hotbar Left / Right; the game's Hotbar Scroll setting keeps deciding which way is which.

### Locked (never rebindable)

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Pause / Menu Close | Esc | Select/Back (View) |
| Selection Press (Menu Press, Pick Up Stack) | Left click | A |
| Movement | WASD (the game's own keys) | Left stick |
| Target Direction / scrolling | Mouse aim | Right stick |
| Hotbar slots | 1-9, 0 | none |

- **Swap Gamepad Sticks** (true/false): a setting at the top of the Gamepad settings.

### Menu

| Action | Keyboard | Gamepad |
|---|---|---|
| Menu Back | Q | B |
| Menu Proceed | E | X |
| Menu Tabs (prev / next) | unbound (bindable) | LB / RB |
| Menu Subtabs (prev / next) | unbound (bindable) | LT / RT |

- **Menu Back** closes menus but **never the pause menu** (only Pause / Menu Close or Resume do). **The inventory is a view toggle, not a menu** (her call, 2026-12-14): Menu Back leaves it open.
- **Menu Proceed** comes first in shops and on the Crafting Bench, so X there presses Trade, not Pick Up Half ("if you have a shop open you shouldn't be playing with inventory management").

### Interface (Keybinds / Gamepad subtab renamed from "Inventory")

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Set Target Menu | T | none (one menu at a time on a gamepad) |
| Hotbar left / right | Scroll wheel | LB / RB |
| Quick Move (hold) | Shift | LT |
| Quick Move All But One (hold, new) | Ctrl | RT |
| Pick Up Stack | Left click (locked) | A (locked) |
| Pick Up Half / Place One | Right click | X |
| Sort | Middle click | Y |
| Gather | unbound | unbound |
| Use Inventory Item (open backpack) | Middle click | Y |
| Trash Item | Delete | R press |
| Clear Choice | unbound | X |
| Menu Help | unbound | L press |
| Expand Tooltips (hold, own bind) | Shift | LT |

- Shared buttons split by what is hovered: Sort = empty slot, Use Item = a usable item; Pick Up Half = slot, Clear Choice = a pick. Place One = Pick Up Half while holding a stack.
- Expand Tooltips and Quick Move both act on Shift / LT (neither is a menu action), as Shift does today.
- Tabs / Subtabs only act in menus that have them, so LB / RB and LT / RT still do the hotbar and Quick Move in the inventory.

### Gameplay

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Interact / Use | E | A |
| Snap To Grid (hold; split from Transfer) | Shift | LT |
| Ribbit | R | R press |
| Tongue | F, right click | X |
| Hop (new) | Space | B |
| Quickstack (own bind; no longer follows Set Target Menu) | Q, middle click | Y |
| Inventory | B | Start |
| Respawn | Z | L press |
| Books 1-4 | G, N, J, M | d-pad (see setting) |
| Focus Book Bar (hold, new) | unbound | RT |
| Photo Mode | F1 | none |

- **Gamepad Book Navigation** (setting): **Shortcut** (d-pad opens books directly) / **Book Bar** (hold Focus Book Bar: d-pad cycles the book bar, A opens the hovered book; for when mods add more books).
- **Gamepad: move down from the inventory to the book bar** (vanilla can't); new.
- **Lily pads:** stones use the d-pad by default and come before the books.

### Hop (new action, in Core)

- **Tap** (under 0.25 s): hops the way you're moving. Standing still: hops in place, **no hunger cost**.
- **Hold** (0.25 s or more, as long as you like): aims; **hops on release** towards the mouse (keyboard) or the right stick's direction (gamepad). Released with the cursor on the frog / the stick at rest = **hop cancelled**.
- A quick jump of a set distance (to be decided; other mods can change it).
- Costs about **10 hunger** (bar 600, drains 1/s, a bug gives 30), changeable by other mods. With too little hunger it does the **minimum distance**.
- For now it stops at obstacles like walking; no ledges, no water tricks (the 2026-12-11 hop idea above is for later mods).
- **Decided 2026-12-14:** full hop 3 tiles (48 px); too hungry = 1 tile (16 px), free. Reuses the lily pad hop (its curve, crouch, pose), **no landing sound** for now. **No marker** while aiming (players get a feel for it). Allowed on land, mud, shallow water and ice; **not in deep water**, not on a lily pad (the stones' hop). Holding to aim: the frog **stops and crouches**. **No cooldown**; just no hop during a hop. A hop **stops short at deep water** like walking. Flat cost (no scaling). Mod table `game.g.mudcow.hop = { cost = 10, distance = 48, min_distance = 16, max_distance = 48, increase_rate = 32 }`: holding charges from `distance` towards `max_distance` at `increase_rate` px/s, **starting when the press counts as a hold (0.25 s)**; `max_distance` defaults to `distance` (an extended hop is a later unlocked ability, raised by mods). Built (Code, step 7).
