class_name LockerScreen
extends Control

# Full Locker: Heroes (with signature Ultimate Skills!), Rackets, and Arenas — works both Online & Offline!
var _backdrop: MenuBackdrop3D
var _sub_vp: SubViewport
var _root_margin: MarginContainer
var _snow_overlay: FestiveSnowOverlay
var _active_tab: String = "outfits"
var _coins_lbl: Label
var _grid: GridContainer
var _tab_buttons: Dictionary = {}
var _hero_info_panel: PanelContainer
var _hero_info_icon: TextureRect
var _hero_info_title: Label
var _hero_info_desc: Label
var _speech_bubble: PanelContainer
var _speech_lbl: Label
var _rendered_tab: String = ""
var _rendered_count: int = -1
var _card_widgets: Dictionary = {}
var _tex_cache: Dictionary = {}
var _orbit_dragging: bool = false
var _orbit_last_x: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_layout()
	ProfileStore.profile_updated.connect(_on_store_changed)
	CatalogDB.catalog_synced.connect(_on_catalog_synced)
	if PlatformProfile.is_mobile():
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(_apply_mobile_safe_area):
			vp.size_changed.connect(_apply_mobile_safe_area)
		_apply_mobile_safe_area()
	_refresh()


func _exit_tree() -> void:
	if ProfileStore.profile_updated.is_connected(_on_store_changed):
		ProfileStore.profile_updated.disconnect(_on_store_changed)
	if CatalogDB.catalog_synced.is_connected(_on_catalog_synced):
		CatalogDB.catalog_synced.disconnect(_on_catalog_synced)
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_apply_mobile_safe_area):
		vp.size_changed.disconnect(_apply_mobile_safe_area)


func _apply_mobile_safe_area() -> void:
	if not PlatformProfile.is_mobile() or _root_margin == null:
		return
	var ins := PlatformProfile.get_safe_insets(get_viewport())
	_root_margin.add_theme_constant_override("margin_left", int(18.0 + float(ins.get("left", 0.0))))
	_root_margin.add_theme_constant_override("margin_right", int(18.0 + float(ins.get("right", 0.0))))
	_root_margin.add_theme_constant_override("margin_top", int(14.0 + float(ins.get("top", 0.0))))
	_root_margin.add_theme_constant_override("margin_bottom", int(14.0 + float(ins.get("bottom", 0.0))))


