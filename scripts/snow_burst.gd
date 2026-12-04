extends MultiMeshInstance3D

var _velocities: PackedVector3Array = PackedVector3Array()
var _positions: PackedVector3Array = PackedVector3Array()
var _scales: PackedFloat32Array = PackedFloat32Array()
var _age: float = 0.0
var _duration: float = 0.36


func start_burst(mesh_res: Mesh, mat: Material, normal: Vector3, count: int, big: bool) -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_res
	mm.instance_count = count
	multimesh = mm
	material_override = mat

	_duration = 0.44 if big else 0.34
	_positions.resize(count)
	_velocities.resize(count)
	_scales.resize(count)

	for i in range(count):
		_positions[i] = Vector3.ZERO
		var rand_dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.15, 1.25), randf_range(-1.0, 1.0)).normalized()
		var fly_dir: Vector3 = (rand_dir + normal * 0.65).normalized()
		var spd: float = randf_range(2.8, 6.2) if big else randf_range(1.4, 3.6)
		_velocities[i] = fly_dir * spd
		_scales[i] = randf_range(0.75, 1.75) if big else randf_range(0.55, 1.2)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * _scales[i]), Vector3.ZERO))


func _process(delta: float) -> void:
	_age += delta
	var t: float = _age / _duration
	if t >= 1.0:
		queue_free()
		return
	var shrink: float = maxf(0.02, 1.0 - t * t)
	for i in range(_positions.size()):
		_velocities[i].y -= 6.5 * delta
		_positions[i] += _velocities[i] * delta
		var s: float = _scales[i] * shrink
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), _positions[i]))
