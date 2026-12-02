extends Node2D
## The whole run: character + trait pick, waves, capture zones, pickups,
## level-ups and the druid's altar between waves. Enemy bullets use BulletUpHell.

const PlayerScript := preload("res://scripts/player.gd")
const EnemyScript := preload("res://scripts/enemy.gd")
const WeaponScript := preload("res://scripts/weapon.gd")
const BulletPropsNode := preload("res://addons/BulletUpHell/Nodes/BuHBulletProperties.gd")
const SpawnPatternNode := preload("res://addons/BulletUpHell/Nodes/BuHPattern.gd")
const ARENA := Rect2(Vector2.ZERO, GameData.ARENA_SIZE)

var world := Node2D.new()      # y-sorted: trees, rocks, blobs, player
var ground_fx := Node2D.new()  # drawn on the floor: splats, pickups, zones
var top_fx := Node2D.new()     # drawn above everything: shots, popups, rings
var camera := Camera2D.new()
var ui := CanvasLayer.new()
var hud := Control.new()
var menu: Control = null
var muzzle := Node2D.new()

var player: CharacterBody2D
var enemies: Array = []
var projectiles: Array = []
var grenades: Array = []
var pickups: Array = []        # {pos, z, vz, vel, kind:"xp"/"ess"/"gear", value}
var particles: Array = []
var popups: Array = []
var rings: Array = []          # expanding circles for abilities/explosions
var splats: Array = []
var telegraphs: Array = []     # {pos, t, type}
var zones: Array = []
var blob_colors := {}
var glow_fx := Node2D.new()    # additive layer: shots, sparks
var sway_mat := ShaderMaterial.new()
var fadeables: Array = []      # tall sprites that go see-through when you walk behind them
var player_light := PointLight2D.new()

var state := "select"
var wave := 0
var wave_time := 0.0
var wave_len := 30.0
var spawn_acc := 0.0
var money := 0
var xp := 0.0
var level := 1
var pending_levels := 0
var kills := 0
var trait_id := ""
var paths: Node          # race, affinity, path unlocks (scripts/paths.gd)
var essence: Node        # essences, element skills, imbues, gear drops (scripts/essence.gd)
var view3d: Node3D       # 3D renderer (scripts/view3d.gd); run with -- --2d for the old 2D look
var path_offered := false
var shake_amt := 0.0
var items_owned: Array = []
var combo := 0
var combo_t := 0.0
var best_combo := 0
var droplets: Array = []       # blob bits that fly out on death and land as splats
var heart_t := 0.0
var look := Vector2.ZERO
var shard_streak := 0
var last_shard_ms := 0
static var quick_start := false   # "Try again" skips the title screen
var settings := {"music": 0.8, "sfx": 0.9, "shake": true}
const SETTINGS_PATH := "user://settings.cfg"
const TITLE := "Naturalist"

# ================================================================ setup

func _ready() -> void:
	_setup_input()
	Spawning.get_node("SFX/0").volume_db = -80
	Spawning.bullet_collided_body.connect(_on_bullet_hit)
	add_child(muzzle)
	_build_world()
	_register_bullets()
	_build_atmosphere()
	add_child(ui)
	ui.layer = 2
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_hud)
	ui.add_child(hud)
	for id in GameData.ENEMIES:
		var img: Image = load(GameData.ENEMIES[id].texture).get_image()
		blob_colors[id] = img.get_pixel(img.get_width() / 2, img.get_height() / 2 + 2)
	_load_settings()
	if not "--2d" in OS.get_cmdline_user_args():
		view3d = preload("res://scripts/view3d.gd").new()
		view3d.game = self
		add_child(view3d)
		visible = false            # the 2D world still runs, it just isn't drawn
		Spawning.visible = false
	if quick_start:
		quick_start = false
		_menu_character()
	else:
		_menu_title()
	if "--autoplay" in OS.get_cmdline_user_args():
		var bot: Node = load("res://tools/autoplay.gd").new()
		bot.game = self
		add_child(bot)

