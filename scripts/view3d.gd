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
var weapon_nodes := {}               # weapon node -> MeshInstance3D
var labels: Array = []               # Label3D pool for popups
var fx := ImmediateMesh.new()        # rings, zone circles, telegraphs, bolts
var mm := {}                         # name -> MultiMesh
var crystals: Array = []             # [MeshInstance3D, zone]
const MIST_COUNT := 40
var mist: Array = []                 # drifting fog puffs: {off, size, speed, a}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in ELEMENTALS:  # splats and sparks use the elemental colours too
		var c: Color = ELEMENTALS[id].col
		game.blob_colors[id] = Color(min(c.r, 1.0), min(c.g, 1.0), min(c.b, 1.0)).lightened(0.1)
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

func _cone_mesh() -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = 1.0
	c.height = 1.0
	c.radial_segments = 12
	return c

func _sphere(r: float, rings := 12, seg := 18) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.rings = rings
	s.radial_segments = seg
	return s

## Smooth sphere with soft noise bumps (organic, not faceted). The normals stay
## the sphere's, so light wraps softly over the bumps.
func _lumpy(amp: float, seed_: int, rings := 14, seg := 22) -> ArrayMesh:
	var arr: Array = _sphere(1.0, rings, seg).get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = 0.9
	for i in verts.size():
		verts[i] *= 1.0 + amp * n.get_noise_3dv(verts[i] * 2.0)
	arr[Mesh.ARRAY_VERTEX] = verts
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Soft cellular noise used as a leafy / mossy detail texture (triplanar).
func _detail_tex(freq: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = freq
	n.fractal_octaves = 2
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = 256
	t.height = 256
	t.seamless = true
	t.color_ramp = Gradient.new()
	t.color_ramp.set_color(0, Color(0.62, 0.62, 0.62))
	t.color_ramp.set_color(1, Color(1.15, 1.15, 1.15))
	return t

func _build_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.03, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.45, 0.6)
	env.ambient_light_energy = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.8
	# Gloom: blue-grey distance fog plus a low layer of ground mist.
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.12, 0.14)
	env.fog_density = 0.013
	env.fog_height = 0.6
	env.fog_height_density = 0.06
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Pale moonlight from the back left: long cold shadows.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.6, 0.7, 0.95)
	moon.light_energy = 0.45
	moon.rotation = Vector3(deg_to_rad(-42), deg_to_rad(-35), 0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 45.0
	moon.shadow_blur = 2.5   # soft-edged shadows
	add_child(moon)
	# Hero lantern: the warm pool of light everything else is measured against.
	torch.light_color = Color(1.0, 0.72, 0.42)
	torch.light_energy = 4.0
	torch.omni_range = 11.0
	torch.omni_attenuation = 1.2
	torch.shadow_enabled = false
	add_child(torch)
	# Fireflies drifting around the view.
	var ff := CPUParticles3D.new()
	ff.amount = 110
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
	var fm := _mat(Color(0.9, 1.0, 0.5) * 2.5, true, false)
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
	# Drifting mist: big soft flat puffs low over the ground, around the camera.
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.orientation = PlaneMesh.FACE_Y
	var mm_mat := StandardMaterial3D.new()
	mm_mat.albedo_texture = preload("res://assets/glow.png")
	mm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm_mat.vertex_color_use_as_albedo = true
	mm_mat.disable_receive_shadows = true
	mm_mat.no_depth_test = false
	_new_mm("mist", quad, mm_mat, MIST_COUNT, false)
	for k in MIST_COUNT:
		mist.append({"off": Vector3(randf_range(-26, 26), randf_range(0.3, 1.4), randf_range(-20, 18)),
			"size": randf_range(6, 13), "speed": randf_range(0.2, 0.6), "a": randf_range(0.05, 0.13)})

func _build_ground() -> void:
	var size: Vector2 = GameData.ARENA_SIZE * S
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size + Vector2(80, 80)
	ground.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://assets/shaders/ground3d.gdshader")
	sm.set_shader_parameter("ground_tex", preload("res://assets/ground.png"))
	sm.set_shader_parameter("floor_tex", preload("res://assets/forest_floor.png"))
	var nt := NoiseTexture2D.new()
	nt.noise = FastNoiseLite.new()
	nt.noise.frequency = 0.012
	nt.seamless = true
	sm.set_shader_parameter("noise_tex", nt)
	sm.set_shader_parameter("arena_size", size)
	ground.material_override = sm
	ground.position = Vector3(size.x / 2, 0, size.y / 2)
	add_child(ground)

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
	leaf.albedo_texture = _detail_tex(0.06)
	leaf.uv1_triplanar = true
	leaf.uv1_scale = Vector3.ONE * 0.6
	bark.albedo_texture = _detail_tex(0.12)
	bark.uv1_triplanar = true
	# Round leafy trees: trunk + two puffy canopy balls.
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.28
	trunk.height = 1.6
	trunk.radial_segments = 14
	var t_mm := _new_mm("trunks", trunk, bark, trees.size() + pines.size())
	var c_mm := _new_mm("canopy", _lumpy(0.28, 7), leaf, trees.size() * 3)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 18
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
		# three overlapping puffs, each turned so its bumps differ
		for k in 3:
			var sz: Vector3 = [Vector3(1.55, 1.2, 1.55), Vector3(1.05, 0.95, 1.05), Vector3(0.9, 0.8, 0.9)][k] * sc
			var off: Vector3 = [Vector3(0, 2.4, 0), Vector3(0.35, 3.25, 0.2), Vector3(-0.55, 2.9, -0.3)][k] * sc
			c_mm.set_instance_transform(ci, Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(sz), base + off))
			c_mm.set_instance_color(ci, g.lightened(0.07 * k))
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
	# Rocks: squashed mossy lumps.
	var rock_mat := _mat(Color(1, 1, 1))
	rock_mat.albedo_texture = _detail_tex(0.09)
	rock_mat.uv1_triplanar = true
	var r_mm := _new_mm("rocks", _lumpy(0.35, 3, 10, 16), rock_mat, rocks.size())
	for k in rocks.size():
		var sc: float = rocks[k][1]
		var b := Basis(Vector3.UP, randf() * TAU).scaled(Vector3(1.2, 0.7, 1.0) * sc * 0.8)
		r_mm.set_instance_transform(k, Transform3D(b, v3(rocks[k][0], 0.25)))
		r_mm.set_instance_color(k, Color(0.52, 0.5, 0.42).lerp(Color(0.4, 0.5, 0.3), randf() * 0.5).darkened(randf_range(0, 0.15)))
	r_mm.visible_instance_count = rocks.size()
	# Grass tufts: little cones, no shadows (cheap). Flowers: a stem dot + bloom.
	var blade := CylinderMesh.new()
	blade.top_radius = 0.0
	blade.bottom_radius = 0.05
	blade.height = 0.5
	blade.radial_segments = 6
	var g_mm := _new_mm("grass", blade, _mat(Color(1, 1, 1)), tufts.size() * 6, false)
	var gi := 0
	for t in tufts:
		for k in 6:
			var off := Vector3(randf_range(-0.22, 0.22), 0.2, randf_range(-0.22, 0.22))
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
	_new_mm("blobs", _sphere(1.0, 16, 24), body, 1500)
	_new_mm("glowblobs", _sphere(1.0, 8, 10), _mat(Color(1, 1, 1), true), 800, false)
	_new_mm("eyes", _sphere(1.0, 6, 8), _mat(Color(1, 1, 1), true), 3000, false)
	_new_mm("extras", _cone_mesh(), _mat(Color(1, 1, 1)), 3000, false)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 1.0
	disc.radial_segments = 24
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

