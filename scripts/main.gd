extends Node3D

const PlayerScene: PackedScene = preload("res://scenes/player.tscn")
const BuilderScript = preload("res://scripts/environment_builder.gd")

const SPAWN_POSITION := Vector3(0.0, 0.08, 24.5)
const INTERACT_RANGE := 4.4

@export var max_remote_interact_distance := 5.6

var builder: TrainEnvironmentBuilder
var story: StoryManager
var network: TrainNetwork
var save_manager: TrainSaveManager
var audio_director: TrainAudioDirector
var world_env: WorldEnvironment
var player: TrainPlayer
var remote_players_root: Node3D
var remote_players: Dictionary = {}
var chapter_zones: Array[ChapterZone] = []

var ui: CanvasLayer
var menu_panel: PanelContainer
var objective_label: Label
var chapter_label: Label
var total_label: Label
var status_label: Label
var message_label: Label
var interact_prompt_label: Label
var memory_panel: PanelContainer
var memory_text_label: Label
var progress_bar: ProgressBar
var join_address: LineEdit
var host_button: Button
var mobile_pad: Control
var touch_toggle_button: CheckButton
var volume_slider: HSlider
var ending_panel: PanelContainer
var active_ending_summary: PanelContainer

var interactables: Array[Node3D] = []
var focused_interactable: TrainInteractable
var menu_visible := true
var force_touch_controls := false
var world_built := false
var network_send_timer := 0.0
var message_timer := 0.0
var memory_timer := 0.0
var current_zone_index := 0

func _ready() -> void:
	_configure_input()
	force_touch_controls = OS.has_feature("mobile")
	_wire_scene_systems()
	_build_ui()
	_build_world()

	var saved_data := save_manager.load_data()
	story.begin()
	if not saved_data.is_empty():
		story.load_state(saved_data)
		if saved_data.has("audio_volume"):
			var vol := clampf(float(saved_data.get("audio_volume", 0.75)), 0.0, 1.0)
			audio_director.set_master_volume(vol)
			if is_instance_valid(volume_slider):
				volume_slider.value = vol
		if saved_data.has("touch_controls"):
			force_touch_controls = bool(saved_data.get("touch_controls", force_touch_controls))
			if is_instance_valid(touch_toggle_button):
				touch_toggle_button.button_pressed = force_touch_controls
		_sync_echo_visuals_to_story()
		if saved_data.has("player_z"):
			var sx := clampf(float(saved_data.get("player_x", 0.0)), -16.0, 16.0)
			var sz := clampf(float(saved_data.get("player_z", SPAWN_POSITION.z)), -176.0, 29.0)
			player.position = Vector3(sx, 0.08, sz)
		if not story.chosen_ending.is_empty():
			_apply_ending_world_effects(story.chosen_ending)
	_refresh_echo_locks()
	_update_total_hud()
	_show_menu()

func _wire_scene_systems() -> void:
	world_env = get_node_or_null("NightAtmosphere") as WorldEnvironment
	story = get_node_or_null("StoryManager") as StoryManager
	network = get_node_or_null("TrainNetwork") as TrainNetwork
	save_manager = get_node_or_null("SaveManager") as TrainSaveManager
	audio_director = get_node_or_null("AudioDirector") as TrainAudioDirector
	remote_players_root = get_node_or_null("RemotePlayersRoot") as Node3D
	if remote_players_root == null:
		remote_players_root = Node3D.new()
		remote_players_root.name = "RemotePlayersRoot"
		add_child(remote_players_root)

	story.objective_updated.connect(_on_objective_updated)
	story.chapter_changed.connect(_on_chapter_changed)
	story.ending_selected.connect(_on_ending_selected)

	network.connection_message.connect(_show_message)
	network.peer_list_changed.connect(_on_peer_list_changed)
	network.peer_joined_server.connect(_on_peer_joined_server)
	network.remote_interact_triggered.connect(_on_remote_interact_triggered)

	var chapters_root := get_node_or_null("ChaptersRoot")
	if chapters_root != null:
		for child in chapters_root.get_children():
			if child is ChapterZone:
				chapter_zones.append(child as ChapterZone)
	chapter_zones.sort_custom(func(a: ChapterZone, b: ChapterZone) -> bool: return a.chapter_index < b.chapter_index)

func _configure_input() -> void:
	_ensure_action("move_forward", [KEY_W, KEY_UP])
	_ensure_action("move_back", [KEY_S, KEY_DOWN])
	_ensure_action("move_left", [KEY_A, KEY_LEFT])
	_ensure_action("move_right", [KEY_D, KEY_RIGHT])
	_ensure_action("interact", [KEY_E, KEY_ENTER])
	_ensure_action("run", [KEY_SHIFT])

