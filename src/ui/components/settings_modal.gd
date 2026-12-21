class_name SettingsModal
extends Control

# Organized Tabbed Settings Modal shared by TitleScreen and MatchHUD:
# - Lối chơi (Góc nhìn camera, Chế độ lướt)
# - Âm thanh (Bật/tắt tiếng, 4 thanh âm lượng riêng)
# - Đồ họa (Cao / Mượt)
# - Tài khoản (Tên đấu thủ, Đăng nhập / Quản lý tài khoản)
signal closed

var _active_tab: String = "gameplay"
var _tab_buttons: Dictionary = {}
var _tab_panels: Dictionary = {}

# Gameplay tab controls
var _cam_buttons: Dictionary = {}
var _dash_key_btn: Button
var _dash_key_reset_btn: Button
var _dash_key_status_lbl: Label
var _listening_dash_key: bool = false

# Audio tab controls
var _mute_btn: Button
var _master_slider: HSlider
var _master_val: Label
var _sfx_slider: HSlider
var _sfx_val: Label
var _crowd_slider: HSlider
var _crowd_val: Label
var _voice_slider: HSlider
var _voice_val: Label

# Graphics tab controls
var _gfx_high_btn: Button
var _gfx_smooth_btn: Button
var _gfx_desc_lbl: Label

# Account tab controls
var _acc_summary_lbl: Label
var _acc_sub_lbl: Label
var _acc_rank_icon: TextureRect
var _account_btn: Button
var _auth_modal: AuthModal


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	_select_tab("gameplay")
	_sync_from_settings()


func _emit_click() -> void:
	var bus := get_node_or_null("/root/GameBus")
	if bus != null:
		bus.ui_clicked.emit()


func _get_settings() -> Node:
	return get_node_or_null("/root/UserSettings")


func open_modal(initial_tab: String = "") -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_listening_dash_key = false
	if initial_tab != "" and _tab_panels.has(initial_tab):
		_select_tab(initial_tab)
	_sync_from_settings()
	visible = true


func close_modal() -> void:
	_listening_dash_key = false
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not _listening_dash_key:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		get_viewport().set_input_as_handled()
		if ke.keycode == KEY_ESCAPE:
			_listening_dash_key = false
			if _dash_key_status_lbl != null:
				_dash_key_status_lbl.text = "Đã hủy đổi phím."
				_dash_key_status_lbl.add_theme_color_override("font_color", UIPalette.TEXT_MUTED)
			_sync_from_settings()
			return
		var us := _get_settings()
		if us != null and bool(us.call("set_dash_key", ke.keycode)):
			_listening_dash_key = false
			_emit_click()
			var klbl: String = str(us.call("get_dash_key_label", ke.keycode))
			if _dash_key_status_lbl != null:
				_dash_key_status_lbl.text = "✓ Đã gán phím [%s] để Lướt nhanh!" % klbl
				_dash_key_status_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_MINT)
			_sync_from_settings()
		else:
			var bad_name := OS.get_keycode_string(ke.keycode).strip_edges().to_upper()
			if _dash_key_status_lbl != null:
				_dash_key_status_lbl.text = "Phím [%s] trùng phím di chuyển/nhảy — hãy chọn phím khác!" % (bad_name if bad_name != "" else "?")
				_dash_key_status_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_CORAL)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.05, 0.11, 0.68)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(640.0, 412.0)
	card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.24, 0.90, 0.72, 0.55), 22))
	center.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 18)
	card.add_child(pad)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 14)
	pad.add_child(root_v)

	# --- Header ---
	var head := HBoxContainer.new()
	root_v.add_child(head)

	var ttl := UIPalette.make_label("⚙ CÀI ĐẶT", 21, UIPalette.TEXT_PRIMARY, &"extrabold")
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)

	var x_btn := UIPalette.make_button("✕", &"glass", Vector2(38.0, 36.0), 15)
	x_btn.pressed.connect(func() -> void:
		_emit_click()
		close_modal()
	)
	head.add_child(x_btn)

	# --- Split Body: Left Category Sidebar | Right Active Section Panel ---
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root_v.add_child(body)

	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size = Vector2(162.0, 0.0)
	sidebar.add_theme_constant_override("separation", 8)
	body.add_child(sidebar)

	for cfg in [
		["gameplay", "🎮 Lối chơi"],
		["audio", "🔊 Âm thanh"],
		["graphics", "🖥️ Đồ họa"],
		["account", "👤 Tài khoản"],
	]:
		var tid: String = cfg[0]
		var tb := UIPalette.make_button(str(cfg[1]), &"glass", Vector2(0.0, 44.0), 13)
		tb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tb.pressed.connect(func() -> void:
			_emit_click()
			_select_tab(tid)
		)
		sidebar.add_child(tb)
		_tab_buttons[tid] = tb

	var content_card := PanelContainer.new()
	content_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var c_st := StyleBoxFlat.new()
	c_st.bg_color = Color(0.045, 0.075, 0.145, 0.78)
	c_st.set_corner_radius_all(16)
	c_st.set_border_width_all(1)
	c_st.border_color = Color(1.0, 1.0, 1.0, 0.12)
	content_card.add_theme_stylebox_override("panel", c_st)
	body.add_child(content_card)

	var c_pad := MarginContainer.new()
	c_pad.add_theme_constant_override("margin_left", 18)
	c_pad.add_theme_constant_override("margin_right", 18)
	c_pad.add_theme_constant_override("margin_top", 16)
	c_pad.add_theme_constant_override("margin_bottom", 16)
	content_card.add_child(c_pad)

	var content_stack := Control.new()
	content_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c_pad.add_child(content_stack)

	_build_gameplay_tab(content_stack)
	_build_audio_tab(content_stack)
	_build_graphics_tab(content_stack)
	_build_account_tab(content_stack)

	# --- Clean Footer ---
	var foot := HBoxContainer.new()
	root_v.add_child(foot)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)
	var ok_btn := UIPalette.make_button("XONG", &"mint", Vector2(128.0, 40.0), 13)
	ok_btn.pressed.connect(func() -> void:
		_emit_click()
		close_modal()
	)
	foot.add_child(ok_btn)

	_auth_modal = AuthModal.new()
	_auth_modal.closed.connect(_sync_from_settings)
	_auth_modal.auth_succeeded.connect(_sync_from_settings)
	add_child(_auth_modal)


