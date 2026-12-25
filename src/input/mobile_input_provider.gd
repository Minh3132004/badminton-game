class_name MobileInputProvider
extends InputProvider

# Pure Mobile input provider (100% isolated from PC mouse/keyboard, produces identical standard InputFrame!):
#   Left Hand  -> Floating TouchJoystick (Dynamic Origin-Follow) + dedicated NHẢY pad above Joystick (1:1 with PC WASD+SPACE!)
#   Right Hand -> 0ms Fire-on-Press Strike Pads (ĐÁNH, BỎ NHỎ, manual LƯỚT, and auto-show TUYỆT KỸ at 100%)
#   3-Layer Effortless Aiming (ZERO release delay, 100% independent of left-hand sprinting!):
#     1. Right-Thumb Flick (Chạm-Quẹt 0ms): press fires swing at 0ms; flicking right thumb Left/Right/Up/Down during windup
#        steers the active swing cleanly to any corner — sprint RIGHT while hitting cross-court LEFT!
#     2. Tap-to-Aim on Opponent's Court: touching anywhere on opponent's half pins the 3D Aim Reticle there (like PC mouse!)
#        for 2.6s or until the next shot lands (ideal for SERVE & planned Smashes).
#     3. Smart Open-Court Aim (default on straight tap): automatically targets the widest open lane away from opponent!

const STICK_AIM_DEADZONE: float = 0.18
const STEER_LATCH_DURATION: float = 0.30
const COURT_TAP_DURATION: float = 2.60

var viewer_team: int = 0
var _frame: InputFrame = InputFrame.new()
var _pending_manual_aim: bool = false
var _pending_aim_2d: Vector2 = Vector2.ZERO
var _pending_shot_bit: int = 0
var _jump_held: bool = false
var _pad_preview_active: bool = false
var _pad_preview_shot_bit: int = 0
var _pad_preview_2d: Vector2 = Vector2.ZERO
var _steer_latch_timer: float = 0.0
var _steer_latch_shot_bit: int = 0
var _steer_latch_2d: Vector2 = Vector2.ZERO
var _court_tap_active: bool = false
var _court_tap_timer: float = 0.0
var _court_tap_world: Vector2 = Vector2(0.0, -4.0)
var _preview_aim_world: Vector2 = Vector2(0.0, -4.0)
var _preview_aim_active: bool = false


func set_viewer_team(team_idx: int) -> void:
	viewer_team = clampi(team_idx, 0, 1)
	_preview_aim_world = Vector2(0.0, -4.0 if viewer_team == 0 else 4.0)
	_court_tap_world = _preview_aim_world


func clear_pending_inputs() -> void:
	_frame.clear_edges()
	_pending_manual_aim = false
	_pending_aim_2d = Vector2.ZERO
	_pending_shot_bit = 0
	_jump_held = false
	_pad_preview_active = false
	_pad_preview_shot_bit = 0
	_pad_preview_2d = Vector2.ZERO
	_steer_latch_timer = 0.0
	_steer_latch_shot_bit = 0
	_steer_latch_2d = Vector2.ZERO
	_court_tap_active = false
	_court_tap_timer = 0.0


func set_court_tap_aim(world_xz: Vector2) -> void:
	_court_tap_world = world_xz
	_court_tap_active = true
	_court_tap_timer = COURT_TAP_DURATION


func set_pad_aim_preview(shot_bit: int, aim_2d: Vector2, active: bool) -> void:
	_pad_preview_active = active
	_pad_preview_shot_bit = shot_bit if active else 0
	_pad_preview_2d = Vector2(clampf(aim_2d.x, -1.0, 1.0), clampf(aim_2d.y, -1.0, 1.0)) if active else Vector2.ZERO
	if active and _pad_preview_2d.length() >= 0.12:
		# Latch flicked right-thumb angle through windup & serve toss even if thumb lifts early!
		_steer_latch_timer = STEER_LATCH_DURATION
		_steer_latch_shot_bit = shot_bit
		_steer_latch_2d = _pad_preview_2d
		_court_tap_active = false
		_court_tap_timer = 0.0


func trigger_clear(aim_x: float = 0.0, manual_aim: bool = false, aim_y: float = 0.0) -> void:
	_queue_shot(InputFrame.ACTION_CLEAR, aim_x, aim_y, manual_aim)


func trigger_drop(aim_x: float = 0.0, manual_aim: bool = false, aim_y: float = 0.0) -> void:
	_queue_shot(InputFrame.ACTION_DROP, aim_x, aim_y, manual_aim)


func trigger_smash(aim_x: float = 0.0, manual_aim: bool = false, aim_y: float = 0.0) -> void:
	_queue_shot(InputFrame.ACTION_SMASH, aim_x, aim_y, manual_aim)


