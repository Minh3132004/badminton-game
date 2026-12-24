class_name OnlineLobbyScreen
extends Control

# Universal Cross-Platform Online PvP Hub:
# - Tab 1: GLOBAL CLOUD ONLINE (WebSocket ws:///wss:// -> works on ALL networks: 4G/5G, CGNAT, Wi-Fi & ALL devices: PC, Mobile, Web!)
#     * 1-Click Global Quick-Match (1v1 / 2v2 auto-pairing)
#     * 6-Char Room Codes (Create Public/Private + Copy Code + Join by Code)
#     * Live Global Public Rooms Browser
# - Tab 2: DIRECT LAN / IP (ENet UDP 60Hz + LAN Auto-Discovery for local Wi-Fi without Internet)

var _backdrop: MenuBackdrop3D
var _sub_vp: SubViewport
var _root_margin: MarginContainer
var _status_lbl: Label
var _ping_lbl: Label
var _auth_btn: Button
var _auth_modal: AuthModal

var _nav_bar: HBoxContainer
var _tab_cloud_btn: Button
var _tab_lan_btn: Button
var _active_tab: String = "cloud"

# Mobile-only spacious sub-tabs (so Casual & Room panels get 100% width instead of cramped 2-column split!)
var _mob_casual_tabs: HBoxContainer
var _mob_casual_play_btn: Button
var _mob_casual_rooms_btn: Button
var _mob_casual_tab: String = "play"
var _casual_left_card: PanelContainer
var _casual_right_card: PanelContainer
var _mob_room_tabs: HBoxContainer
var _mob_room_roster_btn: Button
var _mob_room_chat_btn: Button
var _mob_room_tab: String = "roster"
var _mob_chat_unread: int = 0
var _room_left_card: PanelContainer
var _room_chat_card: PanelContainer
var _last_kb_h: int = -1

var _cloud_view: VBoxContainer
var _lan_view: HBoxContainer
var _room_view: HBoxContainer

# Cloud View Controls
var _cloud_dot_lbl: Label
var _cloud_ranked: bool = false
var _btn_type_casual: Button
var _btn_type_ranked: Button
var _casual_cols: HBoxContainer
var _ranked_view: CenterContainer
var _ranked_icon: TextureRect
var _ranked_tier_lbl: Label
var _ranked_pts_lbl: Label
var _rk_1v1_btn: Button
var _rk_2v2_btn: Button
var _create_c_btn: Button
var _qm_1v1_btn: Button
var _qm_2v2_btn: Button
var _qm_coop_btn: Button
var _qm_panel: PanelContainer
var _qm_lbl: Label
var _qm_elapsed: float = 0.0
var _qm_is_ranked: bool = false

var _c_name_edit: LineEdit
var _c_mode_idx: int = 0
var _c_court_idx: int = 0
var _c_pts_idx: int = 1
var _c_ai_idx: int = 1
var _c_public: bool = true
var _c_mode_btn: Button
var _c_court_btn: Button
var _c_pts_btn: Button
var _c_ai_btn: Button
var _c_pub_btn: Button
var _c_code_edit: LineEdit
var _cloud_rooms_box: VBoxContainer

# LAN View Controls
var _host_name_edit: LineEdit
var _host_port_edit: LineEdit
var _host_mode_idx: int = 0
var _host_court_idx: int = 0
var _host_pts_idx: int = 1
var _host_ai_idx: int = 1
var _host_mode_btn: Button
var _host_court_btn: Button
var _host_pts_btn: Button
var _host_ai_btn: Button
var _join_ip_edit: LineEdit
var _join_port_edit: LineEdit
var _lan_list_box: VBoxContainer

# Active Room Controls (shared seamlessly by Cloud WS & LAN ENet!)
var _room_title_lbl: Label
var _room_code_lbl: Label
var _copy_code_btn: Button
var _copy_link_btn: Button
var _pending_invite_code: String = ""
var _room_mode_btn: Button
var _room_court_btn: Button
var _room_pts_btn: Button
var _room_ai_btn: Button
var _roster_box: VBoxContainer
var _ready_btn: Button
var _start_btn: Button
var _spec_hint_lbl: Label
var _chat_log: VBoxContainer
var _chat_scroll: ScrollContainer
var _chat_input: LineEdit

const MODES: Array[String] = ["1v1", "2v2", "2v2_coop"]
const AI_DIFFS: Array[String] = ["easy", "normal", "pro"]
const POINTS: Array[int] = [7, 11, 21]


static func _mode_label(mode_id: String) -> String:
	match mode_id:
		"2v2_coop":
			return "2P vs 2 MÁY"
		"2v2":
			return "2v2"
		_:
			return "1v1"


static func _ai_diff_label(diff: String) -> String:
	match diff:
		"easy":
			return "MÁY DỄ"
		"pro":
			return "MÁY CAO THỦ"
		_:
			return "MÁY TRUNG BÌNH"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_layout()
	_connect_signals()
	if not PlatformProfile.is_web():
		OnlineManager.start_lan_scan()
	else:
		_pending_invite_code = str(JavaScriptBridge.eval("window.__bpGetRoomQuery ? window.__bpGetRoomQuery() : ''")).strip_edges().to_upper()

	# If returning from an online match, keep existing room open; otherwise auto-connect to Global Cloud Server!
	if OnlineManager.is_in_room():
		_refresh_view_mode()
	elif not OnlineManager.is_cloud_connected() and OnlineManager.transport != OnlineManager.Transport.LAN_ENET:
		OnlineManager.connect_cloud(UserSettings.online_relay_url)
	else:
		OnlineManager.cloud_refresh_rooms()
		_refresh_view_mode()
		_try_consume_invite_code()

	_refresh_hero_preview()
	_refresh_lan_list(OnlineManager.discovered_lan_rooms.values())
	_refresh_cloud_rooms(OnlineManager.cloud_public_rooms, OnlineManager.cloud_online_count)
	if PlatformProfile.is_mobile():
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(_apply_mobile_safe_area):
			vp.size_changed.connect(_apply_mobile_safe_area)
		_apply_mobile_safe_area()


func _apply_mobile_safe_area() -> void:
	if not PlatformProfile.is_mobile() or _root_margin == null:
		return
	var ins := PlatformProfile.get_safe_insets(get_viewport())
	var kb_extra := 0
	if _last_kb_h > 0:
		var vp := get_viewport()
		var win_h := maxf(1.0, float(DisplayServer.window_get_size().y))
		var vp_h := vp.get_visible_rect().size.y if vp != null else 720.0
		kb_extra = int(clampf(float(_last_kb_h) * (vp_h / win_h), 0.0, vp_h * 0.55))
	_root_margin.add_theme_constant_override("margin_left", int(16.0 + float(ins.get("left", 0.0))))
	_root_margin.add_theme_constant_override("margin_right", int(16.0 + float(ins.get("right", 0.0))))
	_root_margin.add_theme_constant_override("margin_top", int(12.0 + float(ins.get("top", 0.0))))
	_root_margin.add_theme_constant_override("margin_bottom", int(12.0 + float(ins.get("bottom", 0.0))) + kb_extra)


func _exit_tree() -> void:
	OnlineManager.stop_lan_scan()
	_disconnect_signals()
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_apply_mobile_safe_area):
		vp.size_changed.disconnect(_apply_mobile_safe_area)


func _process(delta: float) -> void:
	if OnlineManager.is_quickmatching and _qm_lbl != null:
		_qm_elapsed += delta
		var secs := int(_qm_elapsed)
		var q_tag := "Xếp Hạng" if _qm_is_ranked else "Đấu Thường"
		_qm_lbl.text = "🔍 Đang tìm đối thủ %s... (%02d:%02d)" % [q_tag, secs / 60, secs % 60]
	if PlatformProfile.is_mobile() and DisplayServer.get_name() != "headless":
		var kb_h := DisplayServer.virtual_keyboard_get_height()
		if kb_h != _last_kb_h:
			_last_kb_h = kb_h
			_apply_mobile_safe_area()


func _connect_signals() -> void:
	OnlineManager.connection_state_changed.connect(_on_conn_state)
	OnlineManager.cloud_status_changed.connect(_on_cloud_status)
	OnlineManager.cloud_rooms_updated.connect(_refresh_cloud_rooms)
	OnlineManager.quickmatch_status_changed.connect(_on_quickmatch_status)
	OnlineManager.roster_updated.connect(_on_roster_updated)
	OnlineManager.room_settings_updated.connect(_on_room_settings_updated)
	OnlineManager.chat_received.connect(_on_chat_received)
	OnlineManager.lan_rooms_updated.connect(_refresh_lan_list)
	OnlineManager.match_launch_received.connect(_on_match_launch)
	OnlineManager.ping_updated.connect(_on_ping_updated)
	ProfileStore.auth_state_changed.connect(_on_auth_state_changed)


