extends Node3D
## 3D view of the 2D game. The game still runs in 2D (positions, physics,
## rules); this node draws it in 3D with an angled camera, a low warm sun,
## a torch on the hero and soft shadows. 1 m = 32 px.
## Everything that comes in big numbers uses MultiMesh (one draw call each).

const S := 1.0 / 32.0
const CAM_PITCH := deg_to_rad(52.0)
const CAM_DIST := 24.0

var game: Node
var cam := Camera3D.new()
var torch := OmniLight3D.new()
var hero := Node3D.new()
var hero_parts: Array = []           # [body, head, hat]
var weapon_nodes := {}               # weapon node -> MeshInstance3D
var labels: Array = []               # Label3D pool for popups
var fx := ImmediateMesh.new()        # rings, zone circles, telegraphs, bolts
var mm := {}                         # name -> MultiMesh
var crystals: Array = []             # [MeshInstance3D, zone]
var blob_col := {}                   # enemy type -> body colour (sampled low, below face marks)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in GameData.ENEMIES:
		var img: Image = load(GameData.ENEMIES[id].texture).get_image()
		blob_col[id] = img.get_pixel(img.get_width() / 2, int(img.get_height() * 0.72))
	_build_env()
	_build_ground()
	_build_static()
	_build_dynamic()
	_build_hero()
	cam.fov = 40.0
	cam.far = 200.0
	add_child(cam)
	cam.make_current()

func v3(p: Vector2, h := 0.0) -> Vector3:
	return Vector3(p.x * S, h, p.y * S)

# ---------------------------------------------------------------- setup

func _mat(col: Color, unshaded := false, vcol := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.vertex_color_use_as_albedo = vcol
	m.roughness = 0.75
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _new_mm(name_: String, mesh: Mesh, mat: Material, count: int, shadows := true) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.mesh = mesh
	m.instance_count = count
	m.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mm[name_] = m
	return m

func _sphere(r: float, rings := 8, seg := 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.rings = rings
	s.radial_segments = seg
	return s

func _build_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.08, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.55, 0.6)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.25, 0.3, 0.28)
	env.fog_density = 0.006
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Low golden sun from the back left: long soft shadows, like late afternoon.
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.82, 0.6)
	sun.light_energy = 0.8
	sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(-35), 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)
	# Hero torch: the warm pool of light D2R is known for.
	torch.light_color = Color(1.0, 0.78, 0.5)
	torch.light_energy = 1.3
	torch.omni_range = 12.0
	torch.omni_attenuation = 1.4
	add_child(torch)
	# Fireflies drifting around the view.
	var ff := CPUParticles3D.new()
	ff.amount = 90
	ff.lifetime = 6.0
	ff.preprocess = 6.0
	ff.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ff.emission_box_extents = Vector3(22, 1.5, 16)
	ff.gravity = Vector3(0, 0.05, 0)
	ff.initial_velocity_min = 0.1
	ff.initial_velocity_max = 0.4
	ff.direction = Vector3(0, 1, 0)
	ff.spread = 180
	ff.mesh = _sphere(0.05, 4, 6)
	var fm := _mat(Color(0.9, 1.0, 0.5) * 2.0, true, false)
	ff.material_override = fm
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0))
	grad.add_point(0.3, Color(1, 1, 1, 1))
	grad.set_color(grad.get_point_count() - 1, Color(1, 1, 1, 0))
	ff.color_ramp = grad
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.vertex_color_use_as_albedo = true
	ff.name = "Fireflies"
	add_child(ff)