func trigger_skill(aim_x: float = 0.0, manual_aim: bool = false, aim_y: float = 0.0) -> void:
	_queue_shot(InputFrame.ACTION_SKILL, aim_x, aim_y, manual_aim)


func trigger_dash() -> void:
	_frame.action_bits |= InputFrame.ACTION_DASH


func set_jump_pressed(pressed: bool) -> void:
	if pressed and not _jump_held:
		_frame.action_bits |= InputFrame.ACTION_JUMP
	_jump_held = pressed


func _queue_shot(bit: int, aim_x: float, aim_y: float, manual_aim: bool) -> void:
	_frame.action_bits |= bit
	_pending_shot_bit = bit
	_pending_manual_aim = manual_aim
	_pending_aim_2d = Vector2(clampf(aim_x, -1.0, 1.0), clampf(aim_y, -1.0, 1.0))
	if not manual_aim:
		_steer_latch_timer = 0.0
		_steer_latch_shot_bit = 0
		_steer_latch_2d = Vector2.ZERO


func _get_shot_depth_z(shot_bit: int, depth_axis: float, mode: MatchModeData, s: float) -> float:
	# depth_axis: -1 = drag UP toward opponent backline (DEEP), +1 = drag DOWN toward net (SHORT)
	var t_deep := (clampf(-depth_axis, -1.0, 1.0) + 1.0) * 0.5
	if shot_bit == InputFrame.ACTION_DROP:
		return lerpf(-1.18, -2.85, t_deep) * s
	if shot_bit == InputFrame.ACTION_SMASH:
		return lerpf(-2.45, -5.80, t_deep) * s
	if shot_bit == InputFrame.ACTION_SKILL:
		return lerpf(-2.80, -5.85, t_deep) * s
	var max_len := mode.court_half_length * 0.93 if mode != null else 6.20
	return lerpf(-4.65, -max_len, t_deep) * s


func _resolve_2d_aim_world(shot_bit: int, aim_2d: Vector2, mode: MatchModeData, rules: MatchRules, is_airborne: bool, s: float) -> Vector2:
	var is_serving := rules != null and rules.phase == MatchRules.Phase.SERVE
	if is_serving and rules != null:
		var box := rules.get_valid_serve_box()
		var x_lo := float(box["x_min"]) + 0.28
		var x_hi := float(box["x_max"]) - 0.28
		var z_lo := float(box["z_min"]) + 0.32
		var z_hi := float(box["z_max"]) - 0.32
		var t_x := clampf((aim_2d.x * s + 1.0) * 0.5, 0.0, 1.0)
		var t_deep := clampf((-aim_2d.y + 1.0) * 0.5, 0.0, 1.0)
		var aim_x := lerpf(x_lo, x_hi, t_x)
		var aim_z := lerpf(z_hi - 0.22, z_lo + 0.28, t_deep) if viewer_team == 0 else lerpf(z_lo + 0.22, z_hi - 0.28, t_deep)
		return Vector2(aim_x, aim_z)

	var rally_w := mode.get_rally_half_width() if mode != null else 2.65
	var eff_bit := InputFrame.ACTION_SMASH if (shot_bit == InputFrame.ACTION_CLEAR and is_airborne) else shot_bit
	var ax := clampf(aim_2d.x, -1.0, 1.0) * s * rally_w * 0.92
	var az := _get_shot_depth_z(eff_bit, aim_2d.y, mode, s)
	return Vector2(ax, az)


func _clamp_court_tap_world(raw_world: Vector2, mode: MatchModeData, rules: MatchRules) -> Vector2:
	var is_serving := rules != null and rules.phase == MatchRules.Phase.SERVE
	if is_serving and rules != null:
		var box := rules.get_valid_serve_box()
		return Vector2(
			clampf(raw_world.x, float(box["x_min"]) + 0.28, float(box["x_max"]) - 0.28),
			clampf(raw_world.y, float(box["z_min"]) + 0.32, float(box["z_max"]) - 0.32)
		)
	var rally_w := (mode.get_rally_half_width() if mode != null else 2.65) * 0.94
	var max_len := (mode.court_half_length if mode != null else 7.20) * 0.94
	var z_min := -max_len if viewer_team == 0 else 1.05
	var z_max := -1.05 if viewer_team == 0 else max_len
	return Vector2(clampf(raw_world.x, -rally_w, rally_w), clampf(raw_world.y, z_min, z_max))