func _setup_input() -> void:
	var keys := {
		"left": [KEY_LEFT, KEY_A], "right": [KEY_RIGHT, KEY_D],
		"up": [KEY_UP, KEY_W], "down": [KEY_DOWN, KEY_S],
		"dash": [KEY_SPACE, KEY_SHIFT],
		"pause": [KEY_ESCAPE, KEY_P],
	}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	# Gamepad: left stick or d-pad moves, A / B / bumpers / right trigger dash.
	var axes := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0],
		"up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0]}
	var dpad := {"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT,
		"up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN}
	for action in axes:
		InputMap.action_set_deadzone(action, 0.2)
		var m := InputEventJoypadMotion.new()
		m.axis = axes[action][0]
		m.axis_value = axes[action][1]
		InputMap.action_add_event(action, m)
		var bt := InputEventJoypadButton.new()
		bt.button_index = dpad[action]
		InputMap.action_add_event(action, bt)
	for btn in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		var bt := InputEventJoypadButton.new()
		bt.button_index = btn
		InputMap.action_add_event("dash", bt)
	var rt := InputEventJoypadMotion.new()
	rt.axis = JOY_AXIS_TRIGGER_RIGHT
	rt.axis_value = 1.0
	InputMap.action_add_event("dash", rt)
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	InputMap.action_add_event("pause", start)
	# Menus: make sure A presses buttons and the stick moves focus.
	var acc := InputEventJoypadButton.new()
	acc.button_index = JOY_BUTTON_A
	if not InputMap.action_has_event("ui_accept", acc):
		InputMap.action_add_event("ui_accept", acc)
	for action in axes:
		var m := InputEventJoypadMotion.new()
		m.axis = axes[action][0]
		m.axis_value = axes[action][1]
		if not InputMap.action_has_event("ui_" + action, m):
			InputMap.action_add_event("ui_" + action, m)

func _build_world() -> void:
	var outside := Sprite2D.new()
	outside.texture = preload("res://assets/forest_floor.png")
	outside.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	outside.region_enabled = true
	outside.region_rect = Rect2(0, 0, ARENA.size.x + 1600, ARENA.size.y + 1600)
	outside.centered = false
	outside.position = Vector2(-800, -800)
	add_child(outside)
	var grass := Sprite2D.new()
	grass.texture = preload("res://assets/ground.png")
	grass.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	grass.region_enabled = true
	grass.region_rect = ARENA
	grass.centered = false
	add_child(grass)

	add_child(ground_fx)
	ground_fx.draw.connect(_draw_ground_fx)
	world.y_sort_enabled = true
	add_child(world)
	glow_fx.z_index = 45
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow_fx.material = add_mat
	add_child(glow_fx)
	glow_fx.draw.connect(_draw_glow_fx)
	top_fx.z_index = 50
	add_child(top_fx)
	top_fx.draw.connect(_draw_top_fx)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7.0

	sway_mat.shader = preload("res://assets/shaders/sway.gdshader")
	# Tree wall around the arena: a thick, jittered band of trees.
	var tree_tex := [preload("res://assets/tree.png"), preload("res://assets/pine.png")]
	for row in 5:
		var inset := -40.0 - row * 85.0
		var step := 70.0 + row * 6
		var x := inset
		while x < ARENA.size.x - inset:
			for y in [inset, ARENA.size.y - inset]:
				_tree(tree_tex.pick_random(), Vector2(x + randf_range(-25, 25), y + randf_range(-30, 30)), row)
			x += step
		var y2 := inset
		while y2 < ARENA.size.y - inset:
			for x2 in [inset, ARENA.size.x - inset]:
				_tree(tree_tex.pick_random(), Vector2(x2 + randf_range(-30, 30), y2 + randf_range(-25, 25)), row)
			y2 += step

	# Capture zones spread over the map, one of each type.
	var spots := [Vector2(600, 600), Vector2(2600, 650), Vector2(1600, 1500), Vector2(650, 2550), Vector2(2550, 2600)]
	var types := GameData.ZONES.keys()
	types.shuffle()
	for i in types.size():
		zones.append({"type": types[i], "pos": spots[i], "progress": 0.0, "done": false, "spawn_acc": 0.0})
		for k in 3:
			var c := Sprite2D.new()
			c.texture = preload("res://assets/crystal.png")
			c.offset = Vector2(0, -22)
			c.position = spots[i] + Vector2(130, 0).rotated(TAU * k / 3 + 0.5)
			c.modulate = GameData.ZONES[types[i]].color.lightened(0.3)
			world.add_child(c)
		_light(spots[i], GameData.ZONES[types[i]].color, 2.2, 0.7)

	# Scattered rocks and trees inside, kept away from zones and the start.
	for i in 70:
		var p := Vector2(randf_range(150, ARENA.size.x - 150), randf_range(150, ARENA.size.y - 150))
		var ok := p.distance_to(ARENA.size / 2) > 300
		for z in zones:
			ok = ok and p.distance_to(z.pos) > 240
		if not ok:
			continue
		if randf() < 0.6:
			_prop(preload("res://assets/rock.png"), p, 24.0, Vector2(0, -18))
		else:
			_prop(tree_tex.pick_random(), p, 18.0, Vector2(0, -55))

	# Grass tufts and flowers: pure decor, they sway in the wind.
	var tuft := preload("res://assets/tuft.png")
	var decor := [tuft, tuft, tuft, tuft, tuft, tuft, tuft,
		preload("res://assets/flower_a.png"), preload("res://assets/flower_b.png"), preload("res://assets/flower_c.png")]
	for i in 800:
		var d := Sprite2D.new()
		d.texture = decor.pick_random()
		d.offset = Vector2(0, -d.texture.get_height() / 2.0)
		# Clumps look more natural than an even spread.
		var clump := Vector2(randf_range(80, ARENA.size.x - 80), randf_range(80, ARENA.size.y - 80)) if i % 6 == 0 else Vector2.ZERO
		d.position = clump if clump != Vector2.ZERO else Vector2(randf_range(40, ARENA.size.x - 40), randf_range(40, ARENA.size.y - 40))
		d.scale = Vector2.ONE * (randf_range(0.8, 1.3) if d.texture == tuft else randf_range(0.55, 0.75))
		if d.texture != tuft:
			d.self_modulate = Color(0.8, 0.8, 0.8)  # keep flowers quieter than pickups
		d.material = sway_mat
		d.modulate = Color(1, 1, 1).darkened(randf_range(0.0, 0.15))
		world.add_child(d)

func _light(pos: Vector2, color: Color, scale_: float, energy: float) -> PointLight2D:
	var l := PointLight2D.new()
	l.texture = preload("res://assets/light.png")
	l.texture_scale = scale_
	l.color = color
	l.energy = energy
	l.position = pos
	add_child(l)
	return l

func _build_atmosphere() -> void:
	# Warm late-afternoon tint; lights brighten zones and the player.
	var cm := CanvasModulate.new()
	cm.color = Color(0.9, 0.91, 0.86)
	add_child(cm)
	player_light.texture = preload("res://assets/light.png")
	player_light.texture_scale = 2.6
	player_light.color = Color(1, 0.92, 0.75)
	player_light.energy = 0.55
	add_child(player_light)

	# Drifting cloud shadows over everything.
	var clouds := Sprite2D.new()
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.width = 512
	nt.height = 512
	nt.noise = FastNoiseLite.new()
	nt.noise.frequency = 0.006
	var cmat := ShaderMaterial.new()
	cmat.shader = preload("res://assets/shaders/clouds.gdshader")
	cmat.set_shader_parameter("noise", nt)
	clouds.material = cmat
	clouds.texture = PlaceholderTexture2D.new()
	clouds.texture.size = ARENA.size + Vector2(1600, 1600)
	clouds.centered = false
	clouds.position = Vector2(-800, -800)
	clouds.z_index = 40
	add_child(clouds)

	# Fireflies and falling leaves follow the camera so they always fill the view.
	var ff := CPUParticles2D.new()
	ff.texture = preload("res://assets/glow.png")
	ff.amount = 45
	ff.lifetime = 7.0
	ff.preprocess = 7.0
	ff.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	ff.emission_rect_extents = Vector2(760, 460)
	ff.gravity = Vector2.ZERO
	ff.direction = Vector2(0, -1)
	ff.spread = 180
	ff.initial_velocity_min = 6
	ff.initial_velocity_max = 22
	ff.orbit_velocity_min = -0.02
	ff.orbit_velocity_max = 0.02
	ff.scale_amount_min = 0.25
	ff.scale_amount_max = 0.6
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.95, 0.5, 0))
	ramp.set_color(1, Color(1, 0.95, 0.5, 0))
	ramp.add_point(0.3, Color(1, 0.95, 0.55, 0.9))
	ramp.add_point(0.5, Color(0.9, 1, 0.5, 0.3))
	ramp.add_point(0.7, Color(1, 0.95, 0.55, 0.9))
	ff.color_ramp = ramp
	var fmat := CanvasItemMaterial.new()
	fmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ff.material = fmat
	ff.z_index = 44
	camera.add_child(ff)
	var leaves := CPUParticles2D.new()
	leaves.texture = preload("res://assets/leaf.png")
	leaves.amount = 18
	leaves.lifetime = 9.0
	leaves.preprocess = 9.0
	leaves.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	leaves.emission_rect_extents = Vector2(800, 40)
	leaves.position = Vector2(-200, -460)
	leaves.gravity = Vector2(14, 22)
	leaves.initial_velocity_min = 10
	leaves.initial_velocity_max = 30
	leaves.angular_velocity_min = -90
	leaves.angular_velocity_max = 90
	leaves.angle_min = 0
	leaves.angle_max = 360
	leaves.scale_amount_min = 0.7
	leaves.scale_amount_max = 1.2
	var lr := Gradient.new()
	lr.set_color(0, Color(0.85, 0.6, 0.25, 0.0))
	lr.set_color(1, Color(0.6, 0.7, 0.25, 0.0))
	lr.add_point(0.1, Color(0.9, 0.6, 0.25, 0.9))
	lr.add_point(0.85, Color(0.65, 0.75, 0.3, 0.8))
	leaves.color_ramp = lr
	leaves.z_index = 46
	camera.add_child(leaves)

	# Screen-wide grade + vignette sits between the world and the UI.
	var post_layer := CanvasLayer.new()
	post_layer.layer = 1
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pmat := ShaderMaterial.new()
	pmat.shader = preload("res://assets/shaders/post.gdshader")
	rect.material = pmat
	post_layer.add_child(rect)
	add_child(post_layer)

## Trees and props in front of the player fade out so you never lose sight of yourself.
func _update_fade() -> void:
	if player == null:
		return
	var pp := player.global_position
	for s in fadeables:
		var dx: float = absf(s.global_position.x - pp.x)
		var dy: float = s.global_position.y - pp.y
		var behind := dx < 60 and dy > 0 and dy < 130
		s.modulate.a = move_toward(s.modulate.a, 0.4 if behind else 1.0, 0.08)

func _tree(tex: Texture2D, pos: Vector2, row: int) -> void:
	var s := Sprite2D.new()
	s.texture = tex
	s.offset = Vector2(0, -tex.get_height() / 2.0 + 6)
	s.position = pos
	var sc := randf_range(0.9, 1.3)
	s.scale = Vector2(sc * (1 if randf() < 0.5 else -1), sc)
	s.modulate = Color(1, 1, 1).darkened(0.1 + row * 0.1)
	s.material = sway_mat
	world.add_child(s)
	if row == 0:
		fadeables.append(s)

