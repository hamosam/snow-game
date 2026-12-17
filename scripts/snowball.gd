extends Node3D

const SNOW_BURST_SCRIPT := preload("res://scripts/snow_burst.gd")

@export var gravity: float = 16.5
@export var max_lifetime: float = 4.5

var velocity: Vector3 = Vector3.ZERO
var damage: float = 20.0
var is_player_snowball: bool = true
var is_remote_visual: bool = false
var shooter: Node = null
var radius: float = 0.14
var freeze_duration: float = 0.0
var splash_radius: float = 0.0

var _age: float = 0.0
var _trail_timer: float = 0.0
var _hit_done: bool = false
var _mesh_instance: MeshInstance3D

static var _ball_mesh: SphereMesh
static var _puff_mesh: SphereMesh
static var _puff_mat: StandardMaterial3D
static var _ice_puff_mat: StandardMaterial3D
static var _player_ball_mat: StandardMaterial3D
static var _ice_ball_mat: StandardMaterial3D
static var _enemy_ball_mat: StandardMaterial3D
static var _active_trail_dots: int = 0
const MAX_TRAIL_DOTS: int = 24


func setup(
	start_pos: Vector3,
	launch_vel: Vector3,
	dmg: float,
	from_player: bool,
	owner_node: Node,
	ball_radius: float = 0.14,
	p_freeze_duration: float = 0.0,
	p_splash_radius: float = 0.0,
	p_remote_visual: bool = false
) -> void:
	global_position = start_pos
	velocity = launch_vel
	damage = dmg
	is_player_snowball = from_player
	is_remote_visual = p_remote_visual
	shooter = owner_node
	radius = ball_radius
	freeze_duration = p_freeze_duration
	splash_radius = p_splash_radius
	_ensure_visual()


func _ready() -> void:
	_ensure_visual()


func _ensure_visual() -> void:
	_ensure_shared_resources()
	if _mesh_instance == null:
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.mesh = _ball_mesh
		add_child(_mesh_instance)
	if is_player_snowball:
		_mesh_instance.material_override = _ice_ball_mat if freeze_duration > 0.0 else _player_ball_mat
	else:
		_mesh_instance.material_override = _enemy_ball_mat
	_mesh_instance.scale = Vector3.ONE * (radius / 0.14)


static func _ensure_shared_resources() -> void:
	if _ball_mesh == null:
		_ball_mesh = SphereMesh.new()
		_ball_mesh.radius = 0.14
		_ball_mesh.height = 0.28
		_ball_mesh.radial_segments = 12
		_ball_mesh.rings = 8
	if _puff_mesh == null:
		_puff_mesh = SphereMesh.new()
		_puff_mesh.radius = 0.075
		_puff_mesh.height = 0.15
		_puff_mesh.radial_segments = 6
		_puff_mesh.rings = 4
	if _puff_mat == null:
		_puff_mat = StandardMaterial3D.new()
		_puff_mat.albedo_color = Color(0.95, 0.98, 1.0, 1.0)
		_puff_mat.roughness = 0.85
	if _ice_puff_mat == null:
		_ice_puff_mat = StandardMaterial3D.new()
		_ice_puff_mat.albedo_color = Color(0.62, 0.92, 1.0, 1.0)
		_ice_puff_mat.emission_enabled = true
		_ice_puff_mat.emission = Color(0.35, 0.82, 1.0, 1.0)
		_ice_puff_mat.emission_energy_multiplier = 0.8
	if _player_ball_mat == null:
		_player_ball_mat = StandardMaterial3D.new()
		_player_ball_mat.albedo_color = Color(0.96, 0.99, 1.0, 1.0)
		_player_ball_mat.roughness = 0.72
		_player_ball_mat.emission_enabled = true
		_player_ball_mat.emission = Color(0.7, 0.88, 1.0, 1.0)
		_player_ball_mat.emission_energy_multiplier = 0.18
	if _ice_ball_mat == null:
		_ice_ball_mat = StandardMaterial3D.new()
		_ice_ball_mat.albedo_color = Color(0.68, 0.94, 1.0, 1.0)
		_ice_ball_mat.roughness = 0.35
		_ice_ball_mat.emission_enabled = true
		_ice_ball_mat.emission = Color(0.35, 0.85, 1.0, 1.0)
		_ice_ball_mat.emission_energy_multiplier = 0.95
	if _enemy_ball_mat == null:
		_enemy_ball_mat = StandardMaterial3D.new()
		_enemy_ball_mat.albedo_color = Color(1.0, 0.88, 0.88, 1.0)
		_enemy_ball_mat.roughness = 0.60
		_enemy_ball_mat.emission_enabled = true
		_enemy_ball_mat.emission = Color(1.0, 0.38, 0.28, 1.0)
		_enemy_ball_mat.emission_energy_multiplier = 0.55


