extends Node

# Autoload: ProfileStore — Account-Authenticated Cloud Profile + Full DB Sync (Achievements, Trophies, Peak Speed, Economy)
signal profile_updated
signal status_changed(status_text: String, online: bool)
signal auth_state_changed(is_logged_in: bool, username: String)
signal account_banned_notice(reason: String)
signal achievement_unlocked(ach: Dictionary)
signal match_report_applied(mmr_delta: int, mmr_after: int, is_ranked: bool)

const GUEST_SAVE_PATH := "user://badminton_guest_profile.json"
const ACCOUNT_CACHE_PATH := "user://badminton_account_cache.json"
const SEED_PATH := "res://data/game_bootstrap_seed.json"

static var GUEST_START_COINS: int = 200
static var ACHIEVEMENT_DEFS: Array[Dictionary] = []
static var RANK_TIERS: Array[Dictionary] = []
static var _defs_initialized: bool = false


static func _static_init() -> void:
	_ensure_static_defs()


static func _ensure_static_defs() -> void:
	if _defs_initialized and not RANK_TIERS.is_empty():
		return
	var f := FileAccess.open(SEED_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		var d := parsed as Dictionary
		_apply_static_defs(
			d.get("rank_tiers", []) as Array if d.get("rank_tiers") is Array else [],
			d.get("achievement_defs", []) as Array if d.get("achievement_defs") is Array else [],
			d.get("economy", {}) as Dictionary if d.get("economy") is Dictionary else {}
		)


static func _apply_static_defs(rank_tiers_arr: Array, ach_defs_arr: Array, econ: Dictionary) -> void:
	if econ.has("guest_start_coins"):
		GUEST_START_COINS = int(econ["guest_start_coins"])
	if not rank_tiers_arr.is_empty():
		RANK_TIERS.clear()
		for rv in rank_tiers_arr:
			if rv is Dictionary:
				var r := (rv as Dictionary).duplicate(true)
				var raw_max: Variant = r.get("max_mmr", -1)
				r["max_mmr"] = -1 if raw_max == null else int(raw_max)
				if r.has("color") and r["color"] is Color:
					pass
				else:
					r["color"] = Color.from_string(str(r.get("color_hex", "#ffffff")), Color.WHITE)
				RANK_TIERS.append(r)
	if not ach_defs_arr.is_empty():
		ACHIEVEMENT_DEFS.clear()
		for av in ach_defs_arr:
			if av is Dictionary:
				ACHIEVEMENT_DEFS.append((av as Dictionary).duplicate(true))
	_defs_initialized = true


func apply_bootstrap_defs(rank_tiers_arr: Array, ach_defs_arr: Array, econ: Dictionary) -> void:
	_apply_static_defs(rank_tiers_arr, ach_defs_arr, econ)
	_ensure_expanded_defaults()
	profile_updated.emit()


static func get_rank_tier(mmr: int) -> Dictionary:
	_ensure_static_defs()
	if RANK_TIERS.is_empty():
		return {"id": "bronze", "name": "ĐỒNG", "badge": "🥉 ĐỒNG", "min_mmr": 0, "max_mmr": -1, "range_text": "0+", "color": Color(0.90, 0.58, 0.34), "next_mmr": -1, "next_badge": "", "next_name": ""}
	var idx := 0
	for i: int in range(RANK_TIERS.size()):
		if mmr >= int(RANK_TIERS[i]["min_mmr"]):
			idx = i
	var out: Dictionary = RANK_TIERS[idx].duplicate(true)
	if idx + 1 < RANK_TIERS.size():
		out["next_mmr"] = int(RANK_TIERS[idx + 1]["min_mmr"])
		out["next_badge"] = str(RANK_TIERS[idx + 1]["badge"])
		out["next_name"] = str(RANK_TIERS[idx + 1]["name"])
	else:
		out["next_mmr"] = -1
		out["next_badge"] = ""
		out["next_name"] = ""
	return out


var is_online: bool = false
var is_logged_in: bool = false
var username: String = ""
var account_id: String = ""
var account_role: String = "player"
var connection_status: String = "CONNECTING TO CLOUD..."

var data: Dictionary = {}

var _match_smashes: int = 0
var _match_drops: int = 0
var _match_peak_speed: int = 0
var _match_start_unix: int = 0
var _match_uid: String = ""
var _save_dirty: bool = false
var _save_timer: float = 0.0


func _make_default_guest_data() -> Dictionary:
	var econ: Dictionary = CatalogDB.economy if CatalogDB != null else {}
	var du: Dictionary = CatalogDB.default_unlocked if CatalogDB != null else {}
	return {
		"player_id": "",
		"display_name": "Khách",
		"level": 1,
		"xp": 0,
		"coins": int(econ.get("guest_start_coins", GUEST_START_COINS)),
		"mmr": 1000,
		"mmr_2v2": 1000,
		"stats": {"matches_played": 0, "wins": 0, "losses": 0, "smashes": 0, "drops": 0, "trophies": 0, "peak_speed_kmh": 0},
		"achievements": {},
		"equipped": {
			"outfit_id": str(econ.get("default_outfit_id", "blaze_red")),
			"racket_id": str(econ.get("default_racket_id", "solar_flame")),
			"court_id": str(econ.get("default_court_id", "christmas_concert")),
		},
		"unlocked": {
			"outfits": (du.get("outfits", []) as Array).duplicate() if du.get("outfits") is Array else [],
			"rackets": (du.get("rackets", []) as Array).duplicate() if du.get("rackets") is Array else [],
			"courts": (du.get("courts", []) as Array).duplicate() if du.get("courts") is Array else [],
		},
	}


func _ready() -> void:
	if CatalogDB != null:
		_apply_static_defs(CatalogDB.rank_tiers, CatalogDB.achievement_defs, CatalogDB.economy)
		if not CatalogDB.catalog_synced.is_connected(_on_catalog_synced):
			CatalogDB.catalog_synced.connect(_on_catalog_synced)
	data = _make_default_guest_data()
	if UserSettings.is_logged_in and UserSettings.auth_token != "":
		is_logged_in = true
		username = UserSettings.account_username
		account_id = UserSettings.account_id
		account_role = UserSettings.account_role
		BackendClient.access_token = UserSettings.auth_token
		_load_offline_profile(ACCOUNT_CACHE_PATH)
	else:
		_load_offline_profile(GUEST_SAVE_PATH)
	_ensure_expanded_defaults()
	BackendClient.account_banned.connect(_on_backend_banned)
	if DisplayServer.get_name() != "headless":
		call_deferred("sync_from_server")


func _on_catalog_synced() -> void:
	if CatalogDB != null:
		apply_bootstrap_defs(CatalogDB.rank_tiers, CatalogDB.achievement_defs, CatalogDB.economy)


func _process(delta: float) -> void:
	if _save_dirty:
		_save_timer -= delta
		if _save_timer <= 0.0:
			_save_dirty = false
			_save_offline_profile()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if _save_dirty:
			_save_dirty = false
			_save_offline_profile()


func _exit_tree() -> void:
	if _save_dirty:
		_save_dirty = false
		_save_offline_profile()


func _schedule_save(delay: float = 0.45) -> void:
	_save_dirty = true
	_save_timer = delay


func _on_backend_banned(reason: String) -> void:
	_clear_local_auth()
	account_banned_notice.emit(reason)


func _clear_local_auth() -> void:
	is_logged_in = false
	username = ""
	account_id = ""
	account_role = "player"
	BackendClient.access_token = ""
	UserSettings.clear_auth_session()
	if FileAccess.file_exists(ACCOUNT_CACHE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ACCOUNT_CACHE_PATH))
	data = _make_default_guest_data()
	_load_offline_profile(GUEST_SAVE_PATH)
	_ensure_expanded_defaults()
	var tm := get_node_or_null("/root/TournamentManager")
	if tm != null and tm.has_method("reset_local_cache"):
		tm.reset_local_cache()
	auth_state_changed.emit(false, "")
	profile_updated.emit()


