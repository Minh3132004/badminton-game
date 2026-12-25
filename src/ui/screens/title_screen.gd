class_name TitleScreen
extends Control

# Clean, lively sports-arcade Title Lobby:
# - Slim top bar (Player Lv + Coins pill, Sound toggle)
# - Crisp left play card (1v1, 2v2, TẬP LUYỆN, TỦ ĐỒ)
# - Compact lobby dock (XẾP HẠNG live DB modal + GIẢI ĐẤU / ĐẤU ONLINE coming-soon previews)
# - Full sunlit 3D Chibi athlete + cheering stadium showcase on the right!

var _backdrop: MenuBackdrop3D
var _sub_vp: SubViewport
var _root_margin: MarginContainer
var _snow_overlay: FestiveSnowOverlay
var _avatar_tex: TextureRect
var _rank_icon: TextureRect
var _player_lbl: Label
var _coins_lbl: Label
var _auth_btn: Button
var _auth_modal: AuthModal
var _pending_open_online: bool = false
var _arena_pill_btn: Button
var _season_tag: Label
var _hero_portrait: TextureRect
var _hero_name_lbl: Label
var _hero_skill_icon: TextureRect
var _hero_skill_lbl: Label
var _diff_buttons: Dictionary = {}
var _pts_buttons: Dictionary = {}
var _settings_btn: Button
var _settings_modal: SettingsModal
var _guide_modal: GuideModal
var _quit_btn: Button
var _quit_overlay: Control
var _notice_panel: PanelContainer
var _notice_lbl: Label
var _notice_timer: float = 0.0
var _chime_played: bool = false
var _chibi_logo_tex: TextureRect
var _title_mascot_tex: TextureRect
var _title_card: PanelContainer
var _bob_time: float = 0.0

var _lb_overlay: Control
var _lb_rows_box: VBoxContainer
var _lb_tab_1v1: Button
var _lb_tab_2v2: Button
var _lb_tab_ranks: Button
var _lb_tab_ach: Button
var _lb_tab_history: Button
var _lb_mode: String = "1v1"
var _tex_cache: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_layout()
	_refresh_header()
	ProfileStore.profile_updated.connect(_on_data_updated)
	ProfileStore.auth_state_changed.connect(_on_auth_state_changed)
	ProfileStore.account_banned_notice.connect(_on_account_banned)
	CatalogDB.catalog_synced.connect(_on_data_updated)
	UserSettings.settings_changed.connect(_on_settings_changed)
	if PlatformProfile.is_mobile():
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(_apply_mobile_safe_area):
			vp.size_changed.connect(_apply_mobile_safe_area)
		_apply_mobile_safe_area()
	# On Web, detect shareable ?room=XXXXXX invite link and route smoothly to Online Lobby!
	if PlatformProfile.is_web():
		call_deferred("_check_web_room_invite")


func _check_web_room_invite() -> void:
	if not PlatformProfile.is_web():
		return
	var code := str(JavaScriptBridge.eval("window.__bpGetRoomQuery ? window.__bpGetRoomQuery() : ''")).strip_edges().to_upper()
	if code == "":
		return
	if ProfileStore.is_logged_in:
		GameBus.request_open_online_lobby.emit()
	else:
		_pending_open_online = true
		_show_notice("🔗 Mời vào phòng [%s] — Đăng nhập để vào ngay!" % code)
		if _auth_modal != null:
			_auth_modal.open_modal("login")


func _on_auth_state_changed(_in: bool, _u: String) -> void:
	_refresh_header()


func _on_account_banned(reason: String) -> void:
	_show_notice("🚫 " + reason)


func _exit_tree() -> void:
	if ProfileStore.profile_updated.is_connected(_on_data_updated):
		ProfileStore.profile_updated.disconnect(_on_data_updated)
	if ProfileStore.auth_state_changed.is_connected(_on_auth_state_changed):
		ProfileStore.auth_state_changed.disconnect(_on_auth_state_changed)
	if ProfileStore.account_banned_notice.is_connected(_on_account_banned):
		ProfileStore.account_banned_notice.disconnect(_on_account_banned)
	if CatalogDB.catalog_synced.is_connected(_on_data_updated):
		CatalogDB.catalog_synced.disconnect(_on_data_updated)
	if UserSettings.settings_changed.is_connected(_on_settings_changed):
		UserSettings.settings_changed.disconnect(_on_settings_changed)
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_apply_mobile_safe_area):
		vp.size_changed.disconnect(_apply_mobile_safe_area)


func _on_settings_changed() -> void:
	if _sub_vp != null:
		_sub_vp.msaa_3d = Viewport.MSAA_DISABLED if UserSettings.is_smooth_graphics() else Viewport.MSAA_2X
		_sub_vp.scaling_3d_scale = UserSettings.get_mobile_3d_scale()


func _apply_mobile_safe_area() -> void:
	if not PlatformProfile.is_mobile() or _root_margin == null:
		return
	var ins := PlatformProfile.get_safe_insets(get_viewport())
	_root_margin.add_theme_constant_override("margin_left", int(20.0 + float(ins.get("left", 0.0))))
	_root_margin.add_theme_constant_override("margin_right", int(20.0 + float(ins.get("right", 0.0))))
	_root_margin.add_theme_constant_override("margin_top", int(14.0 + float(ins.get("top", 0.0))))
	_root_margin.add_theme_constant_override("margin_bottom", int(14.0 + float(ins.get("bottom", 0.0))))


func _process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_bob_time += delta
	if _chibi_logo_tex != null:
		_chibi_logo_tex.pivot_offset = _chibi_logo_tex.size * 0.5
		var l_sc := 1.0 + sin(_bob_time * 2.6) * 0.018
		_chibi_logo_tex.scale = Vector2(l_sc, l_sc)
	if _title_mascot_tex != null and _title_card != null:
		_title_mascot_tex.size = Vector2(96.0, 96.0)
		_title_mascot_tex.pivot_offset = Vector2(48.0, 48.0)
		_title_mascot_tex.rotation = sin(_bob_time * 3.2) * 0.10
		var c_pos := _title_card.global_position
		var c_sz := _title_card.size
		_title_mascot_tex.position = Vector2(c_pos.x + c_sz.x - 56.0, c_pos.y - 36.0 + sin(_bob_time * 4.2) * 4.5)
	if _notice_timer > 0.0:
		_notice_timer = maxf(0.0, _notice_timer - delta)
		if _notice_timer <= 0.0 and _notice_panel != null:
			_notice_panel.visible = false
	# Save battery & thermals on Mobile by pausing 3D backdrop ONLY when a full modal covers the screen!
	if PlatformProfile.is_mobile() and _sub_vp != null and (_backdrop == null or _backdrop.visible):
		var modal_open := (
			(_settings_modal != null and _settings_modal.visible)
			or (_guide_modal != null and _guide_modal.visible)
			or (_auth_modal != null and _auth_modal.visible)
			or (_lb_overlay != null and _lb_overlay.visible)
			or (_quit_overlay != null and _quit_overlay.visible)
		)
		var want_mode := SubViewport.UPDATE_DISABLED if modal_open else SubViewport.UPDATE_ALWAYS
		if _sub_vp.render_target_update_mode != want_mode:
			_sub_vp.render_target_update_mode = want_mode