func _prop(tex: Texture2D, pos: Vector2, radius: float, off: Vector2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	body.position = pos
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	shape.shape.radius = radius
	body.add_child(shape)
	var sh := Sprite2D.new()
	sh.texture = preload("res://assets/shadow.png")
	sh.scale = Vector2(radius / 20.0, radius / 20.0)
	body.add_child(sh)
	var s := Sprite2D.new()
	s.texture = tex
	s.offset = off
	if tex.get_height() > 80:
		s.material = sway_mat
	body.add_child(s)
	world.add_child(body)
	fadeables.append(s)

func _register_bullets() -> void:
	var node := BulletPropsNode.new()
	node.id = "spit"
	var p := BulletProps.new()
	p.speed = 210
	p.scale = 0.55
	p.death_outside_box = Rect2(-400, -400, ARENA.size.x + 800, ARENA.size.y + 800)
	p.death_after_time = 5
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.45, 1))
	g.set_color(1, Color(1, 0.45, 1))
	p.spec_modulate = g
	node.props = p
	add_child(node)
	Spawning.create_pool("spit", "0", 300)
	var sp := SpawnPatternNode.new()
	sp.id = "spit3"
	var pat := PatternCircle.new()
	pat.bullet = "spit"
	pat.nbr = 3
	pat.angle_total = 0.6
	pat.angle_decal = -0.2
	sp.pattern = pat
	add_child(sp)

# ================================================================ run flow

func _start_run(char_id: String) -> void:
	player = PlayerScript.new()
	player.game = self
	player.setup(char_id)
	player.position = ARENA.size / 2
	player.died.connect(_on_player_died)
	world.add_child(player)
	if camera.get_parent():
		camera.get_parent().remove_child(camera)
	player.add_child(camera)
	camera.position = Vector2.ZERO
	camera.make_current()
	camera.reset_smoothing()
	add_weapon(GameData.CHARACTERS[char_id].weapon, 1)
	paths = preload("res://scripts/paths.gd").new()
	paths.game = self
	add_child(paths)
	essence = preload("res://scripts/essence.gd").new()
	essence.game = self
	add_child(essence)

func _apply_trait(id: String) -> void:
	trait_id = id
	player.trait_data = GameData.TRAITS[id].duplicate()  # paths may change it
	player.add_stats(GameData.TRAITS[id].stats)
	player.hp = player.stats.max_hp
	_next_wave()

func _next_wave() -> void:
	wave += 1
	wave_len = min(60.0, 25.0 + wave * 5.0)
	wave_time = 0.0
	player.hp = player.stats.max_hp
	paths.new_wave()
	path_offered = false
	for z in zones:
		z.done = false
		z.progress = 0.0
	state = "wave"
	_close_menu()
	get_tree().paused = false
	Audio.play("wave", 0.0)
	popup(player.global_position + Vector2(0, -60), "WAVE %d" % wave, Color(1, 1, 0.7), 1.8)

func _end_wave() -> void:
	state = "between"
	Spawning.clear_all_bullets()
	for e in enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	telegraphs.clear()
	for p in pickups:   # Brotator-style: everything left gets collected
		_collect(p)
	pickups.clear()
	get_tree().paused = true
	_after_wave_menus()

func _after_wave_menus() -> void:
	if pending_levels > 0:
		pending_levels -= 1
		_menu_level_up()
	elif not path_offered and not paths.ready_list().is_empty():
		path_offered = true
		_menu_path()
	else:
		_menu_altar()

func _physics_process(delta: float) -> void:
	shake_amt = max(0.0, shake_amt - delta * 30)
	if player:
		# Look a bit ahead of where you're going, and zoom out gently in big fights.
		look = look.lerp(player.velocity * 0.22, 0.05)
		var crowd: float = clamp((enemies.size() - 30) / 90.0, 0.0, 1.0)
		var z: float = lerpf(camera.zoom.x, 1.0 - crowd * 0.15, 0.02)
		camera.zoom = Vector2(z, z)
	camera.offset = look + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_amt
	_update_fx(delta)
	_update_fade()
	if player:
		player_light.global_position = player.global_position + Vector2(0, -10)
	if state != "wave" or get_tree().paused:
		return
	wave_time += delta
	if wave_time >= wave_len:
		_end_wave()
		return
	_spawn_logic(delta)
	_update_zones(delta)
	_update_projectiles(delta)
	_update_grenades(delta)
	_update_pickups(delta)
	_contact_damage()
	_update_combo(delta)
	_update_heartbeat(delta)
	paths.update(delta)
	essence.update(delta)
	enemies = enemies.filter(func(e): return is_instance_valid(e) and not e.dead)
	if player.trait_data.has("bubble"):
		player.bubble_cd -= delta

# ================================================================ spawning

func _spawn_logic(delta: float) -> void:
	var rate := 1.0 + wave * 0.55
	var cap := 50 + wave * 15
	spawn_acc += delta * rate
	while spawn_acc >= 1.0:
		spawn_acc -= 1.0
		if enemies.size() + telegraphs.size() >= cap:
			break
		var pos := player.global_position + Vector2(randf_range(380, 760), 0).rotated(randf() * TAU)
		pos = pos.clamp(Vector2(60, 60), ARENA.size - Vector2(60, 60))
		telegraphs.append({"pos": pos, "t": 0.9, "type": _pick_enemy()})
	for tg in telegraphs.duplicate():
		tg.t -= delta
		if tg.t <= 0:
			telegraphs.erase(tg)
			spawn_enemy(tg.type, tg.pos, true)

func _pick_enemy() -> String:
	var pool := GameData.SPAWN_TABLE.filter(func(r): return wave >= r.from)
	var total := 0
	for r in pool:
		total += r.weight
	var roll := randi() % total
	for r in pool:
		roll -= r.weight
		if roll < 0:
			return r.enemy
	return "blob"

func spawn_enemy(type: String, pos: Vector2, scaled := true) -> void:
	var e := EnemyScript.new()
	e.game = self
	e.elite = scaled and wave >= GameData.ELITE_FROM and randf() < GameData.ELITE_CHANCE
	e.setup(type, 1.0 + (wave - 1) * 0.35 if scaled else 1.0)
	e.position = pos
	world.add_child(e)
	enemies.append(e)

func nearest_enemy(pos: Vector2, max_range: float) -> Node2D:
	var best: Node2D = null
	var best_d := max_range * max_range
	for e in enemies:
		if not is_instance_valid(e) or e.dead or e.z > 30:
			continue
		var dd: float = pos.distance_squared_to(e.global_position)
		if dd < best_d:
			best_d = dd
			best = e
	return best

## Mender blobs: heal blobs around them (kill menders first).
func enemy_heal(from: Node2D, radius: float, frac: float) -> void:
	rings.append({"pos": from.global_position, "r": 10.0, "max": radius, "color": Color(0.5, 1, 0.85), "t": 0.8})
	for e in enemies:
		if is_instance_valid(e) and not e.dead and e != from and e.global_position.distance_to(from.global_position) < radius:
			e.hp = min(e.max_hp, e.hp + e.max_hp * frac)

func enemy_shoot(pos: Vector2, pattern: String, angle: float) -> void:
	muzzle.global_position = pos + Vector2(0, -12)
	muzzle.rotation = angle
	Spawning.spawn(muzzle, pattern, "0")
	Audio.play("spit", 0.15)

# ================================================================ combat

func _roll_crit(dmg: float) -> Array:
	var crit: bool = randf() * 100.0 < player.stats.crit
	var mult := 3.0 if paths and paths.has("deadeye") else 2.0
	return [dmg * (mult if crit else 1.0), crit]

func _hit(e: Node2D, dmg: float, cls: String, dir: Vector2, kb: float, imb := {}) -> bool:
	var r := _roll_crit(dmg)
	var landed: bool = e.take_hit(r[0], cls, dir, kb, r[1])
	if landed:
		paths.on_hit(e, r[0], r[1])
		if imb.has("imbue"):
			essence.on_imbued_hit(e, r[0], imb.imbue, imb.imbue_rank)
	if not landed and not e.dead:
		Audio.play("block")
	if landed:
		Audio.play("hit", 0.15)
		_sparks(e.global_position + Vector2(0, -12), blob_colors.get(e.type, Color.WHITE), 4)
		if randf() * 100.0 < player.stats.life_steal:
			player.heal(1)
	return landed

func melee_hit(pos: Vector2, dir: Vector2, reach: float, arc: float, dmg: float, data: Dictionary, _p) -> void:
	for e in enemies.duplicate():
		if not is_instance_valid(e) or e.dead:
			continue
		var to: Vector2 = e.global_position - pos
		if to.length() < reach + e.d.radius and absf(dir.angle_to(to)) < arc / 2 + 0.2:
			_hit(e, dmg, data["class"], to.normalized(), data.knockback, data)

