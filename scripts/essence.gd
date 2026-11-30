extends Node
## Essences dropped by elementals, element skills (auto-cast), fusions,
## weapon imbues and random gear drops. Data lives in GameData (data.gd).

var game: Node
var ess := {"fire": 0, "water": 0, "air": 0, "earth": 0}
var skills := {}        # id -> rank
var timers := {}        # id -> seconds left
var pack: Array = []    # weapons found, waiting at the altar: {id, tier, rarity}
var found: Array = []   # names of things found this run (for the codex later)

func add(el: String, n: int) -> void:
	ess[el] += n

func can_learn(id: String) -> bool:
	var sk: Dictionary = GameData.SKILLS[id]
	var r: int = skills.get(id, 0)
	if r >= GameData.SKILL_MAX_RANK:
		return false
	if sk.els.size() > 1:   # fusion: needs each base skill first
		for el in sk.els:
			if not skills.has(_base_of(el)):
				return false
	for el in sk.els:
		if ess[el] < cost(id):
			return false
	return true

func visible_skill(id: String) -> bool:
	var sk: Dictionary = GameData.SKILLS[id]
	if sk.els.size() == 1:
		return true
	return sk.els.all(func(el): return skills.has(_base_of(el)))

func cost(id: String) -> int:
	return GameData.SKILLS[id].cost * (skills.get(id, 0) + 1)

func learn(id: String) -> void:
	for el in GameData.SKILLS[id].els:
		ess[el] -= cost(id)
	skills[id] = skills.get(id, 0) + 1
	timers[id] = 1.0
	if skills[id] == 1 and GameData.SKILLS[id].els.size() > 1:
		found.append(GameData.SKILLS[id].name)

func _base_of(el: String) -> String:
	for id in GameData.SKILLS:
		if GameData.SKILLS[id].els == [el]:
			return id
	return ""

# ---------------------------------------------------------------- skills

func update(delta: float) -> void:
	if game.state != "wave" or game.enemies.is_empty():
		return
	var haste: float = 1.0 + game.player.stats.ability_haste / 100.0
	for id in skills:
		timers[id] = timers.get(id, 1.0) - delta * haste
		if timers[id] <= 0.0:
			var sk: Dictionary = GameData.SKILLS[id]
			timers[id] = sk.every * (1.0 - 0.12 * (skills[id] - 1))
			_cast(sk, skills[id])

func _cast(sk: Dictionary, rank: int) -> void:
	var p: Node2D = game.player
	var dmg: float = (sk.dmg + p.stats.elemental * 1.2) * (1.0 + 0.5 * (rank - 1)) * (1.0 + p.stats.damage / 100.0)
	var col: Color = GameData.ELEMENTS[sk.els[0]].color
	if sk.els.size() > 1:
		col = col.lerp(GameData.ELEMENTS[sk.els[1]].color, 0.5)
	var targets: Array = []
	match sk.kind:
		"nova":
			game.rings.append({"pos": p.global_position, "r": 10.0, "max": float(sk.radius), "color": col, "t": 1.0})
			game.shake(2)
			targets = game.enemies.filter(func(e): return is_instance_valid(e) and not e.dead \
				and e.global_position.distance_to(p.global_position) < sk.radius + e.d.radius)
			for e in targets:
				e.take_hit(dmg, "elemental", (e.global_position - p.global_position).normalized(), sk.get("kb", 60.0))
		"zap":
			targets = game.paths._nearest(p.global_position, sk.count, sk.radius, null)
			var from: Vector2 = p.global_position + Vector2(0, -20)
			for e in targets:
				game.paths._zap(from, e, dmg)
				from = e.global_position + Vector2(0, -10)
		"rain":
			var pool: Array = game.paths._nearest(p.global_position, 12, 380.0, null)
			pool.shuffle()
			for e in pool.slice(0, sk.count):
				var at: Vector2 = e.global_position
				game._sparks(at, col, 8)
				for o in game.paths._nearest(at, 8, sk.radius, null):
					o.take_hit(dmg, "elemental", (o.global_position - at).normalized(), 120.0)
					targets.append(o)
				game.rings.append({"pos": at, "r": 6.0, "max": float(sk.radius), "color": col, "t": 1.0})
	for e in targets:
		if not is_instance_valid(e) or e.dead:
			continue
		if sk.has("burn"):
			e.apply_burn(sk.burn + p.stats.elemental * 0.5, 2.0)
		if sk.has("slow"):
			e.apply_slow(sk.slow, 1.5)
		if sk.has("daze"):
			e.dazed = max(e.dazed, sk.daze)
	if sk.has("heal"):
		p.heal(sk.heal)
	Audio.play("shockwave" if sk.kind == "nova" else "frost", 0.1, -6.0)

# ---------------------------------------------------------------- imbues