func _disconnect_signals() -> void:
	if ProfileStore.auth_state_changed.is_connected(_on_auth_state_changed):
		ProfileStore.auth_state_changed.disconnect(_on_auth_state_changed)
	if OnlineManager.connection_state_changed.is_connected(_on_conn_state):
		OnlineManager.connection_state_changed.disconnect(_on_conn_state)
	if OnlineManager.cloud_status_changed.is_connected(_on_cloud_status):
		OnlineManager.cloud_status_changed.disconnect(_on_cloud_status)
	if OnlineManager.cloud_rooms_updated.is_connected(_refresh_cloud_rooms):
		OnlineManager.cloud_rooms_updated.disconnect(_refresh_cloud_rooms)
	if OnlineManager.quickmatch_status_changed.is_connected(_on_quickmatch_status):
		OnlineManager.quickmatch_status_changed.disconnect(_on_quickmatch_status)
	if OnlineManager.roster_updated.is_connected(_on_roster_updated):
		OnlineManager.roster_updated.disconnect(_on_roster_updated)
	if OnlineManager.room_settings_updated.is_connected(_on_room_settings_updated):
		OnlineManager.room_settings_updated.disconnect(_on_room_settings_updated)
	if OnlineManager.chat_received.is_connected(_on_chat_received):
		OnlineManager.chat_received.disconnect(_on_chat_received)
	if OnlineManager.lan_rooms_updated.is_connected(_refresh_lan_list):
		OnlineManager.lan_rooms_updated.disconnect(_refresh_lan_list)
	if OnlineManager.match_launch_received.is_connected(_on_match_launch):
		OnlineManager.match_launch_received.disconnect(_on_match_launch)
	if OnlineManager.ping_updated.is_connected(_on_ping_updated):
		OnlineManager.ping_updated.disconnect(_on_ping_updated)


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
	dim.color = Color(0.03, 0.05, 0.11, 0.62)
	add_child(dim)

	var snow := FestiveSnowOverlay.new()
	snow.set_festive_enabled(ProfileStore.get_equipped_court_id() == "christmas_concert")
	add_child(snow)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.add_theme_constant_override("margin_left", 16 if is_mob else 28)
	_root_margin.add_theme_constant_override("margin_right", 16 if is_mob else 28)
	_root_margin.add_theme_constant_override("margin_top", 12 if is_mob else 18)
	_root_margin.add_theme_constant_override("margin_bottom", 12 if is_mob else 18)
	add_child(_root_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10 if is_mob else 12)
	_root_margin.add_child(root_v)

	# --- Clean Top Header Bar ---
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10 if is_mob else 12)
	root_v.add_child(top)

	var back_btn := UIPalette.make_button("← SẢNH", &"glass", Vector2(108.0, 44.0) if is_mob else Vector2(104.0, 40.0), 13)
	back_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		OnlineManager.disconnect_all()
		GameBus.request_return_to_title.emit()
	)
	top.add_child(back_btn)

	top.add_child(UIPalette.make_icon_rect(&"online_pvp", 36.0))

	var header_box := VBoxContainer.new()
	header_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_box.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(header_box)

	header_box.add_child(UIPalette.make_label("ĐẤU ONLINE", 22, UIPalette.TEXT_PRIMARY, &"extrabold"))
	_status_lbl = UIPalette.make_label("Đang kết nối máy chủ...", 12, UIPalette.TEXT_MUTED, &"medium")
	header_box.add_child(_status_lbl)

	var status_pill := PanelContainer.new()
	status_pill.add_theme_stylebox_override("panel", UIPalette.make_pill_box(Color(0.05, 0.08, 0.15, 0.88), Color(1.0, 1.0, 1.0, 0.14), 14))
	top.add_child(status_pill)
	var st_pad := MarginContainer.new()
	st_pad.add_theme_constant_override("margin_left", 12)
	st_pad.add_theme_constant_override("margin_right", 12)
	st_pad.add_theme_constant_override("margin_top", 6)
	st_pad.add_theme_constant_override("margin_bottom", 6)
	status_pill.add_child(st_pad)
	var st_row := HBoxContainer.new()
	st_row.add_theme_constant_override("separation", 10)
	st_pad.add_child(st_row)

	_cloud_dot_lbl = UIPalette.make_label("🟡 Đang kết nối", 12, UIPalette.ACCENT_AMBER, &"extrabold")
	st_row.add_child(_cloud_dot_lbl)

	_ping_lbl = UIPalette.make_label("-- ms", 12, UIPalette.ACCENT_MINT, &"extrabold")
	_ping_lbl.visible = false
	st_row.add_child(_ping_lbl)

	_auth_btn = UIPalette.make_button("🔐 ĐĂNG NHẬP", &"glass", Vector2(130.0, 38.0), 12)
	_auth_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if _auth_modal != null:
			_auth_modal.open_modal("login")
	)
	top.add_child(_auth_btn)
	_refresh_auth_btn()

	# --- Clean Transport Switch Tabs ---
	_nav_bar = HBoxContainer.new()
	_nav_bar.add_theme_constant_override("separation", 10)
	root_v.add_child(_nav_bar)

	_tab_cloud_btn = UIPalette.make_button("🌐 ONLINE", &"glass", Vector2(0.0, 38.0), 13)
	_tab_cloud_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_cloud_btn.pressed.connect(func() -> void: _switch_tab("cloud"))
	_nav_bar.add_child(_tab_cloud_btn)

	_tab_lan_btn = UIPalette.make_button("📡 MẠNG LAN", &"glass", Vector2(0.0, 38.0), 13)
	_tab_lan_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_lan_btn.visible = not PlatformProfile.is_web()
	_tab_lan_btn.pressed.connect(func() -> void: _switch_tab("lan"))
	_nav_bar.add_child(_tab_lan_btn)
	UIPalette.apply_toggle_style(_tab_cloud_btn, true, UIPalette.ACCENT_CYAN)
	UIPalette.apply_toggle_style(_tab_lan_btn, false, UIPalette.ACCENT_CYAN)

	# --- 1. Global Cloud Browser View ---
	_cloud_view = VBoxContainer.new()
	_cloud_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cloud_view.add_theme_constant_override("separation", 12)
	root_v.add_child(_cloud_view)
	_build_cloud_view()

	# --- 2. Direct LAN View ---
	_lan_view = HBoxContainer.new()
	_lan_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lan_view.add_theme_constant_override("separation", 16)
	_lan_view.visible = false
	root_v.add_child(_lan_view)
	_build_lan_host_card()
	_build_lan_join_card()

	# --- 3. Active Room View (Cloud & LAN Unified!) ---
	if is_mob:
		_mob_room_tabs = HBoxContainer.new()
		_mob_room_tabs.add_theme_constant_override("separation", 8)
		_mob_room_tabs.visible = false
		root_v.add_child(_mob_room_tabs)
		_mob_room_roster_btn = UIPalette.make_button("👥 ĐỘI HÌNH & CÀI ĐẶT", &"glass", Vector2(0.0, 42.0), 13)
		_mob_room_roster_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mob_room_roster_btn.pressed.connect(func() -> void: _switch_mobile_room_tab("roster"))
		_mob_room_tabs.add_child(_mob_room_roster_btn)
		_mob_room_chat_btn = UIPalette.make_button("💬 TRÒ CHUYỆN", &"glass", Vector2(0.0, 42.0), 13)
		_mob_room_chat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mob_room_chat_btn.pressed.connect(func() -> void: _switch_mobile_room_tab("chat"))
		_mob_room_tabs.add_child(_mob_room_chat_btn)

	_room_view = HBoxContainer.new()
	_room_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_room_view.add_theme_constant_override("separation", 16)
	_room_view.visible = false
	root_v.add_child(_room_view)
	_build_room_left_panel()
	_build_room_chat_panel()
	if is_mob:
		_apply_mobile_room_tab()

	_auth_modal = AuthModal.new()
	_auth_modal.auth_succeeded.connect(_refresh_auth_btn)
	_auth_modal.closed.connect(_refresh_auth_btn)
	add_child(_auth_modal)


func _on_auth_state_changed(logged_in: bool, _uname: String) -> void:
	_refresh_auth_btn()
	_refresh_match_type_ui()
	if not logged_in and OnlineManager.transport == OnlineManager.Transport.CLOUD_WS:
		if OnlineManager.is_quickmatching:
			OnlineManager.cloud_cancel_quickmatch()
		if OnlineManager.is_in_room():
			OnlineManager.cloud_leave_room()
		_refresh_view_mode()


func _refresh_auth_btn() -> void:
	if _auth_btn == null:
		return
	if ProfileStore.is_logged_in:
		_auth_btn.text = "✓ @" + ProfileStore.username
		UIPalette.apply_toggle_style(_auth_btn, true, UIPalette.ACCENT_MINT)
	else:
		_auth_btn.text = "🔐 ĐĂNG NHẬP"
		UIPalette.apply_toggle_style(_auth_btn, false, UIPalette.ACCENT_CYAN)


