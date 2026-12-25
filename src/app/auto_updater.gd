class_name AutoUpdater
extends CanvasLayer

# Automatic Self-Updater for Standalone Windows PC (.exe) AND Android (.pck OTA Hot-Update!):
# - Windows PC: checks GET <server>/v1/version, streams BadmintonPro-Windows-PC.zip, verifies SHA-256,
#   extracts BadmintonPro.exe, and atomically swaps + relaunches via PowerShell.
# - Android: checks GET <server>/v1/version, streams BadmintonPro-Android.pck to user://ota_patch.pck,
#   verifies SHA-256, calls ProjectSettings.load_resource_pack(..., true), and hot-reloads the game
#   with ZERO APK reinstall required (just like PUBG Mobile / Arena of Valor)!

const VERSION_FILE_RES := "res://data/build_version.txt"
const OTA_PCK_PATH := "user://ota_patch.pck"
const OTA_PCK_TMP := "user://ota_patch.pck.tmp"
const OTA_META_PATH := "user://ota_meta.json"
const USER_AGENT := "BadmintonPro-Updater/1.1"

var _is_android: bool = false
var _base_url: String = ""
var _local_ver: String = ""
var _remote_ver: String = ""
var _expected_zip_sha: String = ""
var _expected_exe_sha: String = ""
var _expected_zip_size: int = 0
var _exe_path: String = ""
var _exe_dir: String = ""
var _zip_tmp_path: String = ""
var _new_exe_path: String = ""
var _ps1_path: String = ""

var _check_http: HTTPRequest = null
var _dl_http: HTTPRequest = null
var _downloading: bool = false
var _cancelled: bool = false

# Background worker thread for non-blocking SHA-256 verification + ZIP extraction (0ms UI freeze!)
var _worker_thread: Thread = null
var _worker_mutex: Mutex = Mutex.new()
var _worker_active: bool = false
var _worker_done: bool = false
var _worker_ok: bool = false
var _worker_err: String = ""
var _worker_status: String = ""

# UI Overlay Controls
var _root: Control = null
var _title_lbl: Label = null
var _status_lbl: Label = null
var _bar_bg: ColorRect = null
var _bar_fill: ColorRect = null
var _open_web_btn: Button = null
var _cancel_btn: Button = null


func _ready() -> void:
	layer = 120
	if not _should_run_updater():
		queue_free()
		return

	_is_android = OS.get_name() == "Android"
	if _is_android:
		_zip_tmp_path = OTA_PCK_TMP
	else:
		_exe_path = OS.get_executable_path()
		_exe_dir = _exe_path.get_base_dir()
		_zip_tmp_path = _exe_dir.path_join("_badminton_update.zip")
		_new_exe_path = _exe_path + ".new"
		_ps1_path = _exe_dir.path_join("_badminton_updater.ps1")
	_cleanup_temp_files()

	_local_ver = _read_local_version()
	if _local_ver == "" or _local_ver == "dev":
		print("[AutoUpdater] Skipping dev/unversioned build (ver='%s')" % _local_ver)
		queue_free()
		return

	var relay := UserSettings.get_default_relay_url()
	_base_url = OnlineManager.derive_http_base(relay)
	if not _base_url.begins_with("http://") and not _base_url.begins_with("https://"):
		print("[AutoUpdater] Invalid base URL: %s" % _base_url)
		queue_free()
		return

	print("[AutoUpdater] Checking updates: local=%s server=%s" % [_local_ver, _base_url])
	_check_http = HTTPRequest.new()
	_check_http.timeout = 15.0
	_check_http.use_threads = true
	add_child(_check_http)
	_check_http.request_completed.connect(_on_version_checked)
	var url := "%s/v1/version?t=%d" % [_base_url, Time.get_unix_time_from_system()]
	var err := _check_http.request(url, ["User-Agent: " + USER_AGENT, "Cache-Control: no-cache"])
	if err != OK:
		print("[AutoUpdater] Version request failed err=%d" % err)
		queue_free()


func _exit_tree() -> void:
	if _worker_thread != null and _worker_thread.is_started():
		_worker_thread.wait_to_finish()
		_worker_thread = null


func _should_run_updater() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if OS.get_name() != "Windows" and OS.get_name() != "Android":
		return false
	# Godot 4 exported builds carry "template" (and not "editor"); Godot 3's "standalone" tag does not exist in Godot 4!
	if OS.has_feature("editor") or not OS.has_feature("template"):
		return false
	return true