func _ensure_expanded_defaults() -> void:
	if not data.has("achievements") or not (data["achievements"] is Dictionary):
		data["achievements"] = {}
	var stats: Dictionary = data.get("stats", {})
	if not stats.has("trophies"):
		stats["trophies"] = 0
	if not stats.has("peak_speed_kmh"):
		stats["peak_speed_kmh"] = 0
	data["stats"] = stats

	var du: Dictionary = CatalogDB.default_unlocked if CatalogDB != null else {}
	var unlocked: Dictionary = data.get("unlocked", {})
	for cat: String in ["outfits", "rackets", "courts"]:
		var cur_list: Array = unlocked.get(cat, [])
		var def_list: Array = du.get(cat, []) if du.get(cat) is Array else []
		for iid_v in def_list:
			var iid := str(iid_v)
			if iid != "" and not cur_list.has(iid):
				cur_list.append(iid)
		unlocked[cat] = cur_list
	data["unlocked"] = unlocked

	if not bool(data.get("xmas_concert_featured_v24", false)):
		data["xmas_concert_featured_v24"] = true
		var eq_c: Dictionary = data.get("equipped", {})
		var def_court := str(CatalogDB.economy.get("default_court_id", "christmas_concert")) if CatalogDB != null else "christmas_concert"
		eq_c["court_id"] = def_court
		data["equipped"] = eq_c


