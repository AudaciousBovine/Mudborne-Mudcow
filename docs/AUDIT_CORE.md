# Mudcow Core audit (2026-12-12)

State on commit `ceecc31`: `src/MudcowCore/mod.lua`, 3,706 lines, one file. All tests pass.

## Outcome (2026-12-13)

She approved all five steps; each is its own commit ("Core audit 1" to "Core audit 5"). Tests pass after each.

- Done: dead code, shared helpers 1-12, per-step caching, the small fixes, and the section blocks. The Photo Mode key now saves through `MODMENU.setValue` like every other setting.
- `menuCtx` is remembered only while one press is handled, not for a whole frame (a press can open a menu, so a per-frame answer could go stale).
- Lines: 3,706 → 3,726. Removing the duplicates saved about 100 lines, but section headers, the entry points and fuller comments took them back; the estimate of 250-400 fewer lines was wrong. What changed is structure: no copy-pasted patterns, and at most 84 of Lua's 200 locals in scope (was 168 at the top level).
- New: `tools/check_globals.py` (run by the tests) catches names used as globals by mistake; it caught two during the regroup.
- Still open: the gamepad event wrapper (step 5's "split into named steps") was left as it is; it's readable now that the save-and-restore code is gone.

The audit as written before the work follows.

## Overall

The code works and its comments are good, but it grew one feature at a time, and it shows:

- **Similar jobs are done by hand in several places.** The same handful of patterns (wrap a function and put state back afterwards, draw a tab slot with an icon, cycle through tabs, focus a button on a gamepad) is written out each time.
- **Leftovers from older designs.** The Controls window used to switch between a "wide" and a "vanilla" layout; `keyboardMode()` now always returns true, so the vanilla branches never run.
- **The 200-locals limit is close:** 168 top-level locals (the Settings tabs are already inside a function to dodge it). Every new feature makes this worse.
- **Some work is redone every frame** that only needs doing when something changes. It's small, but it's free to fix.

No crashes or wrong behaviour found. There's one small edge case (see "Possible bugs").

## Feature by feature

| Feature | Where | How it works | Notes |
|---|---|---|---|
| Input switching (PAD) | 66-88, 457-471 | Last real press decides; wraps `findJoysticks` and hides the controller in keyboard mode | Clean |
| Lily pad stones | 89-158, 449-455 | Assigns each stone a d-pad direction by best fit; wraps each stone's draw to swap the prompt | Fine; the draw wrap repeats the save/pcall/restore pattern |
| Gamepad jobs + translate | 160-402 | `PAD.JOBS` table; a press is handed on as each bound job's game button whose `ctx` applies | Good design. `menuCtx()` walks every object and runs several times per press and every frame (aimStick) |
| Right stick aim | 262-324 | Sets the mouse spot (placing) or `highlighted_obj` (cone search) | `decor` exceptions are a long `and` chain; a set table reads better |
| setHighlighted / gamepad event wraps | 404-537 | Hides triggers, drops fake trigger events, re-press passthrough, stone hiding, bind waiting | The busiest function in the file (~130 lines, 6 jobs). Works, hard to follow |
| Photo mode | 551-564 | Toggles the game's `dev_photo_mode` and closes/opens HUD menus | Toggled from 3 places (key, mouse, pad) with the same line |
| Menu centring helpers | 566-594 | `centredX`, `bannerOff`, `buttonOff` | Clean, shared well |
| Second keybinds | 600-857 | `binds` table; `input.held` patched; key/mouse events forward a second bind as the main key | Key and mouse handlers each check Photo / Quickstack / Tongue separately. The key forwarding has an inner loop that recomputes "is this anyone's main key" for every action |
| Keybinds window (CTRL) | 859-1310 | Moves the game's own remap buttons per subtab, draws the second column itself | `MENU_SLOTS` still carries old x/y numbers (only the size and column are used now). `EXTRA_H`, `menu_layout` and the "vanilla" branches are dead |
| Mod settings registry + restart note | 1312-1409 | Registry in `game.g.mudcow.settings`; `setValue` handles groups, save, `changed`, restart snapshot | Clean. But the Photo Mode bind saves `core_cfg` by hand instead of going through `setValue` |
| Modding menu (wide cards, wrench, hover clip) | 1411-1456, 2180-2286 | Redraws cards wider with quads; adds the wrench in `refresh`; trims bboxes | Fine |
| Vanilla A11y/Achievements centring | 1463-1505 | Re-places every step; shifts the banner during their draw | Fine (another save/pcall/restore copy) |
| Shops | 1508-2034 | JSON per vendor, registry API, tabs + modes, own stock/slot/trade | Solid. Mode click lays the buttons out twice. `takeItems` and `benchChange` walk the menus with the same skip rules, written twice |
| Crafting Bench | 2036-2178 | Own class, saved in mods/data | `benchChange` hardcodes `ok >= 3` (will need changing for 6 ingredients) |
| Inventory first + auto refill | 2288-2394 | Wraps `addSlot`; wraps hotbar slot `decr`/`use` per instance | Clean |
| Pause menu + world block | 2396-2593 | Own menu; Back buttons wrapped; `getTooltip` blocks the world | `getTooltip` wrapper also does Expand Tooltips and the "Unknown" category fix: three jobs in one wrapper |
| Tabbed Settings | 2595-3510 | One menu rebuilt per tab; rows by kind; mod API rows/tabs | `buildSettings` is ~200 lines with one big if/elseif per row kind. `regSignature()` runs (twice) every frame and sorts the registry each time |
| Gamepad menu nav | 3324-3452 | d-pad via the game's `findUI`, tabs hidden from it, LB/RB and LT/RT cycle | Keybinds subtab cycling is written inline, separately from `cycleSubtab` |
| Sprite setup | 3560-3613 | Sheets cut into sprites in M.load | Clean |

## Repeated patterns that could be shared

1. **"Set something, call, put it back, re-raise errors."** 11 copies (`error(res, 0)` after a pcall). One helper, e.g. `M.with(setup, restore, fn, ...)`, would cut each to a line or two and make it impossible to forget the restore.
2. **Tab slot + icon drawing.** Drawn in 5 places (Keybinds subtab buttons, gamepad Keybinds tabs and subtabs, Settings tabs, Gamepad subtabs). One `drawTabSlot(sheet, frame, icon, x, y)`.
3. **"Sprite id or item id" icon lookup.** 3 copies (`'sp_' .. id .. '_item'` fallback). One `iconSprite(id)`.
4. **Subtab buttons.** Keybinds (`CTRL.apply`) and Gamepad (`buildSettings`) build the same row of 3 subtab buttons with the same draw, click and tooltip code. `CTRL.TABS` and `PAD_SUBTABS` share ids and icons too. One `makeSubtabs(menu, tabs, get, set)`.
5. **Cycling a list with wrap.** `cycleTab`, `cycleSubtab` and the inline Keybinds subtab cycle. One `cycle(list, cur_id, step)`.
6. **Gamepad focus on open.** `if game.g.gamepad then highlighted_menu = …; highlighted_ui = … end` appears 5 times. One `padFocus(menu, ui)`.
7. **Cancel a rebind in progress.** `cancelRemaps()` exists inside Settings, but the same three lines are also written inline in `menuMouse` and the subtab click. Move it to the top level and use it everywhere.
8. **Panel drawing.** Dimming overlay + title banner + `sp_tooltip` slice is written in the Keybinds window, the Settings window and the Modding menu. One `drawPanel(menu, mx, my, w, h, title, tabw)`.
9. **Registry getters.** `registry()`, `shopRegistry()`, `tabRegistry()` are the same three lines. One `mudcow(name)`.
10. **Core key actions.** Photo / Quickstack / Tongue are checked separately in the key handler and the mouse handler. One `coreAction(token)` used by both.
11. **Ingredient counting.** `takeItems` and `benchChange` share their "which slots count" rules. One `eachIngredientSlot(fn)`.
12. **Locale defaults.** `SET_TEXT`, `SET_TIPS`, `mudcow_menu_resume` and `category_mudcow_unknown` are filled in from four places, three of them every frame. One `LOCALE` table, applied only when the locale table changes (language switch).

## Dead or stale code

- `keyboardMode()` always returns true, so these never run: the `not keyboardMode()` branch in the Keybinds draw, the "vanilla" half of `layoutControlsMenu` (`menu_layout`), the `elseif CTRL.orig` branch in `CTRL.apply`, and the `keyboardMode()` checks in `menuMouse` and the Photo (?) button.
- `EXTRA_H` (only used in a fallback that should be `STD_H`).
- `MENU_SLOTS` fields 2-3 (x, y): rows come from `CTRL.rowY` now, and x is always 134.
- `ACTIONS` labels (second field) are never read.
- `shortLabel`'s mouse branch: mouse binds always draw a glyph now.
- `entryLocked`: `inst.props.unlocks and` is checked twice.
- Header comment (lines 1-28) still describes "Hide HUD key", "Controls menu", no gamepad, pause or Settings tabs. The `MENU_W` comment says 202 tall (it's 218).
- CLAUDE.md says the stone prompts use the game's `sp_gp_dptop`…; the code uses her glyphs `sp_mudcow_gp_dp*`. CLAUDE.md also still mentions `EXTRA_H = 36`.

## Per-frame work that could be cached

- `PAD.noTriggers(real)` builds a new proxy table, metatable and closures twice a frame (setHighlighted and getTooltip). Build it once per joystick.
- `regSignature()` runs up to twice a frame; each run builds `allTabs()` twice and sorts the registry for every tab. Compute it once per frame, or only when the registries' counts change.
- `PAD.menuCtx()` walks every object; `aimStick` calls it every frame, and `translate` may call it several times per press. Cache the answer for the frame.
- Locale defaults are copied every frame (see 12 above).
- Mode click in shops calls `layoutShopButtons` twice; once after `shopStock` is enough.

None of this is likely to be noticeable in play; it's tidiness more than speed.

## Possible bugs / edge cases

- **A lost release could leave `PAD.sent[button]` set,** e.g. if a press is translated and a Core menu then opens and eats the release. The next press of that button would then be ignored once. I couldn't find a current path where Core's nav actually eats a non-direction release, so this is theoretical; worth a one-line guard (clear `PAD.sent` when a Core menu opens).
- `benchChange` requires exactly 3 valid recipe slots (`ok >= 3`): correct today, wrong once the 6-ingredient layout lands. Use `#p.recipes`.

## Structure (bigger, optional)

Split the file into clearly marked sections, each a table like `PAD` / `CTRL` already are (`SHOP`, `BENCH`, `INV`, `PAUSE`, `MODMENU`, `SET`). This frees most of the 168 top-level locals, makes each feature easy to find, and lets new features avoid the 200 limit for good. The game blocks `load`, so it stays one file; this is only about organisation.

Also worth splitting: the gamepad event wrapper (lines 473-536) into small named steps (`bindWait`, `swallowed`, `nav`, `stones`, `retrigger`, `translate`) run in order.

## Proposed plan (in safe steps, tests after each)

1. **Remove dead code** (the vanilla Keybinds layout, `EXTRA_H`, unused `MENU_SLOTS`/`ACTIONS` fields, `shortLabel` mouse branch) and fix the stale comments and CLAUDE.md notes.
2. **Shared helpers** 1-12 above.
3. **Per-frame caching** (proxy joystick, `regSignature`, `menuCtx`, locale).
4. **Small fixes:** `#p.recipes` in the bench, the `PAD.sent` guard, Photo Mode saved through `setValue`.
5. **Optional:** the section tables restructure, and splitting the gamepad event wrapper.

Expected result: roughly 250-400 fewer lines with no change in behaviour, and plenty of locals headroom.
