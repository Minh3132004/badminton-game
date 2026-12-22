class_name MatchRules
extends RefCounted

# Official BWF Laws of Badminton Engine (Singles 1v1 & Doubles 2v2):
# - Rally-point scoring to 21, win by 2 at 20-20, hard sudden-death cap at 30 (29-29 -> 30 wins)
# - Best of 3 sets (first to 2 sets wins the match)
# - Even/Odd service court parity (Even = Right service court, Odd = Left service court)
# - Diagonal service court validation:
#     * Singles (1v1): X in [0..2.59] on diagonal side, |Z| in [1.98..6.70] (Long & Narrow)
#     * Doubles (2v2): X in [0..3.05] on diagonal side, |Z| in [1.98..5.94] (Short & Wide)
# - Rally in-bounds validation:
#     * Singles (1v1): |X| <= 2.59 (outer tramlines OUT!), |Z| <= 6.70
#     * Doubles (2v2): |X| <= 3.05 (outer tramlines IN!),  |Z| <= 6.70
# - Official BWF Doubles court-swap rule:
#     * Only the serving team swaps Left/Right boxes when THEY win a point on serve (same server continues)
#     * Service-over: neither team swaps; new server is whichever player already occupies the Even/Odd box!

enum Phase { SERVE, RALLY, POINT_SCORED, SET_OVER, MATCH_OVER }

const LINE_TOLERANCE: float = 0.09 # BWF Law 1.5: shuttle touching line is IN
const SERVE_FOOT_MARGIN: float = 0.38 # Keeps athlete shoes & ring 100% inside lines during SERVE (BWF Law 9.1.2)

var mode: MatchModeData
var physics: BadmintonPhysics
var phase: Phase = Phase.SERVE
var scores: PackedInt32Array = PackedInt32Array([0, 0])
var sets: PackedInt32Array = PackedInt32Array([0, 0])
var current_set: int = 1

var serving_team: int = 0
var serving_role: int = 0
var receiving_role: int = 0
var is_serve_flight: bool = false

# Per-team, per-role service court side: +1 = player's RIGHT court, -1 = player's LEFT court
# World X mapping: Team 0 (+Z facing -Z) -> Right = +X, Left = -X.
#                  Team 1 (-Z facing +Z) -> Right = -X, Left = +X.
var court_side: Array = [[1, -1], [1, -1]]

var last_hitter_team: int = -1
var last_point_winner: int = 0
var last_point_reason: String = ""
var last_set_winner: int = -1
var phase_timer: float = 0.0


func _init(p_mode: MatchModeData, p_physics: BadmintonPhysics) -> void:
	mode = p_mode
	physics = p_physics
	reset_match(p_mode)


func reset_match(p_mode: MatchModeData) -> void:
	mode = p_mode
	scores = PackedInt32Array([0, 0])
	sets = PackedInt32Array([0, 0])
	current_set = 1
	serving_team = 0
	last_set_winner = -1
	_reset_set_court_sides()
	start_serve()


func start_next_set() -> void:
	scores = PackedInt32Array([0, 0])
	current_set += 1
	if last_set_winner >= 0:
		serving_team = last_set_winner
	_reset_set_court_sides()
	start_serve()


func _reset_set_court_sides() -> void:
	# Start of every game (0-0): Role 0 stands in Right (+1), Role 1 stands in Left (-1)
	court_side = [[1, -1], [1, -1]]
	serving_role = 0
	receiving_role = 0


func start_serve() -> void:
	phase = Phase.SERVE
	is_serve_flight = false
	last_hitter_team = -1
	phase_timer = 0.0
	_sync_serve_roles()


func sync_doubles_sides_from_host(srv_team: int, srv_role: int, rec_role: int, cside: Array) -> void:
	serving_team = srv_team
	serving_role = srv_role
	receiving_role = rec_role
	if cside.size() >= 2 and cside[0] is Array and cside[1] is Array:
		var t0: Array = cside[0]
		var t1: Array = cside[1]
		if t0.size() >= 2 and t1.size() >= 2:
			court_side = [[int(t0[0]), int(t0[1])], [int(t1[0]), int(t1[1])]]


