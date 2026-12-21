extends Node

# Autoload: TournamentManager — 8-Hero Knockout Grand Slam Cup (Quarterfinal -> Semifinal -> Grand Final)

signal tournament_updated

const ROUND_NAMES: Array[String] = ["TỨ KẾT", "BÁN KẾT", "CHUNG KẾT", "VÔ ĐỊCH"]
const ROUND_COURTS: Array[String] = ["indoor_maple", "kyoto_sakura", "cyber_dome"]
const ROUND_DIFFS: Array[String] = ["easy", "normal", "pro"]
const ROUND_POINTS: Array[int] = [7, 9, 11]

var is_active: bool = false
var current_round: int = 0 # 0=QF, 1=SF, 2=Final, 3=Finished
var player_eliminated: bool = false
var player_champion: bool = false

# 8 seeds: each {is_player, name, outfit_id, racket_id, power}
var seeds: Array[Dictionary] = []
# rounds[r] = Array of matches: {a: Dict, b: Dict, winner_side: int (-1/0/1), score_text: String}
var rounds: Array = [[], [], []]


func start_new_cup() -> void:
	is_active = true
	current_round = 0
	player_eliminated = false
	player_champion = false
	seeds.clear()

	var player_outfit := ProfileStore.get_equipped_outfit_id()
	var player_racket := ProfileStore.get_equipped_racket_id()
	var player_name := str(ProfileStore.data.get("display_name", "YunaPlayer"))
	var boss_outfit := "nova_sora" if player_outfit == "emperor_kuro" else "emperor_kuro"

	var pool: Array[String] = []
	for oid: String in HeroSkillDB.HERO_ORDER:
		if oid != player_outfit and oid != boss_outfit:
			pool.append(oid)
	pool.shuffle()

	var all_rackets := CatalogDB.racket_order
	# Seed 0 = Player
	seeds.append({
		"is_player": true,
		"name": player_name,
		"outfit_id": player_outfit,
		"racket_id": player_racket,
		"power": 95,
	})

	# Seeds 1..6 = 6 unique Rival Heroes
	for i: int in range(6):
		var oid := pool[i % pool.size()]
		var sk := HeroSkillDB.get_skill_for_outfit(oid)
		var rk_id := all_rackets[(i + 1) % all_rackets.size()] if not all_rackets.is_empty() else "aero_swift"
		seeds.append({
			"is_player": false,
			"name": str(sk.get("hero_name", "Rival")),
			"outfit_id": oid,
			"racket_id": rk_id,
			"power": 62 + i * 5,
		})

	# Seed 7 = Grand Final Boss (opposite side of bracket!)
	var boss_sk := HeroSkillDB.get_skill_for_outfit(boss_outfit)
	seeds.append({
		"is_player": false,
		"name": str(boss_sk.get("hero_name", "Emperor Kuro")),
		"outfit_id": boss_outfit,
		"racket_id": "imperial_phoenix",
		"power": 98,
	})

	# Build 4 Quarterfinal pairs: (0 vs 1), (2 vs 3), (4 vs 5), (6 vs 7)
	rounds = [[], [], []]
	for m: int in range(4):
		rounds[0].append({
			"a": seeds[m * 2],
			"b": seeds[m * 2 + 1],
			"winner_side": -1,
			"score_text": "",
		})
	for m: int in range(2):
		rounds[1].append({"a": {}, "b": {}, "winner_side": -1, "score_text": ""})
	rounds[2].append({"a": {}, "b": {}, "winner_side": -1, "score_text": ""})
	tournament_updated.emit()


func ensure_cup_ready() -> void:
	if not is_active or seeds.is_empty():
		start_new_cup()


func get_player_current_match() -> Dictionary:
	if not is_active or player_eliminated or player_champion or current_round > 2:
		return {}
	var r_matches: Array = rounds[current_round]
	for m in r_matches:
		var md := m as Dictionary
		if bool((md.get("a", {}) as Dictionary).get("is_player", false)) or bool((md.get("b", {}) as Dictionary).get("is_player", false)):
			return md
	return {}


