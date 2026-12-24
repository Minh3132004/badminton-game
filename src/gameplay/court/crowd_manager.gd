class_name CrowdManager
extends Node3D

# Lively, GPU-instanced Chibi Spectator Stadium System (~175 animated outlined chibi fans!):
# - Packs all 4 tiers of back + left + right bleachers, sidelines, benches & referee chair
# - Gaze-tracks the live shuttlecock, bobs & claps during rallies, leaps wildly on Smashes,
#   rolls a Mexican Stadium Wave + comic confetti burst on every point scored!

const CROWD_SHADER: Shader = preload("res://assets/shaders/crowd_chibi_toon.gdshader")
const INK_OUTLINE_SHADER: Shader = preload("res://assets/shaders/ink_outline.gdshader")

const SKIN_PALETTE: Array[Color] = [
	Color(1.00, 0.85, 0.72),
	Color(0.98, 0.80, 0.66),
	Color(0.93, 0.72, 0.56),
	Color(0.84, 0.62, 0.45),
	Color(0.66, 0.45, 0.33),
]

const HAIR_PALETTE: Array[Color] = [
	Color(0.14, 0.16, 0.24),
	Color(0.28, 0.18, 0.14),
	Color(0.96, 0.74, 0.24),
	Color(0.94, 0.38, 0.50),
	Color(0.22, 0.52, 0.94),
	Color(0.54, 0.30, 0.86),
	Color(0.92, 0.44, 0.16),
	Color(0.16, 0.72, 0.56),
	Color(0.76, 0.24, 0.26),
	Color(0.46, 0.28, 0.18),
]

const SHIRT_PALETTE: Array[Color] = [
	Color(0.96, 0.28, 0.32),
	Color(0.20, 0.62, 0.98),
	Color(0.20, 0.84, 0.58),
	Color(1.00, 0.78, 0.18),
	Color(0.98, 0.44, 0.66),
	Color(0.58, 0.38, 0.96),
	Color(0.98, 0.52, 0.18),
	Color(0.18, 0.82, 0.88),
	Color(0.94, 0.95, 0.98),
	Color(0.18, 0.24, 0.38),
	Color(0.68, 0.90, 0.26),
	Color(0.90, 0.24, 0.56),
]

const PROP_PALETTE: Array[Color] = [
	Color(1.00, 0.86, 0.18),
	Color(0.20, 0.92, 1.00),
	Color(1.00, 0.34, 0.52),
	Color(0.26, 0.96, 0.64),
	Color(1.00, 0.54, 0.14),
]

const XMAS_PROP_PALETTE: Array[Color] = [
	Color(1.00, 0.84, 0.24),
	Color(1.00, 0.22, 0.30),
	Color(0.32, 0.92, 1.00),
	Color(0.18, 0.90, 0.56),
	Color(0.98, 0.99, 1.00),
]

var _is_christmas_concert: bool = false
var _is_indoor_clean: bool = false

# Per-spectator compact data arrays (fast linear update, zero GC!)
var _count: int = 0
var _base_pos: PackedVector3Array = PackedVector3Array()
var _base_yaw: PackedFloat32Array = PackedFloat32Array()
var _wave_order: PackedFloat32Array = PackedFloat32Array()
var _phase: PackedFloat32Array = PackedFloat32Array()
var _scale_f: PackedFloat32Array = PackedFloat32Array()
var _team_bias: PackedInt32Array = PackedInt32Array()    # 0 = home fan, 1 = away fan, 2 = umpire
var _has_prop: PackedByteArray = PackedByteArray()
var _prop_indices: PackedInt32Array = PackedInt32Array()
var _prop_slot_of: PackedInt32Array = PackedInt32Array()
var _hair_indices: Array = [[], [], []]                  # 3 distinct hair silhouette MultiMeshes
var _hair_style_of: PackedByteArray = PackedByteArray()
var _hair_slot_of: PackedInt32Array = PackedInt32Array()
var _walker_indices: PackedInt32Array = PackedInt32Array()

# Strolling perimeter spectators (walk casually around arena walkways, pause to watch & cheer!)
var _is_walker: PackedByteArray = PackedByteArray()
var _walk_axis: PackedByteArray = PackedByteArray()      # 0 = X promenade, 1 = Z promenade
var _walk_min: PackedFloat32Array = PackedFloat32Array()
var _walk_max: PackedFloat32Array = PackedFloat32Array()
var _walk_dir: PackedFloat32Array = PackedFloat32Array()
var _walk_speed: PackedFloat32Array = PackedFloat32Array()
var _walk_pause: PackedFloat32Array = PackedFloat32Array()
var _walk_move_timer: PackedFloat32Array = PackedFloat32Array()
var _walk_cur_yaw: PackedFloat32Array = PackedFloat32Array()
var _walk_stride: PackedFloat32Array = PackedFloat32Array()
var _walk_blend: PackedFloat32Array = PackedFloat32Array()
var _has_walkers: bool = false

var _mm_heads: MultiMesh
var _mm_torsos: MultiMesh
var _mm_hands: MultiMesh
var _mm_feet: MultiMesh
var _mm_hairs: Array[MultiMesh] = []
var _mm_props: MultiMesh
var _head_mat: ShaderMaterial
var _outlined_mats: Array[ShaderMaterial] = []
var _outline_passes: Array[ShaderMaterial] = []
var _head_xforms: Array[Transform3D] = []
var _hand_r_xforms: Array[Transform3D] = []
var _hand_l_xforms: Array[Transform3D] = []
var _feet_initialized: bool = false
var _feet_lifted: PackedByteArray = PackedByteArray()
var _seated_step_accum: float = 0.0
var _walker_step_accum: float = 0.0
var smooth_mode: bool = false:
	set(v):
		smooth_mode = v
		_apply_outline_mode()
var _far_sign: float = -1.0

# Confetti celebration MultiMesh (96 colorful fluttering comic strips!)
const CONFETTI_MAX: int = 96
var _mm_confetti: MultiMesh
var _confetti_pos: PackedVector3Array = PackedVector3Array()
var _confetti_vel: PackedVector3Array = PackedVector3Array()
var _confetti_rot: PackedVector3Array = PackedVector3Array()
var _confetti_life: PackedFloat32Array = PackedFloat32Array()
var _confetti_active: bool = false

# Live crowd energy state (phase-integrated oscillators — zero frequency-jump jitter!)
var _time: float = 0.0
var _bounce_phase: float = 0.0
var _clap_phase: float = 0.0
var _sway_phase: float = 0.0
var _energy_smooth: float = 0.20
var _hype_level: float = 0.0          # 0..1 bursts on smash / score
var _smash_pulse: float = 0.0         # fast explosive shock-jump on Smash!
var _wave_timer: float = -1.0         # >= 0 rolls Mexican Stadium Wave around arena!
var _cheer_winner: int = -1           # 0 or 1
var _rally_tension: float = 0.0
var _rng := RandomNumberGenerator.new()


