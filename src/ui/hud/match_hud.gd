class_name MatchHUD
extends CanvasLayer

signal reset_pressed
signal rematch_pressed
signal menu_pressed
signal clear_shot(aim_x: float, manual_aim: bool)
signal drop_shot(aim_x: float, manual_aim: bool)
signal smash_shot(aim_x: float, manual_aim: bool)
signal skill_shot(aim_x: float, manual_aim: bool)
signal dash_pressed
signal jump_down
signal jump_up
signal emote_requested(idx: int)
signal drill_cycle_requested
signal camera_cycle_requested
signal spectator_flip_requested
signal spectator_leave_requested

const SPEEDLINES_SHADER: Shader = preload("res://assets/shaders/anime_speedlines.gdshader")
const EMOTE_BUTTON_DEFS: Array[Dictionary] = [
	{"icon": "res://assets/textures/emotes/emote_gg.png", "tip": "GG! [F1]"},
	{"icon": "res://assets/textures/emotes/emote_fire.png", "tip": "Đỉnh cao! [F2]"},
	{"icon": "res://assets/textures/emotes/emote_sweat.png", "tip": "Hụt hơi rồi! [F3]"},
	{"icon": "res://assets/textures/emotes/emote_smug.png", "tip": "Dễ thôi! [F4]"},
	{"icon": "res://assets/textures/emotes/emote_wow.png", "tip": "Không thể tin! [F5]"},
	{"icon": "res://assets/textures/emotes/emote_clap.png", "tip": "Hay lắm! [F6]"},
]

var move_stick: TouchJoystick

var _score_wrap: VBoxContainer
var _score_home_lbl: Label
var _score_away_lbl: Label
var _set_lbl: Label
var _opp_skill_fill: ColorRect
var _practice_banner: PanelContainer
var _practice_drill_btn: Button
var _online_banner: PanelContainer
var _online_names_lbl: Label
var _online_ping_lbl: Label
var _online_spec_lbl: Label
var _emote_wrap: HBoxContainer
var _reset_btn: Button
var _pc_hint_pill: PanelContainer
var _touch_container: Control
var _pause_restart_btn: Button
var _res_lobby_btn: Button
var _spectator_bar: PanelContainer
var _spectator_lbl: Label
var _is_spectator_ui: bool = false
var _emote_bubble: PanelContainer
var _emote_bubble_icon: TextureRect
var _emote_bubble_lbl: Label
var _emote_timer: float = 0.0
var _rally_pill: PanelContainer
var _rally_lbl: Label
var _hud_tex_cache: Dictionary = {}

# Flagship Esports Broadcast Overlays: Radar Speedometer, Match Point/Deuce, Zone Focus, Instant Replay, VS Intro!
var _radar_pill: PanelContainer
var _radar_val_lbl: Label
var _radar_tag_lbl: Label
var _radar_timer: float = 0.0

var _drama_pill: PanelContainer
var _drama_lbl: Label

var _focus_vignette: PanelContainer
var _focus_lbl: Label

var _replay_badge: PanelContainer
var _replay_dot_lbl: Label
var _replay_skip_lbl: Label
var _replay_active: bool = false

var _vs_overlay: Control
var _vs_left_portrait: TextureRect
var _vs_left_name: Label
var _vs_left_skill_icon: TextureRect
var _vs_left_skill: Label
var _vs_right_portrait: TextureRect
var _vs_right_name: Label
var _vs_right_skill_icon: TextureRect
var _vs_right_skill: Label
var _vs_arena_lbl: Label
var _vs_timer: float = 0.0
var _vs_max: float = 1.65

# Official BWF Umpire Callout Pill + Live Vietnamese Sports Commentator Broadcast Ticker!
var _umpire_pill: PanelContainer
var _umpire_lbl: Label
var _umpire_timer: float = 0.0

var _blv_bar: PanelContainer
var _blv_lbl: Label
var _blv_eq_bars: Array[ColorRect] = []
var _blv_timer: float = 0.0

var _toast_lbl: Label
var _toast_timer: float = 0.0
var _timing_lbl: Label
var _timing_timer: float = 0.0
var _timing_max: float = 0.70

var _flash_rect: ColorRect
var _flash_timer: float = 0.0
var _flash_duration: float = 0.14
var _flash_peak: float = 0.0

var _speedlines_rect: ColorRect
var _speedlines_mat: ShaderMaterial
var _speedlines_intensity: float = 0.0
var _speedlines_target: float = 0.0
var _speedlines_pulse_timer: float = 0.0

var _letterbox_top: ColorRect
var _letterbox_bot: ColorRect
var _letterbox_target: float = 0.0
var _letterbox_cur: float = 0.0

var _cutin_panel: PanelContainer
var _cutin_portrait: TextureRect
var _cutin_hero_lbl: Label
var _cutin_title_lbl: Label
var _cutin_sub_lbl: Label
var _cutin_active: bool = false
var _cutin_slide: float = 0.0

# Hero Ultimate Skill Gauge + Athletic Stamina Meter
var _skill_bar_panel: PanelContainer
var _skill_icon_rect: TextureRect
var _skill_bar_fill: ColorRect
var _skill_name_lbl: Label
var _skill_prompt_lbl: Label
var _dash_fill: ColorRect
var _dash_lbl: Label
var _stamina_val_lbl: Label
var _stamina_exhausted_ui: bool = false
var _serve_hint_active: bool = false
var _pc_hint_lbl: Label
var _skill_primary: Color = Color(1.0, 0.42, 0.08)
var _skill_accent: Color = Color(1.0, 0.90, 0.24)
var _skill_pct: float = 0.0
var _mobile_skill_pad: TouchActionPad

# Modals: Pause Menu, Championship Result Screen, & Audio Settings
var _pause_overlay: Control
var _result_overlay: Control
var _res_title_lbl: Label
var _res_score_lbl: Label
var _res_stats_lbl: Label
var _res_reward_lbl: Label
var _res_rank_row: HBoxContainer
var _res_rank_icon: TextureRect
var _res_rank_lbl: Label
var _res_rematch_btn: Button
var _settings_modal: SettingsModal

var _last_usec: int = 0
var _pulse_time: float = 0.0


func _ready() -> void:
	_build_ui()


