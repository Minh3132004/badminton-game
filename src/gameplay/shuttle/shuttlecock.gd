class_name Shuttlecock
extends Node3D

signal grounded(ground_pos: Vector3, hit_net: bool)
signal net_clipped(pos: Vector3, intensity: float, event_kind: StringName)
signal passed_under_net(pos: Vector3)
signal phantom_braked(pos: Vector3)
signal plasma_flipped(pos: Vector3)
signal portal_warped(entry_pos: Vector3, exit_pos: Vector3)

const SHUTTLE_MODEL: PackedScene = preload("res://assets/models/shuttle/shuttlecock.glb")
const CHIBI_TOON_SHADER: Shader = preload("res://assets/shaders/chibi_toon.gdshader")
const INK_OUTLINE_SHADER: Shader = preload("res://assets/shaders/ink_outline.gdshader")
const LANDING_SHADER: Shader = preload("res://assets/shaders/landing_ring.gdshader")
const VECTOR_TRAIL_SHADER: Shader = preload("res://assets/shaders/vector_trail.gdshader")

const TRAIL_MAX_KNOTS: int = 24
const TRAIL_SUBDIV: int = 4

var velocity: Vector3 = Vector3.ZERO
var prev_position: Vector3 = Vector3.ZERO
var active_in_flight: bool = false
var is_serve_toss: bool = false
var online_client_mode: bool = false
var is_floor_grace: bool = false
var shot_seq: int = 0
var _client_floor_parked: bool = false
var drag_scale: float = 1.0
var last_shot_kind: StringName = &"clear"
var active_skill_id: StringName = &""
var curve_accel_x: float = 0.0
var phantom_brake_time: float = -1.0
var phantom_brake_drag: float = 1.0
var zigzag_flip_time: float = -1.0
var gravity_boost_time: float = -1.0
var gravity_boost_mult: float = 1.0
var flight_age: float = 0.0
var hit_net_this_shot: bool = false

var predicted_landing: Vector3 = Vector3.ZERO
var time_to_land: float = 0.0
var predicted_in_bounds: bool = true

# Deceptive / Delayed Landing-X Perception State (synced deterministically on both Host & Client with 0 extra bytes!)
var deceptive_mode_practice: bool = false
var launch_pos: Vector3 = Vector3.ZERO
var launch_is_perfect: bool = false
var launch_shot_tag: String = ""
var perceived_landing: Vector3 = Vector3.ZERO
var landing_reveal_alpha: float = 0.0
var landing_clarity: float = 0.0
var _crossed_net: bool = false
var _post_net_age: float = 0.0
var _initial_time_to_land: float = 1.0
var _visual_offset_xz: Vector2 = Vector2.ZERO
var _perceived_accum: float = 0.0
var _perceived_dirty: bool = true

var _physics: BadmintonPhysics
var _visual: Node3D
var _smash_aura: MeshInstance3D
var _smash_aura_mat: StandardMaterial3D
var _shadow_mesh: MeshInstance3D
var _landing_quad: MeshInstance3D
var _landing_mat: ShaderMaterial

var _trail_inst: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_mat: ShaderMaterial
var _helix_inst: MeshInstance3D
var _helix_mesh: ImmediateMesh
var _helix_mat: ShaderMaterial

var _trail_knots: Array[Vector3] = []
var _pos_history: Array[Vector3] = []
var _trail_pts_buf: Array[Vector3] = []
var _trail_smooth_buf: Array[Vector3] = []
var _trail_dirty: bool = false
var _trail_color: Color = Color(1.0, 0.56, 0.20)
var _skill_primary: Color = Color(1.0, 0.42, 0.08)
var _skill_accent: Color = Color(1.0, 0.90, 0.24)

var _net_hit_cooldown: float = 0.0
var _tumble_timer: float = 0.0
var _phantom_brake_fired: bool = false
var _zigzag_flipped: bool = false
var _warp_trigger_age: float = -1.0
var _warp_exit_pos: Vector3 = Vector3.ZERO
var _warp_fired: bool = false
var _prediction_dirty: bool = true
var _helix_phase: float = 0.0
var _last_usec: int = 0


func configure(p_physics: BadmintonPhysics, racket_cfg: Dictionary) -> void:
	_physics = p_physics
	if _visual == null:
		_build_visuals()
	apply_trail_color(racket_cfg)


func apply_trail_color(racket_cfg: Dictionary) -> void:
	_trail_color = Color.html(str(racket_cfg.get("trail_color", "#ff7828")))


