extends Node3D

signal collected(kind: String)

var kind: String = "heal"  # "heal", "rapid", "frost"
var player: Node3D = null
var _age: float = 0.0
var _base_y: float = 0.0
var _pivot: Node3D


func setup(pos: Vector3, gift_kind: String, target_player: Node3D) -> void:
	global_position = pos
	_base_y = pos.y
	kind = gift_kind
	player = target_player
	_build_visual()


func _ready() -> void:
	if _pivot == null:
		_base_y = global_position.y
		_build_visual()


func _build_visual() -> void:
	if _pivot != null:
		return
	_pivot = Node3D.new()
	add_child(_pivot)

	var box_col: Color
	var ribbon_col: Color
	match kind:
		"rapid":
			box_col = Color(1.0, 0.78, 0.16, 1.0)
			ribbon_col = Color(0.95, 0.25, 0.2, 1.0)
		"frost":
			box_col = Color(0.28, 0.85, 1.0, 1.0)
			ribbon_col = Color(0.95, 0.99, 1.0, 1.0)
		_:
			box_col = Color(0.92, 0.2, 0.26, 1.0)
			ribbon_col = Color(0.98, 0.92, 0.4, 1.0)

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.62, 0.62, 0.62)
	body.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = box_col
	mat.emission_enabled = true
	mat.emission = box_col
	mat.emission_energy_multiplier = 0.42
	mat.roughness = 0.4
	body.material_override = mat
	_pivot.add_child(body)

	var rib_mat := StandardMaterial3D.new()
	rib_mat.albedo_color = ribbon_col
	rib_mat.emission_enabled = true
	rib_mat.emission = ribbon_col
	rib_mat.emission_energy_multiplier = 0.55

	var rib1 := MeshInstance3D.new()
	var rm1 := BoxMesh.new()
	rm1.size = Vector3(0.66, 0.66, 0.14)
	rib1.mesh = rm1
	rib1.material_override = rib_mat
	_pivot.add_child(rib1)

	var rib2 := MeshInstance3D.new()
	var rm2 := BoxMesh.new()
	rm2.size = Vector3(0.14, 0.66, 0.66)
	rib2.mesh = rm2
	rib2.material_override = rib_mat
	_pivot.add_child(rib2)


func _process(delta: float) -> void:
	_age += delta
	if _age > 24.0:
		queue_free()
		return
	if _pivot:
		_pivot.rotation.y += delta * 2.1
		_pivot.position.y = 0.45 + sin(_age * 3.4) * 0.14

	if is_instance_valid(player):
		var dist: float = global_position.distance_to(player.global_position)
		if dist <= 2.15:
			SnowSfx.play_2d(self, "pickup", -4.5)
			collected.emit(kind)
			queue_free()