func _ensure_action(action: String, keys: Array[int]) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)

func _build_world() -> void:
	if world_built:
		return
	world_built = true
	var platform_base := get_node_or_null("PlatformBase") as Node3D
	var echoes_root := get_node_or_null("EchoesRoot") as Node3D
	builder = BuilderScript.new()
	interactables = builder.build(self, chapter_zones, platform_base, echoes_root)

	player = get_node_or_null("LocalPlayer") as TrainPlayer
	if player == null:
		player = PlayerScene.instantiate() as TrainPlayer
		player.name = "LocalPlayer"
		player.position = SPAWN_POSITION
		add_child(player)
	player.is_local_player = true
	player.interact_requested.connect(_on_interact_requested)
	player.pause_requested.connect(_on_pause_requested)
	player.footstep_triggered.connect(_on_player_footstep)

func _process(delta: float) -> void:
	if player == null:
		return
	network_send_timer += delta
	if network_send_timer >= 0.065:
		network_send_timer = 0.0
		network.send_state(player.global_position, player.rotation.y, player.is_running_active())
	_sync_remote_players()
	_update_focused_interactable()
	_update_zone_atmosphere_and_props(delta)

	if message_timer > 0.0:
		message_timer -= delta
		if message_timer <= 0.0 and is_instance_valid(message_label):
			message_label.text = ""
	if memory_timer > 0.0:
		memory_timer -= delta
		if memory_timer <= 0.0 and is_instance_valid(memory_panel):
			memory_panel.visible = false

func _get_zone_for_z(z_pos: float) -> ChapterZone:
	for zone in chapter_zones:
		if is_instance_valid(zone) and zone.contains_z(z_pos):
			return zone
	return chapter_zones[0] if not chapter_zones.is_empty() else null

func _update_zone_atmosphere_and_props(delta: float) -> void:
	var forward := -player.camera.global_transform.basis.z.normalized() if is_instance_valid(player.camera) else -player.global_transform.basis.z.normalized()
	for zone in chapter_zones:
		if is_instance_valid(zone):
			zone.update_zone_animations(delta, player.global_position, forward)
	var active_zone := _get_zone_for_z(player.global_position.z)
	if active_zone == null:
		return
	current_zone_index = active_zone.chapter_index
	if is_instance_valid(audio_director):
		audio_director.set_zone_pitch(current_zone_index)
	if story.chosen_ending.is_empty() and world_env != null and world_env.environment != null:
		var env := world_env.environment
		var t := minf(delta * 1.8, 1.0)
		env.fog_light_color = env.fog_light_color.lerp(active_zone.fog_color, t)
		env.fog_density = lerpf(env.fog_density, active_zone.fog_density, t)
		env.ambient_light_color = env.ambient_light_color.lerp(active_zone.ambient_color, t)

func _on_player_footstep(is_running: bool) -> void:
	if not is_instance_valid(audio_director):
		return
	var active_zone := _get_zone_for_z(player.global_position.z)
	var in_water := active_zone != null and active_zone.has_water_floor
	audio_director.play_footstep(in_water, is_running)

func _update_focused_interactable() -> void:
	var best: TrainInteractable = null
	if not menu_visible and not ending_panel.visible and active_ending_summary == null:
		var best_score := 9999.0
		var player_center := player.global_position + Vector3(0.0, 1.15, 0.0)
		var forward := -player.camera.global_transform.basis.z.normalized() if is_instance_valid(player.camera) else -player.global_transform.basis.z.normalized()
		for node in interactables:
			if not (node is TrainInteractable) or not is_instance_valid(node):
				continue
			var item := node as TrainInteractable
			if item.consumed:
				continue
			var offset := item.global_position - player_center
			var dist := offset.length()
			if dist > INTERACT_RANGE:
				continue
			var dir := offset.normalized()
			var aim_dot := forward.dot(dir)
			if aim_dot < -0.15 and dist > 2.0:
				continue
			var score := dist - aim_dot * 1.6
			if score < best_score:
				best_score = score
				best = item
	if focused_interactable != best:
		if is_instance_valid(focused_interactable):
			focused_interactable.set_highlighted(false)
		focused_interactable = best
		if is_instance_valid(focused_interactable):
			focused_interactable.set_highlighted(true)
	if is_instance_valid(interact_prompt_label):
		if is_instance_valid(focused_interactable):
			if focused_interactable.locked:
				var active_ch := story.current_chapter()
				interact_prompt_label.text = "SEALED — Complete Chapter %02d (%s) first" % [story.chapter_index + 1, str(active_ch.title)]
			else:
				var hint := "TAP INTERACT" if force_touch_controls else "[E]"
				interact_prompt_label.text = "%s  Recover %s" % [hint, focused_interactable.display_name]
			interact_prompt_label.visible = true
		else:
			interact_prompt_label.visible = false

