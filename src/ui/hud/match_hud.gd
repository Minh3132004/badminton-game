class_name MatchHUD
extends CanvasLayer

signal reset_pressed
signal rematch_pressed
signal menu_pressed
signal clear_shot(aim_x: float, manual_aim: bool, aim_y: float)
signal drop_shot(aim_x: float, manual_aim: bool, aim_y: float)
signal smash_shot(aim_x: float, manual_aim: bool, aim_y: float)
signal skill_shot(aim_x: float, manual_aim: bool, aim_y: float)
signal mobile_aim_preview(shot_bit: int, aim_2d: Vector2, active: bool)
signal dash_pressed
signal jump_down
signal jump_up
signal emote_requested(idx: int)
signal drill_cycle_requested
signal practice_hero_step_requested(step: int)
signal camera_cycle_requested
signal spectator_flip_requested
signal spectator_leave_requested

const SPEEDLINES_SHADER: Shader = preload("res://assets/shaders/anime_speedlines.gdshader")

var move_stick: TouchJoystick

var _score_wrap: VBoxContainer
var _score_home_lbl: Label
var _score_away_lbl: Label
var _score_home_av_frame: PanelContainer
var _score_away_av_frame: PanelContainer
var _score_home_av: TextureRect
var _score_away_av: TextureRect
var _last_score_home: int = 0
var _last_score_away: int = 0
var _set_lbl: Label
var _opp_skill_fill: ColorRect
var _practice_banner: PanelContainer
var _practice_drill_btn: Button
var _practice_hero_lbl: Label
var _pause_btn: Button
var _util_row: HBoxContainer
var _emote_drawer: Control
var _vs_box: PanelContainer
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
var _mobile_clear_pad: TouchActionPad
var _mobile_drop_pad: TouchActionPad
var _mobile_dash_pad: TouchActionPad
var _mobile_jump_pad: TouchActionPad
var _mobile_skill_pad: TouchActionPad
var _safe_insets: Dictionary = {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}
var _mobile_smash_ready: bool = false
var _mobile_net_kill_ready: bool = false
var _mobile_strike_ready: bool = false
var _mobile_dash_cd_frac: float = 0.0
var _mobile_dash_disabled: bool = false
var _mobile_in_air: bool = false
var _mobile_air_y: float = 0.0
var _mobile_skill_was_ready: bool = false

# Modals: Pause Menu, Championship Result Screen, Guide, & Settings
var _pause_overlay: Control
var _pause_title_lbl: Label
var _pause_online_warn_lbl: Label
var _pause_reset_point_btn: Button
var _is_online_match_ui: bool = false
var _result_overlay: Control
var _res_mascot: TextureRect
var _res_title_lbl: Label
var _res_score_lbl: Label
var _res_stats_lbl: Label
var _res_reward_lbl: Label
var _res_rank_row: HBoxContainer
var _res_rank_icon: TextureRect
var _res_rank_lbl: Label
var _res_rematch_btn: Button
var _settings_modal: SettingsModal
var _guide_modal: GuideModal
var _perf_pill: PanelContainer
var _perf_lbl: Label
var _perf_accum: float = 0.0
var _last_ping_ms_ui: int = -1
var _reconnect_pill: PanelContainer
var _reconnect_lbl: Label

var _last_usec: int = 0
var _pulse_time: float = 0.0


func _ready() -> void:
	_build_ui()
	if PlatformProfile.is_mobile():
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
			vp.size_changed.connect(_on_viewport_resized)
		_apply_mobile_safe_area()


func _on_viewport_resized() -> void:
	if PlatformProfile.is_mobile():
		_apply_mobile_safe_area()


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
			var sy := (0.28 + 0.72 * absf(sin(_pulse_time * (13.0 + float(bi) * 3.1) + float(bi)))) if speaking else 0.22
			b.scale.y = sy
		if _blv_timer <= 0.0:
			_blv_bar.visible = false

	# Lightweight FPS / Ping overlay (throttled to ~3Hz so zero per-frame string allocation!)
	if _perf_pill != null and _perf_pill.visible:
		_perf_accum += real_dt
		if _perf_accum >= 0.35:
			_perf_accum = 0.0
			var fps := Engine.get_frames_per_second()
			if _last_ping_ms_ui >= 0:
				_perf_lbl.text = "%d FPS  •  %dms" % [fps, _last_ping_ms_ui]
			else:
				_perf_lbl.text = "%d FPS" % fps
			_perf_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_MINT if fps >= 52 else (UIPalette.ACCENT_AMBER if fps >= 35 else UIPalette.ACCENT_CORAL))

	if _timing_timer > 0.0 and _timing_lbl != null:
		_timing_timer = maxf(0.0, _timing_timer - real_dt)
		var p := 1.0 - clampf(_timing_timer / maxf(_timing_max, 0.01), 0.0, 1.0)
		var t_start := (124.0 + float(_safe_insets.get("top", 0.0))) if PlatformProfile.is_mobile() else 154.0
		_timing_lbl.offset_top = lerpf(t_start, t_start - 24.0, p)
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
	elif _skill_bar_panel != null:
		_skill_bar_panel.modulate = Color.WHITE


func _on_pause_layout_editor_closed() -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = true


func is_settings_open() -> bool:
	return _settings_modal != null and _settings_modal.visible


func close_settings() -> void:
	if _settings_modal != null:
		_settings_modal.close_modal()


func is_guide_open() -> bool:
	return _guide_modal != null and _guide_modal.visible


func open_guide(tab: String = "controls") -> void:
	if _guide_modal != null:
		_guide_modal.open_modal(tab)


func close_guide() -> void:
	if _guide_modal != null:
		_guide_modal.close_modal()


func is_paused() -> bool:
	return _pause_overlay != null and _pause_overlay.visible


func is_result_open() -> bool:
	return _result_overlay != null and _result_overlay.visible


func is_modal_blocking() -> bool:
	return is_settings_open() or is_guide_open() or is_paused() or is_result_open()


func _cancel_all_touches() -> void:
	if move_stick != null:
		move_stick.cancel_touch()
	for pad: TouchActionPad in [_mobile_clear_pad, _mobile_drop_pad, _mobile_dash_pad, _mobile_jump_pad, _mobile_skill_pad]:
		if pad != null:
			pad.cancel_touch()


func toggle_pause() -> void:
	if _pause_overlay == null:
		return
	var bus := get_node_or_null("/root/GameBus")
	if bus != null:
		bus.ui_clicked.emit()
	_pause_overlay.visible = not _pause_overlay.visible
	if _pause_overlay.visible and PlatformProfile.is_mobile():
		_cancel_all_touches()


func close_all_modals() -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = false
	if _result_overlay != null:
		_result_overlay.visible = false
	if _settings_modal != null:
		_settings_modal.visible = false
	if _guide_modal != null:
		_guide_modal.visible = false


func set_online_match_mode(is_onl: bool) -> void:
	_is_online_match_ui = is_onl
	if _pause_title_lbl != null:
		_pause_title_lbl.text = "MENU TRẬN ĐẤU" if is_onl else "TẠM DỪNG"
	if _pause_online_warn_lbl != null:
		_pause_online_warn_lbl.visible = is_onl
	if _pause_restart_btn != null:
		_pause_restart_btn.visible = (not is_onl) and (not _is_spectator_ui)
	if _pause_reset_point_btn != null:
		_pause_reset_point_btn.visible = (not is_onl) and (not _is_spectator_ui)
	if not is_onl:
		_last_ping_ms_ui = -1
		set_reconnect_banner(false)


func refresh_perf_hud_visibility() -> void:
	if _perf_pill == null:
		return
	var us := get_node_or_null("/root/UserSettings")
	_perf_pill.visible = us != null and bool(us.get("show_perf_hud"))


func set_reconnect_banner(active: bool, text: String = "") -> void:
	if _reconnect_pill == null or _reconnect_lbl == null:
		return
	_reconnect_pill.visible = active
	if active and text != "":
		_reconnect_lbl.text = text


