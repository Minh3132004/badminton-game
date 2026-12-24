class_name SwingVFX
extends Node3D

# High-contrast cel-shaded anime-sports 3D VFX (HDR Bloom-ready!):
# - Camera-facing 3D cupped diagonal crescent cleave (ink rim + flame/skill outer + white-hot core)
# - Razor-sharp sonic shockwave rings + comic starburst flash + bold directional speed needles
# - Crisp Jump Smash takeoff rings + athletic landing/lunge dust puffs
# - Colossal Hero Ultimate Skill Aura Pillar + Skill Impact Explosion + Phantom Mirage Rings

enum Kind { CONTACT, ARC, TAKEOFF, FLOOR_SLAM, COURT_SCORCH, DUST_PUFF, SKILL_AURA, SKILL_BLAST, MIRAGE_RING, SPIN_SWIRL }

var _kind: Kind = Kind.CONTACT
var _life: float = 0.24
var _max_life: float = 0.24
var _is_smash: bool = false
var _is_jump_smash: bool = false

var _arc_pivot: Node3D
var _arc_ink_mat: StandardMaterial3D
var _arc_outer_mat: StandardMaterial3D
var _arc_core_mat: StandardMaterial3D
var _arc_spin_z: float = 0.0
var _arc_flip_x: float = 1.0

var _flash_orb: MeshInstance3D
var _flash_mat: StandardMaterial3D
var _ring_a: MeshInstance3D
var _ring_a_mat: StandardMaterial3D
var _ring_b: MeshInstance3D
var _ring_b_mat: StandardMaterial3D
var _pillar: MeshInstance3D
var _pillar_mat: StandardMaterial3D
var _star_cross: Node3D
var _star_mat: StandardMaterial3D

var _particles: Array[MeshInstance3D] = []
var _particle_vels: Array[Vector3] = []
var _particle_mats: Array[StandardMaterial3D] = []
var _particle_mm: MultiMesh = null
var _particle_pos: PackedVector3Array = PackedVector3Array()
var _particle_mm_mat: StandardMaterial3D = null
var _particle_gravity: float = 9.8
var _last_usec: int = 0

static var _mesh_cache: Dictionary = {}
static var _shared_rng: RandomNumberGenerator = null


static func _rng() -> RandomNumberGenerator:
	if _shared_rng == null:
		_shared_rng = RandomNumberGenerator.new()
		_shared_rng.randomize()
	return _shared_rng


static func _get_crescent_mesh(
	r_in: float,
	r_out: float,
	ang_start: float,
	ang_end: float,
	z_cup: float,
	segs: int
) -> ArrayMesh:
	var key := "cr_%d_%d_%d_%d_%d_%d" % [
		int(round(r_in * 1000.0)),
		int(round(r_out * 1000.0)),
		int(round(ang_start * 1000.0)),
		int(round(ang_end * 1000.0)),
		int(round(z_cup * 1000.0)),
		segs,
	]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in range(segs + 1):
		var f := float(i) / float(segs)
		var ang := lerpf(ang_start, ang_end, f)
		var cx := cos(ang)
		var cy := sin(ang)
		var taper := pow(sin(f * PI), 1.05)
		var ro := lerpf(r_in, r_out, taper)
		var z_off := z_cup * sin(f * PI)
		st.add_vertex(Vector3(cx * r_in, cy * r_in, z_off * 0.65))
		st.add_vertex(Vector3(cx * ro, cy * ro, z_off))
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


static func _get_box(sz: Vector3) -> BoxMesh:
	var key := "b_%d_%d_%d" % [int(round(sz.x * 1000.0)), int(round(sz.y * 1000.0)), int(round(sz.z * 1000.0))]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as BoxMesh
	var m := BoxMesh.new()
	m.size = sz
	_mesh_cache[key] = m
	return m


static func _get_sphere(rad: float, segs: int = 12, rings: int = 8) -> SphereMesh:
	var key := "s_%d_%d_%d" % [int(round(rad * 1000.0)), segs, rings]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as SphereMesh
	var m := SphereMesh.new()
	m.radius = rad
	m.height = rad * 2.0
	m.radial_segments = segs
	m.rings = rings
	_mesh_cache[key] = m
	return m


static func _get_torus(r_in: float, r_out: float, rings: int = 28) -> TorusMesh:
	var key := "t_%d_%d_%d" % [int(round(r_in * 1000.0)), int(round(r_out * 1000.0)), rings]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as TorusMesh
	var m := TorusMesh.new()
	m.inner_radius = r_in
	m.outer_radius = r_out
	m.rings = rings
	_mesh_cache[key] = m
	return m


