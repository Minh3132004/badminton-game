class_name CourtArena
extends Node3D

const REF_STAND_SCENE: PackedScene = preload("res://assets/models/courts/referee_stand.glb")
const BENCH_SCENE: PackedScene = preload("res://assets/models/courts/team_bench.glb")
const PALM_BEND_SCENE: PackedScene = preload("res://assets/models/courts/palm_bend.glb")
const PALM_STRAIGHT_SCENE: PackedScene = preload("res://assets/models/courts/palm_straight.glb")
const PALM_COLORMAP: Texture2D = preload("res://assets/models/courts/Textures/colormap.png")
const NET_ALPHA_TEX: Texture2D = preload("res://assets/textures/net_mesh_alpha.png")
const NET_RIPPLE_SHADER: Shader = preload("res://assets/shaders/net_ripple.gdshader")
const LIGHT_BEAM_SHADER: Shader = preload("res://assets/shaders/light_beam.gdshader")
const CYCLORAMA_SHADER: Shader = preload("res://assets/shaders/arena_backdrop_cyclorama.gdshader")

const ARENA_BACKDROPS: Dictionary = {
	"christmas_concert": "res://assets/textures/backdrops/backdrop_christmas_concert.jpg",
	"indoor_maple": "res://assets/textures/backdrops/backdrop_indoor_maple.jpg",
	"sunset_beach": "res://assets/textures/backdrops/backdrop_sunset_beach.jpg",
	"tokyo_night": "res://assets/textures/backdrops/backdrop_tokyo_night.jpg",
	"kyoto_sakura": "res://assets/textures/backdrops/backdrop_kyoto_sakura.jpg",
	"cyber_dome": "res://assets/textures/backdrops/backdrop_cyber_dome.jpg",
}

const INDOOR_PERIM_PAD_X: float = 8.40
const INDOOR_PERIM_PAD_Z: float = 6.20
const INDOOR_CHAMFER: float = 3.45

static var _res_cache: Dictionary = {}
static var _unit_box_mesh: BoxMesh = null


static func _load_res_cached(path: String) -> Resource:
	if path == "":
		return null
	if _res_cache.has(path):
		return _res_cache[path] as Resource
	if not ResourceLoader.exists(path):
		return null
	var st := ResourceLoader.load_threaded_get_status(path)
	var res: Resource = ResourceLoader.load_threaded_get(path) if st == ResourceLoader.THREAD_LOAD_LOADED else load(path)
	_res_cache[path] = res
	return res


var _geometry_root: Node3D
var _crowd: CrowdManager
var _umpire: Umpire3D
var _serve_box_root: Node3D
var _serve_box_fill: MeshInstance3D
var _serve_box_border_nodes: Array[MeshInstance3D] = []
var _stand_box_root: Node3D
var _stand_box_fill: MeshInstance3D
var _stand_box_border_nodes: Array[MeshInstance3D] = []

# Interactive physical net ripple state
var _net_mat: ShaderMaterial
var _net_top_tape: MeshInstance3D
var _net_span: float = 9.0
var _net_base_y: float = 1.55
var _net_ripple_age: float = 5.0
var _net_ripple_strength: float = 0.0
var _net_ripple_dir: float = 1.0

# Reactive stadium LED perimeter & Live 3D Jumbo-Tron Broadcast Screen!
var _led_shared_mat: StandardMaterial3D = null
var _mat_cache: Dictionary = {}
var _static_batches: Dictionary = {}
var _led_base_color: Color = Color(0.20, 0.90, 0.72)
var _hype_color_a: Color = Color(1.0, 0.58, 0.14)
var _hype_color_b: Color = Color(1.0, 0.90, 0.30)
var _hype_timer: float = 0.0
var _drama_kind: StringName = &"none"
var _arena_time: float = 0.0

var _jumbo_score_lbl: Label3D
var _jumbo_sub_lbl: Label3D
var _jumbo_banner_lbl: Label3D
var _jumbo_banner_timer: float = 0.0

# Animated Arena Environmental Details (Kyoto GPU-instanced petals, Cyber Dome rings, Christmas Concert snow/equalizer/spotlights!)
var _sakura_mm: MultiMesh = null
var _sakura_seeds: Array[Vector4] = []
var _cyber_rings: Array[MeshInstance3D] = []
var _xmas_snow_mm: MultiMesh = null
var _xmas_snow_seeds: Array[Vector4] = []
var _xmas_eq_bars: Array[Node3D] = []
var _xmas_stars: Array[MeshInstance3D] = []
var _xmas_sweeps: Array[Node3D] = []
var _xmas_sweep_base_z: Array[float] = []
var _xmas_smooth: bool = false


func step_crowd(real_dt: float, shuttle_pos: Vector3, rally_hits: int) -> void:
	step_arena(real_dt, shuttle_pos, rally_hits)


func step_arena(real_dt: float, shuttle_pos: Vector3, rally_hits: int) -> void:
	var dt := minf(real_dt, 0.05)
	_arena_time += dt

	if _crowd != null:
		_crowd.step_crowd(dt, shuttle_pos, rally_hits)

	if _umpire != null:
		_umpire.step_umpire(dt, shuttle_pos)

	# Step dynamic net mesh ripple & top tape physical bounce!
	if _net_ripple_age < 1.5 and _net_mat != null:
		_net_ripple_age += dt
		_net_mat.set_shader_parameter("impact_age", _net_ripple_age)
		if _net_top_tape != null:
			var wobble := sin(_net_ripple_age * 32.0) * exp(-_net_ripple_age * 5.0) * _net_ripple_strength
			_net_top_tape.position.z = wobble * 0.09 * _net_ripple_dir
			_net_top_tape.position.y = _net_base_y - 0.035 - absf(wobble) * 0.025
	elif _net_top_tape != null and absf(_net_top_tape.position.z) > 0.001:
		_net_top_tape.position.z = 0.0
		_net_top_tape.position.y = _net_base_y - 0.035

	# Pulse stadium LED boards & Jumbo-Tron frame on Smashes, Points & Hero Ultimates (1 shared material!)
	if _led_shared_mat != null:
		if _hype_timer > 0.0:
			_hype_timer = maxf(0.0, _hype_timer - dt)
			var flash := 0.5 + 0.5 * sin(_arena_time * 22.0)
			var col := _hype_color_a.lerp(_hype_color_b, flash)
			var energy := lerpf(1.4, 2.8, clampf(_hype_timer, 0.0, 1.0))
			_led_shared_mat.albedo_color = col
			_led_shared_mat.emission = col
			_led_shared_mat.emission_energy_multiplier = energy
		else:
			if _drama_kind == &"match_point":
				var mp_pulse := 0.5 + 0.5 * sin(_arena_time * 6.5)
				var mp_col := _led_base_color.lerp(Color(1.0, 0.78, 0.20), mp_pulse * 0.65)
				_led_shared_mat.albedo_color = mp_col
				_led_shared_mat.emission = mp_col
				_led_shared_mat.emission_energy_multiplier = 1.45 + mp_pulse * 0.55
			elif _drama_kind == &"set_point" or _drama_kind == &"deuce":
				var dp_pulse := 0.5 + 0.5 * sin(_arena_time * 4.5)
				var dp_col := _led_base_color.lerp(Color(1.0, 0.42, 0.38) if _drama_kind == &"set_point" else Color(0.28, 0.94, 1.0), dp_pulse * 0.45)
				_led_shared_mat.albedo_color = dp_col
				_led_shared_mat.emission = dp_col
				_led_shared_mat.emission_energy_multiplier = 1.35 + dp_pulse * 0.35
			else:
				var breathe := 1.25 + 0.22 * sin(_arena_time * 2.4)
				_led_shared_mat.albedo_color = _led_base_color
				_led_shared_mat.emission = _led_base_color
				_led_shared_mat.emission_energy_multiplier = breathe

	# Animate Jumbo-Tron highlight banner fade
	if _jumbo_banner_timer > 0.0 and _jumbo_banner_lbl != null:
		_jumbo_banner_timer = maxf(0.0, _jumbo_banner_timer - dt)
		var pulse := 1.0 + sin(_arena_time * 18.0) * 0.06
		_jumbo_banner_lbl.scale = Vector3(pulse, pulse, 1.0)
		if _jumbo_banner_timer <= 0.0:
			_jumbo_banner_lbl.visible = false

	# Animate drifting Kyoto Sakura Shrine petals (1 GPU-instanced MultiMesh draw call!)
	if _sakura_mm != null and not _sakura_seeds.is_empty():
		var active_petals := mini(_sakura_seeds.size(), 18 if _xmas_smooth else _sakura_seeds.size())
		_sakura_mm.visible_instance_count = active_petals
		for i: int in range(active_petals):
			var sd := _sakura_seeds[i]
			var y := fposmod(sd.y - _arena_time * sd.w, 8.5) + 0.35
			var x := sd.x + sin(_arena_time * 1.3 + sd.z) * 1.15
			var z := sd.z + cos(_arena_time * 0.9 + sd.x) * 0.85
			var rot := Vector3(_arena_time * 1.6 + sd.x, _arena_time * 2.1 + sd.z, sin(_arena_time * 2.4 + sd.y) * 0.8)
			_sakura_mm.set_instance_transform(i, Transform3D(Basis.from_euler(rot), Vector3(x, y, z)))

	# Animate Cyber Sky Dome floating holographic halo rings!
	if not _cyber_rings.is_empty():
		var spin_boost := 3.2 if _hype_timer > 0.0 else 1.0
		for i: int in range(_cyber_rings.size()):
			var rg := _cyber_rings[i]
			var dir := 1.0 if i % 2 == 0 else -1.0
			rg.rotate_y(dt * 0.42 * dir * spin_boost)
			rg.rotation.x = sin(_arena_time * 0.7 + float(i) * 1.6) * 0.06

	# Animate Christmas Concert Stage: 3D Equalizer Bars, Rotating Tree Stars, Sweeping Spotlights & GPU-Instanced Snow!
	if not _xmas_eq_bars.is_empty():
		var beat := _arena_time * 6.4 # ~122 BPM festive concert groove!
		var hype_mul := 1.65 if _hype_timer > 0.0 else (1.0 + clampf(float(rally_hits) * 0.06, 0.0, 0.42))
		for i: int in range(_xmas_eq_bars.size()):
			var bar := _xmas_eq_bars[i]
			var wave := 0.35 + 0.65 * absf(sin(beat + float(i) * 0.62) * cos(beat * 0.45 + float(i) * 0.31))
			var target_sy := clampf(wave * hype_mul, 0.22, 1.85)
			bar.scale.y = lerpf(bar.scale.y, target_sy, 1.0 - exp(-14.0 * dt))

	if not _xmas_stars.is_empty():
		for i: int in range(_xmas_stars.size()):
			var st := _xmas_stars[i]
			st.rotate_y(dt * (1.25 if i % 2 == 0 else -1.25))
			var pulse := 1.0 + sin(_arena_time * 3.8 + float(i) * 1.5) * 0.09
			st.scale = Vector3.ONE * pulse

	if not _xmas_sweeps.is_empty():
		for i: int in range(_xmas_sweeps.size()):
			var sw := _xmas_sweeps[i]
			var spd := 1.15 if _hype_timer > 0.0 else 0.58
			sw.rotation.z = _xmas_sweep_base_z[i] + sin(_arena_time * spd + float(i) * 1.65) * 0.24

	if _xmas_snow_mm != null and not _xmas_snow_seeds.is_empty():
		var active_flakes := mini(_xmas_snow_seeds.size(), 44 if _xmas_smooth else _xmas_snow_seeds.size())
		_xmas_snow_mm.visible_instance_count = active_flakes
		for i: int in range(active_flakes):
			var sd := _xmas_snow_seeds[i]
			var fy := fposmod(sd.y - _arena_time * sd.w, 10.6) + 0.22
			var fx := sd.x + sin(_arena_time * 0.95 + sd.z * 0.7) * 0.65
			var fz := sd.z + cos(_arena_time * 0.75 + sd.x * 0.5) * 0.48
			var sz := 0.75 + 0.35 * sin(_arena_time * 2.4 + float(i))
			_xmas_snow_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sz), Vector3(fx, fy, fz)))