func _sync_remote_players() -> void:
	var my_id := multiplayer.get_unique_id()
	for key in network.remote_states.keys():
		var id := int(key)
		if id == my_id:
			continue
		var data: Dictionary = network.remote_states[id]
		if not remote_players.has(id):
			var proxy := PlayerScene.instantiate() as TrainPlayer
			proxy.name = "RemotePlayer_%d" % id
			proxy.is_local_player = false
			proxy.position = data.position
			remote_players_root.add_child(proxy)
			remote_players[id] = proxy
		var p: TrainPlayer = remote_players[id]
		p.set_remote_state(data.position, float(data.yaw), bool(data.get("running", false)))
	for key in remote_players.keys():
		if not network.remote_states.has(key):
			var old: Node = remote_players[key]
			if is_instance_valid(old):
				old.queue_free()
			remote_players.erase(key)

func _on_remote_interact_triggered(peer_id: int) -> void:
	if remote_players.has(peer_id):
		var p: TrainPlayer = remote_players[peer_id]
		if is_instance_valid(p):
			p.play_interact_animation()

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.name = "GameUI"
	add_child(ui)

	var root := Control.new()
	root.name = "HUDRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)

	var title := Label.new()
	title.text = "THE LAST TRAIN"
	title.position = Vector2(26, 20)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	root.add_child(title)

	chapter_label = Label.new()
	chapter_label.position = Vector2(28, 54)
	chapter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chapter_label.add_theme_font_size_override("font_size", 16)
	chapter_label.add_theme_color_override("font_color", Color(1.0, 0.68, 0.34))
	chapter_label.text = "CHAPTER 01  /  PLATFORM ZERO"
	root.add_child(chapter_label)

	objective_label = Label.new()
	objective_label.position = Vector2(28, 82)
	objective_label.size = Vector2(540, 44)
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_label.add_theme_font_size_override("font_size", 15)
	objective_label.add_theme_color_override("font_color", Color(0.82, 0.87, 0.97))
	root.add_child(objective_label)

	progress_bar = ProgressBar.new()
	progress_bar.position = Vector2(28, 128)
	progress_bar.size = Vector2(250, 10)
	progress_bar.show_percentage = false
	progress_bar.max_value = 3
	progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(progress_bar)

	total_label = Label.new()
	total_label.position = Vector2(290, 122)
	total_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	total_label.add_theme_font_size_override("font_size", 13)
	total_label.add_theme_color_override("font_color", Color(0.58, 0.72, 0.94))
	total_label.text = "Echoes: 0 / 22"
	root.add_child(total_label)

	status_label = Label.new()
	status_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	status_label.offset_left = -300
	status_label.offset_right = -110
	status_label.offset_top = 24
	status_label.offset_bottom = 50
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color(0.62, 0.76, 0.95))
	status_label.text = "SOLO  /  OFFLINE"
	root.add_child(status_label)

	var pause_btn := _make_button("MENU", _on_pause_requested)
	pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.offset_left = -98
	pause_btn.offset_right = -20
	pause_btn.offset_top = 18
	pause_btn.offset_bottom = 54
	pause_btn.custom_minimum_size = Vector2(78, 36)
	root.add_child(pause_btn)

	message_label = Label.new()
	message_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	message_label.offset_top = 158
	message_label.offset_bottom = 192
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message_label.add_theme_font_size_override("font_size", 15)
	message_label.add_theme_color_override("font_color", Color(0.80, 0.89, 1.0))
	root.add_child(message_label)

	interact_prompt_label = Label.new()
	interact_prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	interact_prompt_label.offset_left = -290
	interact_prompt_label.offset_right = 290
	interact_prompt_label.offset_top = -225
	interact_prompt_label.offset_bottom = -192
	interact_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interact_prompt_label.visible = false
	interact_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interact_prompt_label.add_theme_font_size_override("font_size", 16)
	interact_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.76, 0.40))
	root.add_child(interact_prompt_label)

	_build_memory_panel(root)
	_build_menu_panel(root)
	_build_mobile_controls(root)
	_build_ending_panel(root)

