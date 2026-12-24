extends Node

# Autoload: TournamentManager — 8-Hero Knockout Grand Slam Cup (DB-Configured Rules & Cloud-Persisted Bracket!)

signal tournament_updated

const TOURNAMENT_CACHE_PATH := "user://badminton_tournament.json"

var ROUND_NAMES: Array[String] = ["TỨ KẾT", "BÁN KẾT", "CHUNG KẾT", "VÔ ĐỊCH"]
var ROUND_COURTS: Array[String] = ["indoor_maple", "kyoto_sakura", "cyber_dome"]
var ROUND_DIFFS: Array[String] = ["easy", "normal", "pro"]
var ROUND_POINTS: Array[int] = [7, 9, 11]

var is_active: bool = false
var current_round: int = 0 # 0=QF, 1=SF, 2=Final, 3=Finished
var player_eliminated: bool = false
var player_champion: bool = false
var cup_uid: String = ""

# 8 seeds: each {is_player, name, outfit_id, racket_id, power}
var seeds: Array[Dictionary] = []
# rounds[r] = Array of matches: {a: Dict, b: Dict, winner_side: int (-1/0/1), score_text: String}
var rounds: Array = [[], [], []]


func _ready() -> void:
	if CatalogDB != null:
		apply_bootstrap_cfg(CatalogDB.tournament_cfg)
		if not CatalogDB.catalog_synced.is_connected(_on_catalog_synced):
			CatalogDB.catalog_synced.connect(_on_catalog_synced)
	_load_local_cache()


func _on_catalog_synced() -> void:
	if CatalogDB != null:
		apply_bootstrap_cfg(CatalogDB.tournament_cfg)


func apply_bootstrap_cfg(cfg: Dictionary) -> void:
	if cfg.is_empty():
		return
	if cfg.has("round_names") and cfg["round_names"] is Array and not (cfg["round_names"] as Array).is_empty():
		ROUND_NAMES.clear()
		for v in (cfg["round_names"] as Array):
			ROUND_NAMES.append(str(v))
	if cfg.has("round_courts") and cfg["round_courts"] is Array and not (cfg["round_courts"] as Array).is_empty():
		ROUND_COURTS.clear()
		for v in (cfg["round_courts"] as Array):
			ROUND_COURTS.append(str(v))
	if cfg.has("round_diffs") and cfg["round_diffs"] is Array and not (cfg["round_diffs"] as Array).is_empty():
		ROUND_DIFFS.clear()
		for v in (cfg["round_diffs"] as Array):
			ROUND_DIFFS.append(str(v))
	if cfg.has("round_points") and cfg["round_points"] is Array and not (cfg["round_points"] as Array).is_empty():
		ROUND_POINTS.clear()
		for v in (cfg["round_points"] as Array):
			ROUND_POINTS.append(int(v))


func serialize_state() -> Dictionary:
	return {
		"cup_uid": cup_uid,
		"is_active": is_active,
		"current_round": current_round,
		"player_eliminated": player_eliminated,
		"player_champion": player_champion,
		"seeds": seeds,
		"rounds": rounds,
	}


func deserialize_state(st: Dictionary) -> bool:
	if st.is_empty() or not bool(st.get("is_active", false)):
		return false
	var raw_seeds: Variant = st.get("seeds", null)
	var raw_rounds: Variant = st.get("rounds", null)
	if not (raw_seeds is Array) or (raw_seeds as Array).size() < 8:
		return false
	if not (raw_rounds is Array) or (raw_rounds as Array).size() < 3:
		return false
	cup_uid = str(st.get("cup_uid", "cup-%d" % int(Time.get_unix_time_from_system())))
	is_active = true
	current_round = clampi(int(st.get("current_round", 0)), 0, 3)
	player_eliminated = bool(st.get("player_eliminated", false))
	player_champion = bool(st.get("player_champion", false))
	seeds.clear()
	for s in (raw_seeds as Array):
		if s is Dictionary:
			seeds.append((s as Dictionary).duplicate(true))
	rounds = (raw_rounds as Array).duplicate(true)
	return true


func _save_local_cache() -> void:
	var tmp_path := TOURNAMENT_CACHE_PATH + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(serialize_state()))
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(TOURNAMENT_CACHE_PATH))


