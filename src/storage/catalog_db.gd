extends Node

# Autoload: CatalogDB — Single Database-Driven Game Config Hub
# Hydrated live from SQLite via GET /v1/bootstrap (ETag / 304 cached to user://game_bootstrap_cache.json),
# with initial offline bootstrap loaded from res://data/game_bootstrap_seed.json (zero hardcoded tables in code!).

signal catalog_synced

const PHYSICS_PATH := "res://data/tuning/default_physics.tres"
const SEED_PATH := "res://data/game_bootstrap_seed.json"
const BOOTSTRAP_CACHE_PATH := "user://game_bootstrap_cache.json"

var is_synced_from_sql: bool = false
var config_version: int = 0
var cached_etag: String = ""

var outfits: Dictionary = {}
var outfit_order: Array[String] = []
var rackets: Dictionary = {}
var racket_order: Array[String] = []
var courts: Dictionary = {}
var court_order: Array[String] = []
var modes: Dictionary = {}
var mode_order: Array[String] = []

var default_unlocked: Dictionary = {"outfits": [], "rackets": [], "courts": []}
var rank_tiers: Array[Dictionary] = []
var achievement_defs: Array[Dictionary] = []
var economy: Dictionary = {}
var tournament_cfg: Dictionary = {}
var physics: BadmintonPhysics


func _ready() -> void:
	var base_phys := load(PHYSICS_PATH) as BadmintonPhysics
	physics = (base_phys.duplicate() as BadmintonPhysics) if base_phys != null else BadmintonPhysics.new()
	if not _load_cached_bootstrap():
		_load_seed_bootstrap()
	if DisplayServer.get_name() != "headless":
		call_deferred("sync_from_backend")


func sync_from_backend() -> bool:
	var res := await BackendClient.fetch_bootstrap(cached_etag)
	if not res["ok"]:
		is_synced_from_sql = false
		return false
	if bool(res.get("not_modified", false)):
		is_synced_from_sql = true
		return true
	var payload: Dictionary = res["data"]
	if payload.is_empty():
		return false
	cached_etag = str(res.get("etag", ""))
	_apply_bootstrap_payload(payload)
	_save_cached_bootstrap(cached_etag, payload)
	is_synced_from_sql = true
	catalog_synced.emit()
	return true


func _load_cached_bootstrap() -> bool:
	if not FileAccess.file_exists(BOOTSTRAP_CACHE_PATH):
		return false
	var f := FileAccess.open(BOOTSTRAP_CACHE_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	var wrapper := parsed as Dictionary
	var payload: Variant = wrapper.get("payload", null)
	if not (payload is Dictionary) or (payload as Dictionary).is_empty():
		return false
	cached_etag = str(wrapper.get("etag", ""))
	_apply_bootstrap_payload(payload as Dictionary)
	return not outfits.is_empty() and not rackets.is_empty() and not courts.is_empty()


func _save_cached_bootstrap(etag_str: String, payload: Dictionary) -> void:
	var tmp_path := BOOTSTRAP_CACHE_PATH + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"etag": etag_str, "payload": payload}))
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(BOOTSTRAP_CACHE_PATH))


