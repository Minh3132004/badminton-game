extends Node

# Autoload: OnlineManager — Universal Cross-Platform Dual-Transport 60Hz Multiplayer!
# 1. CLOUD_WS (WebSocket ws:// & wss://): Works on ALL networks (4G/5G, CGNAT, Wi-Fi, firewalls) & ALL devices (Windows, Mac, Linux, Android, iOS, Web Browser)!
#    - Global Quick-Match Auto-Pairing (1v1 & 2v2)
#    - 6-Char Room Codes (e.g. K7M4P2) + Global Public Room Browser
#    - Zero-Copy 60Hz Binary Packet Relay + Live Ping + Chat + Rematch Sync
# 2. LAN_ENET (Direct ENet UDP :7778 + LAN Auto-Discovery :7779): Ultra-low-latency direct LAN Wi-Fi mode without Internet!

const DEFAULT_PORT: int = 7778
const LAN_DISCOVERY_PORT: int = 7779
const LAN_BEACON_MAGIC: String = "BADMINTON_PRO_ROOM_V1"

enum Transport { NONE, CLOUD_WS, LAN_ENET }

enum NetPkt {
	CLIENT_INPUT = 1,
	CLIENT_ACTION = 2,
	WORLD_SNAPSHOT = 3,
	EVENT_STRUCK = 4,
	EVENT_SKILL = 5,
	EVENT_PLAYER_FX = 6,
	EVENT_NET_CLIP = 7,
	EVENT_POINT = 8,
	EVENT_SERVE_RESET = 9,
	EVENT_CHILL = 10,
	QUICK_EMOTE = 11,
	EVENT_PORTAL_WARP = 12,
	EVENT_STATUS = 13,
	CLIENT_PING = 14,
}

signal connection_state_changed(state: String, message: String)
signal cloud_status_changed(connected: bool, online_count: int, message: String)
signal cloud_rooms_updated(rooms: Array, online_count: int)
signal quickmatch_status_changed(queued: bool, mode_id: String, in_queue: int, needed: int, is_ranked: bool)
signal roster_updated(roster: Dictionary)
signal room_settings_updated(settings: Dictionary)
signal chat_received(sender_name: String, text: String, team: int)
signal lan_rooms_updated(rooms: Array)
signal match_launch_received(config: Dictionary)
signal return_to_lobby_received
signal ping_updated(ping_ms: int)
signal peer_disconnected_notice(peer_name: String)
signal peer_reconnecting_notice(peer_name: String, grace_sec: int)
signal peer_reconnected_notice(peer_name: String)
signal local_reconnecting_changed(active: bool, secs_left: int)
signal spectator_count_updated(count: int)
signal spectate_ended(message: String)

# Live In-Match Network Signals (identical across BOTH Cloud WS and LAN ENet!)
signal net_world_snapshot(snap: Dictionary)
signal net_event_struck(data: Dictionary)
signal net_event_skill_triggered(player_id: int, skill_id: StringName, aim_world: Vector2, has_aim: bool)
signal net_event_player_fx(player_id: int, fx_kind: StringName, pos: Vector3, dir: Vector3, extra: bool)
signal net_event_net_clipped(pos: Vector3, intensity: float, kind: StringName)
signal net_event_point_scored(data: Dictionary)
signal net_event_serve_reset(data: Dictionary)
signal net_event_quick_emote(team: int, sender_name: String, text: String)
signal net_event_chill_applied(target_player_id: int, duration: float)
signal net_event_portal_warped(entry_pos: Vector3, exit_pos: Vector3)
signal net_event_status_applied(target_player_id: int, status_kind: StringName, duration: float)
signal connected_url_changed(active_ws_url: String)

var transport: Transport = Transport.NONE

# Cloud WebSocket State
var _ws: WebSocketPeer = null
var _ws_connected: bool = false
var _ws_hello_sent: bool = false
var _ws_url: String = ""
var _ws_save_pref: bool = true
var _ws_failover_queue: Array[String] = []
var _ws_connect_elapsed: float = 0.0
var _ws_reconnect_timer: float = 0.0
var _ws_want_reconnect: bool = false
var _ws_reconnect_token: String = ""
var _ws_match_reconnecting: bool = false
var _ws_match_grace_left: float = 0.0
var _ws_match_last_grace_sec: int = -1
var _ws_match_retry_cd: float = 0.0
var _ws_match_saved_room: String = ""
var _ws_input_accum: float = 0.0
var _ws_last_sent_move: Vector2 = Vector2.ZERO
var _ws_last_sent_pos: Vector2 = Vector2.ZERO
var _ws_last_held_bits: int = 0
var _ws_pending_snapshot: Dictionary = {}
var _ws_needs_flush: bool = false
var _last_rx_snap_tick: int = -1
var _tx_snap_tick: int = 0
var cloud_online_count: int = 0
var cloud_room_code: String = ""
var cloud_host_peer_id: int = 0
var cloud_public_rooms: Array = []
var is_quickmatching: bool = false

# Direct ENet LAN State
var _enet: ENetMultiplayerPeer = null
var _lan_broadcaster: PacketPeerUDP = null
var _lan_listener: PacketPeerUDP = null
var _lan_broadcast_timer: float = 0.0
var _lan_prune_timer: float = 0.0
var _ping_timer: float = 0.0

var is_online_active: bool = false
var is_in_online_match: bool = false
var is_dedicated_server: bool = false
var is_spectator: bool = false
var spectator_count: int = 0
var local_peer_id: int = 1
var local_team: int = 0
var local_role: int = 0
var current_ping_ms: int = 0
var host_port: int = DEFAULT_PORT

var room_settings: Dictionary = {
	"room_name": "Phòng Cầu Lông Pro",
	"room_code": "",
	"mode_id": "1v1",
	"court_id": "indoor_maple",
	"match_points": 11,
	"ai_diff": "normal",
	"host_name": "Host",
	"port": DEFAULT_PORT,
	"is_public": true,
}
var roster: Dictionary = {}
var room_spectators: Array = []
var discovered_lan_rooms: Dictionary = {}

# Server/Host-side Latest Remote Inputs (key = int peer_id)
var _remote_inputs: Dictionary = {}
var _remote_pending_bits: Dictionary = {}
var _remote_last_action_tick: Dictionary = {}
var _remote_applied_tick: Dictionary = {}
var _remote_input_recv_msec: Dictionary = {}


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _exit_tree() -> void:
	disconnect_all(true)


func is_cloud_connected() -> bool:
	return transport == Transport.CLOUD_WS and _ws != null and _ws_connected and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func is_in_room() -> bool:
	if transport == Transport.CLOUD_WS:
		return is_cloud_connected() and cloud_room_code != "" and (not roster.is_empty() or is_spectator)
	if transport == Transport.LAN_ENET:
		return is_online_active and (is_host() or not roster.is_empty())
	return false


func is_host() -> bool:
	if not is_online_active or is_spectator:
		return false
	if transport == Transport.CLOUD_WS:
		return _ws_connected and cloud_room_code != "" and local_peer_id > 0 and local_peer_id == cloud_host_peer_id
	if transport == Transport.LAN_ENET:
		return multiplayer.multiplayer_peer != null and multiplayer.is_server()
	return false


func is_client() -> bool:
	if not is_online_active:
		return false
	if transport == Transport.CLOUD_WS:
		return _ws_connected and cloud_room_code != "" and local_peer_id > 0 and cloud_host_peer_id > 0 and (is_spectator or local_peer_id != cloud_host_peer_id)
	if transport == Transport.LAN_ENET:
		return multiplayer.multiplayer_peer != null and not multiplayer.is_server()
	return false


func get_local_lan_ips() -> Array[String]:
	var ips: Array[String] = []
	for addr: String in IP.get_local_addresses():
		if addr.contains(":") or addr == "127.0.0.1" or addr.begins_with("169.254."):
			continue
		if not ips.has(addr):
			ips.append(addr)
	if ips.is_empty():
		ips.append("127.0.0.1")
	return ips


func get_max_slots() -> int:
	return 4 if str(room_settings.get("mode_id", "1v1")) == "2v2" else 2


func is_coop_mode(mode_id: String = "") -> bool:
	var m := mode_id if mode_id != "" else str(room_settings.get("mode_id", "1v1"))
	return m == "2v2_coop"


func is_doubles_mode(mode_id: String = "") -> bool:
	var m := mode_id if mode_id != "" else str(room_settings.get("mode_id", "1v1"))
	return m == "2v2" or m == "2v2_coop"


func get_remote_applied_tick(peer_id: int) -> int:
	return int(_remote_applied_tick.get(peer_id, 0))


func get_peer_one_way_sec(peer_id: int) -> float:
	var peer_rtt := 0
	if roster.has(peer_id):
		peer_rtt = int((roster[peer_id] as Dictionary).get("ping_ms", 0))
	if transport == Transport.CLOUD_WS:
		var host_rtt := maxi(current_ping_ms, 0)
		var eff_peer_rtt := peer_rtt if peer_rtt > 0 else host_rtt
		# Host -> Server (host_rtt/2) + Server -> Client (peer_rtt/2)
		return clampf(float(host_rtt + eff_peer_rtt) * 0.5 * 0.001, 0.0, 0.22)
	return clampf(float(peer_rtt) * 0.5 * 0.001, 0.0, 0.16)


func get_client_lead_sec() -> float:
	if not is_client():
		return 0.0
	if transport == Transport.CLOUD_WS:
		# Symmetric cloud relay: Host->Server + Server->Client ~ current_ping_ms
		return clampf(float(current_ping_ms) * 0.001, 0.0, 0.18)
	return clampf(float(current_ping_ms) * 0.5 * 0.001, 0.0, 0.12)


func find_peer_for_slot(team: int, role: int) -> Dictionary:
	for pid in roster.keys():
		var info := roster[pid] as Dictionary
		if int(info.get("team", -1)) == team and int(info.get("role", -1)) == role:
			return info
	return {}


# ==============================================================================
# 1. GLOBAL CLOUD WEBSOCKET TRANSPORT (ALL NETWORKS, ALL DEVICES, WEB/4G/PC!)
# ==============================================================================

func _is_raw_ipv4_host(host_str: String) -> bool:
	var host := host_str.split("/", false, 1)[0].split(":", false, 1)[0]
	var parts := host.split(".")
	if parts.size() != 4:
		return false
	for p: String in parts:
		if not p.is_valid_int():
			return false
		var n := int(p)
		if n < 0 or n > 255:
			return false
	return true


