class_name SplashIntro
extends Control

# Super-Cute Chibi Startup Intro Animation (replaces default Godot boot splash on PC, Web & Android!)
# 60fps deterministic multi-beat choreography using Nano Banana chibi artwork (~5.35s total):
#   0.00s - 0.55s : Seamless #060d1a -> Sunny Pastel Chibi Arena reveal + rotating morning sunbeams
#   0.32s - 1.42s : Chibi Hero rubbery squash-and-stretch double-hop entrance + cartoon dust puffs
#   0.94s - 1.80s : Kawaii Smiling Shuttlecock "BOING!" pop off racket along rainbow-gold star arc
#   1.56s - 2.66s : Elastic jelly bounce BADMINTON PRO title + mascot perch + confetti burst
#   2.66s - 4.65s : Cozy living showcase (bobbing hero & shuttlecock, falling sakura petals & stars)
#   4.65s - 5.35s : Soft dreamy bloom fade revealing the live 3D Title Lobby underneath (skippable >=0.35s)

signal finished

const BG_TEX_PATH := "res://assets/textures/splash/splash_chibi_bg.jpg"
const HERO_TEX_PATH := "res://assets/textures/splash/splash_chibi_hero.png"
const SHUTTLE_TEX_PATH := "res://assets/textures/splash/splash_chibi_shuttle.png"

const TOTAL_DURATION: float = 5.35
const FADE_OUT_START: float = 4.65
const SKIP_ALLOW_TIME: float = 0.35
const SKIP_FADE_DUR: float = 0.28

var _bg_tex: TextureRect
var _fx_back: Control
var _hero_tex: TextureRect
var _shuttle_tex: TextureRect
var _title_box: Control
var _badge_pill: PanelContainer
var _word_badminton: Label
var _word_pro: Label
var _underline_bar: ColorRect
var _sub_lbl: Label
var _skip_pill: PanelContainer
var _fx_front: Control

var _elapsed: float = 0.0
var _skipping: bool = false
var _skip_elapsed: float = 0.0
var _done_emitted: bool = false

var _sfx_hop_played: bool = false
var _sfx_bonk_played: bool = false
var _sfx_title_played: bool = false

var _petals: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _dust_puffs: Array[Dictionary] = []
var _burst_spawned: bool = false
var _dust1_spawned: bool = false
var _dust2_spawned: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_seed_ambient_particles()
	_build_ui()
	_apply_frame(0.0)


func _seed_ambient_particles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225
	_petals.clear()
	for i: int in range(22):
		_petals.append({
			"x": rng.randf_range(0.0, 1.0),
			"y": rng.randf_range(-0.15, 1.05),
			"vx": rng.randf_range(-0.045, -0.015),
			"vy": rng.randf_range(0.045, 0.095),
			"sz": rng.randf_range(5.5, 11.5),
			"rot": rng.randf_range(0.0, TAU),
			"vrot": rng.randf_range(-2.2, 2.2),
			"phase": rng.randf_range(0.0, TAU),
			"kind": i % 3, # 0 = sakura petal, 1 = golden star, 2 = pastel heart/dot
		})


