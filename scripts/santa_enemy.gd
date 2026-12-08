extends CharacterBody3D

signal defeated(enemy: Node3D, score_value: int, variant_name: String, death_pos: Vector3)

const SNOWBALL_SCRIPT := preload("res://scripts/snowball.gd")

@export var max_hp: float = 40.0
@export var move_speed: float = 3.2
@export var throw_cooldown: float = 2.5
@export var throw_speed: float = 22.0
@export var throw_damage: float = 15.0
@export var aim_inaccuracy: float = 1.4
@export var gravity: float = 18.0
@export var target_model_height: float = 1.82

@onready var model_pivot: Node3D = $ModelPivot
@onready var santa_model: Node3D = $ModelPivot/SantaModel
@onready var throw_point: Marker3D = $ThrowPoint
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var hp: float = 40.0
var variant: String = "normal"  # "normal", "mini", "gold", "tank", "boss"
var is_boss: bool = false
var score_value: int = 100
var player: Node3D = null

var _is_dead: bool = false
var _walk_time: float = 0.0
var _idle_time: float = 0.0
var _throw_timer: float = 1.4
var _windup_time: float = 0.0
var _windup_duration: float = 0.48
var _is_winding_up: bool = false
var _throw_release_timer: float = 0.0
var _throw_release_duration: float = 0.36
var _snowball_released_this_swing: bool = false
var _hit_recoil: float = 0.0
var _hit_flash_timer: float = 0.0
var _freeze_timer: float = 0.0

var _strafe_dir: float = 1.0
var _strafe_timer: float = 2.0
var _preferred_dist: float = 11.0
var _stuck_timer: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _home_spawn_pos: Vector3 = Vector3(0.0, 1.0, -10.0)

var _hand_ball: MeshInstance3D
var _hand_attachment: BoneAttachment3D
var _hp_bar_root: Node3D
var _hp_bar_bg: MeshInstance3D
var _hp_bar_fill: MeshInstance3D
var _hp_bar_mat: StandardMaterial3D
var _mesh_nodes: Array[MeshInstance3D] = []
var _flash_mat: StandardMaterial3D
var _headshot_flash_mat: StandardMaterial3D
var _freeze_mat: StandardMaterial3D
var _variant_tint_mat: StandardMaterial3D

# Rigged Skeleton3D procedural animator state
var _skeleton: Skeleton3D
var _bones: Dictionary = {}  # bone_name -> bone_idx
var _skel_right: Vector3 = Vector3.RIGHT
var _skel_up: Vector3 = Vector3.UP
var _skel_fwd: Vector3 = Vector3.FORWARD
var _r_elbow_axis: Vector3 = Vector3.RIGHT
var _l_elbow_axis: Vector3 = Vector3.RIGHT
var _arm_relax_angle_r: float = 0.85
var _arm_relax_angle_l: float = 0.85
var _bone_current_rot: Dictionary = {}  # bone_idx -> Quaternion (smoothly interpolated)
var _hips_rest_pos: Vector3 = Vector3.ZERO