func update_jumbotron(score_left: int, score_right: int, sub_text: String, banner_text: String = "", accent_col: Color = Color(0.24, 0.94, 1.0)) -> void:
	if _jumbo_score_lbl != null:
		_jumbo_score_lbl.text = "%02d  —  %02d" % [score_left, score_right]
	if _jumbo_sub_lbl != null:
		_jumbo_sub_lbl.text = sub_text
	if banner_text != "" and _jumbo_banner_lbl != null:
		_jumbo_banner_lbl.text = banner_text
		_jumbo_banner_lbl.modulate = accent_col
		_jumbo_banner_lbl.visible = true
		_jumbo_banner_timer = 2.4


func trigger_net_ripple(hit_pos: Vector3, intensity: float = 0.85, dir_z: float = 1.0) -> void:
	if _net_mat == null:
		return
	var u := clampf((hit_pos.x / maxf(_net_span, 1.0)) + 0.5, 0.05, 0.95)
	var net_bottom := _net_base_y - 0.06 - 0.76
	var v := clampf((hit_pos.y - net_bottom) / 0.76, 0.05, 0.95)
	_net_ripple_age = 0.0
	_net_ripple_strength = clampf(intensity, 0.25, 1.0)
	_net_ripple_dir = 1.0 if dir_z >= 0.0 else -1.0
	_net_mat.set_shader_parameter("impact_uv", Vector2(u, 1.0 - v))
	_net_mat.set_shader_parameter("impact_strength", _net_ripple_strength)
	_net_mat.set_shader_parameter("impact_age", 0.0)
	_net_mat.set_shader_parameter("impact_dir", _net_ripple_dir)


func set_drama_lighting(kind: StringName) -> void:
	_drama_kind = kind


func trigger_arena_hype(primary: Color, accent: Color, duration: float = 0.9) -> void:
	_hype_color_a = primary
	_hype_color_b = accent
	_hype_timer = maxf(_hype_timer, duration)


func trigger_smash_hype() -> void:
	if _crowd != null:
		_crowd.trigger_smash_hype()


func trigger_point_cheer(winner_team: int, is_match_win: bool = false) -> void:
	if _crowd != null:
		_crowd.trigger_point_cheer(winner_team, is_match_win)


func trigger_umpire_signal(kind: StringName, team: int = 0, duration: float = 1.65) -> void:
	if _umpire != null:
		_umpire.trigger_signal(kind, team, duration)


func set_smooth_quality(enabled: bool) -> void:
	_xmas_smooth = enabled
	if _crowd != null:
		_crowd.smooth_mode = enabled