func _process(_delta: float) -> void:
	# Wall-clock unscaled delta -> silky 60-144 FPS HUD animations even during 0.03x anime time-freeze!
	var now := Time.get_ticks_usec()
	var real_dt := clampf((now - _last_usec) / 1000000.0, 0.001, 0.05) if _last_usec > 0 else 0.016
	_last_usec = now
	_pulse_time += real_dt

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - real_dt)
		if _toast_timer <= 0.0:
			_toast_lbl.visible = false

	if _emote_timer > 0.0 and _emote_bubble != null:
		_emote_timer = maxf(0.0, _emote_timer - real_dt)
		_emote_bubble.modulate.a = clampf(_emote_timer * 2.2, 0.0, 1.0)
		if _emote_timer <= 0.0:
			_emote_bubble.visible = false

	if _radar_timer > 0.0 and _radar_pill != null:
		_radar_timer = maxf(0.0, _radar_timer - real_dt)
		_radar_pill.modulate.a = clampf(_radar_timer * 2.4, 0.0, 1.0)
		if _radar_timer <= 0.0:
			_radar_pill.visible = false

	if _drama_pill != null and _drama_pill.visible:
		var dp := 0.85 + 0.15 * sin(_pulse_time * 9.0)
		_drama_pill.modulate = Color(1.0, dp, dp * 0.85 + 0.15, 1.0)

	if _replay_active and _replay_dot_lbl != null:
		_replay_dot_lbl.modulate.a = 0.35 + 0.65 * absf(sin(_pulse_time * 5.2))

	if _vs_timer > 0.0 and _vs_overlay != null:
		_vs_timer = maxf(0.0, _vs_timer - real_dt)
		if _vs_timer < 0.35:
			_vs_overlay.modulate.a = clampf(_vs_timer / 0.35, 0.0, 1.0)
		else:
			_vs_overlay.modulate.a = 1.0
		if _vs_timer <= 0.0:
			_vs_overlay.visible = false

	if _umpire_timer > 0.0 and _umpire_pill != null:
		_umpire_timer = maxf(0.0, _umpire_timer - real_dt)
		_umpire_pill.modulate.a = clampf(_umpire_timer * 2.5, 0.0, 1.0)
		if _umpire_timer <= 0.0:
			_umpire_pill.visible = false

	if _blv_timer > 0.0 and _blv_bar != null:
		_blv_timer = maxf(0.0, _blv_timer - real_dt)
		_blv_bar.modulate.a = clampf(_blv_timer * 2.2, 0.0, 1.0)
		var am := get_node_or_null("/root/AudioManager")
		var speaking: bool = am != null and am.has_method("is_commentator_speaking") and bool(am.call("is_commentator_speaking"))
		for bi: int in range(_blv_eq_bars.size()):
			var b := _blv_eq_bars[bi]
			var h := (6.0 + 13.0 * absf(sin(_pulse_time * (13.0 + float(bi) * 3.1) + float(bi)))) if speaking else 4.0
			b.custom_minimum_size.y = h
		if _blv_timer <= 0.0:
			_blv_bar.visible = false

	if _timing_timer > 0.0 and _timing_lbl != null:
		_timing_timer = maxf(0.0, _timing_timer - real_dt)
		var p := 1.0 - clampf(_timing_timer / maxf(_timing_max, 0.01), 0.0, 1.0)
		_timing_lbl.offset_top = lerpf(154.0, 128.0, p)
		_timing_lbl.offset_bottom = _timing_lbl.offset_top + 42.0
		_timing_lbl.modulate.a = clampf((1.0 - p) * 2.2, 0.0, 1.0)
		if _timing_timer <= 0.0:
			_timing_lbl.visible = false

	if _flash_timer > 0.0 and _flash_rect != null:
		_flash_timer = maxf(0.0, _flash_timer - real_dt)
		var frac := clampf(_flash_timer / maxf(_flash_duration, 0.01), 0.0, 1.0)
		_flash_rect.color.a = _flash_peak * frac * frac
		if _flash_timer <= 0.0:
			_flash_rect.visible = false

	if _speedlines_pulse_timer > 0.0:
		_speedlines_pulse_timer -= real_dt
		if _speedlines_pulse_timer <= 0.0 and not _cutin_active:
			_speedlines_target = 0.0

	if _speedlines_mat != null and (absf(_speedlines_intensity - _speedlines_target) > 0.0005 or _speedlines_rect.visible):
		_speedlines_intensity = lerpf(_speedlines_intensity, _speedlines_target, 1.0 - exp(-12.0 * real_dt))
		if _speedlines_intensity <= 0.004 and _speedlines_target <= 0.0:
			_speedlines_intensity = 0.0
		_speedlines_mat.set_shader_parameter("intensity", _speedlines_intensity)
		_speedlines_rect.visible = _speedlines_intensity > 0.005

	if _letterbox_top != null and _letterbox_bot != null and (absf(_letterbox_cur - _letterbox_target) > 0.08 or _letterbox_top.visible):
		_letterbox_cur = lerpf(_letterbox_cur, _letterbox_target, 1.0 - exp(-11.0 * real_dt))
		if _letterbox_cur <= 0.5 and _letterbox_target <= 0.0:
			_letterbox_cur = 0.0
		_letterbox_top.offset_bottom = _letterbox_cur
		_letterbox_bot.offset_top = -_letterbox_cur
		var vis := _letterbox_cur > 1.0
		_letterbox_top.visible = vis
		_letterbox_bot.visible = vis

	if _cutin_panel != null:
		var want_s := 1.0 if _cutin_active else 0.0
		if absf(_cutin_slide - want_s) > 0.001 or _cutin_panel.visible:
			_cutin_slide = lerpf(_cutin_slide, want_s, 1.0 - exp(-14.0 * real_dt))
			if _cutin_slide <= 0.015 and not _cutin_active:
				_cutin_slide = 0.0
			_cutin_panel.visible = _cutin_slide > 0.02
			if _cutin_panel.visible:
				_cutin_panel.modulate.a = clampf(_cutin_slide * 1.4, 0.0, 1.0)
				_cutin_panel.offset_left = lerpf(-540.0, 34.0, _cutin_slide)
				_cutin_panel.offset_right = _cutin_panel.offset_left + 460.0

	if _skill_bar_panel != null and _skill_pct >= 100.0:
		var p := 0.88 + 0.12 * sin(_pulse_time * 10.0)
		_skill_bar_panel.modulate = Color(1.0, p, p * 0.92 + 0.08, 1.0)
		if _mobile_skill_pad != null:
			_mobile_skill_pad.modulate = Color(1.0, 1.0, 0.8 + 0.2 * sin(_pulse_time * 12.0), 1.0)
	elif _skill_bar_panel != null:
		_skill_bar_panel.modulate = Color.WHITE
		if _mobile_skill_pad != null:
			_mobile_skill_pad.modulate = Color(0.55, 0.58, 0.65, 0.65)


func is_settings_open() -> bool:
	return _settings_modal != null and _settings_modal.visible


func close_settings() -> void:
	if _settings_modal != null:
		_settings_modal.close_modal()


func is_paused() -> bool:
	return _pause_overlay != null and _pause_overlay.visible


func is_result_open() -> bool:
	return _result_overlay != null and _result_overlay.visible


func is_modal_blocking() -> bool:
	return is_settings_open() or is_paused() or is_result_open()


func toggle_pause() -> void:
	if _pause_overlay == null:
		return
	var bus := get_node_or_null("/root/GameBus")
	if bus != null:
		bus.ui_clicked.emit()
	_pause_overlay.visible = not _pause_overlay.visible


