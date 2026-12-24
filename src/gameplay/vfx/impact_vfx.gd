class_name ImpactVFX
extends Node3D

# Lightweight procedural 3D impact burst (expanding shockwave ring + GPU-instanced radial spark streaks).
var _age: float = 0.0
var _duration: float = 0.28
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _spark_mm: MultiMesh
var _spark_dirs: Array[Vector3] = []
var _spark_bases: Array[Basis] = []
var _spark_mat: StandardMaterial3D
var _max_scale: float = 1.6


static func spawn(parent: Node, pos: Vector3, color: Color, heavy: bool = false) -> void:
	var fx := ImpactVFX.new()
	fx.position = pos
	fx._duration = 0.34 if heavy else 0.22
	fx._max_scale = 2.4 if heavy else 1.25
	parent.add_child(fx)
	fx._build(color, heavy)


static var _shared_torus: TorusMesh
static var _shared_spark_heavy: BoxMesh
static var _shared_spark_light: BoxMesh


func _build(color: Color, heavy: bool) -> void:
	if _shared_torus == null:
		_shared_torus = TorusMesh.new()
		_shared_torus.inner_radius = 0.22
		_shared_torus.outer_radius = 0.30
		_shared_torus.rings = 20
	if _shared_spark_heavy == null:
		_shared_spark_heavy = BoxMesh.new()
		_shared_spark_heavy.size = Vector3(0.055, 0.055, 0.36)
	if _shared_spark_light == null:
		_shared_spark_light = BoxMesh.new()
		_shared_spark_light.size = Vector3(0.04, 0.04, 0.22)

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = color
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring = MeshInstance3D.new()
	_ring.mesh = _shared_torus
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_ring.scale = Vector3.ONE * 0.25
	add_child(_ring)

	_spark_mat = StandardMaterial3D.new()
	_spark_mat.albedo_color = color.lerp(Color.WHITE, 0.35)
	_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var count := 10 if heavy else 6
	var spark_mesh := _shared_spark_heavy if heavy else _shared_spark_light
	_spark_mm = MultiMesh.new()
	_spark_mm.transform_format = MultiMesh.TRANSFORM_3D
	_spark_mm.mesh = spark_mesh
	_spark_mm.instance_count = count
	for i: int in range(count):
		var ang := (float(i) / float(count)) * TAU + randf_range(-0.2, 0.2)
		var elev := randf_range(-0.45, 0.65)
		var dir := Vector3(cos(ang) * cos(elev), sin(elev), sin(ang) * cos(elev)).normalized()
		var basis := Basis.looking_at(dir, Vector3.UP) if absf(dir.y) < 0.98 else Basis.IDENTITY
		_spark_dirs.append(dir)
		_spark_bases.append(basis)
		_spark_mm.set_instance_transform(i, Transform3D(basis, dir * 0.15))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _spark_mm
	mmi.material_override = _spark_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _process(delta: float) -> void:
	_age += delta
	var t := clampf(_age / _duration, 0.0, 1.0)
	if t >= 1.0:
		queue_free()
		return

	var ease_out := 1.0 - pow(1.0 - t, 3.0)
	var alpha := 1.0 - t
	_ring.scale = Vector3.ONE * lerpf(0.25, _max_scale, ease_out)
	_ring_mat.albedo_color.a = alpha * 0.9
	_spark_mat.albedo_color.a = alpha

	var dist := lerpf(0.18, _max_scale * 0.85, ease_out)
	var sc := Vector3(1.0 - t * 0.6, 1.0 - t * 0.6, 1.0 - t * 0.5)
	for i: int in range(_spark_dirs.size()):
		_spark_mm.set_instance_transform(i, Transform3D(_spark_bases[i].scaled_local(sc), _spark_dirs[i] * dist))
