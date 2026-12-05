extends Node
class_name TrainAudioDirector

var ambient_player: AudioStreamPlayer
var effect_player: AudioStreamPlayer
var footstep_player: AudioStreamPlayer
var ui_player: AudioStreamPlayer
var volume_master := 0.75

var _ambience_stream: AudioStream
var _discovery_stream: AudioStream
var _chapter_stream: AudioStream
var _footstep_stone_stream: AudioStream
var _footstep_water_stream: AudioStream
var _ui_click_stream: AudioStream
var _ending_streams: Dictionary = {}

func _ready() -> void:
	_ambience_stream = _load_wav("res://assets/audio/train_ambience.wav", true)
	_discovery_stream = _load_wav("res://assets/audio/echo_discovery.wav", false)
	_chapter_stream = _load_wav("res://assets/audio/chapter_transition.wav", false)
	_footstep_stone_stream = _load_wav("res://assets/audio/footstep_stone.wav", false)
	_footstep_water_stream = _load_wav("res://assets/audio/footstep_water.wav", false)
	_ui_click_stream = _load_wav("res://assets/audio/ui_click.wav", false)
	_ending_streams["free"] = _load_wav("res://assets/audio/ending_free.wav", false)
	_ending_streams["loop"] = _load_wav("res://assets/audio/ending_loop.wav", false)
	_ending_streams["takeover"] = _load_wav("res://assets/audio/ending_takeover.wav", false)

	ambient_player = AudioStreamPlayer.new()
	ambient_player.name = "TrainAmbiencePlayer"
	ambient_player.volume_db = -14.0
	add_child(ambient_player)
	if _ambience_stream != null:
		ambient_player.stream = _ambience_stream
		ambient_player.finished.connect(_on_ambience_finished)
		ambient_player.play()

	effect_player = AudioStreamPlayer.new()
	effect_player.name = "MemorySignalPlayer"
	effect_player.volume_db = -6.0
	add_child(effect_player)

	footstep_player = AudioStreamPlayer.new()
	footstep_player.name = "FootstepPlayer"
	footstep_player.volume_db = -16.0
	add_child(footstep_player)

	ui_player = AudioStreamPlayer.new()
	ui_player.name = "UIFeedbackPlayer"
	ui_player.volume_db = -12.0
	add_child(ui_player)

	set_master_volume(volume_master)

func _load_wav(path: String, loop_audio: bool) -> AudioStream:
	if not ResourceLoader.exists(path):
		push_warning("Missing audio resource: %s" % path)
		return null
	var loaded: Resource = load(path)
	if loaded is AudioStreamWAV:
		var wav := (loaded as AudioStreamWAV).duplicate() as AudioStreamWAV
		if loop_audio:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var bytes_per_frame := 2 * (2 if wav.stereo else 1)
			wav.loop_end = int(wav.data.size() / maxi(1, bytes_per_frame))
		return wav
	if loaded is AudioStream:
		return loaded as AudioStream
	return null

func _on_ambience_finished() -> void:
	if is_instance_valid(ambient_player) and ambient_player.stream != null:
		ambient_player.play()

func play_discovery() -> void:
	if is_instance_valid(effect_player) and _discovery_stream != null:
		effect_player.stream = _discovery_stream
		effect_player.pitch_scale = randf_range(0.97, 1.03)
		effect_player.play()

func play_chapter_transition() -> void:
	if is_instance_valid(effect_player) and _chapter_stream != null:
		effect_player.stream = _chapter_stream
		effect_player.pitch_scale = 1.0
		effect_player.play()

func play_footstep(in_water: bool, is_running: bool) -> void:
	if not is_instance_valid(footstep_player):
		return
	var stream := _footstep_water_stream if in_water else _footstep_stone_stream
	if stream == null:
		return
	footstep_player.stream = stream
	footstep_player.volume_db = -13.0 if is_running else -18.0
	footstep_player.pitch_scale = randf_range(0.92, 1.09)
	footstep_player.play()

func play_ui_click() -> void:
	if is_instance_valid(ui_player) and _ui_click_stream != null:
		ui_player.stream = _ui_click_stream
		ui_player.pitch_scale = randf_range(0.98, 1.04)
		ui_player.play()

func play_ending_chord(ending_id: String = "free") -> void:
	if not is_instance_valid(effect_player):
		return
	var stream: AudioStream = _ending_streams.get(ending_id, _ending_streams.get("free", null))
	if stream != null:
		effect_player.stream = stream
		effect_player.pitch_scale = 1.0
		effect_player.play()

func set_zone_pitch(chapter_idx: int) -> void:
	if not is_instance_valid(ambient_player):
		return
	var pitches: Array[float] = [1.0, 0.96, 0.92, 0.88, 1.04, 0.90, 0.84]
	var target := pitches[clampi(chapter_idx, 0, pitches.size() - 1)]
	ambient_player.pitch_scale = lerpf(ambient_player.pitch_scale, target, 0.08)

func set_master_volume(value: float) -> void:
	volume_master = clampf(value, 0.0, 1.0)
	AudioServer.set_bus_mute(0, volume_master <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.001, volume_master)))

func get_master_volume() -> float:
	return volume_master
