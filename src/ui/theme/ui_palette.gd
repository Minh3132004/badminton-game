class_name UIPalette
extends RefCounted

# Sunny Pastel Candy Chibi UI Design System:
# - Plump rounded Vietnamese-ready Baloo 2 typography (matching chibi 3D toon ink characters & SplashIntro!)
# - Warm Creamy Ivory cards (#FFFBF3) framed with thick Espresso-Indigo chibi ink outlines (#2D2345)
# - Tactile 2.5D plush candy buttons with built-in Jelly Squash-and-Stretch micro-animations
# - Nano Banana chibi sticker icons, mascot helpers, polaroid avatar frames & pastel badges

const FONT_MEDIUM: FontFile = preload("res://assets/fonts/Baloo2-Medium.ttf")
const FONT_BOLD: FontFile = preload("res://assets/fonts/Baloo2-Bold.ttf")
const FONT_EXTRABOLD: FontFile = preload("res://assets/fonts/Baloo2-ExtraBold.ttf")
const FONT_EMOJI: FontFile = preload("res://assets/fonts/UIEmojiColorFallback.ttf")
const FONT_SYMBOLS: FontFile = preload("res://assets/fonts/UISymbolsFallback.ttf")
const FONT_ARROWS: FontFile = preload("res://assets/fonts/UIArrowsFallback.ttf")

const UI_ICON_PATHS: Dictionary = {
	&"chibi_logo": "res://assets/textures/ui/chibi_logo.png",
	&"locker": "res://assets/textures/ui/ui_locker.png",
	&"practice": "res://assets/textures/ui/ui_practice.png",
	&"mode_1v1": "res://assets/textures/ui/ui_mode_1v1.png",
	&"mode_2v2": "res://assets/textures/ui/ui_mode_2v2.png",
	&"leaderboard": "res://assets/textures/ui/ui_leaderboard.png",
	&"tournament": "res://assets/textures/ui/ui_tournament.png",
	&"online_pvp": "res://assets/textures/ui/ui_online_pvp.png",
	&"stadium": "res://assets/textures/ui/ui_stadium.png",
	&"settings": "res://assets/textures/ui/ui_settings.png",
	&"coin": "res://assets/textures/ui/ui_coin.png",
	&"camera": "res://assets/textures/ui/ui_camera.png",
	&"spectator": "res://assets/textures/ui/ui_spectator.png",
	&"jersey": "res://assets/textures/ui/ui_jersey.png",
	&"racket": "res://assets/textures/ui/ui_racket.png",
	&"crown": "res://assets/textures/ui/ui_crown.png",
	&"heart": "res://assets/textures/ui/ui_heart.png",
}

const MASCOT_PATHS: Dictionary = {
	&"wave": "res://assets/textures/mascots/mascot_wave.png",
	&"search": "res://assets/textures/mascots/mascot_search.png",
	&"win": "res://assets/textures/mascots/mascot_win.png",
	&"lose": "res://assets/textures/mascots/mascot_lose.png",
	&"sleep": "res://assets/textures/mascots/mascot_sleep.png",
	&"guide": "res://assets/textures/mascots/mascot_guide.png",
	&"cheer": "res://assets/textures/mascots/mascot_cheer.png",
	&"shop": "res://assets/textures/mascots/mascot_shop.png",
}

# Cute Vietnamese chibi voice lines shown in Locker speech bubbles when inspecting each hero!
const HERO_CHIBI_QUOTES: Dictionary = {
	"blaze_red": "Hôm nay mình đập cầu rực nắng luôn nhé! ☀️",
	"striker_blue": "Cẩn thận cơn lốc xoáy siêu tốc của mình nha! 🌀",
	"phantom_black": "Đoán xem quả cầu thật đang bay hướng nào nè~ ✨",
	"sakura_white": "Lên sân nào! Sức mạnh Long Thần sẵn sàng! ⚡",
	"frost_yuki": "Mát lạnh sảng khoái — đừng để bị đóng băng nha! ❄️",
	"volt_raiden": "Nhanh như tia chớp! Không quả cầu nào thoát được đâu! ⚡",
	"sakura_mei": "Cánh hoa rơi chậm lại rồi... đến lượt mình ghi điểm! 🌸",
	"viper_jin": "Nhịp đánh của bạn mình đọc vị hết rồi đó~ 💚",
	"nova_sora": "Vũ trụ bao la, cùng bay lên đập cầu nào! 🌟",
	"emperor_kuro": "Sân đấu này là vương quốc của Phượng Hoàng! 👑",
}

