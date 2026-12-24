class_name SkillDomainVFX
extends Node3D

# Bespoke 3D World & Character Visual Effects for ALL 10 Distinct Hero Ultimate Archetypes!
# GL Compatibility / WebGL2 safe, zero external shader compile issues, auto-cleans on expire.

const SHUTTLE_MODEL: PackedScene = preload("res://assets/models/shuttle/shuttlecock.glb")

enum EffectKind {
	LAVA_CRATER,
	TORNADO_VORTEX,
	DECOY_SHUTTLE,
	SHADOW_CLONE,
	OVERDRIVE_AURA,
	GLACIER_DOMAIN,
	THUNDER_BLINK,
	SAKURA_DOMAIN,
	TOXIC_POOL,
	ENERGY_SIPHON,
	COSMIC_PORTAL,
	PHOENIX_WINGS,
}

var kind: EffectKind = EffectKind.LAVA_CRATER
var owner_team: int = 0
var radius: float = 1.65
var life: float = 4.0
var max_life: float = 4.0

var _elapsed: float = 0.0
var _spin_nodes: Array[Node3D] = []
var _float_mm: MultiMesh = null
var _float_pos: PackedVector3Array = PackedVector3Array()
var _float_rot: PackedVector3Array = PackedVector3Array()
var _float_base_y: PackedFloat32Array = PackedFloat32Array()
var _mats: Array[StandardMaterial3D] = []
var _start_pos: Vector3 = Vector3.ZERO
var _end_pos: Vector3 = Vector3.ZERO
var _decoy_vel: Vector3 = Vector3.ZERO
var _decoy_target: Vector3 = Vector3.ZERO
var _decoy_done: bool = false
var _last_usec: int = 0


static var _mesh_cache: Dictionary = {}


