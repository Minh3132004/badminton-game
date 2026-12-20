class_name SwingVFX
extends Node3D

# High-contrast cel-shaded anime-sports 3D VFX (HDR Bloom-ready!):
# - Camera-facing 3D cupped diagonal crescent cleave (ink rim + flame/skill outer + white-hot core)
# - Razor-sharp sonic shockwave rings + comic starburst flash + bold directional speed needles
# - Crisp Jump Smash takeoff rings + athletic landing/lunge dust puffs
# - Colossal Hero Ultimate Skill Aura Pillar + Skill Impact Explosion + Phantom Mirage Rings

enum Kind { CONTACT, ARC, TAKEOFF, FLOOR_SLAM, DUST_PUFF, SKILL_AURA, SKILL_BLAST, MIRAGE_RING }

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
var _particle_gravity: float = 9.8
var _last_usec: int = 0


func _ready() -> void:
	_disable_shadows_recursive.call_deferred(self)


static func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_disable_shadows_recursive(c)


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


static func spawn_dust_puff(parent: Node3D, ground_pos: Vector3, move_dir: Vector3 = Vector3.ZERO) -> void:
	var fx := SwingVFX.new()
	fx._kind = Kind.DUST_PUFF
	parent.add_child(fx)
	fx.global_position = Vector3(ground_pos.x, 0.06, ground_pos.z)
	fx._build_dust_puff(move_dir)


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


func _build_contact(shot_dir: Vector3, color: Color) -> void:
	_max_life = 0.36 if _is_jump_smash else (0.28 if _is_smash else 0.20)
	_life = _max_life
	_particle_gravity = 6.0 if _is_smash else 10.5

	var dir := shot_dir.normalized() if shot_dir.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var align_basis := _orient_basis_to_dir(dir)

	var orb := SphereMesh.new()
	orb.radius = 0.25 if _is_jump_smash else (0.18 if _is_smash else 0.11)
	orb.height = orb.radius * 2.0
	orb.radial_segments = 16
	orb.rings = 10
	var orb_col := Color(1.0, 0.92, 0.34, 0.96) if _is_smash else Color(1.0, 0.98, 0.92, 0.90)
	_flash_mat = _make_cel_mat(orb_col, false, 3, 1.75 if _is_smash else 1.15)
	_flash_orb = MeshInstance3D.new()
	_flash_orb.mesh = orb
	_flash_orb.material_override = _flash_mat
	add_child(_flash_orb)

	var tor_a := TorusMesh.new()
	tor_a.inner_radius = 0.28
	tor_a.outer_radius = 0.335 if _is_smash else 0.315
	tor_a.rings = 32
	var ring_a_col := Color(1.0, 0.26, 0.10, 0.96) if _is_jump_smash else color
	_ring_a_mat = _make_cel_mat(ring_a_col, false, 2, 1.65 if _is_smash else 1.15)
	_ring_a = MeshInstance3D.new()
	_ring_a.mesh = tor_a
	_ring_a.material_override = _ring_a_mat
	_ring_a.basis = align_basis * Basis(Vector3.RIGHT, PI * 0.5)
	add_child(_ring_a)

	if _is_smash:
		var tor_b := TorusMesh.new()
		tor_b.inner_radius = 0.22
		tor_b.outer_radius = 0.26
		tor_b.rings = 28
		_ring_b_mat = _make_cel_mat(Color(1.0, 0.84, 0.16, 0.96), false, 3, 1.85)
		_ring_b = MeshInstance3D.new()
		_ring_b.mesh = tor_b
		_ring_b.material_override = _ring_b_mat
		_ring_b.basis = align_basis * Basis(Vector3.RIGHT, PI * 0.5)
		_ring_b.position = dir * 0.22
		add_child(_ring_b)

		_star_cross = Node3D.new()
		_star_cross.basis = align_basis
		add_child(_star_cross)
		_star_mat = _make_cel_mat(Color(1.0, 0.44, 0.12, 0.96), false, 3, 1.80)
		var ray_len := 1.45 if _is_jump_smash else 0.95
		var ray_w := 0.068 if _is_jump_smash else 0.05
		for k: int in range(3):
			var bm := BoxMesh.new()
			bm.size = Vector3(ray_len, ray_w, ray_w)
			var bi := MeshInstance3D.new()
			bi.mesh = bm
			bi.material_override = _star_mat
			bi.rotation.z = (float(k) / 3.0) * PI + 0.25
			_star_cross.add_child(bi)

	var count := 16 if _is_jump_smash else (10 if _is_smash else 6)
	var needle := BoxMesh.new()
	needle.size = Vector3(0.055, 0.055, 0.52) if _is_jump_smash else (Vector3(0.045, 0.045, 0.34) if _is_smash else Vector3(0.04, 0.018, 0.13))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# Share 3 pooled materials across all spark needles (5x fewer GPU state switches & GC allocs!)
	var shared_mats: Array[StandardMaterial3D] = []
	if _is_smash:
		shared_mats = [
			_make_cel_mat(Color(1.0, 0.22, 0.10), false, 3, 1.6),
			_make_cel_mat(Color(1.0, 0.86, 0.16), false, 3, 1.6),
			_make_cel_mat(Color(1.0, 0.52, 0.12), false, 3, 1.6),
		]
	else:
		shared_mats = [_make_cel_mat(Color(0.98, 0.98, 1.0), false, 3, 1.1)]
	for sm: StandardMaterial3D in shared_mats:
		_particle_mats.append(sm)
	for i: int in range(count):
		var pm := shared_mats[i % shared_mats.size()]
		var inst := MeshInstance3D.new()
		inst.mesh = needle
		inst.material_override = pm
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)

		var ang := (float(i) / float(count)) * TAU + rng.randf_range(-0.22, 0.22)
		var radial := align_basis.x * cos(ang) + align_basis.y * sin(ang)
		var forward_bias := rng.randf_range(0.35, 1.15) if _is_smash else rng.randf_range(-0.1, 0.45)
		var v_dir := (radial * rng.randf_range(0.85, 1.2) + dir * forward_bias).normalized()
		var spd := rng.randf_range(5.4, 11.2) if _is_jump_smash else (rng.randf_range(4.0, 7.6) if _is_smash else rng.randf_range(2.2, 4.2))
		inst.basis = _orient_basis_to_dir(v_dir)
		inst.position = v_dir * 0.14
		_particles.append(inst)
		_particle_vels.append(v_dir * spd)


