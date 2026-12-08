extends Control

signal look_dragged(delta: Vector2)
signal throw_state_changed(held: bool)
signal jump_pressed()
signal crouch_toggled(active: bool)
signal special_pressed()

var move_vector: Vector2 = Vector2.ZERO
var sprint_active: bool = false
var crouch_active: bool = false
var special_cooldown_ratio: float = 0.0  # 0 = ready, 1 = full cooldown
var special_cooldown_sec: float = 0.0

var _joy_finger: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_current: Vector2 = Vector2.ZERO
var _joy_radius: float = 78.0

var _look_finger: int = -1
var _throw_finger: int = -1
var _throw_held: bool = false
var _pointer_last_pos: Dictionary = {}  # finger_idx -> Vector2
var _seen_real_touch: bool = false

var _btn_throw_center: Vector2 = Vector2.ZERO
var _btn_throw_radius: float = 64.0
var _btn_special_center: Vector2 = Vector2.ZERO
var _btn_special_radius: float = 44.0
var _btn_jump_center: Vector2 = Vector2.ZERO
var _btn_jump_radius: float = 42.0
var _btn_crouch_center: Vector2 = Vector2.ZERO
var _btn_crouch_radius: float = 40.0

var _font: Font = preload("res://assets/fonts/jua.ttf")


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_layout()


func _update_layout() -> void:
	var s: Vector2 = get_viewport_rect().size
	if s.x <= 1.0 or s.y <= 1.0:
		return
	var scale_f: float = clampf(minf(s.x, s.y) / 648.0, 0.85, 1.45)
	_joy_radius = 74.0 * scale_f
	_btn_throw_radius = 60.0 * scale_f
	_btn_special_radius = 42.0 * scale_f
	_btn_jump_radius = 40.0 * scale_f
	_btn_crouch_radius = 38.0 * scale_f

	var pad_x: float = 104.0 * scale_f
	var pad_y: float = 112.0 * scale_f
	_btn_throw_center = Vector2(s.x - pad_x, s.y - pad_y)
	_btn_jump_center = _btn_throw_center + Vector2(-114.0 * scale_f, 18.0 * scale_f)
	_btn_special_center = _btn_throw_center + Vector2(-92.0 * scale_f, -92.0 * scale_f)
	_btn_crouch_center = _btn_throw_center + Vector2(12.0 * scale_f, -124.0 * scale_f)
	queue_redraw()


func reset_inputs() -> void:
	_joy_finger = -1
	_look_finger = -1
	_throw_finger = -1
	_throw_held = false
	_pointer_last_pos.clear()
	move_vector = Vector2.ZERO
	sprint_active = false
	crouch_active = false
	throw_state_changed.emit(false)
	crouch_toggled.emit(false)
	queue_redraw()


var _last_cd_tenths: int = -1


func set_special_cooldown(remaining: float, total: float) -> void:
	special_cooldown_sec = maxf(0.0, remaining)
	special_cooldown_ratio = clampf(remaining / maxf(total, 0.01), 0.0, 1.0)
	var tenths: int = int(ceilf(special_cooldown_sec * 10.0))
	if tenths != _last_cd_tenths:
		_last_cd_tenths = tenths
		if visible:
			queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if event is InputEventScreenTouch:
		_seen_real_touch = true
		var st := event as InputEventScreenTouch
		_handle_pointer_press(st.index, st.position, st.pressed)
	elif event is InputEventScreenDrag:
		_seen_real_touch = true
		var sd := event as InputEventScreenDrag
		_handle_pointer_drag(sd.index, sd.position)
	elif event is InputEventMouseButton:
		# Desktop mouse preview only — block touch-emulated & mobile-browser synthetic mouse events
		if _seen_real_touch or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
			return
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if _is_over_touch_zone_or_active(mb.position, mb.pressed):
				_handle_pointer_press(99, mb.position, mb.pressed)
	elif event is InputEventMouseMotion:
		if _seen_real_touch or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
			return
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if _joy_finger == 99 or _look_finger == 99 or _throw_finger == 99:
				_handle_pointer_drag(99, mm.position)


func _is_over_touch_zone_or_active(pos: Vector2, pressed: bool) -> bool:
	if not pressed:
		return _joy_finger == 99 or _look_finger == 99 or _throw_finger == 99
	# Ignore top bar area where toggle/HUD buttons live
	if pos.y < 72.0:
		return false
	return true


func _handle_pointer_press(idx: int, pos: Vector2, pressed: bool) -> void:
	var s: Vector2 = get_viewport_rect().size
	if pressed:
		# Ignore top bar area where HUD / touch-toggle button live
		if pos.y < 72.0:
			return
		_pointer_last_pos[idx] = pos
		# Action buttons first
		if pos.distance_to(_btn_throw_center) <= _btn_throw_radius * 1.18:
			if _throw_finger == -1:
				_throw_finger = idx
				_throw_held = true
				throw_state_changed.emit(true)
				queue_redraw()
			return
		if pos.distance_to(_btn_special_center) <= _btn_special_radius * 1.2:
			special_pressed.emit()
			queue_redraw()
			return
		if pos.distance_to(_btn_jump_center) <= _btn_jump_radius * 1.2:
			jump_pressed.emit()
			queue_redraw()
			return
		if pos.distance_to(_btn_crouch_center) <= _btn_crouch_radius * 1.2:
			crouch_active = not crouch_active
			crouch_toggled.emit(crouch_active)
			queue_redraw()
			return

		# Left half = floating joystick
		if pos.x < s.x * 0.46 and _joy_finger == -1:
			_joy_finger = idx
			_joy_origin = pos
			_joy_current = pos
			move_vector = Vector2.ZERO
			sprint_active = false
			queue_redraw()
			return

		# Right half = camera look drag
		if pos.x >= s.x * 0.46 and _look_finger == -1:
			_look_finger = idx
			return
	else:
		_pointer_last_pos.erase(idx)
		if idx == _joy_finger:
			_joy_finger = -1
			move_vector = Vector2.ZERO
			sprint_active = false
			queue_redraw()
		if idx == _throw_finger:
			_throw_finger = -1
			_throw_held = false
			throw_state_changed.emit(false)
			queue_redraw()
		if idx == _look_finger:
			_look_finger = -1


