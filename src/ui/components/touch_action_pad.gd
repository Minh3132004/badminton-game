class_name TouchActionPad
extends Control

# Flagship Mobile Action Button supporting:
# - 2D Aim-Stick Drag Mode (default when fire_on_press=false):
#     * Quick Tap (<10px drag) -> fires immediately with Smart Open-Court Aim!
#     * Hold & Drag in ANY 2D direction (Left/Right/Up-Deep/Down-Short) -> steers live 3D Aim Reticle
#       on opponent's court independently of Left Movement Joystick, and fires on release!
# - Optional 0ms Fire-on-Press Mode (fire_on_press=true) for Left-Joystick steering
# - Instant-Fire mode (Dash) & Hold-Mode (Jump Charge-and-Release with live charge ring & optional Thumb-Roll Release)
# - Circular hit testing, cooldown sweep, ready halo, press ripple, haptic click, and dynamic opacity!

signal shot_triggered(aim_x: float, manual_aim: bool)
signal shot_triggered_2d(aim_2d: Vector2, manual_aim: bool)
signal aim_preview_changed(aim_2d: Vector2, active: bool)
signal pad_pressed
signal pad_released

const AIM_DEADZONE_PX: float = 24.0
const STEER_DEADZONE_PX: float = 14.0
const AIM_MAX_PX: float = 46.0

@export var label_text: String = "HIT"
@export var sub_label: String = ""
@export var accent_color: Color = Color(0.16, 0.84, 0.98, 1.0)
@export var fire_on_press: bool = false
@export var instant_fire: bool = false
@export var hold_mode: bool = false
@export var roll_release: bool = false # Optional: sliding thumb off Jump pad releases jump smoothly

var control_opacity: float = 0.88
var highlight_glow: bool = false
var highlight_color: Color = Color(1.0, 0.88, 0.24, 1.0)
var strike_ready_ring: bool = false
var cooldown_frac: float = 0.0     # 0.0 = ready, >0.0 = radial dark sweep remaining
var charge_frac: float = -1.0      # >=0.0 = outer progress ring (e.g. Ultimate charge 0..1)
var disabled_visual: bool = false

var _active_touch_id: int = -1
var _is_down: bool = false
var _start_pos: Vector2 = Vector2.ZERO
var _drag_vec: Vector2 = Vector2.ZERO
var _used_touch: bool = false
var _hold_elapsed: float = 0.0
var _ripple_t: float = 1.0
var _pulse_t: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	var dirty := false
	if _ripple_t < 1.0:
		_ripple_t = minf(1.0, _ripple_t + delta * 4.5)
		dirty = true
	if _is_down and hold_mode:
		_hold_elapsed += delta
		dirty = true
	if highlight_glow:
		_pulse_t += delta
		dirty = true
	if dirty:
		queue_redraw()


func _has_point(point: Vector2) -> bool:
	# Circular hit region (with generous 1.06x padding) so circular pads never mis-trigger at square corners!
	var center := size * 0.5
	var r := minf(size.x, size.y) * 0.53
	return point.distance_squared_to(center) <= r * r


func _input(event: InputEvent) -> void:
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
			if hold_mode and roll_release and _is_beyond_roll_radius(local_p):
				_active_touch_id = -1
				_finish_press()
				return
			if _allows_drag_steer():
				_update_drag_aim(local_p)
	elif not _used_touch and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_finish_press()
	elif not _used_touch and event is InputEventMouseMotion:
		var local_m := get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouseMotion).position
		if hold_mode and roll_release and _is_beyond_roll_radius(local_m):
			_finish_press()
			return
		if _allows_drag_steer():
			_update_drag_aim(local_m)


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
			if hold_mode and roll_release and _is_beyond_roll_radius(dg.position):
				_active_touch_id = -1
				_finish_press()
				accept_event()
				return
			if _allows_drag_steer():
				_update_drag_aim(dg.position)
				accept_event()
	elif not _used_touch and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_press(mb.position)
			elif _is_down:
				_finish_press()
			accept_event()
	elif not _used_touch and event is InputEventMouseMotion and _is_down and _allows_drag_steer():
		_update_drag_aim((event as InputEventMouseMotion).position)
		accept_event()


