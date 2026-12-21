class_name Umpire3D
extends Node3D

# Stylized 3D Chibi Anime BWF Official Umpire seated on the Referee Stand!
# - Live head gaze tracks the shuttlecock back and forth over the net
# - Authentic BWF hand signals: Point Left/Right, OUT (both arms wide), FAULT (arm high), PLAY, MATCH OVER!

const CHIBI_TOON_SHADER: Shader = preload("res://assets/shaders/chibi_toon.gdshader")
const INK_OUTLINE_SHADER: Shader = preload("res://assets/shaders/ink_outline.gdshader")

var _head_pivot: Node3D
var _torso_pivot: Node3D
var _l_arm: Node3D
var _r_arm: Node3D
var _signal_kind: StringName = &"idle"
var _signal_team: int = 0
var _signal_timer: float = 0.0
var _time: float = 0.0
var _mat_cache: Dictionary = {}


func _ready() -> void:
	_build_umpire_mesh()


func _make_toon(col: Color, outline_w: float = 0.015) -> ShaderMaterial:
	var key := "%d_%d" % [col.to_rgba32(), int(round(outline_w * 1000.0))]
	if _mat_cache.has(key):
		return _mat_cache[key] as ShaderMaterial
	var outline := ShaderMaterial.new()
	outline.shader = INK_OUTLINE_SHADER
	outline.set_shader_parameter("outline_color", Color(0.05, 0.06, 0.10, 1.0))
	outline.set_shader_parameter("outline_width", outline_w)

	var m := ShaderMaterial.new()
	m.shader = CHIBI_TOON_SHADER
	m.set_shader_parameter("albedo_color", col)
	m.set_shader_parameter("use_texture", false)
	m.set_shader_parameter("rim_strength", 0.30)
	m.next_pass = outline
	_mat_cache[key] = m
	return m


