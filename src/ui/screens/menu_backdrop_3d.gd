class_name MenuBackdrop3D
extends Node3D

# Grand sunlit 3D Badminton Arena showcasing the player's equipped Hero + Racket + Court!
const COURT_SCENE: PackedScene = preload("res://src/gameplay/court/court_arena.tscn")
const PLAYER_SCENE: PackedScene = preload("res://src/gameplay/player/player_unit.tscn")
const SHUTTLE_SCENE: PackedScene = preload("res://src/gameplay/shuttle/shuttlecock.tscn")

var _court: CourtArena
var _court_cache: Dictionary = {}
var _hero: PlayerUnit
var _hero_cache: Dictionary = {}
var _shuttle: Shuttlecock
var _camera: Camera3D
var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _mode: StringName = &"title"
var _time: float = 0.0
var _loaded_court_id: String = ""
var _loaded_outfit_id: String = ""
var _loaded_racket_id: String = ""
var _preload_started: bool = false
var _warmup_court_queue: Array[String] = []
var _warmup_hero_queue: Array[String] = []
var _warmup_cooldown: float = 0.45
static var _threaded_requested: Dictionary = {}


func _ready() -> void:
	_setup_env()
	_shuttle = SHUTTLE_SCENE.instantiate() as Shuttlecock
	add_child(_shuttle)
	_shuttle.configure(CatalogDB.physics, CatalogDB.get_racket(ProfileStore.get_equipped_racket_id()))

	_camera = Camera3D.new()
	_camera.fov = 44.0
	_camera.current = true
	add_child(_camera)
	UserSettings.settings_changed.connect(_on_settings_changed)
	refresh_loadout()
	_on_settings_changed()
	_kickoff_background_preloads()


func _kickoff_background_preloads() -> void:
	if _preload_started or DisplayServer.get_name() == "headless":
		return
	_preload_started = true
	# Queue all arena floor materials, anime panoramas, and hero textures onto Godot's background I/O thread (0ms main-thread stall!)
	for cid: String in CatalogDB.court_order:
		var ccfg := CatalogDB.get_court(cid)
		_req_threaded(str(ccfg.get("floor_material", "")))
		_req_threaded(str(ccfg.get("preview_texture", "")))
		_req_threaded(str(CourtArena.ARENA_BACKDROPS.get(cid, "")))
		if cid != _loaded_court_id:
			_warmup_court_queue.append(cid)
	for oid: String in CatalogDB.outfit_order:
		var ocfg := CatalogDB.get_outfit(oid)
		_req_threaded(str(ocfg.get("preview_texture", "")))
		var sk := HeroSkillDB.get_skill_for_outfit(oid)
		var hk := str(sk.get("hero_key", "yuna"))
		_req_threaded(str(sk.get("icon", "")))
		_req_threaded("res://assets/textures/face_%s.png" % hk)
		_req_threaded("res://assets/textures/face_%s_action.png" % hk)
		_req_threaded("res://assets/textures/jersey_%s.png" % hk)
		if _mode != &"arena" and oid != _loaded_outfit_id:
			_warmup_hero_queue.append(oid)
	for rid: String in CatalogDB.racket_order:
		var rcfg := CatalogDB.get_racket(rid)
		_req_threaded(str(rcfg.get("preview_texture", "")))
	for ep: String in HeroSkillDB.QUICK_EMOTE_ICONS:
		_req_threaded(ep)


static func _req_threaded(path: String) -> void:
	if path == "" or _threaded_requested.has(path):
		return
	if ResourceLoader.exists(path):
		_threaded_requested[path] = true
		ResourceLoader.load_threaded_request(path)


func _exit_tree() -> void:
	if UserSettings.settings_changed.is_connected(_on_settings_changed):
		UserSettings.settings_changed.disconnect(_on_settings_changed)