static func _get_cylinder(r_top: float, r_bot: float, h: float, segs: int = 24, caps: bool = false) -> CylinderMesh:
	var key := "c_%d_%d_%d_%d_%d" % [int(round(r_top * 1000.0)), int(round(r_bot * 1000.0)), int(round(h * 1000.0)), segs, 1 if caps else 0]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as CylinderMesh
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bot
	m.height = h
	m.radial_segments = segs
	m.cap_top = caps
	m.cap_bottom = caps
	_mesh_cache[key] = m
	return m


static func _make_mi(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func spawn_contact(
	parent: Node3D,
	world_pos: Vector3,
	shot_dir: Vector3,
	color: Color,
	is_smash: bool,
	is_jump_smash: bool = false
) -> void:
	var fx := SwingVFX.new()
	fx._kind = Kind.CONTACT
	fx._is_smash = is_smash
	fx._is_jump_smash = is_jump_smash
	parent.add_child(fx)
	fx.global_position = world_pos
	fx._build_contact(shot_dir, color)


static func spawn_racket_arc(
	parent: Node3D,
	world_pos: Vector3,
	yaw: float,
	color: Color,
	is_smash: bool,
	is_backhand: bool = false
) -> void:
	var fx := SwingVFX.new()
	fx._kind = Kind.ARC
	fx._is_smash = is_smash
	parent.add_child(fx)
	fx.global_position = world_pos
	fx.rotation.y = yaw
	fx._build_arc(color, is_backhand)


static func spawn_jump_takeoff(parent: Node3D, ground_pos: Vector3, color: Color) -> void:
	var fx := SwingVFX.new()
	fx._kind = Kind.TAKEOFF
	fx._is_smash = true
	parent.add_child(fx)
	fx.global_position = Vector3(ground_pos.x, 0.04, ground_pos.z)
	fx._build_takeoff(color)


static func spawn_floor_slam(parent: Node3D, ground_pos: Vector3, color: Color) -> void:
	var fx := SwingVFX.new()
	fx._kind = Kind.FLOOR_SLAM
	fx._is_smash = true
	parent.add_child(fx)
	fx.global_position = Vector3(ground_pos.x, 0.04, ground_pos.z)
	fx._build_floor_slam(color)


static func spawn_court_scorch(parent: Node3D, ground_pos: Vector3, color: Color) -> void:
	# Subtle, clean non-obstructive ground scorch ring + crisp 4-point impact mark (fades cleanly, never blocks court visibility!)
	var fx := SwingVFX.new()
	fx._kind = Kind.COURT_SCORCH
	parent.add_child(fx)
	fx.global_position = Vector3(ground_pos.x, 0.022, ground_pos.z)
	fx._build_court_scorch(color)


static func spawn_dust_puff(parent: Node3D, ground_pos: Vector3, move_dir: Vector3 = Vector3.ZERO, dust_color: Color = Color(0.94, 0.96, 1.0, 0.65)) -> void:
	var fx := SwingVFX.new()
	fx._kind = Kind.DUST_PUFF
	parent.add_child(fx)
	fx.global_position = Vector3(ground_pos.x, 0.06, ground_pos.z)
	fx._build_dust_puff(move_dir, dust_color)


static func spawn_skill_aura_burst(parent: Node3D, player_pos: Vector3, primary: Color, accent: Color) -> void:
	var fx := SwingVFX.new()
	fx._kind = Kind.SKILL_AURA
	fx._is_smash = true
	parent.add_child(fx)
	fx.global_position = Vector3(player_pos.x, 0.04, player_pos.z)
	fx._build_skill_aura(primary, accent)


static func spawn_skill_explosion(parent: Node3D, world_pos: Vector3, shot_dir: Vector3, primary: Color, accent: Color) -> void:
	var fx := SwingVFX.new()
	fx._kind = Kind.SKILL_BLAST
	fx._is_smash = true
	fx._is_jump_smash = true
	parent.add_child(fx)
	fx.global_position = world_pos
	fx._build_skill_blast(shot_dir, primary, accent)


static func spawn_mirage_ring(parent: Node3D, world_pos: Vector3, primary: Color, accent: Color) -> void:
	var fx := SwingVFX.new()
	fx._kind = Kind.MIRAGE_RING
	parent.add_child(fx)
	fx.global_position = world_pos
	fx._build_mirage_ring(primary, accent)


static func spawn_spin_swirl(parent: Node3D, world_pos: Vector3, shot_dir: Vector3 = Vector3.FORWARD) -> void:
	# Tiny, airy translucent white wind-swirl wisp when a curved/spin trick shot bends mid-air (never blocks shuttle!)
	var fx := SwingVFX.new()
	fx._kind = Kind.SPIN_SWIRL
	parent.add_child(fx)
	fx.global_position = world_pos
	fx._build_spin_swirl(shot_dir)


func _make_cel_mat(col: Color, cull_off: bool = false, priority: int = 0, hdr_boost: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r * hdr_boost, col.g * hdr_boost, col.b * hdr_boost, col.a)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.render_priority = priority
	if cull_off:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _orient_basis_to_dir(dir: Vector3) -> Basis:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var up := Vector3.UP if absf(d.y) < 0.94 else Vector3.RIGHT
	return Basis.looking_at(d, up)


func _setup_particle_mm(mesh: Mesh, count: int, priority: int = 3) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = priority
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_particle_mm = mm
	_particle_mm_mat = mat
	_particle_mats.append(mat)
	_particle_pos.resize(count)
	_particle_vels.resize(count)


func _build_contact(shot_dir: Vector3, color: Color) -> void:
	_max_life = 0.36 if _is_jump_smash else (0.28 if _is_smash else 0.20)
	_life = _max_life
	_particle_gravity = 6.0 if _is_smash else 10.5

	var dir := shot_dir.normalized() if shot_dir.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var align_basis := _orient_basis_to_dir(dir)

	var orb := _get_sphere(0.25 if _is_jump_smash else (0.18 if _is_smash else 0.11), 16, 10)
	var orb_col := Color(1.0, 0.92, 0.34, 0.96) if _is_smash else Color(1.0, 0.98, 0.92, 0.90)
	_flash_mat = _make_cel_mat(orb_col, false, 3, 1.75 if _is_smash else 1.15)
	_flash_orb = _make_mi(orb, _flash_mat)
	add_child(_flash_orb)

	var tor_a := _get_torus(0.28, 0.335 if _is_smash else 0.315, 28)
	var ring_a_col := Color(1.0, 0.26, 0.10, 0.96) if _is_jump_smash else color
	_ring_a_mat = _make_cel_mat(ring_a_col, false, 2, 1.65 if _is_smash else 1.15)
	_ring_a = _make_mi(tor_a, _ring_a_mat)
	_ring_a.basis = align_basis * Basis(Vector3.RIGHT, PI * 0.5)
	add_child(_ring_a)

	if _is_smash:
		var tor_b := _get_torus(0.22, 0.26, 24)
		_ring_b_mat = _make_cel_mat(Color(1.0, 0.84, 0.16, 0.96), false, 3, 1.85)
		_ring_b = _make_mi(tor_b, _ring_b_mat)
		_ring_b.basis = align_basis * Basis(Vector3.RIGHT, PI * 0.5)
		_ring_b.position = dir * 0.22
		add_child(_ring_b)

		_star_cross = Node3D.new()
		_star_cross.basis = align_basis
		add_child(_star_cross)
		_star_mat = _make_cel_mat(Color(1.0, 0.44, 0.12, 0.96), false, 3, 1.80)
		var ray_len := 1.45 if _is_jump_smash else 0.95
		var ray_w := 0.068 if _is_jump_smash else 0.05
		var bm := _get_box(Vector3(ray_len, ray_w, ray_w))
		for k: int in range(3):
			var bi := _make_mi(bm, _star_mat)
			bi.rotation.z = (float(k) / 3.0) * PI + 0.25
			_star_cross.add_child(bi)

	var count := 16 if _is_jump_smash else (10 if _is_smash else 6)
	var needle := _get_box(Vector3(0.055, 0.055, 0.52) if _is_jump_smash else (Vector3(0.045, 0.045, 0.34) if _is_smash else Vector3(0.04, 0.018, 0.13)))
	var rng := _rng()
	_setup_particle_mm(needle, count, 3)
	var pal: Array[Color] = []
	if _is_smash:
		pal = [
			Color(1.60, 0.35, 0.16, 1.0),
			Color(1.60, 1.38, 0.26, 1.0),
			Color(1.60, 0.83, 0.19, 1.0),
		]
	else:
		pal = [Color(1.08, 1.08, 1.10, 1.0)]
	for i: int in range(count):
		var ang := (float(i) / float(count)) * TAU + rng.randf_range(-0.22, 0.22)
		var radial := align_basis.x * cos(ang) + align_basis.y * sin(ang)
		var forward_bias := rng.randf_range(0.35, 1.15) if _is_smash else rng.randf_range(-0.1, 0.45)
		var v_dir := (radial * rng.randf_range(0.85, 1.2) + dir * forward_bias).normalized()
		var spd := rng.randf_range(5.4, 11.2) if _is_jump_smash else (rng.randf_range(4.0, 7.6) if _is_smash else rng.randf_range(2.2, 4.2))
		var p0 := v_dir * 0.14
		_particle_pos[i] = p0
		_particle_vels[i] = v_dir * spd
		_particle_mm.set_instance_transform(i, Transform3D(_orient_basis_to_dir(v_dir), p0))
		_particle_mm.set_instance_color(i, pal[i % pal.size()])


func _build_arc(color: Color, is_backhand: bool) -> void:
	_max_life = 0.26 if _is_smash else 0.17
	_life = _max_life
	var side := -1.0 if is_backhand else 1.0
	_arc_flip_x = side
	_arc_spin_z = (3.6 if _is_smash else 2.5) * side

	_arc_pivot = Node3D.new()
	_arc_pivot.scale = Vector3(side, 1.0, 1.0)
	add_child(_arc_pivot)

	var r_in := 0.88 if _is_smash else 0.56
	var r_out := 1.42 if _is_smash else 0.90
	var ang_start := (-0.12 if _is_smash else -0.35)
	var ang_end := (2.10 if _is_smash else 1.65)
	var z_cup := -0.36 if _is_smash else -0.26

	var ink_col := Color(0.16, 0.04, 0.06, 0.88) if _is_smash else Color(0.08, 0.14, 0.22, 0.50)
	_arc_ink_mat = _make_cel_mat(ink_col, true, 1, 1.0)
	var ink_inst := _make_mi(_get_crescent_mesh(r_in - 0.025, r_out + 0.045, ang_start, ang_end, z_cup - 0.04, 24), _arc_ink_mat)
	_arc_pivot.add_child(ink_inst)

	var main_col := Color(color.r, color.g, color.b, 0.96)
	_arc_outer_mat = _make_cel_mat(main_col, true, 2, 1.65 if _is_smash else 1.18)
	var outer_inst := _make_mi(_get_crescent_mesh(r_in, r_out, ang_start, ang_end, z_cup, 22), _arc_outer_mat)
	_arc_pivot.add_child(outer_inst)

	var core_col := Color(1.0, 0.96, 0.42, 0.98) if _is_smash else Color(1.0, 1.0, 1.0, 0.96)
	_arc_core_mat = _make_cel_mat(core_col, true, 3, 1.9 if _is_smash else 1.25)
	var core_inst := _make_mi(_get_crescent_mesh(lerpf(r_in, r_out, 0.36), lerpf(r_in, r_out, 0.82), ang_start + 0.12, ang_end - 0.10, z_cup + 0.04, 20), _arc_core_mat)
	_arc_pivot.add_child(core_inst)


func _build_takeoff(color: Color) -> void:
	_max_life = 0.38
	_life = _max_life
	_particle_gravity = -3.0

	_ring_a_mat = _make_cel_mat(Color(color.r, color.g, color.b, 0.94), false, 2, 1.55)
	_ring_a = _make_mi(_get_torus(0.34, 0.42, 28), _ring_a_mat)
	_ring_a.scale = Vector3(1.0, 0.18, 1.0)
	add_child(_ring_a)

	_ring_b_mat = _make_cel_mat(Color(1.0, 0.94, 0.38, 0.95), false, 3, 1.70)
	_ring_b = _make_mi(_get_torus(0.24, 0.30, 24), _ring_b_mat)
	_ring_b.scale = Vector3(1.0, 0.16, 1.0)
	_ring_b.position.y = 0.05
	add_child(_ring_b)

	var streak := _get_box(Vector3(0.05, 0.48, 0.05))
	_setup_particle_mm(streak, 8, 2)
	var ca := Color(1.45, 1.33, 0.44, 1.0)
	var cb := Color(color.r * 1.45, color.g * 1.45, color.b * 1.45, 1.0)
	for i: int in range(8):
		var ang := (float(i) / 8.0) * TAU
		var p0 := Vector3(cos(ang) * 0.50, 0.22, sin(ang) * 0.50)
		_particle_pos[i] = p0
		_particle_vels[i] = Vector3(cos(ang) * 0.9, randf_range(3.2, 5.2), sin(ang) * 0.9)
		_particle_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p0))
		_particle_mm.set_instance_color(i, ca if i % 2 == 0 else cb)


