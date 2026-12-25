class_name AppRoot
extends Node

const TITLE_SCENE: PackedScene = preload("res://src/ui/screens/title_screen.tscn")
const SPLASH_INTRO_SCENE: PackedScene = preload("res://src/ui/screens/splash_intro.tscn")
const LOCKER_SCENE: PackedScene = preload("res://src/ui/screens/locker_screen.tscn")
const ONLINE_LOBBY_SCENE: PackedScene = preload("res://src/ui/screens/online_lobby_screen.tscn")
const TOURNAMENT_SCENE: PackedScene = preload("res://src/ui/screens/tournament_screen.tscn")
const MATCH_SCENE: PackedScene = preload("res://src/gameplay/match/match_scene.tscn")
const AUTO_UPDATER_SCRIPT: Script = preload("res://src/app/auto_updater.gd")

var _current_scene: Node
var _shared_svc: SubViewportContainer
var _shared_vp: SubViewport
var _shared_backdrop: MenuBackdrop3D
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _fade_tween: Tween
var _splash_layer: CanvasLayer
var _splash_intro: SplashIntro


func _ready() -> void:
	_apply_desktop_fullscreen()
	if UserSettings.is_smooth_graphics() and get_viewport() != null:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	UIPalette.ensure_font_fallbacks()
	_setup_shared_menu_backdrop()
	_setup_transition_overlay()
	UserSettings.settings_changed.connect(_on_settings_changed)
	GameBus.request_start_match.connect(_on_start_match)
	GameBus.request_start_practice.connect(_on_start_practice)
	GameBus.request_open_locker.connect(_on_open_locker)
	GameBus.request_open_online_lobby.connect(_on_open_online_lobby)
	GameBus.request_start_online_match.connect(_on_start_online_match)
	GameBus.request_open_tournament.connect(_on_open_tournament)
	GameBus.request_start_tournament_match.connect(_on_start_tournament_match)
	GameBus.request_return_to_title.connect(_on_return_to_title)
	_swap_scene(TITLE_SCENE.instantiate(), false)
	_play_startup_chibi_intro()
	GameBus.mark_ota_boot_success()
	add_child(AUTO_UPDATER_SCRIPT.new())


func _exit_tree() -> void:
	if UserSettings.settings_changed.is_connected(_on_settings_changed):
		UserSettings.settings_changed.disconnect(_on_settings_changed)


func _setup_shared_menu_backdrop() -> void:
	# Persistent single 3D SubViewport shared across Title, Locker, OnlineLobby & Tournament
	# so menu transitions take 0ms with zero CourtArena / PlayerUnit rebuild hitches!
	_shared_svc = SubViewportContainer.new()
	_shared_svc.name = "SharedMenuBackdropContainer"
	_shared_svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shared_svc.stretch = true
	_shared_svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shared_svc)

	_shared_vp = SubViewport.new()
	_shared_vp.own_world_3d = true
	_shared_vp.handle_input_locally = false
	_shared_vp.msaa_3d = Viewport.MSAA_DISABLED if UserSettings.is_smooth_graphics() else Viewport.MSAA_2X
	_shared_vp.scaling_3d_scale = UserSettings.get_mobile_3d_scale()
	_shared_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_shared_svc.add_child(_shared_vp)

	_shared_backdrop = MenuBackdrop3D.new()
	_shared_backdrop.set_framing(&"title")
	_shared_vp.add_child(_shared_backdrop)


func _setup_transition_overlay() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.025, 0.042, 0.088, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	_fade_layer.add_child(_fade_rect)


func _on_settings_changed() -> void:
	if _shared_vp != null:
		_shared_vp.msaa_3d = Viewport.MSAA_DISABLED if UserSettings.is_smooth_graphics() else Viewport.MSAA_2X
		_shared_vp.scaling_3d_scale = UserSettings.get_mobile_3d_scale()


func acquire_shared_backdrop(mode: StringName) -> Dictionary:
	if _shared_svc == null or _shared_vp == null or _shared_backdrop == null:
		return {}
	_shared_svc.visible = true
	_shared_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_shared_backdrop.visible = true
	_shared_backdrop.process_mode = Node.PROCESS_MODE_INHERIT
	_shared_backdrop.set_process(true)
	_shared_backdrop.set_framing(mode)
	_shared_backdrop.refresh_loadout()
	return {"backdrop": _shared_backdrop, "sub_vp": _shared_vp}