func _on_settings_changed() -> void:
	var smooth := UserSettings.is_smooth_graphics()
	for c_node in _court_cache.values():
		if is_instance_valid(c_node):
			(c_node as CourtArena).set_smooth_quality(smooth)
	if _world_env != null and _world_env.environment != null:
		_world_env.environment.glow_bloom = 0.10 if smooth else 0.16
	if _sun != null:
		_sun.shadow_enabled = not smooth
	var vp := get_viewport()
	if vp is SubViewport:
		(vp as SubViewport).msaa_3d = Viewport.MSAA_DISABLED if smooth else Viewport.MSAA_2X


func set_framing(mode: StringName) -> void:
	_mode = mode
	_snap_framing()


func _snap_framing() -> void:
	if _hero != null:
		_hero.visible = _mode != &"arena"
		if _mode == &"locker":
			_hero.position = Vector3(-1.15, 0.0, 2.55)
			_hero.rotation.y = PI + 0.24
		else:
			_hero.position = Vector3(1.22, 0.0, 2.45)
			_hero.rotation.y = PI - 0.24
	if _shuttle != null:
		_shuttle.visible = _mode != &"arena"
	if _camera != null:
		if _mode == &"locker":
			_camera.global_position = Vector3(0.05, 1.28, 5.85)
			_camera.look_at(Vector3(-0.32, 0.72, 2.55), Vector3.UP)
		elif _mode == &"arena":
			_camera.global_position = Vector3(0.0, 9.8, 14.8)
			_camera.look_at(Vector3(0.0, 0.4, -0.5), Vector3.UP)
		else:
			_camera.global_position = Vector3(-0.35, 1.62, 6.85)
			_camera.look_at(Vector3(0.50, 1.12, 0.90), Vector3.UP)


func _get_or_build_court(court_id: String) -> CourtArena:
	if _court_cache.has(court_id) and is_instance_valid(_court_cache[court_id]):
		return _court_cache[court_id] as CourtArena
	var arena := COURT_SCENE.instantiate() as CourtArena
	add_child(arena)
	var mode_data := CatalogDB.build_mode_data(&"1v1")
	var court_cfg := CatalogDB.get_court(court_id)
	arena.rebuild(mode_data, court_cfg, CatalogDB.physics)
	arena.set_smooth_quality(UserSettings.is_smooth_graphics())
	if str(court_cfg.get("id", "")) == "christmas_concert":
		arena.update_jumbotron(20, 26, "WINTER CHRISTMAS CONCERT", "★ MERRY CHRISTMAS ★", Color(1.0, 0.84, 0.28))
	_court_cache[court_id] = arena
	return arena


func _get_or_build_hero(outfit_id: String, racket_id: String) -> PlayerUnit:
	var key := "%s|%s" % [outfit_id, racket_id]
	if _hero_cache.has(key) and is_instance_valid(_hero_cache[key]):
		return _hero_cache[key] as PlayerUnit
	var outfit_cfg := CatalogDB.get_outfit(outfit_id)
	var racket_cfg := CatalogDB.get_racket(racket_id)
	var h := PLAYER_SCENE.instantiate() as PlayerUnit
	add_child(h)
	h.setup(0, 0, 0, false, CatalogDB.physics, outfit_cfg, racket_cfg)
	var sk := h.get_hero_skill_cfg()
	h.set_aura_state(0.32, sk["primary_color"] as Color)
	# Cap cache to 16 hero variants to keep menu RAM lean if player cycles every racket x hero combo
	if _hero_cache.size() >= 16:
		for old_k: String in _hero_cache.keys():
			if _hero_cache[old_k] != _hero:
				var old_n := _hero_cache[old_k] as Node
				_hero_cache.erase(old_k)
				if is_instance_valid(old_n):
					old_n.queue_free()
				break
	_hero_cache[key] = h
	return h


