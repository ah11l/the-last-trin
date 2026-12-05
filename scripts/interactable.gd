extends Area3D
class_name TrainInteractable

@export var discovery_id := "echo_01"
@export var display_name := "Memory Echo"
@export var visual_kind := "echo"
@export var chapter_index := 0
@export var echo_color := Color(0.18, 0.65, 1.0)
@export var ring_color := Color(0.62, 0.79, 1.0)
@export_multiline var memory_text := "A voice whispers from the blue light: 'The timetable was written after the train departed.'"

var consumed := false
var highlighted := false
var locked := false
var glow: OmniLight3D
var mesh_node: MeshInstance3D
var ring_node: MeshInstance3D
var accent_node: MeshInstance3D
var core_mat: StandardMaterial3D
var ring_mat: StandardMaterial3D
var pulse_time := 0.0

func _ready() -> void:
	add_to_group("train_interactable")
	collision_layer = 2
	collision_mask = 0
	if get_node_or_null("InteractCollision") == null:
		var collision := CollisionShape3D.new()
		collision.name = "InteractCollision"
		var shape := SphereShape3D.new()
		shape.radius = 1.45
		collision.shape = shape
		add_child(collision)

	core_mat = StandardMaterial3D.new()
	core_mat.albedo_color = Color(echo_color.r, echo_color.g, echo_color.b, 0.9)
	core_mat.emission_enabled = true
	core_mat.emission = echo_color.darkened(0.15)
	core_mat.emission_energy_multiplier = 2.2
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	ring_mat = StandardMaterial3D.new()
	ring_mat.albedo_color = ring_color
	ring_mat.emission_enabled = true
	ring_mat.emission = ring_color.darkened(0.18)
	ring_mat.emission_energy_multiplier = 1.4

	mesh_node = MeshInstance3D.new()
	mesh_node.name = "CoreMesh"
	accent_node = MeshInstance3D.new()
	accent_node.name = "AccentMesh"
	var show_accent := false
	match visual_kind:
		"record":
			var record_mesh := BoxMesh.new()
			record_mesh.size = Vector3(0.38, 0.50, 0.12)
			mesh_node.mesh = record_mesh
			mesh_node.rotation.z = deg_to_rad(-12.0)
			var spine := BoxMesh.new()
			spine.size = Vector3(0.06, 0.52, 0.15)
			accent_node.mesh = spine
			accent_node.position = Vector3(-0.18, 0.0, 0.0)
			show_accent = true
		"lantern":
			var lantern_mesh := CylinderMesh.new()
			lantern_mesh.top_radius = 0.14
			lantern_mesh.bottom_radius = 0.22
			lantern_mesh.height = 0.46
			mesh_node.mesh = lantern_mesh
			var cap := CylinderMesh.new()
			cap.top_radius = 0.04
			cap.bottom_radius = 0.24
			cap.height = 0.14
			accent_node.mesh = cap
			accent_node.position = Vector3(0.0, 0.28, 0.0)
			show_accent = true
		"relay":
			var relay_mesh := TorusMesh.new()
			relay_mesh.inner_radius = 0.16
			relay_mesh.outer_radius = 0.29
			mesh_node.mesh = relay_mesh
			mesh_node.rotation.x = PI / 2.0
			var antenna := CylinderMesh.new()
			antenna.top_radius = 0.025
			antenna.bottom_radius = 0.04
			antenna.height = 0.62
			accent_node.mesh = antenna
			show_accent = true
		"clock":
			var clock_mesh := CylinderMesh.new()
			clock_mesh.top_radius = 0.27
			clock_mesh.bottom_radius = 0.27
			clock_mesh.height = 0.12
			mesh_node.mesh = clock_mesh
			mesh_node.rotation.x = PI / 2.0
			var hand := BoxMesh.new()
			hand.size = Vector3(0.05, 0.28, 0.16)
			accent_node.mesh = hand
			accent_node.position = Vector3(0.0, 0.06, 0.0)
			show_accent = true
		"memory":
			var shard := BoxMesh.new()
			shard.size = Vector3(0.24, 0.56, 0.24)
			mesh_node.mesh = shard
			mesh_node.rotation = Vector3(deg_to_rad(18.0), deg_to_rad(45.0), deg_to_rad(18.0))
		"signal":
			var sig := BoxMesh.new()
			sig.size = Vector3(0.40, 0.40, 0.40)
			mesh_node.mesh = sig
			mesh_node.rotation = Vector3(deg_to_rad(45.0), deg_to_rad(45.0), 0.0)
			var halo := TorusMesh.new()
			halo.inner_radius = 0.44
			halo.outer_radius = 0.50
			accent_node.mesh = halo
			accent_node.rotation.x = deg_to_rad(-55.0)
			show_accent = true
		_:
			var orb := SphereMesh.new()
			orb.radius = 0.27
			orb.height = 0.54
			mesh_node.mesh = orb

	mesh_node.material_override = core_mat
	add_child(mesh_node)
	if show_accent:
		accent_node.material_override = ring_mat
		mesh_node.add_child(accent_node)
	else:
		accent_node.free()
		accent_node = null

	glow = OmniLight3D.new()
	glow.name = "EchoGlow"
	glow.light_color = echo_color
	glow.light_energy = 1.25
	glow.omni_range = 4.8
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = 16.0
	glow.distance_fade_length = 8.0
	add_child(glow)

	ring_node = MeshInstance3D.new()
	ring_node.name = "OrbitRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.34
	ring_mesh.outer_radius = 0.39
	ring_node.mesh = ring_mesh
	ring_node.rotation.x = deg_to_rad(65.0)
	ring_node.material_override = ring_mat
	add_child(ring_node)

	_apply_lock_visuals()

