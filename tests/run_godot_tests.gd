extends SceneTree

var _ran := false
var _passed := 0
var _failed := 0

func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("GODOT TEST PASS: %s" % label)
	else:
		_failed += 1
		push_error("GODOT TEST FAIL: %s" % label)
		print("GODOT TEST FAIL: %s" % label)

func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run_all_tests()
	print("\nGodot Runtime Test Summary: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return true

func _run_all_tests() -> void:
	_test_scenes_and_assets()
	_test_player_rig_and_animations()
	_test_story_and_save_logic()
	_test_main_world_integration()

func _test_scenes_and_assets() -> void:
	var scene_paths: Array[String] = [
		"res://scenes/main.tscn",
		"res://scenes/player.tscn",
		"res://scenes/interactable.tscn",
		"res://scenes/chapters/ch01_platform_zero.tscn",
		"res://scenes/chapters/ch02_carriage_of_names.tscn",
		"res://scenes/chapters/ch03_moving_forest.tscn",
		"res://scenes/chapters/ch04_drowned_station.tscn",
		"res://scenes/chapters/ch05_clockwork_city.tscn",
		"res://scenes/chapters/ch06_last_passenger.tscn",
		"res://scenes/chapters/ch07_beyond_terminus.tscn"
	]
	for path in scene_paths:
		var packed := ResourceLoader.load(path) as PackedScene
		_assert_true(packed != null, "scene loads: %s" % path)
		if packed != null:
			var inst := packed.instantiate()
			_assert_true(inst != null, "scene instantiates: %s" % path)
			if inst != null:
				inst.free()

	var audio_paths: Array[String] = [
		"res://assets/audio/train_ambience.wav",
		"res://assets/audio/echo_discovery.wav",
		"res://assets/audio/chapter_transition.wav",
		"res://assets/audio/footstep_stone.wav",
		"res://assets/audio/footstep_water.wav",
		"res://assets/audio/ui_click.wav",
		"res://assets/audio/ending_free.wav",
		"res://assets/audio/ending_loop.wav",
		"res://assets/audio/ending_takeover.wav"
	]
	for ap in audio_paths:
		var s := ResourceLoader.load(ap)
		_assert_true(s is AudioStream, "audio loads as AudioStream: %s" % ap)

	var tex_names: Array[String] = [
		"platform_stone", "train_enamel", "weathered_steel", "sleeper_wood",
		"signal_bronze", "forest_bark", "drowned_tile", "clockwork_brass", "mirror_slate"
	]
	for tn in tex_names:
		var t1 := ResourceLoader.load("res://assets/generated/%s.png" % tn)
		var t2 := ResourceLoader.load("res://assets/generated/%s_normal.png" % tn)
		_assert_true(t1 is Texture2D and t2 is Texture2D, "texture + normal map load: %s" % tn)

func _test_player_rig_and_animations() -> void:
	var player_scene := ResourceLoader.load("res://scenes/player.tscn") as PackedScene
	var p := player_scene.instantiate() as TrainPlayer
	p.is_local_player = true
	root.add_child(p)
	_assert_true(p.rig_animator != null, "player has RigAnimator (AnimationPlayer)")
	for anim_name in ["idle", "walk", "run", "interact"]:
		_assert_true(p.rig_animator.has_animation(anim_name), "RigAnimator has animation: %s" % anim_name)
	_assert_true(p.spring_arm is SpringArm3D, "player has SpringArm3D camera rig")
	_assert_true(p.animated_parts.has("scarf_tail") and p.animated_parts.has("coat_tail"), "secondary cloth parts registered")
	_assert_true(p.animated_parts.has("iris_l") and p.animated_parts.has("glint_r"), "enhanced eye anatomy parts registered")
	var torso := p.animated_parts.get("torso") as Node3D
	var inner_count := 0
	if torso != null:
		for c in torso.get_children():
			if c.name.begins_with("InnerShirt"):
				inner_count += 1
	_assert_true(inner_count == 1, "no duplicate InnerShirt node (count=%d)" % inner_count)
	p.play_interact_animation()
	_assert_true(p.interact_anim_timer > 0.0, "interact animation activates cleanly")
	root.remove_child(p)
	p.free()

func _test_story_and_save_logic() -> void:
	var sm := StoryManager.new()
	sm.begin()
	_assert_true(sm.chapter_index == 0 and sm.total_target() == 22, "StoryManager starts at chapter 0 with 22 targets")
	_assert_true(not sm.register_discovery("unknown_echo_99"), "rejects unknown discovery ID")
	_assert_true(not sm.register_discovery("platform_echo_04"), "rejects discovery from inactive chapter 2 while in chapter 1")
	_assert_true(not sm.register_discovery("platform_echo_22"), "rejects Final Signal while in chapter 1")
	_assert_true(not sm.choose_ending("free"), "rejects ending before all objectives complete")
	_assert_true(not sm.choose_ending("unknown_ending"), "rejects unknown ending ID")

	# Collect Chapter 1 (echoes 1..3)
	_assert_true(sm.register_discovery("platform_echo_01"), "accepts Ch1 echo 01")
	_assert_true(not sm.register_discovery("platform_echo_01"), "rejects duplicate echo 01")
	_assert_true(sm.register_discovery("platform_echo_02"), "accepts Ch1 echo 02")
	_assert_true(sm.register_discovery("platform_echo_03"), "accepts Ch1 echo 03")
	_assert_true(sm.chapter_index == 1 and sm.objective_progress == 0, "advances cleanly to Chapter 2")

	# Save / load round-trip test
	var saver := TrainSaveManager.new()
	saver.reset_save()
	var exported := sm.export_state()
	_assert_true(saver.save_data(exported), "save_manager writes save file")
	var reloaded := saver.load_data()
	var sm2 := StoryManager.new()
	sm2.begin()
	sm2.load_state(reloaded)
	_assert_true(sm2.chapter_index == 1 and sm2.total_discoveries() == 3, "reloaded save restores chapter 2 and 3 discoveries")

	# Corrupt/invalid save data handling
	var sm3 := StoryManager.new()
	sm3.begin()
	sm3.load_state({"version": 999, "discovered_ids": ["platform_echo_01"]})
	_assert_true(sm3.total_discoveries() == 0, "unsupported save version ignored cleanly")
	sm3.load_state({"version": 1, "discovered_ids": ["platform_echo_01", "fake_id"], "chosen_ending": "free"})
	_assert_true(sm3.total_discoveries() == 1 and sm3.chosen_ending.is_empty(), "premature chosen_ending and invalid IDs sanitized on load")

	# Complete remaining echoes 04..22 in order
	for i in range(4, 22):
		_assert_true(sm.register_discovery("platform_echo_%02d" % i), "registers echo %02d in sequence" % i)
	_assert_true(sm.chapter_index == 6 and sm.can_activate_final_signal(), "Chapter 7 reached and Final Signal unlocked")
	_assert_true(sm.register_discovery("platform_echo_22"), "Final Signal accepted once Ch1-6 complete")
	_assert_true(sm.is_final_ready(), "is_final_ready() true after echo 22")
	_assert_true(not sm.choose_ending("invalid_ending"), "rejects unknown ending even when final ready")
	_assert_true(sm.choose_ending("takeover") and sm.chosen_ending == "takeover", "accepts valid ending 'takeover'")

	saver.reset_save()
	saver.free()
	sm.free()
	sm2.free()
	sm3.free()

func _test_main_world_integration() -> void:
	var saver := TrainSaveManager.new()
	saver.reset_save()
	saver.free()

	var main_scene := ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var world: Variant = main_scene.instantiate()
	root.add_child(world)

	_assert_true(world.interactables.size() == 22, "main world spawns all 22 interactables")
	_assert_true(world.chapter_zones.size() == 7, "main world wires all 7 ChapterZone scenes")
	_assert_true(world.audio_director != null and world.mobile_pad != null, "AudioDirector and MobileTouchControls exist")

	# Verify visual locks: Ch1 unlocked, Ch2-7 sealed
	var e01: TrainInteractable = world._find_interactable("platform_echo_01")
	var e04: TrainInteractable = world._find_interactable("platform_echo_04")
	var e22: TrainInteractable = world._find_interactable("platform_echo_22")
	_assert_true(e01 != null and not e01.locked, "Ch1 echo 01 starts visually unlocked")
	_assert_true(e04 != null and e04.locked, "Ch2 echo 04 starts visually sealed")
	_assert_true(e22 != null and e22.locked, "Ch7 Final Signal starts visually sealed")

	# Verify signboard inward orientation in Ch1 (left side -> +PI/2) and Ch2 (right side -> -PI/2)
	var sign0 := world.chapter_zones[0].get_node_or_null("ChapterSignText_00") as Label3D
	var sign1 := world.chapter_zones[1].get_node_or_null("ChapterSignText_01") as Label3D
	_assert_true(sign0 != null and absf(sign0.rotation.y - (PI / 2.0)) < 0.01, "Ch1 left signboard faces inward (+PI/2)")
	_assert_true(sign1 != null and absf(sign1.rotation.y - (-PI / 2.0)) < 0.01, "Ch2 right signboard faces inward (-PI/2)")

	# Verify remote discovery validation guards
	var far_check: Dictionary = world.validate_remote_discovery_request(e01.global_position + Vector3(25.0, 0.0, 0.0), "platform_echo_01")
	_assert_true(not bool(far_check.ok) and str(far_check.reason) == "too_far", "remote discovery rejects distant player")
	var wrong_ch_check: Dictionary = world.validate_remote_discovery_request(e04.global_position, "platform_echo_04")
	_assert_true(not bool(wrong_ch_check.ok) and str(wrong_ch_check.reason) == "chapter_mismatch" and bool(wrong_ch_check.resync), "remote discovery rejects inactive chapter echo and requests resync")
	var valid_check: Dictionary = world.validate_remote_discovery_request(e01.global_position + Vector3(1.0, 0.0, 0.0), "platform_echo_01")
	_assert_true(bool(valid_check.ok), "remote discovery accepts nearby active-chapter echo")

	# Collect Ch1 echoes and confirm Ch2 unlocks visually
	_assert_true(not world._apply_shared_discovery("platform_echo_04", false), "main rejects Ch2 echo while in Ch1")
	_assert_true(world._apply_shared_discovery("platform_echo_01", false), "main accepts Ch1 echo 01")
	_assert_true(not world._apply_shared_discovery("platform_echo_01", false), "main rejects duplicate echo 01")
	_assert_true(world._apply_shared_discovery("platform_echo_02", false), "main accepts Ch1 echo 02")
	_assert_true(world._apply_shared_discovery("platform_echo_03", false), "main accepts Ch1 echo 03")
	_assert_true(world.story.chapter_index == 1 and not e04.locked, "completing Ch1 visually unlocks Ch2 echo 04")

	# Verify late-join state synchronization onto a clean state
	var host_snapshot: Dictionary = world.story.export_state()
	world.story.reset_state()
	world._sync_echo_visuals_to_story()
	world._refresh_echo_locks()
	_assert_true(e04.locked and not e01.consumed, "reset restores Ch1 lock state")
	world.apply_synced_state(host_snapshot)
	_assert_true(world.story.chapter_index == 1 and e01.consumed and not e04.locked, "late-join sync restores discoveries and chapter locks")

	# Verify RPC methods exist on main and network
	for rpc_name in ["_request_discovery", "_sync_discovery", "_sync_full_state", "_request_ending", "_sync_ending"]:
		_assert_true(world.has_method(rpc_name), "main defines RPC handler: %s" % rpc_name)
	for net_rpc in ["_receive_state", "_relay_state", "_receive_interact_pulse", "_relay_interact_pulse"]:
		_assert_true(world.network.has_method(net_rpc), "network defines RPC handler: %s" % net_rpc)

	# Clean up save file created during test
	world.save_manager.reset_save()
	root.remove_child(world)
	world.free()