func get_next_match_config() -> Dictionary:
	ensure_cup_ready()
	var pm := get_player_current_match()
	if pm.is_empty():
		return {}
	var a := pm["a"] as Dictionary
	var b := pm["b"] as Dictionary
	var opp := b if bool(a.get("is_player", false)) else a
	return {
		"round_idx": current_round,
		"round_name": ROUND_NAMES[clampi(current_round, 0, 2)],
		"opponent_name": str(opp.get("name", "Đối Thủ")),
		"opponent_outfit": str(opp.get("outfit_id", "striker_blue")),
		"opponent_racket": str(opp.get("racket_id", "aero_swift")),
		"court_id": ROUND_COURTS[clampi(current_round, 0, ROUND_COURTS.size() - 1)],
		"ai_diff": ROUND_DIFFS[clampi(current_round, 0, ROUND_DIFFS.size() - 1)],
		"match_points": ROUND_POINTS[clampi(current_round, 0, ROUND_POINTS.size() - 1)],
	}


func report_player_match_result(won: bool, score_home: int, score_away: int) -> Dictionary:
	if not is_active or current_round > 2:
		return {"coins_bonus": 0, "xp_bonus": 0, "champion": false}

	var r_matches: Array = rounds[current_round]
	var winners: Array[Dictionary] = []

	for i: int in range(r_matches.size()):
		var md := r_matches[i] as Dictionary
		var a := md["a"] as Dictionary
		var b := md["b"] as Dictionary
		var a_is_player := bool(a.get("is_player", false))
		var b_is_player := bool(b.get("is_player", false))
		if a_is_player or b_is_player:
			var win_side := (0 if won else 1) if a_is_player else (1 if won else 0)
			md["winner_side"] = win_side
			md["score_text"] = "%d - %d" % [score_home, score_away] if a_is_player else "%d - %d" % [score_away, score_home]
			winners.append(a if win_side == 0 else b)
		else:
			# Simulate AI vs AI match cleanly with slight skill power bias
			var pa := int(a.get("power", 70)) + randi_range(-10, 10)
			var pb := int(b.get("power", 70)) + randi_range(-10, 10)
			var win_side := 0 if pa >= pb else 1
			var pts_win := ROUND_POINTS[clampi(current_round, 0, 2)]
			var pts_lose := randi_range(maxi(2, pts_win - 5), pts_win - 2)
			md["winner_side"] = win_side
			md["score_text"] = "%d - %d" % [pts_win, pts_lose] if win_side == 0 else "%d - %d" % [pts_lose, pts_win]
			winners.append(a if win_side == 0 else b)

	# Populate next round bracket slots
	if current_round < 2:
		var next_matches: Array = rounds[current_round + 1]
		for j: int in range(next_matches.size()):
			var nmd := next_matches[j] as Dictionary
			if j * 2 + 1 < winners.size():
				nmd["a"] = winners[j * 2]
				nmd["b"] = winners[j * 2 + 1]

	var coins_bonus := 0
	var xp_bonus := 0
	if not won:
		player_eliminated = true
		coins_bonus = 40 + current_round * 35
		xp_bonus = 50 + current_round * 40
	else:
		if current_round == 2:
			player_champion = true
			current_round = 3
			coins_bonus = 350
			xp_bonus = 400
			ProfileStore.grant_bonus_rewards(coins_bonus, xp_bonus, true)
			ProfileStore.unlock_achievement("cup_champion")
		else:
			current_round += 1
			coins_bonus = 60 + current_round * 40
			xp_bonus = 80 + current_round * 45
			ProfileStore.grant_bonus_rewards(coins_bonus, xp_bonus, false)

	tournament_updated.emit()
	return {
		"coins_bonus": coins_bonus,
		"xp_bonus": xp_bonus,
		"champion": player_champion,
		"eliminated": player_eliminated,
		"next_round": current_round,
	}