func _build_ground() -> void:
	var size: Vector2 = GameData.ARENA_SIZE * S
	var outside := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size + Vector2(60, 60)
	outside.mesh = pm
	var om := StandardMaterial3D.new()
	om.albedo_texture = preload("res://assets/forest_floor.png")
	om.uv1_scale = Vector3(pm.size.x / 8.0, pm.size.y / 8.0, 1)
	om.albedo_color = Color(0.75, 0.75, 0.7)
	om.roughness = 1.0
	outside.material_override = om
	outside.position = Vector3(size.x / 2, -0.02, size.y / 2)
	add_child(outside)
	var inner := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = size
	inner.mesh = gm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = preload("res://assets/ground.png")
	mat.uv1_scale = Vector3(size.x / 8.0, size.y / 8.0, 1)
	mat.roughness = 1.0
	inner.material_override = mat
	inner.position = Vector3(size.x / 2, 0, size.y / 2)
	add_child(inner)

## Reads the 2D world's trees, rocks, grass and crystals and builds 3D versions.
func _build_static() -> void:
	var sprites: Array = []
	_collect_sprites(game.world, sprites)
	var trees := []
	var pines := []
	var rocks := []
	var tufts := []
	var flowers := []
	for s in sprites:
		var path: String = s.texture.resource_path
		var p: Vector2 = s.global_position
		var sc: float = absf(s.scale.y) * 0.8
		if path.ends_with("tree.png"): trees.append([p, sc, s.modulate])
		elif path.ends_with("pine.png"): pines.append([p, sc, s.modulate])
		elif path.ends_with("rock.png"): rocks.append([p, sc])
		elif path.ends_with("tuft.png"): tufts.append([p, sc])
		elif path.contains("flower"): flowers.append([p, sc, path])
	var bark := _mat(Color(0.42, 0.3, 0.2))
	var leaf := _mat(Color(1, 1, 1))
	leaf.roughness = 0.9
	# Round leafy trees: trunk + two puffy canopy balls.
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.28
	trunk.height = 1.6
	trunk.radial_segments = 7
	var t_mm := _new_mm("trunks", trunk, bark, trees.size() + pines.size())
	var c_mm := _new_mm("canopy", _sphere(1.0, 6, 9), leaf, trees.size() * 2)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 8
	var p_mm := _new_mm("pines", cone, leaf, pines.size() * 3)
	var i := 0
	var ci := 0
	for t in trees:
		var sc: float = t[1]
		var dark: float = 1.0 - (1.0 - t[2].r)  # border rows are darker
		var base := v3(t[0])
		t_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sc), base + Vector3(0, 0.8 * sc, 0)))
		t_mm.set_instance_color(i, Color(1, 1, 1))
		i += 1
		var g := Color(0.33, 0.62, 0.3).darkened(randf_range(0.0, 0.25)) * dark
		c_mm.set_instance_transform(ci, Transform3D(Basis().scaled(Vector3(1.5, 1.25, 1.5) * sc), base + Vector3(0, 2.4 * sc, 0)))
		c_mm.set_instance_color(ci, g)
		ci += 1
		c_mm.set_instance_transform(ci, Transform3D(Basis().scaled(Vector3(1.0, 0.9, 1.0) * sc), base + Vector3(0.3, 3.3 * sc, 0.2)))
		c_mm.set_instance_color(ci, g.lightened(0.12))
		ci += 1
	var pi := 0
	for t in pines:
		var sc: float = t[1]
		var dark: float = t[2].r
		var base := v3(t[0])
		t_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(0.8, 0.8, 0.8) * sc), base + Vector3(0, 0.6 * sc, 0)))
		t_mm.set_instance_color(i, Color(1, 1, 1))
		i += 1
		var g := Color(0.2, 0.45, 0.32).darkened(randf_range(0.0, 0.2)) * dark
		for k in 3:
			var w := (1.5 - k * 0.38) * sc
			p_mm.set_instance_transform(pi, Transform3D(Basis().scaled(Vector3(w, 1.6 * sc, w)), base + Vector3(0, (1.6 + k * 1.05) * sc, 0)))
			p_mm.set_instance_color(pi, g.lightened(k * 0.06))
			pi += 1
	t_mm.visible_instance_count = i
	c_mm.visible_instance_count = ci
	p_mm.visible_instance_count = pi
	# Rocks: squashed grey lumps.
	var r_mm := _new_mm("rocks", _sphere(0.8, 5, 7), _mat(Color(1, 1, 1)), rocks.size())
	for k in rocks.size():
		var sc: float = rocks[k][1]
		var b := Basis(Vector3.UP, randf() * TAU).scaled(Vector3(1.2, 0.7, 1.0) * sc)
		r_mm.set_instance_transform(k, Transform3D(b, v3(rocks[k][0], 0.25)))
		r_mm.set_instance_color(k, Color(0.55, 0.57, 0.6).darkened(randf_range(0, 0.2)))
	r_mm.visible_instance_count = rocks.size()
	# Grass tufts: little cones, no shadows (cheap). Flowers: a stem dot + bloom.
	var blade := CylinderMesh.new()
	blade.top_radius = 0.0
	blade.bottom_radius = 0.09
	blade.height = 0.45
	blade.radial_segments = 4
	var g_mm := _new_mm("grass", blade, _mat(Color(1, 1, 1)), tufts.size() * 3, false)
	var gi := 0
	for t in tufts:
		for k in 3:
			var off := Vector3(randf_range(-0.15, 0.15), 0.2, randf_range(-0.15, 0.15))
			var b := Basis(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized(), randf_range(0.0, 0.35)).scaled(Vector3.ONE * t[1])
			g_mm.set_instance_transform(gi, Transform3D(b, v3(t[0]) + off))
			g_mm.set_instance_color(gi, Color(0.4, 0.68, 0.32).darkened(randf_range(0, 0.3)))
			gi += 1
	g_mm.visible_instance_count = gi
	var f_mm := _new_mm("flowers", _sphere(0.09, 4, 6), _mat(Color(1, 1, 1)), flowers.size(), false)
	var fcol := {"flower_a": Color(1, 0.55, 0.7), "flower_b": Color(1, 0.9, 0.45), "flower_c": Color(0.7, 0.65, 1)}
	for k in flowers.size():
		var key: String = flowers[k][2].get_file().get_basename()
		f_mm.set_instance_transform(k, Transform3D(Basis(), v3(flowers[k][0], 0.22)))
		f_mm.set_instance_color(k, fcol.get(key, Color.WHITE))
	f_mm.visible_instance_count = flowers.size()
	# Zone crystals + a coloured light at each zone.
	var prism := CylinderMesh.new()
	prism.top_radius = 0.0
	prism.bottom_radius = 0.35
	prism.height = 1.6
	prism.radial_segments = 5
	for z in game.zones:
		var col: Color = GameData.ZONES[z.type].color
		for k in 3:
			var c := MeshInstance3D.new()
			c.mesh = prism
			var m := _mat(col, false, false)
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = 0.5
			m.roughness = 0.2
			c.material_override = m
			c.position = v3(z.pos + Vector2(130, 0).rotated(TAU * k / 3 + 0.5), 0.8)
			add_child(c)
			crystals.append([c, z])
		var l := OmniLight3D.new()
		l.light_color = col
		l.light_energy = 1.2
		l.omni_range = 6.0
		l.position = v3(z.pos, 1.5)
		add_child(l)