func _build_ui() -> void:
	# 0. Seamless dark navy backing (matches project.godot boot_splash/bg_color & Web #status)
	var base_navy := ColorRect.new()
	base_navy.set_anchors_preset(Control.PRESET_FULL_RECT)
	base_navy.color = Color(0.0235, 0.051, 0.102, 1.0)
	base_navy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base_navy)

	# 1. Sunny Chibi Stadium Key Art Background
	_bg_tex = TextureRect.new()
	_bg_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BG_TEX_PATH):
		_bg_tex.texture = load(BG_TEX_PATH) as Texture2D
	add_child(_bg_tex)

	# 2. Back FX Canvas (rotating sunbeams, soft sky aura, ground shadow, dust puffs, arc trail)
	_fx_back = Control.new()
	_fx_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_back.draw.connect(_draw_fx_back)
	add_child(_fx_back)

	# 3. Bouncing Chibi Hero Sticker Sprite
	_hero_tex = TextureRect.new()
	_hero_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hero_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(HERO_TEX_PATH):
		_hero_tex.texture = load(HERO_TEX_PATH) as Texture2D
	add_child(_hero_tex)

	# 4. Bouncy Chibi Title Lockup (left-center, paired cleanly with Hero on the right!)
	_title_box = Control.new()
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title_box)

	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.add_child(col)

	var badge_center := CenterContainer.new()
	badge_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(badge_center)

	_badge_pill = PanelContainer.new()
	_badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bp_sb := StyleBoxFlat.new()
	bp_sb.bg_color = Color(0.08, 0.24, 0.44, 0.86)
	bp_sb.border_color = Color(1.0, 0.86, 0.36, 0.95)
	bp_sb.set_border_width_all(2)
	bp_sb.set_corner_radius_all(999)
	bp_sb.shadow_color = Color(0.04, 0.14, 0.28, 0.28)
	bp_sb.shadow_size = 8
	bp_sb.shadow_offset = Vector2(0, 3)
	bp_sb.content_margin_left = 18
	bp_sb.content_margin_right = 18
	bp_sb.content_margin_top = 5
	bp_sb.content_margin_bottom = 5
	_badge_pill.add_theme_stylebox_override("panel", bp_sb)
	var badge_lbl := UIPalette.make_label("★  CHIBI ARENA 3D  ★", 13, Color(1.0, 0.94, 0.56, 1.0), &"extrabold")
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_pill.add_child(badge_lbl)
	badge_center.add_child(_badge_pill)

	var word_row := HBoxContainer.new()
	word_row.alignment = BoxContainer.ALIGNMENT_CENTER
	word_row.add_theme_constant_override("separation", 10)
	word_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(word_row)

	_word_badminton = UIPalette.make_label("BADMINTON", 56, Color(1.0, 1.0, 1.0, 1.0), &"extrabold")
	_word_badminton.add_theme_color_override("font_outline_color", Color(0.09, 0.22, 0.42, 1.0))
	_word_badminton.add_theme_constant_override("outline_size", 11)
	_word_badminton.add_theme_color_override("font_shadow_color", Color(0.06, 0.24, 0.44, 0.52))
	_word_badminton.add_theme_constant_override("shadow_offset_y", 6)
	_word_badminton.add_theme_constant_override("shadow_outline_size", 6)
	word_row.add_child(_word_badminton)

	_word_pro = UIPalette.make_label("PRO", 58, Color(1.0, 0.87, 0.28, 1.0), &"extrabold")
	_word_pro.add_theme_color_override("font_outline_color", Color(0.68, 0.24, 0.08, 1.0))
	_word_pro.add_theme_constant_override("outline_size", 11)
	_word_pro.add_theme_color_override("font_shadow_color", Color(0.50, 0.16, 0.06, 0.55))
	_word_pro.add_theme_constant_override("shadow_offset_y", 6)
	_word_pro.add_theme_constant_override("shadow_outline_size", 6)
	word_row.add_child(_word_pro)

	var bar_wrap := CenterContainer.new()
	bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bar_wrap)
	_underline_bar = ColorRect.new()
	_underline_bar.custom_minimum_size = Vector2(280.0, 5.0)
	_underline_bar.color = Color(1.0, 0.86, 0.34, 1.0)
	_underline_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_wrap.add_child(_underline_bar)

	_sub_lbl = UIPalette.make_label("ĐẤU TRƯỜNG CẦU LÔNG", 16, Color(1.0, 1.0, 1.0, 1.0), &"extrabold")
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.add_theme_color_override("font_outline_color", Color(0.09, 0.24, 0.42, 0.92))
	_sub_lbl.add_theme_constant_override("outline_size", 5)
	_sub_lbl.add_theme_color_override("font_shadow_color", Color(0.05, 0.16, 0.30, 0.45))
	_sub_lbl.add_theme_constant_override("shadow_offset_y", 2)
	col.add_child(_sub_lbl)

	# 5. Kawaii Smiling Shuttlecock Mascot Sprite (flies off racket & perches cutely above the title!)
	_shuttle_tex = TextureRect.new()
	_shuttle_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shuttle_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_shuttle_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SHUTTLE_TEX_PATH):
		_shuttle_tex.texture = load(SHUTTLE_TEX_PATH) as Texture2D
	add_child(_shuttle_tex)

	# 6. Front FX Canvas (confetti stars/hearts, burst rings, iris bloom curtain & exit fade)
	_fx_front = Control.new()
	_fx_front.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_front.draw.connect(_draw_fx_front)
	add_child(_fx_front)

	# 7. Cute Skip Hint Pill (bottom-right)
	_skip_pill = PanelContainer.new()
	_skip_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sk_sb := StyleBoxFlat.new()
	sk_sb.bg_color = Color(0.06, 0.16, 0.30, 0.62)
	sk_sb.border_color = Color(1.0, 1.0, 1.0, 0.42)
	sk_sb.set_border_width_all(1)
	sk_sb.set_corner_radius_all(999)
	sk_sb.content_margin_left = 14
	sk_sb.content_margin_right = 14
	sk_sb.content_margin_top = 6
	sk_sb.content_margin_bottom = 6
	_skip_pill.add_theme_stylebox_override("panel", sk_sb)
	var skip_lbl := UIPalette.make_label("Chạm hoặc nhấn phím để bỏ qua ▸", 12, Color(0.96, 0.99, 1.0, 0.95), &"bold")
	_skip_pill.add_child(skip_lbl)
	_skip_pill.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip_pill.offset_right = -24
	_skip_pill.offset_bottom = -20
	_skip_pill.modulate.a = 0.0
	add_child(_skip_pill)


