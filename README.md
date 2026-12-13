# Mudborne-Mudcow

**Mudcow** is a suite of quality of life mods for [Mudborne](https://store.steampowered.com/app/2355150/Mudborne/).
Each mod works on its own. **Mudcow Core** adds an in-game settings menu that the others plug into.

Using mods does not disable achievements in Mudborne.

## The mods

### Mudcow Core (`MudcowCore`)
- **Second keybinds:** the Controls menu gets a second column, so every action can have a second key or extra mouse button (3, 4, 5). Left click a slot and press a key to bind it, right click to clear it. Slots resize like the game's own buttons.
- **Ribbit and Tongue binds:** two new Controls rows. Ribbit (Space) uses the game's own rebind button; Tongue (right click by default) can be any key or mouse button 2–5, and right click stops eating once it's moved.
- **Mod settings menu:** the Modding menu is widened, and Mudcow mods with settings get a wrench button beside their tick and cross.
- **Restart note:** after you switch a mod on or off (or change a setting that needs it), the Modding menu shows an orange note to restart the game.
- **Shops:** every vendor gets icon tabs down the left (Tools, Machines, Furniture), holding the game's exact stock and prices. Core is the foundation other mods build on: once a mod turns on **Buy** or **Sell**, mode buttons appear at the bottom of that column (Craft on top, then Buy, then Sell). Until then everything is under Craft. Each item is already marked: a single bug or frog (the game's currency), or free, is Buy; anything made from materials is Craft.
- **Crafting Bench:** a placeable crafting station whose menu works like a shop in Craft mode. It starts empty; once a mod puts a recipe on it, Hopert sells it under Machines (10 logs and a small crate). Placed Crafting Benches are kept in `mods/data`, not the game's save.
- **Fix:** the vanilla *Reset Mappings* button now saves, so your binds no longer come back after a restart.
- **Fix:** in the Modding menu, mods scrolled out of the list no longer steal the mouse from the Back button and links.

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

With Mudcow Core, each tool is crafted from the vanilla tool plus logs (5 for the normal ones, 10 for the Sturdy ones), from the vendor who sells that tool and on the Crafting Bench.

Changed your mind? Turn on **Restore props + floors on next sleep** in its settings: the next time you sleep, every background prop you removed comes back as it was, along with any map floor lifted since this option was added. The toggle then switches itself off.

## Customising the shops

Each vendor is one JSON file in `MudcowCore/shops/`: `hopert`, `ribbert`, `kroaka`, `annura`, `chauna`, `dumeril`, plus `craftingbench` for the Crafting Bench (`bench`, its name in Core v1.0, still works). To change a vendor's starting stock, copy its file to `%APPDATA%\Mudborne\mods\data\mudcow_shop_<vendor>.json` (for example `mudcow_shop_hopert.json`) and edit that copy: it replaces the starting file and survives mod updates. Other mods' changes still apply on top of it.

```json
{
  "modes": ["buy", "sell"],
  "tabs": [
    { "id": "tool", "icon": "hammer1", "items": [
      { "item": "hammer1", "buy": [["critter4", 1]] },
      { "item": "hammer_prop", "craft": [["hammer1", 1], ["log", 5]] },
      { "item": "crate1", "sell": { "take": 1, "give": ["log", 3] } }
    ]}
  ]
}
```

- `modes`: optional; turns Buy and/or Sell on for this vendor (Craft is always there). The mode buttons only show when more than one mode has something in it.
- `tabs`: up to 4, each with an `icon` (any item id) and optional `name` for its tooltip.
- `buy` / `craft`: up to 3 `[item, amount]` ingredients. `count` sets how many you get (defaults to the game's). While Buy is off, `buy` items are shown under Craft.
- `sell`: hand over `take` of the item, get `give` (`[item, amount]`).
- `world`: `"awake"` or `"dream"` to show an item in one world only.
- `unlock`: a progress key that must be unlocked first (defaults to the game's own; `false` = always unlocked).
- Items the game doesn't know (for example from a mod you don't have) are skipped.

### Changing the shops from another mod

Register a function; Core runs it over the shop files (load order doesn't matter):

```lua
game.g.mudcow = game.g.mudcow or {}
game.g.mudcow.shops = game.g.mudcow.shops or {}
game.g.mudcow.shops['MyMod'] = function(shop)
  shop.add('hopert', 'tool', { item = 'my_tool', craft = { { 'log', 5 } } })  -- tab made if missing
  shop.set('hopert', 'axe1', { buy = { { 'critter2', 1 } }, sell = { take = 1, give = { 'critter2', 1 } } })
  shop.remove('hopert', 'mag')
  shop.enable('buy')             -- every vendor
  shop.enable('sell', 'hopert')  -- one vendor
end
```

Entries use the same fields as the JSON above. In `shop.set`, a field set to `false` is removed.

## Settings

| Mod | Settings |
| --- | --- |
| Persistent Nature | Insects stay off-screen, Mushrooms stay, Insect spawn radius, Max insects |
| Dream Appearance | Open picker key |
| Renovation | Spawn tools key, Hammer lifts map floors, Restore props + floors on next sleep |

Change them from the wrench button in the Modding menu (needs Mudcow Core). Values are saved in `%APPDATA%\Mudborne\mods\data`.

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