func _build_layout() -> void:
	var is_mob := PlatformProfile.is_mobile()
	var shared: Dictionary = {}
	var par := get_parent()
	if par != null and par.has_method("acquire_shared_backdrop"):
		shared = par.call("acquire_shared_backdrop", &"title")
	if not shared.is_empty():
		_backdrop = shared["backdrop"] as MenuBackdrop3D
		_sub_vp = shared["sub_vp"] as SubViewport
	else:
		var svc := SubViewportContainer.new()
		svc.set_anchors_preset(Control.PRESET_FULL_RECT)
		svc.stretch = true
		add_child(svc)

		var sv := SubViewport.new()
		sv.own_world_3d = true
		sv.handle_input_locally = false
		sv.msaa_3d = Viewport.MSAA_DISABLED if UserSettings.is_smooth_graphics() else Viewport.MSAA_2X
		sv.scaling_3d_scale = UserSettings.get_mobile_3d_scale()
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		svc.add_child(sv)
		_sub_vp = sv

		_backdrop = MenuBackdrop3D.new()
		_backdrop.set_framing(&"title")
		sv.add_child(_backdrop)

	_snow_overlay = FestiveSnowOverlay.new()
	add_child(_snow_overlay)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.add_theme_constant_override("margin_left", 20 if is_mob else 32)
	_root_margin.add_theme_constant_override("margin_right", 20 if is_mob else 32)
	_root_margin.add_theme_constant_override("margin_top", 14 if is_mob else 22)
	_root_margin.add_theme_constant_override("margin_bottom", 14 if is_mob else 22)
	add_child(_root_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8 if is_mob else 10)
	_root_margin.add_child(root_v)

	# Clean Top Header Bar (Profile Pill left · Arena Switcher + Settings right — zero version badge clutter!)
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	root_v.add_child(top_bar)

	var profile_pill := PanelContainer.new()
	profile_pill.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_CREAM, UIPalette.INK_OUTLINE, 22, 4))
	top_bar.add_child(profile_pill)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 10)
	var p_pad := MarginContainer.new()
	p_pad.add_theme_constant_override("margin_left", 10)
	p_pad.add_theme_constant_override("margin_right", 16)
	p_pad.add_theme_constant_override("margin_top", 5)
	p_pad.add_theme_constant_override("margin_bottom", 5)
	profile_pill.add_child(p_pad)
	p_pad.add_child(p_row)

	var av_frame := UIPalette.make_sticker_avatar(null, 30.0, UIPalette.ACCENT_PINK, 10)
	_avatar_tex = av_frame.get_node("AvatarTex") as TextureRect
	p_row.add_child(av_frame)

	_rank_icon = TextureRect.new()
	_rank_icon.custom_minimum_size = Vector2(26.0, 26.0)
	_rank_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rank_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_rank_icon.visible = false
	p_row.add_child(_rank_icon)

	_player_lbl = UIPalette.make_label("Khách", 14, UIPalette.TEXT_PRIMARY, &"extrabold")
	_coins_lbl = UIPalette.make_label("200 XU", 14, UIPalette.ACCENT_GOLD, &"extrabold")
	p_row.add_child(_player_lbl)
	var p_div := ColorRect.new()
	p_div.custom_minimum_size = Vector2(2.0, 18.0)
	p_div.color = Color(0.82, 0.78, 0.88, 0.90)
	p_row.add_child(p_div)
	var coin_pill := PanelContainer.new()
	coin_pill.add_theme_stylebox_override("panel", UIPalette.make_soft_subcard(UIPalette.BG_SOFT_LEMON, UIPalette.ACCENT_AMBER, 12))
	var cp_m := MarginContainer.new()
	cp_m.add_theme_constant_override("margin_left", 7)
	cp_m.add_theme_constant_override("margin_right", 9)
	cp_m.add_theme_constant_override("margin_top", 1)
	cp_m.add_theme_constant_override("margin_bottom", 1)
	coin_pill.add_child(cp_m)
	var coin_row := HBoxContainer.new()
	coin_row.add_theme_constant_override("separation", 5)
	coin_row.alignment = BoxContainer.ALIGNMENT_CENTER
	coin_row.add_child(UIPalette.make_icon_rect(&"coin", 22.0))
	coin_row.add_child(_coins_lbl)
	cp_m.add_child(coin_row)
	p_row.add_child(coin_pill)

	_auth_btn = UIPalette.make_button("🔐 ĐĂNG NHẬP", &"mint", Vector2(126.0, 44.0) if is_mob else Vector2(138.0, 38.0), 12)
	_auth_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if _auth_modal != null:
			_auth_modal.open_modal("login")
	)
	top_bar.add_child(_auth_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	# Sleek Live Stage Switcher Pill (1 click to cycle all 6 arenas!)
	_arena_pill_btn = UIPalette.make_button("BWF MAPLE ARENA ↻", &"glass", Vector2(176.0, 44.0) if is_mob else Vector2(214.0, 38.0), 11 if is_mob else 12)
	UIPalette.set_button_icon(_arena_pill_btn, &"stadium", 24)
	_arena_pill_btn.pressed.connect(_cycle_arena)
	top_bar.add_child(_arena_pill_btn)

	var guide_btn := UIPalette.make_button("?", &"glass", Vector2(44.0, 44.0) if is_mob else Vector2(40.0, 38.0), 15)
	guide_btn.tooltip_text = "Sổ tay kỹ thuật & Điều khiển"
	guide_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if _guide_modal != null:
			_guide_modal.open_modal("controls")
	)
	top_bar.add_child(guide_btn)

	_settings_btn = UIPalette.make_button("CÀI ĐẶT", &"glass", Vector2(116.0, 44.0) if is_mob else Vector2(124.0, 38.0), 12)
	UIPalette.set_button_icon(_settings_btn, &"settings", 22)
	_settings_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if _settings_modal != null:
			_settings_modal.open_modal()
	)
	top_bar.add_child(_settings_btn)

	if not PlatformProfile.is_web():
		_quit_btn = UIPalette.make_button("✕ THOÁT", &"festive", Vector2(96.0, 44.0) if is_mob else Vector2(104.0, 38.0), 12)
		_quit_btn.tooltip_text = "Thoát game" if is_mob else "Thoát game [ESC]"
		_quit_btn.pressed.connect(_open_quit_confirm)
		top_bar.add_child(_quit_btn)

	# --- 2. Main Lobby Content (Refined Left Play Card + 100% Unobstructed 3D Athlete Showcase Right!) ---
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(body)

	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(420.0 if is_mob else 392.0, 0.0)
	left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	left_col.add_theme_constant_override("separation", 10)
	body.add_child(left_col)

	var card_host: Control = left_col
	if is_mob:
		var card_scroll := ScrollContainer.new()
		card_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIPalette.configure_touch_scroll(card_scroll)
		left_col.add_child(card_scroll)
		var card_inner := VBoxContainer.new()
		card_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card_inner.alignment = BoxContainer.ALIGNMENT_CENTER
		card_scroll.add_child(card_inner)
		card_host = card_inner

	var card := PanelContainer.new()
	_title_card = card
	card.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_CREAM, UIPalette.INK_OUTLINE, 28, 6))
	UIPalette.make_scroll_card_pass(card)
	card_host.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 14)
	card.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	pad.add_child(vbox)

	# Adorable Sunny Chibi Eyebrow Pill + Nano Banana Game Logo Lockup!
	var tag_wrap := CenterContainer.new()
	vbox.add_child(tag_wrap)
	var tag_pill := PanelContainer.new()
	tag_pill.add_theme_stylebox_override("panel", UIPalette.make_soft_subcard(UIPalette.BG_SOFT_SKY, UIPalette.ACCENT_BLUE, 999))
	var tp_pad := MarginContainer.new()
	tp_pad.add_theme_constant_override("margin_left", 14)
	tp_pad.add_theme_constant_override("margin_right", 14)
	tp_pad.add_theme_constant_override("margin_top", 1)
	tp_pad.add_theme_constant_override("margin_bottom", 1)
	tag_pill.add_child(tp_pad)
	_season_tag = UIPalette.make_label("★ CHIBI BADMINTON ARENA ★", 11, UIPalette.ACCENT_BLUE, &"extrabold")
	_season_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tp_pad.add_child(_season_tag)
	tag_wrap.add_child(tag_pill)

	var logo_tex := UIPalette.get_ui_icon(&"chibi_logo")
	if logo_tex != null:
		var logo_wrap := CenterContainer.new()
		vbox.add_child(logo_wrap)
		_chibi_logo_tex = TextureRect.new()
		_chibi_logo_tex.custom_minimum_size = Vector2(240.0, 128.0) if is_mob else Vector2(264.0, 138.0)
		_chibi_logo_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_chibi_logo_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_chibi_logo_tex.texture = logo_tex
		_chibi_logo_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo_wrap.add_child(_chibi_logo_tex)
	else:
		var title := UIPalette.make_outlined_label("BADMINTON PRO", 36, Color(0.28, 0.68, 1.0), UIPalette.INK_OUTLINE, 7)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(title)

	# Peeking Cheerful Waving Shuttlecock Mascot Sticker added to root Control (never stretched by PanelContainer!)
	if not is_mob:
		var m_tex := UIPalette.get_mascot_tex(&"wave")
		if m_tex != null:
			_title_mascot_tex = TextureRect.new()
			_title_mascot_tex.texture = m_tex
			_title_mascot_tex.custom_minimum_size = Vector2(78.0, 78.0)
			_title_mascot_tex.size = Vector2(78.0, 78.0)
			_title_mascot_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_title_mascot_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_title_mascot_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_title_mascot_tex.position = Vector2(364.0, 72.0)
			add_child(_title_mascot_tex)

	# Cute Pastel Peach Hero Selector (Sticker Portrait + Name + Readable Skill Badge!)
	var hero_bar := PanelContainer.new()
	hero_bar.add_theme_stylebox_override("panel", UIPalette.make_soft_subcard(UIPalette.BG_SOFT_PEACH, UIPalette.ACCENT_PINK, 18))
	vbox.add_child(hero_bar)
	var hb_pad := MarginContainer.new()
	hb_pad.add_theme_constant_override("margin_left", 8)
	hb_pad.add_theme_constant_override("margin_right", 8)
	hb_pad.add_theme_constant_override("margin_top", 6)
	hb_pad.add_theme_constant_override("margin_bottom", 6)
	hero_bar.add_child(hb_pad)
	var hb_row := HBoxContainer.new()
	hb_row.add_theme_constant_override("separation", 10)
	hb_pad.add_child(hb_row)

	var prev_h := UIPalette.make_button("◀", &"glass", Vector2(42.0, 44.0) if is_mob else Vector2(36.0, 40.0), 15 if is_mob else 13)
	prev_h.pressed.connect(func() -> void: _cycle_hero(-1))
	hb_row.add_child(prev_h)

	var hp_frame := UIPalette.make_sticker_avatar(null, 44.0, UIPalette.ACCENT_PINK, 12)
	_hero_portrait = hp_frame.get_node("AvatarTex") as TextureRect
	hb_row.add_child(hp_frame)

	var h_info := VBoxContainer.new()
	h_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_info.alignment = BoxContainer.ALIGNMENT_CENTER
	h_info.add_theme_constant_override("separation", 1)
	hb_row.add_child(h_info)
	_hero_name_lbl = UIPalette.make_label("Sunny Yuna", 16, UIPalette.TEXT_PRIMARY, &"extrabold")
	var h_sk_row := HBoxContainer.new()
	h_sk_row.add_theme_constant_override("separation", 5)
	_hero_skill_icon = TextureRect.new()
	_hero_skill_icon.custom_minimum_size = Vector2(18.0, 18.0)
	_hero_skill_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero_skill_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hero_skill_icon.visible = false
	_hero_skill_lbl = UIPalette.make_label("SOLAR METEOR", 12, UIPalette.ACCENT_GOLD, &"extrabold")
	h_sk_row.add_child(_hero_skill_icon)
	h_sk_row.add_child(_hero_skill_lbl)
	h_info.add_child(_hero_name_lbl)
	h_info.add_child(h_sk_row)

	var next_h := UIPalette.make_button("▶", &"glass", Vector2(42.0, 44.0) if is_mob else Vector2(36.0, 40.0), 15 if is_mob else 13)
	next_h.pressed.connect(func() -> void: _cycle_hero(1))
	hb_row.add_child(next_h)

	# Crisp Active-Highlight Match Config Pills (AI Difficulty & Match Points)
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	vbox.add_child(diff_row)
	for d_cfg in [["easy", "MÁY DỄ"], ["normal", "MÁY TRUNG BÌNH"], ["pro", "MÁY CAO THỦ"]]:
		var did: String = d_cfg[0]
		var db := UIPalette.make_button(str(d_cfg[1]), &"glass", Vector2(0.0, 40.0 if is_mob else 32.0), 12 if is_mob else 11)
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.pressed.connect(func() -> void:
			GameBus.ui_clicked.emit()
			UserSettings.ai_difficulty = did
			UserSettings.save_settings()
			_refresh_header()
		)
		diff_row.add_child(db)
		_diff_buttons[did] = db

	var pts_row := HBoxContainer.new()
	pts_row.add_theme_constant_override("separation", 6)
	vbox.add_child(pts_row)
	for p_cfg in [[7, "7 ĐIỂM"], [11, "11 ĐIỂM"], [21, "21 ĐIỂM"]]:
		var pval: int = int(p_cfg[0])
		var pb := UIPalette.make_button(str(p_cfg[1]), &"glass", Vector2(0.0, 38.0 if is_mob else 30.0), 12 if is_mob else 11)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(func() -> void:
			GameBus.ui_clicked.emit()
			UserSettings.match_points = pval
			UserSettings.save_settings()
			_refresh_header()
		)
		pts_row.add_child(pb)
		_pts_buttons[pval] = pb

	# Clear Visual Hierarchy: Primary Play CTAs with bespoke 1v1 / 2v2 emblems!
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	vbox.add_child(mode_row)

	var btn_1v1 := UIPalette.make_button("1v1 ĐƠN", &"primary", Vector2(140.0, 52.0), 18)
	UIPalette.set_button_icon(btn_1v1, &"mode_1v1", 34)
	btn_1v1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_1v1.pressed.connect(func() -> void: _launch_mode(&"1v1"))
	mode_row.add_child(btn_1v1)

	var btn_2v2 := UIPalette.make_button("2v2 ĐÔI", &"mint", Vector2(140.0, 52.0), 18)
	UIPalette.set_button_icon(btn_2v2, &"mode_2v2", 34)
	btn_2v2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_2v2.pressed.connect(func() -> void: _launch_mode(&"2v2"))
	mode_row.add_child(btn_2v2)

	# Illustrated Interactive Asset Cards: Click the Practice Target or Sports Locker Cabinet directly!
	var mid_row := HBoxContainer.new()
	mid_row.add_theme_constant_override("separation", 10)
	vbox.add_child(mid_row)

	var practice_btn := _make_asset_card(&"practice", "TẬP LUYỆN", UIPalette.ACCENT_CORAL, 54.0, 74.0)
	practice_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		GameBus.request_start_practice.emit()
	)
	mid_row.add_child(practice_btn)

	var locker_btn := _make_asset_card(&"locker", "TỦ ĐỒ", UIPalette.ACCENT_CYAN, 54.0, 74.0)
	locker_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		GameBus.request_open_locker.emit()
	)
	mid_row.add_child(locker_btn)

	# Soft pastel divider line
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0.0, 2.0)
	sep.color = Color(0.88, 0.84, 0.94, 0.90)
	vbox.add_child(sep)

	# --- 3. Compact Illustrated Feature Dock ---
	var dock := HBoxContainer.new()
	dock.add_theme_constant_override("separation", 8)
	vbox.add_child(dock)

	var lb_btn := _make_dock_tile(&"leaderboard", "XẾP HẠNG", UIPalette.ACCENT_MINT, false)
	lb_btn.pressed.connect(_open_leaderboard)
	dock.add_child(lb_btn)

	var cup_btn := _make_dock_tile(&"tournament", "GIẢI ĐẤU", UIPalette.ACCENT_GOLD, false)
	cup_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		GameBus.request_open_tournament.emit()
	)
	dock.add_child(cup_btn)

	var pvp_btn := _make_dock_tile(&"online_pvp", "ONLINE", UIPalette.ACCENT_CYAN, false)
	pvp_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if not ProfileStore.is_logged_in:
			_pending_open_online = true
			if _auth_modal != null:
				_auth_modal.open_modal("login")
			return
		GameBus.request_open_online_lobby.emit()
	)
	dock.add_child(pvp_btn)

	# Sunny cream toast pill beneath card
	_notice_panel = PanelContainer.new()
	_notice_panel.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_SOFT_LEMON, UIPalette.INK_OUTLINE, 18, 4))
	_notice_panel.visible = false
	left_col.add_child(_notice_panel)

	var n_pad := MarginContainer.new()
	n_pad.add_theme_constant_override("margin_left", 16)
	n_pad.add_theme_constant_override("margin_right", 16)
	n_pad.add_theme_constant_override("margin_top", 8)
	n_pad.add_theme_constant_override("margin_bottom", 8)
	_notice_panel.add_child(n_pad)

	_notice_lbl = UIPalette.make_label("", 13, UIPalette.INK_OUTLINE, &"extrabold")
	_notice_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n_pad.add_child(_notice_lbl)

	# Right Side stays 100% open & clean so the 3D Hero, Racket, and Arena shine unobstructed!
	var right_spacer := Control.new()
	right_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(right_spacer)

	# --- 4. Live Leaderboard Overlay Modal (Hidden until clicked) ---
	_build_leaderboard_modal()
	# Ensure peeking mascot stays behind modals!
	if _title_mascot_tex != null:
		move_child(_title_mascot_tex, _root_margin.get_index() + 1)

	# --- 5. Volume & Audio Settings Modal, Guide Modal + Account Auth Modal ---
	_guide_modal = GuideModal.new()
	add_child(_guide_modal)

	_settings_modal = SettingsModal.new()
	add_child(_settings_modal)

	_auth_modal = AuthModal.new()
	_auth_modal.auth_succeeded.connect(func() -> void:
		if _pending_open_online:
			_pending_open_online = false
			GameBus.request_open_online_lobby.emit()
	)
	_auth_modal.closed.connect(func() -> void:
		_pending_open_online = false
	)
	add_child(_auth_modal)

	# --- 6. Exit Game Confirmation Modal (Desktop / Mobile) ---
	if not PlatformProfile.is_web():
		_build_quit_modal()

	# Quiet bottom-right build tag (lets players confirm both PCs are on the same latest build)
	if FileAccess.file_exists("res://data/build_version.txt"):
		var vf := FileAccess.open("res://data/build_version.txt", FileAccess.READ)
		if vf != null:
			var vtxt := vf.get_as_text().strip_edges()
			if vtxt != "" and vtxt != "dev":
				var ver_lbl := UIPalette.make_label("v" + vtxt, 10, Color(0.82, 0.90, 0.98, 0.45), &"medium")
				ver_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
				ver_lbl.offset_left = -96.0
				ver_lbl.offset_right = -16.0
				ver_lbl.offset_top = -24.0
				ver_lbl.offset_bottom = -8.0
				ver_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				ver_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				add_child(ver_lbl)