func _build_memory_panel(root: Control) -> void:
	memory_panel = PanelContainer.new()
	memory_panel.visible = false
	memory_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	memory_panel.offset_left = -280
	memory_panel.offset_right = 280
	memory_panel.offset_top = -175
	memory_panel.offset_bottom = -42
	memory_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	memory_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.015, 0.025, 0.065, 0.94), Color(0.22, 0.46, 0.88, 0.88)))
	root.add_child(memory_panel)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 6)
	memory_panel.add_child(col)

	var header := Label.new()
	header.text = "MEMORY RECOVERED"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(0.35, 0.72, 1.0))
	col.add_child(header)

	memory_text_label = Label.new()
	memory_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	memory_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	memory_text_label.add_theme_font_size_override("font_size", 15)
	memory_text_label.add_theme_color_override("font_color", Color(0.92, 0.94, 1.0))
	col.add_child(memory_text_label)

func _build_menu_panel(root: Control) -> void:
	menu_panel = PanelContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	menu_panel.offset_left = -235
	menu_panel.offset_right = 235
	menu_panel.offset_top = -295
	menu_panel.offset_bottom = 295
	menu_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.012, 0.02, 0.052, 0.97), Color(0.22, 0.40, 0.78, 0.92)))
	root.add_child(menu_panel)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	menu_panel.add_child(col)

	var title := Label.new()
	title.text = "THE LAST TRAIN"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.78, 0.86, 1.0))
	col.add_child(title)

	var sub := Label.new()
	sub.text = "THE WORLD FORGOT ITS FINAL STOP."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color(1.0, 0.62, 0.30))
	col.add_child(sub)

	var story_text := Label.new()
	story_text.text = "A 7-chapter mystery for 1-4 players.\nRecover 22 echoes along the night platform\nand decide what the train was built to carry."
	story_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_text.add_theme_font_size_override("font_size", 13)
	story_text.add_theme_color_override("font_color", Color(0.74, 0.80, 0.92))
	col.add_child(story_text)

	col.add_child(_make_button("CONTINUE / RESUME JOURNEY", _start_or_resume))
	col.add_child(_make_button("NEW JOURNEY / RESET SAVE", _new_journey))

	host_button = _make_button("HOST CO-OP SESSION (UDP 2456)", _toggle_host_or_leave)
	col.add_child(host_button)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	join_address = LineEdit.new()
	join_address.placeholder_text = "Host IP (or IP:2456)"
	join_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_address.custom_minimum_size = Vector2(210, 38)
	join_row.add_child(join_address)
	var join_button := _make_button("JOIN", _join_game)
	join_button.custom_minimum_size = Vector2(86, 38)
	join_row.add_child(join_button)
	col.add_child(join_row)

	var vol_row := HBoxContainer.new()
	vol_row.add_theme_constant_override("separation", 10)
	var vol_label := Label.new()
	vol_label.text = "Audio Volume"
	vol_label.add_theme_font_size_override("font_size", 13)
	vol_label.add_theme_color_override("font_color", Color(0.76, 0.83, 0.95))
	vol_row.add_child(vol_label)
	volume_slider = HSlider.new()
	volume_slider.min_value = 0.0
	volume_slider.max_value = 1.0
	volume_slider.step = 0.05
	volume_slider.value = audio_director.get_master_volume()
	volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume_slider.value_changed.connect(_on_volume_changed)
	vol_row.add_child(volume_slider)
	col.add_child(vol_row)

	touch_toggle_button = CheckButton.new()
	touch_toggle_button.text = "On-Screen Touch Controls"
	touch_toggle_button.button_pressed = force_touch_controls
	touch_toggle_button.focus_mode = Control.FOCUS_NONE
	touch_toggle_button.add_theme_font_size_override("font_size", 13)
	touch_toggle_button.toggled.connect(_on_touch_toggle)
	col.add_child(touch_toggle_button)

	var controls := Label.new()
	controls.text = "WASD / Arrows: Move   Mouse / Drag: Look\nE / Enter: Interact   Shift: Run   Esc: Menu"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_theme_font_size_override("font_size", 11)
	controls.add_theme_color_override("font_color", Color(0.55, 0.63, 0.78))
	col.add_child(controls)