func update_result_rank_delta(mmr_delta: int, mmr_after: int) -> void:
	if _res_rank_row == null or _res_rank_lbl == null or not _res_rank_row.visible:
		return
	var ps := get_node_or_null("/root/ProfileStore")
	if ps == null:
		return
	var tier: Dictionary = ps.call("get_rank_tier", mmr_after)
	var sign_str := "+%d" % mmr_delta if mmr_delta >= 0 else "%d" % mmr_delta
	_res_rank_lbl.text = "XẾP HẠNG: %s điểm  →  %s (%d)" % [sign_str, str(tier["name"]), mmr_after]
	_res_rank_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_MINT if mmr_delta >= 0 else UIPalette.ACCENT_CORAL)
	var ipath := str(tier.get("icon", ""))
	if _res_rank_icon != null and ipath != "":
		var tex := _load_hud_tex(ipath)
		_res_rank_icon.texture = tex
		_res_rank_icon.visible = tex != null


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

	# 5. Top-center Cute Chibi Scoreboard (with flanking Hero Mini-Avatars!) + Opponent Skill Meter + Practice Banner
	var is_mob_top := PlatformProfile.is_mobile()
	_score_wrap = VBoxContainer.new()
	_score_wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_score_wrap.offset_left = -134.0 if is_mob_top else -164.0
	_score_wrap.offset_right = 134.0 if is_mob_top else 164.0
	_score_wrap.offset_top = 8.0 if is_mob_top else 12.0
	_score_wrap.offset_bottom = 82.0 if is_mob_top else 104.0
	_score_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	_score_wrap.add_theme_constant_override("separation", 3 if is_mob_top else 4)
	_score_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_score_wrap)

	var score_panel := PanelContainer.new()
	score_panel.custom_minimum_size = Vector2(236.0, 42.0) if is_mob_top else Vector2(292.0, 52.0)
	score_panel.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_CREAM, UIPalette.INK_OUTLINE, 22 if is_mob_top else 26, 4))
	_score_wrap.add_child(score_panel)

	var sb_pad := MarginContainer.new()
	sb_pad.add_theme_constant_override("margin_left", 8 if is_mob_top else 12)
	sb_pad.add_theme_constant_override("margin_right", 8 if is_mob_top else 12)
	sb_pad.add_theme_constant_override("margin_top", 2)
	sb_pad.add_theme_constant_override("margin_bottom", 2)
	score_panel.add_child(sb_pad)

	var sr := HBoxContainer.new()
	sr.alignment = BoxContainer.ALIGNMENT_CENTER
	sr.add_theme_constant_override("separation", 10 if is_mob_top else 14)
	sb_pad.add_child(sr)

	var av_px := 28.0 if is_mob_top else 34.0
	_score_home_av_frame = UIPalette.make_sticker_avatar(null, av_px, UIPalette.ACCENT_MINT, 10)
	_score_home_av = _score_home_av_frame.get_node("AvatarTex") as TextureRect
	_score_home_av_frame.visible = false
	sr.add_child(_score_home_av_frame)

	_score_home_lbl = UIPalette.make_label("0", 24 if is_mob_top else 29, UIPalette.ACCENT_MINT, &"extrabold")
	var dash := UIPalette.make_label("—", 16 if is_mob_top else 20, UIPalette.TEXT_MUTED, &"extrabold")
	_score_away_lbl = UIPalette.make_label("0", 24 if is_mob_top else 29, UIPalette.ACCENT_CORAL, &"extrabold")
	sr.add_child(_score_home_lbl)
	sr.add_child(dash)
	sr.add_child(_score_away_lbl)

	_score_away_av_frame = UIPalette.make_sticker_avatar(null, av_px, UIPalette.ACCENT_CORAL, 10)
	_score_away_av = _score_away_av_frame.get_node("AvatarTex") as TextureRect
	_score_away_av_frame.visible = false
	sr.add_child(_score_away_av_frame)

	var sub_pill := PanelContainer.new()
	sub_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sub_st := UIPalette.make_soft_subcard(UIPalette.BG_SOFT_SKY, UIPalette.INK_OUTLINE, 999)
	sub_st.content_margin_left = 10 if is_mob_top else 12
	sub_st.content_margin_right = 10 if is_mob_top else 12
	sub_st.content_margin_top = 1
	sub_st.content_margin_bottom = 1
	sub_pill.add_theme_stylebox_override("panel", sub_st)
	_score_wrap.add_child(sub_pill)

	_set_lbl = UIPalette.make_label("SET 1  •  0 - 0  •  ĐƠN", 10 if is_mob_top else 11, UIPalette.INK_OUTLINE, &"extrabold")
	sub_pill.add_child(_set_lbl)

	var opp_bg := ColorRect.new()
	opp_bg.custom_minimum_size = Vector2(114.0 if is_mob_top else 132.0, 5.0 if is_mob_top else 6.0)
	opp_bg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	opp_bg.color = Color(0.92, 0.90, 0.96, 0.92)
	_score_wrap.add_child(opp_bg)
	_opp_skill_fill = ColorRect.new()
	_opp_skill_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_opp_skill_fill.anchor_right = 0.0
	_opp_skill_fill.offset_right = 0.0
	_opp_skill_fill.color = UIPalette.ACCENT_CORAL
	opp_bg.add_child(_opp_skill_fill)

	# Practice mode quick-tip banner + clickable Drill selector (top-center)
	_practice_banner = PanelContainer.new()
	_practice_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	if PlatformProfile.is_mobile():
		_practice_banner.offset_left = -286.0
		_practice_banner.offset_right = 286.0
		_practice_banner.offset_top = 10.0
		_practice_banner.offset_bottom = 56.0
	else:
		_practice_banner.offset_left = -310.0
		_practice_banner.offset_right = 310.0
		_practice_banner.offset_top = 12.0
		_practice_banner.offset_bottom = 52.0
	_practice_banner.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(0.24, 0.90, 0.72, 0.55), 14))
	_practice_banner.visible = false
	root.add_child(_practice_banner)
	var p_row := HBoxContainer.new()
	p_row.alignment = BoxContainer.ALIGNMENT_CENTER
	p_row.add_theme_constant_override("separation", 8 if PlatformProfile.is_mobile() else 10)
	_practice_banner.add_child(p_row)
	if PlatformProfile.is_mobile():
		var prev_h_btn := UIPalette.make_button("◀", &"glass", Vector2(44.0, 38.0), 14)
		prev_h_btn.pressed.connect(func() -> void: practice_hero_step_requested.emit(-1))
		p_row.add_child(prev_h_btn)
		_practice_hero_lbl = UIPalette.make_label("SUNNY YUNA", 12, UIPalette.ACCENT_MINT, &"extrabold")
		_practice_hero_lbl.custom_minimum_size = Vector2(118.0, 0.0)
		_practice_hero_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p_row.add_child(_practice_hero_lbl)
		var next_h_btn := UIPalette.make_button("▶", &"glass", Vector2(44.0, 38.0), 14)
		next_h_btn.pressed.connect(func() -> void: practice_hero_step_requested.emit(1))
		p_row.add_child(next_h_btn)
		_practice_drill_btn = UIPalette.make_button("TỰ DO ↻", &"glass", Vector2(214.0, 38.0), 11)
		_practice_drill_btn.pressed.connect(func() -> void: drill_cycle_requested.emit())
		p_row.add_child(_practice_drill_btn)
	else:
		var p_lbl := UIPalette.make_label("[1-9, 0] 10 HERO  •  [Q] TUYỆT KỸ", 12, UIPalette.ACCENT_MINT, &"extrabold")
		p_row.add_child(p_lbl)
		_practice_drill_btn = UIPalette.make_button("[F7] TỰ DO", &"glass", Vector2(180.0, 28.0), 11)
		_practice_drill_btn.pressed.connect(func() -> void: drill_cycle_requested.emit())
		p_row.add_child(_practice_drill_btn)

	# Online PvP / Tournament Match Info Strip (below scoreboard)
	_online_banner = PanelContainer.new()
	_online_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_online_banner.offset_left = -188.0 if is_mob_top else -210.0
	_online_banner.offset_right = 188.0 if is_mob_top else 210.0
	_online_banner.offset_top = 74.0 if is_mob_top else 98.0
	_online_banner.offset_bottom = 96.0 if is_mob_top else 124.0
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

	# Build Mobile Touch Controls BEFORE top-bar buttons so Pause/Utility/Emote drawers always sit cleanly ABOVE touch zone!
	if PlatformProfile.is_mobile():
		_build_mobile_controls(root)
	else:
		_build_pc_controls_hint(root)

	# Animated Quick Emote Speech Bubble with Nano Banana Chibi Sticker
	_emote_bubble = PanelContainer.new()
	_emote_bubble.position = Vector2(16.0, 84.0) if PlatformProfile.is_mobile() else Vector2(18.0, 68.0)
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
	_emote_bubble_lbl = UIPalette.make_label("Yuna: ĐỈNH CAO!", 14, UIPalette.INK_OUTLINE, &"extrabold")
	er.add_child(_emote_bubble_lbl)

	# Top-left Pause / Menu button
	var is_mob := PlatformProfile.is_mobile()
	_pause_btn = UIPalette.make_button("❚❚", &"glass", Vector2(52.0, 52.0) if is_mob else Vector2(46.0, 38.0), 18 if is_mob else 15)
	_pause_btn.position = Vector2(14.0, 10.0) if is_mob else Vector2(16.0, 16.0)
	_pause_btn.pressed.connect(func() -> void: toggle_pause())
	root.add_child(_pause_btn)

	# Top-right Utility Bar: Mobile stays ultra-clean (ONLY 1 big Emote button; Camera/Settings/Reset live inside Pause menu!)
	_util_row = HBoxContainer.new()
	_util_row.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	if is_mob:
		_util_row.offset_left = -74.0
		_util_row.offset_right = -14.0
		_util_row.offset_top = 10.0
		_util_row.offset_bottom = 62.0
	else:
		_util_row.offset_left = -168.0
		_util_row.offset_right = -16.0
		_util_row.offset_top = 16.0
		_util_row.offset_bottom = 54.0
	_util_row.alignment = BoxContainer.ALIGNMENT_END
	_util_row.add_theme_constant_override("separation", 8)
	root.add_child(_util_row)

	# Sleek Collapsible Quick-Emote Toggle (Desktop: top-left horizontal bar; Mobile: single 52x52 top-right button + 3x2 grid!)
	HeroSkillDB._ensure_initialized()
	var emote_defs: Array[Dictionary] = HeroSkillDB.QUICK_EMOTE_DEFS
	var tog_tex := _load_hud_tex(str(emote_defs[0]["icon"])) if not emote_defs.is_empty() else null
	if is_mob:
		_emote_wrap = HBoxContainer.new()
		_emote_wrap.add_theme_constant_override("separation", 0)
		_util_row.add_child(_emote_wrap)

		var emote_toggle_m := UIPalette.make_button("", &"glass", Vector2(52.0, 52.0), 18)
		emote_toggle_m.tooltip_text = "Biểu cảm Chibi"
		if tog_tex != null:
			emote_toggle_m.icon = tog_tex
			emote_toggle_m.expand_icon = true
			emote_toggle_m.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			emote_toggle_m.text = "😊"
		_emote_wrap.add_child(emote_toggle_m)

		var ed_panel := PanelContainer.new()
		ed_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		ed_panel.offset_left = -188.0
		ed_panel.offset_right = -14.0
		ed_panel.offset_top = 68.0
		ed_panel.offset_bottom = 180.0
		ed_panel.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 0.78, 0.24, 0.65), 14))
		ed_panel.visible = false
		root.add_child(ed_panel)
		_emote_drawer = ed_panel

		var ed_pad := MarginContainer.new()
		ed_pad.add_theme_constant_override("margin_left", 8)
		ed_pad.add_theme_constant_override("margin_right", 8)
		ed_pad.add_theme_constant_override("margin_top", 8)
		ed_pad.add_theme_constant_override("margin_bottom", 8)
		ed_panel.add_child(ed_pad)

		var ed_grid := GridContainer.new()
		ed_grid.columns = 3
		ed_grid.add_theme_constant_override("h_separation", 6)
		ed_grid.add_theme_constant_override("v_separation", 6)
		ed_pad.add_child(ed_grid)

		emote_toggle_m.pressed.connect(func() -> void:
			ed_panel.visible = not ed_panel.visible
		)
		for ei: int in range(emote_defs.size()):
			var edef: Dictionary = emote_defs[ei]
			var eb := UIPalette.make_button("", &"glass", Vector2(48.0, 44.0), 13)
			var etex := _load_hud_tex(str(edef["icon"]))
			if etex != null:
				eb.icon = etex
				eb.expand_icon = true
				eb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			else:
				eb.text = str(ei + 1)
			var captured_i := ei
			eb.pressed.connect(func() -> void:
				ed_panel.visible = false
				emote_requested.emit(captured_i)
			)
			ed_grid.add_child(eb)
	else:
		_emote_wrap = HBoxContainer.new()
		_emote_wrap.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_emote_wrap.position = Vector2(70.0, 16.0)
		_emote_wrap.add_theme_constant_override("separation", 6)
		root.add_child(_emote_wrap)

		var emote_drawer := HBoxContainer.new()
		emote_drawer.add_theme_constant_override("separation", 5)
		emote_drawer.visible = false
		_emote_drawer = emote_drawer

		var emote_toggle := UIPalette.make_button("", &"glass", Vector2(40.0, 38.0), 15)
		emote_toggle.tooltip_text = "Biểu cảm Chibi [F1-F6]"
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

		for ei: int in range(emote_defs.size()):
			var edef: Dictionary = emote_defs[ei]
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
	_rally_pill.offset_top = 66.0 if is_mob else 62.0
	_rally_pill.offset_bottom = 98.0 if is_mob else 94.0
	_rally_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rally_pill.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_SOFT_LEMON, UIPalette.ACCENT_AMBER, 16, 4))
	_rally_pill.visible = false
	root.add_child(_rally_pill)
	_rally_lbl = UIPalette.make_label("5 HITS 🔥", 14, UIPalette.ACCENT_GOLD, &"extrabold")
	_rally_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rally_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rally_pill.add_child(_rally_lbl)

	if not is_mob:
		var util_sz := Vector2(44.0, 38.0)
		var cam_btn := UIPalette.make_button("", &"glass", util_sz, 16)
		UIPalette.set_button_icon(cam_btn, &"camera", 24)
		cam_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cam_btn.tooltip_text = "Đổi góc nhìn [V]"
		cam_btn.pressed.connect(func() -> void: camera_cycle_requested.emit())
		_util_row.add_child(cam_btn)

		var gear_btn := UIPalette.make_button("", &"glass", util_sz, 17)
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
		_util_row.add_child(gear_btn)

		_reset_btn = UIPalette.make_button("↻", &"glass", util_sz, 16)
		_reset_btn.pressed.connect(func() -> void: reset_pressed.emit())
		_util_row.add_child(_reset_btn)

	# Main Event / Point Toast (kept compact & unobstructed on Mobile for rule alerts like OUT / FAULT / MATCH POINT)
	_toast_lbl = UIPalette.make_label("", 24 if is_mob else 34, Color(1.0, 0.96, 0.65), &"extrabold")
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -240.0 if is_mob else -300.0
	_toast_lbl.offset_right = 240.0 if is_mob else 300.0
	_toast_lbl.offset_top = 98.0 if is_mob else 136.0
	_toast_lbl.offset_bottom = 136.0 if is_mob else 186.0
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.14, 0.95))
	_toast_lbl.add_theme_constant_override("outline_size", 6 if is_mob else 8)
	_toast_lbl.visible = false
	root.add_child(_toast_lbl)

	# Crisp Timing Mastery Tag ("PERFECT!", "MAX SMASH!", "NET KILL!")
	_timing_lbl = UIPalette.make_label("", 18 if is_mob else 22, Color(1.0, 0.86, 0.22), &"extrabold")
	_timing_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_timing_lbl.offset_left = -200.0
	_timing_lbl.offset_right = 200.0
	_timing_lbl.offset_top = 124.0 if is_mob else 152.0
	_timing_lbl.offset_bottom = 166.0 if is_mob else 194.0
	_timing_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timing_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.12, 0.96))
	_timing_lbl.add_theme_constant_override("outline_size", 6)
	_timing_lbl.visible = false
	root.add_child(_timing_lbl)

	# 6. Hero Ultimate Skill Gauge + Dash Meter
	_build_skill_gauge(root)

	# 7. Spectator Bar
	_build_spectator_bar(root)

	# 8. Pause Modal, Match Result Modal, Guide Modal, & Settings Modal
	_build_pause_modal(root)
	_build_result_modal(root)
	_guide_modal = GuideModal.new()
	root.add_child(_guide_modal)
	_settings_modal = SettingsModal.new()
	root.add_child(_settings_modal)

	# 9. Compact FPS / Ping Telemetry Pill (toggled via UserSettings.show_perf_hud)
	_perf_pill = PanelContainer.new()
	if is_mob:
		_perf_pill.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_perf_pill.offset_left = 14.0
		_perf_pill.offset_right = 148.0
		_perf_pill.offset_top = 82.0
		_perf_pill.offset_bottom = 104.0
	else:
		_perf_pill.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_perf_pill.offset_left = 16.0
		_perf_pill.offset_right = 152.0
		_perf_pill.offset_top = 60.0
		_perf_pill.offset_bottom = 82.0
	_perf_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_pill.add_theme_stylebox_override("panel", UIPalette.make_pill_box(Color(0.04, 0.07, 0.14, 0.78), Color(1.0, 1.0, 1.0, 0.16), 8))
	_perf_pill.visible = false
	root.add_child(_perf_pill)
	_perf_lbl = UIPalette.make_label("60 FPS", 10, UIPalette.ACCENT_MINT, &"extrabold")
	_perf_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_perf_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_perf_pill.add_child(_perf_lbl)
	refresh_perf_hud_visibility()

	# 10. Non-blocking Online Reconnect Grace Banner
	_reconnect_pill = PanelContainer.new()
	_reconnect_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_reconnect_pill.offset_left = -240.0
	_reconnect_pill.offset_right = 240.0
	_reconnect_pill.offset_top = 164.0
	_reconnect_pill.offset_bottom = 200.0
	_reconnect_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reconnect_pill.add_theme_stylebox_override("panel", UIPalette.make_glass_card(UIPalette.ACCENT_AMBER, 14))
	_reconnect_pill.visible = false
	root.add_child(_reconnect_pill)
	_reconnect_lbl = UIPalette.make_label("⏳ Đang kết nối lại...", 13, UIPalette.ACCENT_GOLD, &"extrabold")
	_reconnect_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reconnect_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reconnect_pill.add_child(_reconnect_lbl)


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
	st.bg_color = UIPalette.BG_CREAM
	st.set_corner_radius_all(22)
	st.border_width_left = 8
	st.border_width_bottom = 6
	st.border_width_top = 3
	st.border_width_right = 3
	st.border_color = UIPalette.INK_OUTLINE
	st.shadow_color = Color(0.18, 0.14, 0.27, 0.36)
	st.shadow_size = 20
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

	var ci_av := UIPalette.make_sticker_avatar(null, 114.0, UIPalette.ACCENT_AMBER, 18)
	_cutin_portrait = ci_av.get_node("AvatarTex") as TextureRect
	row.add_child(ci_av)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	row.add_child(col)

	_cutin_hero_lbl = UIPalette.make_label("SUNNY YUNA • TUYỆT KỸ", 12, UIPalette.ACCENT_GOLD, &"extrabold")
	_cutin_title_lbl = UIPalette.make_outlined_label("SOLAR METEOR", 28, UIPalette.TEXT_LIGHT, UIPalette.INK_OUTLINE, 6)
	_cutin_sub_lbl = UIPalette.make_label("Thiên Thạch Thái Dương", 14, UIPalette.TEXT_PRIMARY, &"extrabold")
	col.add_child(_cutin_hero_lbl)
	col.add_child(_cutin_title_lbl)
	col.add_child(_cutin_sub_lbl)


