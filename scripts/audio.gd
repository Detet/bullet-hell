extends Node
## Sound manager (autoload "Audio"). Audio.play("hit") anywhere.
## Pooled players, small random pitch so repeats don't sound robotic,
## and a per-sound cooldown so 50 hits in one frame don't stack into noise.

const POOL := 24
var players: Array[AudioStreamPlayer] = []
var streams := {}
var last_played := {}
var music := AudioStreamPlayer.new()
var ambience := AudioStreamPlayer.new()
var next := 0

const VOLUME := {  # dB per sound, tweak to taste
	"hit": -12, "splat": -9, "coin": -16, "shard": -14, "dash": -8, "levelup": -4,
	"explode": -6, "capture": -3, "shockwave": -6, "frost": -6, "volley": -8,
	"shoot": -18, "swing": -12, "spit": -14, "leap": -12, "hurt": -4, "block": -10,
	"click": -10, "heartbeat": -4, "buy": -6, "fuse": -14, "wave": -6,
}
const MIN_GAP := 0.045  # seconds between two plays of the same sound

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), -6)
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		players.append(p)
	var dir := DirAccess.open("res://assets/sfx")
	if dir:
		for f in dir.get_files():
			if f.ends_with(".wav") or f.ends_with(".wav.import"):
				var name := f.get_basename().replace(".wav", "")
				streams[name] = load("res://assets/sfx/%s.wav" % name)
	_loop(music, "res://assets/music/forest_loop.wav", -8)
	_loop(ambience, "res://assets/music/ambience.wav", -14)

func _loop(p: AudioStreamPlayer, path: String, db: float) -> void:
	var s: AudioStreamWAV = load(path)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	p.stream = s
	p.volume_db = db
	p.bus = "Music"
	add_child(p)
	p.play()

## name: file in assets/sfx without .wav. "shard" picks shard0..4 by `step`.
func play(name: String, pitch_var := 0.08, db_offset := 0.0, step := -1) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - last_played.get(name, -1.0) < MIN_GAP:
		return
	last_played[name] = now
	var key := name if step < 0 else "%s%d" % [name, step % 5]
	if not streams.has(key):
		return
	var p := players[next]
	next = (next + 1) % POOL
	p.stream = streams[key]
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.volume_db = VOLUME.get(name, -10) + db_offset
	p.play()