func _build_floor_slam(color: Color) -> void:
	_max_life = 0.54
	_life = _max_life
	_particle_gravity = 12.0

	_ring_a_mat = _make_cel_mat(Color(color.r, color.g, color.b, 0.98), false, 2, 1.85)
	_ring_a = _make_mi(_get_torus(0.24, 0.36, 28), _ring_a_mat)
	_ring_a.scale = Vector3(1.0, 0.18, 1.0)
	add_child(_ring_a)

	_ring_b_mat = _make_cel_mat(Color(1.0, 0.92, 0.24, 0.98), false, 3, 2.0)
	_ring_b = _make_mi(_get_torus(0.14, 0.23, 24), _ring_b_mat)
	_ring_b.scale = Vector3(1.0, 0.20, 1.0)
	_ring_b.position.y = 0.03
	add_child(_ring_b)

	var chip := _get_box(Vector3(0.085, 0.085, 0.36))
	_setup_particle_mm(chip, 16, 3)
	var ca := Color(1.75, 1.61, 0.45, 1.0)
	var cb := Color(color.r * 1.75, color.g * 1.75, color.b * 1.75, 1.0)
	var rng := _rng()
	for i: int in range(16):
		var ang := (float(i) / 16.0) * TAU + rng.randf_range(-0.2, 0.2)
		var v := Vector3(cos(ang) * rng.randf_range(2.8, 6.2), rng.randf_range(3.8, 7.6), sin(ang) * rng.randf_range(2.8, 6.2))
		_particle_pos[i] = Vector3.ZERO
		_particle_vels[i] = v
		_particle_mm.set_instance_transform(i, Transform3D(_orient_basis_to_dir(v), Vector3.ZERO))
		_particle_mm.set_instance_color(i, ca if i % 2 == 0 else cb)


