class_name AppRoot
extends Node

const TITLE_SCENE: PackedScene = preload("res://src/ui/screens/title_screen.tscn")
const LOCKER_SCENE: PackedScene = preload("res://src/ui/screens/locker_screen.tscn")
const ONLINE_LOBBY_SCENE: PackedScene = preload("res://src/ui/screens/online_lobby_screen.tscn")
const TOURNAMENT_SCENE: PackedScene = preload("res://src/ui/screens/tournament_screen.tscn")
const MATCH_SCENE: PackedScene = preload("res://src/gameplay/match/match_scene.tscn")
const AUTO_UPDATER_SCRIPT: Script = preload("res://src/app/auto_updater.gd")

var _current_scene: Node


func _ready() -> void:
	_apply_desktop_fullscreen()
	UIPalette.ensure_font_fallbacks()
	GameBus.request_start_match.connect(_on_start_match)
	GameBus.request_start_practice.connect(_on_start_practice)
	GameBus.request_open_locker.connect(_on_open_locker)
	GameBus.request_open_online_lobby.connect(_on_open_online_lobby)
	GameBus.request_start_online_match.connect(_on_start_online_match)
	GameBus.request_open_tournament.connect(_on_open_tournament)
	GameBus.request_start_tournament_match.connect(_on_start_tournament_match)
	GameBus.request_return_to_title.connect(_on_return_to_title)
	_swap_scene(TITLE_SCENE.instantiate())
	add_child(AUTO_UPDATER_SCRIPT.new())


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
	_swap_scene(m)


func _on_start_practice() -> void:
	var m := MATCH_SCENE.instantiate() as MatchController
	m.initial_mode_id = &"1v1"
	m.practice_mode = true
	m.online_match = false
	m.tournament_config = {}
	_swap_scene(m)


func _on_open_locker() -> void:
	_swap_scene(LOCKER_SCENE.instantiate())


func _on_open_online_lobby() -> void:
	_swap_scene(ONLINE_LOBBY_SCENE.instantiate())


func _on_start_online_match(cfg: Dictionary) -> void:
	var m := MATCH_SCENE.instantiate() as MatchController
	m.initial_mode_id = StringName(str(cfg.get("mode_id", "1v1")))
	m.practice_mode = false
	m.online_match = true
	m.online_config = cfg
	m.tournament_config = {}
	_swap_scene(m)


func _on_open_tournament() -> void:
	_swap_scene(TOURNAMENT_SCENE.instantiate())


func _on_start_tournament_match(cfg: Dictionary) -> void:
	var m := MATCH_SCENE.instantiate() as MatchController
	m.initial_mode_id = &"1v1"
	m.practice_mode = false
	m.online_match = false
	m.tournament_config = cfg
	_swap_scene(m)


func _on_return_to_title() -> void:
	_swap_scene(TITLE_SCENE.instantiate())


func _swap_scene(next_scene: Node) -> void:
	if _current_scene != null:
		_current_scene.queue_free()
	_current_scene = next_scene
	add_child(_current_scene)
