extends Node
## Test bot. Run:  godot --path . -- --autoplay [--char=mage] [--shots=DIR]
## Picks a hero + trait, walks around (kites + visits zones), presses menu
## buttons, saves screenshots, prints a summary and quits.

var game: Node
var t := 0.0
var menushots := false
var shot_dir := ""
var shot_every := 4.0
var next_shot := 2.0
var shot_n := 0
var end_at := 70.0
var char_id := "knight"
var dir := Vector2.RIGHT
var unlock: Array = []        # --unlock=blademaster,moonbow forces paths on (skips gates)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shot_dir = a.substr(8)
		if a.begins_with("--char="): char_id = a.substr(7)
		if a.begins_with("--time="): end_at = float(a.substr(7))
		if a.begins_with("--menushots="): menushots = true; _menu_shots.call_deferred(a.substr(12))
		if a.begins_with("--unlock="): unlock = Array(a.substr(9).split(","))

## --menushots=DIR: save one picture of each menu, then quit.
func _menu_shots(dir: String) -> void:
	var snap := func(name: String):
		await get_tree().create_timer(0.6, true, false, true).timeout
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	await snap.call("title")
	game._menu_settings(game._menu_title)
	await snap.call("settings")
	game.state = "select"
	game._menu_character()
	game._start_run("knight")
	game.paths.set_race("elf")
	game.paths.set_affinity("storm")
	game._apply_trait("tank")
	await get_tree().create_timer(3.0).timeout
	game._menu_pause()
	await snap.call("pause")
	game.paths.unlock("moonbow")
	game._on_player_died()
	await snap.call("death")
	get_tree().quit()

func _process(delta: float) -> void:
	if menushots:
		return
	t += delta
	if game.menu and t > 0.5:
		_press_menu()
	if game.state == "wave" and game.player:
		for id in unlock:
			game.paths.unlock(id)
			if id == "phoenix":
				game.player.take_damage(999)  # so the revive gets tested
		unlock.clear()
		_steer()
	if shot_dir != "" and t >= next_shot:
		next_shot += shot_every
		shot_n += 1
		get_viewport().get_texture().get_image().save_png("%s/shot_%02d.png" % [shot_dir, shot_n])
	if t >= end_at:
		print("AUTOPLAY wave=%d level=%d kills=%d money=%d hp=%.1f state=%s race=%s aff=%s paths=%s" % [game.wave, game.level, game.kills, game.money, game.player.hp if game.player else 0.0, game.state,
			game.paths.race if game.paths else "", game.paths.affinity if game.paths else "", game.paths.owned if game.paths else []])
		if game.paths:
			print("PHOENIX_USED=%s" % game.paths.phoenix_used)
		if game.essence:
			print("ESSENCE ess=%s skills=%s pack=%s found=%s imbues=%s" % [game.essence.ess, game.essence.skills, game.essence.pack.size(), game.essence.found,
				game.player.weapons.map(func(w): return "%s:%s%d" % [w.data.name, w.data.get("imbue", "-"), w.data.get("imbue_rank", 0)])])
		if game.player:
			var st: Dictionary = game.player.stats
			print("STATS " + ", ".join(["melee", "ranged", "elemental", "armor", "crit", "attack_speed", "range", "hp_regen", "max_hp", "dodge", "pickup"].map(func(k): return "%s=%s" % [k, snapped(st[k], 0.1)])))
		get_tree().quit()

func _press_menu() -> void:
	var buttons: Array = []
	_find_buttons(game.menu, buttons)
	buttons = buttons.filter(func(b): return not b.disabled)
	if buttons.is_empty():
		return
	var pick: Button = buttons[0]
	if game.player == null:
		for b in buttons:
			if b.text.to_lower().begins_with(char_id): pick = b
	elif game.state == "select":
		pick = buttons.pick_random()  # random race / affinity / trait for coverage
	elif game.state == "between":
		# Altar: buy/equip/imbue what we can, then start the wave.
		var useful: Array = buttons.filter(func(b): return not b.text.begins_with("Back") and not b.text.begins_with("Start") \
			and not b.text.begins_with("Imbue a") and not b.text.begins_with("Salvage") and not b.text.begins_with("Open"))
		if not useful.is_empty():
			pick = useful[0]
		elif buttons.any(func(b): return b.text.begins_with("Imbue a")) and game.essence.ess.values().max() >= 10 and randf() < 0.5:
			pick = buttons.filter(func(b): return b.text.begins_with("Imbue a"))[0]
		else:
			pick = buttons[-1]
	t += 0.0
	pick.emit_signal("pressed")

func _find_buttons(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Button: out.append(c)
		_find_buttons(c, out)

func _steer() -> void:
	var p: Node2D = game.player
	# Go to the nearest unfinished zone, but sidestep blobs that get close.
	var goal := p.global_position + dir * 200
	for z in game.zones:
		if not z.done:
			goal = z.pos
			break
	var want: Vector2 = (goal - p.global_position).normalized()
	var e = game.nearest_enemy(p.global_position, 140)
	if e:
		want = (want - (e.global_position - p.global_position).normalized() * 1.5).normalized()
	for a in ["left", "right", "up", "down"]:
		Input.action_release(a)
	if want.x < -0.3: Input.action_press("left")
	if want.x > 0.3: Input.action_press("right")
	if want.y < -0.3: Input.action_press("up")
	if want.y > 0.3: Input.action_press("down")
	if e and p.global_position.distance_to(e.global_position) < 60:
		Input.action_press("dash")
	else:
		Input.action_release("dash")