func _build_court_scorch(color: Color) -> void:
	_max_life = 1.45
	_life = _max_life
	_particle_gravity = 0.0

	# Soft flat translucent energy impact ring + crisp subtle dark burn core + 4 thin radial fracture lines
	_ring_a_mat = _make_cel_mat(Color(color.r, color.g, color.b, 0.36), false, 1, 1.15)
	_ring_a = _make_mi(_get_torus(0.38, 0.44, 24), _ring_a_mat)
	_ring_a.scale = Vector3(0.4, 0.05, 0.4)
	add_child(_ring_a)

	_ring_b_mat = _make_cel_mat(Color(0.06, 0.08, 0.12, 0.28), false, 0, 1.0)
	_ring_b = _make_mi(_get_cylinder(0.30, 0.30, 0.008, 16, true), _ring_b_mat)
	add_child(_ring_b)

	_star_cross = Node3D.new()
	add_child(_star_cross)
	_star_mat = _make_cel_mat(Color(color.r, color.g, color.b, 0.30), false, 1, 1.10)
	var crack := _get_box(Vector3(0.95, 0.006, 0.032))
	for k: int in range(3):
		var bi := _make_mi(crack, _star_mat)
		bi.rotation.y = (float(k) / 3.0) * PI + 0.35
		_star_cross.add_child(bi)


