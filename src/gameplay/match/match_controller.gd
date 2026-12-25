class_name MatchController
extends Node3D

const PLAYER_SCENE: PackedScene = preload("res://src/gameplay/player/player_unit.tscn")
const DOUBLES_SEPARATION_DIST: float = 0.96

const DRILL_NAMES: Array[String] = [
	"TỰ DO (Phát cầu đều)",
	"ĐẬP CẦU (Cầu bổng Jump Smash)",
	"BỎ NHỎ LƯỚI (Luyện Net Kill)",
	"PHÒNG THỦ (Cầu tạt tốc độ)",
]

@export var initial_mode_id: StringName = &"1v1"
@export var practice_mode: bool = false
@export var online_match: bool = false
@export var online_config: Dictionary = {}
@export var tournament_config: Dictionary = {}

@onready var court: CourtArena = $CourtArena
@onready var camera_rig: MatchCameraRig = $MatchCameraRig
@onready var shuttle: Shuttlecock = $Shuttlecock
@onready var players_root: Node3D = $Players
@onready var hud: MatchHUD = $MatchHUD
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight

enum CinStage { NONE, CUTIN, WINDUP, IMPACT, CHASE }

var physics_tuning: BadmintonPhysics
var mode: MatchModeData
var rules: MatchRules
var session: MatchSession
var court_cfg: Dictionary = {}
var racket_cfg: Dictionary = {}

var _players: Array[PlayerUnit] = []
var _players_by_id: Dictionary = {}
var _team_players: Array = [[], []]
var _home_positions: Dictionary = {}
var _providers: Dictionary = {}
var _player_to_peer: Dictionary = {}
var _human_player: PlayerUnit
var _pc_provider: PCInputProvider
var _mobile_provider: MobileInputProvider

# Online Sync State
var _local_team: int = 0
var _is_online_host: bool = false
var _is_online_client: bool = false
var _is_dedicated_host: bool = false
var _is_spectator: bool = false
var _online_n0: String = "ĐỘI XANH"
var _online_n1: String = "ĐỘI ĐỎ"
var _net_snap_accum: float = 0.0
var _remote_player_targets: Dictionary = {} # player_id -> {pos, vel_xz, grounded, dash_cd, ack_tick}
var _client_idle_time: float = 0.0
var _floor_grace_timer: float = 0.0
var _floor_grace_pos: Vector3 = Vector3.ZERO
var _floor_grace_hit_net: bool = false
var _serve_reset_pos_grace: float = 0.0
var _online_peer_grace_active: bool = false
var _online_peer_grace_timer: float = 0.0
var _online_peer_grace_name: String = ""
var _online_local_reconnecting: bool = false

# Practice Training Drill Mode (0=Free, 1=Smash Feed, 2=Drop Feed, 3=Defense Drive)
var _practice_drill: int = 0

# True Wall-Clock Unscaled Real-Time Driver (60-144 FPS silky slow-motion & camera!)
var _last_frame_usec: int = 0
var _hitstop_timer: float = 0.0
var _slowmo_real_timer: float = 0.0
var _slowmo_target_scale: float = 1.0
var _match_recorded: bool = false
var _practice_feed_timer: float = 0.0

# Match stats & Rally streak tracking
var _rally_hits: int = 0
var _max_rally_hits: int = 0
var _perfect_hits: int = 0
var _smashes_count: int = 0
var _skills_used: int = 0
var _clutch_counters: int = 0
var _peak_speed_kmh: int = 0
var _last_shot_kmh: int = 0
var _last_point_was_skill: bool = false
var _prev_serving_team: int = 0
var _last_drama_announced: String = ""

# Tactical Zone Focus Bullet-Time (Offline / Practice / Tournament)
var _focus_active: bool = false

# 60Hz O(1) Ring-Buffer Instant Slow-Mo Kill-Cam Replay (Clean 2-Beat Broadcast Cut, ZERO celebration overlap!)
const REPLAY_MAX_FRAMES: int = 150
var _replay_ring: Array[Dictionary] = []
var _replay_write: int = 0
var _replay_count: int = 0
var _replay_buf: Array[Dictionary] = []
var _replay_playing: bool = false
var _replay_cursor: float = 0.0
var _replay_last_idx: int = -1
var _replay_speed_kmh: int = 0
var _pending_replay_timer: float = 0.0
var _pending_replay_team: int = 0
var _pending_replay_kmh: int = 0
var _pending_replay_hit_fx: Dictionary = {}
var _points_since_replay: int = 3
var _active_hazards: Array[SkillDomainVFX] = []
var _last_hud_stam: int = -1
var _last_hud_exh: bool = false
var _last_hud_dash_ready: bool = true
var _court_tap_touch_id: int = -1

# Hero Ultimate Skill & 4-Beat Cinematic Director State (Competitive Esports Economy: start at 0%!)
var _skill_charge: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var _cin_stage: CinStage = CinStage.NONE
var _cin_timer: float = 0.0
var _cin_duration: float = 1.15
var _cin_mid_burst_done: bool = false
var _cin_is_clash: bool = false
var _cin_actor: PlayerUnit = null
var _cin_skill_cfg: Dictionary = {}


func _ready() -> void:
	physics_tuning = CatalogDB.physics
	session = LocalMatchSession.new()

	racket_cfg = CatalogDB.get_racket(ProfileStore.get_equipped_racket_id())
	shuttle.configure(physics_tuning, racket_cfg)
	shuttle.grounded.connect(_on_shuttle_grounded)
	shuttle.net_clipped.connect(_on_shuttle_net_clipped)
	shuttle.passed_under_net.connect(_on_shuttle_under_net)
	shuttle.phantom_braked.connect(_on_shuttle_phantom_braked)
	shuttle.plasma_flipped.connect(_on_shuttle_plasma_flipped)
	shuttle.portal_warped.connect(_on_shuttle_portal_warped)

	hud.reset_pressed.connect(_on_reset_pressed)
	hud.rematch_pressed.connect(_on_rematch_pressed)
	hud.menu_pressed.connect(_on_menu_pressed)
	hud.clear_shot.connect(func(ax: float, man: bool, ay: float = 0.0) -> void:
		if _mobile_provider != null:
			_mobile_provider.trigger_clear(ax, man, ay)
	)
	hud.drop_shot.connect(func(ax: float, man: bool, ay: float = 0.0) -> void:
		if _mobile_provider != null:
			_mobile_provider.trigger_drop(ax, man, ay)
	)
	hud.smash_shot.connect(func(ax: float, man: bool, ay: float = 0.0) -> void:
		if _mobile_provider != null:
			_mobile_provider.trigger_smash(ax, man, ay)
	)
	hud.skill_shot.connect(func(ax: float, man: bool, ay: float = 0.0) -> void:
		if _mobile_provider != null:
			_mobile_provider.trigger_skill(ax, man, ay)
	)
	hud.mobile_aim_preview.connect(func(sbit: int, v2: Vector2, act: bool) -> void:
		if _mobile_provider != null:
			_mobile_provider.set_pad_aim_preview(sbit, v2, act)
	)
	hud.dash_pressed.connect(func() -> void:
		if _mobile_provider != null:
			_mobile_provider.trigger_dash()
	)
	hud.jump_down.connect(func() -> void:
		if _mobile_provider != null:
			_mobile_provider.set_jump_pressed(true)
	)
	hud.jump_up.connect(func() -> void:
		if _mobile_provider != null:
			_mobile_provider.set_jump_pressed(false)
	)
	hud.emote_requested.connect(_send_quick_emote_by_index)
	hud.drill_cycle_requested.connect(_cycle_practice_drill)
	hud.practice_hero_step_requested.connect(_step_practice_hero)
	hud.camera_cycle_requested.connect(_cycle_camera_preset)
	hud.spectator_flip_requested.connect(_toggle_spectator_side)
	hud.spectator_leave_requested.connect(_leave_spectate_to_lobby)
	if not AudioManager.commentator_line_started.is_connected(_on_commentator_line_started):
		AudioManager.commentator_line_started.connect(_on_commentator_line_started)
	if not UserSettings.settings_changed.is_connected(_on_user_settings_changed):
		UserSettings.settings_changed.connect(_on_user_settings_changed)
	if not ProfileStore.match_report_applied.is_connected(_on_match_report_applied):
		ProfileStore.match_report_applied.connect(_on_match_report_applied)

	_connect_online_signals()
	start_match(initial_mode_id, practice_mode)
	_apply_graphics_quality()
	_prewarm_vfx_shaders()


func _connect_online_signals() -> void:
	if OnlineManager == null:
		return
	OnlineManager.net_world_snapshot.connect(_on_net_world_snapshot)
	OnlineManager.net_event_struck.connect(_on_net_event_struck)
	OnlineManager.net_event_skill_triggered.connect(_on_net_event_skill_triggered)
	OnlineManager.net_event_player_fx.connect(_on_net_event_player_fx)
	OnlineManager.net_event_net_clipped.connect(_on_net_event_net_clipped)
	OnlineManager.net_event_point_scored.connect(_on_net_event_point_scored)
	OnlineManager.net_event_serve_reset.connect(_on_net_event_serve_reset)
	OnlineManager.net_event_quick_emote.connect(_on_net_event_quick_emote)
	OnlineManager.net_event_chill_applied.connect(_on_net_event_chill_applied)
	OnlineManager.net_event_portal_warped.connect(_on_net_event_portal_warped)
	OnlineManager.net_event_status_applied.connect(_on_net_event_status_applied)
	OnlineManager.ping_updated.connect(_on_online_ping_updated)
	OnlineManager.peer_disconnected_notice.connect(_on_online_peer_left)
	OnlineManager.peer_reconnecting_notice.connect(_on_online_peer_reconnecting)
	OnlineManager.peer_reconnected_notice.connect(_on_online_peer_reconnected)
	OnlineManager.local_reconnecting_changed.connect(_on_online_local_reconnecting)
	OnlineManager.return_to_lobby_received.connect(_on_online_return_lobby)
	OnlineManager.spectator_count_updated.connect(_on_online_spectator_count)
	OnlineManager.spectate_ended.connect(_on_online_spectate_ended)


func _disconnect_online_signals() -> void:
	if OnlineManager == null:
		return
	if OnlineManager.net_world_snapshot.is_connected(_on_net_world_snapshot):
		OnlineManager.net_world_snapshot.disconnect(_on_net_world_snapshot)
	if OnlineManager.net_event_struck.is_connected(_on_net_event_struck):
		OnlineManager.net_event_struck.disconnect(_on_net_event_struck)
	if OnlineManager.net_event_skill_triggered.is_connected(_on_net_event_skill_triggered):
		OnlineManager.net_event_skill_triggered.disconnect(_on_net_event_skill_triggered)
	if OnlineManager.net_event_player_fx.is_connected(_on_net_event_player_fx):
		OnlineManager.net_event_player_fx.disconnect(_on_net_event_player_fx)
	if OnlineManager.net_event_net_clipped.is_connected(_on_net_event_net_clipped):
		OnlineManager.net_event_net_clipped.disconnect(_on_net_event_net_clipped)
	if OnlineManager.net_event_point_scored.is_connected(_on_net_event_point_scored):
		OnlineManager.net_event_point_scored.disconnect(_on_net_event_point_scored)
	if OnlineManager.net_event_serve_reset.is_connected(_on_net_event_serve_reset):
		OnlineManager.net_event_serve_reset.disconnect(_on_net_event_serve_reset)
	if OnlineManager.net_event_quick_emote.is_connected(_on_net_event_quick_emote):
		OnlineManager.net_event_quick_emote.disconnect(_on_net_event_quick_emote)
	if OnlineManager.net_event_chill_applied.is_connected(_on_net_event_chill_applied):
		OnlineManager.net_event_chill_applied.disconnect(_on_net_event_chill_applied)
	if OnlineManager.net_event_portal_warped.is_connected(_on_net_event_portal_warped):
		OnlineManager.net_event_portal_warped.disconnect(_on_net_event_portal_warped)
	if OnlineManager.net_event_status_applied.is_connected(_on_net_event_status_applied):
		OnlineManager.net_event_status_applied.disconnect(_on_net_event_status_applied)
	if OnlineManager.ping_updated.is_connected(_on_online_ping_updated):
		OnlineManager.ping_updated.disconnect(_on_online_ping_updated)
	if OnlineManager.peer_disconnected_notice.is_connected(_on_online_peer_left):
		OnlineManager.peer_disconnected_notice.disconnect(_on_online_peer_left)
	if OnlineManager.peer_reconnecting_notice.is_connected(_on_online_peer_reconnecting):
		OnlineManager.peer_reconnecting_notice.disconnect(_on_online_peer_reconnecting)
	if OnlineManager.peer_reconnected_notice.is_connected(_on_online_peer_reconnected):
		OnlineManager.peer_reconnected_notice.disconnect(_on_online_peer_reconnected)
	if OnlineManager.local_reconnecting_changed.is_connected(_on_online_local_reconnecting):
		OnlineManager.local_reconnecting_changed.disconnect(_on_online_local_reconnecting)
	if OnlineManager.return_to_lobby_received.is_connected(_on_online_return_lobby):
		OnlineManager.return_to_lobby_received.disconnect(_on_online_return_lobby)
	if OnlineManager.spectator_count_updated.is_connected(_on_online_spectator_count):
		OnlineManager.spectator_count_updated.disconnect(_on_online_spectator_count)
	if OnlineManager.spectate_ended.is_connected(_on_online_spectate_ended):
		OnlineManager.spectate_ended.disconnect(_on_online_spectate_ended)


func _exit_tree() -> void:
	_disconnect_online_signals()
	if AudioManager.commentator_line_started.is_connected(_on_commentator_line_started):
		AudioManager.commentator_line_started.disconnect(_on_commentator_line_started)
	if UserSettings.settings_changed.is_connected(_on_user_settings_changed):
		UserSettings.settings_changed.disconnect(_on_user_settings_changed)
	if ProfileStore.match_report_applied.is_connected(_on_match_report_applied):
		ProfileStore.match_report_applied.disconnect(_on_match_report_applied)
	Engine.time_scale = 1.0
	AudioManager.stop_voices()
	AudioManager.set_cinematic_duck(false)
	AudioManager.set_crowd_ambience(false)
	if PlatformProfile.is_web():
		JavaScriptBridge.eval("if(window.__bpSetMatchActive) window.__bpSetMatchActive(false);")


func _on_rematch_pressed() -> void:
	GameBus.ui_clicked.emit()
	if not tournament_config.is_empty():
		_abort_cinematic()
		Engine.time_scale = 1.0
		AudioManager.set_cinematic_duck(false)
		AudioManager.set_crowd_ambience(false)
		GameBus.request_open_tournament.emit()
		return
	if online_match:
		_abort_cinematic()
		_stop_instant_replay()
		Engine.time_scale = 1.0
		AudioManager.set_cinematic_duck(false)
		AudioManager.set_crowd_ambience(false)
		if _is_spectator:
			_leave_spectate_to_lobby()
			return
		OnlineManager.host_return_to_lobby()
		return
	start_match(initial_mode_id, practice_mode)


func _on_online_return_lobby() -> void:
	_abort_cinematic()
	_stop_instant_replay()
	Engine.time_scale = 1.0
	AudioManager.set_cinematic_duck(false)
	AudioManager.set_crowd_ambience(false)
	GameBus.request_open_online_lobby.emit()


func _leave_spectate_to_lobby() -> void:
	_abort_cinematic()
	_stop_instant_replay()
	Engine.time_scale = 1.0
	AudioManager.set_cinematic_duck(false)
	AudioManager.set_crowd_ambience(false)
	GameBus.ui_clicked.emit()
	if OnlineManager != null and OnlineManager.transport == OnlineManager.Transport.CLOUD_WS:
		OnlineManager.cloud_leave_room()
		GameBus.request_open_online_lobby.emit()
	else:
		GameBus.request_return_to_title.emit()


func _toggle_spectator_side() -> void:
	if not _is_spectator:
		return
	GameBus.ui_clicked.emit()
	_local_team = 1 - _local_team
	if camera_rig != null:
		camera_rig.set_viewer_team(_local_team)
	for p: PlayerUnit in _players:
		p.configure_match_visuals(mode != null and mode.is_doubles(), false, p.team == _local_team)
	if hud != null:
		hud.set_online_banner(true, _online_n0, _online_n1, _local_team, OnlineManager.current_ping_ms if OnlineManager != null else -1)
		if rules != null:
			hud.update_scoreboard(rules, _local_team)
		hud.flash_toast("📷 GÓC NHÌN: %s" % (_online_n0 if _local_team == 0 else _online_n1), 1.1, UIPalette.ACCENT_CYAN)


func _on_menu_pressed() -> void:
	_abort_cinematic()
	Engine.time_scale = 1.0
	AudioManager.set_cinematic_duck(false)
	AudioManager.set_crowd_ambience(false)
	GameBus.ui_clicked.emit()
	if _is_spectator:
		_leave_spectate_to_lobby()
	elif online_match:
		OnlineManager.disconnect_all()
		GameBus.request_return_to_title.emit()
	elif not tournament_config.is_empty():
		GameBus.request_open_tournament.emit()
	else:
		GameBus.request_return_to_title.emit()


