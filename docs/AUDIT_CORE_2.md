# Mudcow Core audit 2 (2026-12-13)

Second audit, after the first one (`docs/AUDIT_CORE.md`) and the Crafting Bench rename. State on commit `826f535`: `src/MudcowCore/mod.lua`, 3,728 lines. All tests pass, no stray globals, at most 84 of Lua's 200 locals in scope. Nothing below has been changed yet; the proposals are at the end.

## Overall

The first audit's cleanup holds up: each section is its own block, the shared helpers are used, and there's no copy-pasted logic left of any size. This audit found **one real bug** (the Crafting Bench on a controller), **one likely bug** (a hardcoded mod id), two small inconsistencies, and a handful of stale comments and leftovers from the rename and the regroup.

## Bugs

1. **(Fixed 2026-12-13 by Proceed, glyph pass 3.) The Crafting Bench can't be used with a controller.** On a gamepad its Trade button is hidden (`craftingBenchChange`: `p.trade.visible = not game.g.gamepad`, copied from the vendors), because vendors trade with X instead. But the game's X trade only works in windows whose owner is an `npc` (`ev_gamepad.lua` line 280: `inst.oid:find('npc')`), and Core's Shop Trade job copies that rule. The Crafting Bench (`mudcow_craftingbench`) is neither, so on a controller there's no way to craft on it.
   *Fix:* Core's Shop Trade job also covers the Crafting Bench, and clicks its Trade itself (the game won't).

2. **Likely: the Photo Mode (?) in the Keybinds window looks Core up by the name `MudcowCore`** (`SET.step`: `MODMENU.registry().MudcowCore`). Core registers itself under its folder id, which is `MudcowCore` in your mods folder, but may be different for a Workshop install. Then the (?) shows a title and no text.
   *Fix:* use `U.core_entry` (Core's own entry, already kept) instead of looking it up by name.

3b. **Found later (fixed 2026-12-13): Books 3 and 4 were swapped in the Gamepad tab.** The game opens Book 3 with d-pad right and Book 4 with d-pad down (`ev_gamepad.lua` line 393; its input table says otherwise but isn't used for this). Core's jobs followed the table, so rebinding "Book 3" rebound Book 4.

## Small inconsistencies

3. **Photo Mode while paused:** the keyboard key does nothing while paused (`coreAction` checks `game.g.paused`), but the gamepad Photo Mode job toggles it anyway (it only checks `inGame()`). Make both skip it while paused.
4. **All Crafting Benches share one shop state** (`shop_state` is keyed by object id, and every Crafting Bench has the same id), so the tab, mode and selection carry over from one Crafting Bench to another. Vendors are unique, so it only shows with several Crafting Benches. Harmless; could be keyed by the object itself.

## Leftovers and stale comments

5. `CTRL` still has an `orig = nil` field from the removed vanilla layout.
6. Comments still say **Controls** where the window is now **Keybinds**: the KEYS section header ("second column in the game's Controls menu"), the SET header (also lists the tabs without Gamepad), `SET_W` ("same as Controls"), `addTabs`, `PAD.nav`.
7. The mouse-icon comment says the icons come from `mudcow_icons.png` rows 3-4; they come from `mudcow_glyphs.png` row 6.
8. `U.LOCALE`'s comment says the strings are "filled in again whenever the game loads a language"; the game keeps the same locale table, so they're filled once (the code is right, the comment isn't). `stepPause` still has a comment about the locale that belongs to code that moved.
9. In `patchTooltip` the "Unknown category" comment sits above the Expand Tooltips code instead of its own.
10. Indentation left over from the regroup: the whole SET block is indented one level (it used to be a function body); `drawSecondColumn`'s loop body and part of `SET.step` (the Photo Mode (?)) aren't indented under their `if`.
11. `KEYS.label`'s mouse cases (`'R CLICK'`, `'MOUSE4'`) are never seen any more: mouse binds always draw your glyphs.

## Small simplifications

12. `shop_data[inst.oid] or inst.oid == CRAFTING_BENCH` ("Core runs this shop") is written out 4 times in `patchShop`: one `ours(inst)`.
13. `U.copy` is a general helper but is defined inside the SHOP block; it belongs with the other `U` helpers at the top (INV uses it too).
14. `PAD_SUBTABS` repeats the ids and icons of `CTRL.TABS` (the Keybinds subtabs); the Gamepad tab could take them from there and only add its rows.
15. `aimTarget`'s list of `decor` exceptions is a long `and` chain; a set table reads better (carried over from audit 1).

## Still open from audit 1

- The gamepad event wrapper (`PAD.patch`, about 60 lines) was left as one function. It reads well enough now; splitting it is optional.

## What's in good shape

- Sections, entry points (`load` / `step`) and the shared helpers work as intended; no section reaches into another's locals.
- Per-step work is small: the heaviest is on a gamepad in the world (`aimStick`: two walks over the objects per step), which is the same as the game's own targeting.
- Tests cover every feature; the stray-globals check runs with them.

## Proposed plan

1. Fix the two bugs (1, 2), with tests.
2. Fix the inconsistencies (3, and 4 if you want it).
3. Clean up the leftovers and stale comments (5-11).
4. The small simplifications (12-15).

No change in game except for 1-4. All small; one round of tests, one in-game check (Crafting Bench with a controller, Photo Mode (?) text, Photo Mode while paused).
