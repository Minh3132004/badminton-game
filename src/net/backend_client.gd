extends Node

# Autoload: BackendClient — Authenticated Account & Cloud Profile API Client
signal account_banned(reason: String)

var access_token: String = ""
var last_error: String = ""


func _ready() -> void:
	if UserSettings != null and UserSettings.auth_token != "":
		access_token = UserSettings.auth_token


func is_authenticated() -> bool:
	return access_token != ""


func authenticate_guest(device_id: String, display_name: String) -> Dictionary:
	var res := await _request_json(HTTPClient.METHOD_POST, "/v1/auth/guest", {
		"device_id": device_id,
		"display_name": display_name,
	}, false)
	if res["ok"]:
		access_token = str(res["data"].get("access_token", ""))
	return res


func register_account(username: String, password: String, display_name: String, device_id: String) -> Dictionary:
	var res := await _request_json(HTTPClient.METHOD_POST, "/v1/auth/register", {
		"username": username.strip_edges(),
		"password": password,
		"display_name": display_name.strip_edges(),
		"device_id": device_id,
	}, false)
	if res["ok"]:
		access_token = str(res["data"].get("access_token", ""))
	return res


func login_account(username: String, password: String, device_id: String) -> Dictionary:
	var res := await _request_json(HTTPClient.METHOD_POST, "/v1/auth/login", {
		"username": username.strip_edges(),
		"password": password,
		"device_id": device_id,
	}, false)
	if res["ok"]:
		access_token = str(res["data"].get("access_token", ""))
	return res


func fetch_me() -> Dictionary:
	return await _request_json(HTTPClient.METHOD_GET, "/v1/auth/me", {}, true)


func logout_account(all_devices: bool = false) -> Dictionary:
	var res := await _request_json(HTTPClient.METHOD_POST, "/v1/auth/logout", {
		"all_devices": all_devices,
	}, true)
	access_token = ""
	return res


func change_password(current_password: String, new_password: String) -> Dictionary:
	var res := await _request_json(HTTPClient.METHOD_POST, "/v1/auth/change-password", {
		"current_password": current_password,
		"new_password": new_password,
	}, true)
	if res["ok"]:
		var new_tok := str(res["data"].get("access_token", ""))
		if new_tok != "":
			access_token = new_tok
	return res


func update_display_name(new_name: String) -> Dictionary:
	return await _request_json(HTTPClient.METHOD_POST, "/v1/auth/profile", {
		"display_name": new_name.strip_edges(),
	}, true)


func fetch_bootstrap(cached_etag: String = "") -> Dictionary:
	var extra := PackedStringArray()
	if cached_etag != "":
		extra.append("If-None-Match: " + cached_etag)
	return await _request_json(HTTPClient.METHOD_GET, "/v1/bootstrap", {}, false, 0, extra)


func fetch_catalog() -> Dictionary:
	return await _request_json(HTTPClient.METHOD_GET, "/v1/catalog", {}, false)


func fetch_leaderboard(mode_id: String = "1v1", limit: int = 10) -> Dictionary:
	return await _request_json(HTTPClient.METHOD_GET, "/v1/leaderboard?mode_id=%s&limit=%d" % [mode_id, limit], {}, false)


func fetch_match_history(limit: int = 20) -> Dictionary:
	return await _request_json(HTTPClient.METHOD_GET, "/v1/matches/history?limit=%d" % limit, {}, true)


func unlock_achievement(achievement_id: String) -> Dictionary:
	return await _request_json(HTTPClient.METHOD_POST, "/v1/achievements/unlock", {
		"achievement_id": achievement_id,
	}, true)


func fetch_tournament_state() -> Dictionary:
	return await _request_json(HTTPClient.METHOD_GET, "/v1/tournament/state", {}, true)


func save_tournament_state(state: Dictionary) -> Dictionary:
	return await _request_json(HTTPClient.METHOD_PUT, "/v1/tournament/state", {
		"state": state,
	}, true)