func _make_tab_container(parent: Control, tab_id: String, heading: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 12)
	v.visible = false
	parent.add_child(v)
	v.add_child(UIPalette.make_label(heading, 15, UIPalette.ACCENT_CYAN, &"extrabold"))
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0.0, 1.0)
	sep.color = Color(1.0, 1.0, 1.0, 0.10)
	v.add_child(sep)
	_tab_panels[tab_id] = v
	return v


func _build_gameplay_tab(parent: Control) -> void:
	var v := _make_tab_container(parent, "gameplay", "LỐI CHƠI & ĐIỀU KHIỂN")

	var cam_box := VBoxContainer.new()
	cam_box.add_theme_constant_override("separation", 6)
	v.add_child(cam_box)
	cam_box.add_child(UIPalette.make_label("Góc nhìn camera (phím tắt [V])", 13, UIPalette.TEXT_PRIMARY, &"bold"))
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 8)
	cam_box.add_child(cam_row)
	for c_cfg in [["balanced", "CÂN BẰNG"], ["behind", "SAU LƯNG"], ["tactical", "TOÀN SÂN"]]:
		var cid: String = c_cfg[0]
		var cb := UIPalette.make_button(str(c_cfg[1]), &"glass", Vector2(0.0, 40.0), 12)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.pressed.connect(func() -> void:
			var us := _get_settings()
			if us != null:
				us.camera_preset = cid
				us.save_settings()
			_emit_click()
			_sync_from_settings()
		)
		cam_row.add_child(cb)
		_cam_buttons[cid] = cb

	if not PlatformProfile.is_mobile():
		var dash_box := VBoxContainer.new()
		dash_box.add_theme_constant_override("separation", 6)
		v.add_child(dash_box)
		dash_box.add_child(UIPalette.make_label("Phím Lướt nhanh (Dash)", 13, UIPalette.TEXT_PRIMARY, &"bold"))

		var dash_key_row := HBoxContainer.new()
		dash_key_row.add_theme_constant_override("separation", 8)
		dash_box.add_child(dash_key_row)

		_dash_key_btn = UIPalette.make_button("ĐỔI PHÍM: [ SHIFT ]", &"glass", Vector2(0.0, 40.0), 12)
		_dash_key_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_dash_key_btn.pressed.connect(func() -> void:
			_emit_click()
			_dash_key_btn.release_focus()
			_listening_dash_key = not _listening_dash_key
			if _dash_key_status_lbl != null:
				if _listening_dash_key:
					_dash_key_status_lbl.text = "Nhấn 1 phím bất kỳ trên bàn phím để gán (ESC để hủy)..."
					_dash_key_status_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_AMBER)
				else:
					_dash_key_status_lbl.text = ""
			_sync_from_settings()
		)
		dash_key_row.add_child(_dash_key_btn)

		_dash_key_reset_btn = UIPalette.make_button("Mặc định (SHIFT)", &"glass", Vector2(138.0, 40.0), 11)
		_dash_key_reset_btn.pressed.connect(func() -> void:
			_listening_dash_key = false
			var us := _get_settings()
			if us != null:
				us.call("set_dash_key", KEY_SHIFT)
			_emit_click()
			if _dash_key_status_lbl != null:
				_dash_key_status_lbl.text = "Đã đặt lại phím [SHIFT]."
				_dash_key_status_lbl.add_theme_color_override("font_color", UIPalette.TEXT_MUTED)
			_sync_from_settings()
		)
		dash_key_row.add_child(_dash_key_reset_btn)

		_dash_key_status_lbl = UIPalette.make_label("", 11, UIPalette.TEXT_MUTED, &"medium")
		_dash_key_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dash_box.add_child(_dash_key_status_lbl)


