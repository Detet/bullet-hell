extends CharacterBody2D
## Player: smooth movement with momentum, dash with i-frames, auto weapons,
## auto-cast ability. Stats come from GameData.BASE_STATS + character + items.

signal died

const ACCEL := 2200.0
const FRICTION := 1800.0
const BASE_SPEED := 300.0
const DASH_SPEED := 950.0
const DASH_TIME := 0.16
const HITBOX := 10.0

var game: Node
var char_id := "knight"
var stats := {}
var hp := 15.0
var weapons: Array = []          # Weapon nodes
var ability: Dictionary
var ability_cd := 2.0
var dash_cd := 0.0
var dash_t := 0.0
var dash_dir := Vector2.ZERO
var invuln := 0.0
var facing := Vector2.DOWN
var afterimages: Array = []      # [pos, alpha]
var sprite := Sprite2D.new()
var shadow := Sprite2D.new()
var bob := 0.0
var trait_data := {}
var bubble_cd := 0.0

func setup(id: String) -> void:
	char_id = id
	var c: Dictionary = GameData.CHARACTERS[id]
	stats = GameData.BASE_STATS.duplicate()
	add_stats(c.stats)
	hp = stats.max_hp
	ability = GameData.ABILITIES[c.ability]
	sprite.texture = load(c.texture)

func _ready() -> void:
	add_to_group("Player")       # BulletUpHell deletes bullets that hit this group
	collision_layer = 1          # layer the enemy bullets look at
	collision_mask = 4           # walls and props
	motion_mode = MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	shape.shape.radius = HITBOX
	add_child(shape)
	shadow.texture = preload("res://assets/shadow.png")
	shadow.scale = Vector2(0.5, 0.5)
	shadow.position = Vector2(0, 10)
	add_child(shadow)
	sprite.offset = Vector2(0, -14)
	add_child(sprite)

func add_stats(d: Dictionary) -> void:
	for k in d:
		stats[k] = stats.get(k, 0.0) + d[k]
	if hp > stats.max_hp:
		hp = stats.max_hp

func class_mult(cls: String) -> float:
	return GameData.CHARACTERS[char_id].class_mult.get(cls, 1.0)

func _physics_process(delta: float) -> void:
	var input := Input.get_vector("left", "right", "up", "down")
	var max_speed = BASE_SPEED * (1.0 + stats.speed / 100.0)
	if input != Vector2.ZERO:
		facing = input.normalized()

	dash_cd -= delta
	if Input.is_action_just_pressed("dash") and dash_cd <= 0.0:
		dash_cd = max(0.3, stats.dash_cd)
		dash_t = DASH_TIME
		Audio.play("dash", 0.1)
		dash_dir = facing
		invuln = max(invuln, DASH_TIME + 0.05)
	if dash_t > 0.0:
		dash_t -= delta
		velocity = dash_dir * DASH_SPEED
		afterimages.append([global_position, 0.5])
	elif input != Vector2.ZERO:
		velocity = velocity.move_toward(input * max_speed, ACCEL * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, FRICTION * delta)
	move_and_slide()
	global_position = global_position.clamp(Vector2(20, 20), GameData.ARENA_SIZE - Vector2(20, 20))

	invuln = max(0.0, invuln - delta)
	hp = min(stats.max_hp, hp + stats.hp_regen * delta / 5.0)  # regen = HP per 5 s

	# Walk bob + flip: cheap "3D" feel.
	bob += delta * velocity.length() * 0.04
	sprite.position.y = -abs(sin(bob)) * 3.0
	if abs(velocity.x) > 10:
		sprite.flip_h = velocity.x < 0
	sprite.modulate.a = 0.4 if (invuln > 0 and int(invuln * 20) % 2 == 0) else 1.0

	ability_cd -= delta * (1.0 + stats.ability_haste / 100.0)
	if ability_cd <= 0.0 and game.enemies.size() > 0:
		ability_cd = ability.cooldown
		game.cast_ability(self, ability)

	for a in afterimages:
		a[1] -= delta * 2.5
	afterimages = afterimages.filter(func(a): return a[1] > 0)
	queue_redraw()

func take_damage(amount: float) -> void:
	if invuln > 0.0 or hp <= 0.0:
		return
	if trait_data.has("bubble") and bubble_cd <= 0.0:
		bubble_cd = trait_data.bubble
		invuln = 0.5
		game.popup(global_position, "bubble!", Color(0.6, 0.9, 1))
		Audio.play("block", 0.0, 4.0)
		game.paths.on_bubble_pop()
		return
	if randf() * 100.0 < min(stats.dodge, 60.0):
		game.popup(global_position, "dodge", Color(0.7, 0.9, 1))
		invuln = 0.2
		return
	# Armor: each point removes ~6% (diminishing), negative armor hurts more.
	var a: float = stats.armor
	var mult := 15.0 / (15.0 + a) if a >= 0 else (15.0 - a) / 15.0
	var dmg := maxf(1.0, round(amount * mult))
	hp -= dmg
	invuln = 0.6
	Audio.play("hurt", 0.05)
	game.shake(6.0)
	game.popup(global_position, "-%d" % dmg, Color(1, 0.3, 0.3))
	if hp <= 0.0 and not game.paths.try_revive():
		died.emit()

func heal(amount: float) -> void:
	hp = min(stats.max_hp, hp + amount)

func _draw() -> void:
	# Dash trail (drawn in local space).
	for a in afterimages:
		var k: float = 0.8 + a[1] * 0.4  # older ghosts shrink a little
		var sz: Vector2 = sprite.texture.get_size() * k
		draw_texture_rect(sprite.texture, Rect2(to_local(a[0]) + sprite.offset * k - sz / 2, sz), false, Color(0.55, 0.85, 1, a[1] * 0.7))
	# Pickup radius hint.
	draw_arc(Vector2.ZERO, stats.pickup, 0, TAU, 48, Color(0.5, 0.9, 1, 0.08), 2.0)
