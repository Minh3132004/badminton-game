class_name TouchJoystick
extends Control

# Responsive Mobile Virtual Joystick supporting:
# - Floating Mode (default): Touch ANYWHERE in the left-lower zone to spawn joystick center under thumb,
#   with dynamic Origin-Follow so rapid left<->right badminton direction cuts have 0ms extra drag travel!
# - Fixed Mode: Pinned anchor with generous hit radius.
# - 12% deadzone, smooth sensitivity curve, live directional arc feedback, and dynamic scale/opacity.

const DEADZONE: float = 0.09
const BASE_RADIUS: float = 68.0
const BASE_KNOB_RADIUS: float = 26.0

var value: Vector2 = Vector2.ZERO
var is_pressed: bool = false
var floating_mode: bool = true
var control_scale: float = 1.0
var control_opacity: float = 0.85
var rest_offset_from_bottom_left: Vector2 = Vector2(120.0, -120.0)

var _touch_id: int = -1
var _max_r: float = BASE_RADIUS
var _base_center: Vector2 = Vector2(120.0, 200.0)
var _used_touch: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_sync_rest_center)
	_sync_rest_center()


func configure_style(is_floating: bool, p_scale: float, p_opacity: float, rest_from_bl: Vector2 = Vector2(120.0, -120.0)) -> void:
	floating_mode = is_floating
	control_scale = clampf(p_scale, 0.65, 1.75)
	control_opacity = clampf(p_opacity, 0.25, 1.0)
	rest_offset_from_bottom_left = rest_from_bl
	_max_r = BASE_RADIUS * control_scale
	if not is_pressed:
		_sync_rest_center()
	queue_redraw()


func _get_rest_center() -> Vector2:
	if floating_mode:
		var rx := clampf(rest_offset_from_bottom_left.x, _max_r + 18.0, maxf(_max_r + 18.0, size.x - _max_r - 18.0))
		var ry := clampf(size.y + rest_offset_from_bottom_left.y, _max_r + 18.0, maxf(_max_r + 18.0, size.y - _max_r - 18.0))
		return Vector2(rx, ry)
	return size * 0.5


func _sync_rest_center() -> void:
	if not is_pressed:
		_base_center = _get_rest_center()
		queue_redraw()


func _clamp_center(p: Vector2) -> Vector2:
	var pad := _max_r * 0.72 + 12.0
	var max_x := maxf(pad, size.x - pad)
	var max_y := maxf(pad, size.y - pad)
	return Vector2(clampf(p.x, pad, max_x), clampf(p.y, pad, max_y))


func _input(event: InputEvent) -> void:
	if not is_pressed:
		return
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if not ev.pressed and ev.index == _touch_id:
			_reset()
	elif event is InputEventScreenDrag:
		var dg := event as InputEventScreenDrag
		if dg.index == _touch_id:
			var local_p := get_global_transform_with_canvas().affine_inverse() * dg.position
			_update_knob(local_p)
	elif not _used_touch and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_reset()
	elif not _used_touch and event is InputEventMouseMotion:
		var local_m := get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouseMotion).position
		_update_knob(local_m)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_used_touch = true
		var ev := event as InputEventScreenTouch
		if ev.pressed and _touch_id == -1:
			_touch_id = ev.index
			_begin_press(ev.position)
			accept_event()
		elif not ev.pressed and ev.index == _touch_id:
			_reset()
			accept_event()
	elif event is InputEventScreenDrag:
		var dg := event as InputEventScreenDrag
		if dg.index == _touch_id and is_pressed:
			_update_knob(dg.position)
			accept_event()
	elif not _used_touch and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_press(mb.position)
			else:
				_reset()
			accept_event()
	elif not _used_touch and event is InputEventMouseMotion and is_pressed:
		_update_knob((event as InputEventMouseMotion).position)
		accept_event()


func _begin_press(pos: Vector2) -> void:
	is_pressed = true
	if floating_mode:
		_base_center = _clamp_center(pos)
	else:
		_base_center = size * 0.5
	_update_knob(pos)


func _update_knob(pos: Vector2) -> void:
	var delta := pos - _base_center
	var dist := delta.length()

	# Dynamic Origin-Follow in floating mode: dragging beyond 1.12x radius gently pulls center along,
	# making instant left<->right reversals ultra-snappy!
	if floating_mode and dist > _max_r * 1.12:
		var excess := dist - _max_r * 1.04
		_base_center = _clamp_center(_base_center + (delta / dist) * excess)
		delta = pos - _base_center
		dist = delta.length()

	if dist > _max_r:
		delta = (delta / dist) * _max_r
		dist = _max_r

	var raw_norm := dist / maxf(_max_r, 1.0)
	if raw_norm < DEADZONE:
		value = Vector2.ZERO
	else:
		var mapped := clampf((raw_norm - DEADZONE) / (1.0 - DEADZONE), 0.0, 1.0)
		var curved := pow(mapped, 1.06)
		value = (delta / maxf(dist, 0.001)) * curved
	queue_redraw()


func cancel_touch() -> void:
	if is_pressed or _touch_id != -1 or value != Vector2.ZERO:
		_reset()


func _reset() -> void:
	_touch_id = -1
	is_pressed = false
	value = Vector2.ZERO
	_base_center = _get_rest_center()
	queue_redraw()


func _draw() -> void:
	var c := _base_center
	var idle_mult := 1.0 if is_pressed else (0.34 if floating_mode else 0.72)
	var a := control_opacity * idle_mult

	# Soft Chibi Cloud-Cream Base + Espresso-Indigo Ink Rim
	var ink := Color(0.176, 0.137, 0.271, 0.66 * a)
	draw_circle(c, _max_r + 3.5, ink)
	draw_circle(c, _max_r, Color(0.996, 0.988, 0.968, 0.58 * a))
	draw_arc(c, _max_r, 0.0, TAU, 48, Color(0.28, 0.72, 1.0, (0.85 if is_pressed else 0.52) * a), 2.8, true)

	# Subtle 4-way pastel ticks inside base ring
	var tick_col := Color(0.176, 0.137, 0.271, 0.28 * a)
	var t_in := _max_r * 0.62
	var t_out := _max_r * 0.82
	for dir: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + dir * t_in, c + dir * t_out, tick_col, 2.4, true)

	# Directional glow arc along current steering angle
	if is_pressed and value.length_squared() > 0.02:
		var ang := value.angle()
		draw_arc(c, _max_r - 2.0, ang - 0.52, ang + 0.52, 20, Color(0.98, 0.52, 0.74, 0.94 * control_opacity), 5.0, true)

	# Plump Glossy Sky-Candy Thumb Knob
	var knob_r := BASE_KNOB_RADIUS * control_scale * (1.06 if is_pressed else 0.94)
	var knob := c + value * _max_r
	draw_circle(knob + Vector2(0.0, 2.5), knob_r + 3.0, Color(0.176, 0.137, 0.271, 0.85 * a))
	draw_circle(knob, knob_r + 1.0, Color(1.0, 0.995, 0.985, 0.95 * a))
	draw_circle(knob, knob_r - 1.5, Color(0.32, 0.74, 1.0, (0.96 if is_pressed else 0.82) * a))
	draw_circle(knob + Vector2(-knob_r * 0.26, -knob_r * 0.28), knob_r * 0.30, Color(1.0, 1.0, 1.0, (0.72 if is_pressed else 0.48) * a))