func _sync_serve_roles() -> void:
	var needed_side := get_serve_court_side()
	if not mode.is_doubles():
		court_side[0][0] = needed_side
		court_side[1][0] = needed_side
		serving_role = 0
		receiving_role = 0
		return
	# In Doubles, whoever already stands on needed_side serves & receives diagonally!
	var srv_sides: Array = court_side[serving_team]
	serving_role = 0 if int(srv_sides[0]) == needed_side else 1
	var rec_sides: Array = court_side[1 - serving_team]
	receiving_role = 0 if int(rec_sides[0]) == needed_side else 1


func get_serve_court_side() -> int:
	# BWF Law 9/10/11: Even server score -> RIGHT court (+1), Odd server score -> LEFT court (-1)
	return 1 if (scores[serving_team] % 2 == 0) else -1


func get_world_x_sign(team: int, player_side: int) -> float:
	# Team 0 faces -Z: Right is +X; Team 1 faces +Z: Right is -X
	return float(player_side) if team == 0 else -float(player_side)


func get_player_serve_position(team: int, role: int) -> Vector3:
	var side := int(court_side[team][role])
	var x_sign := get_world_x_sign(team, side)
	var z_sign := 1.0 if team == 0 else -1.0
	var is_srv := (team == serving_team and role == serving_role)
	var is_rec := (team == (1 - serving_team) and role == receiving_role)

	if not mode.is_doubles():
		# Singles: server stands cleanly in right/left box behind short line (Z=3.45), receiver mid-court (Z=4.25)
		var sx := x_sign * (MatchModeData.SINGLES_HALF_WIDTH * 0.44)
		var sz := z_sign * (3.45 if is_srv else 4.25)
		return Vector3(sx, 0.0, sz)

	# Doubles: server stands close to T (Z=2.85), partner covers back (Z=4.90);
	# diagonal receiver stands aggressive (Z=3.15), partner covers rear (Z=4.90)!
	if is_srv:
		return Vector3(x_sign * (MatchModeData.DOUBLES_HALF_WIDTH * 0.30), 0.0, z_sign * 2.85)
	if is_rec:
		return Vector3(x_sign * (MatchModeData.DOUBLES_HALF_WIDTH * 0.44), 0.0, z_sign * 3.15)
	return Vector3(x_sign * (MatchModeData.DOUBLES_HALF_WIDTH * 0.42), 0.0, z_sign * 4.90)


func get_valid_serve_box() -> Dictionary:
	# Exact diagonally opposite receiving service box in world XZ coordinates!
	var needed_side := get_serve_court_side()
	var rec_team := 1 - serving_team
	var x_sign := get_world_x_sign(rec_team, needed_side)
	var w := mode.get_serve_half_width()
	var z_near := MatchModeData.SHORT_SERVICE_LINE
	var z_far := mode.get_serve_back_z()

	var x_min := 0.0 if x_sign > 0.0 else -w
	var x_max := w if x_sign > 0.0 else 0.0
	var z_min := -z_far if rec_team == 1 else z_near
	var z_max := -z_near if rec_team == 1 else z_far
	return {
		"x_min": x_min,
		"x_max": x_max,
		"z_min": z_min,
		"z_max": z_max,
		"center": Vector2((x_min + x_max) * 0.5, (z_min + z_max) * 0.5),
		"receiver_team": rec_team,
	}


