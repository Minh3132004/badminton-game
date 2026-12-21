class_name SettingsModal
extends Control

# Clean, minimalist audio & settings overlay shared by TitleScreen and MatchHUD.
signal closed

var _name_edit: LineEdit
var _master_slider: HSlider
var _master_val: Label
var _sfx_slider: HSlider
var _sfx_val: Label
var _crowd_slider: HSlider
var _crowd_val: Label
var _voice_slider: HSlider
var _voice_val: Label
var _camera_btn: Button
var _dash_mode_btn: Button
var _quality_btn: Button
var _mute_btn: Button
var _account_btn: Button
var _auth_modal: AuthModal


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	_sync_from_settings()


func _emit_click() -> void:
	var bus := get_node_or_null("/root/GameBus")
	if bus != null:
		bus.ui_clicked.emit()


func _get_settings() -> Node:
	return get_node_or_null("/root/UserSettings")


func open_modal() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sync_from_settings()
	visible = true


func close_modal() -> void:
	visible = false
	closed.emit()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.06, 0.12, 0.58)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(396.0, 0.0)
	card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.24, 0.90, 0.72, 0.55), 20))
	center.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 14)
	pad.add_theme_constant_override("margin_bottom", 14)
	card.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	pad.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)

	var ttl := UIPalette.make_label("HỒ SƠ & ÂM THANH", 20, UIPalette.TEXT_PRIMARY, &"extrabold")
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)

	var x_btn := UIPalette.make_button("✕", &"glass", Vector2(38.0, 36.0), 15)
	x_btn.pressed.connect(func() -> void:
		_commit_name()
		_emit_click()
		close_modal()
	)
	head.add_child(x_btn)

	# Player Nickname Editor (Synced to Online Lobby, Chat, Emotes & Leaderboard!)
	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 4)
	v.add_child(name_box)
	name_box.add_child(UIPalette.make_label("Tên đấu thủ (Online & Xếp hạng)", 12, UIPalette.ACCENT_CYAN, &"extrabold"))
	_name_edit = LineEdit.new()
	_name_edit.custom_minimum_size = Vector2(0.0, 36.0)
	_name_edit.max_length = 18
	_name_edit.placeholder_text = "Nhập tên của bạn..."
	_name_edit.add_theme_font_override("font", UIPalette.FONT_BOLD)
	_name_edit.add_theme_font_size_override("font_size", 14)
	_name_edit.add_theme_color_override("font_color", UIPalette.TEXT_PRIMARY)
	var le_st := StyleBoxFlat.new()
	le_st.bg_color = Color(0.05, 0.09, 0.16, 0.90)
	le_st.set_corner_radius_all(10)
	le_st.set_border_width_all(1)
	le_st.border_color = Color(0.24, 0.90, 0.72, 0.45)
	le_st.content_margin_left = 10
	le_st.content_margin_right = 10
	_name_edit.add_theme_stylebox_override("normal", le_st)
	_name_edit.add_theme_stylebox_override("focus", le_st)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _commit_name())
	name_box.add_child(_name_edit)

	_account_btn = UIPalette.make_button("🔐 TÀI KHOẢN: KHÁCH (ĐĂNG NHẬP)", &"glass", Vector2(0.0, 36.0), 12)
	_account_btn.pressed.connect(func() -> void:
		_emit_click()
		if _auth_modal != null:
			_auth_modal.open_modal("login")
	)
	name_box.add_child(_account_btn)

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

	var v_row := _make_slider_row("🎙️ Bình luận & Trọng tài", func(val: float) -> void:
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

	_camera_btn = UIPalette.make_button("📷 GÓC NHÌN: CÂN BẰNG [V]", &"glass", Vector2(0.0, 38.0), 12)
	_camera_btn.pressed.connect(func() -> void:
		var us := _get_settings()
		if us != null:
			us.cycle_camera_preset()
			_emit_click()
		_sync_from_settings()
	)
	v.add_child(_camera_btn)

	if not PlatformProfile.is_mobile():
		_dash_mode_btn = UIPalette.make_button("💨 LƯỚT: NHẤN 2 LẦN (2x WASD)", &"glass", Vector2(0.0, 38.0), 12)
		_dash_mode_btn.pressed.connect(func() -> void:
			var us := _get_settings()
			if us != null:
				us.toggle_dash_mode()
				_emit_click()
			_sync_from_settings()
		)
		v.add_child(_dash_mode_btn)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	v.add_child(foot)

	_quality_btn = UIPalette.make_button("⚡ MƯỢT", &"glass", Vector2(0.0, 40.0), 12)
	_quality_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quality_btn.pressed.connect(func() -> void:
		var us := _get_settings()
		if us != null:
			us.graphics_quality = "high" if us.is_smooth_graphics() else "smooth"
			us.save_settings()
			_emit_click()
		_sync_from_settings()
	)
	foot.add_child(_quality_btn)

	_mute_btn = UIPalette.make_button("TẮT TIẾNG", &"glass", Vector2(0.0, 40.0), 12)
	_mute_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mute_btn.pressed.connect(func() -> void:
		var us := _get_settings()
		if us != null:
			us.sfx_enabled = not us.sfx_enabled
			us.save_settings()
			if us.sfx_enabled:
				_emit_click()
		_sync_from_settings()
	)
	foot.add_child(_mute_btn)

	var ok_btn := UIPalette.make_button("XONG", &"mint", Vector2(0.0, 40.0), 13)
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.pressed.connect(func() -> void:
		_commit_name()
		_emit_click()
		close_modal()
	)
	foot.add_child(ok_btn)

	_auth_modal = AuthModal.new()
	_auth_modal.closed.connect(_sync_from_settings)
	_auth_modal.auth_succeeded.connect(_sync_from_settings)
	add_child(_auth_modal)


func _commit_name() -> void:
	if _name_edit == null:
		return
	var ps := get_node_or_null("/root/ProfileStore")
	if ps != null and _name_edit.text.strip_edges() != "":
		ps.set_display_name(_name_edit.text)


func _make_slider_row(title_text: String, on_change: Callable) -> Dictionary:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)

	var top := HBoxContainer.new()
	box.add_child(top)

	var l := UIPalette.make_label(title_text, 13, UIPalette.TEXT_PRIMARY, &"bold")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(l)

	var vl := UIPalette.make_label("70%", 13, UIPalette.ACCENT_CYAN, &"extrabold")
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
	if _name_edit != null and ps != null:
		_name_edit.text = str(ps.data.get("display_name", "YunaPlayer"))
	if _account_btn != null and ps != null:
		if bool(ps.get("is_logged_in")):
			_account_btn.text = "✓ TÀI KHOẢN: @" + str(ps.get("username")) + " (QUẢN LÝ)"
			UIPalette.apply_toggle_style(_account_btn, true, UIPalette.ACCENT_MINT)
		else:
			_account_btn.text = "🔐 CHƯA ĐĂNG NHẬP — BẤM ĐỂ ĐĂNG NHẬP / ĐĂNG KÝ"
			UIPalette.apply_toggle_style(_account_btn, false, UIPalette.ACCENT_CYAN)
	var us := _get_settings()
	if _master_slider == null or us == null:
		return
	_master_slider.set_value_no_signal(us.master_volume)
	_master_val.text = "%d%%" % int(round(us.master_volume * 100.0))
	_sfx_slider.set_value_no_signal(us.sfx_volume)
	_sfx_val.text = "%d%%" % int(round(us.sfx_volume * 100.0))
	_crowd_slider.set_value_no_signal(us.crowd_volume)
	_crowd_val.text = "%d%%" % int(round(us.crowd_volume * 100.0))
	if _voice_slider != null:
		_voice_slider.set_value_no_signal(us.voice_volume)
		_voice_val.text = "%d%%" % int(round(us.voice_volume * 100.0)) if us.commentary_enabled else "TẮT"
	if _camera_btn != null:
		_camera_btn.text = "📷 GÓC NHÌN: %s [V]" % us.get_camera_preset_label()
	if _dash_mode_btn != null:
		_dash_mode_btn.text = "💨 CHẾ ĐỘ LƯỚT: %s" % us.get_dash_mode_label()
	if _quality_btn != null:
		_quality_btn.text = "⚡ ĐỒ HỌA: MƯỢT" if us.is_smooth_graphics() else "★ ĐỒ HỌA: CAO"
	_mute_btn.text = "TẮT TIẾNG" if us.sfx_enabled else "BẬT TIẾNG"