func _collect_sprites(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Sprite2D and c.texture:
			out.append(c)
		_collect_sprites(c, out)

func _build_dynamic() -> void:
	var body := _mat(Color(1, 1, 1))
	body.roughness = 0.35
	body.rim_enabled = true
	body.rim = 0.4
	_new_mm("blobs", _sphere(1.0, 10, 14), body, 1500)
	_new_mm("eyes", _sphere(1.0, 6, 8), _mat(Color(1, 1, 1)), 3000, false)
	_new_mm("shine", _sphere(1.0, 4, 6), _mat(Color(1, 1, 1), true), 1500, false)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 1.0
	disc.radial_segments = 12
	_new_mm("shields", disc, _mat(Color(1, 1, 1)), 300)
	var glow := _mat(Color(1, 1, 1), true)
	_new_mm("shots", _sphere(1.0, 4, 6), glow, 1500, false)
	_new_mm("bullets", _sphere(1.0, 4, 6), glow, 2000, false)
	_new_mm("sparks", _sphere(1.0, 3, 4), glow, 1500, false)
	var gem := SphereMesh.new()
	gem.radius = 1.0
	gem.height = 2.0
	gem.rings = 1
	gem.radial_segments = 4
	_new_mm("pickups", gem, glow, 2500, false)
	_new_mm("drops", _sphere(1.0, 4, 6), _mat(Color(1, 1, 1)), 600, false)
	var flat := _mat(Color(1, 1, 1))
	flat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flat.roughness = 0.3
	_new_mm("splats", disc, flat, 300, false)
	_new_mm("grenades", _sphere(1.0, 5, 7), _mat(Color(1, 1, 1)), 100)
	var fxi := MeshInstance3D.new()
	fxi.mesh = fx
	var fm := _mat(Color(1, 1, 1), true)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fxi.material_override = fm
	fxi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fxi)
	for k in 60:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.001
		l.outline_size = 10
		l.modulate = Color.WHITE
		l.visible = false
		add_child(l)
		labels.append(l)