func _make_asset_card(icon_id: StringName, title_text: String, accent_col: Color, icon_px: float = 52.0, card_h: float = 68.0) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0.0, card_h)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var pastel_bg := UIPalette.BG_CREAM.lerp(Color(accent_col.r, accent_col.g, accent_col.b, 1.0), 0.14)
	var pastel_hov := UIPalette.BG_CREAM.lerp(Color(accent_col.r, accent_col.g, accent_col.b, 1.0), 0.24)
	var pastel_prs := UIPalette.BG_CREAM.lerp(Color(accent_col.r, accent_col.g, accent_col.b, 1.0), 0.30)
	var st_n := UIPalette.make_chibi_card(pastel_bg, UIPalette.INK_OUTLINE, 18, 4)
	var st_h := UIPalette.make_chibi_card(pastel_hov, UIPalette.INK_OUTLINE, 18, 4)
	var st_p := UIPalette.make_chibi_card(pastel_prs, UIPalette.INK_OUTLINE, 18, 2)
	btn.add_theme_stylebox_override("normal", st_n)
	btn.add_theme_stylebox_override("hover", st_h)
	btn.add_theme_stylebox_override("pressed", st_p)
	UIPalette.attach_jelly_fx(btn)

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 5)
	pad.add_theme_constant_override("margin_bottom", 5)
	btn.add_child(pad)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	pad.add_child(row)

	row.add_child(UIPalette.make_icon_rect(icon_id, icon_px))

	var lbl := UIPalette.make_label(title_text, 15, UIPalette.INK_OUTLINE, &"extrabold")
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)
	return btn