func start_match(mode_id: StringName, is_practice: bool = false) -> void:
	_abort_cinematic()
	_stop_instant_replay()
	_set_focus_mode(false)
	Engine.time_scale = 1.0
	_slowmo_real_timer = 0.0
	_hitstop_timer = 0.0
	_rally_hits = 0
	_max_rally_hits = 0
	_perfect_hits = 0
	_smashes_count = 0
	_skills_used = 0
	_clutch_counters = 0
	_peak_speed_kmh = 0
	_last_shot_kmh = 0
	_last_point_was_skill = false
	_prev_serving_team = 0
	_last_drama_announced = ""
	_clear_replay_ring()
	_last_hud_stam = -1
	AudioManager.stop_voices()
	_net_snap_accum = 0.0
	_remote_player_targets.clear()
	_client_idle_time = 0.0
	_floor_grace_timer = 0.0
	_serve_reset_pos_grace = 0.0
	_online_peer_grace_active = false
	_online_peer_grace_timer = 0.0
	_online_peer_grace_name = ""
	_online_local_reconnecting = false
	shuttle.is_floor_grace = false
	shuttle.shot_seq = 0
	practice_mode = is_practice
	shuttle.deceptive_mode_practice = practice_mode

	# Determine Online / Tournament / Offline mode config
	_is_spectator = online_match and ((OnlineManager != null and OnlineManager.is_spectator) or bool(online_config.get("is_spectator", false)))
	_is_online_host = online_match and OnlineManager != null and OnlineManager.is_host() and not _is_spectator
	_is_online_client = online_match and ((OnlineManager != null and OnlineManager.is_client()) or _is_spectator)
	_is_dedicated_host = _is_online_host and bool(online_config.get("dedicated", false))
	_local_team = 0 if _is_spectator else (OnlineManager.local_team if (online_match and OnlineManager != null and not _is_dedicated_host) else 0)
	shuttle.online_client_mode = _is_online_client
	if PlatformProfile.is_web():
		JavaScriptBridge.eval("if(window.__bpSetMatchActive) window.__bpSetMatchActive(true);")

	var eff_mode_id := &"1v1" if practice_mode else mode_id
	var eff_points := UserSettings.match_points
	var eff_court_id := ProfileStore.get_equipped_court_id()

	if online_match and not online_config.is_empty():
		eff_mode_id = StringName(str(online_config.get("mode_id", "1v1")))
		eff_points = int(online_config.get("match_points", 11))
		eff_court_id = str(online_config.get("court_id", "indoor_maple"))
	elif not tournament_config.is_empty():
		eff_mode_id = &"1v1"
		eff_points = int(tournament_config.get("match_points", 9))
		eff_court_id = str(tournament_config.get("court_id", "indoor_maple"))

	mode = CatalogDB.build_mode_data(eff_mode_id, eff_points)
	court_cfg = CatalogDB.get_court(eff_court_id)
	racket_cfg = CatalogDB.get_racket(ProfileStore.get_equipped_racket_id())
	shuttle.apply_trail_color(racket_cfg)

	rules = MatchRules.new(mode, physics_tuning)
	session.reset()
	ProfileStore.reset_match_telemetry()
	_match_recorded = false
	_practice_feed_timer = 0.50
	_pending_replay_timer = 0.0
	_pending_replay_hit_fx = {}
	_points_since_replay = 3
	_court_tap_touch_id = -1
	_clear_arena_hazards()
	# Competitive balance: start from 0% and earn Ultimates through real rallies (Practice Dojo starts at 100%!)
	_skill_charge[0] = 100.0 if practice_mode else 0.0
	_skill_charge[1] = 0.0

	_apply_lighting()
	court.rebuild(mode, court_cfg, physics_tuning, _local_team)
	_apply_graphics_quality()
	camera_rig.set_doubles_mode(mode.is_doubles())
	camera_rig.set_camera_preset(UserSettings.camera_preset, true)
	camera_rig.set_viewer_team(_local_team)
	_spawn_teams()

	# Prewarm active heroes' lazy skill SFX onto Godot's background I/O thread (0ms hitch on first Ultimate!)
	var active_skill_ids: Array[StringName] = []
	for p_u: PlayerUnit in _players:
		var sid_u: StringName = p_u.get_hero_skill_cfg().get("skill_id", &"")
		if sid_u != &"" and not active_skill_ids.has(sid_u):
			active_skill_ids.append(sid_u)
	AudioManager.prewarm_hero_skills(active_skill_ids)

	if not _is_dedicated_host:
		AudioManager.set_crowd_ambience(true)
		AudioManager.set_cinematic_duck(false)

	hud.close_all_modals()
	hud.set_online_match_mode(online_match)
	hud.refresh_perf_hud_visibility()
	hud.update_rally_streak(0)
	if _human_player != null:
		hud.configure_hero_skill(_human_player.get_hero_skill_cfg())
	_sync_skill_gauges()

	# Configure online or tournament HUD banners
	if online_match:
		var t0_info := OnlineManager.find_peer_for_slot(0, 0)
		var t0_b := OnlineManager.find_peer_for_slot(0, 1)
		var t1_info := OnlineManager.find_peer_for_slot(1, 0)
		var n0 := str(t0_info.get("name", "ĐỘI XANH"))
		var n1 := str(t1_info.get("name", "ĐỘI ĐỎ"))
		if mode != null and mode.mode_id == &"2v2_coop":
			if not t0_b.is_empty():
				n0 = "%s & %s" % [n0, str(t0_b.get("name", "ĐỒNG ĐỘI"))]
			var ad := str(online_config.get("ai_diff", "normal"))
			var ad_lbl := "MÁY DỄ" if ad == "easy" else ("MÁY CAO THỦ" if ad == "pro" else "MÁY TRUNG BÌNH")
			n1 = "2 %s" % ad_lbl
		_online_n0 = n0
		_online_n1 = n1
		hud.set_online_banner(true, n0, n1, _local_team, OnlineManager.current_ping_ms)
		hud.set_spectator_mode(_is_spectator, OnlineManager.spectator_count if OnlineManager != null else 0)
		if not _is_spectator:
			ProfileStore.unlock_achievement("online_warrior")
	elif not tournament_config.is_empty():
		var r_name := str(tournament_config.get("round_name", "CÚP QUỐC TẾ"))
		var opp_name := str(tournament_config.get("opponent_name", "RIVAL"))
		var my_name := str(ProfileStore.data.get("display_name", "BẠN"))
		hud.set_online_banner(true, my_name, "%s (%s)" % [opp_name, r_name], 0, -1)
		hud.set_spectator_mode(false, 0)
	else:
		hud.set_online_banner(false)
		hud.set_spectator_mode(false, 0)

	if practice_mode:
		_setup_practice()
		hud.set_practice_mode(true)
		hud.update_practice_drill(DRILL_NAMES[_practice_drill])
		if _human_player != null:
			hud.update_practice_hero_name(str(_human_player.get_hero_skill_cfg().get("hero_name", "HERO")))
		hud.set_drama_badge("")
		court.update_jumbotron(0, 0, "PHÒNG TẬP DOJO · 10 HERO", "PRACTICE MODE", UIPalette.ACCENT_MINT)
	else:
		_setup_serve_positions()
		hud.set_practice_mode(false)
		hud.update_scoreboard(rules, _local_team)
		_refresh_drama_and_jumbotron("TRẬN ĐẤU BẮT ĐẦU!", UIPalette.ACCENT_CYAN)
		if _is_spectator:
			hud.flash_toast("👁 ĐANG XEM TRỰC TIẾP · %s vs %s" % [_online_n0, _online_n1], 2.2, UIPalette.ACCENT_GOLD)
		else:
			_trigger_vs_intro()
			if not _is_dedicated_host:
				_call_umpire(&"ump_love_all", "LOVE ALL — PLAY!", &"play", 0)
				var is_final := int(tournament_config.get("round_idx", -1)) == 2
				if is_final:
					_say_blv(&"final", 2)
				else:
					_say_blv(&"start", 2)
	GameBus.serve_ready.emit()


func _on_user_settings_changed() -> void:
	_apply_graphics_quality()
	if camera_rig != null:
		camera_rig.set_camera_preset(UserSettings.camera_preset, false)
	if hud != null:
		hud.refresh_pc_controls_hint()
		hud.refresh_mobile_controls_config()
		hud.refresh_perf_hud_visibility()
	if _pc_provider != null:
		_pc_provider.dash_mode = UserSettings.dash_mode
		_pc_provider.dash_keycode = UserSettings.dash_keycode
		_pc_provider.clear_pending_inputs()


func _cycle_camera_preset() -> void:
	if _replay_playing:
		return
	var preset := UserSettings.cycle_camera_preset()
	if camera_rig != null:
		camera_rig.set_camera_preset(preset, false)
	AudioManager.play(&"ui_click", -5.0, 1.12)
	if hud != null:
		hud.flash_toast("📷 GÓC NHÌN: %s" % UserSettings.get_camera_preset_label(preset), 1.15, UIPalette.ACCENT_CYAN)


func _apply_graphics_quality() -> void:
	var smooth := UserSettings.is_smooth_graphics()
	var mob_smooth := PlatformProfile.is_mobile() and smooth
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = Viewport.MSAA_DISABLED if smooth else Viewport.MSAA_2X
		# Mobile-only 3D render scale tied cleanly to Smooth/High graphics toggle (Desktop stays 100% crisp 1.0!)
		vp.scaling_3d_scale = UserSettings.get_mobile_3d_scale()
	if sun_light != null:
		# On Mobile Smooth, skip the heavy real-time shadow map pass (every player already renders a crisp ground shadow disc!)
		sun_light.shadow_enabled = not mob_smooth
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if smooth else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun_light.directional_shadow_max_distance = 22.0 if smooth else 26.0
	if world_env != null and world_env.environment != null:
		# On Mobile Smooth, skip 16-bit HDR + 7-pass full-screen Bloom mipchain (huge WebGL2 GPU win!)
		world_env.environment.glow_enabled = not mob_smooth
		world_env.environment.glow_bloom = 0.08 if smooth else 0.14
		world_env.environment.fog_aerial_perspective = 0.0 if mob_smooth else 0.25
	if court != null:
		court.set_smooth_quality(smooth)


func _prewarm_vfx_shaders() -> void:
	# Warm GPU pipelines inside the camera frustum at micro 0.001 scale (not frustum-culled!) so first Smash/Ultimate has ZERO WebGL2 hitch!
	if DisplayServer.get_name() == "headless":
		return
	var prewarm_root := Node3D.new()
	prewarm_root.name = "VFXShaderPrewarm"
	prewarm_root.position = Vector3(0.0, 1.35, 0.0)
	prewarm_root.scale = Vector3.ONE * 0.001
	add_child(prewarm_root)

	ImpactVFX.spawn(prewarm_root, Vector3.ZERO, Color(1.0, 0.85, 0.3), true)
	SwingVFX.spawn_contact(prewarm_root, Vector3.ZERO, Vector3.FORWARD, Color(1.0, 0.6, 0.1), true, false)
	SwingVFX.spawn_racket_arc(prewarm_root, Vector3.ZERO, 0.0, Color(1.0, 0.6, 0.1), true, false)
	SwingVFX.spawn_skill_explosion(prewarm_root, Vector3.ZERO, Vector3.FORWARD, Color(1.0, 0.4, 0.1), Color(1.0, 0.9, 0.3))
	SwingVFX.spawn_floor_slam(prewarm_root, Vector3.ZERO, Color(1.0, 0.5, 0.15))
	SwingVFX.spawn_court_scorch(prewarm_root, Vector3.ZERO, Color(1.0, 0.5, 0.15))
	SkillDomainVFX.spawn_lava_crater(prewarm_root, Vector3.ZERO, 0, 0.08)
	SkillDomainVFX.spawn_glacier_domain(prewarm_root, 1, 0, 0.08)
	SkillDomainVFX.spawn_sakura_domain(prewarm_root, 1, 0, 0.08)
	SkillDomainVFX.spawn_tornado_vortex(prewarm_root, Vector3.ZERO, 0, 0.08)
	SkillDomainVFX.spawn_toxic_pool(prewarm_root, Vector3.ZERO, 0, 0.08)
	SkillDomainVFX.spawn_cosmic_portal(prewarm_root, Vector3.ZERO, false, 0.08)
	SkillDomainVFX.spawn_thunder_blink(prewarm_root, Vector3.ZERO, Vector3.FORWARD * 0.2)
	SkillDomainVFX.spawn_shadow_clone(prewarm_root, Vector3.ZERO, Color(0.6, 0.3, 1.0), 0.08)
	SkillDomainVFX.spawn_decoy_shuttle(prewarm_root, Vector3.ZERO, Vector3.FORWARD * 0.2, 0.08)
	SkillDomainVFX.spawn_energy_siphon(prewarm_root, Vector3.ZERO, Vector3.FORWARD * 0.2)
	SkillDomainVFX.attach_overdrive_aura(prewarm_root, 0.08)
	SkillDomainVFX.attach_phoenix_wings(prewarm_root, 0.08)
	if hud != null:
		hud.pulse_speedlines(0.008, Color(1.0, 1.0, 1.0), 0.04)
	get_tree().create_timer(0.14).timeout.connect(func() -> void:
		if is_instance_valid(prewarm_root):
			prewarm_root.queue_free()
	)


func _apply_lighting() -> void:
	var cid := str(court_cfg.get("id", "indoor_maple"))
	if world_env != null and world_env.environment != null:
		var env := world_env.environment
		var sky_mat := env.sky.sky_material as ProceduralSkyMaterial if env.sky != null else null
		if sky_mat != null:
			if cid == "tokyo_night":
				sky_mat.sky_top_color = Color(0.03, 0.04, 0.10)
				sky_mat.sky_horizon_color = Color(0.07, 0.09, 0.18)
				env.fog_light_color = Color(0.06, 0.08, 0.16)
				env.fog_density = 0.0040
			elif cid == "sunset_beach":
				sky_mat.sky_top_color = Color(0.24, 0.52, 0.92)
				sky_mat.sky_horizon_color = Color(1.00, 0.72, 0.44)
				env.fog_light_color = Color(0.98, 0.80, 0.62)
				env.fog_density = 0.0030
			elif cid == "kyoto_sakura":
				sky_mat.sky_top_color = Color(0.32, 0.58, 0.90)
				sky_mat.sky_horizon_color = Color(1.00, 0.86, 0.80)
				env.fog_light_color = Color(0.98, 0.86, 0.84)
				env.fog_density = 0.0024
			elif cid == "cyber_dome":
				sky_mat.sky_top_color = Color(0.10, 0.14, 0.34)
				sky_mat.sky_horizon_color = Color(0.34, 0.38, 0.62)
				env.fog_light_color = Color(0.18, 0.22, 0.42)
				env.fog_density = 0.0028
			elif cid == "christmas_concert":
				sky_mat.sky_top_color = Color(0.02, 0.04, 0.10)
				sky_mat.sky_horizon_color = Color(0.06, 0.10, 0.20)
				env.fog_light_color = Color(0.05, 0.08, 0.16)
				env.fog_density = 0.0038
			else:
				# Clean dark indoor stadium ceiling so darkened stands spotlight the bright center court!
				sky_mat.sky_top_color = Color(0.05, 0.07, 0.11)
				sky_mat.sky_horizon_color = Color(0.09, 0.12, 0.17)
				env.fog_light_color = Color(0.08, 0.11, 0.16)
				env.fog_density = 0.0032
		env.ambient_light_energy = float(court_cfg.get("ambient_energy", 0.44))
		env.glow_enabled = not (PlatformProfile.is_mobile() and UserSettings.is_smooth_graphics())
		env.glow_hdr_threshold = 1.08
		env.glow_intensity = 0.56 if (cid == "tokyo_night" or cid == "cyber_dome" or cid == "christmas_concert") else 0.38
		env.glow_bloom = 0.12 if (cid == "cyber_dome" or cid == "christmas_concert") else 0.08
	if sun_light != null:
		sun_light.light_energy = float(court_cfg.get("sun_energy", 0.88))
		if cid == "sunset_beach":
			sun_light.light_color = Color(1.0, 0.90, 0.74)
		elif cid == "tokyo_night":
			sun_light.light_color = Color(0.84, 0.92, 1.0)
		elif cid == "kyoto_sakura":
			sun_light.light_color = Color(1.0, 0.95, 0.86)
		elif cid == "christmas_concert":
			sun_light.light_color = Color(1.0, 0.94, 0.84)
		elif cid == "cyber_dome":
			sun_light.light_color = Color(0.74, 0.96, 1.0)
		else:
			sun_light.light_color = Color(1.0, 0.97, 0.92)


func _spawn_teams() -> void:
	for c in players_root.get_children():
		c.queue_free()
	_players.clear()
	_players_by_id.clear()
	_team_players = [[], []]
	_home_positions.clear()
	_providers.clear()
	_player_to_peer.clear()
	_human_player = null
	_pc_provider = null
	_mobile_provider = null

	var active_human_provider: InputProvider = null
	if not _is_dedicated_host and not _is_spectator:
		if PlatformProfile.is_mobile():
			_mobile_provider = MobileInputProvider.new()
			_mobile_provider.set_viewer_team(_local_team)
			active_human_provider = _mobile_provider
		else:
			_pc_provider = PCInputProvider.new()
			_pc_provider.set_viewer_team(_local_team)
			active_human_provider = _pc_provider

	var human_outfit := ProfileStore.get_equipped_outfit_id()
	var others: Array[String] = []
	for oid: String in HeroSkillDB.HERO_ORDER:
		if oid != human_outfit:
			others.append(oid)
	others.shuffle()

	var my_racket := CatalogDB.get_racket(ProfileStore.get_equipped_racket_id())
	var opp_racket := CatalogDB.get_racket("aero_swift" if ProfileStore.get_equipped_racket_id() == "solar_flame" else "solar_flame")
	var ai_diff := str(online_config.get("ai_diff", UserSettings.ai_difficulty)) if (online_match and not online_config.is_empty()) else (str(tournament_config.get("ai_diff", UserSettings.ai_difficulty)) if not tournament_config.is_empty() else UserSettings.ai_difficulty)

	var teams_to_spawn: Array[int] = [0]
	if not practice_mode:
		teams_to_spawn.append(1)

	var next_id: int = 0
	var other_idx: int = 0
	for team: int in teams_to_spawn:
		var spawns: Array[Vector3] = mode.get_spawn_positions(team)
		for idx: int in range(spawns.size()):
			var u := PLAYER_SCENE.instantiate() as PlayerUnit
			var is_local_human := false
			var is_remote_human := false
			var slot_peer_id: int = -1
			var oid: String
			var rk: Dictionary

			if online_match:
				var pinfo := OnlineManager.find_peer_for_slot(team, idx)
				if not pinfo.is_empty():
					slot_peer_id = int(pinfo.get("peer_id", -1))
					oid = str(pinfo.get("outfit_id", "blaze_red"))
					rk = CatalogDB.get_racket(str(pinfo.get("racket_id", "solar_flame")))
					if not _is_dedicated_host and not _is_spectator and slot_peer_id == OnlineManager.local_peer_id:
						is_local_human = true
					else:
						is_remote_human = true
				else:
					oid = others[other_idx % others.size()]
					other_idx += 1
					rk = my_racket if team == 0 else opp_racket
			else:
				is_local_human = (team == 0 and idx == 0)
				if is_local_human:
					oid = human_outfit
					rk = my_racket
				elif not tournament_config.is_empty() and team == 1 and idx == 0:
					oid = str(tournament_config.get("opponent_outfit", others[0]))
					rk = CatalogDB.get_racket(str(tournament_config.get("opponent_racket", "aero_swift")))
				else:
					oid = others[other_idx % others.size()]
					other_idx += 1
					rk = my_racket if team == 0 else opp_racket

			u.name = "Player_%d_T%d" % [next_id, team]
			players_root.add_child(u)
			# Note: On Online Host, remote peers also have `is_human = true` so their manual mouse/touch aim & skill triggers work identically!
			var sim_human := is_local_human or (_is_online_host and is_remote_human)
			u.setup(next_id, team, idx, sim_human, physics_tuning, CatalogDB.get_outfit(oid), rk)
			u.configure_match_visuals(mode.is_doubles(), is_local_human, team == _local_team)
			u.shuttle_struck.connect(_on_player_struck_shuttle)
			u.skill_triggered.connect(_on_player_skill_triggered)
			u.slowmo_requested.connect(_on_slowmo_requested)
			u.jump_smash_launched.connect(_on_jump_smash_launched)
			u.jumped.connect(_on_player_jumped)
			u.landed.connect(_on_player_landed)
			u.lunged.connect(_on_player_lunged)
			u.dashed.connect(_on_player_dashed)
			u.swing_whiffed.connect(_on_swing_whiffed)
			u.skill_blocked.connect(_on_player_skill_blocked)

			_players.append(u)
			_players_by_id[next_id] = u
			_team_players[team].append(u)
			_home_positions[next_id] = spawns[idx]
			if slot_peer_id > 0:
				_player_to_peer[next_id] = slot_peer_id

			if is_local_human:
				_human_player = u
				_providers[next_id] = active_human_provider
			elif is_remote_human:
				_providers[next_id] = null # Driven by OnlineManager remote InputFrame on Host / snapshots on Client
			else:
				_providers[next_id] = BotInputProvider.new(ai_diff)
			next_id += 1