const HERO_LOOK := {
	"knight": {"body": Color(0.75, 0.25, 0.25), "hat": Color(0.78, 0.8, 0.86), "hat_kind": "helm"},
	"ranger": {"body": Color(0.3, 0.55, 0.3), "hat": Color(0.25, 0.45, 0.25), "hat_kind": "hood"},
	"mage": {"body": Color(0.45, 0.35, 0.75), "hat": Color(0.4, 0.3, 0.7), "hat_kind": "cone"},
}

func _build_hero() -> void:
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.0
	var b := MeshInstance3D.new()
	b.mesh = cap
	b.position.y = 0.5
	var h := MeshInstance3D.new()
	h.mesh = _sphere(0.27)
	h.position.y = 1.2
	h.material_override = _mat(Color(0.93, 0.78, 0.66), false, false)
	var hat := MeshInstance3D.new()
	hat.position.y = 1.38
	for n in [b, h, hat]:
		hero.add_child(n)
	hero_parts = [b, h, hat]
	hero.scale = Vector3.ONE * 1.3
	add_child(hero)
	hero.visible = false

func _dress_hero(id: String) -> void:
	var look: Dictionary = HERO_LOOK.get(id, HERO_LOOK.knight)
	hero_parts[0].material_override = _mat(look.body * game.player.sprite.self_modulate, false, false)
	var hat: MeshInstance3D = hero_parts[2]
	match look.hat_kind:
		"helm":
			hat.mesh = _sphere(0.3)
			hat.scale = Vector3(1, 0.7, 1)
		"hood":
			hat.mesh = _sphere(0.31)
			hat.scale = Vector3(1, 0.85, 1.05)
			hat.position.y = 1.28
		"cone":
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 0.34
			c.height = 0.7
			hat.mesh = c
			hat.position.y = 1.62
	hat.material_override = _mat(look.hat, false, false)

# ---------------------------------------------------------------- per frame

func _process(_delta: float) -> void:
	var p: Node2D = game.player
	var focus: Vector2 = p.global_position if p else game.camera.global_position
	var zoom: float = game.camera.zoom.x
	var target := v3(focus + game.camera.offset)
	var d := CAM_DIST / zoom
	cam.position = target + Vector3(0, sin(CAM_PITCH) * d, cos(CAM_PITCH) * d)
	cam.look_at(target)
	var ff := get_node("Fireflies")
	ff.position = target + Vector3(0, 1.2, 0)
	torch.position = v3(focus, 4.0)
	_update_hero()
	_update_blobs()
	_update_things()
	_update_fx()
	_update_labels()