func rebuild(mode: MatchModeData, court_cfg: Dictionary, physics: BadmintonPhysics, viewer_team: int = 0) -> void:
	if _geometry_root != null:
		_geometry_root.queue_free()
	_led_shared_mat = null
	_mat_cache.clear()
	_sakura_mm = null
	_sakura_seeds.clear()
	_cyber_rings.clear()
	_xmas_snow_mm = null
	_xmas_snow_seeds.clear()
	_xmas_eq_bars.clear()
	_xmas_stars.clear()
	_xmas_sweeps.clear()
	_xmas_sweep_base_z.clear()
	_net_mat = null
	_net_top_tape = null
	_jumbo_score_lbl = null
	_jumbo_sub_lbl = null
	_jumbo_banner_lbl = null
	_jumbo_banner_timer = 0.0
	_hype_timer = 0.0
	_drama_kind = &"none"

	_geometry_root = Node3D.new()
	_geometry_root.name = "CourtGeometry"
	add_child(_geometry_root)
	_begin_static_batch()

	var cid := str(court_cfg.get("id", "indoor_maple"))
	var hw := mode.court_half_width
	var hl := mode.court_half_length
	var net_h := physics.net_height
	_net_base_y = net_h
	var lw := 0.075
	var yl := 0.018

	var surround_col := Color.html(str(court_cfg.get("surround_color", "#d4a46a")))
	var line_col := Color.html(str(court_cfg.get("line_color", "#ffffff")))

	# Wide polished arena surround floor (subtle sheen for grand stadium feel!)
	_add_static_box(Vector3(hw * 2.0 + 44.0, 0.30, hl * 2.0 + 46.0), Vector3(0.0, -0.15, 0.0), surround_col, 0.44 if cid != "sunset_beach" else 0.88)

	# Crisp BWF tournament court mat
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(hw * 2.0, hl * 2.0)
	var floor_inst := MeshInstance3D.new()
	floor_inst.name = "BadmintonCourtFloor"
	floor_inst.mesh = floor_mesh
	floor_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat_path := str(court_cfg.get("floor_material", "res://assets/materials/mat_court_badminton.tres"))
	var floor_mat := _load_res_cached(mat_path) as Material
	if floor_mat != null:
		floor_inst.material_override = floor_mat
	floor_inst.position = Vector3(0.0, 0.010, 0.0)
	_geometry_root.add_child(floor_inst)

	# Clean edge framing: indoor arenas use a razor-sharp flush court inside the wide free-zone (zero heavy apron clutter!)
	var is_indoor := cid == "indoor_maple" or cid == "tokyo_night" or cid == "cyber_dome" or cid == "christmas_concert"
	if not is_indoor and cid != "sunset_beach":
		var apron_col := Color(0.18, 0.10, 0.14)
		for sx: float in [-1.0, 1.0]:
			_add_static_box(Vector3(0.45, 0.010, hl * 2.0 + 0.9), Vector3(sx * (hw + 0.24), 0.008, 0.0), apron_col, 0.46)
		for sz: float in [-1.0, 1.0]:
			_add_static_box(Vector3(hw * 2.0 + 0.9, 0.010, 0.45), Vector3(0.0, 0.008, sz * (hl + 0.24)), apron_col, 0.46)

	# Official BWF Badminton Court Lines
	var inner_line_x := (hw - 0.50) if mode.is_doubles() else MatchModeData.SINGLES_HALF_WIDTH
	for sx: float in [-1.0, 1.0]:
		_add_static_box(Vector3(lw, 0.008, hl * 2.0 + lw), Vector3(sx * hw, yl, 0.0), line_col, 0.42)
		_add_static_box(Vector3(lw * 0.75, 0.008, hl * 2.0), Vector3(sx * inner_line_x, yl, 0.0), line_col, 0.42)

	if not mode.is_doubles():
		var tram_w := hw - MatchModeData.SINGLES_HALF_WIDTH
		var tram_cx := MatchModeData.SINGLES_HALF_WIDTH + tram_w * 0.5
		var tram_mat := StandardMaterial3D.new()
		tram_mat.albedo_color = Color(0.03, 0.08, 0.12, 0.30)
		tram_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tram_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for sx: float in [-1.0, 1.0]:
			var pm := PlaneMesh.new()
			pm.size = Vector2(tram_w - 0.04, hl * 2.0)
			var inst := MeshInstance3D.new()
			inst.mesh = pm
			inst.material_override = tram_mat
			inst.position = Vector3(sx * tram_cx, 0.014, 0.0)
			_geometry_root.add_child(inst)

	_build_serve_box_overlay()

	var short_z := MatchModeData.SHORT_SERVICE_LINE
	var dbl_long_z := MatchModeData.DOUBLES_LONG_SERVICE_LINE
	for sz: float in [-1.0, 1.0]:
		_add_static_box(Vector3(hw * 2.0 + lw, 0.008, lw), Vector3(0.0, yl, sz * hl), line_col, 0.42)
		_add_static_box(Vector3(hw * 2.0, 0.008, lw * 0.8), Vector3(0.0, yl, sz * dbl_long_z), line_col, 0.42)
		_add_static_box(Vector3(hw * 2.0, 0.008, lw * 0.8), Vector3(0.0, yl, sz * short_z), line_col, 0.42)
		_add_static_box(Vector3(lw * 0.75, 0.008, hl - short_z), Vector3(0.0, yl, sz * (short_z + (hl - short_z) * 0.5)), line_col, 0.42)

	# Tournament Net Posts + Weighted Bases
	var post_x := hw + 0.16
	for sx: float in [-1.0, 1.0]:
		_add_cylinder(0.058, net_h + 0.10, Vector3(sx * post_x, (net_h + 0.10) * 0.5, 0.0), Color(0.14, 0.22, 0.36))
		_add_static_box(Vector3(0.24, 0.14, 0.36), Vector3(sx * (post_x + 0.06), 0.07, 0.0), Color(0.10, 0.14, 0.22), 0.45)

	# Interactive Rippling Badminton Net Mesh (24x6 subdivisions so waves visibly ripple on shuttle impact!)
	_net_span = hw * 2.0 + 0.28
	var net_body_h := 0.76
	_net_top_tape = _add_box(Vector3(_net_span, 0.075, 0.055), Vector3(0.0, net_h - 0.035, 0.0), Color(1.0, 1.0, 1.0), 0.32)
	_add_static_box(Vector3(_net_span, 0.028, 0.034), Vector3(0.0, net_h - net_body_h - 0.04, 0.0), Color(0.92, 0.94, 0.98), 0.48)

	var net_plane := PlaneMesh.new()
	net_plane.size = Vector2(_net_span, net_body_h)
	net_plane.subdivide_width = 24
	net_plane.subdivide_depth = 6
	net_plane.orientation = PlaneMesh.FACE_Z

	_net_mat = ShaderMaterial.new()
	_net_mat.shader = NET_RIPPLE_SHADER
	_net_mat.set_shader_parameter("net_texture", NET_ALPHA_TEX)
	_net_mat.set_shader_parameter("net_color", Color(0.09, 0.12, 0.18, 1.0) if cid != "tokyo_night" else Color(0.14, 0.28, 0.42, 1.0))
	_net_mat.set_shader_parameter("impact_strength", 0.0)
	_net_mat.set_shader_parameter("impact_age", 5.0)

	var net_inst := MeshInstance3D.new()
	net_inst.name = "BadmintonNetMesh"
	net_inst.mesh = net_plane
	net_inst.material_override = _net_mat
	net_inst.position = Vector3(0.0, net_h - 0.06 - net_body_h * 0.5, 0.0)
	_geometry_root.add_child(net_inst)

	# Umpire chair + Animated 3D Chibi BWF Official Umpire (tucked neatly near outer board on indoor arenas!)
	var ref_x := -(hw + INDOOR_PERIM_PAD_X - 1.55) if is_indoor else -(post_x + 1.0)
	var ref_stand := REF_STAND_SCENE.instantiate() as Node3D
	ref_stand.position = Vector3(ref_x, 0.0, 0.0)
	ref_stand.rotation.y = PI * 0.5
	_geometry_root.add_child(ref_stand)

	_umpire = Umpire3D.new()
	_umpire.name = "OfficialUmpire3D"
	_umpire.position = Vector3(0.0, 1.82, 0.04)
	ref_stand.add_child(_umpire)

	var bench_x := (hw + INDOOR_PERIM_PAD_X - 1.15) if is_indoor else (hw + 1.85)
	for sz: float in [-hl * 0.52, hl * 0.52]:
		var bench := BENCH_SCENE.instantiate() as Node3D
		bench.position = Vector3(bench_x, 0.0, sz)
		bench.rotation.y = -PI * 0.5
		_geometry_root.add_child(bench)

	var far_sign := -1.0 if viewer_team == 0 else 1.0
	if cid == "sunset_beach":
		_build_beach_scenery(hw, hl, far_sign)
	elif cid == "kyoto_sakura":
		_build_kyoto_sakura_scenery(hw, hl, far_sign)
	elif cid == "cyber_dome":
		_build_cyber_dome_scenery(hw, hl, far_sign)
	elif cid == "christmas_concert":
		_build_christmas_concert_scenery(hw, hl, far_sign)
	else:
		_build_indoor_gym(hw, hl, cid == "tokyo_night", far_sign)

	_commit_static_batches()

	_crowd = CrowdManager.new()
	_crowd.name = "StadiumCrowd"
	_geometry_root.add_child(_crowd)
	_crowd.build_for_court(mode, court_cfg, viewer_team)