func _load_offline_profile(save_path: String = GUEST_SAVE_PATH) -> void:
	if not FileAccess.file_exists(save_path):
		return
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text().strip_edges()
	f.close()
	if txt == "":
		return
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		var d := parsed as Dictionary
		for k: String in ["display_name", "level", "xp", "coins", "mmr", "mmr_2v2", "stats", "achievements", "equipped", "unlocked", "xmas_concert_featured_v24"]:
			if d.has(k):
				data[k] = d[k]


func _save_offline_profile() -> void:
	var target_path := ACCOUNT_CACHE_PATH if is_logged_in else GUEST_SAVE_PATH
	var tmp_path := target_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(target_path))


func _apply_server_profile(srv: Dictionary, authoritative: bool, merge_local_ach: bool = false) -> void:
	if srv.is_empty():
		return
	var missing_ach_ids: Array[String] = []
	data["player_id"] = str(srv.get("player_id", data.get("player_id", "")))
	if authoritative:
		var dn := str(srv.get("display_name", "")).strip_edges()
		if dn != "":
			data["display_name"] = dn
		data["level"] = int(srv.get("level", data.get("level", 1)))
		data["xp"] = int(srv.get("xp", data.get("xp", 0)))
		data["coins"] = int(srv.get("coins", data.get("coins", 1500)))
		data["mmr"] = int(srv.get("mmr", data.get("mmr", 1000)))
		data["mmr_2v2"] = int(srv.get("mmr_2v2", data.get("mmr_2v2", 1000)))
		if srv.has("equipped") and srv["equipped"] is Dictionary:
			data["equipped"] = (srv["equipped"] as Dictionary).duplicate(true)
		if srv.has("unlocked") and srv["unlocked"] is Dictionary:
			data["unlocked"] = (srv["unlocked"] as Dictionary).duplicate(true)
		if srv.has("achievements") and srv["achievements"] is Dictionary:
			var merged_ach: Dictionary = (srv["achievements"] as Dictionary).duplicate(true)
			if merge_local_ach and data.get("achievements") is Dictionary:
				var prev_ach: Dictionary = data["achievements"] as Dictionary
				for ak_v in prev_ach.keys():
					var ak := str(ak_v)
					if bool(prev_ach[ak]) and not bool(merged_ach.get(ak, false)):
						merged_ach[ak] = true
						missing_ach_ids.append(ak)
			data["achievements"] = merged_ach
		if srv.has("stats") and srv["stats"] is Dictionary:
			var local_s: Dictionary = data.get("stats", {})
			var srv_s: Dictionary = srv["stats"] as Dictionary
			for k: String in ["matches_played", "wins", "losses", "smashes", "drops"]:
				local_s[k] = int(srv_s.get(k, local_s.get(k, 0)))
			local_s["trophies"] = maxi(int(local_s.get("trophies", 0)), int(srv_s.get("trophies", 0)))
			local_s["peak_speed_kmh"] = maxi(int(local_s.get("peak_speed_kmh", 0)), int(srv_s.get("peak_speed_kmh", 0)))
			data["stats"] = local_s
	else:
		if int(srv.get("mmr", 1000)) > int(data.get("mmr", 1000)):
			data["mmr"] = int(srv["mmr"])
		if srv.has("achievements") and srv["achievements"] is Dictionary:
			var cur_a: Dictionary = data.get("achievements", {})
			for ak in (srv["achievements"] as Dictionary).keys():
				if bool((srv["achievements"] as Dictionary)[ak]):
					cur_a[str(ak)] = true
			data["achievements"] = cur_a
	_ensure_expanded_defaults()
	_save_offline_profile()
	for mid: String in missing_ach_ids:
		_sync_achievement_to_backend(mid)