func _process(delta: float) -> void:
	pulse_time += delta
	if consumed:
		return
	var boost := 1.15 if highlighted else 1.0
	var speed := 0.16 if locked else (0.9 if highlighted else 0.34)
	if is_instance_valid(mesh_node):
		mesh_node.position.y = sin(pulse_time * 1.6) * 0.12
		mesh_node.scale = Vector3.ONE * ((1.0 + sin(pulse_time * 2.2) * 0.08) * boost)
		rotation.y += delta * speed
	if core_mat != null:
		if locked:
			core_mat.emission_energy_multiplier = 0.8 + sin(pulse_time * 2.0) * 0.25
		else:
			core_mat.emission_energy_multiplier = 3.2 if highlighted else 2.2

func set_highlighted(active: bool) -> void:
	highlighted = active and not consumed

func set_locked(is_locked: bool) -> void:
	locked = is_locked
	_apply_lock_visuals()

func _apply_lock_visuals() -> void:
	if core_mat == null or ring_mat == null:
		return
	if locked:
		core_mat.albedo_color = Color(0.45, 0.22, 0.38, 0.65)
		core_mat.emission = Color(0.55, 0.18, 0.32)
		ring_mat.emission = Color(0.65, 0.22, 0.38)
		if is_instance_valid(glow):
			glow.light_color = Color(0.65, 0.22, 0.38)
			glow.light_energy = 0.7
	else:
		core_mat.albedo_color = Color(echo_color.r, echo_color.g, echo_color.b, 0.9)
		core_mat.emission = echo_color.darkened(0.15)
		ring_mat.emission = ring_color.darkened(0.18)
		if is_instance_valid(glow):
			glow.light_color = echo_color
			glow.light_energy = 1.25

func activate() -> Dictionary:
	if consumed:
		return {"ok": false, "text": "The echo has already been recovered."}
	consumed = true
	highlighted = false
	if is_instance_valid(mesh_node):
		mesh_node.visible = false
	if is_instance_valid(glow):
		glow.visible = false
	if is_instance_valid(ring_node):
		ring_node.visible = false
	return {"ok": true, "text": memory_text, "id": discovery_id, "name": display_name}

func reset_echo() -> void:
	consumed = false
	highlighted = false
	if is_instance_valid(mesh_node):
		mesh_node.visible = true
	if is_instance_valid(glow):
		glow.visible = true
	if is_instance_valid(ring_node):
		ring_node.visible = true
	_apply_lock_visuals()
