extends Node
## Pooled 2D/3D audio manager with segmented rifle shots and safe missing-stream handling.

const RIFLE_SEGMENTS: Array[Vector2] = [
	Vector2(0.000, 0.222),
	Vector2(0.222, 0.440),
	Vector2(0.440, 0.725),
	Vector2(0.725, 0.980),
	Vector2(0.980, 1.441),
	Vector2(1.441, 1.650),
	Vector2(1.650, 2.057),
	Vector2(2.057, 2.790),
]

const STREAM_PATHS := {
	"rifle_segments": "res://assets/audio/weapons/rifle_shooting_segments.wav",
	"pistol": "res://assets/audio/weapons/pistol.wav",
	"smg": "res://assets/audio/weapons/smg.wav",
	"reload": "res://assets/audio/weapons/reload.wav",
	"change_weapon": "res://assets/audio/weapons/change_weapon.wav",
	"no_bullets": "res://assets/audio/weapons/no_bullets.wav",
	"footstep_ground": "res://assets/audio/player/footstep_ground.ogg",
	"footstep_metal": "res://assets/audio/player/footstep_metal.ogg",
	"footstep_jump": "res://assets/audio/player/footstep_jump.wav",
	"explosion": "res://assets/audio/combat/standard_explosion.wav",
	"door_open": "res://assets/audio/combat/door_open.wav",
	"hitmarker": "res://assets/audio/generated/hitmarker.wav",
	"headshot_dink": "res://assets/audio/generated/headshot_dink.wav",
	"shotgun": "res://assets/audio/generated/shotgun_blast.wav",
	"grenade_pin": "res://assets/audio/generated/grenade_pin.wav",
	"grenade_bounce": "res://assets/audio/generated/grenade_bounce.wav",
	"c4_beep": "res://assets/audio/generated/c4_beep.wav",
	"radio_squelch": "res://assets/audio/generated/radio_squelch.wav",
	"nvg_toggle": "res://assets/audio/generated/nvg_toggle.wav",
	"ui_hover": "res://assets/audio/generated/ui_hover.wav",
	"ui_click": "res://assets/audio/generated/ui_click.wav",
	"objective_complete": "res://assets/audio/generated/objective_complete.wav",
	"melee_slash": "res://assets/audio/generated/melee_slash.wav",
	"player_hurt": "res://assets/audio/generated/player_hurt.wav",
	"syringe_heal": "res://assets/audio/generated/syringe_heal.wav",
	"menu_theme": "res://assets/audio/music/menu_theme.wav",
	"combat_action": "res://assets/audio/music/combat_action.mp3",
	"cmd_move": "res://assets/audio/voices/cmd_move.wav",
	"cmd_follow": "res://assets/audio/voices/cmd_follow.wav",
	"cmd_hold": "res://assets/audio/voices/cmd_hold.wav",
	"cmd_incoming": "res://assets/audio/voices/cmd_incoming.wav",
	"cmd_grenade": "res://assets/audio/voices/cmd_grenade.wav",
	"cmd_down": "res://assets/audio/voices/cmd_down.wav",
	"cmd_reviving": "res://assets/audio/voices/cmd_reviving.wav",
	"cmd_revived": "res://assets/audio/voices/cmd_revived.wav",
	"enemy_contact": "res://assets/audio/voices/enemy_contact.wav",
	"enemy_flank": "res://assets/audio/voices/enemy_flank.wav",
	"enemy_down": "res://assets/audio/voices/enemy_down.wav",
	"kill_double": "res://assets/audio/voices/kill_double.wav",
	"kill_triple": "res://assets/audio/voices/kill_triple.wav",
	"kill_knife": "res://assets/audio/voices/kill_knife.wav",
}

const POOL_2D_SIZE := 10
const POOL_3D_SIZE := 20

