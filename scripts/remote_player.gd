extends CharacterBody3D

const SANTA_FBX := preload("res://assets/santa_rigged/tripo_convert_74441cf0-2f50-4259-8290-5bff8f450874.fbx")
const KOREAN_FONT: Font = preload("res://assets/fonts/jua.ttf")

const TEAM_COLORS: Array[Color] = [
	Color(0.28, 0.85, 1.0),
	Color(1.0, 0.45, 0.35),
	Color(0.42, 0.94, 0.52),
	Color(1.0, 0.84, 0.28),
	Color(0.84, 0.52, 1.0),
	Color(1.0, 0.62, 0.25),
]

var peer_id: String = ""
var player_name: String = "도전자"
var hp: float = 100.0
var max_hp: float = 100.0
var is_alive: bool = true
var target_pos: Vector3 = Vector3.ZERO
var target_vel: Vector3 = Vector3.ZERO
var target_yaw: float = 0.0
var is_crouching: bool = false
var _since_packet: float = 0.0

var _model_pivot: Node3D
var _santa_model: Node3D
var _col_shape: CollisionShape3D
var _skeleton: Skeleton3D
var _bones: Dictionary = {}
var _bone_current_rot: Dictionary = {}
var _skel_right: Vector3 = Vector3.RIGHT
var _skel_up: Vector3 = Vector3.UP
var _skel_fwd: Vector3 = Vector3.FORWARD
var _r_elbow_axis: Vector3 = Vector3.RIGHT
var _l_elbow_axis: Vector3 = Vector3.RIGHT
var _arm_relax_r: float = 0.85
var _arm_relax_l: float = 0.85
var _hips_rest_pos: Vector3 = Vector3.ZERO

var _mesh_nodes: Array[MeshInstance3D] = []
var _tint_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var _headshot_flash_mat: StandardMaterial3D
var _hit_flash_timer: float = 0.0
var _throw_anim_timer: float = 0.0
var _walk_time: float = 0.0
var _idle_time: float = 0.0
var _ko_grace_timer: float = 0.0
var _anim_lod_tick: int = 0

var _ui_root: Node3D
var _name_label: Label3D
var _hp_bar_fill: MeshInstance3D
var _hp_bar_mat: StandardMaterial3D


func setup(p_peer_id: String, p_name: String, slot_idx: int, start_pos: Vector3) -> void:
	peer_id = p_peer_id
	player_name = p_name
	global_position = start_pos
	target_pos = start_pos
	hp = max_hp
	is_alive = true

	var col: Color = TEAM_COLORS[slot_idx % TEAM_COLORS.size()]
	_tint_mat = null

	if _name_label:
		_name_label.text = player_name
		_name_label.modulate = col.lerp(Color.WHITE, 0.38)
	_apply_overlay(null)
	_update_hp_bar()


func _ready() -> void:
	add_to_group("remote_players")
	_idle_time = randf_range(0.0, TAU)

	_col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.52
	cap.height = 1.82
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, 0.91, 0.0)
	add_child(_col_shape)

	_model_pivot = Node3D.new()
	_model_pivot.name = "ModelPivot"
	add_child(_model_pivot)

	_santa_model = SANTA_FBX.instantiate() as Node3D
	_model_pivot.add_child(_santa_model)

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 0.96, 0.96, 1.0)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.4, 0.35, 1.0)
	_flash_mat.emission_energy_multiplier = 1.5

	_headshot_flash_mat = StandardMaterial3D.new()
	_headshot_flash_mat.albedo_color = Color(1.0, 0.96, 0.65, 1.0)
	_headshot_flash_mat.emission_enabled = true
	_headshot_flash_mat.emission = Color(1.0, 0.82, 0.2, 1.0)
	_headshot_flash_mat.emission_energy_multiplier = 1.9

	_collect_meshes(_santa_model)
	_init_skeleton()
	_fit_height_and_orientation()
	_build_overhead_ui()
	_apply_overlay(_tint_mat)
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


