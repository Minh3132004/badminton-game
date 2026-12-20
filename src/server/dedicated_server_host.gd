extends Node

# Dedicated Headless 60Hz ENet Match Server Scene
# Launch with: godot_console.exe --headless --path d:\badminton-game res://src/server/dedicated_server_scene.tscn
const MATCH_SCENE: PackedScene = preload("res://src/gameplay/match/match_scene.tscn")

var _match_node: MatchController = null
var _port: int = OnlineManager.DEFAULT_PORT


func _ready() -> void:
	var env_port := OS.get_environment("BADMINTON_SERVER_PORT")
	if env_port != "":
		_port = int(env_port)
	var env_mode := OS.get_environment("BADMINTON_SERVER_MODE")
	var mode_id := env_mode if (env_mode == "1v1" or env_mode == "2v2" or env_mode == "2v2_coop") else "1v1"
	var env_court := OS.get_environment("BADMINTON_SERVER_COURT")
	var court_id := env_court if env_court != "" else "cyber_dome"

	OnlineManager.match_launch_received.connect(_on_match_launch)
	OnlineManager.peer_disconnected_notice.connect(_on_peer_left)
	var err := OnlineManager.host_room("Dedicated Pro Arena", mode_id, court_id, 11, _port, true)
	if err != OK:
		printerr("[DedicatedServer] Failed to start ENet on UDP :%d (err=%d)" % [_port, err])
		get_tree().quit(1)
		return
	print("[DedicatedServer] READY on ENet UDP :%d (%s, %s) — waiting for players..." % [_port, mode_id, court_id])


func _on_match_launch(cfg: Dictionary) -> void:
	print("[DedicatedServer] Launching authoritative 60Hz match with %d players!" % (cfg.get("roster", {}) as Dictionary).size())
	if _match_node != null:
		_match_node.queue_free()
	_match_node = MATCH_SCENE.instantiate() as MatchController
	_match_node.online_match = true
	_match_node.online_config = cfg
	_match_node.initial_mode_id = StringName(str(cfg.get("mode_id", "1v1")))
	add_child(_match_node)


func _on_peer_left(peer_name: String) -> void:
	print("[DedicatedServer] Player disconnected: %s (remaining=%d)" % [peer_name, OnlineManager.roster.size()])
	if OnlineManager.roster.is_empty() and _match_node != null:
		_match_node.queue_free()
		_match_node = null
		OnlineManager.return_to_lobby_state()
		print("[DedicatedServer] Arena reset — ready for next match!")