func _make_dock_tile(icon_id: StringName, title_text: String, badge_col: Color, dimmed: bool) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0.0, 70.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var pastel_bg := UIPalette.BG_CREAM.lerp(Color(badge_col.r, badge_col.g, badge_col.b, 1.0), 0.08 if dimmed else 0.14)
	var pastel_hov := UIPalette.BG_CREAM.lerp(Color(badge_col.r, badge_col.g, badge_col.b, 1.0), 0.24)
	var pastel_prs := UIPalette.BG_CREAM.lerp(Color(badge_col.r, badge_col.g, badge_col.b, 1.0), 0.30)
	btn.add_theme_stylebox_override("normal", UIPalette.make_chibi_card(pastel_bg, UIPalette.INK_OUTLINE, 16, 4))
	btn.add_theme_stylebox_override("hover", UIPalette.make_chibi_card(pastel_hov, UIPalette.INK_OUTLINE, 16, 4))
	btn.add_theme_stylebox_override("pressed", UIPalette.make_chibi_card(pastel_prs, UIPalette.INK_OUTLINE, 16, 2))
	UIPalette.attach_jelly_fx(btn)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	btn.add_child(box)

	var ico_wrap := CenterContainer.new()
	ico_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ico_wrap.add_child(UIPalette.make_icon_rect(icon_id, 38.0))
	box.add_child(ico_wrap)

	var l_title := UIPalette.make_label(title_text, 12, UIPalette.INK_OUTLINE, &"extrabold")
	l_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(l_title)
	return btn


