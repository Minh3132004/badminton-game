extends Node

signal settings_changed

const SETTINGS_PATH := "user://badminton_settings.cfg"
const STALE_TEST_URLS: Array[String] = [
	"ws://127.0.0.1:8089/ws",
	"ws://127.0.0.1:8080/ws",
	"ws://localhost:8089/ws",
	"ws://localhost:8080/ws",
]

var last_mode_id: StringName = &"1v1"
var ai_difficulty: String = "normal" # "easy" | "normal" | "pro"
var match_points: int = 11           # 7 (Nhanh) | 11 (Arcade) | 21 (Chuẩn BWF)
var sfx_enabled: bool = true
var master_volume: float = 0.72
var sfx_volume: float = 0.90
var crowd_volume: float = 0.58
var voice_volume: float = 0.92
var commentary_enabled: bool = true
var umpire_voice_enabled: bool = true
var haptics_enabled: bool = true
var graphics_quality: String = "auto" # "auto" | "high" | "smooth"
var show_perf_hud: bool = false
var screen_shake_enabled: bool = true
var auto_replay_enabled: bool = true
var camera_preset: String = "balanced" # "balanced" | "dynamic" (Góc động tự căn) | "tactical"
var dash_mode: String = "shift"        # Single-key Quick Dash (configurable via dash_keycode, default SHIFT)
var dash_keycode: int = KEY_SHIFT      # Custom keyboard keycode for Quick Dash

# Minimal Mobile Preferences & PUBG-style Custom Button Layouts (3 Slots, isolated from Desktop PC!)
const MOBILE_LAYOUT_SLOTS: int = 3
const MOBILE_CONTROL_IDS: Array[String] = ["joystick", "clear", "drop", "dash", "jump", "skill"]
const MOBILE_BTN_MIN_SCALE: float = 0.60
const MOBILE_BTN_MAX_SCALE: float = 1.60
const MOBILE_BTN_MIN_OPACITY: float = 0.25
const MOBILE_BTN_MAX_OPACITY: float = 1.00

var mobile_btn_scale: float = 1.0              # 0.80 .. 1.25 (global scale multiplier)
var mobile_layout_slot: int = 1                # 1 .. 3 (active PUBG-style layout slot)
var mobile_layouts: Dictionary = {}            # { 1: { "custom": bool, "controls": { id: {nx, ny, scale, opacity, mode?} } }, ... }
var platform_override: String = "auto"         # "auto" | "pc" | "mobile" (internal override)
var api_base_url: String = "http://127.0.0.1:8765"
var online_relay_url: String = "ws://127.0.0.1:8765/ws"
var device_id: String = ""
var auth_token: String = ""
var account_username: String = ""
var account_id: String = ""
var account_role: String = "player"
var is_logged_in: bool = false

var _save_dirty: bool = false
var _save_timer: float = 0.0


func _ready() -> void:
	load_settings()
	if device_id == "":
		device_id = _generate_device_id()
		save_settings()


func _process(delta: float) -> void:
	if _save_dirty:
		_save_timer -= delta
		if _save_timer <= 0.0:
			_save_dirty = false
			_write_settings_disk()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if _save_dirty:
			_save_dirty = false
			_write_settings_disk()


func _exit_tree() -> void:
	if _save_dirty:
		_save_dirty = false
		_write_settings_disk()


func _generate_device_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "bm-dev-%08x-%08x" % [rng.randi(), Time.get_unix_time_from_system()]