func spawn_projectile(pos: Vector2, vel: Vector2, dmg: float, data: Dictionary, reach: float) -> void:
	projectiles.append({"pos": pos, "vel": vel, "dmg": dmg, "cls": data["class"], "pierce": data.get("pierce", 0) + (1 if paths.has("deadeye") else 0),
		"life": reach / vel.length(), "kb": data.knockback, "burn": data.get("burn", 0.0), "slow": data.get("slow", 0.0), "color": data.color, "hit": {}, "data": data})

func _update_projectiles(delta: float) -> void:
	for p in projectiles.duplicate():
		p.pos += p.vel * delta
		p.life -= delta
		if p.life <= 0:
			projectiles.erase(p)
			continue
		for e in enemies:
			if not is_instance_valid(e) or e.dead or p.hit.has(e):
				continue
			if p.pos.distance_squared_to(e.global_position + Vector2(0, -10)) < pow(e.d.radius + 5, 2):
				p.hit[e] = true
				var dir: Vector2 = p.vel.normalized()
				if _hit(e, p.dmg, p.cls, dir, p.kb, p.data):
					if p.burn > 0:
						e.apply_burn(p.burn + player.stats.elemental * 0.5, 2.0)
					if p.slow > 0 and is_instance_valid(e):
						e.apply_slow(p.slow, 1.5)
					p.pierce -= 1
				else:
					p.pierce = -1  # blocked by a shield
				if p.pierce < 0:
					projectiles.erase(p)
					break

func spawn_grenade(from: Vector2, to: Vector2, dmg: float, data: Dictionary) -> void:
	grenades.append({"from": from, "to": to, "t": 0.0, "dur": 0.75, "dmg": dmg, "data": data})

func _update_grenades(delta: float) -> void:
	for g in grenades.duplicate():
		g.t += delta / g.dur
		if g.t >= 1.0:
			grenades.erase(g)
			var blast: float = g.data.blast
			rings.append({"pos": g.to, "r": 10.0, "max": blast, "color": Color(1, 0.6, 0.2), "t": 1.0})
			_sparks(g.to, Color(1, 0.7, 0.3), 16)
			Audio.play("explode", 0.15, -4.0)
			shake(4)
			for e in enemies.duplicate():
				if is_instance_valid(e) and not e.dead and e.global_position.distance_to(g.to) < blast + e.d.radius:
					_hit(e, g.dmg, g.data["class"], (e.global_position - g.to).normalized(), g.data.knockback, g.data)

## Exploding blobs: hurt the player AND other blobs - lure them into crowds.
func explosion(pos: Vector2, radius: float, dmg: float, from_enemy: bool) -> void:
	rings.append({"pos": pos, "r": 10.0, "max": radius, "color": Color(1, 0.5, 0.1), "t": 1.0})
	_sparks(pos, Color(1, 0.6, 0.2), 24)
	Audio.play("explode", 0.1)
	shake(7)
	if from_enemy and player.global_position.distance_to(pos) < radius:
		player.take_damage(dmg)
	for e in enemies.duplicate():
		if is_instance_valid(e) and not e.dead and e.global_position.distance_to(pos) < radius:
			e.take_hit(dmg * 3.0, "elemental", (e.global_position - pos).normalized(), 400)

func cast_ability(p: Node2D, ab: Dictionary, echo := false) -> void:
	if state != "wave":
		return
	paths.on_ability(ab, echo)
	var dmg: float = ab.damage + p.stats.get(ab.scale, 0.0) * 2.0
	dmg *= 1.0 + p.stats.damage / 100.0
	Audio.play({"Shockwave": "shockwave", "Frost Nova": "frost", "Volley": "volley"}[ab.name], 0.05)
	match ab.name:
		"Shockwave", "Frost Nova":
			var col := Color(1, 0.9, 0.6) if ab.name == "Shockwave" else Color(0.6, 0.85, 1)
			rings.append({"pos": p.global_position, "r": 10.0, "max": ab.radius, "color": col, "t": 1.0})
			shake(3)
			for e in enemies.duplicate():
				if is_instance_valid(e) and not e.dead and e.global_position.distance_to(p.global_position) < ab.radius:
					var dir: Vector2 = (e.global_position - p.global_position).normalized()
					_hit(e, dmg, ab.scale, dir, ab.get("knockback", 100.0))
					if ab.has("slow") and is_instance_valid(e):
						e.apply_slow(ab.slow, ab.slow_time)
		"Volley":
			var data := {"class": "ranged", "knockback": 80, "pierce": 1, "color": Color(0.8, 1, 0.6)}
			for i in ab.count:
				spawn_projectile(p.global_position + Vector2(0, -10), Vector2(700, 0).rotated(TAU * i / ab.count), dmg, data, 450)

func _contact_damage() -> void:
	for e in enemies:
		if is_instance_valid(e) and not e.dead and e.z < 20 and e.d.contact > 0:
			if e.global_position.distance_to(player.global_position) < e.d.radius + player.HITBOX:
				if player.invuln <= 0:
					paths.on_touched(e)
				player.take_damage(e.d.contact + floor(wave / 3.0))

func _on_bullet_hit(body: Node, _i: int, _b: Dictionary, _l: int, _a: Area2D) -> void:
	if body == player:
		player.take_damage(1 + floor(wave / 4.0))

func on_enemy_killed(e: Node2D) -> void:
	kills += 1
	paths.on_kill(e)
	combo += 1
	combo_t = 2.5
	if combo % 25 == 0:  # streak reward
		var bonus := 5 + wave * 3
		money += bonus
		popup(player.global_position + Vector2(0, -70), "%d streak!  +%d$" % [combo, bonus], Color(1, 0.8, 0.4), 1.4)
		Audio.play("coin", 0.0, 6.0)
	if e.d.mass >= 4.0:
		hitstop(0.07)
		shake(5)
	Audio.play("splat", 0.2)
	Audio.play("coin", 0.05)
	var greed: float = player.trait_data.get("greed", 0.0)
	var loot := 4 if e.elite else 1
	var gain := int(round(e.d.money * loot * (1.0 + greed) * (1.0 + wave * 0.05)))
	money += gain   # money arrives automatically on kill
	popup(e.global_position + Vector2(10, -30), "+%d$" % gain, Color(1, 0.85, 0.3), 0.7)
	for i in e.d.xp * loot:
		pickups.append({"pos": e.global_position, "z": 0.0, "vz": randf_range(150, 260),
			"vel": Vector2(randf_range(-90, 90), randf_range(-90, 90)), "kind": "xp", "value": 1.0})
	var el_v = GameData.ENEMY_ELEMENT.get(e.type, "earth")
	var el: String = el_v.pick_random() if el_v is Array else el_v
	var n_ess := 5 if e.elite else (1 if randf() < GameData.ESSENCE_DROP else 0)
	for i in n_ess:
		pickups.append({"pos": e.global_position, "z": 0.0, "vz": randf_range(180, 280),
			"vel": Vector2(randf_range(-110, 110), randf_range(-110, 110)), "kind": "ess", "el": el, "value": 1.0})
	if randf() < (GameData.ELITE_GEAR_DROP if e.elite else GameData.GEAR_DROP + wave * 0.001):
		var g: Dictionary = essence.roll_gear()
		pickups.append({"pos": e.global_position, "z": 0.0, "vz": 380.0, "vel": Vector2.ZERO, "kind": "gear", "gear": g, "value": 1.0})
		popup(e.global_position + Vector2(0, -40), "Loot!", GameData.TIER_COLORS[g.rarity], 1.0, 16)
		rings.append({"pos": e.global_position, "r": 6.0, "max": 60.0, "color": GameData.TIER_COLORS[g.rarity], "t": 1.0})
	splats.append({"pos": e.global_position, "color": blob_colors.get(e.type, Color.GREEN), "r": e.d.radius * randf_range(1.0, 1.6), "rot": randf() * TAU, "a": 0.55})
	if splats.size() > 160:
		splats.pop_front()
	_sparks(e.global_position + Vector2(0, -8), blob_colors.get(e.type, Color.GREEN), 10)

