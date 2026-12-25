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

# Minimal Mobile Touch Controls (shown ONLY when PlatformProfile.is_mobile())
var _mob_haptics_btn: Button
var _mob_scale_slider: HSlider
var _mob_scale_val: Label
var _mob_layout_slot_btns: Dictionary = {}
var _mob_customize_btn: Button
var _layout_editor: MobileLayoutEditor

# Audio tab controls
var _mute_btn: Button
var _blv_toggle_btn: Button
var _ump_toggle_btn: Button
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
var _fullscreen_btn: Button
var _perf_hud_btn: Button
var _shake_btn: Button
var _replay_btn: Button
var _card: PanelContainer
var _content_scroll: ScrollContainer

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
	if _card != null:
		var vp := get_viewport()
		var vps := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)
		if PlatformProfile.is_mobile():
			var ins := PlatformProfile.get_safe_insets(vp)
			var avail_w := vps.x - float(ins.get("left", 0.0)) - float(ins.get("right", 0.0)) - 28.0
			var avail_h := vps.y - float(ins.get("top", 0.0)) - float(ins.get("bottom", 0.0)) - 24.0
			_card.custom_minimum_size = Vector2(clampf(avail_w, 500.0, 720.0), clampf(avail_h, 380.0, 500.0))
		else:
			var avail_w := vps.x - 48.0
			var avail_h := vps.y - 48.0
			_card.custom_minimum_size = Vector2(clampf(avail_w, 580.0, 680.0), clampf(avail_h, 420.0, 548.0))
	if initial_tab != "" and _tab_panels.has(initial_tab):
		_select_tab(initial_tab)
	if _content_scroll != null:
		_content_scroll.scroll_vertical = 0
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

	var is_mob := PlatformProfile.is_mobile()
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(680.0, 448.0) if is_mob else Vector2(680.0, 548.0)
	_card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.24, 0.90, 0.72, 0.55), 22))
	center.add_child(_card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20 if is_mob else 22)
	pad.add_theme_constant_override("margin_right", 20 if is_mob else 22)
	pad.add_theme_constant_override("margin_top", 14 if is_mob else 18)
	pad.add_theme_constant_override("margin_bottom", 14 if is_mob else 18)
	_card.add_child(pad)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12 if is_mob else 14)
	pad.add_child(root_v)

	# --- Header ---
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	root_v.add_child(head)

	head.add_child(UIPalette.make_icon_rect(&"settings", 26.0))

	var ttl := UIPalette.make_label("CÀI ĐẶT", 21, UIPalette.TEXT_PRIMARY, &"extrabold")
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)

	var x_btn := UIPalette.make_button("✕", &"glass", Vector2(44.0, 42.0) if is_mob else Vector2(38.0, 36.0), 16 if is_mob else 15)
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
	sidebar.custom_minimum_size = Vector2(156.0 if is_mob else 162.0, 0.0)
	sidebar.add_theme_constant_override("separation", 8)
	body.add_child(sidebar)

	for cfg in [
		["gameplay", "🎮 Điều khiển" if is_mob else "🎮 Lối chơi"],
		["audio", "🔊 Âm thanh"],
		["graphics", "🖥️ Đồ họa"],
		["account", "👤 Tài khoản"],
	]:
		var tid: String = cfg[0]
		var tb := UIPalette.make_button(str(cfg[1]), &"glass", Vector2(0.0, 48.0 if is_mob else 44.0), 13)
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
	c_pad.add_theme_constant_override("margin_left", 16 if is_mob else 18)
	c_pad.add_theme_constant_override("margin_right", 16 if is_mob else 18)
	c_pad.add_theme_constant_override("margin_top", 14 if is_mob else 16)
	c_pad.add_theme_constant_override("margin_bottom", 14 if is_mob else 16)
	content_card.add_child(c_pad)

	_content_scroll = ScrollContainer.new()
	_content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	if is_mob:
		UIPalette.configure_touch_scroll(_content_scroll)
	c_pad.add_child(_content_scroll)

	var stack_box := VBoxContainer.new()
	stack_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_scroll.add_child(stack_box)
	var content_parent: Control = stack_box

	_build_gameplay_tab(content_parent)
	_build_audio_tab(content_parent)
	_build_graphics_tab(content_parent)
	_build_account_tab(content_parent)

	# --- Clean Footer ---
	var foot := HBoxContainer.new()
	root_v.add_child(foot)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)
	var ok_btn := UIPalette.make_button("XONG", &"mint", Vector2(138.0 if is_mob else 128.0, 44.0 if is_mob else 40.0), 14 if is_mob else 13)
	ok_btn.pressed.connect(func() -> void:
		_emit_click()
		close_modal()
	)
	foot.add_child(ok_btn)

	_auth_modal = AuthModal.new()
	_auth_modal.closed.connect(_sync_from_settings)
	_auth_modal.auth_succeeded.connect(_sync_from_settings)
	add_child(_auth_modal)

	if is_mob:
		_layout_editor = MobileLayoutEditor.new()
		_layout_editor.closed.connect(_sync_from_settings)
		_layout_editor.layout_saved.connect(func(_slot: int) -> void:
			_sync_from_settings()
		)
		add_child(_layout_editor)


