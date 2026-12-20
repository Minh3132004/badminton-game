class_name MatchModeData
extends Resource

# Sleek Vertical BWF Badminton Court Dimensions (2.15:1 Length:Width ratio, exact 85% Singles:Doubles ratio!):
const SINGLES_HALF_WIDTH: float = 2.85        # Inner singles sidelines (5.70m wide — 85% of doubles width!)
const DOUBLES_HALF_WIDTH: float = 3.35        # Outer doubles sidelines (6.70m wide — sleek & roomy for 2v2!)
const SHORT_SERVICE_LINE: float = 2.12        # Short service line from net
const DOUBLES_LONG_SERVICE_LINE: float = 6.38 # Back service line for doubles only
const BACK_BOUNDARY_LINE: float = 7.20        # Full court half-length (14.40m total!)

@export var mode_id: StringName = &"1v1"
@export var display_name: String = "1v1 Đơn"
@export var players_per_team: int = 1
@export var court_half_length: float = BACK_BOUNDARY_LINE
@export var court_half_width: float = DOUBLES_HALF_WIDTH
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
	# 2v2 Doubles default Right (+1) / Left (-1) formation
	return [
		Vector3(1.55 * s, 0.0, s * 3.80),
		Vector3(-1.55 * s, 0.0, s * 3.80),
	]