func _hot_swap_practice_hero(hero_index: int) -> void:
	if not practice_mode or _human_player == null or _cin_stage != CinStage.NONE:
		return
	var ids: Array[String] = HeroSkillDB.HERO_ORDER
	if hero_index < 0 or hero_index >= ids.size():
		return
	var target_oid := ids[hero_index]
	if _human_player.outfit_id == target_oid:
		return
	ProfileStore.unlock_and_equip("outfits", target_oid, 0)
	var saved_pos := _human_player.global_position
	_human_player.clear_combat_statuses()
	_human_player.setup(_human_player.player_id, 0, 0, true, physics_tuning, CatalogDB.get_outfit(target_oid), CatalogDB.get_racket(ProfileStore.get_equipped_racket_id()))
	_human_player.reset_to(saved_pos)
	_skill_charge[0] = 100.0
	_sync_skill_gauges()
	var sk := _human_player.get_hero_skill_cfg()
	hud.configure_hero_skill(sk)
	hud.update_practice_hero_name(str(sk.get("hero_name", "HERO")))
	SwingVFX.spawn_jump_takeoff(self, saved_pos, sk["primary_color"] as Color)
	AudioManager.play_skill_ready()
	hud.flash_toast("%s — %s" % [str(sk["hero_name"]), str(sk["badge"])], 1.35, sk["accent_color"] as Color)


func _step_practice_hero(step: int) -> void:
	if not practice_mode or _human_player == null or _cin_stage != CinStage.NONE:
		return
	var ids: Array[String] = HeroSkillDB.HERO_ORDER
	if ids.is_empty():
		return
	var cur_idx := ids.find(_human_player.outfit_id)
	if cur_idx < 0:
		cur_idx = 0
	var next_idx := (cur_idx + step + ids.size()) % ids.size()
	_hot_swap_practice_hero(next_idx)


func _cycle_practice_drill() -> void:
	if not practice_mode:
		return
	_practice_drill = (_practice_drill + 1) % DRILL_NAMES.size()
	hud.update_practice_drill(DRILL_NAMES[_practice_drill])
	hud.flash_toast("BÀI TẬP: " + DRILL_NAMES[_practice_drill], 1.35, Color(0.28, 0.94, 1.0))
	AudioManager.play(&"ui_click", -4.0, 1.15)


func _emote_icon_for_text(text: String) -> String:
	var emotes := HeroSkillDB.QUICK_EMOTES
	var icons := HeroSkillDB.QUICK_EMOTE_ICONS
	if icons.is_empty():
		return ""
	var idx := emotes.find(text)
	if idx >= 0 and idx < icons.size():
		return icons[idx]
	var low := text.to_lower()
	if low.contains("gg"):
		return icons[0]
	if (low.contains("đỉnh") or low.contains("🔥")) and icons.size() > 1:
		return icons[1]
	if (low.contains("hụt") or low.contains("mệt") or low.contains("😅")) and icons.size() > 2:
		return icons[2]
	if (low.contains("dễ") or low.contains("ez")) and icons.size() > 3:
		return icons[3]
	if (low.contains("nhanh") or low.contains("tin") or low.contains("⚡") or low.contains("wow")) and icons.size() > 4:
		return icons[4]
	if (low.contains("hay") or low.contains("👏")) and icons.size() > 5:
		return icons[5]
	return icons[0]


func _find_emote_actor(team: int, sender_name: String) -> PlayerUnit:
	if not online_match and team == _local_team and _human_player != null:
		return _human_player
	if online_match and OnlineManager != null:
		for peer_id in OnlineManager.roster.keys():
			var info: Dictionary = OnlineManager.roster[peer_id]
			if str(info.get("name", "")) == sender_name and int(info.get("team", -1)) == team:
				var r_idx := int(info.get("role", 0))
				for p: PlayerUnit in _typed_team(team):
					if p.role_index == r_idx:
						return p
	var roster := _typed_team(team)
	return roster[0] if not roster.is_empty() else null


func _send_quick_emote_by_index(idx: int) -> void:
	if _is_spectator:
		return
	var emotes := HeroSkillDB.QUICK_EMOTES
	if idx < 0 or idx >= emotes.size():
		return
	var txt := emotes[idx]
	if online_match and OnlineManager != null and OnlineManager.is_online_active:
		OnlineManager.send_quick_emote(txt)
	else:
		var pname := str(ProfileStore.data.get("display_name", "BẠN"))
		_on_net_event_quick_emote(0, pname, txt)


func _on_net_event_quick_emote(team: int, sender_name: String, text: String) -> void:
	AudioManager.play_emote()
	var icon_path := _emote_icon_for_text(text)
	hud.show_emote_bubble(sender_name, text, team == _local_team, icon_path)
	var actor := _find_emote_actor(team, sender_name)
	if actor != null:
		actor.show_overhead_emote(icon_path)


func _get_court_dust_color() -> Color:
	var cid := str(court_cfg.get("id", "indoor_maple"))
	match cid:
		"sunset_beach":
			return Color(0.98, 0.85, 0.60, 0.72)
		"kyoto_sakura":
			return Color(1.0, 0.82, 0.90, 0.68)
		"christmas_concert":
			return Color(0.90, 0.97, 1.0, 0.74)
		"tokyo_night", "cyber_dome":
			return Color(0.64, 0.93, 1.0, 0.64)
		_:
			return Color(0.95, 0.95, 0.92, 0.62)


func _sync_skill_gauges() -> void:
	for p: PlayerUnit in _players:
		p.skill_ready = _skill_charge[p.team] >= 100.0
	if hud != null:
		var my_chg := _skill_charge[_local_team]
		var opp_chg := _skill_charge[1 - _local_team]
		hud.update_skill_gauges(my_chg, opp_chg)


func _add_skill_charge(team: int, amount: float) -> void:
	var prev := _skill_charge[team]
	_skill_charge[team] = clampf(prev + amount, 0.0, 100.0)
	_sync_skill_gauges()
	if team == _local_team and prev < 100.0 and _skill_charge[team] >= 100.0 and _human_player != null:
		var sk := _human_player.get_hero_skill_cfg()
		AudioManager.play_skill_ready()
		var q_suffix := "" if PlatformProfile.is_mobile() else " [Q]"
		hud.flash_toast("%s SẴN SÀNG!%s" % [str(sk["badge"]), q_suffix], 1.35, sk["accent_color"] as Color)


func _setup_practice() -> void:
	if _human_player != null:
		_human_player.reset_to(Vector3(0.0, 0.0, 3.6))
	rules.phase = MatchRules.Phase.RALLY
	rules.is_serve_flight = false
	court.set_serve_box_highlight(false)
	if hud != null:
		hud.set_serve_controls_hint(false)
	shuttle.hold_at(Vector3(0.0, 1.8, -3.5))
	_practice_feed_timer = 0.55


func _feed_practice_shuttle() -> void:
	if _human_player == null:
		return
	var origin: Vector3
	var target: Vector3
	var tf: float
	var kind: StringName = &"clear"
	var drag_sc: float = 1.0

	match _practice_drill:
		1: # SMASH FEED — high lofty center-mid lob perfect for Jump Smash & Ultimate Skill!
			origin = Vector3(randf_range(-1.2, 1.2), 1.90, -5.0)
			target = Vector3(clampf(_human_player.global_position.x + randf_range(-0.65, 0.65), -1.8, 1.8), 0.25, randf_range(2.6, 3.8))
			tf = 1.68
			kind = &"clear"
		2: # NET DROP DRILL — tight short drop near the net for Dash + Net Kill!
			origin = Vector3(randf_range(-1.6, 1.6), 2.15, -3.6)
			target = Vector3(randf_range(-1.85, 1.85), 0.20, randf_range(1.15, 2.05))
			tf = 1.08
			kind = &"drop"
		3: # DEFENSE REFLEX — crisp mid-court drives at controllable rally tempo!
			origin = Vector3(randf_range(-1.8, 1.8), 2.05, -3.9)
			target = Vector3(clampf(_human_player.global_position.x + randf_range(-1.2, 1.2), -2.2, 2.2), 0.25, randf_range(3.2, 5.1))
			tf = 0.82
			kind = &"drive"
			drag_sc = 0.88
		_: # FREE RALLY
			origin = Vector3(randf_range(-1.8, 1.8), 2.15, -4.6)
			target = Vector3(clampf(_human_player.global_position.x + randf_range(-1.05, 1.05), -2.4, 2.4), 0.25, randf_range(2.2, 4.6))
			tf = 1.52
			kind = &"clear"

	shuttle.global_position = origin
	var v := ShuttleSolver.solve_shot_velocity(origin, target, tf, physics_tuning, drag_sc)
	v = ShuttleSolver.ensure_net_clearance(origin, target, v, tf, physics_tuning, mode, drag_sc, 0.22 if _practice_drill == 2 else 0.42)
	shuttle.launch(v, kind, drag_sc)
	rules.phase = MatchRules.Phase.RALLY
	rules.is_serve_flight = false
	rules.last_hitter_team = 1
	ImpactVFX.spawn(self, origin, Color(0.28, 0.92, 1.0), false)


func _setup_serve_positions() -> void:
	_abort_cinematic()
	_stop_instant_replay()
	_clear_arena_hazards()
	_clear_replay_ring()
	Engine.time_scale = 1.0
	_slowmo_real_timer = 0.0
	_rally_hits = 0
	hud.update_rally_streak(0)
	camera_rig.end_cinematic()
	if rules != null and (rules.scores[0] + rules.scores[1] > 0 or rules.current_set > 1):
		camera_rig.notify_serve_transition()
	if _is_online_host and OnlineManager != null:
		OnlineManager.flush_remote_actions()
	if _pc_provider != null:
		_pc_provider.dash_mode = UserSettings.dash_mode
		_pc_provider.dash_keycode = UserSettings.dash_keycode
		_pc_provider.clear_pending_inputs()
	if _mobile_provider != null:
		_mobile_provider.clear_pending_inputs()
	_client_idle_time = 0.0
	_remote_player_targets.clear()
	_floor_grace_timer = 0.0
	_serve_reset_pos_grace = 0.28
	shuttle.is_floor_grace = false
	for p: PlayerUnit in _players:
		p.reset_to(rules.get_player_serve_position(p.team, p.role_index))
		if online_match:
			p.hit_cooldown = 0.14

	var target_box := rules.get_valid_serve_box() if rules.serving_team == _local_team else {}
	var human_stand_box := rules.get_player_serve_box(_human_player.team, _human_player.role_index, 0.0) if _human_player != null else {}
	court.set_serve_box_highlight(true, target_box, human_stand_box)

	var srv := _get_server()
	if srv != null:
		var fz := -1.0 if srv.team == 0 else 1.0
		shuttle.hold_at(srv.global_position + Vector3(-0.22 * (1.0 if srv.team == 0 else -1.0), 0.96, fz * 0.44))
	if hud != null:
		hud.set_serve_controls_hint((not practice_mode) and srv == _human_player)


func _get_server() -> PlayerUnit:
	var roster: Array = _team_players[rules.serving_team]
	if roster.is_empty():
		return null
	var r_idx := clampi(rules.serving_role, 0, roster.size() - 1)
	return roster[r_idx] as PlayerUnit


func _unhandled_input(event: InputEvent) -> void:
	if _replay_playing:
		var skip_key := event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and ((event as InputEventKey).keycode == KEY_SPACE or (event as InputEventKey).keycode == KEY_ESCAPE)
		var skip_mouse := event is InputEventMouseButton and (event as InputEventMouseButton).pressed
		var skip_touch := event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed
		if skip_key or skip_mouse or skip_touch:
			_stop_instant_replay()
			return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			var is_custom_dash_key := (
				_pc_provider != null
				and not hud.is_modal_blocking()
				and ke.keycode == UserSettings.dash_keycode
			)
			if is_custom_dash_key:
				_pc_provider.handle_desktop_event(event)
				return
			match ke.keycode:
				KEY_1:
					_hot_swap_practice_hero(0)
					return
				KEY_2:
					_hot_swap_practice_hero(1)
					return
				KEY_3:
					_hot_swap_practice_hero(2)
					return
				KEY_4:
					_hot_swap_practice_hero(3)
					return
				KEY_5:
					_hot_swap_practice_hero(4)
					return
				KEY_6:
					_hot_swap_practice_hero(5)
					return
				KEY_7:
					_hot_swap_practice_hero(6)
					return
				KEY_8:
					_hot_swap_practice_hero(7)
					return
				KEY_9:
					_hot_swap_practice_hero(8)
					return
				KEY_0:
					_hot_swap_practice_hero(9)
					return
				KEY_F1:
					_send_quick_emote_by_index(0)
					return
				KEY_F2:
					_send_quick_emote_by_index(1)
					return
				KEY_F3:
					_send_quick_emote_by_index(2)
					return
				KEY_F4:
					_send_quick_emote_by_index(3)
					return
				KEY_F5:
					_send_quick_emote_by_index(4)
					return
				KEY_F6:
					_send_quick_emote_by_index(5)
					return
				KEY_F7:
					_cycle_practice_drill()
					return
				KEY_V:
					if not hud.is_modal_blocking() and UserSettings.dash_keycode != KEY_V:
						_cycle_camera_preset()
						return
				KEY_TAB:
					if _is_spectator and not hud.is_modal_blocking():
						_toggle_spectator_side()
						return
				KEY_R:
					if not online_match and not hud.is_modal_blocking() and UserSettings.dash_keycode != KEY_R:
						_on_reset_pressed()
						return
				KEY_H:
					if not hud.is_result_open() and not hud.is_settings_open() and UserSettings.dash_keycode != KEY_H:
						if hud.is_guide_open():
							hud.close_guide()
						else:
							hud.open_guide("controls")
						return
				KEY_ESCAPE:
					if hud.is_settings_open():
						hud.close_settings()
						return
					if hud.is_guide_open():
						hud.close_guide()
						return
					if hud.is_result_open():
						return
					hud.toggle_pause()
					return
	if _pc_provider != null and not hud.is_modal_blocking():
		_pc_provider.handle_desktop_event(event)
	elif _mobile_provider != null:
		if hud.is_modal_blocking() or camera_rig == null or mode == null:
			_court_tap_touch_id = -1
			return
		# Tap-to-Aim on opponent's half-court (strictly isolated by touch index so Joystick/Pad drags never leak here!)
		var tap_pos := Vector2(-1.0, -1.0)
		var max_w := mode.court_half_width + 0.90
		var max_l := mode.court_half_length + 0.90
		if event is InputEventScreenTouch:
			var te := event as InputEventScreenTouch
			if te.pressed and _court_tap_touch_id == -1:
				var hit0 := camera_rig.raycast_to_court_stable(te.position)
				if bool(hit0.get("hit", false)):
					var p0: Vector3 = hit0["pos"]
					var on_opp0 := (_local_team == 0 and p0.z <= -0.35) or (_local_team == 1 and p0.z >= 0.35)
					if on_opp0 and absf(p0.x) <= max_w and absf(p0.z) <= max_l:
						_court_tap_touch_id = te.index
						_mobile_provider.set_court_tap_aim(Vector2(p0.x, p0.z))
			elif (not te.pressed) and te.index == _court_tap_touch_id:
				_court_tap_touch_id = -1
		elif event is InputEventScreenDrag:
			var dg := event as InputEventScreenDrag
			if dg.index == _court_tap_touch_id:
				tap_pos = dg.position
		if tap_pos.x >= 0.0:
			var hit := camera_rig.raycast_to_court_stable(tap_pos)
			if bool(hit.get("hit", false)):
				var p: Vector3 = hit["pos"]
				var on_opp_half := (_local_team == 0 and p.z <= -0.35) or (_local_team == 1 and p.z >= 0.35)
				if on_opp_half and absf(p.x) <= max_w and absf(p.z) <= max_l:
					_mobile_provider.set_court_tap_aim(Vector2(p.x, p.z))


func _abort_cinematic() -> void:
	if _cin_actor != null and is_instance_valid(_cin_actor):
		_cin_actor.exit_skill_cinematic()
	_cin_stage = CinStage.NONE
	_cin_timer = 0.0
	_cin_actor = null
	_cin_mid_burst_done = false
	AudioManager.set_cinematic_duck(false)
	if camera_rig != null:
		camera_rig.end_cinematic()
	if hud != null:
		hud.hide_skill_cutin()


func _on_player_skill_blocked(player: PlayerUnit, reason: String) -> void:
	if player == _human_player and hud != null and reason != "":
		hud.flash_toast(reason, 1.05, UIPalette.ACCENT_AMBER)


func _on_player_skill_triggered(player: PlayerUnit, skill_cfg: Dictionary, aim_world: Vector2, has_aim: bool) -> void:
	if _cin_stage != CinStage.NONE:
		# Allow epic opposing-team Counter-Skill CLASH during CHASE!
		if _cin_stage == CinStage.CHASE and (_cin_actor == null or _cin_actor.team != player.team):
			_abort_cinematic()
			Engine.time_scale = 1.0
		else:
			return
	if _is_online_host:
		OnlineManager.broadcast_event_skill_triggered(player.player_id, skill_cfg["skill_id"] as StringName, aim_world, has_aim)
	_start_skill_cinematic(player, skill_cfg, aim_world, has_aim)


