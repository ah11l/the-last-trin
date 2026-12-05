extends CharacterBody3D
class_name TrainPlayer

signal interact_requested(player: TrainPlayer)
signal pause_requested()
signal footstep_triggered(is_running: bool)

@export var walk_speed := 4.4
@export var run_speed := 7.0
@export var mouse_sensitivity := 0.0022
@export var is_local_player := true

var gravity := 18.0
var yaw := 0.0
var pitch := -0.14
var controls_enabled := false

var camera_pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var character_root: Node3D
var rig_animator: AnimationPlayer
var shoulder_lamp_light: OmniLight3D
var base_lamp_color := Color(0.45, 0.70, 1.0)
var animated_parts: Dictionary = {}

var gait_time := 0.0
var idle_time := 0.0
var speed_blend := 0.0
var interact_anim_timer := 0.0
var blink_timer := 2.4
var blink_duration := 0.0
var current_anim_state := ""
var _step_accum := 0.0
var previous_animation_position := Vector3.ZERO

var remote_target_position := Vector3.ZERO
var remote_target_yaw := 0.0
var remote_running := false

var touch_move := Vector2.ZERO
var touch_running := false
var touch_directions: Dictionary = {}

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	_ensure_scene_nodes()
	_build_body()
	_build_animation_library()
	camera.current = is_local_player
	previous_animation_position = global_position
	remote_target_position = global_position
	remote_target_yaw = rotation.y
	_set_anim_state("idle", 0.0)

func _ensure_scene_nodes() -> void:
	if get_node_or_null("CharacterCollision") == null:
		var capsule_shape := CapsuleShape3D.new()
		capsule_shape.radius = 0.34
		capsule_shape.height = 1.96
		var collision := CollisionShape3D.new()
		collision.name = "CharacterCollision"
		collision.shape = capsule_shape
		collision.position.y = 0.98
		add_child(collision)

	character_root = get_node_or_null("CharacterModel") as Node3D
	if character_root == null:
		character_root = Node3D.new()
		character_root.name = "CharacterModel"
		add_child(character_root)

	camera_pivot = get_node_or_null("CameraPivot") as Node3D
	if camera_pivot == null:
		camera_pivot = Node3D.new()
		camera_pivot.name = "CameraPivot"
		camera_pivot.position = Vector3(0.0, 1.58, 0.0)
		add_child(camera_pivot)
	camera_pivot.rotation.x = pitch

	spring_arm = camera_pivot.get_node_or_null("CameraSpringArm") as SpringArm3D
	if spring_arm == null:
		spring_arm = SpringArm3D.new()
		spring_arm.name = "CameraSpringArm"
		spring_arm.position = Vector3(0.32, 0.14, 0.0)
		spring_arm.spring_length = 4.15
		spring_arm.collision_mask = 1
		spring_arm.margin = 0.25
		camera_pivot.add_child(spring_arm)

	camera = spring_arm.get_node_or_null("PlayerCamera") as Camera3D
	if camera == null:
		camera = Camera3D.new()
		camera.name = "PlayerCamera"
		camera.fov = 68.0
		camera.near = 0.1
		camera.far = 260.0
		spring_arm.add_child(camera)

	rig_animator = get_node_or_null("RigAnimator") as AnimationPlayer
	if rig_animator == null:
		rig_animator = AnimationPlayer.new()
		rig_animator.name = "RigAnimator"
		add_child(rig_animator)