func refresh_loadout() -> void:
	_warmup_cooldown = maxf(_warmup_cooldown, 0.25)
	var court_id := ProfileStore.get_equipped_court_id()
	var racket_id := ProfileStore.get_equipped_racket_id()
	var outfit_id := ProfileStore.get_equipped_outfit_id()
	var racket_cfg := CatalogDB.get_racket(racket_id)

	if court_id != _loaded_court_id or _court == null:
		_loaded_court_id = court_id
		var court_cfg := CatalogDB.get_court(court_id)
		_apply_sky(str(court_cfg.get("id", "christmas_concert")), court_cfg)
		if _court != null and is_instance_valid(_court):
			_court.visible = false
		_court = _get_or_build_court(court_id)
		_court.visible = true

	_shuttle.apply_trail_color(racket_cfg)

	if _mode != &"arena" and (_hero == null or outfit_id != _loaded_outfit_id or racket_id != _loaded_racket_id):
		_loaded_outfit_id = outfit_id
		_loaded_racket_id = racket_id
		if _hero != null and is_instance_valid(_hero):
			_hero.visible = false
			_hero.set_process(false)
		_hero = _get_or_build_hero(outfit_id, racket_id)
		_hero.visible = true
		_hero.set_process(true)
	_snap_framing()
	if _hero != null and _shuttle != null:
		_shuttle.hold_at(_hero.position + Vector3(0.56, 1.12, 0.10))


func _setup_env() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.54, 0.94)
	sky_mat.sky_horizon_color = Color(0.76, 0.89, 0.98)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.90, 0.93, 0.98)
	env.ambient_light_energy = 0.44
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.84
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.06
	env.glow_intensity = 0.48
	env.glow_bloom = 0.14
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.86, 0.96)
	env.fog_density = 0.005
	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.97, 0.92)
	_sun.light_energy = 0.88
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.035
	_sun.rotation_degrees = Vector3(-46.0, 32.0, 0.0)
	add_child(_sun)


func _apply_sky(cid: String, court_cfg: Dictionary) -> void:
	var env := _world_env.environment
	var sm := env.sky.sky_material as ProceduralSkyMaterial
	if cid == "christmas_concert":
		sm.sky_top_color = Color(0.03, 0.06, 0.18)
		sm.sky_horizon_color = Color(0.14, 0.26, 0.46)
		env.fog_light_color = Color(0.11, 0.18, 0.34)
		env.fog_density = 0.0065
		env.glow_intensity = 0.68
		env.glow_bloom = 0.16 if not UserSettings.is_smooth_graphics() else 0.10
		_sun.light_color = Color(1.0, 0.94, 0.84)
	elif cid == "tokyo_night":
		sm.sky_top_color = Color(0.03, 0.05, 0.15)
		sm.sky_horizon_color = Color(0.14, 0.14, 0.38)
		env.fog_light_color = Color(0.10, 0.15, 0.34)
		env.fog_density = 0.0038
		env.glow_intensity = 0.65
		_sun.light_color = Color(0.86, 0.93, 1.0)
	elif cid == "kyoto_sakura":
		sm.sky_top_color = Color(0.32, 0.58, 0.90)
		sm.sky_horizon_color = Color(1.00, 0.86, 0.80)
		env.fog_light_color = Color(0.98, 0.86, 0.84)
		env.fog_density = 0.0024
		env.glow_intensity = 0.56
		_sun.light_color = Color(1.0, 0.95, 0.86)
	elif cid == "cyber_dome":
		sm.sky_top_color = Color(0.10, 0.14, 0.34)
		sm.sky_horizon_color = Color(0.34, 0.38, 0.62)
		env.fog_light_color = Color(0.18, 0.22, 0.42)
		env.fog_density = 0.0028
		env.glow_intensity = 0.64
		_sun.light_color = Color(0.84, 0.95, 1.0)
	elif cid == "sunset_beach":
		sm.sky_top_color = Color(0.20, 0.50, 0.92)
		sm.sky_horizon_color = Color(1.00, 0.72, 0.44)
		env.fog_light_color = Color(0.98, 0.80, 0.62)
		env.fog_density = 0.0055
		env.glow_intensity = 0.50
		_sun.light_color = Color(1.0, 0.90, 0.76)
	else:
		# Dark indoor stadium ceiling matching the unified clean indoor hall!
		sm.sky_top_color = Color(0.045, 0.065, 0.105)
		sm.sky_horizon_color = Color(0.085, 0.115, 0.165)
		env.fog_light_color = Color(0.075, 0.105, 0.155)
		env.fog_density = 0.0032
		env.glow_intensity = 0.40
		_sun.light_color = Color(1.0, 0.97, 0.92)
	env.ambient_light_energy = float(court_cfg.get("ambient_energy", 0.44))
	_sun.light_energy = float(court_cfg.get("sun_energy", 0.88))