func claim_tournament_reward(round_idx: int, won: bool, is_champion: bool, claim_uid: String, state: Dictionary = {}) -> Dictionary:
	var body := {
		"round_idx": round_idx,
		"won": won,
		"is_champion": is_champion,
		"claim_uid": claim_uid,
	}
	if not state.is_empty():
		body["state"] = state
	return await _request_json(HTTPClient.METHOD_POST, "/v1/tournament/reward", body, true)


func purchase_item(category: String, item_id: String) -> Dictionary:
	return await _request_json(HTTPClient.METHOD_POST, "/v1/locker/purchase", {
		"category": category,
		"item_id": item_id,
	}, true)


func equip_item(category: String, item_id: String) -> Dictionary:
	return await _request_json(HTTPClient.METHOD_POST, "/v1/locker/equip", {
		"category": category,
		"item_id": item_id,
	}, true)


func report_match(mode_id: String, court_id: String, score_a: int, score_b: int, won: bool, smashes: int, drops: int, duration_sec: int, match_uid: String = "", is_ranked: bool = false, match_token: String = "", peak_speed_kmh: int = 0) -> Dictionary:
	var payload := {
		"mode_id": mode_id,
		"court_id": court_id,
		"score_team_a": score_a,
		"score_team_b": score_b,
		"won": won,
		"smashes": smashes,
		"drops": drops,
		"duration_sec": duration_sec,
		"match_uid": match_uid,
		"is_ranked": is_ranked,
		"peak_speed_kmh": peak_speed_kmh,
	}
	if match_token != "":
		payload["match_token"] = match_token
	return await _request_json(HTTPClient.METHOD_POST, "/v1/matches/report", payload, true)


func _request_json(method: int, path: String, body: Dictionary, auth_required: bool, attempt: int = 0, extra_headers: PackedStringArray = PackedStringArray()) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 15.0
	http.use_threads = not PlatformProfile.is_web()
	add_child(http)

	var url := UserSettings.api_base_url.trim_suffix("/") + path
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if auth_required and access_token != "":
		headers.append("Authorization: Bearer " + access_token)
	for eh: String in extra_headers:
		headers.append(eh)

	var payload := "" if method == HTTPClient.METHOD_GET else JSON.stringify(body)
	var err := http.request(url, headers, method, payload)
	if err != OK:
		http.queue_free()
		last_error = "Không thể kết nối máy chủ (%d)" % err
		return {"ok": false, "code": 0, "error": last_error, "data": {}}

	var completed: Array = await http.request_completed
	http.queue_free()

	var result: int = completed[0]
	var status_code: int = completed[1]
	var resp_headers: PackedStringArray = completed[2]
	var raw_bytes: PackedByteArray = completed[3]
	if result != HTTPRequest.RESULT_SUCCESS:
		# Retry once on transient cold-tunnel timeout for safe read/auth calls!
		if attempt == 0 and (method == HTTPClient.METHOD_GET or path.begins_with("/v1/auth/")):
			return await _request_json(method, path, body, auth_required, 1, extra_headers)
		last_error = "Không thể kết nối tới máy chủ (%d)" % result
		return {"ok": false, "code": 0, "error": last_error, "data": {}}

	var etag_val := ""
	for h: String in resp_headers:
		var colon := h.find(":")
		if colon > 0 and h.substr(0, colon).strip_edges().to_lower() == "etag":
			etag_val = h.substr(colon + 1).strip_edges()
			break

	if status_code == 304:
		last_error = ""
		return {"ok": true, "code": 304, "not_modified": true, "etag": etag_val, "error": "", "data": {}}

	var parsed: Variant = JSON.parse_string(raw_bytes.get_string_from_utf8())
	var data: Dictionary = parsed as Dictionary if parsed is Dictionary else {}
	if status_code >= 200 and status_code < 300:
		last_error = ""
		return {"ok": true, "code": status_code, "not_modified": false, "etag": etag_val, "error": "", "data": data}

	last_error = str(data.get("detail", "Lỗi HTTP %d" % status_code))
	if status_code == 403 and last_error.to_lower().contains("khóa"):
		account_banned.emit(last_error)
	return {"ok": false, "code": status_code, "error": last_error, "data": data}