func _build_cloud_view() -> void:
	# Quick-Match Live Searching Banner (hidden unless searching)
	_qm_panel = PanelContainer.new()
	_qm_panel.add_theme_stylebox_override("panel", UIPalette.make_glass_card(UIPalette.ACCENT_AMBER, 14))
	_qm_panel.visible = false
	_cloud_view.add_child(_qm_panel)
	var qp := MarginContainer.new()
	qp.add_theme_constant_override("margin_left", 16)
	qp.add_theme_constant_override("margin_right", 16)
	qp.add_theme_constant_override("margin_top", 8)
	qp.add_theme_constant_override("margin_bottom", 8)
	_qm_panel.add_child(qp)
	var qr := HBoxContainer.new()
	qr.add_theme_constant_override("separation", 12)
	qp.add_child(qr)
	_qm_lbl = UIPalette.make_label("🔍 Đang tìm đối thủ Toàn Cầu... (00:00)", 14, UIPalette.ACCENT_AMBER, &"extrabold")
	_qm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qr.add_child(_qm_lbl)
	var cancel_qm := UIPalette.make_button("✕ HỦY TÌM", &"glass", Vector2(110.0, 34.0), 12)
	cancel_qm.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		OnlineManager.cloud_cancel_quickmatch()
	)
	qr.add_child(cancel_qm)

	# Match Type Switcher: ĐẤU THƯỜNG (Casual) vs ĐẤU XẾP HẠNG (Ranked)!
	var t_row := HBoxContainer.new()
	t_row.add_theme_constant_override("separation", 10)
	_cloud_view.add_child(t_row)

	_btn_type_casual = UIPalette.make_button("🎮 ĐẤU THƯỜNG", &"glass", Vector2(0.0, 40.0), 13)
	_btn_type_casual.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_type_casual.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_set_cloud_ranked(false)
	)
	t_row.add_child(_btn_type_casual)

	_btn_type_ranked = UIPalette.make_button("🏆 ĐẤU XẾP HẠNG", &"glass", Vector2(0.0, 40.0), 13)
	_btn_type_ranked.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_type_ranked.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_set_cloud_ranked(true)
	)
	t_row.add_child(_btn_type_ranked)

	# --- A. Ranked Matchmaking View (ONLY Rank + Points & Quick-Match 1v1 / 2v2 — NO custom rooms!) ---
	_ranked_view = CenterContainer.new()
	_ranked_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ranked_view.visible = false
	_cloud_view.add_child(_ranked_view)

	var rk_card := PanelContainer.new()
	rk_card.custom_minimum_size = Vector2(540.0, 0.0)
	rk_card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 0.78, 0.24, 0.58), 22))
	_ranked_view.add_child(rk_card)
	var rkp := MarginContainer.new()
	rkp.add_theme_constant_override("margin_left", 28)
	rkp.add_theme_constant_override("margin_right", 28)
	rkp.add_theme_constant_override("margin_top", 24)
	rkp.add_theme_constant_override("margin_bottom", 24)
	rk_card.add_child(rkp)
	var rkv := VBoxContainer.new()
	rkv.add_theme_constant_override("separation", 16)
	rkp.add_child(rkv)

	var rk_badge_row := HBoxContainer.new()
	rk_badge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rk_badge_row.add_theme_constant_override("separation", 14)
	rkv.add_child(rk_badge_row)

	_ranked_icon = TextureRect.new()
	_ranked_icon.custom_minimum_size = Vector2(72.0, 72.0)
	_ranked_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ranked_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rk_badge_row.add_child(_ranked_icon)

	var rk_txt := VBoxContainer.new()
	rk_txt.alignment = BoxContainer.ALIGNMENT_CENTER
	rk_txt.add_theme_constant_override("separation", 4)
	rk_badge_row.add_child(rk_txt)
	_ranked_tier_lbl = UIPalette.make_label("ĐỒNG", 24, UIPalette.ACCENT_GOLD, &"extrabold")
	_ranked_pts_lbl = UIPalette.make_label("1000 điểm", 15, UIPalette.TEXT_PRIMARY, &"bold")
	rk_txt.add_child(_ranked_tier_lbl)
	rk_txt.add_child(_ranked_pts_lbl)

	rkv.add_child(_make_hero_switcher_box())

	var rk_btns := HBoxContainer.new()
	rk_btns.add_theme_constant_override("separation", 14)
	rkv.add_child(rk_btns)

	_rk_1v1_btn = UIPalette.make_button("🏆 GHÉP RANK 1v1", &"primary", Vector2(0.0, 56.0), 16)
	_rk_1v1_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rk_1v1_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if not _require_online_login():
			return
		_qm_elapsed = 0.0
		_qm_is_ranked = true
		OnlineManager.cloud_quickmatch("1v1", "normal", true)
	)
	rk_btns.add_child(_rk_1v1_btn)

	_rk_2v2_btn = UIPalette.make_button("🏆 GHÉP RANK 2v2", &"amber", Vector2(0.0, 56.0), 16)
	_rk_2v2_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rk_2v2_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if not _require_online_login():
			return
		_qm_elapsed = 0.0
		_qm_is_ranked = true
		OnlineManager.cloud_quickmatch("2v2", "normal", true)
	)
	rk_btns.add_child(_rk_2v2_btn)

	# --- B. Casual View: Split 2 Columns on PC | Spacious Full-Width Sub-Tabs on Mobile! ---
	var is_mob := PlatformProfile.is_mobile()
	if is_mob:
		_mob_casual_tabs = HBoxContainer.new()
		_mob_casual_tabs.add_theme_constant_override("separation", 8)
		_cloud_view.add_child(_mob_casual_tabs)
		_mob_casual_play_btn = UIPalette.make_button("⚡ GHÉP NHANH & TẠO PHÒNG", &"glass", Vector2(0.0, 42.0), 12)
		_mob_casual_play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mob_casual_play_btn.pressed.connect(func() -> void: _switch_mobile_casual_tab("play"))
		_mob_casual_tabs.add_child(_mob_casual_play_btn)
		_mob_casual_rooms_btn = UIPalette.make_button("📋 PHÒNG CÔNG KHAI & MÃ", &"glass", Vector2(0.0, 42.0), 12)
		_mob_casual_rooms_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mob_casual_rooms_btn.pressed.connect(func() -> void: _switch_mobile_casual_tab("rooms"))
		_mob_casual_tabs.add_child(_mob_casual_rooms_btn)

	_casual_cols = HBoxContainer.new()
	_casual_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_casual_cols.add_theme_constant_override("separation", 16)
	_cloud_view.add_child(_casual_cols)

	# --- Left Column ---
	var left_card := PanelContainer.new()
	_casual_left_card = left_card
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.20, 0.88, 1.0, 0.45), 18))
	_casual_cols.add_child(left_card)
	var lp := MarginContainer.new()
	lp.add_theme_constant_override("margin_left", 16 if is_mob else 20)
	lp.add_theme_constant_override("margin_right", 16 if is_mob else 20)
	lp.add_theme_constant_override("margin_top", 12 if is_mob else 16)
	lp.add_theme_constant_override("margin_bottom", 12 if is_mob else 16)
	left_card.add_child(lp)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	if is_mob:
		var lv_sc := ScrollContainer.new()
		lv_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lv_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		UIPalette.configure_touch_scroll(lv_sc)
		lp.add_child(lv_sc)
		lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lv_sc.add_child(lv)
	else:
		lp.add_child(lv)

	lv.add_child(UIPalette.make_label("⚡ GHÉP TRẬN NHANH", 15, UIPalette.ACCENT_GOLD, &"extrabold"))
	var qm_row := HBoxContainer.new()
	qm_row.add_theme_constant_override("separation", 10)
	lv.add_child(qm_row)

	_qm_1v1_btn = UIPalette.make_button("GHÉP 1v1", &"primary", Vector2(0.0, 48.0), 14)
	_qm_1v1_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_qm_1v1_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if not _require_online_login():
			return
		_qm_elapsed = 0.0
		_qm_is_ranked = false
		OnlineManager.cloud_quickmatch("1v1", "normal", false)
	)
	qm_row.add_child(_qm_1v1_btn)

	_qm_2v2_btn = UIPalette.make_button("GHÉP 2v2", &"mint", Vector2(0.0, 48.0), 14)
	_qm_2v2_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_qm_2v2_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if not _require_online_login():
			return
		_qm_elapsed = 0.0
		_qm_is_ranked = false
		OnlineManager.cloud_quickmatch("2v2", "normal", false)
	)
	qm_row.add_child(_qm_2v2_btn)

	_qm_coop_btn = UIPalette.make_button("🤝 2P vs 2 MÁY", &"amber", Vector2(0.0, 48.0), 13)
	_qm_coop_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_qm_coop_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if not _require_online_login():
			return
		_qm_elapsed = 0.0
		_qm_is_ranked = false
		OnlineManager.cloud_quickmatch("2v2_coop", AI_DIFFS[_c_ai_idx], false)
	)
	qm_row.add_child(_qm_coop_btn)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0.0, 1.0)
	sep.color = Color(1.0, 1.0, 1.0, 0.12)
	lv.add_child(sep)

	lv.add_child(UIPalette.make_label("TẠO PHÒNG RIÊNG", 15, UIPalette.ACCENT_CYAN, &"extrabold"))
	_c_name_edit = _make_input("Phòng " + str(ProfileStore.data.get("display_name", "Yuna")))
	lv.add_child(_c_name_edit)

	var cfg1 := HBoxContainer.new()
	cfg1.add_theme_constant_override("separation", 6)
	lv.add_child(cfg1)

	_c_mode_btn = UIPalette.make_button("1v1", &"glass", Vector2(0.0, 36.0), 12)
	_c_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_c_mode_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_c_mode_idx = (_c_mode_idx + 1) % MODES.size()
		_c_mode_btn.text = _mode_label(MODES[_c_mode_idx])
		if _c_ai_btn != null:
			_c_ai_btn.visible = MODES[_c_mode_idx] != "1v1"
	)
	cfg1.add_child(_c_mode_btn)

	_c_pts_btn = UIPalette.make_button("11 ĐIỂM", &"glass", Vector2(0.0, 36.0), 12)
	_c_pts_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_c_pts_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_c_pts_idx = (_c_pts_idx + 1) % POINTS.size()
		_c_pts_btn.text = "%d ĐIỂM" % POINTS[_c_pts_idx]
	)
	cfg1.add_child(_c_pts_btn)

	_c_pub_btn = UIPalette.make_button("CÔNG KHAI", &"glass", Vector2(0.0, 36.0), 12)
	_c_pub_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_c_pub_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_c_public = not _c_public
		_c_pub_btn.text = "CÔNG KHAI" if _c_public else "RIÊNG TƯ"
	)
	cfg1.add_child(_c_pub_btn)

	var cfg2 := HBoxContainer.new()
	cfg2.add_theme_constant_override("separation", 6)
	lv.add_child(cfg2)

	_c_court_btn = UIPalette.make_button("SÂN: Indoor Maple", &"glass", Vector2(0.0, 36.0), 12)
	_c_court_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_c_court_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_c_court_idx = (_c_court_idx + 1) % maxi(1, CatalogDB.court_order.size())
		_update_court_btn_label(_c_court_btn, _c_court_idx)
	)
	_update_court_btn_label(_c_court_btn, _c_court_idx)
	cfg2.add_child(_c_court_btn)

	_c_ai_btn = UIPalette.make_button(_ai_diff_label(AI_DIFFS[_c_ai_idx]), &"glass", Vector2(138.0, 36.0), 12)
	_c_ai_btn.visible = false
	_c_ai_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_c_ai_idx = (_c_ai_idx + 1) % AI_DIFFS.size()
		_c_ai_btn.text = _ai_diff_label(AI_DIFFS[_c_ai_idx])
	)
	cfg2.add_child(_c_ai_btn)

	lv.add_child(_make_hero_switcher_box())

	_create_c_btn = UIPalette.make_button("TẠO PHÒNG", &"primary", Vector2(0.0, 46.0), 15)
	_create_c_btn.pressed.connect(_on_cloud_create_pressed)
	lv.add_child(_create_c_btn)
	_refresh_match_type_ui()

	# --- Right Column ---
	var right_card := PanelContainer.new()
	_casual_right_card = right_card
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 1.0, 1.0, 0.16), 18))
	_casual_cols.add_child(right_card)
	var rp := MarginContainer.new()
	rp.add_theme_constant_override("margin_left", 16 if is_mob else 20)
	rp.add_theme_constant_override("margin_right", 16 if is_mob else 20)
	rp.add_theme_constant_override("margin_top", 12 if is_mob else 16)
	rp.add_theme_constant_override("margin_bottom", 12 if is_mob else 16)
	right_card.add_child(rp)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	rp.add_child(rv)

	rv.add_child(UIPalette.make_label("VÀO BẰNG MÃ PHÒNG", 15, UIPalette.ACCENT_MINT, &"extrabold"))
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	rv.add_child(code_row)

	_c_code_edit = _make_input("")
	_c_code_edit.max_length = 8
	_c_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_c_code_edit.placeholder_text = "Nhập mã 6 ký tự..."
	_c_code_edit.text_submitted.connect(func(_t: String) -> void: _on_cloud_join_code_pressed())
	code_row.add_child(_c_code_edit)

	var jcode_btn := UIPalette.make_button("VÀO", &"mint", Vector2(104.0, 44.0 if is_mob else 38.0), 14)
	jcode_btn.tooltip_text = "Vào chơi (tự động vào xem nếu phòng đã đầy hoặc đang thi đấu)"
	jcode_btn.pressed.connect(_on_cloud_join_code_pressed)
	code_row.add_child(jcode_btn)

	var pub_head := HBoxContainer.new()
	rv.add_child(pub_head)
	var ph_lbl := UIPalette.make_label("PHÒNG CÔNG KHAI & TRẬN ĐANG ĐẤU", 13, UIPalette.ACCENT_GOLD, &"extrabold")
	ph_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pub_head.add_child(ph_lbl)

	var ref_btn := UIPalette.make_button("↻ LÀM MỚI", &"glass", Vector2(106.0, 38.0 if is_mob else 32.0), 12 if is_mob else 11)
	ref_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		OnlineManager.cloud_refresh_rooms()
	)
	pub_head.add_child(ref_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UIPalette.configure_touch_scroll(scroll)
	rv.add_child(scroll)

	_cloud_rooms_box = VBoxContainer.new()
	_cloud_rooms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cloud_rooms_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_cloud_rooms_box)
	if is_mob:
		_apply_mobile_casual_tab()