func _compute_smart_open_x(opponents: Array, rally_w: float, player: Node3D, stick_tie_x: float = 0.0) -> float:
	# Pick the widest open lateral lane away from opponent(s) on the far court (never ruined by sprinting direction!).
	if not opponents.is_empty():
		var avg_opp_x := 0.0
		var count := 0
		for op in opponents:
			if op is Node3D and is_instance_valid(op):
				avg_opp_x += (op as Node3D).global_position.x
				count += 1
		if count > 0:
			avg_opp_x /= float(count)
			if absf(avg_opp_x) > 0.35:
				return -signf(avg_opp_x) * rally_w * 0.78
			if absf(stick_tie_x) >= STICK_AIM_DEADZONE:
				var s := 1.0 if viewer_team == 0 else -1.0
				return signf(stick_tie_x) * s * rally_w * 0.78
			if player != null and absf(player.global_position.x) > 0.35:
				return -signf(player.global_position.x) * rally_w * 0.76
			return (1.0 if (Time.get_ticks_msec() % 2) == 0 else -1.0) * rally_w * 0.74
	if absf(stick_tie_x) >= STICK_AIM_DEADZONE:
		var s := 1.0 if viewer_team == 0 else -1.0
		return signf(stick_tie_x) * s * rally_w * 0.76
	if player != null and absf(player.global_position.x) > 0.35:
		return -signf(player.global_position.x) * rally_w * 0.72
	return 0.0