func _make_tab_container(parent: Control, tab_id: String, heading: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	var is_mob := PlatformProfile.is_mobile()
	var v := _make_tab_container(parent, "gameplay", "ĐIỀU KHIỂN CẢM ỨNG & CAMERA" if is_mob else "LỐI CHƠI & ĐIỀU KHIỂN")

	var cam_box := VBoxContainer.new()
	cam_box.add_theme_constant_override("separation", 6)
	v.add_child(cam_box)
	cam_box.add_child(UIPalette.make_label("Góc nhìn camera" if is_mob else "Góc nhìn [V]", 13, UIPalette.TEXT_PRIMARY, &"bold"))
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 8)
	cam_box.add_child(cam_row)
	for c_cfg in [["balanced", "CÂN BẰNG"], ["dynamic", "GÓC ĐỘNG"], ["tactical", "TOÀN SÂN"]]:
		var cid: String = c_cfg[0]
		var cb := UIPalette.make_button(str(c_cfg[1]), &"glass", Vector2(0.0, 44.0 if is_mob else 40.0), 12)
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

	if is_mob:
		# Clean & minimal Mobile controls matching Desktop simplicity: Haptics toggle + Button Size slider only!
		var hap_row := HBoxContainer.new()
		hap_row.add_theme_constant_override("separation", 10)
		v.add_child(hap_row)
		var h_lbl := UIPalette.make_label("Rung phản hồi", 13, UIPalette.TEXT_PRIMARY, &"bold")
		h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hap_row.add_child(h_lbl)
		_mob_haptics_btn = UIPalette.make_button("📳 ĐANG BẬT", &"glass", Vector2(146.0, 40.0), 12)
		_mob_haptics_btn.pressed.connect(func() -> void:
			var us := _get_settings()
			if us != null:
				us.haptics_enabled = not us.haptics_enabled
				us.save_settings()
				if us.haptics_enabled and DisplayServer.get_name() != "headless":
					Input.vibrate_handheld(22)
			_emit_click()
			_sync_from_settings()
		)
		hap_row.add_child(_mob_haptics_btn)

		var sc_row := _make_slider_row("Kích thước nút cảm ứng", func(val: float) -> void:
			var us := _get_settings()
			if us != null:
				us.mobile_btn_scale = clampf(val, 0.80, 1.25)
				us.save_settings_debounced()
			_sync_from_settings()
		, 0.80, 1.25, 0.05)
		v.add_child(sc_row["root"])
		_mob_scale_slider = sc_row["slider"]
		_mob_scale_val = sc_row["label"]

		# PUBG Mobile-style Custom Button Layout (Free Drag & Per-Button Size + 3 Save Slots!)
		var lay_box := VBoxContainer.new()
		lay_box.add_theme_constant_override("separation", 6)
		v.add_child(lay_box)
		lay_box.add_child(UIPalette.make_label("Tùy chỉnh vị trí & cỡ từng nút (lưu được 3 ô)", 13, UIPalette.TEXT_PRIMARY, &"bold"))

		_mob_customize_btn = UIPalette.make_button("🎛 MỞ TRÌNH KÉO THẢ & CHỈNH CỠ TỪNG NÚT", &"gold", Vector2(0.0, 44.0), 13)
		_mob_customize_btn.pressed.connect(func() -> void:
			_emit_click()
			if _layout_editor != null:
				_layout_editor.open_editor()
		)
		lay_box.add_child(_mob_customize_btn)

		var slot_row := HBoxContainer.new()
		slot_row.add_theme_constant_override("separation", 8)
		lay_box.add_child(slot_row)
		for s: int in range(1, 4):
			var sb := UIPalette.make_button("Ô LƯU %d" % s, &"glass", Vector2(0.0, 38.0), 12)
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sb.pressed.connect(func() -> void:
				var us := _get_settings()
				if us != null and us.has_method("set_mobile_layout_slot"):
					us.call("set_mobile_layout_slot", s)
				_emit_click()
				_sync_from_settings()
			)
			slot_row.add_child(sb)
			_mob_layout_slot_btns[s] = sb
	else:
		var dash_box := VBoxContainer.new()
		dash_box.add_theme_constant_override("separation", 6)
		v.add_child(dash_box)
		dash_box.add_child(UIPalette.make_label("Phím Lướt nhanh", 13, UIPalette.TEXT_PRIMARY, &"bold"))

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
			us.save_settings_debounced()
		_sync_from_settings()
	)
	v.add_child(m_row["root"])
	_master_slider = m_row["slider"]
	_master_val = m_row["label"]

	var s_row := _make_slider_row("Tiếng vợt & hiệu ứng", func(val: float) -> void:
		var us := _get_settings()
		if us != null:
			us.sfx_volume = val
			us.save_settings_debounced()
		_sync_from_settings()
	)
	v.add_child(s_row["root"])
	_sfx_slider = s_row["slider"]
	_sfx_val = s_row["label"]

	var c_row := _make_slider_row("Tiếng khán giả", func(val: float) -> void:
		var us := _get_settings()
		if us != null:
			us.crowd_volume = val
			us.save_settings_debounced()
		_sync_from_settings()
	)
	v.add_child(c_row["root"])
	_crowd_slider = c_row["slider"]
	_crowd_val = c_row["label"]

	var v_row := _make_slider_row("Âm lượng giọng nói (BLV & Trọng tài)", func(val: float) -> void:
		var us := _get_settings()
		if us != null:
			us.voice_volume = val
			us.save_settings_debounced()
		_sync_from_settings()
	)
	v.add_child(v_row["root"])
	_voice_slider = v_row["slider"]
	_voice_val = v_row["label"]

	var voice_toggles := HBoxContainer.new()
	voice_toggles.add_theme_constant_override("separation", 8)
	v.add_child(voice_toggles)
	_blv_toggle_btn = UIPalette.make_button("🎙 BLV: BẬT", &"glass", Vector2(0.0, 36.0), 12)
	_blv_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_blv_toggle_btn.pressed.connect(func() -> void:
		var us := _get_settings()
		if us != null:
			us.commentary_enabled = not us.commentary_enabled
			us.save_settings()
		_emit_click()
		_sync_from_settings()
	)
	voice_toggles.add_child(_blv_toggle_btn)

	_ump_toggle_btn = UIPalette.make_button("👨‍⚖️ TRỌNG TÀI: BẬT", &"glass", Vector2(0.0, 36.0), 12)
	_ump_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ump_toggle_btn.pressed.connect(func() -> void:
		var us := _get_settings()
		if us != null:
			us.umpire_voice_enabled = not us.umpire_voice_enabled
			us.save_settings()
		_emit_click()
		_sync_from_settings()
	)
	voice_toggles.add_child(_ump_toggle_btn)