func apply_tournament_reward_profile(srv: Dictionary) -> void:
	if srv.is_empty():
		return
	data["level"] = int(srv.get("level", data.get("level", 1)))
	data["xp"] = int(srv.get("xp", data.get("xp", 0)))
	data["coins"] = int(srv.get("coins", data.get("coins", 0)))
	if srv.has("stats") and srv["stats"] is Dictionary:
		var srv_s := srv["stats"] as Dictionary
		var loc_s: Dictionary = data.get("stats", {})
		loc_s["trophies"] = maxi(int(loc_s.get("trophies", 0)), int(srv_s.get("trophies", 0)))
		data["stats"] = loc_s
	_save_offline_profile()
	profile_updated.emit()


func _notify_online_auth_refresh() -> void:
	var om := get_node_or_null("/root/OnlineManager")
	if om != null and om.has_method("refresh_cloud_identity"):
		om.refresh_cloud_identity()
	var tm := get_node_or_null("/root/TournamentManager")
	if tm != null and tm.has_method("sync_from_server"):
		tm.sync_from_server()


func sync_from_server() -> void:
	_set_status("CONNECTING TO CLOUD...", false)
	if UserSettings.is_logged_in and UserSettings.auth_token != "":
		BackendClient.access_token = UserSettings.auth_token
		var me_res := await BackendClient.fetch_me()
		if me_res["ok"]:
			var acc: Variant = me_res["data"].get("account", null)
			if acc is Dictionary:
				var ad := acc as Dictionary
				is_logged_in = true
				username = str(ad.get("username", UserSettings.account_username))
				account_id = str(ad.get("id", UserSettings.account_id))
				account_role = str(ad.get("role", "player"))
				UserSettings.set_auth_session(BackendClient.access_token, username, account_id, account_role)
			_apply_server_profile(me_res["data"].get("profile", {}) as Dictionary, true, true)
			_set_status("ONLINE · @" + username, true)
			auth_state_changed.emit(is_logged_in, username)
			profile_updated.emit()
			_notify_online_auth_refresh()
			return
		elif int(me_res.get("code", 0)) in [401, 403]:
			_clear_local_auth()
		else:
			_set_status("OFFLINE (Chế độ lưu máy)", false)
			profile_updated.emit()
			return

	var auth_res := await BackendClient.authenticate_guest(UserSettings.device_id, str(data.get("display_name", "Khách")))
	if auth_res["ok"]:
		_apply_server_profile(auth_res["data"].get("profile", {}) as Dictionary, false)
		_set_status("ONLINE (Khách)", true)
		profile_updated.emit()
		_notify_online_auth_refresh()
	else:
		_set_status("OFFLINE (Chế độ lưu máy)", false)
		profile_updated.emit()


func register_account(uname: String, password: String, display_name: String) -> Dictionary:
	var res := await BackendClient.register_account(uname, password, display_name, UserSettings.device_id)
	if not res["ok"]:
		return {"ok": false, "error": str(res.get("error", "Đăng ký thất bại"))}
	var d: Dictionary = res["data"]
	var acc: Dictionary = d.get("account", {}) as Dictionary
	var tok := str(d.get("access_token", ""))
	is_logged_in = true
	username = str(acc.get("username", uname))
	account_id = str(acc.get("id", ""))
	account_role = str(acc.get("role", "player"))
	UserSettings.set_auth_session(tok, username, account_id, account_role)
	_apply_server_profile(d.get("profile", {}) as Dictionary, true, true)
	_set_status("ONLINE · @" + username, true)
	auth_state_changed.emit(true, username)
	profile_updated.emit()
	_notify_online_auth_refresh()
	return {"ok": true, "error": ""}