func sample(dt: float, ctx: Dictionary) -> InputFrame:
	var hud: MatchHUD = ctx.get("hud", null) as MatchHUD
	var mode: MatchModeData = ctx.get("mode", null) as MatchModeData
	var rules: MatchRules = ctx.get("rules", null) as MatchRules
	var opponents: Array = ctx.get("opponents", [])
	var player: Node3D = ctx.get("player", null) as Node3D
	var shuttle: Shuttlecock = ctx.get("shuttle", null) as Shuttlecock

	if _steer_latch_timer > 0.0:
		_steer_latch_timer = maxf(0.0, _steer_latch_timer - dt)
		if _steer_latch_timer <= 0.0:
			_steer_latch_shot_bit = 0
			_steer_latch_2d = Vector2.ZERO
	if _court_tap_timer > 0.0:
		_court_tap_timer = maxf(0.0, _court_tap_timer - dt)
		if _court_tap_timer <= 0.0:
			_court_tap_active = false

	var raw_stick := hud.move_stick.value if (hud != null and hud.move_stick != null) else Vector2.ZERO
	var mv := -raw_stick if viewer_team == 1 else raw_stick
	var s := 1.0 if viewer_team == 0 else -1.0

	_frame.tick = int(ctx.get("tick", 0))
	_frame.move_xz = mv
	_preview_aim_active = false

	var is_serving := rules != null and rules.phase == MatchRules.Phase.SERVE
	var is_rally := rules != null and rules.phase == MatchRules.Phase.RALLY

	# Client-side Anti-Accidental-Whiff (100% consistent in Offline AND Online Cross-Play!):
	# Ignore accidental early strike taps while the shuttle is still deep on the opponent's half
	# AND the player is not camping near the net (never blocks SERVE or Ultimate SKILL!).
	if is_rally and shuttle != null and shuttle.active_in_flight and (not shuttle.is_serve_toss) and player != null:
		var has_regular_shot := (_frame.action_bits & (InputFrame.ACTION_CLEAR | InputFrame.ACTION_DROP | InputFrame.ACTION_SMASH)) != 0
		var has_skill := (_frame.action_bits & InputFrame.ACTION_SKILL) != 0
		if has_regular_shot and not has_skill:
			var shuttle_far_opp := (viewer_team == 0 and shuttle.global_position.z < -0.60) or (viewer_team == 1 and shuttle.global_position.z > 0.60)
			var player_not_at_net := absf(player.global_position.z) > 2.20
			if shuttle_far_opp and player_not_at_net:
				_frame.action_bits &= ~(InputFrame.ACTION_CLEAR | InputFrame.ACTION_DROP | InputFrame.ACTION_SMASH)
				if _pending_shot_bit != InputFrame.ACTION_SKILL:
					_pending_shot_bit = 0
					_pending_manual_aim = false

	var is_airborne := player != null and ("is_grounded" in player) and (not bool(player.get("is_grounded")))
	var jump_serve := is_serving and ((_frame.action_bits & InputFrame.ACTION_JUMP) != 0)
	var has_shot := (_pending_shot_bit != 0) or jump_serve

	if _pending_manual_aim and mode != null:
		# Explicit 2D Aim-Stick shot release
		_frame.aim_world = _resolve_2d_aim_world(_pending_shot_bit, _pending_aim_2d, mode, rules, is_airborne, s)
		_frame.has_aim = true
	elif (_pad_preview_active or _steer_latch_timer > 0.0) and mode != null:
		# Layer 1 (Priority): Live Right-Thumb Flick / 2D Steer (independent of left-hand movement!)
		var steer_bit := _pad_preview_shot_bit if _pad_preview_active else _steer_latch_shot_bit
		var steer_2d := _pad_preview_2d if (_pad_preview_active and _pad_preview_2d.length() >= 0.05) else _steer_latch_2d
		if steer_2d.length() >= 0.05:
			_preview_aim_world = _resolve_2d_aim_world(steer_bit, steer_2d, mode, rules, is_airborne, s)
		elif is_serving and rules != null:
			var box := rules.get_valid_serve_box()
			var cx := (float(box["x_min"]) + float(box["x_max"])) * 0.5
			var cz := (float(box["z_max"]) - 0.55 if viewer_team == 0 else float(box["z_min"]) + 0.55) if steer_bit == InputFrame.ACTION_DROP else (float(box["z_min"]) + 0.70 if viewer_team == 0 else float(box["z_max"]) - 0.70)
			_preview_aim_world = Vector2(cx, cz)
		else:
			var rally_w := mode.get_rally_half_width()
			var eff_bit := InputFrame.ACTION_SMASH if (steer_bit == InputFrame.ACTION_CLEAR and is_airborne) else steer_bit
			var ox := _compute_smart_open_x(opponents, rally_w, player, raw_stick.x)
			var oz := _get_shot_depth_z(eff_bit, 0.0, mode, s)
			_preview_aim_world = Vector2(ox, oz)
		_preview_aim_active = true
		_frame.aim_world = _preview_aim_world
		_frame.has_aim = true
	elif _court_tap_active and mode != null:
		# Layer 2: Tap-to-Aim pinned directly on opponent's half-court (1:1 like PC mouse cursor!)
		_preview_aim_world = _clamp_court_tap_world(_court_tap_world, mode, rules)
		_preview_aim_active = true
		_frame.aim_world = _preview_aim_world
		_frame.has_aim = true
		if has_shot:
			# Hold pinned target through swing windup/serve toss, then auto-release cleanly after contact!
			_court_tap_timer = minf(_court_tap_timer, STEER_LATCH_DURATION)
	elif mode != null and (has_shot or absf(raw_stick.x) >= STICK_AIM_DEADZONE):
		var rally_w := mode.get_rally_half_width()
		if is_serving and rules != null:
			if has_shot and absf(raw_stick.x) >= STICK_AIM_DEADZONE:
				var box := rules.get_valid_serve_box()
				var x_lo := float(box["x_min"]) + 0.28
				var x_hi := float(box["x_max"]) - 0.28
				var z_lo := float(box["z_min"]) + 0.32
				var z_hi := float(box["z_max"]) - 0.32
				var t_x := clampf((raw_stick.x * s + 1.0) * 0.5, 0.0, 1.0)
				var aim_x := lerpf(x_lo, x_hi, t_x)
				var aim_z := (z_hi - 0.25 if viewer_team == 0 else z_lo + 0.25) if _pending_shot_bit == InputFrame.ACTION_DROP else (z_lo + 0.35 if viewer_team == 0 else z_hi - 0.35)
				_frame.aim_world = Vector2(aim_x, aim_z)
				_frame.has_aim = true
			else:
				_frame.has_aim = false
		else:
			# Layer 3: Smart Open-Court Aim on straight taps (so sprinting right NEVER forces shots into a right-side opponent!)
			var aim_x: float
			if not opponents.is_empty() or player != null:
				aim_x = _compute_smart_open_x(opponents, rally_w, player, raw_stick.x)
			elif absf(raw_stick.x) >= STICK_AIM_DEADZONE:
				aim_x = clampf(raw_stick.x * 1.12, -1.0, 1.0) * s * rally_w * 0.90
			else:
				aim_x = 0.0

			var shot_for_z := _pending_shot_bit if _pending_shot_bit != 0 else InputFrame.ACTION_SMASH
			if shot_for_z == InputFrame.ACTION_CLEAR and is_airborne:
				shot_for_z = InputFrame.ACTION_SMASH
			var aim_z := _get_shot_depth_z(shot_for_z, raw_stick.y * 0.35, mode, s)
			_preview_aim_world = Vector2(aim_x, aim_z)

			if has_shot:
				_frame.aim_world = _preview_aim_world
				_frame.has_aim = true
			elif absf(raw_stick.x) >= STICK_AIM_DEADZONE:
				_preview_aim_active = true
				_frame.aim_world = _preview_aim_world
				_frame.has_aim = true
			else:
				_frame.has_aim = false
	else:
		_frame.has_aim = false

	var snap := InputFrame.new()
	snap.tick = _frame.tick
	snap.move_xz = _frame.move_xz
	snap.aim_world = _frame.aim_world
	snap.has_aim = _frame.has_aim
	snap.action_bits = _frame.action_bits
	if _jump_held:
		snap.action_bits |= InputFrame.ACTION_JUMP_HELD
	_frame.clear_edges()
	_pending_manual_aim = false
	_pending_aim_2d = Vector2.ZERO
	_pending_shot_bit = 0
	return snap