func _load_seed_bootstrap() -> void:
	var f := FileAccess.open(SEED_PATH, FileAccess.READ)
	if f == null:
		push_error("[CatalogDB] Missing bootstrap seed file: " + SEED_PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_apply_bootstrap_payload(parsed as Dictionary)


func _apply_bootstrap_payload(payload: Dictionary) -> void:
	config_version = int(payload.get("version", config_version))

	var cat: Dictionary = payload.get("catalog", {}) as Dictionary if payload.get("catalog") is Dictionary else payload
	_ingest_list(cat.get("outfits", []) as Array if cat.get("outfits") is Array else [], outfits, outfit_order)
	_ingest_list(cat.get("rackets", []) as Array if cat.get("rackets") is Array else [], rackets, racket_order)
	_merge_local_seed_rackets()
	_ingest_list(cat.get("courts", []) as Array if cat.get("courts") is Array else [], courts, court_order)
	_ingest_list(cat.get("modes", []) as Array if cat.get("modes") is Array else [], modes, mode_order)

	# Compute default_unlocked from payload or item flags
	if payload.has("default_unlocked") and payload["default_unlocked"] is Dictionary:
		var du := payload["default_unlocked"] as Dictionary
		default_unlocked = {
			"outfits": (du.get("outfits", []) as Array).duplicate(),
			"rackets": (du.get("rackets", []) as Array).duplicate(),
			"courts": (du.get("courts", []) as Array).duplicate(),
		}
		for iid: String in racket_order:
			var rit: Dictionary = rackets[iid]
			if bool(rit.get("is_default_unlocked", false)) and not (default_unlocked["rackets"] as Array).has(iid):
				(default_unlocked["rackets"] as Array).append(iid)
	else:
		default_unlocked = {"outfits": [], "rackets": [], "courts": []}
		for pair in [["outfits", outfits, outfit_order], ["rackets", rackets, racket_order], ["courts", courts, court_order]]:
			var cname: String = pair[0]
			var cmap: Dictionary = pair[1]
			var corder: Array[String] = pair[2]
			var arr: Array = []
			for iid: String in corder:
				var it: Dictionary = cmap[iid]
				if bool(it.get("is_default_unlocked", false)):
					arr.append(iid)
			default_unlocked[cname] = arr

	if payload.has("economy") and payload["economy"] is Dictionary:
		economy = (payload["economy"] as Dictionary).duplicate(true)

	if payload.has("tournament") and payload["tournament"] is Dictionary:
		tournament_cfg = (payload["tournament"] as Dictionary).duplicate(true)

	if payload.has("rank_tiers") and payload["rank_tiers"] is Array:
		rank_tiers.clear()
		for tv in (payload["rank_tiers"] as Array):
			if tv is Dictionary:
				rank_tiers.append((tv as Dictionary).duplicate(true))

	if payload.has("achievement_defs") and payload["achievement_defs"] is Array:
		achievement_defs.clear()
		for av in (payload["achievement_defs"] as Array):
			if av is Dictionary:
				achievement_defs.append((av as Dictionary).duplicate(true))

	var hs_arr: Array = payload.get("hero_skills", []) as Array if payload.get("hero_skills") is Array else []
	var em_arr: Array = payload.get("quick_emotes", []) as Array if payload.get("quick_emotes") is Array else []
	if not hs_arr.is_empty() or not em_arr.is_empty():
		HeroSkillDB.apply_bootstrap(hs_arr, em_arr)

	if payload.has("physics") and payload["physics"] is Dictionary:
		_apply_physics(payload["physics"] as Dictionary)

	# Hydrate dependent autoloads (safe if called before or after their _ready)
	var ps := get_node_or_null("/root/ProfileStore")
	if ps != null and ps.has_method("apply_bootstrap_defs"):
		ps.apply_bootstrap_defs(rank_tiers, achievement_defs, economy)
	var tm := get_node_or_null("/root/TournamentManager")
	if tm != null and tm.has_method("apply_bootstrap_cfg"):
		tm.apply_bootstrap_cfg(tournament_cfg)


func _apply_physics(p: Dictionary) -> void:
	if physics == null:
		return
	for k: String in [
		"gravity", "shuttle_drag_x", "shuttle_drag_y", "shuttle_radius",
		"net_height", "net_thickness", "move_speed", "sprint_mult",
		"jump_velocity", "player_gravity", "stand_hit_reach_x",
		"stand_hit_reach_y", "air_hit_reach", "hit_cooldown",
		"hit_buffer_window", "hitstop_smash",
	]:
		if p.has(k):
			physics.set(k, float(p[k]))


func _merge_local_seed_rackets() -> void:
	# Ensure newly added local 3D racket skins & model_paths in res://data/game_bootstrap_seed.json
	# are preserved even when hydrated from an older user:// cache or remote SQLite bootstrap.
	var f := FileAccess.open(SEED_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var seed_cat: Variant = (parsed as Dictionary).get("catalog", {})
	if not (seed_cat is Dictionary):
		return
	var seed_rackets: Variant = (seed_cat as Dictionary).get("rackets", [])
	if not (seed_rackets is Array):
		return
	for entry_v in (seed_rackets as Array):
		if not (entry_v is Dictionary):
			continue
		var item := (entry_v as Dictionary).duplicate(true)
		var id := str(item.get("id", ""))
		if id == "" or not bool(item.get("enabled", true)):
			continue
		if rackets.has(id):
			var cur: Dictionary = (rackets[id] as Dictionary).duplicate(true)
			for k: String in ["model_path", "preview_texture", "rainbow_glow", "frame_color", "accent_color", "trail_color", "is_default_unlocked"]:
				if item.has(k):
					cur[k] = item[k]
			rackets[id] = cur
		else:
			rackets[id] = item
			racket_order.append(id)


func _ingest_list(items: Array, out_map: Dictionary, out_order: Array[String]) -> void:
	if items.is_empty():
		return
	out_map.clear()
	out_order.clear()
	for entry_v in items:
		if entry_v is Dictionary:
			var item := entry_v as Dictionary
			var id := str(item.get("id", ""))
			if id != "" and bool(item.get("enabled", true)):
				out_map[id] = item
				out_order.append(id)


func get_outfit(id: String) -> Dictionary:
	var def_id := str(economy.get("default_outfit_id", "blaze_red"))
	return outfits.get(id, outfits.get(def_id, outfits.values()[0] if not outfits.is_empty() else {}))


func get_racket(id: String) -> Dictionary:
	var def_id := str(economy.get("default_racket_id", "solar_flame"))
	return rackets.get(id, rackets.get(def_id, rackets.values()[0] if not rackets.is_empty() else {}))


func get_court(id: String) -> Dictionary:
	var def_id := str(economy.get("default_court_id", "christmas_concert"))
	return courts.get(id, courts.get(def_id, courts.values()[0] if not courts.is_empty() else {}))


func build_mode_data(mode_id: StringName, custom_points: int = -1) -> MatchModeData:
	var raw: Dictionary = modes.get(String(mode_id), modes.get("1v1", {}))
	var m := MatchModeData.new()
	m.mode_id = StringName(str(raw.get("id", "1v1")))
	m.display_name = str(raw.get("display_name", "1v1 Đơn"))
	m.players_per_team = int(raw.get("players_per_team", 1))
	m.court_half_length = MatchModeData.BACK_BOUNDARY_LINE
	m.court_half_width = MatchModeData.DOUBLES_HALF_WIDTH if m.is_doubles() else MatchModeData.SINGLES_OUTER_HALF_WIDTH
	var def_pts := int(raw.get("points_to_win", 21))
	var pts := custom_points if custom_points > 0 else def_pts
	m.points_to_win = pts
	m.win_by_margin = int(raw.get("win_by_margin", 2))
	m.max_point_cap = 30 if pts >= 21 else (pts + 6)
	m.sets_to_win = 2
	return m
