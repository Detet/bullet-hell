extends CharacterBody2D
## Blob enemy. One script, behaviour comes from flags in GameData.ENEMIES.
## Blobs push each other (physics bodies), take knockback by mass, squash and
## stretch, and jumpers leap in a real arc (height z + ground shadow).

var type := "blob"
var d: Dictionary
var game: Node
var hp := 1.0
var max_hp := 1.0
var knock := Vector2.ZERO
var flash := 0.0
var slow_t := 0.0
var slow_f := 1.0
var burn_t := 0.0
var burn_dps := 0.0
var t := 0.0
var fire_cd := 1.5
# leap (jumper)
var leap_cd := 2.0
var leap_t := -1.0
var leap_from := Vector2.ZERO
var leap_to := Vector2.ZERO
var z := 0.0
var dazed := 0.0
# boomer
var fuse := -1.0
var dead := false
var elite := false
var size := 1.0
var heal_cd := 3.0
var shield_dir := Vector2.DOWN
var sprite := Sprite2D.new()
var shadow := Sprite2D.new()
var shield_sprite: Sprite2D

func setup(enemy_type: String, hp_mult: float) -> void:
	type = enemy_type
	d = GameData.ENEMIES[type]
	max_hp = d.hp * hp_mult * (4.0 if elite else 1.0)
	hp = max_hp
	size = 1.35 if elite else 1.0
	fire_cd = randf_range(1.0, d.get("fire_every", 2.0))
	leap_cd = randf_range(1.0, 3.0)

func _ready() -> void:
	collision_layer = 2
	collision_mask = 2 | 4     # other blobs + props
	motion_mode = MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	shape.shape.radius = d.radius * 0.8 * size
	add_child(shape)
	shadow.texture = preload("res://assets/shadow.png")
	shadow.scale = Vector2.ONE * d.radius / 28.0 * size
	if elite:
		sprite.self_modulate = Color(1.25, 1.1, 0.6)
	add_child(shadow)
	sprite.texture = load(d.texture)
	sprite.offset = Vector2(0, -sprite.texture.get_height() / 2.0 + 4)
	add_child(sprite)
	if d.get("shield"):
		shield_sprite = Sprite2D.new()
		shield_sprite.texture = preload("res://assets/shield.png")
		add_child(shield_sprite)

func _physics_process(delta: float) -> void:
	t += delta
	var player: Node2D = game.player
	var to_p := player.global_position - global_position
	var dist := to_p.length()
	var dir = to_p / max(dist, 0.01)
	var speed: float = d.speed * (slow_f if slow_t > 0 else 1.0)
	slow_t -= delta
	dazed -= delta
	flash = max(0.0, flash - delta * 6)

	if burn_t > 0:
		burn_t -= delta
		hp -= burn_dps * delta
		if hp <= 0:
			die()
			return

	var want = dir * speed
	if d.get("keep_away") and dist < d.keep_away:
		want = -dir * speed * 0.7 + dir.orthogonal() * speed * 0.5
	if d.get("heal_every"):
		heal_cd -= delta
		if heal_cd <= 0:
			heal_cd = d.heal_every
			game.enemy_heal(self, 130.0, 0.25)
	if d.get("fire_every"):
		fire_cd -= delta
		if fire_cd <= 0 and dist < 650:
			fire_cd = d.fire_every
			game.enemy_shoot(global_position, "spit3", dir.angle())
	if d.get("leap"):
		_leap(delta, player)
		if leap_t >= 0:
			return
	if dazed > 0:
		want = Vector2.ZERO
	if d.get("explode"):
		if fuse < 0 and dist < 70:
			fuse = 0.7
			Audio.play("fuse", 0.1)
		if fuse >= 0:
			fuse -= delta
			want *= 0.3
			if fuse <= 0:
				die()
				return
	if d.get("shield"):
		shield_dir = shield_dir.slerp(dir, delta * 2.5)  # turns slowly - flank it!
		shield_sprite.position = shield_dir * (d.radius + 4) + Vector2(0, -10)
		shield_sprite.rotation = shield_dir.angle()
		shield_sprite.z_index = 1 if shield_dir.y > 0 else -1

	velocity = want + knock
	knock = knock.move_toward(Vector2.ZERO, 1400 * delta)
	move_and_slide()
	_squash(delta)