func login_account(uname: String, password: String) -> Dictionary:
	var res := await BackendClient.login_account(uname, password, UserSettings.device_id)
	if not res["ok"]:
		return {"ok": false, "error": str(res.get("error", "Đăng nhập thất bại"))}
	var d: Dictionary = res["data"]
	var acc: Dictionary = d.get("account", {}) as Dictionary
	var tok := str(d.get("access_token", ""))
	is_logged_in = true
	username = str(acc.get("username", uname))
	account_id = str(acc.get("id", ""))
	account_role = str(acc.get("role", "player"))
	UserSettings.set_auth_session(tok, username, account_id, account_role)
	_apply_server_profile(d.get("profile", {}) as Dictionary, true, false)
	_set_status("ONLINE · @" + username, true)
	auth_state_changed.emit(true, username)
	profile_updated.emit()
	_notify_online_auth_refresh()
	return {"ok": true, "error": ""}


func logout_account(all_devices: bool = false) -> void:
	if is_online and is_logged_in:
		await BackendClient.logout_account(all_devices)
	_clear_local_auth()
	await sync_from_server()


func change_password(current_pw: String, new_pw: String) -> Dictionary:
	var res := await BackendClient.change_password(current_pw, new_pw)
	if not res["ok"]:
		return {"ok": false, "error": str(res.get("error", "Đổi mật khẩu thất bại"))}
	var new_tok := str(res["data"].get("access_token", ""))
	if new_tok != "":
		UserSettings.set_auth_session(new_tok, username, account_id, account_role)
		_notify_online_auth_refresh()
	return {"ok": true, "error": ""}


func _set_status(text: String, online: bool) -> void:
	connection_status = text
	is_online = online
	status_changed.emit(text, online)


func get_equipped_outfit_id() -> String:
	var def_id := str(CatalogDB.economy.get("default_outfit_id", "blaze_red")) if CatalogDB != null else "blaze_red"
	return str(data.get("equipped", {}).get("outfit_id", def_id))


func get_equipped_racket_id() -> String:
	var def_id := str(CatalogDB.economy.get("default_racket_id", "solar_flame")) if CatalogDB != null else "solar_flame"
	return str(data.get("equipped", {}).get("racket_id", def_id))


func get_equipped_court_id() -> String:
	var def_id := str(CatalogDB.economy.get("default_court_id", "christmas_concert")) if CatalogDB != null else "christmas_concert"
	return str(data.get("equipped", {}).get("court_id", def_id))


func owns_item(category: String, item_id: String) -> bool:
	var list: Array = data.get("unlocked", {}).get(category, [])
	return list.has(item_id)


func unlock_and_equip(category: String, item_id: String, price: int) -> void:
	var was_owned := owns_item(category, item_id)
	var unlocked: Dictionary = data.get("unlocked", {})
	var list: Array = unlocked.get(category, [])
	if not list.has(item_id):
		var cur_coins := int(data.get("coins", 0))
		if cur_coins < price:
			return
		data["coins"] = cur_coins - price
		list.append(item_id)
		unlocked[category] = list
		data["unlocked"] = unlocked

	var eq: Dictionary = data.get("equipped", {})
	match category:
		"outfits":
			eq["outfit_id"] = item_id
		"rackets":
			eq["racket_id"] = item_id
		"courts":
			eq["court_id"] = item_id
	data["equipped"] = eq
	_schedule_save()
	profile_updated.emit()

	if is_online:
		_sync_locker_to_backend(category, item_id, was_owned)


func _sync_locker_to_backend(category: String, item_id: String, was_owned: bool) -> void:
	var res: Dictionary
	if was_owned:
		res = await BackendClient.equip_item(category, item_id)
	else:
		res = await BackendClient.purchase_item(category, item_id)
	if res["ok"] and res["data"] is Dictionary:
		var srv := res["data"] as Dictionary
		var changed := false
		if srv.has("coins") and int(srv["coins"]) != int(data.get("coins", 0)):
			data["coins"] = int(srv["coins"])
			changed = true
		if not was_owned and srv.has("unlocked") and srv["unlocked"] is Dictionary:
			data["unlocked"] = (srv["unlocked"] as Dictionary).duplicate(true)
			_ensure_expanded_defaults()
			changed = true
		if changed:
			_schedule_save()
			profile_updated.emit()