func _read_first_url_line(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	for raw_line: String in f.get_as_text().split("\n"):
		var line := raw_line.strip_edges()
		if line != "" and not line.begins_with("#"):
			return line
	return ""


func is_smooth_graphics() -> bool:
	if graphics_quality == "smooth":
		return true
	if graphics_quality == "high":
		return false
	return PlatformProfile.is_web() or PlatformProfile.is_mobile()


func get_mobile_3d_scale() -> float:
	if not PlatformProfile.is_mobile():
		return 1.0
	return 0.92 if is_smooth_graphics() else 1.0


func cycle_camera_preset() -> String:
	match camera_preset:
		"balanced":
			camera_preset = "dynamic"
		"dynamic":
			camera_preset = "tactical"
		_:
			camera_preset = "balanced"
	save_settings()
	return camera_preset


func get_camera_preset_label(preset: String = "") -> String:
	var p := preset if preset != "" else camera_preset
	match p:
		"dynamic":
			return "GÓC ĐỘNG"
		"tactical":
			return "TOÀN SÂN"
		_:
			return "CÂN BẰNG"


func is_valid_dash_keycode(code: int) -> bool:
	if code <= 0:
		return false
	if code in [
		KEY_ESCAPE, KEY_SPACE,
		KEY_W, KEY_A, KEY_S, KEY_D,
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT,
		KEY_META, KEY_MENU, KEY_PRINT, KEY_PAUSE,
		KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12,
	]:
		return false
	return true


func get_dash_key_label(code: int = -1) -> String:
	var k := code if code > 0 else dash_keycode
	match k:
		KEY_SHIFT:
			return "SHIFT"
		KEY_CTRL:
			return "CTRL"
		KEY_ALT:
			return "ALT"
		KEY_TAB:
			return "TAB"
		KEY_CAPSLOCK:
			return "CAPS"
		KEY_ENTER, KEY_KP_ENTER:
			return "ENTER"
		KEY_BACKSPACE:
			return "BACKSPACE"
		KEY_QUOTELEFT:
			return "`"
	var s := OS.get_keycode_string(k).strip_edges().to_upper()
	return s if s != "" else "SHIFT"


func set_dash_key(code: int) -> bool:
	if not is_valid_dash_keycode(code):
		return false
	dash_keycode = code
	dash_mode = "shift"
	save_settings()
	return true


func get_dash_mode_label(_mode_str: String = "") -> String:
	return "PHÍM %s" % get_dash_key_label()


func get_default_mobile_layout() -> Dictionary:
	# Normalized positions (0..1 within Safe Area) matching the default ergonomic 2-thumb layout:
	# - Left: Floating Joystick bottom-left + NHẢY right above it
	# - Right: ĐÁNH (bottom-right), BỎ NHỎ (left of ĐÁNH), LƯỚT (above BỎ NHỎ), TUYỆT KỸ (above ĐÁNH)
	return {
		"custom": false,
		"controls": {
			"joystick": {"nx": 0.13, "ny": 0.78, "scale": 1.0, "opacity": 0.86, "mode": "floating"},
			"jump":     {"nx": 0.08, "ny": 0.50, "scale": 1.0, "opacity": 0.86},
			"clear":    {"nx": 0.91, "ny": 0.82, "scale": 1.0, "opacity": 0.86},
			"drop":     {"nx": 0.78, "ny": 0.83, "scale": 1.0, "opacity": 0.86},
			"dash":     {"nx": 0.79, "ny": 0.63, "scale": 1.0, "opacity": 0.86},
			"skill":    {"nx": 0.91, "ny": 0.61, "scale": 1.0, "opacity": 0.86},
		},
	}


func _sanitize_mobile_layout(raw: Variant) -> Dictionary:
	var def := get_default_mobile_layout()
	var out: Dictionary = {
		"custom": false,
		"controls": {},
	}
	var raw_dict: Dictionary = raw if raw is Dictionary else {}
	out["custom"] = bool(raw_dict.get("custom", false))
	var raw_ctrls: Dictionary = raw_dict.get("controls", {}) if raw_dict.get("controls", {}) is Dictionary else {}
	var def_ctrls: Dictionary = def["controls"]
	for cid: String in MOBILE_CONTROL_IDS:
		var dc: Dictionary = def_ctrls[cid]
		var rc: Dictionary = raw_ctrls.get(cid, {}) if raw_ctrls.get(cid, {}) is Dictionary else {}
		var item: Dictionary = {
			"nx": clampf(float(rc.get("nx", dc["nx"])), 0.04, 0.96),
			"ny": clampf(float(rc.get("ny", dc["ny"])), 0.08, 0.94),
			"scale": clampf(float(rc.get("scale", dc["scale"])), MOBILE_BTN_MIN_SCALE, MOBILE_BTN_MAX_SCALE),
			"opacity": clampf(float(rc.get("opacity", dc["opacity"])), MOBILE_BTN_MIN_OPACITY, MOBILE_BTN_MAX_OPACITY),
		}
		if cid == "joystick":
			var jm := str(rc.get("mode", dc.get("mode", "floating")))
			item["mode"] = jm if jm in ["floating", "fixed"] else "floating"
		out["controls"][cid] = item
	return out


func _ensure_mobile_layouts_initialized() -> void:
	for s: int in range(1, MOBILE_LAYOUT_SLOTS + 1):
		if not mobile_layouts.has(s):
			mobile_layouts[s] = get_default_mobile_layout()
		else:
			mobile_layouts[s] = _sanitize_mobile_layout(mobile_layouts[s])
	mobile_layout_slot = clampi(mobile_layout_slot, 1, MOBILE_LAYOUT_SLOTS)


func get_mobile_layout(slot: int = -1) -> Dictionary:
	_ensure_mobile_layouts_initialized()
	var s := clampi(slot if slot > 0 else mobile_layout_slot, 1, MOBILE_LAYOUT_SLOTS)
	return (mobile_layouts[s] as Dictionary).duplicate(true)


func get_active_mobile_layout() -> Dictionary:
	return get_mobile_layout(mobile_layout_slot)


func is_active_mobile_layout_custom() -> bool:
	var lay := get_active_mobile_layout()
	return bool(lay.get("custom", false))


func set_mobile_layout_slot(slot: int) -> void:
	_ensure_mobile_layouts_initialized()
	mobile_layout_slot = clampi(slot, 1, MOBILE_LAYOUT_SLOTS)
	save_settings()


func save_mobile_layout(slot: int, layout_data: Dictionary, make_active: bool = true) -> void:
	_ensure_mobile_layouts_initialized()
	var s := clampi(slot, 1, MOBILE_LAYOUT_SLOTS)
	var clean := _sanitize_mobile_layout(layout_data)
	clean["custom"] = bool(layout_data.get("custom", true))
	mobile_layouts[s] = clean
	if make_active:
		mobile_layout_slot = s
	save_settings()


func reset_mobile_layout(slot: int = -1) -> void:
	_ensure_mobile_layouts_initialized()
	var s := clampi(slot if slot > 0 else mobile_layout_slot, 1, MOBILE_LAYOUT_SLOTS)
	mobile_layouts[s] = get_default_mobile_layout()
	save_settings()


func copy_mobile_layout(from_slot: int, to_slot: int) -> void:
	_ensure_mobile_layouts_initialized()
	var src := clampi(from_slot, 1, MOBILE_LAYOUT_SLOTS)
	var dst := clampi(to_slot, 1, MOBILE_LAYOUT_SLOTS)
	if src == dst:
		return
	mobile_layouts[dst] = _sanitize_mobile_layout((mobile_layouts[src] as Dictionary).duplicate(true))
	save_settings()


func get_default_relay_url() -> String:
	# 1. On Web/HTML5 builds, ALWAYS default to the exact hosting origin (works through any domain/Cloudflare/Render!)
	if PlatformProfile.is_web():
		var origin := str(JavaScriptBridge.eval("window.location.origin"))
		if origin.begins_with("https://"):
			return "wss://" + origin.substr(8) + "/ws"
		if origin.begins_with("http://"):
			return "ws://" + origin.substr(7) + "/ws"
	# 2. External editable online_server.txt next to BadmintonPro.exe (instant server URL update without rebuilding!)
	var exe_dir := OS.get_executable_path().get_base_dir()
	var ext_url := _read_first_url_line(exe_dir.path_join("online_server.txt"))
	if ext_url != "":
		return ext_url
	# 3. Baked project default (shared by PC, Android APK, and Editor so ALL devices hit the same Global Online Server!)
	var baked_url := _read_first_url_line("res://data/online_server_default.txt")
	if baked_url != "":
		return baked_url
	return "ws://127.0.0.1:8765/ws"


func get_fallback_relay_urls(primary_url: String = "") -> Array[String]:
	var out: Array[String] = []
	var candidates: Array[String] = []
	if primary_url.strip_edges() != "":
		candidates.append(primary_url.strip_edges())
	if online_relay_url.strip_edges() != "":
		candidates.append(online_relay_url.strip_edges())
	candidates.append(get_default_relay_url())
	if not PlatformProfile.is_web():
		candidates.append("ws://127.0.0.1:8765/ws")
	for c: String in candidates:
		if c != "" and not (c in STALE_TEST_URLS) and not out.has(c):
			out.append(c)
	return out


func _derive_http(ws_url: String) -> String:
	var s := ws_url.strip_edges()
	if s.ends_with("/ws"):
		s = s.substr(0, s.length() - 3)
	if s.begins_with("wss://"):
		return "https://" + s.substr(6)
	if s.begins_with("ws://"):
		return "http://" + s.substr(5)
	return s


func load_settings() -> void:
	var default_ws := get_default_relay_url()
	var default_http := _derive_http(default_ws)
	online_relay_url = default_ws
	api_base_url = default_http
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		_ensure_mobile_layouts_initialized()
		return
	last_mode_id = StringName(str(cfg.get_value("prefs", "last_mode_id", "1v1")))
	var diff := str(cfg.get_value("prefs", "ai_difficulty", "normal"))
	ai_difficulty = diff if diff in ["easy", "normal", "pro"] else "normal"
	var pts := int(cfg.get_value("prefs", "match_points", 11))
	match_points = pts if pts in [7, 11, 21] else 11
	sfx_enabled = bool(cfg.get_value("prefs", "sfx_enabled", true))
	master_volume = clampf(float(cfg.get_value("prefs", "master_volume", 0.72)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("prefs", "sfx_volume", 0.90)), 0.0, 1.0)
	crowd_volume = clampf(float(cfg.get_value("prefs", "crowd_volume", 0.58)), 0.0, 1.0)
	voice_volume = clampf(float(cfg.get_value("prefs", "voice_volume", 0.92)), 0.0, 1.0)
	commentary_enabled = bool(cfg.get_value("prefs", "commentary_enabled", true))
	umpire_voice_enabled = bool(cfg.get_value("prefs", "umpire_voice_enabled", true))
	haptics_enabled = bool(cfg.get_value("prefs", "haptics_enabled", true))
	var gq := str(cfg.get_value("prefs", "graphics_quality", "auto"))
	graphics_quality = gq if gq in ["auto", "high", "smooth"] else "auto"
	show_perf_hud = bool(cfg.get_value("prefs", "show_perf_hud", false))
	screen_shake_enabled = bool(cfg.get_value("prefs", "screen_shake_enabled", true))
	auto_replay_enabled = bool(cfg.get_value("prefs", "auto_replay_enabled", true))
	var cp := str(cfg.get_value("prefs", "camera_preset", "balanced"))
	var migrated_bal := bool(cfg.get_value("prefs", "camera_default_balanced_migrated", false))
	if not migrated_bal or cp == "behind" or cp == "action":
		cp = "balanced"
	camera_preset = cp if cp in ["balanced", "dynamic", "tactical"] else "balanced"
	dash_mode = "shift"
	var dk := int(cfg.get_value("prefs", "dash_keycode", KEY_SHIFT))
	dash_keycode = dk if is_valid_dash_keycode(dk) else KEY_SHIFT

	mobile_btn_scale = clampf(float(cfg.get_value("mobile", "btn_scale", 1.0)), 0.80, 1.25)
	mobile_layout_slot = clampi(int(cfg.get_value("mobile", "layout_slot", 1)), 1, MOBILE_LAYOUT_SLOTS)
	mobile_layouts = {}
	for s: int in range(1, MOBILE_LAYOUT_SLOTS + 1):
		var skey := "slot_%d" % s
		if cfg.has_section_key("mobile_layouts", skey):
			var raw_l: Variant = cfg.get_value("mobile_layouts", skey, {})
			mobile_layouts[s] = _sanitize_mobile_layout(raw_l)
		else:
			mobile_layouts[s] = get_default_mobile_layout()
	_ensure_mobile_layouts_initialized()
	var pov := str(cfg.get_value("mobile", "platform_override", "auto"))
	platform_override = pov if pov in ["auto", "pc", "mobile"] else "auto"
	PlatformProfile.invalidate_cache()

	device_id = str(cfg.get_value("auth", "device_id", ""))
	auth_token = str(cfg.get_value("auth", "auth_token", ""))
	account_username = str(cfg.get_value("auth", "account_username", ""))
	account_id = str(cfg.get_value("auth", "account_id", ""))
	account_role = str(cfg.get_value("auth", "account_role", "player"))
	is_logged_in = bool(cfg.get_value("auth", "is_logged_in", false)) and auth_token != "" and account_username != ""

	# Smart Auto-Heal:
	# - If external online_server.txt or a fresh baked default URL changed (e.g. new release/tunnel), adopt it automatically!
	# - Never get stuck on stale test ports (8089/8080) or dead localhost on exported/web builds!
	var saved_ws := str(cfg.get_value("net", "online_relay_url", "")).strip_edges()
	var saved_default := str(cfg.get_value("net", "last_default_relay_url", "")).strip_edges()
	var should_heal := (
		saved_ws == ""
		or (saved_ws in STALE_TEST_URLS)
		or (PlatformProfile.is_web())
		or (saved_default != default_ws and default_ws != "ws://127.0.0.1:8765/ws")
	)
	if should_heal:
		online_relay_url = default_ws
		api_base_url = default_http
		save_settings()
	else:
		online_relay_url = saved_ws
		api_base_url = _derive_http(saved_ws)
		if not migrated_bal:
			save_settings()


func save_settings_debounced(delay: float = 0.28) -> void:
	PlatformProfile.invalidate_cache()
	_save_dirty = true
	_save_timer = delay
	settings_changed.emit()


func _write_settings_disk() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("prefs", "last_mode_id", String(last_mode_id))
	cfg.set_value("prefs", "ai_difficulty", ai_difficulty)
	cfg.set_value("prefs", "match_points", match_points)
	cfg.set_value("prefs", "sfx_enabled", sfx_enabled)
	cfg.set_value("prefs", "master_volume", master_volume)
	cfg.set_value("prefs", "sfx_volume", sfx_volume)
	cfg.set_value("prefs", "crowd_volume", crowd_volume)
	cfg.set_value("prefs", "voice_volume", voice_volume)
	cfg.set_value("prefs", "commentary_enabled", commentary_enabled)
	cfg.set_value("prefs", "umpire_voice_enabled", umpire_voice_enabled)
	cfg.set_value("prefs", "haptics_enabled", haptics_enabled)
	cfg.set_value("prefs", "graphics_quality", graphics_quality)
	cfg.set_value("prefs", "show_perf_hud", show_perf_hud)
	cfg.set_value("prefs", "screen_shake_enabled", screen_shake_enabled)
	cfg.set_value("prefs", "auto_replay_enabled", auto_replay_enabled)
	cfg.set_value("prefs", "camera_preset", camera_preset)
	cfg.set_value("prefs", "camera_default_balanced_migrated", true)
	cfg.set_value("prefs", "dash_mode", dash_mode)
	cfg.set_value("prefs", "dash_keycode", dash_keycode)
	cfg.set_value("mobile", "btn_scale", mobile_btn_scale)
	cfg.set_value("mobile", "layout_slot", mobile_layout_slot)
	_ensure_mobile_layouts_initialized()
	for s: int in range(1, MOBILE_LAYOUT_SLOTS + 1):
		cfg.set_value("mobile_layouts", "slot_%d" % s, mobile_layouts[s])
	cfg.set_value("mobile", "platform_override", platform_override)
	cfg.set_value("net", "api_base_url", api_base_url)
	cfg.set_value("net", "online_relay_url", online_relay_url)
	cfg.set_value("net", "last_default_relay_url", get_default_relay_url())
	cfg.set_value("auth", "device_id", device_id)
	cfg.set_value("auth", "auth_token", auth_token)
	cfg.set_value("auth", "account_username", account_username)
	cfg.set_value("auth", "account_id", account_id)
	cfg.set_value("auth", "account_role", account_role)
	cfg.set_value("auth", "is_logged_in", is_logged_in)
	cfg.save(SETTINGS_PATH)


func save_settings() -> void:
	PlatformProfile.invalidate_cache()
	_save_dirty = false
	_write_settings_disk()
	settings_changed.emit()


func set_auth_session(token: String, username: String, acc_id: String, role: String = "player") -> void:
	auth_token = token
	account_username = username
	account_id = acc_id
	account_role = role
	is_logged_in = token != "" and username != ""
	save_settings()


func clear_auth_session() -> void:
	auth_token = ""
	account_username = ""
	account_id = ""
	account_role = "player"
	is_logged_in = false
	save_settings()
