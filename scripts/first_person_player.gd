extends CharacterBody3D

signal hp_changed(current_hp: float, max_hp: float)
signal player_died()
signal player_died_from(attacker_id: String)
signal snowball_thrown()
signal hit_confirmed(killed: bool, headshot: bool)
signal pvp_snowball_fired(origin: Vector3, vel: Vector3, dmg: float, radius: float, freeze_dur: float, splash_r: float)
signal pvp_hit_landed(victim_id: String, dmg: float, headshot: bool, freeze_dur: float, knock_dir: Vector3)
signal charge_changed(ratio: float)
signal damage_taken(amount: float)
signal mouse_capture_changed(captured: bool)
signal special_cooldown_updated(remaining: float, total: float)
signal buff_status_changed(text: String)

const SNOWBALL_SCRIPT := preload("res://scripts/snowball.gd")

@export_group("Movement")
@export var walk_speed: float = 5.8
@export var sprint_speed: float = 9.5
@export var crouch_speed: float = 3.0
@export var jump_velocity: float = 6.5
@export var gravity: float = 18.0
@export var ground_accel: float = 12.0
@export var ground_decel: float = 14.0
@export var air_accel: float = 3.8

@export_group("Camera & Feel")
@export var mouse_sensitivity: float = 0.0022
@export var touch_sensitivity: float = 0.0036
@export var standing_eye_height: float = 1.55
@export var crouching_eye_height: float = 0.92
@export var base_fov: float = 75.0
@export var sprint_fov: float = 82.0
@export var bob_frequency: float = 2.4
@export var bob_amplitude: float = 0.042

@export_group("Snowball Combat")
@export var max_hp: float = 100.0
@export var min_throw_speed: float = 25.5
@export var max_throw_speed: float = 41.5
@export var min_throw_damage: float = 20.0
@export var max_throw_damage: float = 42.0
@export var max_charge_time: float = 0.62
@export var throw_cooldown: float = 0.28
@export var special_cooldown: float = 6.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var hp: float = 100.0
var combat_enabled: bool = true
var touch_mode: bool = false

# Touch inputs injected from TouchControls
var touch_move_vec: Vector2 = Vector2.ZERO
var touch_sprint: bool = false
var touch_crouch: bool = false
var _touch_throw_held: bool = false
var _touch_jump_queued: bool = false

# Upgradeable stats (Roguelite Round Cards)
var multishot_level: int = 0
var frost_level: int = 0
var splash_level: int = 0
var damage_mult: float = 1.0
var charge_speed_mult: float = 1.0
var speed_mult: float = 1.0
var special_cd_mult: float = 1.0

# Temporary Gift Buffs
var rapid_buff_timer: float = 0.0
var frost_buff_timer: float = 0.0
var freeze_slow_timer: float = 0.0
var last_attacker_id: String = ""

var _pitch: float = 0.0
var _bob_time: float = 0.0
var _step_accum: float = 0.0
var _spawn_position: Vector3 = Vector3.ZERO
var _is_crouching: bool = false

var _is_charging: bool = false
var _charge_time: float = 0.0
var _cooldown_timer: float = 0.0
var _special_timer: float = 0.0
var _damage_punch: float = 0.0
var _throw_anim_timer: float = 0.0

var _viewmodel_root: Node3D
var _viewmodel_ball: MeshInstance3D
var _viewmodel_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("player")
	_spawn_position = global_position
	hp = max_hp
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.35
	floor_stop_on_slope = true
	if camera:
		camera.fov = base_fov
		camera.current = true
		_build_viewmodel()
	hp_changed.emit(hp, max_hp)


func set_touch_mode(enabled: bool) -> void:
	touch_mode = enabled
	_cancel_charge()
	_touch_throw_held = false
	touch_move_vec = Vector2.ZERO
	touch_sprint = false
	if touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		mouse_capture_changed.emit(false)
	elif combat_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mouse_capture_changed.emit(true)


func apply_touch_look(delta_px: Vector2) -> void:
	if not combat_enabled:
		return
	var assist_slow: float = 0.62 if _has_enemy_near_crosshair(0.11) else 1.0
	var sens: float = touch_sensitivity * assist_slow
	rotate_y(-delta_px.x * sens)
	_pitch = clamp(_pitch - delta_px.y * sens, deg_to_rad(-85.0), deg_to_rad(85.0))
	head.rotation.x = _pitch