func _build_skill_gauge(root: Control) -> void:
	_skill_bar_panel = PanelContainer.new()
	if PlatformProfile.is_mobile():
		_skill_bar_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_skill_bar_panel.offset_left = 72.0
		_skill_bar_panel.offset_right = 290.0
		_skill_bar_panel.offset_top = 12.0
		_skill_bar_panel.offset_bottom = 76.0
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
	track.custom_minimum_size = Vector2(0.0, 11.0)
	track.color = Color(0.88, 0.91, 0.97, 0.96)
	v.add_child(track)

	_skill_bar_fill = ColorRect.new()
	_skill_bar_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_skill_bar_fill.anchor_right = 0.0
	_skill_bar_fill.offset_right = 0.0
	_skill_bar_fill.color = _skill_primary
	track.add_child(_skill_bar_fill)

	# Compact Athletic Stamina Bar (governs Jump, Dash, and heavy Smashes; turns amber -> flashing red when exhausted!)
	var dash_row := HBoxContainer.new()
	dash_row.add_theme_constant_override("separation", 7)
	v.add_child(dash_row)

	_dash_lbl = UIPalette.make_label("THỂ LỰC", 10, UIPalette.ACCENT_MINT, &"extrabold")
	dash_row.add_child(_dash_lbl)

	var d_track := ColorRect.new()
	d_track.custom_minimum_size = Vector2(0.0, 8.0)
	d_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d_track.color = Color(0.88, 0.91, 0.97, 0.96)
	dash_row.add_child(d_track)

	_dash_fill = ColorRect.new()
	_dash_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_dash_fill.anchor_right = 1.0
	_dash_fill.offset_right = 0.0
	_dash_fill.color = UIPalette.ACCENT_MINT
	d_track.add_child(_dash_fill)

	_stamina_val_lbl = UIPalette.make_label("100%", 10, UIPalette.ACCENT_MINT, &"extrabold")
	_stamina_val_lbl.custom_minimum_size = Vector2(36.0, 0.0)
	_stamina_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dash_row.add_child(_stamina_val_lbl)