func get_player_serve_box(team: int, role: int, inset: float = SERVE_FOOT_MARGIN) -> Dictionary:
	# Official BWF Laws 9.1.2, 10.1, 11.1:
	# - Server & diagonal Receiver must stay strictly inside their respective service courts without touching lines!
	# - Non-serving / non-receiving Doubles partner must stay inside their own half-court boundaries!
	var is_srv := (team == serving_team and role == serving_role)
	var is_rec := (team == (1 - serving_team) and role == receiving_role)
	var w := mode.get_serve_half_width()

	if is_srv or is_rec:
		var side := get_serve_court_side()
		var x_sign := get_world_x_sign(team, side)
		var z_near := MatchModeData.SHORT_SERVICE_LINE + inset
		var z_far := mode.get_serve_back_z() - inset
		var x_min := inset if x_sign > 0.0 else -(w - inset)
		var x_max := (w - inset) if x_sign > 0.0 else -inset
		var z_min := z_near if team == 0 else -z_far
		var z_max := z_far if team == 0 else -z_near
		return {"x_min": x_min, "x_max": x_max, "z_min": z_min, "z_max": z_max, "is_service_box": true}

	# Doubles partner: locked cleanly inside their assigned opposite Left/Right box (never crosses center line!)
	var p_side := int(court_side[team][role])
	var p_x_sign := get_world_x_sign(team, p_side)
	var p_x_min := inset if p_x_sign > 0.0 else -(w - inset)
	var p_x_max := (w - inset) if p_x_sign > 0.0 else -inset
	var p_z_near := MatchModeData.SHORT_SERVICE_LINE + inset
	var p_z_far := mode.court_half_length - inset
	return {
		"x_min": p_x_min,
		"x_max": p_x_max,
		"z_min": p_z_near if team == 0 else -p_z_far,
		"z_max": p_z_far if team == 0 else -p_z_near,
		"is_service_box": false,
	}


func get_server_standing_box() -> Dictionary:
	return get_player_serve_box(serving_team, serving_role)


func on_serve_launched(team: int) -> void:
	phase = Phase.RALLY
	is_serve_flight = true
	last_hitter_team = team


func on_shuttle_hit(team: int) -> void:
	if is_serve_flight and team != serving_team:
		# Receiver returned the serve -> full rally boundaries now active!
		is_serve_flight = false
	last_hitter_team = team


func is_landing_in_bounds(ground_pos: Vector3) -> bool:
	if is_serve_flight:
		return _classify_serve_landing(ground_pos) == &"IN"
	var w := mode.get_rally_half_width()
	return absf(ground_pos.x) <= w + LINE_TOLERANCE and absf(ground_pos.z) <= mode.court_half_length + LINE_TOLERANCE


func _classify_serve_landing(ground_pos: Vector3) -> StringName:
	var box := get_valid_serve_box()
	var rec_team: int = int(box["receiver_team"])
	var landed_team := 0 if ground_pos.z > 0.0 else 1
	if landed_team != rec_team:
		return &"NET"

	var abs_z := absf(ground_pos.z)
	var abs_x := absf(ground_pos.x)
	var w := mode.get_serve_half_width()
	var z_far := mode.get_serve_back_z()

	if abs_z < MatchModeData.SHORT_SERVICE_LINE - LINE_TOLERANCE:
		return &"SHORT"
	if abs_z > z_far + LINE_TOLERANCE:
		return &"LONG_DOUBLES" if mode.is_doubles() else &"OUT"
	if abs_x > w + LINE_TOLERANCE:
		return &"OUT"
	if ground_pos.x < float(box["x_min"]) - LINE_TOLERANCE or ground_pos.x > float(box["x_max"]) + LINE_TOLERANCE:
		return &"WRONG_BOX"
	return &"IN"


func on_shuttle_under_net() -> void:
	# BWF Law 13.3.2: Shuttle fails to pass over the net (passes under net) -> immediate fault!
	if phase != Phase.RALLY:
		return
	var fault_team := last_hitter_team if last_hitter_team >= 0 else serving_team
	is_serve_flight = false
	_award_point(1 - fault_team, "DƯỚI LƯỚI")