func _build_layout() -> void:
	var is_mob := PlatformProfile.is_mobile()
	var shared: Dictionary = {}
	var par := get_parent()
	if par != null and par.has_method("acquire_shared_backdrop"):
		shared = par.call("acquire_shared_backdrop", &"locker")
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
		_backdrop.set_framing(&"locker")
		sv.add_child(_backdrop)

	_snow_overlay = FestiveSnowOverlay.new()
	add_child(_snow_overlay)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.add_theme_constant_override("margin_left", 18 if is_mob else 28)
	_root_margin.add_theme_constant_override("margin_right", 18 if is_mob else 28)
	_root_margin.add_theme_constant_override("margin_top", 14 if is_mob else 22)
	_root_margin.add_theme_constant_override("margin_bottom", 14 if is_mob else 22)
	add_child(_root_margin)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 16 if is_mob else 24)
	_root_margin.add_child(split)

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if is_mob:
		left_col.size_flags_stretch_ratio = 0.78
	split.add_child(left_col)

	var back_row := HBoxContainer.new()
	left_col.add_child(back_row)
	var back_btn := UIPalette.make_button("← SẢNH", &"glass", Vector2(114.0, 46.0) if is_mob else Vector2(104.0, 40.0), 14 if is_mob else 13)
	back_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		GameBus.request_return_to_title.emit()
	)
	back_row.add_child(back_btn)

	var left_sp := Control.new()
	left_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_sp.mouse_filter = Control.MOUSE_FILTER_STOP
	left_sp.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	left_sp.gui_input.connect(_on_showcase_orbit_input)
	left_col.add_child(left_sp)

	var orbit_pill := PanelContainer.new()
	orbit_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	orbit_pill.offset_left = -98.0
	orbit_pill.offset_right = 98.0
	orbit_pill.offset_top = -34.0
	orbit_pill.offset_bottom = -6.0
	orbit_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orbit_pill.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(Color(1.0, 0.99, 0.96, 0.90), UIPalette.INK_OUTLINE, 999, 3))
	left_sp.add_child(orbit_pill)

	var orbit_hint := UIPalette.make_label("↻ Kéo để xoay 360°", 12, UIPalette.INK_OUTLINE, &"extrabold")
	orbit_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	orbit_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	orbit_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orbit_pill.add_child(orbit_hint)

	# Cute Chibi Comic Speech Bubble for the 3D Hero!
	_speech_bubble = PanelContainer.new()
	if is_mob:
		_speech_bubble.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		_speech_bubble.custom_minimum_size = Vector2(360.0, 0.0)
		_speech_bubble.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_speech_bubble.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_SOFT_PEACH, UIPalette.INK_OUTLINE, 20, 4))
	left_col.add_child(_speech_bubble)
	var sb_pad := MarginContainer.new()
	sb_pad.add_theme_constant_override("margin_left", 14)
	sb_pad.add_theme_constant_override("margin_right", 14)
	sb_pad.add_theme_constant_override("margin_top", 7)
	sb_pad.add_theme_constant_override("margin_bottom", 7)
	_speech_bubble.add_child(sb_pad)
	var sb_row := HBoxContainer.new()
	sb_row.add_theme_constant_override("separation", 8)
	sb_pad.add_child(sb_row)
	sb_row.add_child(UIPalette.make_icon_rect(&"heart", 20.0))
	_speech_lbl = UIPalette.make_label("Hôm nay mình đập cầu rực nắng luôn nhé! ☀️", 12, UIPalette.INK_OUTLINE, &"extrabold")
	_speech_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speech_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sb_row.add_child(_speech_lbl)

	# Clean Floating Chibi Skill Info Card at bottom-left under the 3D Hero
	_hero_info_panel = PanelContainer.new()
	if is_mob:
		_hero_info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		_hero_info_panel.custom_minimum_size = Vector2(360.0, 0.0)
		_hero_info_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hero_info_panel.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_CREAM, UIPalette.INK_OUTLINE, 22, 5))
	left_col.add_child(_hero_info_panel)
	var hp_pad := MarginContainer.new()
	hp_pad.add_theme_constant_override("margin_left", 16)
	hp_pad.add_theme_constant_override("margin_right", 16)
	hp_pad.add_theme_constant_override("margin_top", 10)
	hp_pad.add_theme_constant_override("margin_bottom", 10)
	_hero_info_panel.add_child(hp_pad)
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 10)
	hp_pad.add_child(hp_row)
	_hero_info_icon = TextureRect.new()
	_hero_info_icon.custom_minimum_size = Vector2(36.0, 36.0)
	_hero_info_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero_info_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hero_info_icon.visible = false
	hp_row.add_child(_hero_info_icon)
	var hp_v := VBoxContainer.new()
	hp_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_v.add_theme_constant_override("separation", 3)
	hp_row.add_child(hp_v)
	_hero_info_title = UIPalette.make_label("Sunny Yuna  •  SOLAR METEOR", 13, UIPalette.ACCENT_GOLD, &"extrabold")
	_hero_info_desc = UIPalette.make_label("", 11, UIPalette.TEXT_MUTED, &"medium")
	_hero_info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hp_v.add_child(_hero_info_title)
	hp_v.add_child(_hero_info_desc)

	var try_btn := UIPalette.make_button("⚡ THỬ", &"mint", Vector2(78.0, 38.0), 12)
	try_btn.tooltip_text = "Vào Phòng Tập thử ngay nhân vật này"
	try_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	try_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		GameBus.request_start_practice.emit()
	)
	hp_row.add_child(try_btn)

	var drawer := PanelContainer.new()
	if is_mob:
		drawer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		drawer.size_flags_stretch_ratio = 1.24
	else:
		drawer.custom_minimum_size = Vector2(590.0, 0.0)
	drawer.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_CREAM, UIPalette.INK_OUTLINE, 26, 6))
	split.add_child(drawer)

	var dpad := MarginContainer.new()
	dpad.add_theme_constant_override("margin_left", 14 if is_mob else 20)
	dpad.add_theme_constant_override("margin_right", 14 if is_mob else 20)
	dpad.add_theme_constant_override("margin_top", 14 if is_mob else 16)
	dpad.add_theme_constant_override("margin_bottom", 14 if is_mob else 16)
	drawer.add_child(dpad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10 if is_mob else 12)
	dpad.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)
	header.add_child(UIPalette.make_mascot_rect(&"shop", 44.0))
	header.add_child(UIPalette.make_label("TỦ ĐỒ CHIBI", 24, UIPalette.TEXT_PRIMARY, &"extrabold"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)
	var coin_box := PanelContainer.new()
	coin_box.add_theme_stylebox_override("panel", UIPalette.make_soft_subcard(UIPalette.BG_SOFT_LEMON, UIPalette.ACCENT_AMBER, 999))
	var cb_m := MarginContainer.new()
	cb_m.add_theme_constant_override("margin_left", 10)
	cb_m.add_theme_constant_override("margin_right", 12)
	cb_m.add_theme_constant_override("margin_top", 3)
	cb_m.add_theme_constant_override("margin_bottom", 3)
	coin_box.add_child(cb_m)
	var cb_row := HBoxContainer.new()
	cb_row.add_theme_constant_override("separation", 6)
	cb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cb_row.add_child(UIPalette.make_icon_rect(&"coin", 24.0))
	_coins_lbl = UIPalette.make_label("800 XU", 16, UIPalette.ACCENT_GOLD, &"extrabold")
	cb_row.add_child(_coins_lbl)
	cb_m.add_child(cb_row)
	header.add_child(coin_box)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	vbox.add_child(tab_row)
	for t in [["outfits", "NHÂN VẬT", &"jersey"], ["rackets", "VỢT", &"racket"], ["courts", "SÂN ĐẤU", &"stadium"]]:
		var cat: String = t[0]
		var b := UIPalette.make_button(str(t[1]), &"glass", Vector2(0.0, 46.0) if is_mob else Vector2(120.0, 42.0), 13)
		UIPalette.set_button_icon(b, t[2] as StringName, 24)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			GameBus.ui_clicked.emit()
			_active_tab = cat
			_refresh()
		)
		tab_row.add_child(b)
		_tab_buttons[cat] = b

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UIPalette.configure_touch_scroll(scroll)
	vbox.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)