func _build_pc_controls_hint(root: Control) -> void:
	_pc_hint_pill = PanelContainer.new()
	_pc_hint_pill.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pc_hint_pill.offset_left = -696.0
	_pc_hint_pill.offset_right = -16.0
	_pc_hint_pill.offset_top = -44.0
	_pc_hint_pill.offset_bottom = -14.0
	_pc_hint_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := UIPalette.make_chibi_card(Color(1.0, 0.99, 0.96, 0.88), UIPalette.INK_OUTLINE, 14, 3)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 3
	st.content_margin_bottom = 3
	_pc_hint_pill.add_theme_stylebox_override("panel", st)
	root.add_child(_pc_hint_pill)

	_pc_hint_lbl = UIPalette.make_label("", 11, UIPalette.TEXT_MUTED, &"bold")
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

	var is_mob_sp := PlatformProfile.is_mobile()
	var sp_btn_h := 40.0 if is_mob_sp else 32.0
	var flip_btn := UIPalette.make_button("⇄ ĐỔI SÂN" if is_mob_sp else "⇄ ĐỔI SÂN [TAB]", &"glass", Vector2(118.0 if is_mob_sp else 126.0, sp_btn_h), 12 if is_mob_sp else 11)
	flip_btn.pressed.connect(func() -> void: spectator_flip_requested.emit())
	row.add_child(flip_btn)

	var cam_s_btn := UIPalette.make_button("CAMERA" if is_mob_sp else "CAMERA [V]", &"glass", Vector2(106.0 if is_mob_sp else 114.0, sp_btn_h), 12 if is_mob_sp else 11)
	UIPalette.set_button_icon(cam_s_btn, &"camera", 18)
	cam_s_btn.pressed.connect(func() -> void: camera_cycle_requested.emit())
	row.add_child(cam_s_btn)

	var leave_s_btn := UIPalette.make_button("✕ RỜI PHÒNG", &"amber", Vector2(112.0 if is_mob_sp else 108.0, sp_btn_h), 12 if is_mob_sp else 11)
	leave_s_btn.pressed.connect(func() -> void: spectator_leave_requested.emit())
	row.add_child(leave_s_btn)


func set_serve_controls_hint(is_local_serving: bool) -> void:
	_serve_hint_active = is_local_serving
	refresh_pc_controls_hint()
	if PlatformProfile.is_mobile():
		_refresh_mobile_action_labels()


func refresh_pc_controls_hint() -> void:
	if _pc_hint_lbl == null:
		return
	if _serve_hint_active:
		_pc_hint_lbl.text = "GIAO CẦU: Chuột trái (Cao) · Chuột phải (Ngắn) · SPACE (Vẩy nhanh)"
		_pc_hint_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_GOLD)
		return
	_pc_hint_lbl.add_theme_color_override("font_color", UIPalette.TEXT_MUTED)
	var us := get_node_or_null("/root/UserSettings")
	var dkl: String = str(us.call("get_dash_key_label")) if (us != null and us.has_method("get_dash_key_label")) else "SHIFT"
	_pc_hint_lbl.text = "WASD Chạy · %s Lướt · SPACE Nhảy · Chuột Đánh · Q Tuyệt Kỹ · F Tập Trung · H Mẹo" % dkl


func _build_mobile_controls(root: Control) -> void:
	_touch_container = Control.new()
	_touch_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_touch_container)

	move_stick = TouchJoystick.new()
	_touch_container.add_child(move_stick)

	# Streamlined PC-Parity Mobile Controls:
	# - Left Side: Fixed (or Floating) Joystick + NHẢY right above Joystick (exact PC WASD + SPACE!)
	# - Right Side: ONLY 2 BIG Strike Pads (ĐÁNH/ĐẬP!, BỎ NHỎ/GIẢ ĐẬP!) + 1 compact LƯỚT;
	#   TUYỆT KỸ stays hidden while charging and pops in glowing ONLY at 100%!
	# - 2D Aim-Stick: quick tap = Smart Open-Court Aim; hold & drag in 2D = live 3D Aim Reticle on opponent's court!
	_mobile_clear_pad = _add_pad(_touch_container, "ĐÁNH", UIPalette.ACCENT_BLUE, Vector2(-130.0, -130.0), 108.0)
	_mobile_clear_pad.shot_triggered_2d.connect(func(v: Vector2, man: bool) -> void: clear_shot.emit(v.x, man, v.y))
	_mobile_clear_pad.aim_preview_changed.connect(func(v: Vector2, act: bool) -> void: mobile_aim_preview.emit(InputFrame.ACTION_CLEAR, v, act))

	_mobile_drop_pad = _add_pad(_touch_container, "BỎ NHỎ", UIPalette.ACCENT_MINT, Vector2(-251.0, -121.0), 98.0)
	_mobile_drop_pad.shot_triggered_2d.connect(func(v: Vector2, man: bool) -> void: drop_shot.emit(v.x, man, v.y))
	_mobile_drop_pad.aim_preview_changed.connect(func(v: Vector2, act: bool) -> void: mobile_aim_preview.emit(InputFrame.ACTION_DROP, v, act))

	# Added AFTER move_stick so its circular hit-test sits cleanly above Floating Joystick if user picks Floating!
	_mobile_jump_pad = _add_pad(_touch_container, "NHẢY", UIPalette.ACCENT_GOLD, Vector2(30.0, -326.0), 92.0)
	_mobile_jump_pad.hold_mode = true
	_mobile_jump_pad.roll_release = false
	_mobile_jump_pad.pad_pressed.connect(func() -> void: jump_down.emit())
	_mobile_jump_pad.pad_released.connect(func() -> void: jump_up.emit())

	_mobile_dash_pad = _add_pad(_touch_container, "LƯỚT", UIPalette.ACCENT_CYAN, Vector2(-233.0, -219.0), 74.0)
	_mobile_dash_pad.instant_fire = true
	_mobile_dash_pad.pad_pressed.connect(func() -> void: dash_pressed.emit())

	_mobile_skill_pad = _add_pad(_touch_container, "TUYỆT KỸ", UIPalette.ACCENT_AMBER, Vector2(-118.0, -238.0), 88.0)
	_mobile_skill_pad.shot_triggered_2d.connect(func(v: Vector2, man: bool) -> void: skill_shot.emit(v.x, man, v.y))
	_mobile_skill_pad.aim_preview_changed.connect(func(v: Vector2, act: bool) -> void: mobile_aim_preview.emit(InputFrame.ACTION_SKILL, v, act))
	_mobile_skill_pad.visible = false

	refresh_mobile_controls_config()