func _update_hero() -> void:
	var p = game.player
	if p == null:
		hero.visible = false
		return
	if not hero.visible:
		_dress_hero(p.char_id)
		hero.visible = true
	hero.visible = p.sprite.modulate.a > 0.5    # i-frame blink
	hero.position = v3(p.global_position, -p.sprite.position.y * S)
	if p.velocity.length() > 20:
		hero.rotation.y = lerp_angle(hero.rotation.y, atan2(p.velocity.x, p.velocity.y), 0.25)
	# Weapons float around the hero.
	for w in weapon_nodes.keys():
		if not is_instance_valid(w):
			weapon_nodes[w].queue_free()
			weapon_nodes.erase(w)
	for w in p.weapons:
		if not weapon_nodes.has(w):
			var mi := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = Vector3(1.1, 0.08, 0.16) if w.data.kind == "melee" else Vector3(0.6, 0.16, 0.2)
			mi.mesh = bx
			var m := _mat(w.data.color, false, false)
			m.metallic = 0.6
			m.roughness = 0.3
			mi.material_override = m
			add_child(mi)
			weapon_nodes[w] = mi
		var node: MeshInstance3D = weapon_nodes[w]
		var ang: float = w.aim_dir.angle() + (sin(w.swing * PI) * w.data.get("arc", 0.0) * 0.8 if w.data.kind == "melee" else 0.0)
		node.position = v3(w.global_position - w.aim_dir * w.kick * 6.0, 0.8)
		node.rotation = Vector3(0, -ang, 0)

func _update_blobs() -> void:
	var b: MultiMesh = mm.blobs
	var e_mm: MultiMesh = mm.eyes
	var s_mm: MultiMesh = mm.shields
	var n := 0
	var ne := 0
	var ns := 0
	var nh := 0
	var h_mm: MultiMesh = mm.shine
	for e in game.enemies:
		if not is_instance_valid(e) or e.dead or n >= b.instance_count:
			continue
		var r: float = e.d.radius * S * e.size
		var sq: Vector2 = e.sprite.scale / e.size
		var h: float = e.z * S
		var pos := v3(e.global_position, h + r * sq.y)
		b.set_instance_transform(n, Transform3D(Basis().scaled(Vector3(r * sq.x, r * sq.y * 1.05, r * sq.x)), pos))
		var col: Color = blob_col.get(e.type, Color.GREEN)
		if e.elite:
			col = col.lerp(Color(1, 0.8, 0.3), 0.5) * 1.2
		if e.flash > 0:
			col = Color(2.5, 2.5, 2.5)
		elif e.fuse >= 0 and int(e.fuse * 12) % 2 == 0:
			col = Color(1.8, 0.5, 0.4)
		if e.dazed > 0:
			col = col.lerp(Color(1, 1, 0.5), 0.4)
		b.set_instance_color(n, col)
		n += 1
		# Two dark eyes facing the camera (+z), a bit up the front.
		for side in [-1, 1]:
			if ne + 1 >= e_mm.instance_count:
				break
			var ep := pos + Vector3(side * r * 0.35 * sq.x, r * 0.25 * sq.y, r * 0.85 * sq.x)
			e_mm.set_instance_transform(ne, Transform3D(Basis().scaled(Vector3(0.75, 1.1, 0.6) * r * 0.2), ep))
			e_mm.set_instance_color(ne, Color(0.08, 0.06, 0.1))
			ne += 1
		if nh < h_mm.instance_count:  # glossy highlight: makes them look squishy
			h_mm.set_instance_transform(nh, Transform3D(Basis().scaled(Vector3(0.22, 0.14, 0.18) * r), pos + Vector3(-r * 0.4 * sq.x, r * 0.62 * sq.y, r * 0.45)))
			h_mm.set_instance_color(nh, Color(1, 1, 1, 1) * 1.1)
			nh += 1
		if e.d.get("shield") and ns < s_mm.instance_count:
			var sd: Vector2 = e.shield_dir
			var spos := pos + Vector3(sd.x, 0, sd.y) * (r + 0.15)
			var basis := Basis.looking_at(Vector3(sd.x, 0, sd.y), Vector3.UP).rotated(Vector3.UP, 0) * Basis(Vector3.RIGHT, PI / 2)
			s_mm.set_instance_transform(ns, Transform3D(basis.scaled(Vector3(r * 0.9, 0.08, r * 0.9)), spos))
			s_mm.set_instance_color(ns, Color(0.6, 0.7, 0.9))
			ns += 1
	b.visible_instance_count = n
	e_mm.visible_instance_count = ne
	s_mm.visible_instance_count = ns
	h_mm.visible_instance_count = nh

