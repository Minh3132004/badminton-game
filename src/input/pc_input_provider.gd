class_name PCInputProvider
extends InputProvider

# Pure Desktop PC input provider (zero mobile/touch logic):
#   WASD / Arrows        -> 8-way court movement (Double-Tap direction = instant Athletic Dash!)
#   Shift / Mouse4-5     -> Athletic Quick-Step Dash / Diving Save Lunge!
#   Mouse                -> 1:1 unshaken court raycast (zero shake jitter!)
#   Space                -> Athletic Jump (click LMB/RMB in mid-air for Jump Smash / Jump Drop!)
#   LMB / J              -> Clear / Net Kill on ground (auto Rescue-Dash if stretching far!) · Jump Smash in mid-air!
#   RMB / K              -> Drop on ground (auto Rescue-Dash if stretching far!) · Jump Drop in mid-air!
#   Q / E / MMB          -> HERO ULTIMATE SKILL!

const DOUBLE_TAP_WINDOW_MS: int = 240
const DOUBLE_TAP_COOLDOWN_MS: int = 260

var viewer_team: int = 0
var dash_mode: String = "double_tap" # "shift" | "double_tap"
var _frame: InputFrame = InputFrame.new()
var _aim_world: Vector2 = Vector2(0.0, -4.0)
var _aim_target: Vector2 = Vector2(0.0, -4.0)
var _last_dir_key: StringName = &""
var _last_dir_tap_ms: int = 0
var _last_dt_dash_ms: int = 0
var _pending_dash_dir: Vector2 = Vector2.ZERO
var _prev_space_down: bool = false


func set_viewer_team(team_idx: int) -> void:
	viewer_team = clampi(team_idx, 0, 1)
	var def_z := -4.0 if viewer_team == 0 else 4.0
	_aim_world = Vector2(0.0, def_z)
	_aim_target = Vector2(0.0, def_z)


func clear_pending_inputs() -> void:
	_frame.clear_edges()
	_pending_dash_dir = Vector2.ZERO
	_last_dir_key = &""
	_last_dir_tap_ms = 0
	_prev_space_down = false


func _register_dir_tap(dir_key: StringName, screen_dir: Vector2) -> void:
	var now := Time.get_ticks_msec()
	if dir_key == _last_dir_key and _last_dir_tap_ms > 0 and (now - _last_dir_tap_ms) <= DOUBLE_TAP_WINDOW_MS and (now - _last_dt_dash_ms) >= DOUBLE_TAP_COOLDOWN_MS:
		_last_dir_key = &""
		_last_dir_tap_ms = 0
		_last_dt_dash_ms = now
		_frame.action_bits |= InputFrame.ACTION_DASH
		_pending_dash_dir = (-screen_dir) if viewer_team == 1 else screen_dir
	else:
		_last_dir_key = dir_key
		_last_dir_tap_ms = now


func _resolve_dash_mode() -> String:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var us := (ml as SceneTree).root.get_node_or_null("/root/UserSettings")
		if us != null:
			var m := str(us.get("dash_mode"))
			if m == "shift" or m == "double_tap":
				dash_mode = m
	return dash_mode


func handle_desktop_event(event: InputEvent) -> void:
	var dm := _resolve_dash_mode()
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			match ke.keycode:
				KEY_W, KEY_UP:
					if dm == "double_tap":
						_register_dir_tap(&"up", Vector2(0.0, -1.0))
				KEY_S, KEY_DOWN:
					if dm == "double_tap":
						_register_dir_tap(&"down", Vector2(0.0, 1.0))
				KEY_A, KEY_LEFT:
					if dm == "double_tap":
						_register_dir_tap(&"left", Vector2(-1.0, 0.0))
				KEY_D, KEY_RIGHT:
					if dm == "double_tap":
						_register_dir_tap(&"right", Vector2(1.0, 0.0))
				KEY_SPACE:
					_frame.action_bits |= InputFrame.ACTION_JUMP
				KEY_SHIFT:
					if dm == "shift":
						_frame.action_bits |= InputFrame.ACTION_DASH
				KEY_J:
					_frame.action_bits |= InputFrame.ACTION_CLEAR
				KEY_K:
					_frame.action_bits |= InputFrame.ACTION_DROP
				KEY_Q, KEY_E:
					_frame.action_bits |= InputFrame.ACTION_SKILL
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_frame.action_bits |= InputFrame.ACTION_CLEAR
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_frame.action_bits |= InputFrame.ACTION_DROP
			elif mb.button_index == MOUSE_BUTTON_MIDDLE:
				_frame.action_bits |= InputFrame.ACTION_SKILL
			elif mb.button_index == MOUSE_BUTTON_XBUTTON1 or mb.button_index == MOUSE_BUTTON_XBUTTON2:
				_frame.action_bits |= InputFrame.ACTION_DASH


