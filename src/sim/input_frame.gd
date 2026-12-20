class_name InputFrame
extends RefCounted

# Minimal 3D Behind-Court Badminton input payload with live directional court aim!
const ACTION_CLEAR: int = 1 << 0   # LMB / J (ground = Clear, mid-air = Jump Smash!)
const ACTION_DROP: int = 1 << 1    # RMB / K (ground = Drop, mid-air = Jump Drop Slice!)
const ACTION_SMASH: int = 1 << 2   # Bot / Mobile 1-tap Jump Smash shortcut
const ACTION_JUMP: int = 1 << 3    # Space = athletic Jump (click LMB/RMB in mid-air to strike!)
const ACTION_SKILL: int = 1 << 4   # Q / E / MMB = Hero Cinematic Ultimate Skill!
const ACTION_DASH: int = 1 << 5    # Left Shift / Double-Tap = Quick Athletic Dash / Diving Save Lunge!
const ACTION_FOCUS: int = 1 << 6   # Hold F / C = Tactical Zone Focus (Bullet-Time Reflex!)
const ACTION_JUMP_HELD: int = 1 << 7 # Held Space = Variable Jump Height (release early = Fake Jump!)

var tick: int = 0
var move_xz: Vector2 = Vector2.ZERO
var aim_world: Vector2 = Vector2(0.0, -4.0)
var has_aim: bool = false
var action_bits: int = 0
var client_pos_xz: Vector2 = Vector2.ZERO
var has_client_pos: bool = false


func has_action(flag: int) -> bool:
	return (action_bits & flag) != 0


func clear_edges() -> void:
	action_bits &= ~(ACTION_CLEAR | ACTION_DROP | ACTION_SMASH | ACTION_JUMP | ACTION_SKILL | ACTION_DASH)


func to_bytes() -> PackedByteArray:
	var buf := StreamPeerBuffer.new()
	buf.put_32(tick)
	buf.put_float(move_xz.x)
	buf.put_float(move_xz.y)
	buf.put_float(aim_world.x)
	buf.put_float(aim_world.y)
	buf.put_u8(1 if has_aim else 0)
	buf.put_u16(action_bits)
	if has_client_pos:
		buf.put_u8(1)
		buf.put_float(client_pos_xz.x)
		buf.put_float(client_pos_xz.y)
	return buf.data_array


static func from_bytes(raw: PackedByteArray) -> InputFrame:
	var f := InputFrame.new()
	var buf := StreamPeerBuffer.new()
	buf.data_array = raw
	f.tick = buf.get_32()
	f.move_xz = Vector2(buf.get_float(), buf.get_float())
	f.aim_world = Vector2(buf.get_float(), buf.get_float())
	f.has_aim = buf.get_u8() != 0
	f.action_bits = buf.get_u16()
	if raw.size() >= 32:
		f.has_client_pos = buf.get_u8() != 0
		f.client_pos_xz = Vector2(buf.get_float(), buf.get_float())
	return f