# Sunny Pastel Candy Palette (harmonizes with chibi 3D toon ink shader #2D2345 & SplashIntro!)
const INK_OUTLINE: Color = Color(0.176, 0.137, 0.271, 1.0)      # #2D2345 warm espresso-indigo ink
const INK_SOFT: Color = Color(0.32, 0.27, 0.44, 0.55)
const BG_CREAM: Color = Color(0.996, 0.984, 0.953, 0.96)        # #FFFBF3 warm milk-cream card
const BG_GLASS: Color = Color(0.996, 0.984, 0.953, 0.95)        # Default card fill (sunny cream)
const BG_LIGHT_CARD: Color = Color(1.0, 0.995, 0.98, 0.98)
const BG_SOFT_SKY: Color = Color(0.925, 0.968, 1.0, 0.96)       # #ECF7FF pastel sky inner card
const BG_SOFT_PEACH: Color = Color(1.0, 0.948, 0.922, 0.96)     # #FFF2EB warm peach-sakura card
const BG_SOFT_MINT: Color = Color(0.905, 0.988, 0.955, 0.96)    # #E7FCF4 soft mint inner card
const BG_SOFT_LEMON: Color = Color(1.0, 0.976, 0.875, 0.96)     # #FFF9DF soft honey-cream card
const BG_SOFT_LAVENDER: Color = Color(0.953, 0.933, 1.0, 0.96)  # #F3EEFF dreamy lilac inner card
const DIM_PASTEL: Color = Color(0.15, 0.14, 0.28, 0.48)         # Soft dreamy twilight overlay dim

# Vibrant Candy Accents (high contrast BOTH as button fills AND as crisp readable text on cream!)
const ACCENT_BLUE: Color = Color(0.22, 0.60, 0.98, 1.0)         # #3899FA sky candy blue
const ACCENT_CYAN: Color = Color(0.08, 0.58, 0.82, 1.0)         # #1494D1 juicy sky-aqua
const ACCENT_CORAL: Color = Color(0.94, 0.34, 0.48, 1.0)        # #F0577A strawberry coral
const ACCENT_AMBER: Color = Color(0.95, 0.56, 0.10, 1.0)        # #F28F1A honey tangerine
const ACCENT_GOLD: Color = Color(0.86, 0.54, 0.06, 1.0)         # #DB8A0F warm caramel gold
const ACCENT_CRIMSON: Color = Color(0.92, 0.30, 0.45, 1.0)      # #EB4D73 berry candy
const ACCENT_MINT: Color = Color(0.10, 0.70, 0.52, 1.0)         # #1AB385 juicy mint candy
const ACCENT_PINK: Color = Color(0.94, 0.44, 0.66, 1.0)         # #F070A8 sakura candy pink
const ACCENT_LAVENDER: Color = Color(0.55, 0.40, 0.92, 1.0)     # #8C66EB pastel lavender

const TEXT_PRIMARY: Color = Color(0.176, 0.137, 0.271, 1.0)     # Crisp dark ink on cream cards!
const TEXT_DARK: Color = Color(0.176, 0.137, 0.271, 1.0)
const TEXT_MUTED: Color = Color(0.43, 0.38, 0.54, 0.94)         # Soft warm plum-gray subtext
const TEXT_LIGHT: Color = Color(1.0, 0.996, 0.985, 1.0)         # Crisp warm white on colored buttons

static var _fallbacks_wired: bool = false
static var _ui_icon_cache: Dictionary = {}
static var _mascot_cache: Dictionary = {}