func _build_dust_puff(move_dir: Vector3, dust_color: Color) -> void:
	_max_life = 0.34
	_life = _max_life
	_particle_gravity = -1.2

	var puff := _get_sphere(0.11, 10, 6)
	_setup_particle_mm(puff, 7, 1)
	var dc := Color(dust_color.r, dust_color.g, dust_color.b, 1.0)
	var rng := _rng()
	for i: int in range(7):
		var ang := (float(i) / 7.0) * TAU + rng.randf_range(-0.3, 0.3)
		var p0 := Vector3(cos(ang) * 0.20, 0.04, sin(ang) * 0.20)
		var base_v := Vector3(cos(ang) * rng.randf_range(1.1, 2.2), rng.randf_range(0.55, 1.35), sin(ang) * rng.randf_range(1.1, 2.2))
		_particle_pos[i] = p0
		_particle_vels[i] = base_v - move_dir * 0.35
		_particle_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p0))
		_particle_mm.set_instance_color(i, dc)


func _build_skill_aura(primary: Color, accent: Color) -> void:
	_max_life = 0.72
	_life = _max_life
	_particle_gravity = -5.5

	# Rising anime energy cylinder column!
	_pillar_mat = _make_cel_mat(Color(primary.r, primary.g, primary.b, 0.24), true, 1, 1.7)
	_pillar = _make_mi(_get_cylinder(1.05, 0.70, 4.0, 24, false), _pillar_mat)
	_pillar.position.y = 2.2
	add_child(_pillar)

	_ring_a_mat = _make_cel_mat(Color(primary.r, primary.g, primary.b, 0.96), false, 2, 2.2)
	_ring_a = _make_mi(_get_torus(0.62, 0.78, 28), _ring_a_mat)
	_ring_a.scale = Vector3(1.0, 0.16, 1.0)
	add_child(_ring_a)

	_ring_b_mat = _make_cel_mat(Color(accent.r, accent.g, accent.b, 0.98), false, 3, 2.4)
	_ring_b = _make_mi(_get_torus(0.42, 0.52, 24), _ring_b_mat)
	_ring_b.scale = Vector3(1.0, 0.18, 1.0)
	_ring_b.position.y = 0.12
	add_child(_ring_b)

	var streak := _get_box(Vector3(0.065, 0.95, 0.065))
	_setup_particle_mm(streak, 14, 3)
	var ca := Color(accent.r * 2.2, accent.g * 2.2, accent.b * 2.2, 1.0)
	var cb := Color(primary.r * 2.2, primary.g * 2.2, primary.b * 2.2, 1.0)
	for i: int in range(14):
		var ang := (float(i) / 14.0) * TAU
		var p0 := Vector3(cos(ang) * 0.85, randf_range(0.1, 0.9), sin(ang) * 0.85)
		_particle_pos[i] = p0
		_particle_vels[i] = Vector3(cos(ang) * 0.7, randf_range(5.5, 9.0), sin(ang) * 0.7)
		_particle_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p0))
		_particle_mm.set_instance_color(i, ca if i % 2 == 0 else cb)