func _physics_process(delta: float) -> void:
	if _hit_done:
		return
	_age += delta
	if _age >= max_lifetime:
		queue_free()
		return

	var prev_pos: Vector3 = global_position
	velocity.y -= gravity * delta
	var next_pos: Vector3 = prev_pos + velocity * delta

	# Lightweight snow trail for readability & dodging (skip remote trails in large rooms)
	if not (is_remote_visual and get_tree().get_nodes_in_group("remote_players").size() >= 6):
		_trail_timer += delta
		var is_mobile_perf: bool = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
		var trail_interval: float = 0.085 if is_mobile_perf else 0.05
		if _trail_timer >= trail_interval:
			_trail_timer = 0.0
			_spawn_trail_dot(prev_pos)

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(prev_pos, next_pos)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var excludes: Array[RID] = []
	if is_instance_valid(shooter) and shooter is CollisionObject3D:
		excludes.append((shooter as CollisionObject3D).get_rid())
	query.exclude = excludes

	var result: Dictionary = space.intersect_ray(query)
	if not result.is_empty():
		var collider: Object = result.get("collider")
		var hit_pos: Vector3 = result.get("position", next_pos)
		var hit_normal: Vector3 = result.get("normal", Vector3.UP)
		_on_impact(collider, hit_pos, hit_normal)
		return

	global_position = next_pos