func _active_deadzone() -> float:
	return STEER_DEADZONE_PX if fire_on_press else AIM_DEADZONE_PX


func _update_drag_aim(local_p: Vector2) -> void:
	_drag_vec = (local_p - _start_pos).limit_length(AIM_MAX_PX)
	var v2 := _get_normalized_aim_2d()
	if _uses_swipe_aim() or v2.length_squared() > 0.001:
		aim_preview_changed.emit(v2, true)
	queue_redraw()


func _get_normalized_aim_2d() -> Vector2:
	if _drag_vec.length() < _active_deadzone():
		return Vector2.ZERO
	return Vector2(
		clampf(_drag_vec.x / AIM_MAX_PX, -1.0, 1.0),
		clampf(_drag_vec.y / AIM_MAX_PX, -1.0, 1.0)
	)


func _is_beyond_roll_radius(local_p: Vector2) -> bool:
	var center := size * 0.5
	var max_r := minf(size.x, size.y) * 0.68
	return local_p.distance_squared_to(center) > max_r * max_r


func _uses_swipe_aim() -> bool:
	return (not instant_fire) and (not hold_mode) and (not fire_on_press)


func _allows_drag_steer() -> bool:
	# Allows live right-thumb flick steering during the 0ms press/windup window as well as release-mode drag!
	return (not instant_fire) and (not hold_mode)


func _trigger_tap_haptic() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var us := (ml as SceneTree).root.get_node_or_null("/root/UserSettings")
		if us != null and bool(us.get("haptics_enabled")):
			Input.vibrate_handheld(10)


func _begin_press(pos: Vector2) -> void:
	_is_down = true
	_start_pos = pos
	_drag_vec = Vector2.ZERO
	_hold_elapsed = 0.0
	_ripple_t = 0.0
	queue_redraw()
	if not disabled_visual:
		_trigger_tap_haptic()
	pad_pressed.emit()
	if _uses_swipe_aim():
		aim_preview_changed.emit(Vector2.ZERO, true)
	elif fire_on_press and (not instant_fire) and (not hold_mode):
		shot_triggered_2d.emit(Vector2.ZERO, false)
		shot_triggered.emit(0.0, false)


func _finish_press() -> void:
	if not _is_down:
		return
	var use_swipe := _uses_swipe_aim()
	var can_steer := _allows_drag_steer()
	var manual := use_swipe and _drag_vec.length() >= _active_deadzone()
	var aim_2d := _get_normalized_aim_2d() if manual else Vector2.ZERO
	_is_down = false
	_drag_vec = Vector2.ZERO
	_hold_elapsed = 0.0
	queue_redraw()
	if can_steer:
		aim_preview_changed.emit(Vector2.ZERO, false)
	pad_released.emit()
	if use_swipe:
		shot_triggered_2d.emit(aim_2d, manual)
		shot_triggered.emit(aim_2d.x, manual)


func cancel_touch() -> void:
	var was_down := _is_down
	_active_touch_id = -1
	_is_down = false
	_drag_vec = Vector2.ZERO
	_hold_elapsed = 0.0
	if was_down:
		if _allows_drag_steer():
			aim_preview_changed.emit(Vector2.ZERO, false)
		pad_released.emit()
		queue_redraw()