func configure(round_num: int, target_player: Node3D, p_variant: String = "normal") -> void:
	player = target_player
	variant = p_variant
	is_boss = (variant == "boss")
	var r: int = maxi(round_num, 1)

	match variant:
		"boss":
			max_hp = 210.0 + float(r - 1) * 40.0
			move_speed = 2.7 + minf(float(r) * 0.15, 1.2)
			throw_cooldown = maxf(1.3, 2.0 - float(r) * 0.08)
			throw_speed = 25.0
			throw_damage = 18.0
			aim_inaccuracy = maxf(0.45, 1.0 - float(r) * 0.08)
			score_value = 600
			scale = Vector3.ONE * 1.75
		"mini":
			max_hp = 24.0 + float(r - 1) * 5.0
			move_speed = 4.5 + minf(float(r - 1) * 0.35, 2.2)
			throw_cooldown = maxf(1.2, 2.1 - float(r - 1) * 0.16)
			throw_speed = 21.5 + minf(float(r - 1) * 1.0, 5.0)
			throw_damage = 10.0 + minf(float(r - 1) * 1.5, 6.0)
			aim_inaccuracy = maxf(0.55, 1.5 - float(r - 1) * 0.14)
			score_value = 140 + (r - 1) * 20
			scale = Vector3.ONE * 0.72
		"gold":
			max_hp = 48.0 + float(r - 1) * 10.0
			move_speed = 3.8 + minf(float(r - 1) * 0.25, 1.8)
			throw_cooldown = maxf(1.4, 2.3 - float(r - 1) * 0.16)
			throw_speed = 23.0
			throw_damage = 13.0
			aim_inaccuracy = 1.0
			score_value = 300 + (r - 1) * 50
			scale = Vector3.ONE * 1.08
		"tank":
			max_hp = 85.0 + float(r - 1) * 18.0
			move_speed = 2.1 + minf(float(r - 1) * 0.15, 1.0)
			throw_cooldown = maxf(1.6, 2.8 - float(r - 1) * 0.16)
			throw_speed = 21.0
			throw_damage = 18.0 + minf(float(r - 1) * 2.0, 6.0)
			aim_inaccuracy = maxf(0.5, 1.2 - float(r - 1) * 0.12)
			score_value = 220 + (r - 1) * 35
			scale = Vector3.ONE * 1.32
		_:
			max_hp = 36.0 + float(r - 1) * 9.0
			move_speed = 2.9 + minf(float(r - 1) * 0.32, 2.1)
			throw_cooldown = maxf(1.25, 2.65 - float(r - 1) * 0.20)
			throw_speed = 20.5 + minf(float(r - 1) * 1.2, 6.0)
			throw_damage = 12.0 + minf(float(r - 1) * 2.0, 7.0)
			aim_inaccuracy = maxf(0.45, 1.45 - float(r - 1) * 0.15)
			score_value = 100 + (r - 1) * 25
			scale = Vector3.ONE * randf_range(0.95, 1.06)

	hp = max_hp
	_home_spawn_pos = global_position
	_preferred_dist = 7.0 if variant == "mini" else (13.0 if is_boss else randf_range(8.5, 15.0))
	_strafe_dir = -1.0 if randf() < 0.5 else 1.0
	_strafe_timer = randf_range(1.4, 3.0)
	_throw_timer = randf_range(0.8, throw_cooldown)
	_setup_variant_tint()
	_refresh_overlay()
	_resize_hp_bar_for_variant()
	_update_hp_bar()


func _ready() -> void:
	add_to_group("enemies")
	floor_max_angle = deg_to_rad(54.0)
	floor_snap_length = 0.35
	floor_stop_on_slope = true
	hp = max_hp
	_last_pos = global_position
	_idle_time = randf_range(0.0, TAU)

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 0.96, 0.96, 1.0)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.4, 0.35, 1.0)
	_flash_mat.emission_energy_multiplier = 1.6

	_headshot_flash_mat = StandardMaterial3D.new()
	_headshot_flash_mat.albedo_color = Color(1.0, 0.96, 0.65, 1.0)
	_headshot_flash_mat.emission_enabled = true
	_headshot_flash_mat.emission = Color(1.0, 0.82, 0.2, 1.0)
	_headshot_flash_mat.emission_energy_multiplier = 2.0

	_freeze_mat = StandardMaterial3D.new()
	_freeze_mat.albedo_color = Color(0.45, 0.88, 1.0, 0.48)
	_freeze_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_freeze_mat.emission_enabled = true
	_freeze_mat.emission = Color(0.32, 0.82, 1.0, 1.0)
	_freeze_mat.emission_energy_multiplier = 0.9

	_collect_meshes(santa_model)
	_init_skeleton_and_calibrate()
	_fit_model_height_and_orientation()
	_setup_variant_tint()
	_refresh_overlay()
	_build_hand_snowball()
	_build_hp_bar()
	_update_hp_bar()


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var m := node as MeshInstance3D
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh_nodes.append(m)
	if node is Skeleton3D and _skeleton == null:
		_skeleton = node as Skeleton3D
	for child in node.get_children():
		_collect_meshes(child)