func _on_showcase_orbit_input(event: InputEvent) -> void:
	if _backdrop == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_orbit_dragging = mb.pressed
			_orbit_last_x = mb.position.x
	elif event is InputEventMouseMotion and _orbit_dragging:
		var mm := event as InputEventMouseMotion
		_backdrop.add_showcase_orbit_delta(mm.relative.x * 0.012)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_orbit_dragging = st.pressed
		_orbit_last_x = st.position.x
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_backdrop.add_showcase_orbit_delta(sd.relative.x * 0.014)


func _on_catalog_synced() -> void:
	_rendered_count = -1
	_on_store_changed()


func _on_store_changed() -> void:
	_refresh()
	if _backdrop != null:
		_backdrop.refresh_loadout()
	if _snow_overlay != null:
		_snow_overlay.set_festive_enabled(ProfileStore.get_equipped_court_id() == "christmas_concert")


func _refresh() -> void:
	if _snow_overlay != null:
		_snow_overlay.set_festive_enabled(ProfileStore.get_equipped_court_id() == "christmas_concert")
	_coins_lbl.text = "%d XU" % int(ProfileStore.data.get("coins", 0))

	for cat: String in _tab_buttons.keys():
		var b: Button = _tab_buttons[cat]
		UIPalette.apply_toggle_style(b, cat == _active_tab, UIPalette.ACCENT_CYAN)

	if _speech_bubble != null:
		_speech_bubble.visible = _active_tab == "outfits"
		if _speech_bubble.visible and _speech_lbl != null:
			_speech_lbl.text = UIPalette.get_hero_quote(ProfileStore.get_equipped_outfit_id())

	if _hero_info_panel != null:
		_hero_info_panel.visible = _active_tab == "outfits"
		if _hero_info_panel.visible:
			var sk_eq := HeroSkillDB.get_skill_for_outfit(ProfileStore.get_equipped_outfit_id())
			var sk_tex := _load_preview_tex(str(sk_eq.get("icon", "")))
			if _hero_info_icon != null:
				_hero_info_icon.texture = sk_tex
				_hero_info_icon.visible = sk_tex != null
			_hero_info_title.text = "%s  •  %s" % [str(sk_eq["hero_name"]), str(sk_eq.get("title", "")) if sk_tex != null else str(sk_eq["badge"])]
			_hero_info_title.add_theme_color_override("font_color", UIPalette.readable_accent_on_cream(sk_eq["accent_color"] as Color))
			_hero_info_desc.text = str(sk_eq.get("short_desc", ""))

	var order: Array[String]
	var source: Dictionary
	var equipped_id: String
	match _active_tab:
		"outfits":
			order = CatalogDB.outfit_order
			source = CatalogDB.outfits
			equipped_id = ProfileStore.get_equipped_outfit_id()
		"rackets":
			order = CatalogDB.racket_order
			source = CatalogDB.rackets
			equipped_id = ProfileStore.get_equipped_racket_id()
		_:
			order = CatalogDB.court_order
			source = CatalogDB.courts
			equipped_id = ProfileStore.get_equipped_court_id()

	# Fast-path in-place update when staying on the same tab (ZERO queue_free / ZERO texture re-loads!)
	if _rendered_tab == _active_tab and _rendered_count == order.size() and not _card_widgets.is_empty():
		var cur_coins := int(ProfileStore.data.get("coins", 0))
		for item_id: String in order:
			if _card_widgets.has(item_id):
				_update_card_state(_card_widgets[item_id] as Dictionary, item_id, source[item_id], item_id == equipped_id, cur_coins)
		return

	_rendered_tab = _active_tab
	_rendered_count = order.size()
	_card_widgets.clear()
	for c in _grid.get_children():
		c.queue_free()

	for item_id: String in order:
		_grid.add_child(_build_card(item_id, source[item_id], item_id == equipped_id))