func set_visual_state(lbl: String, sub: String, glow: bool, cd_frac: float, is_dis: bool, chg_frac: float = -1.0, col_override: Color = Color(-1.0, -1.0, -1.0, -1.0), ready_ring: bool = false) -> void:
	var col_changed := col_override.a >= 0.0 and not accent_color.is_equal_approx(col_override)
	var changed := (
		label_text != lbl
		or sub_label != sub
		or highlight_glow != glow
		or strike_ready_ring != ready_ring
		or absf(cooldown_frac - cd_frac) > 0.015
		or disabled_visual != is_dis
		or absf(charge_frac - chg_frac) > 0.015
		or col_changed
	)
	if not changed:
		return
	label_text = lbl
	sub_label = sub
	highlight_glow = glow
	strike_ready_ring = ready_ring
	cooldown_frac = clampf(cd_frac, 0.0, 1.0)
	disabled_visual = is_dis
	charge_frac = chg_frac
	if col_override.a >= 0.0:
		accent_color = col_override
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var base_r := minf(size.x, size.y) * 0.45
	var r := base_r * (0.90 if _is_down else 1.0)
	var a := control_opacity * (0.55 if disabled_visual else 1.0)

	# Crisp aqua-mint Strike-Ready outer rim when incoming shuttle is inside normal strike reach!
	if strike_ready_ring and not highlight_glow and not disabled_visual:
		draw_arc(center, r + 4.5, 0.0, TAU, 36, Color(0.20, 0.98, 0.78, 0.88 * control_opacity), 3.2, true)

	# Pulsing golden halo when Jump-Smash ready, Mid-Air Strike ready, or Ultimate 100% Ready!
	if highlight_glow and not disabled_visual:
		var pulse := 0.5 + 0.5 * sin(_pulse_t * 10.5)
		draw_circle(center, r + 5.5 + pulse * 4.0, Color(highlight_color.r, highlight_color.g, highlight_color.b, (0.28 + 0.24 * pulse) * control_opacity))
		draw_arc(center, r + 4.5 + pulse * 2.5, 0.0, TAU, 40, Color(highlight_color.r, highlight_color.g, highlight_color.b, 0.92 * control_opacity), 2.8, true)

	# Tap ripple ring
	if _ripple_t < 1.0:
		var rip_r := lerpf(r, r + 18.0, _ripple_t)
		draw_arc(center, rip_r, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, (1.0 - _ripple_t) * 0.72 * control_opacity), 2.6, true)

	var col := accent_color
	if disabled_visual:
		col = col.lerp(Color(0.62, 0.60, 0.70), 0.64)
	var bg := Color(col.r, col.g, col.b, a) if _is_down else Color(col.lightened(0.08).r, col.lightened(0.08).g, col.lightened(0.08).b, 0.90 * a)

	# Chibi Candy Jelly Pad: soft bottom plush lip + espresso ink outline + white sticker rim + candy gloss bubble!
	var ink := Color(0.176, 0.137, 0.271, 0.92 * a)
	draw_circle(center + Vector2(0.0, 3.0 if not _is_down else 1.0), r + 3.5, ink)
	draw_circle(center, r + 3.0, ink)
	draw_circle(center, r + 1.0, Color(1.0, 0.992, 0.975, 0.92 * a))
	draw_circle(center, r - 1.5, bg)
	# Plump kawaii candy glossy highlight arc & sparkle dot at top-left!
	draw_arc(center, r - 6.0, -PI * 0.84, -PI * 0.22, 22, Color(1.0, 1.0, 1.0, 0.50 * a), 4.2, true)
	draw_circle(center + Vector2(-r * 0.36, -r * 0.42), maxf(2.4, r * 0.08), Color(1.0, 1.0, 1.0, 0.62 * a))

	# Subtle 4-way mini compass dots on 2D Aim-Stick pads (quiet affordance that dragging steers aim!)
	if _uses_swipe_aim() and not disabled_visual and not _is_down:
		var dot_col := Color(1.0, 1.0, 1.0, 0.34 * a)
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_circle(center + dir * (r - 6.0), 2.2, dot_col)

	# Radial cooldown sweep overlay (e.g., Dash cooldown)
	if cooldown_frac > 0.01:
		var sweep := cooldown_frac * TAU
		var pts := PackedVector2Array([center])
		var segs := maxi(8, int(ceil(cooldown_frac * 28.0)))
		for i: int in range(segs + 1):
			var ang := -PI * 0.5 + (float(i) / float(segs)) * sweep
			pts.append(center + Vector2(cos(ang), sin(ang)) * r)
		draw_colored_polygon(pts, Color(0.04, 0.07, 0.12, 0.66))

	# Outer charge progress ring (Ultimate gauge or Hold-Jump charge)
	if charge_frac >= 0.0:
		var clamped_c := clampf(charge_frac, 0.0, 1.0)
		draw_arc(center, r + 3.0, -PI * 0.5, -PI * 0.5 + clamped_c * TAU, 36, accent_color.lightened(0.25), 3.4, true)
	elif hold_mode and _is_down:
		var h_frac := clampf(_hold_elapsed / 0.45, 0.0, 1.0)
		var h_col := Color(0.24, 0.92, 1.0) if _hold_elapsed < 0.14 else Color(1.0, 0.78, 0.18).lerp(Color(1.0, 0.38, 0.12), h_frac)
		draw_arc(center, r + 4.5, -PI * 0.5, -PI * 0.5 + h_frac * TAU, 36, h_col, 4.2, true)

	# Live 2D Aim-Stick Ring & Directional Chevron while steering a Strike pad (0ms flick OR release-drag)!
	if _is_down and _allows_drag_steer():
		var dz := _active_deadzone()
		if _uses_swipe_aim() or _drag_vec.length() >= dz:
			draw_arc(center, r + 11.0, 0.0, TAU, 36, Color(1.0, 0.96, 0.48, 0.48 * control_opacity), 2.0, true)
		if _drag_vec.length() >= dz:
			var dir2 := _drag_vec.normalized()
			var perp := Vector2(-dir2.y, dir2.x)
			var tip := center + dir2 * (r + 18.0)
			var base_p := center + dir2 * (r + 6.0)
			var pts := PackedVector2Array([
				tip,
				base_p + perp * 8.5,
				base_p - perp * 8.5,
			])
			draw_colored_polygon(pts, Color(1.0, 0.94, 0.24, 0.98))

	# Crisp primary label + optional sub-label (live Jump Charge stage text while holding Jump!)
	var eff_sub := sub_label
	if hold_mode and _is_down and not disabled_visual:
		if _hold_elapsed < 0.14:
			eff_sub = "NHÚN GIẢ"
		elif _hold_elapsed < 0.36:
			eff_sub = "NHẢY VỪA"
		else:
			eff_sub = "MAX JUMP!"
	var font := UIPalette.FONT_EXTRABOLD
	var txt_col := Color(0.176, 0.137, 0.271, 0.98) if (_is_down and not disabled_visual) else Color(1.0, 0.995, 0.985, 0.98 if not disabled_visual else 0.78)
	var scale_f := clampf(minf(size.x, size.y) / 92.0, 0.76, 1.25)
	var fsize := int(round((14.0 if label_text.length() <= 6 else 12.0) * scale_f))
	var tsize := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
	var y_off := -4.0 * scale_f if eff_sub != "" else 0.0
	var tpos := center + Vector2(-tsize.x * 0.5, tsize.y * 0.28 + y_off)
	if not _is_down:
		draw_string_outline(font, tpos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 4, Color(0.176, 0.137, 0.271, 0.82 * a))
	draw_string(font, tpos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, txt_col)

	if eff_sub != "":
		var sfont := UIPalette.FONT_BOLD
		var ssize := int(round(10.0 * scale_f))
		var st_sz := sfont.get_string_size(eff_sub, HORIZONTAL_ALIGNMENT_CENTER, -1, ssize)
		var sub_col := Color(0.176, 0.137, 0.271, 0.90) if (_is_down and not disabled_visual) else Color(1.0, 0.98, 0.82, 0.96 if not disabled_visual else 0.72)
		var spos := center + Vector2(-st_sz.x * 0.5, st_sz.y * 0.30 + 13.0 * scale_f)
		if not _is_down:
			draw_string_outline(sfont, spos, eff_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssize, 3, Color(0.176, 0.137, 0.271, 0.75 * a))
		draw_string(sfont, spos, eff_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssize, sub_col)