static func get_ui_icon(icon_id: StringName) -> Texture2D:
	if _ui_icon_cache.has(icon_id):
		return _ui_icon_cache[icon_id] as Texture2D
	var path := str(UI_ICON_PATHS.get(icon_id, ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	_ui_icon_cache[icon_id] = tex
	return tex


static func get_mascot_tex(mascot_id: StringName) -> Texture2D:
	if _mascot_cache.has(mascot_id):
		return _mascot_cache[mascot_id] as Texture2D
	var path := str(MASCOT_PATHS.get(mascot_id, ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	_mascot_cache[mascot_id] = tex
	return tex


static func get_hero_quote(outfit_id: String) -> String:
	return str(HERO_CHIBI_QUOTES.get(outfit_id, "Cùng ra sân đập cầu thật vui nhé! ✨"))


static func make_icon_rect(icon_id: StringName, px_size: float = 24.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(px_size, px_size)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = get_ui_icon(icon_id)
	return tr


static func make_mascot_rect(mascot_id: StringName, px_size: float = 68.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(px_size, px_size)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = get_mascot_tex(mascot_id)
	return tr


static func set_button_icon(btn: Button, icon_id: StringName, max_px: int = 24) -> void:
	if btn == null:
		return
	var tex := get_ui_icon(icon_id)
	if tex == null:
		return
	btn.icon = tex
	btn.expand_icon = true
	btn.add_theme_constant_override("icon_max_width", max_px)
	btn.add_theme_constant_override("h_separation", 7)


static func ensure_font_fallbacks() -> void:
	if _fallbacks_wired:
		return
	_fallbacks_wired = true
	var fb: Array[Font] = [FONT_EMOJI, FONT_SYMBOLS, FONT_ARROWS]
	for base_font: FontFile in [FONT_MEDIUM, FONT_BOLD, FONT_EXTRABOLD]:
		base_font.fallbacks = fb
	var proj_theme := ThemeDB.get_project_theme()
	if proj_theme != null:
		proj_theme.default_font = FONT_BOLD


static func readable_accent_on_cream(col: Color) -> Color:
	# Ensure bright hero skill colors (like pale yellow #ffe63d or ice #ebfcff) stay super crisp & legible on cream cards!
	var lum := col.r * 0.299 + col.g * 0.587 + col.b * 0.114
	if lum > 0.62:
		return col.darkened(clampf((lum - 0.54) * 1.15, 0.22, 0.48))
	return col


static func make_chibi_card(bg_color: Color = BG_CREAM, border_color: Color = INK_OUTLINE, radius: int = 24, bottom_border: int = 5) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg_color
	st.set_corner_radius_all(radius)
	st.border_width_left = 2
	st.border_width_right = 2
	st.border_width_top = 2
	st.border_width_bottom = bottom_border
	st.border_color = border_color
	st.shadow_color = Color(0.176, 0.137, 0.271, 0.22)
	st.shadow_size = 14
	st.shadow_offset = Vector2(0.0, 5.0)
	return st


static func make_glass_card(border_color: Color = Color(1.0, 1.0, 1.0, 0.16), radius: int = 20) -> StyleBoxFlat:
	# Sunny Pastel Candy cream panel with crisp chibi ink border & subtle pastel tint derived from caller's accent!
	var is_generic_white := border_color.r > 0.92 and border_color.g > 0.92 and border_color.b > 0.92
	var bdr := INK_OUTLINE
	var bg := BG_CREAM
	if not is_generic_white and border_color.a >= 0.28:
		# Blend a soft whisper of the accent into the card's cream tint + make border rich dark-accent ink
		bg = BG_CREAM.lerp(Color(border_color.r, border_color.g, border_color.b, 0.96), 0.08)
		bdr = INK_OUTLINE.lerp(Color(border_color.r, border_color.g, border_color.b, 1.0), 0.32)
	return make_chibi_card(bg, bdr, radius, 5 if radius >= 18 else 4)


static func make_soft_subcard(tint_bg: Color = BG_SOFT_SKY, border_col: Color = Color(0.76, 0.84, 0.94, 1.0), radius: int = 16) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = tint_bg
	st.set_corner_radius_all(radius)
	st.border_width_left = 2
	st.border_width_right = 2
	st.border_width_top = 2
	st.border_width_bottom = 3
	st.border_color = border_col
	return st


static func make_sticker_avatar(tex: Texture2D, px_size: float = 48.0, ring_col: Color = ACCENT_PINK, radius: int = 14) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(px_size + 8.0, px_size + 10.0)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var st := StyleBoxFlat.new()
	st.bg_color = Color(1.0, 0.996, 0.985, 1.0)
	st.set_corner_radius_all(radius)
	st.set_border_width_all(2)
	st.border_width_bottom = 4
	st.border_color = INK_OUTLINE.lerp(ring_col, 0.35)
	# StyleBoxFlat content_margin includes border width -> 2px border + 2px crisp white sticker rim!
	st.content_margin_left = 4
	st.content_margin_right = 4
	st.content_margin_top = 4
	st.content_margin_bottom = 6
	st.shadow_color = Color(0.18, 0.14, 0.27, 0.16)
	st.shadow_size = 5
	st.shadow_offset = Vector2(0.0, 2.0)
	frame.add_theme_stylebox_override("panel", st)

	# Rounded inner clip mask so square portrait JPEGs never poke past the rounded chibi frame!
	var clip_mask := PanelContainer.new()
	clip_mask.name = "ClipMask"
	clip_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	clip_mask.custom_minimum_size = Vector2(px_size, px_size)
	clip_mask.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_mask.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var clip_st := StyleBoxFlat.new()
	clip_st.bg_color = Color.WHITE
	clip_st.set_corner_radius_all(maxi(4, radius - 4))
	clip_st.set_content_margin_all(0)
	clip_mask.add_theme_stylebox_override("panel", clip_st)
	frame.add_child(clip_mask)

	var tr := TextureRect.new()
	tr.name = "AvatarTex"
	tr.custom_minimum_size = Vector2(px_size, px_size)
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.texture = tex
	clip_mask.add_child(tr)
	return frame


static func get_sticker_avatar_tex(frame: PanelContainer) -> TextureRect:
	if frame == null:
		return null
	var tr := frame.get_node_or_null("ClipMask/AvatarTex") as TextureRect
	if tr != null:
		return tr
	return frame.get_node_or_null("AvatarTex") as TextureRect


static func make_ribbon_badge(text: String, bg_col: Color = ACCENT_PINK, text_col: Color = TEXT_LIGHT, font_size: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var st := StyleBoxFlat.new()
	st.bg_color = bg_col
	st.set_corner_radius_all(999)
	st.border_width_left = 2
	st.border_width_right = 2
	st.border_width_top = 2
	st.border_width_bottom = 3
	st.border_color = INK_OUTLINE
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 3
	st.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", st)
	var lbl := make_label(text, font_size, text_col, &"extrabold")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(lbl)
	return p


static func apply_toggle_style(btn: Button, active: bool, accent: Color = ACCENT_CYAN) -> void:
	if btn == null:
		return
	btn.modulate = Color.WHITE
	if active:
		var fill := accent.lightened(0.08)
		var fill_h := accent.lightened(0.16)
		var lum := fill.r * 0.299 + fill.g * 0.587 + fill.b * 0.114
		var txt := INK_OUTLINE if lum > 0.66 else TEXT_LIGHT
		btn.add_theme_stylebox_override("normal", _pill_toggle_box(fill, INK_OUTLINE, 2, 4))
		btn.add_theme_stylebox_override("hover", _pill_toggle_box(fill_h, INK_OUTLINE, 2, 4))
		btn.add_theme_stylebox_override("pressed", _pill_toggle_box(accent, INK_OUTLINE, 2, 2))
		btn.add_theme_color_override("font_color", txt)
		btn.add_theme_color_override("font_hover_color", txt)
		btn.add_theme_color_override("font_pressed_color", txt)
	else:
		var bg_off := Color(0.955, 0.972, 0.996, 0.96)
		var bg_off_h := Color(0.895, 0.955, 1.0, 1.0)
		var bdr_off := Color(0.68, 0.75, 0.86, 1.0)
		btn.add_theme_stylebox_override("normal", _pill_toggle_box(bg_off, bdr_off, 2, 3))
		btn.add_theme_stylebox_override("hover", _pill_toggle_box(bg_off_h, INK_OUTLINE, 2, 3))
		btn.add_theme_stylebox_override("pressed", _pill_toggle_box(bg_off, INK_OUTLINE, 2, 2))
		btn.add_theme_color_override("font_color", Color(0.32, 0.28, 0.44, 0.95))
		btn.add_theme_color_override("font_hover_color", INK_OUTLINE)
		btn.add_theme_color_override("font_pressed_color", INK_OUTLINE)


static func _pill_toggle_box(bg: Color, border: Color, bw: int, bot_w: int = 3) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(14)
	st.set_border_width_all(bw)
	st.border_width_bottom = bot_w
	st.border_color = border
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 3
	st.content_margin_bottom = 3
	return st


static func make_equipped_badge_style() -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.85, 0.99, 0.93, 1.0)
	st.set_corner_radius_all(14)
	st.set_border_width_all(2)
	st.border_width_bottom = 3
	st.border_color = ACCENT_MINT
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	return st


static func make_pill_box(bg: Color, border_color: Color, radius: int = 18) -> StyleBoxFlat:
	# Convert legacy dark navy pills into cozy Sunny Cream pills automatically!
	var final_bg := bg
	var lum := bg.r * 0.299 + bg.g * 0.587 + bg.b * 0.114
	if lum < 0.24:
		final_bg = BG_CREAM
	var is_generic_white := border_color.r > 0.92 and border_color.g > 0.92 and border_color.b > 0.92
	var final_bdr := INK_OUTLINE if is_generic_white else INK_OUTLINE.lerp(Color(border_color.r, border_color.g, border_color.b, 1.0), 0.30)
	var st := StyleBoxFlat.new()
	st.bg_color = final_bg
	st.set_corner_radius_all(radius)
	st.set_border_width_all(2)
	st.border_width_bottom = 4
	st.border_color = final_bdr
	st.shadow_color = Color(0.176, 0.137, 0.271, 0.18)
	st.shadow_size = 8
	st.shadow_offset = Vector2(0.0, 3.0)
	return st


static func make_light_pill(radius: int = 18) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = BG_LIGHT_CARD
	st.set_corner_radius_all(radius)
	st.set_border_width_all(2)
	st.border_width_bottom = 4
	st.border_color = INK_OUTLINE
	st.shadow_color = Color(0.176, 0.137, 0.271, 0.20)
	st.shadow_size = 10
	st.shadow_offset = Vector2(0.0, 4.0)
	return st


static func make_input_style(focused: bool = false) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(1.0, 0.996, 0.988, 1.0) if focused else Color(0.955, 0.975, 1.0, 0.98)
	st.set_corner_radius_all(13)
	st.set_border_width_all(2)
	st.border_width_bottom = 3
	st.border_color = ACCENT_BLUE if focused else Color(0.68, 0.76, 0.88, 1.0)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	return st


static func style_line_edit(le: LineEdit) -> void:
	if le == null:
		return
	ensure_font_fallbacks()
	le.add_theme_font_override("font", FONT_BOLD)
	le.add_theme_color_override("font_color", INK_OUTLINE)
	le.add_theme_color_override("font_placeholder_color", Color(0.54, 0.50, 0.64, 0.88))
	le.add_theme_color_override("caret_color", ACCENT_BLUE)
	le.add_theme_stylebox_override("normal", make_input_style(false))
	le.add_theme_stylebox_override("focus", make_input_style(true))


static func make_label(text: String, font_size: int, color: Color = TEXT_PRIMARY, weight: StringName = &"bold") -> Label:
	ensure_font_fallbacks()
	var lbl := Label.new()
	lbl.text = text
	var f: FontFile = FONT_EXTRABOLD if weight == &"extrabold" else (FONT_MEDIUM if weight == &"medium" else FONT_BOLD)
	lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


static func make_outlined_label(text: String, font_size: int, color: Color = TEXT_LIGHT, outline_col: Color = INK_OUTLINE, outline_sz: int = 6) -> Label:
	var lbl := make_label(text, font_size, color, &"extrabold")
	lbl.add_theme_color_override("font_outline_color", outline_col)
	lbl.add_theme_constant_override("outline_size", outline_sz)
	lbl.add_theme_color_override("font_shadow_color", Color(outline_col.r, outline_col.g, outline_col.b, 0.35))
	lbl.add_theme_constant_override("shadow_offset_y", 3)
	return lbl


static func attach_jelly_fx(btn: Button) -> void:
	if btn == null or DisplayServer.get_name() == "headless":
		return
	if btn.has_meta("_chibi_jelly"):
		return
	btn.set_meta("_chibi_jelly", true)
	btn.resized.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
	)
	btn.mouse_entered.connect(func() -> void:
		if btn.disabled or not btn.is_inside_tree():
			return
		btn.pivot_offset = btn.size * 0.5
		_tween_scale(btn, Vector2(1.038, 1.045), 0.13)
	)
	btn.mouse_exited.connect(func() -> void:
		if not btn.is_inside_tree():
			return
		btn.pivot_offset = btn.size * 0.5
		_tween_scale(btn, Vector2.ONE, 0.14)
	)
	btn.button_down.connect(func() -> void:
		if btn.disabled or not btn.is_inside_tree():
			return
		btn.pivot_offset = btn.size * 0.5
		_tween_scale(btn, Vector2(0.955, 0.915), 0.08)
	)
	btn.button_up.connect(func() -> void:
		if not btn.is_inside_tree():
			return
		btn.pivot_offset = btn.size * 0.5
		_tween_scale(btn, Vector2(1.025, 1.025) if btn.is_hovered() else Vector2.ONE, 0.14)
	)


static func _tween_scale(ctrl: Control, target: Vector2, dur: float) -> void:
	if ctrl == null or not ctrl.is_inside_tree():
		return
	if ctrl.has_meta("_jelly_tw"):
		var old_tw: Variant = ctrl.get_meta("_jelly_tw")
		if old_tw is Tween and (old_tw as Tween).is_valid():
			(old_tw as Tween).kill()
	var tw := ctrl.create_tween()
	tw.set_trans(Tween.TRANS_BACK)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "scale", target, dur)
	ctrl.set_meta("_jelly_tw", tw)


static func make_button(text: String, variant: StringName = &"primary", min_size: Vector2 = Vector2(120.0, 44.0), font_size: int = 15) -> Button:
	ensure_font_fallbacks()
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", font_size)
	apply_button_style(btn, variant)
	attach_jelly_fx(btn)
	return btn


static func apply_button_style(btn: Button, variant: StringName = &"primary") -> void:
	btn.add_theme_font_override("font", FONT_EXTRABOLD if variant in [&"primary", &"amber", &"festive", &"gold", &"mint", &"pink"] else FONT_BOLD)

	var bg: Color
	var bg_hover: Color
	var bg_press: Color
	var border_col: Color = INK_OUTLINE
	var txt_col: Color = TEXT_LIGHT
	var use_outline := true

	match variant:
		&"festive":
			bg = Color(0.98, 0.42, 0.54, 1.0)
			bg_hover = Color(1.0, 0.52, 0.62, 1.0)
			bg_press = Color(0.86, 0.30, 0.44, 1.0)
		&"pink":
			bg = Color(0.98, 0.54, 0.74, 1.0)
			bg_hover = Color(1.0, 0.64, 0.80, 1.0)
			bg_press = Color(0.88, 0.42, 0.62, 1.0)
		&"gold":
			bg = Color(1.0, 0.84, 0.32, 1.0)
			bg_hover = Color(1.0, 0.90, 0.46, 1.0)
			bg_press = Color(0.94, 0.72, 0.18, 1.0)
			txt_col = INK_OUTLINE
			use_outline = false
		&"amber":
			bg = Color(1.0, 0.76, 0.24, 1.0)
			bg_hover = Color(1.0, 0.84, 0.38, 1.0)
			bg_press = Color(0.92, 0.62, 0.12, 1.0)
			txt_col = INK_OUTLINE
			use_outline = false
		&"mint":
			bg = Color(0.22, 0.84, 0.64, 1.0)
			bg_hover = Color(0.32, 0.90, 0.72, 1.0)
			bg_press = Color(0.14, 0.72, 0.54, 1.0)
		&"glass":
			bg = Color(0.996, 0.988, 0.965, 0.96)
			bg_hover = Color(0.92, 0.97, 1.0, 1.0)
			bg_press = Color(0.86, 0.94, 0.99, 1.0)
			border_col = Color(0.30, 0.25, 0.42, 0.88)
			txt_col = INK_OUTLINE
			use_outline = false
		&"light":
			bg = Color(1.0, 0.996, 0.988, 1.0)
			bg_hover = Color(0.94, 0.98, 1.0, 1.0)
			bg_press = Color(0.88, 0.94, 0.99, 1.0)
			txt_col = INK_OUTLINE
			use_outline = false
		_:
			bg = Color(0.28, 0.68, 1.0, 1.0)
			bg_hover = Color(0.38, 0.76, 1.0, 1.0)
			bg_press = Color(0.18, 0.56, 0.90, 1.0)

	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", txt_col)
	btn.add_theme_color_override("font_pressed_color", txt_col)
	var dis_txt := Color(0.42, 0.39, 0.52, 0.88)
	btn.add_theme_color_override("font_disabled_color", dis_txt)
	if use_outline and not btn.disabled:
		btn.add_theme_color_override("font_outline_color", Color(0.176, 0.137, 0.271, 0.78))
		btn.add_theme_constant_override("outline_size", 2)
	else:
		btn.add_theme_constant_override("outline_size", 0)

	btn.add_theme_stylebox_override("normal", _btn_box(bg, border_col, 4))
	btn.add_theme_stylebox_override("hover", _btn_box(bg_hover, INK_OUTLINE, 4))
	btn.add_theme_stylebox_override("pressed", _btn_box(bg_press, INK_OUTLINE, 2))
	var dis_bg := Color(0.91, 0.90, 0.94, 0.92)
	btn.add_theme_stylebox_override("disabled", _btn_box(dis_bg, Color(0.68, 0.66, 0.75, 0.85), 2))


static func _btn_box(bg: Color, border_col: Color, bot_w: int) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(16)
	st.border_width_top = 2
	st.border_width_left = 2
	st.border_width_right = 2
	st.border_width_bottom = bot_w
	st.border_color = border_col
	st.shadow_color = Color(0.176, 0.137, 0.271, 0.18 if bot_w >= 4 else 0.08)
	st.shadow_size = 7 if bot_w >= 4 else 2
	st.shadow_offset = Vector2(0.0, 3.0 if bot_w >= 4 else 1.0)
	st.content_margin_left = 13
	st.content_margin_right = 13
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	return st


static func configure_touch_scroll(scroll: ScrollContainer, allow_horizontal: bool = false) -> void:
	if scroll == null:
		return
	if not PlatformProfile.is_mobile():
		return
	scroll.scroll_deadzone = 14
	if not allow_horizontal:
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


static func make_scroll_card_pass(ctrl: Control) -> void:
	if ctrl != null and PlatformProfile.is_mobile():
		ctrl.mouse_filter = Control.MOUSE_FILTER_PASS


static func apply_touch_slider_style(sl: HSlider) -> void:
	if sl == null:
		return
	if PlatformProfile.is_mobile():
		sl.custom_minimum_size.y = maxf(sl.custom_minimum_size.y, 34.0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.86, 0.91, 0.97, 1.0)
	track.set_corner_radius_all(8)
	track.set_border_width_all(2)
	track.border_color = Color(0.62, 0.72, 0.84, 1.0)
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT_BLUE
	fill.set_corner_radius_all(8)
	fill.set_border_width_all(2)
	fill.border_color = INK_OUTLINE
	fill.content_margin_top = 5
	fill.content_margin_bottom = 5
	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)