func _build_arc(color: Color, is_backhand: bool) -> void:
	_max_life = 0.26 if _is_smash else 0.17
	_life = _max_life
	var side := -1.0 if is_backhand else 1.0
	_arc_spin_z = (3.6 if _is_smash else 2.5) * side

	_arc_pivot = Node3D.new()
	add_child(_arc_pivot)

	var r_in := 0.88 if _is_smash else 0.56
	var r_out := 1.42 if _is_smash else 0.90
	var ang_start := (-0.12 if _is_smash else -0.35)
	var ang_end := (2.10 if _is_smash else 1.65)
	var z_cup := -0.36 if _is_smash else -0.26

	var ink_col := Color(0.16, 0.04, 0.06, 0.88) if _is_smash else Color(0.08, 0.14, 0.22, 0.50)
	_arc_ink_mat = _make_cel_mat(ink_col, true, 1, 1.0)
	var ink_inst := MeshInstance3D.new()
	ink_inst.mesh = _build_camera_crescent(r_in - 0.025, r_out + 0.045, ang_start, ang_end, z_cup - 0.04, side, 24)
	ink_inst.material_override = _arc_ink_mat
	_arc_pivot.add_child(ink_inst)

	var main_col := Color(color.r, color.g, color.b, 0.96)
	_arc_outer_mat = _make_cel_mat(main_col, true, 2, 1.65 if _is_smash else 1.18)
	var outer_inst := MeshInstance3D.new()
	outer_inst.mesh = _build_camera_crescent(r_in, r_out, ang_start, ang_end, z_cup, side, 22)
	outer_inst.material_override = _arc_outer_mat
	_arc_pivot.add_child(outer_inst)

	var core_col := Color(1.0, 0.96, 0.42, 0.98) if _is_smash else Color(1.0, 1.0, 1.0, 0.96)
	_arc_core_mat = _make_cel_mat(core_col, true, 3, 1.9 if _is_smash else 1.25)
	var core_inst := MeshInstance3D.new()
	core_inst.mesh = _build_camera_crescent(lerpf(r_in, r_out, 0.36), lerpf(r_in, r_out, 0.82), ang_start + 0.12, ang_end - 0.10, z_cup + 0.04, side, 20)
	core_inst.material_override = _arc_core_mat
	_arc_pivot.add_child(core_inst)


