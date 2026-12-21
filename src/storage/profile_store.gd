extends Node

# Autoload: ProfileStore — Account-Authenticated Cloud Profile + Seamless Offline Fallback & Achievements!
signal profile_updated
signal status_changed(status_text: String, online: bool)
signal auth_state_changed(is_logged_in: bool, username: String)
signal account_banned_notice(reason: String)
signal achievement_unlocked(ach: Dictionary)

const GUEST_SAVE_PATH := "user://badminton_guest_profile.json"
const ACCOUNT_CACHE_PATH := "user://badminton_account_cache.json"
const GUEST_START_COINS: int = 200

const ACHIEVEMENT_DEFS: Array[Dictionary] = [
	{"id": "first_win", "title": "Chiến Thắng Đầu Tiên", "desc": "Giành chiến thắng trận cầu lông đầu tiên.", "reward_coins": 150, "icon": "🏅"},
	{"id": "smash_master", "title": "Vua Đập Cầu", "desc": "Thực hiện tổng cộng 10 cú Smash uy lực.", "reward_coins": 200, "icon": "💥"},
	{"id": "rally_king", "title": "Bền Bỉ Vô Song", "desc": "Đạt chuỗi 10 lần chạm cầu liên tiếp trong 1 pha cầu.", "reward_coins": 200, "icon": "🔥"},
	{"id": "skill_unleashed", "title": "Khai Phá Tuyệt Kỹ", "desc": "Tung ra 1 Tuyệt Kỹ Siêu Đẳng trong trận đấu.", "reward_coins": 150, "icon": "⚡"},
	{"id": "clutch_hero", "title": "Phản Đòn Đỉnh Cao", "desc": "Đỡ thành công Tuyệt Kỹ đối thủ trong trận đấu.", "reward_coins": 250, "icon": "🛡️"},
	{"id": "cup_champion", "title": "Nhà Vô Địch Grand Slam", "desc": "Đoạt Cúp Vô Địch Giải Đấu 8 Cao Thủ.", "reward_coins": 400, "icon": "🏆"},
	{"id": "online_warrior", "title": "Chiến Binh Online PvP", "desc": "Tham gia một trận đấu PvP trực tuyến 60Hz.", "reward_coins": 250, "icon": "🌐"},
	{"id": "speed_demon", "title": "Siêu Thanh 400 KM/H", "desc": "Thực hiện cú đập hoặc Tuyệt Kỹ đạt tốc độ từ 400 KM/H trở lên.", "reward_coins": 200, "icon": "🚀"},
	{"id": "clash_legend", "title": "Phản Tuyệt Kỹ Huyền Thoại", "desc": "Dùng Tuyệt Kỹ đánh phản trực tiếp Tuyệt Kỹ của đối thủ!", "reward_coins": 300, "icon": "⚔️"},
]


const RANK_TIERS: Array[Dictionary] = [
	{"id": "bronze", "name": "ĐỒNG", "badge": "🥉 ĐỒNG", "icon": "res://assets/textures/ranks/rank_bronze.png", "min_mmr": 0, "max_mmr": 1049, "range_text": "0 – 1049 điểm", "color": Color(0.90, 0.58, 0.34)},
	{"id": "silver", "name": "BẠC", "badge": "🥈 BẠC", "icon": "res://assets/textures/ranks/rank_silver.png", "min_mmr": 1050, "max_mmr": 1199, "range_text": "1050 – 1199 điểm", "color": Color(0.84, 0.90, 0.96)},
	{"id": "gold", "name": "VÀNG", "badge": "🥇 VÀNG", "icon": "res://assets/textures/ranks/rank_gold.png", "min_mmr": 1200, "max_mmr": 1399, "range_text": "1200 – 1399 điểm", "color": Color(1.00, 0.84, 0.28)},
	{"id": "platinum", "name": "BẠCH KIM", "badge": "💎 BẠCH KIM", "icon": "res://assets/textures/ranks/rank_platinum.png", "min_mmr": 1400, "max_mmr": 1599, "range_text": "1400 – 1599 điểm", "color": Color(0.20, 0.94, 0.98)},
	{"id": "diamond", "name": "KIM CƯƠNG", "badge": "💠 KIM CƯƠNG", "icon": "res://assets/textures/ranks/rank_diamond.png", "min_mmr": 1600, "max_mmr": 1799, "range_text": "1600 – 1799 điểm", "color": Color(0.56, 0.68, 1.00)},
	{"id": "master", "name": "CAO THỦ", "badge": "🔥 CAO THỦ", "icon": "res://assets/textures/ranks/rank_master.png", "min_mmr": 1800, "max_mmr": 1999, "range_text": "1800 – 1999 điểm", "color": Color(1.00, 0.48, 0.34)},
	{"id": "grandmaster", "name": "ĐẠI CAO THỦ", "badge": "👑 ĐẠI CAO THỦ", "icon": "res://assets/textures/ranks/rank_grandmaster.png", "min_mmr": 2000, "max_mmr": 2299, "range_text": "2000 – 2299 điểm", "color": Color(1.00, 0.78, 0.16)},
	{"id": "challenger", "name": "THÁCH ĐẤU", "badge": "⚡ THÁCH ĐẤU", "icon": "res://assets/textures/ranks/rank_challenger.png", "min_mmr": 2300, "max_mmr": -1, "range_text": "Từ 2300 điểm trở lên", "color": Color(0.82, 0.48, 1.00)},
]


