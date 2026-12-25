class_name MobileLayoutEditor
extends Control

# PUBG Mobile-style Interactive Button Layout Editor:
# - Drag & drop all 6 mobile controls (Joystick, ĐÁNH, BỎ NHỎ, LƯỚT, NHẢY, TUYỆT KỸ)
# - Per-button Size (70%..150%) and Opacity (25%..100%) sliders
# - 2px micro-nudge D-pad (↑ ↓ ← →) + optional Snap Grid
# - Joystick Floating / Fixed mode toggle
# - 3 persistent Layout Slots (Bố cục 1 / 2 / 3) with Copy, Reset, Cancel & Save!

signal closed
signal layout_saved(slot: int)

const CONTROL_META: Dictionary = {
	"joystick": {"title": "JOYSTICK", "sub": "DI CHUYỂN", "color": Color(0.22, 0.88, 1.0, 1.0), "base_dia": 136.0, "is_joystick": true},
	"jump":     {"title": "NHẢY",     "sub": "",          "color": Color(1.00, 0.84, 0.36, 1.0), "base_dia": 96.0,  "is_joystick": false},
	"clear":    {"title": "ĐÁNH",     "sub": "ĐẬP / PHÔNG","color": Color(0.10, 0.58, 0.98, 1.0), "base_dia": 116.0, "is_joystick": false},
	"drop":     {"title": "BỎ NHỎ",   "sub": "GIẢ ĐẬP",   "color": Color(0.16, 0.88, 0.62, 1.0), "base_dia": 108.0, "is_joystick": false},
	"dash":     {"title": "LƯỚT",     "sub": "",          "color": Color(0.22, 0.88, 1.00, 1.0), "base_dia": 84.0,  "is_joystick": false},
	"skill":    {"title": "TUYỆT KỸ", "sub": "NỘ 100%",   "color": Color(1.00, 0.72, 0.20, 1.0), "base_dia": 96.0,  "is_joystick": false},
}

const SNAP_STEP_NORM: float = 0.02

var _editing_slot: int = 1
var _draft_layout: Dictionary = {}
var _selected_id: String = "clear"
var _dirty: bool = false
var _confirm_cancel: bool = false
var _snap_enabled: bool = false
var _panel_at_bottom: bool = false
var _panel_collapsed: bool = false

var _canvas_layer: Control
var _control_nodes: Dictionary = {} # id -> _DraggableControlItem
var _inspector_card: PanelContainer
var _inspector_body: VBoxContainer
var _slot_buttons: Dictionary = {} # int -> Button
var _selected_lbl: Label
var _status_lbl: Label
var _scale_slider: HSlider
var _scale_val_lbl: Label
var _opacity_slider: HSlider
var _opacity_val_lbl: Label
var _joy_mode_row: HBoxContainer
var _joy_float_btn: Button
var _joy_fixed_btn: Button
var _grid_btn: Button
var _collapse_btn: Button
var _dock_btn: Button
var _cancel_btn: Button
var _status_timer: float = 0.0


