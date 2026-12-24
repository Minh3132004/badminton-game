class_name PlatformProfile
extends RefCounted

# Universal cross-platform detector supporting Windows, macOS, Linux, Android, iOS, AND Web Browsers (Mobile & Desktop)!
# Also provides Mobile Safe-Area inset calculation (notch / Dynamic Island / gesture bar) with zero Desktop PC impact.

enum Mode { PC, MOBILE }

static var _cached_mode: int = -1
static var _cached_web_mobile: int = -1


static func invalidate_cache() -> void:
	_cached_mode = -1


static func _get_platform_override() -> String:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var us := (ml as SceneTree).root.get_node_or_null("/root/UserSettings")
		if us != null:
			var ov = us.get("platform_override")
			if ov != null:
				var s := str(ov)
				if s == "mobile" or s == "pc":
					return s
	return "auto"


static func _is_web_mobile_browser() -> bool:
	if not OS.has_feature("web"):
		return false
	if _cached_web_mobile != -1:
		return _cached_web_mobile == 1
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		_cached_web_mobile = 1
		return true
	# Distinguish real touch phones/tablets from Windows/Mac touchscreen laptops (cached once per session!)
	var js := """(function(){
		try {
			var ua = navigator.userAgent || '';
			if (/Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini|Mobile/i.test(ua)) return true;
			if (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1) return true;
			var coarse = window.matchMedia && window.matchMedia('(pointer: coarse)').matches;
			var fine = window.matchMedia && window.matchMedia('(pointer: fine)').matches;
			if (coarse && !fine) return true;
			return false;
		} catch (e) { return false; }
	})()"""
	var res: Variant = JavaScriptBridge.eval(js)
	var detected := bool(res) if typeof(res) == TYPE_BOOL else DisplayServer.is_touchscreen_available()
	_cached_web_mobile = 1 if detected else 0
	return detected


static func resolve_mode() -> Mode:
	if _cached_mode != -1:
		return _cached_mode as Mode
	var resolved := Mode.PC
	var found_cli := false
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--platform=mobile":
			resolved = Mode.MOBILE
			found_cli = true
			break
		if arg == "--platform=pc":
			resolved = Mode.PC
			found_cli = true
			break
	if not found_cli:
		for arg: String in OS.get_cmdline_args():
			if arg == "--platform=mobile":
				resolved = Mode.MOBILE
				found_cli = true
				break
			if arg == "--platform=pc":
				resolved = Mode.PC
				found_cli = true
				break
	if not found_cli:
		# Explicit user override (used on Web or 2-in-1 touchscreen devices)
		var ov := _get_platform_override()
		if ov == "mobile":
			resolved = Mode.MOBILE
		elif ov == "pc":
			resolved = Mode.PC
		elif OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
			resolved = Mode.MOBILE
		elif OS.has_feature("web") and _is_web_mobile_browser():
			resolved = Mode.MOBILE
	_cached_mode = int(resolved)
	return resolved


static func is_mobile() -> bool:
	return resolve_mode() == Mode.MOBILE


static func is_pc() -> bool:
	return resolve_mode() == Mode.PC


static func is_web() -> bool:
	return OS.has_feature("web")


static func profile_name() -> String:
	if is_web():
		return "web_mobile" if is_mobile() else "web_pc"
	return "mobile" if is_mobile() else "pc"


static func get_safe_insets(viewport: Viewport = null) -> Dictionary:
	# Desktop PC always returns zero insets — 100% untouched layout!
	if not is_mobile():
		return {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}
	if DisplayServer.get_name() == "headless":
		return {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}

	var vp_size := viewport.get_visible_rect().size if viewport != null else Vector2(1280.0, 720.0)
	if vp_size.x < 1.0 or vp_size.y < 1.0:
		return {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}

	# 1. Web Mobile: read CSS env(safe-area-inset-*) bridged by web/mobile_shell.html
	if OS.has_feature("web"):
		var raw: Variant = JavaScriptBridge.eval("""(function(){
			try {
				if (window.__getBadmintonSafeInsets) {
					var o = window.__getBadmintonSafeInsets();
					return [o.left||0, o.right||0, o.top||0, o.bottom||0, window.innerWidth||1, window.innerHeight||1].join(',');
				}
			} catch (e) {}
			return '';
		})()""")
		var s := str(raw)
		if s != "":
			var parts := s.split(",")
			if parts.size() >= 6:
				var css_w := maxf(1.0, float(parts[4]))
				var css_h := maxf(1.0, float(parts[5]))
				var sx := vp_size.x / css_w
				var sy := vp_size.y / css_h
				return {
					"left": clampf(float(parts[0]) * sx, 0.0, 76.0),
					"right": clampf(float(parts[1]) * sx, 0.0, 76.0),
					"top": clampf(float(parts[2]) * sy, 0.0, 48.0),
					"bottom": clampf(float(parts[3]) * sy, 0.0, 48.0),
				}
		return {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}

	# 2. Native Android / iOS: query DisplayServer.get_display_safe_area()
	if OS.has_feature("android") or OS.has_feature("ios"):
		var win_sz := Vector2(DisplayServer.window_get_size())
		if win_sz.x < 1.0 or win_sz.y < 1.0:
			return {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}
		var safe: Rect2i = DisplayServer.get_display_safe_area()
		if safe.size.x <= 0 or safe.size.y <= 0:
			return {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}
		var sx := vp_size.x / win_sz.x
		var sy := vp_size.y / win_sz.y
		var l_px := maxf(0.0, float(safe.position.x))
		var t_px := maxf(0.0, float(safe.position.y))
		var r_px := maxf(0.0, win_sz.x - float(safe.position.x + safe.size.x))
		var b_px := maxf(0.0, win_sz.y - float(safe.position.y + safe.size.y))
		return {
			"left": clampf(l_px * sx, 0.0, 76.0),
			"right": clampf(r_px * sx, 0.0, 76.0),
			"top": clampf(t_px * sy, 0.0, 48.0),
			"bottom": clampf(b_px * sy, 0.0, 48.0),
		}

	return {"left": 0.0, "right": 0.0, "top": 0.0, "bottom": 0.0}