static func get_rank_tier(mmr: int) -> Dictionary:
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
var _match_start_unix: int = 0
var _match_uid: String = ""
var _save_dirty: bool = false
var _save_timer: float = 0.0


static func _make_default_guest_data() -> Dictionary:
	return {
		"player_id": "",
		"display_name": "Khách",
		"level": 1,
		"xp": 0,
		"coins": GUEST_START_COINS,
		"mmr": 1000,
		"mmr_2v2": 1000,
		"stats": {"matches_played": 0, "wins": 0, "losses": 0, "smashes": 0, "drops": 0, "trophies": 0, "peak_speed_kmh": 0},
		"achievements": {},
		"equipped": {"outfit_id": "blaze_red", "racket_id": "solar_flame", "court_id": "christmas_concert"},
		"unlocked": {
			"outfits": [
				"blaze_red", "striker_blue", "phantom_black", "sakura_white",
				"frost_yuki", "volt_raiden", "sakura_mei", "viper_jin", "nova_sora", "emperor_kuro",
			],
			"rackets": [
				"solar_flame", "aero_swift", "phantom_carbon", "dragon_gold",
				"glacier_edge", "plasma_volt", "sakura_bloom", "imperial_phoenix",
			],
			"courts": [
				"christmas_concert", "indoor_maple", "sunset_beach", "tokyo_night", "kyoto_sakura", "cyber_dome",
			],
		},
	}


func _ready() -> void:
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
	call_deferred("sync_from_server")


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
	var unlocked: Dictionary = data.get("unlocked", {})
	var o_list: Array = unlocked.get("outfits", [])
	for oid: String in HeroSkillDB.HERO_ORDER:
		if not o_list.has(oid):
			o_list.append(oid)
	unlocked["outfits"] = o_list
	var c_list: Array = unlocked.get("courts", [])
	for cid: String in ["christmas_concert", "indoor_maple", "sunset_beach", "tokyo_night", "kyoto_sakura", "cyber_dome"]:
		if not c_list.has(cid):
			c_list.append(cid)
	unlocked["courts"] = c_list
	if not bool(data.get("xmas_concert_featured_v24", false)):
		data["xmas_concert_featured_v24"] = true
		var eq_c: Dictionary = data.get("equipped", {})
		eq_c["court_id"] = "christmas_concert"
		data["equipped"] = eq_c
	var r_list: Array = unlocked.get("rackets", [])
	for rid: String in ["solar_flame", "aero_swift", "glacier_edge", "plasma_volt", "sakura_bloom", "imperial_phoenix"]:
		if not r_list.has(rid):
			r_list.append(rid)
	unlocked["rackets"] = r_list
	data["unlocked"] = unlocked


func _load_offline_profile(save_path: String = GUEST_SAVE_PATH) -> void:
	if not FileAccess.file_exists(save_path):
		return
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text().strip_edges()
	if txt == "":
		return
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		var d := parsed as Dictionary
		for k: String in ["display_name", "level", "xp", "coins", "mmr", "stats", "achievements", "equipped", "unlocked", "xmas_concert_featured_v24"]:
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