func _build_body() -> void:
	# Articulated procedural 3D explorer rig using tapered silhouettes, layered
	# clothing, distinct skin/iris palettes, 4 archetype accessories, timed
	# blinking, secondary cloth sway, and Godot AnimationPlayer clips.
	# Note: This is an in-engine procedural rig, not an externally sculpted mesh.
	var archetypes := [
		{"name": "Archivist", "coat": Color(0.055, 0.105, 0.195), "accent": Color(0.76, 0.44, 0.19), "scarf": Color(0.16, 0.31, 0.48), "hair": Color(0.03, 0.025, 0.035), "skin": Color(0.50, 0.34, 0.25), "eye": Color(0.08, 0.24, 0.34), "lamp": Color(0.45, 0.70, 1.0)},
		{"name": "Timekeeper", "coat": Color(0.165, 0.085, 0.21), "accent": Color(0.72, 0.56, 0.28), "scarf": Color(0.30, 0.17, 0.39), "hair": Color(0.06, 0.035, 0.04), "skin": Color(0.72, 0.50, 0.39), "eye": Color(0.30, 0.18, 0.10), "lamp": Color(1.0, 0.68, 0.32)},
		{"name": "Signalman", "coat": Color(0.065, 0.165, 0.16), "accent": Color(0.80, 0.52, 0.22), "scarf": Color(0.10, 0.30, 0.31), "hair": Color(0.04, 0.04, 0.045), "skin": Color(0.36, 0.23, 0.18), "eye": Color(0.12, 0.28, 0.20), "lamp": Color(0.26, 0.88, 0.78)},
		{"name": "Chronicler", "coat": Color(0.20, 0.125, 0.09), "accent": Color(0.74, 0.63, 0.42), "scarf": Color(0.34, 0.20, 0.13), "hair": Color(0.08, 0.05, 0.03), "skin": Color(0.62, 0.43, 0.29), "eye": Color(0.32, 0.22, 0.09), "lamp": Color(1.0, 0.56, 0.24)}
	]
	var variant := 0 if is_local_player else (absi(name.hash()) % archetypes.size())
	var palette: Dictionary = archetypes[variant]
	base_lamp_color = palette.lamp

	var coat_mat := _character_material(palette.coat, 0.06, 0.80)
	var coat_trim_mat := _character_material((palette.coat as Color).darkened(0.28), 0.10, 0.74)
	var dark_mat := _character_material(Color(0.018, 0.024, 0.042), 0.14, 0.66)
	var accent_mat := _character_material(palette.accent, 0.48, 0.34)
	var scarf_mat := _character_material(palette.scarf, 0.0, 0.90)
	var skin_mat := _character_material(palette.skin, 0.0, 0.80)
	var hair_mat := _character_material(palette.hair, 0.02, 0.90)
	var eye_mat := _character_material(Color(0.01, 0.015, 0.028), 0.08, 0.18)
	var iris_mat := _character_material(palette.eye, 0.02, 0.22)
	var sclera_mat := _character_material(Color(0.82, 0.84, 0.88), 0.0, 0.55)
	var eye_glint_mat := _character_material(Color(0.98, 0.96, 0.88), 0.0, 0.12)
	var boot_mat := _character_material(Color(0.025, 0.022, 0.03), 0.18, 0.55)
	var ivory_mat := _character_material(Color(0.84, 0.80, 0.68), 0.15, 0.38)
	var lamp_glass_mat := _character_material(palette.lamp, 0.1, 0.15)
	lamp_glass_mat.emission_enabled = true
	lamp_glass_mat.emission = palette.lamp
	lamp_glass_mat.emission_energy_multiplier = 2.0

	var torso := Node3D.new()
	torso.name = "TorsoPivot"
	torso.position = Vector3(0.0, 0.84, 0.0)
	character_root.add_child(torso)
	animated_parts["torso"] = torso

	# Contoured tapered coat silhouette (chest, waist taper, flared coat hem, collar, lapels, pockets & seams)
	var chest := _character_taper("CoatBody", 0.26, 0.21, 0.54, Vector3(0.0, 0.40, 0.0), coat_mat, torso)
	chest.scale = Vector3(1.18, 1.0, 0.72)
	var hem := _character_taper("CoatHem", 0.22, 0.33, 0.46, Vector3(0.0, -0.05, 0.01), coat_mat, torso)
	hem.scale = Vector3(1.12, 1.0, 0.74)
	var coat_tail := _character_box("CoatTailBack", Vector3(0.46, 0.38, 0.06), Vector3(0.0, -0.14, 0.185), coat_trim_mat, torso)
	animated_parts["coat_tail"] = coat_tail
	_character_box("InnerShirt", Vector3(0.22, 0.50, 0.055), Vector3(0.0, 0.40, -0.158), dark_mat, torso)
	_character_box("CollarLeft", Vector3(0.14, 0.18, 0.065), Vector3(-0.095, 0.65, -0.145), scarf_mat, torso).rotation.z = -0.30
	_character_box("CollarRight", Vector3(0.14, 0.18, 0.065), Vector3(0.095, 0.65, -0.145), scarf_mat, torso).rotation.z = 0.30
	_character_box("PocketFlap", Vector3(0.18, 0.10, 0.032), Vector3(0.175, 0.23, -0.172), coat_trim_mat, torso)
	_character_box("PocketStitch", Vector3(0.13, 0.012, 0.014), Vector3(0.175, 0.185, -0.192), accent_mat, torso)
	_character_box("LeftLapel", Vector3(0.14, 0.36, 0.05), Vector3(-0.13, 0.53, -0.178), scarf_mat, torso).rotation.z = -0.20
	_character_box("RightLapel", Vector3(0.14, 0.36, 0.05), Vector3(0.13, 0.53, -0.178), scarf_mat, torso).rotation.z = 0.20
	for side in [-1.0, 1.0]:
		_character_sphere("ShoulderPad_%s" % str(side), 0.125, Vector3(side * 0.28, 0.62, 0.0), coat_trim_mat, torso, Vector3(1.1, 0.75, 0.95))
		_character_box("CoatSeam_%s" % str(side), Vector3(0.022, 0.62, 0.30), Vector3(side * 0.22, 0.34, 0.0), coat_trim_mat, torso)

	var belt := _character_taper("UtilityBelt", 0.23, 0.24, 0.09, Vector3(0.0, 0.11, 0.0), dark_mat, torso)
	belt.scale = Vector3(1.16, 1.0, 0.78)
	_character_box("BeltBuckle", Vector3(0.105, 0.09, 0.035), Vector3(0.0, 0.11, -0.185), accent_mat, torso)
	_character_box("Satchel", Vector3(0.20, 0.27, 0.14), Vector3(-0.33, 0.14, 0.05), dark_mat, torso)
	_character_box("SatchelFlap", Vector3(0.22, 0.085, 0.16), Vector3(-0.33, 0.27, -0.01), accent_mat, torso)
	_character_box("ShoulderStrap", Vector3(0.07, 0.72, 0.042), Vector3(0.16, 0.35, -0.175), accent_mat, torso).rotation.z = -0.28
	for i in range(4):
		_character_sphere("CoatButton_%d" % i, 0.022, Vector3(0.0, 0.52 - i * 0.13, -0.19), accent_mat, torso)
	var scarf_wrap := _character_taper("ScarfWrap", 0.165, 0.19, 0.12, Vector3(0.0, 0.69, 0.0), scarf_mat, torso)
	scarf_wrap.scale = Vector3(1.08, 1.0, 0.95)
	var scarf_tail := _character_box("ScarfTail", Vector3(0.095, 0.31, 0.055), Vector3(0.085, 0.51, -0.182), scarf_mat, torso)
	scarf_tail.rotation.z = -0.14
	animated_parts["scarf_tail"] = scarf_tail
	_character_box("Nameplate", Vector3(0.11, 0.062, 0.024), Vector3(-0.185, 0.52, -0.185), accent_mat, torso)

	_character_sphere("ShoulderLamp", 0.058, Vector3(0.31, 0.62, -0.04), lamp_glass_mat, torso)
	shoulder_lamp_light = OmniLight3D.new()
	shoulder_lamp_light.name = "ShoulderLampGlow"
	shoulder_lamp_light.position = Vector3(0.31, 0.62, -0.12)
	shoulder_lamp_light.light_color = palette.lamp
	shoulder_lamp_light.light_energy = 0.32
	shoulder_lamp_light.omni_range = 3.2
	shoulder_lamp_light.distance_fade_enabled = true
	shoulder_lamp_light.distance_fade_begin = 16.0
	shoulder_lamp_light.distance_fade_length = 6.0
	torso.add_child(shoulder_lamp_light)

	# Head pivot with contoured cranium, jaw, ears, brows, layered eyes (sclera/iris/pupil/glint/lid), nose bridge & lips
	var head_pivot := Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, 0.72, 0.0)
	torso.add_child(head_pivot)
	animated_parts["head"] = head_pivot

	_character_capsule("Neck", 0.078, 0.18, Vector3(0.0, 0.06, 0.0), skin_mat, head_pivot)
	_character_sphere("Head", 0.18, Vector3(0.0, 0.245, -0.005), skin_mat, head_pivot, Vector3(0.86, 1.04, 0.88))
	_character_sphere("Jaw", 0.125, Vector3(0.0, 0.175, -0.025), skin_mat, head_pivot, Vector3(0.82, 0.78, 0.88))
	_character_sphere("HairCap", 0.19, Vector3(0.0, 0.34, 0.015), hair_mat, head_pivot, Vector3(0.98, 0.58, 0.96))
	_character_box("HairBack", Vector3(0.26, 0.18, 0.11), Vector3(0.0, 0.24, 0.132), hair_mat, head_pivot)
	_character_box("HairFringe", Vector3(0.25, 0.075, 0.09), Vector3(0.0, 0.31, -0.148), hair_mat, head_pivot).rotation.z = -0.06
	for side in [-1.0, 1.0]:
		var side_key := "l" if side < 0.0 else "r"
		_character_sphere("Ear_%s" % str(side), 0.042, Vector3(side * 0.156, 0.23, -0.005), skin_mat, head_pivot, Vector3(0.56, 1.0, 0.72))
		_character_box("Brow_%s" % str(side), Vector3(0.07, 0.019, 0.028), Vector3(side * 0.062, 0.275, -0.158), hair_mat, head_pivot).rotation.z = side * -0.10
		var eye_white := _character_sphere("EyeWhite_%s" % str(side), 0.023, Vector3(side * 0.062, 0.245, -0.158), sclera_mat, head_pivot, Vector3(1.05, 0.78, 0.45))
		var iris := _character_sphere("Iris_%s" % str(side), 0.016, Vector3(side * 0.062, 0.245, -0.170), iris_mat, head_pivot, Vector3(0.84, 0.90, 0.52))
		var pupil := _character_sphere("Eye_%s" % str(side), 0.010, Vector3(side * 0.062, 0.245, -0.178), eye_mat, head_pivot, Vector3(1.0, 1.0, 0.52))
		var glint := _character_sphere("EyeGlint_%s" % str(side), 0.0042, Vector3(side * 0.056, 0.252, -0.183), eye_glint_mat, head_pivot, Vector3.ONE)
		_character_box("LowerLid_%s" % str(side), Vector3(0.064, 0.011, 0.016), Vector3(side * 0.062, 0.222, -0.162), skin_mat, head_pivot)
		animated_parts["eye_white_" + side_key] = eye_white
		animated_parts["iris_" + side_key] = iris
		animated_parts["pupil_" + side_key] = pupil
		animated_parts["glint_" + side_key] = glint
	_character_sphere("NoseBridge", 0.018, Vector3(0.0, 0.232, -0.160), skin_mat, head_pivot, Vector3(0.72, 1.15, 0.68))
	_character_sphere("Nose", 0.025, Vector3(0.0, 0.21, -0.18), skin_mat, head_pivot, Vector3(0.70, 0.85, 0.80))
	_character_box("MouthShadow", Vector3(0.06, 0.012, 0.016), Vector3(0.0, 0.168, -0.164), dark_mat, head_pivot)
	_character_box("UpperLip", Vector3(0.048, 0.008, 0.012), Vector3(0.0, 0.177, -0.174), skin_mat, head_pivot)
	_character_box("ChinHighlight", Vector3(0.050, 0.010, 0.012), Vector3(0.0, 0.145, -0.160), skin_mat, head_pivot)

	# Distinct archetype silhouettes & accessories
	match variant:
		0:
			_character_sphere("ArchivistCompass", 0.042, Vector3(0.23, 0.04, -0.175), accent_mat, torso)
			_character_box("ArchivistFolio", Vector3(0.26, 0.34, 0.08), Vector3(0.04, 0.33, 0.205), coat_trim_mat, torso)
			_character_box("ArchivistClasp", Vector3(0.07, 0.09, 0.09), Vector3(0.04, 0.33, 0.21), accent_mat, torso)
		1:
			var cape := _character_taper("TimekeeperCapelet", 0.24, 0.38, 0.24, Vector3(0.0, 0.56, 0.02), coat_trim_mat, torso)
			cape.scale = Vector3(1.18, 1.0, 0.82)
			_character_box("WatchChain", Vector3(0.24, 0.02, 0.024), Vector3(0.08, 0.22, -0.18), accent_mat, torso).rotation.z = 0.24
			_character_sphere("TimekeeperHairBun", 0.082, Vector3(0.0, 0.28, 0.185), hair_mat, head_pivot)
		2:
			_character_taper("SignalmanCapCrown", 0.19, 0.17, 0.10, Vector3(0.0, 0.41, 0.0), coat_trim_mat, head_pivot)
			_character_box("SignalmanCapBrim", Vector3(0.31, 0.024, 0.16), Vector3(0.0, 0.365, -0.14), dark_mat, head_pivot)
			_character_box("SignalmanCapBadge", Vector3(0.068, 0.044, 0.03), Vector3(0.0, 0.41, -0.182), accent_mat, head_pivot)
			_character_taper("SignalmanRoll", 0.09, 0.09, 0.46, Vector3(0.0, 0.48, 0.22), scarf_mat, torso).rotation.z = PI / 2.0
		3:
			_character_taper("ChroniclerHatBrim", 0.31, 0.31, 0.022, Vector3(0.0, 0.365, 0.0), dark_mat, head_pivot)
			_character_taper("ChroniclerHatCrown", 0.16, 0.178, 0.13, Vector3(0.0, 0.43, 0.0), coat_trim_mat, head_pivot)
			_character_taper("ChroniclerHatBand", 0.182, 0.182, 0.03, Vector3(0.0, 0.385, 0.0), accent_mat, head_pivot)
			var tube := _character_taper("ChroniclerMapTube", 0.055, 0.062, 0.56, Vector3(-0.04, 0.34, 0.215), accent_mat, torso)
			tube.rotation.z = 0.52

	# Multi-joint arms (shoulder + elbow) with tapered sleeves, brass cuffs, cuff buttons, hands & fingers
	for side in [-1.0, 1.0]:
		var arm_pivot := Node3D.new()
		arm_pivot.name = "ArmPivot_L" if side < 0 else "ArmPivot_R"
		arm_pivot.position = Vector3(side * 0.35, 0.60, 0.0)
		torso.add_child(arm_pivot)
		_character_taper("UpperSleeve", 0.095, 0.080, 0.36, Vector3(0.0, -0.17, 0.0), coat_mat, arm_pivot)
		var elbow := Node3D.new()
		elbow.name = "ElbowPivot_L" if side < 0 else "ElbowPivot_R"
		elbow.position = Vector3(0.0, -0.34, 0.0)
		arm_pivot.add_child(elbow)
		_character_taper("ForeSleeve", 0.078, 0.066, 0.30, Vector3(0.0, -0.14, -0.01), coat_mat, elbow)
		_character_taper("Cuff", 0.080, 0.084, 0.072, Vector3(0.0, -0.265, -0.01), accent_mat, elbow)
		_character_box("CuffButton", Vector3(0.022, 0.022, 0.016), Vector3(0.0, -0.265, -0.088), ivory_mat, elbow)
		_character_sphere("Hand", 0.066, Vector3(0.0, -0.335, -0.015), skin_mat, elbow, Vector3(0.84, 1.05, 0.72))
		_character_capsule("Thumb", 0.020, 0.062, Vector3(-side * 0.046, -0.325, -0.04), skin_mat, elbow)
		for finger in range(3):
			_character_capsule("Finger_%d" % finger, 0.011, 0.052, Vector3((float(finger) - 1.0) * 0.024, -0.365, -0.022), skin_mat, elbow)
		animated_parts["arm_l" if side < 0 else "arm_r"] = arm_pivot
		animated_parts["elbow_l" if side < 0 else "elbow_r"] = elbow

	# Multi-joint legs (hip + knee) with tapered trousers & heeled boots grounded at y = 0.00
	for side in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.name = "LegPivot_L" if side < 0 else "LegPivot_R"
		hip.position = Vector3(side * 0.16, 0.84, 0.0)
		character_root.add_child(hip)
		_character_taper("TrouserLeg", 0.118, 0.095, 0.42, Vector3(0.0, -0.20, 0.0), dark_mat, hip)
		var knee := Node3D.new()
		knee.name = "KneePivot_L" if side < 0 else "KneePivot_R"
		knee.position = Vector3(0.0, -0.40, 0.0)
		hip.add_child(knee)
		_character_taper("Shin", 0.092, 0.076, 0.38, Vector3(0.0, -0.18, -0.01), dark_mat, knee)
		_character_box("Boot", Vector3(0.185, 0.12, 0.29), Vector3(0.0, -0.365, -0.055), boot_mat, knee)
		_character_box("BootSole", Vector3(0.195, 0.03, 0.31), Vector3(0.0, -0.425, -0.055), dark_mat, knee)
		_character_box("BootToe", Vector3(0.16, 0.062, 0.092), Vector3(0.0, -0.385, -0.20), ivory_mat, knee)
		animated_parts["leg_l" if side < 0 else "leg_r"] = hip
		animated_parts["knee_l" if side < 0 else "knee_r"] = knee