func _place_pad_center(pad: TouchActionPad, center_from_br: Vector2, dia: float, safe_r: float, safe_b: float) -> void:
	if pad == null:
		return
	var r := dia * 0.5
	var cx := center_from_br.x - safe_r
	var cy := center_from_br.y - safe_b
	pad.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	pad.offset_left = cx - r
	pad.offset_right = cx + r
	pad.offset_top = cy - r
	pad.offset_bottom = cy + r
	pad.queue_redraw()


func _place_pad_bottom_left(pad: TouchActionPad, center_from_bl: Vector2, dia: float, safe_l: float, safe_b: float) -> void:
	if pad == null:
		return
	var r := dia * 0.5
	var cx := center_from_bl.x + safe_l
	var cy := center_from_bl.y - safe_b
	pad.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	pad.offset_left = cx - r
	pad.offset_right = cx + r
	pad.offset_top = cy - r
	pad.offset_bottom = cy + r
	pad.queue_redraw()


func _apply_mobile_safe_area() -> void:
	if not PlatformProfile.is_mobile():
		return
	_safe_insets = PlatformProfile.get_safe_insets(get_viewport())
	var sl := float(_safe_insets.get("left", 0.0))
	var sr := float(_safe_insets.get("right", 0.0))
	var st := float(_safe_insets.get("top", 0.0))
	var sb := float(_safe_insets.get("bottom", 0.0))

	if _pause_btn != null:
		_pause_btn.position = Vector2(14.0 + sl, 10.0 + st)
	if _skill_bar_panel != null:
		_skill_bar_panel.offset_left = 74.0 + sl
		_skill_bar_panel.offset_right = 276.0 + sl
		_skill_bar_panel.offset_top = 10.0 + st
		_skill_bar_panel.offset_bottom = 70.0 + st
	if _score_wrap != null:
		_score_wrap.offset_top = 8.0 + st
		_score_wrap.offset_bottom = 76.0 + st
	if _online_banner != null:
		_online_banner.offset_top = 74.0 + st
		_online_banner.offset_bottom = 96.0 + st
	if _drama_pill != null:
		_drama_pill.offset_top = 98.0 + st
		_drama_pill.offset_bottom = 124.0 + st
	if _toast_lbl != null:
		_toast_lbl.offset_top = 98.0 + st
		_toast_lbl.offset_bottom = 136.0 + st
	if _practice_banner != null:
		_practice_banner.offset_top = 10.0 + st
		_practice_banner.offset_bottom = 56.0 + st
	if _util_row != null:
		_util_row.offset_left = -74.0 - sr
		_util_row.offset_right = -14.0 - sr
		_util_row.offset_top = 10.0 + st
		_util_row.offset_bottom = 62.0 + st
	if _emote_drawer != null:
		_emote_drawer.offset_left = -188.0 - sr
		_emote_drawer.offset_right = -14.0 - sr
		_emote_drawer.offset_top = 68.0 + st
		_emote_drawer.offset_bottom = 180.0 + st
	if _rally_pill != null:
		_rally_pill.offset_left = -156.0 - sr
		_rally_pill.offset_right = -16.0 - sr
		_rally_pill.offset_top = 68.0 + st
		_rally_pill.offset_bottom = 100.0 + st
	if _radar_pill != null:
		_radar_pill.offset_left = -196.0 - sr
		_radar_pill.offset_right = -16.0 - sr
		_radar_pill.offset_top = 106.0 + st
		_radar_pill.offset_bottom = 156.0 + st
	if _emote_bubble != null:
		_emote_bubble.position = Vector2(14.0 + sl, 78.0 + st)
	if _vs_box != null:
		var vp := get_viewport()
		var vpw := vp.get_visible_rect().size.x if vp != null else 1280.0
		_vs_box.custom_minimum_size = Vector2(minf(700.0, maxf(460.0, vpw - sl - sr - 48.0)), 182.0)

	refresh_mobile_controls_config()


func _place_pad_top_left_center(pad: TouchActionPad, center_px: Vector2, dia: float) -> void:
	if pad == null:
		return
	var r := dia * 0.5
	pad.set_anchors_preset(Control.PRESET_TOP_LEFT)
	pad.offset_left = center_px.x - r
	pad.offset_right = center_px.x + r
	pad.offset_top = center_px.y - r
	pad.offset_bottom = center_px.y + r
	pad.queue_redraw()


func refresh_mobile_controls_config() -> void:
	if not PlatformProfile.is_mobile() or _touch_container == null:
		return
	var us := get_node_or_null("/root/UserSettings")
	var sc := clampf(float(us.get("mobile_btn_scale")), 0.80, 1.25) if us != null else 1.0
	var op := 0.86

	var sl := float(_safe_insets.get("left", 0.0))
	var sr := float(_safe_insets.get("right", 0.0))
	var st := float(_safe_insets.get("top", 0.0))
	var sb := float(_safe_insets.get("bottom", 0.0))
	var vp := get_viewport()
	var vp_sz := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)

	# Check if the user has saved a custom PUBG-style mobile button layout for the active slot!
	var active_layout: Dictionary = {}
	if us != null and us.has_method("get_active_mobile_layout"):
		active_layout = us.call("get_active_mobile_layout")
	if bool(active_layout.get("custom", false)):
		var ctrls: Dictionary = active_layout.get("controls", {})
		var safe_rect := Rect2(sl, st, maxf(100.0, vp_sz.x - sl - sr), maxf(100.0, vp_sz.y - st - sb))

		# 1. Custom Joystick (Floating or Fixed)
		var j_cfg: Dictionary = ctrls.get("joystick", {}) if ctrls.get("joystick", {}) is Dictionary else {}
		var j_sc := clampf(float(j_cfg.get("scale", 1.0)), 0.60, 1.60) * sc
		var j_op := clampf(float(j_cfg.get("opacity", op)), 0.25, 1.0)
		var j_floating := str(j_cfg.get("mode", "floating")) != "fixed"
		var j_cx := safe_rect.position.x + clampf(float(j_cfg.get("nx", 0.13)), 0.04, 0.96) * safe_rect.size.x
		var j_cy := safe_rect.position.y + clampf(float(j_cfg.get("ny", 0.78)), 0.08, 0.94) * safe_rect.size.y
		if move_stick != null:
			if j_floating:
				var stick_left := sl + 10.0
				var stick_right := clampf(maxf(vp_sz.x * 0.44, j_cx + TouchJoystick.BASE_RADIUS * j_sc + 40.0), 340.0 + sl, vp_sz.x - sr - 10.0)
				var stick_top := 82.0 + st
				var stick_bottom := vp_sz.y - sb - 10.0
				move_stick.set_anchors_preset(Control.PRESET_TOP_LEFT)
				move_stick.offset_left = stick_left
				move_stick.offset_right = stick_right
				move_stick.offset_top = stick_top
				move_stick.offset_bottom = stick_bottom
				var rest_local := Vector2(j_cx - stick_left, j_cy - stick_bottom)
				move_stick.configure_style(true, j_sc, j_op, rest_local)
			else:
				var box_half := TouchJoystick.BASE_RADIUS * j_sc * 1.25
				move_stick.set_anchors_preset(Control.PRESET_TOP_LEFT)
				move_stick.offset_left = j_cx - box_half
				move_stick.offset_right = j_cx + box_half
				move_stick.offset_top = j_cy - box_half
				move_stick.offset_bottom = j_cy + box_half
				move_stick.configure_style(false, j_sc, j_op)

		# 2. Custom Action Pads (per-button position, scale, opacity)
		for pad: TouchActionPad in [_mobile_clear_pad, _mobile_drop_pad, _mobile_skill_pad]:
			if pad != null:
				pad.fire_on_press = true
		if _mobile_jump_pad != null:
			_mobile_jump_pad.roll_release = false
			_mobile_jump_pad.visible = true

		var pad_specs := [
			["clear", _mobile_clear_pad, 116.0],
			["drop",  _mobile_drop_pad,  108.0],
			["dash",  _mobile_dash_pad,   84.0],
			["jump",  _mobile_jump_pad,   96.0],
			["skill", _mobile_skill_pad,  96.0],
		]
		for spec in pad_specs:
			var cid: String = spec[0]
			var pad: TouchActionPad = spec[1]
			var base_dia: float = spec[2]
			if pad == null:
				continue
			var cfg: Dictionary = ctrls.get(cid, {}) if ctrls.get(cid, {}) is Dictionary else {}
			var dia := base_dia * clampf(float(cfg.get("scale", 1.0)), 0.60, 1.60) * sc
			pad.control_opacity = clampf(float(cfg.get("opacity", op)), 0.25, 1.0)
			var cx := safe_rect.position.x + clampf(float(cfg.get("nx", 0.5)), 0.04, 0.96) * safe_rect.size.x
			var cy := safe_rect.position.y + clampf(float(cfg.get("ny", 0.5)), 0.08, 0.94) * safe_rect.size.y
			_place_pad_top_left_center(pad, Vector2(cx, cy), dia)

		_mobile_skill_was_ready = _skill_pct >= 100.0
		_refresh_mobile_action_labels()
		return

	# Default ergonomic layout (when active slot has not been customized)
	# 1. Floating Bottom-Left Joystick (Dynamic Origin-Follow across lower-left zone) + Left NHẢY cleanly above it!
	var joy_r := TouchJoystick.BASE_RADIUS * sc
	var joy_rest_from_bl := Vector2(24.0 + joy_r + 12.0, -(24.0 + joy_r + 8.0))
	if move_stick != null:
		var stick_left := 14.0 + sl
		var stick_right := clampf(vp_sz.x * 0.44, 360.0 + sl, 520.0 + sl)
		var stick_top := 82.0 + st
		var stick_bottom := -12.0 - sb
		move_stick.set_anchors_preset(Control.PRESET_LEFT_WIDE)
		move_stick.anchor_right = 0.0
		move_stick.offset_left = stick_left
		move_stick.offset_right = stick_right
		move_stick.offset_top = stick_top
		move_stick.offset_bottom = stick_bottom
		# Convert rest center into move_stick's local bottom-left coordinate frame
		var rest_local := Vector2(joy_rest_from_bl.x + sl - stick_left, joy_rest_from_bl.y - sb - stick_bottom)
		move_stick.configure_style(true, sc, op, rest_local)

	# 2. 0ms Fire-on-Press Right Pads + Manual LƯỚT + Left NHẢY (scaled cleanly with >=16px gap up to 1.25x!)
	for pad: TouchActionPad in [_mobile_clear_pad, _mobile_drop_pad, _mobile_skill_pad]:
		if pad != null:
			pad.fire_on_press = true
			pad.control_opacity = op
	if _mobile_dash_pad != null:
		_mobile_dash_pad.control_opacity = op
	if _mobile_jump_pad != null:
		_mobile_jump_pad.control_opacity = op
		_mobile_jump_pad.roll_release = false
		_mobile_jump_pad.visible = true

	var d_clear := 116.0 * sc
	var d_drop := 108.0 * sc
	var d_dash := 84.0 * sc
	var d_skill := 96.0 * sc
	var d_jump := 96.0 * sc

	var c_clear := Vector2(-24.0 - d_clear * 0.5, -24.0 - d_clear * 0.5)
	var c_drop := Vector2(c_clear.x - 134.0 * sc, c_clear.y + 4.0 * sc)
	var c_dash := Vector2(c_drop.x + 6.0 * sc, c_drop.y - 118.0 * sc)
	var c_skill := Vector2(c_clear.x + 2.0 * sc, c_clear.y - 126.0 * sc)

	# Clamp top of left NHẢY cleanly below top HUD bar on ultra-short viewports
	var raw_jump_cy := joy_rest_from_bl.y - joy_r - d_jump * 0.5 - 24.0 * sc
	var min_jump_cy := -(vp_sz.y - sb - (92.0 + st + d_jump * 0.5))
	var c_jump := Vector2(24.0 + d_jump * 0.5 + 14.0, maxf(raw_jump_cy, min_jump_cy))

	var sk_ready := _skill_pct >= 100.0
	_place_pad_bottom_left(_mobile_jump_pad, c_jump, d_jump, sl, sb)
	_place_pad_center(_mobile_clear_pad, c_clear, d_clear, sr, sb)
	_place_pad_center(_mobile_drop_pad, c_drop, d_drop, sr, sb)
	_place_pad_center(_mobile_dash_pad, c_dash, d_dash, sr, sb)
	_place_pad_center(_mobile_skill_pad, c_skill, d_skill, sr, sb)
	_mobile_skill_was_ready = sk_ready

	_refresh_mobile_action_labels()