func _build_skill_blast(shot_dir: Vector3, primary: Color, accent: Color) -> void:
	_max_life = 0.28
	_life = _max_life
	_particle_gravity = 4.5
	var dir := shot_dir.normalized() if shot_dir.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var align_basis := _orient_basis_to_dir(dir)

	_flash_mat = _make_cel_mat(Color(accent.r, accent.g, accent.b, 0.68), false, 3, 1.7)
	_flash_orb = _make_mi(_get_sphere(0.22, 14, 8), _flash_mat)
	add_child(_flash_orb)

	_ring_a_mat = _make_cel_mat(Color(primary.r, primary.g, primary.b, 0.86), false, 2, 1.85)
	_ring_a = _make_mi(_get_torus(0.26, 0.34, 28), _ring_a_mat)
	_ring_a.basis = align_basis * Basis(Vector3.RIGHT, PI * 0.5)
	add_child(_ring_a)

	_ring_b_mat = _make_cel_mat(Color(accent.r, accent.g, accent.b, 0.86), false, 3, 1.95)
	_ring_b = _make_mi(_get_torus(0.18, 0.24, 24), _ring_b_mat)
	_ring_b.basis = align_basis * Basis(Vector3.RIGHT, PI * 0.5)
	_ring_b.position = dir * 0.28
	add_child(_ring_b)

	_star_cross = Node3D.new()
	_star_cross.basis = align_basis
	add_child(_star_cross)
	_star_mat = _make_cel_mat(Color(accent.r, accent.g, accent.b, 0.84), false, 3, 1.85)
	var star_box := _get_box(Vector3(1.30, 0.065, 0.065))
	for k: int in range(4):
		var bi := _make_mi(star_box, _star_mat)
		bi.rotation.z = (float(k) / 4.0) * PI + 0.2
		_star_cross.add_child(bi)

	var needle := _get_box(Vector3(0.055, 0.055, 0.46))
	_setup_particle_mm(needle, 12, 3)
	var ca := Color(accent.r * 1.8, accent.g * 1.8, accent.b * 1.8, 1.0)
	var cb := Color(primary.r * 1.8, primary.g * 1.8, primary.b * 1.8, 1.0)
	var rng := _rng()
	for i: int in range(12):
		var ang := (float(i) / 12.0) * TAU + rng.randf_range(-0.18, 0.18)
		var radial := align_basis.x * cos(ang) + align_basis.y * sin(ang)
		var v_dir := (radial * rng.randf_range(0.8, 1.25) + dir * rng.randf_range(0.35, 1.25)).normalized()
		var p0 := v_dir * 0.18
		_particle_pos[i] = p0
		_particle_vels[i] = v_dir * rng.randf_range(6.5, 12.0)
		_particle_mm.set_instance_transform(i, Transform3D(_orient_basis_to_dir(v_dir), p0))
		_particle_mm.set_instance_color(i, ca if i % 2 == 0 else cb)


func _build_mirage_ring(primary: Color, accent: Color) -> void:
	_max_life = 0.45
	_life = _max_life
	_particle_gravity = 0.0

	_ring_a_mat = _make_cel_mat(Color(primary.r, primary.g, primary.b, 0.96), false, 2, 2.1)
	_ring_a = _make_mi(_get_torus(0.26, 0.34, 28), _ring_a_mat)
	add_child(_ring_a)

	_ring_b_mat = _make_cel_mat(Color(accent.r, accent.g, accent.b, 0.96), false, 3, 2.3)
	_ring_b = _make_mi(_get_torus(0.18, 0.24, 24), _ring_b_mat)
	_ring_b.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	add_child(_ring_b)