func _build_camera_crescent(
	r_in: float,
	r_out: float,
	ang_start: float,
	ang_end: float,
	z_cup: float,
	side: float,
	segs: int
) -> ImmediateMesh:
	var imm := ImmediateMesh.new()
	imm.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in range(segs + 1):
		var f := float(i) / float(segs)
		var ang := lerpf(ang_start, ang_end, f)
		var cx := cos(ang) * side
		var cy := sin(ang)
		var taper := pow(sin(f * PI), 1.05)
		var ro := lerpf(r_in, r_out, taper)
		var z_off := z_cup * sin(f * PI)
		imm.surface_add_vertex(Vector3(cx * r_in, cy * r_in, z_off * 0.65))
		imm.surface_add_vertex(Vector3(cx * ro, cy * ro, z_off))
	imm.surface_end()
	return imm


func _build_takeoff(color: Color) -> void:
	_max_life = 0.38
	_life = _max_life
	_particle_gravity = -3.0

	var tor_a := TorusMesh.new()
	tor_a.inner_radius = 0.34
	tor_a.outer_radius = 0.42
	tor_a.rings = 32
	_ring_a_mat = _make_cel_mat(Color(color.r, color.g, color.b, 0.94), false, 2, 1.55)
	_ring_a = MeshInstance3D.new()
	_ring_a.mesh = tor_a
	_ring_a.material_override = _ring_a_mat
	_ring_a.scale = Vector3(1.0, 0.18, 1.0)
	add_child(_ring_a)

	var tor_b := TorusMesh.new()
	tor_b.inner_radius = 0.24
	tor_b.outer_radius = 0.30
	tor_b.rings = 28
	_ring_b_mat = _make_cel_mat(Color(1.0, 0.94, 0.38, 0.95), false, 3, 1.70)
	_ring_b = MeshInstance3D.new()
	_ring_b.mesh = tor_b
	_ring_b.material_override = _ring_b_mat
	_ring_b.scale = Vector3(1.0, 0.16, 1.0)
	_ring_b.position.y = 0.05
	add_child(_ring_b)

	var streak := BoxMesh.new()
	streak.size = Vector3(0.05, 0.48, 0.05)
	for i: int in range(8):
		var ang := (float(i) / 8.0) * TAU
		var pm := _make_cel_mat(Color(1.0, 0.92, 0.30, 0.94) if i % 2 == 0 else color, false, 2, 1.45)
		var inst := MeshInstance3D.new()
		inst.mesh = streak
		inst.material_override = pm
		inst.position = Vector3(cos(ang) * 0.50, 0.22, sin(ang) * 0.50)
		add_child(inst)
		_particles.append(inst)
		_particle_vels.append(Vector3(cos(ang) * 0.9, randf_range(3.2, 5.2), sin(ang) * 0.9))
		_particle_mats.append(pm)


func _build_floor_slam(color: Color) -> void:
	_max_life = 0.54
	_life = _max_life
	_particle_gravity = 12.0

	var tor_a := TorusMesh.new()
	tor_a.inner_radius = 0.24
	tor_a.outer_radius = 0.36
	tor_a.rings = 32
	_ring_a_mat = _make_cel_mat(Color(color.r, color.g, color.b, 0.98), false, 2, 1.85)
	_ring_a = MeshInstance3D.new()
	_ring_a.mesh = tor_a
	_ring_a.material_override = _ring_a_mat
	_ring_a.scale = Vector3(1.0, 0.18, 1.0)
	add_child(_ring_a)

	var tor_b := TorusMesh.new()
	tor_b.inner_radius = 0.14
	tor_b.outer_radius = 0.23
	tor_b.rings = 24
	_ring_b_mat = _make_cel_mat(Color(1.0, 0.92, 0.24, 0.98), false, 3, 2.0)
	_ring_b = MeshInstance3D.new()
	_ring_b.mesh = tor_b
	_ring_b.material_override = _ring_b_mat
	_ring_b.scale = Vector3(1.0, 0.20, 1.0)
	_ring_b.position.y = 0.03
	add_child(_ring_b)

	var chip := BoxMesh.new()
	chip.size = Vector3(0.085, 0.085, 0.36)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i: int in range(16):
		var ang := (float(i) / 16.0) * TAU + rng.randf_range(-0.2, 0.2)
		var pm := _make_cel_mat(Color(1.0, 0.92, 0.26) if i % 2 == 0 else color, false, 3, 1.75)
		var inst := MeshInstance3D.new()
		inst.mesh = chip
		inst.material_override = pm
		add_child(inst)
		var v := Vector3(cos(ang) * rng.randf_range(2.8, 6.2), rng.randf_range(3.8, 7.6), sin(ang) * rng.randf_range(2.8, 6.2))
		inst.basis = _orient_basis_to_dir(v)
		_particles.append(inst)
		_particle_vels.append(v)
		_particle_mats.append(pm)