func _build_clean_octagonal_indoor_shell(
	hw: float,
	hl: float,
	far_sign: float,
	board_col: Color,
	top_rail_col: Color,
	trim_col: Color,
	aisle_cols: Array[Color],
	seat_a: Color,
	seat_b: Color,
	jumbo_title: String = "BADMINTON PRO ARENA"
) -> Dictionary:
	# Unified Clean High-Angle Tournament Indoor Shell:
	# - Expansive unobstructed free-zone floor surrounded by sleek 8-sided chamfered perimeter boards
	# - Darkened 5-tier stadium bleachers on left, right, far-back & chamfered corners to spotlight center court
	# - Subtle glowing vertical aisle markers + sleek low-profile far Jumbo-Tron (ZERO overhead sightline clutter!)
	_led_base_color = trim_col
	var perim_x := hw + INDOOR_PERIM_PAD_X
	var perim_z := hl + INDOOR_PERIM_PAD_Z
	var ch := INDOOR_CHAMFER
	var in_z := -far_sign
	var board_h := 0.72
	var board_t := 0.24

	# 1. Octagonal Low Perimeter Sponsor Boards (Far center + 2x 45-deg Chamfered Corners + Long Side Boards)
	var far_straight_w := (perim_x - ch) * 2.0 + 0.14
	_add_static_box(Vector3(far_straight_w, board_h, board_t), Vector3(0.0, board_h * 0.5, far_sign * perim_z), board_col, 0.42)
	_add_static_box(Vector3(far_straight_w + 0.04, 0.07, board_t + 0.05), Vector3(0.0, board_h + 0.025, far_sign * perim_z), top_rail_col, 0.30)
	_add_led_strip(Vector3(far_straight_w, 0.055, board_t + 0.04), Vector3(0.0, board_h - 0.08, far_sign * perim_z), trim_col, 1.35)

	var diag_len := ch * sqrt(2.0) + 0.24
	for sx: float in [-1.0, 1.0]:
		var mid_x := sx * (perim_x - ch * 0.5)
		var mid_z := far_sign * (perim_z - ch * 0.5)
		var rot_y := sx * far_sign * PI * 0.25
		_add_static_box(Vector3(diag_len, board_h, board_t), Vector3(mid_x, board_h * 0.5, mid_z), board_col, 0.42, rot_y)
		_add_static_box(Vector3(diag_len + 0.04, 0.07, board_t + 0.05), Vector3(mid_x, board_h + 0.025, mid_z), top_rail_col, 0.30, rot_y)
		var dl := _add_led_strip(Vector3(diag_len, 0.055, board_t + 0.04), Vector3(mid_x, board_h - 0.08, mid_z), trim_col, 1.35)
		dl.rotation.y = rot_y

		# Side boards extend smoothly from far chamfer past the near bottom screen corners!
		var side_z_far := far_sign * (perim_z - ch)
		var side_z_near := -far_sign * (perim_z + 7.2)
		var side_len := absf(side_z_near - side_z_far) + 0.16
		var side_mid_z := (side_z_far + side_z_near) * 0.5
		_add_static_box(Vector3(board_t, board_h, side_len), Vector3(sx * perim_x, board_h * 0.5, side_mid_z), board_col, 0.42)
		_add_static_box(Vector3(board_t + 0.05, 0.07, side_len + 0.04), Vector3(sx * perim_x, board_h + 0.025, side_mid_z), top_rail_col, 0.30)
		_add_led_strip(Vector3(board_t + 0.04, 0.055, side_len), Vector3(sx * perim_x, board_h - 0.08, side_mid_z), trim_col, 1.35)

	# 2. Darkened 5-Tier Stadium Bleachers (Left, Right, Far Back + Diagonal Corner Risers — batched by material!)
	var concrete_dark := Color(0.055, 0.070, 0.105)
	var wall_dark := Color(0.035, 0.045, 0.072)
	var tier_count := 5
	for tier: int in range(tier_count):
		var ty := 0.52 + float(tier) * 0.72
		var tz := far_sign * (perim_z + 0.95 + float(tier) * 1.15)
		var tx := perim_x + 0.95 + float(tier) * 1.15
		var sc := seat_a if tier % 2 == 0 else seat_b
		var far_w := far_straight_w + float(tier) * 1.45
		_add_static_box(Vector3(far_w, ty, 1.12), Vector3(0.0, ty * 0.5, tz), concrete_dark, 0.88)
		_add_static_box(Vector3(far_w - 0.18, 0.14, 0.50), Vector3(0.0, ty + 0.10, tz + in_z * 0.16), sc, 0.65)

		var side_stand_z_far := far_sign * (perim_z - ch + 0.55)
		var side_stand_z_near := -far_sign * (perim_z + 7.2)
		var side_stand_len := absf(side_stand_z_near - side_stand_z_far)
		var side_stand_mid := (side_stand_z_far + side_stand_z_near) * 0.5
		for sx: float in [-1.0, 1.0]:
			_add_static_box(Vector3(1.18, ty, side_stand_len), Vector3(sx * tx, ty * 0.5, side_stand_mid), concrete_dark, 0.88)
			_add_static_box(Vector3(0.50, 0.14, side_stand_len - 0.2), Vector3(sx * (tx - 0.16), ty + 0.10, side_stand_mid), sc, 0.65)
			# Dark diagonal corner riser blocks seamlessly bridging side & far stands (zero floor gaps!)
			var c_off := (0.95 + float(tier) * 1.15) * 0.707
			var cmx := sx * (perim_x - ch * 0.5 + c_off)
			var cmz := far_sign * (perim_z - ch * 0.5 + c_off)
			_add_static_box(Vector3(diag_len + 1.25 + float(tier) * 1.55, ty, 1.28), Vector3(cmx, ty * 0.5, cmz), concrete_dark, 0.88, sx * far_sign * PI * 0.25)

	# Subtle Vertical Illuminated Aisle Step Markers batched into 1 GPU-Instanced MultiMesh (1 draw call vs 30!)
	if not aisle_cols.is_empty():
		var aisle_zs: Array[float] = [far_sign * 5.8, far_sign * 0.4, -far_sign * 4.8]
		var step_mesh := BoxMesh.new()
		step_mesh.size = Vector3(0.55, 0.06, 0.14)
		var step_mat := StandardMaterial3D.new()
		step_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		step_mat.vertex_color_use_as_albedo = true
		var total_steps := 2 * aisle_zs.size() * tier_count
		var step_mm := MultiMesh.new()
		step_mm.transform_format = MultiMesh.TRANSFORM_3D
		step_mm.use_colors = true
		step_mm.mesh = step_mesh
		step_mm.instance_count = total_steps
		var s_idx := 0
		for sx: float in [-1.0, 1.0]:
			for ai: int in range(aisle_zs.size()):
				var az := aisle_zs[ai]
				var acol := aisle_cols[(ai + (0 if sx < 0.0 else 1)) % aisle_cols.size()] * 1.35
				acol.a = 1.0
				for tier: int in range(tier_count):
					var ty := 0.52 + float(tier) * 0.72
					var tx := perim_x + 0.95 + float(tier) * 1.15
					step_mm.set_instance_transform(s_idx, Transform3D(Basis.IDENTITY, Vector3(sx * (tx - 0.05), ty + 0.04, az)))
					step_mm.set_instance_color(s_idx, acol)
					s_idx += 1
		var step_mmi := MultiMeshInstance3D.new()
		step_mmi.name = "AisleStepMarkers"
		step_mmi.multimesh = step_mm
		step_mmi.material_override = step_mat
		step_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_geometry_root.add_child(step_mmi)

	# 3. Low Recessed Outer Stadium Backing Skirt (flushes at top of 5th bleacher tier so the luminous Anime Panorama shines above!)
	var far_wall_z := far_sign * (perim_z + 6.9)
	_add_static_box(Vector3(perim_x * 4.4, 3.65, 0.45), Vector3(0.0, 1.825, far_wall_z), wall_dark, 0.90)
	for sx: float in [-1.0, 1.0]:
		_add_static_box(Vector3(0.45, 3.65, perim_z * 4.2), Vector3(sx * (perim_x + 6.8), 1.825, 0.0), wall_dark, 0.90)

	# 4. Sleek Low-Profile Recessed Stadium Jumbo-Tron tucked cleanly at top of far stands!
	var j_z := far_wall_z + in_z * 0.36
	var j_y := 4.70
	_add_static_box(Vector3(6.6, 1.95, 0.34), Vector3(0.0, j_y, j_z), Color(0.04, 0.06, 0.11), 0.38)
	_add_led_strip(Vector3(6.8, 0.09, 0.38), Vector3(0.0, j_y + 1.00, j_z + in_z * 0.02), trim_col, 1.55)
	_add_led_strip(Vector3(6.8, 0.09, 0.38), Vector3(0.0, j_y - 1.00, j_z + in_z * 0.02), trim_col, 1.55)
	_add_emissive_box(Vector3(6.1, 1.60, 0.10), Vector3(0.0, j_y, j_z + in_z * 0.18), Color(0.04, 0.08, 0.16), 0.80)
	_attach_jumbotron_labels(Vector3(0.0, j_y, j_z + in_z * 0.28), 0.68, far_sign)
	if _jumbo_sub_lbl != null:
		_jumbo_sub_lbl.text = jumbo_title

	return {"perim_x": perim_x, "perim_z": perim_z, "far_wall_z": far_wall_z, "stage_z": j_z, "in_z": in_z}


func _build_indoor_gym(hw: float, hl: float, is_night: bool, far_sign: float = -1.0) -> void:
	if is_night:
		# Tokyo Neon Hall: sleek dark octagonal indoor hall + curved anime neon arena panorama (1 draw call!)
		var shell := _build_clean_octagonal_indoor_shell(
			hw, hl, far_sign,
			Color(0.06, 0.10, 0.22),
			Color(0.84, 0.94, 1.0),
			Color(0.98, 0.26, 0.64),
			[Color(0.18, 0.92, 1.0), Color(0.98, 0.26, 0.64), Color(0.56, 0.34, 1.0)],
			Color(0.09, 0.16, 0.32),
			Color(0.24, 0.09, 0.22),
			"TOKYO NEON HALL"
		)
		var perim_x: float = float(shell["perim_x"])
		for sx: float in [-1.0, 1.0]:
			for pz: float in [far_sign * 8.5, far_sign * 1.5, -far_sign * 5.5]:
				_add_led_strip(Vector3(0.14, 3.4, 0.34), Vector3(sx * (perim_x + 6.35), 2.1, pz), Color(0.18, 0.92, 1.0) if int(absf(pz)) % 2 == 1 else Color(0.98, 0.26, 0.64), 1.65)
		_add_anime_cyclorama_backdrop(
			str(ARENA_BACKDROPS["tokyo_night"]), far_sign,
			27.5, 148.0, 1.6, 20.0, far_sign * -4.2,
			Color(0.04, 0.06, 0.14), Color(0.03, 0.05, 0.12), 1.08, 0.045
		)
	else:
		# BWF Maple Arena: clean emerald-green tournament boards + luminous championship stadium anime panorama!
		_build_clean_octagonal_indoor_shell(
			hw, hl, far_sign,
			Color(0.08, 0.42, 0.28),
			Color(0.95, 0.98, 0.97),
			Color(0.22, 0.88, 0.68),
			[Color(0.24, 0.92, 0.68), Color(0.98, 0.42, 0.38), Color(0.26, 0.72, 1.0)],
			Color(0.12, 0.16, 0.23),
			Color(0.09, 0.13, 0.19),
			"BWF MAPLE ARENA"
		)
		_add_anime_cyclorama_backdrop(
			str(ARENA_BACKDROPS["indoor_maple"]), far_sign,
			27.5, 148.0, 1.6, 20.0, far_sign * -4.2,
			Color(0.07, 0.10, 0.14), Color(0.08, 0.12, 0.18), 1.06, 0.025
		)