func _refresh_mobile_action_labels() -> void:
	if not PlatformProfile.is_mobile():
		return
	var sk_ready := _skill_pct >= 100.0

	if _serve_hint_active:
		# Ultra-clean Serve layout: 2 buttons on right (GIAO CAO, GIAO NGẮN) + 1 GIAO VẨY on Left NHẢY!
		if _mobile_clear_pad != null:
			_mobile_clear_pad.set_visual_state("GIAO", "CAO", false, 0.0, false, -1.0, UIPalette.ACCENT_BLUE)
		if _mobile_drop_pad != null:
			_mobile_drop_pad.set_visual_state("GIAO", "NGẮN", false, 0.0, false, -1.0, UIPalette.ACCENT_MINT)
		if _mobile_jump_pad != null:
			_mobile_jump_pad.visible = true
			_mobile_jump_pad.hold_mode = false
			_mobile_jump_pad.instant_fire = true
			_mobile_jump_pad.set_visual_state("GIAO", "VẨY", true, 0.0, false, -1.0, UIPalette.ACCENT_GOLD)
		if _mobile_dash_pad != null:
			_mobile_dash_pad.visible = false
		if _mobile_skill_pad != null:
			_mobile_skill_pad.visible = false
		return

	if _mobile_jump_pad != null:
		_mobile_jump_pad.visible = true
		_mobile_jump_pad.hold_mode = true
		_mobile_jump_pad.instant_fire = false
		_mobile_jump_pad.roll_release = false

	if _mobile_in_air:
		# Keep ĐÁNH & BỎ NHỎ steady and uncluttered while airborne (mid-air Jump Smash / Air Feint Drop still execute cleanly!)
		if _mobile_clear_pad != null:
			_mobile_clear_pad.set_visual_state("ĐÁNH", "", false, 0.0, false, -1.0, UIPalette.ACCENT_BLUE, _mobile_strike_ready)
		if _mobile_drop_pad != null:
			_mobile_drop_pad.set_visual_state("BỎ NHỎ", "", false, 0.0, false, -1.0, UIPalette.ACCENT_MINT, _mobile_strike_ready)
		if _mobile_jump_pad != null:
			_mobile_jump_pad.set_visual_state("NHẢY", "TRÊN KHÔNG", false, 0.0, true, -1.0, UIPalette.ACCENT_GOLD)
		if _mobile_dash_pad != null:
			_mobile_dash_pad.visible = true
			_mobile_dash_pad.set_visual_state("LƯỚT", "", false, _mobile_dash_cd_frac, true)
	else:
		if _mobile_clear_pad != null:
			_mobile_clear_pad.set_visual_state("ĐÁNH", "CHỤP LƯỚI!" if _mobile_net_kill_ready else "", _mobile_net_kill_ready, 0.0, false, -1.0, UIPalette.ACCENT_BLUE, _mobile_strike_ready)
		if _mobile_drop_pad != null:
			_mobile_drop_pad.set_visual_state("BỎ NHỎ", "", false, 0.0, false, -1.0, UIPalette.ACCENT_MINT, _mobile_strike_ready)
		if _mobile_jump_pad != null:
			_mobile_jump_pad.set_visual_state("NHẢY", "GỒNG NHẢY!" if _mobile_smash_ready else "", _mobile_smash_ready, 0.0, _stamina_exhausted_ui, -1.0, UIPalette.ACCENT_GOLD)
		if _mobile_dash_pad != null:
			_mobile_dash_pad.visible = true
			_mobile_dash_pad.set_visual_state("LƯỚT", "HỤT HƠI" if _mobile_dash_disabled else "", false, _mobile_dash_cd_frac, _mobile_dash_disabled)

	if _mobile_skill_pad != null:
		# Keep right side ultra-clean: hide TUYỆT KỸ completely while charging (top-left bar shows %), pop in ONLY at 100%!
		_mobile_skill_pad.visible = sk_ready
		_mobile_skill_was_ready = sk_ready
		if sk_ready:
			_mobile_skill_pad.set_visual_state("TUYỆT KỸ", "SẴN SÀNG!", true, 0.0, false, 1.0)


func update_mobile_action_states(smash_ready: bool, net_kill_ready: bool, dash_cd_frac: float, dash_disabled: bool, in_air: bool = false, air_y: float = 0.0, in_strike_range: bool = false) -> void:
	if not PlatformProfile.is_mobile():
		return
	var air_changed := (_mobile_in_air != in_air) or (in_air and absf(_mobile_air_y - air_y) > 0.04)
	var changed := (
		_mobile_smash_ready != smash_ready
		or _mobile_net_kill_ready != net_kill_ready
		or _mobile_strike_ready != in_strike_range
		or absf(_mobile_dash_cd_frac - dash_cd_frac) > 0.02
		or _mobile_dash_disabled != dash_disabled
		or air_changed
	)
	if not changed:
		return
	_mobile_smash_ready = smash_ready
	_mobile_net_kill_ready = net_kill_ready
	_mobile_strike_ready = in_strike_range
	_mobile_dash_cd_frac = clampf(dash_cd_frac, 0.0, 1.0)
	_mobile_dash_disabled = dash_disabled
	_mobile_in_air = in_air
	_mobile_air_y = air_y if in_air else 0.0
	_refresh_mobile_action_labels()


