extends Node3D
class_name ChapterZone

@export var chapter_index := 0
@export var chapter_title := "Platform Zero"
@export var zone_z_start := 32.0
@export var zone_z_end := -6.0
@export var accent_color := Color(0.24, 0.52, 1.0)
@export var fog_color := Color(0.045, 0.068, 0.155)
@export var fog_density := 0.016
@export var ambient_color := Color(0.16, 0.22, 0.42)
@export var has_water_floor := false

var animated_gears: Array[Node3D] = []
var animated_fragments: Array[Dictionary] = []
var moving_trees: Array[Dictionary] = []
var pendulum_pivot: Node3D
var signal_bars: Array[Node3D] = []
var steam_rings: Array[Dictionary] = []
var _anim_time := 0.0

func contains_z(z_pos: float) -> bool:
	return z_pos <= zone_z_start and z_pos >= zone_z_end

func register_gear(node: Node3D) -> void:
	animated_gears.append(node)

func register_fragment(node: Node3D, phase: float) -> void:
	animated_fragments.append({"node": node, "base_y": node.position.y, "phase": phase})

func register_moving_tree(trunk: Node3D, canopy: Node3D, base_x: float, side: float, phase: float) -> void:
	moving_trees.append({"trunk": trunk, "canopy": canopy, "base_x": base_x, "side": side, "phase": phase})

func register_pendulum(pivot: Node3D) -> void:
	pendulum_pivot = pivot

func register_signal_bar(bar: Node3D) -> void:
	signal_bars.append(bar)

func register_steam_ring(ring: Node3D, base_y: float, phase: float) -> void:
	steam_rings.append({"node": ring, "base_y": base_y, "phase": phase})

func update_zone_animations(delta: float, player_pos: Vector3, player_forward: Vector3) -> void:
	_anim_time += delta
	# Chapter 1: gentle locomotive steam puffs
	for item in steam_rings:
		var n: Node3D = item.node
		if is_instance_valid(n):
			var cycle := fmod(_anim_time * 0.45 + float(item.phase), 1.0)
			n.position.y = float(item.base_y) + cycle * 2.6
			var s := 0.7 + cycle * 1.4
			n.scale = Vector3(s, 0.35 + cycle * 0.25, s)
	# Chapter 3: The Forest That Moves — trees creep subtly closer when player is not facing them
	for item in moving_trees:
		var trunk: Node3D = item.trunk
		var canopy: Node3D = item.canopy
		if is_instance_valid(trunk):
			var to_tree := (trunk.global_position - player_pos)
			var dist := to_tree.length()
			var looking_at := false
			if dist > 0.1:
				looking_at = player_forward.dot(to_tree / dist) > 0.45
			var sway := sin(_anim_time * 0.75 + float(item.phase)) * 0.025
			trunk.rotation.x = sway
			if not looking_at and dist < 28.0:
				var creep := sin(_anim_time * 0.4 + float(item.phase)) * 0.42
				var target_x := float(item.base_x) - float(item.side) * (0.35 + creep * 0.5)
				trunk.position.x = lerpf(trunk.position.x, target_x, minf(delta * 0.8, 1.0))
				if is_instance_valid(canopy):
					canopy.position.x = trunk.position.x
	# Chapter 5: Clockwork gears & swinging pendulum
	for i in range(animated_gears.size()):
		var g := animated_gears[i]
		if is_instance_valid(g):
			var dir := 1.0 if i % 2 == 0 else -1.0
			g.rotation.x += delta * 0.65 * dir
	if is_instance_valid(pendulum_pivot):
		pendulum_pivot.rotation.z = sin(_anim_time * 1.35) * 0.32
	# Chapter 7: Floating Terminus fragments & pulsing signal core bars
	for item in animated_fragments:
		var f: Node3D = item.node
		if is_instance_valid(f):
			f.position.y = float(item.base_y) + sin(_anim_time * 0.85 + float(item.phase)) * 0.24
	for i in range(signal_bars.size()):
		var b := signal_bars[i]
		if is_instance_valid(b):
			b.rotation.z = deg_to_rad(float(i - 3) * 3.0) + sin(_anim_time * 1.2 + float(i) * 0.5) * 0.05
