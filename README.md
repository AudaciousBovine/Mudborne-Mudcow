# Mudborne-Mudcow

**Mudcow** is a suite of quality of life mods for [Mudborne](https://store.steampowered.com/app/2355150/Mudborne/).
Each mod works on its own. **Mudcow QoL** adds an in-game settings menu that the others plug into.

Using mods does not disable achievements in Mudborne.

## The mods

### Mudcow QoL (`MudcowQoL`)
- **Second keybinds:** the Controls menu gets a second column, so every action can have a second key or extra mouse button (3, 4, 5). Left click a slot and press a key to bind it, right click to clear it. Slots resize like the game's own buttons.
- **Ribbit and Tongue binds:** two new Controls rows. Ribbit (Space) uses the game's own rebind button; Tongue (right click by default) can be any key or mouse button 2–5, and right click stops eating once it's moved.
- **Mod settings menu:** the Modding menu is widened, and Mudcow mods with settings get a gear button beside their tick and cross.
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
Adds a **Prop Shovel** and **Prop Hammer** (dark wood handles). Each one does everything the normal tool does, and can also pick up the world's background props as placeable items:
- **Prop Shovel:** plant props (grass tufts, bushes, trees, reeds).
- **Prop Hammer:** everything else (crates, barrels, lamps, rocks, benches), plus the map's own flooring.

Removed props stay removed after reloading, and props you place stay where you put them. Press **F8** in game to get one of each.

Changed your mind? Turn on **Restore props + floors on next sleep** in its settings: the next time you sleep, every background prop you removed comes back as it was, along with any map floor lifted since this option was added. The toggle then switches itself off.

## Settings

| Mod | Settings |
| --- | --- |
| Persistent Nature | Insects stay off-screen, Mushrooms stay, Insect spawn radius, Max insects |
| Dream Appearance | Open picker key |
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