func normalize_ws_url(raw: String) -> String:
	var s := raw.strip_edges()
	if PlatformProfile.is_web() and (s == "" or s.contains("127.0.0.1") or s.contains("localhost")):
		var origin := str(JavaScriptBridge.eval("window.location.origin"))
		if origin.begins_with("https://") or origin.begins_with("http://"):
			s = origin
	if s == "":
		s = UserSettings.online_relay_url
	if s.begins_with("https://"):
		s = "wss://" + s.substr(8)
	elif s.begins_with("http://"):
		s = "ws://" + s.substr(7)
	elif not s.begins_with("ws://") and not s.begins_with("wss://"):
		if s.contains("127.0.0.1") or s.contains("localhost") or _is_raw_ipv4_host(s):
			s = "ws://" + s
		else:
			s = "wss://" + s
	while s.ends_with("/"):
		s = s.substr(0, s.length() - 1)
	if not s.ends_with("/ws"):
		s += "/ws"
	return s


func derive_http_base(ws_url: String) -> String:
	var s := ws_url
	if s.ends_with("/ws"):
		s = s.substr(0, s.length() - 3)
	if s.begins_with("wss://"):
		return "https://" + s.substr(6)
	if s.begins_with("ws://"):
		return "http://" + s.substr(5)
	return s


func get_active_ws_url() -> String:
	return _ws_url if _ws_url != "" else UserSettings.online_relay_url


func connect_cloud(url: String = "", save_pref: bool = true, allow_failover: bool = true) -> int:
	disconnect_all()
	_ws_save_pref = save_pref
	_ws_failover_queue.clear()
	if allow_failover:
		var cands := UserSettings.get_fallback_relay_urls(url)
		for raw_c: String in cands:
			var norm := normalize_ws_url(raw_c)
			if not _ws_failover_queue.has(norm):
				_ws_failover_queue.append(norm)
	else:
		_ws_failover_queue.append(normalize_ws_url(url))

	if _ws_failover_queue.is_empty():
		_ws_failover_queue.append("ws://127.0.0.1:8765/ws")

	_ws_want_reconnect = allow_failover
	_ws_reconnect_timer = 0.0
	return _start_ws_attempt(_ws_failover_queue.pop_front())


func _start_ws_attempt(target_url: String) -> int:
	_ws_url = target_url
	_ws_connect_elapsed = 0.0
	_ws = WebSocketPeer.new()
	_ws.outbound_buffer_size = 524288
	_ws.inbound_buffer_size = 524288
	var err := _ws.connect_to_url(target_url)
	if err != OK:
		_ws = null
		if not _ws_failover_queue.is_empty():
			return _start_ws_attempt(_ws_failover_queue.pop_front())
		cloud_status_changed.emit(false, 0, "Không thể kết nối máy chủ Cloud (%d)" % err)
		connection_state_changed.emit("error", "Không thể kết nối tới %s" % target_url)
		return err

	transport = Transport.CLOUD_WS
	is_online_active = true
	_ws_connected = false
	_ws_hello_sent = false
	cloud_room_code = ""
	cloud_host_peer_id = 0
	is_quickmatching = false
	connected_url_changed.emit(target_url)
	cloud_status_changed.emit(false, 0, "Đang kết nối máy chủ Online...")
	connection_state_changed.emit("connecting", "Đang kết nối tới %s..." % target_url)
	return OK


func cloud_refresh_rooms() -> void:
	if is_cloud_connected():
		_ws_send_json({"t": "list_rooms"})


func cloud_create_room(room_name: String, mode_id: String = "1v1", court_id: String = "indoor_maple", match_points: int = 11, is_public: bool = true, ai_diff: String = "normal") -> void:
	if not is_cloud_connected():
		connection_state_changed.emit("error", "Chưa kết nối máy chủ Cloud Online!")
		return
	_ws_send_json({
		"t": "create_room",
		"room_name": room_name,
		"mode_id": mode_id,
		"court_id": court_id,
		"match_points": match_points,
		"ai_diff": ai_diff,
		"is_public": is_public,
		"is_ranked": false,
		"name": str(ProfileStore.data.get("display_name", "Khách")),
		"outfit_id": ProfileStore.get_equipped_outfit_id(),
		"racket_id": ProfileStore.get_equipped_racket_id(),
	})


func cloud_join_room(room_code: String) -> void:
	if not is_cloud_connected():
		connection_state_changed.emit("error", "Chưa kết nối máy chủ Cloud Online!")
		return
	var clean := room_code.strip_edges().to_upper()
	if clean == "":
		connection_state_changed.emit("error", "Hãy nhập mã phòng 6 ký tự!")
		return
	_ws_send_json({
		"t": "join_room",
		"room_code": clean,
		"name": str(ProfileStore.data.get("display_name", "YunaPlayer")),
		"outfit_id": ProfileStore.get_equipped_outfit_id(),
		"racket_id": ProfileStore.get_equipped_racket_id(),
	})


func cloud_spectate_room(room_code: String) -> void:
	if not is_cloud_connected():
		connection_state_changed.emit("error", "Chưa kết nối máy chủ Cloud Online!")
		return
	var clean := room_code.strip_edges().to_upper()
	if clean == "":
		connection_state_changed.emit("error", "Hãy nhập mã phòng 6 ký tự để xem!")
		return
	_ws_send_json({
		"t": "spectate_room",
		"room_code": clean,
		"name": str(ProfileStore.data.get("display_name", "Khán giả")),
		"outfit_id": ProfileStore.get_equipped_outfit_id(),
	})


func cloud_toggle_spectator() -> void:
	if transport != Transport.CLOUD_WS or not is_cloud_connected() or cloud_room_code == "":
		return
	_ws_send_json({"t": "toggle_spectator"})


func join_team_slot(target_team: int, target_role: int = -1) -> void:
	if not is_online_active:
		return
	if transport == Transport.CLOUD_WS:
		if not is_cloud_connected() or cloud_room_code == "":
			return
		var msg := {"t": "join_team", "team": target_team}
		if target_role >= 0:
			msg["role"] = target_role
		_ws_send_json(msg)
		return
	if target_team != local_team:
		switch_my_team()


func cloud_leave_room() -> void:
	is_in_online_match = false
	is_quickmatching = false
	is_spectator = false
	spectator_count = 0
	cloud_room_code = ""
	cloud_host_peer_id = 0
	roster.clear()
	room_spectators.clear()
	_remote_inputs.clear()
	_remote_pending_bits.clear()
	_remote_last_action_tick.clear()
	_remote_applied_tick.clear()
	if is_cloud_connected():
		_ws_send_json({"t": "leave_room"})
	roster_updated.emit(roster)


func cloud_quickmatch(mode_id: String = "1v1", ai_diff: String = "normal", is_ranked: bool = false) -> void:
	if not is_cloud_connected():
		connection_state_changed.emit("error", "Chưa kết nối máy chủ Cloud Online!")
		return
	var eff_ranked := is_ranked and (mode_id == "1v1" or mode_id == "2v2")
	is_quickmatching = true
	_ws_send_json({
		"t": "quickmatch",
		"mode_id": mode_id,
		"ai_diff": ai_diff,
		"is_ranked": eff_ranked,
		"name": str(ProfileStore.data.get("display_name", "Khách")),
		"outfit_id": ProfileStore.get_equipped_outfit_id(),
		"racket_id": ProfileStore.get_equipped_racket_id(),
		"mmr": int(ProfileStore.data.get("mmr", 1000)),
	})


func cloud_cancel_quickmatch() -> void:
	is_quickmatching = false
	if is_cloud_connected():
		_ws_send_json({"t": "cancel_quickmatch"})
	quickmatch_status_changed.emit(false, "1v1", 0, 2, false)


func _ws_send_json(payload: Dictionary) -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(payload))


func _ws_send_binary(route_mode: int, pkt_kind: int, data: Variant) -> void:
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var payload_bytes: PackedByteArray = data if ((pkt_kind == NetPkt.WORLD_SNAPSHOT or pkt_kind == NetPkt.EVENT_STRUCK) and data is PackedByteArray) else var_to_bytes(data)
	var buf := StreamPeerBuffer.new()
	buf.put_u8(route_mode)
	buf.put_u32(local_peer_id)
	buf.put_u8(pkt_kind)
	buf.put_data(payload_bytes)
	_ws.put_packet(buf.data_array)
	_ws_needs_flush = true


func _physics_process(_delta: float) -> void:
	# Flush queued 60Hz binary WebSocket frames ONCE per physics tick instead of polling per packet!
	if _ws_needs_flush and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws_needs_flush = false
		_ws.poll()