func build_for_court(mode: MatchModeData, court_cfg: Dictionary, viewer_team: int = 0) -> void:
	for c in get_children():
		c.queue_free()

	_far_sign = -1.0 if viewer_team == 0 else 1.0
	_rng.seed = hash(str(court_cfg.get("id", "indoor_maple"))) ^ 0x4A7C15
	_base_pos = PackedVector3Array()
	_base_yaw = PackedFloat32Array()
	_wave_order = PackedFloat32Array()
	_phase = PackedFloat32Array()
	_scale_f = PackedFloat32Array()
	_team_bias = PackedInt32Array()
	_has_prop = PackedByteArray()
	_prop_indices = PackedInt32Array()
	_prop_slot_of = PackedInt32Array()
	_hair_indices = [[], [], []]
	_hair_style_of = PackedByteArray()
	_hair_slot_of = PackedInt32Array()
	_walker_indices = PackedInt32Array()
	_is_walker = PackedByteArray()
	_walk_axis = PackedByteArray()
	_walk_min = PackedFloat32Array()
	_walk_max = PackedFloat32Array()
	_walk_dir = PackedFloat32Array()
	_walk_speed = PackedFloat32Array()
	_walk_pause = PackedFloat32Array()
	_walk_move_timer = PackedFloat32Array()
	_walk_cur_yaw = PackedFloat32Array()
	_walk_stride = PackedFloat32Array()
	_walk_blend = PackedFloat32Array()
	_has_walkers = false
	_mm_hairs.clear()
	_outlined_mats.clear()
	_outline_passes.clear()
	_feet_initialized = false

	var cid := str(court_cfg.get("id", "indoor_maple"))
	_is_christmas_concert = cid == "christmas_concert"
	_is_indoor_clean = cid == "indoor_maple" or cid == "tokyo_night" or cid == "cyber_dome" or cid == "christmas_concert"
	var hw := mode.court_half_width    # 3.05
	var hl := mode.court_half_length   # 6.70

	# Animated Umpire3D sits cleanly on the referee stand (no duplicate static crowd dummy!)
	if cid == "sunset_beach" or cid == "kyoto_sakura":
		_populate_beach_crowd(hw, hl, cid == "kyoto_sakura")
	else:
		_populate_indoor_bleachers(hw, hl)

	_count = _base_pos.size()
	_head_xforms.resize(_count)
	_hand_r_xforms.resize(_count)
	_hand_l_xforms.resize(_count)
	_feet_lifted.resize(_count)
	_feet_lifted.fill(0)
	_seated_step_accum = 1.0
	_walker_step_accum = 1.0
	_build_multimeshes()
	_apply_outline_mode()
	_build_confetti_system()
	step_crowd(0.016, Vector3(0.0, 1.5, 0.0), 0)


func _add_spectator(pos: Vector3, yaw: float, sc: float, bias: int, prop: bool, wave_t: float) -> void:
	var idx := _base_pos.size()
	_base_pos.append(pos)
	_base_yaw.append(yaw)
	_wave_order.append(clampf(wave_t, 0.0, 1.0))
	_phase.append(_rng.randf_range(0.0, TAU))
	_scale_f.append(sc)
	_team_bias.append(bias)
	_has_prop.append(1 if prop else 0)
	if prop:
		_prop_slot_of.append(_prop_indices.size())
		_prop_indices.append(idx)
	else:
		_prop_slot_of.append(-1)
	var h_style := 2 if bias == 2 else _rng.randi_range(0, 2)
	_hair_style_of.append(h_style)
	_hair_slot_of.append((_hair_indices[h_style] as Array).size())
	_hair_indices[h_style].append(idx)
	_is_walker.append(0)
	_walk_axis.append(0)
	_walk_min.append(0.0)
	_walk_max.append(0.0)
	_walk_dir.append(1.0)
	_walk_speed.append(0.0)
	_walk_pause.append(0.0)
	_walk_move_timer.append(0.0)
	_walk_cur_yaw.append(yaw)
	_walk_stride.append(0.0)
	_walk_blend.append(0.0)


func _add_roaming_spectator(pos: Vector3, watch_yaw: float, axis: int, min_v: float, max_v: float, sc: float, bias: int, prop: bool, wave_t: float) -> void:
	var idx := _base_pos.size()
	_add_spectator(pos, watch_yaw, sc, bias, prop, wave_t)
	_is_walker[idx] = 1
	_walk_axis[idx] = axis
	_walk_min[idx] = minf(min_v, max_v)
	_walk_max[idx] = maxf(min_v, max_v)
	var dir := 1.0 if _rng.randf() < 0.5 else -1.0
	_walk_dir[idx] = dir
	_walk_speed[idx] = _rng.randf_range(0.95, 1.55)
	# Stagger initial walking vs casual pause so fans move organically from frame 1!
	var start_paused := _rng.randf() < 0.25
	_walk_pause[idx] = _rng.randf_range(0.6, 2.4) if start_paused else 0.0
	_walk_move_timer[idx] = _rng.randf_range(3.2, 7.8)
	var move_yaw := (PI * 0.5 if dir > 0.0 else -PI * 0.5) if axis == 0 else (0.0 if dir > 0.0 else PI)
	_walk_cur_yaw[idx] = watch_yaw if start_paused else move_yaw
	_walk_stride[idx] = _rng.randf_range(0.0, TAU)
	_walk_blend[idx] = 0.0 if start_paused else 1.0
	_walker_indices.append(idx)
	_has_walkers = true


