class_name TournamentScreen
extends Control

# Championship 8-Hero Knockout Grand Slam Cup Screen:
# Visual 3-Stage Bracket (Quarterfinals -> Semifinals -> Grand Final) with Hero portraits,
# live match scores, Boss spotlight, Trophy celebration, and Jackpot Coin/XP payouts!

var _backdrop: MenuBackdrop3D
var _sub_vp: SubViewport
var _root_margin: MarginContainer
var _bracket_cols: HBoxContainer
var _spotlight_panel: PanelContainer
var _spotlight_portrait: TextureRect
var _spotlight_title: Label
var _spotlight_sub: Label
var _play_btn: Button
var _reset_btn: Button
var _trophy_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	TournamentManager.ensure_cup_ready()
	_build_layout()
	_refresh_bracket()
	TournamentManager.tournament_updated.connect(_refresh_bracket)
	CatalogDB.catalog_synced.connect(_refresh_bracket)
	if PlatformProfile.is_mobile():
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(_apply_mobile_safe_area):
			vp.size_changed.connect(_apply_mobile_safe_area)
		_apply_mobile_safe_area()


func _apply_mobile_safe_area() -> void:
	if not PlatformProfile.is_mobile() or _root_margin == null:
		return
	var ins := PlatformProfile.get_safe_insets(get_viewport())
	_root_margin.add_theme_constant_override("margin_left", int(18.0 + float(ins.get("left", 0.0))))
	_root_margin.add_theme_constant_override("margin_right", int(18.0 + float(ins.get("right", 0.0))))
	_root_margin.add_theme_constant_override("margin_top", int(14.0 + float(ins.get("top", 0.0))))
	_root_margin.add_theme_constant_override("margin_bottom", int(14.0 + float(ins.get("bottom", 0.0))))


func _exit_tree() -> void:
	if TournamentManager.tournament_updated.is_connected(_refresh_bracket):
		TournamentManager.tournament_updated.disconnect(_refresh_bracket)
	if CatalogDB.catalog_synced.is_connected(_refresh_bracket):
		CatalogDB.catalog_synced.disconnect(_refresh_bracket)
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_apply_mobile_safe_area):
		vp.size_changed.disconnect(_apply_mobile_safe_area)


func _build_layout() -> void:
	var is_mob := PlatformProfile.is_mobile()
	var shared: Dictionary = {}
	var par := get_parent()
	if par != null and par.has_method("acquire_shared_backdrop"):
		shared = par.call("acquire_shared_backdrop", &"arena")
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
		_backdrop.set_framing(&"arena")
		sv.add_child(_backdrop)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.05, 0.11, 0.64)
	add_child(dim)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.add_theme_constant_override("margin_left", 18 if is_mob else 30)
	_root_margin.add_theme_constant_override("margin_right", 18 if is_mob else 30)
	_root_margin.add_theme_constant_override("margin_top", 14 if is_mob else 20)
	_root_margin.add_theme_constant_override("margin_bottom", 14 if is_mob else 20)
	add_child(_root_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10 if is_mob else 14)
	_root_margin.add_child(root_v)

	# --- Top Bar ---
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	root_v.add_child(top)

	var back_btn := UIPalette.make_button("← SẢNH", &"glass", Vector2(110.0, 46.0) if is_mob else Vector2(104.0, 40.0), 13)
	back_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		GameBus.request_return_to_title.emit()
	)
	top.add_child(back_btn)

	top.add_child(UIPalette.make_icon_rect(&"tournament", 34.0))

	var title_lbl := UIPalette.make_label("CÚP GRAND SLAM", 22, UIPalette.ACCENT_GOLD, &"extrabold")
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(title_lbl)

	var cup_stat := HBoxContainer.new()
	cup_stat.add_theme_constant_override("separation", 6)
	cup_stat.alignment = BoxContainer.ALIGNMENT_CENTER
	cup_stat.add_child(UIPalette.make_icon_rect(&"tournament", 22.0))
	_trophy_lbl = UIPalette.make_label("CÚP: 0", 14, UIPalette.ACCENT_AMBER, &"extrabold")
	cup_stat.add_child(_trophy_lbl)
	top.add_child(cup_stat)

	_reset_btn = UIPalette.make_button("↻ GIẢI MỚI", &"glass", Vector2(124.0, 46.0) if is_mob else Vector2(118.0, 40.0), 12)
	_reset_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		TournamentManager.start_new_cup()
	)
	top.add_child(_reset_btn)

	# --- Middle 3-Column Knockout Bracket Tree ---
	_bracket_cols = HBoxContainer.new()
	_bracket_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bracket_cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bracket_cols.add_theme_constant_override("separation", 14 if is_mob else 18)
	if is_mob:
		var br_scroll := ScrollContainer.new()
		br_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		br_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIPalette.configure_touch_scroll(br_scroll, true)
		root_v.add_child(br_scroll)
		br_scroll.add_child(_bracket_cols)
	else:
		root_v.add_child(_bracket_cols)

	# --- Bottom Next-Match Spotlight Action Bar ---
	_spotlight_panel = PanelContainer.new()
	_spotlight_panel.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 0.72, 0.20, 0.55), 18))
	root_v.add_child(_spotlight_panel)

	var sp_pad := MarginContainer.new()
	sp_pad.add_theme_constant_override("margin_left", 20)
	sp_pad.add_theme_constant_override("margin_right", 20)
	sp_pad.add_theme_constant_override("margin_top", 12)
	sp_pad.add_theme_constant_override("margin_bottom", 12)
	_spotlight_panel.add_child(sp_pad)

	var sp_row := HBoxContainer.new()
	sp_row.add_theme_constant_override("separation", 16)
	sp_pad.add_child(sp_row)

	_spotlight_portrait = TextureRect.new()
	_spotlight_portrait.custom_minimum_size = Vector2(64.0, 64.0)
	_spotlight_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_spotlight_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sp_row.add_child(_spotlight_portrait)

	var sp_info := VBoxContainer.new()
	sp_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_info.alignment = BoxContainer.ALIGNMENT_CENTER
	sp_row.add_child(sp_info)

	_spotlight_title = UIPalette.make_label("VÒNG TỨ KẾT — ĐỐI THỦ TIẾP THEO", 17, UIPalette.TEXT_PRIMARY, &"extrabold")
	_spotlight_sub = UIPalette.make_label("Sân Indoor Maple · 7 điểm · Máy Dễ", 12, UIPalette.ACCENT_CYAN, &"bold")
	sp_info.add_child(_spotlight_title)
	sp_info.add_child(_spotlight_sub)

	_play_btn = UIPalette.make_button("⚡ VÀO TRẬN ĐẤU!", &"amber", Vector2(220.0, 54.0), 17)
	_play_btn.pressed.connect(_on_play_pressed)
	sp_row.add_child(_play_btn)