# ================================================================ pickups

func _update_pickups(delta: float) -> void:
	var pr: float = player.stats.pickup
	for p in pickups.duplicate():
		# Pop out with a little bounce (height z + gravity), then get magnetised.
		if p.z > 0 or p.vz > 0:
			p.vz -= 900 * delta
			p.z = max(0.0, p.z + p.vz * delta)
			if p.z == 0.0:
				p.vz = -p.vz * 0.35 if absf(p.vz) > 60 else 0.0
			p.pos += p.vel * delta
			p.vel *= 0.92
		var dist: float = p.pos.distance_to(player.global_position)
		if dist < pr:
			p.pos = p.pos.move_toward(player.global_position, delta * (300 + (pr - dist) * 6))
			if randf() < 0.3:  # sparkly trail while it flies to you
				particles.append({"pos": p.pos + Vector2(0, -10), "vel": Vector2.ZERO, "t": 0.3, "color": Color(0.5, 0.95, 1), "size": 1.5})
		if dist < 16:
			pickups.erase(p)
			_collect(p)

func _collect(p: Dictionary) -> void:
	if p.kind == "ess":
		essence.add(p.el, 1)
		Audio.play("shard", 0.1, -6.0)
		return
	if p.kind == "gear":
		essence.take_gear(p.gear)
		return
	if p.kind == "xp":
		if state == "wave":
			shard_streak = shard_streak + 1 if Time.get_ticks_msec() - last_shard_ms < 400 else 0
			last_shard_ms = Time.get_ticks_msec()
			Audio.play("shard", 0.0, 0.0, shard_streak)
		paths.on_collect_shard()
		xp += p.value * (1.0 + player.trait_data.get("scholar", 0.0) + paths.xp_bonus())
		while xp >= xp_needed():
			xp -= xp_needed()
			level += 1
			pending_levels += 1
			Audio.play("levelup", 0.0)
			rings.append({"pos": player.global_position, "r": 10.0, "max": 160.0, "color": Color(0.5, 1, 1), "t": 1.0})
			popup(player.global_position + Vector2(0, -50), "LEVEL UP!", Color(0.5, 1, 1), 1.2)
			_sparks(player.global_position, Color(0.5, 1, 1), 20)

func xp_needed() -> float:
	return 8.0 + level * 5.0

# ================================================================ zones

func _update_zones(delta: float) -> void:
	for z in zones:
		if z.done:
			continue
		var zd: Dictionary = GameData.ZONES[z.type]
		var inside: bool = player.global_position.distance_to(z.pos) < 110
		if inside:
			z.progress += delta / zd.time
			# Defend: blobs pour in from around the circle while you capture.
			z.spawn_acc += delta * (1.2 + wave * 0.3)
			while z.spawn_acc >= 1.0:
				z.spawn_acc -= 1.0
				var p: Vector2 = z.pos + Vector2(randf_range(320, 450), 0).rotated(randf() * TAU)
				telegraphs.append({"pos": p.clamp(Vector2(60, 60), ARENA.size - Vector2(60, 60)), "t": 0.8, "type": _pick_enemy()})
		else:
			z.progress = max(0.0, z.progress - delta / zd.time * 0.5)
		if z.progress >= 1.0:
			z.done = true
			_zone_reward(z)

func _zone_reward(z: Dictionary) -> void:
	var zd: Dictionary = GameData.ZONES[z.type]
	rings.append({"pos": z.pos, "r": 20.0, "max": 260.0, "color": zd.color, "t": 1.0})
	_sparks(z.pos, zd.color, 40)
	Audio.play("capture", 0.0)
	match z.type:
		"forge":
			var best := "melee"
			for c in ["ranged", "elemental"]:
				if player.class_mult(c) > player.class_mult(best):
					best = c
			player.add_stats({best: 3})
		"shrine":
			player.add_stats({"max_hp": 3})
			player.hp = player.stats.max_hp
		"vault":
			money += 25 + wave * 10
		"library":
			pending_levels += 1
		"armory":
			add_weapon(GameData.WEAPONS.keys().pick_random(), 1 if wave < 4 else 2)
	popup(z.pos + Vector2(0, -80), "%s captured!  %s" % [zd.name, zd.reward], zd.color, 2.5)

# ================================================================ weapons / shop

func add_weapon(id: String, tier: int) -> bool:
	for w in player.weapons:   # merge: two of the same weapon + tier -> next tier
		if w.id == id and w.tier == tier and tier < 4:
			w.tier += 1
			popup(player.global_position + Vector2(0, -40), "%s -> Tier %d" % [w.data.name, w.tier], GameData.TIER_COLORS[w.tier - 1])
			return true
	if player.weapons.size() >= GameData.MAX_WEAPONS:
		return false
	var w := WeaponScript.new()
	w.setup(id, tier)
	w.player = player
	w.game = self
	w.top_level = true
	w.z_index = 5
	player.weapons.append(w)
	for i in player.weapons.size():
		player.weapons[i].slot = i
	add_child(w)
	w.global_position = player.global_position
	return true

# ================================================================ menus

func _close_menu() -> void:
	if menu:
		menu.queue_free()
		menu = null

func _make_menu(title: String, subtitle: String) -> VBoxContainer:
	_close_menu()
	menu = CenterContainer.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(menu)
	var panel := PanelContainer.new()
	menu.add_child(panel)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.08, 0.92)
	sb.border_color = Color(0.5, 0.8, 0.6, 0.6)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 28)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	if subtitle != "":
		var s := Label.new()
		s.text = subtitle
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.modulate = Color(0.8, 0.9, 0.85)
		box.add_child(s)
	return box

func _button(box: Container, text: String, cb: Callable, enabled := true) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(420, 0)
	b.pressed.connect(func(): Audio.play("click", 0.05))
	b.pressed.connect(cb)
	box.add_child(b)
	if box.get_children().filter(func(c): return c is Button and not c.disabled).size() == 1 and enabled:
		b.call_deferred("grab_focus")  # first usable button gets keyboard focus
	return b

func _menu_character() -> void:
	get_tree().paused = true
	var box := _make_menu("Choose your hero", "Arrows + Enter, or click")
	for id in GameData.CHARACTERS:
		var c: Dictionary = GameData.CHARACTERS[id]
		_button(box, "%s\n%s" % [c.name, c.desc], func(): _start_run(id); _menu_race())

func _menu_race() -> void:
	var box := _make_menu("Choose your race", "Some paths only open for one race")
	for id in GameData.RACES:
		var r: Dictionary = GameData.RACES[id]
		_button(box, "%s\n%s" % [r.name, r.desc], func(): paths.set_race(id); _menu_affinity())

func _menu_affinity() -> void:
	var box := _make_menu("Choose an affinity", "Your element. It adds an effect to your hits")
	for id in GameData.AFFINITIES:
		var a: Dictionary = GameData.AFFINITIES[id]
		_button(box, "%s\n%s" % [a.name, a.desc], func(): paths.set_affinity(id); _menu_trait())

## A path opens when your stats (and race / affinity / trait / hero) match.
func _menu_path() -> void:
	var box := _make_menu("A path opens!", "Your build unlocked something. Pick one (%d/%d paths)" % [paths.owned.size() + 1, GameData.MAX_PATHS])
	var ids: Array = paths.ready_list()
	ids.shuffle()
	for id in ids.slice(0, 3):
		var p: Dictionary = GameData.PATHS[id]
		_button(box, "%s\n%s" % [p.name, p.desc], func(): paths.unlock(id); _after_wave_menus())
	_button(box, "Skip for now", _after_wave_menus)

func _menu_trait() -> void:
	var box := _make_menu("Choose a trait", "Every trait has an upside and a downside")
	for id in GameData.TRAITS:
		var t: Dictionary = GameData.TRAITS[id]
		_button(box, "%s\n%s" % [t.name, t.desc], func(): _apply_trait(id))