func _populate_indoor_bleachers(hw: float, hl: float) -> void:
	# Aligned cleanly with the unified wide octagonal dark stadium bleachers (ZERO floor clutter inside free-zone!)
	# On Mobile Web/APK, render front 3 visible tiers + lean walker set (~95 lively fans vs ~240 on PC -> ~60% lighter WASM & GPU!)
	var is_mob := PlatformProfile.is_mobile()
	var tier_count := 3 if is_mob else 5
	var spacing_mul := 1.32 if is_mob else 1.0
	var perim_x := hw + CourtArena.INDOOR_PERIM_PAD_X
	var perim_z := hl + CourtArena.INDOOR_PERIM_PAD_Z
	var ch := CourtArena.INDOOR_CHAMFER

	# A. Back bleachers behind far court (facing inward toward viewer camera!)
	var far_yaw := 0.0 if _far_sign < 0.0 else PI
	var in_z := -_far_sign
	var far_half_span := perim_x - ch - 0.35
	for tier: int in range(tier_count):
		var ty := 0.52 + float(tier) * 0.72
		var seat_y := ty + 0.16
		var tz := _far_sign * (perim_z + 0.95 + float(tier) * 1.15) + in_z * 0.16
		var x_lim := far_half_span + float(tier) * 0.65
		var x_cur := -x_lim + _rng.randf_range(0.0, 0.35)
		while x_cur <= x_lim:
			if _rng.randf() < 0.78:
				var jx := _rng.randf_range(-0.12, 0.12)
				var jz := _rng.randf_range(-0.06, 0.06)
				var wave_t := 0.28 + ((x_cur + x_lim) / maxf(x_lim * 2.0, 1.0)) * 0.44
				var bias := 0 if (x_cur < 0.0 and _rng.randf() < 0.65) or _rng.randf() < 0.5 else 1
				var prop := _rng.randf() < 0.38
				_add_spectator(
					Vector3(x_cur + jx, seat_y, tz + jz),
					far_yaw + _rng.randf_range(-0.22, 0.22),
					_rng.randf_range(0.90, 1.04),
					bias,
					prop,
					wave_t
				)
			x_cur += _rng.randf_range(1.05, 1.32) * spacing_mul

	# B. Left & Right side bleachers (facing inward onto the court!)
	for sx: float in [-1.0, 1.0]:
		for tier: int in range(tier_count):
			var ty := 0.52 + float(tier) * 0.72
			var seat_y := ty + 0.16
			var tx := perim_x + 0.95 + float(tier) * 1.15
			var sx_pos := sx * (tx - 0.16)
			var face_yaw := -sx * PI * 0.5
			var z_min := -10.5 if _far_sign < 0.0 else -14.5
			var z_max := 14.5 if _far_sign < 0.0 else 10.5
			var z_cur := z_min + _rng.randf_range(0.0, 0.40)
			while z_cur <= z_max:
				if _rng.randf() < 0.78:
					var jz := _rng.randf_range(-0.14, 0.14)
					var wave_t := ((z_max - z_cur) / maxf(z_max - z_min, 1.0)) * 0.28 if sx < 0.0 else 0.72 + ((z_cur - z_min) / maxf(z_max - z_min, 1.0)) * 0.28
					var bias := 0 if z_cur > 0.0 else 1
					var prop := _rng.randf() < 0.36
					_add_spectator(
						Vector3(sx_pos + _rng.randf_range(-0.05, 0.05), seat_y, z_cur + jz),
						face_yaw + _rng.randf_range(-0.22, 0.22),
						_rng.randf_range(0.90, 1.04),
						bias,
						prop,
						wave_t
					)
				z_cur += _rng.randf_range(1.15, 1.44) * spacing_mul

	# C. Teammates / coaches seated neatly on the two side benches (tucked near the outer edge!)
	var bench_x := hw + CourtArena.INDOOR_PERIM_PAD_X - 1.13
	for sz: float in [-hl * 0.52, hl * 0.52]:
		for off_z: float in [-0.55, 0.45]:
			_add_spectator(
				Vector3(bench_x, 0.42, sz + off_z),
				-PI * 0.5 + _rng.randf_range(-0.15, 0.15),
				0.94,
				0 if sz > 0.0 else 1,
				true,
				0.82
			)

	# D. Lively Strolling Spectators walking casually around the spacious outer court promenades!
	var side_walkers := 2 if is_mob else 5
	for sx: float in [-1.0, 1.0]:
		var lane_inner := hw + 4.35
		var lane_outer := hw + 5.70
		var z_lo := -hl - 1.60
		var z_hi := hl + 1.60
		for wi: int in range(side_walkers):
			var lane_x := sx * lerpf(lane_inner, lane_outer, float(wi % 3) * 0.5 + _rng.randf_range(-0.12, 0.12))
			var start_z := lerpf(z_lo + 0.8, z_hi - 0.8, float(wi) / maxf(1.0, float(side_walkers - 1))) + _rng.randf_range(-0.45, 0.45)
			var wave_t := 0.16 if sx < 0.0 else 0.84
			_add_roaming_spectator(
				Vector3(lane_x, 0.0, start_z),
				-sx * PI * 0.5,
				1,
				z_lo,
				z_hi,
				_rng.randf_range(0.95, 1.08),
				0 if start_z > 0.0 else 1,
				_rng.randf() < 0.35,
				wave_t
			)

	var far_walkers := 2 if is_mob else 6
	var far_x_lim := perim_x - ch - 0.90
	for fi: int in range(far_walkers):
		var lane_z := _far_sign * (hl + lerpf(4.25, 5.15, float(fi % 3) * 0.5))
		var start_x := lerpf(-far_x_lim + 0.6, far_x_lim - 0.6, float(fi) / maxf(1.0, float(far_walkers - 1)))
		var wave_t := 0.30 + ((start_x + far_x_lim) / maxf(far_x_lim * 2.0, 1.0)) * 0.40
		_add_roaming_spectator(
			Vector3(start_x, 0.0, lane_z),
			far_yaw,
			0,
			-far_x_lim,
			far_x_lim,
			_rng.randf_range(0.95, 1.08),
			fi % 2,
			_rng.randf() < 0.35,
			wave_t
		)

	if not is_mob:
		# D3. Near Outer Corner Promenades (Desktop only — lively in Wide Dynamic view!)
		var near_watch_yaw := PI if _far_sign < 0.0 else 0.0
		for sx: float in [-1.0, 1.0]:
			for ni: int in range(2):
				var nz := -_far_sign * (hl + 3.75 + float(ni) * 0.80)
				var x_lo := (hw + 2.20) if sx > 0.0 else -(perim_x - 1.65)
				var x_hi := (perim_x - 1.65) if sx > 0.0 else -(hw + 2.20)
				var start_x := lerpf(x_lo + 0.4, x_hi - 0.4, float(ni) * 0.65 + 0.15)
				_add_roaming_spectator(
					Vector3(start_x, 0.0, nz),
					near_watch_yaw,
					0,
					x_lo,
					x_hi,
					_rng.randf_range(0.94, 1.05),
					0 if _far_sign < 0.0 else 1,
					_rng.randf() < 0.30,
					0.08 if sx < 0.0 else 0.92
				)