func _build_animation_library() -> void:
	# Real Godot Animation resources inside RigAnimator (AnimationPlayer)
	# for idle, walk, run, and interact with smooth crossfade transitions.
	var lib := AnimationLibrary.new()
	lib.add_animation("idle", _make_idle_animation())
	lib.add_animation("walk", _make_gait_animation(0.86, 0.40, 0.44, 0.38, 0.30, -0.05, 0.024))
	lib.add_animation("run", _make_gait_animation(0.54, 0.64, 0.74, 0.68, 0.62, -0.12, 0.042))
	lib.add_animation("interact", _make_interact_animation())
	if rig_animator.has_animation_library(""):
		rig_animator.remove_animation_library("")
	rig_animator.add_animation_library("", lib)

func _add_value_track(anim: Animation, path: String, times: Array[float], values: Array) -> void:
	var track := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(track, NodePath(path))
	anim.track_set_interpolation_type(track, Animation.INTERPOLATION_CUBIC)
	for i in range(times.size()):
		anim.track_insert_key(track, times[i], values[i])

func _make_idle_animation() -> Animation:
	var a := Animation.new()
	a.length = 2.8
	a.loop_mode = Animation.LOOP_LINEAR
	_add_value_track(a, "CharacterModel/TorsoPivot:position:y", [0.0, 1.4, 2.8], [0.84, 0.856, 0.84])
	_add_value_track(a, "CharacterModel/TorsoPivot:rotation:x", [0.0, 1.4, 2.8], [0.0, -0.015, 0.0])
	_add_value_track(a, "CharacterModel/TorsoPivot:rotation:z", [0.0, 0.7, 2.1, 2.8], [0.0, 0.012, -0.012, 0.0])
	_add_value_track(a, "CharacterModel/TorsoPivot/HeadPivot:rotation:y", [0.0, 0.9, 2.0, 2.8], [0.0, 0.055, -0.045, 0.0])
	_add_value_track(a, "CharacterModel/TorsoPivot/ArmPivot_L:rotation:x", [0.0, 1.4, 2.8], [-0.07, -0.10, -0.07])
	_add_value_track(a, "CharacterModel/TorsoPivot/ArmPivot_R:rotation:x", [0.0, 1.4, 2.8], [-0.07, -0.04, -0.07])
	_add_value_track(a, "CharacterModel/TorsoPivot/ArmPivot_L/ElbowPivot_L:rotation:x", [0.0, 2.8], [0.14, 0.14])
	_add_value_track(a, "CharacterModel/TorsoPivot/ArmPivot_R/ElbowPivot_R:rotation:x", [0.0, 2.8], [0.14, 0.14])
	_add_value_track(a, "CharacterModel/LegPivot_L:rotation:x", [0.0, 2.8], [0.0, 0.0])
	_add_value_track(a, "CharacterModel/LegPivot_R:rotation:x", [0.0, 2.8], [0.0, 0.0])
	_add_value_track(a, "CharacterModel/LegPivot_L/KneePivot_L:rotation:x", [0.0, 2.8], [-0.03, -0.03])
	_add_value_track(a, "CharacterModel/LegPivot_R/KneePivot_R:rotation:x", [0.0, 2.8], [-0.03, -0.03])
	return a

