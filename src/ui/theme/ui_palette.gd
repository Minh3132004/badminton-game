class_name UIPalette
extends RefCounted

const FONT_MEDIUM: FontFile = preload("res://assets/fonts/BeVietnamPro-Medium.ttf")
const FONT_BOLD: FontFile = preload("res://assets/fonts/BeVietnamPro-Bold.ttf")
const FONT_EXTRABOLD: FontFile = preload("res://assets/fonts/BeVietnamPro-ExtraBold.ttf")
const FONT_EMOJI: FontFile = preload("res://assets/fonts/UIEmojiColorFallback.ttf")
const FONT_SYMBOLS: FontFile = preload("res://assets/fonts/UISymbolsFallback.ttf")
const FONT_ARROWS: FontFile = preload("res://assets/fonts/UIArrowsFallback.ttf")

const UI_ICON_PATHS: Dictionary = {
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
}

static var _fallbacks_wired: bool = false
static var _ui_icon_cache: Dictionary = {}


static func get_ui_icon(icon_id: StringName) -> Texture2D:
	if _ui_icon_cache.has(icon_id):
		return _ui_icon_cache[icon_id] as Texture2D
	var path := str(UI_ICON_PATHS.get(icon_id, ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	_ui_icon_cache[icon_id] = tex
	return tex


static func make_icon_rect(icon_id: StringName, px_size: float = 24.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(px_size, px_size)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = get_ui_icon(icon_id)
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
	# Also configure Godot's default project theme font so every Control inherits full Vietnamese + Emoji + Symbols!
	var proj_theme := ThemeDB.get_project_theme()
	if proj_theme != null:
		proj_theme.default_font = FONT_BOLD

const BG_GLASS: Color = Color(0.048, 0.074, 0.135, 0.88)
const BG_LIGHT_CARD: Color = Color(0.97, 0.98, 1.0, 0.95)
const ACCENT_BLUE: Color = Color(0.10, 0.58, 0.98, 1.0)
const ACCENT_CYAN: Color = Color(0.22, 0.88, 1.00, 1.0)
const ACCENT_CORAL: Color = Color(0.96, 0.30, 0.36, 1.0)
const ACCENT_AMBER: Color = Color(1.00, 0.72, 0.20, 1.0)
const ACCENT_GOLD: Color = Color(1.00, 0.84, 0.36, 1.0)
const ACCENT_CRIMSON: Color = Color(0.90, 0.18, 0.28, 1.0)
const ACCENT_MINT: Color = Color(0.16, 0.88, 0.62, 1.0)
const TEXT_PRIMARY: Color = Color(0.98, 0.99, 1.0, 1.0)
const TEXT_DARK: Color = Color(0.09, 0.14, 0.24, 1.0)
const TEXT_MUTED: Color = Color(0.76, 0.85, 0.95, 0.86)


static func make_glass_card(border_color: Color = Color(1.0, 1.0, 1.0, 0.16), radius: int = 20) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = BG_GLASS
	st.set_corner_radius_all(radius)
	st.set_border_width_all(1)
	st.border_width_top = 2
	st.border_color = border_color
	st.shadow_color = Color(0.01, 0.03, 0.09, 0.44)
	st.shadow_size = 18
	st.shadow_offset = Vector2(0.0, 6.0)
	return st


static func apply_toggle_style(btn: Button, active: bool, accent: Color = ACCENT_CYAN) -> void:
	if btn == null:
		return
	var bg_on := Color(accent.r * 0.24, accent.g * 0.28, accent.b * 0.34, 0.94)
	var bg_on_h := Color(accent.r * 0.32, accent.g * 0.36, accent.b * 0.42, 0.98)
	var bg_off := Color(0.06, 0.095, 0.175, 0.72)
	var bg_off_h := Color(0.11, 0.165, 0.285, 0.88)
	var bdr_on := Color(accent.r, accent.g, accent.b, 0.92)
	var bdr_off := Color(1.0, 1.0, 1.0, 0.12)
	btn.modulate = Color.WHITE
	if active:
		btn.add_theme_stylebox_override("normal", _pill_toggle_box(bg_on, bdr_on, 2))
		btn.add_theme_stylebox_override("hover", _pill_toggle_box(bg_on_h, accent, 2))
		btn.add_theme_stylebox_override("pressed", _pill_toggle_box(bg_on, accent, 2))
		btn.add_theme_color_override("font_color", TEXT_PRIMARY)
		btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
		btn.add_theme_color_override("font_pressed_color", TEXT_PRIMARY)
	else:
		btn.add_theme_stylebox_override("normal", _pill_toggle_box(bg_off, bdr_off, 1))
		btn.add_theme_stylebox_override("hover", _pill_toggle_box(bg_off_h, Color(1.0, 1.0, 1.0, 0.28), 1))
		btn.add_theme_stylebox_override("pressed", _pill_toggle_box(bg_off, bdr_off, 1))
		btn.add_theme_color_override("font_color", Color(0.74, 0.82, 0.92, 0.86))
		btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
		btn.add_theme_color_override("font_pressed_color", TEXT_PRIMARY)


static func _pill_toggle_box(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(11)
	st.set_border_width_all(bw)
	st.border_color = border
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	return st


static func make_equipped_badge_style() -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.28, 0.22, 0.92)
	st.set_corner_radius_all(12)
	st.set_border_width_all(2)
	st.border_color = Color(ACCENT_MINT.r, ACCENT_MINT.g, ACCENT_MINT.b, 0.85)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 6
	st.content_margin_bottom = 6
	return st


static func make_pill_box(bg: Color, border_color: Color, radius: int = 16) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(radius)
	st.set_border_width_all(1)
	st.border_color = border_color
	st.shadow_color = Color(0.01, 0.04, 0.10, 0.28)
	st.shadow_size = 10
	st.shadow_offset = Vector2(0.0, 4.0)
	return st


static func make_light_pill(radius: int = 16) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = BG_LIGHT_CARD
	st.set_corner_radius_all(radius)
	st.border_width_bottom = 3
	st.border_color = Color(0.80, 0.86, 0.94, 1.0)
	st.shadow_color = Color(0.02, 0.06, 0.14, 0.28)
	st.shadow_size = 12
	st.shadow_offset = Vector2(0.0, 4.0)
	return st


static func make_label(text: String, font_size: int, color: Color = TEXT_PRIMARY, weight: StringName = &"bold") -> Label:
	ensure_font_fallbacks()
	var lbl := Label.new()
	lbl.text = text
	var f: FontFile = FONT_EXTRABOLD if weight == &"extrabold" else (FONT_MEDIUM if weight == &"medium" else FONT_BOLD)
	lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


static func make_button(text: String, variant: StringName = &"primary", min_size: Vector2 = Vector2(120.0, 44.0), font_size: int = 15) -> Button:
	ensure_font_fallbacks()
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", font_size)
	apply_button_style(btn, variant)
	return btn


static func apply_button_style(btn: Button, variant: StringName = &"primary") -> void:
	btn.add_theme_font_override("font", FONT_EXTRABOLD if variant in [&"primary", &"amber", &"festive", &"gold"] else FONT_BOLD)

	var bg: Color
	var bg_hover: Color
	var bg_press: Color
	var border_bot: Color
	var border_top := Color(1.0, 1.0, 1.0, 0.22)
	var txt_col: Color = TEXT_PRIMARY

	match variant:
		&"festive":
			bg = ACCENT_CRIMSON
			bg_hover = Color(0.98, 0.26, 0.36)
			bg_press = Color(0.74, 0.12, 0.20)
			border_bot = Color(0.58, 0.08, 0.14)
			border_top = Color(1.0, 0.86, 0.42, 0.65)
		&"gold":
			bg = ACCENT_GOLD
			bg_hover = Color(1.0, 0.90, 0.50)
			bg_press = Color(0.86, 0.68, 0.22)
			border_bot = Color(0.70, 0.50, 0.10)
			border_top = Color(1.0, 0.98, 0.84, 0.70)
			txt_col = Color(0.10, 0.11, 0.16)
		&"amber":
			bg = ACCENT_AMBER
			bg_hover = Color(1.0, 0.78, 0.30)
			bg_press = Color(0.88, 0.56, 0.10)
			border_bot = Color(0.74, 0.44, 0.05)
			txt_col = Color(0.09, 0.11, 0.17)
		&"mint":
			bg = ACCENT_MINT
			bg_hover = Color(0.24, 0.94, 0.70)
			bg_press = Color(0.10, 0.72, 0.50)
			border_bot = Color(0.06, 0.56, 0.38)
			txt_col = Color(0.04, 0.14, 0.12)
		&"glass":
			bg = Color(0.075, 0.125, 0.225, 0.80)
			bg_hover = Color(0.135, 0.215, 0.365, 0.92)
			bg_press = Color(0.05, 0.085, 0.155, 0.94)
			border_bot = Color(1.0, 1.0, 1.0, 0.18)
			border_top = Color(1.0, 1.0, 1.0, 0.14)
		&"light":
			bg = Color(0.96, 0.98, 1.0, 0.95)
			bg_hover = Color(1.0, 1.0, 1.0, 1.0)
			bg_press = Color(0.86, 0.90, 0.96, 1.0)
			border_bot = Color(0.76, 0.82, 0.90, 1.0)
			txt_col = TEXT_DARK
		_:
			bg = ACCENT_BLUE
			bg_hover = Color(0.20, 0.68, 1.0)
			bg_press = Color(0.06, 0.46, 0.86)
			border_bot = Color(0.04, 0.36, 0.72)

	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", txt_col)
	btn.add_theme_color_override("font_pressed_color", txt_col)
	var dis_txt := Color(0.18, 0.24, 0.32, 0.72) if variant == &"light" else Color(0.86, 0.92, 0.98, 0.78)
	btn.add_theme_color_override("font_disabled_color", dis_txt)

	btn.add_theme_stylebox_override("normal", _btn_box(bg, border_bot, 3, border_top))
	btn.add_theme_stylebox_override("hover", _btn_box(bg_hover, border_bot, 3, Color(border_top.r, border_top.g, border_top.b, minf(1.0, border_top.a + 0.22))))
	btn.add_theme_stylebox_override("pressed", _btn_box(bg_press, border_bot, 1, border_top))
	var dis_bg := bg.lerp(Color(0.10, 0.14, 0.22), 0.55)
	dis_bg.a = 0.78
	btn.add_theme_stylebox_override("disabled", _btn_box(dis_bg, Color(1.0, 1.0, 1.0, 0.14), 1, Color(1.0, 1.0, 1.0, 0.10)))


static func _btn_box(bg: Color, border_bot: Color, bot_w: int, border_top: Color = Color(1, 1, 1, 0.18)) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(13)
	st.border_width_top = 1
	st.border_width_left = 1
	st.border_width_right = 1
	st.border_width_bottom = bot_w
	st.border_color = border_bot
	st.shadow_color = Color(0.01, 0.03, 0.09, 0.26)
	st.shadow_size = 8 if bot_w >= 3 else 2
	st.shadow_offset = Vector2(0.0, 3.0 if bot_w >= 3 else 1.0)
	if border_top.a > 0.35:
		st.border_color = border_top
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 6
	st.content_margin_bottom = 6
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
	if sl == null or not PlatformProfile.is_mobile():
		return
	sl.custom_minimum_size.y = maxf(sl.custom_minimum_size.y, 34.0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.10, 0.16, 0.28, 0.92)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT_CYAN
	fill.set_corner_radius_all(6)
	fill.content_margin_top = 6
	fill.content_margin_bottom = 6
	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)