func _refresh_bracket() -> void:
	var cups := int(ProfileStore.data.get("stats", {}).get("trophies", 0))
	_trophy_lbl.text = "CÚP ĐÃ ĐOẠT: %d" % cups

	for c in _bracket_cols.get_children():
		c.queue_free()

	var col_titles := ["TỨ KẾT · 7 ĐIỂM", "BÁN KẾT · 9 ĐIỂM", "CHUNG KẾT · 11 ĐIỂM"]
	for r: int in range(3):
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 10)
		_bracket_cols.add_child(col)

		var is_cur := r == TournamentManager.current_round and not TournamentManager.player_eliminated and not TournamentManager.player_champion
		var h_col := UIPalette.ACCENT_AMBER if is_cur else UIPalette.ACCENT_CYAN
		var head := UIPalette.make_label(col_titles[r], 13, h_col, &"extrabold")
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(head)

		var m_holder := VBoxContainer.new()
		m_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		m_holder.alignment = BoxContainer.ALIGNMENT_CENTER
		m_holder.add_theme_constant_override("separation", 12 if r == 0 else 28)
		col.add_child(m_holder)

		var matches: Array = TournamentManager.rounds[r]
		for m in matches:
			m_holder.add_child(_make_match_card(m as Dictionary, is_cur))

		if r == 2 and TournamentManager.player_champion:
			var champ := PanelContainer.new()
			var cst := StyleBoxFlat.new()
			cst.bg_color = Color(0.22, 0.16, 0.04, 0.90)
			cst.set_corner_radius_all(16)
			cst.set_border_width_all(2)
			cst.border_color = UIPalette.ACCENT_AMBER
			champ.add_theme_stylebox_override("panel", cst)
			var cp := MarginContainer.new()
			cp.add_theme_constant_override("margin_top", 12)
			cp.add_theme_constant_override("margin_bottom", 12)
			champ.add_child(cp)
			var cl := UIPalette.make_label("🏆 TÂN VÔ ĐỊCH GRAND SLAM! 🏆", 15, UIPalette.ACCENT_AMBER, &"extrabold")
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cp.add_child(cl)
			m_holder.add_child(champ)

	# Update bottom spotlight bar
	if TournamentManager.player_champion:
		_spotlight_title.text = "🏆 CHÚC MỪNG! BẠN ĐÃ ĐOẠT CÚP VÔ ĐỊCH GRAND SLAM!"
		_spotlight_sub.text = "Phần thưởng +350 XU · +400 XP · Thành tích Nhà Vô Địch đã được mở khóa!"
		var my_sk := HeroSkillDB.get_skill_for_outfit(ProfileStore.get_equipped_outfit_id())
		_set_portrait(str(my_sk.get("portrait", "")))
		_play_btn.text = "↻ KHỞI TRANH MÙA MỚI"
	elif TournamentManager.player_eliminated:
		_spotlight_title.text = "BẠN ĐÃ DỪNG BƯỚC TẠI VÒNG %s" % TournamentManager.ROUND_NAMES[clampi(TournamentManager.current_round, 0, 2)]
		_spotlight_sub.text = "Thử đổi nhân vật có Tuyệt Kỹ khắc chế hoặc nâng cấp vợt trong Tủ Đồ rồi phục thù!"
		var my_sk := HeroSkillDB.get_skill_for_outfit(ProfileStore.get_equipped_outfit_id())
		_set_portrait(str(my_sk.get("portrait", "")))
		_play_btn.text = "↻ ĐẤU LẠI GIẢI MỚI"
	else:
		var cfg := TournamentManager.get_next_match_config()
		var opp_sk := HeroSkillDB.get_skill_for_outfit(str(cfg.get("opponent_outfit", "striker_blue")))
		var court := CatalogDB.get_court(str(cfg.get("court_id", "indoor_maple")))
		_set_portrait(str(opp_sk.get("portrait", "")))
		var diff_raw := str(cfg.get("ai_diff", "normal"))
		var diff_vi := "Máy Dễ" if diff_raw == "easy" else ("Máy Cao Thủ" if diff_raw == "pro" else "Máy Trung Bình")
		_spotlight_title.text = "%s  •  vs %s" % [str(cfg.get("round_name", "TỨ KẾT")), str(cfg.get("opponent_name", "RIVAL")).to_upper()]
		_spotlight_sub.text = "%s  ·  %s  ·  %d điểm  ·  %s" % [
			str(opp_sk.get("badge", "")),
			str(court.get("display_name", "")),
			int(cfg.get("match_points", 7)),
			diff_vi,
		]
		_play_btn.text = "⚡ VÀO TRẬN"