func close_all_modals() -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = false
	if _result_overlay != null:
		_result_overlay.visible = false
	if _settings_modal != null:
		_settings_modal.visible = false


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1. Full-screen Radial Anime Speedlines Shader Overlay
	_speedlines_rect = ColorRect.new()
	_speedlines_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_speedlines_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speedlines_mat = ShaderMaterial.new()
	_speedlines_mat.shader = SPEEDLINES_SHADER
	_speedlines_mat.set_shader_parameter("intensity", 0.0)
	_speedlines_rect.material = _speedlines_mat
	_speedlines_rect.visible = false
	root.add_child(_speedlines_rect)

	# 2. Cinematic 2.35:1 Widescreen Letterbox Bars
	_letterbox_top = ColorRect.new()
	_letterbox_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_letterbox_top.offset_top = 0.0
	_letterbox_top.offset_bottom = 0.0
	_letterbox_top.color = Color(0.02, 0.03, 0.06, 0.96)
	_letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox_top.visible = false
	root.add_child(_letterbox_top)

	_letterbox_bot = ColorRect.new()
	_letterbox_bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_letterbox_bot.offset_top = 0.0
	_letterbox_bot.offset_bottom = 0.0
	_letterbox_bot.color = Color(0.02, 0.03, 0.06, 0.96)
	_letterbox_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox_bot.visible = false
	root.add_child(_letterbox_bot)

	# 3. Manga Impact Flash Overlay
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1.0, 0.90, 0.48, 0.0)
	_flash_rect.visible = false
	root.add_child(_flash_rect)

	# 4. Anime Hero Ultimate Cut-In Banner
	_build_cutin_banner(root)

	# 4b. Zone Focus Bullet-Time Edge Glow + Instant Replay Broadcast Banner + Esports VS Intro!
	_build_broadcast_overlays(root)

	# 5. Top-center BWF Scoreboard + Opponent Skill Meter + Practice Banner
	_score_wrap = VBoxContainer.new()
	_score_wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_score_wrap.offset_left = -124.0
	_score_wrap.offset_right = 124.0
	_score_wrap.offset_top = 12.0
	_score_wrap.offset_bottom = 98.0
	_score_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	_score_wrap.add_theme_constant_override("separation", 4)
	_score_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_score_wrap)

	var score_panel := PanelContainer.new()
	score_panel.custom_minimum_size = Vector2(228.0, 46.0)
	var sb_st := StyleBoxFlat.new()
	sb_st.bg_color = Color(0.07, 0.10, 0.16, 0.92)
	sb_st.set_corner_radius_all(22)
	sb_st.set_border_width_all(2)
	sb_st.border_color = Color(1.0, 1.0, 1.0, 0.18)
	score_panel.add_theme_stylebox_override("panel", sb_st)
	_score_wrap.add_child(score_panel)

	var sr := HBoxContainer.new()
	sr.alignment = BoxContainer.ALIGNMENT_CENTER
	sr.add_theme_constant_override("separation", 18)
	score_panel.add_child(sr)

	_score_home_lbl = UIPalette.make_label("0", 28, Color(0.26, 0.92, 0.64), &"extrabold")
	var dash := UIPalette.make_label("—", 20, Color(0.65, 0.72, 0.82), &"extrabold")
	_score_away_lbl = UIPalette.make_label("0", 28, Color(0.98, 0.42, 0.64), &"extrabold")
	sr.add_child(_score_home_lbl)
	sr.add_child(dash)
	sr.add_child(_score_away_lbl)

	var sub_pill := PanelContainer.new()
	sub_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sub_st := StyleBoxFlat.new()
	sub_st.bg_color = Color(0.08, 0.10, 0.15, 0.84)
	sub_st.set_corner_radius_all(10)
	sub_st.content_margin_left = 10
	sub_st.content_margin_right = 10
	sub_st.content_margin_top = 2
	sub_st.content_margin_bottom = 2
	sub_pill.add_theme_stylebox_override("panel", sub_st)
	_score_wrap.add_child(sub_pill)

	_set_lbl = UIPalette.make_label("SET 1  •  0 - 0  •  ĐƠN", 10, Color(0.84, 0.90, 0.96), &"extrabold")
	sub_pill.add_child(_set_lbl)

	var opp_bg := ColorRect.new()
	opp_bg.custom_minimum_size = Vector2(120.0, 4.0)
	opp_bg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	opp_bg.color = Color(0.10, 0.14, 0.22, 0.75)
	_score_wrap.add_child(opp_bg)
	_opp_skill_fill = ColorRect.new()
	_opp_skill_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_opp_skill_fill.offset_right = 20.0
	_opp_skill_fill.color = Color(0.98, 0.36, 0.56, 0.95)
	opp_bg.add_child(_opp_skill_fill)

	# Practice mode quick-tip banner + clickable Drill selector (top-center)
	_practice_banner = PanelContainer.new()
	_practice_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_practice_banner.offset_left = -310.0
	_practice_banner.offset_right = 310.0
	_practice_banner.offset_top = 12.0
	_practice_banner.offset_bottom = 52.0
	_practice_banner.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.24, 0.90, 0.72, 0.55), 14))
	_practice_banner.visible = false
	root.add_child(_practice_banner)
	var p_row := HBoxContainer.new()
	p_row.alignment = BoxContainer.ALIGNMENT_CENTER
	p_row.add_theme_constant_override("separation", 10)
	_practice_banner.add_child(p_row)
	var p_lbl := UIPalette.make_label("[1-9, 0] 10 HERO  •  [Q] TUYỆT KỸ", 12, UIPalette.ACCENT_MINT, &"extrabold")
	p_row.add_child(p_lbl)
	_practice_drill_btn = UIPalette.make_button("[F7] TỰ DO", &"glass", Vector2(180.0, 28.0), 11)
	_practice_drill_btn.pressed.connect(func() -> void: drill_cycle_requested.emit())
	p_row.add_child(_practice_drill_btn)

	# Online PvP / Tournament Match Info Strip (below scoreboard)
	_online_banner = PanelContainer.new()
	_online_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_online_banner.offset_left = -210.0
	_online_banner.offset_right = 210.0
	_online_banner.offset_top = 98.0
	_online_banner.offset_bottom = 124.0
	_online_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_online_banner.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.20, 0.86, 1.0, 0.45), 10))
	_online_banner.visible = false
	root.add_child(_online_banner)
	var ob_row := HBoxContainer.new()
	ob_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ob_row.add_theme_constant_override("separation", 12)
	_online_banner.add_child(ob_row)
	_online_names_lbl = UIPalette.make_label("BẠN  vs  ĐỐI THỦ", 11, UIPalette.TEXT_PRIMARY, &"extrabold")
	_online_ping_lbl = UIPalette.make_label("PING 18ms", 11, UIPalette.ACCENT_MINT, &"extrabold")
	_online_spec_lbl = UIPalette.make_label("👁 0", 11, UIPalette.ACCENT_GOLD, &"extrabold")
	_online_spec_lbl.visible = false
	ob_row.add_child(_online_names_lbl)
	ob_row.add_child(_online_ping_lbl)
	ob_row.add_child(_online_spec_lbl)

	# Animated Quick Emote Speech Bubble with Nano Banana Chibi Sticker (top-left below pause button)
	_emote_bubble = PanelContainer.new()
	_emote_bubble.position = Vector2(18.0, 68.0)
	_emote_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_emote_bubble.add_theme_stylebox_override("panel", UIPalette.make_glass_card(UIPalette.ACCENT_AMBER, 14))
	_emote_bubble.visible = false
	root.add_child(_emote_bubble)
	var ep := MarginContainer.new()
	ep.add_theme_constant_override("margin_left", 10)
	ep.add_theme_constant_override("margin_right", 14)
	ep.add_theme_constant_override("margin_top", 5)
	ep.add_theme_constant_override("margin_bottom", 5)
	_emote_bubble.add_child(ep)
	var er := HBoxContainer.new()
	er.alignment = BoxContainer.ALIGNMENT_CENTER
	er.add_theme_constant_override("separation", 8)
	ep.add_child(er)
	_emote_bubble_icon = TextureRect.new()
	_emote_bubble_icon.custom_minimum_size = Vector2(36.0, 36.0)
	_emote_bubble_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_emote_bubble_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emote_bubble_icon.visible = false
	er.add_child(_emote_bubble_icon)
	_emote_bubble_lbl = UIPalette.make_label("Yuna: ĐỈNH CAO!", 14, Color(1.0, 0.94, 0.60), &"extrabold")
	er.add_child(_emote_bubble_lbl)

	# Sleek Collapsible Quick-Emote Toggle (6 Nano Banana Chibi Stickers; F1-F6 hotkeys always work!)
	_emote_wrap = HBoxContainer.new()
	_emote_wrap.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_emote_wrap.position = Vector2(70.0, 16.0)
	_emote_wrap.add_theme_constant_override("separation", 6)
	if PlatformProfile.is_mobile():
		_emote_wrap.position = Vector2(320.0, 16.0)
	root.add_child(_emote_wrap)

	var emote_drawer := HBoxContainer.new()
	emote_drawer.add_theme_constant_override("separation", 5)
	emote_drawer.visible = false

	var emote_toggle := UIPalette.make_button("", &"glass", Vector2(40.0, 38.0), 15)
	emote_toggle.tooltip_text = "Biểu cảm Chibi [F1-F6]"
	var tog_tex := _load_hud_tex(str(EMOTE_BUTTON_DEFS[0]["icon"]))
	if tog_tex != null:
		emote_toggle.icon = tog_tex
		emote_toggle.expand_icon = true
		emote_toggle.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		emote_toggle.text = "😊"
	emote_toggle.pressed.connect(func() -> void:
		emote_drawer.visible = not emote_drawer.visible
	)
	_emote_wrap.add_child(emote_toggle)
	_emote_wrap.add_child(emote_drawer)

	for ei: int in range(EMOTE_BUTTON_DEFS.size()):
		var edef: Dictionary = EMOTE_BUTTON_DEFS[ei]
		var eb := UIPalette.make_button("", &"glass", Vector2(40.0, 38.0), 13)
		eb.tooltip_text = str(edef["tip"])
		var etex := _load_hud_tex(str(edef["icon"]))
		if etex != null:
			eb.icon = etex
			eb.expand_icon = true
			eb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			eb.text = "F%d" % (ei + 1)
		var captured_i := ei
		eb.pressed.connect(func() -> void:
			emote_drawer.visible = false
			emote_requested.emit(captured_i)
		)
		emote_drawer.add_child(eb)

	# Rally Combo Streak Pill (top-right under buttons)
	_rally_pill = PanelContainer.new()
	_rally_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_rally_pill.offset_left = -156.0
	_rally_pill.offset_right = -16.0
	_rally_pill.offset_top = 62.0
	_rally_pill.offset_bottom = 94.0
	_rally_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rally_pill.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 0.72, 0.18, 0.70), 12))
	_rally_pill.visible = false
	root.add_child(_rally_pill)
	_rally_lbl = UIPalette.make_label("5 HITS 🔥", 13, Color(1.0, 0.88, 0.30), &"extrabold")
	_rally_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rally_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rally_pill.add_child(_rally_lbl)

	# Top-left Pause / Menu button
	var pause_btn := UIPalette.make_button("❚❚", &"glass", Vector2(46.0, 38.0), 15)
	pause_btn.position = Vector2(16.0, 16.0)
	pause_btn.pressed.connect(func() -> void: toggle_pause())
	root.add_child(pause_btn)

	# Top-right Camera View + Settings + Reset buttons
	var util := HBoxContainer.new()
	util.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	util.offset_left = -168.0
	util.offset_right = -16.0
	util.offset_top = 16.0
	util.offset_bottom = 54.0
	util.alignment = BoxContainer.ALIGNMENT_END
	util.add_theme_constant_override("separation", 8)
	root.add_child(util)

	var cam_btn := UIPalette.make_button("", &"glass", Vector2(44.0, 38.0), 16)
	UIPalette.set_button_icon(cam_btn, &"camera", 24)
	cam_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cam_btn.tooltip_text = "Đổi góc nhìn [V]"
	cam_btn.pressed.connect(func() -> void: camera_cycle_requested.emit())
	util.add_child(cam_btn)

	var gear_btn := UIPalette.make_button("", &"glass", Vector2(44.0, 38.0), 17)
	UIPalette.set_button_icon(gear_btn, &"settings", 24)
	gear_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_btn.tooltip_text = "Cài đặt"
	gear_btn.pressed.connect(func() -> void:
		var bus := get_node_or_null("/root/GameBus")
		if bus != null:
			bus.ui_clicked.emit()
		if _settings_modal != null:
			_settings_modal.open_modal()
	)
	util.add_child(gear_btn)

	_reset_btn = UIPalette.make_button("↻", &"glass", Vector2(44.0, 38.0), 16)
	_reset_btn.pressed.connect(func() -> void: reset_pressed.emit())
	util.add_child(_reset_btn)

	# Main Event / Point Toast
	_toast_lbl = UIPalette.make_label("", 34, Color(1.0, 0.96, 0.65), &"extrabold")
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -300.0
	_toast_lbl.offset_right = 300.0
	_toast_lbl.offset_top = 136.0
	_toast_lbl.offset_bottom = 186.0
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.14, 0.95))
	_toast_lbl.add_theme_constant_override("outline_size", 8)
	_toast_lbl.visible = false
	root.add_child(_toast_lbl)

	# Crisp Timing Mastery Tag ("PERFECT!", "MAX SMASH!", "NET KILL!")
	_timing_lbl = UIPalette.make_label("", 22, Color(1.0, 0.86, 0.22), &"extrabold")
	_timing_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_timing_lbl.offset_left = -200.0
	_timing_lbl.offset_right = 200.0
	_timing_lbl.offset_top = 152.0
	_timing_lbl.offset_bottom = 194.0
	_timing_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timing_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.12, 0.96))
	_timing_lbl.add_theme_constant_override("outline_size", 6)
	_timing_lbl.visible = false
	root.add_child(_timing_lbl)

	# 6. Hero Ultimate Skill Gauge + Dash Meter
	_build_skill_gauge(root)

	# 7. Platform Controls & Spectator Bar
	if PlatformProfile.is_mobile():
		_build_mobile_controls(root)
	else:
		_build_pc_controls_hint(root)
	_build_spectator_bar(root)

	# 8. Pause Modal, Match Result Modal, & Settings Modal
	_build_pause_modal(root)
	_build_result_modal(root)
	_settings_modal = SettingsModal.new()
	root.add_child(_settings_modal)