func _start_skill_cinematic(player: PlayerUnit, skill_cfg: Dictionary, aim_world: Vector2, has_aim: bool) -> void:
	_set_focus_mode(false)
	_cin_is_clash = shuttle.active_skill_id != &"" and rules.last_hitter_team != player.team
	_skill_charge[player.team] = 0.0
	_sync_skill_gauges()
	if player == _human_player:
		_skills_used += 1
		ProfileStore.unlock_achievement("skill_unleashed")
		if _cin_is_clash:
			ProfileStore.unlock_achievement("clash_legend")

	_cin_actor = player
	_cin_skill_cfg = skill_cfg
	var sid: StringName = skill_cfg["skill_id"]
	_cin_stage = CinStage.CUTIN
	_cin_duration = 0.58 if sid == &"dragon_thunder" else 0.68
	_cin_timer = _cin_duration
	_cin_mid_burst_done = false
	_slowmo_real_timer = 0.0
	Engine.time_scale = 0.035

	player.enter_skill_cinematic(aim_world, has_aim, shuttle)
	var prim: Color = skill_cfg["primary_color"]
	var acc: Color = skill_cfg["accent_color"]
	SwingVFX.spawn_skill_aura_burst(self, player.global_position, prim, acc)

	# Bespoke Archetype Activation Effects!
	if sid == &"dragon_thunder":
		# Super-Saiyan Transformation Buff (8.5s Golden Dragon Overdrive!)
		player.set_overdrive(8.5)
		SkillDomainVFX.attach_overdrive_aura(player, 8.5)
		if _is_online_host:
			OnlineManager.broadcast_event_status(player.player_id, &"overdrive", 8.5)
		hud.flash_toast("⚡ LONG THẦN GIÁC TỈNH (8.5s)!", 1.6, acc)
	elif sid == &"plasma_zigzag":
		# Global Thunder Blink Lightning Teleport across the court!
		SkillDomainVFX.spawn_thunder_blink(self, player.last_blink_origin, player.global_position)
		hud.flash_toast("⚡ THUẤN THÂN LÔI ẢNH!", 1.45, acc)
	elif sid == &"imperial_phoenix":
		# Miracle Ground-Rescue with Blazing 3D Golden Phoenix Wings!
		SkillDomainVFX.attach_phoenix_wings(player, 3.2)
		hud.flash_toast("👑 PHƯỢNG HOÀNG NIẾT BÀN!", 1.45, acc)

	if _cin_is_clash:
		SwingVFX.spawn_skill_aura_burst(self, player.global_position, Color(1.0, 0.86, 0.24), Color.WHITE)
		hud.flash_toast("⚔️ PHẢN TUYỆT KỸ!!", 1.55, Color(1.0, 0.88, 0.24))
		AudioManager.play_clutch_counter()
	camera_rig.start_skill_cutin(player, player.team, skill_cfg["cam_preset"] as StringName, _cin_duration)
	hud.show_skill_cutin(skill_cfg, player.team == _local_team)
	court.trigger_arena_hype(prim, acc, 1.8)
	court.trigger_smash_hype()
	_sync_jumbotron(("⚔️ PHẢN TUYỆT KỸ · " if _cin_is_clash else "") + str(skill_cfg.get("title", "ULTIMATE")), acc)
	AudioManager.play_skill_charge()
	if not _is_dedicated_host:
		if _cin_is_clash:
			_say_blv(&"clash", 3)
		elif sid == &"dragon_thunder":
			_say_blv(&"sk_od", 2)
		elif sid == &"plasma_zigzag":
			_say_blv(&"sk_blink", 2)
		elif sid == &"phantom_mirage":
			_say_blv(&"sk_clone", 2)
		elif sid == &"gravity_nova":
			_say_blv(&"sk_portal", 2)
		elif sid == &"glacier_freeze" or sid == &"sakura_tempest":
			_say_blv(&"sk_domain", 2)
		elif sid == &"imperial_phoenix":
			_say_blv(&"sk_phoenix", 2)
		elif sid == &"venom_cobra":
			_say_blv(&"sk_vampire", 2)
		else:
			_say_blv(&"sk_pow", 2)
	if player == _human_player and UserSettings.haptics_enabled:
		Input.vibrate_handheld(45)


func _on_slowmo_requested(scale: float, real_duration: float, zoom_punch: float) -> void:
	if _cin_stage != CinStage.NONE or online_match:
		return # Keep online match clock 100% deterministic (only synchronized Ultimate Cut-ins alter time_scale!)
	_slowmo_target_scale = clampf(scale, 0.22, 1.0)
	_slowmo_real_timer = maxf(_slowmo_real_timer, real_duration)
	Engine.time_scale = _slowmo_target_scale
	if zoom_punch > 0.0:
		camera_rig.add_shake(0.04, zoom_punch)


func _on_jump_smash_launched(player: PlayerUnit, ground_pos: Vector3) -> void:
	if _is_online_host:
		OnlineManager.broadcast_event_player_fx(player.player_id, &"jump_smash", ground_pos)
	SwingVFX.spawn_jump_takeoff(self, ground_pos, Color(1.0, 0.68, 0.16))
	SwingVFX.spawn_dust_puff(self, ground_pos, Vector3.ZERO, _get_court_dust_color())
	AudioManager.play_jump(true)
	if player == _human_player and _cin_stage == CinStage.NONE:
		camera_rig.set_smash_focus(true, ground_pos + Vector3(0.0, 1.85, 0.0))


func _on_player_jumped(player: PlayerUnit, ground_pos: Vector3, smash_window: bool) -> void:
	if _is_online_host:
		OnlineManager.broadcast_event_player_fx(player.player_id, &"jump", ground_pos, Vector3.ZERO, smash_window)
	var ring_col := Color(1.0, 0.68, 0.16) if smash_window else Color(0.86, 0.94, 1.0)
	SwingVFX.spawn_jump_takeoff(self, ground_pos, ring_col)
	SwingVFX.spawn_dust_puff(self, ground_pos, Vector3.ZERO, _get_court_dust_color())
	AudioManager.play_jump(smash_window)
	if player == _human_player and smash_window and _cin_stage == CinStage.NONE:
		camera_rig.set_smash_focus(true, ground_pos + Vector3(0.0, 1.85, 0.0))


func _on_player_landed(player: PlayerUnit, ground_pos: Vector3) -> void:
	SwingVFX.spawn_dust_puff(self, ground_pos, Vector3.ZERO, _get_court_dust_color())
	if player == _human_player and _cin_stage == CinStage.NONE:
		_slowmo_real_timer = 0.0
		Engine.time_scale = 1.0
		camera_rig.set_smash_focus(false, Vector3.ZERO)


func _on_player_lunged(_player: PlayerUnit, ground_pos: Vector3, move_dir: Vector3) -> void:
	SwingVFX.spawn_dust_puff(self, ground_pos, move_dir, _get_court_dust_color())


func _on_player_dashed(player: PlayerUnit, ground_pos: Vector3, move_dir: Vector3) -> void:
	if _is_online_host:
		OnlineManager.broadcast_event_player_fx(player.player_id, &"dash", ground_pos, move_dir)
	SwingVFX.spawn_dust_puff(self, ground_pos, move_dir, _get_court_dust_color())
	SwingVFX.spawn_jump_takeoff(self, ground_pos, Color(0.28, 0.92, 1.0))
	AudioManager.play_dash()
	if player == _human_player:
		camera_rig.add_shake(0.06, 0.18)


func _on_swing_whiffed(player: PlayerUnit) -> void:
	if _is_online_host:
		OnlineManager.broadcast_event_player_fx(player.player_id, &"whiff", player.global_position, Vector3.ZERO, player.is_swing_backhand())
	if player == _human_player and _cin_stage == CinStage.NONE:
		camera_rig.set_smash_focus(false, Vector3.ZERO)
	var arc_pos := player.global_position + Vector3(0.0, 1.05, 0.0)
	SwingVFX.spawn_racket_arc(self, arc_pos, 0.0 if player.team == 0 else PI, Color(0.82, 0.90, 0.98), false, player.is_swing_backhand())
	AudioManager.play(&"jump_whoosh", -6.5, 1.25)


func _on_shuttle_net_clipped(pos: Vector3, intensity: float, event_kind: StringName) -> void:
	if _is_online_host:
		OnlineManager.broadcast_event_net_clipped(pos, intensity, event_kind)
	_apply_net_clipped_visual(pos, intensity, event_kind)


func _apply_net_clipped_visual(pos: Vector3, intensity: float, event_kind: StringName) -> void:
	var dir_z := 1.0 if shuttle.velocity.z >= 0.0 else -1.0
	court.trigger_net_ripple(pos, intensity, dir_z)
	ImpactVFX.spawn(self, pos, Color(0.96, 0.98, 1.0), intensity > 0.9)
	GameBus.net_clipped.emit(pos)
	if event_kind == &"cord_over" and not practice_mode:
		hud.flash_toast("LEO LƯỚI!", 0.78, Color(1.0, 0.92, 0.42))
		_say_blv(&"cord", 1)


func _on_shuttle_under_net(pos: Vector3) -> void:
	ImpactVFX.spawn(self, pos, Color(1.0, 0.42, 0.36), false)
	GameBus.net_clipped.emit(pos)
	if _cin_stage != CinStage.NONE:
		_abort_cinematic()
		Engine.time_scale = 1.0
	if practice_mode:
		_practice_feed_timer = 0.80
		return
	rules.on_shuttle_under_net()
	_handle_post_point_rules()


func _on_shuttle_phantom_braked(pos: Vector3) -> void:
	if shuttle != null and shuttle.active_skill_id == &"phantom_mirage":
		var sk := HeroSkillDB.get_skill_by_id(&"phantom_mirage")
		SwingVFX.spawn_mirage_ring(self, pos, sk["primary_color"] as Color, sk["accent_color"] as Color)
		AudioManager.play_phantom_brake()
	else:
		# Subtle tiny translucent white air swirl when a trick spin-drop bends/drops over the net!
		SwingVFX.spawn_spin_swirl(self, pos, shuttle.velocity if shuttle != null else Vector3.FORWARD)


func _on_shuttle_plasma_flipped(pos: Vector3) -> void:
	var sk := HeroSkillDB.get_skill_by_id(&"plasma_zigzag")
	SwingVFX.spawn_mirage_ring(self, pos, sk["primary_color"] as Color, sk["accent_color"] as Color)
	AudioManager.play_plasma_flip()


func _on_shuttle_portal_warped(entry_pos: Vector3, exit_pos: Vector3) -> void:
	if _is_online_host:
		OnlineManager.broadcast_event_portal_warp(entry_pos, exit_pos)
	# Nova Sora: Open Twin Cosmic Black-Hole Wormholes when the shuttle warps across space!
	var sk := HeroSkillDB.get_skill_by_id(&"gravity_nova")
	var prim: Color = sk["primary_color"]
	var acc: Color = sk["accent_color"]
	SkillDomainVFX.spawn_cosmic_portal(self, entry_pos, false, 1.25)
	SkillDomainVFX.spawn_cosmic_portal(self, exit_pos, true, 1.40)
	SwingVFX.spawn_mirage_ring(self, entry_pos, prim, acc)
	SwingVFX.spawn_mirage_ring(self, exit_pos, acc, prim)
	AudioManager.play_plasma_flip()
	camera_rig.add_shake(0.24, 0.45)
	hud.flash_toast("🌌 XUYÊN HỐ ĐEN KHÔNG GIAN!", 1.15, acc)


func _clear_arena_hazards() -> void:
	for hz: SkillDomainVFX in _active_hazards:
		if hz != null and is_instance_valid(hz):
			hz.queue_free()
	_active_hazards.clear()


func _step_arena_hazards(dt: float) -> void:
	if _active_hazards.is_empty():
		return
	var alive: Array[SkillDomainVFX] = []
	for hz: SkillDomainVFX in _active_hazards:
		if hz == null or not is_instance_valid(hz):
			continue
		alive.append(hz)
		var opp_team := 1 - hz.owner_team
		for opp: PlayerUnit in _typed_team(opp_team):
			var d_vec := Vector2(opp.global_position.x - hz.global_position.x, opp.global_position.z - hz.global_position.z)
			var dist := d_vec.length()
			if hz.kind == SkillDomainVFX.EffectKind.LAVA_CRATER and dist <= hz.radius:
				opp.set_chill_slow(0.35)
			elif hz.kind == SkillDomainVFX.EffectKind.TOXIC_POOL and dist <= hz.radius:
				opp.set_chill_slow(0.40)
				var prev_i := int(_skill_charge[opp_team])
				_skill_charge[opp_team] = maxf(0.0, _skill_charge[opp_team] - 5.0 * dt)
				if int(_skill_charge[opp_team]) != prev_i:
					_sync_skill_gauges()
			elif hz.kind == SkillDomainVFX.EffectKind.TORNADO_VORTEX and dist <= hz.radius:
				var tangent := Vector2(-d_vec.y, d_vec.x).normalized() if dist > 0.15 else Vector2(1.0, 0.0)
				var push := (tangent * 2.6 + d_vec.normalized() * 1.4) if dist > 0.15 else Vector2(3.2, 0.0)
				opp.apply_external_push(push)
	_active_hazards = alive


func _process(_delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf((now_usec - _last_frame_usec) / 1000000.0, 0.001, 0.05) if _last_frame_usec > 0 else 0.016
	_last_frame_usec = now_usec

	if not online_match and hud != null and (hud.is_settings_open() or hud.is_paused()):
		return

	var default_p := Vector3(0.0, 0.0, 3.5 if _local_team == 0 else -3.5)
	var focus_player: PlayerUnit = _human_player
	if focus_player == null and _is_spectator:
		var team_arr: Array = _team_players[_local_team]
		if not team_arr.is_empty():
			focus_player = team_arr[0] as PlayerUnit
	var ppos := focus_player.global_position if focus_player != null else default_p

	# 0. Step Online Peer Reconnect Grace countdown display
	if _online_peer_grace_active and not _online_local_reconnecting:
		_online_peer_grace_timer = maxf(0.0, _online_peer_grace_timer - real_dt)
		if hud != null:
			hud.set_reconnect_banner(true, "⏳ %s đang kết nối lại... (%ds)" % [_online_peer_grace_name, int(ceil(_online_peer_grace_timer))])
		if _online_peer_grace_timer <= 0.0:
			_online_peer_grace_active = false
			if hud != null:
				hud.set_reconnect_banner(false)

	# 0b. Step Pending Highlight Replay Transition (Beat 1: brief live celebration -> Beat 2: clean Broadcast Replay!)
	if _pending_replay_timer > 0.0:
		_pending_replay_timer -= real_dt
		if _pending_replay_timer <= 0.0:
			_start_instant_replay(_pending_replay_team, _pending_replay_kmh)

	# 0b. Step Instant Replay Slow-Mo Playback if active!
	if _replay_playing:
		_step_instant_replay(real_dt)
		camera_rig.update_rig(real_dt, shuttle.global_position, ppos)
		court.step_arena(real_dt, shuttle.global_position, _rally_hits)
		return

	# 1. Step 4-Beat Hero Ultimate Skill Cinematic Director at full unscaled frame rate!
	if _cin_stage == CinStage.CUTIN:
		_cin_timer -= real_dt
		if _cin_actor != null and is_instance_valid(_cin_actor):
			_cin_actor.step_skill_charge_visual(real_dt)
			if not _cin_mid_burst_done and _cin_timer <= _cin_duration * 0.48:
				_cin_mid_burst_done = true
				SwingVFX.spawn_skill_aura_burst(self, _cin_actor.global_position, _cin_skill_cfg["primary_color"] as Color, _cin_skill_cfg["accent_color"] as Color)
				camera_rig.add_shake(0.14, 0.35)
		if _cin_timer <= 0.0:
			# Iron Ren Dragon Overdrive is a pure Transformation Buff — return straight to live rally!
			if _cin_skill_cfg.get("skill_id", &"") == &"dragon_thunder":
				AudioManager.play_skill_impact(&"dragon_thunder")
				hud.flash_impact(Color(1.0, 0.90, 0.35), 0.18, 0.14)
				camera_rig.add_shake(0.24, 0.42)
				_abort_cinematic()
				Engine.time_scale = 1.0
			else:
				_cin_stage = CinStage.WINDUP
				_cin_duration = 0.14
				_cin_timer = _cin_duration
				Engine.time_scale = 0.18
				if _cin_actor != null and is_instance_valid(_cin_actor):
					_cin_actor.enter_skill_windup()
					camera_rig.start_skill_windup(_cin_actor, _cin_actor.team, _cin_duration)
	elif _cin_stage == CinStage.WINDUP:
		_cin_timer -= real_dt
		var wp := 1.0 - clampf(_cin_timer / maxf(_cin_duration, 0.01), 0.0, 1.0)
		if _cin_actor != null and is_instance_valid(_cin_actor):
			_cin_actor.step_skill_windup_visual(real_dt, wp)
		if _cin_timer <= 0.0:
			_cin_stage = CinStage.IMPACT
			_cin_duration = 0.08
			_cin_timer = _cin_duration
			Engine.time_scale = 0.35
			if not _is_online_client and _cin_actor != null and is_instance_valid(_cin_actor):
				_cin_actor.execute_skill_strike(shuttle, mode, rules)
	elif _cin_stage == CinStage.IMPACT:
		_cin_timer -= real_dt
		if _cin_timer <= 0.0:
			_cin_stage = CinStage.CHASE
			_cin_duration = 0.48
			_cin_timer = _cin_duration
			Engine.time_scale = 1.0 if online_match else 0.64
			hud.hide_skill_cutin()
			hud.set_speedlines(0.0, Color.WHITE)
			camera_rig.end_cinematic()
	elif _cin_stage == CinStage.CHASE:
		_cin_timer -= real_dt
		var cp := 1.0 - clampf(_cin_timer / maxf(_cin_duration, 0.01), 0.0, 1.0)
		Engine.time_scale = 1.0 if online_match else lerpf(0.64, 1.0, cp * cp)
		if _cin_timer <= 0.0:
			_abort_cinematic()
			Engine.time_scale = 1.0

	# 2. Unscaled Hitstop & Regular Jump-Smash Slow-Mo Recovery!
	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - real_dt)

	if _cin_stage == CinStage.NONE:
		if _focus_active:
			_skill_charge[_local_team] = maxf(0.0, _skill_charge[_local_team] - 28.0 * real_dt)
			_sync_skill_gauges()
			Engine.time_scale = lerpf(Engine.time_scale, 0.44, 1.0 - exp(-18.0 * real_dt))
			if _skill_charge[_local_team] <= 2.0 or rules.phase != MatchRules.Phase.RALLY:
				_set_focus_mode(false)
		elif _slowmo_real_timer > 0.0:
			_slowmo_real_timer -= real_dt
			if _slowmo_real_timer <= 0.0:
				Engine.time_scale = 1.0
				camera_rig.set_smash_focus(false, Vector3.ZERO)
		elif Engine.time_scale < 0.99:
			Engine.time_scale = lerpf(Engine.time_scale, 1.0, 1.0 - exp(-16.0 * real_dt))
			if Engine.time_scale > 0.98:
				Engine.time_scale = 1.0

	# 3. Update Camera & Stadium at smooth unscaled FPS!
	var is_serve_view := (not practice_mode) and rules != null and rules.phase == MatchRules.Phase.SERVE
	camera_rig.update_rig(real_dt, shuttle.global_position, ppos, is_serve_view)
	court.step_arena(real_dt, shuttle.global_position, _rally_hits)

	# 4. Update Athletic Stamina, Dash & Mobile Pad Live States on HUD (dirty-checked!)
	if _human_player != null and hud != null:
		var stam_i := int(round(_human_player.stamina))
		var exh := _human_player.stamina_exhausted
		var d_rdy := _human_player.dash_cooldown <= 0.0
		if exh or stam_i != _last_hud_stam or exh != _last_hud_exh or d_rdy != _last_hud_dash_ready:
			_last_hud_stam = stam_i
			_last_hud_exh = exh
			_last_hud_dash_ready = d_rdy
			hud.update_stamina(_human_player.stamina, exh, d_rdy)
		if PlatformProfile.is_mobile():
			var d_sh := Vector2(shuttle.global_position.x - _human_player.global_position.x, shuttle.global_position.z - _human_player.global_position.z).length()
			var on_half := (_human_player.team == 0 and shuttle.global_position.z > -0.35) or (_human_player.team == 1 and shuttle.global_position.z < 0.35)
			var rally_in := rules != null and rules.phase == MatchRules.Phase.RALLY and shuttle.active_in_flight and not shuttle.is_serve_toss and rules.last_hitter_team != _human_player.team and on_half
			var sm_rdy := rally_in and d_sh <= 3.1 and shuttle.global_position.y >= 1.24 and shuttle.global_position.y <= 3.15 and not exh
			var nk_rdy := rally_in and d_sh <= 2.3 and absf(shuttle.global_position.z) <= 2.05 and shuttle.global_position.y >= 1.55 and shuttle.global_position.y <= 2.55 and not exh
			var strike_rdy := rally_in and d_sh <= 1.85 and shuttle.global_position.y <= 2.95
			var d_cd_max := 0.50 if _human_player.is_overdrive_active() else 0.95
			var d_cd_frac := clampf(_human_player.dash_cooldown / d_cd_max, 0.0, 1.0)
			var d_dis := exh or _human_player.stamina < 18.0 or _human_player._dash_locked_timer > 0.0
			hud.update_mobile_action_states(sm_rdy, nk_rdy, d_cd_frac, d_dis, not _human_player.is_grounded, _human_player.global_position.y, strike_rdy)