func _build_lan_host_card() -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.20, 0.88, 0.98, 0.45), 18))
	_lan_view.add_child(card)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 18)
	card.add_child(pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)

	v.add_child(UIPalette.make_label("TẠO PHÒNG LAN", 17, UIPalette.ACCENT_CYAN, &"extrabold"))
	_host_name_edit = _make_input("Phòng LAN " + str(ProfileStore.data.get("display_name", "Yuna")))
	v.add_child(_host_name_edit)

	var port_row := HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 8)
	v.add_child(port_row)
	port_row.add_child(UIPalette.make_label("Cổng:", 13, UIPalette.TEXT_PRIMARY, &"bold"))
	_host_port_edit = _make_input(str(OnlineManager.DEFAULT_PORT))
	_host_port_edit.custom_minimum_size = Vector2(96.0, 38.0)
	port_row.add_child(_host_port_edit)
	var ips := OnlineManager.get_local_lan_ips()
	var ip_hint := UIPalette.make_label("IP LAN: %s" % ips[0], 12, UIPalette.ACCENT_AMBER, &"bold")
	ip_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	port_row.add_child(ip_hint)

	var cfg_row := HBoxContainer.new()
	cfg_row.add_theme_constant_override("separation", 8)
	v.add_child(cfg_row)
	_host_mode_btn = UIPalette.make_button("CHẾ ĐỘ: 1v1", &"glass", Vector2(0.0, 38.0), 12)
	_host_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_mode_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_host_mode_idx = (_host_mode_idx + 1) % MODES.size()
		_host_mode_btn.text = "CHẾ ĐỘ: " + _mode_label(MODES[_host_mode_idx])
		if _host_ai_btn != null:
			_host_ai_btn.visible = MODES[_host_mode_idx] != "1v1"
	)
	cfg_row.add_child(_host_mode_btn)

	_host_pts_btn = UIPalette.make_button("ĐIỂM: 11", &"glass", Vector2(0.0, 38.0), 12)
	_host_pts_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_pts_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_host_pts_idx = (_host_pts_idx + 1) % POINTS.size()
		_host_pts_btn.text = "ĐIỂM: %d" % POINTS[_host_pts_idx]
	)
	cfg_row.add_child(_host_pts_btn)

	var lan_cfg2 := HBoxContainer.new()
	lan_cfg2.add_theme_constant_override("separation", 8)
	v.add_child(lan_cfg2)

	_host_court_btn = UIPalette.make_button("SÂN: Indoor Maple", &"glass", Vector2(0.0, 38.0), 12)
	_host_court_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_court_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_host_court_idx = (_host_court_idx + 1) % maxi(1, CatalogDB.court_order.size())
		_update_court_btn_label(_host_court_btn, _host_court_idx)
	)
	_update_court_btn_label(_host_court_btn, _host_court_idx)
	lan_cfg2.add_child(_host_court_btn)

	_host_ai_btn = UIPalette.make_button(_ai_diff_label(AI_DIFFS[_host_ai_idx]), &"glass", Vector2(138.0, 38.0), 12)
	_host_ai_btn.visible = false
	_host_ai_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		_host_ai_idx = (_host_ai_idx + 1) % AI_DIFFS.size()
		_host_ai_btn.text = _ai_diff_label(AI_DIFFS[_host_ai_idx])
	)
	lan_cfg2.add_child(_host_ai_btn)

	v.add_child(_make_hero_switcher_box())
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var create_btn := UIPalette.make_button("📡 MỞ PHÒNG LAN NGAY", &"primary", Vector2(0.0, 50.0), 16)
	create_btn.pressed.connect(_on_lan_host_pressed)
	v.add_child(create_btn)


func _build_lan_join_card() -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.24, 0.90, 0.62, 0.45), 18))
	_lan_view.add_child(card)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 18)
	card.add_child(pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)

	v.add_child(UIPalette.make_label("VÀO PHÒNG LAN / IP TRỰC TIẾP", 17, UIPalette.ACCENT_MINT, &"extrabold"))
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	v.add_child(join_row)
	_join_ip_edit = _make_input("127.0.0.1")
	_join_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(_join_ip_edit)
	_join_port_edit = _make_input(str(OnlineManager.DEFAULT_PORT))
	_join_port_edit.custom_minimum_size = Vector2(82.0, 38.0)
	join_row.add_child(_join_port_edit)
	var jb := UIPalette.make_button("VÀO", &"mint", Vector2(96.0, 38.0), 13)
	jb.pressed.connect(_on_lan_join_pressed)
	join_row.add_child(jb)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	_lan_list_box = VBoxContainer.new()
	_lan_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_lan_list_box)


func _build_room_left_panel() -> void:
	var card := PanelContainer.new()
	_room_left_card = card
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = 1.45
	card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.24, 0.88, 1.0, 0.45), 20))
	_room_view.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 16)
	card.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	_room_title_lbl = UIPalette.make_label("PHÒNG CHỜ PvP", 19, UIPalette.TEXT_PRIMARY, &"extrabold")
	_room_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_room_title_lbl)

	var leave_btn := UIPalette.make_button("RỜI PHÒNG", &"glass", Vector2(114.0, 34.0), 12)
	leave_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if OnlineManager.transport == OnlineManager.Transport.CLOUD_WS:
			OnlineManager.cloud_leave_room()
		else:
			OnlineManager.disconnect_all()
		_refresh_view_mode()
	)
	head.add_child(leave_btn)

	# Giant Shareable Room Code / IP Strip + Copy Button!
	var code_bar := HBoxContainer.new()
	code_bar.add_theme_constant_override("separation", 10)
	v.add_child(code_bar)
	_room_code_lbl = UIPalette.make_label("MÃ PHÒNG: ------", 16, UIPalette.ACCENT_AMBER, &"extrabold")
	_room_code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_bar.add_child(_room_code_lbl)

	_copy_code_btn = UIPalette.make_button("📋 COPY MÃ", &"amber", Vector2(114.0, 34.0), 12)
	_copy_code_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		var code := OnlineManager.cloud_room_code
		if code != "":
			DisplayServer.clipboard_set(code)
			if PlatformProfile.is_web():
				JavaScriptBridge.eval("window.__bpCopyText && window.__bpCopyText('%s')" % code)
			_status_lbl.text = "Đã sao chép mã phòng '%s' — Gửi cho bạn bè ngay!" % code
		else:
			var ips := OnlineManager.get_local_lan_ips()
			var addr := "%s:%d" % [ips[0], int(OnlineManager.room_settings.get("port", OnlineManager.DEFAULT_PORT))]
			DisplayServer.clipboard_set(addr)
			_status_lbl.text = "Đã sao chép địa chỉ LAN %s!" % addr
	)
	code_bar.add_child(_copy_code_btn)

	if PlatformProfile.is_web():
		_copy_link_btn = UIPalette.make_button("🔗 COPY LINK", &"mint", Vector2(118.0, 34.0), 12)
		_copy_link_btn.pressed.connect(func() -> void:
			GameBus.ui_clicked.emit()
			var code := OnlineManager.cloud_room_code
			if code != "":
				var share_url := str(JavaScriptBridge.eval("window.location.origin")) + "/?room=" + code
				DisplayServer.clipboard_set(share_url)
				JavaScriptBridge.eval("window.__bpCopyText && window.__bpCopyText('%s')" % share_url)
				_status_lbl.text = "Đã sao chép link mời phòng [%s]!" % code
		)
		code_bar.add_child(_copy_link_btn)

	var s_bar := HBoxContainer.new()
	s_bar.add_theme_constant_override("separation", 8)
	v.add_child(s_bar)

	_room_mode_btn = UIPalette.make_button("1v1", &"glass", Vector2(118.0, 34.0), 12)
	_room_mode_btn.pressed.connect(func() -> void:
		if not OnlineManager.is_host():
			return
		GameBus.ui_clicked.emit()
		var cur := str(OnlineManager.room_settings.get("mode_id", "1v1"))
		var idx := (MODES.find(cur) + 1) % MODES.size()
		OnlineManager.host_update_settings(
			MODES[idx],
			str(OnlineManager.room_settings.get("court_id", "indoor_maple")),
			int(OnlineManager.room_settings.get("match_points", 11)),
			bool(OnlineManager.room_settings.get("is_public", true)),
			str(OnlineManager.room_settings.get("ai_diff", "normal"))
		)
	)
	s_bar.add_child(_room_mode_btn)

	_room_pts_btn = UIPalette.make_button("11 ĐIỂM", &"glass", Vector2(86.0, 34.0), 12)
	_room_pts_btn.pressed.connect(func() -> void:
		if not OnlineManager.is_host():
			return
		GameBus.ui_clicked.emit()
		var cur_p := int(OnlineManager.room_settings.get("match_points", 11))
		var idx := (POINTS.find(cur_p) + 1) % POINTS.size()
		OnlineManager.host_update_settings(
			str(OnlineManager.room_settings.get("mode_id", "1v1")),
			str(OnlineManager.room_settings.get("court_id", "indoor_maple")),
			POINTS[idx],
			bool(OnlineManager.room_settings.get("is_public", true)),
			str(OnlineManager.room_settings.get("ai_diff", "normal"))
		)
	)
	s_bar.add_child(_room_pts_btn)

	_room_ai_btn = UIPalette.make_button("MÁY TRUNG BÌNH", &"glass", Vector2(138.0, 34.0), 12)
	_room_ai_btn.visible = false
	_room_ai_btn.pressed.connect(func() -> void:
		if not OnlineManager.is_host():
			return
		GameBus.ui_clicked.emit()
		var cur_d := str(OnlineManager.room_settings.get("ai_diff", "normal"))
		var idx := (AI_DIFFS.find(cur_d) + 1) % AI_DIFFS.size()
		OnlineManager.host_update_settings(
			str(OnlineManager.room_settings.get("mode_id", "1v1")),
			str(OnlineManager.room_settings.get("court_id", "indoor_maple")),
			int(OnlineManager.room_settings.get("match_points", 11)),
			bool(OnlineManager.room_settings.get("is_public", true)),
			AI_DIFFS[idx]
		)
	)
	s_bar.add_child(_room_ai_btn)

	_room_court_btn = UIPalette.make_button("Indoor Maple", &"glass", Vector2(0.0, 34.0), 12)
	_room_court_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_court_btn.pressed.connect(func() -> void:
		if not OnlineManager.is_host():
			return
		GameBus.ui_clicked.emit()
		var cur_c := str(OnlineManager.room_settings.get("court_id", "indoor_maple"))
		var idx := (CatalogDB.court_order.find(cur_c) + 1) % maxi(1, CatalogDB.court_order.size())
		OnlineManager.host_update_settings(
			str(OnlineManager.room_settings.get("mode_id", "1v1")),
			CatalogDB.court_order[idx],
			int(OnlineManager.room_settings.get("match_points", 11)),
			bool(OnlineManager.room_settings.get("is_public", true)),
			str(OnlineManager.room_settings.get("ai_diff", "normal"))
		)
	)
	s_bar.add_child(_room_court_btn)

	var roster_scroll := ScrollContainer.new()
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIPalette.configure_touch_scroll(roster_scroll)
	v.add_child(roster_scroll)

	_roster_box = VBoxContainer.new()
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box.add_theme_constant_override("separation", 7)
	roster_scroll.add_child(_roster_box)

	v.add_child(_make_hero_switcher_box())

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	v.add_child(act_row)

	_spec_hint_lbl = UIPalette.make_label("👁 Đang ở Khán đài", 12, UIPalette.ACCENT_GOLD, &"bold")
	_spec_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spec_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spec_hint_lbl.visible = false
	act_row.add_child(_spec_hint_lbl)

	_ready_btn = UIPalette.make_button("✓ SẴN SÀNG", &"mint", Vector2(0.0, 46.0), 14)
	_ready_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ready_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		OnlineManager.toggle_ready()
	)
	act_row.add_child(_ready_btn)

	_start_btn = UIPalette.make_button("⚡ BẮT ĐẦU TRẬN", &"amber", Vector2(190.0, 46.0), 14)
	_start_btn.pressed.connect(func() -> void:
		GameBus.ui_clicked.emit()
		if OnlineManager.host_start_match():
			_start_btn.disabled = true
			_start_btn.text = "⏳ ĐANG VÀO TRẬN..."
		else:
			_status_lbl.text = "Cần ít nhất 2 người chơi trong phòng để bắt đầu!"
	)
	act_row.add_child(_start_btn)