func _build_spin_swirl(shot_dir: Vector3) -> void:
	_max_life = 0.24
	_life = _max_life
	_particle_gravity = 0.0

	var dir := shot_dir.normalized() if shot_dir.length_squared() > 0.001 else Vector3.FORWARD
	var align_basis := _orient_basis_to_dir(dir)

	# Ultra-thin translucent white wind ring (~13cm radius, soft alpha, zero neon glare)
	_ring_a_mat = _make_cel_mat(Color(0.95, 0.98, 1.0, 0.38), false, 1, 0.85)
	_ring_a = _make_mi(_get_torus(0.112, 0.132, 20), _ring_a_mat)
	_ring_a.basis = align_basis * Basis(Vector3.RIGHT, PI * 0.5)
	_ring_a.scale = Vector3(0.65, 0.35, 0.65)
	add_child(_ring_a)

	# 3 delicate short white air-wisp ribbons swirling tangentially
	var wisp := _get_box(Vector3(0.014, 0.014, 0.13))
	var pm := _make_cel_mat(Color(0.94, 0.98, 1.0, 0.36), false, 1, 0.85)
	_particle_mats.append(pm)
	for i: int in range(3):
		var ang := (float(i) / 3.0) * TAU + 0.35
		var rad_dir := align_basis.x * cos(ang) + align_basis.y * sin(ang)
		var tan_dir := -align_basis.x * sin(ang) + align_basis.y * cos(ang)
		var inst := _make_mi(wisp, pm)
		inst.position = rad_dir * 0.11
		var v_dir := (tan_dir * 0.85 + rad_dir * 0.55 - dir * 0.35).normalized()
		inst.basis = _orient_basis_to_dir(v_dir)
		add_child(inst)
		_particles.append(inst)
		_particle_vels.append(v_dir * 0.85)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var real_dt := clampf((now - _last_usec) / 1000000.0, 0.001, 0.05) if _last_usec > 0 else 0.016
	_last_usec = now
	_life -= real_dt
	if _life <= 0.0:
		queue_free()
		return

	var prog := clampf(1.0 - (_life / _max_life), 0.0, 1.0)
	var ease_out := 1.0 - pow(1.0 - prog, 3.0)
	var alpha := clampf(1.0 - prog * prog, 0.0, 1.0)

	if _kind == Kind.COURT_SCORCH:
		var hold_fade := 1.0 if prog < 0.45 else clampf((1.0 - prog) / 0.55, 0.0, 1.0)
		var ring_sc := lerpf(0.45, 1.45, minf(1.0, prog * 5.0))
		if _ring_a != null:
			_ring_a.scale = Vector3(ring_sc, 0.05, ring_sc)
			_ring_a_mat.albedo_color.a = hold_fade * 0.34
		if _ring_b != null:
			_ring_b_mat.albedo_color.a = hold_fade * 0.26
		if _star_cross != null:
			var sc_c := lerpf(0.55, 1.05, minf(1.0, prog * 6.0))
			_star_cross.scale = Vector3(sc_c, 1.0, sc_c)
			_star_mat.albedo_color.a = hold_fade * 0.28
		return

	if _kind == Kind.SPIN_SWIRL:
		var fade := (1.0 - prog) * (1.0 - prog)
		if _ring_a != null:
			var sc_s := lerpf(0.65, 1.45, ease_out)
			_ring_a.scale = Vector3(sc_s, 0.32, sc_s)
			_ring_a.rotate_object_local(Vector3.UP, real_dt * 11.0)
			_ring_a_mat.albedo_color.a = fade * 0.36
		for i: int in range(_particles.size()):
			var p := _particles[i]
			p.position += _particle_vels[i] * real_dt
			var psc := lerpf(0.95, 0.35, prog)
			p.scale = Vector3(psc, psc, lerpf(1.0, 0.5, prog))
		for pm: StandardMaterial3D in _particle_mats:
			if pm != null:
				pm.albedo_color.a = fade * 0.34
		return

	if _flash_orb != null:
		var fp := clampf(prog / 0.32, 0.0, 1.0)
		var orb_sc := lerpf(1.45 if _kind == Kind.SKILL_BLAST else 1.30, 0.02, fp)
		_flash_orb.scale = Vector3(orb_sc, orb_sc, orb_sc)
		_flash_mat.albedo_color.a = (1.0 - fp) * 0.96
		_flash_orb.visible = fp < 1.0

	if _pillar != null:
		var p_sc := lerpf(0.65, 1.65, ease_out)
		_pillar.scale = Vector3(p_sc, lerpf(0.45, 1.35, ease_out), p_sc)
		_pillar.rotate_y(real_dt * 6.5)
		_pillar_mat.albedo_color.a = alpha * 0.38

	if _star_cross != null:
		var sp := clampf(prog / 0.44, 0.0, 1.0)
		var sc := lerpf(0.55, 2.0 if _kind == Kind.SKILL_BLAST else 1.65, 1.0 - pow(1.0 - sp, 2.0))
		_star_cross.scale = Vector3(sc, sc * (1.0 - sp * 0.72), sc)
		_star_mat.albedo_color.a = (1.0 - sp) * 0.96
		_star_cross.visible = sp < 1.0

	if _ring_a != null:
		var max_sc := 4.4 if _kind == Kind.FLOOR_SLAM else (4.2 if _kind == Kind.SKILL_BLAST else (3.6 if _kind == Kind.SKILL_AURA else (2.8 if _kind == Kind.TAKEOFF else (2.6 if _kind == Kind.MIRAGE_RING else (2.5 if _is_jump_smash else (2.1 if _is_smash else 1.7))))))
		var sc := lerpf(0.50, max_sc, ease_out)
		if _kind == Kind.TAKEOFF or _kind == Kind.FLOOR_SLAM or _kind == Kind.SKILL_AURA:
			_ring_a.scale = Vector3(sc, 0.16, sc)
		else:
			_ring_a.scale = Vector3(sc, sc, sc)
		_ring_a_mat.albedo_color.a = alpha * 0.94

	if _ring_b != null:
		var max_sc_b := 3.4 if _kind == Kind.SKILL_BLAST else (3.1 if _kind == Kind.FLOOR_SLAM else (2.8 if _kind == Kind.SKILL_AURA else (2.1 if _kind == Kind.TAKEOFF else (3.1 if _is_jump_smash else 2.4))))
		var sc_b := lerpf(0.32, max_sc_b, ease_out)
		if _kind == Kind.TAKEOFF or _kind == Kind.FLOOR_SLAM or _kind == Kind.SKILL_AURA:
			_ring_b.scale = Vector3(sc_b, 0.14, sc_b)
		else:
			_ring_b.scale = Vector3(sc_b, sc_b, sc_b)
		_ring_b_mat.albedo_color.a = alpha * 0.90

	if _arc_pivot != null:
		_arc_pivot.rotate_z(_arc_spin_z * real_dt)
		var arc_sc := lerpf(0.86, 1.24, ease_out)
		_arc_pivot.scale = Vector3(arc_sc * _arc_flip_x, arc_sc, arc_sc)
		if _arc_ink_mat != null:
			_arc_ink_mat.albedo_color.a = clampf(1.0 - prog * 1.65, 0.0, 1.0) * 0.88
		if _arc_outer_mat != null:
			_arc_outer_mat.albedo_color.a = alpha * 0.95
		if _arc_core_mat != null:
			_arc_core_mat.albedo_color.a = clampf(1.0 - prog * 1.35, 0.0, 1.0) * 0.98

	if _particle_mm != null:
		var n_mm := _particle_pos.size()
		var dust_sc := Vector3(lerpf(0.65, 1.95, ease_out), lerpf(0.65, 1.95, ease_out) * 0.85, lerpf(0.65, 1.95, ease_out))
		var shrink := lerpf(1.0, 0.22, prog)
		var hit_sc := Vector3(shrink, shrink, lerpf(1.15, 0.35, prog))
		var aura_sc := Vector3(1.0 - prog * 0.6, lerpf(0.75, 1.65, ease_out), 1.0 - prog * 0.6)
		for i: int in range(n_mm):
			var v := _particle_vels[i]
			v.y -= _particle_gravity * real_dt
			_particle_vels[i] = v
			var p := _particle_pos[i] + v * real_dt
			_particle_pos[i] = p
			if _kind == Kind.DUST_PUFF:
				_particle_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(dust_sc), p))
			elif _kind == Kind.CONTACT or _kind == Kind.FLOOR_SLAM or _kind == Kind.SKILL_BLAST:
				var b := _orient_basis_to_dir(v) if v.length_squared() > 0.04 else Basis.IDENTITY
				_particle_mm.set_instance_transform(i, Transform3D(b.scaled(hit_sc), p))
			elif _kind == Kind.TAKEOFF or _kind == Kind.SKILL_AURA:
				_particle_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(aura_sc), p))
			else:
				_particle_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
	else:
		for i: int in range(_particles.size()):
			var p := _particles[i]
			_particle_vels[i].y -= _particle_gravity * real_dt
			p.position += _particle_vels[i] * real_dt
			if _kind == Kind.DUST_PUFF:
				var sc := lerpf(0.65, 1.95, ease_out)
				p.scale = Vector3(sc, sc * 0.85, sc)
			elif _kind == Kind.CONTACT or _kind == Kind.FLOOR_SLAM or _kind == Kind.SKILL_BLAST:
				if _particle_vels[i].length_squared() > 0.04:
					p.basis = _orient_basis_to_dir(_particle_vels[i])
				var shrink := lerpf(1.0, 0.22, prog)
				p.scale = Vector3(shrink, shrink, lerpf(1.15, 0.35, prog))
			elif _kind == Kind.TAKEOFF or _kind == Kind.SKILL_AURA:
				p.scale = Vector3(1.0 - prog * 0.6, lerpf(0.75, 1.65, ease_out), 1.0 - prog * 0.6)
	var pm_alpha := (1.0 - prog) * 0.55 if _kind == Kind.DUST_PUFF else alpha
	for pm: StandardMaterial3D in _particle_mats:
		if pm != null:
			pm.albedo_color.a = pm_alpha