var _streams: Dictionary = {}
var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _music_player: AudioStreamPlayer = null
var _voice_player: AudioStreamPlayer = null
var _current_music_key: String = ""
var _next_2d: int = 0
var _next_3d: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for key in STREAM_PATHS:
		var path: String = STREAM_PATHS[key]
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream:
				_streams[key] = stream

	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Ambience"
	add_child(_music_player)

	_voice_player = AudioStreamPlayer.new()
	_voice_player.bus = "SFX"
	add_child(_voice_player)

	for _i in range(POOL_2D_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "UI"
		add_child(p)
		_pool_2d.append(p)

	for _i in range(POOL_3D_SIZE):
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 6.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_pool_3d.append(p3)


func play_music(key: String, volume_db: float = -7.0) -> void:
	if not _music_player or _current_music_key == key and _music_player.playing:
		return
	var stream := _streams.get(key) as AudioStream
	if not stream:
		return
	if stream is AudioStreamWAV:
		var wav := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
		stream = wav
	elif stream is AudioStreamMP3:
		var mp3 := (stream as AudioStreamMP3).duplicate() as AudioStreamMP3
		mp3.loop = true
		stream = mp3
	_current_music_key = key
	_music_player.stop()
	_music_player.stream = stream
	_music_player.volume_db = volume_db
	_music_player.play()


func stop_music() -> void:
	_current_music_key = ""
	if _music_player:
		_music_player.stop()


func play_voice(key: String, volume_db: float = 0.0) -> void:
	var stream := _streams.get(key) as AudioStream
	if not stream or not _voice_player:
		return
	_voice_player.stop()
	_voice_player.stream = stream
	_voice_player.volume_db = volume_db
	_voice_player.play()


func has_stream(key: String) -> bool:
	return _streams.has(key)


func play_ui(key: String, volume_db: float = 0.0, pitch_var: float = 0.03, bus: String = "UI") -> void:
	var stream := _streams.get(key) as AudioStream
	if not stream or _pool_2d.is_empty():
		return
	var player := _pool_2d[_next_2d]
	_next_2d = (_next_2d + 1) % _pool_2d.size()
	player.stop()
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	player.play()


func play_3d(
	key: String,
	world_pos: Vector3,
	bus: String = "SFX",
	volume_db: float = 0.0,
	pitch_var: float = 0.08,
	max_dist: float = 55.0
) -> void:
	var stream := _streams.get(key) as AudioStream
	if not stream or _pool_3d.is_empty():
		return
	if not is_inside_tree():
		return
	var player := _pool_3d[_next_3d]
	_next_3d = (_next_3d + 1) % _pool_3d.size()
	player.stop()
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db
	player.max_distance = max_dist
	player.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	player.global_position = world_pos
	player.play()


func play_rifle_segment(world_pos: Vector3, is_player: bool = true) -> void:
	var stream := _streams.get("rifle_segments") as AudioStream
	if not stream:
		play_3d("smg", world_pos, "Weapons", -2.0 if is_player else -5.0, 0.07, 65.0)
		return
	var seg: Vector2 = RIFLE_SEGMENTS[randi() % RIFLE_SEGMENTS.size()]
	var dur := maxf(0.08, seg.y - seg.x)
	if is_player:
		var player := _pool_2d[_next_2d]
		_next_2d = (_next_2d + 1) % _pool_2d.size()
		player.stop()
		player.stream = stream
		player.bus = "Weapons"
		player.volume_db = -1.5
		player.pitch_scale = 1.0 + randf_range(-0.04, 0.04)
		player.play(seg.x)
		_schedule_stop(player, dur)
	else:
		var p3 := _pool_3d[_next_3d]
		_next_3d = (_next_3d + 1) % _pool_3d.size()
		p3.stop()
		p3.stream = stream
		p3.bus = "Weapons"
		p3.volume_db = -4.0
		p3.max_distance = 65.0
		p3.pitch_scale = 0.94 + randf_range(-0.06, 0.06)
		p3.global_position = world_pos
		p3.play(seg.x)
		_schedule_stop(p3, dur)


func _schedule_stop(player: Node, delay: float) -> void:
	if not is_inside_tree():
		return
	var token := player.get_instance_id()
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if is_instance_id_valid(token) and is_instance_valid(player) and player.has_method("stop"):
			player.stop()
	, CONNECT_ONE_SHOT)