class _DraggableControlItem extends Control:
	signal selected(control_id: String)
	signal dragged(control_id: String, new_global_center: Vector2)

	var control_id: String = ""
	var title_text: String = ""
	var sub_text: String = ""
	var accent_color: Color = Color.CYAN
	var is_joystick: bool = false
	var joy_mode: String = "floating"
	var preview_opacity: float = 0.86
	var is_selected: bool = false

	var _dragging: bool = false
	var _touch_id: int = -1
	var _used_touch: bool = false
	var _drag_offset: Vector2 = Vector2.ZERO
	var _pulse: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _process(delta: float) -> void:
		if is_selected:
			_pulse += delta
			queue_redraw()

	func _has_point(point: Vector2) -> bool:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.56
		return point.distance_squared_to(c) <= r * r

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			_used_touch = true
			var ev := event as InputEventScreenTouch
			if ev.pressed and _touch_id == -1:
				_touch_id = ev.index
				_dragging = true
				_drag_offset = (size * 0.5) - ev.position
				selected.emit(control_id)
				accept_event()
			elif not ev.pressed and ev.index == _touch_id:
				_touch_id = -1
				_dragging = false
				accept_event()
		elif not _used_touch and event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_dragging = true
					_drag_offset = (size * 0.5) - mb.position
					selected.emit(control_id)
				else:
					_dragging = false
				accept_event()

	func _to_parent_canvas(screen_pos: Vector2) -> Vector2:
		var p := get_parent() as Control
		if p != null:
			return p.get_global_transform_with_canvas().affine_inverse() * screen_pos
		return screen_pos

	func _input(event: InputEvent) -> void:
		if not _dragging:
			return
		if event is InputEventScreenTouch:
			var ev := event as InputEventScreenTouch
			if not ev.pressed and ev.index == _touch_id:
				_touch_id = -1
				_dragging = false
		elif event is InputEventScreenDrag:
			var dg := event as InputEventScreenDrag
			if dg.index == _touch_id:
				dragged.emit(control_id, _to_parent_canvas(dg.position) + _drag_offset)
		elif not _used_touch and event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				_dragging = false
		elif not _used_touch and event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			dragged.emit(control_id, _to_parent_canvas(mm.position) + _drag_offset)

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.45
		var a := clampf(preview_opacity, 0.25, 1.0)

		# Selected pulsing gold frame + crosshair
		if is_selected:
			var p := 0.5 + 0.5 * sin(_pulse * 8.0)
			var sel_col := Color(1.0, 0.88, 0.26, 0.80 + 0.20 * p)
			draw_arc(c, r + 7.0 + p * 2.5, 0.0, TAU, 44, sel_col, 3.0, true)
			draw_line(c + Vector2(-r - 12.0, 0.0), c + Vector2(-r - 4.0, 0.0), sel_col, 2.0, true)
			draw_line(c + Vector2(r + 4.0, 0.0), c + Vector2(r + 12.0, 0.0), sel_col, 2.0, true)
			draw_line(c + Vector2(0.0, -r - 12.0), c + Vector2(0.0, -r - 4.0), sel_col, 2.0, true)
			draw_line(c + Vector2(0.0, r + 4.0), c + Vector2(0.0, r + 12.0), sel_col, 2.0, true)

		if is_joystick:
			var ink := Color(0.176, 0.137, 0.271, 0.70 * a)
			draw_circle(c, r + 3.0, ink)
			draw_circle(c, r, Color(0.996, 0.988, 0.968, 0.62 * a))
			draw_arc(c, r, 0.0, TAU, 44, Color(0.28, 0.72, 1.0, 0.82 * a), 2.8, true)
			var knob_r := r * 0.38
			draw_circle(c, knob_r + 2.5, Color(0.176, 0.137, 0.271, 0.85 * a))
			draw_circle(c, knob_r, Color(0.32, 0.74, 1.0, 0.90 * a))
			var mode_lbl := "THẢ NỔI" if joy_mode == "floating" else "CỐ ĐỊNH"
			var mfont := UIPalette.FONT_BOLD
			var msz := mfont.get_string_size(mode_lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
			draw_string(mfont, c + Vector2(-msz.x * 0.5, r - 8.0), mode_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.176, 0.137, 0.271, 0.96))
		else:
			var ink := Color(0.176, 0.137, 0.271, 0.90 * a)
			var bg := Color(accent_color.lightened(0.08).r, accent_color.lightened(0.08).g, accent_color.lightened(0.08).b, 0.90 * a)
			draw_circle(c + Vector2(0.0, 2.5), r + 3.2, ink)
			draw_circle(c, r + 1.0, Color(1.0, 0.992, 0.975, 0.92 * a))
			draw_circle(c, r - 1.5, bg)
			draw_arc(c, r - 5.5, -PI * 0.84, -PI * 0.22, 20, Color(1.0, 1.0, 1.0, 0.48 * a), 3.6, true)
			var font := UIPalette.FONT_EXTRABOLD
			var sc_f := clampf(minf(size.x, size.y) / 92.0, 0.72, 1.35)
			var fsize := int(round((14.0 if title_text.length() <= 6 else 12.0) * sc_f))
			var tsz := font.get_string_size(title_text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
			var y_off := -4.0 * sc_f if sub_text != "" else 0.0
			var tpos := c + Vector2(-tsz.x * 0.5, tsz.y * 0.28 + y_off)
			draw_string_outline(font, tpos, title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 4, Color(0.176, 0.137, 0.271, 0.80 * a))
			draw_string(font, tpos, title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(1.0, 0.995, 0.985, 0.98))
			if sub_text != "":
				var sfont := UIPalette.FONT_BOLD
				var ssize := int(round(9.5 * sc_f))
				var st_sz := sfont.get_string_size(sub_text, HORIZONTAL_ALIGNMENT_CENTER, -1, ssize)
				var spos := c + Vector2(-st_sz.x * 0.5, st_sz.y * 0.30 + 13.0 * sc_f)
				draw_string_outline(sfont, spos, sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, ssize, 3, Color(0.176, 0.137, 0.271, 0.75 * a))
				draw_string(sfont, spos, sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, ssize, Color(1.0, 0.98, 0.82, 0.94))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_refresh_all_positions):
		vp.size_changed.connect(_refresh_all_positions)