func _physics_process(delta: float) -> void:
	if _replay_playing:
		return
	if not online_match and hud != null and (hud.is_settings_open() or hud.is_paused()):
		return
	if online_match and (_online_peer_grace_active or _online_local_reconnecting):
		return

	# Online Client path: send local inputs at 60Hz, interpolate remote snapshots, predict shuttle smoothly!
	if _is_online_client:
		_step_online_client(delta)
		return

	# Freeze physics cleanly during Cut-in, Windup, and Impact Hitstop!
	if _cin_stage == CinStage.CUTIN or _cin_stage == CinStage.WINDUP or _hitstop_timer > 0.0:
		return

	if practice_mode and not shuttle.active_in_flight:
		_practice_feed_timer -= delta
		if _practice_feed_timer <= 0.0:
			_feed_practice_shuttle()

	if not practice_mode and (rules.phase == MatchRules.Phase.POINT_SCORED or rules.phase == MatchRules.Phase.SET_OVER or rules.phase == MatchRules.Phase.MATCH_OVER):
		for p: PlayerUnit in _players:
			p.step_settle(delta)
		shuttle.step_physics(delta, mode, rules)
		if _is_online_host:
			OnlineManager.flush_remote_actions()
			_maybe_broadcast_snapshot(delta)
		if rules.phase == MatchRules.Phase.MATCH_OVER:
			return
		# Hold serve transition cleanly while Beat-1 celebration -> Beat-2 replay is scheduled or peer is reconnecting!
		if _pending_replay_timer > 0.0 or _online_peer_grace_active:
			return
		rules.phase_timer -= delta
		if rules.phase_timer <= 0.0:
			if rules.phase == MatchRules.Phase.SET_OVER:
				rules.start_next_set()
			else:
				rules.start_serve()
			GameBus.serve_ready.emit()
			_setup_serve_positions()
			hud.update_scoreboard(rules, _local_team)
			_refresh_drama_and_jumbotron()
			if _is_online_host:
				OnlineManager.broadcast_event_serve_reset({
					"srv_team": rules.serving_team,
					"srv_role": rules.serving_role,
					"rec_role": rules.receiving_role,
					"cside": [[int(rules.court_side[0][0]), int(rules.court_side[0][1])], [int(rules.court_side[1][0]), int(rules.court_side[1][1])]],
					"scores": [rules.scores[0], rules.scores[1]],
					"sets": [rules.sets[0], rules.sets[1]],
					"cur_set": rules.current_set,
				})
		return

	var tick := session.advance_tick()
	_serve_reset_pos_grace = maxf(0.0, _serve_reset_pos_grace - delta)
	_step_arena_hazards(delta)
	var srv := _get_server()

	for p: PlayerUnit in _players:
		var inp: InputFrame
		var prov: InputProvider = _providers.get(p.player_id, null)
		if prov != null:
			var ctx := {
				"tick": tick,
				"player": p,
				"teammates": _typed_team(p.team),
				"opponents": _typed_team(1 - p.team),
				"shuttle": shuttle,
				"mode": mode,
				"rules": rules,
				"home_pos": _home_positions[p.player_id],
				"is_server": (not practice_mode) and p == srv,
				"hud": hud,
				"camera_rig": camera_rig,
				"viewport": get_viewport(),
			}
			inp = prov.sample(delta, ctx)
			if p == _human_player:
				session.submit_local_input(p.player_id, inp)
				if not online_match and _cin_stage == CinStage.NONE:
					var want_focus := inp.has_action(InputFrame.ACTION_FOCUS) and rules.phase == MatchRules.Phase.RALLY and shuttle.active_in_flight and _skill_charge[_local_team] >= (4.0 if _focus_active else 25.0)
					if want_focus != _focus_active:
						_set_focus_mode(want_focus)
		elif _is_online_host and _player_to_peer.has(p.player_id):
			var peer_id := int(_player_to_peer[p.player_id])
			p.remote_lag_comp_sec = OnlineManager.get_peer_one_way_sec(peer_id)
			inp = OnlineManager.consume_remote_input(peer_id)
			# Ignore stale pre-reset rally position right after SERVE reset!
			if _serve_reset_pos_grace > 0.0 and inp.has_client_pos:
				if inp.client_pos_xz.distance_to(Vector2(p.global_position.x, p.global_position.z)) > 1.35:
					inp.has_client_pos = false
		else:
			p.remote_lag_comp_sec = 0.0
			inp = InputFrame.new()
		p.step_simulation(delta, inp, shuttle, mode, rules, (not practice_mode) and p == srv)

	if mode.is_doubles() and rules.phase == MatchRules.Phase.RALLY:
		_apply_doubles_separation()

	if _floor_grace_timer > 0.0:
		_floor_grace_timer -= delta
		if _floor_grace_timer <= 0.0:
			shuttle.is_floor_grace = false
			_finalize_shuttle_grounded(_floor_grace_pos, _floor_grace_hit_net)
	else:
		shuttle.step_physics(delta, mode, rules)

	if not online_match and not practice_mode and rules.phase == MatchRules.Phase.RALLY:
		_record_replay_frame()

	if _is_online_host:
		_maybe_broadcast_snapshot(delta)


func _step_online_client(delta: float) -> void:
	var tick := session.advance_tick()
	var local_inp: InputFrame = null
	var freeze_for_point := rules != null and (rules.phase == MatchRules.Phase.POINT_SCORED or rules.phase == MatchRules.Phase.SET_OVER or rules.phase == MatchRules.Phase.MATCH_OVER)
	var cin_frozen := _cin_stage == CinStage.CUTIN or _cin_stage == CinStage.WINDUP or _hitstop_timer > 0.0

	# 1. Sample local player's input
	if _human_player != null:
		var prov: InputProvider = _providers.get(_human_player.player_id, null)
		if prov != null:
			var ctx := {
				"tick": tick,
				"player": _human_player,
				"teammates": _typed_team(_human_player.team),
				"opponents": _typed_team(1 - _human_player.team),
				"shuttle": shuttle,
				"mode": mode,
				"rules": rules,
				"home_pos": _home_positions[_human_player.player_id],
				"is_server": rules.phase == MatchRules.Phase.SERVE and _human_player == _get_server(),
				"hud": hud,
				"camera_rig": camera_rig,
				"viewport": get_viewport(),
			}
			local_inp = prov.sample(delta, ctx)
			_human_player.update_local_aim_reticle(local_inp.aim_world, local_inp.has_aim)

	# 2. Step 0ms Local Movement/Jump/Dash/Swing FIRST (ZERO feedback loop, ZERO self-movement!)
	if not cin_frozen:
		for p: PlayerUnit in _players:
			if p == _human_player and local_inp != null:
				if freeze_for_point:
					_client_idle_time = 0.0
					if _remote_player_targets.has(p.player_id):
						var st := _remote_player_targets[p.player_id] as Dictionary
						p.apply_remote_snapshot(delta, st["pos"] as Vector3, st["vel_xz"] as Vector2, bool(st["grounded"]), shuttle)
				else:
					var did_dash := p.step_local_client_prediction(delta, local_inp, mode, rules, shuttle)
					if local_inp.move_xz.length_squared() < 0.01 and not did_dash and p.is_grounded:
						_client_idle_time += delta
					else:
						_client_idle_time = 0.0
					# Reconcile stamina softly from Host snapshot while keeping 0ms local Jump/Dash response!
					if _remote_player_targets.has(p.player_id):
						var st := _remote_player_targets[p.player_id] as Dictionary
						if st.has("stam"):
							p.sync_remote_stamina(float(st["stam"]), bool(st.get("exh", false)))
						var hpos := st["pos"] as Vector3
						var hvel := st["vel_xz"] as Vector2
						var err_d := Vector2(hpos.x - p.global_position.x, hpos.z - p.global_position.z).length()
						if rules != null and rules.phase == MatchRules.Phase.SERVE and err_d > 1.85:
							p.global_position = hpos
						elif _client_idle_time > 0.45 and hvel.length_squared() < 0.09 and err_d > 2.2:
							p.global_position.x = lerpf(p.global_position.x, hpos.x, 1.0 - exp(-8.0 * delta))
							p.global_position.z = lerpf(p.global_position.z, hpos.z, 1.0 - exp(-8.0 * delta))
							p.clamp_to_court_bounds(mode, rules)
			elif _remote_player_targets.has(p.player_id):
				var st := _remote_player_targets[p.player_id] as Dictionary
				p.dash_cooldown = float(st.get("dash_cd", 0.0))
				p.apply_remote_snapshot(delta, st["pos"] as Vector3, st["vel_xz"] as Vector2, bool(st["grounded"]), shuttle)

		if mode != null and mode.is_doubles() and rules != null and rules.phase == MatchRules.Phase.RALLY and not freeze_for_point:
			_apply_client_doubles_separation()

		# 3. Predict shuttle smoothly on Client (visual-only, zero local scoring faults)
		shuttle.step_physics(delta, mode, rules)

	# 4. Send local input + authoritative local XZ position to Host!
	if _human_player != null and local_inp != null and _cin_stage != CinStage.CUTIN and _cin_stage != CinStage.WINDUP:
		if not freeze_for_point:
			local_inp.client_pos_xz = Vector2(_human_player.global_position.x, _human_player.global_position.z)
			local_inp.has_client_pos = true
		OnlineManager.send_local_input(local_inp, delta)


func _maybe_broadcast_snapshot(delta: float) -> void:
	_net_snap_accum += delta
	# Cloud TCP runs cleanly at 25Hz (zero tunnel bufferbloat); direct LAN UDP runs at 45Hz!
	var snap_interval := (1.0 / 25.0) if OnlineManager.transport == OnlineManager.Transport.CLOUD_WS else (1.0 / 45.0)
	if _net_snap_accum < snap_interval:
		return
	_net_snap_accum = 0.0
	var pl_list: Array = []
	for p: PlayerUnit in _players:
		var ack_t := OnlineManager.get_remote_applied_tick(int(_player_to_peer[p.player_id])) if _player_to_peer.has(p.player_id) else 0
		pl_list.append([p.player_id, p.global_position, p.vel_xz, p.is_grounded, p.dash_cooldown, ack_t, p.stamina, p.stamina_exhausted])
	var snap := {
		"s_pos": shuttle.global_position,
		"s_vel": shuttle.velocity,
		"s_act": shuttle.active_in_flight or shuttle.is_floor_grace,
		"s_toss": shuttle.is_serve_toss,
		"s_age": shuttle.flight_age,
		"s_seq": shuttle.shot_seq,
		"pl": pl_list,
		"chg": [_skill_charge[0], _skill_charge[1]],
		"rally": _rally_hits,
		"ph": int(rules.phase),
		"st": rules.serving_team,
		"sr": rules.serving_role,
		"rr": rules.receiving_role,
		"cside": [[int(rules.court_side[0][0]), int(rules.court_side[0][1])], [int(rules.court_side[1][0]), int(rules.court_side[1][1])]],
		"sf": rules.is_serve_flight,
		"lh": rules.last_hitter_team,
		"sc": [rules.scores[0], rules.scores[1]],
		"sets": [rules.sets[0], rules.sets[1]],
		"cs": rules.current_set,
	}
	OnlineManager.broadcast_world_snapshot(snap)


func _apply_doubles_separation() -> void:
	for t: int in [0, 1]:
		var roster: Array = _team_players[t]
		if roster.size() < 2:
			continue
		var p0 := roster[0] as PlayerUnit
		var p1 := roster[1] as PlayerUnit
		if p0 == null or p1 == null:
			continue
		if absf(p0.global_position.y - p1.global_position.y) >= 0.85:
			continue
		var d_xz := Vector2(p1.global_position.x - p0.global_position.x, p1.global_position.z - p0.global_position.z)
		var dist := d_xz.length()
		if dist >= DOUBLES_SEPARATION_DIST:
			continue
		var dir := (d_xz / dist) if dist > 0.001 else Vector2(1.0 if p1.role_index > p0.role_index else -1.0, 0.0)
		var push := dir * ((DOUBLES_SEPARATION_DIST - dist) * 0.42)
		p0.global_position.x -= push.x
		p0.global_position.z -= push.y
		p1.global_position.x += push.x
		p1.global_position.z += push.y
		p0.clamp_to_court_bounds(mode, rules)
		p1.clamp_to_court_bounds(mode, rules)


func _apply_client_doubles_separation() -> void:
	if _human_player == null:
		return
	var roster: Array = _team_players[_human_player.team]
	for mate_v in roster:
		var mate := mate_v as PlayerUnit
		if mate == null or mate == _human_player:
			continue
		if absf(_human_player.global_position.y - mate.global_position.y) >= 0.85:
			continue
		var d_xz := Vector2(_human_player.global_position.x - mate.global_position.x, _human_player.global_position.z - mate.global_position.z)
		var dist := d_xz.length()
		if dist >= DOUBLES_SEPARATION_DIST:
			continue
		var dir := (d_xz / dist) if dist > 0.001 else Vector2(1.0 if _human_player.role_index > mate.role_index else -1.0, 0.0)
		var push := dir * ((DOUBLES_SEPARATION_DIST - dist) * 0.42)
		_human_player.global_position.x += push.x
		_human_player.global_position.z += push.y
		_human_player.clamp_to_court_bounds(mode, rules)


func _typed_team(team: int) -> Array[PlayerUnit]:
	var list: Array[PlayerUnit] = []
	for p in _team_players[team]:
		list.append(p as PlayerUnit)
	return list


func _on_player_struck_shuttle(
	player: PlayerUnit,
	contact_pos: Vector3,
	new_vel: Vector3,
	shot_kind: StringName,
	drag_sc: float,
	is_jump_smash: bool,
	skill_id: StringName,
	curve_ax: float,
	phantom_brake_t: float,
	phantom_brake_d: float,
	is_perfect: bool,
	shot_tag: String,
	zigzag_flip_t: float,
	gravity_boost_t: float,
	gravity_boost_m: float
) -> void:
	var is_skill := skill_id != &""
	var was_returning_enemy_skill := (not is_skill) and shuttle.active_skill_id != &"" and rules.last_hitter_team != player.team

	if _is_online_host:
		OnlineManager.broadcast_event_struck({
			"pid": player.player_id,
			"cpos": contact_pos,
			"vel": new_vel,
			"kind": String(shot_kind),
			"drag": drag_sc,
			"js": is_jump_smash,
			"bh": player.is_swing_backhand(),
			"sk": String(skill_id),
			"cax": curve_ax,
			"pbt": phantom_brake_t,
			"pbd": phantom_brake_d,
			"perf": is_perfect,
			"tag": shot_tag,
			"zft": zigzag_flip_t,
			"gbt": gravity_boost_t,
			"gbm": gravity_boost_m,
			"ctr": was_returning_enemy_skill,
			"is_srv": rules.phase == MatchRules.Phase.SERVE,
			"s_seq": shuttle.shot_seq + 1,
		})

	_apply_struck_fx_and_rules(
		player, contact_pos, new_vel, shot_kind, drag_sc, is_jump_smash,
		skill_id, curve_ax, phantom_brake_t, phantom_brake_d,
		is_perfect, shot_tag, zigzag_flip_t, gravity_boost_t, gravity_boost_m,
		was_returning_enemy_skill, false
	)