func _load_preview_tex(tp: String) -> Texture2D:
	if tp == "":
		return null
	if _tex_cache.has(tp):
		return _tex_cache[tp] as Texture2D
	if not ResourceLoader.exists(tp):
		return null
	var st := ResourceLoader.load_threaded_get_status(tp)
	var tex: Texture2D = (ResourceLoader.load_threaded_get(tp) if st == ResourceLoader.THREAD_LOAD_LOADED else load(tp)) as Texture2D
	_tex_cache[tp] = tex
	return tex


func _rarity_card_bg(rarity: String, is_equipped: bool) -> Color:
	if is_equipped:
		return UIPalette.BG_SOFT_MINT
	match rarity:
		"LEGENDARY":
			return UIPalette.BG_SOFT_LEMON
		"EPIC":
			return UIPalette.BG_SOFT_PEACH
		"RARE":
			return UIPalette.BG_SOFT_SKY
		_:
			return Color(0.988, 0.982, 0.996, 1.0)


func _update_card_state(w: Dictionary, item_id: String, item: Dictionary, is_equipped: bool, cur_coins: int) -> void:
	var panel: PanelContainer = w["panel"]
	var btn: Button = w["btn"]
	var owned := ProfileStore.owns_item(_active_tab, item_id)
	var price := int(item.get("price_coins", 0))
	var rarity := str(item.get("rarity", "starter")).to_upper()
	var bdr := UIPalette.ACCENT_MINT if is_equipped else UIPalette.INK_OUTLINE
	panel.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(_rarity_card_bg(rarity, is_equipped), bdr, 20, 5 if is_equipped else 4))
	if is_equipped:
		btn.text = "✓ ĐANG DÙNG"
		btn.disabled = true
		btn.add_theme_stylebox_override("disabled", UIPalette.make_equipped_badge_style())
		btn.add_theme_color_override("font_disabled_color", UIPalette.ACCENT_MINT)
		btn.add_theme_constant_override("outline_size", 0)
	else:
		btn.text = "CHỌN" if owned else "%d XU" % price
		btn.disabled = not owned and cur_coins < price
		UIPalette.apply_button_style(btn, &"primary" if owned else &"amber")