func _set_portrait(path: String) -> void:
	if _spotlight_portrait != null and path != "" and ResourceLoader.exists(path):
		_spotlight_portrait.texture = load(path) as Texture2D


func _make_match_card(md: Dictionary, highlight_round: bool) -> PanelContainer:
	var a := md.get("a", {}) as Dictionary
	var b := md.get("b", {}) as Dictionary
	var win_side := int(md.get("winner_side", -1))
	var has_player := bool(a.get("is_player", false)) or bool(b.get("is_player", false))

	var card := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.11, 0.18, 0.30, 0.90) if (has_player and highlight_round) else Color(0.07, 0.11, 0.20, 0.84)
	st.set_corner_radius_all(12)
	st.set_border_width_all(2 if (has_player and highlight_round) else 1)
	st.border_color = UIPalette.ACCENT_AMBER if (has_player and highlight_round) else (Color(0.24, 0.90, 0.72, 0.45) if has_player else Color(1.0, 1.0, 1.0, 0.14))
	card.add_theme_stylebox_override("panel", st)
	UIPalette.make_scroll_card_pass(card)

	var p := MarginContainer.new()
	p.add_theme_constant_override("margin_left", 10)
	p.add_theme_constant_override("margin_right", 10)
	p.add_theme_constant_override("margin_top", 8)
	p.add_theme_constant_override("margin_bottom", 8)
	card.add_child(p)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	p.add_child(v)

	v.add_child(_make_seed_row(a, win_side == 0, win_side == 1))
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 1.0)
	div.color = Color(1.0, 1.0, 1.0, 0.12)
	v.add_child(div)
	v.add_child(_make_seed_row(b, win_side == 1, win_side == 0))

	var sc := str(md.get("score_text", ""))
	if sc != "":
		var sl := UIPalette.make_label("Tỉ số: " + sc, 10, UIPalette.ACCENT_CYAN, &"bold")
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.add_child(sl)
	return card


func _make_seed_row(seed: Dictionary, is_win: bool, is_loss: bool) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	if seed.is_empty():
		h.add_child(UIPalette.make_label("— Chờ kết quả —", 11, UIPalette.TEXT_MUTED, &"medium"))
		return h

	var oid := str(seed.get("outfit_id", "blaze_red"))
	var sk := HeroSkillDB.get_skill_for_outfit(oid)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(26.0, 26.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var p_path := str(sk.get("portrait", ""))
	if ResourceLoader.exists(p_path):
		icon.texture = load(p_path) as Texture2D
	h.add_child(icon)

	var nm := str(seed.get("name", "Hero"))
	if bool(seed.get("is_player", false)):
		nm += " ★"
	var col := UIPalette.ACCENT_MINT if is_win else (Color(0.55, 0.60, 0.68, 0.72) if is_loss else (UIPalette.ACCENT_AMBER if bool(seed.get("is_player", false)) else UIPalette.TEXT_PRIMARY))
	var nl := UIPalette.make_label(nm, 12, col, &"extrabold" if is_win or bool(seed.get("is_player", false)) else &"bold")
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(nl)

	if is_win:
		h.add_child(UIPalette.make_label("✓", 12, UIPalette.ACCENT_MINT, &"extrabold"))
	return h


func _on_play_pressed() -> void:
	GameBus.ui_clicked.emit()
	if TournamentManager.player_champion or TournamentManager.player_eliminated:
		TournamentManager.start_new_cup()
		return
	var cfg := TournamentManager.get_next_match_config()
	if not cfg.is_empty():
		GameBus.request_start_tournament_match.emit(cfg)