func _on_impact(collider: Object, hit_pos: Vector3, hit_normal: Vector3) -> void:
	_hit_done = true
	var is_icy: bool = freeze_duration > 0.0
	var burst_count: int = 16 if splash_radius > 0.0 else (10 if is_player_snowball else 7)
	_spawn_snow_burst(hit_pos, hit_normal, burst_count, is_icy, splash_radius > 0.0)

	if is_remote_visual:
		SnowSfx.play_2d(self, "snow_impact", -15.0, randf_range(0.88, 1.12))
		queue_free()
		return

	if is_player_snowball:
		var direct_enemy: Node = null
		var direct_remote: Node = null
		var any_killed: bool = false
		var any_headshot: bool = false
		var any_hit: bool = false

		if is_instance_valid(collider) and collider.is_in_group("enemies") and collider.has_method("take_snowball_hit"):
			direct_enemy = collider as Node
			var res: Dictionary = collider.take_snowball_hit(damage, velocity.normalized(), hit_pos, freeze_duration)
			any_hit = true
			any_killed = bool(res.get("killed", false))
			any_headshot = bool(res.get("headshot", false))
		elif is_instance_valid(collider) and collider.is_in_group("remote_players") and collider.get("is_alive"):
			direct_remote = collider as Node
			var is_hs: bool = collider.is_headshot_at(hit_pos)
			var final_dmg: float = damage * (2.0 if is_hs else 1.0)
			collider.show_hit_feedback(is_hs)
			any_hit = true
			any_headshot = is_hs
			if is_instance_valid(shooter) and shooter.has_method("on_pvp_hit_confirmed"):
				shooter.on_pvp_hit_confirmed(collider.peer_id, final_dmg, is_hs, freeze_duration, velocity.normalized())

		# Splash AOE damage / freeze
		if splash_radius > 0.0:
			for node in get_tree().get_nodes_in_group("enemies"):
				if not is_instance_valid(node) or node == direct_enemy:
					continue
				if node is Node3D:
					var enemy_center: Vector3 = (node as Node3D).global_position + Vector3(0.0, 0.9, 0.0)
					var d: float = enemy_center.distance_to(hit_pos)
					if d <= splash_radius and node.has_method("take_snowball_hit"):
						var falloff: float = lerpf(0.85, 0.4, d / splash_radius)
						var push_dir: Vector3 = (enemy_center - hit_pos).normalized()
						var s_res: Dictionary = node.take_snowball_hit(damage * falloff, push_dir, enemy_center, freeze_duration)
						any_hit = true
						if bool(s_res.get("killed", false)):
							any_killed = true
			for rnode in get_tree().get_nodes_in_group("remote_players"):
				if not is_instance_valid(rnode) or rnode == direct_remote or not rnode.get("is_alive"):
					continue
				if rnode is Node3D:
					var r_center: Vector3 = (rnode as Node3D).global_position + Vector3(0.0, 0.9, 0.0)
					var d2: float = r_center.distance_to(hit_pos)
					if d2 <= splash_radius:
						var falloff2: float = lerpf(0.85, 0.4, d2 / splash_radius)
						var push2: Vector3 = (r_center - hit_pos).normalized()
						rnode.show_hit_feedback(false)
						any_hit = true
						if is_instance_valid(shooter) and shooter.has_method("on_pvp_hit_confirmed"):
							shooter.on_pvp_hit_confirmed(rnode.peer_id, damage * falloff2, false, freeze_duration, push2)

		if any_hit:
			if is_instance_valid(shooter) and shooter.has_method("on_hit_confirmed"):
				shooter.on_hit_confirmed(any_killed, any_headshot)
			if any_killed:
				SnowSfx.play_2d(self, "enemy_ko", -5.0, randf_range(0.96, 1.06))
			elif any_headshot:
				SnowSfx.play_2d(self, "headshot", -4.5, randf_range(0.98, 1.05))
			elif is_icy:
				SnowSfx.play_2d(self, "freeze", -6.0, randf_range(0.95, 1.08))
			else:
				SnowSfx.play_2d(self, "enemy_hit", -5.5, randf_range(0.96, 1.06))
		else:
			if is_icy and splash_radius > 0.0:
				SnowSfx.play_2d(self, "freeze", -8.0, randf_range(0.9, 1.1))
			else:
				SnowSfx.play_2d(self, "snow_impact", -12.0, randf_range(0.9, 1.15))
	else:
		if is_instance_valid(collider) and collider.is_in_group("player") and collider.has_method("take_damage"):
			collider.take_damage(damage, velocity.normalized())
			SnowSfx.play_2d(self, "player_hit", -4.0, randf_range(0.92, 1.05))
		else:
			SnowSfx.play_2d(self, "snow_impact", -17.0, randf_range(0.85, 1.15))

	queue_free()


func _spawn_trail_dot(pos: Vector3) -> void:
	if _active_trail_dots >= MAX_TRAIL_DOTS:
		return
	var root := get_tree().current_scene
	if root == null:
		return
	_active_trail_dots += 1
	var dot := MeshInstance3D.new()
	dot.name = "SnowTrailDot"
	dot.mesh = _puff_mesh
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not is_player_snowball:
		dot.material_override = _enemy_ball_mat
	elif freeze_duration > 0.0:
		dot.material_override = _ice_puff_mat
	else:
		dot.material_override = _puff_mat
	root.add_child(dot)
	dot.global_position = pos
	dot.scale = Vector3.ONE * (0.75 if not is_player_snowball else 0.55)
	dot.tree_exiting.connect(func(): _active_trail_dots = maxi(0, _active_trail_dots - 1))
	var tween := dot.create_tween()
	tween.tween_property(dot, "scale", Vector3.ONE * 0.01, 0.22)
	tween.tween_callback(dot.queue_free)


func _spawn_snow_burst(pos: Vector3, normal: Vector3, count: int, icy: bool, big: bool) -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	var mat: StandardMaterial3D = _ice_puff_mat if icy else _puff_mat
	var is_mobile_perf: bool = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	var final_count: int = mini(count, 8) if is_mobile_perf else count
	var burst: MultiMeshInstance3D = SNOW_BURST_SCRIPT.new()
	burst.name = "SnowBurst"
	root.add_child(burst)
	burst.global_position = pos
	burst.start_burst(_puff_mesh, mat, normal, final_count, big)