func _build_card(item_id: String, item: Dictionary, is_equipped: bool) -> Control:
	var is_mob := PlatformProfile.is_mobile()
	var rarity := str(item.get("rarity", "starter")).to_upper()
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0.0, 232.0) if is_mob else Vector2(256.0, 232.0)
	panel.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(_rarity_card_bg(rarity, is_equipped), UIPalette.ACCENT_MINT if is_equipped else UIPalette.INK_OUTLINE, 20, 4))
	UIPalette.make_scroll_card_pass(panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 11)
	pad.add_theme_constant_override("margin_right", 11)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	pad.add_child(vbox)

	var tp := str(item.get("preview_texture", ""))
	var ptex := _load_preview_tex(tp)
	if _active_tab == "outfits":
		var av_center := CenterContainer.new()
		UIPalette.make_scroll_card_pass(av_center)
		vbox.add_child(av_center)
		var sk_ring := HeroSkillDB.get_skill_for_outfit(item_id).get("primary_color", UIPalette.ACCENT_PINK) as Color
		var av_card := UIPalette.make_sticker_avatar(ptex, 110.0, sk_ring, 20)
		UIPalette.make_scroll_card_pass(av_card)
		av_center.add_child(av_card)
	else:
		var preview_frame := PanelContainer.new()
		var pf_st := StyleBoxFlat.new()
		pf_st.bg_color = Color(1.0, 1.0, 1.0, 0.92)
		pf_st.set_corner_radius_all(16)
		pf_st.set_border_width_all(2)
		pf_st.border_color = Color(0.84, 0.80, 0.90, 0.95)
		pf_st.content_margin_left = 5
		pf_st.content_margin_right = 5
		pf_st.content_margin_top = 5
		pf_st.content_margin_bottom = 5
		preview_frame.add_theme_stylebox_override("panel", pf_st)
		UIPalette.make_scroll_card_pass(preview_frame)
		vbox.add_child(preview_frame)

		var preview := TextureRect.new()
		preview.custom_minimum_size = Vector2(0.0, 112.0)
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.texture = ptex
		preview_frame.add_child(preview)

	var rarity_col := UIPalette.ACCENT_GOLD if rarity == "LEGENDARY" else (UIPalette.ACCENT_PINK if rarity == "EPIC" else (UIPalette.ACCENT_CYAN if rarity == "RARE" else UIPalette.TEXT_MUTED))
	var name_lbl := UIPalette.make_label(str(item.get("display_name", item_id)), 15, UIPalette.TEXT_PRIMARY, &"extrabold")
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(name_lbl)

	if _active_tab == "outfits":
		var sk := HeroSkillDB.get_skill_for_outfit(item_id)
		var sk_row := HBoxContainer.new()
		sk_row.alignment = BoxContainer.ALIGNMENT_CENTER
		sk_row.add_theme_constant_override("separation", 5)
		var sk_tex := _load_preview_tex(str(sk.get("icon", "")))
		if sk_tex != null:
			var sk_ico := TextureRect.new()
			sk_ico.custom_minimum_size = Vector2(18.0, 18.0)
			sk_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			sk_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			sk_ico.texture = sk_tex
			sk_row.add_child(sk_ico)
		var sk_lbl := UIPalette.make_label(str(sk.get("title", "")) if sk_tex != null else str(sk["badge"]), 11, UIPalette.readable_accent_on_cream(sk["accent_color"] as Color), &"extrabold")
		sk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sk_row.add_child(sk_lbl)
		vbox.add_child(sk_row)
	else:
		var r_wrap := CenterContainer.new()
		var r_badge := PanelContainer.new()
		var rb_st := StyleBoxFlat.new()
		rb_st.bg_color = Color(rarity_col.r, rarity_col.g, rarity_col.b, 0.14)
		rb_st.set_corner_radius_all(999)
		rb_st.content_margin_left = 10
		rb_st.content_margin_right = 10
		rb_st.content_margin_top = 1
		rb_st.content_margin_bottom = 1
		r_badge.add_theme_stylebox_override("panel", rb_st)
		var r_lbl := UIPalette.make_label("★ " + rarity if rarity == "LEGENDARY" else rarity, 10, rarity_col, &"extrabold")
		r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r_badge.add_child(r_lbl)
		r_wrap.add_child(r_badge)
		vbox.add_child(r_wrap)

	var btn := UIPalette.make_button("CHỌN", &"primary", Vector2(0.0, 42.0 if is_mob else 36.0), 13)
	var cat_copy := _active_tab
	btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		var live_item: Dictionary = CatalogDB.get_outfit(item_id) if cat_copy == "outfits" else (CatalogDB.get_racket(item_id) if cat_copy == "rackets" else CatalogDB.get_court(item_id))
		ProfileStore.unlock_and_equip(cat_copy, item_id, int(live_item.get("price_coins", 0)))
	)
	vbox.add_child(btn)
	var w := {"panel": panel, "btn": btn}
	_card_widgets[item_id] = w
	_update_card_state(w, item_id, item, is_equipped, int(ProfileStore.data.get("coins", 0)))
	return panel