func _process(delta: float) -> void:
	_time += delta
	# Staggered idle pre-warming (1 lightweight hero or court every ~0.22s once background thread finished loading!)
	if _warmup_cooldown > 0.0:
		_warmup_cooldown -= delta
	elif not _warmup_hero_queue.is_empty():
		var next_oid: String = _warmup_hero_queue[0]
		var r_id := _loaded_racket_id if _loaded_racket_id != "" else ProfileStore.get_equipped_racket_id()
		var key := "%s|%s" % [next_oid, r_id]
		_warmup_hero_queue.pop_front()
		if not _hero_cache.has(key):
			var h := _get_or_build_hero(next_oid, r_id)
			h.visible = false
			h.set_process(false)
			_warmup_cooldown = 0.12
	elif not _warmup_court_queue.is_empty():
		var next_cid: String = _warmup_court_queue[0]
		var bpath := str(CourtArena.ARENA_BACKDROPS.get(next_cid, ""))
		var ready := bpath == "" or ResourceLoader.load_threaded_get_status(bpath) != ResourceLoader.THREAD_LOAD_IN_PROGRESS
		if ready:
			_warmup_court_queue.pop_front()
			if not _court_cache.has(next_cid):
				var c := _get_or_build_court(next_cid)
				c.visible = false
				_warmup_cooldown = 0.22

	if _mode == &"arena":
		if _court != null:
			_court.step_arena(delta, Vector3(0.0, 1.5, 0.0), 0)
		var acam := Vector3(sin(_time * 0.22) * 1.1, 9.8, 14.8)
		_camera.global_position = _camera.global_position.lerp(acam, 1.0 - exp(-4.0 * delta))
		_camera.look_at(Vector3(0.0, 0.4, -0.5), Vector3.UP)
		return

	if _hero != null:
		if _mode == &"locker":
			_hero.position.x = lerpf(_hero.position.x, -1.15, 1.0 - exp(-8.0 * delta))
			_hero.rotation.y = PI + 0.24 + sin(_time * 0.65) * 0.24
		else:
			_hero.position.x = lerpf(_hero.position.x, 1.22, 1.0 - exp(-8.0 * delta))
			_hero.rotation.y = PI - 0.24 + sin(_time * 0.55) * 0.16

		var sp := _hero.position + Vector3(0.56, 1.12 + absf(sin(_time * 3.0)) * 0.26, 0.10)
		_shuttle.position = sp
		_shuttle.rotate_y(delta * 1.8)
		if _court != null:
			_court.step_arena(delta, sp, 1)

	var desired_cam := Vector3(0.05, 1.28, 5.85) if _mode == &"locker" else Vector3(-0.35 + sin(_time * 0.30) * 0.16, 1.62, 6.85)
	var desired_look := Vector3(-0.32, 0.72, 2.55) if _mode == &"locker" else Vector3(0.50, 1.12, 0.90)
	_camera.global_position = _camera.global_position.lerp(desired_cam, 1.0 - exp(-6.0 * delta))
	_camera.look_at(desired_look, Vector3.UP)