func compute_mouse_aim_target(viewport: Viewport, camera_rig: MatchCameraRig, mode: MatchModeData, rules: MatchRules = null) -> Vector2:
	var max_w := mode.court_half_width * 0.96 if (rules != null and rules.phase == MatchRules.Phase.SERVE) else mode.get_rally_half_width() * 0.96
	var z_min := -mode.court_half_length * 0.96 if viewer_team == 0 else 0.95
	var z_max := -0.95 if viewer_team == 0 else mode.court_half_length * 0.96
	if camera_rig != null:
		var hit := camera_rig.raycast_to_court_stable(viewport.get_mouse_position())
		if bool(hit.get("hit", false)):
			var p: Vector3 = hit["pos"]
			return Vector2(
				clampf(p.x, -max_w, max_w),
				clampf(p.z, z_min, z_max)
			)
	# Fallback normalized viewport mapping
	var vp_size := viewport.get_visible_rect().size
	if vp_size.x < 1.0 or vp_size.y < 1.0:
		return _aim_target
	var m := viewport.get_mouse_position()
	var side_sign := 1.0 if viewer_team == 0 else -1.0
	var nx := clampf(((m.x / vp_size.x) - 0.5) / 0.34, -1.0, 1.0) * side_sign
	var ny := clampf(((m.y / vp_size.y) - 0.24) / 0.34, 0.0, 1.0)
	var far_z := -mode.court_half_length * 0.95 * side_sign
	var near_z := -1.05 * side_sign
	return Vector2(nx * max_w, lerpf(far_z, near_z, ny))


func sample(dt: float, ctx: Dictionary) -> InputFrame:
	var mode: MatchModeData = ctx["mode"]
	var viewport: Viewport = ctx["viewport"]
	var camera_rig: MatchCameraRig = ctx.get("camera_rig", null) as MatchCameraRig
	var rules: MatchRules = ctx.get("rules", null) as MatchRules

	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		kb.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		kb.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		kb.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		kb.y += 1.0
	if viewer_team == 1:
		# Team 1 looks toward +Z from -Z behind-court camera: mirror X and Z screen inputs to world coords!
		kb = -kb
	var mv := kb.normalized() if kb.length_squared() > 0.01 else Vector2.ZERO
	if mv.length_squared() < 0.01 and _pending_dash_dir.length_squared() > 0.01:
		mv = _pending_dash_dir
	_pending_dash_dir = Vector2.ZERO

	if viewport != null and mode != null:
		_aim_target = compute_mouse_aim_target(viewport, camera_rig, mode, rules)

	var real_dt := dt / maxf(Engine.time_scale, 0.15)
	_aim_world = _aim_world.lerp(_aim_target, 1.0 - exp(-28.0 * real_dt))

	_frame.tick = int(ctx["tick"])
	_frame.move_xz = mv
	_frame.aim_world = _aim_world
	_frame.has_aim = true
	if Input.is_key_pressed(KEY_F) or Input.is_key_pressed(KEY_C):
		_frame.action_bits |= InputFrame.ACTION_FOCUS
	else:
		_frame.action_bits &= ~InputFrame.ACTION_FOCUS
	var space_down := Input.is_key_pressed(KEY_SPACE)
	if space_down and not _prev_space_down:
		_frame.action_bits |= InputFrame.ACTION_JUMP
	_prev_space_down = space_down
	if space_down:
		_frame.action_bits |= InputFrame.ACTION_JUMP_HELD
	else:
		_frame.action_bits &= ~InputFrame.ACTION_JUMP_HELD

	var snap := InputFrame.new()
	snap.tick = _frame.tick
	snap.move_xz = _frame.move_xz
	snap.aim_world = _frame.aim_world
	snap.has_aim = _frame.has_aim
	snap.action_bits = _frame.action_bits
	_frame.clear_edges()
	return snap