func _build_visuals() -> void:
	_visual = SHUTTLE_MODEL.instantiate() as Node3D
	_visual.name = "ShuttleModel"
	_visual.scale = Vector3.ONE * 1.12
	add_child(_visual)
	_apply_toon_outline(_visual)

	# Glowing fiery / energy meteor halo around shuttle during Smashes & Ultimate Skills (sized cleanly so cork stays visible!)
	var aura_mesh := SphereMesh.new()
	aura_mesh.radius = 0.17
	aura_mesh.height = 0.34
	_smash_aura_mat = StandardMaterial3D.new()
	_smash_aura_mat.albedo_color = Color(1.0, 0.42, 0.12, 0.48)
	_smash_aura_mat.emission_enabled = true
	_smash_aura_mat.emission = Color(1.0, 0.52, 0.16)
	_smash_aura_mat.emission_energy_multiplier = 1.45
	_smash_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smash_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smash_aura = MeshInstance3D.new()
	_smash_aura.mesh = aura_mesh
	_smash_aura.material_override = _smash_aura_mat
	_smash_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smash_aura.visible = false
	add_child(_smash_aura)

	var sh_cyl := CylinderMesh.new()
	sh_cyl.top_radius = 0.24
	sh_cyl.bottom_radius = 0.24
	sh_cyl.height = 0.008
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_color = Color(0.04, 0.06, 0.12, 0.56)
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mesh = MeshInstance3D.new()
	_shadow_mesh.mesh = sh_cyl
	_shadow_mesh.material_override = sh_mat
	_shadow_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_mesh.top_level = true
	add_child(_shadow_mesh)

	var plane := PlaneMesh.new()
	plane.size = Vector2(2.60, 2.60)
	_landing_mat = ShaderMaterial.new()
	_landing_mat.shader = LANDING_SHADER
	_landing_mat.set_shader_parameter("clarity", 0.0)
	_landing_mat.set_shader_parameter("visibility", 0.0)
	_landing_quad = MeshInstance3D.new()
	_landing_quad.mesh = plane
	_landing_quad.material_override = _landing_mat
	_landing_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_landing_quad.top_level = true
	add_child(_landing_quad)

	# Primary Catmull-Rom Spline Connected Vector Ribbon Trail!
	_trail_mesh = ImmediateMesh.new()
	_trail_mat = ShaderMaterial.new()
	_trail_mat.shader = VECTOR_TRAIL_SHADER
	_trail_inst = MeshInstance3D.new()
	_trail_inst.name = "VectorTrailRibbon"
	_trail_inst.mesh = _trail_mesh
	_trail_inst.material_override = _trail_mat
	_trail_inst.top_level = true
	_trail_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail_inst)

	# Secondary Orbiting Double-Helix Vector Ribbon (Smashes & Hero Ultimates!)
	_helix_mesh = ImmediateMesh.new()
	_helix_mat = ShaderMaterial.new()
	_helix_mat.shader = VECTOR_TRAIL_SHADER
	_helix_mat.set_shader_parameter("ink_amount", 0.10)
	_helix_mat.set_shader_parameter("chevron_strength", 0.45)
	_helix_inst = MeshInstance3D.new()
	_helix_inst.name = "VectorHelixRibbon"
	_helix_inst.mesh = _helix_mesh
	_helix_inst.material_override = _helix_mat
	_helix_inst.top_level = true
	_helix_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_helix_inst)