func _put(m: MultiMesh, i: int, pos: Vector3, size: float, col: Color) -> int:
	if i >= m.instance_count:
		return i
	m.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * size), pos))
	m.set_instance_color(i, col)
	return i + 1

func _update_things() -> void:
	var i := 0
	for p in game.projectiles:
		i = _put(mm.shots, i, v3(p.pos, 0.6), 0.12, p.color * 1.6)
	mm.shots.visible_instance_count = i
	i = 0
	for B in Spawning.poolBullets.values():
		if B.get("state", 0) >= 2 and B.get("state", 0) <= 4 and B.has("position"):
			i = _put(mm.bullets, i, v3(B.position, 0.5), 0.17, Color(1.6, 0.5, 1.3))
	mm.bullets.visible_instance_count = i
	i = 0
	for p in game.particles:
		i = _put(mm.sparks, i, v3(p.pos, 0.4), 0.03 * p.size, p.color * (1.0 + p.t * 2.0))
	mm.sparks.visible_instance_count = i
	i = 0
	var t := Time.get_ticks_msec() / 1000.0
	for p in game.pickups:
		var col := Color(0.4, 1.3, 1.6) if p.kind == "xp" else Color(1.6, 1.3, 0.3)
		var pos := v3(p.pos, 0.25 + p.z * S + sin(t * 3 + p.pos.x) * 0.06)
		if i < mm.pickups.instance_count:
			mm.pickups.set_instance_transform(i, Transform3D(Basis(Vector3.UP, t * 2 + p.pos.y).scaled(Vector3(0.1, 0.16, 0.1)), pos))
			mm.pickups.set_instance_color(i, col)
			i += 1
	mm.pickups.visible_instance_count = i
	i = 0
	for d in game.droplets:
		i = _put(mm.drops, i, v3(d.pos, d.z * S + 0.05), d.r * S * 1.4, d.color)
	mm.drops.visible_instance_count = i
	i = 0
	for s in game.splats:
		if i >= mm.splats.instance_count:
			break
		var r: float = s.r * S
		mm.splats.set_instance_transform(i, Transform3D(Basis(Vector3.UP, s.rot).scaled(Vector3(r, 0.01, r * 0.8)), v3(s.pos, 0.012 + i * 0.00002)))
		mm.splats.set_instance_color(i, Color(s.color, s.a * 0.9))
		i += 1
	mm.splats.visible_instance_count = i
	i = 0
	for g in game.grenades:
		var ground: Vector2 = g.from.lerp(g.to, g.t)
		i = _put(mm.grenades, i, v3(ground, 0.4 + sin(g.t * PI) * 120.0 * S), 0.16, Color(0.35, 0.35, 0.35))
	mm.grenades.visible_instance_count = i
	for c in crystals:
		c[0].rotation.y += 0.01
		c[0].position.y = 0.8 + sin(t * 1.5 + c[0].position.x) * 0.1

