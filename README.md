# Bullet Hell (arena survivor)

Godot 4.5 game. Survive waves of blobs in a forest arena, with weapons that fire on their own.

## How to play
- Move: WASD, arrows, left stick or d-pad. Dash: Space, Shift, or gamepad A / B / bumpers / right trigger.
- Menus: mouse, arrows or stick to pick, Enter or A to press. Pause: Esc, P or gamepad Start.
- Settings (title or pause menu): music and sound volume, screen shake. Saved between runs.
- Weapons and your ability fire automatically.
- Stand inside a colored circle to capture it. Blobs rush in while you capture. You get a bonus when it's done.
- Kills give money right away. Pick up blue shards for XP.
- Start: pick a hero, a race, an affinity (fire, frost, nature, storm) and a trait.
- Paths: when your stats reach a path's needs (some also need a race, affinity, trait or hero), it opens after a wave. Pick up to 3 per run. The altar shows which paths you are closest to.
- Essences: each elemental drops essence of its element (fire, water, air, earth). Elites drop 5.
- Loot: kills sometimes drop gear (elites often). Charms work at once. Weapons go to your pack (3 slots).
- After each wave: level-up picks, then a path (if one opened), then the druid's altar. At the altar:
  1. Learn element skills with essence (they cast on their own, 3 ranks). Two base skills unlock their fusion (Steam Geyser, Wildfire, ...).
  2. Imbue a weapon with an element (burn, slow, chain, crush).
  3. Equip, swap or salvage found weapons. Equipping a copy of a weapon at the same tier merges them.
  4. Open a mystery cache with money for a random piece of gear.

## Where to change things
- `scripts/data.gd`: all characters, traits, weapons, enemies, items, zones and numbers.
- `scripts/essence.gd`: essences, element skills and fusions, imbues, gear drops. Skills are data in `SKILLS` (data.gd).
- `scripts/paths.gd`: what each race, affinity and path does. Add a path: data in `PATHS` + a branch here.
- `scripts/view3d.gd`: draws the game in 3D (camera, lights, trees, blobs, effects). The rules still run in 2D underneath. Run with `-- --2d` to see the old 2D look.
- `scripts/game.gd`: waves, zones, altar, menus, effects, HUD.
- `scripts/player.gd`, `scripts/enemy.gd`, `scripts/weapon.gd`: behavior.
- `tools/make_textures.py`: makes every texture in `assets/` (`python tools/make_textures.py`).
- `tools/autoplay.gd`: test bot: `godot --path . -- --autoplay --shots=/some/dir --time=60` (add `--unlock=moonbow,phoenix` to force paths on, or `--menushots=/some/dir` to save a picture of each menu)

Enemy bullets use the [BulletUpHell](https://github.com/Dark-Peace/BulletUpHell) plugin (MIT, in `addons/`).

## How to add content
- New weapon, item, blob, race, affinity or trait: add an entry to its table in `scripts/data.gd`. Blobs need a texture (add it in `tools/make_textures.py`) and a row in `SPAWN_TABLE`.
- New path: add it to `PATHS` in `scripts/data.gd` (stat needs plus optional race / affinity / trait / hero), then code what it does in `scripts/paths.gd`.
- Test: run the bot (see above). `--unlock=` forces paths on so you can see them right away.