func _apply_struck_fx_and_rules(
	player: PlayerUnit,
	contact_pos: Vector3,
	new_vel: Vector3,
	shot_kind: StringName,
	drag_sc: float,
	is_jump_smash: bool,
	skill_id: StringName,
	curve_ax: float,
	phantom_brake_t: float,
	phantom_brake_d: float,
	is_perfect: bool,
	shot_tag: String,
	zigzag_flip_t: float,
	gravity_boost_t: float,
	gravity_boost_m: float,
	was_returning_enemy_skill: bool,
	from_network_client: bool
) -> void:
	var is_skill := skill_id != &""
	var is_local_actor := player == _human_player
	_floor_grace_timer = 0.0
	shuttle.is_floor_grace = false

	if not is_skill:
		if _cin_stage != CinStage.NONE:
			_abort_cinematic()
			Engine.time_scale = 1.0
		if is_local_actor:
			_slowmo_real_timer = 0.0
			Engine.time_scale = 1.0
			camera_rig.set_smash_focus(false, Vector3.ZERO)

	var is_heavy := shot_kind == &"smash" or is_skill
	var fx_col := Color(1.0, 0.58, 0.12) if is_jump_smash else (Color(1.0, 0.80, 0.20) if is_heavy else (Color(0.20, 0.94, 0.72) if shot_kind == &"drop" else Color(0.94, 0.98, 1.0)))

	if is_skill:
		var sk := HeroSkillDB.get_skill_by_id(skill_id)
		var prim: Color = sk["primary_color"]
		var acc: Color = sk["accent_color"]
		var arc_origin := player.global_position + Vector3(0.0, 1.25, 0.0)
		SwingVFX.spawn_racket_arc(self, arc_origin, 0.0 if player.team == 0 else PI, prim, true, player.is_swing_backhand())
		SwingVFX.spawn_skill_explosion(self, contact_pos, new_vel, prim, acc)
		camera_rig.trigger_skill_impact(contact_pos, new_vel, player.team, 0.08)
		hud.hide_skill_cutin()
		hud.flash_impact(acc, 0.12, 0.10)
		hud.set_speedlines(0.0, prim)
		AudioManager.play_skill_impact(skill_id)
		_hitstop_timer = 0.055

		# Bespoke 3D World Mechanics & Status Effects for Every Hero Archetype!
		var opp_team := 1 - player.team
		var opp_half_z := -3.5 if player.team == 0 else 3.5
		if skill_id == &"glacier_freeze":
			# FROST YUKI: Freeze the ENTIRE opponent half-court + LOCK opponent Dash for 4.0s!
			_active_hazards.append(SkillDomainVFX.spawn_glacier_domain(self, opp_team, player.team, 6.0))
			hud.flash_toast("❄ LÃNH ĐỊA BĂNG PHONG · KHÓA DASH!", 1.55, acc)
			if not from_network_client:
				for opp: PlayerUnit in _typed_team(opp_team):
					opp.set_chill_slow(4.8)
					opp.set_dash_locked(4.0)
					SwingVFX.spawn_mirage_ring(self, opp.global_position + Vector3(0.0, 0.5, 0.0), prim, acc)
					if _is_online_host:
						OnlineManager.broadcast_event_chill_applied(opp.player_id, 4.8)
						OnlineManager.broadcast_event_status(opp.player_id, &"dash_lock", 4.0)
		elif skill_id == &"sakura_tempest":
			# SAKURA MEI: Open Swirling 3D Petal Time-Domain (Enemy -40% Time-Slow, Mei +14% Haste!)
			_active_hazards.append(SkillDomainVFX.spawn_sakura_domain(self, opp_team, player.team, 4.5))
			hud.flash_toast("🌸 THỜI GIAN NGƯNG ĐỌNG (-40%)!", 1.55, prim)
			player.set_haste(4.5)
			if _is_online_host:
				OnlineManager.broadcast_event_status(player.player_id, &"haste", 4.5)
			if not from_network_client:
				for opp: PlayerUnit in _typed_team(opp_team):
					opp.set_time_slow(3.6)
					SwingVFX.spawn_mirage_ring(self, opp.global_position + Vector3(0.0, 0.5, 0.0), prim, acc)
					if _is_online_host:
						OnlineManager.broadcast_event_status(opp.player_id, &"time_slow", 3.6)
		elif skill_id == &"phantom_mirage":
			# PHANTOM HANA: Spawn 2 Shadow Clones + 2 Holographic Decoy Shuttles flying to opposite corners (3 shuttles in air!)
			var rw := mode.get_rally_half_width()
			SkillDomainVFX.spawn_shadow_clone(self, player.global_position + Vector3(-1.15, 0.0, 0.15), prim, 1.55)
			SkillDomainVFX.spawn_shadow_clone(self, player.global_position + Vector3(1.15, 0.0, 0.15), acc, 1.55)
			SkillDomainVFX.spawn_decoy_shuttle(self, contact_pos, Vector3(-rw * 0.78, 0.15, opp_half_z * 1.45), 0.76)
			SkillDomainVFX.spawn_decoy_shuttle(self, contact_pos, Vector3(rw * 0.78, 0.15, opp_half_z * 1.35), 0.84)
			hud.flash_toast("👥 PHÂN THÂN 3 QUẢ CẦU!", 1.45, acc)
		elif skill_id == &"aero_cyclone":
			# STRIKER KAI: Summon a REAL 3D Spinning Wind Tornado pushing enemies sideways for 6.0s!
			var t_pos := Vector3(clampf(-player.global_position.x * 0.5, -1.5, 1.5), 0.02, opp_half_z)
			_active_hazards.append(SkillDomainVFX.spawn_tornado_vortex(self, t_pos, player.team, 6.0))
			hud.flash_toast("🌀 TRIỆU HỒI LỐC XOÁY 3D!", 1.45, acc)
		elif skill_id == &"venom_cobra":
			# VIPER JIN: Steal 25% Opponent Ultimate Energy + Siphon Orb + Spawn 6.5s Toxic Acid Pool!
			var opp_roster := _typed_team(opp_team)
			var opp_pos := (opp_roster[0].global_position) if not opp_roster.is_empty() else Vector3(0.0, 0.0, opp_half_z)
			SkillDomainVFX.spawn_energy_siphon(self, opp_pos, player.global_position)
			var pool_pos := Vector3(clampf(opp_pos.x, -2.0, 2.0), 0.03, clampf(opp_pos.z, -5.2 if opp_half_z < 0.0 else 1.8, -1.8 if opp_half_z < 0.0 else 5.2))
			_active_hazards.append(SkillDomainVFX.spawn_toxic_pool(self, pool_pos, player.team, 6.5))
			if not from_network_client:
				var stolen := minf(25.0, _skill_charge[opp_team])
				_skill_charge[opp_team] = maxf(0.0, _skill_charge[opp_team] - stolen)
				_add_skill_charge(player.team, maxf(18.0, stolen))
			hud.flash_toast("🐍 HÚT 25% NỘI NĂNG + VŨNG ĐỘC!", 1.55, prim)
		elif skill_id == &"solar_meteor":
			# SUNNY YUNA: Molten Lava Crater burning the enemy floor for 5.5s!
			var pred_l := ShuttleSolver.predict_landing(contact_pos, new_vel, mode, physics_tuning, drag_sc)
			var lp: Vector3 = pred_l["pos"]
			var rw_l := mode.get_rally_half_width() - 0.5
			lp.x = clampf(lp.x, -rw_l, rw_l)
			lp.z = clampf(lp.z, -5.8 if opp_half_z < 0.0 else 1.5, -1.5 if opp_half_z < 0.0 else 5.8)
			_active_hazards.append(SkillDomainVFX.spawn_lava_crater(self, lp, player.team, 5.5))
			hud.flash_toast("🔥 HỐ NHAM THẠCH RỰC LỬA!", 1.45, acc)
	else:
		var is_just_counter := shot_tag == "SMASH BLOCK!" or shot_tag == "PHẢN TẠT!"
		var is_warn_tag := shot_tag == "RƯỚN CỨU!" or shot_tag == "LỆCH LƯỚI!"
		var is_trick := absf(curve_ax) > 1.0 or phantom_brake_t > 0.0
		var strike_col := fx_col
		if is_just_counter:
			strike_col = Color(0.24, 1.0, 0.90) if shot_tag == "SMASH BLOCK!" else Color(0.28, 0.92, 1.0)
		elif is_warn_tag:
			strike_col = Color(1.0, 0.62, 0.40)
		elif shot_tag == "ĐẨY CẦU PHẲNG!" or shot_tag == "GIAO VẨY!":
			strike_col = Color(0.24, 0.90, 1.0)
		elif is_trick:
			if shot_kind == &"drop" and phantom_brake_t >= 0.0 and absf(curve_ax) >= 11.0:
				strike_col = Color(1.0, 0.78, 0.22) # GIẢ ĐẬP BỎ NHỎ! (Golden-amber smash glint)
			elif shot_kind == &"smash" or shot_kind == &"drive":
				strike_col = Color(0.74, 0.44, 1.0) # TRÁI TAY CHÉM CHÉO! (Electric violet)
			elif shot_kind == &"clear":
				strike_col = Color(0.22, 0.90, 1.0) # VẨY CẦU ĐÁNH LỪA! (Sky cyan)
			else:
				strike_col = Color(0.20, 0.98, 0.80) # CUỐN LƯỚI / BỎ NHỎ XOÁY! (Aqua mint)
		var arc_origin := player.global_position + Vector3(0.0, 1.18 if is_jump_smash else 1.04, 0.0)
		SwingVFX.spawn_racket_arc(self, arc_origin, 0.0 if player.team == 0 else PI, strike_col, is_heavy or is_just_counter, player.is_swing_backhand())
		SwingVFX.spawn_contact(self, contact_pos, new_vel, strike_col, is_heavy or is_just_counter, is_jump_smash)
		if is_trick or is_just_counter:
			SwingVFX.spawn_spin_swirl(self, contact_pos, new_vel)
		AudioManager.play_racket_hit(shot_kind, is_jump_smash, (is_perfect or is_trick) and (not is_warn_tag) and is_local_actor)
		if is_just_counter and is_local_actor:
			AudioManager.play_clutch_counter()

		if is_heavy:
			_hitstop_timer = 0.036 if is_jump_smash else 0.022
			camera_rig.add_shake(0.18 if is_jump_smash else 0.10, 0.32 if is_jump_smash else 0.14)
			court.trigger_smash_hype()
			court.trigger_arena_hype(Color(1.0, 0.45, 0.12), Color(1.0, 0.88, 0.24), 0.42)
		elif is_just_counter:
			_hitstop_timer = 0.022
			if is_local_actor:
				camera_rig.add_shake(0.10, 0.14)
				hud.flash_impact(strike_col, 0.16, 0.10)
		elif (is_perfect or is_trick) and (not is_warn_tag) and is_local_actor:
			camera_rig.add_shake(0.04, 0.06)

		if is_local_actor and shot_tag != "":
			if not is_warn_tag:
				_perfect_hits += 1
			var tag_col := strike_col if (is_trick or is_just_counter or is_warn_tag or shot_tag == "ĐẨY CẦU PHẲNG!" or shot_tag == "GIAO VẨY!") else (Color(1.0, 0.84, 0.20) if is_heavy else Color(0.32, 0.96, 1.0))
			hud.flash_timing_tag(shot_tag, tag_col)

	shuttle.global_position = contact_pos
	if practice_mode:
		shuttle.launch(new_vel, shot_kind, drag_sc, skill_id, curve_ax, phantom_brake_t, phantom_brake_d, zigzag_flip_t, gravity_boost_t, gravity_boost_m, is_perfect, shot_tag)
	elif rules.phase == MatchRules.Phase.SERVE:
		rules.on_serve_launched(player.team)
		court.set_serve_box_highlight(rules.serving_team == _local_team, rules.get_valid_serve_box() if rules.serving_team == _local_team else {}, {})
		if hud != null:
			hud.set_serve_controls_hint(false)
		shuttle.launch(new_vel, shot_kind, drag_sc, skill_id, curve_ax, phantom_brake_t, phantom_brake_d, zigzag_flip_t, gravity_boost_t, gravity_boost_m, is_perfect, shot_tag)
	else:
		rules.on_shuttle_hit(player.team)
		court.set_serve_box_highlight(false)
		shuttle.launch(new_vel, shot_kind, drag_sc, skill_id, curve_ax, phantom_brake_t, phantom_brake_d, zigzag_flip_t, gravity_boost_t, gravity_boost_m, is_perfect, shot_tag)

	GameBus.shuttle_hit.emit(shot_kind, contact_pos, is_local_actor)
	_rally_hits += 1
	_max_rally_hits = maxi(_max_rally_hits, _rally_hits)
	hud.update_rally_streak(_rally_hits)
	if _rally_hits >= 10:
		ProfileStore.unlock_achievement("rally_king")

	# Broadcast Smash Radar Speedometer (KM/H) + Live 3D Jumbo-Tron Callout!
	var kmh := _compute_radar_kmh(new_vel, shot_kind, is_jump_smash, is_skill, _cin_is_clash)
	_last_shot_kmh = kmh
	_last_point_was_skill = is_skill
	if is_heavy or kmh >= 240:
		var rad_col := (HeroSkillDB.get_skill_by_id(skill_id)["accent_color"] as Color) if is_skill else Color(1.0, 0.78, 0.20)
		hud.show_radar_speed(kmh, is_skill, rad_col)
		if kmh >= 320 or is_skill:
			_sync_jumbotron("⚡ %d KM/H!" % kmh, rad_col)
		if is_local_actor:
			_peak_speed_kmh = maxi(_peak_speed_kmh, kmh)
			ProfileStore.record_peak_speed(kmh)
		if not _is_dedicated_host and not is_skill:
			if kmh >= 400:
				_say_blv(&"smash_400", 2, "[%d KM/H]" % kmh)
			elif shot_tag == "NET KILL!":
				_say_blv(&"net_kill", 1)
			elif is_jump_smash and randf() < 0.65:
				_say_blv(&"smash", 1, "[%d KM/H]" % kmh)
	elif _rally_hits == 8 or _rally_hits == 13 or (_rally_hits >= 18 and _rally_hits % 6 == 0):
		_say_blv(&"rally", 2 if _rally_hits >= 12 else 1, "[%d CHẠM]" % _rally_hits)
	elif _rally_hits >= 6 and _rally_hits % 2 == 0:
		_sync_jumbotron("%d CHẠM LIÊN TIẾP 🔥" % _rally_hits, UIPalette.ACCENT_AMBER)
	elif not _is_dedicated_host and not is_skill and is_perfect:
		if shot_kind == &"drop" and randf() < 0.60:
			_say_blv(&"drop", 0)
	_cin_is_clash = false

	# Capture contact flash marker so Instant Replay reproduces exact racket impact burst!
	if not online_match and not practice_mode:
		_pending_replay_hit_fx = {
			"pos": contact_pos,
			"vel": new_vel,
			"col": (HeroSkillDB.get_skill_by_id(skill_id)["primary_color"] as Color) if is_skill else fx_col,
			"heavy": is_heavy,
			"js": is_jump_smash,
		}

	if not is_skill:
		# Competitive Esports Ultimate Economy (~2-3 tense rallies / 10-14 quality shots per Ultimate!)
		var gain := 35.0 if practice_mode else (11.5 if is_jump_smash else (8.5 if shot_kind == &"smash" else (7.0 if shot_kind == &"drop" else 5.5)))
		if is_perfect and not practice_mode:
			gain += 3.5
		if (shot_tag == "SMASH BLOCK!" or shot_tag == "PHẢN TẠT!") and not practice_mode:
			gain += 4.5
		if was_returning_enemy_skill:
			gain += 18.0
			if not from_network_client:
				player.refund_stamina(10.0)
			if is_local_actor:
				_clutch_counters += 1
				AudioManager.play_clutch_counter()
				hud.flash_toast("PHẢN ĐÒN ĐỈNH CAO!", 1.15, Color(0.24, 0.96, 1.0))
				hud.flash_impact(Color(0.24, 0.96, 1.0), 0.28, 0.18)
				ProfileStore.unlock_achievement("clutch_hero")
				_say_blv(&"clutch", 2)
		if not from_network_client:
			_add_skill_charge(player.team, gain)

	if is_local_actor:
		if is_heavy:
			_smashes_count += 1
		ProfileStore.record_shot(shot_kind)
		if is_heavy and UserSettings.haptics_enabled:
			Input.vibrate_handheld(45 if is_skill else (32 if is_jump_smash else 18))


func _on_shuttle_grounded(ground_pos: Vector3, hit_net: bool) -> void:
	# Bounded Host-side Floor-Grace Lag Compensation: when a shuttle lands on a high-RTT remote human's half,
	# give their already-clicked rescue swing up to ~110ms to arrive before locking the point!
	if _is_online_host and not practice_mode and rules.phase == MatchRules.Phase.RALLY:
		var land_team := 0 if ground_pos.z >= 0.0 else 1
		if land_team != rules.last_hitter_team:
			var max_ow := 0.0
			for p: PlayerUnit in _typed_team(land_team):
				if _player_to_peer.has(p.player_id) and p != _human_player:
					var d_g := Vector2(p.global_position.x - ground_pos.x, p.global_position.z - ground_pos.z).length()
					if d_g <= 4.4:
						max_ow = maxf(max_ow, OnlineManager.get_peer_one_way_sec(int(_player_to_peer[p.player_id])))
			if max_ow > 0.04:
				_floor_grace_timer = clampf(max_ow * 0.80, 0.04, 0.12)
				_floor_grace_pos = ground_pos
				_floor_grace_hit_net = hit_net
				shuttle.is_floor_grace = true
				return
	_finalize_shuttle_grounded(ground_pos, hit_net)


func _finalize_shuttle_grounded(ground_pos: Vector3, hit_net: bool) -> void:
	_floor_grace_timer = 0.0
	shuttle.is_floor_grace = false
	court.set_serve_box_highlight(false)
	var was_skill := shuttle.active_skill_id != &""
	var prev_skill_id := shuttle.active_skill_id
	if _cin_stage != CinStage.NONE:
		_abort_cinematic()
		Engine.time_scale = 1.0

	if was_skill:
		var sk := HeroSkillDB.get_skill_by_id(prev_skill_id)
		var sk_col := sk["primary_color"] as Color
		SwingVFX.spawn_floor_slam(self, ground_pos, sk_col)
		SwingVFX.spawn_court_scorch(self, ground_pos, sk_col)
		camera_rig.add_shake(0.36, 0.42)
	elif shuttle.last_shot_kind == &"smash":
		SwingVFX.spawn_floor_slam(self, ground_pos, Color(1.0, 0.48, 0.12))
		SwingVFX.spawn_court_scorch(self, ground_pos, Color(1.0, 0.56, 0.18))
	else:
		ImpactVFX.spawn(self, ground_pos + Vector3(0.0, 0.08, 0.0), Color(1.0, 0.92, 0.72), false)

	if practice_mode:
		_rally_hits = 0
		hud.update_rally_streak(0)
		_practice_feed_timer = 0.85
		return

	if rules.phase == MatchRules.Phase.SERVE:
		_setup_serve_positions()
		return

	rules.on_shuttle_grounded(ground_pos, hit_net)
	_handle_post_point_rules()


func _handle_post_point_rules() -> void:
	if _is_online_host:
		OnlineManager.broadcast_event_point_scored({
			"winner": rules.last_point_winner,
			"reason": rules.last_point_reason,
			"scores": [rules.scores[0], rules.scores[1]],
			"sets": [rules.sets[0], rules.sets[1]],
			"cur_set": rules.current_set,
			"phase": int(rules.phase),
			"srv_team": rules.serving_team,
			"srv_role": rules.serving_role,
			"rec_role": rules.receiving_role,
			"cside": [[int(rules.court_side[0][0]), int(rules.court_side[0][1])], [int(rules.court_side[1][0]), int(rules.court_side[1][1])]],
		})
	_apply_post_point_visuals_and_rewards()