func _init_skeleton_and_calibrate() -> void:
	if _skeleton == null:
		return
	var bone_names := [
		"Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
		"Left_Eye", "Right_Eye",
		"Left_Shoulder", "Left_UpperArm", "Left_LowerArm", "Left_Hand",
		"Right_Shoulder", "Right_UpperArm", "Right_LowerArm", "Right_Hand",
		"Left_UpperLeg", "Left_LowerLeg", "Left_Foot", "Left_Toes",
		"Right_UpperLeg", "Right_LowerLeg", "Right_Foot", "Right_Toes",
	]
	for bn in bone_names:
		var idx: int = _skeleton.find_bone(bn)
		if idx != -1:
			_bones[bn] = idx
			_bone_current_rot[idx] = _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()

	if _bones.has("Hips"):
		_hips_rest_pos = _skeleton.get_bone_rest(_bones["Hips"]).origin

	# Self-calibrate exact Skeleton-space Up, Right, and Forward axes from rest bone positions
	if _bones.has("Head") and _bones.has("Hips"):
		var u_vec: Vector3 = _bone_rest_pos("Head") - _bone_rest_pos("Hips")
		if u_vec.length_squared() > 0.0001:
			_skel_up = u_vec.normalized()

	if _bones.has("Right_UpperArm") and _bones.has("Left_UpperArm"):
		var r_vec: Vector3 = _bone_rest_pos("Right_UpperArm") - _bone_rest_pos("Left_UpperArm")
		r_vec = r_vec - _skel_up * r_vec.dot(_skel_up)
		if r_vec.length_squared() > 0.0001:
			_skel_right = r_vec.normalized()

	_skel_fwd = _skel_right.cross(_skel_up).normalized()
	var face_hint := Vector3.ZERO
	if _bones.has("Left_Eye") and _bones.has("Right_Eye") and _bones.has("Head"):
		face_hint = (_bone_rest_pos("Left_Eye") + _bone_rest_pos("Right_Eye")) * 0.5 - _bone_rest_pos("Head")
	elif _bones.has("Left_Toes") and _bones.has("Left_Foot"):
		face_hint = _bone_rest_pos("Left_Toes") - _bone_rest_pos("Left_Foot")
	face_hint = face_hint - _skel_up * face_hint.dot(_skel_up)
	if face_hint.length_squared() > 0.00001 and _skel_fwd.dot(face_hint) < 0.0:
		_skel_fwd = -_skel_fwd

	# Measure exact A/T-pose arm angle and true anatomical elbow hinge axes
	if _bones.has("Right_UpperArm") and _bones.has("Right_Hand"):
		var r_arm: Vector3 = (_bone_rest_pos("Right_Hand") - _bone_rest_pos("Right_UpperArm")).normalized()
		var r_ang: float = atan2(r_arm.dot(_skel_right), -r_arm.dot(_skel_up))
		_arm_relax_angle_r = clampf(r_ang - deg_to_rad(18.0), 0.0, deg_to_rad(85.0))
		var r_hinge: Vector3 = r_arm.cross(_skel_fwd)
		_r_elbow_axis = r_hinge.normalized() if r_hinge.length_squared() > 0.0001 else _skel_right
	if _bones.has("Left_UpperArm") and _bones.has("Left_Hand"):
		var l_arm: Vector3 = (_bone_rest_pos("Left_Hand") - _bone_rest_pos("Left_UpperArm")).normalized()
		var l_ang: float = atan2(l_arm.dot(-_skel_right), -l_arm.dot(_skel_up))
		_arm_relax_angle_l = clampf(l_ang - deg_to_rad(18.0), 0.0, deg_to_rad(85.0))
		var l_hinge: Vector3 = l_arm.cross(_skel_fwd)
		_l_elbow_axis = l_hinge.normalized() if l_hinge.length_squared() > 0.0001 else _skel_right


func _bone_rest_pos(bone_name: String) -> Vector3:
	return _skeleton.get_bone_global_rest(_bones[bone_name]).origin


func _fit_model_height_and_orientation() -> void:
	if santa_model == null:
		return

	if _skeleton != null and _skeleton.get_bone_count() > 0:
		# Measure true rigged character height from Skeleton3D rest bone positions!
		var min_y: float = INF
		var max_y: float = -INF
		var inv_model: Transform3D = santa_model.global_transform.affine_inverse()
		var skel_rel: Transform3D = inv_model * _skeleton.global_transform
		for i in range(_skeleton.get_bone_count()):
			var pt: Vector3 = skel_rel * _skeleton.get_bone_global_rest(i).origin
			if pt.y < min_y:
				min_y = pt.y
			if pt.y > max_y:
				max_y = pt.y

		var bone_span: float = max_y - min_y
		if bone_span > 0.05 and bone_span < 1000.0:
			# Top of Santa's hat extends ~26% above head bone; boot sole sits ~5% below toes
			var full_visual_h: float = bone_span * 1.28
			var sole_y: float = min_y - bone_span * 0.05
			var s: float = target_model_height / full_visual_h
			santa_model.scale = Vector3.ONE * s
			santa_model.position.y = -sole_y * s
	else:
		# Non-rigged static mesh fallback
		var min_y: float = INF
		var max_y: float = -INF
		var inv_model: Transform3D = santa_model.global_transform.affine_inverse()
		for m in _mesh_nodes:
			if not is_instance_valid(m) or m.mesh == null:
				continue
			var aabb: AABB = m.get_aabb()
			var rel_xform: Transform3D = inv_model * m.global_transform
			for i in range(8):
				var pt: Vector3 = rel_xform * aabb.get_endpoint(i)
				if pt.y < min_y:
					min_y = pt.y
				if pt.y > max_y:
					max_y = pt.y
		var raw_h: float = max_y - min_y
		if raw_h > 0.05 and raw_h < 1000.0:
			var s: float = target_model_height / raw_h
			santa_model.scale = Vector3.ONE * s
			santa_model.position.y = -min_y * s

	# Ensure Santa's face points toward -Z (SantaEnemy forward)
	if _skeleton != null:
		var skel_to_pivot: Basis = model_pivot.global_transform.basis.inverse() * _skeleton.global_transform.basis
		var fwd_in_pivot: Vector3 = (skel_to_pivot * _skel_fwd).normalized()
		var flat_fwd := Vector3(fwd_in_pivot.x, 0.0, fwd_in_pivot.z)
		if flat_fwd.length_squared() > 0.01:
			var yaw_to_neg_z: float = atan2(flat_fwd.x, -flat_fwd.z)
			santa_model.rotation.y += yaw_to_neg_z