func update_practice_hero_name(hero_name: String) -> void:
	if _practice_hero_lbl != null:
		_practice_hero_lbl.text = hero_name.to_upper()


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
	dim.color = UIPalette.DIM_PASTEL
	_pause_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(376.0, 0.0)
	card.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_CREAM, UIPalette.INK_OUTLINE, 26, 6))
	center.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 24)
	pad.add_theme_constant_override("margin_right", 24)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 20)
	card.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)

	var p_mwrap := CenterContainer.new()
	p_mwrap.add_child(UIPalette.make_mascot_rect(&"sleep", 74.0))
	v.add_child(p_mwrap)

	_pause_title_lbl = UIPalette.make_label("TẠM DỪNG", 24, UIPalette.TEXT_PRIMARY, &"extrabold")
	_pause_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_pause_title_lbl)

	_pause_online_warn_lbl = UIPalette.make_label("⚠ Trận Online vẫn đang tiếp tục chạy", 11, UIPalette.ACCENT_AMBER, &"bold")
	_pause_online_warn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_online_warn_lbl.visible = false
	v.add_child(_pause_online_warn_lbl)

	var b_resume := UIPalette.make_button("TIẾP TỤC", &"mint", Vector2(0.0, 44.0), 15)
	b_resume.pressed.connect(func() -> void: toggle_pause())
	v.add_child(b_resume)

	_pause_restart_btn = UIPalette.make_button("ĐẤU LẠI TỪ ĐẦU", &"primary", Vector2(0.0, 44.0), 14)
	_pause_restart_btn.pressed.connect(func() -> void:
		_pause_overlay.visible = false
		rematch_pressed.emit()
	)
	v.add_child(_pause_restart_btn)

	if PlatformProfile.is_mobile():
		# Mobile consolidates Camera & Reset-Serve utility buttons inside Pause menu to keep top bar uncluttered!
		var b_cam := UIPalette.make_button("📷 ĐỔI GÓC NHÌN CAMERA", &"glass", Vector2(0.0, 42.0), 14)
		b_cam.pressed.connect(func() -> void:
			camera_cycle_requested.emit()
		)
		v.add_child(b_cam)

		var b_layout := UIPalette.make_button("🎛 TÙY CHỈNH NÚT", &"gold", Vector2(0.0, 42.0), 14)
		b_layout.pressed.connect(func() -> void:
			if _settings_modal != null and _settings_modal._layout_editor != null:
				_pause_overlay.visible = false
				var ed := _settings_modal._layout_editor
				if not ed.closed.is_connected(_on_pause_layout_editor_closed):
					ed.closed.connect(_on_pause_layout_editor_closed, CONNECT_ONE_SHOT)
				ed.open_editor()
		)
		v.add_child(b_layout)

		_pause_reset_point_btn = UIPalette.make_button("↻ ĐẶT LẠI PHA CẦU", &"glass", Vector2(0.0, 42.0), 14)
		_pause_reset_point_btn.pressed.connect(func() -> void:
			_pause_overlay.visible = false
			reset_pressed.emit()
		)
		v.add_child(_pause_reset_point_btn)

	var b_guide := UIPalette.make_button("📖 SỔ TAY KỸ THUẬT", &"glass", Vector2(0.0, 42.0), 14)
	b_guide.pressed.connect(func() -> void:
		if _guide_modal != null:
			_guide_modal.open_modal("controls")
	)
	v.add_child(b_guide)

	var b_audio := UIPalette.make_button("⚙ CÀI ĐẶT", &"glass", Vector2(0.0, 42.0), 14)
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
	dim.color = UIPalette.DIM_PASTEL
	_result_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460.0, 0.0)
	card.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_CREAM, UIPalette.INK_OUTLINE, 28, 6))
	center.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 28)
	pad.add_theme_constant_override("margin_right", 28)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 22)
	card.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)

	var res_mwrap := CenterContainer.new()
	_res_mascot = UIPalette.make_mascot_rect(&"win", 92.0)
	res_mwrap.add_child(_res_mascot)
	v.add_child(res_mwrap)

	_res_title_lbl = UIPalette.make_label("CHIẾN THẮNG!", 32, UIPalette.ACCENT_MINT, &"extrabold")
	_res_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_res_title_lbl)

	_res_score_lbl = UIPalette.make_label("SET 2 - 0  •  11 - 7", 18, UIPalette.TEXT_PRIMARY, &"extrabold")
	_res_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_res_score_lbl)

	var stat_box := PanelContainer.new()
	stat_box.add_theme_stylebox_override("panel", UIPalette.make_soft_subcard(UIPalette.BG_SOFT_SKY, Color(0.76, 0.84, 0.94, 1.0), 16))
	v.add_child(stat_box)
	var st_pad := MarginContainer.new()
	st_pad.add_theme_constant_override("margin_left", 14)
	st_pad.add_theme_constant_override("margin_right", 14)
	st_pad.add_theme_constant_override("margin_top", 8)
	st_pad.add_theme_constant_override("margin_bottom", 8)
	stat_box.add_child(st_pad)
	_res_stats_lbl = UIPalette.make_label("", 13, UIPalette.TEXT_PRIMARY, &"bold")
	_res_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	st_pad.add_child(_res_stats_lbl)

	_res_reward_lbl = UIPalette.make_label("+75 XU  •  +95 XP", 17, UIPalette.ACCENT_GOLD, &"extrabold")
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
	if _res_mascot != null:
		_res_mascot.texture = UIPalette.get_mascot_tex(&"win" if (won or is_champ or is_spec) else &"lose")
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
	if _score_home_av != null and _score_home_av_frame != null:
		var htex := _load_hud_tex(str(skill_cfg.get("portrait", "")))
		if htex != null:
			_score_home_av.texture = htex
			_score_home_av_frame.visible = true
	if _mobile_skill_pad != null:
		_mobile_skill_pad.accent_color = _skill_primary
		_mobile_skill_pad.queue_redraw()


func update_skill_gauges(my_pct: float, opp_pct: float) -> void:
	_skill_pct = clampf(my_pct, 0.0, 100.0)
	if _skill_bar_fill != null:
		_skill_bar_fill.anchor_right = _skill_pct / 100.0
		_skill_bar_fill.offset_right = 0.0
		_skill_bar_fill.color = _skill_accent if _skill_pct >= 100.0 else _skill_primary
	if _skill_prompt_lbl != null:
		if _skill_pct >= 100.0:
			_skill_prompt_lbl.text = "SẴN SÀNG! [Q]" if PlatformProfile.is_pc() else "SẴN SÀNG!"
			_skill_prompt_lbl.add_theme_color_override("font_color", UIPalette.readable_accent_on_cream(_skill_primary))
		else:
			_skill_prompt_lbl.text = "%d%%" % int(_skill_pct)
			_skill_prompt_lbl.add_theme_color_override("font_color", UIPalette.TEXT_MUTED)
	if _opp_skill_fill != null:
		_opp_skill_fill.anchor_right = clampf(opp_pct / 100.0, 0.0, 1.0)
		_opp_skill_fill.offset_right = 0.0
	if PlatformProfile.is_mobile():
		_refresh_mobile_action_labels()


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
		_dash_fill.anchor_right = frac
		_dash_fill.offset_right = 0.0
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
			st.border_color = UIPalette.INK_OUTLINE
			st.bg_color = UIPalette.BG_CREAM.lerp(Color(prim.r, prim.g, prim.b, 0.98), 0.16)
	if _cutin_hero_lbl != null:
		var side_txt := "TUYỆT KỸ" if is_human_team else "ĐỐI THỦ RA ĐÒN"
		_cutin_hero_lbl.text = "%s  •  %s" % [str(skill_cfg.get("hero_name", "HERO")).to_upper(), side_txt]
		_cutin_hero_lbl.add_theme_color_override("font_color", UIPalette.readable_accent_on_cream(prim))
	if _cutin_title_lbl != null:
		_cutin_title_lbl.text = str(skill_cfg.get("title", "SOLAR METEOR"))
		_cutin_title_lbl.add_theme_color_override("font_color", acc.lightened(0.12))
	if _cutin_sub_lbl != null:
		var arch := str(skill_cfg.get("archetype_tag", ""))
		var sub := str(skill_cfg.get("subtitle", ""))
		_cutin_sub_lbl.text = ("%s  •  %s" % [arch, sub]) if arch != "" else sub
	if _cutin_portrait != null:
		var pp := str(skill_cfg.get("portrait", ""))
		var ptex := _load_hud_tex(pp)
		if ptex != null:
			_cutin_portrait.texture = ptex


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
		_practice_drill_btn.text = (drill_name + " ↻") if PlatformProfile.is_mobile() else ("[F7] " + drill_name)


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
	if _emote_drawer != null and enabled:
		_emote_drawer.visible = false
	if _reset_btn != null:
		_reset_btn.visible = (not enabled) and (not PlatformProfile.is_mobile())
	if _pause_restart_btn != null:
		_pause_restart_btn.visible = (not enabled) and (not _is_online_match_ui)
	if _pause_reset_point_btn != null:
		_pause_reset_point_btn.visible = (not enabled) and (not _is_online_match_ui)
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
	_last_ping_ms_ui = ms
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


func _pop_score_avatar(frame: PanelContainer) -> void:
	if frame == null or not frame.visible or DisplayServer.get_name() == "headless" or not frame.is_inside_tree():
		return
	frame.pivot_offset = frame.size * 0.5
	var tw := frame.create_tween()
	tw.set_trans(Tween.TRANS_BACK)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(frame, "scale", Vector2(1.24, 1.24), 0.14)
	tw.tween_property(frame, "scale", Vector2.ONE, 0.20)