## Flat circles on the ground (rings, zones, telegraphs) and lightning lines.
func _update_fx() -> void:
	fx.clear_surfaces()
	fx.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for r in game.rings:
		any = true
		_ring(r.pos, r.r, 6.0 * r.t + 2.0, Color(r.color, r.t), 0.06)
		_ring(r.pos, r.r * 0.5, r.r * 0.5, Color(r.color, r.t * 0.12), 0.05)
	for z in game.zones:
		any = true
		var col: Color = GameData.ZONES[z.type].color
		var zr: float = 110.0
		if z.done:
			_ring(z.pos, zr, 3.0, Color(col, 0.25), 0.04)
		else:
			_ring(z.pos, zr, 4.0, Color(col, 0.55), 0.04)
			if z.progress > 0:
				_ring(z.pos, zr + 10, 8.0, Color(col.lightened(0.3), 0.9), 0.045, z.progress)
			_ring(z.pos, zr * 0.5, zr, Color(col, 0.1), 0.035)
	for tg in game.telegraphs:
		any = true
		_ring(tg.pos, 18.0, 3.0, Color(1, 0.3, 0.3, 0.6), 0.04)
	if game.player:
		any = true
		_ring(game.player.global_position, game.player.stats.pickup, 2.0, Color(0.5, 0.9, 1, 0.12), 0.03)
	if game.paths:
		for b in game.paths.bolts:
			any = true
			_line3(v3(b.a, 6.0), v3(b.b, 0.4), Color(0.9, 0.9, 1.6, b.t))
		for tp in game.paths.trail:
			any = true
			_ring(tp.pos, 10.0, 10.0, Color(0.7, 1, 0.95, tp.t * 0.2), 0.05)
		if game.paths.has("frost_warden"):
			_ring(game.player.global_position, 140.0, 3.0, Color(0.6, 0.85, 1, 0.3), 0.05)
	if not any:
		_ring(Vector2.ZERO, 1.0, 1.0, Color(0, 0, 0, 0), -5.0)  # keep the surface non-empty
	fx.surface_end()

## A flat ring band (or arc when frac < 1) in 2D px units.
func _ring(c: Vector2, radius: float, width: float, col: Color, h: float, frac := 1.0) -> void:
	var seg := 36
	var a0 := -PI / 2
	for k in seg:
		var a := a0 + TAU * frac * k / seg
		var b := a0 + TAU * frac * (k + 1) / seg
		var o1 := v3(c + Vector2(cos(a), sin(a)) * (radius + width / 2), h)
		var i1 := v3(c + Vector2(cos(a), sin(a)) * max(0.0, radius - width / 2), h)
		var o2 := v3(c + Vector2(cos(b), sin(b)) * (radius + width / 2), h)
		var i2 := v3(c + Vector2(cos(b), sin(b)) * max(0.0, radius - width / 2), h)
		for v in [o1, i1, o2, o2, i1, i2]:
			fx.surface_set_color(col)
			fx.surface_add_vertex(v)

func _line3(a: Vector3, b: Vector3, col: Color) -> void:
	var prev := a
	for k in range(1, 7):
		var p := a.lerp(b, k / 6.0) + (Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25)) if k < 6 else Vector3.ZERO)
		var side := Vector3(0.06, 0, 0)
		for v in [prev - side, prev + side, p + side, p + side, p - side, prev - side]:
			fx.surface_set_color(col)
			fx.surface_add_vertex(v)
		prev = p

func _update_labels() -> void:
	var i := 0
	for p in game.popups:
		if i >= labels.size():
			break
		var l: Label3D = labels[i]
		var a: float = clamp(p.t / p.max * 2.0, 0.0, 1.0)
		l.visible = true
		l.text = p.text
		l.font_size = int(p.size * 1.6)
		l.modulate = Color(p.color, a)
		l.outline_modulate = Color(0, 0, 0, a * 0.8)
		l.position = v3(p.pos, 1.8)
		i += 1
	for k in range(i, labels.size()):
		labels[k].visible = false