static func pack_world_snapshot(snap: Dictionary, snap_tick: int) -> PackedByteArray:
	# Compact binary wire format (~115B vs ~430B var_to_bytes Dictionary):
	# [u32 tick][vec3 s_pos][vec3 s_vel][u8 flags][f32 s_age][u16 s_seq]
	# [f32 chg0][f32 chg1][u16 rally][u8 ph][u8 st][u8 sr][i8 lh]
	# [u8 sc0][u8 sc1][u8 set0][u8 set1][u8 cur_set]
	# [u8 pl_count] * ([u8 pid][vec3 pos][vec2 vel][u8 flags][f32 dash_cd][u32 ack_tick][f32 stam])
	var b := StreamPeerBuffer.new()
	b.put_u32(snap_tick)
	var sp: Vector3 = snap["s_pos"]
	var sv: Vector3 = snap["s_vel"]
	b.put_float(sp.x); b.put_float(sp.y); b.put_float(sp.z)
	b.put_float(sv.x); b.put_float(sv.y); b.put_float(sv.z)
	var s_flags: int = (1 if bool(snap.get("s_act", false)) else 0) | (2 if bool(snap.get("s_toss", false)) else 0) | (4 if bool(snap.get("sf", false)) else 0)
	if snap.has("rr") or snap.has("cside"):
		s_flags |= 64
		if int(snap.get("rr", 0)) != 0:
			s_flags |= 8
		var cside_a: Array = snap.get("cside", [[1, -1], [1, -1]])
		if cside_a.size() >= 2:
			if cside_a[0] is Array and (cside_a[0] as Array).size() > 0 and int((cside_a[0] as Array)[0]) < 0:
				s_flags |= 16
			if cside_a[1] is Array and (cside_a[1] as Array).size() > 0 and int((cside_a[1] as Array)[0]) < 0:
				s_flags |= 32
	b.put_u8(s_flags)
	b.put_float(float(snap.get("s_age", 0.0)))
	b.put_u16(clampi(int(snap.get("s_seq", 0)), 0, 65535))
	var chg: Array = snap.get("chg", [0.0, 0.0])
	b.put_float(float(chg[0]) if chg.size() > 0 else 0.0)
	b.put_float(float(chg[1]) if chg.size() > 1 else 0.0)
	b.put_u16(clampi(int(snap.get("rally", 0)), 0, 65535))
	b.put_u8(clampi(int(snap.get("ph", 0)), 0, 255))
	b.put_u8(clampi(int(snap.get("st", 0)), 0, 255))
	b.put_u8(clampi(int(snap.get("sr", 0)), 0, 255))
	b.put_8(clampi(int(snap.get("lh", -1)), -128, 127))
	var sc: Array = snap.get("sc", [0, 0])
	var sets_a: Array = snap.get("sets", [0, 0])
	b.put_u8(clampi(int(sc[0]) if sc.size() > 0 else 0, 0, 255))
	b.put_u8(clampi(int(sc[1]) if sc.size() > 1 else 0, 0, 255))
	b.put_u8(clampi(int(sets_a[0]) if sets_a.size() > 0 else 0, 0, 255))
	b.put_u8(clampi(int(sets_a[1]) if sets_a.size() > 1 else 0, 0, 255))
	b.put_u8(clampi(int(snap.get("cs", 1)), 0, 255))
	var pl_list: Array = snap.get("pl", [])
	b.put_u8(mini(pl_list.size(), 8))
	for i: int in range(mini(pl_list.size(), 8)):
		var item: Array = pl_list[i]
		var pp: Vector3 = item[1]
		var pv: Vector2 = item[2]
		b.put_u8(clampi(int(item[0]), 0, 255))
		b.put_float(pp.x); b.put_float(pp.y); b.put_float(pp.z)
		b.put_float(pv.x); b.put_float(pv.y)
		var pf: int = (1 if bool(item[3]) else 0) | (2 if (item.size() >= 8 and bool(item[7])) else 0)
		b.put_u8(pf)
		b.put_float(float(item[4]) if item.size() >= 5 else 0.0)
		b.put_u32(int(item[5]) if item.size() >= 6 else 0)
		b.put_float(float(item[6]) if item.size() >= 7 else 100.0)
	return b.data_array


static func unpack_world_snapshot(raw: PackedByteArray) -> Dictionary:
	if raw.size() < 52:
		return {}
	var b := StreamPeerBuffer.new()
	b.data_array = raw
	var s_tick := int(b.get_u32())
	var s_pos := Vector3(b.get_float(), b.get_float(), b.get_float())
	var s_vel := Vector3(b.get_float(), b.get_float(), b.get_float())
	var s_flags := b.get_u8()
	var s_age := b.get_float()
	var s_seq := int(b.get_u16())
	var c0 := b.get_float()
	var c1 := b.get_float()
	var rally := int(b.get_u16())
	var ph := int(b.get_u8())
	var st := int(b.get_u8())
	var sr := int(b.get_u8())
	var lh := int(b.get_8())
	var sc0 := int(b.get_u8())
	var sc1 := int(b.get_u8())
	var set0 := int(b.get_u8())
	var set1 := int(b.get_u8())
	var cs := int(b.get_u8())
	var pl_count := int(b.get_u8())
	var pl_list: Array = []
	for _i: int in range(pl_count):
		if b.get_available_bytes() < 34:
			break
		var pid := int(b.get_u8())
		var pp := Vector3(b.get_float(), b.get_float(), b.get_float())
		var pv := Vector2(b.get_float(), b.get_float())
		var pf := b.get_u8()
		var dcd := b.get_float()
		var ack_t := int(b.get_u32())
		var stam := b.get_float()
		pl_list.append([pid, pp, pv, (pf & 1) != 0, dcd, ack_t, stam, (pf & 2) != 0])
	var res := {
		"tick": s_tick,
		"s_pos": s_pos,
		"s_vel": s_vel,
		"s_act": (s_flags & 1) != 0,
		"s_toss": (s_flags & 2) != 0,
		"s_age": s_age,
		"s_seq": s_seq,
		"pl": pl_list,
		"chg": [c0, c1],
		"rally": rally,
		"ph": ph,
		"st": st,
		"sr": sr,
		"sf": (s_flags & 4) != 0,
		"lh": lh,
		"sc": [sc0, sc1],
		"sets": [set0, set1],
		"cs": cs,
	}
	if (s_flags & 64) != 0:
		var t0_s := -1 if (s_flags & 16) != 0 else 1
		var t1_s := -1 if (s_flags & 32) != 0 else 1
		res["rr"] = 1 if (s_flags & 8) != 0 else 0
		res["cside"] = [[t0_s, -t0_s], [t1_s, -t1_s]]
	return res


static func pack_event_struck(data: Dictionary) -> PackedByteArray:
	# Compact ~68B binary packet (vs ~280B var_to_bytes Dictionary):
	# [u8 magic=0xE4][u8 pid][vec3 cpos][vec3 vel][f32 drag][u8 flags][u16 s_seq]
	# [f32 cax][f32 pbt][f32 pbd][f32 zft][f32 gbt][f32 gbm]
	# [u8 kind_len][kind utf8][u8 sk_len][sk utf8][u8 tag_len][tag utf8]
	var b := StreamPeerBuffer.new()
	b.put_u8(0xE4)
	b.put_u8(clampi(int(data.get("pid", 0)), 0, 255))
	var cp: Vector3 = data["cpos"]
	var vl: Vector3 = data["vel"]
	b.put_float(cp.x); b.put_float(cp.y); b.put_float(cp.z)
	b.put_float(vl.x); b.put_float(vl.y); b.put_float(vl.z)
	b.put_float(float(data.get("drag", 1.0)))
	var fl: int = (
		(1 if bool(data.get("js", false)) else 0)
		| (2 if bool(data.get("bh", false)) else 0)
		| (4 if bool(data.get("perf", false)) else 0)
		| (8 if bool(data.get("ctr", false)) else 0)
		| (16 if bool(data.get("is_srv", false)) else 0)
	)
	b.put_u8(fl)
	b.put_u16(clampi(int(data.get("s_seq", 0)), 0, 65535))
	b.put_float(float(data.get("cax", 0.0)))
	b.put_float(float(data.get("pbt", -1.0)))
	b.put_float(float(data.get("pbd", 1.0)))
	b.put_float(float(data.get("zft", -1.0)))
	b.put_float(float(data.get("gbt", -1.0)))
	b.put_float(float(data.get("gbm", 1.0)))
	for s_key: String in ["kind", "sk", "tag"]:
		var utf := str(data.get(s_key, "")).to_utf8_buffer()
		var n := mini(utf.size(), 255)
		b.put_u8(n)
		if n > 0:
			b.put_data(utf.slice(0, n))
	return b.data_array


static func unpack_event_struck(raw: PackedByteArray) -> Dictionary:
	if raw.size() < 60 or raw[0] != 0xE4:
		var legacy: Variant = bytes_to_var(raw)
		return legacy as Dictionary if legacy is Dictionary else {}
	var b := StreamPeerBuffer.new()
	b.data_array = raw
	b.get_u8() # magic
	var pid := int(b.get_u8())
	var cp := Vector3(b.get_float(), b.get_float(), b.get_float())
	var vl := Vector3(b.get_float(), b.get_float(), b.get_float())
	var drag := b.get_float()
	var fl := int(b.get_u8())
	var s_seq := int(b.get_u16())
	var cax := b.get_float()
	var pbt := b.get_float()
	var pbd := b.get_float()
	var zft := b.get_float()
	var gbt := b.get_float()
	var gbm := b.get_float()
	var strs: Array[String] = ["clear", "", ""]
	for i: int in range(3):
		if b.get_available_bytes() < 1:
			break
		var n := int(b.get_u8())
		if n > 0 and b.get_available_bytes() >= n:
			var res := b.get_data(n)
			if res[0] == OK:
				strs[i] = (res[1] as PackedByteArray).get_string_from_utf8()
		elif n == 0:
			strs[i] = ""
	return {
		"pid": pid,
		"cpos": cp,
		"vel": vl,
		"kind": strs[0],
		"drag": drag,
		"js": (fl & 1) != 0,
		"bh": (fl & 2) != 0,
		"sk": strs[1],
		"cax": cax,
		"pbt": pbt,
		"pbd": pbd,
		"perf": (fl & 4) != 0,
		"tag": strs[2],
		"zft": zft,
		"gbt": gbt,
		"gbm": gbm,
		"ctr": (fl & 8) != 0,
		"is_srv": (fl & 16) != 0,
		"s_seq": s_seq,
	}


func refresh_cloud_identity() -> void:
	if is_cloud_connected():
		_send_ws_hello()


func _send_ws_hello() -> void:
	var tok := BackendClient.access_token if BackendClient != null else ""
	var msg := {
		"t": "hello",
		"token": tok,
		"name": str(ProfileStore.data.get("display_name", "YunaPlayer")),
		"outfit_id": ProfileStore.get_equipped_outfit_id(),
		"racket_id": ProfileStore.get_equipped_racket_id(),
		"mmr": int(ProfileStore.data.get("mmr", 1000)),
		"platform": PlatformProfile.profile_name(),
	}
	if _ws_match_reconnecting and _ws_match_saved_room != "" and _ws_reconnect_token != "":
		msg["reconnect_room"] = _ws_match_saved_room
		msg["reconnect_token"] = _ws_reconnect_token
	_ws_send_json(msg)