func _build_cutin_banner(root: Control) -> void:
	_cutin_panel = PanelContainer.new()
	_cutin_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_cutin_panel.offset_left = -540.0
	_cutin_panel.offset_right = -80.0
	_cutin_panel.offset_top = -82.0
	_cutin_panel.offset_bottom = 82.0
	_cutin_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_panel.visible = false
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.04, 0.07, 0.14, 0.94)
	st.set_corner_radius_all(18)
	st.border_width_left = 7
	st.border_width_bottom = 4
	st.border_width_top = 2
	st.border_width_right = 2
	st.border_color = Color(1.0, 0.62, 0.16, 1.0)
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	st.shadow_size = 28
	_cutin_panel.add_theme_stylebox_override("panel", st)
	root.add_child(_cutin_panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	_cutin_panel.add_child(pad)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	pad.add_child(row)

	_cutin_portrait = TextureRect.new()
	_cutin_portrait.custom_minimum_size = Vector2(114.0, 130.0)
	_cutin_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cutin_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	row.add_child(_cutin_portrait)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	row.add_child(col)

	_cutin_hero_lbl = UIPalette.make_label("SUNNY YUNA • TUYỆT KỸ", 12, UIPalette.ACCENT_AMBER, &"extrabold")
	_cutin_title_lbl = UIPalette.make_label("SOLAR METEOR", 30, UIPalette.TEXT_PRIMARY, &"extrabold")
	_cutin_title_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.12, 0.96))
	_cutin_title_lbl.add_theme_constant_override("outline_size", 7)
	_cutin_sub_lbl = UIPalette.make_label("Thiên Thạch Thái Dương", 14, Color(0.92, 0.96, 1.0, 0.92), &"bold")
	col.add_child(_cutin_hero_lbl)
	col.add_child(_cutin_title_lbl)
	col.add_child(_cutin_sub_lbl)


func _build_skill_gauge(root: Control) -> void:
	_skill_bar_panel = PanelContainer.new()
	if PlatformProfile.is_mobile():
		_skill_bar_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_skill_bar_panel.offset_left = 72.0
		_skill_bar_panel.offset_right = 310.0
		_skill_bar_panel.offset_top = 14.0
		_skill_bar_panel.offset_bottom = 84.0
	else:
		_skill_bar_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_skill_bar_panel.offset_left = 18.0
		_skill_bar_panel.offset_right = 304.0
		_skill_bar_panel.offset_top = -98.0
		_skill_bar_panel.offset_bottom = -16.0
	_skill_bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_bar_panel.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 0.68, 0.20, 0.55), 14))
	root.add_child(_skill_bar_panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	_skill_bar_panel.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	pad.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	_skill_icon_rect = TextureRect.new()
	_skill_icon_rect.custom_minimum_size = Vector2(24.0, 24.0)
	_skill_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_skill_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_skill_icon_rect.visible = false
	head.add_child(_skill_icon_rect)
	_skill_name_lbl = UIPalette.make_label("SOLAR METEOR", 12, UIPalette.TEXT_PRIMARY, &"extrabold")
	_skill_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skill_prompt_lbl = UIPalette.make_label("0%", 12, UIPalette.ACCENT_AMBER, &"extrabold")
	head.add_child(_skill_name_lbl)
	head.add_child(_skill_prompt_lbl)

	var track := ColorRect.new()
	track.custom_minimum_size = Vector2(0.0, 10.0)
	track.color = Color(0.05, 0.08, 0.14, 0.85)
	v.add_child(track)

	_skill_bar_fill = ColorRect.new()
	_skill_bar_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_skill_bar_fill.offset_right = 80.0
	_skill_bar_fill.color = _skill_primary
	track.add_child(_skill_bar_fill)

	# Compact Athletic Stamina Bar (governs Jump, Dash, and heavy Smashes; turns amber -> flashing red when exhausted!)
	var dash_row := HBoxContainer.new()
	dash_row.add_theme_constant_override("separation", 7)
	v.add_child(dash_row)

	_dash_lbl = UIPalette.make_label("THỂ LỰC", 10, UIPalette.ACCENT_MINT, &"extrabold")
	dash_row.add_child(_dash_lbl)

	var d_track := ColorRect.new()
	d_track.custom_minimum_size = Vector2(0.0, 7.0)
	d_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d_track.color = Color(0.05, 0.08, 0.14, 0.85)
	dash_row.add_child(d_track)

	_dash_fill = ColorRect.new()
	_dash_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_dash_fill.offset_right = 156.0
	_dash_fill.color = UIPalette.ACCENT_MINT
	d_track.add_child(_dash_fill)

	_stamina_val_lbl = UIPalette.make_label("100%", 10, UIPalette.ACCENT_MINT, &"extrabold")
	_stamina_val_lbl.custom_minimum_size = Vector2(36.0, 0.0)
	_stamina_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dash_row.add_child(_stamina_val_lbl)


func _build_pc_controls_hint(root: Control) -> void:
	_pc_hint_pill = PanelContainer.new()
	_pc_hint_pill.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pc_hint_pill.offset_left = -636.0
	_pc_hint_pill.offset_right = -16.0
	_pc_hint_pill.offset_top = -44.0
	_pc_hint_pill.offset_bottom = -14.0
	_pc_hint_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.09, 0.16, 0.66)
	st.set_corner_radius_all(12)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	_pc_hint_pill.add_theme_stylebox_override("panel", st)
	root.add_child(_pc_hint_pill)

	_pc_hint_lbl = UIPalette.make_label("", 10, Color(0.84, 0.90, 0.96, 0.72), &"medium")
	_pc_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pc_hint_pill.add_child(_pc_hint_lbl)
	refresh_pc_controls_hint()


func _build_spectator_bar(root: Control) -> void:
	_spectator_bar = PanelContainer.new()
	_spectator_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_spectator_bar.offset_left = -315.0
	_spectator_bar.offset_right = 315.0
	_spectator_bar.offset_top = -62.0
	_spectator_bar.offset_bottom = -14.0
	_spectator_bar.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 0.74, 0.24, 0.72), 16))
	_spectator_bar.visible = false
	root.add_child(_spectator_bar)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	_spectator_bar.add_child(pad)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	pad.add_child(row)

	row.add_child(UIPalette.make_icon_rect(&"spectator", 22.0))
	_spectator_lbl = UIPalette.make_label("ĐANG XEM TRỰC TIẾP  •  1 người xem", 12, UIPalette.ACCENT_GOLD, &"extrabold")
	_spectator_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_spectator_lbl)

	var flip_btn := UIPalette.make_button("⇄ ĐỔI SÂN [TAB]", &"glass", Vector2(126.0, 32.0), 11)
	flip_btn.pressed.connect(func() -> void: spectator_flip_requested.emit())
	row.add_child(flip_btn)

	var cam_s_btn := UIPalette.make_button("CAMERA [V]", &"glass", Vector2(114.0, 32.0), 11)
	UIPalette.set_button_icon(cam_s_btn, &"camera", 18)
	cam_s_btn.pressed.connect(func() -> void: camera_cycle_requested.emit())
	row.add_child(cam_s_btn)

	var leave_s_btn := UIPalette.make_button("✕ RỜI PHÒNG", &"amber", Vector2(108.0, 32.0), 11)
	leave_s_btn.pressed.connect(func() -> void: spectator_leave_requested.emit())
	row.add_child(leave_s_btn)


func set_serve_controls_hint(is_local_serving: bool) -> void:
	_serve_hint_active = is_local_serving
	refresh_pc_controls_hint()


func refresh_pc_controls_hint() -> void:
	if _pc_hint_lbl == null:
		return
	if _serve_hint_active:
		_pc_hint_lbl.text = "GIAO CẦU: Chuột trái (Cao) · Chuột phải (Ngắn) · SPACE (Vẩy nhanh)"
		_pc_hint_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45, 0.96))
		return
	_pc_hint_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96, 0.72))
	var us := get_node_or_null("/root/UserSettings")
	var dkl: String = str(us.call("get_dash_key_label")) if (us != null and us.has_method("get_dash_key_label")) else "SHIFT"
	_pc_hint_lbl.text = "WASD Chạy · %s Lướt · SPACE Nhảy · Chuột Đánh · Q Tuyệt Kỹ" % dkl


func _build_mobile_controls(root: Control) -> void:
	_touch_container = Control.new()
	_touch_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_touch_container)

	move_stick = TouchJoystick.new()
	move_stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	move_stick.offset_left = 30.0
	move_stick.offset_right = 210.0
	move_stick.offset_top = -210.0
	move_stick.offset_bottom = -30.0
	_touch_container.add_child(move_stick)

	var clear_pad := _add_pad(_touch_container, "CLEAR", UIPalette.ACCENT_BLUE, Vector2(-118.0, -118.0), 86.0)
	clear_pad.shot_triggered.connect(func(ax: float, man: bool) -> void: clear_shot.emit(ax, man))

	var smash_pad := _add_pad(_touch_container, "SMASH", UIPalette.ACCENT_CORAL, Vector2(-214.0, -172.0), 92.0)
	smash_pad.shot_triggered.connect(func(ax: float, man: bool) -> void: smash_shot.emit(ax, man))

	var drop_pad := _add_pad(_touch_container, "DROP", UIPalette.ACCENT_MINT, Vector2(-298.0, -108.0), 80.0)
	drop_pad.shot_triggered.connect(func(ax: float, man: bool) -> void: drop_shot.emit(ax, man))

	_mobile_skill_pad = _add_pad(_touch_container, "SKILL", UIPalette.ACCENT_AMBER, Vector2(-114.0, -222.0), 82.0)
	_mobile_skill_pad.shot_triggered.connect(func(ax: float, man: bool) -> void: skill_shot.emit(ax, man))

	var dash_pad := _add_pad(_touch_container, "LƯỚT", UIPalette.ACCENT_CYAN, Vector2(-298.0, -206.0), 74.0)
	dash_pad.instant_fire = true
	dash_pad.pad_pressed.connect(func() -> void: dash_pressed.emit())

	# Dedicated Hold-and-Release JUMP pad -> full Mobile parity for Fake Jump & Charged Jump Smash!
	var jump_pad := _add_pad(_touch_container, "NHẢY", UIPalette.ACCENT_GOLD, Vector2(-206.0, -264.0), 76.0)
	jump_pad.hold_mode = true
	jump_pad.pad_pressed.connect(func() -> void: jump_down.emit())
	jump_pad.pad_released.connect(func() -> void: jump_up.emit())


