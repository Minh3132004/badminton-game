class_name AuthModal
extends Control

# Clean Account Login / Register / Profile Management Modal (shared by TitleScreen, OnlineLobby & Settings!)
signal closed
signal auth_succeeded

var _tab_row: HBoxContainer
var _tab_login_btn: Button
var _tab_reg_btn: Button
var _guest_form: VBoxContainer
var _logged_view: VBoxContainer

var _title_lbl: Label
var _sub_lbl: Label
var _user_edit: LineEdit
var _pass_edit: LineEdit
var _name_row: VBoxContainer
var _display_edit: LineEdit
var _err_lbl: Label
var _submit_btn: Button

# Logged-in controls
var _acc_rank_icon: TextureRect
var _acc_badge_lbl: Label
var _acc_stats_lbl: Label
var _acc_name_edit: LineEdit
var _pw_box: VBoxContainer
var _old_pw_edit: LineEdit
var _new_pw_edit: LineEdit
var _acc_msg_lbl: Label

var _mode: String = "login" # "login" | "register"
var _custom_hint: String = ""
var _busy: bool = false
var _kb_margin: MarginContainer
var _last_kb_h: int = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	_refresh_view()


func _process(_delta: float) -> void:
	# Push Auth modal cleanly above Mobile Virtual Keyboard (zero Desktop PC impact since kb_h == 0!)
	if not visible or not PlatformProfile.is_mobile() or _kb_margin == null or DisplayServer.get_name() == "headless":
		return
	var kb_px := DisplayServer.virtual_keyboard_get_height()
	if kb_px == _last_kb_h:
		return
	_last_kb_h = kb_px
	var vp := get_viewport()
	var win_h := maxf(1.0, float(DisplayServer.window_get_size().y))
	var vp_h := vp.get_visible_rect().size.y if vp != null else 720.0
	var kb_logical := int(clampf(float(kb_px) * (vp_h / win_h), 0.0, vp_h * 0.62))
	_kb_margin.add_theme_constant_override("margin_bottom", kb_logical + 12)


func open_modal(initial_tab: String = "login", custom_hint: String = "") -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mode = initial_tab if initial_tab in ["login", "register"] else "login"
	_custom_hint = custom_hint
	_set_error("")
	_set_acc_msg("", UIPalette.ACCENT_MINT)
	if _pw_box != null:
		_pw_box.visible = false
	_refresh_view()
	visible = true


func close_modal() -> void:
	visible = false
	closed.emit()


func _emit_click() -> void:
	var bus := get_node_or_null("/root/GameBus")
	if bus != null:
		bus.ui_clicked.emit()


func _ps() -> Node:
	return get_node_or_null("/root/ProfileStore")