func _make_gait_animation(length: float, hip_amp: float, knee_amp: float, arm_amp: float, elbow_base: float, lean_x: float, bob_y: float) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR
	var t1 := length * 0.25
	var t2 := length * 0.50
	var t3 := length * 0.75
	var ts: Array[float] = [0.0, t1, t2, t3, length]
	_add_value_track(a, "CharacterModel/TorsoPivot:position:y", ts, [0.84, 0.84 + bob_y, 0.84, 0.84 + bob_y, 0.84])
	_add_value_track(a, "CharacterModel/TorsoPivot:rotation:x", [0.0, length], [lean_x, lean_x])
	_add_value_track(a, "CharacterModel/TorsoPivot:rotation:y", ts, [0.0, 0.06, 0.0, -0.06, 0.0])
	_add_value_track(a, "CharacterModel/TorsoPivot:rotation:z", ts, [0.0, 0.025, 0.0, -0.025, 0.0])
	_add_value_track(a, "CharacterModel/LegPivot_L:rotation:x", ts, [0.0, hip_amp, 0.0, -hip_amp, 0.0])
	_add_value_track(a, "CharacterModel/LegPivot_R:rotation:x", ts, [0.0, -hip_amp, 0.0, hip_amp, 0.0])
	_add_value_track(a, "CharacterModel/LegPivot_L/KneePivot_L:rotation:x", ts, [-0.05, -0.06, -0.08, -knee_amp, -0.05])
	_add_value_track(a, "CharacterModel/LegPivot_R/KneePivot_R:rotation:x", ts, [-0.05, -knee_amp, -0.08, -0.06, -0.05])
	_add_value_track(a, "CharacterModel/TorsoPivot/ArmPivot_L:rotation:x", ts, [-0.08, -arm_amp - 0.08, -0.08, arm_amp - 0.08, -0.08])
	_add_value_track(a, "CharacterModel/TorsoPivot/ArmPivot_R:rotation:x", ts, [-0.08, arm_amp - 0.08, -0.08, -arm_amp - 0.08, -0.08])
	_add_value_track(a, "CharacterModel/TorsoPivot/ArmPivot_L/ElbowPivot_L:rotation:x", ts, [elbow_base, elbow_base + 0.14, elbow_base, elbow_base + 0.30, elbow_base])
	_add_value_track(a, "CharacterModel/TorsoPivot/ArmPivot_R/ElbowPivot_R:rotation:x", ts, [elbow_base, elbow_base + 0.30, elbow_base, elbow_base + 0.14, elbow_base])
	return a