func _build_mobile_controls(root: Control) -> void:
	mobile_pad = Control.new()
	mobile_pad.name = "MobileTouchControls"
	mobile_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mobile_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mobile_pad.visible = false
	root.add_child(mobile_pad)

	var dpad_holder := Control.new()
	dpad_holder.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	dpad_holder.offset_left = 24
	dpad_holder.offset_right = 216
	dpad_holder.offset_top = -216
	dpad_holder.offset_bottom = -24
	dpad_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mobile_pad.add_child(dpad_holder)

	var dirs := [
		{"text":"▲", "pos":Vector2(66, 4), "vec":Vector2(0, -1)},
		{"text":"▼", "pos":Vector2(66, 128), "vec":Vector2(0, 1)},
		{"text":"◀", "pos":Vector2(4, 66), "vec":Vector2(-1, 0)},
		{"text":"▶", "pos":Vector2(128, 66), "vec":Vector2(1, 0)}
	]
	for item in dirs:
		var b := _make_styled_button(str(item.text))
		b.position = item.pos
		b.size = Vector2(58, 58)
		b.custom_minimum_size = Vector2(58, 58)
		b.button_down.connect(_on_touch_direction_down.bind(item.vec))
		b.button_up.connect(_on_touch_direction_up.bind(item.vec))
		dpad_holder.add_child(b)

	var interact_button := _make_button("INTERACT", _on_touch_interact_pressed)
	interact_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	interact_button.offset_left = -164
	interact_button.offset_right = -24
	interact_button.offset_top = -104
	interact_button.offset_bottom = -40
	interact_button.custom_minimum_size = Vector2(140, 64)
	mobile_pad.add_child(interact_button)

	var run_button := _make_styled_button("RUN: OFF")
	run_button.toggle_mode = true
	run_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	run_button.offset_left = -164
	run_button.offset_right = -24
	run_button.offset_top = -172
	run_button.offset_bottom = -118
	run_button.custom_minimum_size = Vector2(140, 54)
	run_button.toggled.connect(_on_touch_run_toggled.bind(run_button))
	mobile_pad.add_child(run_button)

func _on_touch_interact_pressed() -> void:
	if is_instance_valid(player):
		player.interact_requested.emit(player)

func _on_touch_run_toggled(toggled_on: bool, btn: Button) -> void:
	btn.text = "RUN: ON" if toggled_on else "RUN: OFF"
	if is_instance_valid(player):
		player.set_touch_running(toggled_on)

func _on_touch_direction_down(direction: Vector2) -> void:
	if is_instance_valid(player):
		player.set_touch_direction(direction, true)

func _on_touch_direction_up(direction: Vector2) -> void:
	if is_instance_valid(player):
		player.set_touch_direction(direction, false)

func _on_volume_changed(val: float) -> void:
	if is_instance_valid(audio_director):
		audio_director.set_master_volume(val)

func _on_touch_toggle(toggled_on: bool) -> void:
	force_touch_controls = toggled_on
	if is_instance_valid(mobile_pad):
		mobile_pad.visible = force_touch_controls and not menu_visible and not ending_panel.visible

func _build_ending_panel(root: Control) -> void:
	ending_panel = PanelContainer.new()
	ending_panel.visible = false
	ending_panel.set_anchors_preset(Control.PRESET_CENTER)
	ending_panel.offset_left = -265
	ending_panel.offset_right = 265
	ending_panel.offset_top = -195
	ending_panel.offset_bottom = 195
	ending_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.012, 0.015, 0.04, 0.98), Color(0.80, 0.50, 0.22, 0.95)))
	root.add_child(ending_panel)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 12)
	ending_panel.add_child(col)

	var title := Label.new()
	title.text = "THE FINAL SIGNAL"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.74, 0.39))
	col.add_child(title)

	var intro := Label.new()
	intro.text = "Three futures wait beyond the terminus.\nChoose what the train will become."
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro.add_theme_color_override("font_color", Color(0.84, 0.87, 0.96))
	col.add_child(intro)

	col.add_child(_make_button("FREE THE LOST", func(): _choose_ending_action("free")))
	col.add_child(_make_button("PRESERVE THE LOOP", func(): _choose_ending_action("loop")))
	col.add_child(_make_button("BECOME THE CONDUCTOR", func(): _choose_ending_action("takeover")))

func _panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 20
	s.content_margin_right = 20
	s.content_margin_top = 16
	s.content_margin_bottom = 16
	return s

func _make_styled_button(text_value: String) -> Button:
	var b := Button.new()
	b.text = text_value
	b.custom_minimum_size = Vector2(0, 40)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.045, 0.075, 0.15, 0.95)
	normal.border_color = Color(0.20, 0.38, 0.68, 0.95)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(5)
	normal.content_margin_top = 7
	normal.content_margin_bottom = 7
	b.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.08, 0.14, 0.28, 1.0)
	hover.border_color = Color(0.40, 0.64, 1.0, 1.0)
	b.add_theme_stylebox_override("hover", hover)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.14, 0.24, 0.44, 1.0)
	pressed.border_color = Color(1.0, 0.68, 0.34, 1.0)
	b.add_theme_stylebox_override("pressed", pressed)
	return b