func _apply_post_point_visuals_and_rewards() -> void:
	_set_focus_mode(false)
	hud.update_scoreboard(rules, _local_team)
	hud.update_rally_streak(0)
	_refresh_drama_and_jumbotron(rules.last_point_reason, UIPalette.ACCENT_MINT if rules.last_point_winner == _local_team else UIPalette.ACCENT_CORAL)
	GameBus.point_scored.emit(rules.last_point_winner, rules.last_point_reason)

	for p: PlayerUnit in _players:
		p.set_point_emote(p.team == rules.last_point_winner)

	if not _is_online_client:
		# Subtle competitive comeback curve: +4% for point winner, +6% for point loser
		var w_team := rules.last_point_winner
		_add_skill_charge(w_team, 4.0)
		_add_skill_charge(1 - w_team, 6.0)

	var local_won_pt := rules.last_point_winner == _local_team
	var col := UIPalette.ACCENT_MINT if local_won_pt else UIPalette.ACCENT_CORAL
	court.trigger_arena_hype(col, Color.WHITE, 0.80)

	# Live BWF Official Umpire 3D Hand Signal + Voice Callout + Vietnamese Commentator Reaction!
	if not _is_dedicated_host:
		_announce_post_point_broadcast()
	_prev_serving_team = rules.serving_team

	if rules.phase == MatchRules.Phase.MATCH_OVER:
		var win_roster: Array = _team_players[rules.last_point_winner]
		if not win_roster.is_empty():
			camera_rig.start_victory_orbit(win_roster[0] as PlayerUnit, rules.last_point_winner)
		var human_won := rules.last_point_winner == _local_team
		if human_won:
			court.trigger_point_cheer(_local_team, true)
			AudioManager.play_victory_cheer(true)

		var my_score := rules.scores[_local_team]
		var opp_score := rules.scores[1 - _local_team]
		var my_sets := rules.sets[_local_team]
		var opp_sets := rules.sets[1 - _local_team]

		var is_ranked_match := online_match and bool(online_config.get("is_ranked", false)) and mode != null and (mode.mode_id == &"1v1" or mode.mode_id == &"2v2")
		var mmr_key := "mmr_2v2" if (mode != null and mode.mode_id == &"2v2") else "mmr"
		var mmr_before := int(ProfileStore.data.get(mmr_key, 1000))
		var mmr_delta := (25 if human_won else -15) if (is_ranked_match and ProfileStore.is_logged_in) else 0
		var mmr_after := maxi(0, mmr_before + mmr_delta)

		var tour_res := {}
		if not _match_recorded and not _is_dedicated_host and not _is_spectator:
			_match_recorded = true
			var m_tok := str(online_config.get("match_token", "")) if online_match else ""
			ProfileStore.record_match_result(String(mode.mode_id), str(court_cfg.get("id", "indoor_maple")), my_score, opp_score, human_won, is_ranked_match, m_tok)
			if not tournament_config.is_empty():
				tour_res = TournamentManager.report_player_match_result(human_won, my_score, opp_score)

		var econ: Dictionary = CatalogDB.economy if CatalogDB != null else {}
		var base_coins: int
		var base_xp: int
		if is_ranked_match:
			base_coins = int(econ.get("ranked_win_coins", 100) if human_won else econ.get("ranked_loss_coins", 35))
			base_xp = int(econ.get("ranked_win_xp", 120) if human_won else econ.get("ranked_loss_xp", 45))
		else:
			base_coins = int(econ.get("casual_win_coins", 75) if human_won else econ.get("casual_loss_coins", 25))
			base_xp = int(econ.get("casual_win_xp", 95) if human_won else econ.get("casual_loss_xp", 35))
		var coins_gain := base_coins + int(tour_res.get("coins_bonus", 0))
		var xp_gain := base_xp + int(tour_res.get("xp_bonus", 0))
		var win_name := _online_n0 if rules.last_point_winner == 0 else _online_n1
		hud.show_match_result({
			"won": human_won,
			"sets_home": my_sets,
			"sets_away": opp_sets,
			"score_home": my_score,
			"score_away": opp_score,
			"smashes": _smashes_count,
			"perfects": _perfect_hits,
			"max_rally": _max_rally_hits,
			"skills": _skills_used,
			"peak_speed": _peak_speed_kmh,
			"coins_gain": coins_gain,
			"xp_gain": xp_gain,
			"is_tournament": not tournament_config.is_empty(),
			"is_champion": bool(tour_res.get("champion", false)),
			"is_online": online_match,
			"is_spectator": _is_spectator,
			"winner_name": win_name,
			"is_ranked": is_ranked_match and ProfileStore.is_logged_in,
			"mmr_delta": mmr_delta,
			"mmr_after": mmr_after,
		})
	elif rules.phase == MatchRules.Phase.SET_OVER:
		var win_roster: Array = _team_players[rules.last_point_winner]
		if not win_roster.is_empty():
			camera_rig.start_victory_orbit(win_roster[0] as PlayerUnit, rules.last_point_winner)
		if local_won_pt:
			court.trigger_point_cheer(_local_team, false)
			AudioManager.play_victory_cheer(false)
		var set_msg := ("THẮNG SET %d!" if local_won_pt else "THUA SET %d") % rules.current_set
		hud.flash_toast(set_msg, 1.8, col)
	else:
		hud.flash_toast(rules.last_point_reason, 0.95, col)
		_points_since_replay += 1
		# Rare, Earned Broadcast Replay ONLY on true epic kills (Ultimate Kill or Monster >=428 KM/H) with >=3-point cooldown!
		if UserSettings.auto_replay_enabled and not online_match and not practice_mode and _points_since_replay >= 3 and _replay_count >= 36 and (_last_point_was_skill or _last_shot_kmh >= 428):
			_points_since_replay = 0
			_pending_replay_timer = 0.72
			_pending_replay_team = rules.last_point_winner
			_pending_replay_kmh = _last_shot_kmh
	_last_point_was_skill = false
	_last_shot_kmh = 0


func _compute_radar_kmh(vel: Vector3, shot_kind: StringName, is_jump: bool, is_skill: bool, is_clash: bool) -> int:
	var spd := vel.length()
	var base := int(round(spd * 14.5))
	if is_skill:
		base = clampi(int(round(spd * 18.2)) + (36 if is_clash else 0), 405, 492)
	elif is_jump and shot_kind == &"smash":
		base = clampi(int(round(spd * 16.5)), 318, 412)
	elif shot_kind == &"smash":
		base = clampi(int(round(spd * 15.0)), 240, 336)
	else:
		base = clampi(base, 110, 245)
	return base


func _set_focus_mode(active: bool) -> void:
	if _focus_active == active:
		return
	_focus_active = active
	if _human_player != null:
		_human_player.set_focus_boost(active)
	if hud != null:
		hud.set_zone_focus_visual(active)
	if not active and _cin_stage == CinStage.NONE and _slowmo_real_timer <= 0.0:
		Engine.time_scale = 1.0


func _refresh_drama_and_jumbotron(banner_text: String = "", accent_col: Color = Color(0.24, 0.94, 1.0)) -> void:
	if rules == null:
		return
	var drama := rules.get_drama_state()
	var d_kind: StringName = drama["kind"]
	var d_lbl: String = str(drama["label"])
	if court != null:
		court.set_drama_lighting(d_kind)
	if d_kind != &"none" and d_lbl != "":
		var d_col := UIPalette.ACCENT_AMBER if d_kind == &"match_point" else (UIPalette.ACCENT_CORAL if d_kind == &"set_point" else UIPalette.ACCENT_CYAN)
		hud.set_drama_badge(d_lbl, d_col)
		if banner_text == "":
			banner_text = d_lbl
			accent_col = d_col
		if d_kind == &"match_point":
			court.trigger_arena_hype(UIPalette.ACCENT_AMBER, Color.WHITE, 1.4)
	else:
		hud.set_drama_badge("")
	_sync_jumbotron(banner_text, accent_col)


func _sync_jumbotron(banner_text: String = "", accent_col: Color = Color(0.24, 0.94, 1.0)) -> void:
	if court == null or rules == null:
		return
	var my_idx := clampi(_local_team, 0, 1)
	var opp_idx := 1 - my_idx
	var c_name := str(court_cfg.get("display_name", "BADMINTON PRO ARENA")).to_upper()
	var sub := "SET %d (%d-%d)  •  %s" % [rules.current_set, rules.sets[my_idx], rules.sets[opp_idx], c_name]
	court.update_jumbotron(rules.scores[my_idx], rules.scores[opp_idx], sub, banner_text, accent_col)


func _trigger_vs_intro() -> void:
	if _is_dedicated_host or _team_players[0].is_empty() or _team_players[1].is_empty():
		return
	var my_roster: Array = _team_players[_local_team]
	var opp_roster: Array = _team_players[1 - _local_team]
	if my_roster.is_empty() or opp_roster.is_empty():
		return
	var left_p := my_roster[0] as PlayerUnit
	var right_p := opp_roster[0] as PlayerUnit
	var left_name := str(ProfileStore.data.get("display_name", "BẠN"))
	var right_name := str(right_p.get_hero_skill_cfg().get("hero_name", "ĐỐI THỦ"))
	if online_match:
		var lp := OnlineManager.find_peer_for_slot(_local_team, 0)
		var lp2 := OnlineManager.find_peer_for_slot(_local_team, 1)
		var rp := OnlineManager.find_peer_for_slot(1 - _local_team, 0)
		if not lp.is_empty():
			left_name = str(lp.get("name", left_name))
		if mode != null and mode.mode_id == &"2v2_coop":
			if not lp2.is_empty():
				left_name = "%s & %s" % [left_name, str(lp2.get("name", "ĐỒNG ĐỘI"))]
			right_name = "2 MÁY"
		elif not rp.is_empty():
			right_name = str(rp.get("name", right_name))
	elif not tournament_config.is_empty():
		right_name = str(tournament_config.get("opponent_name", right_name))
	var c_name := str(court_cfg.get("display_name", "ARENA"))
	var is_ranked_intro := online_match and bool(online_config.get("is_ranked", false)) and mode != null and mode.mode_id != &"2v2_coop"
	var sub_tag := ("CO-OP 2P vs 2 MÁY" if (mode != null and mode.mode_id == &"2v2_coop") else ("🏆 ĐẤU XẾP HẠNG • 60Hz" if is_ranked_intro else "🎮 ĐẤU THƯỜNG • 60Hz")) if online_match else (str(tournament_config.get("round_name", "CÚP GRAND SLAM")) if not tournament_config.is_empty() else ("ĐẤU ĐÔI 2v2" if mode.is_doubles() else "ĐẤU ĐƠN 1v1"))
	hud.show_vs_intro(left_p.get_hero_skill_cfg(), right_p.get_hero_skill_cfg(), left_name, right_name, "%s  •  %s" % [c_name, sub_tag], 1.65)
	camera_rig.start_vs_intro(1.50)


func _clear_replay_ring() -> void:
	_replay_ring.clear()
	_replay_write = 0
	_replay_count = 0
	_replay_buf.clear()


func _record_replay_frame() -> void:
	var pl_snap: Array = []
	for p: PlayerUnit in _players:
		pl_snap.append(p.capture_replay_state())
	var frame_data := {
		"s_pos": shuttle.global_position,
		"s_vel": shuttle.velocity,
		"s_act": shuttle.active_in_flight,
		"s_kind": shuttle.last_shot_kind,
		"s_sk": shuttle.active_skill_id,
		"pl": pl_snap,
	}
	if not _pending_replay_hit_fx.is_empty():
		frame_data["hit_fx"] = _pending_replay_hit_fx
		_pending_replay_hit_fx = {}
	if _replay_ring.size() < REPLAY_MAX_FRAMES:
		_replay_ring.append(frame_data)
		_replay_count = _replay_ring.size()
		_replay_write = _replay_count % REPLAY_MAX_FRAMES
	else:
		_replay_ring[_replay_write] = frame_data
		_replay_write = (_replay_write + 1) % REPLAY_MAX_FRAMES
		_replay_count = REPLAY_MAX_FRAMES


func _start_instant_replay(focus_team: int, kmh: int) -> void:
	_pending_replay_timer = 0.0
	if _replay_count < 24:
		return
	# Linearize the final ~1.55 seconds (92 frames) from O(1) circular ring buffer!
	var keep := mini(_replay_count, 92)
	var start_idx := (_replay_write - keep + REPLAY_MAX_FRAMES) % REPLAY_MAX_FRAMES if _replay_ring.size() == REPLAY_MAX_FRAMES else maxi(0, _replay_count - keep)
	_replay_buf.clear()
	for i: int in range(keep):
		_replay_buf.append(_replay_ring[(start_idx + i) % _replay_ring.size()])
	for p: PlayerUnit in _players:
		p.clear_combat_statuses()
	_replay_playing = true
	_replay_cursor = 0.0
	_replay_last_idx = -1
	_replay_speed_kmh = kmh
	shuttle.begin_replay_playback()
	hud.flash_impact(Color(0.95, 0.98, 1.0), 0.28, 0.14)
	hud.set_replay_overlay(true, kmh)
	camera_rig.start_instant_replay(focus_team)
	# Keep replays fresh & cinematic: only 45% trigger a short rotating co-caster remark (NEVER repeating!)
	if randf() < 0.45:
		_say_blv(&"replay", 1)


func _call_umpire(voice_key: StringName, badge_text: String, hand_signal: StringName, team: int = 0, accent_col: Color = Color(1.0, 0.86, 0.28)) -> void:
	if court != null:
		court.trigger_umpire_signal(hand_signal, team, 1.85)
	if hud != null:
		hud.show_umpire_call(badge_text, accent_col)
	if voice_key != &"":
		AudioManager.play_umpire_voice(voice_key)


func _say_blv(pool_id: StringName, priority: int = 1, custom_prefix: String = "") -> void:
	if practice_mode or _is_dedicated_host:
		return
	AudioManager.play_commentator_pool(pool_id, priority, 2800, custom_prefix)


func _on_commentator_line_started(speaker: String, is_female: bool, subtitle: String, hype: bool, duration: float) -> void:
	if hud != null:
		hud.show_commentary(subtitle, hype, duration, speaker, is_female)


func _announce_post_point_broadcast() -> void:
	var w := rules.last_point_winner
	var r := rules.last_point_reason
	var srv_changed := rules.serving_team != _prev_serving_team
	var my_s := rules.scores[_local_team]
	var op_s := rules.scores[1 - _local_team]

	if rules.phase == MatchRules.Phase.MATCH_OVER:
		_call_umpire(&"ump_game_match", "GAME, SET & MATCH!", &"match_over", w, UIPalette.ACCENT_AMBER)
		_say_blv(&"match_win", 3)
		return
	if rules.phase == MatchRules.Phase.SET_OVER:
		_call_umpire(&"ump_game_set", "GAME — SET %d!" % rules.current_set, &"point", w, UIPalette.ACCENT_AMBER)
		_say_blv(&"set_win", 3)
		return

	# Classify official BWF Umpire hand signal & callout!
	if r == "OUT" or r == "OUT (ĐÔI)":
		_call_umpire(&"ump_out", "OUT!  (%d - %d)" % [my_s, op_s], &"out", w, UIPalette.ACCENT_CORAL)
		if randf() < 0.72:
			_say_blv(&"out", 1)
	elif r == "NGẮN!":
		_call_umpire(&"ump_fault_short", "FAULT! SHORT SERVE!", &"fault", w, UIPalette.ACCENT_CORAL)
	elif r == "SAI Ô GIAO":
		_call_umpire(&"ump_fault_box", "FAULT! WRONG COURT!", &"fault", w, UIPalette.ACCENT_CORAL)
	elif r == "DƯỚI LƯỚI":
		_call_umpire(&"ump_fault_under", "FAULT! UNDER NET!", &"fault", w, UIPalette.ACCENT_CORAL)
	elif r == "LƯỚI":
		_call_umpire(&"ump_fault_net", "FAULT! NET!", &"fault", w, UIPalette.ACCENT_CORAL)
		if randf() < 0.72:
			_say_blv(&"miss", 1)
	elif r == "ACE +1":
		_call_umpire(&"", "ACE!  (%d - %d)" % [my_s, op_s], &"point", w, UIPalette.ACCENT_MINT)
		_say_blv(&"ace", 2)
	else:
		var drama := rules.get_drama_state()
		var dk: StringName = drama["kind"]
		var dkey := "%s_%d_%d" % [String(dk), rules.scores[0], rules.scores[1]]
		if dk == &"match_point" and dkey != _last_drama_announced:
			_last_drama_announced = dkey
			_call_umpire(&"ump_match_point", "MATCH POINT!  (%d - %d)" % [my_s, op_s], &"point", w, UIPalette.ACCENT_AMBER)
			_say_blv(&"match_point", 3)
		elif dk == &"set_point" and dkey != _last_drama_announced:
			_last_drama_announced = dkey
			_call_umpire(&"ump_set_point", "GAME POINT!  (%d - %d)" % [my_s, op_s], &"point", w, UIPalette.ACCENT_AMBER)
			_say_blv(&"set_point", 2)
		elif dk == &"deuce" and dkey != _last_drama_announced:
			_last_drama_announced = dkey
			_call_umpire(&"ump_deuce", "DEUCE!  (%d - %d)" % [my_s, op_s], &"point", w, UIPalette.ACCENT_CYAN)
			_say_blv(&"deuce", 2)
		elif srv_changed:
			_call_umpire(&"ump_service_over", "SERVICE OVER!  (%d - %d)" % [my_s, op_s], &"point", w, UIPalette.ACCENT_CYAN)
		else:
			_call_umpire(&"", "POINT!  (%d - %d)" % [my_s, op_s], &"point", w, UIPalette.ACCENT_MINT if w == _local_team else UIPalette.ACCENT_CORAL)


func _step_instant_replay(real_dt: float) -> void:
	# Play 60Hz ring buffer at crisp 0.48x broadcast slow-motion with exact swings, vector trail & contact flash!
	_replay_cursor += real_dt * 60.0 * 0.48
	var idx := int(_replay_cursor)
	if idx >= _replay_buf.size():
		_stop_instant_replay()
		return
	var f := _replay_buf[idx]
	shuttle.set_replay_pose(f["s_pos"] as Vector3, f["s_vel"] as Vector3, f.get("s_kind", &"clear") as StringName, f.get("s_sk", &"") as StringName)
	# Replay exact impact burst once when crossing the recorded strike frame!
	if idx != _replay_last_idx and f.has("hit_fx"):
		var fx := f["hit_fx"] as Dictionary
		SwingVFX.spawn_contact(self, fx["pos"] as Vector3, fx["vel"] as Vector3, fx["col"] as Color, bool(fx["heavy"]), bool(fx["js"]))
	_replay_last_idx = idx
	var pl_list: Array = f["pl"]
	for item in pl_list:
		var st := item as Dictionary
		var pid := int(st["id"])
		var p: PlayerUnit = _players_by_id.get(pid, null)
		if p != null:
			p.apply_replay_state(st, real_dt * 0.48, shuttle)


func _stop_instant_replay() -> void:
	_pending_replay_timer = 0.0
	if not _replay_playing:
		return
	_replay_playing = false
	_replay_last_idx = -1
	_clear_replay_ring()
	hud.set_replay_overlay(false)
	camera_rig.end_cinematic()
	if rules != null and (rules.phase == MatchRules.Phase.POINT_SCORED or rules.phase == MatchRules.Phase.SET_OVER):
		# Immediately proceed to next serve right after replay ends (zero dead awkward wait!)
		rules.phase_timer = 0.05


# ------------------------------------------------------------------------------
# ONLINE CLIENT NETWORK EVENT RECEIVERS
# ------------------------------------------------------------------------------