func _make_interact_animation() -> Animation:
	var a := Animation.new()
	a.length = 0.65
	a.loop_mode = Animation.LOOP_NONE
	var ts: Array[float] = [0.0, 0.25, 0.45, 0.65]
	_add_value_track(a, "CharacterModel/TorsoPivot:rotation:x", ts, [0.0, -0.14, -0.10, 0.0])
	_add_value_track(a, "CharacterModel/TorsoPivot:rotation:y", ts, [0.0, -0.12, -0.08, 0.0])
	_add_value_track(a, "CharacterModel/TorsoPivot/ArmPivot_R:rotation:x", ts, [-0.08, 1.02, 0.88, -0.08])
	_add_value_track(a, "CharacterModel/TorsoPivot/ArmPivot_R/ElbowPivot_R:rotation:x", ts, [0.14, 0.56, 0.46, 0.14])
	return a

func _set_anim_state(state_name: String, blend_time: float = 0.16) -> void:
	if rig_animator == null or not rig_animator.has_animation(state_name):
		return
	if current_anim_state == state_name and rig_animator.is_playing():
		return
	current_anim_state = state_name
	rig_animator.play(state_name, blend_time)

func set_conductor_aura(active: bool) -> void:
	if is_instance_valid(shoulder_lamp_light):
		if active:
			shoulder_lamp_light.light_color = Color(1.0, 0.72, 0.26)
			shoulder_lamp_light.light_energy = 1.6
			shoulder_lamp_light.omni_range = 8.5
		else:
			shoulder_lamp_light.light_color = base_lamp_color
			shoulder_lamp_light.light_energy = 0.32
			shoulder_lamp_light.omni_range = 3.2