func _init_skeleton() -> void:
	if _skeleton == null:
		return
	var bone_names := [
		"Hips", "Spine", "Chest", "Head", "Left_Eye", "Right_Eye",
		"Left_UpperArm", "Left_LowerArm", "Left_Hand",
		"Right_UpperArm", "Right_LowerArm", "Right_Hand",
		"Left_UpperLeg", "Left_LowerLeg", "Left_Foot", "Left_Toes",
		"Right_UpperLeg", "Right_LowerLeg",
	]
	for bn in bone_names:
		var idx: int = _skeleton.find_bone(bn)
		if idx != -1:
			_bones[bn] = idx
			_bone_current_rot[idx] = _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()

	if _bones.has("Hips"):
		_hips_rest_pos = _skeleton.get_bone_rest(_bones["Hips"]).origin
	if _bones.has("Head") and _bones.has("Hips"):
		var u_vec: Vector3 = _bone_rest("Head") - _bone_rest("Hips")
		if u_vec.length_squared() > 0.0001:
			_skel_up = u_vec.normalized()
	if _bones.has("Right_UpperArm") and _bones.has("Left_UpperArm"):
		var r_vec: Vector3 = _bone_rest("Right_UpperArm") - _bone_rest("Left_UpperArm")
		r_vec = r_vec - _skel_up * r_vec.dot(_skel_up)
		if r_vec.length_squared() > 0.0001:
			_skel_right = r_vec.normalized()
	_skel_fwd = _skel_right.cross(_skel_up).normalized()
	var face_hint := Vector3.ZERO
	if _bones.has("Left_Eye") and _bones.has("Right_Eye") and _bones.has("Head"):
		face_hint = (_bone_rest("Left_Eye") + _bone_rest("Right_Eye")) * 0.5 - _bone_rest("Head")
	face_hint = face_hint - _skel_up * face_hint.dot(_skel_up)
	if face_hint.length_squared() > 0.00001 and _skel_fwd.dot(face_hint) < 0.0:
		_skel_fwd = -_skel_fwd

	if _bones.has("Right_UpperArm") and _bones.has("Right_Hand"):
		var r_arm: Vector3 = (_bone_rest("Right_Hand") - _bone_rest("Right_UpperArm")).normalized()
		_arm_relax_r = clampf(atan2(r_arm.dot(_skel_right), -r_arm.dot(_skel_up)) - deg_to_rad(18.0), 0.0, deg_to_rad(85.0))
		var rh: Vector3 = r_arm.cross(_skel_fwd)
		_r_elbow_axis = rh.normalized() if rh.length_squared() > 0.0001 else _skel_right
	if _bones.has("Left_UpperArm") and _bones.has("Left_Hand"):
		var l_arm: Vector3 = (_bone_rest("Left_Hand") - _bone_rest("Left_UpperArm")).normalized()
		_arm_relax_l = clampf(atan2(l_arm.dot(-_skel_right), -l_arm.dot(_skel_up)) - deg_to_rad(18.0), 0.0, deg_to_rad(85.0))
		var lh: Vector3 = l_arm.cross(_skel_fwd)
		_l_elbow_axis = lh.normalized() if lh.length_squared() > 0.0001 else _skel_right


func _bone_rest(bn: String) -> Vector3:
	return _skeleton.get_bone_global_rest(_bones[bn]).origin


func _fit_height_and_orientation() -> void:
	if _skeleton == null or _skeleton.get_bone_count() == 0:
		return
	var min_y: float = INF
	var max_y: float = -INF
	var inv_model: Transform3D = _santa_model.global_transform.affine_inverse()
	var skel_rel: Transform3D = inv_model * _skeleton.global_transform
	for i in range(_skeleton.get_bone_count()):
		var pt: Vector3 = skel_rel * _skeleton.get_bone_global_rest(i).origin
		min_y = minf(min_y, pt.y)
		max_y = maxf(max_y, pt.y)
	var span: float = max_y - min_y
	if span > 0.05:
		var s: float = 1.82 / (span * 1.28)
		var sole_y: float = min_y - span * 0.05
		_santa_model.scale = Vector3.ONE * s
		_santa_model.position.y = -sole_y * s

	var skel_to_pivot: Basis = _model_pivot.global_transform.basis.inverse() * _skeleton.global_transform.basis
	var fwd_p: Vector3 = (skel_to_pivot * _skel_fwd).normalized()
	var flat_fwd := Vector3(fwd_p.x, 0.0, fwd_p.z)
	if flat_fwd.length_squared() > 0.01:
		_santa_model.rotation.y += atan2(flat_fwd.x, -flat_fwd.z)


func _build_overhead_ui() -> void:
	_ui_root = Node3D.new()
	_ui_root.position = Vector3(0.0, 2.32, 0.0)
	add_child(_ui_root)

	_name_label = Label3D.new()
	_name_label.text = player_name
	_name_label.font = KOREAN_FONT
	_name_label.font_size = 42
	_name_label.pixel_size = 0.0065
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = false
	_name_label.outline_size = 8
	_name_label.outline_modulate = Color(0.05, 0.08, 0.14, 0.9)
	_name_label.position = Vector3(0.0, 0.24, 0.0)
	_ui_root.add_child(_name_label)

	var bg := MeshInstance3D.new()
	var bg_q := QuadMesh.new()
	bg_q.size = Vector2(1.22, 0.15)
	bg.mesh = bg_q
	var bg_m := StandardMaterial3D.new()
	bg_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_m.albedo_color = Color(0.06, 0.08, 0.12, 0.82)
	bg_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	bg_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_m.render_priority = 0
	bg.material_override = bg_m
	_ui_root.add_child(bg)

	_hp_bar_fill = MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(1.14, 0.09)
	_hp_bar_fill.mesh = fq
	_hp_bar_mat = StandardMaterial3D.new()
	_hp_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_mat.albedo_color = Color(0.28, 0.9, 0.45, 1.0)
	_hp_bar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hp_bar_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_hp_bar_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_bar_mat.render_priority = 1
	_hp_bar_fill.material_override = _hp_bar_mat
	_ui_root.add_child(_hp_bar_fill)


