# Bullet Hell (arena survivor)

Godot 4.5 game. Survive waves of blobs in a forest arena, with weapons that fire on their own.

## How to play
- Move: WASD, arrows, left stick or d-pad. Dash: Space, Shift, or gamepad A / B / bumpers / right trigger.
- Menus: mouse, arrows or stick to pick, Enter or A to press.
- Weapons and your ability fire automatically.
- Stand inside a colored circle to capture it. Blobs rush in while you capture. You get a bonus when it's done.
- Kills give money right away. Pick up blue shards for XP.
- After each wave: level-up picks, then the shop. Buying a second copy of a weapon at the same tier merges them into the next tier.

## Where to change things
- `scripts/data.gd`: all characters, traits, weapons, enemies, items, zones and numbers.
- `scripts/game.gd`: waves, zones, shop, menus, effects, HUD.
- `scripts/player.gd`, `scripts/enemy.gd`, `scripts/weapon.gd`: behavior.
- `tools/make_textures.py`: makes every texture in `assets/` (`python tools/make_textures.py`).
- `tools/autoplay.gd`: test bot: `godot --path . -- --autoplay --shots=/some/dir --time=60`

Enemy bullets use the [BulletUpHell](https://github.com/Dark-Peace/BulletUpHell) plugin (MIT, in `addons/`).
