class_name HeroSkillDB
extends RefCounted

# Dynamic 10-Hero Roster & Quick Emotes — Hydrated from Database via /v1/bootstrap
# Initial seed loaded from res://data/game_bootstrap_seed.json (single source of truth for offline/headless bootstrap).

const SEED_PATH := "res://data/game_bootstrap_seed.json"

static var HERO_ORDER: Array[String] = []
static var QUICK_EMOTES: Array[String] = []
static var QUICK_EMOTE_ICONS: Array[String] = []
static var QUICK_EMOTE_DEFS: Array[Dictionary] = []
static var SKILLS: Dictionary = {}
static var _initialized: bool = false


static func _static_init() -> void:
	_ensure_initialized()


static func _ensure_initialized() -> void:
	if _initialized and not SKILLS.is_empty():
		return
	var f := FileAccess.open(SEED_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		var d := parsed as Dictionary
		apply_bootstrap(
			d.get("hero_skills", []) as Array if d.get("hero_skills") is Array else [],
			d.get("quick_emotes", []) as Array if d.get("quick_emotes") is Array else []
		)


static func _parse_color(v: Variant, fallback: Color = Color.WHITE) -> Color:
	if v is Color:
		return v as Color
	var s := str(v).strip_edges()
	if s != "":
		return Color.from_string(s, fallback)
	return fallback


static func _normalize_skill(raw: Dictionary) -> Dictionary:
	var out := raw.duplicate(true)
	for sn_key: String in ["skill_id", "archetype", "celebration_style", "accessory", "cam_preset"]:
		if out.has(sn_key):
			out[sn_key] = StringName(str(out[sn_key]))
	for col_key: String in ["primary_color", "accent_color", "rim_color", "hair_color", "hair_accent_color", "shorts_color", "shoe_color"]:
		if out.has(col_key):
			out[col_key] = _parse_color(out[col_key], Color.WHITE)
	for flt_key: String in [
		"flight_time", "drag_scale", "curve_accel_x", "phantom_brake_time",
		"phantom_brake_drag", "zigzag_flip_time", "gravity_boost_time",
		"gravity_boost_mult", "net_margin", "target_z_min", "target_z_max",
	]:
		if out.has(flt_key):
			out[flt_key] = float(out[flt_key])
	return out


static func apply_bootstrap(hero_skills_arr: Array, quick_emotes_arr: Array) -> void:
	if not hero_skills_arr.is_empty():
		HERO_ORDER.clear()
		SKILLS.clear()
		for entry_v in hero_skills_arr:
			if entry_v is Dictionary:
				var raw := entry_v as Dictionary
				var oid := str(raw.get("outfit_id", "")).strip_edges()
				if oid == "":
					continue
				HERO_ORDER.append(oid)
				SKILLS[oid] = _normalize_skill(raw)

	if not quick_emotes_arr.is_empty():
		QUICK_EMOTES.clear()
		QUICK_EMOTE_ICONS.clear()
		QUICK_EMOTE_DEFS.clear()
		for idx: int in range(quick_emotes_arr.size()):
			var ev: Variant = quick_emotes_arr[idx]
			if ev is Dictionary:
				var ed := ev as Dictionary
				var txt := str(ed.get("text", ""))
				var ic := str(ed.get("icon", ""))
				var tip := str(ed.get("tip", "%s [F%d]" % [txt, idx + 1]))
				QUICK_EMOTES.append(txt)
				QUICK_EMOTE_ICONS.append(ic)
				QUICK_EMOTE_DEFS.append({"id": int(ed.get("id", idx)), "text": txt, "icon": ic, "tip": tip})

	_initialized = true


static func get_skill_for_outfit(outfit_id: String) -> Dictionary:
	_ensure_initialized()
	if SKILLS.has(outfit_id):
		return SKILLS[outfit_id]
	if SKILLS.has("blaze_red"):
		return SKILLS["blaze_red"]
	if not SKILLS.is_empty():
		return SKILLS.values()[0]
	return {}


static func get_skill_by_id(skill_id: StringName) -> Dictionary:
	_ensure_initialized()
	for k: String in SKILLS.keys():
		var s: Dictionary = SKILLS[k]
		if s.get("skill_id", &"") == skill_id:
			return s
	return get_skill_for_outfit("blaze_red")