func _update_hp_bar() -> void:
	if _hp_bar_fill == null or _hp_bar_mat == null:
		return
	var r: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_bar_fill.scale.x = maxf(r, 0.001)
	if r > 0.55:
		_hp_bar_mat.albedo_color = Color(0.26, 0.88, 0.42, 1.0)
	elif r > 0.28:
		_hp_bar_mat.albedo_color = Color(0.98, 0.76, 0.2, 1.0)
	else:
		_hp_bar_mat.albedo_color = Color(0.95, 0.25, 0.25, 1.0)


func apply_network_state(pos: Vector3, yaw: float, crouch: bool, net_hp: float) -> void:
	# Recover from missed respawn packet once KO grace window has elapsed
	if not is_alive and net_hp > 0.0 and _ko_grace_timer <= 0.0:
		reset_for_round(pos)
	var dt: float = clampf(_since_packet, 0.02, 0.25)
	var raw_vel: Vector3 = (pos - target_pos) / dt
	if raw_vel.length() > 14.0:
		target_vel = Vector3.ZERO
		global_position = pos
	else:
		target_vel = target_vel.lerp(raw_vel, 0.65)
	_since_packet = 0.0
	target_pos = pos
	target_yaw = yaw
	is_crouching = crouch
	if absf(hp - net_hp) > 0.1:
		hp = net_hp
		_update_hp_bar()


func trigger_throw_anim() -> void:
	_throw_anim_timer = 0.34


func show_hit_feedback(headshot: bool) -> void:
	_hit_flash_timer = 0.16
	_apply_overlay(_headshot_flash_mat if headshot else _flash_mat)


func set_eliminated(dead: bool) -> void:
	is_alive = not dead
	visible = not dead
	if _col_shape:
		_col_shape.set_deferred("disabled", dead)


func play_ko_then_hide() -> void:
	if not is_alive:
		return
	is_alive = false
	_ko_grace_timer = 1.8
	if _col_shape:
		_col_shape.set_deferred("disabled", true)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_model_pivot, "rotation:y", _model_pivot.rotation.y + TAU * 1.5, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_model_pivot, "scale", Vector3.ONE * 0.02, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(_model_pivot, "position:y", _model_pivot.position.y + 0.55, 0.36)
	tween.chain().tween_callback(func():
		if not is_alive:
			visible = false
	)


func reset_for_round(spawn_pos: Vector3) -> void:
	_ko_grace_timer = 0.0
	hp = max_hp
	global_position = spawn_pos
	target_pos = spawn_pos
	target_vel = Vector3.ZERO
	is_crouching = false
	if _model_pivot:
		_model_pivot.scale = Vector3.ONE
		_model_pivot.rotation = Vector3.ZERO
		_model_pivot.position = Vector3.ZERO
	set_eliminated(false)
	_apply_overlay(_tint_mat)
	_update_hp_bar()


func is_headshot_at(hit_pos: Vector3) -> bool:
	var threshold: float = global_position.y + (0.85 if is_crouching else 1.24)
	return hit_pos.y >= threshold