func _character_material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	return mat

func _character_box(label: String, size: Vector3, pos: Vector3, material: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	node.material_override = material
	parent.add_child(node)
	return node

func _character_sphere(label: String, radius: float, pos: Vector3, material: Material, parent: Node3D, scale_value: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	node.mesh = mesh
	node.position = pos
	node.scale = scale_value
	node.material_override = material
	parent.add_child(node)
	return node

func _character_capsule(label: String, radius: float, height: float, pos: Vector3, material: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	node.mesh = mesh
	node.position = pos
	node.material_override = material
	parent.add_child(node)
	return node

func _character_taper(label: String, top_r: float, bottom_r: float, height: float, pos: Vector3, material: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	node.mesh = mesh
	node.position = pos
	node.material_override = material
	parent.add_child(node)
	return node

func is_running_active() -> bool:
	if not is_local_player:
		return remote_running
	return Input.is_action_pressed("run") or touch_running

func play_interact_animation() -> void:
	interact_anim_timer = 0.65
	_set_anim_state("interact", 0.08)

func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	if not enabled:
		touch_move = Vector2.ZERO
		touch_directions.clear()
		touch_running = false
		velocity.x = 0.0
		velocity.z = 0.0

func _process(delta: float) -> void:
	if character_root == null:
		return
	idle_time += delta
	blink_timer -= delta
	if blink_timer <= 0.0:
		blink_duration = 0.14
		blink_timer = 2.7 + fposmod(absf(sin(idle_time * 1.73)) * 2.1, 2.2)
	if blink_duration > 0.0:
		blink_duration = maxf(0.0, blink_duration - delta)
	if interact_anim_timer > 0.0:
		interact_anim_timer = maxf(0.0, interact_anim_timer - delta)

	var planar_speed := Vector2(velocity.x, velocity.z).length()
	if not is_local_player and delta > 0.0001:
		planar_speed = Vector2(global_position.x - previous_animation_position.x, global_position.z - previous_animation_position.z).length() / delta
	previous_animation_position = global_position

	var target_blend := clampf(planar_speed / walk_speed, 0.0, 1.55)
	speed_blend = lerpf(speed_blend, target_blend, minf(delta * 10.0, 1.0))
	var moving := speed_blend > 0.12
	var running := (planar_speed > walk_speed + 0.55) or (not is_local_player and remote_running and moving)

	if interact_anim_timer > 0.0:
		_set_anim_state("interact", 0.08)
		rig_animator.speed_scale = 1.0
	elif moving and running:
		_set_anim_state("run", 0.16)
		rig_animator.speed_scale = clampf(planar_speed / run_speed, 0.75, 1.25)
	elif moving:
		_set_anim_state("walk", 0.16)
		rig_animator.speed_scale = clampf(planar_speed / walk_speed, 0.65, 1.25)
	else:
		_set_anim_state("idle", 0.22)
		rig_animator.speed_scale = 1.0

	if moving:
		gait_time += delta * (11.0 if running else 7.4)
		if is_local_player and is_on_floor():
			_step_accum += delta * (3.6 if running else 2.3)
			if _step_accum >= 1.0:
				_step_accum -= 1.0
				footstep_triggered.emit(running)
	else:
		_step_accum = 0.65

	var blend := minf(delta * 10.0, 1.0)
	var gait := sin(gait_time)

	if animated_parts.has("head"):
		var head: Node3D = animated_parts["head"]
		head.rotation.x = lerpf(head.rotation.x, clampf(pitch * 0.25, -0.18, 0.18), blend)

	# Timed eye blinking (does not conflict with AnimationPlayer tracks)
	var blink_scale := 0.12 if blink_duration > 0.0 else 1.0
	var blink_rate := minf(delta * 28.0, 1.0)
	for eye_key in ["eye_white_l", "eye_white_r"]:
		if animated_parts.has(eye_key):
			var ew: MeshInstance3D = animated_parts[eye_key]
			ew.scale.y = lerpf(ew.scale.y, 0.78 * blink_scale, blink_rate)
	for eye_key in ["iris_l", "iris_r"]:
		if animated_parts.has(eye_key):
			var ir: MeshInstance3D = animated_parts[eye_key]
			ir.scale.y = lerpf(ir.scale.y, 0.90 * blink_scale, blink_rate)
	for eye_key in ["pupil_l", "pupil_r", "glint_l", "glint_r"]:
		if animated_parts.has(eye_key):
			var ed: MeshInstance3D = animated_parts[eye_key]
			ed.scale.y = lerpf(ed.scale.y, 1.0 * blink_scale, blink_rate)

	# Secondary cloth motion on scarf tail and coat tail (unkeyframed in AnimationPlayer)
	if animated_parts.has("scarf_tail"):
		var scarf: MeshInstance3D = animated_parts["scarf_tail"]
		var scarf_sway := sin(idle_time * (8.0 if running else 4.6)) * (0.11 if moving else 0.025)
		scarf.rotation.x = lerpf(scarf.rotation.x, scarf_sway, blend)
		scarf.rotation.z = lerpf(scarf.rotation.z, -0.14 + (gait * 0.06 if moving else sin(idle_time * 0.8) * 0.015), blend)
	if animated_parts.has("coat_tail"):
		var coat_tail: MeshInstance3D = animated_parts["coat_tail"]
		coat_tail.rotation.x = lerpf(coat_tail.rotation.x, (0.11 if running else 0.048) * gait if moving else sin(idle_time * 0.9) * 0.012, blend)
		coat_tail.rotation.z = lerpf(coat_tail.rotation.z, sin(gait_time * 0.5) * 0.025 if moving else 0.0, blend)

	if is_local_player and is_instance_valid(camera):
		var target_fov := 72.0 if (moving and running) else 68.0
		camera.fov = lerpf(camera.fov, target_fov, minf(delta * 6.0, 1.0))

func _unhandled_input(event: InputEvent) -> void:
	if not is_local_player:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		pause_requested.emit()
		return
	if not controls_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * mouse_sensitivity
		pitch = clampf(pitch - event.relative.y * mouse_sensitivity, -0.88, 0.55)
		rotation.y = yaw
		camera_pivot.rotation.x = pitch
	elif event is InputEventScreenDrag and event.position.x > get_viewport().get_visible_rect().size.x * 0.35:
		yaw -= event.relative.x * mouse_sensitivity * 1.45
		pitch = clampf(pitch - event.relative.y * mouse_sensitivity * 1.45, -0.88, 0.55)
		rotation.y = yaw
		camera_pivot.rotation.x = pitch
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not OS.has_feature("mobile"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	if not is_local_player:
		global_position = global_position.lerp(remote_target_position, minf(delta * 12.0, 1.0))
		rotation.y = lerp_angle(rotation.y, remote_target_yaw, minf(delta * 12.0, 1.0))
		return
	if not controls_enabled:
		if not is_on_floor():
			velocity.y -= gravity * delta
		else:
			velocity.y = -0.1
		velocity.x = move_toward(velocity.x, 0.0, walk_speed * 6.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, walk_speed * 6.0 * delta)
		move_and_slide()
		return

	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	input_vector += touch_move
	input_vector = input_vector.limit_length(1.0)
	var direction := (transform.basis * Vector3(input_vector.x, 0.0, input_vector.y)).normalized()
	var speed := run_speed if is_running_active() else walk_speed
	if direction.length_squared() > 0.001:
		velocity.x = move_toward(velocity.x, direction.x * speed, speed * 9.0 * delta)
		velocity.z = move_toward(velocity.z, direction.z * speed, speed * 9.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, walk_speed * 7.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, walk_speed * 7.0 * delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.1
	move_and_slide()
	if Input.is_action_just_pressed("interact"):
		interact_requested.emit(self)

func set_remote_state(position: Vector3, target_yaw: float, running: bool = false) -> void:
	remote_target_position = position
	remote_target_yaw = target_yaw
	remote_running = running

func set_touch_direction(direction: Vector2, pressed: bool) -> void:
	var key := "%s:%s" % [str(direction.x), str(direction.y)]
	if pressed:
		touch_directions[key] = direction
	else:
		touch_directions.erase(key)
	touch_move = Vector2.ZERO
	for value in touch_directions.values():
		touch_move += value
	touch_move = touch_move.limit_length(1.0)

func set_touch_running(enabled: bool) -> void:
	touch_running = enabled