func _add_pad(parent: Control, lbl: String, col: Color, off: Vector2, dia: float) -> TouchActionPad:
	var p := TouchActionPad.new()
	p.label_text = lbl
	p.accent_color = col
	p.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	p.offset_left = off.x
	p.offset_right = off.x + dia
	p.offset_top = off.y
	p.offset_bottom = off.y + dia
	parent.add_child(p)
	return p


func _build_pause_modal(root: Control) -> void:
	_pause_overlay = Control.new()
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_overlay.visible = false
	root.add_child(_pause_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.06, 0.12, 0.62)
	_pause_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(360.0, 0.0)
	card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.24, 0.90, 0.72, 0.55), 22))
	center.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 24)
	pad.add_theme_constant_override("margin_right", 24)
	pad.add_theme_constant_override("margin_top", 22)
	pad.add_theme_constant_override("margin_bottom", 22)
	card.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pad.add_child(v)

	var ttl := UIPalette.make_label("TẠM DỪNG", 24, UIPalette.TEXT_PRIMARY, &"extrabold")
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ttl)

	var b_resume := UIPalette.make_button("TIẾP TỤC", &"mint", Vector2(0.0, 44.0), 15)
	b_resume.pressed.connect(func() -> void: toggle_pause())
	v.add_child(b_resume)

	_pause_restart_btn = UIPalette.make_button("ĐẤU LẠI TỪ ĐẦU", &"primary", Vector2(0.0, 44.0), 14)
	_pause_restart_btn.pressed.connect(func() -> void:
		_pause_overlay.visible = false
		rematch_pressed.emit()
	)
	v.add_child(_pause_restart_btn)

	var b_audio := UIPalette.make_button("⚙ CÀI ĐẶT ÂM THANH", &"glass", Vector2(0.0, 42.0), 14)
	b_audio.pressed.connect(func() -> void:
		if _settings_modal != null:
			_settings_modal.open_modal()
	)
	v.add_child(b_audio)

	var b_menu := UIPalette.make_button("VỀ SẢNH CHÍNH", &"amber", Vector2(0.0, 44.0), 14)
	b_menu.pressed.connect(func() -> void:
		_pause_overlay.visible = false
		menu_pressed.emit()
	)
	v.add_child(b_menu)


func _build_result_modal(root: Control) -> void:
	_result_overlay = Control.new()
	_result_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_overlay.visible = false
	root.add_child(_result_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.05, 0.10, 0.56)
	_result_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(440.0, 0.0)
	card.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 0.80, 0.24, 0.72), 24))
	center.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 28)
	pad.add_theme_constant_override("margin_right", 28)
	pad.add_theme_constant_override("margin_top", 24)
	pad.add_theme_constant_override("margin_bottom", 24)
	card.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pad.add_child(v)

	_res_title_lbl = UIPalette.make_label("CHIẾN THẮNG!", 34, UIPalette.ACCENT_MINT, &"extrabold")
	_res_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_res_title_lbl)

	_res_score_lbl = UIPalette.make_label("SET 2 - 0  •  11 - 7", 18, UIPalette.TEXT_PRIMARY, &"extrabold")
	_res_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_res_score_lbl)

	_res_stats_lbl = UIPalette.make_label("", 13, Color(0.86, 0.92, 0.98), &"bold")
	_res_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_res_stats_lbl)

	_res_reward_lbl = UIPalette.make_label("+75 XU  •  +95 XP", 16, UIPalette.ACCENT_AMBER, &"extrabold")
	_res_reward_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_res_reward_lbl)

	_res_rank_row = HBoxContainer.new()
	_res_rank_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_res_rank_row.add_theme_constant_override("separation", 8)
	_res_rank_row.visible = false
	v.add_child(_res_rank_row)

	_res_rank_icon = TextureRect.new()
	_res_rank_icon.custom_minimum_size = Vector2(30.0, 30.0)
	_res_rank_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_res_rank_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_res_rank_icon.visible = false
	_res_rank_row.add_child(_res_rank_icon)

	_res_rank_lbl = UIPalette.make_label("", 14, UIPalette.ACCENT_GOLD, &"extrabold")
	_res_rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_res_rank_row.add_child(_res_rank_lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)

	_res_rematch_btn = UIPalette.make_button("ĐẤU LẠI", &"mint", Vector2(0.0, 48.0), 15)
	_res_rematch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_rematch_btn.pressed.connect(func() -> void: rematch_pressed.emit())
	row.add_child(_res_rematch_btn)

	_res_lobby_btn = UIPalette.make_button("VỀ SẢNH", &"amber", Vector2(0.0, 48.0), 15)
	_res_lobby_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_lobby_btn.pressed.connect(func() -> void: menu_pressed.emit())
	row.add_child(_res_lobby_btn)


func show_match_result(summary: Dictionary) -> void:
	if _result_overlay == null:
		return
	var won := bool(summary.get("won", true))
	var is_champ := bool(summary.get("is_champion", false))
	var is_tour := bool(summary.get("is_tournament", false))
	var is_onl := bool(summary.get("is_online", false))
	var is_spec := bool(summary.get("is_spectator", false))
	if is_spec:
		var w_name := str(summary.get("winner_name", "ĐỘI THẮNG")).to_upper()
		_res_title_lbl.text = "🏆 %s THẮNG!" % w_name
		_res_title_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_GOLD)
		if _res_rematch_btn != null:
			_res_rematch_btn.visible = false
		if _res_lobby_btn != null:
			_res_lobby_btn.text = "VỀ SẢNH ONLINE"
	else:
		if _res_rematch_btn != null:
			_res_rematch_btn.visible = true
		if _res_lobby_btn != null:
			_res_lobby_btn.text = "VỀ SẢNH"
		if is_champ:
			_res_title_lbl.text = "🏆 VÔ ĐỊCH GRAND SLAM!"
			_res_title_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_AMBER)
		else:
			_res_title_lbl.text = "🏆 CHIẾN THẮNG!" if won else "THUA CUỘC"
			_res_title_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_MINT if won else UIPalette.ACCENT_CORAL)
		if _res_rematch_btn != null:
			if is_tour:
				_res_rematch_btn.text = "XEM NHÁNH ĐẤU CÚP"
			elif is_onl:
				_res_rematch_btn.text = "VỀ PHÒNG CHỜ PvP"
			else:
				_res_rematch_btn.text = "ĐẤU LẠI"
	_res_score_lbl.text = "SET %d - %d   •   TỈ SỐ CUỐI %d - %d" % [
		int(summary.get("sets_home", 0)),
		int(summary.get("sets_away", 0)),
		int(summary.get("score_home", 0)),
		int(summary.get("score_away", 0)),
	]
	var peak_spd := int(summary.get("peak_speed", 0))
	var spd_str := ("   •   Kỷ lục tốc độ: %d KM/H" % peak_spd) if peak_spd > 0 else ""
	_res_stats_lbl.text = "Đập cầu: %d   •   Đánh Chuẩn (Perfect): %d\nChuỗi dài nhất: %d chạm   •   Tuyệt kỹ: %d%s" % [
		int(summary.get("smashes", 0)),
		int(summary.get("perfects", 0)),
		int(summary.get("max_rally", 0)),
		int(summary.get("skills", 0)),
		spd_str,
	]
	var ps := get_node_or_null("/root/ProfileStore")
	var logged_in := ps != null and bool(ps.get("is_logged_in"))
	if is_spec:
		_res_reward_lbl.text = "👁 Đang xem trận đấu"
		if _res_rank_row != null:
			_res_rank_row.visible = false
		_result_overlay.visible = true
		return
	if logged_in:
		_res_reward_lbl.text = "+%d XU   •   +%d XP" % [int(summary.get("coins_gain", 25)), int(summary.get("xp_gain", 35))]
	else:
		_res_reward_lbl.text = "+%d XU" % int(summary.get("coins_gain", 25))

	if _res_rank_row != null and _res_rank_lbl != null:
		var is_ranked := bool(summary.get("is_ranked", false))
		if is_ranked and logged_in and ps != null:
			var delta := int(summary.get("mmr_delta", 0))
			var mmr_after := int(summary.get("mmr_after", 1000))
			var tier: Dictionary = ps.call("get_rank_tier", mmr_after)
			var sign_str := "+%d" % delta if delta >= 0 else "%d" % delta
			_res_rank_lbl.text = "XẾP HẠNG: %s điểm  →  %s (%d)" % [sign_str, str(tier["name"]), mmr_after]
			_res_rank_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_MINT if delta >= 0 else UIPalette.ACCENT_CORAL)
			var ipath := str(tier.get("icon", ""))
			if _res_rank_icon != null and ipath != "" and ResourceLoader.exists(ipath):
				_res_rank_icon.texture = load(ipath) as Texture2D
				_res_rank_icon.visible = true
			elif _res_rank_icon != null:
				_res_rank_icon.visible = false
			_res_rank_row.visible = true
		elif is_onl:
			_res_rank_lbl.text = "🎮 ĐẤU THƯỜNG  •  Không tính điểm Rank"
			_res_rank_lbl.add_theme_color_override("font_color", UIPalette.TEXT_MUTED)
			if _res_rank_icon != null:
				_res_rank_icon.visible = false
			_res_rank_row.visible = true
		else:
			_res_rank_row.visible = false
	_result_overlay.visible = true