func _process(delta: float) -> void:
	if _status_timer > 0.0:
		_status_timer = maxf(0.0, _status_timer - delta)
		if _status_timer <= 0.0 and _status_lbl != null:
			_status_lbl.text = "Kéo thả nút bất kỳ để di chuyển • Chạm vào nút để chỉnh kích thước & độ mờ"
			_status_lbl.add_theme_color_override("font_color", UIPalette.TEXT_MUTED)


func _emit_click() -> void:
	var bus := get_node_or_null("/root/GameBus")
	if bus != null:
		bus.ui_clicked.emit()


func _get_settings() -> Node:
	return get_node_or_null("/root/UserSettings")


func _get_safe_rect() -> Rect2:
	var vp := get_viewport()
	var vps := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)
	var ins := PlatformProfile.get_safe_insets(vp)
	var sl := float(ins.get("left", 0.0))
	var sr := float(ins.get("right", 0.0))
	var st := float(ins.get("top", 0.0))
	var sb := float(ins.get("bottom", 0.0))
	return Rect2(sl, st, maxf(100.0, vps.x - sl - sr), maxf(100.0, vps.y - st - sb))


func open_editor(initial_slot: int = -1) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var us := _get_settings()
	if us != null:
		_editing_slot = clampi(initial_slot if initial_slot > 0 else int(us.get("mobile_layout_slot")), 1, 3)
		_draft_layout = us.call("get_mobile_layout", _editing_slot)
	else:
		_editing_slot = 1
		_draft_layout = {}
	_dirty = false
	_confirm_cancel = false
	_selected_id = "clear"
	_panel_collapsed = false
	visible = true
	_position_inspector()
	_refresh_all_positions()
	_sync_inspector_ui()
	queue_redraw()


func close_editor() -> void:
	visible = false
	_confirm_cancel = false
	closed.emit()


func _show_status(msg: String, col: Color = UIPalette.ACCENT_MINT, duration: float = 2.4) -> void:
	if _status_lbl == null:
		return
	_status_lbl.text = msg
	_status_lbl.add_theme_color_override("font_color", col)
	_status_timer = duration


