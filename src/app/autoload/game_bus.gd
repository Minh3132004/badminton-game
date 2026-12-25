extends Node

signal request_start_match(mode_id: StringName)
signal request_start_practice
signal request_open_locker
signal request_open_online_lobby
signal request_start_online_match(cfg: Dictionary)
signal request_open_tournament
signal request_start_tournament_match(cfg: Dictionary)
signal request_return_to_title

signal shuttle_hit(kind: StringName, world_pos: Vector3, is_human: bool)
signal net_clipped(world_pos: Vector3)
signal serve_ready
signal point_scored(winner_team: int, reason: String)
signal ui_clicked
signal settings_changed

const OTA_PCK_PATH := "user://ota_patch.pck"
const OTA_META_PATH := "user://ota_meta.json"
const BASE_VERSION_RES := "res://data/build_version.txt"

var ota_mounted_version: String = ""
var base_apk_version: String = ""


func _init() -> void:
	_try_mount_android_ota_patch()


func _read_text_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text().strip_edges()


func _write_ota_meta(meta: Dictionary) -> void:
	var f := FileAccess.open(OTA_META_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(meta))
		f.close()


func _clear_ota_patch() -> void:
	for p: String in [OTA_PCK_PATH, OTA_META_PATH, "user://ota_patch.pck.tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _try_mount_android_ota_patch() -> void:
	base_apk_version = _read_text_file(BASE_VERSION_RES)
	if DisplayServer.get_name() == "headless":
		return
	if OS.get_name() != "Android" or OS.has_feature("editor") or not OS.has_feature("template"):
		return
	if not FileAccess.file_exists(OTA_PCK_PATH) or not FileAccess.file_exists(OTA_META_PATH):
		return
	var parsed: Variant = JSON.parse_string(_read_text_file(OTA_META_PATH))
	if not (parsed is Dictionary):
		_clear_ota_patch()
		return
	var meta := parsed as Dictionary
	var cur_engine := str(Engine.get_version_info().get("string", ""))
	if str(meta.get("engine_version", "")) != cur_engine:
		_clear_ota_patch()
		return
	if base_apk_version != "" and str(meta.get("apk_build_version", "")) != base_apk_version:
		# User installed a brand-new APK -> discard older OTA patch so fresh APK takes over!
		_clear_ota_patch()
		return
	var attempts := int(meta.get("boot_attempts", 0))
	if attempts >= 2:
		# Crash-loop safety guard: auto-rollback bad patch!
		printerr("[OTA] Patch failed to boot %d times -> rolling back to base APK" % attempts)
		_clear_ota_patch()
		return
	meta["boot_attempts"] = attempts + 1
	_write_ota_meta(meta)
	if ProjectSettings.load_resource_pack(OTA_PCK_PATH, true):
		ota_mounted_version = str(meta.get("pck_version", "")).strip_edges()
		print("[OTA] Mounted Android OTA patch v%s" % ota_mounted_version)
	else:
		printerr("[OTA] Failed to load_resource_pack -> clearing patch")
		_clear_ota_patch()


func mark_ota_boot_success() -> void:
	if ota_mounted_version == "" or not FileAccess.file_exists(OTA_META_PATH):
		return
	var parsed: Variant = JSON.parse_string(_read_text_file(OTA_META_PATH))
	if parsed is Dictionary:
		var meta := parsed as Dictionary
		if int(meta.get("boot_attempts", 0)) != 0:
			meta["boot_attempts"] = 0
			_write_ota_meta(meta)