func _build_room_chat_panel() -> void:
	var card := PanelContainer.new()
	_room_chat_card = card
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 1.0, 1.0, 0.20), 20))
	_room_view.add_child(card)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 16)
	pad.add_theme_constant_override("margin_right", 16)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 16)
	card.add_child(pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pad.add_child(v)

	v.add_child(UIPalette.make_label("TRÒ CHUYỆN PHÒNG", 15, UIPalette.ACCENT_CYAN, &"extrabold"))
	_chat_scroll = ScrollContainer.new()
	_chat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UIPalette.configure_touch_scroll(_chat_scroll)
	v.add_child(_chat_scroll)
	_chat_log = VBoxContainer.new()
	_chat_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_log.add_theme_constant_override("separation", 5)
	_chat_scroll.add_child(_chat_log)

	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	v.add_child(chips)
	for qtxt: String in ["Sẵn sàng!", "GL HF! 🔥", "Đổi sân đi!"]:
		var cb := UIPalette.make_button(qtxt, &"glass", Vector2(0.0, 30.0), 11)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.pressed.connect(func() -> void:
			GameBus.ui_clicked.emit()
			OnlineManager.send_chat(qtxt)
		)
		chips.add_child(cb)

	var in_row := HBoxContainer.new()
	in_row.add_theme_constant_override("separation", 6)
	v.add_child(in_row)
	_chat_input = _make_input("")
	_chat_input.placeholder_text = "Nhập tin nhắn..."
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.text_submitted.connect(func(_t: String) -> void: _submit_chat())
	in_row.add_child(_chat_input)
	var send_btn := UIPalette.make_button("GỬI", &"primary", Vector2(72.0, 38.0), 13)
	send_btn.pressed.connect(_submit_chat)
	in_row.add_child(send_btn)


func _make_hero_switcher_box() -> PanelContainer:
	var bar := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.14, 0.24, 0.85)
	st.set_corner_radius_all(12)
	st.set_border_width_all(1)
	st.border_color = Color(1.0, 0.72, 0.20, 0.50)
	bar.add_theme_stylebox_override("panel", st)
	var p := MarginContainer.new()
	p.add_theme_constant_override("margin_left", 10)
	p.add_theme_constant_override("margin_right", 10)
	p.add_theme_constant_override("margin_top", 5)
	p.add_theme_constant_override("margin_bottom", 5)
	bar.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)

	var prev_b := UIPalette.make_button("◀", &"glass", Vector2(36.0, 32.0), 13)
	prev_b.pressed.connect(func() -> void: _cycle_hero(-1))
	row.add_child(prev_b)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(info)
	var l_name := UIPalette.make_label("Sunny Yuna", 13, UIPalette.TEXT_PRIMARY, &"extrabold")
	l_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sk_row := HBoxContainer.new()
	sk_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sk_row.add_theme_constant_override("separation", 5)
	var l_ico := TextureRect.new()
	l_ico.custom_minimum_size = Vector2(18.0, 18.0)
	l_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	l_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	l_ico.visible = false
	var l_sk := UIPalette.make_label("SOLAR METEOR", 11, UIPalette.ACCENT_AMBER, &"bold")
	l_sk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sk_row.add_child(l_ico)
	sk_row.add_child(l_sk)
	info.add_child(l_name)
	info.add_child(sk_row)
	l_name.add_to_group("online_hero_name")
	l_ico.add_to_group("online_hero_skill_icon")
	l_sk.add_to_group("online_hero_skill")

	var next_b := UIPalette.make_button("▶", &"glass", Vector2(36.0, 32.0), 13)
	next_b.pressed.connect(func() -> void: _cycle_hero(1))
	row.add_child(next_b)
	return bar


func _make_input(initial: String) -> LineEdit:
	var is_mob := PlatformProfile.is_mobile()
	var le := LineEdit.new()
	le.text = initial
	le.custom_minimum_size = Vector2(0.0, 44.0 if is_mob else 36.0)
	le.add_theme_font_override("font", UIPalette.FONT_BOLD)
	le.add_theme_font_size_override("font_size", 14 if is_mob else 13)
	le.add_theme_color_override("font_color", UIPalette.TEXT_PRIMARY)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.09, 0.16, 0.90)
	st.set_corner_radius_all(10)
	st.set_border_width_all(1)
	st.border_color = Color(1.0, 1.0, 1.0, 0.22)
	st.content_margin_left = 10
	st.content_margin_right = 10
	le.add_theme_stylebox_override("normal", st)
	le.add_theme_stylebox_override("focus", st)
	return le


func _update_court_btn_label(btn: Button, idx: int) -> void:
	if CatalogDB.court_order.is_empty():
		return
	var cid := CatalogDB.court_order[clampi(idx, 0, CatalogDB.court_order.size() - 1)]
	var c := CatalogDB.get_court(cid)
	btn.text = "SÂN: " + str(c.get("display_name", cid))


func _switch_tab(tab: String) -> void:
	GameBus.ui_clicked.emit()
	_active_tab = tab
	UIPalette.apply_toggle_style(_tab_cloud_btn, tab == "cloud", UIPalette.ACCENT_CYAN)
	UIPalette.apply_toggle_style(_tab_lan_btn, tab == "lan", UIPalette.ACCENT_CYAN)
	_refresh_view_mode()


func _cycle_hero(step: int) -> void:
	GameBus.ui_clicked.emit()
	var order := CatalogDB.outfit_order
	if order.is_empty():
		return
	var cur := ProfileStore.get_equipped_outfit_id()
	var idx := maxi(0, order.find(cur))
	var next_id := order[(idx + step + order.size()) % order.size()]
	var item := CatalogDB.get_outfit(next_id)
	ProfileStore.unlock_and_equip("outfits", next_id, int(item.get("price_coins", 0)))
	_refresh_hero_preview()
	if OnlineManager.is_in_room():
		OnlineManager.update_my_loadout(ProfileStore.get_equipped_outfit_id(), ProfileStore.get_equipped_racket_id())


func _refresh_hero_preview() -> void:
	var oid := ProfileStore.get_equipped_outfit_id()
	var sk := HeroSkillDB.get_skill_for_outfit(oid)
	var h_txt := str(sk["hero_name"])
	var ipath := str(sk.get("icon", ""))
	var itex: Texture2D = load(ipath) as Texture2D if (ipath != "" and ResourceLoader.exists(ipath)) else null
	for n in get_tree().get_nodes_in_group("online_hero_name"):
		if n is Label:
			(n as Label).text = h_txt
	for n in get_tree().get_nodes_in_group("online_hero_skill_icon"):
		if n is TextureRect:
			(n as TextureRect).texture = itex
			(n as TextureRect).visible = itex != null
	for n in get_tree().get_nodes_in_group("online_hero_skill"):
		if n is Label:
			(n as Label).text = str(sk.get("title", "")) if itex != null else str(sk["badge"])
			(n as Label).add_theme_color_override("font_color", sk["accent_color"] as Color)
	if _backdrop != null:
		_backdrop.refresh_loadout()


func _set_cloud_ranked(ranked: bool) -> void:
	_cloud_ranked = ranked
	_refresh_match_type_ui()


func _refresh_match_type_ui() -> void:
	if _btn_type_casual != null:
		UIPalette.apply_toggle_style(_btn_type_casual, not _cloud_ranked, UIPalette.ACCENT_CYAN)
	if _btn_type_ranked != null:
		UIPalette.apply_toggle_style(_btn_type_ranked, _cloud_ranked, UIPalette.ACCENT_GOLD)
	if _casual_cols != null:
		_casual_cols.visible = not _cloud_ranked
	if _mob_casual_tabs != null:
		_mob_casual_tabs.visible = not _cloud_ranked
	if _ranked_view != null:
		_ranked_view.visible = _cloud_ranked
	if _cloud_ranked:
		var mmr := int(ProfileStore.data.get("mmr", 1000))
		var tier := ProfileStore.get_rank_tier(mmr)
		if _ranked_tier_lbl != null:
			_ranked_tier_lbl.text = str(tier["name"])
			_ranked_tier_lbl.add_theme_color_override("font_color", tier["color"] as Color)
		if _ranked_pts_lbl != null:
			_ranked_pts_lbl.text = "%d điểm" % mmr
		if _ranked_icon != null:
			var ipath := str(tier.get("icon", ""))
			if ipath != "" and ResourceLoader.exists(ipath):
				_ranked_icon.texture = load(ipath) as Texture2D
				_ranked_icon.visible = true
			else:
				_ranked_icon.visible = false