func _apply_server_profile(srv: Dictionary, authoritative: bool) -> void:
	if srv.is_empty():
		return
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
	_ensure_expanded_defaults()
	_save_offline_profile()


func _notify_online_auth_refresh() -> void:
	var om := get_node_or_null("/root/OnlineManager")
	if om != null and om.has_method("refresh_cloud_identity"):
		om.refresh_cloud_identity()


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
			_apply_server_profile(me_res["data"].get("profile", {}) as Dictionary, true)
			_set_status("ONLINE · @" + username, true)
			auth_state_changed.emit(is_logged_in, username)
			profile_updated.emit()
			_notify_online_auth_refresh()
			return
		elif int(me_res.get("code", 0)) in [401, 403]:
			_clear_local_auth()
		else:
			# Network unreachable: keep cached logged-in info offline!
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
	_apply_server_profile(d.get("profile", {}) as Dictionary, true)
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
	_apply_server_profile(d.get("profile", {}) as Dictionary, true)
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
	return str(data.get("equipped", {}).get("outfit_id", "blaze_red"))


func get_equipped_racket_id() -> String:
	return str(data.get("equipped", {}).get("racket_id", "solar_flame"))


func get_equipped_court_id() -> String:
	return str(data.get("equipped", {}).get("court_id", "indoor_maple"))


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
			return true
	return false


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
	var stats: Dictionary = data.get("stats", {})
	if kmh > int(stats.get("peak_speed_kmh", 0)):
		stats["peak_speed_kmh"] = kmh
		data["stats"] = stats
		_save_offline_profile()
	if kmh >= 400:
		unlock_achievement("speed_demon")


func grant_bonus_rewards(coins_gain: int, xp_gain: int, won_trophy: bool = false) -> void:
	data["coins"] = int(data.get("coins", 0)) + coins_gain
	data["xp"] = int(data.get("xp", 0)) + xp_gain
	data["level"] = 1 + int(data["xp"]) / 200
	if won_trophy:
		var stats: Dictionary = data.get("stats", {})
		stats["trophies"] = int(stats.get("trophies", 0)) + 1
		data["stats"] = stats
	_save_offline_profile()
	profile_updated.emit()


func reset_match_telemetry() -> void:
	_match_smashes = 0
	_match_drops = 0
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


func record_match_result(mode_id: String, court_id: String, score_a: int, score_b: int, won: bool, is_ranked: bool = false) -> void:
	var eff_ranked := is_logged_in and is_ranked and (mode_id == "1v1" or mode_id == "2v2")
	if won:
		unlock_achievement("first_win")
	if is_online:
		var dur := maxi(1, int(Time.get_unix_time_from_system()) - _match_start_unix)
		var res := await BackendClient.report_match(mode_id, court_id, score_a, score_b, won, _match_smashes, _match_drops, dur, _match_uid, eff_ranked)
		if res["ok"] and res["data"] is Dictionary:
			var srv := res["data"] as Dictionary
			# Server is authoritative for coins/xp/level/mmr when online (fixes coin rollback after purchases!)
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
			data["stats"] = local_stats
			_ensure_expanded_defaults()
			_save_offline_profile()
			profile_updated.emit()
			return

	var stats: Dictionary = data.get("stats", {})
	stats["matches_played"] = int(stats.get("matches_played", 0)) + 1
	if won:
		stats["wins"] = int(stats.get("wins", 0)) + 1
	else:
		stats["losses"] = int(stats.get("losses", 0)) + 1
	data["stats"] = stats

	var coins_gain := (100 if won else 35) if eff_ranked else (75 if won else 25)
	var xp_gain := (120 if won else 45) if eff_ranked else (95 if won else 35)
	data["coins"] = int(data.get("coins", 0)) + coins_gain
	data["xp"] = int(data.get("xp", 0)) + xp_gain
	data["level"] = 1 + int(data["xp"]) / 200
	if eff_ranked:
		var delta := 25 if won else -15
		if mode_id == "2v2":
			data["mmr_2v2"] = maxi(0, int(data.get("mmr_2v2", 1000)) + delta)
		else:
			data["mmr"] = maxi(0, int(data.get("mmr", 1000)) + delta)
	_save_offline_profile()
	profile_updated.emit()