static func _make_mi(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _get_cyl(rt: float, rb: float, h: float) -> CylinderMesh:
	var k := "c_%d_%d_%d" % [int(round(rt * 100.0)), int(round(rb * 100.0)), int(round(h * 100.0))]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as CylinderMesh
	var m := CylinderMesh.new()
	m.top_radius = rt; m.bottom_radius = rb; m.height = h
	_mesh_cache[k] = m
	return m


static func _get_tor(rin: float, rout: float) -> TorusMesh:
	var k := "t_%d_%d" % [int(round(rin * 100.0)), int(round(rout * 100.0))]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as TorusMesh
	var m := TorusMesh.new()
	m.inner_radius = rin; m.outer_radius = rout
	_mesh_cache[k] = m
	return m


static func _get_sph(rad: float) -> SphereMesh:
	var k := "s_%d" % int(round(rad * 100.0))
	if _mesh_cache.has(k):
		return _mesh_cache[k] as SphereMesh
	var m := SphereMesh.new()
	m.radius = rad; m.height = rad * 2.0
	_mesh_cache[k] = m
	return m


static func _get_box(sz: Vector3) -> BoxMesh:
	var k := "b_%d_%d_%d" % [int(round(sz.x * 100.0)), int(round(sz.y * 100.0)), int(round(sz.z * 100.0))]
	if _mesh_cache.has(k):
		return _mesh_cache[k] as BoxMesh
	var m := BoxMesh.new()
	m.size = sz
	_mesh_cache[k] = m
	return m


static func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_disable_shadows_recursive(c)


static func _make_glow_mat(col: Color, alpha: float = 0.85, energy: float = 1.8, double_sided: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _set_pos(node: Node3D, p: Vector3) -> void:
	if node.is_inside_tree():
		node.global_position = p
	else:
		node.position = p


static func _attach_mm(parent: Node3D, mesh: Mesh, count: int, mat: Material) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mm


static func spawn_lava_crater(parent: Node3D, ground_pos: Vector3, team: int, duration: float = 5.5) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.LAVA_CRATER
	fx.owner_team = team
	fx.radius = 1.65
	fx.life = duration
	fx.max_life = duration
	parent.add_child(fx)
	_set_pos(fx, Vector3(ground_pos.x, 0.03, ground_pos.z))

	# Glowing molten core disc + outer jagged fire ring + 1-draw-call GPU-instanced rising embers!
	var dm := _make_glow_mat(Color(1.0, 0.30, 0.06), 0.72, 2.2)
	fx._mats.append(dm)
	fx.add_child(_make_mi(_get_cyl(1.55, 1.65, 0.04), dm))

	var rm := _make_glow_mat(Color(1.0, 0.84, 0.18), 0.90, 2.8)
	fx._mats.append(rm)
	var rmi := _make_mi(_get_tor(1.38, 1.72), rm)
	rmi.position.y = 0.05
	fx.add_child(rmi)
	fx._spin_nodes.append(rmi)

	var ember := _get_sph(0.09)
	var em := _make_glow_mat(Color(1.0, 0.72, 0.16), 0.92, 3.0)
	fx._mats.append(em)
	fx._float_mm = _attach_mm(fx, ember, 10, em)
	fx._float_pos.resize(10)
	fx._float_rot.resize(10)
	fx._float_base_y.resize(10)
	for i: int in range(10):
		var ang := float(i) * TAU / 10.0
		var r := randf_range(0.35, 1.45)
		var p := Vector3(cos(ang) * r, randf_range(0.15, 0.85), sin(ang) * r)
		fx._float_pos[i] = p
		fx._float_rot[i] = Vector3.ZERO
		fx._float_base_y[i] = p.y
		fx._float_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
	return fx


static func spawn_tornado_vortex(parent: Node3D, ground_pos: Vector3, team: int, duration: float = 6.0) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.TORNADO_VORTEX
	fx.owner_team = team
	fx.radius = 2.65
	fx.life = duration
	fx.max_life = duration
	parent.add_child(fx)
	_set_pos(fx, Vector3(ground_pos.x, 0.02, ground_pos.z))

	# Stacked widening 3D spinning wind funnel rings + glowing wind core!
	var cm := _make_glow_mat(Color(0.24, 0.88, 1.0), 0.24, 1.6)
	fx._mats.append(cm)
	var cmi := _make_mi(_get_cyl(1.15, 0.35, 3.1), cm)
	cmi.position.y = 1.55
	fx.add_child(cmi)

	var tm_a := _make_glow_mat(Color(0.75, 0.98, 1.0), 0.72, 2.2)
	var tm_b := _make_glow_mat(Color(0.14, 0.78, 1.0), 0.72, 2.2)
	fx._mats.append(tm_a)
	fx._mats.append(tm_b)
	for i: int in range(6):
		var frac := float(i) / 5.0
		var r_in := lerpf(0.32, 1.32, frac)
		var tmi := _make_mi(_get_tor(r_in, r_in + 0.14), tm_a if i % 2 == 0 else tm_b)
		tmi.position = Vector3(sin(frac * 4.0) * 0.14, 0.24 + frac * 2.75, cos(frac * 4.0) * 0.14)
		tmi.rotation = Vector3(0.18 * (1.0 if i % 2 == 0 else -1.0), frac * 2.4, 0.12)
		fx.add_child(tmi)
		fx._spin_nodes.append(tmi)
	return fx


static func spawn_decoy_shuttle(parent: Node3D, start_pos: Vector3, target_pos: Vector3, flight_time: float = 0.62) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.DECOY_SHUTTLE
	fx.life = flight_time + 0.08
	fx.max_life = fx.life
	fx._start_pos = start_pos
	fx._decoy_target = target_pos
	parent.add_child(fx)
	_set_pos(fx, start_pos)

	# Glowing translucent purple-teal holographic decoy shuttle!
	var model := SHUTTLE_MODEL.instantiate() as Node3D
	model.scale = Vector3.ONE * 1.05
	_disable_shadows_recursive(model)
	fx.add_child(model)
	var dm := _make_glow_mat(Color(0.74, 0.30, 1.0), 0.78, 2.4)
	fx._mats.append(dm)
	fx.add_child(_make_mi(_get_sph(0.20), dm))

	# Compute smooth ballistic arc from start -> target!
	var g := 16.5
	var dt := maxf(flight_time, 0.28)
	fx._decoy_vel = Vector3(
		(target_pos.x - start_pos.x) / dt,
		(target_pos.y - start_pos.y + 0.5 * g * dt * dt) / dt,
		(target_pos.z - start_pos.z) / dt
	)
	return fx


static func spawn_shadow_clone(parent: Node3D, world_pos: Vector3, col: Color, duration: float = 1.45) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.SHADOW_CLONE
	fx.life = duration
	fx.max_life = duration
	parent.add_child(fx)
	_set_pos(fx, world_pos)

	var gm := _make_glow_mat(col, 0.65, 2.2)
	fx._mats.append(gm)
	var body := CapsuleMesh.new()
	body.radius = 0.28; body.height = 1.05
	var bmi := _make_mi(body, gm)
	bmi.position.y = 0.68
	fx.add_child(bmi)
	var hmi := _make_mi(_get_sph(0.26), gm)
	hmi.position.y = 1.38
	fx.add_child(hmi)
	var rmi := _make_mi(_get_tor(0.42, 0.56), gm)
	rmi.position.y = 0.08
	fx.add_child(rmi)
	fx._spin_nodes.append(rmi)
	return fx


static func attach_overdrive_aura(player: Node3D, duration: float = 8.5) -> SkillDomainVFX:
	var existing := player.get_node_or_null("DragonOverdriveAura")
	if existing != null:
		existing.queue_free()
	var fx := SkillDomainVFX.new()
	fx.name = "DragonOverdriveAura"
	fx.kind = EffectKind.OVERDRIVE_AURA
	fx.life = duration
	fx.max_life = duration
	player.add_child(fx)

	# 3 orbiting Golden-Lightning Dragon Rings + Super-Saiyan Vertical Energy Flame!
	var tm_gold := _make_glow_mat(Color(1.0, 0.86, 0.18), 0.86, 3.0)
	var tm_bright := _make_glow_mat(Color(1.0, 0.98, 0.75), 0.86, 3.0)
	fx._mats.append(tm_gold)
	fx._mats.append(tm_bright)
	for i: int in range(3):
		var tmi := _make_mi(_get_tor(0.62 + float(i) * 0.14, 0.72 + float(i) * 0.14), tm_gold if i != 1 else tm_bright)
		tmi.position.y = 0.48 + float(i) * 0.42
		tmi.rotation = Vector3(0.45 * (1.0 if i % 2 == 0 else -1.0), float(i) * 1.1, 0.30)
		fx.add_child(tmi)
		fx._spin_nodes.append(tmi)

	var fm := _make_glow_mat(Color(1.0, 0.76, 0.14), 0.22, 2.2)
	fx._mats.append(fm)
	var fmi := _make_mi(_get_cyl(0.68, 0.48, 1.95), fm)
	fmi.position.y = 1.0
	fx.add_child(fmi)
	return fx


static func spawn_glacier_domain(parent: Node3D, target_team: int, owner_t: int, duration: float = 6.0) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.GLACIER_DOMAIN
	fx.owner_team = owner_t
	fx.life = duration
	fx.max_life = duration
	parent.add_child(fx)
	var cz := 3.60 if target_team == 0 else -3.60
	_set_pos(fx, Vector3(0.0, 0.025, cz))

	# Shimmering Frosted Ice Sheet covering the entire opponent half-court!
	var sm := _make_glow_mat(Color(0.45, 0.92, 1.0), 0.34, 1.5)
	fx._mats.append(sm)
	fx.add_child(_make_mi(_get_box(Vector3(6.6, 0.03, 7.0)), sm))

	# 8 Jagged 3D Crystalline Ice Spikes batched in 1 MultiMesh draw call!
	var spike := _get_cyl(0.02, 0.26, 1.35)
	var km := _make_glow_mat(Color(0.74, 0.96, 1.0), 0.85, 2.2)
	fx._mats.append(km)
	var spike_mm := _attach_mm(fx, spike, 8, km)
	var s_idx := 0
	for sx: float in [-3.25, 3.25]:
		for sz: float in [-2.8, -0.9, 1.0, 2.9]:
			var s_rot := Vector3(randf_range(-0.18, 0.18), randf_range(0.0, TAU), -signf(sx) * 0.22)
			spike_mm.set_instance_transform(s_idx, Transform3D(Basis.from_euler(s_rot), Vector3(sx, 0.62, sz)))
			s_idx += 1

	# Floating 3D Frost Crystals / Snowflakes batched in 1 MultiMesh draw call!
	var flake := _get_box(Vector3(0.14, 0.14, 0.14))
	var flm := _make_glow_mat(Color(0.95, 0.99, 1.0), 0.88, 2.4)
	fx._mats.append(flm)
	fx._float_mm = _attach_mm(fx, flake, 16, flm)
	fx._float_pos.resize(16)
	fx._float_rot.resize(16)
	fx._float_base_y.resize(16)
	for i: int in range(16):
		var p := Vector3(randf_range(-2.8, 2.8), randf_range(0.5, 3.2), randf_range(-2.9, 2.9))
		fx._float_pos[i] = p
		fx._float_rot[i] = Vector3(0.0, randf_range(0.0, TAU), 0.0)
		fx._float_base_y[i] = p.y
		fx._float_mm.set_instance_transform(i, Transform3D(Basis.from_euler(fx._float_rot[i]), p))
	return fx


static func spawn_thunder_blink(parent: Node3D, from_pos: Vector3, to_pos: Vector3) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.THUNDER_BLINK
	fx.life = 0.78
	fx.max_life = 0.78
	parent.add_child(fx)
	_set_pos(fx, Vector3.ZERO)

	var bm := _make_glow_mat(Color(0.28, 0.95, 1.0), 0.92, 3.4)
	var gm := _make_glow_mat(Color(1.0, 0.92, 0.22), 0.92, 3.6)
	fx._mats.append(bm)
	fx._mats.append(gm)

	# Twin vertical lightning strikes at Origin & Arrival!
	var pillar := _get_cyl(0.14, 0.34, 7.5)
	var ring := _get_tor(0.55, 0.78)
	for p: Vector3 in [from_pos, to_pos]:
		var pmi := _make_mi(pillar, bm)
		pmi.position = Vector3(p.x, 3.75, p.z)
		fx.add_child(pmi)
		var rmi := _make_mi(ring, gm)
		rmi.position = Vector3(p.x, 0.08, p.z)
		fx.add_child(rmi)
		fx._spin_nodes.append(rmi)

	# Blinding horizontal lightning beam connecting Origin -> Arrival!
	var delta := to_pos - from_pos
	var dist := delta.length()
	if dist > 0.25:
		var beam := BoxMesh.new()
		beam.size = Vector3(0.18, 0.18, dist)
		var bmi := _make_mi(beam, gm)
		var mid := (from_pos + to_pos) * 0.5 + Vector3(0.0, 0.85, 0.0)
		fx.add_child(bmi)
		bmi.look_at_from_position(mid, to_pos + Vector3(0.0, 0.85, 0.0), Vector3.UP)

	# Electric clone left behind at origin!
	spawn_shadow_clone(parent, from_pos, Color(0.24, 0.94, 1.0), 0.75)
	return fx


static func spawn_sakura_domain(parent: Node3D, target_team: int, owner_t: int, duration: float = 4.5) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.SAKURA_DOMAIN
	fx.owner_team = owner_t
	fx.life = duration
	fx.max_life = duration
	parent.add_child(fx)
	var cz := 3.60 if target_team == 0 else -3.60
	_set_pos(fx, Vector3(0.0, 0.04, cz))

	# Glowing pink-gold Chrono Ring on floor + 22 swirling 3D Sakura Petals!
	var rm := _make_glow_mat(Color(1.0, 0.45, 0.74), 0.75, 2.4)
	fx._mats.append(rm)
	var rmi := _make_mi(_get_tor(2.65, 2.95), rm)
	rmi.position.y = 0.06
	fx.add_child(rmi)
	fx._spin_nodes.append(rmi)

	var orbit := Node3D.new()
	fx.add_child(orbit)
	fx._spin_nodes.append(orbit)

	var petal := _get_box(Vector3(0.24, 0.03, 0.14))
	var pm := _make_glow_mat(Color(1.0, 0.64, 0.84), 0.90, 2.2)
	fx._mats.append(pm)
	fx._float_mm = _attach_mm(orbit, petal, 22, pm)
	fx._float_pos.resize(22)
	fx._float_rot.resize(22)
	fx._float_base_y.resize(22)
	for i: int in range(22):
		var ang := float(i) * TAU / 22.0
		var r := randf_range(0.9, 3.0)
		var p := Vector3(cos(ang) * r, randf_range(0.45, 2.85), sin(ang) * r)
		var rot := Vector3(randf_range(-0.6, 0.6), ang, randf_range(-0.6, 0.6))
		fx._float_pos[i] = p
		fx._float_rot[i] = rot
		fx._float_base_y[i] = p.y
		fx._float_mm.set_instance_transform(i, Transform3D(Basis.from_euler(rot), p))
	return fx


static func spawn_toxic_pool(parent: Node3D, ground_pos: Vector3, team: int, duration: float = 6.5) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.TOXIC_POOL
	fx.owner_team = team
	fx.radius = 1.75
	fx.life = duration
	fx.max_life = duration
	parent.add_child(fx)
	_set_pos(fx, Vector3(ground_pos.x, 0.03, ground_pos.z))

	var dm := _make_glow_mat(Color(0.10, 0.95, 0.44), 0.62, 2.0)
	fx._mats.append(dm)
	fx.add_child(_make_mi(_get_cyl(1.72, 1.78, 0.035), dm))

	var rm := _make_glow_mat(Color(0.84, 1.0, 0.24), 0.88, 2.6)
	fx._mats.append(rm)
	var rmi := _make_mi(_get_tor(1.54, 1.78), rm)
	rmi.position.y = 0.05
	fx.add_child(rmi)
	fx._spin_nodes.append(rmi)

	var bub := _get_sph(0.11)
	var bm := _make_glow_mat(Color(0.32, 1.0, 0.56), 0.82, 2.5)
	fx._mats.append(bm)
	fx._float_mm = _attach_mm(fx, bub, 8, bm)
	fx._float_pos.resize(8)
	fx._float_rot.resize(8)
	fx._float_base_y.resize(8)
	for i: int in range(8):
		var ang := float(i) * TAU / 8.0
		var r := randf_range(0.3, 1.4)
		var p := Vector3(cos(ang) * r, randf_range(0.1, 0.7), sin(ang) * r)
		fx._float_pos[i] = p
		fx._float_rot[i] = Vector3.ZERO
		fx._float_base_y[i] = p.y
		fx._float_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
	return fx


static func spawn_energy_siphon(parent: Node3D, from_pos: Vector3, to_pos: Vector3) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.ENERGY_SIPHON
	fx.life = 0.62
	fx.max_life = 0.62
	fx._start_pos = from_pos + Vector3(0.0, 1.1, 0.0)
	fx._end_pos = to_pos + Vector3(0.0, 1.1, 0.0)
	parent.add_child(fx)
	_set_pos(fx, fx._start_pos)

	var om := _make_glow_mat(Color(0.20, 1.0, 0.54), 0.94, 3.2)
	fx._mats.append(om)
	fx.add_child(_make_mi(_get_sph(0.28), om))

	var rm := _make_glow_mat(Color(0.86, 1.0, 0.30), 0.90, 3.0)
	fx._mats.append(rm)
	var rmi := _make_mi(_get_tor(0.38, 0.50), rm)
	fx.add_child(rmi)
	fx._spin_nodes.append(rmi)
	return fx


static func spawn_cosmic_portal(parent: Node3D, world_pos: Vector3, is_exit: bool, duration: float = 1.25) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.COSMIC_PORTAL
	fx.life = duration
	fx.max_life = duration
	parent.add_child(fx)
	_set_pos(fx, world_pos)

	# Deep Black-Hole Core + Double Counter-Rotating Violet & Gold Wormhole Rings!
	var hm := _make_glow_mat(Color(0.12, 0.04, 0.24), 0.95, 0.6)
	fx._mats.append(hm)
	var hmi := _make_mi(_get_sph(0.42), hm)
	hmi.scale = Vector3(1.1, 0.35 if is_exit else 1.1, 1.1)
	fx.add_child(hmi)

	var m1 := _make_glow_mat(Color(0.62, 0.32, 1.0), 0.92, 3.2)
	fx._mats.append(m1)
	var mi1 := _make_mi(_get_tor(0.58, 0.78), m1)
	if not is_exit:
		mi1.rotation.x = PI * 0.5
	fx.add_child(mi1)
	fx._spin_nodes.append(mi1)

	var m2 := _make_glow_mat(Color(1.0, 0.84, 0.30), 0.88, 3.0)
	fx._mats.append(m2)
	var mi2 := _make_mi(_get_tor(0.84, 0.96), m2)
	mi2.rotation = Vector3(0.35 if is_exit else PI * 0.5, 0.0, 0.35)
	fx.add_child(mi2)
	fx._spin_nodes.append(mi2)
	return fx


static func attach_phoenix_wings(player: Node3D, duration: float = 3.2) -> SkillDomainVFX:
	var existing := player.get_node_or_null("PhoenixWings3D")
	if existing != null:
		existing.queue_free()
	var fx := SkillDomainVFX.new()
	fx.name = "PhoenixWings3D"
	fx.kind = EffectKind.PHOENIX_WINGS
	fx.life = duration
	fx.max_life = duration
	player.add_child(fx)
	fx.position = Vector3(0.0, 0.95, 0.16)

	var wm_outer := _make_glow_mat(Color(1.0, 0.34, 0.12), 0.90, 2.8)
	var wm_inner := _make_glow_mat(Color(1.0, 0.88, 0.24), 0.94, 3.2)
	fx._mats.append(wm_outer)
	fx._mats.append(wm_inner)

	# Stylized Swept Multi-Feather 3D Golden Phoenix Wings!
	for side: float in [-1.0, 1.0]:
		var wing_root := Node3D.new()
		wing_root.position = Vector3(side * 0.18, 0.08, 0.04)
		fx.add_child(wing_root)
		fx._spin_nodes.append(wing_root)
		for f: int in range(5):
			var flen := 1.18 - float(f) * 0.14
			var fmi := _make_mi(_get_box(Vector3(flen, 0.13, 0.04)), wm_inner if f < 2 else wm_outer)
			fmi.position = Vector3(side * (flen * 0.52), 0.34 - float(f) * 0.16, 0.08 + float(f) * 0.03)
			fmi.rotation = Vector3(0.0, -side * 0.28, side * (0.48 - float(f) * 0.20))
			wing_root.add_child(fmi)
	return fx


func _process(_delta: float) -> void:
	var now_u := Time.get_ticks_usec()
	var dt := clampf((now_u - _last_usec) / 1000000.0, 0.001, 0.05) if _last_usec > 0 else 0.016
	_last_usec = now_u
	_elapsed += dt
	life -= dt
	if life <= 0.0:
		queue_free()
		return

	var fade := clampf(life / minf(max_life, 0.55), 0.0, 1.0)
	if kind == EffectKind.DECOY_SHUTTLE:
		_decoy_vel.y -= 16.5 * dt
		global_position += _decoy_vel * dt
		rotation.y += dt * 11.0
		rotation.x = clampf(-_decoy_vel.y * 0.08, -1.1, 1.1)
		if global_position.y <= 0.12 and not _decoy_done:
			_decoy_done = true
			if get_parent() is Node3D:
				SwingVFX.spawn_mirage_ring(get_parent() as Node3D, Vector3(global_position.x, 0.18, global_position.z), Color(0.68, 0.24, 1.0), Color(0.18, 0.98, 0.78))
			queue_free()
			return
	elif kind == EffectKind.ENERGY_SIPHON:
		var t := clampf(_elapsed / maxf(max_life, 0.01), 0.0, 1.0)
		var arc := sin(t * PI) * 2.2
		global_position = _start_pos.lerp(_end_pos, t) + Vector3(0.0, arc, 0.0)
	elif kind == EffectKind.PHOENIX_WINGS:
		var flap := sin(_elapsed * 11.0) * 0.24
		if _spin_nodes.size() >= 2:
			_spin_nodes[0].rotation.y = 0.25 + flap
			_spin_nodes[1].rotation.y = -0.25 - flap
	else:
		for i: int in range(_spin_nodes.size()):
			var sn := _spin_nodes[i]
			if sn != null and is_instance_valid(sn):
				var dir := 1.0 if i % 2 == 0 else -1.0
				var spd := 7.5 if kind == EffectKind.TORNADO_VORTEX else (4.8 if kind == EffectKind.COSMIC_PORTAL else 3.2)
				sn.rotation.y += dt * spd * dir
		if _float_mm != null:
			var n_fl := _float_pos.size()
			for i: int in range(n_fl):
				var p := _float_pos[i]
				var rot := _float_rot[i]
				if kind == EffectKind.GLACIER_DOMAIN:
					p.y -= dt * 0.85
					if p.y < 0.12:
						p.y = 3.1
					rot.y += dt * 3.0
					_float_pos[i] = p
					_float_rot[i] = rot
					_float_mm.set_instance_transform(i, Transform3D(Basis.from_euler(rot), p))
				else:
					p.y = _float_base_y[i] + sin(_elapsed * 4.5 + float(i) * 1.1) * 0.22
					_float_pos[i] = p
					var b := Basis.from_euler(rot) if rot != Vector3.ZERO else Basis.IDENTITY
					_float_mm.set_instance_transform(i, Transform3D(b, p))

	if kind == EffectKind.COSMIC_PORTAL:
		var pop := clampf(_elapsed / 0.14, 0.1, 1.0) * clampf(life / 0.22, 0.0, 1.0)
		scale = Vector3.ONE * pop

	for m: StandardMaterial3D in _mats:
		if m != null:
			var base_a := 0.24 if (kind == EffectKind.OVERDRIVE_AURA and m == _mats[_mats.size() - 1]) else (0.34 if (kind == EffectKind.GLACIER_DOMAIN and m == _mats[0]) else 0.85)
			m.albedo_color.a = base_a * fade