func _build_beach_scenery(hw: float, hl: float, far_sign: float = -1.0) -> void:
	_led_base_color = Color(1.0, 0.78, 0.28)
	var in_z := -far_sign
	# Tropical turquoise ocean + shimmering sunlit horizon band on far side!
	_add_box(Vector3(160.0, 0.10, 75.0), Vector3(0.0, -0.18, far_sign * (hl + 44.0)), Color(0.06, 0.56, 0.80), 0.20)
	_add_box(Vector3(160.0, 0.12, 1.8), Vector3(0.0, -0.14, far_sign * (hl + 8.6)), Color(0.92, 0.97, 1.0), 0.40)
	_add_emissive_box(Vector3(44.0, 0.08, 18.0), Vector3(0.0, -0.12, far_sign * (hl + 36.0)), Color(1.0, 0.78, 0.42), 1.25)

	# Warm golden coastal sunbeams!
	_add_spotlight_beam(Vector3(-8.0, 11.5, far_sign * 10.0), Vector3(-1.5, 0.0, far_sign * 1.0), Color(1.0, 0.88, 0.62, 0.08))
	_add_spotlight_beam(Vector3(8.0, 11.5, far_sign * 10.0), Vector3(1.5, 0.0, far_sign * 1.0), Color(1.0, 0.88, 0.62, 0.08))

	# Beach festival perimeter string-light posts + Compact Coastal LED Scoreboard!
	var sb_z := far_sign * (hl + 4.8)
	_add_box(Vector3(5.8, 2.2, 0.32), Vector3(0.0, 2.4, sb_z), Color(0.06, 0.12, 0.22), 0.4)
	_add_led_strip(Vector3(6.0, 0.10, 0.36), Vector3(0.0, 3.52, sb_z), Color(1.0, 0.82, 0.30), 1.8)
	_attach_jumbotron_labels(Vector3(0.0, 2.4, sb_z + in_z * 0.22), 0.68, far_sign)
	var perim_x := hw + 3.4
	for sx: float in [-1.0, 1.0]:
		for pz: float in [-6.5, 0.0, 6.5]:
			_add_cylinder(0.07, 3.6, Vector3(sx * perim_x, 1.8, pz), Color(0.46, 0.28, 0.14))
			_add_led_strip(Vector3(0.24, 0.24, 0.24), Vector3(sx * perim_x, 3.65, pz), Color(1.0, 0.84, 0.36), 2.0)

	var palm_mat := StandardMaterial3D.new()
	palm_mat.albedo_texture = PALM_COLORMAP
	palm_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	palm_mat.roughness = 0.74
	for cfg in [
		[PALM_BEND_SCENE, Vector3(-(hw + 4.8), 0.0, far_sign * (hl + 3.4)), 0.5, 1.25],
		[PALM_BEND_SCENE, Vector3(hw + 4.8, 0.0, far_sign * (hl + 3.2)), -2.3, 1.25],
		[PALM_STRAIGHT_SCENE, Vector3(-(hw + 5.6), 0.0, -far_sign * 0.5), 1.0, 1.18],
		[PALM_STRAIGHT_SCENE, Vector3(hw + 5.6, 0.0, -far_sign * 0.8), -1.0, 1.18],
	]:
		var palm := (cfg[0] as PackedScene).instantiate() as Node3D
		palm.position = cfg[1] as Vector3
		palm.rotation.y = float(cfg[2])
		palm.scale = Vector3.ONE * float(cfg[3])
		_apply_mat(palm, palm_mat)
		_geometry_root.add_child(palm)

	# Luminous Anime Sunset Ocean & Palm Skybox Panorama (1 draw call, zero lag!)
	_add_anime_cyclorama_backdrop(
		str(ARENA_BACKDROPS["sunset_beach"]), far_sign,
		24.5, 138.0, -0.45, 16.2, far_sign * 0.5,
		Color(0.08, 0.54, 0.78), Color(0.92, 0.48, 0.38), 1.05, 0.035
	)


func _build_kyoto_sakura_scenery(hw: float, hl: float, far_sign: float = -1.0) -> void:
	# Kyoto Sakura Shrine: Luminous anime shrine & 3-story pagoda cyclorama framed by a grand wide Vermilion Torii arch,
	# traditional stone tōrō lanterns, warm cedar rails, layered blossom boughs & 32 GPU-instanced drifting sakura petals!
	_led_base_color = Color(1.0, 0.62, 0.80)
	var perim_x := hw + 4.4
	var perim_z := hl + 4.4
	var in_z := -far_sign
	var vermilion := Color(0.84, 0.20, 0.18)
	var timber := Color(0.32, 0.18, 0.13)
	var stone := Color(0.60, 0.58, 0.56)
	var slate := Color(0.18, 0.20, 0.24)
	var lantern_col := Color(1.0, 0.88, 0.60)

	# 1. Curved Luminous Kyoto Sakura Shrine Anime Panorama right behind courtyard (1 draw call, 64 tris!)
	_add_anime_cyclorama_backdrop(
		str(ARENA_BACKDROPS["kyoto_sakura"]), far_sign,
		23.5, 138.0, -0.35, 14.8, far_sign * -2.2,
		Color(0.55, 0.36, 0.29), Color(0.45, 0.68, 0.94), 1.06, 0.030
	)

	# 2. Low cedar shrine courtyard railing + soft sakura-rose LED rim
	_add_static_box(Vector3(perim_x * 2.2, 0.64, 0.22), Vector3(0.0, 0.32, far_sign * perim_z), timber, 0.68)
	_add_led_strip(Vector3(perim_x * 2.2, 0.07, 0.26), Vector3(0.0, 0.66, far_sign * perim_z), _led_base_color, 1.35)
	for sx: float in [-1.0, 1.0]:
		_add_static_box(Vector3(0.22, 0.64, perim_z * 2.2), Vector3(sx * perim_x, 0.32, 0.0), timber, 0.68)
		_add_led_strip(Vector3(0.26, 0.07, perim_z * 2.2), Vector3(sx * perim_x, 0.66, 0.0), _led_base_color, 1.35)

	# 3. Wide Grand Vermilion Torii Archway (framed wide at x=±5.8 so the painted Shrine Hall & Pagoda shine straight through!)
	var torii_z := far_sign * (perim_z + 1.8)
	for sx: float in [-1.0, 1.0]:
		_add_cylinder(0.28, 6.2, Vector3(sx * 5.8, 3.1, torii_z), vermilion)
		_add_static_box(Vector3(0.84, 0.48, 0.84), Vector3(sx * 5.8, 0.24, torii_z), slate, 0.72)
	_add_static_box(Vector3(14.2, 0.42, 0.50), Vector3(0.0, 6.1, torii_z), vermilion, 0.48)
	_add_static_box(Vector3(15.0, 0.22, 0.62), Vector3(0.0, 6.42, torii_z), slate, 0.58)
	_add_static_box(Vector3(12.2, 0.30, 0.34), Vector3(0.0, 5.05, torii_z), vermilion, 0.48)
	_add_emissive_box(Vector3(0.95, 0.92, 0.20), Vector3(0.0, 5.58, torii_z + in_z * 0.16), Color(1.0, 0.84, 0.34), 1.30)

	# 4. Traditional Japanese Stone Lanterns (Tōrō) flanking both sidelines!
	for sx: float in [-1.0, 1.0]:
		for pz: float in [far_sign * 8.2, far_sign * 2.0, -far_sign * 4.2]:
			var lx := sx * (perim_x + 1.15)
			_add_static_box(Vector3(0.62, 0.24, 0.62), Vector3(lx, 0.12, pz), stone, 0.85)
			_add_cylinder(0.15, 1.45, Vector3(lx, 0.92, pz), stone)
			_add_static_box(Vector3(0.56, 0.14, 0.56), Vector3(lx, 1.70, pz), stone, 0.82)
			_add_emissive_box(Vector3(0.38, 0.46, 0.38), Vector3(lx, 2.00, pz), lantern_col, 1.75)
			_add_static_box(Vector3(0.76, 0.16, 0.76), Vector3(lx, 2.30, pz), slate, 0.68)
			_add_static_box(Vector3(0.46, 0.14, 0.46), Vector3(lx, 2.44, pz), slate, 0.68)

	# Warm golden-pink spring light shafts
	_add_spotlight_beam(Vector3(-6.5, 11.0, far_sign * 7.5), Vector3(-1.4, 0.0, far_sign * 1.0), Color(1.0, 0.86, 0.82, 0.075))
	_add_spotlight_beam(Vector3(6.5, 11.0, far_sign * 7.5), Vector3(1.4, 0.0, far_sign * 1.0), Color(1.0, 0.86, 0.82, 0.075))

	# Compact Shrine Timber Scoreboard cleanly set low on the far rail so the temple & pagoda remain unobstructed!
	var sb_z := far_sign * (perim_z + 0.55)
	_add_box(Vector3(4.6, 1.45, 0.24), Vector3(0.0, 1.48, sb_z), Color(0.14, 0.08, 0.10), 0.50)
	_add_led_strip(Vector3(4.8, 0.07, 0.28), Vector3(0.0, 2.22, sb_z), _led_base_color, 1.45)
	_attach_jumbotron_labels(Vector3(0.0, 1.48, sb_z + in_z * 0.20), 0.52, far_sign)

	# 32 Drifting Pink Sakura Blossoms batched into 1 GPU-Instanced MultiMesh draw call!
	var pmesh := PlaneMesh.new()
	pmesh.size = Vector2(0.16, 0.10)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(1.0, 0.74, 0.88, 0.92)
	pmat.emission_enabled = true
	pmat.emission = Color(1.0, 0.68, 0.86)
	pmat.emission_energy_multiplier = 0.55
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sakura_mm = MultiMesh.new()
	_sakura_mm.transform_format = MultiMesh.TRANSFORM_3D
	_sakura_mm.mesh = pmesh
	_sakura_mm.instance_count = 32
	var rng := RandomNumberGenerator.new()
	rng.seed = 202607
	for p_i: int in range(32):
		var sx := rng.randf_range(-(hw + 4.5), hw + 4.5)
		var sy := rng.randf_range(0.5, 8.5)
		var sz := rng.randf_range(-(hl + 4.0), hl + 3.0)
		var spd := rng.randf_range(0.55, 1.15)
		_sakura_seeds.append(Vector4(sx, sy, sz, spd))
		_sakura_mm.set_instance_transform(p_i, Transform3D(Basis.IDENTITY, Vector3(sx, sy, sz)))
	var sakura_mmi := MultiMeshInstance3D.new()
	sakura_mmi.name = "KyotoSakuraPetals"
	sakura_mmi.multimesh = _sakura_mm
	sakura_mmi.material_override = pmat
	sakura_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_geometry_root.add_child(sakura_mmi)