func _build_ui() -> void:
	# Translucent backdrop + custom grid canvas
	_canvas_layer = Control.new()
	_canvas_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas_layer)

	# Spawn all 6 draggable control previews
	for cid: String in ["joystick", "jump", "clear", "drop", "dash", "skill"]:
		var meta: Dictionary = CONTROL_META[cid]
		var item := _DraggableControlItem.new()
		item.control_id = cid
		item.title_text = str(meta["title"])
		item.sub_text = str(meta["sub"])
		item.accent_color = meta["color"] as Color
		item.is_joystick = bool(meta["is_joystick"])
		item.selected.connect(_on_control_selected)
		item.dragged.connect(_on_control_dragged)
		_canvas_layer.add_child(item)
		_control_nodes[cid] = item

	# Floating PUBG-style Inspector Panel
	_inspector_card = PanelContainer.new()
	_inspector_card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.22, 0.88, 1.0, 0.60), 16))
	add_child(_inspector_card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	_inspector_card.add_child(pad)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 6)
	pad.add_child(root_v)

	# Row 1: Slot Selector + Utility Buttons + Collapse/Dock
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	root_v.add_child(row1)

	for s: int in range(1, 4):
		var sb := UIPalette.make_button("Ô LƯU %d" % s, &"glass", Vector2(80.0, 34.0), 11)
		sb.pressed.connect(func() -> void:
			_emit_click()
			_switch_slot(s)
		)
		row1.add_child(sb)
		_slot_buttons[s] = sb

	var copy_btn := UIPalette.make_button("📋 SAO CHÉP", &"glass", Vector2(96.0, 34.0), 11)
	copy_btn.pressed.connect(func() -> void:
		_emit_click()
		_copy_to_next_slot()
	)
	row1.add_child(copy_btn)

	_grid_btn = UIPalette.make_button("⊞ LƯỚI: TẮT", &"glass", Vector2(96.0, 34.0), 11)
	_grid_btn.pressed.connect(func() -> void:
		_emit_click()
		_snap_enabled = not _snap_enabled
		_sync_inspector_ui()
		queue_redraw()
	)
	row1.add_child(_grid_btn)

	var sp1 := Control.new()
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(sp1)

	_dock_btn = UIPalette.make_button("⇅ ĐỔI CHỖ", &"glass", Vector2(84.0, 34.0), 11)
	_dock_btn.pressed.connect(func() -> void:
		_emit_click()
		_panel_at_bottom = not _panel_at_bottom
		_position_inspector()
	)
	row1.add_child(_dock_btn)

	_collapse_btn = UIPalette.make_button("▲ THU GỌN", &"glass", Vector2(86.0, 34.0), 11)
	_collapse_btn.pressed.connect(func() -> void:
		_emit_click()
		_panel_collapsed = not _panel_collapsed
		_inspector_body.visible = not _panel_collapsed
		_collapse_btn.text = "▼ MỞ RỘNG" if _panel_collapsed else "▲ THU GỌN"
		_position_inspector()
	)
	row1.add_child(_collapse_btn)

	# Collapsible Body: Selected Control Inspector + Micro-Nudge + Actions
	_inspector_body = VBoxContainer.new()
	_inspector_body.add_theme_constant_override("separation", 6)
	root_v.add_child(_inspector_body)

	# Row 2: Selected Name + Size Slider + Opacity Slider + Micro-Nudge D-pad
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	_inspector_body.add_child(row2)

	_selected_lbl = UIPalette.make_label("ĐANG CHỌN: ĐÁNH", 12, UIPalette.ACCENT_GOLD, &"extrabold")
	_selected_lbl.custom_minimum_size = Vector2(138.0, 0.0)
	row2.add_child(_selected_lbl)

	# Size slider (60%..160%) with easy finger -/+ buttons
	var sc_box := HBoxContainer.new()
	sc_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_box.add_theme_constant_override("separation", 4)
	row2.add_child(sc_box)
	sc_box.add_child(UIPalette.make_label("Cỡ:", 11, UIPalette.TEXT_PRIMARY, &"bold"))
	var sc_minus := UIPalette.make_button("−", &"glass", Vector2(30.0, 30.0), 14)
	sc_minus.pressed.connect(func() -> void:
		_on_scale_changed(float(_get_ctrl_dict(_selected_id).get("scale", 1.0)) - 0.05)
		_scale_slider.set_value_no_signal(float(_get_ctrl_dict(_selected_id).get("scale", 1.0)))
	)
	sc_box.add_child(sc_minus)
	_scale_slider = HSlider.new()
	_scale_slider.min_value = 0.60
	_scale_slider.max_value = 1.60
	_scale_slider.step = 0.05
	_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_slider.custom_minimum_size = Vector2(84.0, 30.0)
	UIPalette.apply_touch_slider_style(_scale_slider)
	_scale_slider.value_changed.connect(_on_scale_changed)
	sc_box.add_child(_scale_slider)
	var sc_plus := UIPalette.make_button("+", &"glass", Vector2(30.0, 30.0), 14)
	sc_plus.pressed.connect(func() -> void:
		_on_scale_changed(float(_get_ctrl_dict(_selected_id).get("scale", 1.0)) + 0.05)
		_scale_slider.set_value_no_signal(float(_get_ctrl_dict(_selected_id).get("scale", 1.0)))
	)
	sc_box.add_child(sc_plus)
	_scale_val_lbl = UIPalette.make_label("100%", 11, UIPalette.ACCENT_CYAN, &"extrabold")
	_scale_val_lbl.custom_minimum_size = Vector2(40.0, 0.0)
	sc_box.add_child(_scale_val_lbl)

	# Opacity slider (25%..100%)
	var op_box := HBoxContainer.new()
	op_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	op_box.add_theme_constant_override("separation", 4)
	row2.add_child(op_box)
	op_box.add_child(UIPalette.make_label("Mờ:", 11, UIPalette.TEXT_PRIMARY, &"bold"))
	_opacity_slider = HSlider.new()
	_opacity_slider.min_value = 0.25
	_opacity_slider.max_value = 1.00
	_opacity_slider.step = 0.05
	_opacity_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opacity_slider.custom_minimum_size = Vector2(76.0, 30.0)
	UIPalette.apply_touch_slider_style(_opacity_slider)
	_opacity_slider.value_changed.connect(_on_opacity_changed)
	op_box.add_child(_opacity_slider)
	_opacity_val_lbl = UIPalette.make_label("86%", 11, UIPalette.ACCENT_CYAN, &"extrabold")
	_opacity_val_lbl.custom_minimum_size = Vector2(38.0, 0.0)
	op_box.add_child(_opacity_val_lbl)

	# Micro-nudge buttons (2px per tap, PUBG Mobile style!)
	var nudge_box := HBoxContainer.new()
	nudge_box.add_theme_constant_override("separation", 3)
	row2.add_child(nudge_box)
	for n_cfg in [["←", Vector2(-2.0, 0.0)], ["↑", Vector2(0.0, -2.0)], ["↓", Vector2(0.0, 2.0)], ["→", Vector2(2.0, 0.0)]]:
		var nb := UIPalette.make_button(str(n_cfg[0]), &"glass", Vector2(32.0, 32.0), 13)
		var dv: Vector2 = n_cfg[1]
		nb.pressed.connect(func() -> void:
			_nudge_selected(dv)
		)
		nudge_box.add_child(nb)

	# Row 2b: Joystick Mode Toggle (only visible when Joystick is selected)
	_joy_mode_row = HBoxContainer.new()
	_joy_mode_row.add_theme_constant_override("separation", 8)
	_joy_mode_row.visible = false
	_inspector_body.add_child(_joy_mode_row)
	_joy_mode_row.add_child(UIPalette.make_label("Chế độ Joystick:", 11, UIPalette.TEXT_PRIMARY, &"bold"))
	_joy_float_btn = UIPalette.make_button("THẢ NỔI (Tự bám ngón)", &"glass", Vector2(168.0, 30.0), 11)
	_joy_float_btn.pressed.connect(func() -> void:
		_emit_click()
		_set_joystick_mode("floating")
	)
	_joy_mode_row.add_child(_joy_float_btn)
	_joy_fixed_btn = UIPalette.make_button("CỐ ĐỊNH (Đứng yên)", &"glass", Vector2(154.0, 30.0), 11)
	_joy_fixed_btn.pressed.connect(func() -> void:
		_emit_click()
		_set_joystick_mode("fixed")
	)
	_joy_mode_row.add_child(_joy_fixed_btn)

	# Row 3: Status Hint + Reset / Cancel / Save Buttons
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 8)
	_inspector_body.add_child(row3)

	_status_lbl = UIPalette.make_label("Kéo thả nút bất kỳ để di chuyển • Chạm vào nút để chỉnh kích thước & độ mờ", 11, UIPalette.TEXT_MUTED, &"medium")
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.clip_text = true
	row3.add_child(_status_lbl)

	var reset_btn := UIPalette.make_button("↺ ĐẶT LẠI", &"glass", Vector2(102.0, 36.0), 12)
	reset_btn.pressed.connect(func() -> void:
		_emit_click()
		_reset_current_draft()
	)
	row3.add_child(reset_btn)

	_cancel_btn = UIPalette.make_button("✕ HỦY", &"festive", Vector2(88.0, 36.0), 12)
	_cancel_btn.pressed.connect(func() -> void:
		_emit_click()
		_on_cancel_pressed()
	)
	row3.add_child(_cancel_btn)

	var save_btn := UIPalette.make_button("💾 LƯU", &"mint", Vector2(108.0, 36.0), 13)
	save_btn.pressed.connect(func() -> void:
		_emit_click()
		_save_current_draft()
	)
	row3.add_child(save_btn)


