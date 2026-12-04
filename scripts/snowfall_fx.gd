extends MultiMeshInstance3D

@export var flake_count: int = 200
@export var area_size: Vector3 = Vector3(36.0, 15.0, 36.0)
@export var fall_speed: float = 2.6
@export var wind_velocity: Vector3 = Vector3(0.9, 0.0, 0.5)

var target: Node3D = null
var _offsets: PackedVector3Array = PackedVector3Array()
var _speeds: PackedFloat32Array = PackedFloat32Array()
var _phases: PackedFloat32Array = PackedFloat32Array()
var _time: float = 0.0


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.96, 0.99, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = mat

	var is_mobile_perf: bool = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	var active_count: int = mini(flake_count, 100) if is_mobile_perf else flake_count
	flake_count = active_count

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = flake_count
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_offsets.resize(flake_count)
	_speeds.resize(flake_count)
	_phases.resize(flake_count)
	for i in range(flake_count):
		_offsets[i] = Vector3(
			randf_range(-area_size.x * 0.5, area_size.x * 0.5),
			randf_range(0.0, area_size.y),
			randf_range(-area_size.z * 0.5, area_size.z * 0.5)
		)
		_speeds[i] = randf_range(0.7, 1.45)
		_phases[i] = randf_range(0.0, TAU)


func set_intensity(level: float) -> void:
	fall_speed = lerpf(2.3, 5.2, clampf(level, 0.0, 1.0))
	wind_velocity = Vector3(lerpf(0.7, 3.6, level), 0.0, lerpf(0.4, 1.8, level))


func _process(delta: float) -> void:
	if multimesh == null:
		return
	_time += delta
	var center: Vector3 = target.global_position if is_instance_valid(target) else Vector3.ZERO
	var half_x: float = area_size.x * 0.5
	var half_z: float = area_size.z * 0.5

	for i in range(flake_count):
		var o: Vector3 = _offsets[i]
		var spd: float = _speeds[i]
		o.y -= fall_speed * spd * delta
		o.x += (wind_velocity.x + sin(_time * 1.4 + _phases[i]) * 0.45) * delta
		o.z += (wind_velocity.z + cos(_time * 1.1 + _phases[i]) * 0.45) * delta

		if o.y < -1.0:
			o.y += area_size.y
		if o.x > half_x:
			o.x -= area_size.x
		elif o.x < -half_x:
			o.x += area_size.x
		if o.z > half_z:
			o.z -= area_size.z
		elif o.z < -half_z:
			o.z += area_size.z

		_offsets[i] = o
		var pos: Vector3 = Vector3(center.x + o.x, maxf(0.2, center.y - 1.5) + o.y, center.z + o.z)
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