func update_scoreboard(rules: MatchRules, viewer_team: int = 0) -> void:
	var my_idx := clampi(viewer_team, 0, 1)
	var opp_idx := 1 - my_idx
	var new_h := int(rules.scores[my_idx])
	var new_a := int(rules.scores[opp_idx])
	if new_h > _last_score_home:
		_pop_score_avatar(_score_home_av_frame)
	if new_a > _last_score_away:
		_pop_score_avatar(_score_away_av_frame)
	_last_score_home = new_h
	_last_score_away = new_a
	_score_home_lbl.text = str(new_h)
	_score_away_lbl.text = str(new_a)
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
	_drama_pill.add_theme_stylebox_override("panel", UIPalette.make_chibi_card(UIPalette.BG_SOFT_LEMON, UIPalette.ACCENT_AMBER, 14, 4))
	_drama_pill.visible = false
	root.add_child(_drama_pill)
	_drama_lbl = UIPalette.make_label("🏆 MATCH POINT!", 13, UIPalette.ACCENT_GOLD, &"extrabold")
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

	_replay_skip_lbl = UIPalette.make_label("Chạm màn hình để bỏ qua phát lại" if PlatformProfile.is_mobile() else "Nhấn [SPACE] hoặc CLICK để bỏ qua phát lại", 12, Color(0.94, 0.97, 1.0, 0.88), &"bold")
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

	_vs_box = PanelContainer.new()
	_vs_box.custom_minimum_size = Vector2(680.0, 182.0) if PlatformProfile.is_mobile() else Vector2(760.0, 196.0)
	_vs_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vs_box.add_theme_stylebox_override("panel", UIPalette.make_glass_card(Color(1.0, 0.78, 0.24, 0.80), 22))
	vs_center.add_child(_vs_box)

	var vsp := MarginContainer.new()
	vsp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vsp.add_theme_constant_override("margin_left", 24)
	vsp.add_theme_constant_override("margin_right", 24)
	vsp.add_theme_constant_override("margin_top", 16)
	vsp.add_theme_constant_override("margin_bottom", 16)
	_vs_box.add_child(vsp)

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

	# Left Fighter (with cute Chibi Sticker Polaroid Frame!)
	var l_av := UIPalette.make_sticker_avatar(null, 92.0, UIPalette.ACCENT_MINT, 18)
	_vs_left_portrait = l_av.get_node("AvatarTex") as TextureRect
	vs_row.add_child(l_av)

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
	_vs_left_skill = UIPalette.make_label("SOLAR METEOR", 12, UIPalette.ACCENT_GOLD, &"extrabold")
	l_sk_row.add_child(_vs_left_skill_icon)
	l_sk_row.add_child(_vs_left_skill)
	lv.add_child(_vs_left_name)
	lv.add_child(l_sk_row)

	var vs_col := VBoxContainer.new()
	vs_col.alignment = BoxContainer.ALIGNMENT_CENTER
	vs_col.add_theme_constant_override("separation", 0)
	var vs_m := CenterContainer.new()
	vs_m.add_child(UIPalette.make_mascot_rect(&"cheer", 46.0))
	vs_col.add_child(vs_m)
	var vs_lbl := UIPalette.make_outlined_label("VS", 36, Color(1.0, 0.84, 0.28), UIPalette.INK_OUTLINE, 7)
	vs_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs_col.add_child(vs_lbl)
	vs_row.add_child(vs_col)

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
	_vs_right_skill = UIPalette.make_label("IMPERIAL PHOENIX", 12, UIPalette.ACCENT_GOLD, &"extrabold")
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

	var r_av := UIPalette.make_sticker_avatar(null, 92.0, UIPalette.ACCENT_CORAL, 18)
	_vs_right_portrait = r_av.get_node("AvatarTex") as TextureRect
	vs_row.add_child(r_av)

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
	# On Mobile: sleek single-line bar tucked cleanly in the unused bottom-center gap between Joystick & Action Arc (ZERO court overlap!)
	_blv_bar = PanelContainer.new()
	if PlatformProfile.is_mobile():
		_blv_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_blv_bar.offset_left = 232.0
		_blv_bar.offset_right = -326.0
		_blv_bar.offset_top = -46.0
		_blv_bar.offset_bottom = -12.0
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
		bar_r.custom_minimum_size = Vector2(3.0, 18.0)
		bar_r.pivot_offset = Vector2(1.5, 9.0)
		bar_r.scale = Vector2(1.0, 0.28)
		bar_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar_r.color = UIPalette.ACCENT_CYAN
		eq_box.add_child(bar_r)
		_blv_eq_bars.append(bar_r)

	_blv_lbl = UIPalette.make_label("🎙️ BLV: Chào mừng quý vị đến với trận đại chiến!", 12, UIPalette.TEXT_PRIMARY, &"bold")
	_blv_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_blv_lbl.clip_text = true
	br.add_child(_blv_lbl)


func show_umpire_call(call_text: String, accent_col: Color = Color(1.0, 0.86, 0.28)) -> void:
	if PlatformProfile.is_mobile():
		# Keep Mobile viewport uncluttered (umpire voice + concise rule toast still announce every call!)
		return
	if _umpire_pill == null or _umpire_lbl == null:
		return
	_umpire_lbl.text = "👨‍⚖️ TRỌNG TÀI: %s" % call_text
	_umpire_lbl.add_theme_color_override("font_color", UIPalette.readable_accent_on_cream(accent_col))
	_tint_panel_border(_umpire_pill, UIPalette.INK_OUTLINE.lerp(accent_col, 0.35))
	_umpire_pill.modulate.a = 1.0
	_umpire_pill.visible = true
	_umpire_timer = 2.4


func show_commentary(line: String, hype: bool = false, duration: float = 3.8, speaker: String = "BLV NAM MINH", is_female: bool = false) -> void:
	if PlatformProfile.is_mobile():
		# Keep Mobile bottom court clean (commentator voice plays normally without obscuring the baseline!)
		return
	if _blv_bar == null or _blv_lbl == null:
		return
	var icon := "🎧" if is_female else "🎙️"
	_blv_lbl.text = "%s %s: %s" % [icon, speaker, line]
	var col: Color
	if is_female:
		col = UIPalette.ACCENT_PINK if hype else Color(0.86, 0.36, 0.64)
	else:
		col = UIPalette.ACCENT_AMBER if hype else UIPalette.ACCENT_BLUE
	_blv_lbl.add_theme_color_override("font_color", UIPalette.ACCENT_GOLD if hype else UIPalette.TEXT_PRIMARY)
	_tint_panel_border(_blv_bar, UIPalette.INK_OUTLINE.lerp(col, 0.40))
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
	var r_col := UIPalette.readable_accent_on_cream(accent_col) if is_ultimate else (UIPalette.ACCENT_CORAL if kmh >= 360 else UIPalette.ACCENT_GOLD)
	_radar_val_lbl.add_theme_color_override("font_color", r_col)
	_tint_panel_border(_radar_pill, UIPalette.INK_OUTLINE.lerp(r_col, 0.35))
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
	var d_col := UIPalette.readable_accent_on_cream(col)
	_drama_lbl.add_theme_color_override("font_color", d_col)
	_tint_panel_border(_drama_pill, UIPalette.INK_OUTLINE.lerp(d_col, 0.35))
	_drama_pill.visible = true


func set_zone_focus_visual(active: bool) -> void:
	if _focus_vignette != null:
		_focus_vignette.visible = active


func set_replay_overlay(active: bool, speed_kmh: int = 0) -> void:
	_replay_active = active
	if PlatformProfile.is_mobile() and _touch_container != null:
		if active:
			_cancel_all_touches()
		_touch_container.visible = (not active) and (not _is_spectator_ui)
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
	_vs_left_skill.add_theme_color_override("font_color", UIPalette.readable_accent_on_cream(left_sk.get("accent_color", UIPalette.ACCENT_GOLD) as Color))
	_vs_right_name.text = right_name.to_upper()
	var r_itex := _load_hud_tex(str(right_sk.get("icon", "")))
	if _vs_right_skill_icon != null:
		_vs_right_skill_icon.texture = r_itex
		_vs_right_skill_icon.visible = r_itex != null
	_vs_right_skill.text = "%s  •  %s" % [str(right_sk.get("hero_name", "")), str(right_sk.get("title", "")) if r_itex != null else str(right_sk.get("badge", ""))]
	_vs_right_skill.add_theme_color_override("font_color", UIPalette.readable_accent_on_cream(right_sk.get("accent_color", UIPalette.ACCENT_GOLD) as Color))
	var lp := str(left_sk.get("portrait", ""))
	var ltex := _load_hud_tex(lp)
	if ltex != null:
		_vs_left_portrait.texture = ltex
		if _score_home_av != null and _score_home_av_frame != null:
			_score_home_av.texture = ltex
			_score_home_av_frame.visible = true
	var rp := str(right_sk.get("portrait", ""))
	var rtex := _load_hud_tex(rp)
	if rtex != null:
		_vs_right_portrait.texture = rtex
		if _score_away_av != null and _score_away_av_frame != null:
			_score_away_av.texture = rtex
			_score_away_av_frame.visible = true
	_vs_max = duration
	_vs_timer = duration
	_vs_overlay.modulate.a = 1.0
	_vs_overlay.visible = true