func _menu_level_up() -> void:
	var box := _make_menu("Level up!", "Pick one")
	var picks := GameData.LEVEL_UPS.duplicate()
	picks.shuffle()
	for i in (5 if paths.race == "human" else 4):
		var up: Dictionary = picks[i]
		var k: String = up.keys()[0]
		_button(box, "+%s %s" % [str(up[k]), GameData.STAT_NAMES[k]], func(): player.add_stats(up); _after_wave_menus())

## Between waves: spend essences on skills and imbues, equip found gear.
func _menu_altar(note := "") -> void:
	var e = essence
	var line := "   ".join(e.ess.keys().map(func(k): return "%s %d" % [GameData.ELEMENTS[k].name, e.ess[k]]))
	var box := _make_menu("Druid's altar  -  wave %d done" % wave, line + "     %d$" % money + _paths_line())
	if note != "":
		var l := Label.new()
		l.text = note
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.modulate = Color(1, 0.9, 0.6)
		box.add_child(l)
	for i in e.pack.size():
		var g: Dictionary = e.pack[i]
		_button(box, "Found: %s (Tier %d)  -  equip or salvage" % [e.gear_name(g), g.tier], _menu_gear.bind(i))
	for id in GameData.SKILLS:
		if not e.visible_skill(id):
			continue
		var sk: Dictionary = GameData.SKILLS[id]
		var r: int = e.skills.get(id, 0)
		if r >= GameData.SKILL_MAX_RANK:
			continue
		var price := " + ".join(sk.els.map(func(el): return "%d %s" % [e.cost(id), GameData.ELEMENTS[el].name]))
		var head = ("Learn " if r == 0 else "Rank %d: " % (r + 1)) + sk.name + ("  (fusion)" if sk.els.size() > 1 else "")
		_button(box, "%s  -  %s\n%s" % [head, price, sk.desc], func(): e.learn(id); _menu_altar("%s learned!" % sk.name), e.can_learn(id))
	_button(box, "Imbue a weapon with an element", _menu_imbue)
	var cache := 20 + wave * 6
	_button(box, "Open a mystery cache  -  %d$" % cache, _open_cache.bind(cache), money >= cache)
	_button(box, "Start wave %d  >" % (wave + 1), _next_wave)

func _menu_gear(i: int) -> void:
	var g: Dictionary = essence.pack[i]
	var w: Dictionary = GameData.WEAPONS[g.id]
	var box := _make_menu(essence.gear_name(g), "%s, Tier %d, %d damage" % [w["class"], g.tier, w.damage[g.tier - 1]])
	if player.weapons.size() < GameData.MAX_WEAPONS or player.weapons.any(func(o): return o.id == g.id and o.tier == g.tier and g.tier < 4):
		_button(box, "Equip", _equip_gear.bind(i, -1))
	else:
		for slot in player.weapons.size():
			var old: Node2D = player.weapons[slot]
			_button(box, "Swap for %s T%d (it gets salvaged)" % [old.data.name, old.tier], _equip_gear.bind(i, slot))
	_button(box, "Salvage into %d random essence" % (3 * g.tier), func(): essence.salvage(g); essence.pack.remove_at(i); _menu_altar("Salvaged"))
	_button(box, "Back", _menu_altar)

func _open_cache(price: int) -> void:
	money -= price
	var g: Dictionary = essence.roll_gear()
	essence.take_gear(g)
	var extra: String = "  (" + essence.stats_text(g.stats) + ")" if g.type == "charm" else ""
	_menu_altar("The cache held: %s%s" % [essence.gear_name(g), extra])

## slot -1 = free hand (or merge); otherwise the old weapon there is salvaged.
func _equip_gear(i: int, slot: int) -> void:
	var g: Dictionary = essence.pack[i]
	essence.pack.remove_at(i)
	if slot >= 0:
		var old: Node2D = player.weapons[slot]
		essence.salvage({"tier": old.tier})
		player.weapons.remove_at(slot)
		old.queue_free()
	add_weapon(g.id, g.tier)
	_menu_altar("Equipped %s" % essence.gear_name(g))

func _menu_imbue() -> void:
	var box := _make_menu("Imbue a weapon", "Same element again = stronger (max rank 3). A new element replaces the old one")
	for w in player.weapons:
		for el in GameData.ELEMENTS:
			var c: int = essence.imbue_cost(w, el)
			if c > 1000:
				continue
			var now := " (rank %d)" % w.data.imbue_rank if w.data.get("imbue", "") == el else ""
			_button(box, "%s T%d + %s%s  -  %d %s\n%s" % [w.data.name, w.tier, GameData.ELEMENTS[el].name, now, c, GameData.ELEMENTS[el].name, GameData.IMBUE_DESC[el]],
				func(): essence.imbue(w, el); _menu_altar("%s is now imbued with %s" % [w.data.name, GameData.ELEMENTS[el].name]), essence.ess[el] >= c)
	_button(box, "Back", _menu_altar)

func _paths_line() -> String:
	var s := ""
	if not paths.owned.is_empty():
		s += "\nYour paths: " + ", ".join(paths.owned.map(func(id): return GameData.PATHS[id].name))
	var h: String = paths.hints(2)
	if h != "" and paths.owned.size() < GameData.MAX_PATHS:
		s += "\nCloser to: " + h
	return s

func _on_player_died() -> void:
	state = "dead"
	get_tree().paused = true
	best_combo = max(best_combo, combo)
	var c: Dictionary = GameData.CHARACTERS[player.char_id]
	var build := "%s %s, %s affinity, %s" % [GameData.RACES[paths.race].name, c.name,
		GameData.AFFINITIES[paths.affinity].name, GameData.TRAITS[trait_id].name]
	var path_names: String = ", ".join(paths.owned.map(func(id): return GameData.PATHS[id].name))
	var box := _make_menu("You were blobbed", "%s\nWave %d   Level %d   Kills %d   Best combo %d\nPaths: %s" % [
		build, wave, level, kills, best_combo, path_names if path_names != "" else "none yet"])
	_button(box, "Try again", func(): quick_start = true; _restart())
	_button(box, "Title screen", _restart)

func _restart() -> void:
	get_tree().paused = false
	Spawning.change_scene_to_file("res://main.tscn")

# ================================================================ title, pause, settings

func _menu_title() -> void:
	state = "title"
	get_tree().paused = false
	if not camera.is_inside_tree():
		world.add_child(camera)   # drifts over the forest until a run starts
		camera.global_position = GameData.ARENA_SIZE / 2
		camera.make_current()
	var box := _make_menu(TITLE, "The forest is restless.")
	box.get_child(0).add_theme_font_size_override("font_size", 52)
	_button(box, "Play", func(): state = "select"; _menu_character())
	_button(box, "Settings", _menu_settings.bind(_menu_title))

func _process(delta: float) -> void:
	if state == "title" and camera.get_parent() == world:
		var t := Time.get_ticks_msec() / 1000.0
		camera.global_position += Vector2(cos(t * 0.13), sin(t * 0.09)) * 30.0 * delta

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and state == "wave" and menu == null and not get_tree().paused:
		_menu_pause()

func _menu_pause() -> void:
	get_tree().paused = true
	var box := _make_menu("Paused", "Wave %d" % wave)
	_button(box, "Resume", func(): _close_menu(); get_tree().paused = false)
	_button(box, "Settings", _menu_settings.bind(_menu_pause))
	_button(box, "Quit to title", _restart)

func _menu_settings(back: Callable) -> void:
	var box := _make_menu("Settings", "Arrows or stick to change")
	for key in ["music", "sfx"]:
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = "Music" if key == "music" else "Sounds"
		l.custom_minimum_size.x = 90
		row.add_child(l)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = settings[key]
		sl.custom_minimum_size.x = 260
		sl.focus_mode = Control.FOCUS_ALL
		sl.value_changed.connect(func(v): settings[key] = v; _apply_settings())
		row.add_child(sl)
		box.add_child(row)
		if key == "music":
			sl.call_deferred("grab_focus")
	var cb := CheckButton.new()
	cb.text = "Screen shake"
	cb.button_pressed = settings.shake
	cb.toggled.connect(func(on): settings.shake = on; _apply_settings())
	box.add_child(cb)
	_button(box, "Back", func(): _save_settings(); back.call())

