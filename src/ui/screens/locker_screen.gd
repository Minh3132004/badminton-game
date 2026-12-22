class_name LockerScreen
extends Control

# Full Locker: Heroes (with signature Ultimate Skills!), Rackets, and Arenas — works both Online & Offline!
var _backdrop: MenuBackdrop3D
var _snow_overlay: FestiveSnowOverlay
var _active_tab: String = "outfits"
var _coins_lbl: Label
var _grid: GridContainer
var _tab_buttons: Dictionary = {}
var _hero_info_panel: PanelContainer
var _hero_info_icon: TextureRect
var _hero_info_title: Label
var _hero_info_desc: Label
var _rendered_tab: String = ""
var _rendered_count: int = -1
var _card_widgets: Dictionary = {}
var _tex_cache: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_layout()
	ProfileStore.profile_updated.connect(_on_store_changed)
	CatalogDB.catalog_synced.connect(_on_store_changed)
	_refresh()


func _build_layout() -> void:
	var svc := SubViewportContainer.new()
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	add_child(svc)

	var sv := SubViewport.new()
	sv.handle_input_locally = false
	sv.msaa_3d = Viewport.MSAA_DISABLED if UserSettings.is_smooth_graphics() else Viewport.MSAA_2X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(sv)

	_backdrop = MenuBackdrop3D.new()
	_backdrop.set_framing(&"locker")
	sv.add_child(_backdrop)

	_snow_overlay = FestiveSnowOverlay.new()
	add_child(_snow_overlay)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 24)
	margin.add_child(split)

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(left_col)

	var back_row := HBoxContainer.new()
	left_col.add_child(back_row)
	var back_btn := UIPalette.make_button("← SẢNH", &"glass", Vector2(104.0, 40.0), 13)
	back_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		GameBus.request_return_to_title.emit()
	)
	back_row.add_child(back_btn)

	var left_sp := Control.new()
	left_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_child(left_sp)

	# Clean Floating Skill Info Card at bottom-left under the 3D Hero (keeps right grid cards super airy!)
	_hero_info_panel = PanelContainer.new()
	_hero_info_panel.custom_minimum_size = Vector2(360.0, 0.0)
	_hero_info_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hero_info_panel.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.22, 0.88, 1.0, 0.34), 16))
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

	var drawer := PanelContainer.new()
	drawer.custom_minimum_size = Vector2(590.0, 0.0)
	drawer.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 1.0, 1.0, 0.16), 22))
	split.add_child(drawer)

	var dpad := MarginContainer.new()
	dpad.add_theme_constant_override("margin_left", 20)
	dpad.add_theme_constant_override("margin_right", 20)
	dpad.add_theme_constant_override("margin_top", 18)
	dpad.add_theme_constant_override("margin_bottom", 18)
	drawer.add_child(dpad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	dpad.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)
	header.add_child(UIPalette.make_icon_rect(&"locker", 34.0))
	header.add_child(UIPalette.make_label("TỦ ĐỒ", 24, UIPalette.TEXT_PRIMARY, &"extrabold"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)
	header.add_child(UIPalette.make_icon_rect(&"coin", 24.0))
	_coins_lbl = UIPalette.make_label("800 XU", 16, UIPalette.ACCENT_GOLD, &"extrabold")
	header.add_child(_coins_lbl)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	vbox.add_child(tab_row)
	for t in [["outfits", "NHÂN VẬT", &"jersey"], ["rackets", "VỢT", &"racket"], ["courts", "SÂN ĐẤU", &"stadium"]]:
		var cat: String = t[0]
		var b := UIPalette.make_button(str(t[1]), &"glass", Vector2(120.0, 42.0), 13)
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
	vbox.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)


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

	if _hero_info_panel != null:
		_hero_info_panel.visible = _active_tab == "outfits"
		if _hero_info_panel.visible:
			var sk_eq := HeroSkillDB.get_skill_for_outfit(ProfileStore.get_equipped_outfit_id())
			var sk_tex := _load_preview_tex(str(sk_eq.get("icon", "")))
			if _hero_info_icon != null:
				_hero_info_icon.texture = sk_tex
				_hero_info_icon.visible = sk_tex != null
			_hero_info_title.text = "%s  •  %s" % [str(sk_eq["hero_name"]), str(sk_eq.get("title", "")) if sk_tex != null else str(sk_eq["badge"])]
			_hero_info_title.add_theme_color_override("font_color", sk_eq["accent_color"] as Color)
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


func _update_card_state(w: Dictionary, item_id: String, item: Dictionary, is_equipped: bool, cur_coins: int) -> void:
	var panel: PanelContainer = w["panel"]
	var btn: Button = w["btn"]
	var owned := ProfileStore.owns_item(_active_tab, item_id)
	var price := int(item.get("price_coins", 0))
	panel.add_theme_stylebox_override("panel", UIPalette.make_glass_card(UIPalette.ACCENT_MINT if is_equipped else Color(1.0, 1.0, 1.0, 0.14), 16))
	if is_equipped:
		btn.text = "✓ ĐANG DÙNG"
		btn.disabled = true
		btn.add_theme_stylebox_override("disabled", UIPalette.make_equipped_badge_style())
		btn.add_theme_color_override("font_disabled_color", UIPalette.ACCENT_MINT)
	else:
		btn.text = "CHỌN" if owned else "%d XU" % price
		btn.disabled = not owned and cur_coins < price
		UIPalette.apply_button_style(btn, &"primary" if owned else &"amber")


func _build_card(item_id: String, item: Dictionary, is_equipped: bool) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(256.0, 224.0)
	panel.add_theme_stylebox_override("panel", UIPalette.make_glass_card(UIPalette.ACCENT_MINT if is_equipped else Color(1.0, 1.0, 1.0, 0.14), 16))

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	pad.add_child(vbox)

	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(0.0, 114.0)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var tp := str(item.get("preview_texture", ""))
	preview.texture = _load_preview_tex(tp)
	vbox.add_child(preview)

	var rarity := str(item.get("rarity", "starter")).to_upper()
	var rarity_col := Color(1.0, 0.78, 0.22) if rarity == "LEGENDARY" else (Color(0.84, 0.42, 1.0) if rarity == "EPIC" else (Color(0.28, 0.88, 1.0) if rarity == "RARE" else Color(0.72, 0.84, 0.94)))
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
		var sk_lbl := UIPalette.make_label(str(sk.get("title", "")) if sk_tex != null else str(sk["badge"]), 11, sk["accent_color"] as Color, &"extrabold")
		sk_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sk_row.add_child(sk_lbl)
		vbox.add_child(sk_row)
	else:
		var r_lbl := UIPalette.make_label(rarity, 10, rarity_col, &"extrabold")
		r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(r_lbl)

	var price := int(item.get("price_coins", 0))
	var btn := UIPalette.make_button("CHỌN", &"primary", Vector2(0.0, 36.0), 13)
	var cat_copy := _active_tab
	btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		ProfileStore.unlock_and_equip(cat_copy, item_id, price)
	)
	vbox.add_child(btn)
	var w := {"panel": panel, "btn": btn}
	_card_widgets[item_id] = w
	_update_card_state(w, item_id, item, is_equipped, int(ProfileStore.data.get("coins", 0)))
	return panel