func request_skip() -> void:
	if _skipping or _done_emitted:
		return
	if _elapsed < SKIP_ALLOW_TIME:
		return
	_skipping = true
	_skip_elapsed = 0.0
	if DisplayServer.get_name() != "headless":
		AudioManager.play(&"click", -10.0, 1.12)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		request_skip()
		accept_event()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		request_skip()
		accept_event()


func _input(event: InputEvent) -> void:
	if _done_emitted:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			request_skip()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _done_emitted:
		return
	var dt := minf(delta, 0.05)
	_elapsed += dt

	_step_particles(dt)
	_trigger_audio_beats()

	if _skipping:
		_skip_elapsed += dt
		var k := clampf(_skip_elapsed / SKIP_FADE_DUR, 0.0, 1.0)
		modulate.a = 1.0 - _smoothstep(0.0, 1.0, k)
		_apply_frame(_elapsed)
		if k >= 1.0:
			_finish_now()
		return

	_apply_frame(_elapsed)

	if _elapsed >= TOTAL_DURATION:
		_finish_now()


func _finish_now() -> void:
	if _done_emitted:
		return
	_done_emitted = true
	if PlatformProfile.is_web():
		JavaScriptBridge.eval("window.__bpOnIntroFinished && window.__bpOnIntroFinished()")
	finished.emit()
	queue_free()


func _trigger_audio_beats() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _sfx_hop_played and _elapsed >= 0.34:
		_sfx_hop_played = true
		AudioManager.play(&"jump_whoosh", -9.0, 1.20)
	if not _sfx_bonk_played and _elapsed >= 0.94:
		_sfx_bonk_played = true
		AudioManager.play(&"emote_pop", -5.5, 1.10)
		AudioManager.play(&"perfect_hit", -11.0, 1.18)
	if not _sfx_title_played and _elapsed >= 1.72:
		_sfx_title_played = true
		AudioManager.play(&"skill_ready", -10.0, 1.12)