func _read_local_version() -> String:
	if _is_android:
		var bus := get_node_or_null("/root/GameBus")
		if bus != null:
			var ota_v := str(bus.get("ota_mounted_version")).strip_edges()
			if ota_v != "":
				return ota_v
	if not FileAccess.file_exists(VERSION_FILE_RES):
		return ""
	var f := FileAccess.open(VERSION_FILE_RES, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text().strip_edges()


func _cleanup_temp_files() -> void:
	if _is_android:
		if FileAccess.file_exists(OTA_PCK_TMP):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(OTA_PCK_TMP))
		return
	for p: String in [_zip_tmp_path, _new_exe_path, _ps1_path, _exe_dir.path_join("_upd_probe.tmp")]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _can_write_to_exe_dir() -> bool:
	var probe := _exe_dir.path_join("_upd_probe.tmp")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string("ok")
	f.close()
	DirAccess.remove_absolute(probe)
	return true


func _on_version_checked(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _check_http != null:
		_check_http.queue_free()
		_check_http = null
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		print("[AutoUpdater] Version check failed result=%d http=%d" % [result, response_code])
		queue_free()
		return

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		queue_free()
		return
	var d := parsed as Dictionary
	if not bool(d.get("available", false)):
		queue_free()
		return

	if _is_android:
		_remote_ver = str(d.get("android_pck_version", d.get("version", ""))).strip_edges()
		if _remote_ver == "" or _remote_ver == _local_ver:
			print("[AutoUpdater] Android up to date (ver=%s)" % _local_ver)
			queue_free()
			return
		var pck_path_url := str(d.get("android_pck_url", "")).strip_edges()
		if pck_path_url == "":
			# No Android OTA patch published yet
			queue_free()
			return
		_expected_zip_sha = str(d.get("android_pck_sha256", "")).strip_edges().to_lower()
		_expected_zip_size = int(d.get("android_pck_size", 0))
		var min_eng := str(d.get("android_min_engine", "")).strip_edges()
		var cur_eng := "%d.%d" % [int(Engine.get_version_info().get("major", 4)), int(Engine.get_version_info().get("minor", 8))]
		print("[AutoUpdater] Android OTA available: %s -> %s" % [_local_ver, _remote_ver])
		_build_overlay()
		if min_eng != "" and min_eng != cur_eng:
			_show_manual_fallback("Bản cập nhật v%s yêu cầu cài lại APK mới hơn.\nBấm nút bên dưới để tải file .APK mới!" % _remote_ver)
			return
		var dl_pck_url := pck_path_url if pck_path_url.begins_with("http") else (_base_url + pck_path_url)
		dl_pck_url += ("&v=" if dl_pck_url.contains("?") else "?v=") + _remote_ver
		_start_download(dl_pck_url)
		return

	_remote_ver = str(d.get("version", "")).strip_edges()
	if _remote_ver == "" or _remote_ver == _local_ver:
		print("[AutoUpdater] Up to date (ver=%s)" % _local_ver)
		queue_free()
		return
	print("[AutoUpdater] New version available: %s -> %s" % [_local_ver, _remote_ver])

	var zip_path_url := str(d.get("zip_url", "/download/BadmintonPro-Windows-PC.zip"))
	_expected_zip_sha = str(d.get("zip_sha256", "")).strip_edges().to_lower()
	_expected_exe_sha = str(d.get("exe_sha256", "")).strip_edges().to_lower()
	_expected_zip_size = int(d.get("zip_size", 0))

	_build_overlay()

	if not _can_write_to_exe_dir():
		_show_manual_fallback("Thư mục chứa game không cho phép ghi đè tự động.\nHãy bấm nút bên dưới để tải trực tiếp bản mới!")
		return

	var dl_url := zip_path_url if zip_path_url.begins_with("http") else (_base_url + zip_path_url)
	dl_url += ("&v=" if dl_url.contains("?") else "?v=") + _remote_ver
	_start_download(dl_url)


func _start_download(url: String) -> void:
	_downloading = true
	_cancelled = false
	_dl_http = HTTPRequest.new()
	_dl_http.download_file = _zip_tmp_path
	_dl_http.download_chunk_size = 65536
	_dl_http.body_size_limit = -1
	_dl_http.timeout = 180.0
	_dl_http.use_threads = true
	add_child(_dl_http)
	_dl_http.request_completed.connect(_on_download_completed)
	var err := _dl_http.request(url, ["User-Agent: " + USER_AGENT, "Cache-Control: no-cache"])
	if err != OK:
		_downloading = false
		_show_manual_fallback("Không thể khởi tạo tải cập nhật (mã lỗi %d)." % err)


func _process(_delta: float) -> void:
	if _worker_active:
		_worker_mutex.lock()
		var done := _worker_done
		var ok := _worker_ok
		var err_msg := _worker_err
		var w_status := _worker_status
		_worker_mutex.unlock()
		if _status_lbl != null and w_status != "":
			_status_lbl.text = w_status
			_status_lbl.visible = true
		if done:
			_worker_active = false
			if _worker_thread != null and _worker_thread.is_started():
				_worker_thread.wait_to_finish()
				_worker_thread = null
			_on_worker_finished(ok, err_msg)
		return
	if not _downloading or _dl_http == null or _bar_bg == null or _bar_fill == null:
		return
	var got := _dl_http.get_downloaded_bytes()
	var total := _dl_http.get_body_size()
	if total <= 0:
		total = _expected_zip_size
	if total > 0:
		var frac := clampf(float(got) / float(total), 0.0, 1.0)
		_bar_fill.offset_right = _bar_bg.size.x * frac
		if _status_lbl != null:
			_status_lbl.text = "Đang tải phiên bản v%s... %d%%  (%.1f / %.1f MB)" % [
				_remote_ver,
				int(round(frac * 100.0)),
				float(got) / 1048576.0,
				float(total) / 1048576.0,
			]
			_status_lbl.visible = true
	elif got > 0 and _status_lbl != null:
		_status_lbl.text = "Đang tải phiên bản v%s... %.1f MB" % [_remote_ver, float(got) / 1048576.0]
		_status_lbl.visible = true


func _set_worker_status(msg: String) -> void:
	_worker_mutex.lock()
	_worker_status = msg
	_worker_mutex.unlock()


func _on_download_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_downloading = false
	if _dl_http != null:
		_dl_http.queue_free()
		_dl_http = null
	if _cancelled:
		_cleanup_temp_files()
		queue_free()
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or not FileAccess.file_exists(_zip_tmp_path):
		_cleanup_temp_files()
		_show_manual_fallback("Tải bản cập nhật bị gián đoạn (HTTP %d)." % response_code)
		return

	if _cancel_btn != null:
		_cancel_btn.disabled = true
	if _bar_bg != null and _bar_fill != null:
		_bar_fill.offset_right = _bar_bg.size.x

	_worker_done = false
	_worker_ok = false
	_worker_err = ""
	_worker_status = ""
	_worker_active = true
	_worker_thread = Thread.new()
	var start_err := _worker_thread.start(_worker_verify_and_extract)
	if start_err != OK:
		_worker_active = false
		_worker_thread = null
		# Safe synchronous fallback if OS refuses thread creation
		_worker_verify_and_extract()
		_on_worker_finished(_worker_ok, _worker_err)


func _worker_verify_and_extract() -> void:
	var ok := false
	var err_msg := ""

	if _is_android:
		if _expected_zip_sha != "":
			_set_worker_status("Đang kiểm tra toàn vẹn bản cập nhật (SHA-256)...")
			var actual_pck_sha := _compute_sha256(_zip_tmp_path)
			if actual_pck_sha != _expected_zip_sha:
				_finish_worker(false, "Gói cập nhật Android không khớp mã kiểm tra SHA-256.")
				return
		_set_worker_status("Đang cài đặt bản cập nhật vào máy...")
		var src_abs := ProjectSettings.globalize_path(_zip_tmp_path)
		var dst_abs := ProjectSettings.globalize_path(OTA_PCK_PATH)
		if FileAccess.file_exists(OTA_PCK_PATH):
			DirAccess.remove_absolute(dst_abs)
		var mv_err := DirAccess.rename_absolute(src_abs, dst_abs)
		if mv_err != OK:
			_finish_worker(false, "Không thể lưu gói cập nhật OTA (mã lỗi %d)." % mv_err)
			return
		var bus := get_node_or_null("/root/GameBus")
		var apk_base := str(bus.get("base_apk_version")) if bus != null else ""
		var meta := {
			"pck_version": _remote_ver,
			"apk_build_version": apk_base,
			"engine_version": str(Engine.get_version_info().get("string", "")),
			"boot_attempts": 0,
		}
		var mf := FileAccess.open(OTA_META_PATH, FileAccess.WRITE)
		if mf != null:
			mf.store_string(JSON.stringify(meta))
			mf.close()
		_finish_worker(true, "")
		return

	if _expected_zip_sha != "":
		_set_worker_status("Đang kiểm tra toàn vẹn gói ZIP (SHA-256)...")
		var actual_zip_sha := _compute_sha256(_zip_tmp_path)
		if actual_zip_sha != _expected_zip_sha:
			err_msg = "Gói tải về không khớp mã kiểm tra SHA-256."
			_finish_worker(false, err_msg)
			return

	_set_worker_status("Đang giải nén BadmintonPro.exe...")
	var zr := ZIPReader.new()
	if zr.open(_zip_tmp_path) != OK:
		_finish_worker(false, "Không thể mở gói cập nhật.")
		return

	var exe_entry := ""
	for entry: String in zr.get_files():
		if entry.get_file().to_lower() == "badmintonpro.exe" or entry.to_lower().ends_with(".exe"):
			exe_entry = entry
			break
	if exe_entry == "":
		zr.close()
		_finish_worker(false, "Không tìm thấy BadmintonPro.exe trong gói cập nhật.")
		return

	var exe_bytes := zr.read_file(exe_entry)
	zr.close()
	DirAccess.remove_absolute(_zip_tmp_path)
	if exe_bytes.is_empty():
		_finish_worker(false, "Dữ liệu bản cập nhật trống.")
		return

	_set_worker_status("Đang ghi tệp cập nhật mới...")
	var out_f := FileAccess.open(_new_exe_path, FileAccess.WRITE)
	if out_f == null:
		_finish_worker(false, "Không thể ghi tệp cập nhật vào thư mục game.")
		return
	out_f.store_buffer(exe_bytes)
	out_f.close()

	if _expected_exe_sha != "":
		_set_worker_status("Đang xác thực BadmintonPro.exe...")
		var actual_exe_sha := _compute_sha256(_new_exe_path)
		if actual_exe_sha != _expected_exe_sha:
			_finish_worker(false, "Tệp BadmintonPro.exe sau giải nén không khớp mã kiểm tra.")
			return

	ok = true
	_finish_worker(ok, err_msg)


func _finish_worker(ok: bool, err_msg: String) -> void:
	_worker_mutex.lock()
	_worker_ok = ok
	_worker_err = err_msg
	_worker_done = true
	_worker_mutex.unlock()


func _on_worker_finished(ok: bool, err_msg: String) -> void:
	if not ok:
		_cleanup_temp_files()
		_show_manual_fallback(err_msg if err_msg != "" else "Cập nhật thất bại.")
		return
	if _is_android:
		print("[AutoUpdater] Android OTA verified -> mounting patch v%s & reloading game!" % _remote_ver)
		if _status_lbl != null:
			_status_lbl.text = "✓ Đã cập nhật v%s! Đang nạp lại game..." % _remote_ver
		var bus := get_node_or_null("/root/GameBus")
		if bus != null:
			bus.set("ota_mounted_version", _remote_ver)
		var mounted := ProjectSettings.load_resource_pack(OTA_PCK_PATH, true)
		await get_tree().process_frame
		if mounted:
			var fresh_root := ResourceLoader.load("res://src/app/app_root.tscn", "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
			if fresh_root != null:
				get_tree().change_scene_to_packed(fresh_root)
				return
		_show_manual_fallback("Đã tải xong bản mới! Hãy đóng và mở lại ứng dụng để áp dụng.")
		return
	print("[AutoUpdater] Verified & extracted OK -> launching swapper to restart into %s" % _remote_ver)
	await get_tree().process_frame
	if _launch_swap_and_restart():
		get_tree().quit(0)
	else:
		print("[AutoUpdater] ERROR: Failed to launch PowerShell swapper!")
		_cleanup_temp_files()
		_show_manual_fallback("Không thể tự khởi động lại game. Hãy tải trực tiếp bản mới.")


func _compute_sha256(file_path: String) -> String:
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	while not f.eof_reached():
		var chunk := f.get_buffer(1048576)
		if chunk.is_empty():
			break
		ctx.update(chunk)
	f.close()
	return ctx.finish().hex_encode().to_lower()


func _ps_single_quote(s: String) -> String:
	return s.replace("/", "\\").replace("'", "''")


func _launch_swap_and_restart() -> bool:
	var cur_pid := OS.get_process_id()
	var exe_win := _ps_single_quote(_exe_path)
	var new_win := _ps_single_quote(_new_exe_path)
	var script := (
		"$pidToWait = %d\r\n" % cur_pid
		+ "$exePath = '%s'\r\n" % exe_win
		+ "$newPath = '%s'\r\n" % new_win
		+ "try { Wait-Process -Id $pidToWait -Timeout 15 -ErrorAction SilentlyContinue } catch {}\r\n"
		+ "Start-Sleep -Milliseconds 350\r\n"
		+ "$swapped = $false\r\n"
		+ "for ($i = 0; $i -lt 15; $i++) {\r\n"
		+ "    try {\r\n"
		+ "        Move-Item -LiteralPath $newPath -Destination $exePath -Force -ErrorAction Stop\r\n"
		+ "        $swapped = $true\r\n"
		+ "        break\r\n"
		+ "    } catch {\r\n"
		+ "        Start-Sleep -Milliseconds 400\r\n"
		+ "    }\r\n"
		+ "}\r\n"
		+ "if (Test-Path -LiteralPath $exePath) {\r\n"
		+ "    Start-Process -FilePath $exePath -WorkingDirectory (Split-Path -Parent $exePath)\r\n"
		+ "}\r\n"
		+ "Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue\r\n"
	)
	var f := FileAccess.open(_ps1_path, FileAccess.WRITE)
	if f == null:
		return false
	# Write UTF-8 with BOM so Windows PowerShell 5.1 parses Vietnamese folder paths accurately!
	f.store_buffer(PackedByteArray([0xEF, 0xBB, 0xBF]))
	f.store_string(script)
	f.close()
	var ps1_win := _ps1_path.replace("/", "\\")
	var child_pid := OS.create_process("powershell.exe", [
		"-NoProfile",
		"-ExecutionPolicy",
		"Bypass",
		"-WindowStyle",
		"Hidden",
		"-File",
		ps1_win,
	], false)
	return child_pid > 0


func _show_manual_fallback(reason: String) -> void:
	if _title_lbl != null:
		_title_lbl.text = "KHÔNG THỂ TỰ CẬP NHẬT"
		_title_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_AMBER)
	if _status_lbl != null:
		_status_lbl.text = reason
		_status_lbl.visible = true
	if _open_web_btn != null:
		_open_web_btn.visible = true
	if _cancel_btn != null:
		_cancel_btn.disabled = false
		_cancel_btn.text = "TIẾP TỤC VÀO GAME"


func _build_overlay() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = UIPalette.DIM_PASTEL
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(440.0, 0.0)
	card.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_CREAM, UIPalette.INK_OUTLINE, 26, 6))
	center.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 28)
	pad.add_theme_constant_override("margin_right", 28)
	pad.add_theme_constant_override("margin_top", 20)
	pad.add_theme_constant_override("margin_bottom", 22)
	card.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	pad.add_child(v)

	var upd_m := CenterContainer.new()
	upd_m.add_child(UIPalette.make_mascot_rect(&"cheer", 72.0))
	v.add_child(upd_m)

	_title_lbl = UIPalette.make_label("⚡ ĐANG CẬP NHẬT PHIÊN BẢN MỚI", 20, UIPalette.ACCENT_BLUE, &"extrabold")
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title_lbl)

	_bar_bg = ColorRect.new()
	_bar_bg.custom_minimum_size = Vector2(0.0, 14.0)
	_bar_bg.color = Color(0.88, 0.92, 0.98, 0.96)
	v.add_child(_bar_bg)

	_bar_fill = ColorRect.new()
	_bar_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_bar_fill.offset_right = 0.0
	_bar_fill.color = UIPalette.ACCENT_MINT
	_bar_bg.add_child(_bar_fill)

	_status_lbl = UIPalette.make_label("", 12, UIPalette.TEXT_PRIMARY, &"medium")
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.visible = false
	v.add_child(_status_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 10)
	v.add_child(btn_row)

	_open_web_btn = UIPalette.make_button("TẢI APK MỚI" if _is_android else "TẢI THỦ CÔNG (.EXE)", &"glass", Vector2(180.0, 38.0), 12)
	_open_web_btn.visible = false
	_open_web_btn.pressed.connect(func() -> void:
		OS.shell_open(_base_url + "/download")
	)
	btn_row.add_child(_open_web_btn)

	_cancel_btn = UIPalette.make_button("BỎ QUA LẦN NÀY", &"glass", Vector2(160.0, 38.0), 12)
	_cancel_btn.pressed.connect(func() -> void:
		_cancelled = true
		_downloading = false
		if _dl_http != null:
			_dl_http.cancel_request()
			_dl_http.queue_free()
			_dl_http = null
		_cleanup_temp_files()
		queue_free()
	)
	btn_row.add_child(_cancel_btn)