func _make_button(text_value: String, callback: Callable) -> Button:
	var b := _make_styled_button(text_value)
	b.pressed.connect(callback)
	return b

func _refresh_network_menu_state() -> void:
	if is_instance_valid(host_button):
		host_button.text = "LEAVE CO-OP SESSION" if network.is_online() else "HOST CO-OP SESSION (UDP 2456)"
	if is_instance_valid(status_label) and not network.is_online():
		status_label.text = "SOLO  /  OFFLINE"

func _show_menu() -> void:
	menu_visible = true
	menu_panel.visible = true
	_refresh_network_menu_state()
	if is_instance_valid(player):
		player.set_controls_enabled(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mobile_pad.visible = false

func _hide_menu() -> void:
	menu_visible = false
	menu_panel.visible = false
	if is_instance_valid(player):
		player.set_controls_enabled(not ending_panel.visible and active_ending_summary == null)
	var capture := not force_touch_controls and not OS.has_feature("mobile") and not ending_panel.visible and active_ending_summary == null
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE
	mobile_pad.visible = force_touch_controls and not ending_panel.visible and active_ending_summary == null

func _on_pause_requested() -> void:
	if ending_panel.visible or active_ending_summary != null:
		return
	audio_director.play_ui_click()
	if menu_visible:
		_hide_menu()
	else:
		_save_progress()
		_show_menu()

func _start_or_resume() -> void:
	audio_director.play_ui_click()
	_hide_menu()
	if story.is_final_ready() and story.chosen_ending.is_empty():
		_open_ending_panel()
	elif story.total_discoveries() == 0:
		_show_message("The last train has arrived. Recover the glowing echoes along the platform.")

func _new_journey() -> void:
	audio_director.play_ui_click()
	network.leave_game()
	save_manager.reset_save()
	story.reset_state()
	for node in interactables:
		if is_instance_valid(node):
			node.call("reset_echo")
	_refresh_echo_locks()
	if is_instance_valid(player):
		player.position = SPAWN_POSITION
		player.yaw = 0.0
		player.rotation.y = 0.0
		player.set_conductor_aura(false)
	if builder != null:
		builder.apply_ending_world_state("", world_env)
	if active_ending_summary != null and is_instance_valid(active_ending_summary):
		active_ending_summary.queue_free()
		active_ending_summary = null
	ending_panel.visible = false
	_update_total_hud()
	_refresh_network_menu_state()
	_hide_menu()
	_show_message("A new timetable has been written. The journey begins again.")
	_save_progress()

func _toggle_host_or_leave() -> void:
	audio_director.play_ui_click()
	if network.is_online():
		network.leave_game()
		_refresh_network_menu_state()
		return
	var err: Error = network.host_game()
	if err == OK:
		_refresh_network_menu_state()
		_hide_menu()
		_show_message("Co-op room opened on UDP 2456. Share your LAN or forwarded IP.")

func _join_game() -> void:
	audio_director.play_ui_click()
	var address := join_address.text.strip_edges()
	if address.is_empty():
		_show_message("Enter the host's IP address first.")
		return
	var err: Error = network.join_game(address)
	if err == OK:
		_refresh_network_menu_state()
		_hide_menu()

func _on_interact_requested(_who: TrainPlayer) -> void:
	if menu_visible or ending_panel.visible or active_ending_summary != null:
		return
	player.play_interact_animation()
	network.send_interact_pulse()
	if not is_instance_valid(focused_interactable) or focused_interactable.consumed:
		_show_message("Nothing answers. Move closer to a glowing echo.")
		return
	var discovery_id := focused_interactable.discovery_id
	if focused_interactable.chapter_index != story.chapter_index:
		if focused_interactable.chapter_index > story.chapter_index:
			_show_message("This signal is sealed. Complete Chapter %02d (%s) first." % [story.chapter_index + 1, str(story.current_chapter().title)])
		else:
			_show_message("This memory belongs to a chapter already passed.")
		return
	if not story.can_activate_discovery(discovery_id):
		_show_message("Signal unavailable. Complete the current chapter objective first.")
		return
	if network.is_online() and not multiplayer.is_server():
		rpc_id(1, "_request_discovery", discovery_id)
		_show_message("Tuning signal with host...")
	else:
		_apply_shared_discovery(discovery_id, true)
		if network.is_online():
			rpc("_sync_discovery", discovery_id)

func validate_remote_discovery_request(sender_position: Vector3, discovery_id: String) -> Dictionary:
	if not sender_position.is_finite():
		return {"ok": false, "reason": "invalid_position", "resync": false}
	var echo := _find_interactable(discovery_id)
	if echo == null:
		return {"ok": false, "reason": "unknown_id", "resync": false}
	if echo.consumed or story.has_discovery(discovery_id):
		return {"ok": false, "reason": "already_consumed", "resync": true}
	if echo.chapter_index != story.chapter_index or not story.can_activate_discovery(discovery_id):
		return {"ok": false, "reason": "chapter_mismatch", "resync": true}
	if sender_position.distance_to(echo.global_position) > max_remote_interact_distance:
		return {"ok": false, "reason": "too_far", "resync": false}
	return {"ok": true, "reason": "ok", "resync": false}

@rpc("any_peer", "call_remote", "reliable")
func _request_discovery(discovery_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not network.remote_states.has(sender):
		return
	var player_state: Dictionary = network.remote_states[sender]
	var verdict := validate_remote_discovery_request(player_state.position as Vector3, discovery_id)
	if not bool(verdict.get("ok", false)):
		if bool(verdict.get("resync", false)):
			rpc_id(sender, "_sync_full_state", story.export_state())
		return
	_apply_shared_discovery(discovery_id, true)
	rpc("_sync_discovery", discovery_id)

@rpc("authority", "call_remote", "reliable")
func _sync_discovery(discovery_id: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_apply_shared_discovery(discovery_id, true)

func _on_peer_joined_server(peer_id: int) -> void:
	if multiplayer.is_server():
		rpc_id(peer_id, "_sync_full_state", story.export_state())
		if is_instance_valid(player):
			network.send_state(player.global_position, player.rotation.y, player.is_running_active())

@rpc("authority", "call_remote", "reliable")
func _sync_full_state(state_data: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	apply_synced_state(state_data)
	_show_message("Synchronized story state with host (%d / %d echoes)." % [story.total_discoveries(), story.total_target()])

func apply_synced_state(state_data: Dictionary) -> void:
	story.load_state(state_data)
	_sync_echo_visuals_to_story()
	_refresh_echo_locks()
	_update_total_hud()
	if not story.chosen_ending.is_empty():
		_apply_ending_world_effects(story.chosen_ending)

func _sync_echo_visuals_to_story() -> void:
	for node in interactables:
		if node is TrainInteractable and is_instance_valid(node):
			var item := node as TrainInteractable
			if story.has_discovery(item.discovery_id):
				item.activate()
			else:
				item.reset_echo()

func _refresh_echo_locks() -> void:
	# Visually seal every uncollected echo outside the currently active chapter so players
	# immediately see which memories are active and which belong to locked future chapters.
	for node in interactables:
		if node is TrainInteractable and is_instance_valid(node):
			var item := node as TrainInteractable
			if not item.consumed:
				var is_unlocked := (item.chapter_index == story.chapter_index) and story.can_activate_discovery(item.discovery_id)
				item.set_locked(not is_unlocked)

func _find_interactable(discovery_id: String) -> TrainInteractable:
	for node in interactables:
		if node is TrainInteractable and is_instance_valid(node) and (node as TrainInteractable).discovery_id == discovery_id:
			return node as TrainInteractable
	return null

func _apply_shared_discovery(discovery_id: String, show_feedback: bool) -> bool:
	var echo := _find_interactable(discovery_id)
	if echo == null or echo.consumed:
		return false
	if echo.chapter_index != story.chapter_index:
		if show_feedback:
			_show_message("Complete Chapter %02d before tuning this signal." % (story.chapter_index + 1))
		return false
	var was_new := story.register_discovery(discovery_id)
	if not was_new:
		return false
	var result: Dictionary = echo.activate()
	_refresh_echo_locks()
	_update_total_hud()
	audio_director.play_discovery()
	_save_progress()
	if show_feedback and bool(result.get("ok", false)):
		_show_memory(str(result.get("name", "MEMORY")), str(result.get("text", "")))
		if not story.is_final_ready():
			_show_message("Echo recovered: %s" % str(result.get("name", "")))
	if story.is_final_ready():
		_open_ending_panel()
	return true

func _open_ending_panel() -> void:
	ending_panel.visible = true
	mobile_pad.visible = false
	if is_instance_valid(player):
		player.set_controls_enabled(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _choose_ending_action(ending_id: String) -> void:
	audio_director.play_ui_click()
	if not story.is_final_ready():
		_show_message("The final signal is not ready yet.")
		return
	if not story.is_valid_ending(ending_id):
		_show_message("Unknown ending selection.")
		return
	if network.is_online() and not multiplayer.is_server():
		rpc_id(1, "_request_ending", ending_id)
	else:
		story.choose_ending(ending_id)
		if network.is_online():
			rpc("_sync_ending", ending_id)

@rpc("any_peer", "call_remote", "reliable")
func _request_ending(ending_id: String) -> void:
	if not multiplayer.is_server():
		return
	if not story.is_final_ready() or not story.is_valid_ending(ending_id):
		return
	story.choose_ending(ending_id)
	rpc("_sync_ending", ending_id)

@rpc("authority", "call_remote", "reliable")
func _sync_ending(ending_id: String) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	if not story.is_final_ready() or not story.is_valid_ending(ending_id):
		return
	story.choose_ending(ending_id)

func _apply_ending_world_effects(ending_id: String) -> void:
	if builder != null:
		builder.apply_ending_world_state(ending_id, world_env)
	if is_instance_valid(player):
		player.set_conductor_aura(ending_id == "takeover")

func _show_memory(title: String, text_value: String) -> void:
	memory_panel.visible = true
	memory_text_label.text = "%s — %s" % [title, text_value]
	memory_timer = 7.5

func _update_total_hud() -> void:
	if is_instance_valid(total_label):
		total_label.text = "Echoes: %d / %d" % [story.total_discoveries(), story.total_target()]

func _on_objective_updated(text_value: String, count: int, target: int) -> void:
	if is_instance_valid(objective_label):
		objective_label.text = "%s  [%d / %d]" % [text_value, count, target]
	if is_instance_valid(progress_bar):
		progress_bar.max_value = maxf(1.0, float(target))
		progress_bar.value = count

func _on_chapter_changed(index: int, title: String) -> void:
	_refresh_echo_locks()
	if is_instance_valid(audio_director) and world_built:
		audio_director.play_chapter_transition()
	_save_progress()
	if is_instance_valid(chapter_label):
		chapter_label.text = "CHAPTER %02d  /  %s" % [index + 1, title.to_upper()]
	if world_built:
		_show_message("CHAPTER %02d — %s" % [index + 1, title.to_upper()])
		if index == StoryManager.CHAPTERS.size() - 1:
			_show_message("The Final Signal is unlocked at the Terminus. Choose the train's fate.")

func _on_ending_selected(ending_id: String, ending_title: String) -> void:
	_save_progress()
	_apply_ending_world_effects(ending_id)
	audio_director.play_ending_chord(ending_id)
	ending_panel.visible = false
	if active_ending_summary != null and is_instance_valid(active_ending_summary):
		active_ending_summary.queue_free()
	var ending := PanelContainer.new()
	ending.set_anchors_preset(Control.PRESET_CENTER)
	ending.offset_left = -265
	ending.offset_right = 265
	ending.offset_top = -125
	ending.offset_bottom = 125
	ending.add_theme_stylebox_override("panel", _panel_style(Color(0.012, 0.02, 0.052, 0.97), Color(0.80, 0.50, 0.22, 0.95)))
	ui.add_child(ending)
	active_ending_summary = ending

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 12)
	ending.add_child(col)

	var title := Label.new()
	title.text = "ENDING: %s" % ending_id.to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(1.0, 0.74, 0.36))
	col.add_child(title)

	var body := Label.new()
	body.text = ending_title + "\n\nThis ending has transformed the station and been saved to your timetable."
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(body)

	col.add_child(_make_button("EXPLORE ENDING WORLD", func(): _return_from_ending(ending)))
	col.add_child(_make_button("START NEW JOURNEY", _new_journey))

func _return_from_ending(ending: PanelContainer) -> void:
	audio_director.play_ui_click()
	if is_instance_valid(ending):
		ending.queue_free()
	if active_ending_summary == ending:
		active_ending_summary = null
	_hide_menu()

func _save_progress() -> void:
	if is_instance_valid(save_manager) and is_instance_valid(story):
		var state := story.export_state()
		if is_instance_valid(player):
			state["player_x"] = player.position.x
			state["player_z"] = player.position.z
		if is_instance_valid(audio_director):
			state["audio_volume"] = audio_director.get_master_volume()
		state["touch_controls"] = force_touch_controls
		save_manager.save_data(state)

func _on_peer_list_changed(ids: Array[int]) -> void:
	_refresh_network_menu_state()
	if not network.is_online():
		return
	var count := ids.size()
	if not multiplayer.is_server():
		count += 1
	var role := "HOST" if multiplayer.is_server() else "CLIENT"
	if is_instance_valid(status_label):
		status_label.text = "CO-OP (%s)  %d / 4" % [role, count]
	_show_message("Co-op session: %d / 4 players connected" % count)

func _show_message(text_value: String) -> void:
	if not is_instance_valid(message_label):
		return
	message_label.text = text_value
	message_timer = 5.0