func _step_particles(dt: float) -> void:
	for p: Dictionary in _petals:
		p["x"] = float(p["x"]) + float(p["vx"]) * dt + sin(_elapsed * 1.9 + float(p["phase"])) * 0.012 * dt
		p["y"] = float(p["y"]) + float(p["vy"]) * dt
		p["rot"] = float(p["rot"]) + float(p["vrot"]) * dt
		if float(p["y"]) > 1.10:
			p["y"] = -0.08
			p["x"] = fmod(float(p["x"]) + 0.37, 1.0)
		if float(p["x"]) < -0.08:
			p["x"] = 1.08

	var vp_sz := _vp_size()
	if not _dust1_spawned and _elapsed >= 0.79:
		_dust1_spawned = true
		_spawn_dust(Vector2(vp_sz.x * 0.74, vp_sz.y * 0.76))
	if not _dust2_spawned and _elapsed >= 1.40:
		_dust2_spawned = true
		_spawn_dust(Vector2(vp_sz.x * 0.72, vp_sz.y * 0.76))
	if not _burst_spawned and _elapsed >= 0.94:
		_burst_spawned = true
		_spawn_cute_burst(Vector2(vp_sz.x * 0.62, vp_sz.y * 0.34))

	for i: int in range(_sparks.size() - 1, -1, -1):
		var s := _sparks[i]
		s["age"] = float(s["age"]) + dt
		if float(s["age"]) >= float(s["life"]):
			_sparks.remove_at(i)
			continue
		s["pos"] = (s["pos"] as Vector2) + (s["vel"] as Vector2) * dt
		s["vel"] = (s["vel"] as Vector2) * (1.0 - 1.6 * dt) + Vector2(0.0, 140.0 * dt)
		s["rot"] = float(s["rot"]) + float(s["vrot"]) * dt

	for i: int in range(_dust_puffs.size() - 1, -1, -1):
		var d := _dust_puffs[i]
		d["age"] = float(d["age"]) + dt
		if float(d["age"]) >= float(d["life"]):
			_dust_puffs.remove_at(i)
			continue
		d["pos"] = (d["pos"] as Vector2) + (d["vel"] as Vector2) * dt


func _spawn_dust(origin: Vector2) -> void:
	for i: int in range(6):
		var side := -1.0 if (i % 2 == 0) else 1.0
		var spd := 48.0 + float(i) * 18.0
		_dust_puffs.append({
			"pos": origin + Vector2(side * (14.0 + float(i) * 6.0), -float(i % 3) * 4.0),
			"vel": Vector2(side * spd, -22.0 - float(i) * 8.0),
			"r": 12.0 + float(i % 3) * 6.0,
			"age": 0.0,
			"life": 0.36,
		})


func _spawn_cute_burst(origin: Vector2) -> void:
	var cols: Array[Color] = [
		Color(1.0, 0.88, 0.32, 1.0),
		Color(1.0, 0.56, 0.76, 1.0),
		Color(0.28, 0.90, 1.0, 1.0),
		Color(0.24, 0.94, 0.68, 1.0),
		Color(1.0, 1.0, 1.0, 1.0),
	]
	for i: int in range(28):
		var ang := (float(i) / 28.0) * TAU + sin(float(i) * 2.1) * 0.14
		var spd := 155.0 + fmod(float(i) * 67.0, 225.0)
		_sparks.append({
			"pos": origin,
			"vel": Vector2(cos(ang), sin(ang)) * spd + Vector2(-42.0, -64.0),
			"sz": 6.5 + fmod(float(i) * 3.7, 8.0),
			"rot": ang,
			"vrot": (-3.6 if (i % 2 == 0) else 3.6),
			"col": cols[i % cols.size()],
			"kind": i % 3, # 0 = 4-pt star, 1 = heart/circle, 2 = diamond confetti
			"age": 0.0,
			"life": 1.05 + fmod(float(i) * 0.17, 0.72),
		})


func _vp_size() -> Vector2:
	return size if (size.x > 10.0 and size.y > 10.0) else Vector2(1280.0, 720.0)