func _load_hud_tex(path: String) -> Texture2D:
	if path == "":
		return null
	if _hud_tex_cache.has(path):
		return _hud_tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var st := ResourceLoader.load_threaded_get_status(path)
	var tex: Texture2D = (ResourceLoader.load_threaded_get(path) if st == ResourceLoader.THREAD_LOAD_LOADED else load(path)) as Texture2D
	_hud_tex_cache[path] = tex
	return tex


func configure_hero_skill(skill_cfg: Dictionary) -> void:
	_skill_primary = skill_cfg.get("primary_color", Color(1.0, 0.42, 0.08)) as Color
	_skill_accent = skill_cfg.get("accent_color", Color(1.0, 0.90, 0.24)) as Color
	var itex := _load_hud_tex(str(skill_cfg.get("icon", "")))
	if _skill_icon_rect != null:
		_skill_icon_rect.texture = itex
		_skill_icon_rect.visible = itex != null
	if _skill_name_lbl != null:
		_skill_name_lbl.text = str(skill_cfg.get("title", "SOLAR METEOR")) if itex != null else str(skill_cfg.get("badge", "⚡ SOLAR METEOR"))
	if _skill_bar_panel != null:
		_skill_bar_panel.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(_skill_primary.r, _skill_primary.g, _skill_primary.b, 0.72), 14))
	if _mobile_skill_pad != null:
		_mobile_skill_pad.accent_color = _skill_primary
		_mobile_skill_pad.queue_redraw()


func update_skill_gauges(my_pct: float, opp_pct: float) -> void:
	_skill_pct = clampf(my_pct, 0.0, 100.0)
	if _skill_bar_fill != null:
		var track_w := 214.0 if PlatformProfile.is_mobile() else 260.0
		_skill_bar_fill.offset_right = track_w * (_skill_pct / 100.0)
		_skill_bar_fill.color = _skill_accent if _skill_pct >= 100.0 else _skill_primary
	if _skill_prompt_lbl != null:
		if _skill_pct >= 100.0:
			_skill_prompt_lbl.text = "SẴN SÀNG! [Q]" if PlatformProfile.is_pc() else "SẴN SÀNG!"
			_skill_prompt_lbl.add_theme_color_override("font_color", _skill_accent)
		else:
			_skill_prompt_lbl.text = "%d%%" % int(_skill_pct)
			_skill_prompt_lbl.add_theme_color_override("font_color", UIPalette.TEXT_MUTED)
	if _opp_skill_fill != null:
		_opp_skill_fill.offset_right = 120.0 * clampf(opp_pct / 100.0, 0.0, 1.0)


func update_stamina(stamina_val: float, exhausted: bool, dash_ready: bool = true) -> void:
	_stamina_exhausted_ui = exhausted
	var pct := clampf(stamina_val, 0.0, 100.0)
	var frac := pct / 100.0
	var bar_col: Color
	if exhausted:
		var blink := 0.55 + 0.45 * absf(sin(_pulse_time * 12.0))
		bar_col = Color(1.0, 0.24, 0.26, blink)
	elif pct < 35.0:
		bar_col = UIPalette.ACCENT_AMBER
	else:
		bar_col = UIPalette.ACCENT_MINT if dash_ready else UIPalette.ACCENT_CYAN
	if _dash_fill != null:
		var track_w := 120.0 if PlatformProfile.is_mobile() else 160.0
		_dash_fill.offset_right = track_w * frac
		_dash_fill.color = bar_col
	if _dash_lbl != null:
		_dash_lbl.text = "HỤT HƠI!" if exhausted else "THỂ LỰC"
		_dash_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_CORAL if exhausted else (UIPalette.ACCENT_AMBER if pct < 35.0 else UIPalette.ACCENT_MINT))
	if _stamina_val_lbl != null:
		_stamina_val_lbl.text = "%d%%" % int(round(pct))
		_stamina_val_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_CORAL if exhausted else (UIPalette.ACCENT_AMBER if pct < 35.0 else UIPalette.TEXT_PRIMARY))


func update_dash_ready(ready: bool, frac: float) -> void:
	update_stamina(frac * 100.0, not ready and frac < 0.25, ready)


func update_rally_streak(hits: int) -> void:
	if _rally_pill == null:
		return
	if hits < 4:
		_rally_pill.visible = false
		return
	_rally_pill.visible = true
	var icon := "⚡" if hits >= 12 else ("🔥" if hits >= 8 else "✦")
	_rally_lbl.text = "%d CHẠM %s" % [hits, icon]


func flash_timing_tag(text: String, color: Color = Color(1.0, 0.86, 0.22)) -> void:
	if _timing_lbl == null:
		return
	_timing_lbl.text = text
	_timing_lbl.add_theme_color_override("font_color", color)
	_timing_lbl.visible = true
	_timing_max = 0.68
	_timing_timer = _timing_max


func show_skill_cutin(skill_cfg: Dictionary, is_human_team: bool) -> void:
	var prim: Color = skill_cfg.get("primary_color", Color(1.0, 0.45, 0.12)) as Color
	var acc: Color = skill_cfg.get("accent_color", Color(1.0, 0.90, 0.24)) as Color
	_letterbox_target = 74.0
	_cutin_active = true
	set_speedlines(0.82, prim)

	if _cutin_panel != null:
		var st := _cutin_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if st != null:
			st.border_color = acc
	if _cutin_hero_lbl != null:
		var side_txt := "TUYỆT KỸ" if is_human_team else "ĐỐI THỦ RA ĐÒN"
		_cutin_hero_lbl.text = "%s  •  %s" % [str(skill_cfg.get("hero_name", "HERO")).to_upper(), side_txt]
		_cutin_hero_lbl.add_theme_color_override("font_color", acc)
	if _cutin_title_lbl != null:
		_cutin_title_lbl.text = str(skill_cfg.get("title", "SOLAR METEOR"))
	if _cutin_sub_lbl != null:
		var arch := str(skill_cfg.get("archetype_tag", ""))
		var sub := str(skill_cfg.get("subtitle", ""))
		_cutin_sub_lbl.text = ("%s  •  %s" % [arch, sub]) if arch != "" else sub
	if _cutin_portrait != null:
		var pp := str(skill_cfg.get("portrait", ""))
		if ResourceLoader.exists(pp):
			_cutin_portrait.texture = load(pp) as Texture2D


func hide_skill_cutin() -> void:
	_letterbox_target = 0.0
	_cutin_active = false
	_speedlines_target = 0.0


func set_speedlines(amount: float, col: Color) -> void:
	_speedlines_target = clampf(amount, 0.0, 1.0)
	if _speedlines_mat != null:
		_speedlines_mat.set_shader_parameter("line_color", col.lerp(Color.WHITE, 0.35))
		_speedlines_mat.set_shader_parameter("tint_color", Color(col.r, col.g, col.b, 0.28))


func pulse_speedlines(amount: float, col: Color, duration: float = 0.24) -> void:
	set_speedlines(amount, col)
	_speedlines_pulse_timer = maxf(_speedlines_pulse_timer, duration)


func set_practice_mode(is_practice: bool) -> void:
	_score_wrap.visible = not is_practice
	if _practice_banner != null:
		_practice_banner.visible = is_practice


func update_practice_drill(drill_name: String) -> void:
	if _practice_drill_btn != null:
		_practice_drill_btn.text = "[F7] " + drill_name


func set_online_banner(show_banner: bool, home_name: String = "", away_name: String = "", viewer_team: int = 0, ping_ms: int = -1) -> void:
	if _online_banner == null:
		return
	_online_banner.visible = show_banner
	if not show_banner:
		return
	var left_n := home_name if viewer_team == 0 else away_name
	var right_n := away_name if viewer_team == 0 else home_name
	_online_names_lbl.text = "%s  VS  %s" % [left_n, right_n]
	if ping_ms >= 0:
		_online_ping_lbl.visible = true
		update_online_ping(ping_ms)
	else:
		_online_ping_lbl.visible = false


func set_spectator_mode(enabled: bool, viewer_count: int = 1) -> void:
	_is_spectator_ui = enabled
	if _skill_bar_panel != null:
		_skill_bar_panel.visible = not enabled
	if _pc_hint_pill != null:
		_pc_hint_pill.visible = not enabled
	if _touch_container != null:
		_touch_container.visible = not enabled
	if _emote_wrap != null:
		_emote_wrap.visible = not enabled
	if _reset_btn != null:
		_reset_btn.visible = not enabled
	if _pause_restart_btn != null:
		_pause_restart_btn.visible = not enabled
	if _spectator_bar != null:
		_spectator_bar.visible = enabled
	update_spectator_count(viewer_count)


func update_spectator_count(count: int) -> void:
	var c := maxi(0, count)
	if _spectator_lbl != null:
		_spectator_lbl.text = "ĐANG XEM TRỰC TIẾP  •  %d người xem" % maxi(1, c)
	if _online_spec_lbl != null:
		_online_spec_lbl.visible = c > 0
		_online_spec_lbl.text = "👁 %d" % c


func update_online_ping(ms: int) -> void:
	if _online_ping_lbl == null:
		return
	_online_ping_lbl.visible = true
	_online_ping_lbl.text = "PING %dms" % ms
	_online_ping_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_MINT if ms < 60 else (UIPalette.ACCENT_AMBER if ms < 130 else UIPalette.ACCENT_CORAL))