func _poll_cloud_ws(delta: float) -> void:
	if _ws_match_reconnecting:
		_ws_match_grace_left = maxf(0.0, _ws_match_grace_left - delta)
		if _ws_match_grace_left <= 0.0:
			_ws_match_reconnecting = false
			_ws_match_last_grace_sec = -1
			_ws_match_saved_room = ""
			_ws_connect_elapsed = 0.0
			if _ws != null:
				_ws.close()
				_ws = null
			_ws_connected = false
			is_online_active = false
			is_in_online_match = false
			cloud_room_code = ""
			cloud_host_peer_id = 0
			roster.clear()
			room_spectators.clear()
			local_reconnecting_changed.emit(false, 0)
			peer_disconnected_notice.emit("Máy chủ Online")
			transport = Transport.NONE
			return
		var cur_sec := int(ceil(_ws_match_grace_left))
		if cur_sec != _ws_match_last_grace_sec:
			_ws_match_last_grace_sec = cur_sec
			local_reconnecting_changed.emit(true, cur_sec)
		if _ws == null:
			_ws_match_retry_cd -= delta
			if _ws_match_retry_cd <= 0.0:
				_ws_match_retry_cd = 1.25
				_ws_connect_elapsed = 0.0
				_ws = WebSocketPeer.new()
				_ws.outbound_buffer_size = 524288
				_ws.inbound_buffer_size = 524288
				if _ws.connect_to_url(_ws_url) != OK:
					_ws = null
				else:
					_ws_connected = false
					_ws_hello_sent = false
			return

	if _ws == null:
		if _ws_want_reconnect and _ws_reconnect_timer > 0.0:
			_ws_reconnect_timer -= delta
			if _ws_reconnect_timer <= 0.0:
				connect_cloud(_ws_url, _ws_save_pref, true)
		return
	_ws.poll()
	var st := _ws.get_ready_state()

	if st == WebSocketPeer.STATE_CONNECTING:
		_ws_connect_elapsed += delta
		if _ws_connect_elapsed >= (4.0 if _ws_match_reconnecting else 15.0):
			_ws.close()
			_ws = null
			if _ws_match_reconnecting:
				_ws_match_retry_cd = 0.6
				return
			if not _ws_failover_queue.is_empty():
				_start_ws_attempt(_ws_failover_queue.pop_front())
				return
			is_online_active = false
			cloud_status_changed.emit(false, 0, "Quá thời gian kết nối — đang thử kết nối lại...")
			connection_state_changed.emit("error", "Không phản hồi từ %s" % _ws_url)
			if _ws_want_reconnect:
				_ws_reconnect_timer = 3.0
		return

	if st == WebSocketPeer.STATE_OPEN:
		if not _ws_connected:
			_ws_connected = true
			_ws_hello_sent = true
			_ws_connect_elapsed = 0.0
			_ws_failover_queue.clear()
			if _ws_save_pref and _ws_url != "" and not _ws_match_reconnecting:
				UserSettings.online_relay_url = _ws_url
				UserSettings.api_base_url = derive_http_base(_ws_url)
				UserSettings.save_settings()
			connected_url_changed.emit(_ws_url)
			_send_ws_hello()
			if not _ws_match_reconnecting:
				cloud_status_changed.emit(true, cloud_online_count, "Đã kết nối Cloud Online!")
				connection_state_changed.emit("connected", "Đã kết nối máy chủ Toàn Cầu — Sẵn sàng ghép trận!")

		# Drain all packets in this frame, coalescing multiple queued WORLD_SNAPSHOT frames into ONLY the newest one!
		_ws_pending_snapshot = {}
		while _ws.get_available_packet_count() > 0:
			var pkt := _ws.get_packet()
			var is_str := _ws.was_string_packet()
			if is_str:
				_handle_ws_text(pkt.get_string_from_utf8())
			else:
				_handle_ws_binary(pkt)
		if not _ws_pending_snapshot.is_empty():
			var snap_to_emit := _ws_pending_snapshot
			_ws_pending_snapshot = {}
			net_world_snapshot.emit(snap_to_emit)

		# Live RTT ping every 1.2s over WebSocket
		_ping_timer -= delta
		if _ping_timer <= 0.0:
			_ping_timer = 1.2
			_ws_send_json({"t": "ping", "ts": Time.get_ticks_msec()})
	elif st == WebSocketPeer.STATE_CLOSED:
		var was_connected := _ws_connected
		var was_in_match := is_in_online_match
		_ws = null
		_ws_connected = false
		if _ws_match_reconnecting:
			_ws_match_retry_cd = 1.0
			return
		# Mid-match drop with valid reconnect token -> enter 15s seamless Reconnect Grace instead of instant forfeit!
		if was_connected and was_in_match and not is_spectator and cloud_room_code != "" and _ws_reconnect_token != "":
			_ws_match_reconnecting = true
			_ws_match_saved_room = cloud_room_code
			_ws_match_grace_left = 15.0
			_ws_match_last_grace_sec = 15
			_ws_match_retry_cd = 0.8
			_ws_connect_elapsed = 0.0
			local_reconnecting_changed.emit(true, 15)
			return
		if not was_connected and not _ws_failover_queue.is_empty():
			_start_ws_attempt(_ws_failover_queue.pop_front())
			return
		is_online_active = false
		is_in_online_match = false
		is_quickmatching = false
		is_spectator = false
		spectator_count = 0
		cloud_room_code = ""
		cloud_host_peer_id = 0
		roster.clear()
		room_spectators.clear()
		var msg := "Mất kết nối máy chủ Online — đang tự động kết nối lại..." if (was_connected and _ws_want_reconnect) else ("Mất kết nối máy chủ Online." if was_connected else "Không kết nối được máy chủ Online (%s)" % _ws_url)
		cloud_status_changed.emit(false, 0, msg)
		connection_state_changed.emit("error", msg)
		if was_in_match:
			peer_disconnected_notice.emit("Máy chủ Online")
		if _ws_want_reconnect and not was_in_match:
			_ws_reconnect_timer = 2.5
		else:
			transport = Transport.NONE