func _handle_pointer_drag(idx: int, pos: Vector2) -> void:
	if not _pointer_last_pos.has(idx):
		_pointer_last_pos[idx] = pos
		return
	var prev_pos: Vector2 = _pointer_last_pos[idx]
	var rel: Vector2 = pos - prev_pos
	_pointer_last_pos[idx] = pos

	if idx == _joy_finger:
		var delta: Vector2 = pos - _joy_origin
		var len_d: float = delta.length()
		if len_d > _joy_radius:
			delta = delta / len_d * _joy_radius
			len_d = _joy_radius
		_joy_current = _joy_origin + delta
		move_vector = delta / _joy_radius
		sprint_active = (len_d >= _joy_radius * 0.85 and move_vector.y < -0.35)
		queue_redraw()
	elif idx == _look_finger or (idx == _throw_finger and _look_finger == -1):
		# Guard against single-frame coordinate spikes on mobile browsers
		if rel.length_squared() > 55.0 * 55.0:
			return
		# Aim while dragging right half OR while holding Throw button!
		look_dragged.emit(rel.limit_length(40.0))


func _draw() -> void:
	var s: Vector2 = get_viewport_rect().size
	var default_joy_pos := Vector2(128.0, s.y - 140.0)
	var base_pos: Vector2 = _joy_origin if _joy_finger != -1 else default_joy_pos
	var knob_pos: Vector2 = _joy_current if _joy_finger != -1 else default_joy_pos

	# Virtual joystick base & knob
	draw_circle(base_pos, _joy_radius, Color(0.06, 0.12, 0.22, 0.34 if _joy_finger == -1 else 0.48))
	draw_arc(base_pos, _joy_radius, 0.0, TAU, 36, Color(0.82, 0.94, 1.0, 0.55), 2.5)
	var knob_col: Color = Color(0.42, 0.88, 1.0, 0.82) if sprint_active else Color(0.95, 0.99, 1.0, 0.72)
	draw_circle(knob_pos, _joy_radius * 0.38, knob_col)

	# Throw button (big)
	var throw_bg: Color = Color(0.32, 0.78, 1.0, 0.72) if _throw_held else Color(0.08, 0.16, 0.28, 0.54)
	draw_circle(_btn_throw_center, _btn_throw_radius, throw_bg)
	draw_arc(_btn_throw_center, _btn_throw_radius, 0.0, TAU, 36, Color(0.92, 0.98, 1.0, 0.88), 3.0)
	_draw_centered_text(_btn_throw_center + Vector2(0, 6), "던지기", 18, Color(1, 1, 1, 0.96))

	# Special freeze bomb button
	var sp_ready: bool = special_cooldown_ratio <= 0.001
	var sp_bg: Color = Color(0.18, 0.62, 0.92, 0.68) if sp_ready else Color(0.08, 0.12, 0.18, 0.58)
	draw_circle(_btn_special_center, _btn_special_radius, sp_bg)
	draw_arc(_btn_special_center, _btn_special_radius, 0.0, TAU, 32, Color(0.55, 0.92, 1.0, 0.9 if sp_ready else 0.38), 2.5)
	if not sp_ready:
		draw_arc(_btn_special_center, _btn_special_radius - 3.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - special_cooldown_ratio), 28, Color(0.45, 0.9, 1.0, 0.95), 4.0)
		_draw_centered_text(_btn_special_center + Vector2(0, 6), "%.1f" % special_cooldown_sec, 16, Color(0.85, 0.95, 1.0, 0.95))
	else:
		_draw_centered_text(_btn_special_center + Vector2(0, 6), "빙결탄", 14, Color(1, 1, 1, 0.98))

	# Jump button
	draw_circle(_btn_jump_center, _btn_jump_radius, Color(0.08, 0.16, 0.28, 0.50))
	draw_arc(_btn_jump_center, _btn_jump_radius, 0.0, TAU, 32, Color(0.88, 0.95, 1.0, 0.72), 2.2)
	_draw_centered_text(_btn_jump_center + Vector2(0, 6), "점프", 14, Color(1, 1, 1, 0.95))

	# Crouch/Cover toggle button
	var cr_bg: Color = Color(0.28, 0.72, 0.95, 0.72) if crouch_active else Color(0.08, 0.16, 0.28, 0.50)
	draw_circle(_btn_crouch_center, _btn_crouch_radius, cr_bg)
	draw_arc(_btn_crouch_center, _btn_crouch_radius, 0.0, TAU, 32, Color(0.88, 0.95, 1.0, 0.72), 2.2)
	_draw_centered_text(_btn_crouch_center + Vector2(0, 6), "엄폐", 14, Color(1, 1, 1, 0.95))


func _draw_centered_text(center: Vector2, text: String, font_size: int, col: Color) -> void:
	if _font == null:
		return
	var sz: Vector2 = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	draw_string(_font, center - Vector2(sz.x * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