func _load_local_cache() -> void:
	if not FileAccess.file_exists(TOURNAMENT_CACHE_PATH):
		return
	var f := FileAccess.open(TOURNAMENT_CACHE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		deserialize_state(parsed as Dictionary)


func reset_local_cache() -> void:
	is_active = false
	current_round = 0
	player_eliminated = false
	player_champion = false
	cup_uid = ""
	seeds.clear()
	rounds = [[], [], []]
	if FileAccess.file_exists(TOURNAMENT_CACHE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TOURNAMENT_CACHE_PATH))
	tournament_updated.emit()


func sync_from_server() -> void:
	if ProfileStore == null or not ProfileStore.is_online:
		return
	var res := await BackendClient.fetch_tournament_state()
	if res["ok"] and res["data"] is Dictionary:
		var d := res["data"] as Dictionary
		if bool(d.get("has_state", false)) and d.get("state") is Dictionary:
			if deserialize_state(d["state"] as Dictionary):
				_save_local_cache()
				tournament_updated.emit()


func _sync_state_to_server() -> void:
	if ProfileStore == null or not ProfileStore.is_online:
		return
	await BackendClient.save_tournament_state(serialize_state())


func _sync_reward_to_server(round_idx: int, won: bool, is_champ: bool, claim_uid: String, st: Dictionary) -> void:
	if ProfileStore == null or not ProfileStore.is_online:
		return
	var res := await BackendClient.claim_tournament_reward(round_idx, won, is_champ, claim_uid, st)
	if res["ok"] and res["data"] is Dictionary:
		var srv_prof: Variant = (res["data"] as Dictionary).get("profile", null)
		if srv_prof is Dictionary:
			ProfileStore.apply_tournament_reward_profile(srv_prof as Dictionary)


func start_new_cup() -> void:
	is_active = true
	current_round = 0
	player_eliminated = false
	player_champion = false
	cup_uid = "cup-%d-%06x" % [int(Time.get_unix_time_from_system()), randi() & 0xFFFFFF]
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
	_save_local_cache()
	if ProfileStore != null and ProfileStore.is_online:
		_sync_state_to_server()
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
		"round_name": ROUND_NAMES[clampi(current_round, 0, ROUND_NAMES.size() - 1)],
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

	var played_round := current_round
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
			var pa := int(a.get("power", 70)) + randi_range(-10, 10)
			var pb := int(b.get("power", 70)) + randi_range(-10, 10)
			var win_side := 0 if pa >= pb else 1
			var pts_win := ROUND_POINTS[clampi(current_round, 0, ROUND_POINTS.size() - 1)]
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

	var tcfg: Dictionary = CatalogDB.tournament_cfg if CatalogDB != null else {}
	var coins_bonus := 0
	var xp_bonus := 0
	if not won:
		player_eliminated = true
		coins_bonus = int(tcfg.get("elim_base_coins", 40)) + played_round * int(tcfg.get("elim_per_round_coins", 35))
		xp_bonus = int(tcfg.get("elim_base_xp", 50)) + played_round * int(tcfg.get("elim_per_round_xp", 40))
		ProfileStore.grant_bonus_rewards(coins_bonus, xp_bonus, false)
	else:
		if played_round == 2:
			player_champion = true
			current_round = 3
			coins_bonus = int(tcfg.get("champion_coins", 350))
			xp_bonus = int(tcfg.get("champion_xp", 400))
			ProfileStore.grant_bonus_rewards(coins_bonus, xp_bonus, true)
			ProfileStore.unlock_achievement("cup_champion")
		else:
			current_round += 1
			coins_bonus = int(tcfg.get("advance_base_coins", 60)) + current_round * int(tcfg.get("advance_per_round_coins", 40))
			xp_bonus = int(tcfg.get("advance_base_xp", 80)) + current_round * int(tcfg.get("advance_per_round_xp", 45))
			ProfileStore.grant_bonus_rewards(coins_bonus, xp_bonus, false)

	_save_local_cache()
	if ProfileStore != null and ProfileStore.is_online:
		var cid := "%s:r%d" % [cup_uid if cup_uid != "" else "cup", played_round]
		_sync_reward_to_server(played_round, won, player_champion, cid, serialize_state())

	tournament_updated.emit()
	return {
		"coins_bonus": coins_bonus,
		"xp_bonus": xp_bonus,
		"champion": player_champion,
		"eliminated": player_eliminated,
		"next_round": current_round,
	}