func _require_online_login() -> bool:
	if ProfileStore.is_logged_in:
		return true
	if _auth_modal != null:
		_auth_modal.open_modal("login")
	return false


func _on_cloud_create_pressed() -> void:
	GameBus.ui_clicked.emit()
	if not _require_online_login():
		return
	var cid := CatalogDB.court_order[clampi(_c_court_idx, 0, maxi(0, CatalogDB.court_order.size() - 1))] if not CatalogDB.court_order.is_empty() else "indoor_maple"
	OnlineManager.cloud_create_room(_c_name_edit.text, MODES[_c_mode_idx], cid, POINTS[_c_pts_idx], _c_public, AI_DIFFS[_c_ai_idx])


func _on_cloud_join_code_pressed() -> void:
	GameBus.ui_clicked.emit()
	if not _require_online_login():
		return
	OnlineManager.cloud_join_room(_c_code_edit.text)


func _on_lan_host_pressed() -> void:
	GameBus.ui_clicked.emit()
	var port := clampi(int(_host_port_edit.text), 1024, 65535)
	var cid := CatalogDB.court_order[clampi(_host_court_idx, 0, maxi(0, CatalogDB.court_order.size() - 1))] if not CatalogDB.court_order.is_empty() else "indoor_maple"
	var err := OnlineManager.host_room(_host_name_edit.text, MODES[_host_mode_idx], cid, POINTS[_host_pts_idx], port, false, AI_DIFFS[_host_ai_idx])
	if err == OK:
		_refresh_view_mode()


func _on_lan_join_pressed() -> void:
	GameBus.ui_clicked.emit()
	var port := clampi(int(_join_port_edit.text), 1024, 65535)
	OnlineManager.join_room(_join_ip_edit.text, port)


func _submit_chat() -> void:
	if _chat_input == null:
		return
	var txt := _chat_input.text.strip_edges()
	if txt == "":
		return
	_chat_input.text = ""
	OnlineManager.send_chat(txt)


func _switch_mobile_casual_tab(tab: String) -> void:
	GameBus.ui_clicked.emit()
	_mob_casual_tab = tab
	_apply_mobile_casual_tab()


func _apply_mobile_casual_tab() -> void:
	if not PlatformProfile.is_mobile():
		return
	if _casual_left_card != null:
		_casual_left_card.visible = _mob_casual_tab == "play"
	if _casual_right_card != null:
		_casual_right_card.visible = _mob_casual_tab == "rooms"
	if _mob_casual_play_btn != null:
		UIPalette.apply_toggle_style(_mob_casual_play_btn, _mob_casual_tab == "play", UIPalette.ACCENT_CYAN)
	if _mob_casual_rooms_btn != null:
		UIPalette.apply_toggle_style(_mob_casual_rooms_btn, _mob_casual_tab == "rooms", UIPalette.ACCENT_MINT)


func _switch_mobile_room_tab(tab: String) -> void:
	GameBus.ui_clicked.emit()
	_mob_room_tab = tab
	if tab == "chat":
		_mob_chat_unread = 0
	_apply_mobile_room_tab()


func _apply_mobile_room_tab() -> void:
	if not PlatformProfile.is_mobile():
		return
	if _room_left_card != null:
		_room_left_card.visible = _mob_room_tab == "roster"
	if _room_chat_card != null:
		_room_chat_card.visible = _mob_room_tab == "chat"
	if _mob_room_roster_btn != null:
		UIPalette.apply_toggle_style(_mob_room_roster_btn, _mob_room_tab == "roster", UIPalette.ACCENT_CYAN)
	if _mob_room_chat_btn != null:
		_mob_room_chat_btn.text = ("💬 TRÒ CHUYỆN (%d)" % _mob_chat_unread) if _mob_chat_unread > 0 else "💬 TRÒ CHUYỆN"
		UIPalette.apply_toggle_style(_mob_room_chat_btn, _mob_room_tab == "chat", UIPalette.ACCENT_AMBER if _mob_chat_unread > 0 else UIPalette.ACCENT_MINT)


func _refresh_view_mode() -> void:
	var in_room := OnlineManager.is_in_room()
	_nav_bar.visible = not in_room
	_cloud_view.visible = (not in_room) and _active_tab == "cloud"
	_lan_view.visible = (not in_room) and _active_tab == "lan"
	_room_view.visible = in_room
	if _mob_room_tabs != null:
		_mob_room_tabs.visible = in_room
		if in_room:
			_apply_mobile_room_tab()
	_ping_lbl.visible = OnlineManager.is_cloud_connected() or (in_room and OnlineManager.is_client())
	if in_room:
		_on_room_settings_updated(OnlineManager.room_settings)
		_on_roster_updated(OnlineManager.roster)


func _on_cloud_status(connected: bool, online_count: int, msg: String) -> void:
	if _cloud_dot_lbl != null:
		_cloud_dot_lbl.text = ("🟢 Trực tuyến (%d)" % online_count) if connected else "🔴 Ngoại tuyến"
		_cloud_dot_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_MINT if connected else UIPalette.ACCENT_CORAL)
	_status_lbl.text = msg
	_status_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_MINT if connected else UIPalette.TEXT_MUTED)
	if _qm_1v1_btn != null:
		_qm_1v1_btn.disabled = not connected
	if _qm_2v2_btn != null:
		_qm_2v2_btn.disabled = not connected
	if _qm_coop_btn != null:
		_qm_coop_btn.disabled = not connected
	if _rk_1v1_btn != null:
		_rk_1v1_btn.disabled = not connected
	if _rk_2v2_btn != null:
		_rk_2v2_btn.disabled = not connected
	_ping_lbl.visible = connected
	if connected:
		_try_consume_invite_code()


func _try_consume_invite_code() -> void:
	if _pending_invite_code == "" or OnlineManager.is_in_room() or not OnlineManager.is_cloud_connected():
		return
	var code := _pending_invite_code
	_pending_invite_code = ""
	if PlatformProfile.is_web():
		JavaScriptBridge.eval("window.__bpConsumeRoomQuery && window.__bpConsumeRoomQuery()")
	if _require_online_login():
		OnlineManager.cloud_join_room(code)


func _on_quickmatch_status(queued: bool, mode_id: String, in_q: int, needed: int, is_ranked: bool = false) -> void:
	_qm_is_ranked = is_ranked
	if _qm_panel != null:
		_qm_panel.visible = queued
	if queued and _qm_lbl != null:
		var q_tag := "XẾP HẠNG" if is_ranked else "ĐẤU THƯỜNG"
		_qm_lbl.text = "🔍 Đang ghép %s %s (%d/%d) — Đủ %d người sẽ vào sân ngay!" % [q_tag, _mode_label(mode_id), in_q, needed, needed]


func _refresh_cloud_rooms(rooms: Array, _online_count: int) -> void:
	if _cloud_rooms_box == null:
		return
	for c in _cloud_rooms_box.get_children():
		c.queue_free()
	if rooms.is_empty():
		var empty := UIPalette.make_label("Chưa có phòng hay trận đấu nào đang mở.\nBấm GHÉP 1v1 hoặc TẠO PHÒNG để bắt đầu!", 12, UIPalette.TEXT_MUTED, &"medium")
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cloud_rooms_box.add_child(empty)
		return
	for r in rooms:
		var d := r as Dictionary
		var is_live := bool(d.get("in_match", false))
		var row := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.11, 0.14, 0.28, 0.92) if is_live else Color(0.09, 0.16, 0.28, 0.88)
		st.set_corner_radius_all(12)
		st.set_border_width_all(1)
		st.border_color = Color(1.0, 0.72, 0.22, 0.68) if is_live else Color(0.24, 0.90, 0.62, 0.55)
		row.add_theme_stylebox_override("panel", st)
		UIPalette.make_scroll_card_pass(row)
		var p := MarginContainer.new()
		p.add_theme_constant_override("margin_left", 14)
		p.add_theme_constant_override("margin_right", 14)
		p.add_theme_constant_override("margin_top", 8)
		p.add_theme_constant_override("margin_bottom", 8)
		row.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		p.add_child(h)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		var rname := str(d.get("room_name", "Phòng"))
		var rcode := str(d.get("room_code", ""))
		var rmode := str(d.get("mode_id", "1v1"))
		var rpts := int(d.get("match_points", 11))
		var rpl := int(d.get("players", 1))
		var rmax := int(d.get("max_players", 2))
		var rspec := int(d.get("spectators", 0))
		var can_spec := bool(d.get("can_spectate", true))
		var rdiff := str(d.get("ai_diff", "normal"))
		var court := CatalogDB.get_court(str(d.get("court_id", "indoor_maple")))
		var m_txt := (_mode_label(rmode) + " · " + _ai_diff_label(rdiff)) if rmode == "2v2_coop" else _mode_label(rmode)
		var is_full := rpl >= rmax
		if is_live:
			info.add_child(UIPalette.make_label("🔴 ĐANG ĐẤU · %s  [%s]" % [rname, rcode], 13, UIPalette.ACCENT_GOLD, &"extrabold"))
			info.add_child(UIPalette.make_label("%s · %dđ · %s · 👁 %d đang xem" % [m_txt, rpts, str(court.get("display_name", "")), rspec], 11, UIPalette.ACCENT_CYAN, &"medium"))
			var sb := UIPalette.make_button("XEM" if can_spec else "ĐẦY XEM", &"amber", Vector2(102.0, 34.0), 12)
			if can_spec:
				UIPalette.set_button_icon(sb, &"spectator", 20)
			sb.disabled = not can_spec
			sb.pressed.connect(func() -> void:
				GameBus.ui_clicked.emit()
				OnlineManager.cloud_spectate_room(rcode)
			)
			h.add_child(sb)
		elif is_full:
			info.add_child(UIPalette.make_label("%s  [%s]" % [rname, rcode], 13, UIPalette.TEXT_PRIMARY, &"extrabold"))
			info.add_child(UIPalette.make_label("%s · %dđ · %s · ĐÃ ĐẦY (%d/%d) · 👁 %d xem" % [m_txt, rpts, str(court.get("display_name", "")), rpl, rmax, rspec], 11, UIPalette.ACCENT_AMBER, &"medium"))
			var sb_full := UIPalette.make_button("XEM" if can_spec else "ĐẦY XEM", &"amber", Vector2(102.0, 34.0), 12)
			if can_spec:
				UIPalette.set_button_icon(sb_full, &"spectator", 20)
			sb_full.disabled = not can_spec
			sb_full.pressed.connect(func() -> void:
				GameBus.ui_clicked.emit()
				OnlineManager.cloud_spectate_room(rcode)
			)
			h.add_child(sb_full)
		else:
			info.add_child(UIPalette.make_label("%s  [%s]" % [rname, rcode], 13, UIPalette.TEXT_PRIMARY, &"extrabold"))
			var spec_tag := (" · 👁 %d xem" % rspec) if rspec > 0 else ""
			info.add_child(UIPalette.make_label("%s · %dđ · %s · %d/%d người%s" % [m_txt, rpts, str(court.get("display_name", "")), rpl, rmax, spec_tag], 11, UIPalette.ACCENT_AMBER if rmode == "2v2_coop" else UIPalette.ACCENT_CYAN, &"medium"))
			var jb := UIPalette.make_button("VÀO", &"mint", Vector2(68.0, 34.0), 12)
			jb.pressed.connect(func() -> void:
				GameBus.ui_clicked.emit()
				if not _require_online_login():
					return
				OnlineManager.cloud_join_room(rcode)
			)
			h.add_child(jb)
			var sb_wait := UIPalette.make_button("XEM", &"glass", Vector2(86.0, 34.0), 12)
			UIPalette.set_button_icon(sb_wait, &"spectator", 18)
			sb_wait.disabled = not can_spec
			sb_wait.tooltip_text = "Vào thẳng hàng Khán giả của phòng này để chờ xem"
			sb_wait.pressed.connect(func() -> void:
				GameBus.ui_clicked.emit()
				OnlineManager.cloud_spectate_room(rcode)
			)
			h.add_child(sb_wait)
		_cloud_rooms_box.add_child(row)