func _populate_beach_crowd(hw: float, hl: float, is_kyoto: bool = false) -> void:
	# Far shoreline / courtyard cheering spectators (2 staggered rows facing viewer camera!)
	var far_yaw := 0.0 if _far_sign < 0.0 else PI
	for row: int in range(2):
		var tz := _far_sign * (hl + 2.5 + float(row) * 1.15)
		var x_cur := -7.2
		while x_cur <= 7.2:
			if _rng.randf() < 0.80:
				var wave_t := 0.25 + ((x_cur + 7.2) / 14.4) * 0.50
				_add_spectator(
					Vector3(x_cur + _rng.randf_range(-0.18, 0.18), 0.0, tz + _rng.randf_range(-0.20, 0.20)),
					far_yaw + _rng.randf_range(-0.25, 0.25),
					_rng.randf_range(0.92, 1.08),
					_rng.randi_range(0, 1),
					_rng.randf() < 0.45,
					wave_t
				)
			x_cur += _rng.randf_range(0.98, 1.25)

	# Left & right outer sidelines (2 loose rows facing inward!)
	for sx: float in [-1.0, 1.0]:
		for row: int in range(2):
			var tx := sx * (hw + 3.6 + float(row) * 1.15)
			var z_cur := -6.2
			while z_cur <= 5.8:
				var blocked_ref := sx < 0.0 and row == 0 and absf(z_cur) < 1.8
				var blocked_bench := sx > 0.0 and row == 0 and (absf(z_cur - 3.5) < 1.5 or absf(z_cur + 3.5) < 1.5)
				if not blocked_ref and not blocked_bench and _rng.randf() < 0.72:
					var wave_t := 0.12 if sx < 0.0 else 0.88
					_add_spectator(
						Vector3(tx + _rng.randf_range(-0.18, 0.18), 0.0, z_cur + _rng.randf_range(-0.22, 0.22)),
						-sx * PI * 0.5 + _rng.randf_range(-0.26, 0.26),
						_rng.randf_range(0.92, 1.08),
						0 if z_cur > 0.0 else 1,
						_rng.randf() < 0.42,
						wave_t
					)
				z_cur += _rng.randf_range(1.15, 1.45)

	# Strolling outdoor beach/shrine fans along outer promenade walkways!
	var side_walk_x := (hw + 3.65) if is_kyoto else (hw + 5.85)
	for sx: float in [-1.0, 1.0]:
		for wi: int in range(3):
			var start_z := lerpf(-5.6, 5.6, float(wi) / 2.0) + _rng.randf_range(-0.4, 0.4)
			_add_roaming_spectator(
				Vector3(sx * (side_walk_x + float(wi % 2) * 0.45), 0.0, start_z),
				-sx * PI * 0.5,
				1,
				-6.4,
				6.4,
				_rng.randf_range(0.94, 1.06),
				wi % 2,
				_rng.randf() < 0.35,
				0.14 if sx < 0.0 else 0.86
			)
	var far_walk_z := _far_sign * (hl + (3.85 if is_kyoto else 4.65))
	for fi: int in range(4):
		var start_x := lerpf(-5.8, 5.8, float(fi) / 3.0)
		_add_roaming_spectator(
			Vector3(start_x, 0.0, far_walk_z + _far_sign * float(fi % 2) * 0.45),
			far_yaw,
			0,
			-6.5,
			6.5,
			_rng.randf_range(0.94, 1.06),
			fi % 2,
			_rng.randf() < 0.35,
			0.35 + float(fi) * 0.10
		)


func _apply_outline_mode() -> void:
	for i: int in range(_outlined_mats.size()):
		var m := _outlined_mats[i]
		if m != null:
			m.next_pass = null if smooth_mode else _outline_passes[i]


func _make_crowd_mat(draw_face: bool, outline_w: float, with_outline: bool = true) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CROWD_SHADER
	mat.set_shader_parameter("albedo_color", Color(1.0, 1.0, 1.0, 1.0))
	mat.set_shader_parameter("shadow_tint", Color(0.76, 0.74, 0.85, 1.0))
	mat.set_shader_parameter("draw_face", draw_face)
	mat.set_shader_parameter("cheer_open", 0.35)
	if with_outline:
		var outline := ShaderMaterial.new()
		outline.shader = INK_OUTLINE_SHADER
		outline.set_shader_parameter("outline_color", Color(0.075, 0.082, 0.115, 1.0))
		outline.set_shader_parameter("outline_width", outline_w)
		mat.next_pass = null if smooth_mode else outline
		_outlined_mats.append(mat)
		_outline_passes.append(outline)
	return mat


func _create_mm_node(mesh: Mesh, inst_count: int, mat: Material, node_name: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = inst_count

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mm


func _build_spiky_hair_mesh() -> ArrayMesh:
	# Cute multi-spike chibi anime hair crown (clean triangles, smooth outward normals!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Base cap dome
	var cap := SphereMesh.new()
	cap.radius = 0.258
	cap.height = 0.34
	cap.radial_segments = 14
	cap.rings = 7
	st.append_from(cap, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.06, -0.02)))

	# 5 playful anime hair spikes fanning across top & sides!
	var spikes := [
		[Vector3(0.0, 0.24, -0.02), Vector3(0.0, 0.0, 0.0), Vector3(0.11, 0.19, 0.11)],
		[Vector3(-0.18, 0.18, -0.03), Vector3(0.0, 0.0, 0.65), Vector3(0.10, 0.18, 0.10)],
		[Vector3(0.18, 0.18, -0.03), Vector3(0.0, 0.0, -0.65), Vector3(0.10, 0.18, 0.10)],
		[Vector3(-0.11, 0.21, -0.14), Vector3(-0.55, 0.0, 0.35), Vector3(0.09, 0.16, 0.09)],
		[Vector3(0.11, 0.21, -0.14), Vector3(-0.55, 0.0, -0.35), Vector3(0.09, 0.16, 0.09)],
	]
	var cone := CylinderMesh.new()
	cone.top_radius = 0.004
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 6
	for sp in spikes:
		var pos: Vector3 = sp[0]
		var rot: Vector3 = sp[1]
		var sc: Vector3 = sp[2]
		var xf := Transform3D(Basis.from_euler(rot).scaled(sc), pos)
		st.append_from(cone, 0, xf)
	st.generate_normals()
	return st.commit()


func _build_ponytail_hair_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cap := SphereMesh.new()
	cap.radius = 0.258
	cap.height = 0.35
	cap.radial_segments = 14
	cap.rings = 7
	st.append_from(cap, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.055, -0.025)))
	var bun := SphereMesh.new()
	bun.radius = 0.125
	bun.height = 0.25
	bun.radial_segments = 10
	bun.rings = 6
	st.append_from(bun, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18, -0.22)))
	st.generate_normals()
	return st.commit()


func _build_bob_hair_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cap := SphereMesh.new()
	cap.radius = 0.262
	cap.height = 0.38
	cap.radial_segments = 14
	cap.rings = 8
	st.append_from(cap, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.04, -0.035)))
	st.generate_normals()
	return st.commit()