func unlock_achievement(ach_id: String) -> bool:
	var achs: Dictionary = data.get("achievements", {})
	if bool(achs.get(ach_id, false)):
		return false
	for def: Dictionary in ACHIEVEMENT_DEFS:
		if str(def["id"]) == ach_id:
			achs[ach_id] = true
			data["achievements"] = achs
			var reward := int(def.get("reward_coins", 100))
			data["coins"] = int(data.get("coins", 0)) + reward
			_save_offline_profile()
			achievement_unlocked.emit(def)
			profile_updated.emit()
			if is_online:
				_sync_achievement_to_backend(ach_id)
			return true
	return false


func _sync_achievement_to_backend(ach_id: String) -> void:
	var res := await BackendClient.unlock_achievement(ach_id)
	if res["ok"] and res["data"] is Dictionary:
		var srv_prof: Variant = (res["data"] as Dictionary).get("profile", null)
		if srv_prof is Dictionary:
			var sp := srv_prof as Dictionary
			if sp.has("coins"):
				data["coins"] = int(sp["coins"])
			if sp.has("achievements") and sp["achievements"] is Dictionary:
				var cur_a: Dictionary = data.get("achievements", {})
				for k in (sp["achievements"] as Dictionary).keys():
					if bool((sp["achievements"] as Dictionary)[k]):
						cur_a[str(k)] = true
				data["achievements"] = cur_a
			_save_offline_profile()
			profile_updated.emit()


func get_achievements_status() -> Array[Dictionary]:
	var achs: Dictionary = data.get("achievements", {})
	var out: Array[Dictionary] = []
	for def: Dictionary in ACHIEVEMENT_DEFS:
		var row := def.duplicate(true)
		row["unlocked"] = bool(achs.get(str(def["id"]), false))
		out.append(row)
	return out


func set_display_name(new_name: String) -> void:
	var clean := new_name.strip_edges().substr(0, 18)
	if clean == "":
		return
	data["display_name"] = clean
	_save_offline_profile()
	profile_updated.emit()
	var om := get_node_or_null("/root/OnlineManager")
	if om != null and om.has_method("sync_profile_name"):
		om.sync_profile_name(clean)
	if is_online:
		if is_logged_in:
			BackendClient.update_display_name(clean)
		else:
			BackendClient.authenticate_guest(UserSettings.device_id, clean)


func record_peak_speed(kmh: int) -> void:
	if kmh > _match_peak_speed:
		_match_peak_speed = kmh
	var stats: Dictionary = data.get("stats", {})
	if kmh > int(stats.get("peak_speed_kmh", 0)):
		stats["peak_speed_kmh"] = kmh
		data["stats"] = stats
		_save_offline_profile()
	if kmh >= 400:
		unlock_achievement("speed_demon")


func grant_bonus_rewards(coins_gain: int, xp_gain: int, won_trophy: bool = false) -> void:
	var econ: Dictionary = CatalogDB.economy if CatalogDB != null else {}
	var xp_per_lvl := maxi(50, int(econ.get("xp_per_level", 200)))
	data["coins"] = int(data.get("coins", 0)) + coins_gain
	data["xp"] = int(data.get("xp", 0)) + xp_gain
	data["level"] = 1 + int(data["xp"]) / xp_per_lvl
	if won_trophy:
		var stats: Dictionary = data.get("stats", {})
		stats["trophies"] = int(stats.get("trophies", 0)) + 1
		data["stats"] = stats
	_save_offline_profile()
	profile_updated.emit()


func reset_match_telemetry() -> void:
	_match_smashes = 0
	_match_drops = 0
	_match_peak_speed = 0
	_match_start_unix = int(Time.get_unix_time_from_system())
	_match_uid = "m-%d-%06x" % [_match_start_unix, randi() & 0xFFFFFF]


func record_shot(kind: StringName) -> void:
	if kind == &"smash":
		_match_smashes += 1
		var stats: Dictionary = data.get("stats", {})
		stats["smashes"] = int(stats.get("smashes", 0)) + 1
		data["stats"] = stats
		if int(stats["smashes"]) >= 10:
			unlock_achievement("smash_master")
	elif kind == &"drop":
		_match_drops += 1
		var stats: Dictionary = data.get("stats", {})
		stats["drops"] = int(stats.get("drops", 0)) + 1
		data["stats"] = stats


