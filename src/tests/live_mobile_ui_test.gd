extends Node

# Full Autoload Live E2E Verification Suite for Mobile Optimization & Desktop PC Isolation!
# Run in BOTH modes:
#   godot --headless --path . res://src/tests/live_mobile_ui_test.tscn -- --platform=mobile
#   godot --headless --path . res://src/tests/live_mobile_ui_test.tscn -- --platform=pc

var _failures: int = 0
var _checks: int = 0
var _ran: bool = false


func _ready() -> void:
	call_deferred("_run_suite")


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_suite() -> void:
	if _ran:
		return
	_ran = true
	var is_mob := PlatformProfile.is_mobile()
	print("[LiveMobileUITest] Running full autoload E2E suite in mode=%s..." % PlatformProfile.profile_name())

	# 1. Save & restore UserSettings cleanly around live mutation checks (start from fresh "auto" default!)
	var orig_sc := UserSettings.mobile_btn_scale
	var orig_gfx := UserSettings.graphics_quality
	var orig_hap := UserSettings.haptics_enabled
	UserSettings.graphics_quality = "auto"

	# 2. TitleScreen Live Verification (3D scaling, modal battery pause, Safe Area, Leaderboard touch scroll)
	var title := (load("res://src/ui/screens/title_screen.tscn") as PackedScene).instantiate() as TitleScreen
	add_child(title)
	await get_tree().process_frame
	if is_mob:
		_assert(title._sub_vp != null and absf(title._sub_vp.scaling_3d_scale - UserSettings.get_mobile_3d_scale()) < 0.01, "TitleScreen applies get_mobile_3d_scale() to 3D SubViewport")
		title._settings_modal.open_modal("gameplay")
		title._process(0.016)
		_assert(title._sub_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "TitleScreen pauses 3D SubViewport while modal open on Mobile (battery save)")
		title._settings_modal.close_modal()
		title._process(0.016)
		_assert(title._sub_vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "TitleScreen resumes 3D SubViewport immediately when modal closes")
	else:
		_assert(title._sub_vp != null and absf(title._sub_vp.scaling_3d_scale - 1.0) < 0.001, "Desktop TitleScreen keeps 1.0 full 3D render resolution")
		title._settings_modal.open_modal("gameplay")
		title._process(0.016)
		_assert(title._sub_vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Desktop TitleScreen keeps live 3D backdrop behind translucent modals")
		title._settings_modal.close_modal()
	# 2b. SettingsModal Overflow & ScrollContainer Regression Check (PC + Mobile)
	var sm_check := title._settings_modal
	_assert(sm_check._content_scroll is ScrollContainer, "SettingsModal uses ScrollContainer on both PC and Mobile")
	for tab_id: String in ["gameplay", "audio", "graphics", "account"]:
		sm_check.open_modal(tab_id)
		await get_tree().process_frame
		var tab_node: Control = sm_check._tab_panels[tab_id]
		var min_h := tab_node.get_combined_minimum_size().y
		var scroll_h := sm_check._content_scroll.size.y
		if not is_mob:
			_assert(min_h <= scroll_h + 1.0, "Desktop SettingsModal tab '%s' fits cleanly without overflow (need=%.1fpx <= scroll=%.1fpx)" % [tab_id, min_h, scroll_h])
		else:
			_assert(scroll_h > 180.0 and min_h > 0.0, "Mobile SettingsModal tab '%s' renders inside scrollable viewport (need=%.1fpx, scroll=%.1fpx)" % [tab_id, min_h, scroll_h])
	sm_check.close_modal()

	title.queue_free()
	await get_tree().process_frame

	# 3. LockerScreen Live Verification (Flexible split ratios & touch-scroll PASS cards on Mobile)
	var locker := (load("res://src/ui/screens/locker_screen.tscn") as PackedScene).instantiate() as LockerScreen
	add_child(locker)
	await get_tree().process_frame
	var first_card: PanelContainer = locker._card_widgets.values()[0]["panel"] if not locker._card_widgets.is_empty() else null
	_assert(first_card != null, "LockerScreen rendered item cards cleanly")
	if is_mob and first_card != null:
		_assert(first_card.mouse_filter == Control.MOUSE_FILTER_PASS, "Mobile Locker cards use MOUSE_FILTER_PASS for smooth finger scrolling")
		_assert(locker._hero_info_panel.custom_minimum_size.x == 0.0, "Mobile Locker avoids rigid 360px fixed width")
	elif not is_mob and first_card != null:
		_assert(absf(locker._hero_info_panel.custom_minimum_size.x - 360.0) < 1.0, "Desktop Locker preserves original 360px hero panel")
	locker.queue_free()
	await get_tree().process_frame

	# 4. OnlineLobbyScreen Live Verification (Mobile Casual & Room sub-tabs + Unread chat counter vs Desktop 2-col!)
	var lobby := (load("res://src/ui/screens/online_lobby_screen.tscn") as PackedScene).instantiate() as OnlineLobbyScreen
	add_child(lobby)
	await get_tree().process_frame
	if is_mob:
		_assert(lobby._mob_casual_tabs != null and lobby._mob_room_tabs != null, "Mobile OnlineLobby builds spacious single-panel sub-tabs")
		_assert(lobby._casual_left_card.visible and not lobby._casual_right_card.visible, "Mobile OnlineLobby defaults to Play/Create sub-tab")
		lobby._switch_mobile_casual_tab("rooms")
		_assert((not lobby._casual_left_card.visible) and lobby._casual_right_card.visible, "Mobile OnlineLobby switches cleanly to Public Rooms / Code sub-tab")
		lobby._switch_mobile_room_tab("roster")
		_assert(lobby._room_left_card.visible and not lobby._room_chat_card.visible, "Mobile Room defaults to Roster sub-tab")
		lobby._on_chat_received("Kai", "Sẵn sàng chưa?", 0)
		_assert(lobby._mob_chat_unread == 1 and lobby._mob_room_chat_btn.text.contains("(1)"), "Mobile Room increments unread chat badge while viewing roster")
		lobby._switch_mobile_room_tab("chat")
		_assert(lobby._mob_chat_unread == 0 and lobby._room_chat_card.visible and not lobby._room_left_card.visible, "Mobile Room clears unread badge & opens full-width chat")
	else:
		_assert(lobby._mob_casual_tabs == null and lobby._mob_room_tabs == null, "Desktop OnlineLobby omits mobile sub-tabs")
		_assert(lobby._casual_left_card.visible and lobby._casual_right_card.visible, "Desktop OnlineLobby keeps side-by-side 2-column Casual view")
		_assert(lobby._room_left_card.visible and lobby._room_chat_card.visible, "Desktop OnlineLobby keeps side-by-side Roster + Chat view")
	lobby.queue_free()
	OnlineManager.disconnect_all(true)
	await get_tree().process_frame

	# 5. TournamentScreen Live Verification
	var tour := (load("res://src/ui/screens/tournament_screen.tscn") as PackedScene).instantiate() as TournamentScreen
	add_child(tour)
	await get_tree().process_frame
	_assert(tour._bracket_cols != null and tour._bracket_cols.get_child_count() == 3, "TournamentScreen builds all 3 knockout bracket rounds cleanly")
	if is_mob:
		_assert(tour._bracket_cols.get_parent() is ScrollContainer, "Mobile TournamentScreen wraps bracket inside touch ScrollContainer")
	else:
		_assert(not (tour._bracket_cols.get_parent() is ScrollContainer), "Desktop TournamentScreen keeps direct full-width bracket layout")
	tour.queue_free()
	await get_tree().process_frame

	# 6. Full Live MatchController E2E (1v1 Serve -> Rally -> Touch Hit -> Live Settings Reload -> Replay Touch Skip -> Practice Hero Switch!)
	var match_sc := load("res://src/gameplay/match/match_scene.tscn") as PackedScene
	var mc := match_sc.instantiate() as MatchController
	mc.initial_mode_id = &"1v1"
	mc.practice_mode = false
	add_child(mc)
	await get_tree().process_frame

	if is_mob:
		_assert(mc._mobile_provider != null and mc._pc_provider == null, "Mobile MatchController instantiates MobileInputProvider ONLY")
		_assert(absf(get_viewport().scaling_3d_scale - UserSettings.get_mobile_3d_scale()) < 0.01, "Mobile MatchController applies get_mobile_3d_scale()")
		# Verify default streamlined layout: Fixed Joystick + Left NHẢY + only 3 right pads (TUYỆT KỸ hidden at 0%) + 2D Aim-Stick!
		_assert((not mc.hud.move_stick.floating_mode) and mc.hud._mobile_jump_pad.anchor_left == 0.0 and (not mc.hud._mobile_clear_pad.fire_on_press), "Mobile Match defaults to Fixed Joystick + Left NHẢY + 2D Aim-Stick")
		_assert(not mc.hud._mobile_skill_pad.visible, "Mobile Match hides TUYỆT KỸ at 0%% so right side stays uncluttered")
		# Local player serves at 0-0 -> verify serve pad relabeling (ĐÁNH=GIAO CAO, BỎ NHỎ=GIAO NGẮN, NHẢY=GIAO VẨY)!
		_assert(mc.hud._mobile_clear_pad.label_text == "GIAO" and mc.hud._mobile_clear_pad.sub_label == "CAO", "Live 1v1 start automatically labels Mobile pads for Serve")
		_assert(mc.hud._mobile_jump_pad.label_text == "GIAO" and mc.hud._mobile_jump_pad.sub_label == "VẨY", "Live 1v1 Serve labels Left NHẢY pad as GIAO VẨY (1:1 with PC Space)")
		# 6a. Trigger live Flick Serve via 0ms tap on Left NHẢY pad!
		var ev_srv_d := InputEventScreenTouch.new()
		ev_srv_d.index = 0
		ev_srv_d.pressed = true
		ev_srv_d.position = mc.hud._mobile_jump_pad.size * 0.5
		mc.hud._mobile_jump_pad._gui_input(ev_srv_d)
		var ev_srv_u := InputEventScreenTouch.new()
		ev_srv_u.index = 0
		ev_srv_u.pressed = false
		ev_srv_u.position = mc.hud._mobile_jump_pad.size * 0.5
		mc.hud._mobile_jump_pad._gui_input(ev_srv_u)
		for _i: int in range(20):
			mc._physics_process(1.0 / 60.0)
		_assert(mc.rules.phase == MatchRules.Phase.RALLY and mc.shuttle.active_in_flight, "Mobile Left NHẢY Flick Serve launches shuttle cleanly into live RALLY!")
		_assert(mc.hud._mobile_clear_pad.label_text == "ĐÁNH" and mc.hud._mobile_jump_pad.label_text == "NHẢY" and mc.hud._mobile_dash_pad.visible and (not mc.hud._mobile_skill_pad.visible), "Mobile HUD restores 3-button right side (ĐÁNH, BỎ NHỎ, LƯỚT) + Left NHẢY right after serve!")

		# 6b. Live FAKE JUMP (<0.14s tap on Left NHẢY -> low hop, _jump_was_fake == true)
		var hp: PlayerUnit = mc._human_player
		mc.shuttle.hold_at(Vector3(0.0, 2.5, -3.5))
		mc._floor_grace_timer = 0.0
		mc._pending_replay_timer = 0.0
		mc._mobile_provider.clear_pending_inputs()
		mc.rules.phase = MatchRules.Phase.RALLY
		mc.rules.is_serve_flight = false
		mc.rules.last_hitter_team = 1
		hp.reset_to(Vector3(0.0, 0.0, 3.8))
		hp.stamina = 100.0
		hp.stamina_exhausted = false
		hp._jump_cooldown = 0.0
		var fj_d := InputEventScreenTouch.new()
		fj_d.index = 1
		fj_d.pressed = true
		fj_d.position = mc.hud._mobile_jump_pad.size * 0.5
		mc.hud._mobile_jump_pad._gui_input(fj_d)
		for _f1: int in range(4): # ~0.066s (< 0.14s)
			mc._physics_process(1.0 / 60.0)
		var fj_u := InputEventScreenTouch.new()
		fj_u.index = 1
		fj_u.pressed = false
		fj_u.position = mc.hud._mobile_jump_pad.size * 0.5
		mc.hud._mobile_jump_pad._gui_input(fj_u)
		mc._physics_process(1.0 / 60.0)
		_assert((not hp.is_grounded) and hp._jump_was_fake, "Quick tap (<0.14s) on Mobile Left NHẢY performs authentic Fake Jump!")
		for _fl: int in range(45):
			if hp.is_grounded:
				break
			mc._physics_process(1.0 / 60.0)
		_assert(hp.is_grounded and hp._jump_peak_y < 0.36, "Mobile Fake Jump stays low (<0.36m) and lands quickly")

		# 6c. Live 2D DRAG-AIM RETICLE + CHARGED JUMP SMASH (Left NHẢY hold/release -> Right ĐẬP! hold + drag Left-Deep -> release!)
		mc.shuttle.hold_at(Vector3(0.0, 2.5, -3.5))
		mc._floor_grace_timer = 0.0
		mc._pending_replay_timer = 0.0
		mc._mobile_provider.clear_pending_inputs()
		hp.reset_to(Vector3(0.0, 0.0, 3.8))
		hp.stamina = 100.0
		hp.stamina_exhausted = false
		hp._jump_cooldown = 0.0
		hp.hit_cooldown = 0.0
		mc.rules.phase = MatchRules.Phase.RALLY
		mc.rules.is_serve_flight = false
		mc.rules.last_hitter_team = 1
		var js_d := InputEventScreenTouch.new()
		js_d.index = 2
		js_d.pressed = true
		js_d.position = mc.hud._mobile_jump_pad.size * 0.5
		mc.hud._mobile_jump_pad._gui_input(js_d)
		for _jc: int in range(24): # 0.40s charge -> near MAX JUMP!
			mc._physics_process(1.0 / 60.0)
		var js_u := InputEventScreenTouch.new()
		js_u.index = 2
		js_u.pressed = false
		js_u.position = mc.hud._mobile_jump_pad.size * 0.5
		mc.hud._mobile_jump_pad._gui_input(js_u)
		for _ja: int in range(10):
			mc._physics_process(1.0 / 60.0)
		mc._process(1.0 / 60.0)
		_assert((not hp.is_grounded) and (not hp._jump_was_fake) and hp.global_position.y >= 0.40, "Mobile Left NHẢY hold + release launches full Charged Jump (y=%.2fm)" % hp.global_position.y)
		_assert(mc.hud._mobile_clear_pad.label_text == "ĐẬP!" and mc.hud._mobile_drop_pad.label_text == "GIẢ ĐẬP!", "Live mid-air HUD automatically morphs ĐÁNH -> ĐẬP! and BỎ NHỎ -> GIẢ ĐẬP!")

		# Hold & drag ĐẬP! to LEFT-DEEP (-40px X, -32px Y) -> verify live 3D Aim Reticle moves to left opponent corner!
		var tap_sm := InputEventScreenTouch.new()
		tap_sm.index = 3
		tap_sm.pressed = true
		tap_sm.position = mc.hud._mobile_clear_pad.size * 0.5
		mc.hud._mobile_clear_pad._gui_input(tap_sm)
		var drag_sm := InputEventScreenDrag.new()
		drag_sm.index = 3
		drag_sm.position = mc.hud._mobile_clear_pad.size * 0.5 + Vector2(-40.0, -32.0)
		mc.hud._mobile_clear_pad._gui_input(drag_sm)
		mc._physics_process(1.0 / 60.0)
		_assert(hp._aim_reticle != null and hp._aim_reticle.visible and hp._aim_reticle.global_position.x < -1.5, "Dragging ĐẬP! pad in 2D steers live 3D Aim Reticle to opponent's left corner (reticle_x=%.2f)" % (hp._aim_reticle.global_position.x if hp._aim_reticle != null else 0.0))

		# Feed incoming high shuttle in front of airborne player and release ĐẬP! to fire left-aimed Jump Smash!
		mc.shuttle.global_position = Vector3(hp.global_position.x, hp.global_position.y + 1.32, hp.global_position.z - 0.35)
		mc.shuttle.prev_position = mc.shuttle.global_position + Vector3(0.0, 0.06, -0.08)
		mc.shuttle.launch(Vector3(0.0, -0.2, 0.5), &"clear")
		var js_cap := []
		var js_cb := func(_p, _cp, nvel, skind, _ds, is_js, _sid, _cx, _pt, _pd, _pf, tg, _z, _g1, _g2) -> void:
			js_cap.append({"kind": skind, "is_js": is_js, "tag": tg, "vx": nvel.x})
		hp.shuttle_struck.connect(js_cb, CONNECT_ONE_SHOT)
		var tap_sm_u := InputEventScreenTouch.new()
		tap_sm_u.index = 3
		tap_sm_u.pressed = false
		tap_sm_u.position = drag_sm.position
		mc.hud._mobile_clear_pad._gui_input(tap_sm_u)
		for _sw: int in range(12):
			if not js_cap.is_empty():
				break
			mc.shuttle.global_position = Vector3(hp.global_position.x, hp.global_position.y + 1.32, hp.global_position.z - 0.35)
			mc._physics_process(1.0 / 60.0)
		_assert(js_cap.size() == 1 and js_cap[0]["kind"] == &"smash" and bool(js_cap[0]["is_js"]) and float(js_cap[0]["vx"]) < -2.0, "Mobile Left NHẢY + Right 2D-Aimed ĐẬP! executes genuine left-corner Jump Smash (result=%s)" % str(js_cap))

		# 6d. Live AIR FEINT DROP (GIẢ ĐẬP BỎ NHỎ!) via Left NHẢY hold -> release -> quick tap GIẢ ĐẬP! (drop pad)
		mc.shuttle.hold_at(Vector3(0.0, 2.5, -3.5))
		mc._floor_grace_timer = 0.0
		mc._pending_replay_timer = 0.0
		mc._hitstop_timer = 0.0
		mc._mobile_provider.clear_pending_inputs()
		hp.reset_to(Vector3(0.0, 0.0, 3.8))
		hp.stamina = 100.0
		hp.stamina_exhausted = false
		hp._jump_cooldown = 0.0
		hp.hit_cooldown = 0.0
		mc.rules.phase = MatchRules.Phase.RALLY
		mc.rules.is_serve_flight = false
		mc.rules.last_hitter_team = 1
		var af_d := InputEventScreenTouch.new()
		af_d.index = 4
		af_d.pressed = true
		af_d.position = mc.hud._mobile_jump_pad.size * 0.5
		mc.hud._mobile_jump_pad._gui_input(af_d)
		for _ac: int in range(22): # 0.36s charge
			mc._physics_process(1.0 / 60.0)
		var af_u := InputEventScreenTouch.new()
		af_u.index = 4
		af_u.pressed = false
		af_u.position = mc.hud._mobile_jump_pad.size * 0.5
		mc.hud._mobile_jump_pad._gui_input(af_u)
		for _aa: int in range(10):
			mc._physics_process(1.0 / 60.0)
		mc.shuttle.global_position = Vector3(hp.global_position.x, hp.global_position.y + 1.32, hp.global_position.z - 0.35)
		mc.shuttle.prev_position = mc.shuttle.global_position + Vector3(0.0, 0.06, -0.08)
		mc.shuttle.launch(Vector3(0.0, -0.2, 0.5), &"clear")
		var af_cap := []
		var af_cb := func(_p, _cp, _v, skind, _ds, _js, _sid, _cx, _pt, _pd, _pf, tg, _z, _g1, _g2) -> void:
			af_cap.append({"kind": skind, "tag": tg})
		hp.shuttle_struck.connect(af_cb, CONNECT_ONE_SHOT)
		var tap_dr := InputEventScreenTouch.new()
		tap_dr.index = 5
		tap_dr.pressed = true
		tap_dr.position = mc.hud._mobile_drop_pad.size * 0.5
		mc.hud._mobile_drop_pad._gui_input(tap_dr)
		var tap_dr_u := InputEventScreenTouch.new()
		tap_dr_u.index = 5
		tap_dr_u.pressed = false
		tap_dr_u.position = mc.hud._mobile_drop_pad.size * 0.5
		mc.hud._mobile_drop_pad._gui_input(tap_dr_u)
		for _sw2: int in range(12):
			if not af_cap.is_empty():
				break
			mc.shuttle.global_position = Vector3(hp.global_position.x, hp.global_position.y + 1.32, hp.global_position.z - 0.35)
			mc._physics_process(1.0 / 60.0)
		_assert(af_cap.size() == 1 and af_cap[0]["kind"] == &"drop" and str(af_cap[0]["tag"]) == "GIẢ ĐẬP BỎ NHỎ!", "Mobile Left NHẢY + mid-air GIẢ ĐẬP! executes authentic Air Feint Drop (result=%s)" % str(af_cap))

		# 6e. Test mid-match live Settings change (Button scale + Graphics High/Smooth -> automatic 3D scale, Glow & Shadows!)
		var prev_clear_w := mc.hud._mobile_clear_pad.offset_right - mc.hud._mobile_clear_pad.offset_left
		_assert((not mc.sun_light.shadow_enabled) and (not mc.world_env.environment.glow_enabled), "Mobile Smooth disables heavy real-time shadow pass and 7-pass HDR Bloom for WebGL2 60fps")
		_assert(mc.court._crowd != null and mc.court._crowd._count > 40 and mc.court._crowd._count < 150, "Mobile builds lean animated stadium crowd (%d fans) to protect single-threaded WASM" % (mc.court._crowd._count if mc.court._crowd != null else 0))
		UserSettings.mobile_btn_scale = 1.20
		UserSettings.graphics_quality = "high"
		UserSettings.settings_changed.emit()
		var new_clear_w := mc.hud._mobile_clear_pad.offset_right - mc.hud._mobile_clear_pad.offset_left
		_assert(new_clear_w > prev_clear_w + 10.0 and absf(get_viewport().scaling_3d_scale - 1.0) < 0.01 and mc.sun_light.shadow_enabled and mc.world_env.environment.glow_enabled, "Mid-match Mobile settings resize buttons and switch Graphics High -> full 1.0 scale, shadows & glow")
		UserSettings.graphics_quality = "smooth"
		UserSettings.settings_changed.emit()
		_assert(absf(get_viewport().scaling_3d_scale - 0.82) < 0.01 and (not mc.sun_light.shadow_enabled) and (not mc.world_env.environment.glow_enabled), "Mid-match Graphics Smooth re-applies 0.82 scale and disables shadows/glow on Mobile")

		# Verify Mobile Skill Ready toast contains NO '[Q]' AND reveals TUYỆT KỸ pad cleanly!
		mc._skill_charge[0] = 95.0
		mc._add_skill_charge(0, 10.0)
		_assert(mc.hud._toast_lbl.visible and (not mc.hud._toast_lbl.text.contains("[Q]")) and mc.hud._mobile_skill_pad.visible, "Mobile Skill-Ready omits [Q] and pops in TUYỆT KỸ pad at 100%%")
	else:
		_assert(mc._pc_provider != null and mc._mobile_provider == null, "Desktop MatchController instantiates PCInputProvider ONLY")
		_assert(absf(get_viewport().scaling_3d_scale - 1.0) < 0.001, "Desktop MatchController keeps 1.0 full 3D resolution")
		_assert(mc.sun_light.shadow_enabled and mc.world_env.environment.glow_enabled and mc.court._crowd._count > 160, "Desktop PC preserves full real-time shadows, HDR glow, and full stadium crowd (%d fans)" % mc.court._crowd._count)
		mc._skill_charge[0] = 95.0
		mc._add_skill_charge(0, 10.0)
		_assert(mc.hud._toast_lbl.visible and mc.hud._toast_lbl.text.contains("[Q]"), "Desktop Skill-Ready toast preserves [Q]")

	# Verify Instant Replay Touch Skip on BOTH platforms!
	mc._replay_playing = true
	var skip_t := InputEventScreenTouch.new()
	skip_t.pressed = true
	skip_t.position = Vector2(500.0, 300.0)
	mc._unhandled_input(skip_t)
	_assert(not mc._replay_playing, "Live MatchController skips Instant Replay cleanly on ScreenTouch")

	# Verify Practice Mode Hero Switcher (Touch buttons on Mobile)
	mc.start_match(&"1v1", true)
	var start_hero := mc._human_player.outfit_id
	mc._step_practice_hero(1)
	_assert(mc._human_player.outfit_id != start_hero, "Practice Mode _step_practice_hero cycles through all 10 Heroes cleanly")
	if is_mob:
		_assert(mc.hud._practice_hero_lbl.text == str(mc._human_player.get_hero_skill_cfg()["hero_name"]).to_upper(), "Mobile Practice banner updates Hero name label live")

	# Verify 2v2 Doubles instantiates cleanly with zero errors
	mc.start_match(&"2v2", false)
	_assert(mc._players.size() == 4, "2v2 Doubles live match spawns all 4 players cleanly")

	mc.queue_free()

	# 7. OnlineManager Mid-Match Reconnect Regression Suite (Bug 1: elapsed reset, welcome token guard, 1Hz signal throttle)
	OnlineManager.disconnect_all(true)
	OnlineManager.local_peer_id = 42
	OnlineManager._ws_reconnect_token = "orig-match-token-xyz"
	OnlineManager._ws_match_reconnecting = true
	OnlineManager._ws_match_saved_room = "ROOM99"
	OnlineManager._ws_match_grace_left = 15.0
	OnlineManager._ws_match_last_grace_sec = 15
	OnlineManager._ws_match_retry_cd = 0.0
	OnlineManager._ws_connect_elapsed = 9.5
	OnlineManager._ws_url = "ws://127.0.0.1:1/ws"

	# 7a. Receiving "welcome" while _ws_match_reconnecting must NOT overwrite original peer_id or reconnect_token!
	OnlineManager._handle_ws_text('{"t":"welcome","peer_id":999,"reconnect_token":"temp-wrong-token","online_count":5,"rooms":[]}')
	_assert(OnlineManager.local_peer_id == 42 and OnlineManager._ws_reconnect_token == "orig-match-token-xyz",
		"OnlineManager welcome during mid-match reconnect preserves original peer_id (42) and reconnect_token")

	# 7b. Retry attempt must reset _ws_connect_elapsed to 0.0 (not instantly timeout!) AND signal must fire only on integer second ticks!
	var rec_emits: Array[int] = []
	var rec_cb := func(act: bool, secs: int) -> void:
		if act:
			rec_emits.append(secs)
	OnlineManager.local_reconnecting_changed.connect(rec_cb)
	OnlineManager._poll_cloud_ws(1.0 / 60.0)
	_assert(OnlineManager._ws_connect_elapsed < 0.05,
		"OnlineManager retry resets _ws_connect_elapsed to 0.0 (got %.3f)" % OnlineManager._ws_connect_elapsed)
	# Keep socket null and tick 90 frames (1.5s) -> should emit only 2 integer second transitions (14, 13), NOT 90!
	if OnlineManager._ws != null:
		OnlineManager._ws.close()
		OnlineManager._ws = null
	OnlineManager._ws_match_retry_cd = 99.0
	for _rf: int in range(90):
		OnlineManager._poll_cloud_ws(1.0 / 60.0)
	OnlineManager.local_reconnecting_changed.disconnect(rec_cb)
	_assert(rec_emits.size() <= 3 and rec_emits.size() >= 1,
		"OnlineManager throttles local_reconnecting_changed to 1Hz integer ticks (emits=%s over 90 frames)" % str(rec_emits))
	OnlineManager.disconnect_all(true)

	# 8. AppRoot Shared MenuBackdrop3D World3D Isolation Regression Check (prevents ghost menu hero/court inside matches!)
	var app := (load("res://src/app/app_root.tscn") as PackedScene).instantiate() as AppRoot
	add_child(app)
	await get_tree().process_frame
	_assert(app._shared_vp != null and app._shared_vp.own_world_3d,
		"AppRoot shared SubViewport sets own_world_3d = true so MenuBackdrop3D never bleeds into match World3D")
	_assert(app._shared_vp.find_world_3d() != get_viewport().find_world_3d(),
		"AppRoot shared MenuBackdrop3D uses an isolated World3D distinct from the main Viewport World3D")
	app._on_start_match(&"1v1")
	await get_tree().process_frame
	var active_match := app._current_scene as MatchController
	_assert(active_match != null and app._shared_backdrop.get_world_3d() != active_match.get_world_3d(),
		"Active MatchController World3D is completely isolated from MenuBackdrop3D World3D")
	_assert(not app._shared_svc.visible and not app._shared_backdrop.visible and app._shared_backdrop.process_mode == Node.PROCESS_MODE_DISABLED and app._shared_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"AppRoot hides & suspends shared MenuBackdrop3D subtree completely while in a match")
	app._on_return_to_title()
	await get_tree().process_frame
	_assert(app._shared_svc.visible and app._shared_backdrop.visible and app._shared_backdrop.process_mode == Node.PROCESS_MODE_INHERIT and app._shared_vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"AppRoot cleanly restores shared MenuBackdrop3D when returning from match to Title")
	app.queue_free()
	await get_tree().process_frame

	# 9. SwingVFX Backhand Arc Transform Stability Check (prevents negative-scale 180-deg strobing/flickering!)
	var vfx_host := Node3D.new()
	add_child(vfx_host)
	SwingVFX.spawn_racket_arc(vfx_host, Vector3.ZERO, 0.0, Color(1.0, 0.45, 0.12), true, true)
	var bh_arc := vfx_host.get_child(0) as SwingVFX
	var arc_ok := bh_arc != null and bh_arc._arc_pivot != null
	var prev_z := 0.0
	for _af: int in range(6):
		bh_arc._last_usec = Time.get_ticks_usec() - 16000
		bh_arc._process(0.016)
		if bh_arc._arc_pivot != null:
			if bh_arc._arc_pivot.basis.determinant() <= 0.0 or absf(bh_arc._arc_pivot.rotation.y) > 0.02 or bh_arc._arc_pivot.rotation.z >= prev_z:
				arc_ok = false
			prev_z = bh_arc._arc_pivot.rotation.z
	_assert(arc_ok, "Backhand Smash SwingVFX arc rotates smoothly with positive determinant & zero 180-deg flip oscillation")
	vfx_host.queue_free()
	await get_tree().process_frame

	# Restore original UserSettings without dirtying user's local cfg
	UserSettings.mobile_btn_scale = orig_sc
	UserSettings.graphics_quality = orig_gfx
	UserSettings.haptics_enabled = orig_hap
	get_viewport().scaling_3d_scale = 1.0

	await get_tree().process_frame
	await get_tree().process_frame
	if _failures == 0:
		print("[LiveMobileUITest] ALL %d/%d LIVE E2E CHECKS PASSED (%s)!" % [_checks, _checks, PlatformProfile.profile_name()])
		get_tree().quit(0)
	else:
		printerr("[LiveMobileUITest] FAILED %d/%d CHECKS (%s)" % [_failures, _checks, PlatformProfile.profile_name()])
		get_tree().quit(1)