func _apply_frame(t: float) -> void:
	var vp := _vp_size()
	var w := vp.x
	var h := vp.y
	var min_dim := minf(w, h)

	# 1. Background slow joyful Ken Burns drift (1.07 -> 1.01)
	if _bg_tex != null:
		_bg_tex.pivot_offset = vp * 0.5
		var bg_sc := lerpf(1.075, 1.01, clampf(t / TOTAL_DURATION, 0.0, 1.0))
		_bg_tex.scale = Vector2(bg_sc, bg_sc)

	# 2. Chibi Hero Double-Hop & Joyful Living Bounce (Right side!)
	if _hero_tex != null:
		var hero_sz := clampf(min_dim * 0.63, 300.0, 490.0)
		_hero_tex.size = Vector2(hero_sz, hero_sz)
		_hero_tex.pivot_offset = Vector2(hero_sz * 0.5, hero_sz * 0.76)

		var hx := w * 0.735
		var hy := h * 0.525
		var sx := 1.0
		var sy := 1.0
		var hrot := 0.0
		var h_alpha := 1.0

		if t < 0.32:
			h_alpha = 0.0
			hx = w * 1.15
		elif t < 0.80:
			# Hop 1: Energetic, unhurried bounce in from right!
			var u := (t - 0.32) / 0.48
			hx = lerpf(w * 1.12, w * 0.745, _ease_out_cubic(u))
			var arc := sin(u * PI)
			hy = h * 0.545 - arc * (h * 0.16)
			sx = lerpf(0.88, 1.04, arc)
			sy = lerpf(1.14, 0.96, arc)
			hrot = lerpf(-0.18, 0.06, u)
			h_alpha = clampf(u * 3.2, 0.0, 1.0)
		elif t < 0.94:
			# Cute squash landing anticipation before smash-hop!
			var u := (t - 0.80) / 0.14
			var sq := sin(u * PI)
			hx = w * 0.745
			hy = h * 0.555 + sq * 13.0
			sx = 1.0 + sq * 0.17
			sy = 1.0 - sq * 0.16
			hrot = -0.05 * sq
		elif t < 1.42:
			# Hop 2: Joyful celebratory smash-hop launching the smiling shuttlecock!
			var u := (t - 0.94) / 0.48
			var arc := sin(u * PI)
			hx = lerpf(w * 0.745, w * 0.725, _ease_out_cubic(u))
			hy = h * 0.535 - arc * (h * 0.145)
			sx = 1.0 - arc * 0.08
			sy = 1.0 + arc * 0.10
			hrot = -0.14 * sin(u * PI)
		else:
			# Cozy joyful breathing / bouncy hover!
			var u := t - 1.42
			var land_sq := exp(-u * 8.0) * sin(u * 16.0) * 0.12
			var bob := sin(u * 4.0)
			hx = w * 0.725
			hy = h * 0.520 - absf(bob) * (h * 0.024) + land_sq * 22.0
			sx = 1.0 + land_sq - absf(bob) * 0.025
			sy = 1.0 - land_sq + absf(bob) * 0.032
			hrot = sin(u * 2.1) * 0.055

		_hero_tex.position = Vector2(hx - hero_sz * 0.5, hy - hero_sz * 0.5)
		_hero_tex.scale = Vector2(sx, sy)
		_hero_tex.rotation = hrot
		_hero_tex.modulate.a = h_alpha

	# 3. Kawaii Smiling Shuttlecock Mascot (pops off racket -> graceful rainbow arc -> perches above title!)
	if _shuttle_tex != null:
		var sh_sz := clampf(min_dim * 0.255, 130.0, 200.0)
		_shuttle_tex.size = Vector2(sh_sz, sh_sz)
		_shuttle_tex.pivot_offset = Vector2(sh_sz * 0.5, sh_sz * 0.5)

		var p0 := Vector2(w * 0.615, h * 0.345)
		var p_ctrl := Vector2(w * 0.465, h * 0.055)
		var p_end := Vector2(w * 0.325, h * 0.285)
		var sh_pos := p0
		var sh_sc := Vector2.ZERO
		var sh_rot := 0.0
		var sh_a := 0.0

		if t >= 0.94 and t < 1.80:
			var u := (t - 0.94) / 0.86
			var eu := _ease_out_cubic(u)
			# Quadratic Bezier arc from racket head to cheerful perch!
			var omt := 1.0 - eu
			sh_pos = omt * omt * p0 + 2.0 * omt * eu * p_ctrl + eu * eu * p_end
			var pop_sc := clampf(u * 4.5, 0.2, 1.0)
			var stretch := 1.0 + sin(u * PI) * 0.14
			sh_sc = Vector2(pop_sc * stretch, pop_sc / sqrt(stretch))
			sh_rot = lerpf(-3.8, -0.14, eu)
			sh_a = clampf(u * 5.5, 0.0, 1.0)
		elif t >= 1.80:
			var u := t - 1.80
			var jelly := exp(-u * 6.0) * cos(u * 14.0) * 0.22
			var bob := sin(u * 4.4)
			sh_pos = p_end + Vector2(0.0, bob * 8.5)
			sh_sc = Vector2(1.0 + jelly, 1.0 - jelly)
			sh_rot = -0.14 + sin(u * 2.6) * 0.11
			sh_a = 1.0

		_shuttle_tex.position = sh_pos - Vector2(sh_sz * 0.5, sh_sz * 0.5)
		_shuttle_tex.scale = sh_sc
		_shuttle_tex.rotation = sh_rot
		_shuttle_tex.modulate.a = sh_a

	# 4. Bouncy Chibi Title Lockup (anchored cleanly at left-center below the smiling shuttlecock!)
	if _title_box != null:
		var box_w := clampf(w * 0.52, 460.0, 680.0)
		var box_h := 196.0
		_title_box.size = Vector2(box_w, box_h)
		_title_box.position = Vector2(w * 0.325 - box_w * 0.5, h * 0.555 - box_h * 0.5)

		# Badge pill pop
		var u_badge := clampf((t - 1.56) / 0.42, 0.0, 1.0)
		_badge_pill.pivot_offset = _badge_pill.size * 0.5
		var sb := _ease_out_back(u_badge)
		_badge_pill.scale = Vector2(maxf(0.01, sb), maxf(0.01, sb))
		_badge_pill.modulate.a = clampf(u_badge * 2.4, 0.0, 1.0)

		# "BADMINTON" elastic jelly pop
		var u_w1 := clampf((t - 1.70) / 0.48, 0.0, 1.0)
		_word_badminton.pivot_offset = _word_badminton.size * 0.5
		var s1 := _ease_out_back(u_w1)
		_word_badminton.scale = Vector2(maxf(0.01, s1), maxf(0.01, s1))
		_word_badminton.modulate.a = clampf(u_w1 * 3.0, 0.0, 1.0)

		# "PRO" elastic jelly pop (180ms later!)
		var u_w2 := clampf((t - 1.88) / 0.48, 0.0, 1.0)
		_word_pro.pivot_offset = _word_pro.size * 0.5
		var s2 := _ease_out_back(u_w2)
		_word_pro.scale = Vector2(maxf(0.01, s2), maxf(0.01, s2))
		_word_pro.modulate.a = clampf(u_w2 * 3.0, 0.0, 1.0)

		# Underline bar expand from center
		var u_bar := clampf((t - 2.05) / 0.44, 0.0, 1.0)
		_underline_bar.pivot_offset = _underline_bar.size * 0.5
		_underline_bar.scale = Vector2(maxf(0.001, _ease_out_cubic(u_bar)), 1.0)
		_underline_bar.modulate.a = clampf(u_bar * 2.5, 0.0, 1.0)

		# Vietnamese tagline fade-in
		var u_sub := clampf((t - 2.20) / 0.46, 0.0, 1.0)
		_sub_lbl.modulate.a = _smoothstep(0.0, 1.0, u_sub)

	# 5. Subtle Skip Pill Fade
	if _skip_pill != null:
		var sk_in := clampf((t - 1.10) / 0.42, 0.0, 1.0)
		var sk_out := 1.0 - clampf((t - FADE_OUT_START) / 0.30, 0.0, 1.0)
		_skip_pill.modulate.a = sk_in * sk_out

	# 6. Gentle Exit Dissolve into Live 3D Title Lobby (2.74s -> 3.32s)
	if not _skipping and t >= FADE_OUT_START:
		var fe := clampf((t - FADE_OUT_START) / (TOTAL_DURATION - FADE_OUT_START), 0.0, 1.0)
		modulate.a = 1.0 - _smoothstep(0.0, 1.0, fe)

	if _fx_back != null:
		_fx_back.queue_redraw()
	if _fx_front != null:
		_fx_front.queue_redraw()


