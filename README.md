# Mudborne-Mudcow

**Mudcow** is a suite of quality of life mods for [Mudborne](https://store.steampowered.com/app/2355150/Mudborne/).
Each mod works on its own. **Mudcow QoL** adds an in-game settings menu that the others plug into.

Using mods does not disable achievements in Mudborne.

## The mods

### Mudcow QoL (`MudcowQoL`)
- **Second keybinds:** the Controls menu gets a second column, so every action can have a second key or extra mouse button (3, 4, 5). Left click a slot and press a key to bind it, right click to clear it. Slots resize like the game's own buttons.
- **Ribbit and Tongue binds:** two new Controls rows. Ribbit (Space) uses the game's own rebind button; Tongue (right click by default) can be any key or mouse button 2–5, and right click stops eating once it's moved.
- **Mod settings menu:** the Modding menu is widened, and Mudcow mods with settings get a gear button beside their tick and cross.
- **Shops:** every vendor gets icon tabs down the left (Tools, Machines, Furniture) and, where a preset adds them, Buy / Craft / Sell mode buttons at the bottom of that column. Pick a preset in QoL's settings:
  - **Vanilla Sorted:** the game's exact stock and prices, sorted into tabs. Anything paid for with a single bug or frog (the game's currency) is under **Buy**; anything made from materials is under **Craft**.
  - **Mudcow:** adds Craft (for example the Renovation tools from a vanilla tool plus logs) and, later, Sell.
  - **Mudcow Overhaul:** Mudcow with reworked vanilla prices.
- **Crafting Bench:** a placeable bench whose menu works like a shop in Craft mode, stocked from `bench.json` (customise it as `mudcow_shop_bench.json`). With the Mudcow presets, Hopert sells it under Machines. Placed benches are kept in `mods/data`, not the game's save.
- **Fix:** the vanilla *Reset Mappings* button now saves, so your binds no longer come back after a restart.

### Mudcow Dream Appearance (`MudcowDreamAppearance`)
Open any bed and press **Dream Appearance** (under Commune) for a full colour picker:
- **Skin:** pick one colour and the light and shadow shades are worked out from it.
- **Eyes** and **Dream eyes:** picked separately for the awake and dream worlds.
- **Blush:** the cheek colour.

### Mudcow Persistent Nature (`MudcowPersistentNature`)
- Insects no longer vanish when they go off screen. Only nearby insects count towards spawn limits, so new ones keep appearing.
- Natural mushrooms no longer despawn when conditions change, and they survive dream/awake swaps, sleeping, and save + reload.

### Mudcow Renovation (`MudcowRenovation`)
Adds the **Landscaper's Shovel** and **Renovator's Hammer**, plus **Sturdy** versions of each (dark wood handles; durability 300 and 1000, like the vanilla tools). Each one does everything the normal tool does, and can also pick up the world's background props as placeable items:
- **Shovels:** plant props (grass tufts, bushes, trees, reeds).
- **Hammers:** everything else (crates, barrels, lamps, rocks, benches), plus the map's own flooring.

Props you're meant to click (the fishing rod pickup, the manalyser pickup, the post-credits survivors) can't be taken.

Removed props stay removed after reloading, and props you place stay where you put them. Press **F8** in game to get all four.

Changed your mind? Turn on **Restore props + floors on next sleep** in its settings: the next time you sleep, every background prop you removed comes back as it was, along with any map floor lifted since this option was added. The toggle then switches itself off.

## Customising the shops

Each vendor is one JSON file: `hopert`, `ribbert`, `kroaka`, `annura`, `chauna`, `dumeril`, plus `bench` for the Crafting Bench. The presets live in `MudcowQoL/presets/<preset>/`. To change a vendor, copy its file to `%APPDATA%\Mudborne\mods\data\mudcow_shop_<vendor>.json` (for example `mudcow_shop_hopert.json`) and edit that copy: it replaces the preset for that vendor, whichever preset is picked, and survives mod updates.

```json
{
  "modes": ["buy", "craft", "sell"],
  "tabs": [
    { "id": "tool", "icon": "hammer1", "items": [
      { "item": "hammer1", "buy": [["critter4", 1]] },
      { "item": "hammer_prop", "craft": [["hammer1", 1], ["log", 5]] },
      { "item": "crate1", "sell": { "take": 1, "give": ["log", 3] } }
    ]}
  ]
}
```

- `modes`: which of Buy / Craft / Sell this vendor offers (the mode buttons only show when there's more than one).
- `tabs`: up to 4, each with an `icon` (any item id) and optional `name` for its tooltip.
- `buy` / `craft`: up to 3 `[item, amount]` ingredients. `count` sets how many you get (defaults to the game's).
- `sell`: hand over `take` of the item, get `give` (`[item, amount]`).
- `world`: `"awake"` or `"dream"` to show an item in one world only.
- `unlock`: a progress key that must be unlocked first (defaults to the game's own; `false` = always unlocked).
- Items the game doesn't know (for example from a mod you don't have) are skipped.

## Settings

| Mod | Settings |
| --- | --- |
| Persistent Nature | Insects stay off-screen, Mushrooms stay, Insect spawn radius, Max insects |
| Dream Appearance | Open picker key |
| Quality Of Life | Shop preset (Vanilla Sorted / Mudcow / Mudcow Overhaul) |
| Renovation | Spawn tools key, Hammer lifts map floors, Restore props + floors on next sleep |

Change them from the gear button in the Modding menu (needs Mudcow QoL). Values are saved in `%APPDATA%\Mudborne\mods\data`.

## Installing

1. Run `tools\install.bat`. It copies everything in `src\` to `%APPDATA%\Mudborne\mods`.
2. Start Mudborne, open **Modding**, and tick the Mudcow mods.

## Development

- Mudborne is a [LÖVE](https://love2d.org/) game, so the mods are plain Lua. The game's source ships readable in its install folder.
- All mods share one global environment in game, so each mod keeps everything `local`. Mods talk to each other through `game.g.mudcow`.
- Each mod's folder name is its ID. Renaming a folder makes the game treat it as a new mod.

### Tests
`tests/` runs the mods against a fake Mudborne environment using LuaJIT (the same Lua the game uses):

```
pip install lupa
python tests/run_tests.py
```

These tests catch errors and logic bugs, but they don't replace checking things in the real game.