func _build_cyber_dome_scenery(hw: float, hl: float, far_sign: float = -1.0) -> void:
	# Cyber Sky Dome: Clean dark octagonal sci-fi stadium with holo-cyan board rims & outer wall energy ribbons (ZERO overhead occlusion!)
	var shell := _build_clean_octagonal_indoor_shell(
		hw, hl, far_sign,
		Color(0.04, 0.12, 0.24),
		Color(0.76, 0.97, 1.0),
		Color(0.22, 0.92, 1.0),
		[Color(0.22, 0.92, 1.0), Color(1.0, 0.78, 0.24), Color(0.46, 0.52, 1.0)],
		Color(0.07, 0.18, 0.30),
		Color(0.05, 0.12, 0.22),
		"CYBER SKY DOME"
	)
	var perim_x: float = float(shell["perim_x"])
	var far_wall_z: float = float(shell["far_wall_z"])
	var in_z: float = float(shell["in_z"])
	# Clean outer cyber-light rails tucked behind the upper dark stands!
	_add_led_strip(Vector3(perim_x * 2.6, 0.10, 0.18), Vector3(0.0, 3.6, far_wall_z + in_z * 0.22), Color(0.22, 0.92, 1.0), 1.8)
	for sx: float in [-1.0, 1.0]:
		_add_led_strip(Vector3(0.18, 0.10, 22.0), Vector3(sx * (perim_x + 6.45), 3.6, 0.0), Color(0.22, 0.92, 1.0), 1.6)
	# Luminous Curved Glass-Dome Twilight Clouds & Holographic Rings Anime Panorama (1 draw call!)
	_add_anime_cyclorama_backdrop(
		str(ARENA_BACKDROPS["cyber_dome"]), far_sign,
		27.5, 148.0, 1.4, 19.8, far_sign * -4.2,
		Color(0.04, 0.09, 0.20), Color(0.10, 0.16, 0.36), 1.08, 0.045
	)


func _build_christmas_concert_scenery(hw: float, hl: float, far_sign: float = -1.0) -> void:
	# CLEAN WINTER CHRISTMAS CONCERT DOME:
	# Uses the unified wide octagonal dark-stand layout so the center court stays 100% readable,
	# while framing the far stands with twin snow-dusted Christmas trees, compact stage equalizer pillars & gentle snowfall!
	var gold := Color(1.0, 0.80, 0.28)
	var crimson := Color(0.95, 0.18, 0.28)
	var ice_cyan := Color(0.32, 0.90, 1.0)
	var snow_white := Color(0.94, 0.97, 1.0)
	var pine_dark := Color(0.07, 0.36, 0.24)
	var pine_mid := Color(0.10, 0.46, 0.30)

	var shell := _build_clean_octagonal_indoor_shell(
		hw, hl, far_sign,
		Color(0.07, 0.11, 0.24),
		Color(1.0, 0.92, 0.72),
		gold,
		[gold, crimson, ice_cyan],
		Color(0.28, 0.08, 0.13),
		Color(0.08, 0.16, 0.32),
		"WINTER CHRISTMAS CONCERT"
	)
	var perim_x: float = float(shell["perim_x"])
	var perim_z: float = float(shell["perim_z"])
	var stage_z: float = float(shell["stage_z"])
	var in_z: float = float(shell["in_z"])
	if _jumbo_sub_lbl != null:
		_jumbo_sub_lbl.modulate = gold
	# Luminous Winter Christmas Concert Hall Panorama behind the live 3D trees & equalizer (1 draw call!)
	_add_anime_cyclorama_backdrop(
		str(ARENA_BACKDROPS["christmas_concert"]), far_sign,
		27.5, 148.0, 1.6, 20.0, far_sign * -4.2,
		Color(0.05, 0.08, 0.18), Color(0.04, 0.08, 0.18), 1.08, 0.045
	)

	# Compact 10 Animated 3D Concert Equalizer Pillars cleanly flanking the recessed far Jumbo-Tron!
	var eq_xs: Array[float] = [-6.35, -5.85, -5.35, -4.85, -4.35, 4.35, 4.85, 5.35, 5.85, 6.35]
	for idx: int in range(eq_xs.size()):
		var ex := eq_xs[idx]
		var eq_col := crimson if idx % 3 == 0 else (gold if idx % 3 == 1 else ice_cyan)
		var pivot := Node3D.new()
		pivot.position = Vector3(ex, 4.10, stage_z + in_z * 0.16)
		_geometry_root.add_child(pivot)
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(0.28, 1.55, 0.18)
		var bar_mat := StandardMaterial3D.new()
		bar_mat.albedo_color = eq_col
		bar_mat.emission_enabled = true
		bar_mat.emission = eq_col
		bar_mat.emission_energy_multiplier = 1.65
		var bar_inst := MeshInstance3D.new()
		bar_inst.mesh = bar_mesh
		bar_inst.material_override = bar_mat
		bar_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar_inst.position = Vector3(0.0, 0.78, 0.0)
		pivot.add_child(bar_inst)
		_xmas_eq_bars.append(pivot)

	# Twin Snow-Dusted Christmas Trees placed cleanly atop the far octagonal corner risers!
	var ornament_xforms: Array[Transform3D] = []
	var ornament_cols: Array[Color] = []
	var orn_palette: Array[Color] = [crimson, gold, ice_cyan, snow_white]
	var tree_z := far_sign * (perim_z + 1.85)
	for side_idx: int in range(2):
		var sx := -1.0 if side_idx == 0 else 1.0
		var tx := sx * (perim_x + 0.85)
		var base_p := Vector3(tx, 0.65, tree_z)
		_add_cylinder(0.26, 1.15, base_p + Vector3(0.0, 0.58, 0.0), Color(0.32, 0.18, 0.10))
		var tiers := [
			[1.55, 1.75, 1.85, pine_dark],
			[1.24, 1.55, 3.05, pine_mid],
			[0.92, 1.35, 4.10, pine_dark],
			[0.62, 1.18, 5.05, pine_mid],
		]
		for ti: int in range(tiers.size()):
			var rad: float = float(tiers[ti][0])
			var th: float = float(tiers[ti][1])
			var ty: float = float(tiers[ti][2])
			var tcol: Color = tiers[ti][3]
			var cone := CylinderMesh.new()
			cone.top_radius = 0.05
			cone.bottom_radius = rad
			cone.height = th
			cone.radial_segments = 10
			var cmat := StandardMaterial3D.new()
			cmat.albedo_color = tcol
			cmat.roughness = 0.68
			var ci := MeshInstance3D.new()
			ci.mesh = cone
			ci.material_override = cmat
			ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ci.position = base_p + Vector3(0.0, ty, 0.0)
			_geometry_root.add_child(ci)
			var snow_cap := CylinderMesh.new()
			snow_cap.top_radius = 0.04
			snow_cap.bottom_radius = rad * 0.42
			snow_cap.height = th * 0.34
			snow_cap.radial_segments = 10
			var smat := StandardMaterial3D.new()
			smat.albedo_color = snow_white
			smat.roughness = 0.45
			var sci := MeshInstance3D.new()
			sci.mesh = snow_cap
			sci.material_override = smat
			sci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sci.position = base_p + Vector3(0.0, ty + th * 0.34, 0.0)
			_geometry_root.add_child(sci)
			var n_orn := 6 - ti
			for oi: int in range(n_orn):
				var ang := (float(oi) / float(n_orn)) * TAU + float(ti) * 0.75 + float(side_idx) * 0.5
				var orad := rad * 0.86
				var op := base_p + Vector3(cos(ang) * orad, ty - th * 0.30, sin(ang) * orad)
				ornament_xforms.append(Transform3D(Basis.IDENTITY, op))
				ornament_cols.append(orn_palette[(oi + ti + side_idx) % orn_palette.size()])

		var star_mesh := BoxMesh.new()
		star_mesh.size = Vector3(0.46, 0.46, 0.46)
		var star_mat := StandardMaterial3D.new()
		star_mat.albedo_color = Color(1.0, 0.92, 0.45)
		star_mat.emission_enabled = true
		star_mat.emission = gold
		star_mat.emission_energy_multiplier = 2.6
		var star := MeshInstance3D.new()
		star.mesh = star_mesh
		star.material_override = star_mat
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		star.position = base_p + Vector3(0.0, 5.95, 0.0)
		star.rotation = Vector3(PI * 0.25, 0.0, PI * 0.25)
		_geometry_root.add_child(star)
		_xmas_stars.append(star)

	# GPU-Instanced Ornaments & Far-Wall Fairy Garland (1 Draw Call!)
	for i: int in range(20):
		var u := float(i) / 19.0
		var gx := lerpf(-11.2, 11.2, u)
		var sag := sin(u * PI * 2.0) * 0.38
		ornament_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.62), Vector3(gx, 7.25 - absf(sag), stage_z + in_z * 0.20)))
		ornament_cols.append(gold if i % 2 == 0 else (crimson if i % 4 == 1 else ice_cyan))

	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.135
	orb_mesh.height = 0.27
	orb_mesh.radial_segments = 8
	orb_mesh.rings = 5
	var orb_mat := StandardMaterial3D.new()
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb_mat.vertex_color_use_as_albedo = true
	var orb_mm := MultiMesh.new()
	orb_mm.transform_format = MultiMesh.TRANSFORM_3D
	orb_mm.use_colors = true
	orb_mm.mesh = orb_mesh
	orb_mm.instance_count = ornament_xforms.size()
	for k: int in range(ornament_xforms.size()):
		orb_mm.set_instance_transform(k, ornament_xforms[k])
		orb_mm.set_instance_color(k, ornament_cols[k] * 1.35)
	var orb_mmi := MultiMeshInstance3D.new()
	orb_mmi.name = "ChristmasFairyLights"
	orb_mmi.multimesh = orb_mm
	orb_mmi.material_override = orb_mat
	orb_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_geometry_root.add_child(orb_mmi)

	# Gentle Perimeter Snowfall (40 subtle flakes mostly outside the central shuttle corridor so visibility stays 100% crisp!)
	var flake_mesh := SphereMesh.new()
	flake_mesh.radius = 0.045
	flake_mesh.height = 0.09
	flake_mesh.radial_segments = 6
	flake_mesh.rings = 4
	var flake_mat := StandardMaterial3D.new()
	flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake_mat.vertex_color_use_as_albedo = true
	var flake_count := 40
	_xmas_snow_mm = MultiMesh.new()
	_xmas_snow_mm.transform_format = MultiMesh.TRANSFORM_3D
	_xmas_snow_mm.use_colors = true
	_xmas_snow_mm.mesh = flake_mesh
	_xmas_snow_mm.instance_count = flake_count
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225
	for i: int in range(flake_count):
		var side_pick := -1.0 if i % 2 == 0 else 1.0
		var fx := side_pick * rng.randf_range(hw + 0.8, perim_x + 3.5)
		var fy := rng.randf_range(0.4, 9.8)
		var fz := rng.randf_range(-(perim_z + 1.5), perim_z - 0.5)
		var spd := rng.randf_range(0.65, 1.25)
		_xmas_snow_seeds.append(Vector4(fx, fy, fz, spd))
		_xmas_snow_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(fx, fy, fz)))
		_xmas_snow_mm.set_instance_color(i, Color(1.0, 0.94, 0.72) if i % 4 == 0 else snow_white)
	var snow_mmi := MultiMeshInstance3D.new()
	snow_mmi.name = "ChristmasSnowfall3D"
	snow_mmi.multimesh = _xmas_snow_mm
	snow_mmi.material_override = flake_mat
	snow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_geometry_root.add_child(snow_mmi)