func _position_inspector() -> void:
	if _inspector_card == null:
		return
	var sr := _get_safe_rect()
	var panel_w := clampf(sr.size.x - 36.0, 560.0, 820.0)
	var x := sr.position.x + (sr.size.x - panel_w) * 0.5
	_inspector_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_inspector_card.custom_minimum_size = Vector2(panel_w, 0.0)
	_inspector_card.size = Vector2(panel_w, _inspector_card.get_combined_minimum_size().y)
	var y := (sr.position.y + 8.0) if not _panel_at_bottom else (sr.position.y + sr.size.y - _inspector_card.size.y - 8.0)
	_inspector_card.position = Vector2(x, y)


func _get_ctrl_dict(cid: String) -> Dictionary:
	var ctrls: Dictionary = _draft_layout.get("controls", {})
	if ctrls.has(cid) and ctrls[cid] is Dictionary:
		return ctrls[cid] as Dictionary
	return {"nx": 0.5, "ny": 0.5, "scale": 1.0, "opacity": 0.86}


func _refresh_all_positions() -> void:
	if not visible:
		return
	var sr := _get_safe_rect()
	var us := _get_settings()
	var global_sc := clampf(float(us.get("mobile_btn_scale")), 0.80, 1.25) if us != null else 1.0

	for cid: String in _control_nodes.keys():
		var item: _DraggableControlItem = _control_nodes[cid]
		var meta: Dictionary = CONTROL_META[cid]
		var cfg := _get_ctrl_dict(cid)
		var dia := float(meta["base_dia"]) * float(cfg.get("scale", 1.0)) * global_sc
		var cx := sr.position.x + clampf(float(cfg.get("nx", 0.5)), 0.04, 0.96) * sr.size.x
		var cy := sr.position.y + clampf(float(cfg.get("ny", 0.5)), 0.08, 0.94) * sr.size.y
		item.size = Vector2(dia, dia)
		item.position = Vector2(cx - dia * 0.5, cy - dia * 0.5)
		item.preview_opacity = float(cfg.get("opacity", 0.86))
		item.is_selected = (cid == _selected_id)
		if cid == "joystick":
			item.joy_mode = str(cfg.get("mode", "floating"))
		item.queue_redraw()
	_position_inspector()


