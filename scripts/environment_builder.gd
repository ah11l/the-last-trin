extends RefCounted
class_name TrainEnvironmentBuilder

const DARK := Color(0.012, 0.018, 0.043)
const STEEL := Color(0.055, 0.075, 0.12)
const BLUE := Color(0.12, 0.34, 0.82)
const AMBER := Color(1.0, 0.57, 0.19)
const InteractableScene: PackedScene = preload("res://scenes/interactable.tscn")

var root: Node3D
var platform_root: Node3D
var echoes_root: Node3D
var zones: Array[ChapterZone] = []

var train_halo_light: OmniLight3D
var terminus_blue_light: OmniLight3D
var terminus_amber_light: OmniLight3D
var terminus_signal_light: OmniLight3D
var signal_panel_mat: StandardMaterial3D
var shrine_glass_mat: StandardMaterial3D

func build(parent: Node3D, chapter_zones: Array[ChapterZone] = [], platform_parent: Node3D = null, echoes_parent: Node3D = null) -> Array[Node3D]:
	root = parent
	platform_root = platform_parent if platform_parent != null else parent
	echoes_root = echoes_parent if echoes_parent != null else parent
	zones = chapter_zones
	_build_platform_base()
	_build_chapter_gates()
	_build_ch01_platform_zero(_zone(0))
	_build_ch02_carriage_of_names(_zone(1))
	_build_ch03_moving_forest(_zone(2))
	_build_ch04_drowned_station(_zone(3))
	_build_ch05_clockwork_city(_zone(4))
	_build_ch06_last_passenger(_zone(5))
	_build_ch07_beyond_terminus(_zone(6))
	_build_story_dressing()
	return _build_echoes()

func _zone(idx: int) -> Node3D:
	if idx >= 0 and idx < zones.size() and is_instance_valid(zones[idx]):
		return zones[idx]
	return platform_root

func _chapter_zone(idx: int) -> ChapterZone:
	if idx >= 0 and idx < zones.size() and is_instance_valid(zones[idx]):
		return zones[idx]
	return null

func apply_ending_world_state(ending_id: String, world_env: WorldEnvironment) -> void:
	if world_env == null or world_env.environment == null:
		return
	var env := world_env.environment
	var sky_mat: ProceduralSkyMaterial = null
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		sky_mat = env.sky.sky_material as ProceduralSkyMaterial
	match ending_id:
		"free":
			# Dawn returns: fog clears, pale gold-blue morning horizon, serene white-gold shrine
			env.fog_light_color = Color(0.42, 0.56, 0.72)
			env.fog_density = 0.006
			env.ambient_light_color = Color(0.58, 0.68, 0.85)
			env.ambient_light_energy = 0.95
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.14, 0.28, 0.52)
				sky_mat.sky_horizon_color = Color(0.86, 0.68, 0.48)
				sky_mat.ground_horizon_color = Color(0.42, 0.44, 0.52)
			if is_instance_valid(terminus_signal_light):
				terminus_signal_light.light_color = Color(1.0, 0.94, 0.82)
				terminus_signal_light.light_energy = 3.2
			if signal_panel_mat != null:
				signal_panel_mat.emission = Color(0.95, 0.92, 0.80)
				signal_panel_mat.emission_energy_multiplier = 2.8
		"loop":
			# Eternal nocturnal loop: thick deep indigo fog, intense spectral blue signals
			env.fog_light_color = Color(0.025, 0.045, 0.14)
			env.fog_density = 0.028
			env.ambient_light_color = Color(0.10, 0.18, 0.46)
			env.ambient_light_energy = 0.48
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.003, 0.006, 0.025)
				sky_mat.sky_horizon_color = Color(0.025, 0.055, 0.18)
				sky_mat.ground_horizon_color = Color(0.012, 0.024, 0.08)
			if is_instance_valid(terminus_blue_light):
				terminus_blue_light.light_energy = 3.4
			if is_instance_valid(train_halo_light):
				train_halo_light.light_energy = 2.8
			if signal_panel_mat != null:
				signal_panel_mat.emission = Color(0.16, 0.46, 1.0)
				signal_panel_mat.emission_energy_multiplier = 3.0
		"takeover":
			# New Conductor: sovereign amber-violet sky, blazing molten-gold shrine
			env.fog_light_color = Color(0.16, 0.08, 0.12)
			env.fog_density = 0.015
			env.ambient_light_color = Color(0.38, 0.24, 0.28)
			env.ambient_light_energy = 0.72
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.04, 0.015, 0.06)
				sky_mat.sky_horizon_color = Color(0.46, 0.22, 0.12)
				sky_mat.ground_horizon_color = Color(0.18, 0.09, 0.08)
			if is_instance_valid(terminus_amber_light):
				terminus_amber_light.light_energy = 3.2
			if is_instance_valid(terminus_signal_light):
				terminus_signal_light.light_color = Color(1.0, 0.56, 0.14)
				terminus_signal_light.light_energy = 3.5
			if signal_panel_mat != null:
				signal_panel_mat.emission = Color(1.0, 0.52, 0.10)
				signal_panel_mat.emission_energy_multiplier = 3.4
		_:
			# Default night atmosphere
			env.fog_light_color = Color(0.045, 0.068, 0.155)
			env.fog_density = 0.016
			env.ambient_light_color = Color(0.16, 0.22, 0.42)
			env.ambient_light_energy = 0.52
			if sky_mat != null:
				sky_mat.sky_top_color = Color(0.006, 0.009, 0.03)
				sky_mat.sky_horizon_color = Color(0.035, 0.048, 0.11)
				sky_mat.ground_horizon_color = Color(0.02, 0.026, 0.06)
			if signal_panel_mat != null:
				signal_panel_mat.emission = Color(1.0, 0.38, 0.08)
				signal_panel_mat.emission_energy_multiplier = 2.1