## Guardian looks: body cloth, cloak, headgear. Race tint shades the skin and cloth.
const HERO_LOOK := {
	"knight": {"body": Color(0.45, 0.47, 0.52), "cloak": Color(0.45, 0.12, 0.12), "hat": Color(0.62, 0.64, 0.7), "hat_kind": "helm"},
	"ranger": {"body": Color(0.35, 0.3, 0.22), "cloak": Color(0.18, 0.32, 0.2), "hat": Color(0.2, 0.36, 0.22), "hat_kind": "hood"},
	"mage": {"body": Color(0.3, 0.26, 0.45), "cloak": Color(0.2, 0.17, 0.35), "hat": Color(0.28, 0.22, 0.5), "hat_kind": "cone"},
}
var hp_ := {}   # hero part name -> MeshInstance3D

## A D2-proportioned figure: legs, torso, cloak, arms, head, headgear, and the
## weapons in its hands. Animated in code (walk swing, attack swing).
func _build_hero() -> void:
	var skin := _mat(Color(0.9, 0.74, 0.62), false, false)
	var parts := {
		"leg_l": [_capsule(0.11, 0.62), Vector3(-0.13, 0.31, 0)],
		"leg_r": [_capsule(0.11, 0.62), Vector3(0.13, 0.31, 0)],
		"torso": [_capsule(0.25, 0.75), Vector3(0, 0.92, 0)],
		"cloak": [_cone(0.38, 0.95), Vector3(0, 0.82, -0.12)],
		"arm_l": [_capsule(0.08, 0.55), Vector3(-0.33, 0.95, 0)],
		"arm_r": [_capsule(0.08, 0.55), Vector3(0.33, 0.95, 0)],
		"head": [_sphere(0.2), Vector3(0, 1.48, 0)],
		"hat": [_sphere(0.23), Vector3(0, 1.56, 0)],
	}
	for k in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = parts[k][0]
		mi.position = parts[k][1]
		hero.add_child(mi)
		hp_[k] = mi
	hp_.head.material_override = skin
	hp_.arm_l.material_override = skin
	hp_.arm_r.material_override = skin
	hero.scale = Vector3.ONE * 1.15
	add_child(hero)
	hero.visible = false