func _refresh_lan_list(rooms: Array) -> void:
	if _lan_list_box == null:
		return
	for c in _lan_list_box.get_children():
		c.queue_free()
	if rooms.is_empty():
		var empty := UIPalette.make_label("Đang tìm phòng trong mạng LAN...", 12, UIPalette.TEXT_MUTED, &"medium")
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lan_list_box.add_child(empty)
		return
	for r in rooms:
		var d := r as Dictionary
		var row := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.09, 0.16, 0.28, 0.88)
		st.set_corner_radius_all(12)
		st.set_border_width_all(1)
		st.border_color = Color(0.24, 0.90, 0.62, 0.55)
		row.add_theme_stylebox_override("panel", st)
		var p := MarginContainer.new()
		p.add_theme_constant_override("margin_left", 12)
		p.add_theme_constant_override("margin_right", 12)
		p.add_theme_constant_override("margin_top", 8)
		p.add_theme_constant_override("margin_bottom", 8)
		row.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		p.add_child(h)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		var rip := str(d.get("ip", "127.0.0.1"))
		var rport := int(d.get("port", OnlineManager.DEFAULT_PORT))
		var lmode := str(d.get("mode_id", "1v1"))
		info.add_child(UIPalette.make_label("%s [%s]" % [str(d.get("room_name", "LAN")), _mode_label(lmode)], 13, UIPalette.TEXT_PRIMARY, &"extrabold"))
		info.add_child(UIPalette.make_label("%s:%d  •  %d/%d" % [rip, rport, int(d.get("players", 1)), int(d.get("max_players", 2))], 11, UIPalette.ACCENT_AMBER if lmode == "2v2_coop" else UIPalette.ACCENT_CYAN, &"medium"))
		var jb := UIPalette.make_button("THAM GIA", &"mint", Vector2(98.0, 34.0), 12)
		jb.pressed.connect(func() -> void:
			GameBus.ui_clicked.emit()
			OnlineManager.join_room(rip, rport)
		)
		h.add_child(jb)
		_lan_list_box.add_child(row)


func _on_conn_state(state: String, msg: String) -> void:
	_status_lbl.text = msg
	if state == "error" or state == "disconnected":
		_status_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_CORAL)
	elif state == "hosting" or state == "connected":
		_status_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_MINT)
	else:
		_status_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_CYAN)
	_refresh_view_mode()


func _on_room_settings_updated(settings: Dictionary) -> void:
	_room_title_lbl.text = str(settings.get("room_name", "PHÒNG PvP"))
	var code := str(settings.get("room_code", ""))
	if code != "":
		_room_code_lbl.text = "🔑 MÃ PHÒNG:  %s" % code
		_copy_code_btn.text = "📋 COPY MÃ"
	else:
		var ips := OnlineManager.get_local_lan_ips()
		var port := int(settings.get("port", OnlineManager.DEFAULT_PORT))
		_room_code_lbl.text = "📡 ĐỊA CHỈ LAN: %s:%d" % [ips[0], port]
		_copy_code_btn.text = "📋 COPY IP"
	var mode_id := str(settings.get("mode_id", "1v1"))
	var ai_diff := str(settings.get("ai_diff", "normal"))
	_room_mode_btn.text = _mode_label(mode_id)
	_room_pts_btn.text = "%d ĐIỂM" % int(settings.get("match_points", 11))
	if _room_ai_btn != null:
		_room_ai_btn.visible = mode_id != "1v1"
		_room_ai_btn.text = _ai_diff_label(ai_diff)
	var c := CatalogDB.get_court(str(settings.get("court_id", "indoor_maple")))
	_room_court_btn.text = "SÂN: " + str(c.get("display_name", "Indoor Maple"))
	var host := OnlineManager.is_host()
	var is_spec := OnlineManager.is_spectator
	_room_mode_btn.disabled = not host
	_room_pts_btn.disabled = not host
	if _room_ai_btn != null:
		_room_ai_btn.disabled = not host
	_room_court_btn.disabled = not host
	if _spec_hint_lbl != null:
		_spec_hint_lbl.visible = is_spec
	if _ready_btn != null:
		_ready_btn.visible = not is_spec
	_start_btn.visible = host and not is_spec


func _on_roster_updated(_roster: Dictionary) -> void:
	var in_room := OnlineManager.is_in_room()
	_nav_bar.visible = not in_room
	_cloud_view.visible = (not in_room) and _active_tab == "cloud"
	_lan_view.visible = (not in_room) and _active_tab == "lan"
	_room_view.visible = in_room
	if _mob_room_tabs != null:
		_mob_room_tabs.visible = in_room
		if in_room:
			_apply_mobile_room_tab()
	if not in_room:
		return

	for c in _roster_box.get_children():
		c.queue_free()

	var mode_id := str(OnlineManager.room_settings.get("mode_id", "1v1"))
	var ai_diff := str(OnlineManager.room_settings.get("ai_diff", "normal"))
	var is_coop := mode_id == "2v2_coop"
	var is_doubles := mode_id == "2v2" or is_coop
	var max_per_team := 2 if is_doubles else 1

	if is_coop:
		_roster_box.add_child(_make_team_header("ĐỘI XANH · 2 NGƯỜI CHƠI (SÂN DƯỚI)", 0, UIPalette.ACCENT_CYAN, OnlineManager.is_spectator and OnlineManager.roster.size() < 2))
		for r: int in range(2):
			var pinfo := OnlineManager.find_peer_for_slot(0, r)
			_roster_box.add_child(_make_roster_slot(pinfo, UIPalette.ACCENT_CYAN, 0, r, true))
		_roster_box.add_child(UIPalette.make_label("ĐỘI ĐỎ · 2 MÁY (%s)" % _ai_diff_label(ai_diff), 12, UIPalette.ACCENT_CORAL, &"extrabold"))
		for r: int in range(2):
			_roster_box.add_child(_make_coop_bot_slot(r + 1, ai_diff))
	else:
		for team: int in [0, 1]:
			var team_col := UIPalette.ACCENT_CYAN if team == 0 else UIPalette.ACCENT_CORAL
			var has_free := false
			for rr: int in range(max_per_team):
				if OnlineManager.find_peer_for_slot(team, rr).is_empty():
					has_free = true
					break
			var can_join_team := has_free and (OnlineManager.is_spectator or OnlineManager.local_team != team)
			var hdr_txt := "ĐỘI XANH (SÂN DƯỚI)" if team == 0 else "ĐỘI ĐỎ (SÂN TRÊN)"
			_roster_box.add_child(_make_team_header(hdr_txt, team, team_col, can_join_team))
			for r: int in range(max_per_team):
				var pinfo := OnlineManager.find_peer_for_slot(team, r)
				_roster_box.add_child(_make_roster_slot(pinfo, team_col, team, r, false))

	# Clickable Spectator Bench inside Room Lobby (Cloud WS): click directly on the Khán Đài box to drop down & watch!
	if OnlineManager.transport == OnlineManager.Transport.CLOUD_WS:
		var specs: Array = OnlineManager.room_spectators
		var max_sp := int(OnlineManager.room_settings.get("max_spectators", 12))
		var sp_lbl_txt := "👁 KHÁN ĐÀI · NGƯỜI XEM (%d/%d)" % [specs.size(), max_sp]
		if OnlineManager.is_spectator:
			_roster_box.add_child(UIPalette.make_label(sp_lbl_txt, 12, UIPalette.ACCENT_GOLD, &"extrabold"))
		else:
			_roster_box.add_child(_make_clickable_header(sp_lbl_txt, UIPalette.ACCENT_GOLD, func() -> void:
				GameBus.ui_clicked.emit()
				OnlineManager.cloud_toggle_spectator()
			))

		for sp_v in specs:
			if sp_v is Dictionary:
				_roster_box.add_child(_make_spectator_slot(sp_v as Dictionary))

		if not OnlineManager.is_spectator:
			var bench_btn := _make_clickable_slot_btn("Xuống Khán đài xem trận", UIPalette.ACCENT_GOLD, func() -> void:
				GameBus.ui_clicked.emit()
				OnlineManager.cloud_toggle_spectator()
			)
			UIPalette.set_button_icon(bench_btn, &"spectator", 22)
			_roster_box.add_child(bench_btn)

	if _start_btn != null and OnlineManager.is_host():
		var cnt := OnlineManager.roster.size()
		_start_btn.disabled = cnt < 2
		_start_btn.text = "⚡ BẮT ĐẦU TRẬN (%d/%d)" % [cnt, OnlineManager.get_max_slots()]


