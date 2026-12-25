class_name GuideModal
extends Control

# Compact tabbed "Sổ Tay Kỹ Thuật" Modal (PC & Mobile Controls + Advanced Badminton Tech)
signal modal_closed

var _tab_buttons: Dictionary = {}
var _tab_contents: Dictionary = {}
var _active_tab: String = "controls"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func open_modal(initial_tab: String = "controls") -> void:
	visible = true
	_select_tab(initial_tab)


func close_modal() -> void:
	visible = false
	modal_closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			close_modal()
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var is_mob := PlatformProfile.is_mobile()

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = UIPalette.DIM_PASTEL
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560.0 if is_mob else 630.0, 440.0 if is_mob else 490.0)
	card.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_CREAM, UIPalette.INK_OUTLINE, 26, 6))
	center.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20 if is_mob else 24)
	pad.add_theme_constant_override("margin_right", 20 if is_mob else 24)
	pad.add_theme_constant_override("margin_top", 14 if is_mob else 18)
	pad.add_theme_constant_override("margin_bottom", 16 if is_mob else 20)
	card.add_child(pad)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	pad.add_child(root_v)

	# Header with Glasses-Wearing Guide Shuttlecock Mascot!
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	root_v.add_child(head)

	head.add_child(UIPalette.make_mascot_rect(&"guide", 48.0))

	var ttl := UIPalette.make_label("SỔ TAY KỸ THUẬT CHIBI", 21 if is_mob else 23, UIPalette.ACCENT_BLUE, &"extrabold")
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ttl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(ttl)

	var close_btn := UIPalette.make_button("✕", &"glass", Vector2(40.0, 38.0), 15)
	close_btn.pressed.connect(func() -> void:
		var bus := get_node_or_null("/root/GameBus")
		if bus != null:
			bus.ui_clicked.emit()
		close_modal()
	)
	head.add_child(close_btn)

	# Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	root_v.add_child(tab_row)
	for t in [
		["controls", "🎮 ĐIỀU KHIỂN"],
		["serve_jump", "🚀 GIAO & NHẢY"],
		["tricks", "✨ KỸ THUẬT CAO"],
	]:
		var tid: String = t[0]
		var b := UIPalette.make_button(str(t[1]), &"glass", Vector2(0.0, 40.0 if is_mob else 36.0), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			var bus := get_node_or_null("/root/GameBus")
			if bus != null:
				bus.ui_clicked.emit()
			_select_tab(tid)
		)
		tab_row.add_child(b)
		_tab_buttons[tid] = b

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIPalette.configure_touch_scroll(scroll)
	root_v.add_child(scroll)

	var content_host := VBoxContainer.new()
	content_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_host.add_theme_constant_override("separation", 10)
	scroll.add_child(content_host)

	# Tab 1: Controls (adapted to PC or Mobile!)
	var c_tab := VBoxContainer.new()
	c_tab.add_theme_constant_override("separation", 8)
	content_host.add_child(c_tab)
	_tab_contents["controls"] = c_tab
	if is_mob:
		_add_tip_row(c_tab, "🕹 Cần Trái + NHẢY", "Chạm bất kỳ đâu vùng dưới-trái để chạy mượt 360° (Floating Joystick). Nút NHẢY phía trên dùng để Nhảy Giả (nhấp nhanh), Gồng Nhảy Đập (giữ-thả) hoặc Giao Vẩy!", UIPalette.ACCENT_CYAN)
		_add_tip_row(c_tab, "🎯 Chỉnh Hướng 0ms Siêu Dễ", "• Chạm thẳng ĐÁNH / BỎ NHỎ: đánh ngay 0ms tự nhắm góc trống xa đối thủ.\n• Chạm & quẹt nhẹ ngón cái phải (Trái/Phải/Lên/Xuống) lúc bấm đánh: bẻ góc độc lập hoàn toàn với tay trái!\n• Hoặc chạm trực tiếp vào sân đối thủ để ghim hồng tâm 3D (rất tiện lúc giao cầu).", UIPalette.ACCENT_MINT)
		_add_tip_row(c_tab, "💨 Nút LƯỚT (Thủ Công)", "Bấm nút LƯỚT để lướt cứu cầu xa cực nhanh (tốn thể lực, giống phím SHIFT trên PC).", UIPalette.ACCENT_BLUE)
		_add_tip_row(c_tab, "🔥 TUYỆT KỸ", "Khi thanh nội năng đạt 100%, nút TUYỆT KỸ sẽ sáng rực ở bên phải — chạm hoặc chạm-quẹt để tung đòn tối thượng!", UIPalette.ACCENT_AMBER)
	else:
		var us := get_node_or_null("/root/UserSettings")
		var dkl: String = str(us.call("get_dash_key_label")) if (us != null and us.has_method("get_dash_key_label")) else "SHIFT"
		_add_tip_row(c_tab, "WASD + Chuột", "WASD di chuyển · Chuột trái: Đánh / Đập cầu · Chuột phải: Bỏ nhỏ / Đẩy lưới · Con trỏ chuột xác định điểm rơi 3D.", UIPalette.ACCENT_CYAN)
		_add_tip_row(c_tab, "SPACE · %s" % dkl, "SPACE: Nhảy giả / Gồng nhảy đập · %s: Lướt cứu cầu nhanh (Dash) · [V]: Đổi góc camera · [F11]: Toàn màn hình." % dkl, UIPalette.ACCENT_MINT)
		_add_tip_row(c_tab, "[Q] Tuyệt Kỹ · [F]/[C] Tập Trung", "[Q]: Tung Tuyệt Kỹ khi đủ 100% nội năng · Giữ [F] hoặc [C] (đấu Máy/Tập luyện): Làm chậm thời gian (Zone Focus) khi đủ ≥25% nội năng.", UIPalette.ACCENT_AMBER)
		_add_tip_row(c_tab, "[F1–F6] Biểu Cảm", "Gửi biểu cảm nhanh trong trận · [1–0] & [F7] trong Phòng Tập để đổi nhanh 10 Hero và bài tập bắn cầu.", UIPalette.ACCENT_BLUE)

	# Tab 2: Serve & Jump
	var sj_tab := VBoxContainer.new()
	sj_tab.add_theme_constant_override("separation", 8)
	sj_tab.visible = false
	content_host.add_child(sj_tab)
	_tab_contents["serve_jump"] = sj_tab
	_add_tip_row(sj_tab, "🎯 3 Kiểu Giao Cầu", "• Giao Cao (Chuột trái / GIAO CAO): Đẩy đối thủ về cuối sân.\n• Giao Ngắn (Chuột phải / GIAO NGẮN): Sát lưới, ép đối thủ phải nâng cầu.\n• Giao Vẩy (SPACE / GIAO VẨY): Đánh lừa tốc độ thấp, cực bất ngờ!", UIPalette.ACCENT_CYAN)
	_add_tip_row(sj_tab, "🦘 Nhảy Giả vs Gồng Nhảy", "• Nhấn thả nhanh (<0.14s): Nhảy Giả (Fake Jump) thấp & đáp nhanh để đánh lừa nhịp thủ của đối thủ.\n• Nhấn giữ (>0.15s) rồi thả: Gồng Nhảy Cao (Charged Jump) mở khóa cú Đập Max Power!", UIPalette.ACCENT_GOLD)
	_add_tip_row(sj_tab, "🔥 Giả Đập Bỏ Nhỏ", "Khi đang bay trên không (sau khi gồng nhảy), nhấn Bỏ Nhỏ (Chuột phải / GIẢ ĐẬP!) để chặt cầu rơi đột ngột sát lưới!", UIPalette.ACCENT_MINT)

	# Tab 3: Advanced Tech
	var tr_tab := VBoxContainer.new()
	tr_tab.add_theme_constant_override("separation", 8)
	tr_tab.visible = false
	content_host.add_child(tr_tab)
	_tab_contents["tricks"] = tr_tab
	_add_tip_row(tr_tab, "🛡️ Đỡ Chuẩn (Just-Defend)", "Bấm đánh đúng khoảnh khắc cầu Smash đối thủ sắp chạm vợt để kích hoạt SMASH BLOCK! hoặc PHẢN TẠT! — phản đòn sắc lẹm và hồi thêm nội năng!", UIPalette.ACCENT_CYAN)
	_add_tip_row(tr_tab, "🌀 4 Kỹ Thuật Ảo Diệu (Trick Shots)", "• Cuốn Lưới Xoáy (Net Spin): Bỏ nhỏ khi đang đứng sát lưới và cầu ở tầm cao.\n• Trái Tay Chém Chéo: Đập/tạt khi cầu nằm phía trái tay.\n• Vẩy Cầu Đánh Lừa: Lốp cầu sâu khi vừa chạy đổi hướng.\n• Giả Đập Bỏ Nhỏ: Chặt cầu xoáy khi đang ở đỉnh nhảy.", UIPalette.ACCENT_AMBER)
	_add_tip_row(tr_tab, "⚔️ Phản Tuyệt Kỹ (Clash)", "Khi đối thủ tung Tuyệt Kỹ và bạn cũng đủ 100% nội năng, bấm Tuyệt Kỹ để phản đòn trực diện siêu tốc (>450 KM/H)!", UIPalette.ACCENT_CORAL)

	var done_btn := UIPalette.make_button("ĐÃ HIỂU!", &"mint", Vector2(0.0, 42.0), 14)
	done_btn.pressed.connect(func() -> void:
		var bus := get_node_or_null("/root/GameBus")
		if bus != null:
			bus.ui_clicked.emit()
		close_modal()
	)
	root_v.add_child(done_btn)