func _leap(delta: float, player: Node2D) -> void:
	if leap_t >= 0:
		leap_t += delta / 0.7
		global_position = leap_from.lerp(leap_to, leap_t)
		z = sin(leap_t * PI) * 90.0
		sprite.position.y = -z
		sprite.scale = Vector2(0.85, 1.2)
		shadow.scale = Vector2.ONE * d.radius / 28.0 * (1.0 - z / 200.0)
		if leap_t >= 1.0:
			leap_t = -1.0
			z = 0
			sprite.position.y = 0
			collision_mask = 2 | 4
			dazed = 1.0                      # stun_weak: x2 damage now
			game.shake(3.0)
		return
	leap_cd -= delta
	if leap_cd <= 0 and dazed <= 0 and global_position.distance_to(player.global_position) < 380:
		leap_cd = randf_range(2.5, 4.0)
		leap_t = 0.0
		Audio.play("leap", 0.15)
		leap_from = global_position
		leap_to = player.global_position + player.velocity * 0.35  # aims ahead of you
		collision_mask = 0

func _squash(delta: float) -> void:
	var s := 1.0 + sin(t * 9.0 + get_instance_id()) * 0.06
	var target := Vector2(1.0 / s, s)
	if fuse >= 0:
		var swell := 1.0 + (0.7 - fuse) * 0.6
		target = Vector2(swell, swell)
	if dazed > 0:
		target = Vector2(1.25, 0.75)
	sprite.scale = sprite.scale.lerp(target * size, min(1.0, delta * 12))
	var red := fuse >= 0 and int(fuse * 12) % 2 == 0
	sprite.modulate = Color(3, 3, 3) if flash > 0 else (Color(1.8, 0.6, 0.6) if red else Color.WHITE)
	if dazed > 0:
		sprite.modulate *= Color(1, 1, 0.6)

## Returns true if the hit landed (false = blocked by a shield).
func take_hit(amount: float, cls: String, from_dir: Vector2, knockback: float, crit := false) -> bool:
	if dead or z > 30:
		return false  # high in the air: shots pass under it
	if d.get("shield") and cls == "ranged" and from_dir.dot(-shield_dir) > 0.35:
		game.popup(global_position, "block", Color(0.7, 0.8, 1))
		return false
	var dmg := amount
	if cls == "melee" and d.get("weak_melee"):
		dmg *= 1.5
	if dazed > 0 and d.get("stun_weak"):
		dmg *= 2.0
	dmg = maxf(1.0, dmg - d.get("armor", 0))
	hp -= dmg
	flash = 1.0
	knock += from_dir * knockback / d.mass
	sprite.scale *= Vector2(1.25, 0.8)  # punch; _squash eases it back
	game.damage_number(self, dmg, crit)
	if hp <= 0:
		die()
	return true

func apply_slow(f: float, time: float) -> void:
	slow_f = f
	slow_t = time

func apply_burn(dps: float, time: float) -> void:
	burn_dps = max(burn_dps, dps)
	burn_t = time

func die() -> void:
	if dead:
		return
	dead = true
	if d.get("explode"):
		game.explosion(global_position, d.blast, d.blast_damage, true)
	if d.get("split"):
		for i in d.split_count:
			game.spawn_enemy(d.split, global_position + Vector2(randf_range(-20, 20), randf_range(-20, 20)), false)
	game.on_enemy_killed(self)
	game.death_pop(sprite.texture, sprite.global_position + sprite.offset * sprite.scale, d.radius)
	queue_free()