func _make_pill_style(bg: Color, border: Color, radius: int = 16) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	var lum := bg.r * 0.299 + bg.g * 0.587 + bg.b * 0.114
	st.bg_color = UIPalette.BG_SOFT_SKY if lum < 0.24 else bg
	st.set_corner_radius_all(radius)
	st.set_border_width_all(2)
	st.border_width_bottom = 3
	var is_white_bdr := border.r > 0.92 and border.g > 0.92 and border.b > 0.92
	st.border_color = Color(0.72, 0.78, 0.88, 1.0) if is_white_bdr else UIPalette.INK_OUTLINE.lerp(Color(border.r, border.g, border.b, 1.0), 0.35)
	return st


func _build_leaderboard_modal() -> void:
	_lb_overlay = Control.new()
	_lb_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lb_overlay.visible = false
	add_child(_lb_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = UIPalette.DIM_PASTEL
	_lb_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lb_overlay.add_child(center)

	var modal := PanelContainer.new()
	modal.custom_minimum_size = Vector2(590.0 if not PlatformProfile.is_mobile() else 550.0, 0.0)
	modal.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.24, 0.90, 0.72, 0.55), 22))
	center.add_child(modal)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 18)
	modal.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pad.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)

	head.add_child(UIPalette.make_icon_rect(&"leaderboard", 30.0))

	var h_title := UIPalette.make_label("BẢNG XẾP HẠNG", 22, UIPalette.TEXT_PRIMARY, &"extrabold")
	h_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(h_title)

	var close_btn := UIPalette.make_button("✕", &"glass", Vector2(40.0, 36.0), 15)
	close_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_lb_overlay.visible = false
	)
	head.add_child(close_btn)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	v.add_child(tabs)

	_lb_tab_1v1 = UIPalette.make_button("ĐƠN 1v1", &"primary", Vector2(0.0, 38.0), 11)
	_lb_tab_1v1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lb_tab_1v1.pressed.connect(func() -> void: _switch_lb_mode("1v1"))
	tabs.add_child(_lb_tab_1v1)

	_lb_tab_2v2 = UIPalette.make_button("ĐÔI 2v2", &"glass", Vector2(0.0, 38.0), 11)
	_lb_tab_2v2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lb_tab_2v2.pressed.connect(func() -> void: _switch_lb_mode("2v2"))
	tabs.add_child(_lb_tab_2v2)

	_lb_tab_ranks = UIPalette.make_button("MỐC RANK", &"glass", Vector2(0.0, 38.0), 11)
	UIPalette.set_button_icon(_lb_tab_ranks, &"leaderboard", 16)
	_lb_tab_ranks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lb_tab_ranks.pressed.connect(func() -> void: _switch_lb_mode("ranks"))
	tabs.add_child(_lb_tab_ranks)

	_lb_tab_ach = UIPalette.make_button("THÀNH TÍCH", &"glass", Vector2(0.0, 38.0), 11)
	UIPalette.set_button_icon(_lb_tab_ach, &"tournament", 16)
	_lb_tab_ach.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lb_tab_ach.pressed.connect(func() -> void: _switch_lb_mode("achievements"))
	tabs.add_child(_lb_tab_ach)

	_lb_tab_history = UIPalette.make_button("LỊCH SỬ", &"glass", Vector2(0.0, 38.0), 11)
	_lb_tab_history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lb_tab_history.pressed.connect(func() -> void: _switch_lb_mode("history"))
	tabs.add_child(_lb_tab_history)

	var lb_scroll := ScrollContainer.new()
	lb_scroll.custom_minimum_size = Vector2(0.0, 330.0)
	UIPalette.configure_touch_scroll(lb_scroll)
	v.add_child(lb_scroll)

	_lb_rows_box = VBoxContainer.new()
	_lb_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lb_rows_box.add_theme_constant_override("separation", 6)
	lb_scroll.add_child(_lb_rows_box)


func _open_leaderboard() -> void:
	GameBus.ui_clicked.emit()
	_lb_overlay.visible = true
	_switch_lb_mode(_lb_mode)


func _switch_lb_mode(mode_id: String) -> void:
	GameBus.ui_clicked.emit()
	_lb_mode = mode_id
	UIPalette.apply_toggle_style(_lb_tab_1v1, mode_id == "1v1", UIPalette.ACCENT_CYAN)
	UIPalette.apply_toggle_style(_lb_tab_2v2, mode_id == "2v2", UIPalette.ACCENT_MINT)
	if _lb_tab_ranks != null:
		UIPalette.apply_toggle_style(_lb_tab_ranks, mode_id == "ranks", UIPalette.ACCENT_AMBER)
	if _lb_tab_ach != null:
		UIPalette.apply_toggle_style(_lb_tab_ach, mode_id == "achievements", UIPalette.ACCENT_GOLD)
	if _lb_tab_history != null:
		UIPalette.apply_toggle_style(_lb_tab_history, mode_id == "history", UIPalette.ACCENT_CYAN)
	if mode_id == "achievements":
		_render_achievements_tab()
	elif mode_id == "ranks":
		_render_rank_tiers_tab()
	elif mode_id == "history":
		_load_match_history_tab()
	else:
		_load_leaderboard(mode_id)