func _build_dust_puff(move_dir: Vector3) -> void:
	_max_life = 0.34
	_life = _max_life
	_particle_gravity = -1.2

	var puff := SphereMesh.new()
	puff.radius = 0.11
	puff.height = 0.22
	puff.radial_segments = 10
	puff.rings = 6
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i: int in range(7):
		var ang := (float(i) / 7.0) * TAU + rng.randf_range(-0.3, 0.3)
		var pm := _make_cel_mat(Color(0.94, 0.96, 1.0, 0.68), false, 1, 1.0)
		var inst := MeshInstance3D.new()
		inst.mesh = puff
		inst.material_override = pm
		inst.position = Vector3(cos(ang) * 0.20, 0.04, sin(ang) * 0.20)
		add_child(inst)
		var base_v := Vector3(cos(ang) * rng.randf_range(1.1, 2.2), rng.randf_range(0.55, 1.35), sin(ang) * rng.randf_range(1.1, 2.2))
		_particles.append(inst)
		_particle_vels.append(base_v - move_dir * 0.35)
		_particle_mats.append(pm)


func _build_skill_aura(primary: Color, accent: Color) -> void:
	_max_life = 0.72
	_life = _max_life
	_particle_gravity = -5.5

	# Rising anime energy cylinder column!
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.05
	cyl.bottom_radius = 0.70
	cyl.height = 4.0
	cyl.radial_segments = 24
	cyl.cap_top = false
	cyl.cap_bottom = false
	_pillar_mat = _make_cel_mat(Color(primary.r, primary.g, primary.b, 0.24), true, 1, 1.7)
	_pillar = MeshInstance3D.new()
	_pillar.mesh = cyl
	_pillar.material_override = _pillar_mat
	_pillar.position.y = 2.2
	add_child(_pillar)

	var tor_a := TorusMesh.new()
	tor_a.inner_radius = 0.62
	tor_a.outer_radius = 0.78
	tor_a.rings = 32
	_ring_a_mat = _make_cel_mat(Color(primary.r, primary.g, primary.b, 0.96), false, 2, 2.2)
	_ring_a = MeshInstance3D.new()
	_ring_a.mesh = tor_a
	_ring_a.material_override = _ring_a_mat
	_ring_a.scale = Vector3(1.0, 0.16, 1.0)
	add_child(_ring_a)

	var tor_b := TorusMesh.new()
	tor_b.inner_radius = 0.42
	tor_b.outer_radius = 0.52
	tor_b.rings = 28
	_ring_b_mat = _make_cel_mat(Color(accent.r, accent.g, accent.b, 0.98), false, 3, 2.4)
	_ring_b = MeshInstance3D.new()
	_ring_b.mesh = tor_b
	_ring_b.material_override = _ring_b_mat
	_ring_b.scale = Vector3(1.0, 0.18, 1.0)
	_ring_b.position.y = 0.12
	add_child(_ring_b)

	var streak := BoxMesh.new()
	streak.size = Vector3(0.065, 0.95, 0.065)
	for i: int in range(14):
		var ang := (float(i) / 14.0) * TAU
		var pm := _make_cel_mat(accent if i % 2 == 0 else primary, false, 3, 2.2)
		var inst := MeshInstance3D.new()
		inst.mesh = streak
		inst.material_override = pm
		inst.position = Vector3(cos(ang) * 0.85, randf_range(0.1, 0.9), sin(ang) * 0.85)
		add_child(inst)
		_particles.append(inst)
		_particle_vels.append(Vector3(cos(ang) * 0.7, randf_range(5.5, 9.0), sin(ang) * 0.7))
		_particle_mats.append(pm)


