extends Node
## Race, affinity and path effects. game.gd calls the on_* hooks; data lives
## in GameData.RACES / AFFINITIES / PATHS. Add a path: add data + a branch here.

var game: Node
var race := ""
var affinity := ""
var owned: Array = []          # unlocked path ids
var cd := {}                   # path id -> seconds until next pulse
var bolts: Array = []          # lightning lines to draw: {a, b, t}
var trail: Array = []          # wind runner trail points: {pos, t}
var dash_hit := {}             # enemies already slammed this dash
var phoenix_used := false

func has(id: String) -> bool:
	return id in owned

## Paths whose requirements you meet now and that you don't have yet.
func ready_list() -> Array:
	if owned.size() >= GameData.MAX_PATHS:
		return []
	return GameData.PATHS.keys().filter(func(id): return not has(id) and _gate_ok(id) and progress(id) >= 1.0)

## Race/affinity/trait/hero match? (Those can't change mid-run.)
func _gate_ok(id: String) -> bool:
	var p: Dictionary = GameData.PATHS[id]
	return p.get("race", race) == race and p.get("affinity", affinity) == affinity \
		and p.get("trait", game.trait_id) == game.trait_id and p.get("hero", game.player.char_id) == game.player.char_id

## 0..1, the weakest stat requirement decides.
func progress(id: String) -> float:
	var f := 1.0
	var need: Dictionary = GameData.PATHS[id].need
	for k in need:
		f = min(f, game.player.stats.get(k, 0.0) / need[k])
	return f

## Up to n paths you could still reach this run, closest first, as text.
func hints(n: int) -> String:
	var ids: Array = GameData.PATHS.keys().filter(func(id): return not has(id) and _gate_ok(id))
	ids.sort_custom(func(a, b): return progress(a) > progress(b))
	var parts := []
	for id in ids.slice(0, n):
		var need: Dictionary = GameData.PATHS[id].need
		var bits := []
		for k in need:
			bits.append("%s %d/%d" % [GameData.STAT_NAMES[k], int(game.player.stats.get(k, 0.0)), int(need[k])])
		parts.append("%s (%s)" % [GameData.PATHS[id].name, "ready next wave" if progress(id) >= 1.0 else ", ".join(bits)])
	return "   ".join(parts)

func set_race(id: String) -> void:
	race = id
	var r: Dictionary = GameData.RACES[id]
	game.player.add_stats(r.stats)
	game.player.sprite.self_modulate = r.tint

func set_affinity(id: String) -> void:
	affinity = id
	game.player.add_stats(GameData.AFFINITIES[id].stats)

func unlock(id: String) -> void:
	owned.append(id)
	cd[id] = 1.0
	var p: Node2D = game.player
	match id:
		"archmage": p.add_stats({"ability_haste": 35})
		"stoneheart": p.add_stats({"armor": 4})
		"polymath": p.add_stats({"damage": 25})
		"bubble_weaver": p.trait_data["bubble"] = 4.0
	Audio.play("capture", 0.0)

func xp_bonus() -> float:
	return GameData.RACES[race].get("scholar", 0.0) if race else 0.0

func new_wave() -> void:
	phoenix_used = false
	trail.clear()

# ---------------------------------------------------------------- hooks

func on_hit(e: Node2D, dmg: float, crit: bool) -> void:
	if not is_instance_valid(e) or e.dead:
		return
	match affinity:
		"fire":
			if randf() < 0.2:
				e.apply_burn(2.0 + game.player.stats.elemental * 0.5, 2.0)
		"frost":
			if randf() < 0.25:
				e.apply_slow(0.6, 1.5)
		"storm":
			if crit:
				for o in _nearest(e.global_position, 2, 170.0, e):
					_zap(e.global_position, o, dmg * 0.5)

func on_kill(e: Node2D) -> void:
	if affinity == "nature" and randf() < 0.1:
		game.player.heal(1)
	if has("pyromancer") and e.burn_t > 0:
		_blast.call_deferred(e.global_position, 70.0, 5.0 + game.player.stats.elemental, Color(1, 0.5, 0.15))

func on_collect_shard() -> void:
	if has("sporecaller"):
		game.player.heal(0.25)

func on_bubble_pop() -> void:
	if has("bubble_weaver"):
		_blast(game.player.global_position, 130.0, 6.0 + game.player.stats.elemental * 1.5, Color(0.6, 0.9, 1))

func on_touched(e: Node2D) -> void:
	if has("stoneheart"):
		e.take_hit(4.0 + game.player.stats.armor, "melee", (e.global_position - game.player.global_position).normalized(), 400)

func on_ability(ab: Dictionary, echo: bool) -> void:
	if has("juggernaut") and ab.name == "Shockwave":
		for e in game.enemies:
			if is_instance_valid(e) and e.global_position.distance_to(game.player.global_position) < ab.radius:
				e.dazed = 1.0
	if has("archmage") and not echo:
		get_tree().create_timer(0.4, false).timeout.connect(func(): game.cast_ability(game.player, ab, true))