func _add_part(parent: Node3D, mesh: Mesh, pos: Vector3, col: Color, rot: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _make_toon(col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation = rot
	mi.scale = sc
	parent.add_child(mi)
	return mi


func _build_umpire_mesh() -> void:
	var blazer := Color(0.09, 0.13, 0.24)
	var shirt := Color(0.96, 0.98, 1.0)
	var tie := Color(0.92, 0.20, 0.26)
	var pants := Color(0.14, 0.16, 0.22)
	var skin := Color(1.0, 0.86, 0.74)
	var hair := Color(0.18, 0.16, 0.20)
	var gold := Color(1.0, 0.82, 0.24)

	# Seated Pelvis + Bent Legs resting down the front of the Umpire Chair (+Z is forward toward net!)
	var seat_box := BoxMesh.new()
	seat_box.size = Vector3(0.42, 0.16, 0.34)
	_add_part(self, seat_box, Vector3(0.0, 0.08, 0.0), pants)

	var thigh := CapsuleMesh.new()
	thigh.radius = 0.085; thigh.height = 0.36
	var shin := CapsuleMesh.new()
	shin.radius = 0.075; shin.height = 0.42
	var shoe := BoxMesh.new()
	shoe.size = Vector3(0.14, 0.10, 0.22)
	for sx: float in [-0.12, 0.12]:
		_add_part(self, thigh, Vector3(sx, 0.08, 0.18), pants, Vector3(PI * 0.48, 0.0, 0.0))
		_add_part(self, shin, Vector3(sx, -0.14, 0.32), pants, Vector3(0.08, 0.0, 0.0))
		_add_part(self, shoe, Vector3(sx, -0.34, 0.36), Color(0.08, 0.08, 0.11))

	# Torso Pivot (BWF Official Navy Blazer + White Shirt V-Neck + Red Tie + Gold Badge!)
	_torso_pivot = Node3D.new()
	_torso_pivot.position = Vector3(0.0, 0.16, 0.0)
	add_child(_torso_pivot)

	var torso := CapsuleMesh.new()
	torso.radius = 0.21; torso.height = 0.56
	_add_part(_torso_pivot, torso, Vector3(0.0, 0.26, 0.0), blazer, Vector3.ZERO, Vector3(1.05, 1.0, 0.85))

	var shirt_v := BoxMesh.new()
	shirt_v.size = Vector3(0.15, 0.22, 0.06)
	_add_part(_torso_pivot, shirt_v, Vector3(0.0, 0.36, 0.16), shirt)

	var tie_m := BoxMesh.new()
	tie_m.size = Vector3(0.055, 0.24, 0.035)
	_add_part(_torso_pivot, tie_m, Vector3(0.0, 0.30, 0.188), tie)

	var badge_m := BoxMesh.new()
	badge_m.size = Vector3(0.08, 0.055, 0.02)
	_add_part(_torso_pivot, badge_m, Vector3(0.11, 0.37, 0.175), gold)

	# Left & Right Articulated Arms (Pivot at Shoulders!)
	var arm_m := CapsuleMesh.new()
	arm_m.radius = 0.068; arm_m.height = 0.44
	var hand_m := SphereMesh.new()
	hand_m.radius = 0.078; hand_m.height = 0.156

	_l_arm = Node3D.new()
	_l_arm.position = Vector3(0.24, 0.42, 0.02) # Local +X = Team 1 side (-Z world)
	_torso_pivot.add_child(_l_arm)
	_add_part(_l_arm, arm_m, Vector3(0.04, -0.17, 0.04), blazer, Vector3(-0.35, 0.0, 0.18))
	_add_part(_l_arm, hand_m, Vector3(0.07, -0.35, 0.10), skin)

	_r_arm = Node3D.new()
	_r_arm.position = Vector3(-0.24, 0.42, 0.02) # Local -X = Team 0 side (+Z world)
	_torso_pivot.add_child(_r_arm)
	_add_part(_r_arm, arm_m, Vector3(-0.04, -0.17, 0.04), blazer, Vector3(-0.35, 0.0, -0.18))
	_add_part(_r_arm, hand_m, Vector3(-0.07, -0.35, 0.10), skin)

	# Chibi Head Pivot (Expressive Eyes + Official BWF Headset Mic + Neat Hair + Cap!)
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.56, 0.02)
	_torso_pivot.add_child(_head_pivot)

	var head := SphereMesh.new()
	head.radius = 0.245; head.height = 0.47
	_add_part(_head_pivot, head, Vector3(0.0, 0.20, 0.0), skin)

	# Hair + Official Umpire Visor Cap
	var hair_m := SphereMesh.new()
	hair_m.radius = 0.255; hair_m.height = 0.42
	_add_part(_head_pivot, hair_m, Vector3(0.0, 0.25, -0.04), hair)

	var cap_top := CylinderMesh.new()
	cap_top.top_radius = 0.22; cap_top.bottom_radius = 0.25; cap_top.height = 0.11
	_add_part(_head_pivot, cap_top, Vector3(0.0, 0.41, 0.0), blazer)

	var cap_brim := BoxMesh.new()
	cap_brim.size = Vector3(0.32, 0.025, 0.20)
	_add_part(_head_pivot, cap_brim, Vector3(0.0, 0.365, 0.20), gold, Vector3(0.12, 0.0, 0.0))

	# Crisp Anime Eyes & Glasses!
	var eye_m := SphereMesh.new()
	eye_m.radius = 0.036; eye_m.height = 0.088
	var spec_m := SphereMesh.new()
	spec_m.radius = 0.014; spec_m.height = 0.028
	for ex: float in [-0.082, 0.082]:
		_add_part(_head_pivot, eye_m, Vector3(ex, 0.20, 0.22), Color(0.08, 0.10, 0.18), Vector3.ZERO, Vector3(1.0, 1.0, 0.5))
		_add_part(_head_pivot, spec_m, Vector3(ex + 0.012, 0.22, 0.242), Color(1.0, 1.0, 1.0), Vector3.ZERO, Vector3.ONE)

	# Official Umpire Broadcast Headset & Boom Mic!
	var ear_m := CylinderMesh.new()
	ear_m.top_radius = 0.055; ear_m.bottom_radius = 0.055; ear_m.height = 0.04
	_add_part(_head_pivot, ear_m, Vector3(-0.24, 0.20, 0.0), Color(0.12, 0.14, 0.18), Vector3(0.0, 0.0, PI * 0.5))
	var mic_m := BoxMesh.new()
	mic_m.size = Vector3(0.02, 0.02, 0.20)
	_add_part(_head_pivot, mic_m, Vector3(-0.18, 0.12, 0.14), Color(0.15, 0.18, 0.24), Vector3(0.0, 0.45, 0.0))


func trigger_signal(kind: StringName, team: int = 0, duration: float = 1.6) -> void:
	_signal_kind = kind
	_signal_team = team
	_signal_timer = duration


func step_umpire(real_dt: float, shuttle_world_pos: Vector3) -> void:
	var dt := minf(real_dt, 0.05)
	_time += dt
	if _signal_timer > 0.0:
		_signal_timer = maxf(0.0, _signal_timer - dt)
		if _signal_timer <= 0.0:
			_signal_kind = &"idle"

	# 1. Head Gaze tracks live shuttlecock across the net!
	if _head_pivot != null and is_inside_tree():
		var local_sh := to_local(shuttle_world_pos) - Vector3(0.0, 0.72, 0.0)
		var yaw := clampf(atan2(local_sh.x, maxf(0.8, local_sh.z)), -0.95, 0.95)
		var pitch := clampf(-atan2(local_sh.y, maxf(1.2, Vector2(local_sh.x, local_sh.z).length())), -0.42, 0.28)
		_head_pivot.rotation = _head_pivot.rotation.lerp(Vector3(pitch, yaw, 0.0), 1.0 - exp(-11.0 * dt))

	# 2. Authentic BWF Arm Signals!
	var l_rot := Vector3(0.12, 0.0, 0.08)
	var r_rot := Vector3(0.12, 0.0, -0.08)
	var torso_rot := Vector3(sin(_time * 2.2) * 0.02, 0.0, 0.0)

	match _signal_kind:
		&"point":
			# Local -X points to Team 0 (+Z court), Local +X points to Team 1 (-Z court)!
			if _signal_team == 0:
				r_rot = Vector3(0.0, 0.0, -1.52) # Right arm extended cleanly toward Team 0!
				torso_rot.z = -0.06
			else:
				l_rot = Vector3(0.0, 0.0, 1.52)  # Left arm extended cleanly toward Team 1!
				torso_rot.z = 0.06
		&"out":
			# Classic BWF "OUT!" signal: both arms spread wide horizontally!
			l_rot = Vector3(0.0, 0.0, 1.48)
			r_rot = Vector3(0.0, 0.0, -1.48)
		&"fault":
			# Sharp BWF "FAULT!" signal: right arm straight up!
			r_rot = Vector3(0.0, 0.0, -2.85)
		&"play":
			# "Love All — Play!": welcoming center gesture
			r_rot = Vector3(-1.10, 0.20, -0.25)
		&"match_over":
			# Celebratory both arms raised high!
			var wave := sin(_time * 9.0) * 0.16
			l_rot = Vector3(0.0, 0.0, 2.65 + wave)
			r_rot = Vector3(0.0, 0.0, -2.65 - wave)

	var k := 1.0 - exp(-13.0 * dt)
	if _l_arm != null:
		_l_arm.rotation = _l_arm.rotation.lerp(l_rot, k)
	if _r_arm != null:
		_r_arm.rotation = _r_arm.rotation.lerp(r_rot, k)
	if _torso_pivot != null:
		_torso_pivot.rotation = _torso_pivot.rotation.lerp(torso_rot, k)
