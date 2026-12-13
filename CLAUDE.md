# Mudcow mods for Mudborne: project notes for Claude

Read this first in any new session about these mods. It covers what exists, what we learned about the game and how Evelyna likes to work.

**Also read `STATUS.md`** (current state and next steps) at the start of every session. Design ideas and plans live in `docs/IDEAS.md`.

## Working with Evelyna

- Address her as **Mistress**. Keep replies short and easy to read; no walls of text.
- **"Before you do anything, talk to me about it."** Propose a design and ask, then build once she says yes or gives explicit specs. Asking one to three numbered questions works well, and she answers them by number.
- Claude Code commits and pushes after each change (her standing instruction since 2026-12-11). The chat Claude has no shell, so it still gives her the commands:
  `git add -A` / `git commit -m "..."` / `git push`
- **Versioning (decided 2026-12-12):** everything stays on `main`, no release branches. When she uploads a mod to the Workshop, Claude Code tags that commit and pushes the tag: `<mod>-v<version>` with the mod lowercased and without "Mudcow" (`core-v1.0`, `renovation-v1.0`, `dreamappearance-v1.1`, `persistentnature-v1.0`). Versions and changelogs live in each mod's `readme.txt` (she writes them). No `version` field in config.json.
- Claude Code runs `tools\install.bat` (robocopy /MIR from repo `src\` into the game's mods folder) after every change, so she can test in game right away (her standing instruction since 2026-12-12). Run it as `cmd /c "echo.| tools\install.bat"` because it ends with `pause`.
- She edits the art herself. Never overwrite her PNGs: mudcow_icons.png, mudcow_glyphs.png, mudcow_craftingbench.png, mudcow_ui.png, prop_tools.png, dream_button.png.
- **Every picture of an input goes through `GLYPH` in Core (her system, 2026-12-13): her sheet `mudcow_glyphs.png`** (192 × 112, 16×16 cells; the cell table `GLYPH.CELLS` with each glyph's art box `GLYPH.ART`). Rows: 1 sticks L/R general (cols 1-2), tilting (3-4, Movement), pressed (5-6, stick clicks), stick hover (7), face-button hover (8), cols 9-12 of rows 1-4 = A/B/X/Y per controller type (Xbox, Switch, PlayStation, Steam Deck); rows 2/3 = RB, RT, LB, LT 32 wide (Xbox / PlayStation R1, R2, L1, L2); row 4 d-pad plain, left, down, right, up, d-pad hover (6), shoulder hover 32 wide (7-8); row 5 + (Switch start), − (Switch back), [unused], ≡ (start), overlapping squares (back), hover (6), ◀ ▶ with hovers (7-10, unused), **mini d-pads** in col 11 as four 8×8 (left, right / down, up); row 6 mouse left, right, middle, their hover (4), mouse 4 + hover, mouse 5 + hover, any + hover; **row 7 keycaps: small (col 1, 11×13) + hover, medium (cols 3-4, 27×13) + hover (cols 5-6), large (cols 7-9, 43×13) + hover (cols 10-12)**. Every hover outline is one pixel bigger all round and is drawn at the glyph's own cell origin. **A glyph's box = its art + 1 px all round**: `GLYPH.box(kind, token, small, state)` measures, `GLYPH.draw(kind, token, x, y, hover, state, small)` draws at the box's top-left, `GLYPH.slot(kind, token, rx, y, opts)` is a bind slot right-aligned to rx (kind 'key' = keyboard/mouse, 'pad' = gamepad). **Keys are her blank keycaps with the name in the game's font**, her abbreviations (`GLYPH.keyText`: ESC, SHFT, CTRL, ALT, ENTR, INS, DEL, BKSP, TAB, CAPS, PGUP, PGDN, HOME, END, UP, DOWN, LEFT, RIGHT, SPACE, F1…; left/right Shift/Ctrl/Alt the same; English in every language, like printed keycaps); size by length: 1 character small, up to 4 medium, longer large. Mouse 1-5 her glyphs, mouse 6+ the `any` glyph with the number beside it. **Bind slots:** an empty slot is the large keycap (the small one in the rows of four, Movement / Books, where long keys show their first letter and arrows the game's little arrow); **waiting** = the empty keycap in the game's waiting green (purple in the dream, as the game's own sheets), **error** = the keycap in the game's red; colours swapped onto her keycap colours by a shader (`withTint`). Used by the Keybinds window (both columns; the game's own key buttons draw through it and are right-aligned at the column's edge, x 186 / 246), the Settings key rows and the Gamepad tab. `PAD.glyph(button)` = `GLYPH.padSprite` for `game.g.gamepad_type`. **The game's own glyphs are replaced everywhere (pass 2, end of the KEYS section):** a hook on `tn.draw.sprite` draws hers for the game's `sp_key_*` / `sp_gp_*` ids (`GAME_GLYPH`): keycaps left-aligned where the game's was (texts make room: the game's sprite `width` is set each step to ours), gamepad buttons centred on the game's spot. Both show the **current bind**: the game's texts were written for its default keys, so `<sp_key_e>` means Inventory's key (`KEY_TAG`), `<sp_key_mouseright>` the Tongue, etc.; on a gamepad `game.ui.convertKeys` is wrapped so those tags become `<sp_key_mudcow_<job>>` (the job's bound button, `KEY_JOB`) before the game's own swaps; directly drawn `sp_gp_start` = Inventory job, `y` = Quick Store, `a` = Interact, `b` = Close, `back` = Pause, shoulders = hotbar jobs, d-pad = books, the minis under the books = her mini d-pads; **the gamepad help list** (top left with a menu open, drawn by the player's `gui_tl`) shows the menu jobs: A / B the fixed menu buttons, Y Menu Help (Drop One while holding), X Quick Move, the stick icons = Trash (L press) and Sort / Gather (R press); elsewhere (cauldron, Crusher) the stick icon is the turning stick. **Proceed / Back on buttons (pass 3, her practice):** a button marked `ui.mudcow_prompt = 'proceed'` or `'back'` (`KEYS.markPrompt(ui, kind)`) draws its keycap / glyph inside, **centred together with the label**; a sprite button (Trade, Next / Claim) and its hover box are **one pixel taller** (her call, so the keycap sits in its middle: its middle row drawn twice); sliced buttons (Back) keep their height (the keycap already fits); a sliced button's left decal gives way and **stays the same on a gamepad**. **Proceed** (keyboard `PROCEED_MAIN` default **E** + second bind, Keybinds General row; gamepad job `proceed` default **X**, replacing the old Claim Quest and Shop Trade jobs) presses the open window's Proceed button (`KEYS.proceed`: the quest book's, else any open menu's), only when one is there (then the press does nothing else; an invalid button isn't pressed). Core marks the vendors' and the Crafting Bench's Trade (the game's gamepad-only hiding and its "(X) TRADE" / "Ready (X)" lines are undone: those draws run as on a keyboard), the quest book's Next / Claim, and the Back buttons (prompt: Escape's key / B). **With Core, Inventory's default is B** (Reset Mappings; `props.default` of its key button); Inventory and Proceed may share a key until players' binds move (her call pending). mudcow_icons.png rows 3-4 (old mouse icons) are no longer used. **UI pieces that aren't 16×16 go in `mudcow_ui.png`** (60 × 53: wrench 2 × 21×13 at y 0; Settings tab slot `sp_mudcow_maintab` 3 × 20×20 at y 13 and Controls subtab slot `sp_mudcow_subslot` 3 × 20×20 at y 33, frames normal / hovered / selected; her art since 2026-12-12). **Core's 16×16 icons live in one sheet, `src/MudcowCore/mudcow_icons.png`** (128 × 80: 8 columns, a row per group; merged 2026-12-12 from mudcow_settings_tabs/mouse/mouse_hover/modes.png, which are gone). Rows: 1 Settings tabs (general, gameplay, interface, controls, accessibility), 2 Controls subtabs (general, gameplay, inventory; Claude's placeholders), 3 mouse buttons (left, right, middle, 4, 5, any), 4 the same hovered, 5 shop modes (craft, buy, sell). New 16×16 icon groups get a new row here, not a new file. Non-16×16 art (wrench in mudcow_ui.png, bench, icon.png) stays separate.
- She'd rather look up current technical info herself; ask her for specifics rather than guessing.

## Locations

- Repo: `E:\My Projects\Modding\Mudborne Modding\My Mods\Mudborne-Mudcow` (GitHub AudaciousBovine/MB-Mudcow). Folders: `src/` (one folder per mod), `tests/`, `tools/`, `README.md`.
- Game mods folder: `C:\Users\Evelyn\AppData\Roaming\Mudborne\mods\<Mod>\`. Mod data files: `...\mods\data\`.
- Author string in every config.json: `"Mudcow - Evelymoo"`.

### Two Claudes, one repo

Evelyna works with Claude in two places: the claude.ai chat (planning, job notes; it can read and write files in the connected `Mudborne Modding` folder but has no shell, so it can't delete files or run git/tests) and Claude Code in the desktop app's Code tab (runs on her PC with a shell). They share context through files:

- `STATUS.md`: current state, what's done, what's next. Whoever finishes a piece of work updates it, and adds a dated line under "Handoff notes" for the other.
- `docs/IDEAS.md`: design decisions and ideas from planning sessions.
- This file: stable knowledge (rules, structure, APIs, engine findings).

### Device workflow (when the desktop bridge is connected)

- Stage files before changing them, and compare against your last copy (md5 with CRs stripped) so you never overwrite her edits.
- Commit with `expectedMtimeMs` from staging.
- If the computer is offline, deliver a zip of the changed files and list anything she must delete by hand.

## The four mods

All are single-file `mod.lua` (the game blocks `loadstring`, `load` and `loadfile`, so code can't be split). Mods talk to each other through the shared table `game.g.mudcow`.

### MudcowCore ("Mudcow Core"), the hub (formerly MudcowQoL)

- **Code layout (audit, 2026-12-12; `docs/AUDIT_CORE.md`):** `U` (shared helpers at the top: `U.with` for "change, call, always put back", `U.drawPanel`, `U.drawTabSlot`, `U.subtabs`, `U.cycle`, `U.padFocus`, `U.iconSprite`, `U.eachTradeSlot`, menu centring `U.bannerOff`/`U.buttonOff`/`U.centredX`/`U.baseMenuY`, `U.LOCALE` strings, `U.loadSprites`), then one `do ... end` block per section: **PAD** (gamepad), **KEYS** (second binds, Core's own binds, the Keybinds window `CTRL`), **MODMENU** (Modding menu, settings registry, restart note, A11y/Achievements centring), **SHOP** (shops + bench), **INV**, **PAUSE**, **SET** (tabbed Settings, gamepad menu nav). Each section's locals end with its block; what other sections need goes in its table, and each has `load` / `step` (and SHOP `start` / `save`) that `M.load` / `M.step` call. **Lua's limit is 200 locals in scope at once** ("main function has more than 200 local variables"): put new code in a section's block (or a new block), never new top-level locals. Most at once now: 84.

- **Renamed from MudcowQoL on 2026-12-11** (folder, mod id, title "Mudcow Core"). Player-facing features (second keybinds, hop, ribbit hunger cost) stay in Core; no separate QoL mod.

- **Second keybinds:** a second column in Controls. Ribbit (Space, via the game's own `ui_remap`) and Tongue (`TONGUE_MAIN`, default mouse2) rows; right-click eat is blocked when Tongue is moved. **Our Keybinds layout shows in gamepad mode too** (the game's own gamepad picture is never drawn). The game's key buttons draw `input:value()`, which follows the input mode, so while the window draws Core sets `game.g.input.mode = 1` (put back after the bg=false call). On a gamepad its subtab buttons and the Settings tab column are hidden from the d-pad and drawn by `drawWideBackground` instead (`CTRL.allTabs`); LT/RT switch them, LB/RB switch Settings tabs. The panel is the standard Settings size (250 × 218). **Controls subtabs** (her layout, `CTRL` table): three icon buttons along the top (`sp_mudcow_subslot`: normal / hovered / selected; icons from mudcow_icons.png row 2; rows start at y 30). General: Books, Close Menu/s, Photo Mode. Gameplay: Movement, Ribbit, Tongue, Respawn. (General also has Proceed, after Close Menu/s.) Inventory: Inventory, Set Target Menu, Quickstack, Snap/Transfer, Trash Slot. Rows are 18 px (24 with the arrow/book icons under them). The game's own key buttons (`game.g.remaps`) are moved to their subtab row and hidden on other subtabs. **Quickstack** (`QSTACK_MAIN`/`QSTACK` in dual_binds.json; main follows Set Target Menu's key until set): the game quick-stores on TARGET with nothing hovered; `game.ui.quickStore` is blocked while the game handles a key (`CTRL.gameKey`) and Quickstack's own key does it (same rule), so the two may share a key (`SHARE` in `inUse`). The HUD button and gamepad still call it directly. **Photo Mode** (`PHOTO` slot, first column only, value = Core's `hud_key`, saved in `mudcow_settings_MudcowCore.json`; refused if the key is in use) with a (?) in the empty second-column spot. Every bind draws through `GLYPH` (keycaps and glyphs, see the glyph notes above). Fixes vanilla Reset Mappings not saving.
- **Mod settings registry:** a wrench button in the widened Modding menu (sprite still named `sp_mudcow_gear`). Mods register:
  `game.g.mudcow.settings[id] = { title, cfg, file = 'mudcow_settings_<id>.json', items = { {key,label,type='toggle'|'number'|'key'|'choice', tip=?, group=?, restart=?, tab=?} }, changed = fn }`
  - `choice` items have `options = { {value=, label=}, ... }`: one button showing the current option, a click moves to the next. `tip` is the (?) tooltip text (every row should have one).
  Toggles that share a `group` act as radio buttons. Core's own settings (`mudcow_settings_MudcowCore.json`): `sell_craftingbench` (Hopert sells the Crafting Bench, off by default), `hide_local_mark` (hides the yellow (!) the game draws on mods not from the Workshop), `hud_key` (default F1; toggles the game's own photo mode `game.g.dev_photo_mode`, same as the `/photo` dev command, which also hides the frog; Esc leaves it). The wrench opens the same window as the Settings tabs (`M.openModSettings(entry, title)`): no tab column, banner = mod title, the game's tick/cross, arrows and (?) help buttons as real UI, so the game's own tooltips work. Long labels wrap before the (?) column and the row grows; the control is centred on it. Back/Escape return to the Modding menu. Core's wrench: Hopert Sells Crafting Bench, Hide Non-Workshop Mod Alert. Inventory Fill Priority (choice Hotbar/Inventory = `inv_first` false/true) and Hotbar Auto-Refill are in the Gameplay tab (`tab = 'gameplay'`); Photo Mode (`hud_key`, `tab = 'controls'`) is a row in the Controls window. Tooltip text can hold keycaps with the game's tags, e.g. `<sp_key_escape>`.
- **Restart note:** an orange `sp_book_pingy3` "!" plus "Restart the game to apply mod changes." in `font_temperature`. In the Modding menu (my+62, between the description and the list) it shows when any mod's tick differs from the snapshot taken in M.load, or any `restart = true` setting differs from its value before its first change. The settings window shows it near the bottom for its own restart settings. Undoing the change hides it.
- **Automatic input switching** (`PAD`, her rule 2026-12-12): the last real press decides. A gamepad button switches to gamepad mode with that controller; a keyboard key or mouse button switches back. Stick/mouse movement and the wheel never switch (the game fakes wheel scrolls from the right stick). The game turns gamepad mode on while `settings.joystick` is connected, in `game.gamepad.findJoysticks` (every step); Core wraps it and, in keyboard mode, hides the controller from that check. Presses made while the game handles a gamepad button (the A button fakes a left click via `main._mousepressed`) don't count. The Use Gamepad button is hidden; Reset Mappings and Back moved up.
- **Gamepad binds** (her design, 2026-12-12; `PAD.JOBS`, `PAD.translate`): every job a gamepad button does in the game is bound on its own in `gamepad_binds.json` (only changes from the defaults), and one button may hold several jobs. A press is handed to the game as the game's own button (`vb`) of each job bound to it whose situation (`ctx`, the game's conditions from ev_gamepad.lua) applies; its release releases those. Jobs: pause (back), close (b), proceed (x, Core's: presses the window's Proceed button), books 1-4 (d-pad up / left / right / down), clear choice / eat / quick move (x), menu help / quick store / drop one (y), interact (a), ribbit / sort-gather (right-stick click), trash (left-stick click), inventory (start), hotbar left/right (shoulders), snap/transfer (the game's SHIFT action, `input.config.SHIFT[2]` set each step; Core's `input.held` patch reads a trigger there as an axis, since the game's held() calls `isGamepadDown`, which crashes on triggers), photo mode (Core, no default), **expand tooltips (default LT only)**: the game expands while LT or RT is pulled (axis read in `getTooltip`), so Core's getTooltip wrapper hands the game a joystick proxy whose trigger axes read 0 and sets `a11y.expand_tooltips` for the call while the bound button is held. Triggers are bindable (polled 'pressed' every step: handed on once per pull). Fixed: the d-pad / A / B / triggers whenever a menu, the inventory or a book is open (`PAD.menuCtx`, navigation; the New Game colours use the triggers), the sticks. Overlap caveat: handing on e.g. X runs every X branch whose game condition holds, so two X jobs whose situations overlap (eat + shop trade) can't be fully separated. Settings tab **Gamepad** (after **Keybinds**, which was "Controls"): subtabs General / Gameplay / Inventory like Keybinds, one long slot per job with the game's button icon for the controller type (`sp_gp_<button><type>`, d-pad/stick icons), Books as one row of 4; A/click waits for a gamepad button (Escape or **holding B** ≥ `PAD.HOLD_B` 0.5 s cancels; a tap of B binds B; no tab switching while waiting), **Start/Options on a highlighted slot unbinds that job** (stored as ''), right click resets that job, Reset Mappings under the panel resets all. Fixed rows (Movement, Expand Tooltips) are shown dimmed. Tab icon: mudcow_icons.png row 1, col 6 (her art).
- **Right stick in the world** (her design, 2026-12-12; `PAD.aimStick`, run after `game.gamepad.setHighlighted`): holding something placeable (placeable / floor / carpet, fishing rod, or a frog / bucket with no quick target), the placement spot is one tile (16 px) from the frog centre (x+8, y+16) in the last direction pushed (stays when let go; before any push: the facing direction); Snap/Transfer still snaps (the game's own). Otherwise the target is the nearest valid thing within the game's 64 px reach inside a ±50° cone in that direction (`aimTarget`, the game's validity rules). **The direction (`PAD.aim`, shared by placing and targeting) stays after letting go** (her call); the game's automatic pick only before the first push or when nothing is that way. Not while a menu / book / the inventory is open (the stick scrolls there, the game's own). **The game's LT/RT placement/floor nudge is gone:** `setHighlighted` runs with `PAD.noTriggers` (trigger axes read 0), and Core then sends the trigger presses itself (the game polls them inside setHighlighted), so trigger binds still work. **Holding a button:** the game re-presses a held A / X / d-pad on a timer from inside setHighlighted if `joystick:isGamepadDown(key)`; those re-presses (`PAD.RETRIGGER`) go straight to the game, and the stand-in joystick answers isGamepadDown(v) as "is a button whose press was handed on as v still down" (`PAD.heldAs`), so holding Interact keeps chopping on whatever button it's bound to. **The game's own trigger events from inside setHighlighted (`PAD.in_pick`) are dropped**: they read 0 there, and a release every step made a held trigger cycle subtabs / fire jobs every frame.
- **Lily pad stones on the d-pad** (her call, 2026-12-12; `PAD.assignStones`, `PAD.stonePress`): the game offers up to 4 stones (`game.g.stepstone_options`, set in `game.collision.setStepstones`, wrapped) and picked them with A/X/Y/B. Core gives each the d-pad direction it lies in from the pad you're on (best fit, each once), hops with `game.collision.useStepstone` on that d-pad press, draws the d-pad arrow (her glyphs `sp_mudcow_gp_dpup/dpdown/dpleft/dpright`) as the prompt (the stone's own draw runs with the options emptied so the game's A/X/Y/B prompt is skipped), and hides the options from the game during other gamepad presses. A still hops to the central pad (the game's own). On a pad the game's gamepad target (`game.gamepad.setHighlighted`, wrapped) was only ever a stone; Core runs it a second time with the stones disabled and `onpad` cleared, so nets and other items target bugs/objects again (the central pad keeps priority).
- **Gamepad in Core's menus** (`PAD.nav`, `PAD.keepHighlight`, set in the SET section): the game only moves its gamepad highlight (`game.ui.findUI(menu, dir)` from ev_gamepad) in its own menus. While the pause menu or Core's Settings window (tabs or a mod's settings) is open, Core handles the d-pad / left stick itself with the same `findUI` (the stick sends `dpup2`.. 'pressed' every step while held, so it moves once per push), B goes back (pause: resume; Settings: leave), the button bound to Pause closes the pause menu (not a hardcoded View/Back), and the game never sees those presses. A stays the game's own (it fakes a click on `game.g.highlighted_ui`). On a gamepad the highlight is kept inside the open Core menu: Resume or the first setting. **Tabs are never d-pad targets** (her rule): `findNoTabs` hides the tab / subtab buttons from `findUI`; **LB / RB cycle the main tabs** (wrapping; also from the Controls window opened from Settings, whose tab column is hidden on a gamepad), **LT / RT cycle the subtabs** (Gamepad tab). Triggers repeat 'pressed' every step, so once per pull.
- **Inventory first + auto refill** (settings `inv_first`, `auto_refill`, both on): player slot 1 is the empty hand, 2-10 hotbar, 11-30 inventory. `game.ui.addSlot` is wrapped for the player menu with a whole range (pickups use {1,30}, shift-clicks nil): a hotbar stack with room is topped up as vanilla, otherwise inventory (11-30) first, then the hotbar. Ranges {1,10}/{11,30} (the hotbar toggle) stay vanilla. Hotbar slots' `decr`/`use` are wrapped per instance (re-patched each step): when a slot empties, the exact same item moves in from 11-30, the lowest `stats.hp` for tools.
- **Tabbed Settings:** Core's own Settings window (`mudcow_settings_menu`) replaces the game's Settings and Accessibility windows: whenever either opens, Core closes it and opens its own (Accessibility goes to its tab). **One standard size for every tab and the Controls window (her rule): 250 wide (`MENU_W`; the key columns end at 247) × 218 tall (`STD_H`; was 202, grew one row for Photo Mode in Controls), only the contents change.** Banner reads "<Tab> Settings" (Controls too). The tab column is inside the panel: the panel is drawn `TABW` (26) wider to the left (slice at mx+1-TABW, width W+TABW, centred with `centredX(W+TABW)+TABW`), contents keep their x, a thin divider at mx+2. Tabs are her tab slots (`sp_mudcow_maintab`: frame 1 normal, 2 hovered, 3 selected; 20×20, 22 apart); icon at +2,+2. The title-screen tooltip also draws `game.g.tooltip.icons` (key caps) like the game. On the title screen the game draws tooltips only while its own Accessibility/Achievements window is open, so Core draws the tooltip itself (`M.drawSettingsTooltip`) while its Settings or Controls is open there. Icon tabs down the left (icons from row 1 of `mudcow_icons.png`), each with a tooltip. Tabs: General (Audio: Music/SFX/Ambience; Display: Fullscreen/Borderless/Vsync; Language flags), Gameplay (Hotbar Scroll, Book Scroll, Remove Mushroom RNG, Automatic Mechanism), Interface (Reflection Pool Hints, Expand Tooltips, Menu Focus Mode), Controls (the game's Controls window, which gets the same tab column), Accessibility (the four High Contrast options, Remove UI Lighting). Row layout (her rule): the (?) sits at the right edge (`SET_HELP_X = W - 16`), each control is right-aligned just left of it (`CTRL_R`), so controls grow leftward; the label wraps before its own row's control. Text buttons (key, choice) use the game's key-button art stretched to fit the longest option (`wideButton`). Every row has the game's (?) help button (`sp_button_helpa11y`) with a tooltip: a11y rows use `a11y<N>_name/_tooltip`, the others Core's `mudcow_tip_*` strings. Back/Escape on any tab (Controls included) leave Settings: title menu or pause menu. Rows hidden on gamepad as in vanilla (scroll rows, Menu Focus Mode).
  - **Mod API:** a settings registry item with `tab = 'general'|'gameplay'|'interface'|'accessibility'|<custom tab id>` and `tip = '...'` shows as a row in that tab (toggle, number or key) instead of under the wrench (a mod whose items all have tabs gets no wrench). New tabs: `game.g.mudcow.settings_tabs[id] = { title = 'Name', icon = sprite id or item id, order = n }` (after the built-in tabs).
  - Lives in the SET section (see **Code layout** below).
- **Pause menu:** Escape in game (`game.world.pauseGame`, wrapped) opens a copy of the title menu (`mudcow_pause_menu`: no logo, just the dimming, buttons centred vertically; Resume, Settings, Achievements, Modding, Save & Quit; label key `mudcow_menu_resume`) instead of Settings. Settings/Achievements/Modding open as on the title screen; in game their Back (click wrapped per instance) and Escape return to the pause menu, Controls/A11y still return to Settings. Escape on the pause menu resumes. Save & Quit = vanilla `game_savequit` + `saveGame`. Gamepad: unpausing from Settings still resumes straight to the game. While paused (`game_state == 'GAME'` and `game.g.paused`) the world is blocked: `game.ui.getTooltip` (runs in ev_step before mods' step, and calls `mouse:error`) is wrapped to clear the object/floor/ice highlight and set `highlighted_menu` so the cursor's world checks skip; mouse presses don't reach the game and `tn.highlighted.obj` is cleared (the engine's obj click runs after `main.mousepressed`, its UI click still works). Releases still pass.
- **Menu centring:** Settings, Controls, Accessibility, Achievements and Modding (title screen and pause) all use Settings' `rel_y` as their top and grow downward, each centred on its panel: a `sp_tooltip` slice of width W at mx+1 shows W+3 wide, so rel_x = (game_width - (W+5))/2 and the title banner and wide buttons are pinned to the exact screen x of Settings' own (Settings rel_x + 25 for the banner, + 20 for buttons; text at banner-5, width 150), because each menu's own rounding put them 1 px apart. Vanilla A11y/Achievements centred on W (2-3 px right); Core re-places them every step and nudges their banner while their draw runs. Title screen and save slots are left alone.
- **Modding menu hover fix (vanilla bug):** after each refresh, `clipModRows` trims every mod card's and button's bbox to the list window (y 77 to 77+155-1), so off-screen cards can't steal hover from Back and the links.
- Lesson from the old hand-drawn panel: never swallow mouse releases. In game, vanilla clears `game.g.mouse.props.held` only on a release.
- **Shops** (see the shop system section below).
- **Crafting Bench** (`mudcow_craftingbench`; always "Crafting Bench" in code and docs, never just "bench": any bench could be a bench, her rule 2026-12-13): a placeable object whose menu is a vendor-less shop. It isn't in the game save, because the boot preload would crash on an unknown oid. Placed ones are kept in `mods/data/mudcow_craftingbenches_slot<N>.json` (saved on M.save, restored on M.start, cleared on a fresh world via a `resetGame` wrapper). The sprite sheet has the object, the item, and a silhouette frame.

### MudcowDreamAppearance

- A **Dream Appearance** button under Commune in the bed menu opens a real game menu. The button uses Commune's texture with its colours swapped.
- The picker has parts in this order: Overalls, Skin, Underbelly, Blush, Sclera, Eyes, Dream Eyes, Mouth, Tongue. It has a hex textbox, and a tongue eat-animation preview.
- Skin is one colour, with the lit and shadow shades derived from it.
- 8 New Game presets, a Revert button (snapshot taken on open), and 8 of your own slots. Saves go only into empty slots; right click clears a slot. The F7 shortcut was removed.

### MudcowPersistentNature

- Insects don't despawn off screen, and only nearby ones count toward spawn limits.
- Mushrooms persist through world swaps, sleep and reload.

### MudcowRenovation

- Four tools that also pick up background props: Landscaper's Shovel (`shovel_prop`), Renovator's Hammer (`hammer_prop`), and the Sturdy versions (`shovel_prop2`, `hammer_prop2`).
  - Durability is 300 / 300 / 1000 / 1000.
  - Sprites are in prop_tools.png (192×16).
  - F8 gives all four (to be removed now that the tools are in shops).
- Props with `def.interact` can't be taken.
- **Restore props + floors on next sleep:** a toggle that hooks `world.setTime` and `setDreaming`, restores everything, then switches itself off.
- Registers its shop recipes through Core: each tool is the vanilla tool plus 5 logs (normal) or 10 logs (Sturdy).
  - Hopert: hammer_prop
  - Ribbert: shovel_prop
  - Kroaka: both Sturdy tools
  - The Crafting Bench: all four
- The legacy `mb_spade` now uses the prop_tools sprites; spade.png was deleted.

## The shop system (current design, decided 2026-12-11)

**Core is only the foundation; other mods make the actual changes.** There are no presets.

### Files

- `MudcowCore/shops/<vendor>.json` holds vanilla stock and prices, generated by `tools/gen_shops.py` from the game's `re_dictionary.lua` and `mo_npc.lua`.
- Vendors: hopert (npc1), ribbert (npc2), kroaka (npc3), annura (npc4), chauna (npc6), dumeril (npc7), plus `craftingbench.json`, which is empty.
- Tabs: tool (icon hammer1), machine (icon cultivator), furniture (icon crate1). At most 4 tabs and 24 slots per tab per world.
- Each item is tagged `buy` or `craft`. The rule: free, or a single ingredient that is a bug (`critter*`) or a frog (`frog*`), is Buy, because bugs and frogs are currency. Anything else is Craft.
- Entry fields: `item`, `buy`, `craft` (up to 3 `[id, n]`; planned: up to 6), `sell = {take, give=[id,n]}`, `count`, `world` ('awake' or 'dream'), and `unlock` (a progress key; false means always unlocked).
- A player's `mods/data/mudcow_shop_<vendor>.json` replaces the starting file. It may contain `"modes": ["buy","sell"]` to turn those modes on.

### Mod API

Load order doesn't matter: Core reloads when the registry count changes.

```lua
game.g.mudcow.shops['ModId'] = function(shop)
  shop.add(vendor, tab, entry[, icon])   -- the tab is created if missing
  shop.set(vendor, item, fields)        -- a field set to false is removed
  shop.remove(vendor, item)
  shop.enable('buy'|'sell'[, vendor])   -- with no vendor, applies to every vendor
end
```

### Display rules

- Until Buy is enabled, Buy items show under Craft.
- Sell is hidden until it's enabled.
- Mode buttons only show when more than one mode has items. From the bottom up they are Sell, Buy, Craft (Craft on top).
- Hopert sells the Crafting Bench (10 logs + 1 crate1, Machines tab) whenever Core's `sell_craftingbench` setting is on (off by default), even if no mod has put recipes on it (her call, 2026-12-12). Placed Crafting Benches always work.

### Planned: up to 6 recipe ingredients (decided 2026-12-11, not built)

- Shop recipes go from max 3 to max 6 ingredients (`craft` field up to 6 `[id, n]`); trade code checks and takes all of them.
- Recipe slots are laid out centred by count, in rows of up to 3 (vanilla row is at x 127/150/173, y 55; a second row would sit about 23 px lower, above the trade button at y 138):
  - 1: one slot, centred
  - 2: two slots, centred
  - 3: full row
  - 4: two rows of 2, centred
  - 5: 3 on top, 2 centred below
  - 6: two full rows of 3
- Max 6 confirmed.
- The vanilla Trade button's label changes with the active mode: **Buy**, **Sell** or **Craft** (needs the label text/locale strings for each).

### Layout constants

- `SHOP_SHIFT = 22`: the menu is widened on the left for the button column.
- Tab buttons: `(7, 18 + (i-1)*19)`.
- Mode buttons: `(7, 153 - i*19)`.
- Mode icons: `sp_mudcow_mode_craft/buy/sell` from mudcow_icons.png row 5, at x = 0, 16 and 32.

## Game and engine knowledge (LÖVE2D / Lua)

- **Mod API** (`game/modules/md_modapi.lua`):
  - **Sandbox:** mods get a cut-down `love` with only audio, data, font, graphics, image, joystick, keyboard, math, mouse, physics, sound, thread and timer. `event`, `filesystem`, `system` and `window` are removed on purpose, so mods can't quit or restart the game, open URLs or touch files (besides `mod.*`). Don't work around this. The test stubs give the full `love`, so the tests won't catch it.
  - `mod.save(data, name)` and `mod.load(name)` read and write `mods/data/<name>`. The JSON is written on one line, and these calls can't create subdirectories.
  - `mod.read(mod_id, path)` reads inside the mod folder; subpaths are fine.
  - Events: load(id), start, save, step, draw, textinput, tick, …
- **Patching:** `extend` copies class methods into `obj.scripts` when an object is created. So class methods are not on the object itself: e.g. `createButton` is `game.class.controller.createButton(game.class.controller, ...)`, not `game.g.controller:createButton`. Objects made before mods load (NPCs) must be patched per instance, and re-patched when a save reloads (Core does this every step).
- **Game source:** `D:\Steam\steamapps\common\Mudborne\Mudborne\` (`game/`, engine in `tngine/`). Read it there for vanilla behaviour.
- **UI hover picking** (`tngine/tn_core.lua`): new UI is inserted at the front of `menu.ui`. If the mouse is over a menu's bbox, the last match in that list wins; otherwise (e.g. the Modding menu, whose bbox is 0×0) the first match across open menus wins, so newer UI beats older. Only `ui.visible` and `ui.bbox` are checked; drawing ignores the bbox.
- **Items with no category crash the game's slot tooltip** (`'category_' .. def.category`). Seen with Renovation's picked-up props left in a save after Renovation was turned off (Renovation gives them a category only while it runs). Core's `getTooltip` wrapper gives such items `category = 'mudcow_unknown'` (locale "Unknown") first.
- **Tooltip cache:** `getTooltip` only rebuilds a UI tooltip when `game.g.tooltip_key` changes, and that key is `'ui_' .. type .. desc` (+ `tooltip.key` if given). Buttons of one type with the same (or empty) desc must return a unique `key`, or every one shows whichever was hovered first.
- **UI:** menus are `tn.class.menu` and UI elements are `tn.class.ui`. The hover frame is sprite_frame + 1. The engine calls `ui.scripts.click(ui, button)` for any mouse button.
- **NPC shop layout:**
  - 24 `ui_shop` slots at (8 + col×19, 78 + row×19).
  - Output at (150, 27); recipe slots at (127/150/173, 55); trade button at (126, 138).
  - Menu is 198×161 using `sp_menu3`; the draw function is mdraw1.
- **Vanilla trade quirk:** it can't remove count-0 (singular) tools, and `slot decr` does nothing at count 0. Our `takeItems` clears those slots instead.
- **Placed mobjs saved with `mobj=true`** crash the boot preload if their oid is unknown. That's why custom placeables save themselves in mods/data.
- **Sprites:** item sprite frame 2 is a white silhouette, tinted for undiscovered items.
- **9-slice:** the total size is left border + width + right border. sp_menu3's bottom 3 rows are border. A sliced `ui_button` is slice size + 5 each way, and its hover bbox covers all of it; match that for any hand-drawn button.
- **Names:** `re_locale.csv` has `<id>_name` and `_name_dream` columns. Useful ids:

  | Kind | Ids |
  |---|---|
  | Bugs | critter2 Speckled Empress, critter3 Marshfly, critter4 Pond Skater, critter5 Dreamfly, critter7 Firefly, critter8 Moon Jelly |
  | Materials | log, reeds, waterproof, flora1 Leaves, flora4 Mirror Shards, gel Memory Gel, memory Liquid Memory, acorn3 Crystal Seed (dream) |
  | Buckets | bucket1 Bucket, bucket2 Bucket Of Water, bucket3 Bucket Of Mud |
  | Machines | grinder Crusher, analyser1 Progenitor (Hopert's analyser2 uses the same name), zen11 Frog Lantern, zen12 Quantum Frog Lantern, woodlight1/2 Wooden Lamp/Lantern, qlight1/2 Quantum Lamp/Lantern |

## Tests

- Run `python3 tests/run_tests.py` (needs lupa/LuaJIT; on her PC the command is `python`). It syntax-checks every mod, checks it for stray globals (`tools/check_globals.py`: a name used as a global that the sandbox doesn't give, e.g. a typo or a local used above its declaration), then runs test.lua, test_settings.lua, test_shops.lua, test_inventory.lua and test_glyphs.lua against stubs in `tests/stubs.lua`.
- `USE_PYREAD = true` makes `mod.read` read the real files, and `PYJSON` decodes JSON in Python.
- Update the tests with every behaviour change. They don't replace an in-game check.