func _sync_inspector_ui() -> void:
	for s: int in _slot_buttons.keys():
		UIPalette.apply_toggle_style(_slot_buttons[s] as Button, s == _editing_slot, UIPalette.ACCENT_CYAN)
	if _grid_btn != null:
		_grid_btn.text = "⊞ LƯỚI: BẬT" if _snap_enabled else "⊞ LƯỚI: TẮT"
		UIPalette.apply_toggle_style(_grid_btn, _snap_enabled, UIPalette.ACCENT_MINT)

	var meta: Dictionary = CONTROL_META.get(_selected_id, {"title": _selected_id.to_upper()})
	var cfg := _get_ctrl_dict(_selected_id)
	if _selected_lbl != null:
		_selected_lbl.text = "CHỌN: %s" % str(meta["title"])
	if _scale_slider != null:
		var sc := float(cfg.get("scale", 1.0))
		_scale_slider.set_value_no_signal(sc)
		_scale_val_lbl.text = "%d%%" % int(round(sc * 100.0))
	if _opacity_slider != null:
		var op := float(cfg.get("opacity", 0.86))
		_opacity_slider.set_value_no_signal(op)
		_opacity_val_lbl.text = "%d%%" % int(round(op * 100.0))
	if _joy_mode_row != null:
		_joy_mode_row.visible = (_selected_id == "joystick")
		if _joy_mode_row.visible:
			var jm := str(cfg.get("mode", "floating"))
			UIPalette.apply_toggle_style(_joy_float_btn, jm == "floating", UIPalette.ACCENT_CYAN)
			UIPalette.apply_toggle_style(_joy_fixed_btn, jm == "fixed", UIPalette.ACCENT_GOLD)
	_position_inspector()