func _attach_jumbotron_labels(center_pos: Vector3, scale_factor: float, far_sign: float = -1.0) -> void:
	var lbl_yaw := 0.0 if far_sign < 0.0 else PI
	var in_z := -far_sign
	_jumbo_score_lbl = Label3D.new()
	_jumbo_score_lbl.text = "00  —  00"
	_jumbo_score_lbl.font = UIPalette.FONT_EXTRABOLD
	_jumbo_score_lbl.font_size = int(172 * scale_factor)
	_jumbo_score_lbl.outline_size = int(20 * scale_factor)
	_jumbo_score_lbl.outline_modulate = Color(0.02, 0.05, 0.12, 0.95)
	_jumbo_score_lbl.modulate = Color(0.96, 0.99, 1.0)
	_jumbo_score_lbl.position = center_pos + Vector3(0.0, 0.18 * scale_factor, 0.0)
	_jumbo_score_lbl.rotation.y = lbl_yaw
	_geometry_root.add_child(_jumbo_score_lbl)

	_jumbo_sub_lbl = Label3D.new()
	_jumbo_sub_lbl.text = "BADMINTON PRO ARENA"
	_jumbo_sub_lbl.font = UIPalette.FONT_BOLD
	_jumbo_sub_lbl.font_size = int(58 * scale_factor)
	_jumbo_sub_lbl.outline_size = int(10 * scale_factor)
	_jumbo_sub_lbl.modulate = Color(0.28, 0.94, 1.0)
	_jumbo_sub_lbl.position = center_pos + Vector3(0.0, -0.78 * scale_factor, 0.0)
	_jumbo_sub_lbl.rotation.y = lbl_yaw
	_geometry_root.add_child(_jumbo_sub_lbl)

	_jumbo_banner_lbl = Label3D.new()
	_jumbo_banner_lbl.text = ""
	_jumbo_banner_lbl.font = UIPalette.FONT_EXTRABOLD
	_jumbo_banner_lbl.font_size = int(76 * scale_factor)
	_jumbo_banner_lbl.outline_size = int(14 * scale_factor)
	_jumbo_banner_lbl.modulate = Color(1.0, 0.84, 0.24)
	_jumbo_banner_lbl.position = center_pos + Vector3(0.0, 0.98 * scale_factor, in_z * 0.02)
	_jumbo_banner_lbl.rotation.y = lbl_yaw
	_jumbo_banner_lbl.visible = false
	_geometry_root.add_child(_jumbo_banner_lbl)


func _add_anime_cyclorama_backdrop(
	tex_path: String,
	far_sign: float,
	radius: float,
	arc_deg: float,
	y_bot: float,
	y_top: float,
	center_z: float,
	bot_fade_col: Color,
	top_fade_col: Color,
	brightness: float = 1.05,
	shimmer: float = 0.035
) -> void:
	# Ultra-lightweight 1-draw-call (64-tri, unshaded, shadowless) curved anime scenic mural!
	# Strictly placed on the FAR side (far_sign) so BOTH Team 0 and Team 1 cameras have 100% clear sightlines!
	var tex := _load_res_cached(tex_path) as Texture2D
	if tex == null:
		return

	var segs: int = 32
	var half_arc := deg_to_rad(arc_deg * 0.5)
	var anchor_z := far_sign * (absf(center_z) + radius * 0.75)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := lerpf(-half_arc, half_arc, t0)
		var a1 := lerpf(-half_arc, half_arc, t1)
		var x0 := -far_sign * sin(a0) * radius
		var z0 := center_z + far_sign * cos(a0) * radius - anchor_z
		var x1 := -far_sign * sin(a1) * radius
		var z1 := center_z + far_sign * cos(a1) * radius - anchor_z

		var p00 := Vector3(x0, y_top, z0)
		var p01 := Vector3(x0, y_bot, z0)
		var p10 := Vector3(x1, y_top, z1)
		var p11 := Vector3(x1, y_bot, z1)

		st.set_uv(Vector2(t0, 0.0)); st.add_vertex(p00)
		st.set_uv(Vector2(t1, 0.0)); st.add_vertex(p10)
		st.set_uv(Vector2(t1, 1.0)); st.add_vertex(p11)

		st.set_uv(Vector2(t0, 0.0)); st.add_vertex(p00)
		st.set_uv(Vector2(t1, 1.0)); st.add_vertex(p11)
		st.set_uv(Vector2(t0, 1.0)); st.add_vertex(p01)

	var mat := ShaderMaterial.new()
	mat.shader = CYCLORAMA_SHADER
	mat.set_shader_parameter("backdrop_tex", tex)
	mat.set_shader_parameter("bottom_fade_color", bot_fade_col)
	mat.set_shader_parameter("top_fade_color", top_fade_col)
	mat.set_shader_parameter("brightness", brightness)
	mat.set_shader_parameter("shimmer_strength", shimmer)

	var mi := MeshInstance3D.new()
	mi.name = "AnimeScenicCyclorama"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, 0.0, anchor_z)
	_geometry_root.add_child(mi)


