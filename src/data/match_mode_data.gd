class_name MatchModeData
extends Resource

# Sleek Vertical BWF Badminton Court Dimensions (1v1 stays crisp & compact; 2v2 opens up wide & roomy for 4 players!):
const SINGLES_HALF_WIDTH: float = 2.85        # Inner singles sidelines (5.70m wide)
const SINGLES_OUTER_HALF_WIDTH: float = 3.35  # 1v1 outer court mat (6.70m wide including tramlines)
const DOUBLES_HALF_WIDTH: float = 3.85        # 2v2 wide doubles sidelines (7.70m wide — roomy & clear for 4 players!)
const SHORT_SERVICE_LINE: float = 2.12        # Short service line from net
const DOUBLES_LONG_SERVICE_LINE: float = 6.38 # Back service line for doubles only
const BACK_BOUNDARY_LINE: float = 7.20        # Full court half-length (14.40m total!)

@export var mode_id: StringName = &"1v1"
@export var display_name: String = "1v1 Đơn"
@export var players_per_team: int = 1:
	set(v):
		players_per_team = v
		court_half_width = DOUBLES_HALF_WIDTH if v >= 2 else SINGLES_OUTER_HALF_WIDTH
@export var court_half_length: float = BACK_BOUNDARY_LINE
@export var court_half_width: float = SINGLES_OUTER_HALF_WIDTH
@export var points_to_win: int = 21          # Official BWF: 21 points per set
@export var win_by_margin: int = 2           # Official BWF: win by 2 at 20-20 deuce
@export var max_point_cap: int = 30          # Official BWF: sudden death at 29-29 -> 30 wins!
@export var sets_to_win: int = 2             # Official BWF: Best of 3 sets (first to 2 sets)


func is_doubles() -> bool:
	return players_per_team >= 2


func get_rally_half_width() -> float:
	# BWF Singles = Long & Narrow (2.59m), Doubles = Long & Wide (3.05m)
	return DOUBLES_HALF_WIDTH if is_doubles() else SINGLES_HALF_WIDTH


func get_serve_half_width() -> float:
	return DOUBLES_HALF_WIDTH if is_doubles() else SINGLES_HALF_WIDTH


func get_serve_back_z() -> float:
	# BWF Singles Serve = Long & Narrow (6.70m), Doubles Serve = Short & Wide (5.94m)!
	return DOUBLES_LONG_SERVICE_LINE if is_doubles() else BACK_BOUNDARY_LINE


func get_spawn_positions(team: int) -> Array[Vector3]:
	var s := 1.0 if team == 0 else -1.0
	if not is_doubles():
		return [Vector3(0.0, 0.0, s * 3.85)]
	# 2v2 Doubles default Right (+1) / Left (-1) formation (spaced cleanly across wide 7.70m court)
	return [
		Vector3(1.85 * s, 0.0, s * 3.85),
		Vector3(-1.85 * s, 0.0, s * 3.85),
	]
