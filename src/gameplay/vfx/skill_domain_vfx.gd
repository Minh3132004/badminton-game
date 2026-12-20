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
var _float_nodes: Array[Node3D] = []
var _float_base_y: Array[float] = []
var _mats: Array[StandardMaterial3D] = []
var _start_pos: Vector3 = Vector3.ZERO
var _end_pos: Vector3 = Vector3.ZERO
var _decoy_vel: Vector3 = Vector3.ZERO
var _decoy_target: Vector3 = Vector3.ZERO
var _decoy_done: bool = false
var _last_usec: int = 0


func _ready() -> void:
	_disable_shadows_recursive.call_deferred(self)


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


static func spawn_lava_crater(parent: Node3D, ground_pos: Vector3, team: int, duration: float = 5.5) -> SkillDomainVFX:
	var fx := SkillDomainVFX.new()
	fx.kind = EffectKind.LAVA_CRATER
	fx.owner_team = team
	fx.radius = 1.65
	fx.life = duration
	fx.max_life = duration
	parent.add_child(fx)
	_set_pos(fx, Vector3(ground_pos.x, 0.03, ground_pos.z))

	# Glowing molten core disc + outer jagged fire ring + rising embers
	var disc := CylinderMesh.new()
	disc.top_radius = 1.55; disc.bottom_radius = 1.65; disc.height = 0.04
	var dm := _make_glow_mat(Color(1.0, 0.30, 0.06), 0.72, 2.2)
	fx._mats.append(dm)
	var dmi := MeshInstance3D.new()
	dmi.mesh = disc; dmi.material_override = dm
	fx.add_child(dmi)

	var ring := TorusMesh.new()
	ring.inner_radius = 1.38; ring.outer_radius = 1.72
	var rm := _make_glow_mat(Color(1.0, 0.84, 0.18), 0.90, 2.8)
	fx._mats.append(rm)
	var rmi := MeshInstance3D.new()
	rmi.mesh = ring; rmi.material_override = rm; rmi.position.y = 0.05
	fx.add_child(rmi)
	fx._spin_nodes.append(rmi)

	var ember := SphereMesh.new()
	ember.radius = 0.09; ember.height = 0.18
	var em := _make_glow_mat(Color(1.0, 0.72, 0.16), 0.92, 3.0)
	fx._mats.append(em)
	for i: int in range(10):
		var ang := float(i) * TAU / 10.0
		var r := randf_range(0.35, 1.45)
		var mi := MeshInstance3D.new()
		mi.mesh = ember; mi.material_override = em
		mi.position = Vector3(cos(ang) * r, randf_range(0.15, 0.85), sin(ang) * r)
		fx.add_child(mi)
		fx._float_nodes.append(mi)
		fx._float_base_y.append(mi.position.y)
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
	var core := CylinderMesh.new()
	core.top_radius = 1.15; core.bottom_radius = 0.35; core.height = 3.1
	var cm := _make_glow_mat(Color(0.24, 0.88, 1.0), 0.24, 1.6)
	fx._mats.append(cm)
	var cmi := MeshInstance3D.new()
	cmi.mesh = core; cmi.material_override = cm; cmi.position.y = 1.55
	fx.add_child(cmi)

	for i: int in range(6):
		var frac := float(i) / 5.0
		var r_in := lerpf(0.32, 1.32, frac)
		var tor := TorusMesh.new()
		tor.inner_radius = r_in; tor.outer_radius = r_in + 0.14
		var col := Color(0.75, 0.98, 1.0) if i % 2 == 0 else Color(0.14, 0.78, 1.0)
		var tm := _make_glow_mat(col, 0.72, 2.2)
		fx._mats.append(tm)
		var tmi := MeshInstance3D.new()
		tmi.mesh = tor; tmi.material_override = tm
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
	fx.add_child(model)
	var dm := _make_glow_mat(Color(0.74, 0.30, 1.0), 0.78, 2.4)
	fx._mats.append(dm)
	var orb := SphereMesh.new()
	orb.radius = 0.20; orb.height = 0.40
	var omi := MeshInstance3D.new()
	omi.mesh = orb; omi.material_override = dm
	fx.add_child(omi)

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
	var bmi := MeshInstance3D.new()
	bmi.mesh = body; bmi.material_override = gm; bmi.position.y = 0.68
	fx.add_child(bmi)
	var head := SphereMesh.new()
	head.radius = 0.26; head.height = 0.50
	var hmi := MeshInstance3D.new()
	hmi.mesh = head; hmi.material_override = gm; hmi.position.y = 1.38
	fx.add_child(hmi)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42; ring.outer_radius = 0.56
	var rmi := MeshInstance3D.new()
	rmi.mesh = ring; rmi.material_override = gm; rmi.position.y = 0.08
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
	for i: int in range(3):
		var tor := TorusMesh.new()
		tor.inner_radius = 0.62 + float(i) * 0.14
		tor.outer_radius = 0.72 + float(i) * 0.14
		var col := Color(1.0, 0.86, 0.18) if i != 1 else Color(1.0, 0.98, 0.75)
		var tm := _make_glow_mat(col, 0.86, 3.0)
		fx._mats.append(tm)
		var tmi := MeshInstance3D.new()
		tmi.mesh = tor; tmi.material_override = tm
		tmi.position.y = 0.48 + float(i) * 0.42
		tmi.rotation = Vector3(0.45 * (1.0 if i % 2 == 0 else -1.0), float(i) * 1.1, 0.30)
		fx.add_child(tmi)
		fx._spin_nodes.append(tmi)

	var flame := CylinderMesh.new()
	flame.top_radius = 0.68; flame.bottom_radius = 0.48; flame.height = 1.95
	var fm := _make_glow_mat(Color(1.0, 0.76, 0.14), 0.22, 2.2)
	fx._mats.append(fm)
	var fmi := MeshInstance3D.new()
	fmi.mesh = flame; fmi.material_override = fm; fmi.position.y = 1.0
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
	var sheet := BoxMesh.new()
	sheet.size = Vector3(6.6, 0.03, 7.0)
	var sm := _make_glow_mat(Color(0.45, 0.92, 1.0), 0.34, 1.5)
	fx._mats.append(sm)
	var smi := MeshInstance3D.new()
	smi.mesh = sheet; smi.material_override = sm
	fx.add_child(smi)

	# 8 Jagged 3D Crystalline Ice Spikes framing the frozen half-court!
	var spike := CylinderMesh.new()
	spike.top_radius = 0.02; spike.bottom_radius = 0.26; spike.height = 1.35
	var km := _make_glow_mat(Color(0.74, 0.96, 1.0), 0.85, 2.2)
	fx._mats.append(km)
	for sx: float in [-3.25, 3.25]:
		for sz: float in [-2.8, -0.9, 1.0, 2.9]:
			var mi := MeshInstance3D.new()
			mi.mesh = spike; mi.material_override = km
			mi.position = Vector3(sx, 0.62, sz)
			mi.rotation = Vector3(randf_range(-0.18, 0.18), randf_range(0.0, TAU), -signf(sx) * 0.22)
			fx.add_child(mi)

	# Floating 3D Frost Crystals / Snowflakes drifting down!
	var flake := BoxMesh.new()
	flake.size = Vector3(0.14, 0.14, 0.14)
	var flm := _make_glow_mat(Color(0.95, 0.99, 1.0), 0.88, 2.4)
	fx._mats.append(flm)
	for _i: int in range(16):
		var mi := MeshInstance3D.new()
		mi.mesh = flake; mi.material_override = flm
		mi.position = Vector3(randf_range(-2.8, 2.8), randf_range(0.5, 3.2), randf_range(-2.9, 2.9))
		fx.add_child(mi)
		fx._float_nodes.append(mi)
		fx._float_base_y.append(mi.position.y)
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
	var pillar := CylinderMesh.new()
	pillar.top_radius = 0.14; pillar.bottom_radius = 0.34; pillar.height = 7.5
	for p: Vector3 in [from_pos, to_pos]:
		var pmi := MeshInstance3D.new()
		pmi.mesh = pillar; pmi.material_override = bm
		pmi.position = Vector3(p.x, 3.75, p.z)
		fx.add_child(pmi)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.55; ring.outer_radius = 0.78
		var rmi := MeshInstance3D.new()
		rmi.mesh = ring; rmi.material_override = gm
		rmi.position = Vector3(p.x, 0.08, p.z)
		fx.add_child(rmi)
		fx._spin_nodes.append(rmi)

	# Blinding horizontal lightning beam connecting Origin -> Arrival!
	var delta := to_pos - from_pos
	var dist := delta.length()
	if dist > 0.25:
		var beam := BoxMesh.new()
		beam.size = Vector3(0.18, 0.18, dist)
		var bmi := MeshInstance3D.new()
		bmi.mesh = beam; bmi.material_override = gm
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
	var ring := TorusMesh.new()
	ring.inner_radius = 2.65; ring.outer_radius = 2.95
	var rm := _make_glow_mat(Color(1.0, 0.45, 0.74), 0.75, 2.4)
	fx._mats.append(rm)
	var rmi := MeshInstance3D.new()
	rmi.mesh = ring; rmi.material_override = rm; rmi.position.y = 0.06
	fx.add_child(rmi)
	fx._spin_nodes.append(rmi)

	var orbit := Node3D.new()
	fx.add_child(orbit)
	fx._spin_nodes.append(orbit)

	var petal := BoxMesh.new()
	petal.size = Vector3(0.24, 0.03, 0.14)
	var pm := _make_glow_mat(Color(1.0, 0.64, 0.84), 0.90, 2.2)
	fx._mats.append(pm)
	for i: int in range(22):
		var ang := float(i) * TAU / 22.0
		var r := randf_range(0.9, 3.0)
		var mi := MeshInstance3D.new()
		mi.mesh = petal; mi.material_override = pm
		mi.position = Vector3(cos(ang) * r, randf_range(0.45, 2.85), sin(ang) * r)
		mi.rotation = Vector3(randf_range(-0.6, 0.6), ang, randf_range(-0.6, 0.6))
		orbit.add_child(mi)
		fx._float_nodes.append(mi)
		fx._float_base_y.append(mi.position.y)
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

	var disc := CylinderMesh.new()
	disc.top_radius = 1.72; disc.bottom_radius = 1.78; disc.height = 0.035
	var dm := _make_glow_mat(Color(0.10, 0.95, 0.44), 0.62, 2.0)
	fx._mats.append(dm)
	var dmi := MeshInstance3D.new()
	dmi.mesh = disc; dmi.material_override = dm
	fx.add_child(dmi)

	var ring := TorusMesh.new()
	ring.inner_radius = 1.54; ring.outer_radius = 1.78
	var rm := _make_glow_mat(Color(0.84, 1.0, 0.24), 0.88, 2.6)
	fx._mats.append(rm)
	var rmi := MeshInstance3D.new()
	rmi.mesh = ring; rmi.material_override = rm; rmi.position.y = 0.05
	fx.add_child(rmi)
	fx._spin_nodes.append(rmi)

	var bub := SphereMesh.new()
	bub.radius = 0.11; bub.height = 0.22
	var bm := _make_glow_mat(Color(0.32, 1.0, 0.56), 0.82, 2.5)
	fx._mats.append(bm)
	for i: int in range(8):
		var ang := float(i) * TAU / 8.0
		var r := randf_range(0.3, 1.4)
		var mi := MeshInstance3D.new()
		mi.mesh = bub; mi.material_override = bm
		mi.position = Vector3(cos(ang) * r, randf_range(0.1, 0.7), sin(ang) * r)
		fx.add_child(mi)
		fx._float_nodes.append(mi)
		fx._float_base_y.append(mi.position.y)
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

	var orb := SphereMesh.new()
	orb.radius = 0.28; orb.height = 0.56
	var om := _make_glow_mat(Color(0.20, 1.0, 0.54), 0.94, 3.2)
	fx._mats.append(om)
	var omi := MeshInstance3D.new()
	omi.mesh = orb; omi.material_override = om
	fx.add_child(omi)

	var ring := TorusMesh.new()
	ring.inner_radius = 0.38; ring.outer_radius = 0.50
	var rm := _make_glow_mat(Color(0.86, 1.0, 0.30), 0.90, 3.0)
	fx._mats.append(rm)
	var rmi := MeshInstance3D.new()
	rmi.mesh = ring; rmi.material_override = rm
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
	var hole := SphereMesh.new()
	hole.radius = 0.42; hole.height = 0.84
	var hm := _make_glow_mat(Color(0.12, 0.04, 0.24), 0.95, 0.6)
	fx._mats.append(hm)
	var hmi := MeshInstance3D.new()
	hmi.mesh = hole; hmi.material_override = hm
	hmi.scale = Vector3(1.1, 0.35 if is_exit else 1.1, 1.1)
	fx.add_child(hmi)

	var r1 := TorusMesh.new()
	r1.inner_radius = 0.58; r1.outer_radius = 0.78
	var m1 := _make_glow_mat(Color(0.62, 0.32, 1.0), 0.92, 3.2)
	fx._mats.append(m1)
	var mi1 := MeshInstance3D.new()
	mi1.mesh = r1; mi1.material_override = m1
	if not is_exit:
		mi1.rotation.x = PI * 0.5
	fx.add_child(mi1)
	fx._spin_nodes.append(mi1)

	var r2 := TorusMesh.new()
	r2.inner_radius = 0.84; r2.outer_radius = 0.96
	var m2 := _make_glow_mat(Color(1.0, 0.84, 0.30), 0.88, 3.0)
	fx._mats.append(m2)
	var mi2 := MeshInstance3D.new()
	mi2.mesh = r2; mi2.material_override = m2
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
			var feather := BoxMesh.new()
			var flen := 1.18 - float(f) * 0.14
			feather.size = Vector3(flen, 0.13, 0.04)
			var fmi := MeshInstance3D.new()
			fmi.mesh = feather
			fmi.material_override = wm_inner if f < 2 else wm_outer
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
		for i: int in range(_float_nodes.size()):
			var fn := _float_nodes[i]
			if fn != null and is_instance_valid(fn):
				if kind == EffectKind.GLACIER_DOMAIN:
					fn.position.y -= dt * 0.85
					fn.rotation.y += dt * 3.0
					if fn.position.y < 0.12:
						fn.position.y = 3.1
				else:
					fn.position.y = _float_base_y[i] + sin(_elapsed * 4.5 + float(i) * 1.1) * 0.22

	if kind == EffectKind.COSMIC_PORTAL:
		var pop := clampf(_elapsed / 0.14, 0.1, 1.0) * clampf(life / 0.22, 0.0, 1.0)
		scale = Vector3.ONE * pop

	for m: StandardMaterial3D in _mats:
		if m != null:
			var base_a := 0.24 if (kind == EffectKind.OVERDRIVE_AURA and m == _mats[_mats.size() - 1]) else (0.34 if (kind == EffectKind.GLACIER_DOMAIN and m == _mats[0]) else 0.85)
			m.albedo_color.a = base_a * fade