func _make_input(placeholder: String, is_secret: bool = false, max_len: int = 32) -> LineEdit:
	var is_mob := PlatformProfile.is_mobile()
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.secret = is_secret
	le.max_length = max_len
	le.custom_minimum_size = Vector2(0.0, 46.0 if is_mob else 40.0)
	le.add_theme_font_override("font", UIPalette.FONT_BOLD)
	le.add_theme_font_size_override("font_size", 15 if is_mob else 14)
	le.add_theme_color_override("font_color", UIPalette.TEXT_PRIMARY)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.09, 0.16, 0.92)
	st.set_corner_radius_all(11)
	st.set_border_width_all(1)
	st.border_color = Color(0.24, 0.88, 1.0, 0.40)
	st.content_margin_left = 12
	st.content_margin_right = 12
	le.add_theme_stylebox_override("normal", st)
	var st_f := st.duplicate() as StyleBoxFlat
	st_f.border_color = UIPalette.ACCENT_CYAN
	st_f.set_border_width_all(2)
	le.add_theme_stylebox_override("focus", st_f)
	return le


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.05, 0.11, 0.72)
	add_child(dim)

	var is_mob := PlatformProfile.is_mobile()
	_kb_margin = MarginContainer.new()
	_kb_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_kb_margin.add_theme_constant_override("margin_left", 16 if is_mob else 0)
	_kb_margin.add_theme_constant_override("margin_right", 16 if is_mob else 0)
	_kb_margin.add_theme_constant_override("margin_top", 12 if is_mob else 0)
	_kb_margin.add_theme_constant_override("margin_bottom", 12 if is_mob else 0)
	add_child(_kb_margin)

	var scroll_host: Control = _kb_margin
	if is_mob:
		var sc := ScrollContainer.new()
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		UIPalette.configure_touch_scroll(sc)
		_kb_margin.add_child(sc)
		var sc_wrap := CenterContainer.new()
		sc_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.add_child(sc_wrap)
		scroll_host = sc_wrap
	else:
		var center := CenterContainer.new()
		center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		center.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_kb_margin.add_child(center)
		scroll_host = center

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(450.0 if is_mob else 430.0, 0.0)
	card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.22, 0.88, 1.0, 0.62), 22))
	UIPalette.make_scroll_card_pass(card)
	scroll_host.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 24)
	pad.add_theme_constant_override("margin_right", 24)
	pad.add_theme_constant_override("margin_top", 20)
	pad.add_theme_constant_override("margin_bottom", 20)
	card.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 11)
	pad.add_child(v)

	# Header
	var head := HBoxContainer.new()
	v.add_child(head)
	_title_lbl = UIPalette.make_label("TÀI KHOẢN NGƯỜI CHƠI", 20, UIPalette.TEXT_PRIMARY, &"extrabold")
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title_lbl)

	var close_btn := UIPalette.make_button("✕", &"glass", Vector2(38.0, 36.0), 15)
	close_btn.pressed.connect(func() -> void:
		_emit_click()
		close_modal()
	)
	head.add_child(close_btn)

	_sub_lbl = UIPalette.make_label("", 11, UIPalette.TEXT_MUTED, &"medium")
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_lbl.visible = false
	v.add_child(_sub_lbl)

	# --- GUEST MODE: LOGIN / REGISTER TABS & FORM ---
	_guest_form = VBoxContainer.new()
	_guest_form.add_theme_constant_override("separation", 10)
	v.add_child(_guest_form)

	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 8)
	_guest_form.add_child(_tab_row)

	_tab_login_btn = UIPalette.make_button("ĐĂNG NHẬP", &"glass", Vector2(0.0, 38.0), 13)
	_tab_login_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_login_btn.pressed.connect(func() -> void:
		_emit_click()
		_mode = "login"
		_set_error("")
		_refresh_view()
	)
	_tab_row.add_child(_tab_login_btn)

	_tab_reg_btn = UIPalette.make_button("ĐĂNG KÝ MỚI", &"glass", Vector2(0.0, 38.0), 13)
	_tab_reg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_reg_btn.pressed.connect(func() -> void:
		_emit_click()
		_mode = "register"
		_set_error("")
		_refresh_view()
	)
	_tab_row.add_child(_tab_reg_btn)

	var u_box := VBoxContainer.new()
	u_box.add_theme_constant_override("separation", 4)
	u_box.add_child(UIPalette.make_label("Tên đăng nhập", 11, UIPalette.ACCENT_CYAN, &"extrabold"))
	_user_edit = _make_input("vd: minh_pro", false, 20)
	_user_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	u_box.add_child(_user_edit)
	_guest_form.add_child(u_box)

	var p_box := VBoxContainer.new()
	p_box.add_theme_constant_override("separation", 4)
	p_box.add_child(UIPalette.make_label("Mật khẩu", 11, UIPalette.ACCENT_CYAN, &"extrabold"))
	_pass_edit = _make_input("••••••", true, 64)
	_pass_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	p_box.add_child(_pass_edit)
	_guest_form.add_child(p_box)

	_name_row = VBoxContainer.new()
	_name_row.add_theme_constant_override("separation", 4)
	_name_row.add_child(UIPalette.make_label("Tên hiển thị", 11, UIPalette.ACCENT_MINT, &"extrabold"))
	_display_edit = _make_input("vd: Minh Pro", false, 18)
	_display_edit.text_submitted.connect(func(_t: String) -> void: _on_submit_pressed())
	_name_row.add_child(_display_edit)
	_guest_form.add_child(_name_row)

	_err_lbl = UIPalette.make_label("", 12, UIPalette.ACCENT_CORAL, &"bold")
	_err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_err_lbl.visible = false
	_guest_form.add_child(_err_lbl)

	_submit_btn = UIPalette.make_button("ĐĂNG NHẬP", &"mint", Vector2(0.0, 46.0), 15)
	_submit_btn.pressed.connect(_on_submit_pressed)
	_guest_form.add_child(_submit_btn)

	var guest_btn := UIPalette.make_button("Tiếp tục chơi dạng Khách", &"glass", Vector2(0.0, 36.0), 12)
	guest_btn.pressed.connect(func() -> void:
		_emit_click()
		close_modal()
	)
	_guest_form.add_child(guest_btn)

	# --- LOGGED-IN ACCOUNT VIEW ---
	_logged_view = VBoxContainer.new()
	_logged_view.add_theme_constant_override("separation", 10)
	_logged_view.visible = false
	v.add_child(_logged_view)

	var info_card := PanelContainer.new()
	info_card.add_theme_stylebox_override("panel", UIPalette.make_pill_box(Color(0.08, 0.16, 0.28, 0.90), UIPalette.ACCENT_MINT, 14))
	_logged_view.add_child(info_card)
	var ip := MarginContainer.new()
	ip.add_theme_constant_override("margin_left", 14)
	ip.add_theme_constant_override("margin_right", 14)
	ip.add_theme_constant_override("margin_top", 10)
	ip.add_theme_constant_override("margin_bottom", 10)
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
	iv.add_theme_constant_override("separation", 4)
	irow.add_child(iv)
	_acc_badge_lbl = UIPalette.make_label("👤 @username", 16, UIPalette.ACCENT_MINT, &"extrabold")
	_acc_stats_lbl = UIPalette.make_label("1000 điểm • LV.1 • 1500 XU", 12, UIPalette.TEXT_MUTED, &"bold")
	iv.add_child(_acc_badge_lbl)
	iv.add_child(_acc_stats_lbl)

	var dn_row := HBoxContainer.new()
	dn_row.add_theme_constant_override("separation", 8)
	_logged_view.add_child(dn_row)
	_acc_name_edit = _make_input("Tên hiển thị...", false, 18)
	_acc_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dn_row.add_child(_acc_name_edit)
	var save_dn := UIPalette.make_button("LƯU TÊN", &"primary", Vector2(96.0, 40.0), 12)
	save_dn.pressed.connect(func() -> void:
		_emit_click()
		var clean := _acc_name_edit.text.strip_edges()
		var ps := _ps()
		if clean != "" and ps != null:
			ps.call("set_display_name", clean)
			_set_acc_msg("Đã cập nhật tên hiển thị!", UIPalette.ACCENT_MINT)
	)
	dn_row.add_child(save_dn)

	var toggle_pw := UIPalette.make_button("🔑 ĐỔI MẬT KHẨU", &"glass", Vector2(0.0, 38.0), 12)
	toggle_pw.pressed.connect(func() -> void:
		_emit_click()
		_pw_box.visible = not _pw_box.visible
	)
	_logged_view.add_child(toggle_pw)

	_pw_box = VBoxContainer.new()
	_pw_box.add_theme_constant_override("separation", 6)
	_pw_box.visible = false
	_logged_view.add_child(_pw_box)
	_old_pw_edit = _make_input("Mật khẩu hiện tại", true, 64)
	_new_pw_edit = _make_input("Mật khẩu mới (>= 6 ký tự)", true, 64)
	var do_pw := UIPalette.make_button("XÁC NHẬN ĐỔI MẬT KHẨU", &"amber", Vector2(0.0, 38.0), 12)
	do_pw.pressed.connect(_on_change_pw_pressed)
	_pw_box.add_child(_old_pw_edit)
	_pw_box.add_child(_new_pw_edit)
	_pw_box.add_child(do_pw)

	_acc_msg_lbl = UIPalette.make_label("", 12, UIPalette.ACCENT_MINT, &"bold")
	_acc_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_acc_msg_lbl.visible = false
	_logged_view.add_child(_acc_msg_lbl)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	_logged_view.add_child(foot)
	var logout_btn := UIPalette.make_button("ĐĂNG XUẤT", &"festive", Vector2(0.0, 42.0), 13)
	logout_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	logout_btn.pressed.connect(_on_logout_pressed)
	foot.add_child(logout_btn)

	var done_btn := UIPalette.make_button("ĐÓNG", &"glass", Vector2(110.0, 42.0), 13)
	done_btn.pressed.connect(func() -> void:
		_emit_click()
		close_modal()
	)
	foot.add_child(done_btn)