func _draw_fx_back() -> void:
	var vp := _vp_size()
	var w := vp.x
	var h := vp.y

	# 1. Warm Rotating Sunbeam Cones from Top-Left Sky
	var sun_origin := Vector2(w * 0.14, -h * 0.10)
	for i: int in range(5):
		var base_ang := 0.36 + float(i) * 0.24 + sin(_elapsed * 0.55 + float(i)) * 0.04
		var spread := 0.075
		var dist := maxf(w, h) * 1.35
		var p1 := sun_origin + Vector2(cos(base_ang - spread), sin(base_ang - spread)) * dist
		var p2 := sun_origin + Vector2(cos(base_ang + spread), sin(base_ang + spread)) * dist
		var alpha := 0.065 + 0.025 * sin(_elapsed * 1.4 + float(i) * 1.3)
		_fx_back.draw_colored_polygon(PackedVector2Array([sun_origin, p1, p2]), Color(1.0, 0.96, 0.76, alpha))

	# 2. Soft Luminous Sky-Halo Cushion behind Title Lockup (makes typography pop cleanly!)
	if _elapsed >= 1.45:
		var halo_a := _smoothstep(1.45, 2.05, _elapsed)
		var title_ctr := Vector2(w * 0.325, h * 0.54)
		for ring_i: int in range(3):
			var rx := (225.0 + float(ring_i) * 58.0) * (0.94 + 0.06 * halo_a)
			var col := Color(0.09, 0.26, 0.48, (0.22 - float(ring_i) * 0.06) * halo_a)
			_fx_back.draw_set_transform(title_ctr, 0.0, Vector2(1.45, 0.52))
			_fx_back.draw_circle(Vector2.ZERO, rx * 0.72, col)
		_fx_back.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 3. Animated Ground Shadow under Bouncing Chibi Hero
	if _elapsed >= 0.34 and _hero_tex != null:
		var hero_center_x := _hero_tex.position.x + _hero_tex.size.x * 0.50
		var hero_feet_y := _hero_tex.position.y + _hero_tex.size.y * 0.88
		var ground_y := h * 0.785
		var lift := clampf((ground_y - hero_feet_y) / (h * 0.22), 0.0, 1.0)
		var sh_r := lerpf(92.0, 48.0, lift)
		var sh_a := lerpf(0.28, 0.11, lift) * _hero_tex.modulate.a
		_fx_back.draw_set_transform(Vector2(hero_center_x, ground_y), 0.0, Vector2(1.0, 0.28))
		_fx_back.draw_circle(Vector2.ZERO, sh_r, Color(0.06, 0.26, 0.24, sh_a))
		_fx_back.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 4. Cute Cartoon Dust Puffs on Landing
	for d: Dictionary in _dust_puffs:
		var u := clampf(float(d["age"]) / float(d["life"]), 0.0, 1.0)
		var r := float(d["r"]) * (0.7 + u * 0.9)
		var a := (1.0 - u) * 0.65
		_fx_back.draw_circle(d["pos"] as Vector2, r, Color(1.0, 1.0, 1.0, a))

	# 5. Pastel Rainbow-Gold Dotted Trail along Shuttlecock Arc!
	if _elapsed >= 0.94:
		var p0 := Vector2(w * 0.615, h * 0.345)
		var p_ctrl := Vector2(w * 0.465, h * 0.055)
		var p_end := Vector2(w * 0.325, h * 0.285)
		var prog := clampf((_elapsed - 0.94) / 0.86, 0.0, 1.0)
		var fade_trail := 1.0 - clampf((_elapsed - 2.35) / 1.25, 0.0, 1.0)
		if fade_trail > 0.01:
			var trail_cols: Array[Color] = [
				Color(1.0, 0.58, 0.78, 1.0),
				Color(1.0, 0.86, 0.34, 1.0),
				Color(0.26, 0.92, 0.74, 1.0),
				Color(0.32, 0.84, 1.0, 1.0),
			]
			var steps := 14
			for i: int in range(steps):
				var fi := float(i) / float(steps - 1)
				if fi > _ease_out_cubic(prog):
					break
				var omt := 1.0 - fi
				var pt := omt * omt * p0 + 2.0 * omt * fi * p_ctrl + fi * fi * p_end
				var c := trail_cols[i % trail_cols.size()]
				c.a = (0.35 + 0.55 * sin(fi * PI)) * fade_trail
				var r := lerpf(4.5, 9.5, sin(fi * PI))
				if i % 2 == 0:
					_draw_star4(_fx_back, pt, r * 1.25, c, _elapsed * 2.5 + float(i))
				else:
					_fx_back.draw_circle(pt, r * 0.68, c)