func _build_skill_blast(shot_dir: Vector3, primary: Color, accent: Color) -> void:
	_max_life = 0.28
	_life = _max_life
	_particle_gravity = 4.5
	var dir := shot_dir.normalized() if shot_dir.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	var align_basis := _orient_basis_to_dir(dir)

	var orb := SphereMesh.new()
	orb.radius = 0.22
	orb.height = 0.44
	_flash_mat = _make_cel_mat(Color(accent.r, accent.g, accent.b, 0.68), false, 3, 1.7)
	_flash_orb = MeshInstance3D.new()
	_flash_orb.mesh = orb
	_flash_orb.material_override = _flash_mat
	add_child(_flash_orb)

	var tor_a := TorusMesh.new()
	tor_a.inner_radius = 0.26
	tor_a.outer_radius = 0.34
	tor_a.rings = 32
	_ring_a_mat = _make_cel_mat(Color(primary.r, primary.g, primary.b, 0.86), false, 2, 1.85)
	_ring_a = MeshInstance3D.new()
	_ring_a.mesh = tor_a
	_ring_a.material_override = _ring_a_mat
	_ring_a.basis = align_basis * Basis(Vector3.RIGHT, PI * 0.5)
	add_child(_ring_a)

	var tor_b := TorusMesh.new()
	tor_b.inner_radius = 0.18
	tor_b.outer_radius = 0.24
	tor_b.rings = 28
	_ring_b_mat = _make_cel_mat(Color(accent.r, accent.g, accent.b, 0.86), false, 3, 1.95)
	_ring_b = MeshInstance3D.new()
	_ring_b.mesh = tor_b
	_ring_b.material_override = _ring_b_mat
	_ring_b.basis = align_basis * Basis(Vector3.RIGHT, PI * 0.5)
	_ring_b.position = dir * 0.28
	add_child(_ring_b)

	_star_cross = Node3D.new()
	_star_cross.basis = align_basis
	add_child(_star_cross)
	_star_mat = _make_cel_mat(Color(accent.r, accent.g, accent.b, 0.84), false, 3, 1.85)
	for k: int in range(4):
		var bm := BoxMesh.new()
		bm.size = Vector3(1.30, 0.065, 0.065)
		var bi := MeshInstance3D.new()
		bi.mesh = bm
		bi.material_override = _star_mat
		bi.rotation.z = (float(k) / 4.0) * PI + 0.2
		_star_cross.add_child(bi)

	var needle := BoxMesh.new()
	needle.size = Vector3(0.055, 0.055, 0.46)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i: int in range(12):
		var pm := _make_cel_mat(accent if i % 2 == 0 else primary, false, 3, 1.8)
		var inst := MeshInstance3D.new()
		inst.mesh = needle
		inst.material_override = pm
		add_child(inst)
		var ang := (float(i) / 12.0) * TAU + rng.randf_range(-0.18, 0.18)
		var radial := align_basis.x * cos(ang) + align_basis.y * sin(ang)
		var v_dir := (radial * rng.randf_range(0.8, 1.25) + dir * rng.randf_range(0.35, 1.25)).normalized()
		inst.basis = _orient_basis_to_dir(v_dir)
		inst.position = v_dir * 0.18
		_particles.append(inst)
		_particle_vels.append(v_dir * rng.randf_range(6.5, 12.0))
		_particle_mats.append(pm)


func _build_mirage_ring(primary: Color, accent: Color) -> void:
	_max_life = 0.45
	_life = _max_life
	_particle_gravity = 0.0

	var tor_a := TorusMesh.new()
	tor_a.inner_radius = 0.26
	tor_a.outer_radius = 0.34
	tor_a.rings = 32
	_ring_a_mat = _make_cel_mat(Color(primary.r, primary.g, primary.b, 0.96), false, 2, 2.1)
	_ring_a = MeshInstance3D.new()
	_ring_a.mesh = tor_a
	_ring_a.material_override = _ring_a_mat
	add_child(_ring_a)

	var tor_b := TorusMesh.new()
	tor_b.inner_radius = 0.18
	tor_b.outer_radius = 0.24
	tor_b.rings = 28
	_ring_b_mat = _make_cel_mat(Color(accent.r, accent.g, accent.b, 0.96), false, 3, 2.3)
	_ring_b = MeshInstance3D.new()
	_ring_b.mesh = tor_b
	_ring_b.material_override = _ring_b_mat
	_ring_b.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	add_child(_ring_b)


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
		_arc_pivot.scale = Vector3(arc_sc, arc_sc, arc_sc)
		if _arc_ink_mat != null:
			_arc_ink_mat.albedo_color.a = clampf(1.0 - prog * 1.65, 0.0, 1.0) * 0.88
		if _arc_outer_mat != null:
			_arc_outer_mat.albedo_color.a = alpha * 0.95
		if _arc_core_mat != null:
			_arc_core_mat.albedo_color.a = clampf(1.0 - prog * 1.35, 0.0, 1.0) * 0.98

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