func _build_audio_tab(parent: Control) -> void:
	var v := _make_tab_container(parent, "audio", "ÂM THANH")

	var mute_row := HBoxContainer.new()
	mute_row.add_theme_constant_override("separation", 10)
	v.add_child(mute_row)
	var m_lbl := UIPalette.make_label("Trạng thái âm thanh", 13, UIPalette.TEXT_PRIMARY, &"bold")
	m_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mute_row.add_child(m_lbl)
	_mute_btn = UIPalette.make_button("🔊 ĐANG BẬT", &"glass", Vector2(140.0, 34.0), 12)
	_mute_btn.pressed.connect(func() -> void:
		var us := _get_settings()
		if us != null:
			us.sfx_enabled = not us.sfx_enabled
			us.save_settings()
			if us.sfx_enabled:
				_emit_click()
		_sync_from_settings()
	)
	mute_row.add_child(_mute_btn)

	var m_row := _make_slider_row("Âm lượng tổng", func(val: float) -> void:
		var us := _get_settings()
		if us != null:
			us.master_volume = val
			us.sfx_enabled = val > 0.005
			us.save_settings()
		_sync_from_settings()
	)
	v.add_child(m_row["root"])
	_master_slider = m_row["slider"]
	_master_val = m_row["label"]

	var s_row := _make_slider_row("Tiếng vợt & hiệu ứng", func(val: float) -> void:
		var us := _get_settings()
		if us != null:
			us.sfx_volume = val
			us.save_settings()
		_sync_from_settings()
	)
	v.add_child(s_row["root"])
	_sfx_slider = s_row["slider"]
	_sfx_val = s_row["label"]

	var c_row := _make_slider_row("Tiếng khán giả", func(val: float) -> void:
		var us := _get_settings()
		if us != null:
			us.crowd_volume = val
			us.save_settings()
		_sync_from_settings()
	)
	v.add_child(c_row["root"])
	_crowd_slider = c_row["slider"]
	_crowd_val = c_row["label"]

	var v_row := _make_slider_row("Bình luận & Trọng tài", func(val: float) -> void:
		var us := _get_settings()
		if us != null:
			us.voice_volume = val
			us.commentary_enabled = val > 0.005
			us.save_settings()
		_sync_from_settings()
	)
	v.add_child(v_row["root"])
	_voice_slider = v_row["slider"]
	_voice_val = v_row["label"]