static var _shared_head_mesh: SphereMesh = null
static var _shared_torso_mesh: CapsuleMesh = null
static var _shared_hand_mesh: SphereMesh = null
static var _shared_foot_mesh: SphereMesh = null
static var _shared_hair_meshes: Array[Mesh] = []
static var _shared_stick_mesh: CapsuleMesh = null


func _ensure_shared_meshes() -> void:
	if _shared_head_mesh != null:
		return
	_shared_head_mesh = SphereMesh.new()
	_shared_head_mesh.radius = 0.24
	_shared_head_mesh.height = 0.46
	_shared_head_mesh.radial_segments = 16
	_shared_head_mesh.rings = 10

	_shared_torso_mesh = CapsuleMesh.new()
	_shared_torso_mesh.radius = 0.175
	_shared_torso_mesh.height = 0.48
	_shared_torso_mesh.radial_segments = 12
	_shared_torso_mesh.rings = 4

	_shared_hand_mesh = SphereMesh.new()
	_shared_hand_mesh.radius = 0.072
	_shared_hand_mesh.height = 0.144
	_shared_hand_mesh.radial_segments = 10
	_shared_hand_mesh.rings = 6

	_shared_foot_mesh = SphereMesh.new()
	_shared_foot_mesh.radius = 0.078
	_shared_foot_mesh.height = 0.12
	_shared_foot_mesh.radial_segments = 8
	_shared_foot_mesh.rings = 5

	_shared_hair_meshes = [_build_spiky_hair_mesh(), _build_bob_hair_mesh(), _build_ponytail_hair_mesh()]

	_shared_stick_mesh = CapsuleMesh.new()
	_shared_stick_mesh.radius = 0.036
	_shared_stick_mesh.height = 0.42
	_shared_stick_mesh.radial_segments = 8
	_shared_stick_mesh.rings = 3


func _build_multimeshes() -> void:
	_ensure_shared_meshes()
	# 1. Heads (with crisp shader face + black ink outline!)
	_head_mat = _make_crowd_mat(true, 0.020)
	_mm_heads = _create_mm_node(_shared_head_mesh, _count, _head_mat, "CrowdHeads")

	# 2. Rounded Chibi Torsos / Jerseys
	_mm_torsos = _create_mm_node(_shared_torso_mesh, _count, _make_crowd_mat(false, 0.018), "CrowdTorsos")

	# 3. Floating Chibi Hands (2 per spectator — no expensive outline pass on tiny distant spheres!)
	_mm_hands = _create_mm_node(_shared_hand_mesh, _count * 2, _make_crowd_mat(false, 0.0, false), "CrowdHands")

	# 4. Chibi Feet/Shoes (2 per spectator — no outline pass needed at stadium distance!)
	_mm_feet = _create_mm_node(_shared_foot_mesh, _count * 2, _make_crowd_mat(false, 0.0, false), "CrowdFeet")

	# 5. Three distinct Chibi Hairstyles (Spiky, Bob, Ponytail — built ONCE per session!)
	var hair_mat := _make_crowd_mat(false, 0.018, true)
	for h: int in range(3):
		var bucket: Array = _hair_indices[h]
		var mm_h := _create_mm_node(_shared_hair_meshes[h], bucket.size(), hair_mat, "CrowdHair_%d" % h)
		_mm_hairs.append(mm_h)

	# 6. Colorful Thundersticks / Christmas Concert Glowing Lightsticks (2 sticks per cheering fan!)
	var prop_mat: Material
	if _is_christmas_concert:
		var glow_mat := StandardMaterial3D.new()
		glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow_mat.vertex_color_use_as_albedo = true
		prop_mat = glow_mat
	else:
		prop_mat = _make_crowd_mat(false, 0.0, false)
	_mm_props = _create_mm_node(_shared_stick_mesh, _prop_indices.size() * 2, prop_mat, "CrowdCheerSticks")

	# Assign diverse per-spectator colors (bleachers gently dimmed; floor walkers keep crisp lit arena brightness!)
	var skin_colors: Array[Color] = []
	var hair_colors: Array[Color] = []
	for i: int in range(_count):
		var dim := (0.94 if _is_walker[i] != 0 else 0.62) if _is_indoor_clean else 1.0
		var bias := _team_bias[i]
		var skin := SKIN_PALETTE[_rng.randi_range(0, SKIN_PALETTE.size() - 1)] * dim
		var hair := (Color(0.14, 0.18, 0.30) if bias == 2 else HAIR_PALETTE[_rng.randi_range(0, HAIR_PALETTE.size() - 1)]) * dim
		var shirt := (Color(0.16, 0.22, 0.36) if bias == 2 else SHIRT_PALETTE[_rng.randi_range(0, SHIRT_PALETTE.size() - 1)]) * dim
		var shoe := (Color(0.14, 0.16, 0.22) if _rng.randf() < 0.5 else Color(0.96, 0.96, 0.98)) * dim
		skin.a = 1.0
		hair.a = 1.0
		shirt.a = 1.0
		shoe.a = 1.0
		skin_colors.append(skin)
		hair_colors.append(hair)

		_mm_heads.set_instance_color(i, skin)
		_mm_torsos.set_instance_color(i, shirt)
		_mm_hands.set_instance_color(i * 2, skin)
		_mm_hands.set_instance_color(i * 2 + 1, skin)
		_mm_feet.set_instance_color(i * 2, shoe)
		_mm_feet.set_instance_color(i * 2 + 1, shoe)

	for h: int in range(3):
		var bucket: Array = _hair_indices[h]
		var mm_h := _mm_hairs[h]
		for bi: int in range(bucket.size()):
			var spec_idx := int(bucket[bi])
			mm_h.set_instance_color(bi, hair_colors[spec_idx])

	var active_props: Array[Color] = XMAS_PROP_PALETTE if _is_christmas_concert else PROP_PALETTE
	var prop_boost := 1.45 if _is_christmas_concert else 1.0
	for pi: int in range(_prop_indices.size()):
		var p_col := active_props[_rng.randi_range(0, active_props.size() - 1)] * prop_boost
		_mm_props.set_instance_color(pi * 2, p_col)
		_mm_props.set_instance_color(pi * 2 + 1, p_col)