func _make_clickable_header(title: String, col: Color, on_press: Callable) -> Button:
	var btn := Button.new()
	btn.text = title
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", UIPalette.FONT_EXTRABOLD)
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	var empty_st := StyleBoxEmpty.new()
	var hov_st := StyleBoxFlat.new()
	hov_st.bg_color = Color(col.r, col.g, col.b, 0.16)
	hov_st.set_corner_radius_all(6)
	hov_st.content_margin_left = 6
	hov_st.content_margin_right = 6
	btn.add_theme_stylebox_override("normal", empty_st)
	btn.add_theme_stylebox_override("hover", hov_st)
	btn.add_theme_stylebox_override("pressed", hov_st)
	btn.pressed.connect(on_press)
	return btn


func _make_team_header(title: String, team: int, team_col: Color, clickable: bool) -> Control:
	if not clickable:
		return UIPalette.make_label(title, 12, team_col, &"extrabold")
	var cap_t := team
	return _make_clickable_header(title + "  (bấm để vào)", team_col, func() -> void:
		GameBus.ui_clicked.emit()
		if OnlineManager.is_spectator and not _require_online_login():
			return
		OnlineManager.join_team_slot(cap_t, -1)
	)


func _make_clickable_slot_btn(text_label: String, accent: Color, on_press: Callable) -> Button:
	var btn := Button.new()
	btn.text = text_label
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0.0, 44.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", UIPalette.FONT_BOLD)
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.38))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)

	var st_n := StyleBoxFlat.new()
	st_n.bg_color = Color(0.06, 0.10, 0.18, 0.62)
	st_n.set_corner_radius_all(12)
	st_n.set_border_width_all(1)
	st_n.border_color = Color(accent.r, accent.g, accent.b, 0.42)
	st_n.content_margin_left = 14
	st_n.content_margin_right = 14
	st_n.content_margin_top = 8
	st_n.content_margin_bottom = 8

	var st_h := st_n.duplicate() as StyleBoxFlat
	st_h.bg_color = Color(accent.r, accent.g, accent.b, 0.22)
	st_h.border_color = Color(accent.r, accent.g, accent.b, 0.92)
	st_h.set_border_width_all(2)

	var st_p := st_h.duplicate() as StyleBoxFlat
	st_p.bg_color = Color(accent.r, accent.g, accent.b, 0.34)

	btn.add_theme_stylebox_override("normal", st_n)
	btn.add_theme_stylebox_override("hover", st_h)
	btn.add_theme_stylebox_override("pressed", st_p)
	btn.pressed.connect(on_press)
	return btn


func _make_spectator_slot(sinfo: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.10, 0.12, 0.22, 0.84)
	st.set_corner_radius_all(10)
	st.set_border_width_all(1)
	st.border_color = Color(1.0, 0.76, 0.24, 0.52)
	card.add_theme_stylebox_override("panel", st)
	var p := MarginContainer.new()
	p.add_theme_constant_override("margin_left", 12)
	p.add_theme_constant_override("margin_right", 12)
	p.add_theme_constant_override("margin_top", 5)
	p.add_theme_constant_override("margin_bottom", 5)
	card.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)

	var oid := str(sinfo.get("outfit_id", "blaze_red"))
	var sk := HeroSkillDB.get_skill_for_outfit(oid)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(32.0, 32.0)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var p_path := str(sk.get("portrait", ""))
	if ResourceLoader.exists(p_path):
		portrait.texture = load(p_path) as Texture2D
	h.add_child(portrait)

	var plat := str(sinfo.get("platform", "pc"))
	var plat_icon := "📱" if plat.contains("mobile") else ("🌐" if plat.contains("web") else "🖥️")
	var sname := "%s %s" % [plat_icon, str(sinfo.get("name", "Khán giả"))]
	if bool(sinfo.get("verified", false)):
		sname += " ✓"
	if int(sinfo.get("peer_id", -1)) == OnlineManager.local_peer_id:
		sname += " (BẠN)"
	var n_lbl := UIPalette.make_label(sname, 12, UIPalette.TEXT_PRIMARY, &"extrabold")
	n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n_lbl)
	h.add_child(UIPalette.make_label("👁 KHÁN GIẢ", 11, UIPalette.ACCENT_GOLD, &"extrabold"))
	return card


func _make_coop_bot_slot(bot_idx: int, ai_diff: String) -> PanelContainer:
	var card := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.14, 0.08, 0.14, 0.80)
	st.set_corner_radius_all(12)
	st.set_border_width_all(1)
	st.border_color = Color(UIPalette.ACCENT_CORAL.r, UIPalette.ACCENT_CORAL.g, UIPalette.ACCENT_CORAL.b, 0.55)
	card.add_theme_stylebox_override("panel", st)
	var p := MarginContainer.new()
	p.add_theme_constant_override("margin_left", 12)
	p.add_theme_constant_override("margin_right", 12)
	p.add_theme_constant_override("margin_top", 8)
	p.add_theme_constant_override("margin_bottom", 8)
	card.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var name_lbl := UIPalette.make_label("🤖 MÁY #%d  •  Đối thủ Co-op" % bot_idx, 13, UIPalette.TEXT_PRIMARY, &"extrabold")
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(name_lbl)
	h.add_child(UIPalette.make_label(_ai_diff_label(ai_diff), 12, UIPalette.ACCENT_AMBER, &"extrabold"))
	return card


func _make_roster_slot(pinfo: Dictionary, team_col: Color, team: int, role_idx: int, is_coop: bool = false) -> Control:
	if pinfo.is_empty():
		var can_click := OnlineManager.is_spectator or (not is_coop and OnlineManager.local_team != team)
		if can_click:
			var t_name := "ĐỘI XANH" if team == 0 else "ĐỘI ĐỎ"
			var prompt := ("+ Bấm vào đây để lên đánh %s" % t_name) if OnlineManager.is_spectator else ("⇄ Bấm vào đây để chuyển sang %s" % t_name)
			var cap_t := team
			var cap_r := role_idx
			return _make_clickable_slot_btn(prompt, team_col, func() -> void:
				GameBus.ui_clicked.emit()
				if OnlineManager.is_spectator and not _require_online_login():
					return
				OnlineManager.join_team_slot(cap_t, cap_r)
			)

	var card := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.13, 0.24, 0.88) if not pinfo.is_empty() else Color(0.06, 0.09, 0.16, 0.56)
	st.set_corner_radius_all(12)
	st.set_border_width_all(1)
	st.border_color = Color(team_col.r, team_col.g, team_col.b, 0.60 if not pinfo.is_empty() else 0.20)
	card.add_theme_stylebox_override("panel", st)
	UIPalette.make_scroll_card_pass(card)
	var p := MarginContainer.new()
	p.add_theme_constant_override("margin_left", 12)
	p.add_theme_constant_override("margin_right", 12)
	p.add_theme_constant_override("margin_top", 7)
	p.add_theme_constant_override("margin_bottom", 7)
	card.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)

	if pinfo.is_empty():
		var is_2v2 := str(OnlineManager.room_settings.get("mode_id", "1v1")) == "2v2"
		var msg := "⏳ Đang chờ đồng đội tham gia..." if is_coop else ("🤖 Máy sẽ tự động điền nếu bắt đầu ngay" if (is_2v2 and OnlineManager.roster.size() >= 2) else "⏳ Đang chờ người chơi tham gia...")
		h.add_child(UIPalette.make_label(msg, 12, UIPalette.ACCENT_CYAN if ((is_2v2 and OnlineManager.roster.size() >= 2) or is_coop) else UIPalette.TEXT_MUTED, &"medium"))
		return card

	var oid := str(pinfo.get("outfit_id", "blaze_red"))
	var sk := HeroSkillDB.get_skill_for_outfit(oid)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(42.0, 42.0)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var p_path := str(sk.get("portrait", ""))
	if ResourceLoader.exists(p_path):
		portrait.texture = load(p_path) as Texture2D
	h.add_child(portrait)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(info)
	var plat := str(pinfo.get("platform", "pc"))
	var plat_icon := "📱" if plat.contains("mobile") else ("🌐" if plat.contains("web") else "🖥️")
	var pname := "%s %s" % [plat_icon, str(pinfo.get("name", "Player"))]
	if bool(pinfo.get("verified", false)):
		pname += " ✓"
	if bool(pinfo.get("is_host", false)):
		pname += " 👑"
	if int(pinfo.get("peer_id", -1)) == OnlineManager.local_peer_id:
		pname += " (BẠN)"
	info.add_child(UIPalette.make_label(pname, 13, UIPalette.TEXT_PRIMARY, &"extrabold"))
	info.add_child(UIPalette.make_label("%s  •  %s" % [str(sk["hero_name"]), str(sk["badge"])], 11, sk["accent_color"] as Color, &"bold"))

	var is_rdy := bool(pinfo.get("ready", false))
	h.add_child(UIPalette.make_label("SẴN SÀNG ✓" if is_rdy else "ĐANG CHỜ...", 12, UIPalette.ACCENT_MINT if is_rdy else UIPalette.ACCENT_AMBER, &"extrabold"))
	return card


func _on_chat_received(sender_name: String, text: String, team: int) -> void:
	if _chat_log == null:
		return
	var col := UIPalette.ACCENT_GOLD if team < 0 else (UIPalette.ACCENT_CYAN if team == 0 else UIPalette.ACCENT_CORAL)
	var prefix := "👁 " if team < 0 else ""
	var lbl := UIPalette.make_label("[%s%s]: %s" % [prefix, sender_name, text], 12, col.lerp(Color.WHITE, 0.40), &"medium")
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chat_log.add_child(lbl)
	if PlatformProfile.is_mobile() and _mob_room_tab != "chat":
		_mob_chat_unread += 1
		_apply_mobile_room_tab()
	await get_tree().process_frame
	if is_instance_valid(_chat_scroll):
		_chat_scroll.scroll_vertical = int(_chat_scroll.get_v_scroll_bar().max_value)


func _on_ping_updated(ms: int) -> void:
	if _ping_lbl != null:
		_ping_lbl.text = "PING: %d ms" % ms
		_ping_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_MINT if ms < 70 else (UIPalette.ACCENT_AMBER if ms < 140 else UIPalette.ACCENT_CORAL))


func _on_match_launch(cfg: Dictionary) -> void:
	AudioManager.play_skill_ready()
	if PlatformProfile.is_web():
		JavaScriptBridge.eval("window.__bpNotifyMatchFound && window.__bpNotifyMatchFound()")
	GameBus.request_start_online_match.emit(cfg)