func _on_control_selected(cid: String) -> void:
	_selected_id = cid
	_confirm_cancel = false
	_refresh_all_positions()
	_sync_inspector_ui()


func _on_control_dragged(cid: String, new_global_center: Vector2) -> void:
	_selected_id = cid
	var sr := _get_safe_rect()
	var nx := clampf((new_global_center.x - sr.position.x) / maxf(1.0, sr.size.x), 0.04, 0.96)
	var ny := clampf((new_global_center.y - sr.position.y) / maxf(1.0, sr.size.y), 0.08, 0.94)
	if _snap_enabled:
		nx = clampf(round(nx / SNAP_STEP_NORM) * SNAP_STEP_NORM, 0.04, 0.96)
		ny = clampf(round(ny / SNAP_STEP_NORM) * SNAP_STEP_NORM, 0.08, 0.94)
	var cfg := _get_ctrl_dict(cid)
	cfg["nx"] = nx
	cfg["ny"] = ny
	_draft_layout["custom"] = true
	_dirty = true
	_confirm_cancel = false
	_refresh_all_positions()
	_sync_inspector_ui()


func _on_scale_changed(val: float) -> void:
	var cfg := _get_ctrl_dict(_selected_id)
	cfg["scale"] = clampf(val, 0.60, 1.60)
	_draft_layout["custom"] = true
	_dirty = true
	_confirm_cancel = false
	_scale_val_lbl.text = "%d%%" % int(round(float(cfg["scale"]) * 100.0))
	_refresh_all_positions()


func _on_opacity_changed(val: float) -> void:
	var cfg := _get_ctrl_dict(_selected_id)
	cfg["opacity"] = clampf(val, 0.25, 1.00)
	_draft_layout["custom"] = true
	_dirty = true
	_confirm_cancel = false
	_opacity_val_lbl.text = "%d%%" % int(round(float(cfg["opacity"]) * 100.0))
	_refresh_all_positions()


func _set_joystick_mode(mode_str: String) -> void:
	var cfg := _get_ctrl_dict("joystick")
	cfg["mode"] = mode_str
	_draft_layout["custom"] = true
	_dirty = true
	_confirm_cancel = false
	_refresh_all_positions()
	_sync_inspector_ui()