func _build_festival_pennants(hw: float, hl: float) -> void:
	# Vibrant triangular sports-festival pennant bunting strung across upper gym walls!
	var perim_x := hw + 3.15
	var perim_z := hl + 4.10
	var far_z := _far_sign * (perim_z + 5.2)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.add_vertex(Vector3(-0.34, 0.0, 0.0))
	st.add_vertex(Vector3(0.34, 0.0, 0.0))
	st.add_vertex(Vector3(0.0, -0.62, 0.0))
	st.generate_normals()
	var flag_mesh := st.commit()

	var f_mat := StandardMaterial3D.new()
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	f_mat.vertex_color_use_as_albedo = true

	var xforms: Array[Transform3D] = []
	# Back wall bunting arc (18 flags)
	for i: int in range(18):
		var u := float(i) / 17.0
		var fx := lerpf(-11.8, 11.8, u)
		var sag := sin(u * PI) * 0.72
		xforms.append(Transform3D(Basis.IDENTITY, Vector3(fx, 5.15 - sag, far_z)))
	# Left & right side wall bunting arcs (12 flags each)
	for sx: float in [-1.0, 1.0]:
		var b := Basis(Vector3.UP, -sx * PI * 0.5)
		for j: int in range(12):
			var u := float(j) / 11.0
			var fz := lerpf(_far_sign * 14.5, -_far_sign * 4.5, u)
			var sag := sin(u * PI) * 0.65
			xforms.append(Transform3D(b, Vector3(sx * (perim_x + 5.1), 5.05 - sag, fz)))

	var mm := _create_mm_node(flag_mesh, xforms.size(), f_mat, "FestivalPennants")
	var flag_pal: Array[Color] = XMAS_PROP_PALETTE if _is_christmas_concert else PROP_PALETTE
	for k: int in range(xforms.size()):
		mm.set_instance_transform(k, xforms[k])
		mm.set_instance_color(k, flag_pal[k % flag_pal.size()])


func _build_confetti_system() -> void:
	var strip := BoxMesh.new()
	strip.size = Vector3(0.14, 0.015, 0.26)
	var c_mat := StandardMaterial3D.new()
	c_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	c_mat.vertex_color_use_as_albedo = true
	c_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mm_confetti = _create_mm_node(strip, CONFETTI_MAX, c_mat, "CrowdConfetti")
	_confetti_pos.resize(CONFETTI_MAX)
	_confetti_vel.resize(CONFETTI_MAX)
	_confetti_rot.resize(CONFETTI_MAX)
	_confetti_life.resize(CONFETTI_MAX)

	var hidden := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -50.0, 0.0))
	for i: int in range(CONFETTI_MAX):
		_confetti_life[i] = 0.0
		_mm_confetti.set_instance_transform(i, hidden)
		_mm_confetti.set_instance_color(i, PROP_PALETTE[i % PROP_PALETTE.size()])


func trigger_smash_hype() -> void:
	_hype_level = maxf(_hype_level, 0.85)
	_smash_pulse = 1.0


func trigger_point_cheer(winner_team: int, is_match_win: bool = false) -> void:
	_cheer_winner = winner_team
	_hype_level = 1.0
	_smash_pulse = 1.0
	_wave_timer = 0.0
	_spawn_confetti_burst(CONFETTI_MAX if is_match_win else 52)


func _spawn_confetti_burst(amount: int) -> void:
	_confetti_active = true
	var n := mini(amount, CONFETTI_MAX)
	for i: int in range(n):
		# Shoot colorful confetti out from far stands & left/right bleachers!
		var side := i % 3
		var origin: Vector3
		var vel: Vector3
		if side == 0:
			origin = Vector3(_rng.randf_range(-8.0, 8.0), _rng.randf_range(2.4, 4.4), _far_sign * 10.8)
			vel = Vector3(_rng.randf_range(-2.2, 2.2), _rng.randf_range(3.8, 7.2), -_far_sign * _rng.randf_range(2.2, 5.2))
		elif side == 1:
			origin = Vector3(-8.4, _rng.randf_range(2.0, 4.2), _rng.randf_range(-8.0, 5.5))
			vel = Vector3(_rng.randf_range(2.2, 5.4), _rng.randf_range(3.6, 6.8), _rng.randf_range(-1.8, 1.8))
		else:
			origin = Vector3(8.4, _rng.randf_range(2.0, 4.2), _rng.randf_range(-8.0, 5.5))
			vel = Vector3(_rng.randf_range(-5.4, -2.2), _rng.randf_range(3.6, 6.8), _rng.randf_range(-1.8, 1.8))
		_confetti_pos[i] = origin
		_confetti_vel[i] = vel
		_confetti_rot[i] = Vector3(_rng.randf_range(0.0, TAU), _rng.randf_range(0.0, TAU), _rng.randf_range(0.0, TAU))
		_confetti_life[i] = _rng.randf_range(1.6, 2.6)