func record_match_result(mode_id: String, court_id: String, score_a: int, score_b: int, won: bool, is_ranked: bool = false, match_token: String = "") -> void:
	var eff_ranked := is_logged_in and is_ranked and (mode_id == "1v1" or mode_id == "2v2")
	var mmr_key := "mmr_2v2" if mode_id == "2v2" else "mmr"
	var prev_mmr := int(data.get(mmr_key, 1000))
	if won:
		unlock_achievement("first_win")
	if is_online:
		var dur := maxi(1, int(Time.get_unix_time_from_system()) - _match_start_unix)
		var res := await BackendClient.report_match(mode_id, court_id, score_a, score_b, won, _match_smashes, _match_drops, dur, _match_uid, eff_ranked, match_token, _match_peak_speed)
		if res["ok"] and res["data"] is Dictionary:
			var srv := res["data"] as Dictionary
			data["level"] = int(srv.get("level", data.get("level", 1)))
			data["xp"] = int(srv.get("xp", data.get("xp", 0)))
			data["coins"] = int(srv.get("coins", data.get("coins", 0)))
			data["mmr"] = int(srv.get("mmr", data.get("mmr", 1000)))
			data["mmr_2v2"] = int(srv.get("mmr_2v2", data.get("mmr_2v2", 1000)))
			var local_stats: Dictionary = data.get("stats", {})
			var srv_stats: Dictionary = srv.get("stats", {}) if srv.get("stats", {}) is Dictionary else {}
			local_stats["matches_played"] = int(srv_stats.get("matches_played", int(local_stats.get("matches_played", 0)) + 1))
			local_stats["wins"] = int(srv_stats.get("wins", int(local_stats.get("wins", 0)) + (1 if won else 0)))
			local_stats["losses"] = int(srv_stats.get("losses", int(local_stats.get("losses", 0)) + (0 if won else 1)))
			local_stats["smashes"] = maxi(int(local_stats.get("smashes", 0)), int(srv_stats.get("smashes", 0)))
			local_stats["drops"] = maxi(int(local_stats.get("drops", 0)), int(srv_stats.get("drops", 0)))
			local_stats["peak_speed_kmh"] = maxi(int(local_stats.get("peak_speed_kmh", 0)), int(srv_stats.get("peak_speed_kmh", 0)))
			local_stats["trophies"] = maxi(int(local_stats.get("trophies", 0)), int(srv_stats.get("trophies", 0)))
			data["stats"] = local_stats
			_ensure_expanded_defaults()
			_save_offline_profile()
			profile_updated.emit()
			var new_mmr := int(data.get(mmr_key, prev_mmr))
			var srv_delta := int(srv.get("mmr_delta", new_mmr - prev_mmr))
			match_report_applied.emit(srv_delta, new_mmr, eff_ranked)
			return

	var stats: Dictionary = data.get("stats", {})
	stats["matches_played"] = int(stats.get("matches_played", 0)) + 1
	if won:
		stats["wins"] = int(stats.get("wins", 0)) + 1
	else:
		stats["losses"] = int(stats.get("losses", 0)) + 1
	data["stats"] = stats

	var econ: Dictionary = CatalogDB.economy if CatalogDB != null else {}
	var xp_per_lvl := maxi(50, int(econ.get("xp_per_level", 200)))
	var coins_gain: int
	var xp_gain: int
	if eff_ranked:
		coins_gain = int(econ.get("ranked_win_coins", 100) if won else econ.get("ranked_loss_coins", 35))
		xp_gain = int(econ.get("ranked_win_xp", 120) if won else econ.get("ranked_loss_xp", 45))
	else:
		coins_gain = int(econ.get("casual_win_coins", 75) if won else econ.get("casual_loss_coins", 25))
		xp_gain = int(econ.get("casual_win_xp", 95) if won else econ.get("casual_loss_xp", 35))
	data["coins"] = int(data.get("coins", 0)) + coins_gain
	data["xp"] = int(data.get("xp", 0)) + xp_gain
	data["level"] = 1 + int(data["xp"]) / xp_per_lvl
	if eff_ranked:
		var delta := 25 if won else -15
		if mode_id == "2v2":
			data["mmr_2v2"] = maxi(0, int(data.get("mmr_2v2", 1000)) + delta)
		else:
			data["mmr"] = maxi(0, int(data.get("mmr", 1000)) + delta)
	_save_offline_profile()
	profile_updated.emit()