func on_shuttle_grounded(ground_pos: Vector3, hit_net: bool = false) -> void:
	if phase != Phase.RALLY:
		return

	if is_serve_flight:
		var verdict := _classify_serve_landing(ground_pos)
		is_serve_flight = false
		if verdict == &"IN":
			_award_point(serving_team, "ACE +1")
		else:
			var label := "OUT"
			match verdict:
				&"SHORT":
					label = "NGẮN!"
				&"WRONG_BOX":
					label = "SAI Ô GIAO"
				&"LONG_DOUBLES":
					label = "OUT (ĐÔI)"
				&"NET":
					label = "LƯỚI"
			_award_point(1 - serving_team, label)
		return

	var w := mode.get_rally_half_width()
	var in_court := absf(ground_pos.x) <= w + LINE_TOLERANCE and absf(ground_pos.z) <= mode.court_half_length + LINE_TOLERANCE
	var landed_side := 0 if ground_pos.z > 0.0 else 1

	if not in_court:
		var winner := 1 - last_hitter_team if last_hitter_team >= 0 else (1 - landed_side)
		var out_reason := "LƯỚI" if (hit_net and landed_side == last_hitter_team) else "OUT"
		_award_point(winner, out_reason)
		return

	var winner_in := 1 - landed_side
	var reason := "+1" if winner_in == last_hitter_team else "LƯỚI"
	_award_point(winner_in, reason)


func _award_point(winner_team: int, reason: String) -> void:
	var prev_server := serving_team
	scores[winner_team] += 1
	last_point_winner = winner_team
	last_point_reason = reason

	# Official BWF Doubles Rotation Rule (Law 11):
	if mode.is_doubles():
		if winner_team == prev_server:
			# Serving team won rally -> ONLY serving team swaps Left/Right service courts!
			court_side[winner_team][0] = -int(court_side[winner_team][0])
			court_side[winner_team][1] = -int(court_side[winner_team][1])
		else:
			# Receiving team won rally -> service over, NEITHER team swaps boxes!
			serving_team = winner_team
	else:
		serving_team = winner_team
	_sync_serve_roles()

	# Official BWF Scoring: 21 points, win by 2 at 20-20, cap at 30 (29-29 -> 30 wins)!
	var high := maxi(scores[0], scores[1])
	var low := mini(scores[0], scores[1])
	var won_set := (high >= mode.max_point_cap) or (high >= mode.points_to_win and (high - low) >= mode.win_by_margin)

	if won_set:
		sets[winner_team] += 1
		last_set_winner = winner_team
		if sets[winner_team] >= mode.sets_to_win:
			phase = Phase.MATCH_OVER
			phase_timer = 3.2
		else:
			phase = Phase.SET_OVER
			phase_timer = 2.2
	else:
		phase = Phase.POINT_SCORED
		phase_timer = 1.45


func get_drama_state() -> Dictionary:
	if phase == Phase.SET_OVER or phase == Phase.MATCH_OVER:
		return {"kind": &"none", "team": -1, "label": ""}
	var s0 := scores[0]
	var s1 := scores[1]
	var ptw := mode.points_to_win
	var cap := mode.max_point_cap
	# Sudden-death cap point (e.g. 29-29 -> next point wins!)
	if s0 == cap - 1 and s1 == cap - 1:
		var is_mp := sets[0] >= mode.sets_to_win - 1 or sets[1] >= mode.sets_to_win - 1
		return {"kind": &"match_point" if is_mp else &"set_point", "team": -1, "label": "🔥 ĐIỂM QUYẾT ĐỊNH!" if is_mp else "🔥 SUDDEN DEATH!"}
	# Deuce (tied at points_to_win - 1 or higher!)
	if s0 == s1 and s0 >= ptw - 1:
		return {"kind": &"deuce", "team": -1, "label": "⚡ DEUCE %d - %d!" % [s0, s1]}
	# Check if either team is 1 point from winning this set / match!
	for t: int in [0, 1]:
		var my_s := scores[t]
		var op_s := scores[1 - t]
		var next_wins := (my_s + 1 >= cap) or (my_s + 1 >= ptw and (my_s + 1 - op_s) >= mode.win_by_margin)
		if next_wins:
			var is_match_pt := sets[t] >= mode.sets_to_win - 1
			return {
				"kind": &"match_point" if is_match_pt else &"set_point",
				"team": t,
				"label": "🏆 MATCH POINT!" if is_match_pt else "🔥 SET POINT!",
			}
	return {"kind": &"none", "team": -1, "label": ""}