func _build_graphics_tab(parent: Control) -> void:
	var v := _make_tab_container(parent, "graphics", "ĐỒ HỌA & HIỆU NĂNG")

	v.add_child(UIPalette.make_label("Mức chất lượng hình ảnh", 13, UIPalette.TEXT_PRIMARY, &"bold"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)

	_gfx_high_btn = UIPalette.make_button("★ CAO", &"glass", Vector2(0.0, 48.0), 14)
	_gfx_high_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gfx_high_btn.pressed.connect(func() -> void:
		var us := _get_settings()
		if us != null:
			us.graphics_quality = "high"
			us.save_settings()
		_emit_click()
		_sync_from_settings()
	)
	row.add_child(_gfx_high_btn)

	_gfx_smooth_btn = UIPalette.make_button("⚡ MƯỢT (60 FPS)", &"glass", Vector2(0.0, 48.0), 14)
	_gfx_smooth_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gfx_smooth_btn.pressed.connect(func() -> void:
		var us := _get_settings()
		if us != null:
			us.graphics_quality = "smooth"
			us.save_settings()
		_emit_click()
		_sync_from_settings()
	)
	row.add_child(_gfx_smooth_btn)

	_gfx_desc_lbl = UIPalette.make_label("", 12, UIPalette.TEXT_MUTED, &"medium")
	_gfx_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_gfx_desc_lbl)


func _build_account_tab(parent: Control) -> void:
	var v := _make_tab_container(parent, "account", "TÀI KHOẢN")

	var info_card := PanelContainer.new()
	info_card.add_theme_stylebox_override("panel", UIPalette.make_pill_box(Color(0.07, 0.12, 0.22, 0.90), Color(1.0, 1.0, 1.0, 0.14), 14))
	v.add_child(info_card)
	var ip := MarginContainer.new()
	ip.add_theme_constant_override("margin_left", 14)
	ip.add_theme_constant_override("margin_right", 14)
	ip.add_theme_constant_override("margin_top", 12)
	ip.add_theme_constant_override("margin_bottom", 12)
	info_card.add_child(ip)

	var irow := HBoxContainer.new()
	irow.add_theme_constant_override("separation", 12)
	ip.add_child(irow)

	_acc_rank_icon = TextureRect.new()
	_acc_rank_icon.custom_minimum_size = Vector2(40.0, 40.0)
	_acc_rank_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_acc_rank_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_acc_rank_icon.visible = false
	irow.add_child(_acc_rank_icon)

	var iv := VBoxContainer.new()
	iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	iv.alignment = BoxContainer.ALIGNMENT_CENTER
	iv.add_theme_constant_override("separation", 3)
	irow.add_child(iv)
	_acc_summary_lbl = UIPalette.make_label("Khách", 16, UIPalette.TEXT_PRIMARY, &"extrabold")
	_acc_sub_lbl = UIPalette.make_label("Chưa đăng nhập tài khoản", 12, UIPalette.TEXT_MUTED, &"medium")
	iv.add_child(_acc_summary_lbl)
	iv.add_child(_acc_sub_lbl)

	_account_btn = UIPalette.make_button("🔐 ĐĂNG NHẬP / ĐĂNG KÝ", &"glass", Vector2(0.0, 44.0), 13)
	_account_btn.pressed.connect(func() -> void:
		_emit_click()
		if _auth_modal != null:
			_auth_modal.open_modal("login")
	)
	v.add_child(_account_btn)


func _select_tab(tab_id: String) -> void:
	_listening_dash_key = false
	_active_tab = tab_id
	for tid: String in _tab_buttons.keys():
		var tb: Button = _tab_buttons[tid]
		UIPalette.apply_toggle_style(tb, tid == tab_id, UIPalette.ACCENT_CYAN)
	for tid: String in _tab_panels.keys():
		var panel: Control = _tab_panels[tid]
		panel.visible = tid == tab_id


func _make_slider_row(title_text: String, on_change: Callable) -> Dictionary:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)

	var top := HBoxContainer.new()
	box.add_child(top)

	var l := UIPalette.make_label(title_text, 12, UIPalette.TEXT_PRIMARY, &"bold")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(l)

	var vl := UIPalette.make_label("70%", 12, UIPalette.ACCENT_CYAN, &"extrabold")
	top.add_child(vl)

	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.custom_minimum_size = Vector2(0.0, 20.0)
	sl.value_changed.connect(on_change)
	box.add_child(sl)

	return {"root": box, "slider": sl, "label": vl}