func _setup_variant_tint() -> void:
	_variant_tint_mat = null
	if variant == "gold":
		_variant_tint_mat = StandardMaterial3D.new()
		_variant_tint_mat.albedo_color = Color(1.0, 0.86, 0.22, 0.42)
		_variant_tint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_variant_tint_mat.emission_enabled = true
		_variant_tint_mat.emission = Color(1.0, 0.8, 0.18, 1.0)
		_variant_tint_mat.emission_energy_multiplier = 0.85
	elif variant == "tank":
		_variant_tint_mat = StandardMaterial3D.new()
		_variant_tint_mat.albedo_color = Color(0.25, 0.45, 0.92, 0.25)
		_variant_tint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_variant_tint_mat.emission_enabled = true
		_variant_tint_mat.emission = Color(0.22, 0.42, 0.95, 1.0)
		_variant_tint_mat.emission_energy_multiplier = 0.35


func _build_hand_snowball() -> void:
	_hand_ball = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.15
	sphere.height = 0.30
	_hand_ball.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.94, 0.94, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.35, 1.0)
	mat.emission_energy_multiplier = 0.5
	_hand_ball.material_override = mat
	_hand_ball.visible = false

	if _skeleton != null and _bones.has("Right_Hand"):
		_hand_attachment = BoneAttachment3D.new()
		_hand_attachment.name = "RightHandAttachment"
		_hand_attachment.bone_name = "Right_Hand"
		_skeleton.add_child(_hand_attachment)
		# Keep snowball at real-world size regardless of SantaModel's import scale
		var inv_scale: float = 1.0 / maxf(santa_model.scale.x, 0.001)
		_hand_ball.scale = Vector3.ONE * inv_scale
		_hand_attachment.add_child(_hand_ball)
	else:
		_hand_ball.position = Vector3(0.56, 1.25, -0.35)
		model_pivot.add_child(_hand_ball)


func _build_hp_bar() -> void:
	_hp_bar_root = Node3D.new()
	_hp_bar_root.position = Vector3(0.0, 2.22, 0.0)
	add_child(_hp_bar_root)

	_hp_bar_bg = MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(1.18 if not is_boss else 1.55, 0.16)
	_hp_bar_bg.mesh = bg_quad
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.albedo_color = Color(0.06, 0.08, 0.12, 0.82)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.render_priority = 0
	_hp_bar_bg.material_override = bg_mat
	_hp_bar_root.add_child(_hp_bar_bg)

	_hp_bar_fill = MeshInstance3D.new()
	var fill_quad := QuadMesh.new()
	fill_quad.size = Vector2(1.10 if not is_boss else 1.46, 0.10)
	_hp_bar_fill.mesh = fill_quad
	_hp_bar_mat = StandardMaterial3D.new()
	_hp_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_mat.albedo_color = Color(0.25, 0.9, 0.42, 1.0)
	_hp_bar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hp_bar_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_hp_bar_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_bar_mat.render_priority = 1
	_hp_bar_fill.material_override = _hp_bar_mat
	_hp_bar_fill.position = Vector3.ZERO
	_hp_bar_root.add_child(_hp_bar_fill)


func _resize_hp_bar_for_variant() -> void:
	if _hp_bar_bg and _hp_bar_bg.mesh is QuadMesh:
		(_hp_bar_bg.mesh as QuadMesh).size = Vector2(1.55 if is_boss else 1.18, 0.16)
	if _hp_bar_fill and _hp_bar_fill.mesh is QuadMesh:
		(_hp_bar_fill.mesh as QuadMesh).size = Vector2(1.46 if is_boss else 1.10, 0.10)


func _update_hp_bar() -> void:
	if _hp_bar_fill == null or _hp_bar_mat == null:
		return
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_bar_fill.scale.x = maxf(ratio, 0.001)
	if _freeze_timer > 0.0:
		_hp_bar_mat.albedo_color = Color(0.38, 0.88, 1.0, 1.0)
	elif is_boss:
		_hp_bar_mat.albedo_color = Color(1.0, 0.3, 0.25, 1.0)
	elif variant == "gold":
		_hp_bar_mat.albedo_color = Color(1.0, 0.85, 0.22, 1.0)
	elif ratio > 0.55:
		_hp_bar_mat.albedo_color = Color(0.26, 0.88, 0.42, 1.0)
	elif ratio > 0.28:
		_hp_bar_mat.albedo_color = Color(0.98, 0.76, 0.2, 1.0)
	else:
		_hp_bar_mat.albedo_color = Color(0.95, 0.25, 0.25, 1.0)