func _nudge_selected(delta_px: Vector2) -> void:
	var sr := _get_safe_rect()
	var cfg := _get_ctrl_dict(_selected_id)
	cfg["nx"] = clampf(float(cfg.get("nx", 0.5)) + delta_px.x / maxf(1.0, sr.size.x), 0.04, 0.96)
	cfg["ny"] = clampf(float(cfg.get("ny", 0.5)) + delta_px.y / maxf(1.0, sr.size.y), 0.08, 0.94)
	_draft_layout["custom"] = true
	_dirty = true
	_confirm_cancel = false
	_refresh_all_positions()


func _switch_slot(slot: int) -> void:
	if slot == _editing_slot:
		return
	var us := _get_settings()
	_editing_slot = clampi(slot, 1, 3)
	if us != null:
		_draft_layout = us.call("get_mobile_layout", _editing_slot)
	_dirty = false
	_confirm_cancel = false
	_refresh_all_positions()
	_sync_inspector_ui()
	_show_status("Đang chỉnh sửa Bố cục %d" % _editing_slot, UIPalette.ACCENT_CYAN, 1.8)


func _copy_to_next_slot() -> void:
	var us := _get_settings()
	if us == null:
		return
	var target_slot := (_editing_slot % 3) + 1
	us.call("save_mobile_layout", _editing_slot, _draft_layout, false)
	us.call("copy_mobile_layout", _editing_slot, target_slot)
	_dirty = false
	_show_status("✓ Đã sao chép Bố cục %d → Bố cục %d!" % [_editing_slot, target_slot], UIPalette.ACCENT_MINT, 2.5)


func _reset_current_draft() -> void:
	var us := _get_settings()
	if us != null:
		_draft_layout = us.call("get_default_mobile_layout")
	_dirty = true
	_confirm_cancel = false
	_refresh_all_positions()
	_sync_inspector_ui()
	_show_status("Đã đặt lại mặc định (bấm LƯU để áp dụng)", UIPalette.ACCENT_AMBER, 2.5)


func _save_current_draft() -> void:
	var us := _get_settings()
	if us != null:
		us.call("save_mobile_layout", _editing_slot, _draft_layout, true)
	_dirty = false
	_confirm_cancel = false
	_show_status("✓ Đã lưu & kích hoạt Bố cục %d!" % _editing_slot, UIPalette.ACCENT_MINT, 2.0)
	layout_saved.emit(_editing_slot)


func _on_cancel_pressed() -> void:
	if _dirty and not _confirm_cancel:
		_confirm_cancel = true
		_show_status("Bạn có thay đổi chưa lưu! Bấm HỦY lần nữa để thoát không lưu.", UIPalette.ACCENT_CORAL, 3.0)
		return
	close_editor()


func _draw() -> void:
	# Dreamy pastel dim background
	draw_rect(Rect2(Vector2.ZERO, size), UIPalette.DIM_PASTEL, true)
	var sr := _get_safe_rect()
	# Subtle Safe Area boundary border
	draw_rect(sr, Color(0.22, 0.88, 1.0, 0.22), false, 1.5)
	# Optional Snap Grid
	if _snap_enabled:
		var grid_col := Color(1.0, 1.0, 1.0, 0.10)
		var steps := int(round(1.0 / SNAP_STEP_NORM))
		for i: int in range(1, steps):
			var frac := float(i) * SNAP_STEP_NORM
			var gx := sr.position.x + frac * sr.size.x
			var gy := sr.position.y + frac * sr.size.y
			draw_line(Vector2(gx, sr.position.y), Vector2(gx, sr.position.y + sr.size.y), grid_col, 1.0)
			draw_line(Vector2(sr.position.x, gy), Vector2(sr.position.x + sr.size.x, gy), grid_col, 1.0)