func _sync_from_settings() -> void:
	var ps := get_node_or_null("/root/ProfileStore")
	if ps != null:
		var logged := bool(ps.get("is_logged_in"))
		var pdata: Dictionary = ps.get("data") if ps.get("data") is Dictionary else {}
		if logged:
			var mmr := int(pdata.get("mmr", 1000))
			var tier: Dictionary = ps.call("get_rank_tier", mmr)
			if _acc_summary_lbl != null:
				_acc_summary_lbl.text = "%s  (@%s)" % [str(pdata.get("display_name", "")), str(ps.get("username"))]
			if _acc_sub_lbl != null:
				_acc_sub_lbl.text = "%s (%d điểm)  •  LV.%d  •  %d XU" % [str(tier["name"]), mmr, int(pdata.get("level", 1)), int(pdata.get("coins", 0))]
			if _acc_rank_icon != null:
				var ipath := str(tier.get("icon", ""))
				if ipath != "" and ResourceLoader.exists(ipath):
					_acc_rank_icon.texture = load(ipath) as Texture2D
					_acc_rank_icon.visible = true
				else:
					_acc_rank_icon.visible = false
			if _account_btn != null:
				_account_btn.text = "⚙ QUẢN LÝ TÀI KHOẢN"
				UIPalette.apply_toggle_style(_account_btn, true, UIPalette.ACCENT_MINT)
		else:
			if _acc_summary_lbl != null:
				_acc_summary_lbl.text = "Khách"
			if _acc_sub_lbl != null:
				_acc_sub_lbl.text = "%d XU  •  Chưa đăng nhập tài khoản" % int(pdata.get("coins", 200))
			if _acc_rank_icon != null:
				_acc_rank_icon.visible = false
			if _account_btn != null:
				_account_btn.text = "🔐 ĐĂNG NHẬP / ĐĂNG KÝ MỚI"
				UIPalette.apply_toggle_style(_account_btn, false, UIPalette.ACCENT_CYAN)

	var us := _get_settings()
	if us == null:
		return

	# Gameplay tab
	for cid: String in _cam_buttons.keys():
		UIPalette.apply_toggle_style(_cam_buttons[cid] as Button, cid == str(us.camera_preset), UIPalette.ACCENT_CYAN)
	var dk_label: String = str(us.call("get_dash_key_label")) if us.has_method("get_dash_key_label") else "SHIFT"
	if _dash_key_btn != null:
		if _listening_dash_key:
			_dash_key_btn.text = "⌨ NHẤN PHÍM MỚI..."
			UIPalette.apply_toggle_style(_dash_key_btn, true, UIPalette.ACCENT_AMBER)
		else:
			_dash_key_btn.text = "ĐỔI PHÍM: [ %s ]" % dk_label
			UIPalette.apply_toggle_style(_dash_key_btn, true, UIPalette.ACCENT_MINT)

	# Audio tab
	if _mute_btn != null:
		_mute_btn.text = "🔊 ĐANG BẬT" if us.sfx_enabled else "🔇 ĐANG TẮT"
		UIPalette.apply_toggle_style(_mute_btn, us.sfx_enabled, UIPalette.ACCENT_MINT if us.sfx_enabled else UIPalette.ACCENT_CORAL)
	if _master_slider != null:
		_master_slider.set_value_no_signal(us.master_volume)
		_master_val.text = "%d%%" % int(round(us.master_volume * 100.0))
	if _sfx_slider != null:
		_sfx_slider.set_value_no_signal(us.sfx_volume)
		_sfx_val.text = "%d%%" % int(round(us.sfx_volume * 100.0))
	if _crowd_slider != null:
		_crowd_slider.set_value_no_signal(us.crowd_volume)
		_crowd_val.text = "%d%%" % int(round(us.crowd_volume * 100.0))
	if _voice_slider != null:
		_voice_slider.set_value_no_signal(us.voice_volume)
		_voice_val.text = "%d%%" % int(round(us.voice_volume * 100.0)) if us.commentary_enabled else "TẮT"

	# Graphics tab
	var is_smooth: bool = us.is_smooth_graphics()
	if _gfx_high_btn != null:
		UIPalette.apply_toggle_style(_gfx_high_btn, not is_smooth, UIPalette.ACCENT_GOLD)
	if _gfx_smooth_btn != null:
		UIPalette.apply_toggle_style(_gfx_smooth_btn, is_smooth, UIPalette.ACCENT_MINT)
	if _gfx_desc_lbl != null:
		_gfx_desc_lbl.text = (
			"Đang chọn chế độ Mượt: Giảm bóng đổ, tắt MSAA & viền khán giả giúp giữ 60 FPS ổn định trên máy cấu hình nhẹ và trình duyệt."
			if is_smooth
			else "Đang chọn chế độ Cao: Đổ bóng sắc nét, khử răng cưa MSAA 2x, hiệu ứng ánh sáng và viền anime đầy đủ."
		)