func _process(delta: float) -> void:
	if _ko_grace_timer > 0.0:
		_ko_grace_timer = maxf(0.0, _ko_grace_timer - delta)
	if not is_alive:
		return
	_idle_time += delta

	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		if _hit_flash_timer <= 0.0:
			_apply_overlay(_tint_mat)

	if _throw_anim_timer > 0.0:
		_throw_anim_timer = maxf(0.0, _throw_anim_timer - delta)

	_since_packet += delta
	var predicted: Vector3 = target_pos + target_vel * minf(_since_packet, 0.11)
	var prev_pos: Vector3 = global_position
	global_position = global_position.lerp(predicted, clampf(16.0 * delta, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(16.0 * delta, 0.0, 1.0))

	var target_sy: float = 0.72 if is_crouching else 1.0
	_model_pivot.scale.y = lerpf(_model_pivot.scale.y, target_sy, clampf(12.0 * delta, 0.0, 1.0))

	var move_speed_est: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length() / maxf(delta, 0.001)
	var walk_w: float = clampf(move_speed_est / 6.0, 0.0, 1.0)
	if walk_w > 0.05:
		_walk_time += delta * (4.5 + move_speed_est * 1.8)

	_anim_lod_tick += 1
	var cam := get_viewport().get_camera_3d()
	var cam_dist: float = global_position.distance_to(cam.global_position) if cam else 0.0
	if _ui_root:
		_ui_root.visible = cam_dist <= 22.0
	if cam_dist <= 12.0:
		_animate_skeleton(delta, walk_w)
	elif cam_dist <= 22.0:
		if (_anim_lod_tick % 2) == 0:
			_animate_skeleton(delta * 2.0, walk_w)
	elif (_anim_lod_tick % 4) == 0:
		_animate_skeleton(delta * 4.0, walk_w)


func _animate_skeleton(delta: float, walk_w: float) -> void:
	if _skeleton == null or _bones.is_empty():
		return
	var stride: float = sin(_walk_time) * walk_w
	var leg_swing: float = deg_to_rad(30.0) * stride
	_set_bone_rot("Left_UpperLeg", Basis(_skel_right, leg_swing), 16.0 * delta)
	_set_bone_rot("Left_LowerLeg", Basis(_skel_right, -deg_to_rad(42.0) * maxf(0.0, -cos(_walk_time)) * walk_w), 18.0 * delta)
	_set_bone_rot("Right_UpperLeg", Basis(_skel_right, -leg_swing), 16.0 * delta)
	_set_bone_rot("Right_LowerLeg", Basis(_skel_right, -deg_to_rad(42.0) * maxf(0.0, cos(_walk_time)) * walk_w), 18.0 * delta)

	var breath: float = sin(_idle_time * 2.3) * deg_to_rad(2.5)
	var spine_yaw: float = -stride * deg_to_rad(8.0)
	var spine_pitch: float = breath + deg_to_rad(5.0) * walk_w
	var r_pitch: float = leg_swing * 0.8 + deg_to_rad(12.0)
	var r_elbow: float = deg_to_rad(26.0)
	var l_pitch: float = -leg_swing * 0.8 + deg_to_rad(12.0)
	var blend: float = 12.0

	if _throw_anim_timer > 0.0:
		var p: float = 1.0 - (_throw_anim_timer / 0.34)
		spine_yaw = lerpf(-deg_to_rad(24.0), deg_to_rad(22.0), p)
		r_pitch = lerpf(deg_to_rad(150.0), deg_to_rad(15.0), p)
		r_elbow = lerpf(deg_to_rad(78.0), deg_to_rad(12.0), p)
		blend = 26.0

	_set_bone_rot("Spine", Basis(_skel_up, spine_yaw * 0.45) * Basis(_skel_right, spine_pitch * 0.45), blend * delta)
	_set_bone_rot("Chest", Basis(_skel_up, spine_yaw * 0.55) * Basis(_skel_right, spine_pitch * 0.55), blend * delta)
	_set_bone_rot("Head", Basis(_skel_up, -spine_yaw * 0.65), 14.0 * delta)
	_set_bone_rot("Right_UpperArm", Basis(_skel_right, r_pitch) * Basis(_skel_fwd, _arm_relax_r), blend * delta)
	_set_bone_rot("Right_LowerArm", Basis(_r_elbow_axis, r_elbow), blend * delta)
	_set_bone_rot("Left_UpperArm", Basis(_skel_right, l_pitch) * Basis(_skel_fwd, -_arm_relax_l), blend * delta)
	_set_bone_rot("Left_LowerArm", Basis(_l_elbow_axis, deg_to_rad(26.0)), blend * delta)


func _set_bone_rot(bone_name: String, skel_delta: Basis, weight: float) -> void:
	if not _bones.has(bone_name):
		return
	var idx: int = _bones[bone_name]
	var parent_idx: int = _skeleton.get_bone_parent(idx)
	var rest_b: Basis = _skeleton.get_bone_rest(idx).basis
	var p_global: Basis = _skeleton.get_bone_global_rest(parent_idx).basis if parent_idx != -1 else Basis.IDENTITY
	var target_b: Basis = p_global.inverse() * skel_delta * p_global * rest_b
	var q: Quaternion = target_b.orthonormalized().get_rotation_quaternion()
	var cur: Quaternion = _bone_current_rot.get(idx, rest_b.get_rotation_quaternion())
	var next_q: Quaternion = cur.slerp(q, clampf(weight, 0.0, 1.0))
	_bone_current_rot[idx] = next_q
	_skeleton.set_bone_pose_rotation(idx, next_q)


func _apply_overlay(mat: Material) -> void:
	for m in _mesh_nodes:
		if is_instance_valid(m):
			m.material_overlay = mat