## Returns true if death was cancelled.
func try_revive() -> bool:
	if not has("phoenix") or phoenix_used:
		return false
	phoenix_used = true
	var p: Node2D = game.player
	p.hp = p.stats.max_hp / 2.0
	p.invuln = 1.5
	_blast(p.global_position, 220.0, 20.0 + p.stats.elemental * 2.0, Color(1, 0.5, 0.15))
	game.popup(p.global_position + Vector2(0, -60), "PHOENIX!", Color(1, 0.6, 0.2), 1.6, 22)
	game.hitstop(0.12)
	return true

# ---------------------------------------------------------------- per frame

func update(delta: float) -> void:
	var p: Node2D = game.player
	for b in bolts:
		b.t -= delta * 4.0
	bolts = bolts.filter(func(b): return b.t > 0)
	for id in owned:
		cd[id] -= delta
	if has("blademaster") and cd.blademaster <= 0:
		cd.blademaster = 4.0
		_blast(p.global_position, 120.0, 6.0 + p.stats.melee * 1.5, Color(1, 0.95, 0.8), "melee", 500.0)
		Audio.play("swing", 0.1, 4.0)
	if has("grove_keeper") and cd.grove_keeper <= 0:
		cd.grove_keeper = 6.0
		p.heal(2)
		_blast(p.global_position, 150.0, 2.0, Color(0.5, 1, 0.45), "elemental", 900.0)
	if has("stormcaller") and cd.stormcaller <= 0:
		cd.stormcaller = 3.0
		for o in _nearest(p.global_position, 3, 500.0, null):
			_zap(o.global_position + Vector2(0, -300), o, 6.0 + p.stats.elemental * 1.5)
		Audio.play("shoot", 0.2, 2.0)
	if has("moonbow") and cd.moonbow <= 0:
		cd.moonbow = 5.0
		var data := {"class": "ranged", "knockback": 60, "pierce": 99, "color": Color(0.85, 0.9, 1)}
		for i in 8:
			game.spawn_projectile(p.global_position + Vector2(0, -10), Vector2(650, 0).rotated(TAU * i / 8.0), 6.0 + p.stats.ranged * 1.5, data, 600)
		Audio.play("volley", 0.1)
	if has("frost_warden") and cd.frost_warden <= 0:
		cd.frost_warden = 0.25
		for e in game.enemies:
			if is_instance_valid(e) and e.global_position.distance_to(p.global_position) < 140:
				e.apply_slow(0.5, 0.4)
	# Dash paths
	if p.dash_t > 0:
		if has("wind_runner"):
			trail.append({"pos": p.global_position, "t": 1.5})
		if has("bulwark"):
			for e in game.enemies:
				if is_instance_valid(e) and not e.dead and not dash_hit.has(e) \
						and e.global_position.distance_to(p.global_position) < e.d.radius + 24:
					dash_hit[e] = true
					game._hit(e, 5.0 + p.stats.armor * 3.0, "melee", p.dash_dir, 900.0)
					game.shake(3)
	else:
		dash_hit.clear()
	for tp in trail:
		tp.t -= delta
	trail = trail.filter(func(tp): return tp.t > 0)
	if has("wind_runner") and cd.wind_runner <= 0 and not trail.is_empty():
		cd.wind_runner = 0.25
		for e in game.enemies.duplicate():
			if not is_instance_valid(e) or e.dead:
				continue
			for tp in trail:
				if e.global_position.distance_to(tp.pos) < e.d.radius + 18:
					game._hit(e, 3.0 + p.stats.dodge * 0.3, "melee", Vector2.ZERO, 0.0)
					break

func draw_glow(c: CanvasItem) -> void:
	for b in bolts:
		var pts := PackedVector2Array([b.a])
		for i in range(1, 6):
			pts.append(b.a.lerp(b.b, i / 6.0) + Vector2(randf_range(-8, 8), randf_range(-8, 8)))
		pts.append(b.b)
		c.draw_polyline(pts, Color(0.85, 0.85, 1, b.t), 3.0)
	for tp in trail:
		c.draw_circle(tp.pos, 14.0, Color(0.7, 1, 0.95, tp.t * 0.12))
	if has("frost_warden"):
		c.draw_arc(game.player.global_position, 140, 0, TAU, 48, Color(0.6, 0.85, 1, 0.18), 3.0)

# ---------------------------------------------------------------- helpers

func _nearest(pos: Vector2, n: int, reach: float, skip) -> Array:
	var list: Array = game.enemies.filter(func(e): return is_instance_valid(e) and not e.dead and e != skip \
		and e.global_position.distance_to(pos) < reach)
	list.sort_custom(func(a, b): return a.global_position.distance_squared_to(pos) < b.global_position.distance_squared_to(pos))
	return list.slice(0, n)

func _zap(from: Vector2, e: Node2D, dmg: float) -> void:
	bolts.append({"a": from, "b": e.global_position + Vector2(0, -10), "t": 1.0})
	e.take_hit(dmg, "elemental", Vector2.ZERO, 0.0)  # take_hit, not game._hit: no chain loops

func _blast(pos: Vector2, radius: float, dmg: float, col: Color, cls := "elemental", kb := 300.0) -> void:
	game.rings.append({"pos": pos, "r": 10.0, "max": radius, "color": col, "t": 1.0})
	for e in game.enemies.duplicate():
		if is_instance_valid(e) and not e.dead and e.global_position.distance_to(pos) < radius + e.d.radius:
			e.take_hit(dmg, cls, (e.global_position - pos).normalized(), kb)