func _render_rank_tiers_tab() -> void:
	for c in _lb_rows_box.get_children():
		c.queue_free()

	var my_mmr := int(ProfileStore.data.get("mmr", 1000))
	var my_tier := ProfileStore.get_rank_tier(my_mmr)

	var summary := PanelContainer.new()
	var sum_bdr: Color = (my_tier["color"] as Color) if ProfileStore.is_logged_in else Color(1.0, 1.0, 1.0, 0.16)
	summary.add_theme_stylebox_override("panel", _make_pill_style(Color(0.08, 0.14, 0.25, 0.92), sum_bdr, 12))
	var sp := MarginContainer.new()
	sp.add_theme_constant_override("margin_left", 14)
	sp.add_theme_constant_override("margin_right", 14)
	sp.add_theme_constant_override("margin_top", 9)
	sp.add_theme_constant_override("margin_bottom", 9)
	summary.add_child(sp)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 3)
	sp.add_child(sv)
	if ProfileStore.is_logged_in:
		var next_mmr := int(my_tier.get("next_mmr", -1))
		var prog_txt := (
			"Cần thêm %d điểm lên %s" % [maxi(0, next_mmr - my_mmr), str(my_tier.get("next_name", ""))]
			if next_mmr > 0
			else "Bạn đang ở bậc Rank cao nhất!"
		)
		var sum_row := HBoxContainer.new()
		sum_row.alignment = BoxContainer.ALIGNMENT_CENTER
		sum_row.add_theme_constant_override("separation", 10)
		sv.add_child(sum_row)
		var cur_ico := _make_rank_icon(str(my_tier.get("icon", "")), 38.0)
		if cur_ico != null:
			sum_row.add_child(cur_ico)
		var sum_txt := VBoxContainer.new()
		sum_txt.alignment = BoxContainer.ALIGNMENT_CENTER
		sum_txt.add_theme_constant_override("separation", 2)
		sum_row.add_child(sum_txt)
		var l1 := UIPalette.make_label("HẠNG HIỆN TẠI: %s  •  %d ĐIỂM" % [str(my_tier["name"]), my_mmr], 13, my_tier["color"] as Color, &"extrabold")
		var l2 := UIPalette.make_label("%s  ·  Đấu Xếp Hạng: Thắng +25 / Thua -15" % prog_txt, 11, UIPalette.TEXT_MUTED, &"bold")
		sum_txt.add_child(l1)
		sum_txt.add_child(l2)
	else:
		var l_g := UIPalette.make_label("Đăng nhập tài khoản và chơi Online Xếp Hạng để tích điểm & lên Rank!", 12, UIPalette.ACCENT_CYAN, &"bold")
		l_g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_g.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sv.add_child(l_g)
	_lb_rows_box.add_child(summary)

	for t: Dictionary in ProfileStore.RANK_TIERS:
		var is_cur := ProfileStore.is_logged_in and str(t["id"]) == str(my_tier.get("id", ""))
		var t_col: Color = UIPalette.readable_accent_on_cream(t["color"] as Color)
		var row := PanelContainer.new()
		var bg := UIPalette.BG_SOFT_LEMON if is_cur else UIPalette.BG_SOFT_SKY
		var bdr := t_col if is_cur else Color(0.76, 0.82, 0.92, 1.0)
		row.add_theme_stylebox_override("panel", _make_pill_style(bg, bdr, 14))
		UIPalette.make_scroll_card_pass(row)
		var rp := MarginContainer.new()
		rp.add_theme_constant_override("margin_left", 12)
		rp.add_theme_constant_override("margin_right", 14)
		rp.add_theme_constant_override("margin_top", 6)
		rp.add_theme_constant_override("margin_bottom", 6)
		row.add_child(rp)
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 10)
		rp.add_child(rh)
		var ico := _make_rank_icon(str(t.get("icon", "")), 32.0)
		if ico != null:
			rh.add_child(ico)
		var b_lbl := UIPalette.make_label(str(t["name"]) + ("  (HIỆN TẠI)" if is_cur else ""), 13, t_col, &"extrabold")
		b_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(b_lbl)
		var r_lbl := UIPalette.make_label(str(t["range_text"]), 12, UIPalette.TEXT_PRIMARY if is_cur else UIPalette.TEXT_MUTED, &"extrabold")
		rh.add_child(r_lbl)
		_lb_rows_box.add_child(row)


func _load_tex_cached(path: String) -> Texture2D:
	if path == "":
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var st := ResourceLoader.load_threaded_get_status(path)
	var tex: Texture2D = (ResourceLoader.load_threaded_get(path) if st == ResourceLoader.THREAD_LOAD_LOADED else load(path)) as Texture2D
	_tex_cache[path] = tex
	return tex


func _make_rank_icon(icon_path: String, px: float) -> TextureRect:
	var tex := _load_tex_cached(icon_path)
	if tex == null:
		return null
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture = tex
	return tr


func _render_achievements_tab() -> void:
	for c in _lb_rows_box.get_children():
		c.queue_free()
	var stats: Dictionary = ProfileStore.data.get("stats", {})
	var career := PanelContainer.new()
	career.add_theme_stylebox_override("panel", _make_pill_style(Color(0.09, 0.17, 0.28, 0.90), UIPalette.ACCENT_CYAN, 12))
	var cp := MarginContainer.new()
	cp.add_theme_constant_override("margin_left", 14)
	cp.add_theme_constant_override("margin_right", 14)
	cp.add_theme_constant_override("margin_top", 8)
	cp.add_theme_constant_override("margin_bottom", 8)
	career.add_child(cp)
	var cl := UIPalette.make_label(
		"SỰ NGHIỆP: %d Trận (%d Thắng) • %d Smash • 🚀 %d KM/H • 🏆 %d Cúp" % [
			int(stats.get("matches_played", 0)),
			int(stats.get("wins", 0)),
			int(stats.get("smashes", 0)),
			int(stats.get("peak_speed_kmh", 0)),
			int(stats.get("trophies", 0)),
		],
		11, UIPalette.ACCENT_CYAN, &"extrabold"
	)
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cp.add_child(cl)
	_lb_rows_box.add_child(career)

	for ach: Dictionary in ProfileStore.get_achievements_status():
		var unlocked := bool(ach.get("unlocked", false))
		var row := PanelContainer.new()
		var bg := UIPalette.BG_SOFT_MINT if unlocked else UIPalette.BG_SOFT_SKY
		var bdr := UIPalette.ACCENT_MINT if unlocked else Color(0.76, 0.82, 0.92, 1.0)
		row.add_theme_stylebox_override("panel", _make_pill_style(bg, bdr, 14))
		UIPalette.make_scroll_card_pass(row)
		var p := MarginContainer.new()
		p.add_theme_constant_override("margin_left", 12)
		p.add_theme_constant_override("margin_right", 12)
		p.add_theme_constant_override("margin_top", 7)
		p.add_theme_constant_override("margin_bottom", 7)
		row.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		p.add_child(h)
		h.add_child(UIPalette.make_label(str(ach.get("icon", "🏅")), 18, UIPalette.TEXT_PRIMARY, &"extrabold"))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		info.add_child(UIPalette.make_label(str(ach.get("title", "")), 13, UIPalette.TEXT_PRIMARY if unlocked else UIPalette.TEXT_MUTED, &"extrabold"))
		info.add_child(UIPalette.make_label(str(ach.get("desc", "")), 10, UIPalette.TEXT_MUTED, &"medium"))
		var badge := UIPalette.make_label("✓ ĐÃ ĐẠT" if unlocked else "+%d XU" % int(ach.get("reward_coins", 100)), 11, UIPalette.ACCENT_MINT if unlocked else UIPalette.ACCENT_AMBER, &"extrabold")
		h.add_child(badge)
		_lb_rows_box.add_child(row)


