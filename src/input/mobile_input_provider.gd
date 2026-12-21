class_name MobileInputProvider
extends InputProvider

# Pure Mobile 2-thumb input provider (completely isolated from PC mouse/keyboard):
#   Left Thumb  -> TouchJoystick for 100% dedicated movement
#   Right Thumb -> 3 TouchActionPads (CLEAR / DROP / SMASH):
#                  Quick tap = smart open-court cross aim
#                  Swipe left/right on pad = precise cross-court left/right aim

var viewer_team: int = 0
var _frame: InputFrame = InputFrame.new()
var _pending_manual_aim: bool = false
var _pending_aim_x: float = 0.0
var _pending_aim_z: float = -3.8
var _jump_held: bool = false


func set_viewer_team(team_idx: int) -> void:
	viewer_team = clampi(team_idx, 0, 1)


func clear_pending_inputs() -> void:
	_frame.clear_edges()
	_pending_manual_aim = false
	_jump_held = false


func trigger_clear(aim_x: float = 0.0, manual_aim: bool = false) -> void:
	_queue_shot(InputFrame.ACTION_CLEAR, aim_x, -5.6, manual_aim)


func trigger_drop(aim_x: float = 0.0, manual_aim: bool = false) -> void:
	_queue_shot(InputFrame.ACTION_DROP, aim_x, -1.65, manual_aim)


func trigger_smash(aim_x: float = 0.0, manual_aim: bool = false) -> void:
	_queue_shot(InputFrame.ACTION_SMASH, aim_x, -3.55, manual_aim)


func trigger_skill(aim_x: float = 0.0, manual_aim: bool = false) -> void:
	_queue_shot(InputFrame.ACTION_SKILL, aim_x, -4.2, manual_aim)


func trigger_dash() -> void:
	_frame.action_bits |= InputFrame.ACTION_DASH


func set_jump_pressed(pressed: bool) -> void:
	if pressed and not _jump_held:
		_frame.action_bits |= InputFrame.ACTION_JUMP
	_jump_held = pressed


func _queue_shot(bit: int, aim_x: float, default_z: float, manual_aim: bool) -> void:
	_frame.action_bits |= bit
	_pending_manual_aim = manual_aim
	var s := 1.0 if viewer_team == 0 else -1.0
	_pending_aim_x = clampf(aim_x, -1.0, 1.0) * s
	_pending_aim_z = default_z * s


func sample(_dt: float, ctx: Dictionary) -> InputFrame:
	var hud: MatchHUD = ctx["hud"]
	var mode: MatchModeData = ctx["mode"]

	var mv := hud.move_stick.value if (hud != null and hud.move_stick != null) else Vector2.ZERO
	if viewer_team == 1:
		mv = -mv

	_frame.tick = int(ctx["tick"])
	_frame.move_xz = mv
	if _pending_manual_aim and mode != null:
		_frame.aim_world = Vector2(_pending_aim_x * mode.court_half_width * 0.88, _pending_aim_z)
		_frame.has_aim = true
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
	return snap