func step_crowd(real_dt: float, shuttle_pos: Vector3, rally_hits: int) -> void:
	if _count == 0 or _mm_heads == null:
		return

	var dt := minf(real_dt, 0.05)
	_time += dt
	_hype_level = maxf(0.0, _hype_level - dt * 0.50)
	_smash_pulse = maxf(0.0, _smash_pulse - dt * 2.0)
	var target_tension := clampf(float(maxi(0, rally_hits - 2)) / 8.0, 0.0, 0.60)
	_rally_tension = lerpf(_rally_tension, target_tension, 1.0 - exp(-4.0 * dt))

	if _wave_timer >= 0.0:
		_wave_timer += dt * 0.85
		if _wave_timer > 1.45:
			_wave_timer = -1.0

	var target_energy := clampf(0.18 + _rally_tension * 0.50 + _hype_level * 0.82, 0.18, 1.0)
	_energy_smooth = lerpf(_energy_smooth, target_energy, 1.0 - exp(-8.0 * dt))
	var energy := _energy_smooth

	# Continuous phase integration — 100% immune to frequency-change vibration/jitter!
	_bounce_phase = fmod(_bounce_phase + dt * lerpf(3.2, 7.6, energy), TAU * 64.0)
	_clap_phase = fmod(_clap_phase + dt * lerpf(6.5, 13.0, energy), TAU * 64.0)
	_sway_phase = fmod(_sway_phase + dt * lerpf(5.0, 10.5, energy), TAU * 64.0)

	if _head_mat != null:
		_head_mat.set_shader_parameter("cheer_open", energy)

	# Step roaming spectators every frame at smooth wall-clock dt (O(walkers) instead of O(all)!)
	if _has_walkers:
		var hype_stop := _hype_level > 0.55 or _smash_pulse > 0.20
		for i: int in _walker_indices:
			var wp := _base_pos[i]
			var axis := _walk_axis[i]
			var wdir := _walk_dir[i]
			var wmin := _walk_min[i]
			var wmax := _walk_max[i]
			var wspd := _walk_speed[i]
			var paused := _walk_pause[i] > 0.0 or hype_stop
			if _walk_pause[i] > 0.0:
				_walk_pause[i] = maxf(0.0, _walk_pause[i] - dt)
				if _walk_pause[i] <= 0.0:
					_walk_move_timer[i] = _rng.randf_range(3.0, 7.5)
					if _rng.randf() < 0.45:
						wdir = -wdir
						_walk_dir[i] = wdir
			elif not hype_stop:
				_walk_move_timer[i] -= dt
				if _walk_move_timer[i] <= 0.0:
					_walk_pause[i] = _rng.randf_range(1.4, 3.8)
					paused = true

			var target_blend := 0.0 if paused else 1.0
			var wblend := lerpf(_walk_blend[i], target_blend, 1.0 - exp(-7.5 * dt))
			_walk_blend[i] = wblend
			var step_dist := wspd * wblend * dt
			if step_dist > 0.0001:
				if axis == 0:
					wp.x += wdir * step_dist
					if wp.x >= wmax:
						wp.x = wmax
						wdir = -1.0
						_walk_dir[i] = wdir
						_walk_pause[i] = _rng.randf_range(0.9, 2.6)
					elif wp.x <= wmin:
						wp.x = wmin
						wdir = 1.0
						_walk_dir[i] = wdir
						_walk_pause[i] = _rng.randf_range(0.9, 2.6)
				else:
					wp.z += wdir * step_dist
					if wp.z >= wmax:
						wp.z = wmax
						wdir = -1.0
						_walk_dir[i] = wdir
						_walk_pause[i] = _rng.randf_range(0.9, 2.6)
					elif wp.z <= wmin:
						wp.z = wmin
						wdir = 1.0
						_walk_dir[i] = wdir
						_walk_pause[i] = _rng.randf_range(0.9, 2.6)
				_base_pos[i] = wp
				_walk_stride[i] = fmod(_walk_stride[i] + step_dist * 6.4, TAU * 64.0)

			var move_yaw := (PI * 0.5 if wdir > 0.0 else -PI * 0.5) if axis == 0 else (0.0 if wdir > 0.0 else PI)
			var court_yaw := atan2(shuttle_pos.x - wp.x, shuttle_pos.z - wp.z)
			var target_yaw := move_yaw if wblend > 0.35 else court_yaw
			_walk_cur_yaw[i] = lerp_angle(_walk_cur_yaw[i], target_yaw, 1.0 - exp(-6.5 * dt))

	# Split-rate MultiMesh uploads (~80% less Crowd CPU on PC while keeping walkers silky 60 FPS!):
	# - Seated bleachers (~220 fans): 24Hz calm / 30Hz hype (15Hz mobile)
	# - Roaming walkers (~4-16 fans): full 60Hz on PC High, 30Hz smooth, 20Hz mobile
	var is_mob := PlatformProfile.is_mobile()
	var update_all := not _feet_initialized
	var update_walkers_only := false
	if _feet_initialized:
		var seated_step := (1.0 / 15.0) if is_mob else ((1.0 / 30.0) if (_hype_level >= 0.45 or _wave_timer >= 0.0) else ((1.0 / 20.0) if smooth_mode else (1.0 / 24.0)))
		_seated_step_accum += dt
		if _seated_step_accum >= seated_step:
			_seated_step_accum = 0.0
			update_all = true
		elif _has_walkers:
			var walker_step := (1.0 / 20.0) if is_mob else ((1.0 / 30.0) if smooth_mode else 0.0)
			_walker_step_accum += dt
			if walker_step <= 0.0 or _walker_step_accum >= walker_step:
				_walker_step_accum = 0.0
				update_walkers_only = true

	if update_all:
		for i: int in range(_count):
			_upload_spectator_instance(i, shuttle_pos, energy)
		_feet_initialized = true
	elif update_walkers_only:
		for i: int in _walker_indices:
			_upload_spectator_instance(i, shuttle_pos, energy)

	# Step fluttering comic confetti strips at full rate when active!
	if _confetti_active:
		var any_alive := false
		var hidden := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -50.0, 0.0))
		for i: int in range(CONFETTI_MAX):
			if _confetti_life[i] <= 0.0:
				continue
			_confetti_life[i] -= dt
			if _confetti_life[i] <= 0.0:
				_mm_confetti.set_instance_transform(i, hidden)
				continue
			any_alive = true
			var v := _confetti_vel[i]
			v.x *= exp(-1.6 * dt)
			v.z *= exp(-1.6 * dt)
			v.y = maxf(-2.4, v.y - 5.2 * dt)
			var p := _confetti_pos[i] + v * dt
			p.x += sin(_time * 6.5 + float(i)) * 0.42 * dt
			var r := _confetti_rot[i] + Vector3(5.8, 4.4, 4.8) * dt
			_confetti_vel[i] = v
			_confetti_pos[i] = p
			_confetti_rot[i] = r
			var fade_sc := clampf(_confetti_life[i] * 2.5, 0.0, 1.0)
			_mm_confetti.set_instance_transform(i, Transform3D(Basis.from_euler(r).scaled(Vector3.ONE * fade_sc), p))
		_confetti_active = any_alive