func _tint_panel_border(panel: PanelContainer, col: Color) -> void:
	if panel == null:
		return
	var sb := panel.get_theme_stylebox("panel")
	if sb is StyleBoxFlat:
		(sb as StyleBoxFlat).border_color = col


func show_emote_bubble(sender_name: String, text: String, is_my_team: bool, icon_path: String = "") -> void:
	if _emote_bubble == null or _emote_bubble_lbl == null:
		return
	var etex := _load_hud_tex(icon_path)
	if _emote_bubble_icon != null:
		_emote_bubble_icon.texture = etex
		_emote_bubble_icon.visible = etex != null
	_emote_bubble_lbl.text = "%s: %s" % [sender_name, text]
	var col := UIPalette.ACCENT_MINT if is_my_team else UIPalette.ACCENT_CORAL
	_tint_panel_border(_emote_bubble, col)
	_emote_bubble.modulate.a = 1.0
	_emote_bubble.visible = true
	_emote_timer = 2.6


func update_scoreboard(rules: MatchRules, viewer_team: int = 0) -> void:
	var my_idx := clampi(viewer_team, 0, 1)
	var opp_idx := 1 - my_idx
	_score_home_lbl.text = str(rules.scores[my_idx])
	_score_away_lbl.text = str(rules.scores[opp_idx])
	var mtag := "ĐÔI" if rules.mode.is_doubles() else "ĐƠN"
	_set_lbl.text = "SET %d  •  %d - %d  •  %s" % [rules.current_set, rules.sets[my_idx], rules.sets[opp_idx], mtag]


func flash_toast(text: String, duration: float = 0.90, color: Color = Color(1.0, 0.96, 0.65)) -> void:
	_toast_lbl.text = text
	_toast_lbl.add_theme_color_override("font_color", color)
	_toast_lbl.visible = true
	_toast_timer = duration


func flash_impact(color: Color = Color(1.0, 0.90, 0.45), peak_alpha: float = 0.20, duration: float = 0.14) -> void:
	if _flash_rect == null:
		return
	_flash_rect.color = Color(color.r, color.g, color.b, peak_alpha)
	_flash_rect.visible = true
	_flash_peak = peak_alpha
	_flash_duration = duration
	_flash_timer = duration


func _build_broadcast_overlays(root: Control) -> void:
	# 1. Zone Focus Tactical Cyan Border Vignette
	_focus_vignette = PanelContainer.new()
	_focus_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_focus_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fst := StyleBoxFlat.new()
	fst.bg_color = Color(0.04, 0.20, 0.36, 0.14)
	fst.set_border_width_all(6)
	fst.border_color = Color(0.18, 0.92, 1.0, 0.72)
	_focus_vignette.add_theme_stylebox_override("panel", fst)
	_focus_vignette.visible = false
	root.add_child(_focus_vignette)

	_focus_lbl = UIPalette.make_label("⚡ TẬP TRUNG CỰC HẠN", 13, UIPalette.ACCENT_CYAN, &"extrabold")
	_focus_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_focus_lbl.offset_left = -160.0
	_focus_lbl.offset_right = 160.0
	_focus_lbl.offset_top = -92.0
	_focus_lbl.offset_bottom = -64.0
	_focus_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_focus_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.06, 0.14, 0.95))
	_focus_lbl.add_theme_constant_override("outline_size", 5)
	_focus_vignette.add_child(_focus_lbl)

	# 2. Live Broadcast Smash Radar Speedometer Pill (Top-Right below Rally Streak!)
	_radar_pill = PanelContainer.new()
	_radar_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_radar_pill.offset_left = -196.0
	_radar_pill.offset_right = -16.0
	_radar_pill.offset_top = 102.0
	_radar_pill.offset_bottom = 152.0
	_radar_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_pill.add_theme_stylebox_override("panel", UIPalette.make_glass_card(UIPalette.ACCENT_AMBER, 12))
	_radar_pill.visible = false
	root.add_child(_radar_pill)
	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_theme_constant_override("separation", 0)
	_radar_pill.add_child(rv)
	_radar_tag_lbl = UIPalette.make_label("SMASH RADAR", 9, UIPalette.ACCENT_CYAN, &"extrabold")
	_radar_tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radar_val_lbl = UIPalette.make_label("392 KM/H ⚡", 19, UIPalette.ACCENT_AMBER, &"extrabold")
	_radar_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(_radar_tag_lbl)
	rv.add_child(_radar_val_lbl)

	# 3. Match Point / Set Point / Deuce Golden Drama Banner (Below Online Strip!)
	_drama_pill = PanelContainer.new()
	_drama_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_drama_pill.offset_left = -150.0
	_drama_pill.offset_right = 150.0
	_drama_pill.offset_top = 128.0
	_drama_pill.offset_bottom = 156.0
	_drama_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drama_pill.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 0.78, 0.16, 0.85), 12))
	_drama_pill.visible = false
	root.add_child(_drama_pill)
	_drama_lbl = UIPalette.make_label("🏆 MATCH POINT!", 13, Color(1.0, 0.90, 0.28), &"extrabold")
	_drama_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drama_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_drama_pill.add_child(_drama_lbl)

	# 4. Instant Replay Broadcast Badge (Top-Left + Bottom Skip Prompt!)
	_replay_badge = PanelContainer.new()
	_replay_badge.position = Vector2(26.0, 88.0)
	_replay_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_replay_badge.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.98, 0.24, 0.28, 0.90), 12))
	_replay_badge.visible = false
	root.add_child(_replay_badge)
	var rep_p := MarginContainer.new()
	rep_p.add_theme_constant_override("margin_left", 14)
	rep_p.add_theme_constant_override("margin_right", 14)
	rep_p.add_theme_constant_override("margin_top", 6)
	rep_p.add_theme_constant_override("margin_bottom", 6)
	_replay_badge.add_child(rep_p)
	_replay_dot_lbl = UIPalette.make_label("● PHÁT LẠI", 15, Color(1.0, 0.36, 0.38), &"extrabold")
	rep_p.add_child(_replay_dot_lbl)

	_replay_skip_lbl = UIPalette.make_label("Nhấn [SPACE] hoặc CLICK để bỏ qua phát lại", 12, Color(0.94, 0.97, 1.0, 0.88), &"bold")
	_replay_skip_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_replay_skip_lbl.offset_left = -220.0
	_replay_skip_lbl.offset_right = 220.0
	_replay_skip_lbl.offset_top = -48.0
	_replay_skip_lbl.offset_bottom = -20.0
	_replay_skip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_replay_skip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_replay_skip_lbl.visible = false
	root.add_child(_replay_skip_lbl)

	# 5. Pre-Match Esports VS Splash Intro Overlay
	_vs_overlay = Control.new()
	_vs_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vs_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vs_overlay.visible = false
	root.add_child(_vs_overlay)

	var vs_center := CenterContainer.new()
	vs_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	vs_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vs_overlay.add_child(vs_center)

	var vs_box := PanelContainer.new()
	vs_box.custom_minimum_size = Vector2(760.0, 196.0)
	vs_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vs_box.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 0.78, 0.24, 0.80), 22))
	vs_center.add_child(vs_box)

	var vsp := MarginContainer.new()
	vsp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vsp.add_theme_constant_override("margin_left", 24)
	vsp.add_theme_constant_override("margin_right", 24)
	vsp.add_theme_constant_override("margin_top", 16)
	vsp.add_theme_constant_override("margin_bottom", 16)
	vs_box.add_child(vsp)

	var vsv := VBoxContainer.new()
	vsv.add_theme_constant_override("separation", 10)
	vsp.add_child(vsv)

	_vs_arena_lbl = UIPalette.make_label("CYBER SKY DOME  •  TRẬN ĐẤU 1v1", 12, UIPalette.ACCENT_CYAN, &"extrabold")
	_vs_arena_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vsv.add_child(_vs_arena_lbl)

	var vs_row := HBoxContainer.new()
	vs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vs_row.add_theme_constant_override("separation", 18)
	vsv.add_child(vs_row)

	# Left Fighter
	_vs_left_portrait = TextureRect.new()
	_vs_left_portrait.custom_minimum_size = Vector2(96.0, 96.0)
	_vs_left_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vs_left_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	vs_row.add_child(_vs_left_portrait)

	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	vs_row.add_child(lv)
	_vs_left_name = UIPalette.make_label("YUNA", 20, UIPalette.ACCENT_MINT, &"extrabold")
	var l_sk_row := HBoxContainer.new()
	l_sk_row.add_theme_constant_override("separation", 5)
	_vs_left_skill_icon = TextureRect.new()
	_vs_left_skill_icon.custom_minimum_size = Vector2(20.0, 20.0)
	_vs_left_skill_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vs_left_skill_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_vs_left_skill_icon.visible = false
	_vs_left_skill = UIPalette.make_label("SOLAR METEOR", 12, UIPalette.ACCENT_AMBER, &"bold")
	l_sk_row.add_child(_vs_left_skill_icon)
	l_sk_row.add_child(_vs_left_skill)
	lv.add_child(_vs_left_name)
	lv.add_child(l_sk_row)

	var vs_lbl := UIPalette.make_label("VS", 38, UIPalette.ACCENT_AMBER, &"extrabold")
	vs_lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.08, 0.14, 0.96))
	vs_lbl.add_theme_constant_override("outline_size", 8)
	vs_row.add_child(vs_lbl)

	# Right Fighter
	var rv2 := VBoxContainer.new()
	rv2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv2.alignment = BoxContainer.ALIGNMENT_CENTER
	vs_row.add_child(rv2)
	_vs_right_name = UIPalette.make_label("KURO", 20, UIPalette.ACCENT_CORAL, &"extrabold")
	_vs_right_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var r_sk_row := HBoxContainer.new()
	r_sk_row.alignment = BoxContainer.ALIGNMENT_END
	r_sk_row.add_theme_constant_override("separation", 5)
	_vs_right_skill = UIPalette.make_label("IMPERIAL PHOENIX", 12, UIPalette.ACCENT_AMBER, &"bold")
	_vs_right_skill.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_vs_right_skill_icon = TextureRect.new()
	_vs_right_skill_icon.custom_minimum_size = Vector2(20.0, 20.0)
	_vs_right_skill_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vs_right_skill_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_vs_right_skill_icon.visible = false
	r_sk_row.add_child(_vs_right_skill)
	r_sk_row.add_child(_vs_right_skill_icon)
	rv2.add_child(_vs_right_name)
	rv2.add_child(r_sk_row)

	_vs_right_portrait = TextureRect.new()
	_vs_right_portrait.custom_minimum_size = Vector2(96.0, 96.0)
	_vs_right_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vs_right_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	vs_row.add_child(_vs_right_portrait)

	# 6. Official BWF Umpire Callout Pill (Left-side above net/referee view!)
	_umpire_pill = PanelContainer.new()
	_umpire_pill.position = Vector2(18.0, 114.0)
	_umpire_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_umpire_pill.add_theme_stylebox_override("panel", UIPalette.make_glass_card(UIPalette.ACCENT_AMBER, 12))
	_umpire_pill.visible = false
	root.add_child(_umpire_pill)
	var up_p := MarginContainer.new()
	up_p.add_theme_constant_override("margin_left", 14)
	up_p.add_theme_constant_override("margin_right", 14)
	up_p.add_theme_constant_override("margin_top", 6)
	up_p.add_theme_constant_override("margin_bottom", 6)
	_umpire_pill.add_child(up_p)
	_umpire_lbl = UIPalette.make_label("👨‍⚖️ TRỌNG TÀI: LOVE ALL — PLAY!", 13, Color(1.0, 0.90, 0.38), &"extrabold")
	up_p.add_child(_umpire_lbl)

	# 7. Live Vietnamese Esports Commentator Broadcast Ticker (with animated live audio equalizer!)
	_blv_bar = PanelContainer.new()
	if PlatformProfile.is_mobile():
		_blv_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_blv_bar.offset_left = -260.0
		_blv_bar.offset_right = 260.0
		_blv_bar.offset_top = 158.0
		_blv_bar.offset_bottom = 194.0
	else:
		_blv_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_blv_bar.offset_left = 324.0
		_blv_bar.offset_right = -324.0
		_blv_bar.offset_top = -86.0
		_blv_bar.offset_bottom = -50.0
	_blv_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blv_bar.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.20, 0.88, 1.0, 0.65), 14))
	_blv_bar.visible = false
	root.add_child(_blv_bar)
	var bp := MarginContainer.new()
	bp.add_theme_constant_override("margin_left", 14)
	bp.add_theme_constant_override("margin_right", 14)
	bp.add_theme_constant_override("margin_top", 5)
	bp.add_theme_constant_override("margin_bottom", 5)
	_blv_bar.add_child(bp)
	var br := HBoxContainer.new()
	br.alignment = BoxContainer.ALIGNMENT_CENTER
	br.add_theme_constant_override("separation", 10)
	bp.add_child(br)

	var eq_box := HBoxContainer.new()
	eq_box.alignment = BoxContainer.ALIGNMENT_CENTER
	eq_box.add_theme_constant_override("separation", 2)
	br.add_child(eq_box)
	_blv_eq_bars.clear()
	for _e: int in range(4):
		var bar_r := ColorRect.new()
		bar_r.custom_minimum_size = Vector2(3.0, 8.0)
		bar_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar_r.color = UIPalette.ACCENT_CYAN
		eq_box.add_child(bar_r)
		_blv_eq_bars.append(bar_r)

	_blv_lbl = UIPalette.make_label("🎙️ BLV: Chào mừng quý vị đến với trận đại chiến!", 12, UIPalette.TEXT_PRIMARY, &"bold")
	_blv_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_blv_lbl.clip_text = true
	br.add_child(_blv_lbl)