func _physics_process(delta: float) -> void:
	if _is_dead:
		return

	_idle_time += delta

	# Out-of-bounds / fall-through safety recovery (never let a Santa vanish into the void!)
	if global_position.y < -2.0 or global_position.y > 7.5 or absf(global_position.x) > 24.0 or absf(global_position.z) > 25.0:
		global_position = _home_spawn_pos
		velocity = Vector3.ZERO

	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_flash_timer <= 0.0:
			_refresh_overlay()

	if _freeze_timer > 0.0:
		_freeze_timer = maxf(0.0, _freeze_timer - delta)
		if _freeze_timer <= 0.0:
			_refresh_overlay()
			_update_hp_bar()

	var slow_mult: float = 0.32 if _freeze_timer > 0.0 else 1.0

	if not is_on_floor():
		velocity.y -= gravity * delta

	if not is_instance_valid(player):
		move_and_slide()
		_animate_skeleton(delta, slow_mult)
		return

	var to_player: Vector3 = player.global_position - global_position
	var flat_to_player := Vector3(to_player.x, 0.0, to_player.z)
	var dist: float = flat_to_player.length()
	var dir_to_player: Vector3 = flat_to_player / maxf(dist, 0.001)

	# Smoothly face player
	var desired_yaw: float = atan2(-dir_to_player.x, -dir_to_player.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(7.5 * slow_mult * delta, 0.0, 1.0))

	# Movement decision
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_dir = -_strafe_dir
		_strafe_timer = randf_range(1.4, 3.2)

	var right_vec := Vector3(-dir_to_player.z, 0.0, dir_to_player.x)
	var move_dir := Vector3.ZERO
	# Can still gently stride while winding up (lower-body / upper-body split!)
	var move_scale: float = 0.45 if _is_winding_up else 1.0
	if dist > _preferred_dist + 3.0:
		move_dir += dir_to_player * 0.9
	elif dist < _preferred_dist - 3.5:
		move_dir -= dir_to_player * 0.7
	move_dir += right_vec * _strafe_dir * 0.85

	if absf(global_position.x) > 16.5:
		move_dir.x -= signf(global_position.x) * 1.6
	if absf(global_position.z) > 18.5:
		move_dir.z -= signf(global_position.z) * 1.6

	if move_dir.length_squared() > 0.001:
		move_dir = move_dir.normalized()

	var eff_speed: float = move_speed * slow_mult * move_scale
	velocity.x = lerpf(velocity.x, move_dir.x * eff_speed, clampf(6.5 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, move_dir.z * eff_speed, clampf(6.5 * delta, 0.0, 1.0))

	move_and_slide()

	# Unstick helper
	var moved_dist: float = global_position.distance_to(_last_pos)
	_last_pos = global_position
	if not _is_winding_up and move_dir.length_squared() > 0.1 and moved_dist < eff_speed * delta * 0.2:
		_stuck_timer += delta
		if _stuck_timer > 0.65:
			_stuck_timer = 0.0
			_strafe_dir = -_strafe_dir
			if is_on_floor():
				velocity.y = 5.4
	else:
		_stuck_timer = maxf(0.0, _stuck_timer - delta * 2.0)

	# Throw AI state machine synced to the overhand arm whip
	if _is_winding_up:
		_windup_time -= delta * slow_mult
		if _windup_time <= 0.0:
			_is_winding_up = false
			_throw_release_timer = _throw_release_duration
			_snowball_released_this_swing = false
	elif _throw_release_timer > 0.0:
		_throw_release_timer -= delta * slow_mult
		var swing_progress: float = 1.0 - (_throw_release_timer / _throw_release_duration)
		# Release snowball right at the peak of the overhand whip (~22% into follow-through!)
		if not _snowball_released_this_swing and swing_progress >= 0.20:
			_snowball_released_this_swing = true
			if _hand_ball:
				_hand_ball.visible = false
			_fire_snowball()
		if _throw_release_timer <= 0.0:
			_throw_timer = throw_cooldown * randf_range(0.85, 1.2)
	else:
		_throw_timer -= delta * slow_mult
		if _throw_timer <= 0.0 and dist < 34.0:
			_is_winding_up = true
			_windup_time = _windup_duration
			if _hand_ball:
				_hand_ball.visible = true

	_animate_skeleton(delta, slow_mult)


func _animate_skeleton(delta: float, slow_mult: float) -> void:
	if _hit_recoil > 0.0:
		_hit_recoil = maxf(0.0, _hit_recoil - delta * 4.2)

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var walk_weight: float = clampf(horiz_speed / maxf(move_speed, 0.5), 0.0, 1.0) if is_on_floor() else 0.0
	if walk_weight > 0.05:
		_walk_time += delta * (4.5 + horiz_speed * 2.1) * slow_mult

	# Fallback if no Skeleton3D present
	if _skeleton == null or _bones.is_empty():
		var target_y: float = absf(sin(_walk_time)) * 0.10 * walk_weight
		var target_roll: float = sin(_walk_time) * 0.08 * walk_weight
		var target_pitch: float = 0.24 if _is_winding_up else (-0.30 if _throw_release_timer > 0.0 else 0.0)
		target_pitch += _hit_recoil * 0.40
		model_pivot.position.y = lerpf(model_pivot.position.y, target_y, clampf(14.0 * delta, 0.0, 1.0))
		model_pivot.rotation.z = lerpf(model_pivot.rotation.z, target_roll, clampf(12.0 * delta, 0.0, 1.0))
		model_pivot.rotation.x = lerpf(model_pivot.rotation.x, target_pitch, clampf(14.0 * delta, 0.0, 1.0))
		return

	# Update held snowball size during wind-up
	if _hand_ball and _hand_ball.visible:
		var inv_s: float = 1.0 / maxf(santa_model.scale.x, 0.001)
		var charge_t: float = clampf(1.0 - _windup_time / _windup_duration, 0.0, 1.0) if _is_winding_up else 1.0
		_hand_ball.scale = Vector3.ONE * inv_s * lerpf(0.45, 1.05, charge_t)

	# --- 1. LOWER BODY: REAL WALK CYCLE (Legs + Knees + Hip Bob) ---
	var stride: float = sin(_walk_time) * walk_weight
	var leg_swing: float = deg_to_rad(32.0) * stride
	var l_knee: float = -deg_to_rad(46.0) * maxf(0.0, -cos(_walk_time)) * walk_weight
	var r_knee: float = -deg_to_rad(46.0) * maxf(0.0, cos(_walk_time)) * walk_weight

	_set_bone_skel_rot("Left_UpperLeg", Basis(_skel_right, leg_swing), 16.0 * delta)
	_set_bone_skel_rot("Left_LowerLeg", Basis(_skel_right, l_knee), 18.0 * delta)
	_set_bone_skel_rot("Right_UpperLeg", Basis(_skel_right, -leg_swing), 16.0 * delta)
	_set_bone_skel_rot("Right_LowerLeg", Basis(_skel_right, r_knee), 18.0 * delta)

	# Subtle bouncy hip bob while walking
	if _bones.has("Hips"):
		var bob_y: float = absf(sin(_walk_time)) * 0.045 * walk_weight / maxf(santa_model.scale.y, 0.01)
		_skeleton.set_bone_pose_position(_bones["Hips"], _hips_rest_pos + _skel_up * bob_y)

	# --- 2. UPPER BODY: IDLE BREATHING / WALK SWING / OVERHAND SNOWBALL THROW ---
	var breath: float = sin(_idle_time * 2.3) * deg_to_rad(2.5)
	var spine_yaw: float = -stride * deg_to_rad(9.0)
	var spine_pitch: float = breath + deg_to_rad(6.0) * walk_weight - _hit_recoil * deg_to_rad(24.0)

	# Default relaxed combat arms (lowered from A/T-pose!)
	var r_arm_drop: float = _arm_relax_angle_r
	var r_arm_pitch: float = leg_swing * 0.85 + deg_to_rad(12.0)
	var r_elbow_bend: float = deg_to_rad(26.0)

	var l_arm_drop: float = _arm_relax_angle_l
	var l_arm_pitch: float = -leg_swing * 0.85 + deg_to_rad(12.0)
	var l_elbow_bend: float = deg_to_rad(26.0)
	var head_pitch: float = -_hit_recoil * deg_to_rad(18.0)

	var anim_blend_speed: float = 12.0

	if _is_winding_up:
		# Pitcher wind-up: twist torso right, cock right arm up & back behind head, point left arm forward!
		var t: float = clampf(1.0 - _windup_time / _windup_duration, 0.0, 1.0)
		var ease_t: float = 1.0 - pow(1.0 - t, 2.0)
		spine_yaw = lerpf(spine_yaw, -deg_to_rad(30.0), ease_t)
		spine_pitch = lerpf(spine_pitch, -deg_to_rad(12.0), ease_t)
		r_arm_drop = lerpf(_arm_relax_angle_r, _arm_relax_angle_r - deg_to_rad(26.0), ease_t)
		r_arm_pitch = lerpf(r_arm_pitch, deg_to_rad(158.0), ease_t)
		r_elbow_bend = lerpf(r_elbow_bend, deg_to_rad(86.0), ease_t)
		l_arm_drop = lerpf(_arm_relax_angle_l, _arm_relax_angle_l - deg_to_rad(14.0), ease_t)
		l_arm_pitch = lerpf(l_arm_pitch, deg_to_rad(52.0), ease_t)
		l_elbow_bend = lerpf(l_elbow_bend, deg_to_rad(20.0), ease_t)
		anim_blend_speed = 15.0
	elif _throw_release_timer > 0.0:
		# Explosive overhand throw snap & follow-through!
		var p: float = clampf(1.0 - (_throw_release_timer / _throw_release_duration), 0.0, 1.0)
		if p < 0.38:
			# Fast whip forward
			var whip: float = clampf(p / 0.38, 0.0, 1.0)
			spine_yaw = lerpf(-deg_to_rad(30.0), deg_to_rad(24.0), whip)
			spine_pitch = lerpf(-deg_to_rad(12.0), deg_to_rad(15.0), whip)
			r_arm_drop = _arm_relax_angle_r - deg_to_rad(12.0)
			r_arm_pitch = lerpf(deg_to_rad(158.0), deg_to_rad(18.0), whip)
			r_elbow_bend = lerpf(deg_to_rad(86.0), deg_to_rad(10.0), whip)
			l_arm_pitch = lerpf(deg_to_rad(52.0), -deg_to_rad(18.0), whip)
			l_elbow_bend = deg_to_rad(35.0)
			anim_blend_speed = 32.0
		else:
			# Smooth recovery back to combat stance
			var rec: float = clampf((p - 0.38) / 0.62, 0.0, 1.0)
			spine_yaw = lerpf(deg_to_rad(24.0), spine_yaw, rec)
			spine_pitch = lerpf(deg_to_rad(15.0), spine_pitch, rec)
			r_arm_pitch = lerpf(deg_to_rad(18.0), r_arm_pitch, rec)
			r_elbow_bend = lerpf(deg_to_rad(10.0), r_elbow_bend, rec)
			l_arm_pitch = lerpf(-deg_to_rad(18.0), l_arm_pitch, rec)
			anim_blend_speed = 11.0

	# Apply Spine / Chest / Head rotations
	var spine_basis: Basis = Basis(_skel_up, spine_yaw * 0.45) * Basis(_skel_right, spine_pitch * 0.45)
	var chest_basis: Basis = Basis(_skel_up, spine_yaw * 0.55) * Basis(_skel_right, spine_pitch * 0.55)
	var head_basis: Basis = Basis(_skel_up, -spine_yaw * 0.65) * Basis(_skel_right, head_pitch)

	_set_bone_skel_rot("Spine", spine_basis, anim_blend_speed * delta)
	_set_bone_skel_rot("Chest", chest_basis, anim_blend_speed * delta)
	_set_bone_skel_rot("Head", head_basis, 14.0 * delta)

	# Apply Right Arm & Left Arm rotations (drop first, then forward/overhand pitch!)
	var r_upper_basis: Basis = Basis(_skel_right, r_arm_pitch) * Basis(_skel_fwd, r_arm_drop)
	var l_upper_basis: Basis = Basis(_skel_right, l_arm_pitch) * Basis(_skel_fwd, -l_arm_drop)

	_set_bone_skel_rot("Right_UpperArm", r_upper_basis, anim_blend_speed * delta)
	_set_bone_skel_rot("Right_LowerArm", Basis(_r_elbow_axis, r_elbow_bend), anim_blend_speed * delta)
	_set_bone_skel_rot("Left_UpperArm", l_upper_basis, anim_blend_speed * delta)
	_set_bone_skel_rot("Left_LowerArm", Basis(_l_elbow_axis, l_elbow_bend), anim_blend_speed * delta)


func _set_bone_skel_rot(bone_name: String, skel_delta_basis: Basis, weight: float) -> void:
	if not _bones.has(bone_name):
		return
	var idx: int = _bones[bone_name]
	var parent_idx: int = _skeleton.get_bone_parent(idx)
	var rest_local_b: Basis = _skeleton.get_bone_rest(idx).basis
	var parent_global_b: Basis = Basis.IDENTITY
	if parent_idx != -1:
		parent_global_b = _skeleton.get_bone_global_rest(parent_idx).basis

	# Exact axis-independent conversion: L_pose = G_parent^-1 * R_skel * G_parent * L_rest
	var target_local_b: Basis = parent_global_b.inverse() * skel_delta_basis * parent_global_b * rest_local_b
	var target_q: Quaternion = target_local_b.orthonormalized().get_rotation_quaternion()
	var cur_q: Quaternion = _bone_current_rot.get(idx, rest_local_b.get_rotation_quaternion())
	var next_q: Quaternion = cur_q.slerp(target_q, clampf(weight, 0.0, 1.0))
	_bone_current_rot[idx] = next_q
	_skeleton.set_bone_pose_rotation(idx, next_q)


func _fire_snowball() -> void:
	if not is_instance_valid(player):
		return
	var origin: Vector3 = throw_point.global_position
	if is_instance_valid(_hand_attachment):
		origin = _hand_attachment.global_position
	var target_pos: Vector3
	if player.has_method("get_aim_target_position"):
		target_pos = player.get_aim_target_position()
	else:
		target_pos = player.global_position + Vector3(0.0, 1.25, 0.0)

	_launch_at(origin, target_pos, 0.0)
	if is_boss:
		_launch_at(origin, target_pos, -0.14)
		_launch_at(origin, target_pos, 0.14)


func _launch_at(origin: Vector3, target_pos: Vector3, yaw_offset: float) -> void:
	var jitter := Vector3(
		randf_range(-aim_inaccuracy, aim_inaccuracy),
		randf_range(-aim_inaccuracy * 0.45, aim_inaccuracy * 0.55),
		randf_range(-aim_inaccuracy, aim_inaccuracy)
	)
	var dest: Vector3 = target_pos + jitter
	var diff: Vector3 = dest - origin
	var horiz := Vector3(diff.x, 0.0, diff.z)
	var horiz_dist: float = maxf(horiz.length(), 0.5)
	var flight_time: float = clampf(horiz_dist / throw_speed, 0.25, 1.65)

	var g: float = 16.5
	var vx: float = diff.x / flight_time
	var vz: float = diff.z / flight_time
	var vy: float = (diff.y + 0.5 * g * flight_time * flight_time) / flight_time
	var launch_vel := Vector3(vx, vy, vz)
	if absf(yaw_offset) > 0.001:
		launch_vel = launch_vel.rotated(Vector3.UP, yaw_offset)

	var ball: Node3D = SNOWBALL_SCRIPT.new()
	ball.name = "EnemySnowball"
	get_tree().current_scene.add_child(ball)
	var r: float = 0.23 if is_boss else (0.19 if variant == "tank" else 0.14)
	ball.setup(origin, launch_vel, throw_damage, false, self, r)


func take_snowball_hit(dmg: float, knock_dir: Vector3, hit_pos: Vector3 = Vector3.ZERO, freeze_dur: float = 0.0) -> Dictionary:
	if _is_dead:
		return {"killed": false, "headshot": false}

	var head_y_threshold: float = global_position.y + 1.24 * scale.y
	var is_headshot: bool = (hit_pos != Vector3.ZERO and hit_pos.y >= head_y_threshold)
	var final_dmg: float = dmg * (2.0 if is_headshot else 1.0)

	hp -= final_dmg
	_hit_recoil = 1.25 if is_headshot else 0.9
	_hit_flash_timer = 0.16
	if freeze_dur > 0.0:
		_freeze_timer = maxf(_freeze_timer, freeze_dur * (0.6 if is_boss else 1.0))

	_apply_overlay(_headshot_flash_mat if is_headshot else _flash_mat)
	var kb: float = (3.4 if is_headshot else 2.6) * (0.4 if is_boss else 1.0)
	velocity.x += knock_dir.x * kb
	velocity.z += knock_dir.z * kb
	_update_hp_bar()

	if hp <= 0.0:
		_die()
		return {"killed": true, "headshot": is_headshot}
	return {"killed": false, "headshot": is_headshot}


func _apply_overlay(mat: Material) -> void:
	for m in _mesh_nodes:
		if is_instance_valid(m):
			m.material_overlay = mat


func _refresh_overlay() -> void:
	if _freeze_timer > 0.0:
		_apply_overlay(_freeze_mat)
	elif _variant_tint_mat != null:
		_apply_overlay(_variant_tint_mat)
	else:
		_apply_overlay(null)


func _die() -> void:
	_is_dead = true
	if _hand_ball:
		_hand_ball.visible = false
	if _hp_bar_root:
		_hp_bar_root.visible = false
	collision_shape.set_deferred("disabled", true)
	defeated.emit(self, score_value, variant, global_position)

	var tween := create_tween().set_parallel(true)
	tween.tween_property(model_pivot, "rotation:y", model_pivot.rotation.y + TAU * 1.5, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(model_pivot, "scale", Vector3.ONE * 0.02, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(model_pivot, "position:y", model_pivot.position.y + 0.65, 0.38)
	tween.chain().tween_callback(queue_free)