func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 16
	c.rings = 6
	return c

func _cone(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r * 0.35
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 16
	return c

func _dress_hero(id: String) -> void:
	var look: Dictionary = HERO_LOOK.get(id, HERO_LOOK.knight)
	var tint: Color = game.player.sprite.self_modulate
	var cloth := _mat(look.body * tint, false, false)
	for k in ["leg_l", "leg_r", "torso"]:
		hp_[k].material_override = cloth
	hp_.cloak.material_override = _mat(look.cloak * tint, false, false)
	var hat: MeshInstance3D = hp_.hat
	match look.hat_kind:
		"helm":
			hat.mesh = _sphere(0.23)
			hat.scale = Vector3(1, 0.8, 1)
			var m := _mat(look.hat, false, false)
			m.metallic = 0.7
			m.roughness = 0.35
			hat.material_override = m
			return
		"hood":
			hat.mesh = _sphere(0.25)
			hat.scale = Vector3(1, 1.05, 1.1)
			hat.position = Vector3(0, 1.52, -0.03)
		"cone":
			hat.mesh = _cone(0.3, 0.6)
			(hat.mesh as CylinderMesh).top_radius = 0.0
			hat.position = Vector3(0, 1.8, 0)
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
	torch.position = v3(focus, 3.0)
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
	if not hero.visible and hp_.torso.material_override == null:
		_dress_hero(p.char_id)
	hero.visible = p.sprite.modulate.a > 0.5    # i-frame blink
	hero.position = v3(p.global_position)
	var speed: float = p.velocity.length()
	if speed > 20:
		hero.rotation.y = lerp_angle(hero.rotation.y, atan2(p.velocity.x, p.velocity.y), 0.25)
	# Walk: legs and arms swing opposite, a small body bob.
	var sw: float = sin(p.bob * 1.0) * clamp(speed / 300.0, 0.0, 1.0)
	hp_.leg_l.rotation.x = sw * 0.6
	hp_.leg_r.rotation.x = -sw * 0.6
	hp_.arm_l.rotation.x = -sw * 0.4
	hp_.torso.position.y = 0.92 + absf(sw) * 0.04
	# Weapons: first in the right hand, second in the left, the rest float behind.
	for w in weapon_nodes.keys():
		if not is_instance_valid(w):
			weapon_nodes[w].queue_free()
			weapon_nodes.erase(w)
	var swing_r := 0.0
	for i in p.weapons.size():
		var w = p.weapons[i]
		if not weapon_nodes.has(w):
			weapon_nodes[w] = _weapon_mesh(w)
		var node: Node3D = weapon_nodes[w]
		if i < 2:
			# Held: aim the arm toward the target, swing on attack.
			var arm: MeshInstance3D = hp_.arm_r if i == 0 else hp_.arm_l
			var swing: float = sin(w.swing * PI) * 1.4 if w.data.kind == "melee" else -w.kick * 0.3
			if i == 0:
				swing_r = swing
			arm.rotation = Vector3(-1.2 - swing * 0.5, 0, 0)
			if node.get_parent() != arm:
				node.get_parent().remove_child(node)
				arm.add_child(node)
				node.position = Vector3(0, -0.3, 0.05)
			node.rotation = Vector3(-PI / 2, 0, 0) if w.data.kind == "melee" else Vector3(0, 0, 0)
		else:
			if node.get_parent() != self:
				node.get_parent().remove_child(node)
				add_child(node)
			node.position = v3(w.global_position, 1.0)
			node.rotation = Vector3(0, -w.aim_dir.angle(), 0)
	if p.weapons.size() < 2:
		hp_.arm_l.rotation.x = -sw * 0.4

func _weapon_mesh(w) -> Node3D:
	var root := Node3D.new()
	var m := _mat(w.data.color, false, false)
	m.metallic = 0.5
	m.roughness = 0.35
	var wood := _mat(Color(0.4, 0.27, 0.16), false, false)
	var add := func(mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = pos
		mi.rotation = rot
		mi.material_override = mat
		root.add_child(mi)
		return mi
	match w.data.kind:
		"melee":
			var blade := BoxMesh.new()
			blade.size = Vector3(0.06, 0.95, 0.03)
			add.call(blade, Vector3(0, 0.55, 0), m)
			var guard := BoxMesh.new()
			guard.size = Vector3(0.28, 0.05, 0.06)
			add.call(guard, Vector3(0, 0.06, 0), wood)
		"lob":
			add.call(_capsule(0.08, 0.5), Vector3(0, 0, 0.2), wood, Vector3(PI / 2, 0, 0))
			add.call(_sphere(0.1), Vector3(0, 0, 0.45), m)
		_:
			if w.data["class"] == "elemental":
				add.call(_capsule(0.03, 1.1), Vector3(0, 0, 0.3), wood, Vector3(PI / 2, 0, 0))
				var orb: MeshInstance3D = add.call(_sphere(0.09), Vector3(0, 0, 0.85), _mat(w.data.color * 2.0, true, false))
				orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				var bow := TorusMesh.new()
				bow.inner_radius = 0.33
				bow.outer_radius = 0.37
				add.call(bow, Vector3(0, 0, 0.15), wood, Vector3(0, 0, PI / 2))
	add_child(root)
	return root

## How each enemy type looks as a forest elemental.
const ELEMENTALS := {
	"blob": {"name": "Mossling", "col": Color(0.42, 0.58, 0.28), "glow": false, "float": 0.0, "extra": "sprout", "eye": Color(1.6, 1.4, 0.5)},
	"boomer": {"name": "Ember wisp", "col": Color(2.2, 0.8, 0.25), "glow": true, "float": 0.5, "extra": "flame", "eye": Color(0.1, 0.02, 0)},
	"spitter": {"name": "Gust sprite", "col": Color(0.55, 0.85, 0.9), "glow": false, "float": 0.7, "extra": "orbit", "eye": Color(1.4, 1.8, 2.0)},
	"shell": {"name": "Stone grub", "col": Color(0.42, 0.4, 0.38), "glow": false, "float": 0.0, "extra": "", "eye": Color(1.8, 0.9, 0.3)},
	"jumper": {"name": "Briar hopper", "col": Color(0.4, 0.3, 0.22), "glow": false, "float": 0.0, "extra": "thorns", "eye": Color(1.8, 0.4, 0.3)},
	"big_blob": {"name": "Mire heap", "col": Color(0.3, 0.35, 0.42), "glow": false, "float": 0.0, "extra": "sprout", "eye": Color(0.8, 1.6, 0.6)},
	"mender": {"name": "Dew lantern", "col": Color(0.5, 1.2, 1.6), "glow": true, "float": 0.9, "extra": "", "eye": Color(0.05, 0.1, 0.15)},
	"dart": {"name": "Spark mite", "col": Color(1.8, 1.6, 0.4), "glow": true, "float": 0.3, "extra": "", "eye": Color(0.1, 0.05, 0)},
}

func _update_blobs() -> void:
	var b: MultiMesh = mm.blobs
	var gb: MultiMesh = mm.glowblobs
	var e_mm: MultiMesh = mm.eyes
	var s_mm: MultiMesh = mm.shields
	var x_mm: MultiMesh = mm.extras
	var n := 0
	var ng := 0
	var ne := 0
	var ns := 0
	var nx := 0
	var t := Time.get_ticks_msec() / 1000.0
	for e in game.enemies:
		if not is_instance_valid(e) or e.dead or n >= b.instance_count:
			continue
		var st: Dictionary = ELEMENTALS.get(e.type, ELEMENTALS.blob)
		var r: float = e.d.radius * S * e.size
		var sq: Vector2 = e.sprite.scale / e.size
		var fl: float = st.float * (1.0 + sin(t * 2.0 + e.get_instance_id()) * 0.25)
		var h: float = e.z * S + fl
		var pos := v3(e.global_position, h + r * sq.y)
		var col: Color = st.col
		if e.elite:  # corrupted: darker body, violet glow
			col = col.darkened(0.3).lerp(Color(1.2, 0.3, 1.4), 0.35)
		if e.flash > 0:
			col = Color(2.5, 2.5, 2.5)
		elif e.fuse >= 0 and int(e.fuse * 12) % 2 == 0:
			col = Color(3.0, 1.0, 0.4)
		if e.dazed > 0:
			col = col.lerp(Color(1, 1, 0.5), 0.4)
		var basis := Basis().scaled(Vector3(r * sq.x, r * sq.y * (1.25 if st.extra == "flame" else 1.0), r * sq.x))
		if st.glow:
			if ng < gb.instance_count:
				gb.set_instance_transform(ng, Transform3D(basis, pos))
				gb.set_instance_color(ng, col * (1.0 + sin(t * 9.0 + e.get_instance_id()) * 0.15))
				ng += 1
		else:
			b.set_instance_transform(n, Transform3D(basis, pos))
			b.set_instance_color(n, col)
			n += 1
		# Glowing eyes facing the camera: reads well in the dark.
		for side in [-1, 1]:
			if ne + 1 >= e_mm.instance_count:
				break
			var ep := pos + Vector3(side * r * 0.33 * sq.x, r * 0.2 * sq.y, r * 0.88 * sq.x)
			e_mm.set_instance_transform(ne, Transform3D(Basis().scaled(Vector3(0.8, 1.0, 0.5) * r * 0.17), ep))
			e_mm.set_instance_color(ne, st.eye)
			ne += 1
		match st.extra:
			"sprout":
				if nx < x_mm.instance_count:
					x_mm.set_instance_transform(nx, Transform3D(Basis(Vector3.FORWARD, 0.3).scaled(Vector3(0.35, 0.7, 0.35) * r), pos + Vector3(0, r * sq.y * 0.95, 0)))
					x_mm.set_instance_color(nx, Color(0.35, 0.6, 0.25))
					nx += 1
			"thorns":
				for k in 5:
					if nx >= x_mm.instance_count:
						break
					var a := TAU * k / 5.0
					var dir := Vector3(cos(a), 0.6, sin(a)).normalized()
					x_mm.set_instance_transform(nx, Transform3D(Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP.angle_to(dir)).scaled(Vector3(0.18, 0.55, 0.18) * r), pos + dir * r * 0.8))
					x_mm.set_instance_color(nx, Color(0.45, 0.35, 0.2))
					nx += 1
			"orbit":
				for k in 3:
					if nx >= x_mm.instance_count:
						break
					var a := t * 3.0 + TAU * k / 3.0
					x_mm.set_instance_transform(nx, Transform3D(Basis().scaled(Vector3.ONE * r * 0.22), pos + Vector3(cos(a), 0.1, sin(a)) * r * 1.5))
					x_mm.set_instance_color(nx, Color(0.8, 1.0, 1.0))
					nx += 1
		if e.d.get("shield") and ns < s_mm.instance_count:
			var sd: Vector2 = e.shield_dir
			var spos := pos + Vector3(sd.x, 0, sd.y) * (r + 0.15)
			var sb := Basis.looking_at(Vector3(sd.x, 0, sd.y), Vector3.UP) * Basis(Vector3.RIGHT, PI / 2)
			s_mm.set_instance_transform(ns, Transform3D(sb.scaled(Vector3(r * 0.95, 0.12, r * 0.8)), spos))
			s_mm.set_instance_color(ns, Color(0.38, 0.36, 0.34))
			ns += 1
	b.visible_instance_count = n
	gb.visible_instance_count = ng
	e_mm.visible_instance_count = ne
	s_mm.visible_instance_count = ns
	x_mm.visible_instance_count = nx
	# Mist puffs drift slowly past the camera target.
	var m: MultiMesh = mm.mist
	var c := cam.position - Vector3(0, sin(CAM_PITCH) * CAM_DIST, cos(CAM_PITCH) * CAM_DIST)
	for k in mist.size():
		var md: Dictionary = mist[k]
		var off: Vector3 = md.off
		var x: float = fposmod(off.x + t * md.speed + 26.0, 52.0) - 26.0
		m.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(md.size, 1, md.size * 0.7)), Vector3(c.x + x, off.y, c.z + off.z)))
		var edge: float = clamp(1.0 - absf(x) / 26.0, 0.0, 1.0) * 2.0
		m.set_instance_color(k, Color(0.7, 0.8, 0.85, md.a * min(1.0, edge)))
	m.visible_instance_count = mist.size()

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
		var col := Color(0.4, 1.3, 1.6)
		var sc := 1.0
		if p.kind == "ess":
			col = GameData.ELEMENTS[p.el].color * 1.6
			sc = 0.75
		elif p.kind == "gear":
			col = GameData.TIER_COLORS[p.gear.rarity] * 2.0
			sc = 2.2
		var pos := v3(p.pos, 0.25 + p.z * S + sin(t * 3 + p.pos.x) * 0.06)
		if i < mm.pickups.instance_count:
			mm.pickups.set_instance_transform(i, Transform3D(Basis(Vector3.UP, t * 2 + p.pos.y).scaled(Vector3(0.1, 0.16, 0.1) * sc), pos))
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
	for p in game.pickups:
		if p.kind == "gear":   # loot glows with a pulsing ring in its rarity color
			any = true
			var pulse: float = sin(Time.get_ticks_msec() / 250.0) * 4.0
			_ring(p.pos, 20.0 + pulse, 3.0, Color(GameData.TIER_COLORS[p.gear.rarity], 0.7), 0.05)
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