func _apply_settings() -> void:
	for key in ["music", "sfx"]:
		var bus := AudioServer.get_bus_index("Music" if key == "music" else "SFX")
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(settings[key], 0.0001)) + (-6.0 if key == "music" else 0.0))
	if not settings.shake:
		shake_amt = 0.0

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		for k in settings:
			settings[k] = cfg.get_value("settings", k, settings[k])
	_apply_settings()

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in settings:
		cfg.set_value("settings", k, settings[k])
	cfg.save(SETTINGS_PATH)

# ================================================================ fx

func shake(amount: float) -> void:
	if not settings.shake:
		return
	shake_amt = max(shake_amt, amount)

func popup(pos: Vector2, text: String, color := Color.WHITE, time := 0.8, size := 14, key := 0) -> Dictionary:
	var p := {"pos": pos, "text": text, "color": color, "t": time, "max": time, "vy": -90.0, "size": size, "key": key, "val": 0.0}
	popups.append(p)
	return p

## Damage numbers hop up and fall; rapid hits on one blob add into one number.
func damage_number(e: Node2D, dmg: float, crit: bool) -> void:
	var key := e.get_instance_id()
	for p in popups:
		if p.key == key and p.max - p.t < 0.25 and not crit:
			p.val += dmg
			p.text = str(int(p.val))
			p.t = p.max
			p.size = min(22, 14 + int(p.val / 15.0))
			return
	var p := popup(e.global_position + Vector2(randf_range(-8, 8), -24), str(int(dmg)) + ("!" if crit else ""),
		Color(1, 0.85, 0.25) if crit else Color.WHITE, 0.7, 20 if crit else 14, 0 if crit else key)
	p.val = dmg
	p.vy = -140.0 if crit else -100.0

