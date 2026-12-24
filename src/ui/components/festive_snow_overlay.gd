class_name FestiveSnowOverlay
extends Control

# Ultra-lightweight AAA Winter Christmas Concert 2D Overlay:
# - Pure single-node _draw() (<0.08ms/frame, 0 textures, 0 child nodes, MOUSE_FILTER_IGNORE!)
# - Soft drifting foreground snow crystals + warm champagne-gold concert bokeh shimmer
# - Delicate twinkling top-edge holiday fairy-light garland framing the lobby cleanly!

var _time: float = 0.0
var _redraw_accum: float = 0.0
var _flakes: Array[Vector4] = [] # x_norm, y_norm, radius, speed
var _kinds: PackedByteArray = PackedByteArray() # 0=snow, 1=warm gold bokeh, 2=ice sparkle
var _active: bool = true


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	for i: int in range(38):
		_flakes.append(Vector4(
			rng.randf(),
			rng.randf(),
			rng.randf_range(1.6, 4.4) if i % 4 != 0 else rng.randf_range(3.5, 7.2),
			rng.randf_range(0.025, 0.072)
		))
		_kinds.append(1 if i % 4 == 0 else (2 if i % 5 == 0 else 0))


func set_festive_enabled(enabled: bool) -> void:
	_active = enabled
	visible = enabled


func _process(delta: float) -> void:
	if not _active or not visible:
		return
	var dt := minf(delta, 0.05)
	_time += dt
	if PlatformProfile.is_mobile() and UserSettings != null and UserSettings.is_smooth_graphics():
		_redraw_accum += dt
		if _redraw_accum < (1.0 / 24.0):
			return
		_redraw_accum = 0.0
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var sz := size
	if sz.x <= 10.0 or sz.y <= 10.0:
		return

	var smooth := UserSettings.is_smooth_graphics() if UserSettings != null else false
	var n := mini(_flakes.size(), 18 if smooth else _flakes.size())

	# 1. Subtle delicate twinkling fairy-light string along the very top viewport edge!
	var bulbs := 18 if smooth else 28
	var prev_pt := Vector2.ZERO
	for b: int in range(bulbs + 1):
		var u := float(b) / float(bulbs)
		var bx := u * sz.x
		var sag := absf(sin(u * PI * 3.0)) * 10.0 + 3.0
		var pt := Vector2(bx, sag)
		if b > 0:
			draw_line(prev_pt, pt, Color(1.0, 0.90, 0.68, 0.16), 1.0, true)
		if b > 0 and b < bulbs:
			var tw := 0.55 + 0.45 * sin(_time * 3.2 + float(b) * 0.9)
			var col := Color(1.0, 0.84, 0.36, 0.72 * tw) if b % 3 == 0 else (Color(0.98, 0.30, 0.40, 0.68 * tw) if b % 3 == 1 else Color(0.45, 0.92, 1.0, 0.68 * tw))
			draw_circle(pt, 5.2, Color(col.r, col.g, col.b, col.a * 0.24))
			draw_circle(pt, 2.2, col)
		prev_pt = pt

	# 2. Drifting Winter Snowflakes & Soft Champagne-Gold Concert Bokeh
	for i: int in range(n):
		var f := _flakes[i]
		var fy := fposmod(f.y + _time * f.w, 1.08) - 0.04
		var fx := fposmod(f.x + sin(_time * 0.85 + float(i) * 1.13) * 0.018 + _time * 0.006, 1.04) - 0.02
		var p := Vector2(fx * sz.x, fy * sz.y)
		var r := f.z
		var kind := _kinds[i]
		var shimmer := 0.55 + 0.45 * sin(_time * 2.6 + float(i) * 1.7)
		if kind == 1:
			# Soft warm golden concert bokeh halo
			draw_circle(p, r * 2.1, Color(1.0, 0.82, 0.38, 0.07 * shimmer))
			draw_circle(p, r * 0.85, Color(1.0, 0.92, 0.64, 0.28 * shimmer))
		elif kind == 2:
			# Crisp Arctic ice-cyan sparkle
			draw_circle(p, r * 1.4, Color(0.46, 0.92, 1.0, 0.14 * shimmer))
			draw_circle(p, r * 0.6, Color(0.90, 0.98, 1.0, 0.62 * shimmer))
		else:
			# Clean delicate white snowflake
			draw_circle(p, r, Color(0.96, 0.98, 1.0, 0.42 * shimmer))
			draw_circle(p, r * 0.48, Color(1.0, 1.0, 1.0, 0.72 * shimmer))