func _mat(color: Color, metallic := 0.0, roughness := 0.8, emission := Color.BLACK, energy := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	return m

func _surface(material: StandardMaterial3D, texture_name: String, tiling: float, normal_strength: float = 0.35) -> StandardMaterial3D:
	var texture_path := "res://assets/generated/%s.png" % texture_name
	var normal_path := "res://assets/generated/%s_normal.png" % texture_name
	if ResourceLoader.exists(texture_path):
		material.albedo_texture = load(texture_path) as Texture2D
		material.uv1_scale = Vector3(tiling, tiling, tiling)
	if ResourceLoader.exists(normal_path):
		material.normal_enabled = true
		material.normal_texture = load(normal_path) as Texture2D
		material.normal_scale = normal_strength
	return material

func _box(node_name: String, size: Vector3, pos: Vector3, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.position = pos
	node.material_override = material
	(parent if parent != null else platform_root).add_child(node)
	return node

func _solid_box(node_name: String, size: Vector3, pos: Vector3, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var target := parent if parent != null else platform_root
	var visual := _box(node_name, size, pos, material, target)
	_add_box_collider(node_name + "_Col", size, pos, target)
	return visual

func _add_box_collider(col_name: String, size: Vector3, pos: Vector3, parent: Node3D = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = col_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	(parent if parent != null else platform_root).add_child(body)
	return body

func _cylinder(node_name: String, radius: float, height: float, pos: Vector3, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.position = pos
	node.material_override = material
	(parent if parent != null else platform_root).add_child(node)
	return node

func _solid_cylinder(node_name: String, radius: float, height: float, pos: Vector3, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var target := parent if parent != null else platform_root
	var visual := _cylinder(node_name, radius, height, pos, material, target)
	var body := StaticBody3D.new()
	body.name = node_name + "_Col"
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius + 0.06
	shape.height = height
	col.shape = shape
	body.add_child(col)
	target.add_child(body)
	return visual

func _light(node_name: String, pos: Vector3, color: Color, energy: float, range_m: float, parent: Node3D = null) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = node_name
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 22.0
	l.distance_fade_length = 10.0
	(parent if parent != null else platform_root).add_child(l)
	return l

func _build_platform_base() -> void:
	# Continuous wet-stone platform spanning all seven chapters (z = +32 to -182, length 214m).
	var floor_mat := _surface(_mat(Color(0.72, 0.78, 0.92), 0.32, 0.30), "platform_stone", 8.0, 0.26)
	_box("EndlessPlatform", Vector3(38.0, 1.2, 214.0), Vector3(0.0, -0.60, -75.0), floor_mat, platform_root)
	_add_box_collider("PlatformCollision", Vector3(38.0, 1.2, 214.0), Vector3(0.0, -0.60, -75.0), platform_root)

	# Complete 4-sided safety perimeter so players can never fall off the platform.
	for side in [-1.0, 1.0]:
		_add_box_collider("PlatformSafetyBoundary_%s" % str(side), Vector3(0.8, 5.0, 214.0), Vector3(side * 18.8, 2.0, -75.0), platform_root)
	_add_box_collider("PlatformSafetyBoundary_North", Vector3(38.0, 5.0, 0.8), Vector3(0.0, 2.0, -181.6), platform_root)
	_add_box_collider("PlatformSafetyBoundary_South", Vector3(38.0, 5.0, 0.8), Vector3(0.0, 2.0, 31.6), platform_root)

	var edge_mat := _mat(Color(0.11, 0.15, 0.25), 0.7, 0.38)
	_box("PlatformEdgeLeft", Vector3(0.24, 0.24, 212.0), Vector3(-18.3, 0.06, -75.0), edge_mat, platform_root)
	_box("PlatformEdgeRight", Vector3(0.24, 0.24, 212.0), Vector3(18.3, 0.06, -75.0), edge_mat, platform_root)

	var rail_mat := _surface(_mat(Color(0.74, 0.80, 0.92), 0.86, 0.24), "weathered_steel", 3.0, 0.30)
	for x in [-2.2, 2.2]:
		_box("Rail_%s" % str(x), Vector3(0.14, 0.16, 194.0), Vector3(x, 0.08, -66.0), rail_mat, platform_root)

	var sleeper_mat := _surface(_mat(Color(0.55, 0.50, 0.50), 0.14, 0.90), "sleeper_wood", 2.0, 0.22)
	for i in range(96):
		_box("Sleeper_%02d" % i, Vector3(5.3, 0.10, 0.45), Vector3(0.0, 0.01, 29.0 - float(i) * 2.0), sleeper_mat, platform_root)

	# Distant silhouettes outside the platform.
	var monolith_mat := _mat(Color(0.018, 0.025, 0.058), 0.10, 0.95)
	for i in range(28):
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := 22.0 - float(i) * 7.2
		var h := 7.0 + float((i * 7) % 11)
		var w := 2.2 + float((i * 3) % 4)
		var rock := _box("DistantMonolith_%02d" % i, Vector3(w, h, 1.8), Vector3(side * (21.5 + float(i % 4) * 1.4), h * 0.5 - 0.3, z), monolith_mat, platform_root)
		rock.rotation.z = deg_to_rad(float((i * 13) % 10 - 5))

	# Balanced alternating practical platform lamps.
	var pole_mat := _mat(Color(0.055, 0.07, 0.11), 0.72, 0.32)
	var lamp_mat := _mat(Color(0.92, 0.58, 0.27), 0.15, 0.2, Color(1.0, 0.34, 0.08), 2.1)
	for i in range(12):
		var z := 21.0 - float(i) * 16.5
		for side in [-1.0, 1.0]:
			_solid_cylinder("LampPost_%d_%s" % [i, str(side)], 0.12, 5.2, Vector3(side * 12.6, 2.6, z), pole_mat, platform_root)
			_box("LampArm_%d_%s" % [i, str(side)], Vector3(1.1, 0.10, 0.10), Vector3(side * 12.1, 5.05, z), pole_mat, platform_root)
			_box("LampHousing_%d_%s" % [i, str(side)], Vector3(0.68, 0.22, 0.48), Vector3(side * 11.55, 4.98, z), lamp_mat, platform_root)
		var lit_side := -1.0 if i % 2 == 0 else 1.0
		_light("PlatformAmber_%d" % i, Vector3(lit_side * 11.55, 4.65, z), Color(1.0, 0.54, 0.22), 1.35, 11.5, platform_root)

func _build_chapter_gates() -> void:
	var chapters := [
		{"name":"01  /  PLATFORM ZERO", "z":20.0, "color":Color(0.24,0.52,1.0)},
		{"name":"02  /  CARRIAGE OF NAMES", "z":-6.0, "color":Color(0.45,0.44,1.0)},
		{"name":"03  /  MOVING FOREST", "z":-36.0, "color":Color(0.16,0.74,0.66)},
		{"name":"04  /  DROWNED STATION", "z":-66.0, "color":Color(0.22,0.54,0.88)},
		{"name":"05  /  CLOCKWORK CITY", "z":-96.0, "color":Color(0.95,0.56,0.24)},
		{"name":"06  /  LAST PASSENGER", "z":-126.0, "color":Color(0.74,0.36,0.86)},
		{"name":"07  /  BEYOND THE TERMINUS", "z":-156.0, "color":Color(1.0,0.62,0.26)}
	]
	var frame_mat := _surface(_mat(Color(0.08, 0.10, 0.16), 0.72, 0.34), "weathered_steel", 1.5, 0.22)
	for i in range(chapters.size()):
		var item: Dictionary = chapters[i]
		var z := float(item.z)
		var c: Color = item.color
		var z_parent := _zone(i)
		var accent_strip := _mat(c, 0.2, 0.2, c, 1.8)
		for side in [-1.0, 1.0]:
			_solid_box("ChapterGate_%d_Pillar_%s" % [i + 1, str(side)], Vector3(0.72, 6.0, 0.84), Vector3(side * 8.4, 3.0, z), frame_mat, z_parent)
			_box("ChapterGate_%d_Strip_%s" % [i + 1, str(side)], Vector3(0.12, 4.4, 0.90), Vector3(side * 8.05, 3.0, z), accent_strip, z_parent)
		_box("ChapterGate_%d_Lintel" % (i + 1), Vector3(17.6, 0.72, 0.92), Vector3(0.0, 6.0, z), frame_mat, z_parent)
		_light("ChapterGate_%d_Light" % (i + 1), Vector3(0.0, 5.2, z + 0.6), c, 1.15, 10.5, z_parent)
		var gate_label := Label3D.new()
		gate_label.name = "ChapterGate_%d_Title" % (i + 1)
		gate_label.text = str(item.name)
		gate_label.position = Vector3(0.0, 5.35, z + 0.50)
		gate_label.font_size = 28
		gate_label.pixel_size = 0.008
		gate_label.modulate = c.lightened(0.28)
		gate_label.outline_size = 8
		gate_label.outline_modulate = Color(0.008, 0.012, 0.03, 0.95)
		z_parent.add_child(gate_label)

func _build_ch01_platform_zero(parent: Node3D) -> void:
	var ch_zone := _chapter_zone(0)
	var train := Node3D.new()
	train.name = "TheLastTrain"
	train.position = Vector3(0.0, 0.14, 4.5)
	parent.add_child(train)

	var hull := _surface(_mat(Color(0.68, 0.76, 0.94), 0.76, 0.28), "train_enamel", 3.0, 0.28)
	var trim := _surface(_mat(Color(0.80, 0.84, 0.94), 0.82, 0.22), "weathered_steel", 2.5, 0.28)
	var window_mat := _mat(Color(0.08, 0.27, 0.52), 0.25, 0.18, Color(0.08, 0.34, 0.95), 2.2)
	var gold := _surface(_mat(Color(0.86, 0.56, 0.28), 0.78, 0.28, Color(0.95, 0.32, 0.08), 0.45), "signal_bronze", 1.5, 0.2)
	var wheel_mat := _mat(Color(0.02, 0.024, 0.038), 0.82, 0.26)
	var steam_mat := _mat(Color(0.55, 0.65, 0.85, 0.24), 0.0, 0.95)
	steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_solid_box("EngineBody", Vector3(6.2, 4.2, 13.0), Vector3(0.0, 2.5, 0.0), hull, train)
	_solid_box("EngineNose", Vector3(5.4, 2.2, 3.2), Vector3(0.0, 1.55, 7.4), trim, train)
	_box("EngineCowcatcher", Vector3(5.2, 0.75, 0.9), Vector3(0.0, 0.48, 9.25), trim, train).rotation.x = deg_to_rad(18.0)
	_box("RoofRidge", Vector3(4.6, 0.55, 12.2), Vector3(0.0, 4.85, 0.0), trim, train)
	_cylinder("Smokestack", 0.46, 1.25, Vector3(0.0, 5.45, 5.6), trim, train)
	for s in range(3):
		var puff := MeshInstance3D.new()
		puff.name = "SteamPuff_%d" % s
		var sm := SphereMesh.new()
		sm.radius = 0.52
		sm.height = 0.65
		puff.mesh = sm
		puff.position = Vector3(0.0, 6.2, 5.6)
		puff.material_override = steam_mat
		train.add_child(puff)
		if ch_zone != null:
			ch_zone.register_steam_ring(puff, 6.2, float(s) * 0.33)
	_box("FrontWindow", Vector3(3.6, 0.82, 0.12), Vector3(0.0, 3.42, 6.56), window_mat, train)
	_box("TrainNumberPlate", Vector3(1.5, 0.45, 0.10), Vector3(0.0, 2.35, 9.05), gold, train)

	for side in [-1.0, 1.0]:
		_box("SideStripe_%s" % str(side), Vector3(0.12, 0.22, 12.4), Vector3(side * 3.12, 2.55, 0.0), gold, train)
		for i in range(5):
			_box("Window_%s_%d" % [str(side), i], Vector3(0.12, 1.08, 1.25), Vector3(side * 3.15, 3.28, -4.2 + float(i) * 2.1), window_mat, train)
		_cylinder("HeadlampHousing_%s" % str(side), 0.28, 0.24, Vector3(side * 1.75, 1.65, 9.02), gold, train).rotation.x = PI / 2.0
	_light("TrainHeadlampGlow", Vector3(0.0, 1.75, 10.6), AMBER, 2.2, 13.0, train)

	for x in [-2.15, 2.15]:
		for z in [-4.4, -1.5, 1.5, 4.4]:
			_cylinder("Wheel_%s_%s" % [str(x), str(z)], 0.66, 0.34, Vector3(x, 0.66, z), wheel_mat, train).rotation.z = PI / 2.0
	train_halo_light = _light("TrainHalo", Vector3(0.0, 4.6, 0.0), Color(0.14, 0.34, 1.0), 1.3, 15.0, train)

	var iron := _mat(Color(0.04, 0.055, 0.095), 0.72, 0.34)
	var wood := _surface(_mat(Color(0.45, 0.36, 0.32), 0.1, 0.85), "sleeper_wood", 1.5, 0.2)
	_solid_box("TimetableBoard", Vector3(0.28, 3.4, 4.2), Vector3(-10.4, 1.7, 16.5), iron, parent)
	_box("TimetableScreen", Vector3(0.12, 2.2, 3.6), Vector3(-10.22, 2.0, 16.5), window_mat, parent)
	var tt_label := Label3D.new()
	tt_label.name = "TimetableText"
	tt_label.text = "PLATFORM 00\n00:00  THE LAST TRAIN\nDEST: [UNWRITTEN]"
	tt_label.position = Vector3(-10.12, 2.05, 16.5)
	tt_label.rotation.y = PI / 2.0
	tt_label.font_size = 24
	tt_label.pixel_size = 0.0065
	tt_label.modulate = Color(0.82, 0.90, 1.0)
	parent.add_child(tt_label)

	for side in [-1.0, 1.0]:
		for z in [19.0, 11.5, 2.0]:
			_solid_box("StationBench_%s_%d" % [str(side), int(z)], Vector3(0.85, 0.52, 2.4), Vector3(side * 11.4, 0.26, z), wood, parent)
			_box("StationBenchBack_%s_%d" % [str(side), int(z)], Vector3(0.14, 0.65, 2.4), Vector3(side * 11.78, 0.78, z), iron, parent)
	_solid_box("AbandonedTrunk_01", Vector3(0.95, 0.56, 0.62), Vector3(10.2, 0.28, 17.5), gold, parent)
	_solid_box("AbandonedTrunk_02", Vector3(0.68, 0.42, 0.48), Vector3(10.4, 0.76, 17.4), wood, parent)

func _build_ch02_carriage_of_names(parent: Node3D) -> void:
	var carriage_mat := _surface(_mat(Color(0.28, 0.34, 0.52), 0.72, 0.32), "train_enamel", 2.2, 0.25)
	var carriage_window := _mat(Color(0.05, 0.20, 0.44), 0.2, 0.18, Color(0.08, 0.28, 0.92), 1.9)
	var plaque_mat := _surface(_mat(Color(0.82, 0.52, 0.24), 0.78, 0.30), "signal_bronze", 1.2, 0.2)
	for i in range(3):
		var z := -12.0 - float(i) * 8.5
		for side in [-1.0, 1.0]:
			_solid_box("NameCarriage_%d_%s" % [i, str(side)], Vector3(4.4, 3.6, 6.4), Vector3(side * 11.4, 1.8, z), carriage_mat, parent)
			_box("NameCarriageRoof_%d_%s" % [i, str(side)], Vector3(4.0, 0.36, 6.2), Vector3(side * 11.4, 3.78, z), plaque_mat, parent)
			_box("BoardingStep_%d_%s" % [i, str(side)], Vector3(0.55, 0.20, 1.6), Vector3(side * 8.95, 0.16, z), plaque_mat, parent)
			for w in range(3):
				_box("NameCarriageWindow_%d_%s_%d" % [i, str(side), w], Vector3(0.14, 0.95, 1.15), Vector3(side * 9.15, 2.45, z - 1.9 + float(w) * 1.9), carriage_window, parent)
				_box("NamePlaque_%d_%s_%d" % [i, str(side), w], Vector3(0.10, 0.22, 0.90), Vector3(side * 9.14, 1.48, z - 1.9 + float(w) * 1.9), plaque_mat, parent)

func _build_ch03_moving_forest(parent: Node3D) -> void:
	var ch_zone := _chapter_zone(2)
	var trunk_mat := _surface(_mat(Color(0.45, 0.62, 0.66), 0.05, 0.92), "forest_bark", 2.0, 0.42)
	var canopy_mat := _mat(Color(0.018, 0.085, 0.088), 0.0, 0.96)
	var lantern_glow_mat := _mat(Color(0.20, 0.90, 0.76), 0.1, 0.2, Color(0.18, 0.85, 0.72), 2.1)
	for i in range(18):
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := -38.5 - float(i) * 1.52
		var x := side * (9.6 + float(i % 4) * 1.25)
		var height := 5.0 + float((i * 5) % 6)
		var trunk := _solid_cylinder("MovingForestTrunk_%02d" % i, 0.24 + float(i % 3) * 0.07, height, Vector3(x, height * 0.5, z), trunk_mat, parent)
		trunk.rotation.z = deg_to_rad(float((i * 17) % 16 - 8))
		var canopy := MeshInstance3D.new()
		canopy.name = "MovingForestCanopy_%02d" % i
		var crown := SphereMesh.new()
		crown.radius = 1.35 + float(i % 3) * 0.28
		crown.height = 3.2 + float(i % 4) * 0.5
		canopy.mesh = crown
		canopy.position = Vector3(x, height + 0.4, z)
		canopy.material_override = canopy_mat
		parent.add_child(canopy)
		if ch_zone != null:
			ch_zone.register_moving_tree(trunk, canopy, x, side, float(i) * 0.7)
	for a in range(3):
		var az := -43.0 - float(a) * 9.0
		var arch := _box("ForestRootArch_%d" % a, Vector3(19.5, 0.45, 0.7), Vector3(0.0, 6.2, az), trunk_mat, parent)
		arch.rotation.z = deg_to_rad(float(a - 1) * 4.0)
		_box("ForestHangingLantern_%d" % a, Vector3(0.28, 0.45, 0.28), Vector3(0.0, 5.4, az), lantern_glow_mat, parent)

func _build_ch04_drowned_station(parent: Node3D) -> void:
	var tile_mat := _surface(_mat(Color(0.54, 0.74, 0.88), 0.35, 0.36), "drowned_tile", 3.0, 0.36)
	var water_mat := _mat(Color(0.025, 0.14, 0.27, 0.46), 0.48, 0.14, Color(0.015, 0.08, 0.24), 0.42)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in range(7):
		var z := -69.0 - float(i) * 4.0
		for side in [-1.0, 1.0]:
			_solid_cylinder("DrownedColumn_%d_%s" % [i, str(side)], 0.44, 6.2, Vector3(side * 9.6, 3.1, z), tile_mat, parent)
			_box("DrownedCap_%d_%s" % [i, str(side)], Vector3(1.25, 0.36, 1.25), Vector3(side * 9.6, 6.2, z), tile_mat, parent)
		_box("DrownedCeilingRib_%d" % i, Vector3(20.2, 0.42, 0.55), Vector3(0.0, 6.45, z), tile_mat, parent)
	var water := MeshInstance3D.new()
	water.name = "DrownedStationWater"
	var water_mesh := PlaneMesh.new()
	water_mesh.size = Vector2(24.0, 28.5)
	water.mesh = water_mesh
	water.position = Vector3(0.0, 0.04, -81.0)
	water.material_override = water_mat
	parent.add_child(water)
	_light("DrownedWaterGlow", Vector3(0.0, 2.2, -81.0), Color(0.16, 0.55, 0.95), 1.4, 15.0, parent)

func _build_ch05_clockwork_city(parent: Node3D) -> void:
	var ch_zone := _chapter_zone(4)
	var tower_mat := _surface(_mat(Color(0.55, 0.42, 0.36), 0.65, 0.36), "clockwork_brass", 2.5, 0.35)
	var gear_mat := _surface(_mat(Color(0.88, 0.56, 0.28), 0.84, 0.26, Color(0.75, 0.24, 0.05), 0.55), "signal_bronze", 1.5, 0.25)
	for i in range(10):
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := -99.5 - float(i) * 2.55
		var h := 6.0 + float((i * 7) % 8)
		var x := side * (10.6 + float(i % 3) * 1.2)
		_solid_box("ClockworkTower_%02d" % i, Vector3(2.2 + float(i % 2) * 0.6, h, 2.2), Vector3(x, h * 0.5, z), tower_mat, parent)
		if i % 2 == 0:
			var gear_pivot := Node3D.new()
			gear_pivot.name = "ClockworkGear_%02d" % i
			gear_pivot.position = Vector3(x - side * 1.18, h * 0.68, z)
			parent.add_child(gear_pivot)
			var ring := MeshInstance3D.new()
			var ring_mesh := TorusMesh.new()
			ring_mesh.inner_radius = 0.85
			ring_mesh.outer_radius = 1.08
			ring.mesh = ring_mesh
			ring.rotation.z = PI / 2.0
			ring.material_override = gear_mat
			gear_pivot.add_child(ring)
			_box("GearSpokeA_%02d" % i, Vector3(0.14, 1.9, 0.18), Vector3.ZERO, gear_mat, gear_pivot)
			_box("GearSpokeB_%02d" % i, Vector3(0.14, 0.18, 1.9), Vector3.ZERO, gear_mat, gear_pivot)
			if ch_zone != null:
				ch_zone.register_gear(gear_pivot)

	_box("ClockworkBridgeBeam", Vector3(21.0, 0.55, 1.1), Vector3(0.0, 6.8, -119.5), tower_mat, parent)
	var pend_pivot := Node3D.new()
	pend_pivot.name = "ClockworkPendulumPivot"
	pend_pivot.position = Vector3(0.0, 6.6, -119.5)
	parent.add_child(pend_pivot)
	_cylinder("ClockworkPendulumRod", 0.09, 3.0, Vector3(0.0, -1.5, 0.0), gear_mat, pend_pivot)
	_cylinder("ClockworkPendulumDisk", 0.72, 0.16, Vector3(0.0, -3.0, 0.0), gear_mat, pend_pivot).rotation.x = PI / 2.0
	if ch_zone != null:
		ch_zone.register_pendulum(pend_pivot)
	_light("ClockworkCityBeacon", Vector3(0.0, 4.2, -112.0), Color(1.0, 0.56, 0.20), 1.6, 16.0, parent)

func _build_ch06_last_passenger(parent: Node3D) -> void:
	var slate_mat := _surface(_mat(Color(0.45, 0.48, 0.68), 0.45, 0.30), "mirror_slate", 2.0, 0.28)
	var mirror_glass := _mat(Color(0.04, 0.08, 0.18, 0.74), 0.88, 0.08, Color(0.10, 0.18, 0.48), 0.72)
	mirror_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in range(6):
		var z := -130.0 - float(i) * 4.4
		for side in [-1.0, 1.0]:
			_solid_box("MirrorFrame_%d_%s" % [i, str(side)], Vector3(0.32, 4.2, 1.75), Vector3(side * 7.8, 2.1, z), slate_mat, parent)
			_box("MirrorGlass_%d_%s" % [i, str(side)], Vector3(0.08, 3.65, 1.32), Vector3(side * 7.62, 2.1, z), mirror_glass, parent)
		_box("MirrorCorridorRib_%d" % i, Vector3(16.0, 0.34, 0.40), Vector3(0.0, 4.9, z), slate_mat, parent)
	_light("MirrorCorridorGlow", Vector3(0.0, 3.4, -141.0), Color(0.68, 0.34, 0.92), 1.35, 15.0, parent)

func _build_ch07_beyond_terminus(parent: Node3D) -> void:
	var ch_zone := _chapter_zone(6)
	var buffer_mat := _surface(_mat(Color(0.70, 0.42, 0.22), 0.72, 0.36), "signal_bronze", 1.2, 0.25)
	_solid_box("TrackBufferStop", Vector3(5.6, 1.05, 0.65), Vector3(0.0, 0.52, -163.2), buffer_mat, parent)

	var shrine_stone := _surface(_mat(Color(0.34, 0.38, 0.54), 0.38, 0.44), "mirror_slate", 2.5, 0.30)
	var shrine_gold := _surface(_mat(Color(0.86, 0.52, 0.24), 0.84, 0.24, Color(0.85, 0.28, 0.06), 0.75), "signal_bronze", 1.5, 0.25)
	shrine_glass_mat = _mat(Color(0.06, 0.16, 0.34), 0.28, 0.16, Color(0.10, 0.34, 0.98), 1.6)
	for layer in range(3):
		var z := -171.5 - float(layer) * 1.45
		var width := 13.6 - float(layer) * 2.0
		_solid_box("TerminusShrineStep_%d" % layer, Vector3(width, 0.26, 2.0), Vector3(0.0, 0.13 + float(layer) * 0.24, z), shrine_stone, parent)
		for side in [-1.0, 1.0]:
			_box("TerminusGoldRib_%d_%s" % [layer, str(side)], Vector3(0.16, 6.2 - float(layer) * 0.65, 0.20), Vector3(side * (6.5 - float(layer) * 1.0), 3.3, z), shrine_gold, parent)

	for i in range(7):
		var z := -174.5 - float(i) * 0.22
		var bar := _box("SignalCoreBar_%02d" % i, Vector3(2.4 - float(i) * 0.14, 0.12, 0.14), Vector3(0.0, 5.8 - float(i) * 0.30, z), shrine_glass_mat, parent)
		bar.rotation.z = deg_to_rad(float(i - 3) * 3.0)
		if ch_zone != null:
			ch_zone.register_signal_bar(bar)

	var fragment_mat := _mat(Color(0.05, 0.07, 0.13), 0.55, 0.36)
	for i in range(14):
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := -158.0 - float(i) * 1.55
		var height := 1.6 + float((i * 7) % 5)
		var fragment := _box("FloatingTerminusFragment_%02d" % i, Vector3(0.5 + float(i % 3) * 0.22, height, 0.65), Vector3(side * (11.2 + float(i % 4)), height * 0.5 + 0.6 + float(i % 3) * 0.6, z), fragment_mat, parent)
		fragment.rotation.z = deg_to_rad(float((i * 19) % 28 - 14))
		if ch_zone != null:
			ch_zone.register_fragment(fragment, float(i) * 0.6)

	terminus_blue_light = _light("TerminusCoreBlue", Vector3(0.0, 5.0, -172.0), Color(0.14, 0.40, 1.0), 2.2, 16.0, parent)
	terminus_amber_light = _light("TerminusCoreAmber", Vector3(0.0, 2.2, -170.0), Color(1.0, 0.44, 0.16), 1.35, 11.0, parent)

	var arch_mat := _surface(_mat(Color(0.18, 0.22, 0.34), 0.72, 0.30), "weathered_steel", 2.0, 0.26)
	signal_panel_mat = _surface(_mat(Color(0.92, 0.68, 0.46), 0.45, 0.26, Color(1.0, 0.38, 0.08), 2.1), "signal_bronze", 1.5, 0.25)
	for x in [-7.2, 7.2]:
		_solid_box("TerminusPillar_%s" % str(x), Vector3(1.2, 9.4, 1.2), Vector3(x, 4.7, -177.5), arch_mat, parent)
	_box("TerminusLintel", Vector3(15.6, 1.2, 1.3), Vector3(0.0, 9.0, -177.5), arch_mat, parent)
	_box("FinalSignalPanel", Vector3(3.6, 2.2, 0.45), Vector3(0.0, 6.2, -176.8), signal_panel_mat, parent)
	terminus_signal_light = _light("TerminusSignalGlow", Vector3(0.0, 6.2, -175.0), Color(1.0, 0.45, 0.16), 2.4, 15.0, parent)

func _build_story_dressing() -> void:
	# Per-chapter side signboards, inlaid floor signal rings, and scattered non-obstructing debris
	# placed inside each chapter's dedicated ChapterZone node with inward-facing labels.
	var sign_frame := _surface(_mat(Color(0.035, 0.045, 0.075), 0.78, 0.32), "weathered_steel", 1.1, 0.24)
	var sign_face := _mat(Color(0.055, 0.075, 0.13), 0.38, 0.30)
	var rubble_mat := _surface(_mat(Color(0.16, 0.19, 0.28), 0.28, 0.86), "platform_stone", 1.2, 0.22)
	var chapter_specs: Array[Dictionary] = [
		{"name": "PLATFORM ZERO", "z": 16.0, "color": Color(0.25, 0.52, 1.0)},
		{"name": "CARRIAGE OF NAMES", "z": -14.0, "color": Color(0.48, 0.43, 1.0)},
		{"name": "MOVING FOREST", "z": -44.0, "color": Color(0.18, 0.78, 0.67)},
		{"name": "DROWNED STATION", "z": -74.0, "color": Color(0.24, 0.58, 0.90)},
		{"name": "CLOCKWORK CITY", "z": -104.0, "color": Color(1.0, 0.58, 0.24)},
		{"name": "LAST PASSENGER", "z": -134.0, "color": Color(0.72, 0.38, 0.91)},
		{"name": "THE TERMINUS", "z": -162.0, "color": Color(1.0, 0.66, 0.28)}
	]
	for i in range(chapter_specs.size()):
		var spec: Dictionary = chapter_specs[i]
		var z_parent := _zone(i)
		var z := float(spec.z)
		var col: Color = spec.color
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * 14.4
		_solid_cylinder("ChapterSignPost_%02d" % i, 0.075, 2.65, Vector3(x, 1.32, z), sign_frame, z_parent)
		_box("ChapterSignFrame_%02d" % i, Vector3(0.16, 0.94, 2.45), Vector3(x - side * 0.04, 2.22, z), sign_frame, z_parent)
		_box("ChapterSignFace_%02d" % i, Vector3(0.08, 0.72, 2.18), Vector3(x - side * 0.10, 2.22, z), sign_face, z_parent)
		var edge := _mat(col, 0.15, 0.24, col, 1.5)
		_box("ChapterSignEdge_%02d" % i, Vector3(0.045, 0.60, 0.055), Vector3(x - side * 0.15, 2.22, z - 1.00), edge, z_parent)
		var sign_label := Label3D.new()
		sign_label.name = "ChapterSignText_%02d" % i
		sign_label.text = "%02d  /  %s" % [i + 1, str(spec.name)]
		sign_label.position = Vector3(x - side * 0.17, 2.25, z)
		# Positive +PI/2 on left (-X) faces +X inward; -PI/2 on right (+X) faces -X inward.
		sign_label.rotation.y = PI / 2.0 if side < 0.0 else -PI / 2.0
		sign_label.font_size = 20
		sign_label.pixel_size = 0.0048
		sign_label.modulate = col.lightened(0.22)
		sign_label.outline_size = 5
		sign_label.outline_modulate = Color(0.005, 0.008, 0.02, 0.98)
		z_parent.add_child(sign_label)
		for j in range(4):
			var debris_z := z - 2.6 - float(j) * 1.15
			var debris_x := side * (13.2 + float((i + j) % 3) * 0.68)
			var dims := Vector3(0.22 + float((i + j) % 2) * 0.16, 0.12 + float(j % 3) * 0.06, 0.28 + float((i * 2 + j) % 3) * 0.12)
			var debris := _box("ChapterDebris_%02d_%02d" % [i, j], dims, Vector3(debris_x, dims.y * 0.5 + 0.02, debris_z), rubble_mat, z_parent)
			debris.rotation = Vector3(deg_to_rad(float(j * 11)), deg_to_rad(float((i * 17 + j * 23) % 70)), deg_to_rad(float(j * 9 - 12)))
		var ring := MeshInstance3D.new()
		ring.name = "ChapterSignalInlay_%02d" % i
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.40
		ring_mesh.outer_radius = 0.47
		ring.mesh = ring_mesh
		ring.position = Vector3(0.0, 0.09, z - 1.5)
		ring.rotation.x = PI / 2.0
		ring.material_override = edge
		z_parent.add_child(ring)

func _build_echoes() -> Array[Node3D]:
	var result: Array[Node3D] = []
	var placements := [
		# Chapter 1: Platform Zero (3 echoes)
		Vector3(-7.2, 1.15, 16.5), Vector3(7.4, 1.15, 8.0), Vector3(-7.6, 1.15, -2.5),
		# Chapter 2: The Carriage of Names (4 records)
		Vector3(6.8, 1.15, -11.5), Vector3(-6.8, 1.15, -17.5), Vector3(6.5, 1.15, -24.5), Vector3(-5.8, 1.15, -31.5),
		# Chapter 3: The Forest That Moves (3 lanterns)
		Vector3(-6.4, 1.15, -42.0), Vector3(6.2, 1.15, -50.5), Vector3(-5.6, 1.15, -59.5),
		# Chapter 4: The Drowned Station (4 relays)
		Vector3(6.6, 1.15, -71.0), Vector3(-6.6, 1.15, -77.5), Vector3(5.8, 1.15, -84.5), Vector3(-5.4, 1.15, -91.0),
		# Chapter 5: The Clockwork City (3 clock hearts)
		Vector3(-6.4, 1.15, -102.5), Vector3(6.4, 1.15, -110.5), Vector3(0.0, 1.20, -119.5),
		# Chapter 6: The Last Passenger / Mirror Corridor (4 final memories)
		Vector3(-4.4, 1.20, -131.5), Vector3(4.4, 1.20, -138.0), Vector3(-4.2, 1.20, -144.5), Vector3(4.2, 1.20, -151.0),
		# Chapter 7: Beyond the Terminus (1 final signal)
		Vector3(0.0, 1.45, -169.0)
	]
	var lines := [
		"A torn ticket: departure time 00:00. Destination: NOT YET WRITTEN.",
		"A child's drawing shows this train arriving at a station that does not exist.",
		"The conductor's log says: 'Do not let the passengers remember the crash.'",
		"A name has been scratched from the brass plate. The metal is still warm.",
		"A passenger record lists your seat as occupied before you were born.",
		"A photograph shows four silhouettes. One is standing behind the camera.",
		"The conductor's face is missing from every reflection in the carriage windows.",
		"The forest has no roots. Its shadows are tied to the rails.",
		"Blue lanterns glow only when nobody looks directly at them.",
		"The trees move one step closer whenever the train bell rings.",
		"An announcement repeats your last words before you have spoken them.",
		"Water drips upward from the drowned station's ceiling.",
		"The signal relay answers with a voice from tomorrow.",
		"Someone scratched 'DON'T WAKE THE STATION' into the wet glass.",
		"A pocket watch ticks backward whenever the blue lantern flickers.",
		"The city clock has no hands. Each gear turns when a passenger forgets a minute.",
		"A brass heart keeps time for a city that no longer appears on maps.",
		"The timetable lists three endings. All are signed in your handwriting.",
		"The final record says the train was built to carry memories away from death.",
		"The conductor has been waiting because the last passenger is not on the manifest.",
		"A voice from the engine: 'You can free them, preserve the loop, or take my place.'",
		"Three switches. Three futures. No fourth track."
	]
	for i in range(placements.size()):
		var node := InteractableScene.instantiate() as TrainInteractable
		node.name = "Echo_%02d" % (i + 1)
		node.position = placements[i]
		node.discovery_id = "platform_echo_%02d" % (i + 1)
		var kind := "echo"
		var ch_idx := 0
		var tint := Color(0.18, 0.65, 1.0)
		var ring_tint := Color(0.58, 0.78, 1.0)
		var item_name := "Memory Echo %02d" % (i + 1)
		if i >= 3 and i < 7:
			kind = "record"
			ch_idx = 1
			tint = Color(1.0, 0.62, 0.25)
			ring_tint = Color(1.0, 0.77, 0.43)
			item_name = "Passenger Record %02d" % (i - 2)
		elif i >= 7 and i < 10:
			kind = "lantern"
			ch_idx = 2
			tint = Color(0.18, 0.92, 0.72)
			ring_tint = Color(0.54, 1.0, 0.81)
			item_name = "Forest Lantern %02d" % (i - 6)
		elif i >= 10 and i < 14:
			kind = "relay"
			ch_idx = 3
			tint = Color(0.25, 0.56, 1.0)
			ring_tint = Color(0.54, 0.8, 1.0)
			item_name = "Signal Relay %02d" % (i - 9)
		elif i >= 14 and i < 17:
			kind = "clock"
			ch_idx = 4
			tint = Color(1.0, 0.48, 0.16)
			ring_tint = Color(1.0, 0.72, 0.3)
			item_name = "Clock Heart %02d" % (i - 13)
		elif i >= 17 and i < 21:
			kind = "memory"
			ch_idx = 5
			tint = Color(0.72, 0.36, 1.0)
			ring_tint = Color(0.87, 0.69, 1.0)
			item_name = "Final Memory %02d" % (i - 16)
		elif i >= 21:
			kind = "signal"
			ch_idx = 6
			tint = Color(1.0, 0.68, 0.27)
			ring_tint = Color(1.0, 0.85, 0.53)
			item_name = "Final Signal"
		node.visual_kind = kind
		node.chapter_index = ch_idx
		node.echo_color = tint
		node.ring_color = ring_tint
		node.display_name = item_name
		node.memory_text = lines[i]
		echoes_root.add_child(node)
		result.append(node)
	return result
