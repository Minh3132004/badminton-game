class_name TouchActionPad
extends Control

# Mobile 2-thumb action button supporting both instant tap (auto smart aim)
# and quick horizontal swipe-aim (drag left/right >= 14px to steer cross-court).

signal shot_triggered(aim_x: float, manual_aim: bool)
signal pad_pressed
signal pad_released

const SWIPE_DEADZONE_PX: float = 14.0
const SWIPE_MAX_PX: float = 46.0

@export var label_text: String = "HIT"
@export var accent_color: Color = Color(0.16, 0.84, 0.98, 1.0)
@export var instant_fire: bool = false
@export var hold_mode: bool = false

var _active_touch_id: int = -1
var _is_down: bool = false
var _start_pos: Vector2 = Vector2.ZERO
var _drag_dx: float = 0.0
var _used_touch: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _input(event: InputEvent) -> void:
	# Track release & drag globally once pressed so sliding finger off button NEVER freezes Mobile touch controls!
	if not _is_down:
		return
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if not ev.pressed and ev.index == _active_touch_id:
			_active_touch_id = -1
			_finish_press()
	elif event is InputEventScreenDrag:
		var dg := event as InputEventScreenDrag
		if dg.index == _active_touch_id:
			var local_p := get_global_transform_with_canvas().affine_inverse() * dg.position
			_drag_dx = clampf(local_p.x - _start_pos.x, -SWIPE_MAX_PX, SWIPE_MAX_PX)
			queue_redraw()
	elif not _used_touch and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_finish_press()
	elif not _used_touch and event is InputEventMouseMotion and not instant_fire and not hold_mode:
		var local_m := get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouseMotion).position
		_drag_dx = clampf(local_m.x - _start_pos.x, -SWIPE_MAX_PX, SWIPE_MAX_PX)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_used_touch = true
		var ev := event as InputEventScreenTouch
		if ev.pressed and _active_touch_id == -1:
			_active_touch_id = ev.index
			_begin_press(ev.position)
			accept_event()
		elif not ev.pressed and ev.index == _active_touch_id:
			_active_touch_id = -1
			_finish_press()
			accept_event()
	elif event is InputEventScreenDrag:
		var dg := event as InputEventScreenDrag
		if dg.index == _active_touch_id and _is_down:
			_drag_dx = clampf(dg.position.x - _start_pos.x, -SWIPE_MAX_PX, SWIPE_MAX_PX)
			queue_redraw()
			accept_event()
	elif not _used_touch and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_press(mb.position)
			elif _is_down:
				_finish_press()
			accept_event()
	elif not _used_touch and event is InputEventMouseMotion and _is_down:
		_drag_dx = clampf((event as InputEventMouseMotion).position.x - _start_pos.x, -SWIPE_MAX_PX, SWIPE_MAX_PX)
		queue_redraw()
		accept_event()


func _begin_press(pos: Vector2) -> void:
	_is_down = true
	_start_pos = pos
	_drag_dx = 0.0
	queue_redraw()
	pad_pressed.emit()


func _finish_press() -> void:
	if not _is_down:
		return
	var manual := (not instant_fire) and (not hold_mode) and absf(_drag_dx) >= SWIPE_DEADZONE_PX
	var aim_x := clampf(_drag_dx / SWIPE_MAX_PX, -1.0, 1.0) if manual else 0.0
	_is_down = false
	_drag_dx = 0.0
	queue_redraw()
	pad_released.emit()
	if not instant_fire and not hold_mode:
		shot_triggered.emit(aim_x, manual)


func _draw() -> void:
	var center := size * 0.5
	var r := minf(size.x, size.y) * 0.46 * (0.92 if _is_down else 1.0)
	var bg := accent_color if _is_down else Color(accent_color.r * 0.85, accent_color.g * 0.85, accent_color.b * 0.85, 0.82)
	draw_circle(center, r + 3.5, Color(0.06, 0.08, 0.12, 0.92))
	draw_circle(center, r, bg)

	# Visual directional nudge indicator when swiping left/right on pad
	if _is_down and not instant_fire and not hold_mode and absf(_drag_dx) >= SWIPE_DEADZONE_PX:
		var dir_x := signf(_drag_dx)
		var tip := center + Vector2(dir_x * (r + 12.0), 0.0)
		var pts := PackedVector2Array([
			tip,
			tip + Vector2(-dir_x * 10.0, -7.0),
			tip + Vector2(-dir_x * 10.0, 7.0),
		])
		draw_colored_polygon(pts, Color(1.0, 0.94, 0.28, 0.96))

	var font := UIPalette.FONT_EXTRABOLD
	var fsize := 13 if label_text.length() > 2 else 22
	var tsize := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
	draw_string(font, center + Vector2(-tsize.x * 0.5, tsize.y * 0.30), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.07, 0.10, 0.15) if _is_down else Color(1.0, 1.0, 1.0))