func _load_match_history_tab() -> void:
	for c in _lb_rows_box.get_children():
		c.queue_free()
	if not ProfileStore.is_online:
		var off := UIPalette.make_label("Đang ở chế độ Offline — Kết nối máy chủ để xem lịch sử đấu trên Database.", 12, UIPalette.TEXT_MUTED, &"medium")
		off.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		off.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lb_rows_box.add_child(off)
		return
	var loading := UIPalette.make_label("Đang tải lịch sử đấu từ máy chủ...", 13, UIPalette.TEXT_MUTED, &"medium")
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lb_rows_box.add_child(loading)

	var res := await BackendClient.fetch_match_history(20)
	if not is_instance_valid(self) or _lb_mode != "history":
		return
	for c in _lb_rows_box.get_children():
		c.queue_free()
	if not res["ok"]:
		var err := UIPalette.make_label("Không thể tải lịch sử đấu: " + str(res.get("error", "")), 12, UIPalette.ACCENT_CORAL, &"bold")
		err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lb_rows_box.add_child(err)
		return
	var matches: Array = (res["data"] as Dictionary).get("matches", []) as Array
	if matches.is_empty():
		var empty := UIPalette.make_label("Chưa có trận đấu nào được ghi nhận trên hệ thống. Hãy vào thi đấu ngay!", 12, UIPalette.TEXT_MUTED, &"medium")
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lb_rows_box.add_child(empty)
		return
	for mv in matches:
		if not (mv is Dictionary):
			continue
		var m := mv as Dictionary
		var won := bool(int(m.get("won", 0)) == 1)
		var mode_s := str(m.get("mode_id", "1v1")).to_upper()
		var cid := str(m.get("court_id", "indoor_maple"))
		var cname := str(CatalogDB.get_court(cid).get("display_name", cid))
		var sa := int(m.get("score_a", 0))
		var sb := int(m.get("score_b", 0))
		var mmr_d := int(m.get("mmr_delta", 0))
		var ts := str(m.get("reported_at", "")).substr(0, 16).replace("T", " ")

		var row := PanelContainer.new()
		var bg := UIPalette.BG_SOFT_MINT if won else UIPalette.BG_SOFT_PEACH
		var bdr := UIPalette.ACCENT_MINT if won else UIPalette.ACCENT_CORAL
		row.add_theme_stylebox_override("panel", _make_pill_style(bg, bdr, 14))
		UIPalette.make_scroll_card_pass(row)
		var rp := MarginContainer.new()
		rp.add_theme_constant_override("margin_left", 12)
		rp.add_theme_constant_override("margin_right", 12)
		rp.add_theme_constant_override("margin_top", 7)
		rp.add_theme_constant_override("margin_bottom", 7)
		row.add_child(rp)
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 10)
		rp.add_child(rh)
		var wl := UIPalette.make_label("THẮNG" if won else "THUA", 12, bdr, &"extrabold")
		wl.custom_minimum_size = Vector2(54.0, 0.0)
		rh.add_child(wl)
		var sc := UIPalette.make_label("%d - %d" % [sa, sb], 14, UIPalette.TEXT_PRIMARY, &"extrabold")
		sc.custom_minimum_size = Vector2(56.0, 0.0)
		rh.add_child(sc)
		var mid := VBoxContainer.new()
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.add_child(UIPalette.make_label("%s  •  %s" % [mode_s, cname], 12, UIPalette.TEXT_PRIMARY, &"bold"))
		mid.add_child(UIPalette.make_label(ts, 10, UIPalette.TEXT_MUTED, &"medium"))
		rh.add_child(mid)
		if mmr_d != 0:
			var d_txt := ("+%d MMR" % mmr_d) if mmr_d > 0 else ("%d MMR" % mmr_d)
			rh.add_child(UIPalette.make_label(d_txt, 12, UIPalette.ACCENT_GOLD if mmr_d > 0 else UIPalette.ACCENT_CORAL, &"extrabold"))
		_lb_rows_box.add_child(row)


func _load_leaderboard(mode_id: String) -> void:
	for c in _lb_rows_box.get_children():
		c.queue_free()
	var loading := UIPalette.make_label("Đang tải bảng xếp hạng...", 13, UIPalette.TEXT_MUTED, &"medium")
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lb_rows_box.add_child(loading)

	var res := await BackendClient.fetch_leaderboard(mode_id, 6)
	if not is_inside_tree():
		return
	for c in _lb_rows_box.get_children():
		c.queue_free()

	var entries: Array = []
	if res["ok"]:
		var raw: Variant = res["data"].get("entries", [])
		if raw is Array:
			entries = raw

	# Top up with seasonal AI showcase rivals if DB currently only has 1-2 test accounts
	var my_name := str(ProfileStore.data.get("display_name", "Khách"))
	if entries.size() < 5:
		var showcase := [
			{"display_name": "Kento_S", "mmr": 1420, "wins": 18, "losses": 3},
			{"display_name": "HanaSmash", "mmr": 1280, "wins": 14, "losses": 5},
			{"display_name": "KaiAero", "mmr": 1150, "wins": 9, "losses": 4},
			{"display_name": "RenDrop", "mmr": 1060, "wins": 7, "losses": 5},
		]
		for s in showcase:
			if entries.size() >= 6:
				break
			var exists := false
			for e in entries:
				if str(e.get("display_name", "")) == str(s["display_name"]):
					exists = true
					break
			if not exists:
				entries.append(s)

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("mmr", 0)) > int(b.get("mmr", 0))
	)

	var rank := 1
	for item in entries:
		if rank > 6:
			break
		var e: Dictionary = item as Dictionary
		var pname := str(e.get("display_name", "Player"))
		var mmr := int(e.get("mmr", 1000))
		var wins := int(e.get("wins", 0))
		var losses := int(e.get("losses", 0))
		var is_me := ProfileStore.is_logged_in and pname == my_name
		_lb_rows_box.add_child(_make_lb_row(rank, pname, mmr, wins, losses, is_me))
		rank += 1


func _make_lb_row(rank: int, pname: String, mmr: int, wins: int, losses: int, is_me: bool) -> PanelContainer:
	var row_panel := PanelContainer.new()
	var bg := UIPalette.BG_SOFT_MINT if is_me else (UIPalette.BG_SOFT_LEMON if rank == 1 else UIPalette.BG_SOFT_SKY)
	var bdr := UIPalette.ACCENT_MINT if is_me else (UIPalette.ACCENT_AMBER if rank == 1 else Color(0.76, 0.82, 0.92, 1.0))
	row_panel.add_theme_stylebox_override("panel", _make_pill_style(bg, bdr, 14))
	UIPalette.make_scroll_card_pass(row_panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	row_panel.add_child(pad)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	pad.add_child(h)

	var r_col := UIPalette.ACCENT_GOLD if rank == 1 else (Color(0.42, 0.48, 0.62) if rank == 2 else (Color(0.78, 0.42, 0.18) if rank == 3 else UIPalette.TEXT_MUTED))
	var r_lbl := UIPalette.make_label("#%d" % rank, 15, r_col, &"extrabold")
	r_lbl.custom_minimum_size = Vector2(34.0, 0.0)
	h.add_child(r_lbl)

	var n_lbl := UIPalette.make_label(pname + (" (BẠN)" if is_me else ""), 14, UIPalette.TEXT_PRIMARY, &"extrabold" if is_me else &"bold")
	n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n_lbl)

	var tier := ProfileStore.get_rank_tier(mmr)
	var t_ico := _make_rank_icon(str(tier.get("icon", "")), 24.0)
	if t_ico != null:
		h.add_child(t_ico)
	var t_lbl := UIPalette.make_label(str(tier["name"]), 11, UIPalette.readable_accent_on_cream(tier["color"] as Color), &"extrabold")
	h.add_child(t_lbl)

	var wl_lbl := UIPalette.make_label("%dW-%dL" % [wins, losses], 11, UIPalette.TEXT_MUTED, &"medium")
	h.add_child(wl_lbl)

	var m_lbl := UIPalette.make_label("%d" % mmr, 15, UIPalette.ACCENT_CYAN, &"extrabold")
	m_lbl.custom_minimum_size = Vector2(50.0, 0.0)
	m_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(m_lbl)
	return row_panel


func _show_notice(msg: String) -> void:
	GameBus.ui_clicked.emit()
	_notice_lbl.text = msg
	_notice_panel.visible = true
	_notice_timer = 2.4