## Called for every landed weapon hit whose weapon carries an imbue.
func on_imbued_hit(e: Node2D, dmg: float, el: String, rank: int) -> void:
	if not is_instance_valid(e) or e.dead:
		return
	var p: Node2D = game.player
	match el:
		"fire":
			e.apply_burn((1.5 + p.stats.elemental * 0.4) * rank, 2.0)
		"water":
			e.apply_slow(0.3 + 0.1 * rank, 1.2)
			if randf() < 0.03 * rank:
				p.heal(1)
		"air":
			if randf() < 0.25 + 0.1 * rank:
				for o in game.paths._nearest(e.global_position, 1, 170.0, e):
					game.paths._zap(e.global_position, o, dmg * 0.4)
		"earth":
			e.take_hit(dmg * 0.12 * rank, "melee", (e.global_position - p.global_position).normalized(), 90.0 * rank)

func imbue(w: Node2D, el: String) -> void:
	var rank: int = w.data.get("imbue_rank", 0) + 1 if w.data.get("imbue", "") == el else 1
	ess[el] -= GameData.IMBUE_COST * rank
	w.data = w.data.duplicate()   # data is shared with GameData.WEAPONS; copy before changing
	w.data["imbue"] = el
	w.data["imbue_rank"] = rank
	w.data["color"] = Color(w.data.color).lerp(GameData.ELEMENTS[el].color, 0.6)

func imbue_cost(w: Node2D, el: String) -> int:
	var rank: int = w.data.get("imbue_rank", 0) + 1 if w.data.get("imbue", "") == el else 1
	return GameData.IMBUE_COST * rank if rank <= 3 else 99999

# ---------------------------------------------------------------- gear drops

func roll_rarity() -> int:
	var shift: float = game.wave * 2.0   # later waves find better gear
	var total := 0.0
	for i in GameData.RARITIES.size():
		total += GameData.RARITIES[i].weight + (shift * i if i > 0 else -shift)
	var r := randf() * total
	for i in GameData.RARITIES.size():
		r -= GameData.RARITIES[i].weight + (shift * i if i > 0 else -shift)
		if r <= 0:
			return i
	return 0

## A gear drop: weapon (tier = rarity + 1) or a charm (item stats x rarity mult).
func roll_gear() -> Dictionary:
	var rar := roll_rarity()
	if randf() < 0.45:
		return {"type": "weapon", "id": GameData.WEAPONS.keys().pick_random(), "tier": rar + 1, "rarity": rar}
	var id: String = GameData.ITEMS.keys().pick_random()
	var stats := {}
	for k in GameData.ITEMS[id].stats:
		var v: float = GameData.ITEMS[id].stats[k]
		stats[k] = v * GameData.RARITIES[rar].mult if v > 0 else v  # downsides do not grow
	if rar >= 2:   # rare and better: one bonus stat
		var bonus: Dictionary = GameData.LEVEL_UPS.pick_random()
		for k in bonus:
			stats[k] = stats.get(k, 0.0) + bonus[k]
	return {"type": "charm", "id": id, "stats": stats, "rarity": rar}

func gear_name(g: Dictionary) -> String:
	var pre: String = GameData.RARITIES[g.rarity].name
	var base: String = GameData.WEAPONS[g.id].name if g.type == "weapon" else GameData.ITEMS[g.id].name
	return base if g.rarity == 0 else "%s %s" % [pre, base]

func stats_text(stats: Dictionary) -> String:
	var parts := []
	for k in stats:
		var v: float = snappedf(stats[k], 0.1)
		parts.append("%s%s %s" % ["+" if v > 0 else "", str(v), GameData.STAT_NAMES[k]])
	return ", ".join(parts)

## Picked up in the arena.
func take_gear(g: Dictionary) -> void:
	var col: Color = GameData.TIER_COLORS[g.rarity]
	var at: Vector2 = game.player.global_position + Vector2(0, -70)
	found.append(gear_name(g))
	if g.type == "charm":
		game.player.add_stats(g.stats)
		game.items_owned.append(g.id)
		game.popup(at, "%s!  %s" % [gear_name(g), stats_text(g.stats)], col, 2.2, 15)
	elif pack.size() < GameData.PACK_SIZE:
		pack.append(g)
		game.popup(at, "Found %s (Tier %d)! Equip it at the altar" % [gear_name(g), g.tier], col, 2.2, 15)
	else:
		salvage(g)
		game.popup(at, "Pack full: %s salvaged into essence" % gear_name(g), col, 2.0, 14)
	Audio.play("levelup" if g.rarity >= 2 else "buy", 0.0)

func salvage(g: Dictionary) -> void:
	var els: Array = ess.keys()
	for i in 3 * g.tier:
		ess[els.pick_random()] += 1