func _build_graphics_tab(parent: Control) -> void:
	var v := _make_tab_container(parent, "graphics", "ĐỒ HỌA & HIỆU NĂNG")

	v.add_child(UIPalette.make_label("Mức chất lượng hình ảnh", 13, UIPalette.TEXT_PRIMARY, &"bold"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)

	_gfx_high_btn = UIPalette.make_button("★ CAO", &"glass", Vector2(0.0, 44.0), 14)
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

	_gfx_smooth_btn = UIPalette.make_button("⚡ MƯỢT", &"glass", Vector2(0.0, 44.0), 14)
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

	if PlatformProfile.is_pc() and not PlatformProfile.is_web():
		var fs_row := HBoxContainer.new()
		fs_row.add_theme_constant_override("separation", 10)
		v.add_child(fs_row)
		var fs_lbl := UIPalette.make_label("Chế độ màn hình [F11]", 13, UIPalette.TEXT_PRIMARY, &"bold")
		fs_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fs_row.add_child(fs_lbl)
		_fullscreen_btn = UIPalette.make_button("⛶ CỬA SỔ", &"glass", Vector2(156.0, 36.0), 12)
		_fullscreen_btn.pressed.connect(func() -> void:
			if DisplayServer.get_name() != "headless":
				var cur := DisplayServer.window_get_mode()
				if cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				else:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			_emit_click()
			_sync_from_settings()
		)
		fs_row.add_child(_fullscreen_btn)

	var pref_grid := GridContainer.new()
	pref_grid.columns = 1
	pref_grid.add_theme_constant_override("v_separation", 8)
	v.add_child(pref_grid)

	_perf_hud_btn = _add_toggle_row(pref_grid, "Hiện chỉ số FPS / Ping", func() -> void:
		var us := _get_settings()
		if us != null:
			us.show_perf_hud = not us.show_perf_hud
			us.save_settings()
		_emit_click()
		_sync_from_settings()
	)
	_shake_btn = _add_toggle_row(pref_grid, "Rung màn hình khi đập cầu", func() -> void:
		var us := _get_settings()
		if us != null:
			us.screen_shake_enabled = not us.screen_shake_enabled
			us.save_settings()
		_emit_click()
		_sync_from_settings()
	)
	_replay_btn = _add_toggle_row(pref_grid, "Tự động phát lại pha đẹp", func() -> void:
		var us := _get_settings()
		if us != null:
			us.auto_replay_enabled = not us.auto_replay_enabled
			us.save_settings()
		_emit_click()
		_sync_from_settings()
	)


func _add_toggle_row(parent: Control, label_text: String, on_press: Callable) -> Button:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	parent.add_child(r)
	var lbl := UIPalette.make_label(label_text, 13, UIPalette.TEXT_PRIMARY, &"bold")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(lbl)
	var btn := UIPalette.make_button("ĐANG BẬT", &"glass", Vector2(138.0, 36.0), 12)
	btn.pressed.connect(on_press)
	r.add_child(btn)
	return btn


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
	if _content_scroll != null:
		_content_scroll.scroll_vertical = 0


func _make_slider_row(title_text: String, on_change: Callable, min_v: float = 0.0, max_v: float = 1.0, step_v: float = 0.05) -> Dictionary:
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
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.custom_minimum_size = Vector2(0.0, 34.0 if PlatformProfile.is_mobile() else 20.0)
	UIPalette.apply_touch_slider_style(sl)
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
	if _mob_haptics_btn != null:
		_mob_haptics_btn.text = "📳 ĐANG BẬT" if us.haptics_enabled else "ĐANG TẮT"
		UIPalette.apply_toggle_style(_mob_haptics_btn, us.haptics_enabled, UIPalette.ACCENT_MINT if us.haptics_enabled else UIPalette.ACCENT_CORAL)
	if _mob_scale_slider != null:
		_mob_scale_slider.set_value_no_signal(us.mobile_btn_scale)
		_mob_scale_val.text = "%d%%" % int(round(us.mobile_btn_scale * 100.0))
	if not _mob_layout_slot_btns.is_empty():
		var cur_slot := int(us.get("mobile_layout_slot")) if us.get("mobile_layout_slot") != null else 1
		for s: int in _mob_layout_slot_btns.keys():
			UIPalette.apply_toggle_style(_mob_layout_slot_btns[s] as Button, s == cur_slot, UIPalette.ACCENT_CYAN)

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
		_voice_val.text = "%d%%" % int(round(us.voice_volume * 100.0))
	if _blv_toggle_btn != null:
		_blv_toggle_btn.text = "🎙 BLV: BẬT" if us.commentary_enabled else "🎙 BLV: TẮT"
		UIPalette.apply_toggle_style(_blv_toggle_btn, us.commentary_enabled, UIPalette.ACCENT_MINT if us.commentary_enabled else UIPalette.ACCENT_CORAL)
	if _ump_toggle_btn != null:
		_ump_toggle_btn.text = "👨‍⚖️ TRỌNG TÀI: BẬT" if us.umpire_voice_enabled else "👨‍⚖️ TRỌNG TÀI: TẮT"
		UIPalette.apply_toggle_style(_ump_toggle_btn, us.umpire_voice_enabled, UIPalette.ACCENT_MINT if us.umpire_voice_enabled else UIPalette.ACCENT_CORAL)

	# Graphics tab
	var is_smooth: bool = us.is_smooth_graphics()
	if _gfx_high_btn != null:
		UIPalette.apply_toggle_style(_gfx_high_btn, not is_smooth, UIPalette.ACCENT_GOLD)
	if _gfx_smooth_btn != null:
		UIPalette.apply_toggle_style(_gfx_smooth_btn, is_smooth, UIPalette.ACCENT_MINT)
	if _fullscreen_btn != null and DisplayServer.get_name() != "headless":
		var wm := DisplayServer.window_get_mode()
		var is_fs := wm == DisplayServer.WINDOW_MODE_FULLSCREEN or wm == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		_fullscreen_btn.text = "⛶ TOÀN MÀN HÌNH" if is_fs else "🗖 CỬA SỔ"
		UIPalette.apply_toggle_style(_fullscreen_btn, is_fs, UIPalette.ACCENT_CYAN)
	if _perf_hud_btn != null:
		_perf_hud_btn.text = "ĐANG BẬT" if us.show_perf_hud else "ĐANG TẮT"
		UIPalette.apply_toggle_style(_perf_hud_btn, us.show_perf_hud, UIPalette.ACCENT_MINT if us.show_perf_hud else UIPalette.ACCENT_CORAL)
	if _shake_btn != null:
		_shake_btn.text = "ĐANG BẬT" if us.screen_shake_enabled else "ĐANG TẮT"
		UIPalette.apply_toggle_style(_shake_btn, us.screen_shake_enabled, UIPalette.ACCENT_MINT if us.screen_shake_enabled else UIPalette.ACCENT_CORAL)
	if _replay_btn != null:
		_replay_btn.text = "ĐANG BẬT" if us.auto_replay_enabled else "ĐANG TẮT"
		UIPalette.apply_toggle_style(_replay_btn, us.auto_replay_enabled, UIPalette.ACCENT_MINT if us.auto_replay_enabled else UIPalette.ACCENT_CORAL)