func set_touch_throw_held(held: bool) -> void:
	if not combat_enabled:
		_touch_throw_held = false
		return
	if held and not _touch_throw_held:
		_touch_throw_held = true
		if _cooldown_timer <= 0.0:
			_is_charging = true
			_charge_time = 0.0
	elif not held and _touch_throw_held:
		_touch_throw_held = false
		if _is_charging:
			_release_snowball()


func trigger_touch_jump() -> void:
	if combat_enabled:
		_touch_jump_queued = true


func trigger_special() -> void:
	if not combat_enabled or _special_timer > 0.0:
		return
	var eff_cd: float = special_cooldown * special_cd_mult
	_special_timer = eff_cd
	special_cooldown_updated.emit(_special_timer, eff_cd)
	_throw_anim_timer = 0.28

	var aim_dir: Vector3 = _compute_aim_direction(0.03)
	var origin: Vector3 = _get_throw_origin()

	# Fire explosive Ice Freeze Bomb!
	var bomb: Node3D = SNOWBALL_SCRIPT.new()
	bomb.name = "PlayerSnowball"
	get_tree().current_scene.add_child(bomb)
	var s_dmg: float = 34.0 * damage_mult
	var s_fz: float = 3.4 + float(frost_level) * 0.8
	var s_sp: float = 4.4 + float(splash_level) * 0.9
	bomb.setup(origin, aim_dir * 34.0, s_dmg, true, self, 0.24, s_fz, s_sp)
	pvp_snowball_fired.emit(origin, aim_dir * 34.0, s_dmg, 0.24, s_fz, s_sp)
	SnowSfx.play_2d(self, "special", -4.5, 1.0)
	snowball_thrown.emit()


func _build_viewmodel() -> void:
	_viewmodel_root = Node3D.new()
	_viewmodel_root.name = "SnowballViewmodel"
	_viewmodel_root.position = Vector3(0.32, -0.25, -0.50)
	camera.add_child(_viewmodel_root)

	_viewmodel_ball = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.095
	sphere.height = 0.19
	sphere.radial_segments = 14
	sphere.rings = 10
	_viewmodel_ball.mesh = sphere

	_viewmodel_mat = StandardMaterial3D.new()
	_viewmodel_mat.albedo_color = Color(0.95, 0.98, 1.0, 1.0)
	_viewmodel_mat.roughness = 0.78
	_viewmodel_mat.emission_enabled = true
	_viewmodel_mat.emission = Color(0.75, 0.9, 1.0, 1.0)
	_viewmodel_mat.emission_energy_multiplier = 0.12
	_viewmodel_ball.material_override = _viewmodel_mat
	_viewmodel_root.add_child(_viewmodel_ball)


func _unhandled_input(event: InputEvent) -> void:
	if not combat_enabled or touch_mode:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		_pitch = clamp(_pitch - event.relative.y * mouse_sensitivity, deg_to_rad(-85.0), deg_to_rad(85.0))
		head.rotation.x = _pitch
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				_cancel_charge()
				mouse_capture_changed.emit(false)
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				mouse_capture_changed.emit(true)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
					mouse_capture_changed.emit(true)
				elif _cooldown_timer <= 0.0:
					_is_charging = true
					_charge_time = 0.0
			else:
				if _is_charging and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					_release_snowball()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				trigger_special()