func _add_spotlight_beam(from_pos: Vector3, to_pos: Vector3, col: Color) -> void:
	var vec := to_pos - from_pos
	var length := vec.length()
	if length < 0.5:
		return
	var cone := CylinderMesh.new()
	cone.top_radius = 0.45
	cone.bottom_radius = 2.85
	cone.height = length
	cone.radial_segments = 16
	cone.cap_top = false
	cone.cap_bottom = false

	var mat := ShaderMaterial.new()
	mat.shader = LIGHT_BEAM_SHADER
	mat.set_shader_parameter("beam_color", col)

	var inst := MeshInstance3D.new()
	inst.mesh = cone
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := (from_pos + to_pos) * 0.5
	var dir := vec.normalized()
	var y_axis := -dir # Cylinder +Y points toward from_pos (narrow top!)
	var ref := Vector3.RIGHT if absf(y_axis.x) < 0.9 else Vector3.FORWARD
	var x_axis := y_axis.cross(ref).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	inst.transform = Transform3D(Basis(x_axis, y_axis, z_axis), mid)
	_geometry_root.add_child(inst)


func _get_cached_mat(col: Color, rough: float, emissive_energy: float = 0.0) -> StandardMaterial3D:
	var key := "%d_%d_%d" % [col.to_rgba32(), int(round(rough * 100.0)), int(round(emissive_energy * 100.0))]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	if emissive_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = emissive_energy
	else:
		mat.roughness = rough
	_mat_cache[key] = mat
	return mat


func _add_led_strip(size: Vector3, pos: Vector3, col: Color, energy: float = 1.6) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	if _led_shared_mat == null:
		_led_shared_mat = StandardMaterial3D.new()
		_led_shared_mat.albedo_color = col
		_led_shared_mat.emission_enabled = true
		_led_shared_mat.emission = col
		_led_shared_mat.emission_energy_multiplier = energy
	var inst := MeshInstance3D.new()
	inst.mesh = m
	inst.material_override = _led_shared_mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = pos
	_geometry_root.add_child(inst)
	return inst


func _apply_mat(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for c in node.get_children():
		_apply_mat(c, mat)


func _begin_static_batch() -> void:
	_static_batches.clear()
	if _unit_box_mesh == null:
		_unit_box_mesh = BoxMesh.new()
		_unit_box_mesh.size = Vector3.ONE


func _add_static_box(size: Vector3, pos: Vector3, col: Color, rough: float = 0.8, rot_y: float = 0.0) -> void:
	var no_shadow := size.y <= 0.45 or absf(pos.x) > 5.0 or absf(pos.z) > 8.0
	var bkey := "%d_%d_%d" % [col.to_rgba32(), int(round(rough * 100.0)), 0 if no_shadow else 1]
	var entry: Dictionary
	if _static_batches.has(bkey):
		entry = _static_batches[bkey]
	else:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		entry = {
			"st": st,
			"mat": _get_cached_mat(col, rough, 0.0),
			"no_shadow": no_shadow,
		}
		_static_batches[bkey] = entry
	var basis := (Basis(Vector3.UP, rot_y) if absf(rot_y) > 0.0001 else Basis.IDENTITY) * Basis.from_scale(size)
	(entry["st"] as SurfaceTool).append_from(_unit_box_mesh, 0, Transform3D(basis, pos))


func _commit_static_batches() -> void:
	var batch_idx := 0
	for entry_v in _static_batches.values():
		var entry: Dictionary = entry_v
		var st := entry["st"] as SurfaceTool
		var mesh := st.commit()
		var inst := MeshInstance3D.new()
		inst.name = "StaticBatch_%d" % batch_idx
		inst.mesh = mesh
		inst.material_override = entry["mat"] as Material
		if bool(entry["no_shadow"]):
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_geometry_root.add_child(inst)
		batch_idx += 1
	_static_batches.clear()


func _add_box(size: Vector3, pos: Vector3, col: Color, rough: float = 0.8) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = m
	inst.material_override = _get_cached_mat(col, rough, 0.0)
	if size.y <= 0.45 or absf(pos.x) > 5.0 or absf(pos.z) > 8.0:
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = pos
	_geometry_root.add_child(inst)
	return inst


func _add_emissive_box(size: Vector3, pos: Vector3, col: Color, energy: float = 1.2) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = m
	inst.material_override = _get_cached_mat(col, 0.5, energy)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = pos
	_geometry_root.add_child(inst)
	return inst


func _add_cylinder(radius: float, height: float, pos: Vector3, col: Color) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = 14
	var inst := MeshInstance3D.new()
	inst.mesh = m
	inst.material_override = _get_cached_mat(col, 0.52, 0.0)
	inst.position = pos
	_geometry_root.add_child(inst)
	return inst


func _build_serve_box_overlay() -> void:
	_serve_box_root = Node3D.new()
	_serve_box_root.name = "ServeBoxHighlight"
	_serve_box_root.visible = false
	_geometry_root.add_child(_serve_box_root)

	var fill_mat := StandardMaterial3D.new()
	fill_mat.albedo_color = Color(1.0, 0.88, 0.22, 0.24)
	fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_serve_box_fill = MeshInstance3D.new()
	_serve_box_fill.mesh = PlaneMesh.new()
	_serve_box_fill.material_override = fill_mat
	_serve_box_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_serve_box_fill.position.y = 0.024
	_serve_box_root.add_child(_serve_box_fill)

	_serve_box_border_nodes.clear()
	var b_mat := StandardMaterial3D.new()
	b_mat.albedo_color = Color(1.0, 0.92, 0.26, 0.92)
	b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for _i: int in range(4):
		var bi := MeshInstance3D.new()
		bi.mesh = BoxMesh.new()
		bi.material_override = b_mat
		bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_serve_box_root.add_child(bi)
		_serve_box_border_nodes.append(bi)

	# Cyan/Mint legal standing service box outline on player's own side during SERVE!
	_stand_box_root = Node3D.new()
	_stand_box_root.name = "StandBoxHighlight"
	_stand_box_root.visible = false
	_geometry_root.add_child(_stand_box_root)

	var sfill_mat := StandardMaterial3D.new()
	sfill_mat.albedo_color = Color(0.16, 0.90, 0.88, 0.14)
	sfill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sfill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_stand_box_fill = MeshInstance3D.new()
	_stand_box_fill.mesh = PlaneMesh.new()
	_stand_box_fill.material_override = sfill_mat
	_stand_box_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stand_box_fill.position.y = 0.022
	_stand_box_root.add_child(_stand_box_fill)

	_stand_box_border_nodes.clear()
	var sb_mat := StandardMaterial3D.new()
	sb_mat.albedo_color = Color(0.22, 0.96, 0.94, 0.86)
	sb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for _j: int in range(4):
		var sbi := MeshInstance3D.new()
		sbi.mesh = BoxMesh.new()
		sbi.material_override = sb_mat
		sbi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stand_box_root.add_child(sbi)
		_stand_box_border_nodes.append(sbi)


func set_serve_box_highlight(active: bool, box: Dictionary = {}, stand_box: Dictionary = {}) -> void:
	if _serve_box_root != null:
		_serve_box_root.visible = active and not box.is_empty()
		if _serve_box_root.visible:
			_apply_box_overlay(_serve_box_fill, _serve_box_border_nodes, box, 0.023, 0.026, 0.09)
	if _stand_box_root != null:
		_stand_box_root.visible = active and not stand_box.is_empty()
		if _stand_box_root.visible:
			_apply_box_overlay(_stand_box_fill, _stand_box_border_nodes, stand_box, 0.022, 0.025, 0.075)


func _apply_box_overlay(fill_node: MeshInstance3D, borders: Array[MeshInstance3D], box: Dictionary, y_fill: float, y_edge: float, t: float) -> void:
	var x_min := float(box["x_min"])
	var x_max := float(box["x_max"])
	var z_min := float(box["z_min"])
	var z_max := float(box["z_max"])
	var bw := absf(x_max - x_min)
	var bl := absf(z_max - z_min)
	var cx := (x_min + x_max) * 0.5
	var cz := (z_min + z_max) * 0.5

	(fill_node.mesh as PlaneMesh).size = Vector2(bw, bl)
	fill_node.position = Vector3(cx, y_fill, cz)

	var edges := [
		[Vector3(bw, 0.012, t), Vector3(cx, y_edge, z_min)],
		[Vector3(bw, 0.012, t), Vector3(cx, y_edge, z_max)],
		[Vector3(t, 0.012, bl), Vector3(x_min, y_edge, cz)],
		[Vector3(t, 0.012, bl), Vector3(x_max, y_edge, cz)],
	]
	for i: int in range(4):
		var bm := borders[i].mesh as BoxMesh
		bm.size = edges[i][0]
		borders[i].position = edges[i][1]
