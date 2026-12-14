# Mudcow status

Current state of the suite and what's next. Update this whenever a piece of work is finished, and leave a dated line under "Handoff notes" for the other Claude session (chat or Code tab). Last updated: 2026-12-13 (Code).

## Released (Steam Workshop)

- MudcowCore v1.0 (v1.1 in progress)
- MudcowDreamAppearance
- MudcowPersistentNature

## In the repo, not released yet

- **MudcowCore v1.1** ("Mudcow Core"; v1.0 is on the Workshop, changelog in its readme.txt). Everything below is in CLAUDE.md with the details:
  - Keyboard: second keybinds, Ribbit/Tongue/Photo Mode/Quickstack/Back/Proceed/Interact rows, auto target towards the mouse, mouse glyphs; Keybinds window (was Controls) with General / Gameplay / Inventory subtabs.
  - Settings: one tabbed Settings window (General, Gameplay, Interface, Keybinds, Gamepad, Accessibility) replacing the game's Settings and Accessibility; (?) help on every row; mod API for rows and tabs; each mod's wrench opens the same window. Core's own settings: Hopert Sells Crafting Bench, Hide Non-Workshop Mod Alert, Inventory Fill Priority, Hotbar Auto-Refill, Auto Target.
  - Menus: pause menu (Resume / Settings / Achievements / Modding / Save & Quit), menus centred at Settings' top edge, no world hover/clicks while paused, Modding-menu fixes, restart note.
  - Gamepad: automatic switching on the last press; d-pad/A/B in Core's menus, LB/RB tabs, LT/RT subtabs; Gamepad tab with every job rebindable (several per button), her glyphs; hold B cancels a bind, Start unbinds; right stick aims placement and targets by direction; lily pad stones on the d-pad.
  - Inventory: inventory-first pickups, hotbar auto refill; items with no category show "Unknown".
  - Shops: tabs, Craft/Buy/Sell modes, shop API, `shops/*.json`, Crafting Bench.
  - Art (hers): mudcow_icons.png, mudcow_glyphs.png, mudcow_ui.png, mudcow_bench.png.
- **MudcowRenovation**: prop-pickup tools, restore-on-sleep toggle, shop recipes through the shop API.

## Next: Core v1.1 release