func _add_tip_row(parent: VBoxContainer, title: String, desc: String, accent: Color) -> void:
	var box := PanelContainer.new()
	var tint := UIPalette.BG_CREAM.lerp(Color(accent.r, accent.g, accent.b, 1.0), 0.12)
	box.add_theme_stylebox_override("panel", UIPalette.make_soft_subcard(tint, Color(accent.r, accent.g, accent.b, 0.65), 16))
	UIPalette.make_scroll_card_pass(box)
	parent.add_child(box)
	var mp := MarginContainer.new()
	mp.add_theme_constant_override("margin_left", 14)
	mp.add_theme_constant_override("margin_right", 14)
	mp.add_theme_constant_override("margin_top", 10)
	mp.add_theme_constant_override("margin_bottom", 10)
	box.add_child(mp)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	mp.add_child(v)
	var tl := UIPalette.make_label(title, 14, UIPalette.readable_accent_on_cream(accent), &"extrabold")
	var dl := UIPalette.make_label(desc, 12, UIPalette.TEXT_PRIMARY, &"bold")
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(tl)
	v.add_child(dl)


func _select_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for k: String in _tab_buttons.keys():
		UIPalette.apply_toggle_style(_tab_buttons[k] as Button, k == tab_id, UIPalette.ACCENT_CYAN)
	for k: String in _tab_contents.keys():
		(_tab_contents[k] as Control).visible = (k == tab_id)