func _parse_cloud_roster(raw_roster: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in raw_roster.keys():
		var d := raw_roster[k] as Dictionary
		var pid := int(d.get("peer_id", int(str(k))))
		out[pid] = {
			"peer_id": pid,
			"name": str(d.get("name", "Player")),
			"username": str(d.get("username", "")),
			"verified": bool(d.get("verified", false)),
			"team": int(d.get("team", 0)),
			"role": int(d.get("role", 0)),
			"outfit_id": str(d.get("outfit_id", "blaze_red")),
			"racket_id": str(d.get("racket_id", "solar_flame")),
			"ready": bool(d.get("ready", false)),
			"ping_ms": int(d.get("ping_ms", 0)),
			"platform": str(d.get("platform", "pc")),
			"mmr": int(d.get("mmr", 1000)),
			"is_host": bool(d.get("is_host", false)),
		}
	return out


func _handle_ws_text(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var d := parsed as Dictionary
	var t := str(d.get("t", ""))

	match t:
		"welcome":
			if not _ws_match_reconnecting:
				local_peer_id = int(d.get("peer_id", 100))
				if str(d.get("reconnect_token", "")) != "":
					_ws_reconnect_token = str(d.get("reconnect_token", ""))
			cloud_online_count = int(d.get("online_count", 1))
			cloud_public_rooms = d.get("rooms", []) as Array
			if not _ws_match_reconnecting:
				cloud_status_changed.emit(true, cloud_online_count, "ONLINE · %d đấu thủ trực tuyến" % cloud_online_count)
				cloud_rooms_updated.emit(cloud_public_rooms, cloud_online_count)

		"reconnected":
			local_peer_id = int(d.get("peer_id", local_peer_id))
			if str(d.get("reconnect_token", "")) != "":
				_ws_reconnect_token = str(d.get("reconnect_token", ""))
			cloud_room_code = str(d.get("room_code", _ws_match_saved_room))
			cloud_host_peer_id = int(d.get("host_peer_id", cloud_host_peer_id))
			if d.has("roster") and d["roster"] is Dictionary:
				roster = _parse_cloud_roster(d["roster"] as Dictionary)
			if roster.has(local_peer_id):
				var me_r := roster[local_peer_id] as Dictionary
				local_team = int(me_r.get("team", local_team))
				local_role = int(me_r.get("role", local_role))
			_ws_match_reconnecting = false
			_ws_match_last_grace_sec = -1
			_ws_match_saved_room = ""
			_ws_connect_elapsed = 0.0
			_last_rx_snap_tick = -1
			local_reconnecting_changed.emit(false, 0)
			peer_reconnected_notice.emit("Bạn")

		"reconnect_failed":
			if _ws_match_reconnecting:
				_ws_match_reconnecting = false
				_ws_match_last_grace_sec = -1
				_ws_match_saved_room = ""
				_ws_connect_elapsed = 0.0
				is_in_online_match = false
				cloud_room_code = ""
				roster.clear()
				local_reconnecting_changed.emit(false, 0)
				peer_disconnected_notice.emit("Máy chủ Online")

		"peer_reconnecting":
			peer_reconnecting_notice.emit(str(d.get("name", "Đối thủ")), int(d.get("grace_sec", 15)))

		"peer_reconnected":
			peer_reconnected_notice.emit(str(d.get("name", "Đối thủ")))

		"rooms_list":
			cloud_online_count = int(d.get("online_count", 1))
			cloud_public_rooms = d.get("rooms", []) as Array
			cloud_status_changed.emit(true, cloud_online_count, "ONLINE · %d đấu thủ trực tuyến" % cloud_online_count)
			cloud_rooms_updated.emit(cloud_public_rooms, cloud_online_count)

		"pong":
			var sent := int(d.get("ts", 0))
			if sent > 0:
				var rtt := maxi(1, Time.get_ticks_msec() - sent)
				current_ping_ms = rtt
				ping_updated.emit(rtt)
				_ws_send_json({"t": "report_ping", "ms": rtt})
				if is_client() and is_in_online_match and not is_spectator:
					_ws_send_binary(0, NetPkt.CLIENT_PING, rtt)
			if d.has("online_count"):
				cloud_online_count = int(d["online_count"])

		"queue_status":
			is_quickmatching = bool(d.get("queued", false))
			quickmatch_status_changed.emit(is_quickmatching, str(d.get("mode_id", "1v1")), int(d.get("in_queue", 0)), int(d.get("needed", 2)), bool(d.get("is_ranked", false)))

		"room_state":
			var prev_count := roster.size()
			room_settings = (d.get("settings", {}) as Dictionary).duplicate(true)
			cloud_room_code = str(room_settings.get("room_code", ""))
			cloud_host_peer_id = int(room_settings.get("host_peer_id", 0))
			roster = _parse_cloud_roster(d.get("roster", {}) as Dictionary)
			room_spectators = (d.get("spectators", []) as Array).duplicate(true)
			var in_specs := false
			for sp_v in room_spectators:
				if sp_v is Dictionary and int((sp_v as Dictionary).get("peer_id", -1)) == local_peer_id:
					in_specs = true
					break
			is_spectator = in_specs or ((not roster.has(local_peer_id)) and bool(d.get("is_spectator", false)))
			spectator_count = room_spectators.size() if not room_spectators.is_empty() else int(room_settings.get("spectators", 0))
			if is_spectator:
				local_team = 0
				local_role = -1
			elif roster.has(local_peer_id):
				var me := roster[local_peer_id] as Dictionary
				local_team = int(me.get("team", 0))
				local_role = int(me.get("role", 0))
			if not is_spectator and roster.size() > prev_count:
				AudioManager.play_online_join()
			room_settings_updated.emit(room_settings)
			roster_updated.emit(roster)
			spectator_count_updated.emit(spectator_count)

		"left_room":
			is_spectator = false
			spectator_count = 0
			cloud_room_code = ""
			cloud_host_peer_id = 0
			roster.clear()
			room_spectators.clear()
			cloud_public_rooms = d.get("rooms", []) as Array
			cloud_online_count = int(d.get("online_count", cloud_online_count))
			roster_updated.emit(roster)
			cloud_rooms_updated.emit(cloud_public_rooms, cloud_online_count)

		"spectator_count":
			spectator_count = int(d.get("count", 0))
			spectator_count_updated.emit(spectator_count)

		"spectate_ended":
			var end_msg := str(d.get("msg", "Trận đấu đã kết thúc."))
			is_in_online_match = false
			is_spectator = false
			spectator_count = 0
			cloud_room_code = ""
			cloud_host_peer_id = 0
			roster.clear()
			room_spectators.clear()
			if d.has("rooms") and d["rooms"] is Array:
				cloud_public_rooms = d["rooms"] as Array
			if d.has("online_count"):
				cloud_online_count = int(d["online_count"])
			cloud_rooms_updated.emit(cloud_public_rooms, cloud_online_count)
			spectate_ended.emit(end_msg)

		"chat":
			chat_received.emit(str(d.get("sender", "Player")), str(d.get("text", "")), int(d.get("team", 0)))

		"launch_match":
			is_quickmatching = false
			is_in_online_match = true
			_last_rx_snap_tick = -1
			_tx_snap_tick = 0
			_remote_inputs.clear()
			_remote_pending_bits.clear()
			_remote_last_action_tick.clear()
			_remote_applied_tick.clear()
			var cfg := (d.get("cfg", {}) as Dictionary).duplicate(true)
			cloud_host_peer_id = int(cfg.get("host_peer_id", cloud_host_peer_id))
			cloud_room_code = str(cfg.get("room_code", cloud_room_code))
			is_spectator = bool(cfg.get("is_spectator", false))
			spectator_count = int(cfg.get("spectator_count", spectator_count))
			if cfg.has("roster") and cfg["roster"] is Dictionary:
				roster = _parse_cloud_roster(cfg["roster"] as Dictionary)
				cfg["roster"] = roster.duplicate(true)
			if is_spectator:
				local_team = 0
				local_role = -1
			elif roster.has(local_peer_id):
				var me := roster[local_peer_id] as Dictionary
				local_team = int(me.get("team", 0))
				local_role = int(me.get("role", 0))
			match_launch_received.emit(cfg)

		"return_lobby":
			var was_match := is_in_online_match
			is_in_online_match = false
			if was_match:
				return_to_lobby_received.emit()

		"peer_left":
			var pname := str(d.get("name", "Đối thủ"))
			if d.has("new_host_id"):
				cloud_host_peer_id = int(d["new_host_id"])
			var pid := int(d.get("peer_id", -1))
			_remote_inputs.erase(pid)
			_remote_pending_bits.erase(pid)
			_remote_last_action_tick.erase(pid)
			_remote_applied_tick.erase(pid)
			peer_disconnected_notice.emit(pname)

		"banned":
			var bmsg := str(d.get("msg", "Tài khoản đã bị khóa"))
			_ws_want_reconnect = false
			disconnect_all()
			cloud_status_changed.emit(false, 0, bmsg)
			connection_state_changed.emit("error", bmsg)

		"error":
			connection_state_changed.emit("error", str(d.get("msg", "Lỗi máy chủ Online")))


func _handle_ws_binary(raw: PackedByteArray) -> void:
	if raw.size() < 7:
		return
	var buf := StreamPeerBuffer.new()
	buf.data_array = raw
	var _route_mode := buf.get_u8()
	var sender_id := int(buf.get_u32())
	var pkt_kind := int(buf.get_u8())
	var payload_bytes := raw.slice(6)
	if pkt_kind == NetPkt.WORLD_SNAPSHOT:
		if is_client():
			var snap := unpack_world_snapshot(payload_bytes)
			if not snap.is_empty():
				var st_tick := int(snap.get("tick", 0))
				if st_tick > _last_rx_snap_tick:
					_last_rx_snap_tick = st_tick
					_ws_pending_snapshot = snap
		return
	if pkt_kind == NetPkt.EVENT_STRUCK:
		if is_client():
			var struck := unpack_event_struck(payload_bytes)
			if not struck.is_empty():
				_ws_pending_snapshot = {}
				net_event_struck.emit(struck)
		return
	var data: Variant = bytes_to_var(payload_bytes)

	match pkt_kind:
		NetPkt.CLIENT_INPUT:
			if is_host() and data is PackedByteArray and (data as PackedByteArray).size() >= 23:
				_ingest_client_input(sender_id, data as PackedByteArray)
		NetPkt.CLIENT_ACTION:
			if is_host() and data is Array and (data as Array).size() >= 5:
				var a := data as Array
				_ingest_client_action(sender_id, int(a[0]), int(a[1]), float(a[2]), float(a[3]), bool(a[4]))
		NetPkt.CLIENT_PING:
			if is_host() and roster.has(sender_id):
				roster[sender_id]["ping_ms"] = clampi(int(data), 1, 999)
		NetPkt.EVENT_STRUCK:
			if is_client() and data is Dictionary:
				_ws_pending_snapshot = {}
				net_event_struck.emit(data as Dictionary)
		NetPkt.EVENT_SKILL:
			if is_client() and data is Array and (data as Array).size() >= 4:
				_ws_pending_snapshot = {}
				var a := data as Array
				net_event_skill_triggered.emit(int(a[0]), StringName(str(a[1])), a[2] as Vector2, bool(a[3]))
		NetPkt.EVENT_PLAYER_FX:
			if is_client() and data is Array and (data as Array).size() >= 5:
				var a := data as Array
				net_event_player_fx.emit(int(a[0]), StringName(str(a[1])), a[2] as Vector3, a[3] as Vector3, bool(a[4]))
		NetPkt.EVENT_NET_CLIP:
			if is_client() and data is Array and (data as Array).size() >= 3:
				var a := data as Array
				net_event_net_clipped.emit(a[0] as Vector3, float(a[1]), StringName(str(a[2])))
		NetPkt.EVENT_POINT:
			if is_client() and data is Dictionary:
				_ws_pending_snapshot = {}
				net_event_point_scored.emit(data as Dictionary)
		NetPkt.EVENT_SERVE_RESET:
			if is_client() and data is Dictionary:
				_ws_pending_snapshot = {}
				net_event_serve_reset.emit(data as Dictionary)
		NetPkt.EVENT_CHILL:
			if is_client() and data is Array and (data as Array).size() >= 2:
				var a := data as Array
				net_event_chill_applied.emit(int(a[0]), float(a[1]))
		NetPkt.QUICK_EMOTE:
			if data is Array and (data as Array).size() >= 3:
				var a := data as Array
				net_event_quick_emote.emit(int(a[0]), str(a[1]), str(a[2]))
		NetPkt.EVENT_PORTAL_WARP:
			if is_client() and data is Array and (data as Array).size() >= 2:
				var a := data as Array
				net_event_portal_warped.emit(a[0] as Vector3, a[1] as Vector3)
		NetPkt.EVENT_STATUS:
			if is_client() and data is Array and (data as Array).size() >= 3:
				var a := data as Array
				net_event_status_applied.emit(int(a[0]), StringName(str(a[1])), float(a[2]))


# ==============================================================================
# 2. DIRECT LAN ENET UDP TRANSPORT (ZERO-INTERNET LOCAL WI-FI PLAY)
# ==============================================================================

func host_room(room_name: String, mode_id: String = "1v1", court_id: String = "indoor_maple", match_points: int = 11, port: int = DEFAULT_PORT, dedicated: bool = false, ai_diff: String = "normal") -> int:
	disconnect_all()
	_enet = ENetMultiplayerPeer.new()
	var err := _enet.create_server(port, 8)
	if err != OK:
		_enet = null
		connection_state_changed.emit("error", "Không thể mở cổng UDP %d (mã lỗi %d)" % [port, err])
		return err

	multiplayer.multiplayer_peer = _enet
	transport = Transport.LAN_ENET
	is_online_active = true
	is_in_online_match = false
	is_dedicated_server = dedicated
	local_peer_id = 1
	host_port = port
	current_ping_ms = 0

	var display_name := str(ProfileStore.data.get("display_name", "YunaPlayer")) if (not dedicated and ProfileStore != null) else "DedicatedServer"
	room_settings = {
		"room_name": room_name if room_name.strip_edges() != "" else ("Phòng của " + display_name),
		"room_code": "",
		"mode_id": mode_id,
		"court_id": court_id,
		"match_points": match_points,
		"ai_diff": ai_diff if (ai_diff == "easy" or ai_diff == "normal" or ai_diff == "pro") else "normal",
		"host_name": display_name,
		"port": port,
		"dedicated": dedicated,
	}
	roster.clear()
	_remote_inputs.clear()
	_remote_pending_bits.clear()
	_remote_last_action_tick.clear()
	_remote_applied_tick.clear()

	if not dedicated:
		local_team = 0
		local_role = 0
		roster[1] = {
			"peer_id": 1,
			"name": display_name,
			"team": 0,
			"role": 0,
			"outfit_id": ProfileStore.get_equipped_outfit_id(),
			"racket_id": ProfileStore.get_equipped_racket_id(),
			"ready": true,
			"ping_ms": 0,
			"platform": PlatformProfile.profile_name(),
			"is_host": true,
		}
	else:
		local_team = -1
		local_role = -1

	_start_lan_broadcast()
	connection_state_changed.emit("hosting", "Đang mở phòng LAN trên cổng UDP %d" % port)
	room_settings_updated.emit(room_settings.duplicate(true))
	roster_updated.emit(roster.duplicate(true))
	return OK


func join_room(host_ip: String, port: int = DEFAULT_PORT) -> int:
	disconnect_all()
	var clean_ip := host_ip.strip_edges()
	if clean_ip == "":
		clean_ip = "127.0.0.1"
	_enet = ENetMultiplayerPeer.new()
	var err := _enet.create_client(clean_ip, port)
	if err != OK:
		_enet = null
		connection_state_changed.emit("error", "Không thể kết nối tới %s:%d (lỗi %d)" % [clean_ip, port, err])
		return err

	multiplayer.multiplayer_peer = _enet
	transport = Transport.LAN_ENET
	is_online_active = true
	is_in_online_match = false
	is_dedicated_server = false
	host_port = port
	roster.clear()
	connection_state_changed.emit("connecting", "Đang kết nối LAN tới %s:%d..." % [clean_ip, port])
	return OK


func disconnect_all(for_shutdown: bool = false) -> void:
	_stop_lan_broadcast()
	stop_lan_scan()
	if _ws != null:
		_ws.close()
		_ws = null
	_ws_connected = false
	_ws_hello_sent = false
	_ws_want_reconnect = false
	_ws_reconnect_timer = 0.0
	_ws_connect_elapsed = 0.0
	_ws_match_reconnecting = false
	_ws_match_grace_left = 0.0
	_ws_match_last_grace_sec = -1
	_ws_match_saved_room = ""
	_ws_failover_queue.clear()
	cloud_room_code = ""
	cloud_host_peer_id = 0
	is_quickmatching = false
	transport = Transport.NONE

	is_online_active = false
	is_in_online_match = false
	is_dedicated_server = false
	is_spectator = false
	spectator_count = 0
	local_team = 0
	local_role = 0
	current_ping_ms = 0
	roster.clear()
	room_spectators.clear()
	_remote_inputs.clear()
	_remote_pending_bits.clear()
	_remote_last_action_tick.clear()
	_remote_applied_tick.clear()
	if _enet != null:
		_enet.close()
		_enet = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null if for_shutdown else OfflineMultiplayerPeer.new()


# ------------------------------------------------------------------------------
# LAN AUTO-DISCOVERY (UDP Beacon on port 7779)
# ------------------------------------------------------------------------------

func _start_lan_broadcast() -> void:
	_stop_lan_broadcast()
	if PlatformProfile.is_web():
		return
	_lan_broadcaster = PacketPeerUDP.new()
	_lan_broadcaster.set_broadcast_enabled(true)
	_lan_broadcast_timer = 0.05


func _stop_lan_broadcast() -> void:
	if _lan_broadcaster != null:
		_lan_broadcaster.close()
		_lan_broadcaster = null


func start_lan_scan() -> void:
	stop_lan_scan()
	if PlatformProfile.is_web():
		return
	discovered_lan_rooms.clear()
	_lan_listener = PacketPeerUDP.new()
	var err := _lan_listener.bind(LAN_DISCOVERY_PORT)
	if err != OK:
		_lan_listener.close()
		_lan_listener = null


func stop_lan_scan() -> void:
	if _lan_listener != null:
		_lan_listener.close()
		_lan_listener = null


func _process(delta: float) -> void:
	# 0. Poll Cloud WebSocket Relay at full framerate!
	if transport == Transport.CLOUD_WS:
		_poll_cloud_ws(delta)

	# 1. LAN Host broadcasts room beacon
	if _lan_broadcaster != null and transport == Transport.LAN_ENET and is_host() and not is_in_online_match:
		_lan_broadcast_timer -= delta
		if _lan_broadcast_timer <= 0.0:
			_lan_broadcast_timer = 0.85
			var payload := {
				"magic": LAN_BEACON_MAGIC,
				"room_name": str(room_settings.get("room_name", "Phòng Cầu Lông")),
				"host_name": str(room_settings.get("host_name", "Host")),
				"mode_id": str(room_settings.get("mode_id", "1v1")),
				"court_id": str(room_settings.get("court_id", "indoor_maple")),
				"match_points": int(room_settings.get("match_points", 11)),
				"ai_diff": str(room_settings.get("ai_diff", "normal")),
				"players": roster.size(),
				"max_players": get_max_slots(),
				"port": host_port,
			}
			var raw := JSON.stringify(payload).to_utf8_buffer()
			_lan_broadcaster.set_dest_address("255.255.255.255", LAN_DISCOVERY_PORT)
			_lan_broadcaster.put_packet(raw)
			_lan_broadcaster.set_dest_address("127.0.0.1", LAN_DISCOVERY_PORT)
			_lan_broadcaster.put_packet(raw)

	# 2. LAN Client listens for room beacons
	if _lan_listener != null:
		var changed := false
		while _lan_listener.get_available_packet_count() > 0:
			var pkt := _lan_listener.get_packet()
			var sender_ip := _lan_listener.get_packet_ip()
			var parsed: Variant = JSON.parse_string(pkt.get_string_from_utf8())
			if parsed is Dictionary and str((parsed as Dictionary).get("magic", "")) == LAN_BEACON_MAGIC:
				var d := parsed as Dictionary
				var rport := int(d.get("port", DEFAULT_PORT))
				var key := "%s:%d" % [sender_ip, rport]
				d["ip"] = sender_ip
				d["last_seen"] = Time.get_ticks_msec()
				discovered_lan_rooms[key] = d
				changed = true
		_lan_prune_timer -= delta
		if _lan_prune_timer <= 0.0:
			_lan_prune_timer = 1.0
			var now := Time.get_ticks_msec()
			var stale: Array[String] = []
			for k: String in discovered_lan_rooms.keys():
				if now - int((discovered_lan_rooms[k] as Dictionary).get("last_seen", 0)) > 3500:
					stale.append(k)
			for sk: String in stale:
				discovered_lan_rooms.erase(sk)
				changed = true
		if changed:
			lan_rooms_updated.emit(discovered_lan_rooms.values())

	# 3. Live RTT Ping for LAN ENet Client
	if transport == Transport.LAN_ENET and is_client() and multiplayer.get_peers().size() > 0:
		_ping_timer -= delta
		if _ping_timer <= 0.0:
			_ping_timer = 1.0
			rpc_id(1, "_rpc_ping", Time.get_ticks_msec())


# ------------------------------------------------------------------------------
# ENET MULTIPLAYER LIFECYCLE CALLBACKS
# ------------------------------------------------------------------------------

func _on_peer_connected(peer_id: int) -> void:
	if transport != Transport.LAN_ENET or not is_host():
		return
	var slot := _allocate_free_slot()
	if slot.is_empty():
		if _enet != null:
			_enet.disconnect_peer(peer_id)
		return
	roster[peer_id] = {
		"peer_id": peer_id,
		"name": "Player_%d" % peer_id,
		"team": int(slot["team"]),
		"role": int(slot["role"]),
		"outfit_id": "striker_blue",
		"racket_id": "aero_swift",
		"ready": false,
		"ping_ms": 0,
		"platform": "pc",
		"is_host": false,
	}
	_broadcast_lobby_state()
	AudioManager.play_online_join()


func _on_peer_disconnected(peer_id: int) -> void:
	if transport != Transport.LAN_ENET or not is_host():
		return
	var pname := "Đối thủ"
	if roster.has(peer_id):
		pname = str((roster[peer_id] as Dictionary).get("name", pname))
		roster.erase(peer_id)
	_remote_inputs.erase(peer_id)
	_remote_pending_bits.erase(peer_id)
	_remote_last_action_tick.erase(peer_id)
	_remote_applied_tick.erase(peer_id)
	_broadcast_lobby_state()
	peer_disconnected_notice.emit(pname)
	if is_in_online_match:
		rpc("_rpc_peer_left_notice", pname)


func _on_connected_to_server() -> void:
	if transport != Transport.LAN_ENET:
		return
	local_peer_id = multiplayer.get_unique_id()
	connection_state_changed.emit("connected", "Đã vào phòng LAN thành công!")
	AudioManager.play_online_join()
	var pname := str(ProfileStore.data.get("display_name", "YunaPlayer"))
	rpc_id(1, "_rpc_register_player", pname, ProfileStore.get_equipped_outfit_id(), ProfileStore.get_equipped_racket_id())


func _on_connection_failed() -> void:
	if transport != Transport.LAN_ENET:
		return
	disconnect_all()
	connection_state_changed.emit("error", "Kết nối LAN thất bại — Kiểm tra lại IP/Port!")


func _on_server_disconnected() -> void:
	if transport != Transport.LAN_ENET:
		return
	var was_in_match := is_in_online_match
	disconnect_all()
	connection_state_changed.emit("disconnected", "Chủ phòng đã đóng kết nối.")
	if was_in_match:
		peer_disconnected_notice.emit("Chủ phòng")


func _allocate_free_slot() -> Dictionary:
	var mode_id := str(room_settings.get("mode_id", "1v1"))
	var order: Array = [[0, 0], [1, 0]]
	if mode_id == "2v2_coop":
		order = [[0, 0], [0, 1]]
	elif mode_id == "2v2":
		order = [[0, 0], [1, 0], [0, 1], [1, 1]]
	for pair in order:
		var arr := pair as Array
		var t: int = int(arr[0])
		var r: int = int(arr[1])
		if find_peer_for_slot(t, r).is_empty():
			return {"team": t, "role": r}
	return {}


func _broadcast_lobby_state() -> void:
	if transport != Transport.LAN_ENET or not is_host():
		return
	rpc("_rpc_sync_lobby", room_settings, roster)


# ==============================================================================
# 3. UNIFIED PUBLIC LOBBY ACTIONS (WORKS ON BOTH CLOUD WS & LAN ENET!)
# ==============================================================================

func sync_profile_name(new_name: String) -> void:
	if not is_online_active or new_name.strip_edges() == "":
		return
	if transport == Transport.CLOUD_WS and is_cloud_connected():
		if is_in_room():
			_ws_send_json({
				"t": "update_loadout",
				"outfit_id": ProfileStore.get_equipped_outfit_id(),
				"racket_id": ProfileStore.get_equipped_racket_id(),
				"name": new_name,
			})
		else:
			_ws_send_json({
				"t": "hello",
				"name": new_name,
				"outfit_id": ProfileStore.get_equipped_outfit_id(),
				"racket_id": ProfileStore.get_equipped_racket_id(),
				"mmr": int(ProfileStore.data.get("mmr", 1000)),
				"platform": PlatformProfile.profile_name(),
			})


func update_my_loadout(outfit_id: String, racket_id: String) -> void:
	if not is_online_active:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_json({
			"t": "update_loadout",
			"outfit_id": outfit_id,
			"racket_id": racket_id,
			"name": str(ProfileStore.data.get("display_name", "YunaPlayer")),
		})
		return
	if is_host():
		if roster.has(1):
			roster[1]["outfit_id"] = outfit_id
			roster[1]["racket_id"] = racket_id
			_broadcast_lobby_state()
	else:
		rpc_id(1, "_rpc_update_loadout", outfit_id, racket_id)


func toggle_ready() -> void:
	if not is_online_active:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_json({"t": "toggle_ready"})
		return
	if is_host():
		if roster.has(1):
			roster[1]["ready"] = not bool(roster[1].get("ready", false))
			_broadcast_lobby_state()
	else:
		rpc_id(1, "_rpc_toggle_ready")


func switch_my_team() -> void:
	if not is_online_active:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_json({"t": "switch_team"})
		return
	if is_host():
		_try_switch_peer_team(1)
	else:
		rpc_id(1, "_rpc_switch_team")


func host_update_settings(mode_id: String, court_id: String, match_points: int, is_public: bool = true, ai_diff: String = "") -> void:
	if not is_host():
		return
	var eff_diff := ai_diff if (ai_diff == "easy" or ai_diff == "normal" or ai_diff == "pro") else str(room_settings.get("ai_diff", "normal"))
	if transport == Transport.CLOUD_WS:
		_ws_send_json({
			"t": "update_settings",
			"mode_id": mode_id,
			"court_id": court_id,
			"match_points": match_points,
			"ai_diff": eff_diff,
			"is_public": is_public,
		})
		return
	if (mode_id == "1v1" or mode_id == "2v2_coop") and roster.size() > 2:
		connection_state_changed.emit("error", "Không thể đổi chế độ khi phòng đang có hơn 2 người!")
		return
	var prev_mode := str(room_settings.get("mode_id", "1v1"))
	room_settings["mode_id"] = mode_id
	room_settings["court_id"] = court_id
	room_settings["match_points"] = match_points
	room_settings["ai_diff"] = eff_diff
	if mode_id == "2v2_coop":
		var slots_coop: Array = [[0, 0], [0, 1]]
		var idx := 0
		for pid in roster.keys():
			var sl := slots_coop[mini(idx, 1)] as Array
			roster[pid]["team"] = int(sl[0])
			roster[pid]["role"] = int(sl[1])
			if int(pid) == local_peer_id:
				local_team = int(sl[0])
				local_role = int(sl[1])
			idx += 1
	elif mode_id == "1v1" or (prev_mode == "2v2_coop" and mode_id == "2v2"):
		var slots_pvp: Array = [[0, 0], [1, 0], [0, 1], [1, 1]]
		var idx := 0
		for pid in roster.keys():
			var sl := slots_pvp[mini(idx, 3)] as Array
			roster[pid]["team"] = int(sl[0])
			roster[pid]["role"] = int(sl[1])
			if int(pid) == local_peer_id:
				local_team = int(sl[0])
				local_role = int(sl[1])
			idx += 1
	_broadcast_lobby_state()


func send_chat(text: String) -> void:
	var clean := text.strip_edges().substr(0, 120)
	if clean == "" or not is_online_active:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_json({"t": "chat", "text": clean})
		return
	if is_host():
		var info := roster.get(1, {}) as Dictionary
		rpc("_rpc_chat_broadcast", str(info.get("name", "Host")), clean, int(info.get("team", 0)))
	else:
		rpc_id(1, "_rpc_chat_submit", clean)


func host_start_match() -> bool:
	if not is_host():
		return false
	if roster.size() < 2 and not is_dedicated_server:
		return false
	if transport == Transport.CLOUD_WS:
		_ws_send_json({"t": "start_match"})
		return true
	is_in_online_match = true
	_remote_inputs.clear()
	_remote_pending_bits.clear()
	_remote_last_action_tick.clear()
	_remote_applied_tick.clear()
	var cfg := {
		"mode_id": str(room_settings.get("mode_id", "1v1")),
		"court_id": str(room_settings.get("court_id", "indoor_maple")),
		"match_points": int(room_settings.get("match_points", 11)),
		"ai_diff": str(room_settings.get("ai_diff", "normal")),
		"is_ranked": false,
		"roster": roster.duplicate(true),
		"dedicated": is_dedicated_server,
	}
	rpc("_rpc_launch_match", cfg)
	return true


func return_to_lobby_state() -> void:
	is_in_online_match = false


func host_return_to_lobby() -> void:
	if transport == Transport.CLOUD_WS:
		if is_host():
			_ws_send_json({"t": "return_lobby"})
		else:
			is_in_online_match = false
			return_to_lobby_received.emit()
		return
	if is_host():
		is_in_online_match = false
		rpc("_rpc_return_to_lobby")
	else:
		is_in_online_match = false
		return_to_lobby_received.emit()


# ==============================================================================
# 4. UNIFIED 60Hz IN-MATCH NETWORK TRANSPORT (CLOUD WS BINARY + LAN ENET RPC!)
# ==============================================================================

func send_local_input(inp: InputFrame, dt: float = 0.016) -> void:
	if not is_client() or not is_in_online_match or is_spectator:
		return
	if transport == Transport.CLOUD_WS:
		# Cloud TCP sweet-spot: 0ms immediate send on any edge click, held-state toggle (Space hold/release),
		# or direction change; 30Hz while moving/holding, 12Hz idle heartbeat!
		_ws_input_accum += dt
		var held_mask := InputFrame.ACTION_JUMP_HELD | InputFrame.ACTION_FOCUS
		var edge_bits := inp.action_bits & ~held_mask
		var held_bits := inp.action_bits & held_mask
		var held_changed := held_bits != _ws_last_held_bits
		var is_moving := inp.move_xz.length_squared() > 0.0025
		var move_changed := inp.move_xz.distance_squared_to(_ws_last_sent_move) > 0.0025
		var pos_changed := inp.has_client_pos and inp.client_pos_xz.distance_squared_to(_ws_last_sent_pos) > 0.0036
		var interval := (1.0 / 30.0) if (is_moving or pos_changed or held_bits != 0) else (1.0 / 12.0)
		if edge_bits != 0 or held_changed or move_changed or _ws_input_accum >= interval:
			_ws_input_accum = 0.0
			_ws_last_sent_move = inp.move_xz
			_ws_last_held_bits = held_bits
			if inp.has_client_pos:
				_ws_last_sent_pos = inp.client_pos_xz
			_ws_send_binary(0, NetPkt.CLIENT_INPUT, inp.to_bytes())
		return
	rpc_id(1, "_rpc_client_input", inp.to_bytes())
	var enet_edges := inp.action_bits & ~(InputFrame.ACTION_JUMP_HELD | InputFrame.ACTION_FOCUS)
	if enet_edges != 0:
		rpc_id(1, "_rpc_client_action", inp.tick, enet_edges, inp.aim_world.x, inp.aim_world.y, inp.has_aim)


func flush_remote_actions() -> void:
	# Discard any stale click/serve bits & pre-reset client positions during POINT_SCORED / SERVE reset!
	for pid in _remote_inputs.keys():
		var f: InputFrame = _remote_inputs[pid]
		if f != null:
			f.clear_edges()
			f.has_client_pos = false
	_remote_pending_bits.clear()


func consume_remote_input(peer_id: int) -> InputFrame:
	var base: InputFrame = _remote_inputs.get(peer_id, null)
	var out := InputFrame.new()
	if base != null:
		out.tick = base.tick
		var age_ms := Time.get_ticks_msec() - int(_remote_input_recv_msec.get(peer_id, 0))
		out.move_xz = base.move_xz if age_ms <= 350 else Vector2.ZERO
		out.aim_world = base.aim_world
		out.has_aim = base.has_aim
		out.action_bits = base.action_bits
		out.client_pos_xz = base.client_pos_xz
		out.has_client_pos = base.has_client_pos
		_remote_applied_tick[peer_id] = base.tick
		base.clear_edges()
	var pending := int(_remote_pending_bits.get(peer_id, 0))
	if pending != 0:
		out.action_bits |= pending
		_remote_pending_bits[peer_id] = 0
	return out


func broadcast_world_snapshot(snap: Dictionary) -> void:
	if not is_host() or not is_in_online_match:
		return
	_tx_snap_tick += 1
	var packed := pack_world_snapshot(snap, _tx_snap_tick)
	if transport == Transport.CLOUD_WS:
		_ws_send_binary(1, NetPkt.WORLD_SNAPSHOT, packed)
		return
	rpc("_rpc_world_snapshot_bin", packed)


func broadcast_event_struck(data: Dictionary) -> void:
	if not is_host() or not is_in_online_match:
		return
	var packed := pack_event_struck(data)
	if transport == Transport.CLOUD_WS:
		_ws_send_binary(1, NetPkt.EVENT_STRUCK, packed)
		return
	rpc("_rpc_event_struck_bin", packed)


func broadcast_event_skill_triggered(player_id: int, skill_id: StringName, aim_world: Vector2, has_aim: bool) -> void:
	if not is_host() or not is_in_online_match:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_binary(1, NetPkt.EVENT_SKILL, [player_id, String(skill_id), aim_world, has_aim])
		return
	rpc("_rpc_event_skill_triggered", player_id, String(skill_id), aim_world, has_aim)


func broadcast_event_player_fx(player_id: int, fx_kind: StringName, pos: Vector3, dir: Vector3 = Vector3.ZERO, extra: bool = false) -> void:
	if not is_host() or not is_in_online_match:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_binary(1, NetPkt.EVENT_PLAYER_FX, [player_id, String(fx_kind), pos, dir, extra])
		return
	rpc("_rpc_event_player_fx", player_id, String(fx_kind), pos, dir, extra)


func broadcast_event_net_clipped(pos: Vector3, intensity: float, kind: StringName) -> void:
	if not is_host() or not is_in_online_match:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_binary(1, NetPkt.EVENT_NET_CLIP, [pos, intensity, String(kind)])
		return
	rpc("_rpc_event_net_clipped", pos, intensity, String(kind))


func broadcast_event_point_scored(data: Dictionary) -> void:
	if not is_host() or not is_in_online_match:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_binary(1, NetPkt.EVENT_POINT, data)
		return
	rpc("_rpc_event_point_scored", data)


func broadcast_event_serve_reset(data: Dictionary) -> void:
	if not is_host() or not is_in_online_match:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_binary(1, NetPkt.EVENT_SERVE_RESET, data)
		return
	rpc("_rpc_event_serve_reset", data)


func broadcast_event_chill_applied(target_player_id: int, duration: float) -> void:
	if not is_host() or not is_in_online_match:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_binary(1, NetPkt.EVENT_CHILL, [target_player_id, duration])
		return
	rpc("_rpc_event_chill_applied", target_player_id, duration)


func broadcast_event_portal_warp(entry_pos: Vector3, exit_pos: Vector3) -> void:
	if not is_host() or not is_in_online_match:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_binary(1, NetPkt.EVENT_PORTAL_WARP, [entry_pos, exit_pos])
		return
	rpc("_rpc_event_portal_warp", entry_pos, exit_pos)


func broadcast_event_status(target_player_id: int, status_kind: StringName, duration: float) -> void:
	if not is_host() or not is_in_online_match:
		return
	if transport == Transport.CLOUD_WS:
		_ws_send_binary(1, NetPkt.EVENT_STATUS, [target_player_id, String(status_kind), duration])
		return
	rpc("_rpc_event_status_applied", target_player_id, String(status_kind), duration)


func send_quick_emote(emote_text: String) -> void:
	if not is_online_active or not is_in_online_match or is_spectator:
		return
	if transport == Transport.CLOUD_WS:
		var me := roster.get(local_peer_id, {}) as Dictionary
		_ws_send_binary(2, NetPkt.QUICK_EMOTE, [int(me.get("team", local_team)), str(me.get("name", "Player")), emote_text.substr(0, 32)])
		return
	if is_host():
		var info := roster.get(1, {}) as Dictionary
		rpc("_rpc_event_quick_emote", int(info.get("team", 0)), str(info.get("name", "Host")), emote_text)
	else:
		rpc_id(1, "_rpc_submit_quick_emote", emote_text)


func _ingest_client_input(sid: int, raw_bytes: PackedByteArray) -> void:
	var f := InputFrame.from_bytes(raw_bytes)
	_remote_input_recv_msec[sid] = Time.get_ticks_msec()
	var held_mask := InputFrame.ACTION_JUMP_HELD | InputFrame.ACTION_FOCUS
	var f_edges := f.action_bits & ~held_mask
	if f_edges != 0:
		var last_t := int(_remote_last_action_tick.get(sid, -1))
		if f.tick <= last_t and f.tick > 0:
			f.clear_edges()
		else:
			_remote_last_action_tick[sid] = f.tick
	var prev: InputFrame = _remote_inputs.get(sid, null)
	if prev != null:
		# Preserve ONLY unconsumed one-shot edge clicks from prev; held states (Space/Focus) come fresh from f!
		f.action_bits |= (prev.action_bits & ~held_mask)
	_remote_inputs[sid] = f


func _ingest_client_action(sid: int, tick: int, action_bits: int, aim_x: float, aim_z: float, has_aim: bool) -> void:
	var last_t := int(_remote_last_action_tick.get(sid, -1))
	if tick <= last_t and tick > 0:
		return
	_remote_last_action_tick[sid] = tick
	_remote_pending_bits[sid] = int(_remote_pending_bits.get(sid, 0)) | action_bits
	var cur: InputFrame = _remote_inputs.get(sid, null)
	if cur == null:
		cur = InputFrame.new()
	cur.aim_world = Vector2(aim_x, aim_z)
	cur.has_aim = has_aim
	_remote_inputs[sid] = cur


# ------------------------------------------------------------------------------
# INTERNAL ENET RPC HANDLERS
# ------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_register_player(display_name: String, outfit_id: String, racket_id: String) -> void:
	if not is_host():
		return
	var sid := multiplayer.get_remote_sender_id()
	if not roster.has(sid):
		return
	roster[sid]["name"] = display_name.substr(0, 20)
	roster[sid]["outfit_id"] = outfit_id
	roster[sid]["racket_id"] = racket_id
	_broadcast_lobby_state()
	if is_dedicated_server and not is_in_online_match:
		_check_dedicated_autostart()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_update_loadout(outfit_id: String, racket_id: String) -> void:
	if not is_host():
		return
	var sid := multiplayer.get_remote_sender_id()
	if roster.has(sid):
		roster[sid]["outfit_id"] = outfit_id
		roster[sid]["racket_id"] = racket_id
		_broadcast_lobby_state()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_toggle_ready() -> void:
	if not is_host():
		return
	var sid := multiplayer.get_remote_sender_id()
	if roster.has(sid):
		roster[sid]["ready"] = not bool(roster[sid].get("ready", false))
		_broadcast_lobby_state()
		if is_dedicated_server and not is_in_online_match:
			_check_dedicated_autostart()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_switch_team() -> void:
	if not is_host():
		return
	_try_switch_peer_team(multiplayer.get_remote_sender_id())


func _try_switch_peer_team(peer_id: int) -> void:
	if not roster.has(peer_id) or is_coop_mode():
		return
	var cur := roster[peer_id] as Dictionary
	var other_team := 1 - int(cur.get("team", 0))
	var max_per_team := 2 if str(room_settings.get("mode_id", "1v1")) == "2v2" else 1
	for r: int in range(max_per_team):
		if find_peer_for_slot(other_team, r).is_empty():
			cur["team"] = other_team
			cur["role"] = r
			if peer_id == local_peer_id:
				local_team = other_team
				local_role = r
			_broadcast_lobby_state()
			return


func _check_dedicated_autostart() -> void:
	if roster.size() < get_max_slots():
		return
	for pid in roster.keys():
		if not bool((roster[pid] as Dictionary).get("ready", false)):
			return
	host_start_match()


@rpc("authority", "call_local", "reliable")
func _rpc_sync_lobby(settings: Dictionary, new_roster: Dictionary) -> void:
	room_settings = settings.duplicate(true)
	roster = new_roster.duplicate(true)
	if roster.has(local_peer_id):
		var me := roster[local_peer_id] as Dictionary
		local_team = int(me.get("team", 0))
		local_role = int(me.get("role", 0))
	room_settings_updated.emit(room_settings)
	roster_updated.emit(roster)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_chat_submit(text: String) -> void:
	if not is_host():
		return
	var sid := multiplayer.get_remote_sender_id()
	var info := roster.get(sid, {}) as Dictionary
	rpc("_rpc_chat_broadcast", str(info.get("name", "Player")), text.substr(0, 120), int(info.get("team", 1)))


@rpc("authority", "call_local", "reliable")
func _rpc_chat_broadcast(sender_name: String, text: String, team: int) -> void:
	chat_received.emit(sender_name, text, team)


@rpc("authority", "call_local", "reliable")
func _rpc_launch_match(cfg: Dictionary) -> void:
	is_in_online_match = true
	_last_rx_snap_tick = -1
	_tx_snap_tick = 0
	roster = (cfg.get("roster", roster) as Dictionary).duplicate(true)
	if roster.has(local_peer_id):
		var me := roster[local_peer_id] as Dictionary
		local_team = int(me.get("team", 0))
		local_role = int(me.get("role", 0))
	match_launch_received.emit(cfg)


@rpc("authority", "call_local", "reliable")
func _rpc_return_to_lobby() -> void:
	is_in_online_match = false
	return_to_lobby_received.emit()


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_ping(sent_msec: int) -> void:
	if not is_host():
		return
	var sid := multiplayer.get_remote_sender_id()
	rpc_id(sid, "_rpc_pong", sent_msec)


@rpc("authority", "call_remote", "unreliable")
func _rpc_pong(sent_msec: int) -> void:
	var rtt := maxi(1, Time.get_ticks_msec() - sent_msec)
	current_ping_ms = rtt
	ping_updated.emit(rtt)
	rpc_id(1, "_rpc_report_ping", rtt)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_report_ping(rtt_ms: int) -> void:
	if not is_host():
		return
	var sid := multiplayer.get_remote_sender_id()
	if roster.has(sid):
		roster[sid]["ping_ms"] = rtt_ms


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_client_input(raw_bytes: PackedByteArray) -> void:
	if not is_host() or raw_bytes.size() < 23:
		return
	_ingest_client_input(multiplayer.get_remote_sender_id(), raw_bytes)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_action(tick: int, action_bits: int, aim_x: float, aim_z: float, has_aim: bool) -> void:
	if not is_host():
		return
	_ingest_client_action(multiplayer.get_remote_sender_id(), tick, action_bits, aim_x, aim_z, has_aim)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_world_snapshot(snap: Dictionary) -> void:
	net_world_snapshot.emit(snap)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_world_snapshot_bin(raw: PackedByteArray) -> void:
	var snap := unpack_world_snapshot(raw)
	if not snap.is_empty():
		var st_tick := int(snap.get("tick", 0))
		if st_tick > _last_rx_snap_tick:
			_last_rx_snap_tick = st_tick
			net_world_snapshot.emit(snap)


@rpc("authority", "call_remote", "reliable")
func _rpc_event_struck(data: Dictionary) -> void:
	net_event_struck.emit(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_event_struck_bin(raw: PackedByteArray) -> void:
	var data := unpack_event_struck(raw)
	if not data.is_empty():
		net_event_struck.emit(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_event_skill_triggered(player_id: int, skill_id: String, aim_world: Vector2, has_aim: bool) -> void:
	net_event_skill_triggered.emit(player_id, StringName(skill_id), aim_world, has_aim)


@rpc("authority", "call_remote", "reliable")
func _rpc_event_player_fx(player_id: int, fx_kind: String, pos: Vector3, dir: Vector3, extra: bool) -> void:
	net_event_player_fx.emit(player_id, StringName(fx_kind), pos, dir, extra)


@rpc("authority", "call_remote", "reliable")
func _rpc_event_net_clipped(pos: Vector3, intensity: float, kind: String) -> void:
	net_event_net_clipped.emit(pos, intensity, StringName(kind))


@rpc("authority", "call_remote", "reliable")
func _rpc_event_point_scored(data: Dictionary) -> void:
	net_event_point_scored.emit(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_event_serve_reset(data: Dictionary) -> void:
	net_event_serve_reset.emit(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_event_chill_applied(target_player_id: int, duration: float) -> void:
	net_event_chill_applied.emit(target_player_id, duration)


@rpc("authority", "call_remote", "reliable")
func _rpc_event_portal_warp(entry_pos: Vector3, exit_pos: Vector3) -> void:
	net_event_portal_warped.emit(entry_pos, exit_pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_event_status_applied(target_player_id: int, status_kind: String, duration: float) -> void:
	net_event_status_applied.emit(target_player_id, StringName(status_kind), duration)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_submit_quick_emote(emote_text: String) -> void:
	if not is_host():
		return
	var sid := multiplayer.get_remote_sender_id()
	var info := roster.get(sid, {}) as Dictionary
	rpc("_rpc_event_quick_emote", int(info.get("team", 1)), str(info.get("name", "Player")), emote_text.substr(0, 32))


@rpc("authority", "call_local", "reliable")
func _rpc_event_quick_emote(team: int, sender_name: String, text: String) -> void:
	net_event_quick_emote.emit(team, sender_name, text)


@rpc("authority", "call_remote", "reliable")
func _rpc_peer_left_notice(peer_name: String) -> void:
	peer_disconnected_notice.emit(peer_name)