1. [x] Built and checked in game (everything in the readme's v1.1.0 changelog), plus the code audit (2026-12-13, checked in game).
2. [ ] She uploads v1.1 to the Workshop; Claude Code then tags that commit `core-v1.1`. v1.0 has no tag (released before tagging started).
3. [ ] Renovation's first release (`renovation-v1.0`) whenever she decides.

## After that (one small update at a time)

- Renovation: "Use vanilla tools" toggle (off by default, renames vanilla tools, no shop recipes when on) and remove the F8 give-all. Confirm the rename names first.
- Core updates, each its own small release: hopping, movable UI / upward hotbar, bug release (left-click), 6-ingredient shop layout + Buy/Sell/Craft button, book registry + growing/reorderable book bar, Mudcow Handbook.
- New mods (planning only): MudcowTalents (working name), MudcowFamiliars, MudcowDeeperMud (the balancing overhaul). Details in `docs/IDEAS.md`.

## Open questions

- Renovation: confirm the names for renamed vanilla tools (proposed: Landscaper's Shovel, Renovator's Hammer, Reinforced Landscaper's Shovel, Reinforced Renovator's Hammer).
- Optional: a `C:\Mudcow` folder junction so Mudloader's file picker reaches `src/` quickly (`mklink /J C:\Mudcow "<repo>\src"`); she hasn't decided.

## Handoff notes

- 2026-12-11 (chat): Created `STATUS.md` and `docs/IDEAS.md`; moved the plans section out of `CLAUDE.md` into `docs/IDEAS.md` and added the "Two Claudes, one repo" section. Reviewed MudcowQoL: four features, ready for v1 as is.
- 2026-12-11 (Code): Core fixes a vanilla Modding-menu bug: off-screen mod cards stole hover from Back. Needs an in-game check. Game source is at `D:\Steam\steamapps\common\Mudborne\Mudborne\` (noted in CLAUDE.md).
- 2026-12-11 (Code): Confirmed presets are gone. Renamed MudcowQoL to MudcowCore (title "Mudcow Core"). Installed lupa; all tests pass.
- 2026-12-11 (Code, later): Modding menu work in Core, all checked in game by her: settings windows hide the menu underneath, Back hitbox fixed, labels wrap, orange restart note (mods ticked/unticked since boot, or `restart = true` settings; none of the current settings need it). A Restart button was tried and removed: the mod sandbox has no `love.event` (see CLAUDE.md, don't work around it). Removed dead code. Claude Code now commits and pushes itself.
- 2026-12-12 (Code): Settings button is now a wrench (docs/comments updated, sprite still `sp_mudcow_gear`). Committed her new icons and readmes. Versioning decided: tags per mod release (`core-v1.0`), no branches, no config version field (see CLAUDE.md); DreamAppearance and PersistentNature get their first tags at their next update. Checked: PersistentNature doesn't touch cultivators (vanilla clears a cultivator's spore 60 s after conditions stop matching); a "cultivator mushrooms stay" toggle is a possible idea, not wanted yet. Shop API gaps listed in IDEAS.md for when a mod needs them. Next: her in-game check of shops, bench and keybinds (item 4), then release + tags.
- 2026-12-12 (Code, later): Core got its own settings (wrench is back on Core): Hopert sells the Crafting Bench (off by default; placed benches always work), hide the yellow (!) on local mods, Hide HUD key (F1) toggling the game's photo mode (frog hides too, Esc leaves it). Tests pass; she checked all three in game.
- 2026-12-12 (Code, later): Menu centring in Core: Settings, Controls, Accessibility, Achievements and Modding share Settings' top edge and are centred on their panels (title + pause). Title screen and save slots untouched. Tests pass; she checked it in game.
- 2026-12-12 (Code, later): Pause menu in Core: Escape in game opens a title-menu copy without the logo (Resume, Settings, Achievements, Modding, Save & Quit); submenus return to it. Tests pass; she checked it in game.
- 2026-12-12 (Code, later): Inventory first (pickups and shift-clicks fill 11-30 before the hotbar; hotbar stacks with room still topped up) and hotbar auto refill (exact item, most worn tool first), both Core settings, on by default. Tests pass; she checked it in game.
- 2026-12-12 (Code, later): She checked in game: menu centring, pause menu, inventory first, auto refill, the stuck-left-click fix (mouse releases pass the settings window) and the paused-world block (no hover, tooltips or clicks while paused).
- 2026-12-12 (Code, later): Tabbed Settings in Core (General, Gameplay, Interface, Controls, Accessibility; (?) help on every row; mod API for rows and tabs). Placeholder tab icons in `mudcow_settings_tabs.png` for her to redraw. Tests pass; she checked it in game.
- 2026-12-12 (Code, later): Wrench settings now open in the Settings window (tick/cross, (?) tooltips, wrapped labels; no tabs). Core settings renamed (Hopert Sells Crafting Bench, Hide Non-Workshop Mod Alert, Photo Mode, Inventory Fill Priority [Hotbar/Inventory], Hotbar Auto-Refill) with tips; tips written for PersistentNature and Renovation settings too (she may reword). Tests pass; she checked it in game.
- 2026-12-12 (Code, later): Core's 16×16 icons merged into one sheet, `mudcow_icons.png` (rows: settings tabs, controls subtabs [placeholders], mouse, mouse hover, shop modes); the four old sheets are deleted. Next: Controls subtabs along the top (General: Books, Close Menu/s, Photo Mode; Gameplay: Movement, Ribbit, Tongue, Respawn; Inventory: Inventory, Set Target Menu, Quickstack, Snap/Transfer, Trash Slot) and the new Quickstack bind (may share Set Target Menu's key). She's still deciding the subtab slot art.
- 2026-12-12 (Code, later): Controls subtabs (General / Gameplay / Inventory along the top) and the Quickstack bind (separate from Set Target Menu, may share its key). Subtab slot art is hers now (mudcow_ui.png). Tests pass; she checked it in game.
- 2026-12-12 (Code, later): She checked in game: tabbed Settings, wrench settings window, Photo Mode in Controls, mouse icons, Controls subtabs and Quickstack, her icon/slot art (mudcow_icons.png, mudcow_ui.png).
- 2026-12-12 (Code, later): Gamepad part 1: automatic input switching on presses only (no Use Gamepad button). Tests pass; needs an in-game check with a controller. Part 2 next: d-pad / A navigation in Core's menus (pause, Settings tabs, Controls subtabs, mod settings windows).
- 2026-12-12 (Code, later): Gamepad part 2: d-pad / stick / B / A in the pause menu and Core's Settings window (tabs and mod settings). Tests pass; needs an in-game check with a controller. Known gap: on a gamepad the Controls window is the game's own gamepad page, with the Settings tab column hanging outside it.
- 2026-12-12 (Code, later): Lily pad stones picked with the d-pad by direction (arrow prompts). Tests pass; needs an in-game check. Next: rename Controls to Keybinds and add a Gamepad tab with every gamepad job rebindable separately (the agreed plan is in docs/IDEAS.md), same subtabs (General / Gameplay / Inventory).
- 2026-12-12 (Code, later): Keybinds (was Controls) + new Gamepad tab: every gamepad job rebindable on its own, several jobs per button allowed. Placeholder Gamepad tab icon in mudcow_icons.png row 1 col 6 for her to draw. Tests pass; needs an in-game check with a controller.
- 2026-12-12 (Code, later): Gamepad right stick: placement swings around the frog (1 tile, stays), targeting by direction while pushed; LT/RT nudge removed. Rebound Pause now closes the pause menu. Tests pass; needs an in-game check with a controller (she saw a possible 'two presses' with Pause/Inventory swapped: retest).
- 2026-12-12 (Code, later): She checked in game: gamepad tab + binds, glyphs, rebind mode (hold B, Start unbinds), Keybinds on gamepad, right stick placement/targeting (direction stays), held triggers act once, holding Interact repeats.
- 2026-12-13 (Code): Core audit done (`docs/AUDIT_CORE.md`, five commits): dead code out, shared helpers (`U`), less per-step work, small fixes (bench counts its recipe slots, a lost gamepad release heals), and the file regrouped into one `do ... end` block per section (layout in CLAUDE.md). No intended change in game. New `tools/check_globals.py`, run by the tests. Tests pass; she checked it all in game (2026-12-13): everything works.
- 2026-12-13 (Code): "bench" renamed to **Crafting Bench** everywhere (code names, item id `mudcow_craftingbench`, vendor `craftingbench`, `shops/craftingbench.json`, `mudcow_craftingbench.png`, setting `sell_craftingbench`, `mudcow_craftingbenches_slot<N>.json`); no carry-over from the old names (nobody had downloaded it yet, her call). Renovation now adds its recipes to `craftingbench`. Tests pass. Old Crafting Benches in her own test saves are gone (expected). She checked it in game: the Crafting Bench works.
- 2026-12-12 (Code, end of day): Fixed a crash with Snap/Transfer bound to RT (the game's held() asked isGamepadDown for a trigger; Core reads triggers as axes). STATUS summary of Core rewritten. Next: her checks in item 4, then the Core + Renovation release and tags.
- 2026-12-13 (Code): Glyph system pass 1 of 3: `GLYPH` section in Core (her new mudcow_glyphs.png rows: keycaps small / medium / large, mini d-pads). Every bind slot draws through it: Keybinds (both columns, the game's own key buttons too), Settings key rows, Gamepad tab; empty = large keycap, waiting green (dream purple), error red. Tests pass. Needs her in-game check (text position on the keycaps, slot alignment). Next: pass 2 (replace the game's glyphs everywhere, tooltip tags follow binds), pass 3 (Proceed / Back prompts on buttons; fixes the Crafting Bench on a controller). Open: moving players' Inventory from E to B (she wants to talk about it).
- 2026-12-13 (Code): Glyph pass 1 checked in game by her (keycap text was 1 px left and up: fixed). Pass 2: the game's own glyphs drawn as hers everywhere (keycaps, gamepad buttons, mini d-pads under the books, tags in tooltips / books / notifications), showing the current binds. Also fixed: Books 3 / 4 swapped in the Gamepad tab. Tests pass (new test_glyphs.lua). Needs her in-game check (tooltips, book guide texts, hotbar prompts, keyboard and gamepad). Next: pass 3 (Proceed / Back prompts).
- 2026-12-13 (Code): Glyph pass 2 checked in game by her (help list sticks fixed: L / R press). Pass 3: Proceed (E / X) and Back prompts inside buttons, which stay the same on a gamepad: vendors' and Crafting Bench's Trade, quest book Next / Claim, every Back button. Gamepad Proceed job replaces Claim Quest + Shop Trade; fixes the Crafting Bench on a controller (audit 2, bug 1). Inventory's default is B with Core (Reset Mappings). Tests pass. Needs her in-game check (prompts' look, Trade / Claim on keyboard and controller, the Crafting Bench with a controller). Still to talk about: moving players' Inventory off E.
- 2026-12-13 (Code): Buttons are one system now (her idea): one 9-slice base (the game's sp_button until she draws hers) in three colours, styles as colours (slate / teal / green-purple / red invalid), prompts centred with the label, prompt buttons 19 tall. Used by Trade, quest Next / Claim, all Back buttons, Reset Mappings, the pause menu. Tests pass. Needs her in-game check, and her base art (see chat: size / colours / spot in mudcow_ui.png).
- 2026-12-13 (Code): Buttons checked in game by her (all 19 tall, centred). Back is its own action (keyboard bind, default Escape, Keybinds General row; gamepad B fixed), apart from Close Menu/s. Any key may be bound to several actions (Core's binds and the game's column); menu actions first (Back, Proceed, Close Menu/s with a game window open). Tests pass. Needs her in-game check (Back rebound, shared keys).
- 2026-12-13 (Code): Back and shared keys checked in game by her. Interact key (Keybinds Gameplay row, default E, second slot): a left click on the target, like the gamepad's A (held repeats). Auto Target (setting on by default; Gameplay tab and Core's wrench, the registry's new `wrench = true`): keyboard mode, mouse over nothing → the nearest thing from the frog towards the mouse (the right stick's rules), highlighted; only Interact acts on it (clicks still see only the hover). Tests pass. Needs her in-game check.