func _refresh_view() -> void:
	if _guest_form == null or _logged_view == null:
		return
	var ps := _ps()
	var logged := ps != null and bool(ps.get("is_logged_in"))
	_guest_form.visible = not logged
	_logged_view.visible = logged

	if logged:
		_title_lbl.text = "QUẢN LÝ TÀI KHOẢN"
		_sub_lbl.visible = false
		var role_tag := "  [ADMIN]" if str(ps.get("account_role")) == "admin" else ""
		_acc_badge_lbl.text = "✓ @%s%s" % [str(ps.get("username")), role_tag]
		var pdata: Dictionary = ps.get("data") if ps.get("data") is Dictionary else {}
		var mmr := int(pdata.get("mmr", 1000))
		var tier: Dictionary = ps.call("get_rank_tier", mmr)
		_acc_stats_lbl.text = "%s (%d điểm)  •  LV.%d  •  %d XU" % [
			str(tier["name"]),
			mmr,
			int(pdata.get("level", 1)),
			int(pdata.get("coins", 0)),
		]
		if _acc_rank_icon != null:
			var ipath := str(tier.get("icon", ""))
			if ipath != "" and ResourceLoader.exists(ipath):
				_acc_rank_icon.texture = load(ipath) as Texture2D
				_acc_rank_icon.visible = true
			else:
				_acc_rank_icon.visible = false
		_acc_name_edit.text = str(pdata.get("display_name", ""))
	else:
		_title_lbl.text = "ĐĂNG NHẬP" if _mode == "login" else "TẠO TÀI KHOẢN MỚI"
		if _custom_hint != "":
			_sub_lbl.visible = true
			_sub_lbl.text = _custom_hint
			_sub_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_GOLD)
		else:
			_sub_lbl.visible = false
		UIPalette.apply_toggle_style(_tab_login_btn, _mode == "login", UIPalette.ACCENT_CYAN)
		UIPalette.apply_toggle_style(_tab_reg_btn, _mode == "register", UIPalette.ACCENT_MINT)
		_name_row.visible = _mode == "register"
		if _mode == "register" and _display_edit.text.strip_edges() == "" and ps != null:
			var pdata2: Dictionary = ps.get("data") if ps.get("data") is Dictionary else {}
			_display_edit.text = str(pdata2.get("display_name", ""))
		_submit_btn.text = "ĐĂNG NHẬP" if _mode == "login" else "ĐĂNG KÝ & LIÊN KẾT"