func _upload_spectator_instance(i: int, shuttle_pos: Vector3, energy: float) -> void:
	var bp := _base_pos[i]
	var walker := _is_walker[i] != 0
	var wblend := _walk_blend[i] if walker else 0.0
	var wstride := _walk_stride[i] if walker else 0.0
	var byaw := _walk_cur_yaw[i] if walker else _base_yaw[i]
	var sc := _scale_f[i]
	var ph := _phase[i]
	var bias := _team_bias[i]

	# 1. Subtle gaze tracking toward the live shuttlecock!
	var to_sh := shuttle_pos - bp
	var desired_yaw := atan2(to_sh.x, to_sh.z)
	var yaw_diff := wrapf(desired_yaw - byaw, -PI, PI)
	var max_turn := 0.72 if bias == 2 else (0.55 if walker else 0.42)
	var head_yaw := byaw + clampf(yaw_diff, -max_turn, max_turn)
	var body_yaw := byaw if walker else (byaw + clampf(yaw_diff, -0.18, 0.18))

	# 2. Smooth rhythmic bounce + Smash jump + Rolling Mexican Stadium Wave + Natural Walking Gait!
	var hop_y := 0.0
	var arm_raise := 0.0
	var clap_t := 0.0
	var walk_bob := 0.0
	var walk_sway := 0.0
	var walk_lean := 0.0
	if bias == 2:
		hop_y = absf(sin(_time * 2.2 + ph)) * 0.014
	else:
		var cheer_mask := (1.0 - wblend * 0.85) if walker else 1.0
		var base_bounce := absf(sin(_bounce_phase + ph)) * lerpf(0.032, 0.13, energy) * cheer_mask
		var fan_boost := 1.20 if (_cheer_winner >= 0 and bias == _cheer_winner and _hype_level > 0.15) else 1.0
		var smash_hop := sin(_smash_pulse * PI) * 0.26 * fan_boost
		var wave_hop := 0.0
		if _wave_timer >= 0.0 and not walker:
			var wd := absf(_wave_timer - _wave_order[i])
			if wd < 0.24:
				wave_hop = cos((wd / 0.24) * PI * 0.5) * 0.32
		walk_bob = absf(sin(wstride)) * 0.058 * wblend if walker else 0.0
		walk_sway = sin(wstride) * 0.065 * wblend if walker else 0.0
		walk_lean = 0.075 * wblend if walker else 0.0
		hop_y = (base_bounce + smash_hop + wave_hop + walk_bob) * sc
		arm_raise = clampf(energy * 0.72 * cheer_mask + smash_hop * 1.5 + wave_hop * 1.6, 0.0, 1.0)
		clap_t = sin(_clap_phase + ph * 1.7)

	var body_basis := Basis(Vector3.UP, body_yaw)
	if walker and wblend > 0.01:
		body_basis = body_basis * Basis(Vector3.RIGHT, walk_lean) * Basis(Vector3.FORWARD, walk_sway)
	var head_basis := Basis(Vector3.UP, head_yaw) * Basis(Vector3.FORWARD, sin(_time * 3.4 + ph) * 0.06 * energy + walk_sway * 0.5)
	var sc_vec := Vector3(sc, sc, sc)

	# Feet: natural alternating walking stride for strolling fans; grounded neatly on seats for bleacher crowd!
	var foot_lift := maxf(0.0, hop_y - (0.05 + walk_bob * sc)) * 0.85
	if walker:
		var flat_basis := Basis(Vector3.UP, body_yaw)
		var lf_z := 0.04 + sin(wstride) * 0.16 * wblend
		var rf_z := 0.04 - sin(wstride) * 0.16 * wblend
		var lf_y := 0.06 + maxf(0.0, cos(wstride)) * 0.075 * wblend + foot_lift
		var rf_y := 0.06 + maxf(0.0, -cos(wstride)) * 0.075 * wblend + foot_lift
		var lf_pos := bp + flat_basis * (Vector3(-0.11, lf_y, lf_z) * sc)
		var rf_pos := bp + flat_basis * (Vector3(0.11, rf_y, rf_z) * sc)
		_mm_feet.set_instance_transform(i * 2, Transform3D(flat_basis.scaled(sc_vec), lf_pos))
		_mm_feet.set_instance_transform(i * 2 + 1, Transform3D(flat_basis.scaled(sc_vec), rf_pos))
	elif not _feet_initialized or foot_lift > 0.001 or _feet_lifted[i] != 0:
		var lf_pos := bp + body_basis * (Vector3(-0.11, 0.06, 0.04) * sc) + Vector3(0.0, foot_lift, 0.0)
		var rf_pos := bp + body_basis * (Vector3(0.11, 0.06, 0.04) * sc) + Vector3(0.0, foot_lift, 0.0)
		_mm_feet.set_instance_transform(i * 2, Transform3D(body_basis.scaled(sc_vec), lf_pos))
		_mm_feet.set_instance_transform(i * 2 + 1, Transform3D(body_basis.scaled(sc_vec), rf_pos))
		_feet_lifted[i] = 1 if foot_lift > 0.001 else 0

	# Rounded torso with cute squash-and-stretch on cheer hops!
	var stretch := 1.0 + clampf((hop_y - walk_bob * sc) * 0.42, 0.0, 0.15)
	var torso_sc := Vector3(sc / sqrt(stretch), sc * stretch, sc / sqrt(stretch))
	var torso_pos := bp + Vector3(0.0, 0.34 * sc + hop_y, 0.0)
	_mm_torsos.set_instance_transform(i, Transform3D(body_basis.scaled(torso_sc), torso_pos))

	# Head + direct hair MultiMesh sync (O(1) slot lookup!)
	var head_pos := bp + Vector3(0.0, 0.78 * sc + hop_y * 1.05, 0.0)
	var h_xf := Transform3D(head_basis.scaled(sc_vec), head_pos)
	_head_xforms[i] = h_xf
	_mm_heads.set_instance_transform(i, h_xf)
	var hs := _hair_style_of[i]
	_mm_hairs[hs].set_instance_transform(_hair_slot_of[i], h_xf)

	# Left & Right floating hands
	var clap_in := maxf(0.0, clap_t) * 0.13 * arm_raise
	var pump_y := sin(_sway_phase + ph) * 0.095 * arm_raise
	var hand_y := lerpf(0.36, 0.94, arm_raise) + pump_y
	var hand_x := lerpf(0.27, 0.23, arm_raise) - clap_in
	var hand_z := lerpf(0.08, 0.16, arm_raise)
	var arm_swing := sin(wstride) * 0.16 * wblend * (1.0 - arm_raise) if walker else 0.0

	var l_pos := bp + body_basis * (Vector3(-hand_x, hand_y, hand_z - arm_swing) * sc) + Vector3(0.0, hop_y, 0.0)
	var r_pos := bp + body_basis * (Vector3(hand_x, hand_y, hand_z + arm_swing) * sc) + Vector3(0.0, hop_y, 0.0)
	var l_xf := Transform3D(body_basis.scaled(sc_vec), l_pos)
	var r_xf := Transform3D(body_basis.scaled(sc_vec), r_pos)
	_hand_l_xforms[i] = l_xf
	_hand_r_xforms[i] = r_xf
	_mm_hands.set_instance_transform(i * 2, l_xf)
	_mm_hands.set_instance_transform(i * 2 + 1, r_xf)

	# Direct thunderstick sync (O(1) slot lookup!)
	var pi := _prop_slot_of[i]
	if pi >= 0:
		var sway_l := sin(_sway_phase + ph) * 0.34
		var sway_r := cos(_sway_phase + ph) * 0.34
		var l_rot := l_xf.basis * Basis(Vector3.FORWARD, 0.44 + sway_l)
		var r_rot := r_xf.basis * Basis(Vector3.FORWARD, -0.44 - sway_r)
		_mm_props.set_instance_transform(pi * 2, Transform3D(l_rot, l_xf.origin + l_rot * Vector3(0.0, 0.20 * sc, 0.0)))
		_mm_props.set_instance_transform(pi * 2 + 1, Transform3D(r_rot, r_xf.origin + r_rot * Vector3(0.0, 0.20 * sc, 0.0)))
