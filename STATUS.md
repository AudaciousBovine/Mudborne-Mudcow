# Mudcow status

Current state of the suite and what's next. Update this whenever a piece of work is finished, and leave a dated line under "Handoff notes" for the other Claude session (chat or Code tab). Last updated: 2026-12-11, evening (chat).

## Released (Steam Workshop)

- MudcowDreamAppearance
- MudcowPersistentNature

## In the repo, not released yet

- **MudcowQoL** (becoming **MudcowCore**): second keybinds, mod settings registry, shop foundation (tabs, Craft/Buy/Sell modes, shop API, `shops/*.json`), Crafting Bench. Reviewed 2026-12-11: this is already the right size for Core v1, nothing to trim.
- **MudcowRenovation**: prop-pickup tools, restore-on-sleep toggle, shop recipes through the shop API.

## Next: Core v1 release

1. [x] Presets cleanup in code: mod.lua reads `shops/`, `tools/gen_shops.py` exists.
2. [ ] Confirm the old `src/MudcowQoL/presets/` folder and `tools/gen_shop_presets.py` are deleted (she deleted them by hand on 2026-12-11; commit the removal if not done).
3. [ ] Rename MudcowQoL to **MudcowCore**: folder/mod id, `config.json` title, README, tests, `tools/install*`. QoL isn't on the Workshop yet, so no player settings to migrate.
4. [ ] Run the tests (`python3 tests/run_tests.py`) and test in game.
5. [ ] Release Core v1 on the Workshop alongside Renovation.

## After that (one small update at a time)

- Renovation: "Use vanilla tools" toggle (off by default, renames vanilla tools, no shop recipes when on) and remove the F8 give-all. Confirm the rename names first.
- Core updates, each its own small release: hopping, movable UI / upward hotbar, inventory-first pickups, hotbar auto-refill (exact item only), bug release (left-click), 6-ingredient shop layout + Buy/Sell/Craft button, book registry + growing/reorderable book bar, Mudcow Handbook.
- New mods (planning only): MudcowTalents (working name), MudcowFamiliars, MudcowDeeperMud (the balancing overhaul). Details in `docs/IDEAS.md`.

## Open questions

- Renovation: confirm the names for renamed vanilla tools (proposed: Landscaper's Shovel, Renovator's Hammer, Reinforced Landscaper's Shovel, Reinforced Renovator's Hammer).
- Optional: a `C:\Mudcow` folder junction so Mudloader's file picker reaches `src/` quickly (`mklink /J C:\Mudcow "<repo>\src"`); she hasn't decided.

## Handoff notes

- 2026-12-11 (chat): Created `STATUS.md` and `docs/IDEAS.md`; moved the plans section out of `CLAUDE.md` into `docs/IDEAS.md` and added the "Two Claudes, one repo" section. Reviewed MudcowQoL: four features, ready for v1 as is.