## Freeze-frame for a heartbeat on big moments. Uses real time, not game time.
func hitstop(t: float) -> void:
	if Engine.time_scale < 1.0:
		return
	Engine.time_scale = 0.05
	get_tree().create_timer(t, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

## Squash the dead blob flat, then burst it into droplets that land as splats.
func death_pop(tex: Texture2D, pos: Vector2, radius: float) -> void:
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.global_position = pos
	ghost.z_index = 30
	add_child(ghost)
	var tw := ghost.create_tween()
	tw.tween_property(ghost, "scale", Vector2(1.5, 0.5), 0.07)
	tw.tween_property(ghost, "scale", Vector2(0.2, 1.6), 0.06)
	tw.parallel().tween_property(ghost, "modulate:a", 0.0, 0.06)
	tw.tween_callback(ghost.queue_free)
	var img_col: Color = tex.get_image().get_pixel(tex.get_width() / 2, tex.get_height() / 2 + 2)
	for i in int(4 + radius / 5):
		droplets.append({"pos": pos + Vector2(0, radius * 0.5), "z": 6.0, "vz": randf_range(120, 280),
			"vel": Vector2(randf_range(50, 170), 0).rotated(randf() * TAU), "color": img_col, "r": randf_range(2, 4.5)})

func _update_combo(delta: float) -> void:
	combo_t -= delta
	if combo_t <= 0 and combo > 0:
		best_combo = max(best_combo, combo)
		combo = 0

func _update_heartbeat(delta: float) -> void:
	if player.hp > player.stats.max_hp * 0.3:
		heart_t = 0.0
		return
	heart_t -= delta
	if heart_t <= 0:
		heart_t = 0.9
		Audio.play("heartbeat", 0.0)

func _sparks(pos: Vector2, color: Color, n: int) -> void:
	for i in n:
		particles.append({"pos": pos, "vel": Vector2(randf_range(60, 260), 0).rotated(randf() * TAU), "t": randf_range(0.3, 0.6), "color": color, "size": randf_range(2, 4)})

func _update_fx(delta: float) -> void:
	for p in particles:
		p.pos += p.vel * delta
		p.vel *= 0.9
		p.t -= delta
	particles = particles.filter(func(p): return p.t > 0)
	for p in popups:
		p.vy += 260 * delta   # hop up, then settle
		p.pos.y += min(p.vy, 10.0) * delta
		p.t -= delta
	popups = popups.filter(func(p): return p.t > 0)
	for r in rings:
		r.r = lerpf(r.r, r.max, delta * 10)
		r.t -= delta * 2.5
	rings = rings.filter(func(r): return r.t > 0)
	for s in splats:
		s.a = max(0.0, s.a - delta * 0.01)
	for d in droplets:
		d.vz -= 900 * delta
		d.z += d.vz * delta
		d.pos += d.vel * delta
		if d.z <= 0:
			splats.append({"pos": d.pos, "color": d.color, "r": d.r * 1.6, "rot": randf() * TAU, "a": 0.5})
	droplets = droplets.filter(func(d): return d.z > 0)
	while splats.size() > 260:
		splats.pop_front()
	ground_fx.queue_redraw()
	top_fx.queue_redraw()
	glow_fx.queue_redraw()
	hud.queue_redraw()

func _draw_ground_fx() -> void:
	for s in splats:
		ground_fx.draw_set_transform(s.pos, s.rot, Vector2(1, 0.6))
		ground_fx.draw_circle(Vector2.ZERO, s.r, Color(s.color, s.a))
		ground_fx.draw_circle(Vector2(s.r * 0.9, 0), s.r * 0.3, Color(s.color, s.a))
	ground_fx.draw_set_transform(Vector2.ZERO)
	var t := Time.get_ticks_msec() / 1000.0
	for z in zones:
		var zd: Dictionary = GameData.ZONES[z.type]
		var c: Color = zd.color
		var a := 0.15 if z.done else 0.35 + sin(t * 2.0) * 0.1
		ground_fx.draw_set_transform(z.pos, 0, Vector2(1, 0.75))  # tilted circle = perspective
		ground_fx.draw_circle(Vector2.ZERO, 110, Color(c, a * 0.4))
		ground_fx.draw_arc(Vector2.ZERO, 110, t * 0.3, t * 0.3 + TAU, 64, Color(c, a + 0.2), 3)
		if z.progress > 0 and not z.done:
			ground_fx.draw_arc(Vector2.ZERO, 120, -PI / 2, -PI / 2 + TAU * z.progress, 64, Color(c, 0.9), 8)
		ground_fx.draw_set_transform(Vector2.ZERO)
	for tg in telegraphs:
		var k: float = 1.0 - tg.t / 0.9
		ground_fx.draw_set_transform(tg.pos, 0, Vector2(1, 0.6))
		ground_fx.draw_circle(Vector2.ZERO, 16 * k, Color(1, 0.3, 0.3, 0.35))
		ground_fx.draw_arc(Vector2.ZERO, 18, 0, TAU, 20, Color(1, 0.4, 0.4, 0.7), 2)
		ground_fx.draw_set_transform(Vector2.ZERO)
	var shard := preload("res://assets/shard.png")
	var shadow := preload("res://assets/shadow.png")
	for p in pickups:
		ground_fx.draw_texture_rect(shadow, Rect2(p.pos - Vector2(8, 3), Vector2(16, 6)), false)
		ground_fx.draw_texture(shard, p.pos - Vector2(7, 17 + p.z + sin(t * 4 + p.pos.x) * 2))

func _draw_glow_fx() -> void:
	var glow := preload("res://assets/glow.png")
	if paths:
		paths.draw_glow(glow_fx)
	for p in projectiles:
		glow_fx.draw_line(p.pos, p.pos - p.vel * 0.03, Color(p.color, 0.35), 4)
		glow_fx.draw_texture_rect(glow, Rect2(p.pos - Vector2(12, 12), Vector2(24, 24)), false, p.color)
	for p in particles:
		var sz: float = p.size * 2.5
		glow_fx.draw_texture_rect(glow, Rect2(p.pos - Vector2.ONE * sz / 2, Vector2.ONE * sz), false, Color(p.color, p.t * 1.6))

func _draw_top_fx() -> void:
	var shadow := preload("res://assets/shadow.png")
	for g in grenades:
		var ground: Vector2 = g.from.lerp(g.to, g.t)
		var h: float = sin(g.t * PI) * 120.0
		top_fx.draw_texture_rect(shadow, Rect2(ground - Vector2(10, 4), Vector2(20, 8)), false, Color(1, 1, 1, 1 - h / 200))
		top_fx.draw_circle(ground - Vector2(0, h), 6, Color(0.3, 0.3, 0.3))
		top_fx.draw_circle(ground - Vector2(1, h + 2), 3, g.data.color)
	for d in droplets:
		top_fx.draw_circle(d.pos - Vector2(0, d.z), d.r, d.color)
		top_fx.draw_circle(d.pos - Vector2(d.r * 0.3, d.z + d.r * 0.3), d.r * 0.35, Color(1, 1, 1, 0.5))
	for r in rings:
		top_fx.draw_set_transform(r.pos, 0, Vector2(1, 0.75))
		top_fx.draw_arc(Vector2.ZERO, r.r, 0, TAU, 48, Color(r.color, r.t), 6 * r.t + 1)
		top_fx.draw_circle(Vector2.ZERO, r.r, Color(r.color, r.t * 0.15))
		top_fx.draw_set_transform(Vector2.ZERO)
	var font := ThemeDB.fallback_font
	for p in popups:
		var a: float = min(1.0, p.t / p.max * 2.0)
		var w := 80.0 if p.text.length() < 8 else 400.0
		var at: Vector2 = p.pos - Vector2(w / 2, 0)
		top_fx.draw_string_outline(font, at, p.text, HORIZONTAL_ALIGNMENT_CENTER, w, p.size, 4, Color(0, 0, 0, a * 0.8))
		top_fx.draw_string(font, at, p.text, HORIZONTAL_ALIGNMENT_CENTER, w, p.size, Color(p.color, a))
	if player and player.trait_data.has("bubble") and player.bubble_cd <= 0:
		top_fx.draw_arc(player.global_position + Vector2(0, -14), 22, 0, TAU, 32, Color(0.6, 0.9, 1, 0.6), 2)

func _draw_hud() -> void:
	if player == null:
		return
	var vs0 := hud.size
	# Low HP: soft red pulse at the screen edges.
	if player.hp <= player.stats.max_hp * 0.3 and state == "wave":
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU / 0.9)
		for k in 6:
			var m := 10.0 + k * 14.0
			hud.draw_rect(Rect2(Vector2.ZERO, vs0).grow(-m), Color(0.9, 0.1, 0.15, (0.07 - k * 0.01) * (0.5 + pulse)), false, 14.0)
	# Combo counter
	if combo >= 5 and state == "wave":
		var f2 := ThemeDB.fallback_font
		var sz = 18 + min(combo, 60) / 4
		hud.draw_string_outline(f2, Vector2(0, 74), "%d combo" % combo, HORIZONTAL_ALIGNMENT_CENTER, vs0.x, sz, 5, Color(0, 0, 0, 0.6))
		hud.draw_string(f2, Vector2(0, 74), "%d combo" % combo, HORIZONTAL_ALIGNMENT_CENTER, vs0.x, sz, Color(1, 0.85, 0.5, clamp(combo_t, 0.0, 1.0)))
	var font := ThemeDB.fallback_font
	var vs := hud.size
	# HP bar
	hud.draw_rect(Rect2(16, 16, 240, 18), Color(0, 0, 0, 0.5))
	hud.draw_rect(Rect2(16, 16, 240 * max(0.0, player.hp) / player.stats.max_hp, 18), Color(0.85, 0.25, 0.3))
	hud.draw_string(font, Vector2(22, 30), "%d / %d" % [ceil(max(0.0, player.hp)), player.stats.max_hp], HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	# XP bar
	hud.draw_rect(Rect2(16, 38, 240, 8), Color(0, 0, 0, 0.5))
	hud.draw_rect(Rect2(16, 38, 240 * xp / xp_needed(), 8), Color(0.4, 0.9, 1))
	hud.draw_string(font, Vector2(16, 64), "Lv %d    %d$    Kills %d" % [level, money, kills], HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
	# Dash + ability cooldowns
	var dash_ready: float = 1.0 - clamp(player.dash_cd / player.stats.dash_cd, 0.0, 1.0)
	var ab_ready: float = 1.0 - clamp(player.ability_cd / player.ability.cooldown, 0.0, 1.0)
	hud.draw_string(font, Vector2(16, 86), "Dash", HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	hud.draw_rect(Rect2(60, 78, 80 * dash_ready, 6), Color(0.6, 1, 0.8))
	hud.draw_string(font, Vector2(16, 102), player.ability.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	hud.draw_rect(Rect2(100, 94, 80 * ab_ready, 6), Color(1, 0.9, 0.5))
	# Essences
	var ex := 16.0
	for el in essence.ess:
		hud.draw_circle(Vector2(ex + 5, 117), 5, GameData.ELEMENTS[el].color)
		hud.draw_string(font, Vector2(ex + 14, 122), str(essence.ess[el]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		ex += 52
	var sy := 140.0
	for id in essence.skills:
		hud.draw_string(font, Vector2(16, sy), "%s %s" % [GameData.SKILLS[id].name, "I".repeat(essence.skills[id])], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GameData.ELEMENTS[GameData.SKILLS[id].els[0]].color)
		sy += 14
	# Wave timer
	if state == "wave":
		hud.draw_string(font, Vector2(0, 40), "Wave %d   %d" % [wave, ceil(wave_len - wave_time)], HORIZONTAL_ALIGNMENT_CENTER, vs.x, 26)
	# Weapons
	var x := 16.0
	for w in player.weapons:
		hud.draw_rect(Rect2(x, vs.y - 44, 120, 28), Color(0, 0, 0, 0.5))
		hud.draw_rect(Rect2(x, vs.y - 44, 4, 28), GameData.TIER_COLORS[w.tier - 1])
		hud.draw_string(font, Vector2(x + 10, vs.y - 25), "%s T%d" % [w.data.name, w.tier], HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		if w.data.has("imbue"):
			hud.draw_circle(Vector2(x + 110, vs.y - 30), 4, GameData.ELEMENTS[w.data.imbue].color)
		x += 126
	# Minimap
	var mm := Rect2(vs.x - 176, 16, 160, 160)
	hud.draw_rect(mm, Color(0, 0, 0, 0.45))
	var k := mm.size.x / ARENA.size.x
	for z in zones:
		hud.draw_circle(mm.position + z.pos * k, 6, Color(GameData.ZONES[z.type].color, 0.35 if z.done else 0.9))
	for e in enemies:
		if is_instance_valid(e):
			hud.draw_rect(Rect2(mm.position + e.global_position * k, Vector2(2, 2)), Color(1, 0.4, 0.4, 0.8))
	hud.draw_circle(mm.position + player.global_position * k, 3, Color.WHITE)
	# Arrows at the screen edge pointing to zones you haven't taken yet.
	var center := vs / 2
	for z in zones:
		if z.done:
			continue
		var rel: Vector2 = (z.pos - player.global_position)
		if view3d:  # where the zone lands on screen through the 3D camera
			rel = view3d.cam.unproject_position(view3d.v3(z.pos)) - center
		if absf(rel.x) < vs.x / 2 - 40 and absf(rel.y) < vs.y / 2 - 40:
			continue
		var dir := rel.normalized()
		var edge: Vector2 = center + dir * min((vs.x / 2 - 40) / max(absf(dir.x), 0.01), (vs.y / 2 - 40) / max(absf(dir.y), 0.01))
		var c: Color = GameData.ZONES[z.type].color
		hud.draw_colored_polygon(PackedVector2Array([edge + dir * 14, edge + dir.orthogonal() * 8, edge - dir.orthogonal() * 8]), c)
		hud.draw_string(font, edge - dir * 22 - Vector2(30, -4), GameData.ZONES[z.type].name, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, c)