func _physics_process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
	if _throw_anim_timer > 0.0:
		_throw_anim_timer = maxf(0.0, _throw_anim_timer - delta)
	if _damage_punch > 0.0:
		_damage_punch = maxf(0.0, _damage_punch - delta * 6.0)
	if _special_timer > 0.0:
		var eff_cd: float = special_cooldown * special_cd_mult
		_special_timer = maxf(0.0, _special_timer - delta)
		special_cooldown_updated.emit(_special_timer, eff_cd)

	# Buff timers
	var had_buff: bool = (rapid_buff_timer > 0.0 or frost_buff_timer > 0.0)
	if rapid_buff_timer > 0.0:
		rapid_buff_timer = maxf(0.0, rapid_buff_timer - delta)
	if frost_buff_timer > 0.0:
		frost_buff_timer = maxf(0.0, frost_buff_timer - delta)
	if freeze_slow_timer > 0.0:
		freeze_slow_timer = maxf(0.0, freeze_slow_timer - delta)
	if had_buff:
		_emit_buff_text()

	if global_position.y < -15.0:
		global_position = _spawn_position
		velocity = Vector3.ZERO

	if not combat_enabled:
		velocity.x = lerpf(velocity.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		return

	# Throw charge (PC or Touch)
	var throw_pressed: bool = _touch_throw_held or ((not touch_mode) and Input.is_action_pressed("throw") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	if throw_pressed:
		if not _is_charging and _cooldown_timer <= 0.0:
			_is_charging = true
			_charge_time = 0.0
	elif _is_charging:
		_release_snowball()

	# Rapid-fire gift auto-throws when holding button!
	if _is_charging and rapid_buff_timer > 0.0 and _cooldown_timer <= 0.0 and _charge_time >= 0.09:
		_release_snowball()
	elif _is_charging:
		var eff_max_charge: float = max_charge_time / charge_speed_mult
		_charge_time = minf(_charge_time + delta, eff_max_charge)
		charge_changed.emit(clampf(_charge_time / eff_max_charge, 0.0, 1.0))

	# Gentle magnetic aim-assist in touch mode while aiming at nearby Santa
	if touch_mode:
		_apply_gentle_aim_assist(delta)

	if not is_on_floor():
		velocity.y -= gravity * delta

	_is_crouching = Input.is_action_pressed("crouch") or touch_crouch
	var want_jump: bool = Input.is_action_just_pressed("jump") or _touch_jump_queued
	_touch_jump_queued = false
	if want_jump and is_on_floor() and not _is_crouching:
		velocity.y = jump_velocity

	# Combine keyboard + touch joystick input
	var kb_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var input_dir: Vector2 = kb_dir if kb_dir.length_squared() > 0.01 else touch_move_vec
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()

	var wish_dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y))
	if wish_dir.length() > 1.0:
		wish_dir = wish_dir.normalized()

	var is_sprinting: bool = (Input.is_action_pressed("sprint") or touch_sprint) and not _is_crouching and not _is_charging and input_dir.y < -0.15
	var freeze_factor: float = 0.52 if freeze_slow_timer > 0.0 else 1.0
	var target_speed: float = walk_speed * speed_mult * freeze_factor
	if _is_crouching:
		target_speed = crouch_speed * speed_mult * freeze_factor
	elif is_sprinting:
		target_speed = sprint_speed * speed_mult * freeze_factor

	var target_vel: Vector3 = wish_dir * target_speed
	var accel: float
	if is_on_floor():
		accel = ground_accel if wish_dir.length_squared() > 0.001 else ground_decel
	else:
		accel = air_accel

	velocity.x = lerpf(velocity.x, target_vel.x, clampf(accel * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, target_vel.z, clampf(accel * delta, 0.0, 1.0))

	move_and_slide()

	# Smooth crouch eye & capsule height
	var target_eye: float = crouching_eye_height if _is_crouching else standing_eye_height
	head.position.y = lerpf(head.position.y, target_eye, clampf(10.0 * delta, 0.0, 1.0))

	var capsule := collision_shape.shape as CapsuleShape3D
	if capsule:
		var target_h: float = 1.15 if _is_crouching else 1.75
		capsule.height = lerpf(capsule.height, target_h, clampf(10.0 * delta, 0.0, 1.0))
		collision_shape.position.y = capsule.height * 0.5

	# Head-bob & snow footsteps
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.4:
		_bob_time += delta * horiz_speed
		_step_accum += delta * horiz_speed
		if _step_accum >= 2.65:
			_step_accum = 0.0
			SnowSfx.play_2d(self, "footstep", -17.0, randf_range(0.88, 1.18))
		var bob_offset := Vector3(
			cos(_bob_time * bob_frequency * 0.5) * bob_amplitude * 0.5,
			sin(_bob_time * bob_frequency) * bob_amplitude,
			0.0
		)
		camera.position = camera.position.lerp(bob_offset, clampf(12.0 * delta, 0.0, 1.0))
	else:
		camera.position = camera.position.lerp(Vector3.ZERO, clampf(10.0 * delta, 0.0, 1.0))

	camera.rotation.z = lerpf(camera.rotation.z, _damage_punch * 0.06, clampf(16.0 * delta, 0.0, 1.0))

	var desired_fov: float = sprint_fov if (is_sprinting and horiz_speed > walk_speed * speed_mult + 0.5) else base_fov
	camera.fov = lerpf(camera.fov, desired_fov, clampf(8.0 * delta, 0.0, 1.0))

	_update_viewmodel(delta)


func _has_enemy_near_crosshair(max_angle_rad: float) -> bool:
	return _find_best_aim_assist_target(max_angle_rad) != null


func _find_best_aim_assist_target(max_angle_rad: float) -> Node3D:
	if camera == null:
		return null
	var cam_pos: Vector3 = camera.global_position
	var cam_fwd: Vector3 = -camera.global_basis.z
	var best: Node3D = null
	var best_ang: float = max_angle_rad
	var candidates: Array[Node] = []
	candidates.append_array(get_tree().get_nodes_in_group("enemies"))
	candidates.append_array(get_tree().get_nodes_in_group("remote_players"))
	for node in candidates:
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		if node.is_in_group("remote_players") and not node.get("is_alive"):
			continue
		var n3 := node as Node3D
		var target_pos: Vector3 = n3.global_position + Vector3(0.0, 1.1 * n3.scale.y, 0.0)
		var to_t: Vector3 = target_pos - cam_pos
		var d: float = to_t.length()
		if d > 35.0 or d < 1.5:
			continue
		var ang: float = cam_fwd.angle_to(to_t / d)
		if ang < best_ang:
			best_ang = ang
			best = n3
	return best


func _apply_gentle_aim_assist(delta: float) -> void:
	if not _is_charging:
		return
	var target: Node3D = _find_best_aim_assist_target(deg_to_rad(9.5))
	if target == null:
		return
	var aim_pos: Vector3 = target.global_position + Vector3(0.0, 1.15 * target.scale.y, 0.0)
	var to_t: Vector3 = aim_pos - camera.global_position
	var desired_yaw: float = atan2(-to_t.x, -to_t.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(3.8 * delta, 0.0, 1.0))
	var flat_d: float = maxf(Vector2(to_t.x, to_t.z).length(), 0.1)
	var desired_pitch: float = clampf(atan2(to_t.y, flat_d), deg_to_rad(-80.0), deg_to_rad(80.0))
	_pitch = lerpf(_pitch, desired_pitch, clampf(3.2 * delta, 0.0, 1.0))
	head.rotation.x = _pitch


func _update_viewmodel(delta: float) -> void:
	if _viewmodel_root == null or _viewmodel_ball == null:
		return
	if _viewmodel_mat:
		var is_icy: bool = (frost_level > 0 or frost_buff_timer > 0.0)
		_viewmodel_mat.albedo_color = Color(0.72, 0.94, 1.0, 1.0) if is_icy else Color(0.95, 0.98, 1.0, 1.0)
		_viewmodel_mat.emission = Color(0.35, 0.85, 1.0, 1.0) if is_icy else Color(0.75, 0.9, 1.0, 1.0)
		_viewmodel_mat.emission_energy_multiplier = 0.65 if is_icy else 0.12

	if _throw_anim_timer > 0.09:
		_viewmodel_ball.visible = false
		return
	_viewmodel_ball.visible = true

	var base_pos := Vector3(0.32, -0.25, -0.50)
	if _is_charging:
		var eff_max_charge: float = max_charge_time / charge_speed_mult
		var ratio: float = clampf(_charge_time / eff_max_charge, 0.0, 1.0)
		var jitter := Vector3(randf_range(-0.008, 0.008), randf_range(-0.008, 0.008), 0.0) * ratio
		var charged_pos := Vector3(0.38, -0.18, -0.34) + jitter
		_viewmodel_root.position = _viewmodel_root.position.lerp(charged_pos, clampf(14.0 * delta, 0.0, 1.0))
		_viewmodel_ball.scale = Vector3.ONE * lerpf(1.0, 1.32, ratio)
	elif _throw_anim_timer > 0.0:
		_viewmodel_root.position = _viewmodel_root.position.lerp(base_pos + Vector3(0.0, -0.18, 0.0), clampf(18.0 * delta, 0.0, 1.0))
		_viewmodel_ball.scale = Vector3.ONE * 0.75
	else:
		_viewmodel_root.position = _viewmodel_root.position.lerp(base_pos, clampf(12.0 * delta, 0.0, 1.0))
		_viewmodel_ball.scale = _viewmodel_ball.scale.lerp(Vector3.ONE, clampf(12.0 * delta, 0.0, 1.0))


func _get_throw_origin() -> Vector3:
	var cam_pos: Vector3 = camera.global_position
	var cam_forward: Vector3 = -camera.global_basis.z
	return cam_pos + camera.global_basis.x * 0.24 - camera.global_basis.y * 0.14 + cam_forward * 0.55


func _compute_aim_direction(pitch_lift: float) -> Vector3:
	var cam_pos: Vector3 = camera.global_position
	var cam_forward: Vector3 = -camera.global_basis.z
	var aim_point: Vector3 = cam_pos + cam_forward * 45.0

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(cam_pos, aim_point)
	query.exclude = [get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		var hit_p: Vector3 = hit.get("position", aim_point)
		if cam_pos.distance_to(hit_p) > 2.2:
			aim_point = hit_p

	# Subtle projectile magnetism toward nearby Santa on tablet touch mode
	if touch_mode:
		var assist_t: Node3D = _find_best_aim_assist_target(deg_to_rad(5.5))
		if assist_t != null:
			aim_point = assist_t.global_position + Vector3(0.0, 1.15 * assist_t.scale.y, 0.0)

	var spawn_pos: Vector3 = _get_throw_origin()
	var dir: Vector3 = (aim_point - spawn_pos).normalized()
	return (dir + Vector3.UP * pitch_lift).normalized()


func _release_snowball() -> void:
	var eff_max_charge: float = max_charge_time / charge_speed_mult
	var ratio: float = clampf(_charge_time / eff_max_charge, 0.0, 1.0)
	_is_charging = false
	_charge_time = 0.0
	charge_changed.emit(0.0)

	var eff_cd: float = throw_cooldown / charge_speed_mult
	if rapid_buff_timer > 0.0:
		eff_cd *= 0.45
	_cooldown_timer = eff_cd
	_throw_anim_timer = minf(0.20, eff_cd * 0.85)

	var pitch_lift: float = lerpf(0.052, 0.024, ratio)
	var base_dir: Vector3 = _compute_aim_direction(pitch_lift)
	var spawn_pos: Vector3 = _get_throw_origin()

	var speed: float = lerpf(min_throw_speed, max_throw_speed, ratio)
	var dmg: float = lerpf(min_throw_damage, max_throw_damage, ratio) * damage_mult
	var ball_radius: float = lerpf(0.13, 0.19, ratio)
	var freeze_dur: float = float(frost_level) * 1.45 + (2.2 if frost_buff_timer > 0.0 else 0.0)
	var splash_r: float = (2.6 + float(splash_level - 1) * 1.1) if (splash_level > 0 and ratio >= 0.55) else 0.0

	var shot_count: int = 1 + multishot_level
	var spread_step: float = 0.052
	for i in range(shot_count):
		var offset_idx: float = float(i) - float(shot_count - 1) * 0.5
		var shot_dir: Vector3 = base_dir.rotated(Vector3.UP, offset_idx * spread_step)
		var ball: Node3D = SNOWBALL_SCRIPT.new()
		ball.name = "PlayerSnowball"
		get_tree().current_scene.add_child(ball)
		var shot_vel: Vector3 = shot_dir * speed
		ball.setup(spawn_pos, shot_vel, dmg, true, self, ball_radius, freeze_dur, splash_r)
		pvp_snowball_fired.emit(spawn_pos, shot_vel, dmg, ball_radius, freeze_dur, splash_r)

	SnowSfx.play_2d(self, "throw", -7.5, lerpf(1.06, 0.88, ratio))
	snowball_thrown.emit()


func _cancel_charge() -> void:
	_is_charging = false
	_charge_time = 0.0
	charge_changed.emit(0.0)


func on_hit_confirmed(killed: bool, headshot: bool = false) -> void:
	hit_confirmed.emit(killed, headshot)


func on_pvp_hit_confirmed(victim_id: String, dmg: float, headshot: bool, freeze_dur: float, knock_dir: Vector3) -> void:
	hit_confirmed.emit(false, headshot)
	pvp_hit_landed.emit(victim_id, dmg, headshot, freeze_dur, knock_dir)


func respawn_at(pos: Vector3, look_target: Vector3 = Vector3.ZERO) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	var flat_to := Vector3(look_target.x - pos.x, 0.0, look_target.z - pos.z)
	if flat_to.length_squared() > 0.01:
		rotation.y = atan2(-flat_to.x, -flat_to.z)
	else:
		rotation.y = 0.0
	_pitch = 0.0
	head.rotation = Vector3.ZERO
	hp = max_hp
	freeze_slow_timer = 0.0
	last_attacker_id = ""
	combat_enabled = true
	_cancel_charge()
	hp_changed.emit(hp, max_hp)


func get_aim_target_position() -> Vector3:
	var h: float = 0.65 if _is_crouching else 1.25
	return global_position + Vector3(0.0, h, 0.0)


func take_damage(amount: float, knock_dir: Vector3, attacker_id: String = "", freeze_dur: float = 0.0) -> void:
	if not combat_enabled or hp <= 0.0:
		return
	if not attacker_id.is_empty():
		last_attacker_id = attacker_id
	if freeze_dur > 0.0:
		freeze_slow_timer = maxf(freeze_slow_timer, minf(freeze_dur, 2.2))
	hp = maxf(0.0, hp - amount)
	_damage_punch = 1.0 if randf() < 0.5 else -1.0
	velocity.x += knock_dir.x * 2.4
	velocity.z += knock_dir.z * 2.4
	hp_changed.emit(hp, max_hp)
	damage_taken.emit(amount)

	if hp <= 0.0:
		combat_enabled = false
		_cancel_charge()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		mouse_capture_changed.emit(false)
		player_died.emit()
		player_died_from.emit(last_attacker_id)


func heal_amount(amount: float) -> void:
	hp = minf(max_hp, hp + amount)
	hp_changed.emit(hp, max_hp)


func heal_full() -> void:
	hp = max_hp
	hp_changed.emit(hp, max_hp)


func apply_gift_buff(kind: String) -> void:
	match kind:
		"heal":
			heal_amount(38.0)
		"rapid":
			rapid_buff_timer = 8.0
		"frost":
			frost_buff_timer = 10.0
	_emit_buff_text()


func _emit_buff_text() -> void:
	var parts: PackedStringArray = []
	if rapid_buff_timer > 0.0:
		parts.append("연사 강화 %.0fs" % ceilf(rapid_buff_timer))
	if frost_buff_timer > 0.0:
		parts.append("빙결 버프 %.0fs" % ceilf(frost_buff_timer))
	buff_status_changed.emit("  |  ".join(parts))


func apply_upgrade(upgrade_id: String) -> void:
	match upgrade_id:
		"frost":
			frost_level += 1
		"multishot":
			multishot_level = mini(multishot_level + 1, 2)
		"splash":
			splash_level += 1
		"rapid":
			charge_speed_mult += 0.28
		"power":
			damage_mult += 0.28
		"vitality":
			max_hp += 30.0
			hp = minf(max_hp, hp + 50.0)
			hp_changed.emit(hp, max_hp)
		"agility":
			speed_mult += 0.16
			special_cd_mult *= 0.82


func reset_for_new_game() -> void:
	global_position = _spawn_position
	rotation = Vector3.ZERO
	_pitch = 0.0
	head.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	max_hp = 100.0
	hp = max_hp
	multishot_level = 0
	frost_level = 0
	splash_level = 0
	damage_mult = 1.0
	charge_speed_mult = 1.0
	speed_mult = 1.0
	special_cd_mult = 1.0
	rapid_buff_timer = 0.0
	frost_buff_timer = 0.0
	_special_timer = 0.0
	special_cooldown_updated.emit(0.0, special_cooldown)
	_emit_buff_text()
	combat_enabled = true
	_cancel_charge()
	_touch_throw_held = false
	touch_crouch = false
	if touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		mouse_capture_changed.emit(false)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		mouse_capture_changed.emit(true)
	hp_changed.emit(hp, max_hp)
