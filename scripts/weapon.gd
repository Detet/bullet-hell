extends Node2D
## One weapon slot. Floats around the player, aims at the nearest enemy in
## range and fires on its own (Brotator-style). Tier 1..4, merge to level up.

var id := ""
var tier := 1
var data: Dictionary
var player: Node2D
var game: Node
var cd := 0.0
var slot := 0
var aim_dir := Vector2.RIGHT
var swing := 0.0                 # >0 while a melee swing animates
var kick := 0.0                  # recoil, pushes the gun back a little after a shot

func setup(weapon_id: String, weapon_tier: int) -> void:
	id = weapon_id
	tier = weapon_tier
	data = GameData.WEAPONS[id]

func weapon_range() -> float:
	return data.range + player.stats.range * (0.5 if data.kind == "melee" else 1.0)

func damage() -> float:
	var s: Dictionary = player.stats
	var base: float = data.damage[tier - 1] + s.get(data["class"], 0.0) * data.scale
	var pct: float = s.damage
	if player.trait_data.has("berserk") and player.hp < s.max_hp / 2.0:
		pct += player.trait_data.berserk
	return maxf(1.0, base * (1.0 + pct / 100.0) * player.class_mult(data["class"]))

func _physics_process(delta: float) -> void:
	# Slots sit in a ring around the player.
	var n: int = max(1, player.weapons.size())
	var home := Vector2(34, 0).rotated(TAU * slot / n + 0.3)
	position = position.lerp(player.global_position + home + Vector2(0, -10), 0.35)

	cd -= delta * (1.0 + player.stats.attack_speed / 100.0)
	swing = max(0.0, swing - delta * 4.0)
	kick = max(0.0, kick - delta * 8.0)
	var target = game.nearest_enemy(global_position, weapon_range())
	if target:
		aim_dir = (target.global_position - global_position).normalized()
		if cd <= 0.0:
			cd = data.cooldown[tier - 1]
			_fire(target)
	queue_redraw()

func _fire(target: Node2D) -> void:
	var dmg := damage()
	Audio.play("swing" if data.kind == "melee" else ("volley" if id == "bow" else "shoot"), 0.15, -6.0 if id == "bow" else 0.0)
	kick = 1.0
	match data.kind:
		"melee":
			swing = 1.0
			game.melee_hit(global_position, aim_dir, weapon_range(), data.arc, dmg, data, player)
		"shot":
			var count: int = data.count
			for i in count:
				var t := 0.0 if count == 1 else float(i) / (count - 1) - 0.5
				var dir := aim_dir.rotated(t * data.spread + randf_range(-0.03, 0.03))
				game.spawn_projectile(global_position, dir * data.speed, dmg, data, weapon_range())
		"lob":
			game.spawn_grenade(global_position, target.global_position, dmg, data)

func _draw() -> void:
	var c: Color = data.color
	var tc: Color = GameData.TIER_COLORS[tier - 1]
	var ang := aim_dir.angle()
	draw_circle(Vector2.ZERO, 9, Color(0, 0, 0, 0.25))
	var back := -aim_dir * kick * (0.0 if data.kind == "melee" else 6.0)
	draw_set_transform(back, ang + (sin(swing * PI) * data.get("arc", 0) * 0.8 if data.kind == "melee" else 0.0))
	match id:
		"sword":
			draw_line(Vector2(-4, 0), Vector2(22, 0), c, 4)
			draw_line(Vector2(0, -6), Vector2(0, 6), tc, 3)
		"spear":
			draw_line(Vector2(-10, 0), Vector2(26, 0), c, 3)
			draw_colored_polygon(PackedVector2Array([Vector2(26, -4), Vector2(34, 0), Vector2(26, 4)]), tc)
		"bow":
			draw_arc(Vector2(-4, 0), 12, -1.2, 1.2, 12, c, 3)
			draw_line(Vector2(0, -11), Vector2(0, 11), Color(1, 1, 1, 0.6), 1)
		"axe":
			draw_line(Vector2(-6, 0), Vector2(18, 0), Color(0.5, 0.33, 0.2), 3)
			draw_colored_polygon(PackedVector2Array([Vector2(12, -2), Vector2(22, -9), Vector2(24, 2), Vector2(14, 3)]), c)
		"crossbow":
			draw_line(Vector2(-6, 0), Vector2(16, 0), Color(0.5, 0.33, 0.2), 4)
			draw_line(Vector2(10, -10), Vector2(10, 10), c, 3)
			draw_line(Vector2(10, -10), Vector2(2, 0), Color(1, 1, 1, 0.5), 1)
			draw_line(Vector2(10, 10), Vector2(2, 0), Color(1, 1, 1, 0.5), 1)
		"frost_staff":
			draw_line(Vector2(-8, 0), Vector2(14, 0), Color(0.75, 0.85, 0.95), 3)
			draw_colored_polygon(PackedVector2Array([Vector2(14, 0), Vector2(18, -5), Vector2(22, 0), Vector2(18, 5)]), c)
		"wand":
			draw_line(Vector2(-6, 0), Vector2(14, 0), Color(0.5, 0.3, 0.2), 3)
			draw_circle(Vector2(16, 0), 4, c)
		_:
			draw_rect(Rect2(-6, -4, 22, 8), c)
			draw_rect(Rect2(-6, -4, 6, 8), tc)
	if swing > 0.0 and data.kind == "melee":
		draw_set_transform(Vector2.ZERO, ang)
		draw_arc(Vector2.ZERO, weapon_range() * 0.8, -data.arc / 2, data.arc / 2, 16, Color(1, 1, 1, swing * 0.5), 6)