func _set_error(msg: String) -> void:
	if _err_lbl == null:
		return
	_err_lbl.text = msg
	_err_lbl.visible = msg != ""


func _set_acc_msg(msg: String, col: Color) -> void:
	if _acc_msg_lbl == null:
		return
	_acc_msg_lbl.text = msg
	_acc_msg_lbl.add_theme_color_override("font_color", col)
	_acc_msg_lbl.visible = msg != ""


func _on_submit_pressed() -> void:
	if _busy:
		return
	_emit_click()
	var u := _user_edit.text.strip_edges()
	var pw := _pass_edit.text
	if u.length() < 3:
		_set_error("Tên đăng nhập phải có ít nhất 3 ký tự.")
		return
	if pw.length() < (6 if _mode == "register" else 1):
		_set_error("Mật khẩu phải có ít nhất 6 ký tự.")
		return

	_busy = true
	_submit_btn.disabled = true
	_submit_btn.text = "⏳ ĐANG XỬ LÝ..."
	_set_error("")

	var ps := _ps()
	if ps == null:
		_busy = false
		_submit_btn.disabled = false
		_set_error("Hệ thống hồ sơ chưa sẵn sàng.")
		return

	var res: Dictionary
	if _mode == "register":
		res = await ps.call("register_account", u, pw, _display_edit.text.strip_edges())
	else:
		res = await ps.call("login_account", u, pw)

	_busy = false
	if not is_inside_tree():
		return
	_submit_btn.disabled = false
	if bool(res.get("ok", false)):
		_pass_edit.text = ""
		auth_succeeded.emit()
		close_modal()
	else:
		_submit_btn.text = "ĐĂNG NHẬP" if _mode == "login" else "ĐĂNG KÝ & LIÊN KẾT"
		_set_error(str(res.get("error", "Không thể xác thực tài khoản.")))


func _on_change_pw_pressed() -> void:
	if _busy:
		return
	_emit_click()
	if _new_pw_edit.text.length() < 6:
		_set_acc_msg("Mật khẩu mới phải có ít nhất 6 ký tự.", UIPalette.ACCENT_CORAL)
		return
	var ps := _ps()
	if ps == null:
		return
	_busy = true
	var res: Dictionary = await ps.call("change_password", _old_pw_edit.text, _new_pw_edit.text)
	_busy = false
	if not is_inside_tree():
		return
	if bool(res.get("ok", false)):
		_old_pw_edit.text = ""
		_new_pw_edit.text = ""
		_pw_box.visible = false
		_set_acc_msg("✓ Đổi mật khẩu thành công!", UIPalette.ACCENT_MINT)
	else:
		_set_acc_msg(str(res.get("error", "Đổi mật khẩu thất bại.")), UIPalette.ACCENT_CORAL)


func _on_logout_pressed() -> void:
	if _busy:
		return
	_emit_click()
	var ps := _ps()
	if ps == null:
		return
	_busy = true
	await ps.call("logout_account", false)
	_busy = false
	if is_inside_tree():
		_refresh_view()