func show_umpire_call(call_text: String, accent_col: Color = Color(1.0, 0.86, 0.28)) -> void:
	if _umpire_pill == null or _umpire_lbl == null:
		return
	_umpire_lbl.text = "👨‍⚖️ TRỌNG TÀI: %s" % call_text
	_umpire_lbl.add_theme_color_override("font_color", accent_col)
	_tint_panel_border(_umpire_pill, accent_col)
	_umpire_pill.modulate.a = 1.0
	_umpire_pill.visible = true
	_umpire_timer = 2.4


func show_commentary(line: String, hype: bool = false, duration: float = 3.8, speaker: String = "BLV NAM MINH", is_female: bool = false) -> void:
	if _blv_bar == null or _blv_lbl == null:
		return
	var icon := "🎧" if is_female else "🎙️"
	_blv_lbl.text = "%s %s: %s" % [icon, speaker, line]
	var col: Color
	if is_female:
		col = Color(1.0, 0.44, 0.76) if hype else Color(0.95, 0.56, 0.86)
	else:
		col = UIPalette.ACCENT_AMBER if hype else UIPalette.ACCENT_CYAN
	_blv_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82) if hype else UIPalette.TEXT_PRIMARY)
	_tint_panel_border(_blv_bar, col)
	for b: ColorRect in _blv_eq_bars:
		b.color = col
	_blv_bar.modulate.a = 1.0
	_blv_bar.visible = true
	_blv_timer = duration


func show_radar_speed(kmh: int, is_ultimate: bool, accent_col: Color = Color(1.0, 0.78, 0.20)) -> void:
	if _radar_pill == null or kmh < 180:
		return
	_radar_tag_lbl.text = "ULTIMATE RADAR" if is_ultimate else ("JUMP SMASH RADAR" if kmh >= 330 else "SMASH RADAR")
	_radar_val_lbl.text = "%d KM/H ⚡" % kmh
	_radar_val_lbl.add_theme_color_override("font_color", accent_col if is_ultimate else (Color(1.0, 0.42, 0.16) if kmh >= 360 else UIPalette.ACCENT_AMBER))
	_tint_panel_border(_radar_pill, accent_col if is_ultimate else UIPalette.ACCENT_AMBER)
	_radar_pill.modulate.a = 1.0
	_radar_pill.visible = true
	_radar_timer = 2.6


func set_drama_badge(text: String, col: Color = Color(1.0, 0.86, 0.24)) -> void:
	if _drama_pill == null:
		return
	if text == "":
		_drama_pill.visible = false
		return
	_drama_lbl.text = text
	_drama_lbl.add_theme_color_override("font_color", col)
	_tint_panel_border(_drama_pill, col)
	_drama_pill.visible = true


func set_zone_focus_visual(active: bool) -> void:
	if _focus_vignette != null:
		_focus_vignette.visible = active


func set_replay_overlay(active: bool, speed_kmh: int = 0) -> void:
	_replay_active = active
	if active:
		if _toast_lbl != null:
			_toast_lbl.visible = false
		if _timing_lbl != null:
			_timing_lbl.visible = false
	if _replay_badge != null:
		_replay_badge.visible = active
		if active:
			var spd := ("  •  %d KM/H" % speed_kmh) if speed_kmh >= 240 else ""
			_replay_dot_lbl.text = "● PHÁT LẠI%s" % spd
	if _replay_skip_lbl != null:
		_replay_skip_lbl.visible = active
	_letterbox_target = 64.0 if active else (74.0 if _cutin_active else 0.0)


func show_vs_intro(left_sk: Dictionary, right_sk: Dictionary, left_name: String, right_name: String, arena_title: String, duration: float = 1.65) -> void:
	if _vs_overlay == null:
		return
	_vs_arena_lbl.text = arena_title.to_upper()
	_vs_left_name.text = left_name.to_upper()
	var l_itex := _load_hud_tex(str(left_sk.get("icon", "")))
	if _vs_left_skill_icon != null:
		_vs_left_skill_icon.texture = l_itex
		_vs_left_skill_icon.visible = l_itex != null
	_vs_left_skill.text = "%s  •  %s" % [str(left_sk.get("hero_name", "")), str(left_sk.get("title", "")) if l_itex != null else str(left_sk.get("badge", ""))]
	_vs_left_skill.add_theme_color_override("font_color", left_sk.get("accent_color", UIPalette.ACCENT_AMBER) as Color)
	_vs_right_name.text = right_name.to_upper()
	var r_itex := _load_hud_tex(str(right_sk.get("icon", "")))
	if _vs_right_skill_icon != null:
		_vs_right_skill_icon.texture = r_itex
		_vs_right_skill_icon.visible = r_itex != null
	_vs_right_skill.text = "%s  •  %s" % [str(right_sk.get("hero_name", "")), str(right_sk.get("title", "")) if r_itex != null else str(right_sk.get("badge", ""))]
	_vs_right_skill.add_theme_color_override("font_color", right_sk.get("accent_color", UIPalette.ACCENT_AMBER) as Color)
	var lp := str(left_sk.get("portrait", ""))
	if ResourceLoader.exists(lp):
		_vs_left_portrait.texture = load(lp) as Texture2D
	var rp := str(right_sk.get("portrait", ""))
	if ResourceLoader.exists(rp):
		_vs_right_portrait.texture = load(rp) as Texture2D
	_vs_max = duration
	_vs_timer = duration
	_vs_overlay.modulate.a = 1.0
	_vs_overlay.visible = true