func _on_net_world_snapshot(snap: Dictionary) -> void:
	if not _is_online_client:
		return
	shuttle.apply_remote_snapshot(
		snap["s_pos"] as Vector3,
		snap["s_vel"] as Vector3,
		bool(snap["s_act"]),
		bool(snap["s_toss"]),
		float(snap["s_age"]),
		int(snap.get("s_seq", -1))
	)
	var pl_list: Array = snap.get("pl", [])
	for item in pl_list:
		var arr := item as Array
		if arr.size() >= 5:
			var pid := int(arr[0])
			var ack_t := int(arr[5]) if arr.size() >= 6 else 0
			var stam_v := float(arr[6]) if arr.size() >= 7 else 100.0
			var exh_v := bool(arr[7]) if arr.size() >= 8 else false
			_remote_player_targets[pid] = {
				"pos": arr[1] as Vector3,
				"vel_xz": arr[2] as Vector2,
				"grounded": bool(arr[3]),
				"dash_cd": float(arr[4]),
				"ack_tick": ack_t,
				"stam": stam_v,
				"exh": exh_v,
			}
	var chg: Array = snap.get("chg", [0.0, 0.0])
	if chg.size() >= 2:
		var prev_my := _skill_charge[_local_team]
		_skill_charge[0] = float(chg[0])
		_skill_charge[1] = float(chg[1])
		_sync_skill_gauges()
		if prev_my < 100.0 and _skill_charge[_local_team] >= 100.0 and _human_player != null:
			var sk := _human_player.get_hero_skill_cfg()
			AudioManager.play_skill_ready()
			var q_suf := "" if PlatformProfile.is_mobile() else " [Q]"
			hud.flash_toast("%s SẴN SÀNG!%s" % [str(sk["badge"]), q_suf], 1.35, sk["accent_color"] as Color)
	if snap.has("rally"):
		var rh := int(snap["rally"])
		if rh != _rally_hits:
			_rally_hits = rh
			hud.update_rally_streak(_rally_hits)
	# Self-healing MatchRules sync: guarantees Client NEVER gets stuck in stale SERVE/RALLY state even on slow load!
	if snap.has("ph") and rules != null:
		var host_ph := int(snap["ph"]) as MatchRules.Phase
		var host_st := int(snap.get("st", rules.serving_team))
		var host_sr := int(snap.get("sr", rules.serving_role))
		var host_rr := int(snap.get("rr", rules.receiving_role))
		var host_cside: Array = snap.get("cside", [])
		var cside_changed := false
		if host_cside.size() >= 2 and host_cside[0] is Array and host_cside[1] is Array:
			cside_changed = int((host_cside[0] as Array)[0]) != int(rules.court_side[0][0]) or int((host_cside[1] as Array)[0]) != int(rules.court_side[1][0])
		var phase_changed := (host_ph != rules.phase) or (host_st != rules.serving_team) or (host_sr != rules.serving_role) or (host_rr != rules.receiving_role) or cside_changed
		rules.sync_doubles_sides_from_host(host_st, host_sr, host_rr, host_cside)
		rules.is_serve_flight = bool(snap.get("sf", rules.is_serve_flight))
		rules.last_hitter_team = int(snap.get("lh", rules.last_hitter_team))
		var sc: Array = snap.get("sc", [])
		var st_arr: Array = snap.get("sets", [])
		var score_changed := false
		if sc.size() >= 2 and (rules.scores[0] != int(sc[0]) or rules.scores[1] != int(sc[1])):
			rules.scores[0] = int(sc[0])
			rules.scores[1] = int(sc[1])
			score_changed = true
		if st_arr.size() >= 2 and (rules.sets[0] != int(st_arr[0]) or rules.sets[1] != int(st_arr[1])):
			rules.sets[0] = int(st_arr[0])
			rules.sets[1] = int(st_arr[1])
			score_changed = true
		rules.current_set = int(snap.get("cs", rules.current_set))
		if phase_changed:
			rules.phase = host_ph
			if host_ph == MatchRules.Phase.SERVE:
				var target_box := rules.get_valid_serve_box() if rules.serving_team == _local_team else {}
				var stand_box := rules.get_player_serve_box(_human_player.team, _human_player.role_index, 0.0) if _human_player != null else {}
				court.set_serve_box_highlight(true, target_box, stand_box)
				if hud != null:
					hud.set_serve_controls_hint(_get_server() == _human_player)
			elif host_ph == MatchRules.Phase.RALLY and not rules.is_serve_flight:
				court.set_serve_box_highlight(false)
				if hud != null:
					hud.set_serve_controls_hint(false)
		if score_changed or phase_changed:
			hud.update_scoreboard(rules, _local_team)


func _on_net_event_struck(data: Dictionary) -> void:
	if not _is_online_client:
		return
	var pid := int(data.get("pid", 0))
	var p: PlayerUnit = _players_by_id.get(pid, null)
	if p == null:
		return
	var kind := StringName(str(data.get("kind", "clear")))
	var sk := StringName(str(data.get("sk", "")))
	var is_js := bool(data.get("js", false))
	var is_bh := bool(data.get("bh", false))
	if bool(data.get("is_srv", false)):
		rules.phase = MatchRules.Phase.SERVE
	if sk != &"" and (_cin_stage == CinStage.CUTIN or _cin_stage == CinStage.WINDUP):
		# Keep Client camera synchronized cleanly on Host's exact impact beat (never rewind into WINDUP!)
		_cin_stage = CinStage.IMPACT
		_cin_duration = 0.08
		_cin_timer = 0.08
		Engine.time_scale = 0.35
	p.trigger_remote_swing_visual(kind, is_js, is_bh, sk)
	_apply_struck_fx_and_rules(
		p,
		data["cpos"] as Vector3,
		data["vel"] as Vector3,
		kind,
		float(data.get("drag", 1.0)),
		is_js,
		sk,
		float(data.get("cax", 0.0)),
		float(data.get("pbt", -1.0)),
		float(data.get("pbd", 1.0)),
		bool(data.get("perf", false)),
		str(data.get("tag", "")),
		float(data.get("zft", -1.0)),
		float(data.get("gbt", -1.0)),
		float(data.get("gbm", 1.0)),
		bool(data.get("ctr", false)),
		true
	)
	if data.has("s_seq"):
		shuttle.shot_seq = maxi(shuttle.shot_seq, int(data["s_seq"]))
	# Fast-forward newly launched shuttle slightly on Client to compensate Host->Client transit lag!
	if sk == &"":
		var mult := 0.62 if bool(data.get("is_srv", false)) else 0.75
		var lead := OnlineManager.get_client_lead_sec() * mult
		if lead > 0.02:
			shuttle.advance_visual_lead(lead, mode, rules)


func _on_net_event_skill_triggered(player_id: int, skill_id: StringName, aim_world: Vector2, has_aim: bool) -> void:
	if not _is_online_client:
		return
	var p: PlayerUnit = _players_by_id.get(player_id, null)
	if p == null:
		return
	var sk := HeroSkillDB.get_skill_by_id(skill_id)
	_start_skill_cinematic(p, sk, aim_world, has_aim)


func _on_net_event_player_fx(player_id: int, fx_kind: StringName, pos: Vector3, dir: Vector3, extra: bool) -> void:
	if not _is_online_client:
		return
	# Skip duplicate echo for local player's predicted Jump & Dash (already played instantly on frame 0!)
	if _human_player != null and player_id == _human_player.player_id and (fx_kind == &"dash" or fx_kind == &"jump"):
		return
	var p: PlayerUnit = _players_by_id.get(player_id, null)
	var dust_c := _get_court_dust_color()
	match fx_kind:
		&"jump_smash":
			SwingVFX.spawn_jump_takeoff(self, pos, Color(1.0, 0.68, 0.16))
			SwingVFX.spawn_dust_puff(self, pos, Vector3.ZERO, dust_c)
			AudioManager.play_jump(true)
		&"jump":
			SwingVFX.spawn_jump_takeoff(self, pos, Color(1.0, 0.68, 0.16) if extra else Color(0.86, 0.94, 1.0))
			SwingVFX.spawn_dust_puff(self, pos, Vector3.ZERO, dust_c)
			AudioManager.play_jump(extra)
		&"dash":
			SwingVFX.spawn_dust_puff(self, pos, dir, dust_c)
			SwingVFX.spawn_jump_takeoff(self, pos, Color(0.28, 0.92, 1.0))
			AudioManager.play_dash()
		&"whiff":
			if p != null:
				SwingVFX.spawn_racket_arc(self, pos + Vector3(0.0, 1.05, 0.0), 0.0 if p.team == 0 else PI, Color(0.82, 0.90, 0.98), false, extra)
			AudioManager.play(&"jump_whoosh", -6.5, 1.25)


func _on_net_event_net_clipped(pos: Vector3, intensity: float, kind: StringName) -> void:
	if not _is_online_client:
		return
	_apply_net_clipped_visual(pos, intensity, kind)


func _on_net_event_point_scored(data: Dictionary) -> void:
	if not _is_online_client:
		return
	if _cin_stage != CinStage.NONE:
		_abort_cinematic()
		Engine.time_scale = 1.0
	rules.last_point_winner = int(data.get("winner", 0))
	rules.last_point_reason = str(data.get("reason", "GHI ĐIỂM"))
	var sc: Array = data.get("scores", [0, 0])
	var st: Array = data.get("sets", [0, 0])
	rules.scores[0] = int(sc[0])
	rules.scores[1] = int(sc[1])
	rules.sets[0] = int(st[0])
	rules.sets[1] = int(st[1])
	rules.current_set = int(data.get("cur_set", 1))
	rules.phase = int(data.get("phase", MatchRules.Phase.POINT_SCORED)) as MatchRules.Phase
	_prev_serving_team = rules.serving_team
	rules.sync_doubles_sides_from_host(
		int(data.get("srv_team", 0)),
		int(data.get("srv_role", 0)),
		int(data.get("rec_role", rules.receiving_role)),
		data.get("cside", rules.court_side)
	)
	_apply_post_point_visuals_and_rewards()


func _on_net_event_serve_reset(data: Dictionary) -> void:
	if not _is_online_client:
		return
	var sc: Array = data.get("scores", [0, 0])
	var st: Array = data.get("sets", [0, 0])
	rules.scores[0] = int(sc[0])
	rules.scores[1] = int(sc[1])
	rules.sets[0] = int(st[0])
	rules.sets[1] = int(st[1])
	rules.current_set = int(data.get("cur_set", 1))
	rules.sync_doubles_sides_from_host(
		int(data.get("srv_team", 0)),
		int(data.get("srv_role", 0)),
		int(data.get("rec_role", rules.receiving_role)),
		data.get("cside", rules.court_side)
	)
	rules.phase = MatchRules.Phase.SERVE
	rules.is_serve_flight = false
	_setup_serve_positions()
	hud.update_scoreboard(rules, _local_team)
	_refresh_drama_and_jumbotron()
	if not _is_spectator and rules.serving_team == _local_team and hud != null:
		hud.flash_toast("LƯỢT BẠN PHÁT CẦU!", 1.10, UIPalette.ACCENT_CYAN)


func _on_net_event_chill_applied(target_player_id: int, duration: float) -> void:
	if not _is_online_client:
		return
	var p: PlayerUnit = _players_by_id.get(target_player_id, null)
	if p != null:
		p.set_chill_slow(duration)
		var sk := HeroSkillDB.get_skill_by_id(&"glacier_freeze")
		SwingVFX.spawn_mirage_ring(self, p.global_position + Vector3(0.0, 0.5, 0.0), sk["primary_color"] as Color, sk["accent_color"] as Color)


func _on_net_event_portal_warped(entry_pos: Vector3, exit_pos: Vector3) -> void:
	if not _is_online_client:
		return
	shuttle.apply_portal_warp_client(exit_pos)
	_on_shuttle_portal_warped(entry_pos, exit_pos)


func _on_net_event_status_applied(target_player_id: int, status_kind: StringName, duration: float) -> void:
	if not _is_online_client:
		return
	var p: PlayerUnit = _players_by_id.get(target_player_id, null)
	if p == null:
		return
	match status_kind:
		&"overdrive":
			p.set_overdrive(duration)
			SkillDomainVFX.attach_overdrive_aura(p, duration)
		&"dash_lock":
			p.set_dash_locked(duration)
		&"time_slow":
			p.set_time_slow(duration)
		&"haste":
			p.set_haste(duration)


func _on_online_ping_updated(ping_ms: int) -> void:
	if online_match and hud != null:
		hud.update_online_ping(ping_ms)


func _on_online_spectator_count(count: int) -> void:
	if online_match and hud != null:
		hud.update_spectator_count(count)


func _on_online_spectate_ended(msg: String) -> void:
	if not _is_spectator:
		return
	_abort_cinematic()
	_stop_instant_replay()
	Engine.time_scale = 1.0
	AudioManager.set_cinematic_duck(false)
	AudioManager.set_crowd_ambience(false)
	if OnlineManager != null:
		OnlineManager.connection_state_changed.emit("info", msg)
	GameBus.request_open_online_lobby.emit()


func _on_match_report_applied(mmr_delta: int, mmr_after: int, is_ranked: bool) -> void:
	if is_ranked and hud != null and hud.is_result_open():
		hud.update_result_rank_delta(mmr_delta, mmr_after)


func _on_online_peer_reconnecting(peer_name: String, grace_sec: int) -> void:
	if not online_match:
		return
	_online_peer_grace_active = true
	_online_peer_grace_timer = float(maxi(3, grace_sec))
	_online_peer_grace_name = peer_name
	if hud != null:
		hud.set_reconnect_banner(true, "⏳ %s đang kết nối lại... (%ds)" % [peer_name, grace_sec])


func _on_online_peer_reconnected(peer_name: String) -> void:
	if not online_match:
		return
	_online_peer_grace_active = false
	_online_peer_grace_timer = 0.0
	if hud != null:
		if not _online_local_reconnecting:
			hud.set_reconnect_banner(false)
		hud.flash_toast("✅ %s ĐÃ KẾT NỐI LẠI!" % peer_name.to_upper(), 1.8, UIPalette.ACCENT_MINT)


func _on_online_local_reconnecting(active: bool, secs_left: int) -> void:
	if not online_match:
		return
	_online_local_reconnecting = active
	if hud != null:
		if active:
			hud.set_reconnect_banner(true, "🔄 Mất kết nối — đang tự kết nối lại... (%ds)" % secs_left)
		elif not _online_peer_grace_active:
			hud.set_reconnect_banner(false)


func _on_online_peer_left(peer_name: String) -> void:
	if not online_match:
		return
	_online_peer_grace_active = false
	_online_local_reconnecting = false
	if hud != null:
		hud.set_reconnect_banner(false)
	if _is_spectator:
		if hud != null:
			hud.flash_toast("%s ĐÃ RỜI TRẬN!" % peer_name.to_upper(), 2.2, Color(1.0, 0.42, 0.36))
		if peer_name == "Máy chủ Online":
			_on_online_spectate_ended("Mất kết nối máy chủ Online.")
		return
	# On Host in 2v2 / 2v2_coop, seamlessly hand any disconnected peer's character to an AI Bot so nobody freezes!
	if _is_online_host:
		var ai_d := str(online_config.get("ai_diff", UserSettings.ai_difficulty))
		for pid in _player_to_peer.keys():
			var peer_id := int(_player_to_peer[pid])
			if not OnlineManager.roster.has(peer_id) and _providers.get(pid, null) == null:
				_providers[pid] = BotInputProvider.new(ai_d)
				var pu: PlayerUnit = _players_by_id.get(pid, null)
				if pu != null:
					pu.is_human = false
	hud.flash_toast("%s ĐÃ RỜI TRẬN!" % peer_name.to_upper(), 2.8, Color(1.0, 0.42, 0.36))
	# Prevent frozen dead matches when opponent or host disconnects in 1v1!
	if not _is_dedicated_host and hud != null and not hud.is_result_open():
		var lost_server := peer_name == "Máy chủ Online"
		var is_host_drop := lost_server or peer_name == "Chủ phòng" or _is_online_client
		if mode != null and (not mode.is_doubles() or is_host_drop):
			_abort_cinematic()
			Engine.time_scale = 1.0
			if rules != null:
				rules.phase = MatchRules.Phase.MATCH_OVER
			# If local connection dropped -> loss; if opponent (even the Host!) rage-quit -> remaining player wins!
			var local_won := not lost_server
			var is_ranked_dc := online_match and bool(online_config.get("is_ranked", false)) and mode != null and (mode.mode_id == &"1v1" or mode.mode_id == &"2v2")
			var dc_mmr_key := "mmr_2v2" if (mode != null and mode.mode_id == &"2v2") else "mmr"
			var dc_mmr_before := int(ProfileStore.data.get(dc_mmr_key, 1000))
			var dc_mmr_delta := (25 if local_won else -15) if (is_ranked_dc and ProfileStore.is_logged_in) else 0
			if not _match_recorded:
				_match_recorded = true
				var dc_tok := str(online_config.get("match_token", ""))
				ProfileStore.record_match_result(String(mode.mode_id), str(court_cfg.get("id", "indoor_maple")), rules.scores[_local_team] if rules != null else 0, rules.scores[1 - _local_team] if rules != null else 0, local_won, is_ranked_dc, dc_tok)
			var econ_dc: Dictionary = CatalogDB.economy if CatalogDB != null else {}
			var dc_coins: int = int(econ_dc.get("ranked_win_coins", 100) if local_won else econ_dc.get("ranked_loss_coins", 35)) if is_ranked_dc else int(econ_dc.get("casual_win_coins", 75) if local_won else econ_dc.get("casual_loss_coins", 25))
			var dc_xp: int = int(econ_dc.get("ranked_win_xp", 120) if local_won else econ_dc.get("ranked_loss_xp", 45)) if is_ranked_dc else int(econ_dc.get("casual_win_xp", 95) if local_won else econ_dc.get("casual_loss_xp", 35))
			hud.show_match_result({
				"won": local_won,
				"sets_home": rules.sets[_local_team] if rules != null else 0,
				"sets_away": rules.sets[1 - _local_team] if rules != null else 0,
				"score_home": rules.scores[_local_team] if rules != null else 0,
				"score_away": rules.scores[1 - _local_team] if rules != null else 0,
				"smashes": _smashes_count,
				"perfects": _perfect_hits,
				"max_rally": _max_rally_hits,
				"skills": _skills_used,
				"peak_speed": _peak_speed_kmh,
				"coins_gain": dc_coins,
				"xp_gain": dc_xp,
				"is_tournament": false,
				"is_champion": false,
				"is_online": true,
				"is_ranked": is_ranked_dc and ProfileStore.is_logged_in,
				"mmr_delta": dc_mmr_delta,
				"mmr_after": maxi(0, dc_mmr_before + dc_mmr_delta),
			})


func _on_reset_pressed() -> void:
	if online_match:
		return
	GameBus.ui_clicked.emit()
	_abort_cinematic()
	if practice_mode:
		_setup_practice()
		return
	rules.start_serve()
	_setup_serve_positions()
	hud.update_scoreboard(rules, _local_team)