func _draw_fx_front() -> void:
	var vp := _vp_size()
	var w := vp.x
	var h := vp.y

	# 1. Floating Ambient Sakura Petals & Cute 4-Point Stars
	for p: Dictionary in _petals:
		var pt := Vector2(float(p["x"]) * w, float(p["y"]) * h)
		var sz := float(p["sz"])
		var rot := float(p["rot"])
		var k := int(p["kind"])
		if k == 0:
			# Soft cherry blossom petal
			_fx_front.draw_set_transform(pt, rot, Vector2(1.0, 0.58))
			_fx_front.draw_circle(Vector2.ZERO, sz, Color(1.0, 0.74, 0.85, 0.78))
			_fx_front.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif k == 1:
			# Twinkling golden 4-point star
			var tw := 0.55 + 0.45 * sin(_elapsed * 5.0 + float(p["phase"]))
			_draw_star4(_fx_front, pt, sz * tw, Color(1.0, 0.92, 0.42, 0.88 * tw), rot * 0.3)
		else:
			# Tiny pastel mint sparkle dot
			var tw := 0.5 + 0.5 * sin(_elapsed * 4.2 + float(p["phase"]))
			_fx_front.draw_circle(pt, sz * 0.36 * tw, Color(0.68, 0.98, 1.0, 0.72 * tw))

	# 2. Cute Racket Bonk Shockwave Ring + Confetti Burst (at t=0.94s!)
	if _elapsed >= 0.94 and _elapsed < 1.66:
		var u := (_elapsed - 0.94) / 0.72
		var bonk_pt := Vector2(w * 0.615, h * 0.345)
		var ring_r := lerpf(16.0, 195.0, _ease_out_cubic(u))
		var ring_a := (1.0 - u) * 0.82
		_fx_front.draw_arc(bonk_pt, ring_r, 0.0, TAU, 48, Color(1.0, 0.94, 0.56, ring_a), lerpf(7.0, 1.5, u), true)
		_fx_front.draw_arc(bonk_pt, ring_r * 0.74, 0.0, TAU, 40, Color(0.35, 0.92, 1.0, ring_a * 0.75), lerpf(4.5, 1.0, u), true)

	for s: Dictionary in _sparks:
		var u := clampf(float(s["age"]) / float(s["life"]), 0.0, 1.0)
		var c: Color = s["col"]
		c.a = (1.0 - u * u) * 0.95
		var sz := float(s["sz"]) * (1.0 - u * 0.35)
		var pt := s["pos"] as Vector2
		var kind := int(s["kind"])
		if kind == 0:
			_draw_star4(_fx_front, pt, sz * 1.25, c, float(s["rot"]))
		elif kind == 1:
			_fx_front.draw_circle(pt, sz * 0.62, c)
		else:
			_fx_front.draw_set_transform(pt, float(s["rot"]), Vector2(1.2, 0.65))
			_fx_front.draw_rect(Rect2(-sz * 0.5, -sz * 0.5, sz, sz), c)
			_fx_front.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 3. Seamless Opening Sunny Bloom Curtain (from #060d1a boot color -> bright sunny arena!)
	if _elapsed < 0.55:
		var u := clampf(_elapsed / 0.55, 0.0, 1.0)
		var alpha_curtain := 1.0 - _smoothstep(0.0, 1.0, u)
		_fx_front.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.0235, 0.051, 0.102, alpha_curtain))

	# 4. Soft Warm Pastel Bloom right at Exit Reveal (2.74s -> 3.32s)
	if not _skipping and _elapsed >= FADE_OUT_START:
		var fe := clampf((_elapsed - FADE_OUT_START) / (TOTAL_DURATION - FADE_OUT_START), 0.0, 1.0)
		var glow_a := sin(fe * PI) * 0.28
		_fx_front.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.95, 0.99, 1.0, glow_a))


func _draw_star4(canvas: Control, center: Vector2, radius: float, col: Color, rot: float = 0.0) -> void:
	var pts := PackedVector2Array()
	pts.resize(8)
	var inner := radius * 0.34
	for i: int in range(8):
		var a := rot + float(i) * (PI * 0.25)
		var r := radius if (i % 2 == 0) else inner
		pts[i] = center + Vector2(cos(a) * r, sin(a) * r)
	canvas.draw_colored_polygon(pts, col)


func _ease_out_cubic(x: float) -> float:
	var inv := 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - inv * inv * inv


func _ease_out_back(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	var c1 := 1.70158
	var c3 := c1 + 1.0
	var tm1 := t - 1.0
	return 1.0 + c3 * tm1 * tm1 * tm1 + c1 * tm1 * tm1


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.0001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