func _apply_toon_outline(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var orig := mi.mesh.surface_get_material(s)
				var col := Color(1.0, 1.0, 1.0)
				if orig is StandardMaterial3D:
					col = (orig as StandardMaterial3D).albedo_color
				var outline := ShaderMaterial.new()
				outline.shader = INK_OUTLINE_SHADER
				outline.set_shader_parameter("outline_color", Color(0.07, 0.08, 0.11, 1.0))
				outline.set_shader_parameter("outline_width", 0.012)
				var m := ShaderMaterial.new()
				m.shader = CHIBI_TOON_SHADER
				m.set_shader_parameter("albedo_color", col)
				m.set_shader_parameter("use_texture", false)
				m.set_shader_parameter("rim_strength", 0.35)
				m.next_pass = outline
				mi.set_surface_override_material(s, m)
	for c in node.get_children():
		_apply_toon_outline(c)


func hold_at(pos: Vector3) -> void:
	active_in_flight = false
	is_serve_toss = false
	is_floor_grace = false
	_client_floor_parked = false
	velocity = Vector3.ZERO
	drag_scale = 1.0
	last_shot_kind = &"clear"
	active_skill_id = &""
	curve_accel_x = 0.0
	phantom_brake_time = -1.0
	phantom_brake_drag = 1.0
	zigzag_flip_time = -1.0
	gravity_boost_time = -1.0
	gravity_boost_mult = 1.0
	flight_age = 0.0
	hit_net_this_shot = false
	_net_hit_cooldown = 0.0
	_tumble_timer = 0.0
	_phantom_brake_fired = false
	_zigzag_flipped = false
	global_position = pos
	prev_position = pos
	launch_pos = pos
	launch_is_perfect = false
	launch_shot_tag = ""
	predicted_landing = Vector3(pos.x, 0.0, pos.z)
	perceived_landing = predicted_landing
	time_to_land = 0.0
	landing_reveal_alpha = 0.0
	landing_clarity = 0.0
	_crossed_net = false
	_post_net_age = 0.0
	_initial_time_to_land = 1.0
	_visual_offset_xz = Vector2.ZERO
	_perceived_accum = 0.0
	_perceived_dirty = false
	_trail_knots.clear()
	_pos_history.clear()
	if _trail_mesh != null:
		_trail_mesh.clear_surfaces()
	if _helix_mesh != null:
		_helix_mesh.clear_surfaces()
	if _smash_aura != null:
		_smash_aura.visible = false
	if _visual != null:
		_visual.rotation = Vector3(-0.3, 0.0, 0.0)
	_update_helpers()
	if _landing_quad != null:
		_landing_quad.visible = false


func launch_serve_toss(toss_vel: Vector3) -> void:
	velocity = toss_vel
	prev_position = global_position
	active_in_flight = true
	is_serve_toss = true
	drag_scale = 0.65
	active_skill_id = &""
	curve_accel_x = 0.0
	phantom_brake_time = -1.0
	flight_age = 0.0
	hit_net_this_shot = false
	_net_hit_cooldown = 0.0
	_tumble_timer = 0.0
	_phantom_brake_fired = false
	_trail_knots.clear()
	if _trail_mesh != null:
		_trail_mesh.clear_surfaces()
	if _helix_mesh != null:
		_helix_mesh.clear_surfaces()
	if _smash_aura != null:
		_smash_aura.visible = false


func launch(
	new_vel: Vector3,
	shot_kind: StringName,
	p_drag_scale: float = 1.0,
	skill_id: StringName = &"",
	p_curve_accel_x: float = 0.0,
	p_phantom_brake_time: float = -1.0,
	p_phantom_brake_drag: float = 1.0,
	p_zigzag_flip_time: float = -1.0,
	p_gravity_boost_time: float = -1.0,
	p_gravity_boost_mult: float = 1.0,
	p_is_perfect: bool = false,
	p_shot_tag: String = ""
) -> void:
	velocity = new_vel
	prev_position = global_position
	launch_pos = global_position
	launch_is_perfect = p_is_perfect
	launch_shot_tag = p_shot_tag
	active_in_flight = true
	is_serve_toss = false
	is_floor_grace = false
	_client_floor_parked = false
	shot_seq += 1
	last_shot_kind = shot_kind
	drag_scale = p_drag_scale
	active_skill_id = skill_id
	curve_accel_x = p_curve_accel_x
	phantom_brake_time = p_phantom_brake_time
	phantom_brake_drag = p_phantom_brake_drag
	zigzag_flip_time = p_zigzag_flip_time
	gravity_boost_time = p_gravity_boost_time
	gravity_boost_mult = p_gravity_boost_mult
	flight_age = 0.0
	hit_net_this_shot = false
	_net_hit_cooldown = 0.0
	_tumble_timer = 0.0
	_phantom_brake_fired = false
	_zigzag_flipped = false
	_warp_trigger_age = -1.0
	_warp_fired = false
	_prediction_dirty = true
	_crossed_net = absf(launch_pos.z) < 0.08
	_post_net_age = 0.0
	_initial_time_to_land = 1.0
	time_to_land = 1.0
	perceived_landing = Vector3.ZERO
	landing_reveal_alpha = 0.0
	landing_clarity = 0.0
	_perceived_accum = 0.0
	_perceived_dirty = true
	_visual_offset_xz = _compute_initial_uncertainty_offset(launch_pos, new_vel, shot_kind, p_is_perfect, p_shot_tag)
	_trail_knots.clear()
	_trail_knots.append(global_position)
	_pos_history.clear()
	_pos_history.append(global_position)

	if skill_id != &"":
		var sk := HeroSkillDB.get_skill_by_id(skill_id)
		_skill_primary = sk["primary_color"] as Color
		_skill_accent = sk["accent_color"] as Color
		if _smash_aura != null:
			_smash_aura.visible = true
			_smash_aura.scale = Vector3.ONE * 1.12
			_smash_aura_mat.albedo_color = Color(_skill_primary.r, _skill_primary.g, _skill_primary.b, 0.42)
			_smash_aura_mat.emission = _skill_accent
			_smash_aura_mat.emission_energy_multiplier = 1.55
	elif shot_kind == &"smash":
		if _smash_aura != null:
			_smash_aura.visible = true
			_smash_aura.scale = Vector3.ONE * 0.92
			_smash_aura_mat.albedo_color = Color(1.0, 0.36, 0.10, 0.46)
			_smash_aura_mat.emission = Color(1.0, 0.62, 0.16)
			_smash_aura_mat.emission_energy_multiplier = 1.45
	else:
		if _smash_aura != null:
			_smash_aura.visible = false

	_configure_vector_trail_material()


func arm_spatial_warp(trigger_age: float, exit_pos: Vector3) -> void:
	_warp_trigger_age = trigger_age
	_warp_exit_pos = exit_pos
	_warp_fired = false


func apply_portal_warp_client(exit_pos: Vector3) -> void:
	global_position = exit_pos
	prev_position = exit_pos
	velocity = Vector3(0.0, -7.8, 0.0)
	_trail_knots.clear()
	_trail_knots.append(exit_pos)
	predicted_landing = Vector3(exit_pos.x, _physics.shuttle_radius if _physics != null else 0.07, exit_pos.z)
	perceived_landing = Vector3(exit_pos.x, 0.0, exit_pos.z)
	time_to_land = 0.44
	predicted_in_bounds = true
	_crossed_net = true
	_post_net_age = 0.30
	_visual_offset_xz = Vector2.ZERO
	landing_reveal_alpha = 1.0
	landing_clarity = 0.85
	_prediction_dirty = true
	_perceived_dirty = false
	_update_helpers()


func has_crossed_net() -> bool:
	return _crossed_net


func get_perceived_landing() -> Vector3:
	return perceived_landing if (active_in_flight and not is_serve_toss) else predicted_landing


func _is_deceptive_shot() -> bool:
	if active_skill_id != &"":
		return true
	if phantom_brake_time >= 0.0 or zigzag_flip_time >= 0.0 or gravity_boost_time >= 0.0 or absf(curve_accel_x) >= 4.0:
		return true
	if last_shot_kind == &"smash" or last_shot_kind == &"drive":
		return true
	return launch_shot_tag in [
		"GIAO VẨY!", "ĐẨY CẦU PHẲNG!", "SMASH BLOCK!", "PHẢN TẠT!",
		"GIẢ ĐẬP BỎ NHỎ!", "CUỐN LƯỚI!", "BỎ NHỎ XOÁY!", "TRÁI TAY CHÉM CHÉO!", "VẨY CẦU ĐÁNH LỪA!",
	]


func _has_pending_midair_twist() -> bool:
	if hit_net_this_shot:
		return false
	if phantom_brake_time >= 0.0 and not _phantom_brake_fired:
		return true
	if zigzag_flip_time >= 0.0 and not _zigzag_flipped:
		return true
	if gravity_boost_time >= 0.0 and flight_age < gravity_boost_time:
		return true
	if _warp_trigger_age >= 0.0 and not _warp_fired:
		return true
	return false


func _compute_initial_uncertainty_offset(lpos: Vector3, lvel: Vector3, skind: StringName, is_perf: bool, stag: String) -> Vector2:
	# Deterministic pseudo-offset from launch state (identical on Host & Online Client — 0 extra bytes!)
	if stag == "RƯỚN CỨU!" or stag == "LỆCH LƯỚI!":
		return Vector2.ZERO
	var h1 := sin(lpos.x * 19.37 + lpos.z * 7.13 + lvel.x * 3.71 + lvel.z * 2.19)
	var h2 := cos(lpos.x * 11.23 - lpos.z * 13.71 + lvel.y * 5.47)
	var dir := Vector2(h1, h2)
	if dir.length_squared() < 0.01:
		dir = Vector2(1.0, 0.0)
	else:
		dir = dir.normalized()
	var mag := 0.56 if (active_skill_id != &"" or _is_deceptive_shot()) else (0.44 if is_perf else (0.36 if skind == &"drop" else 0.28))
	if deceptive_mode_practice:
		mag *= 0.55
	return dir * mag


func _configure_vector_trail_material() -> void:
	if _trail_mat == null:
		return
	var is_skill := active_skill_id != &""
	var is_smash := last_shot_kind == &"smash"
	var outer := _trail_color
	var core := Color(1.0, 1.0, 1.0, 1.0)
	var ink := Color(0.06, 0.09, 0.16, 0.85)
	var ink_amt := 0.42
	var flow := 8.5
	var hdr := 1.35
	var chev := 0.55

	if is_skill:
		outer = Color(_skill_primary.r, _skill_primary.g, _skill_primary.b, 0.96)
		core = _skill_accent.lerp(Color.WHITE, 0.55)
		ink = Color(_skill_primary.r * 0.25, _skill_primary.g * 0.25, _skill_primary.b * 0.30, 0.90)
		ink_amt = 0.28
		flow = 17.5
		hdr = 2.45
		chev = 0.88
	elif is_smash:
		outer = Color(1.0, 0.30, 0.08, 0.95)
		core = Color(1.0, 0.95, 0.52, 1.0)
		ink = Color(0.22, 0.04, 0.04, 0.88)
		ink_amt = 0.35
		flow = 15.0
		hdr = 2.10
		chev = 0.78
	elif last_shot_kind == &"drop":
		if phantom_brake_time >= 0.0 and phantom_brake_drag >= 2.50:
			# Just-Defend SMASH BLOCK: crisp frost-cyan dampened counter ribbon!
			outer = Color(0.22, 0.98, 0.94, 0.94)
			core = Color(0.95, 1.0, 1.0, 1.0)
			ink_amt = 0.34
			flow = 11.0
			hdr = 1.75
			chev = 0.60
		elif phantom_brake_time >= 0.0 and absf(curve_accel_x) >= 11.0:
			# Air Feint Drop: deceptive golden-amber smash glint shifting into crisp drop ribbon!
			outer = Color(1.0, 0.72, 0.16, 0.92)
			core = Color(0.90, 1.0, 0.88, 1.0)
			ink_amt = 0.36
			flow = 12.5
			hdr = 1.65
			chev = 0.62
		elif absf(curve_accel_x) >= 7.0:
			# Tight Tumbling Net Spin Drop: bright aqua-mint curving ribbon
			outer = Color(0.14, 0.98, 0.84, 0.90)
			core = Color(0.92, 1.0, 0.98, 1.0)
			ink_amt = 0.40
			flow = 9.0
			hdr = 1.40
			chev = 0.48
		else:
			outer = Color(0.16, 0.92, 0.70, 0.86)
			core = Color(0.88, 1.0, 0.96, 1.0)
			ink_amt = 0.46
			flow = 6.5
			hdr = 1.25
			chev = 0.40
	elif last_shot_kind == &"drive":
		if absf(curve_accel_x) >= 7.0:
			# Backhand Cross-Court Whip Slice: crisp electric-violet curving ribbon
			outer = Color(0.68, 0.36, 1.0, 0.94)
			core = Color(0.96, 0.92, 1.0, 1.0)
			ink_amt = 0.34
			flow = 14.5
			hdr = 1.80
			chev = 0.72
		elif drag_scale <= 0.78:
			# Just-Defend PHẢN TẠT (Counter-Drive): high-energy electric cyan-gold streak!
			outer = Color(0.18, 0.92, 1.0, 0.96)
			core = Color(1.0, 0.96, 0.62, 1.0)
			ink_amt = 0.32
			flow = 16.0
			hdr = 2.05
			chev = 0.82
		else:
			# Flat Push / Flick Serve / Fast Drive: clean sky-cyan laser ribbon
			outer = Color(0.18, 0.78, 1.0, 0.90)
			core = Color(0.92, 0.98, 1.0, 1.0)
			ink_amt = 0.38
			flow = 12.5
			hdr = 1.68
			chev = 0.66
	else:
		if absf(curve_accel_x) >= 6.0:
			# Deceptive Attacking Flick Lob: fast crisp sky-cyan ribbon
			outer = Color(0.16, 0.88, 1.0, 0.90)
			core = Color(0.94, 0.99, 1.0, 1.0)
			ink_amt = 0.38
			flow = 12.5
			hdr = 1.50
			chev = 0.58
		else:
			outer = Color(0.84, 0.95, 1.0, 0.84).lerp(_trail_color, 0.42)
			core = Color(1.0, 1.0, 1.0, 1.0)
			ink_amt = 0.48
			flow = 8.0
			hdr = 1.28
			chev = 0.48

	_trail_mat.set_shader_parameter("outer_color", outer)
	_trail_mat.set_shader_parameter("core_color", core)
	_trail_mat.set_shader_parameter("ink_color", ink)
	_trail_mat.set_shader_parameter("ink_amount", ink_amt)
	_trail_mat.set_shader_parameter("flow_speed", flow)
	_trail_mat.set_shader_parameter("hdr_boost", hdr)
	_trail_mat.set_shader_parameter("chevron_strength", chev)

	if _helix_mat != null:
		var h_col := _skill_accent if is_skill else Color(1.0, 0.82, 0.24, 0.92)
		_helix_mat.set_shader_parameter("outer_color", Color(h_col.r, h_col.g, h_col.b, 0.90))
		_helix_mat.set_shader_parameter("core_color", Color(1.0, 1.0, 1.0, 1.0))
		_helix_mat.set_shader_parameter("flow_speed", flow * 1.15)
		_helix_mat.set_shader_parameter("hdr_boost", hdr * 1.05)


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var real_dt := clampf((now - _last_usec) / 1000000.0, 0.001, 0.05) if _last_usec > 0 else 0.016
	_last_usec = now
	if not active_in_flight or is_serve_toss:
		return
	_helix_phase = fmod(_helix_phase + real_dt * 16.0, TAU * 16.0)
	if _tumble_timer > 0.0 and _visual != null:
		_tumble_timer = maxf(0.0, _tumble_timer - delta)
		_visual.rotate_x(delta * 18.0)
		_visual.rotate_z(delta * 11.0)
	if _trail_knots.size() >= 2 and (_trail_dirty or active_skill_id != &"" or last_shot_kind == &"smash"):
		_trail_dirty = false
		_rebuild_vector_trail()


func step_physics(dt: float, mode: MatchModeData, rules: MatchRules = null) -> void:
	prev_position = global_position
	if not active_in_flight or _client_floor_parked:
		_update_helpers()
		return

	# 2x Sub-stepping (120Hz swept collision precision!) eliminates high-speed net-tunneling & bounce errors!
	var sub_steps := 2
	var sub_dt := dt / float(sub_steps)
	var r := _physics.shuttle_radius

	for _s: int in range(sub_steps):
		var step_prev := global_position
		flight_age += sub_dt
		_net_hit_cooldown = maxf(0.0, _net_hit_cooldown - sub_dt)

		# Elemental Skill Modifiers: Plasma Zigzag Polarity Flip, Phantom Mirage Brake, Gravity Crush!
		var cur_drag := drag_scale
		var cur_curve := -curve_accel_x if _zigzag_flipped else curve_accel_x
		var cur_grav := _physics.gravity * (gravity_boost_mult if (gravity_boost_time >= 0.0 and flight_age >= gravity_boost_time) else 1.0)

		if zigzag_flip_time >= 0.0 and not _zigzag_flipped and flight_age >= zigzag_flip_time:
			_zigzag_flipped = true
			velocity.x = -velocity.x * 0.72
			cur_curve = -curve_accel_x
			_prediction_dirty = true
			_perceived_dirty = true
			plasma_flipped.emit(global_position)

		if _warp_trigger_age >= 0.0 and not _warp_fired and flight_age >= _warp_trigger_age:
			_warp_fired = true
			var entry_p := global_position
			global_position = _warp_exit_pos
			prev_position = _warp_exit_pos
			step_prev = _warp_exit_pos
			velocity = Vector3(0.0, -7.8, 0.0)
			_trail_knots.clear()
			_trail_knots.append(global_position)
			portal_warped.emit(entry_p, _warp_exit_pos)
			predicted_landing = Vector3(_warp_exit_pos.x, r, _warp_exit_pos.z)
			perceived_landing = Vector3(_warp_exit_pos.x, 0.0, _warp_exit_pos.z)
			time_to_land = 0.44
			predicted_in_bounds = true
			_crossed_net = true
			_post_net_age = 0.30
			_visual_offset_xz = Vector2.ZERO
			landing_reveal_alpha = 1.0
			landing_clarity = 0.85
			_prediction_dirty = true
			_perceived_dirty = false
			continue

		if phantom_brake_time >= 0.0 and flight_age >= phantom_brake_time:
			cur_drag = phantom_brake_drag
			cur_curve = 0.0
			if not _phantom_brake_fired:
				_phantom_brake_fired = true
				velocity.x *= 0.24
				velocity.z *= 0.24
				velocity.y = minf(velocity.y, -0.35)
				_prediction_dirty = true
				_perceived_dirty = true
				phantom_braked.emit(global_position)

		var kh := maxf(0.05, _physics.shuttle_drag_x * cur_drag)
		var ky := maxf(0.05, _physics.shuttle_drag_y * cur_drag)
		var v_term := -cur_grav / ky
		var dh := exp(-kh * sub_dt)
		var dy := exp(-ky * sub_dt)

		var prev_v := velocity
		var vx_term := cur_curve / kh
		velocity.x = vx_term + (velocity.x - vx_term) * dh
		velocity.z *= dh
		velocity.y = v_term + (velocity.y - v_term) * dy
		var next_pos := step_prev + (prev_v + velocity) * 0.5 * sub_dt

		# Exact Swept Segment-vs-Net-Plane Collision (Host-authoritative in Online matches — Clients wait for EVENT_NET_CLIP!)
		if not is_serve_toss and not online_client_mode and _net_hit_cooldown <= 0.0:
			var nc := ShuttleSolver.resolve_net_crossing(step_prev, next_pos, velocity, mode, _physics)
			var ev: StringName = nc["event"]
			if ev != &"none":
				next_pos = nc["pos"]
				velocity = nc["vel"]
				var hit_pos: Vector3 = nc["hit_pos"]
				var inten: float = float(nc["intensity"])
				_net_hit_cooldown = 0.24
				hit_net_this_shot = true
				_crossed_net = true
				_post_net_age = 0.30
				_visual_offset_xz = Vector2.ZERO
				shot_seq += 1
				_prediction_dirty = true
				_perceived_dirty = true

				if ev == &"under":
					global_position = next_pos
					active_in_flight = false
					velocity = Vector3.ZERO
					_clear_trail()
					_update_helpers()
					if not online_client_mode:
						passed_under_net.emit(hit_pos)
					return

				if ev == &"cord_over":
					_tumble_timer = 0.42
					curve_accel_x *= 0.20
				else:
					_tumble_timer = 0.55
					curve_accel_x = 0.0
					phantom_brake_time = -1.0
					_warp_trigger_age = -1.0
					_warp_fired = true
					active_skill_id = &""
					if _smash_aura != null:
						_smash_aura.visible = false
				if not online_client_mode:
					net_clipped.emit(hit_pos, inten, ev)

		# Floor contact check
		if next_pos.y <= r:
			var frac := clampf((step_prev.y - r) / maxf(0.0001, step_prev.y - next_pos.y), 0.0, 1.0)
			var hit_floor := step_prev.lerp(next_pos, frac)
			hit_floor.y = r
			global_position = hit_floor
			velocity = Vector3.ZERO
			_clear_trail()
			if online_client_mode:
				# Park silently on floor on Online Client until Host confirms EVENT_STRUCK or EVENT_POINT
				# so lagging snapshots NEVER teleport a landed shuttle back up into the air!
				_client_floor_parked = true
				_update_helpers()
				return
			active_in_flight = false
			_update_helpers()
			grounded.emit(Vector3(hit_floor.x, 0.0, hit_floor.z), hit_net_this_shot)
			return

		global_position = next_pos

	# Append smooth knot for the connected vector ribbon & lag-compensation ring buffer!
	if not is_serve_toss:
		_pos_history.append(global_position)
		while _pos_history.size() > 26:
			_pos_history.pop_front()
		if _trail_knots.is_empty() or _trail_knots[_trail_knots.size() - 1].distance_squared_to(global_position) > 0.0025:
			_trail_knots.append(global_position)
			var max_k := TRAIL_MAX_KNOTS + (8 if active_skill_id != &"" else (4 if last_shot_kind == &"smash" else 0))
			while _trail_knots.size() > max_k:
				_trail_knots.pop_front()
		_trail_dirty = true

	# Align cork smoothly along live aerodynamic velocity vector (unless tumbling off a net cord!)
	if _tumble_timer <= 0.0 and velocity.length_squared() > 0.08:
		var dir := velocity.normalized()
		if absf(dir.y) < 0.98:
			_visual.look_at(global_position + dir, Vector3.UP)
		else:
			_visual.look_at(global_position + dir, Vector3.RIGHT)

	# Event-driven trajectory prediction (~85% less CPU vs recomputing 60x/sec with identical accuracy!)
	var was_first_pred := _prediction_dirty and flight_age <= dt * 2.5
	if _prediction_dirty:
		_prediction_dirty = false
		var pred := ShuttleSolver.predict_landing(
			global_position,
			velocity,
			mode,
			_physics,
			drag_scale,
			rules,
			curve_accel_x,
			phantom_brake_time,
			phantom_brake_drag,
			flight_age,
			zigzag_flip_time,
			gravity_boost_time,
			gravity_boost_mult
		)
		predicted_landing = pred["pos"]
		time_to_land = pred["time"]
		predicted_in_bounds = pred["in_bounds"]
		if was_first_pred:
			_initial_time_to_land = maxf(time_to_land, 0.25)
	else:
		time_to_land = maxf(0.0, time_to_land - dt)
	_step_landing_perception(dt, mode)
	_update_helpers()


func _step_landing_perception(dt: float, mode: MatchModeData) -> void:
	if is_serve_toss:
		landing_reveal_alpha = 0.0
		landing_clarity = 0.0
		return

	if not _crossed_net:
		if (launch_pos.z > 0.0 and global_position.z <= 0.05) or (launch_pos.z < 0.0 and global_position.z >= -0.05):
			_crossed_net = true
	if _crossed_net:
		_post_net_age += dt

	# Perceived landing separates what eyes/AI see from future hidden twists (brake, zigzag flip, gravity slam, lateral spin)!
	var has_curve := absf(curve_accel_x) >= 1.5 and not _phantom_brake_fired
	var has_twist := _has_pending_midair_twist()
	if (not has_curve) and (not has_twist):
		perceived_landing = predicted_landing
		_perceived_dirty = false
	else:
		_perceived_accum += dt
		if _perceived_dirty or _perceived_accum >= 0.05:
			_perceived_accum = 0.0
			_perceived_dirty = false
			var cur_cax := (-curve_accel_x if _zigzag_flipped else curve_accel_x) if has_curve else 0.0
			var curve_read := lerpf(0.22, 0.92, clampf(flight_age / maxf(_initial_time_to_land * 0.78, 0.25), 0.0, 1.0)) if not _zigzag_flipped else 0.95
			var cur_drag := phantom_brake_drag if _phantom_brake_fired else drag_scale
			var cur_grav_t := 0.0 if (gravity_boost_time >= 0.0 and flight_age >= gravity_boost_time) else -1.0
			var cur_grav_m := gravity_boost_mult if cur_grav_t >= 0.0 else 1.0
			var est := ShuttleSolver.predict_landing(
				global_position, velocity, mode, _physics,
				cur_drag, null, cur_cax * curve_read, -1.0, 1.0, flight_age, -1.0, cur_grav_t, cur_grav_m
			)
			var raw_p: Vector3 = est["pos"]
			var max_x := mode.court_half_width + 1.25
			var max_z := mode.court_half_length + 1.25
			raw_p.x = clampf(raw_p.x, -max_x, max_x)
			raw_p.z = clampf(raw_p.z, -max_z, max_z)
			if _phantom_brake_fired or _zigzag_flipped or _warp_fired or hit_net_this_shot or perceived_landing.length_squared() < 0.0001:
				perceived_landing = raw_p
			else:
				perceived_landing = perceived_landing.lerp(raw_p, 0.55)

	# Delayed reveal after crossing the net (extra delay on fast/deceptive shots; safety floor at 0.34s before landing!)
	var is_weak := launch_shot_tag == "RƯỚN CỨU!" or launch_shot_tag == "LỆCH LƯỚI!"
	var is_decep := _is_deceptive_shot()
	var reveal_delay := 0.0 if is_weak else (
		(0.05 if deceptive_mode_practice else (0.14 if _initial_time_to_land < 0.72 else 0.18)) if is_decep else (
		(0.03 if deceptive_mode_practice else 0.10) if launch_is_perfect else (
		0.0 if deceptive_mode_practice else 0.06)))

	var should_show := hit_net_this_shot or (_crossed_net and _post_net_age >= reveal_delay) or (time_to_land <= 0.34)
	if should_show:
		var fade_rate := 16.0 if (hit_net_this_shot or time_to_land <= 0.28) else 7.5
		landing_reveal_alpha = minf(1.0, landing_reveal_alpha + dt * fade_rate)
	else:
		landing_reveal_alpha = 0.0

	# Uncertainty Zone -> Pinpoint X convergence (stays wide while mid-air twist is still pending!)
	var target_clarity: float
	if hit_net_this_shot:
		target_clarity = 0.92
	elif is_weak:
		target_clarity = clampf(1.0 - (time_to_land - 0.44) / 0.65, 0.45, 1.0)
	elif is_decep:
		var hi_t := 0.42 if deceptive_mode_practice else 0.48
		var lo_t := 0.16 if deceptive_mode_practice else 0.18
		target_clarity = clampf(1.0 - (time_to_land - lo_t) / maxf(hi_t - lo_t, 0.08), 0.0, 1.0)
		if _has_pending_midair_twist():
			target_clarity = minf(target_clarity, 0.30)
	else:
		var hi_n := 0.72 if launch_is_perfect else 0.85
		var lo_n := 0.22 if launch_is_perfect else 0.28
		target_clarity = clampf(1.0 - (time_to_land - lo_n) / maxf(hi_n - lo_n, 0.10), 0.0, 1.0)
	landing_clarity = lerpf(landing_clarity, target_clarity, 1.0 - exp(-14.0 * dt))


func get_recent_positions(rewind_sec: float) -> Array[Vector3]:
	if _pos_history.size() < 2 or rewind_sec <= 0.005:
		return [prev_position, global_position]
	var frames_back := clampi(int(round(rewind_sec * 60.0)), 1, _pos_history.size() - 1)
	var start_idx := maxi(0, _pos_history.size() - 1 - frames_back)
	var out: Array[Vector3] = []
	for i: int in range(start_idx, _pos_history.size()):
		out.append(_pos_history[i])
	return out


func advance_visual_lead(lead_sec: float, mode: MatchModeData, rules: MatchRules = null) -> void:
	# Smoothly fast-forward newly launched shuttle on Online Client so it matches Host real-time position!
	if not active_in_flight or is_serve_toss or lead_sec <= 0.015:
		return
	var rem := minf(lead_sec, 0.12)
	while rem > 0.001 and active_in_flight:
		var step := minf(rem, 0.02)
		rem -= step
		# Never fast-forward straight into the floor on Client (wait for authoritative EVENT_POINT)
		if global_position.y + velocity.y * step <= 0.24:
			break
		step_physics(step, mode, rules)


func apply_remote_snapshot(pos: Vector3, vel: Vector3, in_flight: bool, is_toss: bool, p_flight_age: float, p_shot_seq: int = -1) -> void:
	# Drop stale snapshots belonging to an older shot than Client's latest reliable EVENT_STRUCK!
	if p_shot_seq >= 0 and p_shot_seq < shot_seq:
		return
	if not in_flight:
		if active_in_flight or _client_floor_parked:
			hold_at(pos)
		else:
			global_position = global_position.lerp(pos, 0.55)
			_update_helpers()
		return
	var was_flying := active_in_flight
	var seq_advanced := p_shot_seq > 0 and p_shot_seq > shot_seq
	if seq_advanced:
		shot_seq = p_shot_seq
	is_serve_toss = is_toss
	active_in_flight = true
	if not was_flying or is_toss or seq_advanced:
		_client_floor_parked = false
		global_position = pos
		prev_position = pos
		velocity = vel
		flight_age = p_flight_age
		_prediction_dirty = true
		return
	# Same deterministic shot (launched from identical EVENT_STRUCK physics):
	# NEVER pull Client's smooth 60 FPS shuttle backward toward a 140ms-old snapshot!
	if _client_floor_parked:
		return
	if p_shot_seq > 0 and p_shot_seq == shot_seq:
		# Only fast-forward gently if Client fell significantly BEHIND Host (e.g. local frame hitch)
		if p_flight_age > flight_age + 0.12:
			global_position = global_position.lerp(pos, 0.35)
			velocity = velocity.lerp(vel, 0.35)
			flight_age = lerpf(flight_age, p_flight_age, 0.35)
			_prediction_dirty = true
		return
	# Legacy fallback when no shot_seq present: only correct large forward discrepancies
	if p_flight_age > flight_age + 0.08:
		var err := global_position.distance_to(pos)
		if err > 2.25:
			global_position = pos
			prev_position = pos
			velocity = vel
			flight_age = p_flight_age
			_prediction_dirty = true
		elif err > 0.65:
			global_position = global_position.lerp(pos, 0.22)
			velocity = velocity.lerp(vel, 0.25)
			_prediction_dirty = true


func begin_replay_playback() -> void:
	_clear_trail()
	active_in_flight = true
	is_serve_toss = false


func set_replay_pose(pos: Vector3, vel: Vector3, shot_kind: StringName = &"clear", skill_id: StringName = &"") -> void:
	var style_changed := (shot_kind != last_shot_kind) or (skill_id != active_skill_id)
	if style_changed:
		last_shot_kind = shot_kind
		active_skill_id = skill_id
		_trail_knots.clear()
		if skill_id != &"":
			var sk := HeroSkillDB.get_skill_by_id(skill_id)
			_skill_primary = sk["primary_color"] as Color
			_skill_accent = sk["accent_color"] as Color
			if _smash_aura != null:
				_smash_aura.visible = true
				_smash_aura.scale = Vector3.ONE * 1.45
				_smash_aura_mat.albedo_color = Color(_skill_primary.r, _skill_primary.g, _skill_primary.b, 0.78)
				_smash_aura_mat.emission = _skill_accent
				_smash_aura_mat.emission_energy_multiplier = 2.6
		elif shot_kind == &"smash":
			if _smash_aura != null:
				_smash_aura.visible = true
				_smash_aura.scale = Vector3.ONE
				_smash_aura_mat.albedo_color = Color(1.0, 0.36, 0.10, 0.72)
				_smash_aura_mat.emission = Color(1.0, 0.62, 0.16)
				_smash_aura_mat.emission_energy_multiplier = 2.0
		else:
			if _smash_aura != null:
				_smash_aura.visible = false
		_configure_vector_trail_material()

	global_position = pos
	velocity = vel
	if vel.length_squared() > 0.08 and _visual != null:
		var dir := vel.normalized()
		if absf(dir.y) < 0.98:
			_visual.look_at(global_position + dir, Vector3.UP)
		else:
			_visual.look_at(global_position + dir, Vector3.RIGHT)
	if _trail_knots.is_empty() or _trail_knots[_trail_knots.size() - 1].distance_squared_to(pos) > 0.004:
		_trail_knots.append(pos)
		while _trail_knots.size() > 24:
			_trail_knots.pop_front()
	if _trail_knots.size() >= 2:
		_rebuild_vector_trail()
	_update_helpers()
	if _landing_quad != null:
		_landing_quad.visible = false


func _clear_trail() -> void:
	if _landing_quad != null:
		_landing_quad.visible = false
	_trail_knots.clear()
	if _trail_mesh != null:
		_trail_mesh.clear_surfaces()
	if _helix_mesh != null:
		_helix_mesh.clear_surfaces()
	if _smash_aura != null:
		_smash_aura.visible = false


func _catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


func _rebuild_vector_trail() -> void:
	_trail_mesh.clear_surfaces()
	_helix_mesh.clear_surfaces()
	if _trail_knots.size() < 2:
		return

	# Pin the head point directly to the shuttlecock's feather skirt so there is ZERO gap!
	var head_dir := velocity.normalized() if velocity.length_squared() > 0.04 else Vector3(0.0, 0.0, -1.0)
	var live_head := global_position - head_dir * 0.05

	var pts := _trail_pts_buf
	pts.clear()
	for p: Vector3 in _trail_knots:
		pts.append(p)
	if pts[pts.size() - 1].distance_squared_to(live_head) > 0.0004:
		pts.append(live_head)
	else:
		pts[pts.size() - 1] = live_head

	# Subdivide with Catmull-Rom spline for razor-smooth curved vector trail (reused buffer, zero per-frame Array alloc!)
	var smooth := _trail_smooth_buf
	smooth.clear()
	var kn := pts.size()
	for i: int in range(kn - 1):
		var p0 := pts[maxi(i - 1, 0)]
		var p1 := pts[i]
		var p2 := pts[i + 1]
		var p3 := pts[mini(i + 2, kn - 1)]
		for sub: int in range(TRAIL_SUBDIV):
			smooth.append(_catmull_rom(p0, p1, p2, p3, float(sub) / float(TRAIL_SUBDIV)))
	smooth.append(pts[kn - 1])

	var n := smooth.size()
	if n < 2:
		return

	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else MatchCameraRig.NEUTRAL_POS
	var is_skill := active_skill_id != &""
	var is_smash := last_shot_kind == &"smash"
	var spd_factor := clampf(velocity.length() / 14.5, 0.55, 1.32)
	var base_w := (0.22 if is_skill else (0.19 if is_smash else (0.11 if last_shot_kind == &"drive" else 0.085))) * spd_factor

	# Primary connected UV-mapped Vector Ribbon
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in range(n):
		var u := float(i) / float(n - 1)
		var p := smooth[i]
		var tang := (smooth[mini(i + 1, n - 1)] - smooth[maxi(i - 1, 0)])
		tang = tang.normalized() if tang.length_squared() > 0.00001 else head_dir
		var to_cam := (cam_pos - p).normalized()
		var side := tang.cross(to_cam)
		side = Vector3.RIGHT if side.length_squared() < 0.0004 else side.normalized()
		var hw := base_w

		_trail_mesh.surface_set_uv(Vector2(u, 0.0))
		_trail_mesh.surface_add_vertex(p - side * hw)
		_trail_mesh.surface_set_uv(Vector2(u, 1.0))
		_trail_mesh.surface_add_vertex(p + side * hw)
	_trail_mesh.surface_end()

	# Orbiting Helical Secondary Vector Ribbon for Smashes & Hero Ultimates!
	if is_skill or is_smash:
		var helix_r_max := 0.18 if is_skill else 0.13
		var helix_w := 0.075 if is_skill else 0.055
		var twists := 3.6 if is_skill else 2.2
		_helix_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i: int in range(n):
			var u := float(i) / float(n - 1)
			var p := smooth[i]
			var tang := (smooth[mini(i + 1, n - 1)] - smooth[maxi(i - 1, 0)])
			tang = tang.normalized() if tang.length_squared() > 0.00001 else head_dir
			var ref_up := Vector3.UP if absf(tang.y) < 0.92 else Vector3.RIGHT
			var right_v := tang.cross(ref_up).normalized()
			var up_v := right_v.cross(tang).normalized()

			var env := sin(u * PI) * (1.0 - smoothstep_f(0.86, 1.0, u))
			var ang := u * TAU * twists - _helix_phase
			var offset := (right_v * cos(ang) + up_v * sin(ang)) * (helix_r_max * env)
			var hp := p + offset

			var to_cam := (cam_pos - hp).normalized()
			var side := tang.cross(to_cam)
			side = Vector3.RIGHT if side.length_squared() < 0.0004 else side.normalized()

			_helix_mesh.surface_set_uv(Vector2(u, 0.0))
			_helix_mesh.surface_add_vertex(hp - side * helix_w)
			_helix_mesh.surface_set_uv(Vector2(u, 1.0))
			_helix_mesh.surface_add_vertex(hp + side * helix_w)
		_helix_mesh.surface_end()


func smoothstep_f(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.0001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _update_helpers() -> void:
	if _shadow_mesh == null or _landing_quad == null:
		return
	if not is_inside_tree():
		return
	var h := maxf(0.0, global_position.y - _physics.shuttle_radius)
	var sh_sc := clampf(1.0 - h * 0.085, 0.42, 1.0)
	_shadow_mesh.global_position = Vector3(global_position.x, 0.020, global_position.z)
	_shadow_mesh.scale = Vector3(sh_sc, 1.0, sh_sc)

	_landing_quad.visible = active_in_flight and (not is_serve_toss) and landing_reveal_alpha > 0.015
	if _landing_quad.visible:
		var off_scale := (1.0 - landing_clarity) * (1.0 - landing_clarity)
		var show_x := perceived_landing.x + _visual_offset_xz.x * off_scale
		var show_z := perceived_landing.z + _visual_offset_xz.y * off_scale
		_landing_quad.global_position = Vector3(show_x, 0.026, show_z)
		# Uniform color (NO IN/OUT spoil!): defender must judge boundary lines by eye!
		var col := Color(1.0, 0.12, 0.16, 1.0) if active_skill_id != &"" else Color(0.98, 0.18, 0.16, 1.0)
		_landing_quad.scale = Vector3(1.18, 1.0, 1.18) if active_skill_id != &"" else Vector3.ONE
		_landing_mat.set_shader_parameter("ring_color", col)
		_landing_mat.set_shader_parameter("progress", clampf(1.0 - (time_to_land / maxf(_initial_time_to_land, 0.35)), 0.0, 1.0))
		_landing_mat.set_shader_parameter("clarity", landing_clarity)
		_landing_mat.set_shader_parameter("visibility", landing_reveal_alpha)