func _set_shared_backdrop_active(active: bool) -> void:
	if _shared_svc != null:
		_shared_svc.visible = active
	if _shared_vp != null:
		_shared_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if _shared_backdrop != null:
		_shared_backdrop.visible = active
		_shared_backdrop.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
		_shared_backdrop.set_process(active)


func _play_transition_fade(duration: float = 0.18) -> void:
	if DisplayServer.get_name() == "headless" or _fade_rect == null:
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_rect.visible = true
	_fade_rect.color.a = 0.72
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade_rect, "color:a", 0.0, duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fade_tween.tween_callback(func() -> void:
		if _fade_rect != null:
			_fade_rect.visible = false
	)


func _apply_desktop_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios"):
		return
	# Exported desktop standalone build (.exe) opens fullscreen automatically
	# while keeping editor / play_mobile.bat previews windowed.
	if OS.has_feature("template") and not OS.has_feature("editor") and PlatformProfile.is_pc():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _unhandled_input(event: InputEvent) -> void:
	if DisplayServer.get_name() == "headless" or PlatformProfile.is_web() or PlatformProfile.is_mobile():
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_F11 or (ke.keycode == KEY_ENTER and ke.alt_pressed)):
			var cur := DisplayServer.window_get_mode()
			if cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			get_viewport().set_input_as_handled()


func _on_start_match(mode_id: StringName) -> void:
	var m := MATCH_SCENE.instantiate() as MatchController
	m.initial_mode_id = mode_id
	m.practice_mode = false
	m.online_match = false
	m.tournament_config = {}
	_swap_scene(m, true)


func _on_start_practice() -> void:
	var m := MATCH_SCENE.instantiate() as MatchController
	m.initial_mode_id = &"1v1"
	m.practice_mode = true
	m.online_match = false
	m.tournament_config = {}
	_swap_scene(m, true)


func _on_open_locker() -> void:
	_swap_scene(LOCKER_SCENE.instantiate(), false)


func _on_open_online_lobby() -> void:
	_swap_scene(ONLINE_LOBBY_SCENE.instantiate(), false)


func _on_start_online_match(cfg: Dictionary) -> void:
	var m := MATCH_SCENE.instantiate() as MatchController
	m.initial_mode_id = StringName(str(cfg.get("mode_id", "1v1")))
	m.practice_mode = false
	m.online_match = true
	m.online_config = cfg
	m.tournament_config = {}
	_swap_scene(m, true)


func _on_open_tournament() -> void:
	_swap_scene(TOURNAMENT_SCENE.instantiate(), false)


func _on_start_tournament_match(cfg: Dictionary) -> void:
	var m := MATCH_SCENE.instantiate() as MatchController
	m.initial_mode_id = &"1v1"
	m.practice_mode = false
	m.online_match = false
	m.tournament_config = cfg
	_swap_scene(m, true)


func _on_return_to_title() -> void:
	_swap_scene(TITLE_SCENE.instantiate(), false)


func _play_startup_chibi_intro() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if PlatformProfile.is_web():
		var room_q := str(JavaScriptBridge.eval("window.__bpGetRoomQuery ? window.__bpGetRoomQuery() : ''")).strip_edges()
		if room_q != "":
			JavaScriptBridge.eval("window.__bpOnIntroFinished && window.__bpOnIntroFinished()")
			return
	_splash_layer = CanvasLayer.new()
	_splash_layer.name = "SplashIntroLayer"
	_splash_layer.layer = 110
	add_child(_splash_layer)
	_splash_intro = SPLASH_INTRO_SCENE.instantiate() as SplashIntro
	_splash_layer.add_child(_splash_intro)
	_splash_intro.finished.connect(_on_startup_intro_finished, CONNECT_ONE_SHOT)


func _on_startup_intro_finished() -> void:
	_splash_intro = null
	if _splash_layer != null and is_instance_valid(_splash_layer):
		_splash_layer.queue_free()
	_splash_layer = null


func _dismiss_startup_intro_immediately() -> void:
	if _splash_layer != null and is_instance_valid(_splash_layer):
		_splash_layer.queue_free()
	_splash_layer = null
	_splash_intro = null


func _swap_scene(next_scene: Node, is_match: bool = false) -> void:
	if _splash_intro != null and not (next_scene is TitleScreen):
		_dismiss_startup_intro_immediately()
	if _current_scene != null:
		var old_scene := _current_scene
		_current_scene = null
		if old_scene.get_parent() == self:
			remove_child(old_scene)
		old_scene.queue_free()
	_set_shared_backdrop_active(not is_match)
	_current_scene = next_scene
	add_child(_current_scene)
	_play_transition_fade(0.22 if is_match else 0.14)