func _build_quit_modal() -> void:
	_quit_overlay = Control.new()
	_quit_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quit_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_quit_overlay.visible = false
	add_child(_quit_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = UIPalette.DIM_PASTEL
	_quit_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_quit_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(390.0, 0.0)
	card.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_CREAM, UIPalette.INK_OUTLINE, 26, 6))
	center.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 26)
	pad.add_theme_constant_override("margin_right", 26)
	pad.add_theme_constant_override("margin_top", 20)
	pad.add_theme_constant_override("margin_bottom", 22)
	card.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pad.add_child(v)

	var q_mwrap := CenterContainer.new()
	q_mwrap.add_child(UIPalette.make_mascot_rect(&"lose", 84.0))
	v.add_child(q_mwrap)

	var ttl := UIPalette.make_label("BẠN SẮP RỜI SÂN SAO?", 22, UIPalette.TEXT_PRIMARY, &"extrabold")
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ttl)

	var sub := UIPalette.make_label("Bé Cầu Lông sẽ nhớ bạn lắm đó! Bạn chắc chắn muốn thoát Badminton Pro không?", 13, UIPalette.TEXT_MUTED, &"bold")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sub)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)

	var cancel_btn := UIPalette.make_button("Ở LẠI", &"glass", Vector2(0.0, 44.0), 14)
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_quit_overlay.visible = false
	)
	row.add_child(cancel_btn)

	var ok_btn := UIPalette.make_button("✕ THOÁT GAME", &"festive", Vector2(0.0, 44.0), 14)
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.pressed.connect(_confirm_quit_game)
	row.add_child(ok_btn)


func _open_quit_confirm() -> void:
	GameBus.ui_clicked.emit()
	if _quit_overlay != null:
		_quit_overlay.visible = true


func _confirm_quit_game() -> void:
	GameBus.ui_clicked.emit()
	if UserSettings != null:
		UserSettings.save_settings()
	if OnlineManager != null:
		OnlineManager.disconnect_all(true)
	get_tree().quit(0)


func _unhandled_input(event: InputEvent) -> void:
	if PlatformProfile.is_web() or _quit_overlay == null:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			if _quit_overlay.visible:
				_quit_overlay.visible = false
				get_viewport().set_input_as_handled()
			elif (_settings_modal == null or not _settings_modal.visible) and (_auth_modal == null or not _auth_modal.visible) and (_lb_overlay == null or not _lb_overlay.visible):
				_open_quit_confirm()
				get_viewport().set_input_as_handled()


func _cycle_arena() -> void:
	var order := CatalogDB.court_order
	if order.is_empty():
		return
	var cur := ProfileStore.get_equipped_court_id()
	var idx := maxi(0, order.find(cur))
	var next_id := order[(idx + 1) % order.size()]
	var item := CatalogDB.get_court(next_id)
	ProfileStore.unlock_and_equip("courts", next_id, int(item.get("price_coins", 0)))
	if next_id == "christmas_concert":
		AudioManager.play_christmas_chime()
	else:
		GameBus.ui_clicked.emit()


func _cycle_hero(step: int) -> void:
	GameBus.ui_clicked.emit()
	var order := CatalogDB.outfit_order
	if order.is_empty():
		return
	var cur := ProfileStore.get_equipped_outfit_id()
	var idx := order.find(cur)
	if idx < 0:
		idx = 0
	var next_id := order[(idx + step + order.size()) % order.size()]
	var item := CatalogDB.get_outfit(next_id)
	ProfileStore.unlock_and_equip("outfits", next_id, int(item.get("price_coins", 0)))


func _refresh_header() -> void:
	if _player_lbl != null:
		var pname := str(ProfileStore.data.get("display_name", "Khách"))
		if ProfileStore.is_logged_in:
			var lv := int(ProfileStore.data.get("level", 1))
			var mmr := int(ProfileStore.data.get("mmr", 1000))
			var tier := ProfileStore.get_rank_tier(mmr)
			_player_lbl.text = "%s  •  %s (%d)  •  LV.%d" % [pname, str(tier["name"]), mmr, lv]
			if _rank_icon != null:
				var rtex := _load_tex_cached(str(tier.get("icon", "")))
				_rank_icon.texture = rtex
				_rank_icon.visible = rtex != null
		else:
			_player_lbl.text = pname
			if _rank_icon != null:
				_rank_icon.visible = false
	if _coins_lbl != null:
		_coins_lbl.text = "%d XU" % int(ProfileStore.data.get("coins", ProfileStore.GUEST_START_COINS))
	if _auth_btn != null:
		if ProfileStore.is_logged_in:
			_auth_btn.text = "✓ @" + ProfileStore.username
			UIPalette.apply_toggle_style(_auth_btn, true, UIPalette.ACCENT_MINT)
		else:
			_auth_btn.text = "🔐 ĐĂNG NHẬP"
			UIPalette.apply_toggle_style(_auth_btn, false, UIPalette.ACCENT_CYAN)
	var eq_oid := ProfileStore.get_equipped_outfit_id()
	var sk := HeroSkillDB.get_skill_for_outfit(eq_oid)
	var ptex := _load_tex_cached(str(sk.get("portrait", "")))
	if ptex != null:
		if _hero_portrait != null:
			_hero_portrait.texture = ptex
		if _avatar_tex != null:
			_avatar_tex.texture = ptex
	if _hero_name_lbl != null:
		_hero_name_lbl.text = str(sk["hero_name"])
	var sk_tex := _load_tex_cached(str(sk.get("icon", "")))
	if _hero_skill_icon != null:
		_hero_skill_icon.texture = sk_tex
		_hero_skill_icon.visible = sk_tex != null
	if _hero_skill_lbl != null:
		_hero_skill_lbl.text = str(sk.get("title", "SOLAR METEOR")) if sk_tex != null else str(sk["badge"])
		_hero_skill_lbl.add_theme_color_override("font_color", UIPalette.readable_accent_on_cream(sk["accent_color"] as Color))
	var cid := ProfileStore.get_equipped_court_id()
	var is_xmas := cid == "christmas_concert"
	var c_cfg := CatalogDB.get_court(cid)
	var c_name := str(c_cfg.get("display_name", "BWF Maple Arena"))
	if _snow_overlay != null:
		_snow_overlay.set_festive_enabled(is_xmas)
	if _season_tag != null:
		_season_tag.text = "✦ WINTER CHRISTMAS CONCERT ✦" if is_xmas else "★ CHIBI BADMINTON ARENA ★"
		_season_tag.add_theme_color_override("font_color", UIPalette.ACCENT_CORAL if is_xmas else UIPalette.ACCENT_BLUE)
	if _arena_pill_btn != null:
		_arena_pill_btn.text = c_name.to_upper() + " ↻"
		UIPalette.apply_toggle_style(_arena_pill_btn, is_xmas, UIPalette.ACCENT_GOLD if is_xmas else UIPalette.ACCENT_CYAN)
	if is_xmas and not _chime_played:
		_chime_played = true
		AudioManager.play_christmas_chime()
	for did: String in _diff_buttons.keys():
		var db: Button = _diff_buttons[did]
		UIPalette.apply_toggle_style(db, did == UserSettings.ai_difficulty, UIPalette.ACCENT_MINT)
	for pval: int in _pts_buttons.keys():
		var pb: Button = _pts_buttons[pval]
		UIPalette.apply_toggle_style(pb, pval == UserSettings.match_points, UIPalette.ACCENT_CYAN)


func _on_data_updated() -> void:
	_refresh_header()
	if _backdrop != null:
		_backdrop.refresh_loadout()
	if _lb_overlay != null and _lb_overlay.visible:
		if _lb_mode == "ranks":
			_render_rank_tiers_tab()
		elif _lb_mode == "achievements":
			_render_achievements_tab()


func _launch_mode(mode_id: StringName) -> void:
	GameBus.ui_clicked.emit()
	UserSettings.last_mode_id = mode_id
	UserSettings.save_settings()
	GameBus.request_start_match.emit(mode_id)
