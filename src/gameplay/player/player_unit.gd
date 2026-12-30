class_name PlayerUnit
extends Node3D

signal shuttle_struck(player: PlayerUnit, contact_pos: Vector3, new_velocity: Vector3, shot_kind: StringName, drag_scale: float, is_jump_smash: bool, skill_id: StringName, curve_accel_x: float, phantom_brake_time: float, phantom_brake_drag: float, is_perfect: bool, shot_tag: String, zigzag_flip_time: float, gravity_boost_time: float, gravity_boost_mult: float)
signal skill_triggered(player: PlayerUnit, skill_cfg: Dictionary, aim_world: Vector2, has_aim: bool)
signal slowmo_requested(scale: float, real_duration: float, zoom_punch: float)
signal jump_smash_launched(player: PlayerUnit, ground_pos: Vector3)
signal jumped(player: PlayerUnit, ground_pos: Vector3, smash_window: bool)
signal landed(player: PlayerUnit, ground_pos: Vector3)
signal lunged(player: PlayerUnit, ground_pos: Vector3, move_dir: Vector3)
signal dashed(player: PlayerUnit, ground_pos: Vector3, move_dir: Vector3)
signal swing_whiffed(player: PlayerUnit)
signal skill_blocked(player: PlayerUnit, reason: String)

const DEFAULT_CHARACTER_MODEL: PackedScene = preload("res://assets/models/characters/athlete_yuna.glb")
const CHAR_MODELS: Dictionary = {
	"res://assets/models/characters/athlete_yuna.glb": preload("res://assets/models/characters/athlete_yuna.glb"),
	"res://assets/models/characters/athlete_kai.glb": preload("res://assets/models/characters/athlete_kai.glb"),
	"res://assets/models/characters/athlete_hana.glb": preload("res://assets/models/characters/athlete_hana.glb"),
	"res://assets/models/characters/athlete_ren.glb": preload("res://assets/models/characters/athlete_ren.glb"),
	"res://assets/models/characters/athlete_yuki.glb": preload("res://assets/models/characters/athlete_yuki.glb"),
	"res://assets/models/characters/athlete_raiden.glb": preload("res://assets/models/characters/athlete_raiden.glb"),
	"res://assets/models/characters/athlete_mei.glb": preload("res://assets/models/characters/athlete_mei.glb"),
	"res://assets/models/characters/athlete_jin.glb": preload("res://assets/models/characters/athlete_jin.glb"),
	"res://assets/models/characters/athlete_sora.glb": preload("res://assets/models/characters/athlete_sora.glb"),
	"res://assets/models/characters/athlete_kuro.glb": preload("res://assets/models/characters/athlete_kuro.glb"),
}
static var _tex_cache: Dictionary = {}
static var _racket_scene_cache: Dictionary = {}
const RACKET_MODEL: PackedScene = preload("res://assets/models/rackets/racket_pro.glb")
const RACKET_STRINGS_TEX: Texture2D = preload("res://assets/textures/racket_strings.png")
const CHIBI_TOON_SHADER: Shader = preload("res://assets/shaders/chibi_toon.gdshader")
const INK_OUTLINE_SHADER: Shader = preload("res://assets/shaders/ink_outline.gdshader")
const CHIBI_SPRITE_SHADER: Shader = preload("res://assets/shaders/chibi_sprite_25d.gdshader")
const SAIYAN_AURA_SHADER: Shader = preload("res://assets/shaders/saiyan_aura.gdshader")
const RACKET_GLOW_SHADER: Shader = preload("res://assets/shaders/racket_glow.gdshader")
const USE_25D_SPRITE: bool = false

const CHARACTER_SCALE: float = 1.06
const DOUBLES_CHAR_SCALE_MULT: float = 0.86
const DOUBLES_MOVE_MULT: float = 0.87
const DOUBLES_DASH_SPEED: float = 10.6
const DOUBLES_DASH_OD_SPEED: float = 12.4
const DOUBLES_REACH_XZ: float = 1.42
const DOUBLES_LUNGE_MAX_XZ: float = 1.66
const DOUBLES_MAX_LUNGE_SPEED: float = 7.2

# Realistic physical racket reach + swept multi-frame active contact window (fair, grounded, readable!)
const PHYSICAL_REACH_XZ: float = 1.48
const PHYSICAL_REACH_Y: float = 1.74
const LUNGE_MAX_XZ: float = 1.82
const SKILL_TRIGGER_XZ: float = 3.65
const MAX_LUNGE_SPEED: float = 8.2

const SWING_WINDUP_NORMAL: float = 0.088
const SWING_WINDUP_SMASH: float = 0.135
const SWING_ACTIVE_NORMAL: float = 0.105
const SWING_ACTIVE_AIR: float = 0.135
const SERVE_TOSS_DURATION: float = 0.20
const SWING_FOLLOW_DURATION: float = 0.34

# Balanced fair base physical stats across all 4 heroes; each hero brings a unique signature Ultimate Skill!
var player_id: int = 0
var team: int = 0
var role_index: int = 0
var is_human: bool = false
var is_local_viewer: bool = false
var _doubles_mode: bool = false
var _char_scale_mult: float = 1.0
var outfit_id: String = "blaze_red"
var skill_ready: bool = false
var focus_boost_active: bool = false

var vel_xz: Vector2 = Vector2.ZERO
var vel_y: float = 0.0
var is_grounded: bool = true
var hit_cooldown: float = 0.0
var dash_cooldown: float = 0.0
var stamina: float = 100.0
var stamina_exhausted: bool = false

var _physics: BadmintonPhysics

# Exact Multi-Phase Swing State Machine:
# NONE -> SERVE_TOSS / WINDUP -> ACTIVE_SWEEP (continuous swept hitbox!) -> FOLLOW
# Plus SKILL_CHARGE & SKILL_WINDUP for dramatic anime Ultimate Cut-in!
enum SwingState { NONE, SERVE_TOSS, WINDUP, ACTIVE_SWEEP, FOLLOW, SKILL_CHARGE, SKILL_WINDUP }
var _swing_state: SwingState = SwingState.NONE
var _swing_elapsed: float = 0.0
var _swing_windup_dur: float = SWING_WINDUP_NORMAL
var _swing_active_dur: float = SWING_ACTIVE_NORMAL
var _swing_kind: StringName = &"clear"
var _swing_aim_world: Vector2 = Vector2(0.0, -4.0)
var _swing_has_aim: bool = false
var _swing_is_jump_smash: bool = false
var _swing_backhand: bool = false
var _swing_is_low: bool = false
var _swing_is_lunge: bool = false
var _swing_skill_id: StringName = &""
var _swing_serve_style: StringName = &"clear"
var _contact_local_target: Vector3 = Vector3(0.32, 0.92, -0.42)

# Responsive Input Buffers & Ground Charge-and-Release Jump State
const JUMP_FAKE_THRESHOLD: float = 0.14
const JUMP_CHARGE_MAX: float = 0.45
const JUMP_CHARGE_AUTO_RELEASE: float = 1.25
var _jump_buffer: float = 0.0
var _jump_cooldown: float = 0.0
var _jump_charging: bool = false
var _jump_charge_time: float = 0.0
var _jump_charge_hold_total: float = 0.0
var _prev_jump_held: bool = false
var _jump_was_fake: bool = false
var _jump_auto_leap: bool = false
var _jump_peak_y: float = 0.0
var _landing_slow_timer: float = 0.0
var _stamina_regen_delay: float = 0.0
var _spam_heat: float = 0.0
var _spam_decay_timer: float = 0.0
var _shot_buffer_timer: float = 0.0
var _shot_buffer_kind: StringName = &""
var _shot_buffer_aim: Vector2 = Vector2(0.0, -4.0)
var _shot_buffer_has_aim: bool = false
var _shot_buffer_is_skill: bool = false
var _skill_hint_cd: float = 0.0

# Smooth athletic dash, lunge, landing squash & point celebration emote
var _dash_timer: float = 0.0
var _dash_vel: Vector2 = Vector2.ZERO
var _chill_timer: float = 0.0
var _overdrive_timer: float = 0.0
var _dash_locked_timer: float = 0.0
var _time_slow_timer: float = 0.0
var _haste_timer: float = 0.0
var _external_push_xz: Vector2 = Vector2.ZERO
var last_blink_origin: Vector3 = Vector3.ZERO
var _lunge_timer: float = 0.0
var _lunge_vel: Vector2 = Vector2.ZERO
var _skill_windup_prog: float = 0.0
var _last_contact_d_flat: float = 0.0
var _last_contact_dy: float = 0.0
var _last_contact_along_fwd: float = 0.0
var _last_contact_timing_err: float = 0.0
var remote_lag_comp_sec: float = 0.0
var _use_lag_comp_pos: bool = false
var _lag_comp_contact_pos: Vector3 = Vector3.ZERO
var _land_squash: float = 0.0
var _takeoff_stretch: float = 0.0
var _prev_vel_xz: Vector2 = Vector2.ZERO
var _accel_bank: Vector2 = Vector2.ZERO
var _emote_state: int = 0 # 0 = none, 1 = celebrate win, -1 = slump loss
var _emote_time: float = 0.0
var _gaze_world_target: Vector3 = Vector3(0.0, 1.5, 0.0)
var _has_gaze_target: bool = false

var _visual_root: Node3D
var _chibi_rig: Node3D
var _head_pivot: Node3D
var _torso_pivot: Node3D
var _l_hand: Node3D
var _r_hand: Node3D
var _l_leg: Node3D
var _r_leg: Node3D
var _racket_mount: Node3D
var _skeleton: Skeleton3D
var _b_pelvis: int = -1
var _b_chest: int = -1
var _b_head: int = -1
var _b_lu_arm: int = -1
var _b_l_fore: int = -1
var _b_l_hand: int = -1
var _b_ru_arm: int = -1
var _b_r_fore: int = -1
var _b_r_hand: int = -1
var _b_l_thigh: int = -1
var _b_l_shin: int = -1
var _b_r_thigh: int = -1
var _b_r_shin: int = -1
var _pelvis_rest_pos: Vector3 = Vector3(0.0, 0.36, 0.0)
var _face_overlay_mesh: MeshInstance3D
var _face_overlay_mat: StandardMaterial3D
var _mood_icon_sprite: Sprite3D
var _blink_timer: float = 2.6
var _blink_remain: float = 0.0
var _cur_expr_key: String = ""
var _cur_mood_key: String = ""
var _anim_player: AnimationPlayer
var _cur_anim_clip: String = ""
var _saiyan_aura_root: Node3D
var _saiyan_outer_mat: ShaderMaterial
var _saiyan_inner_mat: ShaderMaterial
var _saiyan_sparks: Array[MeshInstance3D] = []
var _saiyan_bolts: Array[MeshInstance3D] = []
var _saiyan_level: float = 0.0

var _toon_mats: Array[ShaderMaterial] = []
var _pbr_mats: Array[StandardMaterial3D] = []
var _face_mat: ShaderMaterial
var _face_tex_normal: Texture2D
var _face_tex_action: Texture2D
var _face_tex_blink: Texture2D
var _showing_face_mode: int = 0 # 0=normal, 1=action, 2=blink
var _use_25d_chibi: bool = false
var _sprite_pivot: Node3D
var _sprite_mesh: MeshInstance3D
var _sprite_mat: ShaderMaterial
var _sprite_tex_front: Texture2D
var _sprite_tex_back: Texture2D
var _showing_back_sprite: bool = false
var _anim_time: float = 0.0
var _in_match_sim: bool = false
var _aura_strength: float = 0.0
var _aura_color: Color = Color(1.0, 0.55, 0.14)

var _shadow_disc: MeshInstance3D
var _selection_ring: Node3D
var _sel_ring_mat: StandardMaterial3D
var _local_marker: Node3D
var _skill_ready_ring: MeshInstance3D
var _skill_ready_ring_mat: StandardMaterial3D
var _smash_cue_ring: MeshInstance3D
var _stamina_warn_ring: MeshInstance3D
var _stamina_warn_mat: StandardMaterial3D
var _jump_charge_root: Node3D
var _jump_charge_fill: MeshInstance3D
var _jump_charge_fill_mat: StandardMaterial3D
var _aim_reticle: Node3D
var _aim_reticle_mat: StandardMaterial3D
var _emote_sprite: Sprite3D
var _emote_pop_timer: float = 0.0
var _emote_pop_max: float = 2.35


func _eff_char_scale() -> float:
	return CHARACTER_SCALE * _char_scale_mult


func configure_match_visuals(is_doubles: bool, local_viewer: bool, is_same_team_as_viewer: bool) -> void:
	_doubles_mode = is_doubles
	is_local_viewer = local_viewer
	_char_scale_mult = DOUBLES_CHAR_SCALE_MULT if is_doubles else 1.0

	if _chibi_rig != null:
		_chibi_rig.scale = Vector3.ONE * _eff_char_scale()
	if _shadow_disc != null:
		var sh_sc := clampf(1.0 - global_position.y * 0.14, 0.45, 1.0) * _char_scale_mult
		_shadow_disc.scale = Vector3(sh_sc, 1.0, sh_sc)

	if _selection_ring != null and _sel_ring_mat != null:
		if is_doubles:
			if local_viewer:
				_sel_ring_mat.albedo_color = Color(1.0, 0.88, 0.16, 0.98)
				_selection_ring.scale = Vector3(0.95, 1.0, 0.95)
			elif is_same_team_as_viewer:
				_sel_ring_mat.albedo_color = Color(0.24, 0.72, 1.0, 0.62)
				_selection_ring.scale = Vector3(0.78, 1.0, 0.78)
			else:
				_sel_ring_mat.albedo_color = Color(0.98, 0.36, 0.56, 0.68)
				_selection_ring.scale = Vector3(0.78, 1.0, 0.78)
		else:
			var ring_col := Color(0.20, 0.90, 1.0, 0.96) if local_viewer else (Color(0.24, 0.66, 1.0, 0.84) if is_same_team_as_viewer else Color(0.98, 0.36, 0.56, 0.88))
			_sel_ring_mat.albedo_color = ring_col
			_selection_ring.scale = Vector3.ONE

	if _local_marker != null:
		_local_marker.visible = is_doubles and local_viewer
		_local_marker.position.y = 1.92 * _char_scale_mult


func _step_local_marker() -> void:
	if _local_marker == null:
		return
	var show_m := _doubles_mode and is_local_viewer
	_local_marker.visible = show_m
	if show_m:
		_local_marker.position.y = 1.92 * _char_scale_mult + sin(_anim_time * 5.2) * 0.065
		_local_marker.rotation.y = _anim_time * 1.8


func is_swing_backhand() -> bool:
	return _swing_backhand


func get_racket_head_world_pos() -> Vector3:
	if _racket_mount != null and _racket_mount.is_inside_tree():
		return _racket_mount.to_global(Vector3(0.0, 0.60, 0.0))
	return global_position + Vector3(0.0, 1.25, 0.0)


func get_hero_skill_cfg() -> Dictionary:
	return HeroSkillDB.get_skill_for_outfit(outfit_id)


func set_aura_state(strength: float, color: Color) -> void:
	_aura_strength = strength
	_aura_color = color
	for m: ShaderMaterial in _toon_mats:
		if m != null:
			m.set_shader_parameter("aura_strength", strength)
			m.set_shader_parameter("aura_color", color)
	for pm: StandardMaterial3D in _pbr_mats:
		if pm != null:
			pm.emission_enabled = strength > 0.01
			pm.emission = color
			pm.emission_energy_multiplier = strength * 0.65


func set_point_emote(won: bool) -> void:
	_emote_state = 1 if won else -1
	_emote_time = 0.0


func show_overhead_emote(tex_path: String) -> void:
	var tex := _load_tex_cached(tex_path)
	if tex == null:
		return
	if _emote_sprite == null:
		_emote_sprite = Sprite3D.new()
		_emote_sprite.name = "OverheadEmoteSticker"
		_emote_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_emote_sprite.shaded = false
		_emote_sprite.pixel_size = 0.0052
		_emote_sprite.render_priority = 8
		_emote_sprite.position = Vector3(0.0, 2.15, 0.0)
		add_child(_emote_sprite)
	_emote_sprite.texture = tex
	_emote_sprite.visible = true
	_emote_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_emote_sprite.scale = Vector3.ONE * 0.2
	_emote_pop_timer = _emote_pop_max


func _step_overhead_emote(dt: float) -> void:
	if _emote_sprite == null or not _emote_sprite.visible:
		return
	_emote_pop_timer -= dt
	if _emote_pop_timer <= 0.0:
		_emote_sprite.visible = false
		return
	var elapsed := _emote_pop_max - _emote_pop_timer
	# Elastic spring pop-in + gentle float bob + clean fade-out
	var pop_sc := 1.0
	if elapsed < 0.16:
		var u := elapsed / 0.16
		pop_sc = lerpf(0.25, 1.16, 1.0 - pow(1.0 - u, 3.0))
	elif elapsed < 0.28:
		var u2 := (elapsed - 0.16) / 0.12
		pop_sc = lerpf(1.16, 1.0, u2)
	_emote_sprite.scale = Vector3.ONE * pop_sc
	_emote_sprite.position.y = 2.12 + sin(elapsed * 5.2) * 0.08
	_emote_sprite.modulate.a = clampf(_emote_pop_timer * 2.4, 0.0, 1.0)


func setup(p_id: int, p_team: int, p_role: int, human: bool, p_physics: BadmintonPhysics, outfit_cfg: Dictionary, racket_cfg: Dictionary) -> void:
	player_id = p_id
	team = p_team
	role_index = p_role
	is_human = human
	is_local_viewer = human
	_physics = p_physics
	outfit_id = str(outfit_cfg.get("id", "blaze_red"))
	_build_visuals(outfit_cfg, racket_cfg)


func _process(delta: float) -> void:
	_step_overhead_emote(delta)
	if _chibi_rig != null and not _in_match_sim:
		_anim_time += delta
		_animate_chibi(delta, Vector2.ZERO, true)


func set_chill_slow(duration: float) -> void:
	_chill_timer = maxf(_chill_timer, duration)


func set_overdrive(duration: float) -> void:
	_overdrive_timer = maxf(_overdrive_timer, duration)
	set_aura_state(1.45, Color(1.0, 0.84, 0.16))


func is_overdrive_active() -> bool:
	return _overdrive_timer > 0.0


func set_dash_locked(duration: float) -> void:
	_dash_locked_timer = maxf(_dash_locked_timer, duration)


func set_time_slow(duration: float) -> void:
	_time_slow_timer = maxf(_time_slow_timer, duration)


func set_haste(duration: float) -> void:
	_haste_timer = maxf(_haste_timer, duration)


func apply_external_push(push_vel_xz: Vector2) -> void:
	_external_push_xz = push_vel_xz


func clear_combat_statuses() -> void:
	_chill_timer = 0.0
	_overdrive_timer = 0.0
	_dash_locked_timer = 0.0
	_time_slow_timer = 0.0
	_haste_timer = 0.0
	_external_push_xz = Vector2.ZERO
	var oa := get_node_or_null("DragonOverdriveAura")
	if oa != null:
		oa.queue_free()
	var pw := get_node_or_null("PhoenixWings3D")
	if pw != null:
		pw.queue_free()


static func _load_tex_cached(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var st := ResourceLoader.load_threaded_get_status(path)
	var tex: Texture2D = (ResourceLoader.load_threaded_get(path) if st == ResourceLoader.THREAD_LOAD_LOADED else load(path)) as Texture2D
	_tex_cache[path] = tex
	return tex


func _hero_key() -> String:
	var sk := get_hero_skill_cfg()
	return str(sk.get("hero_key", "yuna"))


func _build_visuals(outfit_cfg: Dictionary, racket_cfg: Dictionary) -> void:
	if _visual_root != null:
		_visual_root.queue_free()
	_toon_mats.clear()
	_pbr_mats.clear()

	_visual_root = Node3D.new()
	_visual_root.name = "CharacterRigRoot"
	add_child(_visual_root)

	var hk := _hero_key()
	var sk := get_hero_skill_cfg()
	_aura_color = sk["primary_color"] as Color

	var spr_front_path := "res://assets/textures/sprites/chibi_%s_front.png" % hk
	var spr_back_path := "res://assets/textures/sprites/chibi_%s_back.png" % hk
	_sprite_tex_front = _load_tex_cached(spr_front_path) if (USE_25D_SPRITE and ResourceLoader.exists(spr_front_path)) else null
	_sprite_tex_back = _load_tex_cached(spr_back_path) if (USE_25D_SPRITE and ResourceLoader.exists(spr_back_path)) else _sprite_tex_front
	_use_25d_chibi = USE_25D_SPRITE and _sprite_tex_front != null
	_sprite_pivot = null
	_sprite_mesh = null
	_sprite_mat = null
	_showing_back_sprite = false

	if _use_25d_chibi:
		_chibi_rig = Node3D.new()
		_chibi_rig.name = "ChibiAthlete25D"
		_chibi_rig.scale = Vector3.ONE * _eff_char_scale()
		_visual_root.add_child(_chibi_rig)

		_sprite_pivot = Node3D.new()
		_sprite_pivot.name = "ChibiSpritePivot"
		_chibi_rig.add_child(_sprite_pivot)

		var qm := QuadMesh.new()
		qm.size = Vector2(1.56, 1.56)
		_sprite_mat = ShaderMaterial.new()
		_sprite_mat.shader = CHIBI_SPRITE_SHADER
		_sprite_mat.set_shader_parameter("sprite_tex", _sprite_tex_front)
		_sprite_mat.set_shader_parameter("tint_color", Color(1.0, 1.0, 1.0, 1.0))
		_sprite_mat.set_shader_parameter("aura_color", _aura_color)
		_sprite_mat.set_shader_parameter("aura_strength", 0.0)
		_toon_mats.append(_sprite_mat)

		_sprite_mesh = MeshInstance3D.new()
		_sprite_mesh.name = "ChibiSpriteQuad"
		_sprite_mesh.mesh = qm
		_sprite_mesh.material_override = _sprite_mat
		_sprite_mesh.position = Vector3(0.0, 0.78, 0.0)
		_sprite_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sprite_pivot.add_child(_sprite_mesh)

		_head_pivot = null
		_torso_pivot = null
		_l_hand = null
		_l_leg = null
		_r_leg = null
		_r_hand = Node3D.new()
		_r_hand.name = "RightHandPivot"
		_r_hand.position = Vector3(0.38, 0.58, -0.06)
		_chibi_rig.add_child(_r_hand)
	else:
		var preferred_path := "res://assets/models/characters/athlete_%s.glb" % hk
		var model_path := preferred_path if (CHAR_MODELS.has(preferred_path) or ResourceLoader.exists(preferred_path)) else str(outfit_cfg.get("model_path", "res://assets/models/characters/athlete_yuna.glb"))
		var model_scene: PackedScene = CHAR_MODELS.get(model_path, null) as PackedScene
		if model_scene == null:
			model_scene = load(model_path) as PackedScene if ResourceLoader.exists(model_path) else DEFAULT_CHARACTER_MODEL
		_chibi_rig = model_scene.instantiate() as Node3D
		_chibi_rig.name = "ChibiAthlete"
		_chibi_rig.scale = Vector3.ONE * _eff_char_scale()
		_visual_root.add_child(_chibi_rig)

		_skeleton = _find_skeleton(_chibi_rig)
		_anim_player = _find_anim_player(_chibi_rig)
		_cur_anim_clip = ""
		if _anim_player != null:
			# Hunter-Saga Blender GLBs export facing -Z (Godot forward) natively!
			_chibi_rig.rotation.y = 0.0
			# Ensure looping clips loop seamlessly in Godot!
			for loop_name: String in ["Idle", "Run", "Jump", "Victory", "Defeat"]:
				if _anim_player.has_animation(loop_name):
					var anim_res := _anim_player.get_animation(loop_name)
					if anim_res != null:
						anim_res.loop_mode = Animation.LOOP_LINEAR
		_b_pelvis = _skeleton.find_bone("Pelvis") if _skeleton != null else -1
		_b_chest = _skeleton.find_bone("Chest") if _skeleton != null else -1
		_b_head = _skeleton.find_bone("Head") if _skeleton != null else -1
		_b_lu_arm = _skeleton.find_bone("LeftUpperArm") if _skeleton != null else -1
		_b_l_fore = _skeleton.find_bone("LeftForearm") if _skeleton != null else -1
		_b_l_hand = _skeleton.find_bone("LeftHand") if _skeleton != null else -1
		_b_ru_arm = _skeleton.find_bone("RightUpperArm") if _skeleton != null else -1
		_b_r_fore = _skeleton.find_bone("RightForearm") if _skeleton != null else -1
		_b_r_hand = _skeleton.find_bone("RightHand") if _skeleton != null else -1
		_b_l_thigh = _skeleton.find_bone("LeftThigh") if _skeleton != null else -1
		_b_l_shin = _skeleton.find_bone("LeftShin") if _skeleton != null else -1
		_b_r_thigh = _skeleton.find_bone("RightThigh") if _skeleton != null else -1
		_b_r_shin = _skeleton.find_bone("RightShin") if _skeleton != null else -1
		if _skeleton != null and _b_pelvis >= 0:
			_pelvis_rest_pos = _skeleton.get_bone_rest(_b_pelvis).origin

		_head_pivot = _find_node(_chibi_rig, "HeadPivot") as Node3D
		_torso_pivot = _find_node(_chibi_rig, "TorsoPivot") as Node3D
		_l_hand = _find_node(_chibi_rig, "LeftHandPivot") as Node3D
		_r_hand = _find_node(_chibi_rig, "RightHandPivot") as Node3D
		_l_leg = _find_node(_chibi_rig, "LeftLegPivot") as Node3D
		_r_leg = _find_node(_chibi_rig, "RightLegPivot") as Node3D
		_face_overlay_mesh = null
		_face_overlay_mat = null
		_mood_icon_sprite = null
		_cur_expr_key = ""
		_cur_mood_key = ""

		if _skeleton != null and _b_r_hand >= 0 and _r_hand == null:
			# Palm-anchored 3D racket socket directly inside the character's clenched Right Fist!
			var ba := BoneAttachment3D.new()
			ba.name = "RightHandAttachment"
			ba.bone_name = "RightHand"
			_skeleton.add_child(ba)
			_r_hand = Node3D.new()
			_r_hand.name = "RightPalmSocket"
			_r_hand.position = Vector3(0.0, 0.042, 0.0)
			ba.add_child(_r_hand)

		if _skeleton != null and _b_head >= 0:
			# Live Anime Auto-Blink / Expression Overlay + Floating Mood Icon attached to Head bone!
			var hba := BoneAttachment3D.new()
			hba.name = "HeadExpressionAttachment"
			hba.bone_name = "Head"
			_skeleton.add_child(hba)

			var fq := QuadMesh.new()
			fq.size = Vector2(0.46, 0.34)
			_face_overlay_mat = StandardMaterial3D.new()
			_face_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_face_overlay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_face_overlay_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_face_overlay_mat.render_priority = 3
			_face_overlay_mesh = MeshInstance3D.new()
			_face_overlay_mesh.name = "FaceExpressionOverlay"
			_face_overlay_mesh.mesh = fq
			_face_overlay_mesh.material_override = _face_overlay_mat
			_face_overlay_mesh.position = Vector3(0.0, 0.25, -0.265)
			_face_overlay_mesh.rotation = Vector3(0.0, PI, 0.0)
			_face_overlay_mesh.visible = false
			_face_overlay_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hba.add_child(_face_overlay_mesh)

			_mood_icon_sprite = Sprite3D.new()
			_mood_icon_sprite.name = "AnimeMoodIcon"
			_mood_icon_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_mood_icon_sprite.shaded = false
			_mood_icon_sprite.pixel_size = 0.0014
			_mood_icon_sprite.render_priority = 5
			_mood_icon_sprite.position = Vector3(0.32, 0.48, -0.04)
			_mood_icon_sprite.visible = false
			hba.add_child(_mood_icon_sprite)

		var face_n := "res://assets/textures/face_%s.png" % hk
		var face_a := "res://assets/textures/face_%s_action.png" % hk
		var face_b := "res://assets/textures/face_%s_blink.png" % hk
		var jersey_p := "res://assets/textures/jersey_%s.png" % hk
		_face_tex_normal = _load_tex_cached(face_n)
		_face_tex_action = _load_tex_cached(face_a)
		_face_tex_blink = _load_tex_cached(face_b)
		if _face_tex_action == null:
			_face_tex_action = _face_tex_normal
		if _face_tex_blink == null:
			_face_tex_blink = _face_tex_normal
		var jersey_tex: Texture2D = _load_tex_cached(jersey_p)

		_apply_chibi_materials(_chibi_rig, jersey_tex, sk["rim_color"] as Color, sk)
		_attach_hero_accessory(sk)

	if _r_hand != null:
		_racket_mount = Node3D.new()
		_racket_mount.name = "RacketMount"
		_racket_mount.position = Vector3(0.01, -0.02, -0.04) if _skeleton != null else Vector3(0.02, 0.03, -0.04)
		_r_hand.add_child(_racket_mount)

		var r_path := str(racket_cfg.get("model_path", "res://assets/models/rackets/racket_pro.glb"))
		var r_scene: PackedScene = _racket_scene_cache.get(r_path, null) as PackedScene
		if r_scene == null:
			r_scene = load(r_path) as PackedScene if ResourceLoader.exists(r_path) else RACKET_MODEL
			if r_scene == null:
				r_scene = RACKET_MODEL
			_racket_scene_cache[r_path] = r_scene
		var racket := r_scene.instantiate() as Node3D
		racket.scale = Vector3.ONE * 0.98
		_racket_mount.add_child(racket)
		_apply_racket_materials(racket, racket_cfg)

	_build_saiyan_aura(sk)

	_animate_chibi(1.0, Vector2.ZERO, true)

	var sh_cyl := CylinderMesh.new()
	sh_cyl.top_radius = 0.42
	sh_cyl.bottom_radius = 0.42
	sh_cyl.height = 0.008
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_color = Color(0.05, 0.08, 0.14, 0.38)
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_disc = MeshInstance3D.new()
	_shadow_disc.mesh = sh_cyl
	_shadow_disc.material_override = sh_mat
	_shadow_disc.position = Vector3(0.0, 0.015, 0.0)
	add_child(_shadow_disc)

	_selection_ring = Node3D.new()
	_selection_ring.position = Vector3(0.0, 0.022, 0.0)
	add_child(_selection_ring)
	var ring_col := Color(0.20, 0.90, 1.0, 0.96) if is_human else (Color(0.24, 0.66, 1.0, 0.84) if team == 0 else Color(0.98, 0.36, 0.56, 0.88))

	var ink_t := TorusMesh.new()
	ink_t.inner_radius = 0.41
	ink_t.outer_radius = 0.55
	var ink_m := StandardMaterial3D.new()
	ink_m.albedo_color = Color(0.07, 0.08, 0.11, 0.92)
	ink_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ink_i := MeshInstance3D.new()
	ink_i.mesh = ink_t
	ink_i.material_override = ink_m
	ink_i.scale = Vector3(1.0, 0.10, 1.0)
	_selection_ring.add_child(ink_i)

	var sel_t := TorusMesh.new()
	sel_t.inner_radius = 0.44
	sel_t.outer_radius = 0.52
	var sel_m := StandardMaterial3D.new()
	sel_m.albedo_color = ring_col
	sel_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sel_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sel_ring_mat = sel_m
	var sel_i := MeshInstance3D.new()
	sel_i.mesh = sel_t
	sel_i.material_override = sel_m
	sel_i.scale = Vector3(1.0, 0.14, 1.0)
	sel_i.position.y = 0.004
	_selection_ring.add_child(sel_i)

	# Sleek floating golden downward pointer above local player's head in 2v2 Doubles (zero text clutter!)
	if _local_marker != null:
		_local_marker.queue_free()
	_local_marker = Node3D.new()
	_local_marker.name = "LocalDoublesMarker"
	_local_marker.position = Vector3(0.0, 1.92 * _char_scale_mult, 0.0)
	_local_marker.visible = false
	add_child(_local_marker)

	var mk_cone := CylinderMesh.new()
	mk_cone.top_radius = 0.15
	mk_cone.bottom_radius = 0.005
	mk_cone.height = 0.24
	mk_cone.radial_segments = 4
	var mk_ink_m := StandardMaterial3D.new()
	mk_ink_m.albedo_color = Color(0.06, 0.07, 0.11, 0.94)
	mk_ink_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mk_ink := MeshInstance3D.new()
	mk_ink.mesh = mk_cone
	mk_ink.material_override = mk_ink_m
	mk_ink.scale = Vector3(1.24, 1.18, 1.24)
	mk_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_local_marker.add_child(mk_ink)

	var mk_fill_m := StandardMaterial3D.new()
	mk_fill_m.albedo_color = Color(1.0, 0.88, 0.16, 1.0)
	mk_fill_m.emission_enabled = true
	mk_fill_m.emission = Color(1.0, 0.82, 0.12)
	mk_fill_m.emission_energy_multiplier = 1.45
	mk_fill_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mk_fill := MeshInstance3D.new()
	mk_fill.mesh = mk_cone
	mk_fill.material_override = mk_fill_m
	mk_fill.position.y = 0.015
	mk_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_local_marker.add_child(mk_fill)

	# Orbiting glowing Ultimate Skill Ready ring around athlete's feet!
	var skr_t := TorusMesh.new()
	skr_t.inner_radius = 0.60
	skr_t.outer_radius = 0.68
	skr_t.rings = 32
	_skill_ready_ring_mat = StandardMaterial3D.new()
	_skill_ready_ring_mat.albedo_color = Color(_aura_color.r * 1.9, _aura_color.g * 1.9, _aura_color.b * 1.9, 0.88)
	_skill_ready_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_skill_ready_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_skill_ready_ring = MeshInstance3D.new()
	_skill_ready_ring.mesh = skr_t
	_skill_ready_ring.material_override = _skill_ready_ring_mat
	_skill_ready_ring.scale = Vector3(1.0, 0.14, 1.0)
	_skill_ready_ring.position = Vector3(0.0, 0.030, 0.0)
	_skill_ready_ring.visible = false
	add_child(_skill_ready_ring)

	# Subtle pulsing golden Jump-Smash readiness cue around human player!
	if is_human:
		var cue_t := TorusMesh.new()
		cue_t.inner_radius = 0.54
		cue_t.outer_radius = 0.59
		cue_t.rings = 28
		var cue_m := StandardMaterial3D.new()
		cue_m.albedo_color = Color(1.7, 1.1, 0.25, 0.82)
		cue_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cue_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_smash_cue_ring = MeshInstance3D.new()
		_smash_cue_ring.mesh = cue_t
		_smash_cue_ring.material_override = cue_m
		_smash_cue_ring.scale = Vector3(1.0, 0.12, 1.0)
		_smash_cue_ring.position = Vector3(0.0, 0.026, 0.0)
		_smash_cue_ring.visible = false
		add_child(_smash_cue_ring)

		# Subtle world-space low-stamina warning ring (ONLY visible when local player drops < 35% stamina!)
		var st_t := TorusMesh.new()
		st_t.inner_radius = 0.57
		st_t.outer_radius = 0.62
		st_t.rings = 28
		_stamina_warn_mat = StandardMaterial3D.new()
		_stamina_warn_mat.albedo_color = Color(1.0, 0.72, 0.16, 0.85)
		_stamina_warn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_stamina_warn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_stamina_warn_ring = MeshInstance3D.new()
		_stamina_warn_ring.mesh = st_t
		_stamina_warn_ring.material_override = _stamina_warn_mat
		_stamina_warn_ring.scale = Vector3(1.0, 0.12, 1.0)
		_stamina_warn_ring.position = Vector3(0.0, 0.024, 0.0)
		_stamina_warn_ring.visible = false
		add_child(_stamina_warn_ring)

		# Sleek 3D Ground Jump-Charge Power Bar right under local player's feet (visible ONLY while holding Space!)
		_jump_charge_root = Node3D.new()
		_jump_charge_root.position = Vector3(0.0, 0.045, 0.72 if team == 0 else -0.72)
		_jump_charge_root.visible = false
		add_child(_jump_charge_root)

		var bg_box := BoxMesh.new()
		bg_box.size = Vector3(1.18, 0.025, 0.16)
		var bg_mat := StandardMaterial3D.new()
		bg_mat.albedo_color = Color(0.05, 0.08, 0.14, 0.90)
		bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var bg_inst := MeshInstance3D.new()
		bg_inst.mesh = bg_box
		bg_inst.material_override = bg_mat
		bg_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_jump_charge_root.add_child(bg_inst)

		var fill_box := BoxMesh.new()
		fill_box.size = Vector3(1.10, 0.032, 0.105)
		_jump_charge_fill_mat = StandardMaterial3D.new()
		_jump_charge_fill_mat.albedo_color = Color(0.24, 0.92, 1.0, 0.98)
		_jump_charge_fill_mat.emission_enabled = true
		_jump_charge_fill_mat.emission = Color(0.24, 0.92, 1.0)
		_jump_charge_fill_mat.emission_energy_multiplier = 1.35
		_jump_charge_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_jump_charge_fill = MeshInstance3D.new()
		_jump_charge_fill.mesh = fill_box
		_jump_charge_fill.material_override = _jump_charge_fill_mat
		_jump_charge_fill.position = Vector3(-0.55, 0.006, 0.0)
		_jump_charge_fill.scale = Vector3(0.02, 1.0, 1.0)
		_jump_charge_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_jump_charge_root.add_child(_jump_charge_fill)

	# Clean minimalist directional aim reticle on opponent's court (PC live mouse + subtle Mobile stick steer!)
	if is_human:
		_aim_reticle = Node3D.new()
		_aim_reticle.top_level = true
		_aim_reticle.visible = false
		add_child(_aim_reticle)

		var is_mob_ret := PlatformProfile.is_mobile()
		var ret_ink_mat := StandardMaterial3D.new()
		ret_ink_mat.albedo_color = Color(0.06, 0.08, 0.12, 0.56 if is_mob_ret else 0.90)
		ret_ink_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ret_ink_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

		var ink_ring := TorusMesh.new()
		ink_ring.inner_radius = 0.24
		ink_ring.outer_radius = 0.39
		ink_ring.rings = 28
		var ri_inst := MeshInstance3D.new()
		ri_inst.mesh = ink_ring
		ri_inst.material_override = ret_ink_mat
		ri_inst.scale = Vector3(1.0, 0.10, 1.0)
		_aim_reticle.add_child(ri_inst)

		var ret_mat := StandardMaterial3D.new()
		ret_mat.albedo_color = Color(0.24, 0.94, 1.0, 0.72) if is_mob_ret else Color(1.0, 0.90, 0.20, 0.96)
		ret_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ret_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_aim_reticle_mat = ret_mat

		var ring := TorusMesh.new()
		ring.inner_radius = 0.27
		ring.outer_radius = 0.35
		ring.rings = 28
		var r_inst := MeshInstance3D.new()
		r_inst.mesh = ring
		r_inst.material_override = ret_mat
		r_inst.scale = Vector3(1.0, 0.14, 1.0)
		r_inst.position.y = 0.004
		_aim_reticle.add_child(r_inst)

		var dot := CylinderMesh.new()
		dot.top_radius = 0.085
		dot.bottom_radius = 0.085
		dot.height = 0.012
		var d_inst := MeshInstance3D.new()
		d_inst.mesh = dot
		d_inst.material_override = ret_mat
		d_inst.position.y = 0.004
		_aim_reticle.add_child(d_inst)


func _find_node(root: Node, target: String) -> Node:
	if root.name == target:
		return root
	for c in root.get_children():
		var f := _find_node(c, target)
		if f != null:
			return f
	return null


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for c in root.get_children():
		var f := _find_skeleton(c)
		if f != null:
			return f
	return null


func _find_anim_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for c in root.get_children():
		var f := _find_anim_player(c)
		if f != null:
			return f
	return null


func _make_chibi_mat(
	col: Color,
	tex: Texture2D = null,
	outline_w: float = 0.0085,
	rim_col: Color = Color(0.96, 0.98, 1.0),
	shadow_tint: Color = Color(0.86, 0.80, 0.92, 1.0),
	hair_gloss: float = 0.0,
	cel_smooth: float = 0.14
) -> ShaderMaterial:
	var outline := ShaderMaterial.new()
	outline.shader = INK_OUTLINE_SHADER
	outline.set_shader_parameter("outline_color", Color(0.24, 0.16, 0.22, 1.0))
	outline.set_shader_parameter("outline_width", outline_w)

	var mat := ShaderMaterial.new()
	mat.shader = CHIBI_TOON_SHADER
	mat.set_shader_parameter("albedo_color", col)
	if tex != null:
		mat.set_shader_parameter("albedo_texture", tex)
		mat.set_shader_parameter("use_texture", true)
	else:
		mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("shadow_tint", shadow_tint)
	mat.set_shader_parameter("cel_smoothness", cel_smooth)
	mat.set_shader_parameter("hair_gloss", hair_gloss)
	mat.set_shader_parameter("rim_color", rim_col)
	mat.set_shader_parameter("rim_strength", 0.36)
	mat.set_shader_parameter("aura_color", _aura_color)
	mat.set_shader_parameter("aura_strength", 0.0)
	if outline_w > 0.0005:
		mat.next_pass = outline
	_toon_mats.append(mat)
	return mat


func _apply_chibi_materials(node: Node, jersey_tex: Texture2D, rim_col: Color, hero_cfg: Dictionary = {}) -> void:
	var skin_shadow := Color(0.96, 0.82, 0.85, 1.0)
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var orig := mi.mesh.surface_get_material(s)
				var mname := orig.resource_name if orig != null else ""
				if orig is StandardMaterial3D and (orig as StandardMaterial3D).albedo_texture != null and not mname.begins_with("Chibi"):
					var tex := (orig as StandardMaterial3D).albedo_texture
					var chibi_mat := _make_chibi_mat(Color(0.98, 0.97, 0.98, 1.0), tex, 0.0, Color(1.0, 1.0, 1.0, 1.0), Color(0.86, 0.80, 0.90, 1.0), 0.0, 0.14)
					chibi_mat.next_pass = null
					chibi_mat.set_shader_parameter("rim_strength", 0.0)
					mi.set_surface_override_material(s, chibi_mat)
					continue
				var col := Color(1.0, 1.0, 1.0)
				if orig is StandardMaterial3D:
					col = (orig as StandardMaterial3D).albedo_color
				if mname == "ChibiFace":
					_face_mat = _make_chibi_mat(Color(1.0, 1.0, 1.0), _face_tex_normal, 0.0045, rim_col, skin_shadow, 0.0, 0.18)
					mi.set_surface_override_material(s, _face_mat)
				elif mname == "ChibiSkin":
					mi.set_surface_override_material(s, _make_chibi_mat(col, null, 0.0045, rim_col, skin_shadow, 0.0, 0.16))
				elif mname == "ChibiJersey":
					mi.set_surface_override_material(s, _make_chibi_mat(Color(1.0, 1.0, 1.0), jersey_tex, 0.006, rim_col))
				elif mname == "ChibiHair":
					mi.set_surface_override_material(s, _make_chibi_mat(col, null, 0.006, rim_col, Color(0.82, 0.78, 0.92, 1.0), 0.92, 0.13))
				elif mname == "ChibiAccent":
					mi.set_surface_override_material(s, _make_chibi_mat(col, null, 0.005, rim_col, Color(0.88, 0.84, 0.94, 1.0), 0.50, 0.12))
				elif mname == "ChibiShorts":
					mi.set_surface_override_material(s, _make_chibi_mat(col, null, 0.006, rim_col))
				elif mname == "ChibiShoe":
					mi.set_surface_override_material(s, _make_chibi_mat(col, null, 0.006, rim_col))
				elif mname == "ChibiKneePad":
					mi.set_surface_override_material(s, _make_chibi_mat(col, null, 0.005, rim_col))
				else:
					mi.set_surface_override_material(s, _make_chibi_mat(col, null, 0.006, rim_col))
	for c in node.get_children():
		_apply_chibi_materials(c, jersey_tex, rim_col, hero_cfg)


func _attach_hero_accessory(hero_cfg: Dictionary) -> void:
	if _head_pivot == null:
		return
	var acc: StringName = hero_cfg.get("accessory", &"none")
	if acc == &"none":
		return
	var prim: Color = hero_cfg.get("primary_color", Color.WHITE)
	var accent: Color = hero_cfg.get("accent_color", Color.WHITE)
	var root := Node3D.new()
	root.name = "HeroAccessory"
	_head_pivot.add_child(root)

	match acc:
		&"ice_tiara":
			# Crystalline 3-spike frost tiara above brow!
			for sp in [[Vector3(0.0, 0.28, -0.22), 0.14, 0.0], [Vector3(-0.12, 0.24, -0.20), 0.10, 0.35], [Vector3(0.12, 0.24, -0.20), 0.10, -0.35]]:
				var c := CylinderMesh.new()
				c.top_radius = 0.005; c.bottom_radius = 0.042; c.height = float(sp[1]); c.radial_segments = 6
				var m := MeshInstance3D.new()
				m.mesh = c
				m.material_override = _make_chibi_mat(accent, null, 0.012, prim)
				m.position = sp[0] as Vector3
				m.rotation.z = float(sp[2])
				root.add_child(m)
		&"cyber_visor":
			# Glowing electric lightning visor across forehead!
			var bm := BoxMesh.new()
			bm.size = Vector3(0.46, 0.095, 0.14)
			var vm := StandardMaterial3D.new()
			vm.albedo_color = accent
			vm.emission_enabled = true; vm.emission = prim; vm.emission_energy_multiplier = 1.9
			var mi := MeshInstance3D.new()
			mi.mesh = bm; mi.material_override = vm
			mi.position = Vector3(0.0, 0.10, -0.24)
			root.add_child(mi)
		&"sakura_ribbon":
			# Cute twin cherry-blossom hair ornaments on side of head!
			for off in [Vector3(-0.27, 0.16, -0.06), Vector3(0.27, 0.16, -0.06)]:
				var s := SphereMesh.new(); s.radius = 0.085; s.height = 0.13
				var mi := MeshInstance3D.new()
				mi.mesh = s
				mi.material_override = _make_chibi_mat(prim, null, 0.014, accent)
				mi.position = off
				root.add_child(mi)
		&"viper_headband":
			# Sleek neon emerald headband + flowing back ties!
			var t := TorusMesh.new(); t.inner_radius = 0.25; t.outer_radius = 0.305; t.rings = 24
			var mi := MeshInstance3D.new()
			mi.mesh = t
			mi.material_override = _make_chibi_mat(prim, null, 0.012, accent)
			mi.position = Vector3(0.0, 0.12, 0.0)
			mi.scale = Vector3(1.0, 0.48, 1.0)
			root.add_child(mi)
		&"cosmic_halo":
			# Floating tilted golden-violet cosmic halo above crown!
			var t := TorusMesh.new(); t.inner_radius = 0.26; t.outer_radius = 0.31; t.rings = 28
			var hm := StandardMaterial3D.new()
			hm.albedo_color = accent
			hm.emission_enabled = true; hm.emission = accent; hm.emission_energy_multiplier = 2.0
			var mi := MeshInstance3D.new()
			mi.mesh = t; mi.material_override = hm
			mi.position = Vector3(0.0, 0.42, 0.0)
			mi.rotation = Vector3(0.18, 0.0, -0.15)
			root.add_child(mi)
		&"phoenix_crown":
			# Regal Emperor golden crown ring + crimson center gem!
			var t := TorusMesh.new(); t.inner_radius = 0.21; t.outer_radius = 0.26; t.rings = 24
			var cm := StandardMaterial3D.new()
			cm.albedo_color = accent
			cm.emission_enabled = true; cm.emission = accent; cm.emission_energy_multiplier = 1.65
			var ring := MeshInstance3D.new()
			ring.mesh = t; ring.material_override = cm
			ring.position = Vector3(0.0, 0.29, 0.0)
			root.add_child(ring)
			for i: int in range(5):
				var ang := (float(i) / 5.0) * TAU
				var sp := CylinderMesh.new(); sp.top_radius = 0.005; sp.bottom_radius = 0.036; sp.height = 0.14; sp.radial_segments = 6
				var si := MeshInstance3D.new()
				si.mesh = sp; si.material_override = cm
				si.position = Vector3(sin(ang) * 0.22, 0.36, -cos(ang) * 0.22)
				root.add_child(si)


func _apply_racket_materials(node: Node, racket_cfg: Dictionary) -> void:
	var frame_c := Color.html(str(racket_cfg.get("frame_color", "#f24a3a")))
	var accent_c := Color.html(str(racket_cfg.get("accent_color", "#ffd638")))
	var is_rainbow := bool(racket_cfg.get("rainbow_glow", false))
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var orig := mi.mesh.surface_get_material(s)
				var mname := orig.resource_name if orig != null else ""
				if mname == "RacketStrings":
					var sm := _make_chibi_mat(Color(1.0, 1.0, 1.0), RACKET_STRINGS_TEX, 0.0)
					sm.next_pass = null
					mi.set_surface_override_material(s, sm)
				elif mname == "RacketGlow":
					var gm := ShaderMaterial.new()
					gm.shader = RACKET_GLOW_SHADER
					gm.set_shader_parameter("glow_color", accent_c)
					gm.set_shader_parameter("glow_energy", 2.05 if is_rainbow else 1.55)
					gm.set_shader_parameter("rainbow_mode", is_rainbow)
					gm.set_shader_parameter("rainbow_speed", 1.8)
					mi.set_surface_override_material(s, gm)
				elif mname == "RacketFrame":
					mi.set_surface_override_material(s, _make_chibi_mat(frame_c, null, 0.008))
				elif mname == "RacketShaft":
					mi.set_surface_override_material(s, _make_chibi_mat(accent_c, null, 0.007))
				else:
					mi.set_surface_override_material(s, _make_chibi_mat(Color(0.14, 0.16, 0.22), null, 0.007))
	for c in node.get_children():
		_apply_racket_materials(c, racket_cfg)


func _set_expression(action_face: bool) -> void:
	if _face_mat == null:
		return
	var target_mode := 1 if action_face else (2 if _blink_remain > 0.0 else 0)
	if _showing_face_mode == target_mode:
		return
	_showing_face_mode = target_mode
	var tex: Texture2D = _face_tex_action if target_mode == 1 else (_face_tex_blink if target_mode == 2 else _face_tex_normal)
	if tex != null:
		_face_mat.set_shader_parameter("albedo_texture", tex)


func _animate_chibi(dt: float, local_vel_xz: Vector2, showcase_pose: bool = false) -> void:
	if _chibi_rig == null:
		return
	var k := 1.0 if dt >= 0.5 else (1.0 - exp(-26.0 * dt))
	var t := _anim_time
	var breath := sin(t * 3.2)
	var speed_abs := local_vel_xz.length()

	var base_sc := _eff_char_scale()
	var rig_scale := Vector3.ONE * base_sc
	var rig_y_off := 0.0
	var head_rot := Vector3.ZERO
	var torso_rot := Vector3.ZERO
	var l_hand_pos := Vector3(-0.34, 0.58, -0.10)
	var r_hand_pos := Vector3(0.35, 0.64, -0.18)
	var racket_rot := Vector3(-0.44, 0.20, -0.26)
	var l_leg_rot := Vector3.ZERO
	var r_leg_rot := Vector3.ZERO
	var want_action := false

	var side_sign := -1.0 if _swing_backhand else 1.0

	if showcase_pose:
		# Lively charismatic hero idle showcase in Title / Locker!
		var bounce := absf(sin(t * 2.8)) * 0.028
		rig_scale = Vector3(1.0 - bounce * 0.55, 1.0 + bounce, 1.0 - bounce * 0.55) * base_sc
		torso_rot = Vector3(-0.04 + sin(t * 2.2) * 0.03, sin(t * 1.4) * 0.12, sin(t * 2.0) * 0.04)
		head_rot = Vector3(0.03 * sin(t * 2.0), 0.10 * sin(t * 1.5), 0.05 * sin(t * 2.4))
		l_hand_pos = Vector3(-0.36, 0.56 + sin(t * 3.0) * 0.04, -0.10)
		r_hand_pos = Vector3(0.38, 0.70 + sin(t * 3.0 + 1.0) * 0.045, -0.20)
		racket_rot = Vector3(-0.24 + sin(t * 2.6) * 0.14, 0.26, -0.34 + cos(t * 2.2) * 0.08)
		l_leg_rot = Vector3(0.06, 0.0, -0.05)
		r_leg_rot = Vector3(-0.06, 0.0, 0.05)
	elif _swing_state == SwingState.SKILL_CHARGE:
		# HEROIC ANIME ULTIMATE CUT-IN POSE — uniform scale (ZERO face warping!), proud Super Saiyan charge!
		var pulse := sin(t * 18.0) * 0.018
		want_action = true
		rig_scale = Vector3.ONE * ((1.02 + pulse) * base_sc) if _skeleton != null else Vector3(0.86 - pulse, 1.22 + pulse, 0.86 - pulse) * base_sc
		torso_rot = Vector3(0.22, -0.32, -0.06) if _skeleton != null else Vector3(0.58, -0.72, -0.15)
		head_rot = Vector3(-0.08, 0.20, 0.05) if _skeleton != null else Vector3(-0.16, 0.44, 0.08)
		r_hand_pos = Vector3(0.48, 1.44, 0.36)
		racket_rot = Vector3(1.72, 0.24, -0.28)
		l_hand_pos = Vector3(-0.44, 1.20, -0.38)
		l_leg_rot = Vector3(-0.95, 0.0, -0.18)
		r_leg_rot = Vector3(0.46, 0.0, 0.16)
	elif _swing_state == SwingState.SKILL_WINDUP:
		# Dramatic slow-motion overhead whip plunging down right into contact (uniform scale on sculpted 3D!)
		var wp := clampf(_skill_windup_prog, 0.0, 1.0)
		want_action = true
		rig_scale = Vector3.ONE * base_sc if _skeleton != null else Vector3(lerpf(0.86, 1.12, wp), lerpf(1.20, 0.90, wp), lerpf(0.86, 1.12, wp)) * base_sc
		torso_rot = Vector3(lerpf(0.22, -0.24, wp), lerpf(-0.32, 0.30, wp), lerpf(-0.06, 0.06, wp)) if _skeleton != null else Vector3(lerpf(0.58, -0.36, wp), lerpf(-0.72, 0.42, wp), lerpf(-0.14, 0.10, wp))
		head_rot = Vector3(lerpf(-0.08, 0.04, wp), lerpf(0.20, -0.08, wp), 0.0) if _skeleton != null else Vector3(lerpf(-0.16, 0.06, wp), lerpf(0.44, -0.10, wp), 0.0)
		r_hand_pos = Vector3(lerpf(0.48, 0.14, wp), lerpf(1.44, 1.12, wp), lerpf(0.36, -0.46, wp))
		racket_rot = Vector3(lerpf(1.72, -1.65, wp), 0.20, -0.34)
		l_hand_pos = Vector3(-0.44, lerpf(1.20, 0.56, wp), lerpf(-0.38, 0.18, wp))
		l_leg_rot = Vector3(lerpf(-0.95, 0.48, wp), 0.0, -0.15)
		r_leg_rot = Vector3(lerpf(0.46, -0.72, wp), 0.0, 0.15)
	elif _emote_state != 0 and _swing_state == SwingState.NONE:
		# Per-Hero 3D Victory Celebration Styles or brief defeated slump on Point/Set/Match end!
		if _emote_state > 0:
			var style: StringName = get_hero_skill_cfg().get("celebration_style", &"fist_pump")
			if style == &"racket_spin":
				# Stylish racket twirl + triumphant lean!
				var hop := absf(sin(_emote_time * 7.2))
				rig_y_off = hop * 0.14
				torso_rot = Vector3(0.08, sin(_emote_time * 5.0) * 0.34, sin(_emote_time * 5.0) * 0.10)
				head_rot = Vector3(0.10, -sin(_emote_time * 5.0) * 0.16, 0.08)
				l_hand_pos = Vector3(-0.36, 0.72, -0.06)
				r_hand_pos = Vector3(0.42, 1.16 + hop * 0.10, -0.14)
				racket_rot = Vector3(_emote_time * 13.5, 0.25, -0.18)
				l_leg_rot = Vector3(-0.18, 0.0, -0.10)
				r_leg_rot = Vector3(0.14, 0.0, 0.10)
			elif style == &"cool_bow":
				# Cool championship salute: lifted racket high & confident subtle nod!
				var settle := minf(1.0, _emote_time * 3.2)
				var sway := sin(_emote_time * 3.6) * 0.06
				rig_y_off = sin(_emote_time * 4.5) * 0.04
				torso_rot = Vector3(0.06 * settle, -0.26 * settle, sway)
				head_rot = Vector3(0.12 * sin(_emote_time * 4.2), 0.18 * settle, 0.0)
				l_hand_pos = Vector3(-0.20, 0.70, -0.22)
				r_hand_pos = Vector3(0.38, 1.24 * settle + 0.20, -0.18)
				racket_rot = Vector3(0.55 + sway * 2.0, 0.35, -0.20)
				l_leg_rot = Vector3(0.06, 0.0, -0.10)
				r_leg_rot = Vector3(-0.06, 0.0, 0.10)
			elif style == &"twin_cheer":
				# Double-arm power flex bounce!
				var hop := absf(sin(_emote_time * 8.4))
				rig_y_off = hop * 0.22
				rig_scale = Vector3(1.0 + hop * 0.06, 1.0 + hop * 0.10, 1.0 + hop * 0.06) * base_sc
				torso_rot = Vector3(0.18, 0.0, sin(_emote_time * 8.4) * 0.08)
				head_rot = Vector3(0.16, 0.0, 0.0)
				l_hand_pos = Vector3(-0.46, 1.16 + hop * 0.12, -0.10)
				r_hand_pos = Vector3(0.46, 1.16 + hop * 0.12, -0.10)
				racket_rot = Vector3(0.35, 0.10, -0.45)
				l_leg_rot = Vector3(-hop * 0.36, 0.0, -0.16)
				r_leg_rot = Vector3(-hop * 0.36, 0.0, 0.16)
			else:
				# Energetic fist-pump victory jump!
				var hop := absf(sin(_emote_time * 9.5))
				rig_y_off = hop * 0.26
				rig_scale = Vector3(1.0 - hop * 0.08, 1.0 + hop * 0.12, 1.0 - hop * 0.08) * base_sc
				torso_rot = Vector3(0.14, sin(_emote_time * 7.0) * 0.22, 0.0)
				head_rot = Vector3(0.14, 0.0, sin(_emote_time * 7.0) * 0.10)
				l_hand_pos = Vector3(-0.38, 1.06 + hop * 0.12, -0.14)
				r_hand_pos = Vector3(0.40, 1.18 + hop * 0.14, -0.16)
				racket_rot = Vector3(0.22 + sin(_emote_time * 12.0) * 0.22, 0.15, -0.12)
				l_leg_rot = Vector3(-hop * 0.42, 0.0, -0.12)
				r_leg_rot = Vector3(-hop * 0.30, 0.0, 0.12)
		else:
			var slump := minf(1.0, _emote_time * 3.5)
			torso_rot = Vector3(-0.28 * slump, 0.0, 0.0)
			head_rot = Vector3(-0.26 * slump, sin(_emote_time * 8.0) * 0.14, 0.0)
			l_hand_pos = Vector3(-0.32, 0.44, -0.06)
			r_hand_pos = Vector3(0.32, 0.44, -0.08)
			racket_rot = Vector3(-1.30, 0.10, -0.12)
			l_leg_rot = Vector3(0.08, 0.0, -0.05)
			r_leg_rot = Vector3(-0.08, 0.0, 0.05)
	elif _swing_state == SwingState.SERVE_TOSS:
		# Smooth underhand badminton serve toss: left hand lifts shuttle while right racket coils back!
		var p := clampf(_swing_elapsed / SERVE_TOSS_DURATION, 0.0, 1.0)
		want_action = true
		torso_rot = Vector3(-0.16, lerpf(-0.36, 0.24, p), 0.0)
		l_hand_pos = Vector3(-0.22, lerpf(0.72, 1.02, p), -0.40)
		r_hand_pos = Vector3(0.36, lerpf(0.34, 0.72, p), lerpf(0.32, -0.42, p))
		racket_rot = Vector3(lerpf(1.38, -0.88, p), 0.14, -0.24)
		l_leg_rot = Vector3(-0.24, 0.0, -0.06)
		r_leg_rot = Vector3(0.26, 0.0, 0.06)
	elif _swing_state == SwingState.WINDUP or _swing_state == SwingState.ACTIVE_SWEEP:
		var total_w := maxf(0.01, _swing_windup_dur + _swing_active_dur * 0.45)
		var p := clampf(_swing_elapsed / total_w, 0.0, 1.0)
		want_action = true
		if _swing_kind == &"smash":
			# Authentic Pro Scissor-Kick Jump Smash coil -> lightning whip into exact shuttle point!
			rig_scale = Vector3(lerpf(0.84, 0.96, p), lerpf(1.22, 1.06, p), lerpf(0.84, 0.96, p)) * base_sc
			torso_rot = Vector3(lerpf(0.52, -0.08, p), lerpf(-0.62 * side_sign, 0.08 * side_sign, p), lerpf(-0.12 * side_sign, 0.04 * side_sign, p))
			r_hand_pos = Vector3(lerpf(0.42 * side_sign, _contact_local_target.x, p), lerpf(1.42, _contact_local_target.y, p), lerpf(0.36, _contact_local_target.z, p))
			racket_rot = Vector3(lerpf(1.60, -0.68, p), 0.18 * side_sign, -0.22 * side_sign)
			l_hand_pos = Vector3(-0.38 * side_sign, lerpf(1.16, 0.72, p), lerpf(-0.34, -0.10, p))
			# Scissor-kick legs swap dynamically!
			l_leg_rot = Vector3(lerpf(-0.88, 0.25, p), 0.0, -0.15)
			r_leg_rot = Vector3(lerpf(0.36, -0.72, p), 0.0, 0.15)
		elif _swing_is_lunge or _swing_is_low:
			# Deep athletic split-lunge underhand scoop/lift!
			rig_y_off = -0.14
			torso_rot = Vector3(-0.38, lerpf(-0.32 * side_sign, 0.18 * side_sign, p), -0.14 * side_sign)
			r_hand_pos = Vector3(lerpf(0.38 * side_sign, _contact_local_target.x, p), lerpf(0.36, _contact_local_target.y, p), lerpf(0.16, _contact_local_target.z - 0.16, p))
			racket_rot = Vector3(lerpf(1.05, -0.95, p), 0.28 * side_sign, -0.20 * side_sign)
			l_hand_pos = Vector3(-0.42 * side_sign, 0.66, 0.26)
			l_leg_rot = Vector3(-0.78, 0.0, -0.12)
			r_leg_rot = Vector3(0.84, 0.0, 0.12)
		elif _swing_kind == &"drop":
			torso_rot = Vector3(-0.16, lerpf(-0.28 * side_sign, 0.10 * side_sign, p), 0.0)
			r_hand_pos = Vector3(lerpf(0.38 * side_sign, _contact_local_target.x, p), lerpf(1.02, _contact_local_target.y, p), lerpf(0.14, _contact_local_target.z, p))
			racket_rot = Vector3(lerpf(0.45, -0.88, p), 0.32 * side_sign, -0.18 * side_sign)
			l_hand_pos = Vector3(-0.34 * side_sign, 0.78, -0.16)
		else:
			# Crisp Overhead Clear / Backhand Drive whip!
			torso_rot = Vector3(lerpf(0.24, -0.10, p), lerpf(-0.42 * side_sign, 0.16 * side_sign, p), 0.0)
			r_hand_pos = Vector3(lerpf(0.42 * side_sign, _contact_local_target.x, p), lerpf(0.86, _contact_local_target.y, p), lerpf(0.28, _contact_local_target.z, p))
			racket_rot = Vector3(lerpf(1.15, -0.78, p), 0.22 * side_sign, -0.24 * side_sign)
			l_hand_pos = Vector3(-0.36 * side_sign, 0.88, -0.24)
	elif _swing_state == SwingState.FOLLOW:
		var p := clampf(_swing_elapsed / SWING_FOLLOW_DURATION, 0.0, 1.0)
		var ease_p := 1.0 - pow(1.0 - p, 2.2)
		want_action = p < 0.72
		if _swing_kind == &"smash":
			# Explosive cross-body smash follow-through with scissor-leg landing prep!
			rig_scale = Vector3(lerpf(1.15, 1.0, ease_p), lerpf(0.86, 1.0, ease_p), lerpf(1.15, 1.0, ease_p)) * base_sc
			torso_rot = Vector3(lerpf(-0.54, -0.08, ease_p), lerpf(0.64 * side_sign, 0.0, ease_p), lerpf(0.12 * side_sign, 0.0, ease_p))
			r_hand_pos = Vector3(lerpf(-0.28 * side_sign, 0.35, ease_p), lerpf(0.32, 0.64, ease_p), lerpf(-0.58, -0.18, ease_p))
			racket_rot = Vector3(lerpf(-2.65, -0.44, ease_p), 0.22, -0.48 * side_sign)
			l_hand_pos = Vector3(-0.44 * side_sign, 0.38, 0.26)
			if not is_grounded:
				l_leg_rot = Vector3(lerpf(0.55, -0.12, ease_p), 0.0, -0.10)
				r_leg_rot = Vector3(lerpf(-0.62, 0.12, ease_p), 0.0, 0.10)
		elif _swing_is_lunge or _swing_is_low:
			rig_y_off = lerpf(-0.14, 0.0, ease_p)
			torso_rot = Vector3(lerpf(-0.24, -0.06, ease_p), lerpf(0.30 * side_sign, 0.0, ease_p), 0.0)
			r_hand_pos = Vector3(lerpf(0.06 * side_sign, 0.35, ease_p), lerpf(1.04, 0.64, ease_p), lerpf(-0.46, -0.18, ease_p))
			racket_rot = Vector3(lerpf(-1.65, -0.44, ease_p), 0.20, -0.22)
			l_leg_rot = Vector3(lerpf(-0.65, 0.0, ease_p), 0.0, -0.08)
			r_leg_rot = Vector3(lerpf(0.68, 0.0, ease_p), 0.0, 0.08)
		elif _swing_kind == &"drop":
			torso_rot = Vector3(lerpf(-0.22, -0.06, ease_p), lerpf(0.20 * side_sign, 0.0, ease_p), 0.0)
			r_hand_pos = Vector3(lerpf(0.08 * side_sign, 0.35, ease_p), lerpf(0.74, 0.64, ease_p), lerpf(-0.46, -0.18, ease_p))
			racket_rot = Vector3(lerpf(-1.42, -0.44, ease_p), 0.30, -0.22)
		else:
			torso_rot = Vector3(lerpf(-0.26, -0.06, ease_p), lerpf(0.38 * side_sign, 0.0, ease_p), 0.0)
			r_hand_pos = Vector3(lerpf(-0.12 * side_sign, 0.35, ease_p), lerpf(1.08, 0.64, ease_p), lerpf(-0.44, -0.18, ease_p))
			racket_rot = Vector3(lerpf(-1.85, -0.44, ease_p), 0.24, -0.26)
	elif not is_grounded:
		# Athletic coiled mid-air jump-smash readiness stance (rising stretch -> apex bow coil -> descent prep!)
		var rise_f := clampf(vel_y / 6.5, -1.0, 1.0)
		want_action = true
		rig_scale = Vector3(0.90, 1.14 + maxf(0.0, rise_f) * 0.06, 0.90) * base_sc
		torso_rot = Vector3(lerpf(0.18, 0.38, maxf(0.0, rise_f)), -0.38, -0.06)
		r_hand_pos = Vector3(0.38, 1.32, 0.22)
		racket_rot = Vector3(1.26, 0.18, -0.20)
		l_hand_pos = Vector3(-0.38, 1.04, -0.26)
		l_leg_rot = Vector3(-0.82, 0.0, -0.14)
		r_leg_rot = Vector3(0.24 if rise_f > -0.2 else -0.44, 0.0, 0.14)
	elif _jump_charging:
		# Deep athletic crouch-coil while holding Space to charge jump power (visibly sinks & trembles at max charge!)
		var cf := clampf(_jump_charge_time / JUMP_CHARGE_MAX, 0.0, 1.0)
		var pulse_c := sin(t * 26.0) * 0.022 * cf
		want_action = cf >= 0.30
		rig_y_off = -0.06 - cf * 0.17
		rig_scale = Vector3(1.0 + cf * 0.15 + pulse_c, 1.0 - cf * 0.21 - pulse_c, 1.0 + cf * 0.15 + pulse_c) * base_sc
		torso_rot = Vector3(-0.18 - cf * 0.26, -0.14 - cf * 0.22, 0.0)
		l_hand_pos = Vector3(-0.38, 0.50 - cf * 0.08, -0.22)
		r_hand_pos = Vector3(0.38, 0.56 + cf * 0.16, 0.08 + cf * 0.18)
		racket_rot = Vector3(-0.12 + cf * 0.92, 0.22, -0.26)
		l_leg_rot = Vector3(-0.45 - cf * 0.38, 0.0, -0.12)
		r_leg_rot = Vector3(0.42 + cf * 0.36, 0.0, 0.12)
	elif speed_abs > 0.30:
		# 8-Way Directional Badminton Footwork matched to actual ground speed (zero foot-skating!)
		var fwd_spd := -local_vel_xz.y # -Z is forward!
		var lat_spd := local_vel_xz.x  # +X is right!
		var stride_amp := clampf(speed_abs / 5.4, 0.42, 1.0)
		var cadence := clampf(8.2 + speed_abs * 1.25, 8.2, 16.0)
		var s := sin(t * cadence)
		var hop := absf(s) * 0.044 * stride_amp
		var bank_z := clampf(-lat_spd * 0.022 - _accel_bank.x * 0.011, -0.20, 0.20)
		var pitch_x := clampf(-fwd_spd * 0.020 - _accel_bank.y * 0.009, -0.20, 0.14)

		rig_scale = Vector3(1.0 - hop * 0.40, 1.0 + hop, 1.0 - hop * 0.40) * base_sc
		torso_rot = Vector3(pitch_x - 0.08, -s * 0.10 * stride_amp + clampf(lat_spd * 0.026, -0.20, 0.20), bank_z)

		var is_strafing := absf(lat_spd) > absf(fwd_spd) * 1.15
		if is_strafing:
			# Crisp badminton chasse side-shuffle!
			var spread := absf(s) * 0.48 * stride_amp
			l_leg_rot = Vector3(s * 0.20 * stride_amp, 0.0, -0.08 - spread * 0.55)
			r_leg_rot = Vector3(-s * 0.20 * stride_amp, 0.0, 0.08 + spread * 0.55)
		else:
			var stride_dir := 1.0 if fwd_spd >= -0.2 else -0.75
			l_leg_rot = Vector3(s * 0.88 * stride_amp * stride_dir, 0.0, -0.05)
			r_leg_rot = Vector3(-s * 0.88 * stride_amp * stride_dir, 0.0, 0.05)

		l_hand_pos = Vector3(-0.36, 0.60 + hop, -0.10 - s * 0.15 * stride_amp)
		r_hand_pos = Vector3(0.36, 0.68 + hop, -0.20 + s * 0.10 * stride_amp)
		racket_rot = Vector3(-0.46 + s * 0.14 * stride_amp, 0.22, -0.28 + bank_z * 0.45)
	else:
		# Athletic badminton split-step ready stance (active knees, racket held front-up!)
		var split_b := absf(sin(t * 4.4)) * 0.024
		rig_scale = Vector3(1.0 + split_b * 0.7, 1.0 - split_b, 1.0 + split_b * 0.7) * base_sc
		torso_rot = Vector3(-0.10 + breath * 0.02, 0.0, 0.0)
		l_hand_pos = Vector3(-0.34, 0.60 + breath * 0.022, -0.14)
		r_hand_pos = Vector3(0.34, 0.68 + breath * 0.025, -0.22)
		racket_rot = Vector3(-0.42 + breath * 0.06, 0.22, -0.26)
		l_leg_rot = Vector3(0.06, 0.0, -0.07)
		r_leg_rot = Vector3(-0.06, 0.0, 0.07)

	# Landing squash & jump takeoff stretch secondary motion!
	if _land_squash > 0.001:
		var sq := _land_squash
		rig_scale.x *= (1.0 + sq * 0.22)
		rig_scale.z *= (1.0 + sq * 0.22)
		rig_scale.y *= (1.0 - sq * 0.20)
		rig_y_off -= sq * 0.06
	if _takeoff_stretch > 0.001:
		var st := _takeoff_stretch
		rig_scale.x *= (1.0 - st * 0.12)
		rig_scale.z *= (1.0 - st * 0.12)
		rig_scale.y *= (1.0 + st * 0.16)

	# Live Shuttlecock Gaze Tracking for HeadPivot!
	if not showcase_pose and _has_gaze_target and _swing_state != SwingState.SKILL_CHARGE and _swing_state != SwingState.SKILL_WINDUP and _emote_state == 0:
		var lg := _visual_root.to_local(_gaze_world_target) - Vector3(0.0, 1.0, 0.0)
		var gyaw := clampf(atan2(-lg.x, -lg.z), -0.58, 0.58)
		var gpitch := clampf(atan2(lg.y, maxf(0.6, Vector2(lg.x, lg.z).length())), -0.26, 0.50)
		head_rot = Vector3(gpitch, gyaw, -torso_rot.z * 0.45)

	# Coherent neck attachment: HeadPivot follows TorsoPivot lean organically!
	var neck_delta := Basis.from_euler(torso_rot) * Vector3(0.0, 0.54, 0.0) - Vector3(0.0, 0.54, 0.0)
	var head_pos := Vector3(0.0, 0.99, 0.0) + neck_delta

	_set_expression(want_action)
	_chibi_rig.scale = _chibi_rig.scale.lerp(rig_scale, k)
	_chibi_rig.position.y = lerpf(_chibi_rig.position.y, rig_y_off, k)
	if _use_25d_chibi and _sprite_pivot != null and _sprite_mat != null:
		# Face camera smoothly around Y while tilting playfully on Z for runs, swings & celebrations!
		var show_back := false
		var target_yaw := 0.0
		if not showcase_pose and is_inside_tree():
			var cam := get_viewport().get_camera_3d()
			if cam != null:
				var to_cam := cam.global_position - global_position
				var to_cam_xz := Vector2(to_cam.x, to_cam.z)
				if to_cam_xz.length_squared() > 0.001:
					var fwd_3d := -global_transform.basis.z
					var fwd_xz := Vector2(fwd_3d.x, fwd_3d.z).normalized()
					show_back = fwd_xz.dot(to_cam_xz.normalized()) < -0.15
					var world_yaw := atan2(to_cam.x, to_cam.z)
					target_yaw = wrapf(world_yaw - _visual_root.global_rotation.y, -PI, PI)
		if show_back != _showing_back_sprite:
			_showing_back_sprite = show_back
			_sprite_mat.set_shader_parameter("sprite_tex", _sprite_tex_back if show_back else _sprite_tex_front)
		var tilt_z := clampf(torso_rot.z * 0.95 + torso_rot.y * 0.16, -0.28, 0.28)
		var tilt_x := clampf(torso_rot.x * 0.25, -0.14, 0.14)
		_sprite_pivot.rotation.y = target_yaw
		_sprite_pivot.rotation.z = lerpf(_sprite_pivot.rotation.z, tilt_z, k)
		_sprite_pivot.rotation.x = lerpf(_sprite_pivot.rotation.x, tilt_x, k)
	if _anim_player != null and _anim_player.has_animation("Idle"):
		_animate_blender_clips(dt, local_vel_xz, showcase_pose, want_action)
	elif _skeleton != null:
		_animate_14bone_hunter_saga(dt, k, t, local_vel_xz, showcase_pose, torso_rot, head_rot, l_hand_pos, r_hand_pos, l_leg_rot, r_leg_rot, want_action)
	if _head_pivot != null:
		_head_pivot.position = _head_pivot.position.lerp(head_pos, k)
		_head_pivot.rotation = _head_pivot.rotation.lerp(head_rot, k)
	if _torso_pivot != null:
		_torso_pivot.rotation = _torso_pivot.rotation.lerp(torso_rot, k)
	if _l_hand != null:
		_l_hand.position = _l_hand.position.lerp(l_hand_pos, k)
	if _r_hand != null and _skeleton == null:
		_r_hand.position = _r_hand.position.lerp(r_hand_pos, k)
	if _racket_mount != null:
		if _anim_player != null and _anim_player.has_animation("Idle"):
			# Racket handle seated squarely in the character's true right palm, head angled UP & FORWARD!
			var grip_rot := Vector3(-0.35, 0.18, 0.88)
			if _swing_state == SwingState.WINDUP or _swing_state == SwingState.SKILL_CHARGE:
				grip_rot = Vector3(0.45, 0.16, 0.72)
			elif _swing_state == SwingState.ACTIVE_SWEEP or _swing_state == SwingState.SKILL_WINDUP:
				grip_rot = Vector3(-0.92, 0.14, 0.65)
			elif _swing_state == SwingState.FOLLOW:
				grip_rot = Vector3(-1.18, 0.10, 0.58)
			_racket_mount.rotation = _racket_mount.rotation.lerp(grip_rot, k)
		elif _skeleton != null:
			# Continuous real-life wrist pronation & whip synced to exact swing phase!
			var grip_rot := Vector3(0.42, 0.12, 0.16)
			if _swing_state == SwingState.SERVE_TOSS:
				var sp := clampf(_swing_elapsed / SERVE_TOSS_DURATION, 0.0, 1.0)
				grip_rot = Vector3(lerpf(1.15, -0.35, sp), 0.14, 0.14)
			elif _swing_state == SwingState.SKILL_CHARGE:
				grip_rot = Vector3(1.15, 0.18, 0.08)
			elif _swing_state == SwingState.WINDUP:
				var wp := clampf(_swing_elapsed / maxf(0.01, _swing_windup_dur), 0.0, 1.0)
				if _swing_backhand:
					grip_rot = Vector3(lerpf(0.35, 0.78, wp), -0.45, 0.35)
				elif _swing_is_lunge or _swing_is_low:
					grip_rot = Vector3(lerpf(0.55, 1.05, wp), 0.16, 0.12)
				else:
					grip_rot = Vector3(lerpf(0.45, 1.25, wp), 0.18, 0.10)
			elif _swing_state == SwingState.ACTIVE_SWEEP or _swing_state == SwingState.SKILL_WINDUP:
				var ap := clampf(_skill_windup_prog if _swing_state == SwingState.SKILL_WINDUP else (_swing_elapsed / maxf(0.01, _swing_active_dur)), 0.0, 1.0)
				if _swing_backhand:
					grip_rot = Vector3(lerpf(0.78, -0.55, ap), lerpf(-0.45, 0.32, ap), 0.25)
				else:
					grip_rot = Vector3(lerpf(1.25, -0.62, ap), 0.16, 0.14)
			elif _swing_state == SwingState.FOLLOW:
				var fp := clampf(_swing_elapsed / SWING_FOLLOW_DURATION, 0.0, 1.0)
				var efp := 1.0 - pow(1.0 - fp, 2.0)
				grip_rot = Vector3(lerpf(-0.78, 0.42, efp), 0.12, lerpf(0.06, 0.16, efp))
			_racket_mount.rotation = _racket_mount.rotation.lerp(grip_rot, k)
		else:
			_racket_mount.rotation = _racket_mount.rotation.lerp(racket_rot, k)
	if _l_leg != null:
		_l_leg.rotation = _l_leg.rotation.lerp(l_leg_rot, k)
	if _r_leg != null:
		_r_leg.rotation = _r_leg.rotation.lerp(r_leg_rot, k)
	_step_saiyan_aura(dt)


func _build_saiyan_aura(hero_cfg: Dictionary) -> void:
	_saiyan_sparks.clear()
	_saiyan_bolts.clear()
	_saiyan_level = 0.0
	var prim: Color = hero_cfg.get("primary_color", Color(1.0, 0.55, 0.14)) as Color
	var acc: Color = hero_cfg.get("accent_color", Color(1.0, 0.94, 0.45)) as Color

	_saiyan_aura_root = Node3D.new()
	_saiyan_aura_root.name = "SuperSaiyanAura3D"
	_saiyan_aura_root.visible = false
	_visual_root.add_child(_saiyan_aura_root)

	# Layer 1A: Outer roaring Ki flame shell
	var outer_cyl := CylinderMesh.new()
	outer_cyl.top_radius = 0.36
	outer_cyl.bottom_radius = 0.62
	outer_cyl.height = 2.05
	outer_cyl.radial_segments = 28
	outer_cyl.rings = 10
	outer_cyl.cap_top = false
	outer_cyl.cap_bottom = false
	_saiyan_outer_mat = ShaderMaterial.new()
	_saiyan_outer_mat.shader = SAIYAN_AURA_SHADER
	_saiyan_outer_mat.set_shader_parameter("primary_color", prim)
	_saiyan_outer_mat.set_shader_parameter("core_color", acc)
	_saiyan_outer_mat.set_shader_parameter("intensity", 0.0)
	_saiyan_outer_mat.set_shader_parameter("scroll_speed", 3.1)
	_saiyan_outer_mat.set_shader_parameter("flame_scale", 7.5)
	var outer_m := MeshInstance3D.new()
	outer_m.mesh = outer_cyl
	outer_m.material_override = _saiyan_outer_mat
	outer_m.position = Vector3(0.0, 0.96, 0.0)
	outer_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_saiyan_aura_root.add_child(outer_m)

	# Layer 1B: Inner bright incandescent Ki core shell
	var inner_cyl := CylinderMesh.new()
	inner_cyl.top_radius = 0.24
	inner_cyl.bottom_radius = 0.44
	inner_cyl.height = 1.72
	inner_cyl.radial_segments = 22
	inner_cyl.rings = 8
	inner_cyl.cap_top = false
	inner_cyl.cap_bottom = false
	_saiyan_inner_mat = ShaderMaterial.new()
	_saiyan_inner_mat.shader = SAIYAN_AURA_SHADER
	_saiyan_inner_mat.set_shader_parameter("primary_color", acc)
	_saiyan_inner_mat.set_shader_parameter("core_color", Color(1.0, 1.0, 0.96, 1.0))
	_saiyan_inner_mat.set_shader_parameter("intensity", 0.0)
	_saiyan_inner_mat.set_shader_parameter("scroll_speed", 4.2)
	_saiyan_inner_mat.set_shader_parameter("flame_scale", 5.5)
	var inner_m := MeshInstance3D.new()
	inner_m.mesh = inner_cyl
	inner_m.material_override = _saiyan_inner_mat
	inner_m.position = Vector3(0.0, 0.82, 0.0)
	inner_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_saiyan_aura_root.add_child(inner_m)

	# Layer 2: Super Saiyan 2 Thin Electric Ki Lightning Arcs (only during Full Power Ulti/Overdrive!)
	var bolt_mat := StandardMaterial3D.new()
	bolt_mat.albedo_color = Color(acc.r * 1.9, acc.g * 1.9, acc.b * 1.9, 0.90)
	bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bolt_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var bolt_box := BoxMesh.new()
	bolt_box.size = Vector3(0.011, 0.26, 0.011)
	for i: int in range(6):
		var bm := MeshInstance3D.new()
		bm.mesh = bolt_box
		bm.material_override = bolt_mat
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bm.visible = false
		_saiyan_aura_root.add_child(bm)
		_saiyan_bolts.append(bm)

	# Layer 3: Sleek Tiny Rising Ki Embers
	var spark_mat := StandardMaterial3D.new()
	spark_mat.albedo_color = Color(prim.r * 1.6 + 0.25, prim.g * 1.6 + 0.25, prim.b * 1.6 + 0.25, 0.88)
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var spark_sph := SphereMesh.new()
	spark_sph.radius = 0.016
	spark_sph.height = 0.065
	for i: int in range(10):
		var sm := MeshInstance3D.new()
		sm.mesh = spark_sph
		sm.material_override = spark_mat
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_saiyan_aura_root.add_child(sm)
		_saiyan_sparks.append(sm)


func _step_saiyan_aura(dt: float) -> void:
	if _saiyan_aura_root == null:
		return
	var target_lvl := 0.0
	if _swing_state == SwingState.SKILL_CHARGE or _swing_state == SwingState.SKILL_WINDUP or _overdrive_timer > 0.0 or _aura_strength > 0.15:
		target_lvl = 1.25
	elif skill_ready or focus_boost_active:
		target_lvl = 0.55

	var k := 1.0 if dt >= 0.5 else (1.0 - exp(-12.0 * dt))
	_saiyan_level = lerpf(_saiyan_level, target_lvl, k)

	if _saiyan_level < 0.03:
		_saiyan_aura_root.visible = false
		return

	_saiyan_aura_root.visible = true
	var sc := _eff_char_scale() * (0.94 + _saiyan_level * 0.14)
	_saiyan_aura_root.scale = Vector3(sc, sc * (0.92 + _saiyan_level * 0.22), sc)

	if _saiyan_outer_mat != null:
		_saiyan_outer_mat.set_shader_parameter("intensity", _saiyan_level)
	if _saiyan_inner_mat != null:
		_saiyan_inner_mat.set_shader_parameter("intensity", _saiyan_level * 0.85)

	# Rising Ki Sparks orbiting & shooting skyward!
	var t := _anim_time
	for i: int in range(_saiyan_sparks.size()):
		var sp := _saiyan_sparks[i]
		var fi := float(i)
		var cycle := fmod(t * (1.35 + fmod(fi * 0.27, 0.7)) + fi * 0.19, 1.0)
		var ang := fi * 0.628 + t * (2.6 + _saiyan_level * 1.4)
		var rad := lerpf(0.56, 0.28, cycle)
		sp.position = Vector3(cos(ang) * rad, 0.08 + cycle * 1.95, sin(ang) * rad)
		var s_sc := sin(cycle * PI) * (0.65 + _saiyan_level * 0.55)
		sp.scale = Vector3(s_sc, s_sc * 1.5, s_sc)

	# Super Saiyan 2 Electric Ki Lightning flashes (ONLY during Full Power Ulti / Overdrive!)
	var show_bolts := _saiyan_level > 0.92
	for i: int in range(_saiyan_bolts.size()):
		var bm := _saiyan_bolts[i]
		if not show_bolts:
			bm.visible = false
			continue
		var tick := int(floor(t * 20.0)) + i * 7
		var flash := (tick % 3) == 0 or (_saiyan_level > 0.95 and (tick % 2) == 0)
		bm.visible = flash
		if flash:
			var a := float((tick * 53) % 360) * PI / 180.0
			var r := 0.44 + float((tick * 19) % 10) * 0.02
			var h := 0.35 + float((tick * 31) % 100) * 0.013
			bm.position = Vector3(cos(a) * r, h, sin(a) * r)
			bm.rotation = Vector3(sin(float(tick)) * 0.75, a, cos(float(tick) * 1.3) * 0.75)


func _set_bone_slerp(bone_idx: int, target_euler: Vector3, k: float) -> void:
	if bone_idx < 0 or _skeleton == null:
		return
	var q := Quaternion.from_euler(target_euler)
	_skeleton.set_bone_pose_rotation(bone_idx, _skeleton.get_bone_pose_rotation(bone_idx).slerp(q, k))


func _animate_blender_clips(dt: float, local_vel_xz: Vector2, showcase_pose: bool, want_action: bool) -> void:
	var speed_abs := local_vel_xz.length()
	var want_clip := "Idle"
	var speed_scale := 1.0
	var blend := 0.12

	if showcase_pose:
		want_clip = "Idle"
		speed_scale = 0.92
	elif _swing_state == SwingState.SERVE_TOSS:
		want_clip = "Serve"
		speed_scale = 1.6
		blend = 0.06
	elif _swing_state == SwingState.SKILL_CHARGE:
		want_clip = "Jump"
		speed_scale = 0.65
		blend = 0.08
	elif _swing_state == SwingState.WINDUP or _swing_state == SwingState.ACTIVE_SWEEP or _swing_state == SwingState.SKILL_WINDUP or _swing_state == SwingState.FOLLOW:
		if _swing_is_lunge or _swing_is_low:
			want_clip = "Lunge"
			speed_scale = 1.45
		elif _swing_kind == &"smash" or _swing_state == SwingState.SKILL_WINDUP:
			want_clip = "Smash"
			speed_scale = 1.65
		else:
			want_clip = "Clear"
			speed_scale = 1.55
		blend = 0.05
	elif _emote_state > 0:
		want_clip = "Victory"
		speed_scale = 1.15
	elif _emote_state < 0:
		want_clip = "Defeat"
		speed_scale = 0.95
	elif not is_grounded:
		want_clip = "Jump"
		speed_scale = 1.0
		blend = 0.08
	elif speed_abs > 0.28:
		want_clip = "Run"
		speed_scale = clampf(speed_abs / 3.8, 0.75, 1.85)
		blend = 0.10
	else:
		want_clip = "Idle"
		speed_scale = 1.0

	if not _anim_player.has_animation(want_clip):
		want_clip = "Idle"
	if want_clip != _cur_anim_clip:
		_cur_anim_clip = want_clip
		_anim_player.play(want_clip, blend, speed_scale)
	else:
		_anim_player.speed_scale = speed_scale

	_step_live_expressions(dt, want_action)


func _animate_14bone_hunter_saga(
	dt: float,
	k: float,
	t: float,
	local_vel_xz: Vector2,
	showcase_pose: bool,
	torso_rot: Vector3,
	head_rot: Vector3,
	l_hand_pos: Vector3,
	r_hand_pos: Vector3,
	l_leg_rot: Vector3,
	r_leg_rot: Vector3,
	want_action: bool
) -> void:
	# Real-life badminton biomechanics across ALL states:
	# NOTE: Godot right-handed coords (-Z = forward, -Y = hanging limb):
	#   Arms: NEGATIVE X lifts arm FORWARD/UP toward -Z; POSITIVE X swings arm BACK toward +Z.
	#   Thighs: POSITIVE X lifts thigh FORWARD; Shins: NEGATIVE X bends knee BACKWARD.
	var speed_abs := local_vel_xz.length()
	var fwd_spd := -local_vel_xz.y
	var lat_spd := local_vel_xz.x
	var side_s := -1.0 if _swing_backhand else 1.0

	var pelv_y := 0.0
	var pelv_rot := Vector3(torso_rot.x * 0.35, torso_rot.y * 0.42, torso_rot.z * 0.48)
	var chest_rot := Vector3(torso_rot.x * 0.65, torso_rot.y * 0.72, torso_rot.z * 0.52)
	var h_rot := head_rot * 0.88

	# Ready stance defaults
	var lu_rot := Vector3(-0.34, 0.16, 0.18)
	var ru_rot := Vector3(-0.52, -0.20, -0.14)
	var lt_rot := Vector3(0.16, 0.0, -0.06)
	var ls_rot := Vector3(-0.28, 0.0, 0.0)
	var rt_rot := Vector3(0.12, 0.0, 0.06)
	var rs_rot := Vector3(-0.24, 0.0, 0.0)

	if showcase_pose:
		# Lively charismatic lobby idle: rhythmic knee bounce, head sway, confident racket tap!
		var b := sin(t * 3.2)
		var b2 := sin(t * 1.6)
		pelv_y = absf(b) * 0.026 - 0.014
		pelv_rot = Vector3(0.03 * b, 0.12 * b2, 0.04 * b2)
		chest_rot = Vector3(-0.04 + 0.04 * b, 0.14 * b2, -0.04 * b2)
		h_rot = Vector3(0.05 * sin(t * 2.1), 0.15 * sin(t * 1.4), 0.08 * sin(t * 2.3))
		ru_rot = Vector3(-0.56 - 0.12 * b, -0.22, -0.16)
		lu_rot = Vector3(-0.28 + 0.08 * b, 0.14, 0.18)
		lt_rot = Vector3(0.14 + 0.06 * absf(b), 0.0, -0.05)
		ls_rot = Vector3(-0.24 - 0.10 * absf(b), 0.0, 0.0)
		rt_rot = Vector3(0.10 + 0.06 * absf(b), 0.0, 0.05)
		rs_rot = Vector3(-0.20 - 0.10 * absf(b), 0.0, 0.0)
	elif _swing_state == SwingState.SERVE_TOSS:
		# Authentic badminton underhand serve: left arm holds shuttle forward, right arm coils back then sweeps forward!
		var sp := clampf(_swing_elapsed / SERVE_TOSS_DURATION, 0.0, 1.0)
		pelv_y = -0.04
		pelv_rot = Vector3(-0.10, lerpf(-0.24, 0.18, sp), 0.0)
		chest_rot = Vector3(-0.14, lerpf(-0.34, 0.28, sp), 0.0)
		lu_rot = Vector3(lerpf(-0.82, -1.18, sp), 0.24, 0.14)
		ru_rot = Vector3(lerpf(0.68, -0.95, sp), -0.14, -0.16)
		lt_rot = Vector3(0.32, 0.0, -0.06)
		ls_rot = Vector3(-0.48, 0.0, 0.0)
		rt_rot = Vector3(-0.24, 0.0, 0.06)
		rs_rot = Vector3(-0.34, 0.0, 0.0)
	elif _swing_state == SwingState.SKILL_CHARGE:
		# Heroic anime Super Saiyan power-up pose: proud lifted chest, arms charging Ki, fierce gaze!
		pelv_y = -0.02
		pelv_rot = Vector3(0.08, -0.14, -0.04)
		chest_rot = Vector3(0.14, -0.22, -0.05)
		h_rot = Vector3(-0.08, 0.18, 0.05)
		ru_rot = Vector3(-1.48, -0.22, -0.32)
		lu_rot = Vector3(-1.12, 0.20, 0.26)
		lt_rot = Vector3(0.42, 0.0, -0.08)
		ls_rot = Vector3(-0.74, 0.0, 0.0)
		rt_rot = Vector3(-0.22, 0.0, 0.08)
		rs_rot = Vector3(-0.54, 0.0, 0.0)
	elif _swing_state == SwingState.WINDUP:
		# Continuous anticipation windup for ALL shots (Smash, Clear, Drop, Backhand, Lunge)!
		var wp := clampf(_swing_elapsed / maxf(0.01, _swing_windup_dur), 0.0, 1.0)
		if _swing_backhand:
			pelv_rot = Vector3(-0.10, lerpf(0.0, 0.36, wp), 0.06)
			chest_rot = Vector3(-0.14, lerpf(0.0, 0.56, wp), 0.08)
			ru_rot = Vector3(lerpf(-0.52, -1.05, wp), lerpf(-0.18, 0.78, wp), lerpf(-0.14, 0.32, wp))
			lu_rot = Vector3(lerpf(-0.30, 0.32, wp), 0.18, 0.26)
		elif _swing_is_lunge or _swing_is_low:
			pelv_y = lerpf(-0.03, -0.18, wp)
			pelv_rot = Vector3(-0.26 * wp, -0.22 * wp, -0.08 * wp)
			chest_rot = Vector3(-0.34 * wp, -0.32 * wp, -0.10 * wp)
			ru_rot = Vector3(lerpf(-0.45, 0.58, wp), -0.16, -0.22)
			lu_rot = Vector3(lerpf(-0.30, 0.65, wp), 0.20, 0.32)
			lt_rot = Vector3(lerpf(0.16, 0.92, wp), 0.0, -0.08)
			ls_rot = Vector3(lerpf(-0.28, -1.05, wp), 0.0, 0.0)
			rt_rot = Vector3(lerpf(0.12, -0.78, wp), 0.0, 0.08)
			rs_rot = Vector3(lerpf(-0.24, -0.55, wp), 0.0, 0.0)
		elif _swing_kind == &"smash":
			pelv_y = -0.04
			pelv_rot = Vector3(0.12 * wp, -0.32 * wp, -0.06 * wp)
			chest_rot = Vector3(0.24 * wp, -0.58 * wp, -0.10 * wp)
			ru_rot = Vector3(lerpf(-0.55, -2.15, wp), -0.24, -0.38)
			lu_rot = Vector3(lerpf(-0.35, -1.42, wp), 0.24, 0.28)
			lt_rot = Vector3(0.64 * wp, 0.0, -0.10)
			ls_rot = Vector3(-1.08 * wp, 0.0, 0.0)
			rt_rot = Vector3(-0.34 * wp, 0.0, 0.10)
			rs_rot = Vector3(-0.74 * wp, 0.0, 0.0)
		else:
			# Overhead Clear / Drop coil!
			pelv_rot = Vector3(0.08 * wp, -0.24 * wp, 0.0)
			chest_rot = Vector3(0.16 * wp, -0.44 * wp, -0.06 * wp)
			ru_rot = Vector3(lerpf(-0.52, -1.78, wp), -0.22, -0.30)
			lu_rot = Vector3(lerpf(-0.34, -1.05, wp), 0.22, 0.24)
	elif _swing_state == SwingState.ACTIVE_SWEEP or _swing_state == SwingState.SKILL_WINDUP:
		# Continuous lightning whip through shuttlecock contact!
		var ap := clampf(_skill_windup_prog if _swing_state == SwingState.SKILL_WINDUP else (_swing_elapsed / maxf(0.01, _swing_active_dur)), 0.0, 1.0)
		pelv_rot = Vector3(lerpf(0.10, -0.12, ap), lerpf(-0.28 * side_s, 0.28 * side_s, ap), 0.06 * side_s)
		chest_rot = Vector3(lerpf(0.20, -0.28, ap), lerpf(-0.52 * side_s, 0.56 * side_s, ap), 0.10 * side_s)
		if _swing_backhand:
			ru_rot = Vector3(lerpf(-1.05, -1.42, ap), lerpf(0.78, -0.48, ap), lerpf(0.32, -0.36, ap))
			lu_rot = Vector3(0.38, 0.22, 0.32)
		elif _swing_is_lunge or _swing_is_low:
			pelv_y = -0.18
			ru_rot = Vector3(lerpf(0.58, -1.35, ap), -0.12, -0.14)
			lu_rot = Vector3(0.72, 0.20, 0.34)
			lt_rot = Vector3(0.92, 0.0, -0.08)
			ls_rot = Vector3(-1.05, 0.0, 0.0)
			rt_rot = Vector3(-0.78, 0.0, 0.08)
			rs_rot = Vector3(-0.55, 0.0, 0.0)
		else:
			ru_rot = Vector3(lerpf(-2.10, -0.38, ap), lerpf(-0.22, 0.45, ap), lerpf(-0.34, 0.24, ap))
			lu_rot = Vector3(lerpf(-1.25, 0.42, ap), 0.20, 0.32)
			if not is_grounded:
				# Real mid-air scissor-kick leg swap!
				lt_rot = Vector3(lerpf(0.64, -0.48, ap), 0.0, -0.08)
				ls_rot = Vector3(lerpf(-1.08, -0.42, ap), 0.0, 0.0)
				rt_rot = Vector3(lerpf(-0.34, 0.68, ap), 0.0, 0.08)
				rs_rot = Vector3(lerpf(-0.74, -0.95, ap), 0.0, 0.0)
	elif _swing_state == SwingState.FOLLOW:
		# Smooth cross-body athletic follow-through recovering back into ready stance!
		var fp := clampf(_swing_elapsed / SWING_FOLLOW_DURATION, 0.0, 1.0)
		var efp := 1.0 - pow(1.0 - fp, 2.2)
		pelv_y = lerpf(-0.14 if (_swing_is_lunge or _swing_is_low) else -0.04, 0.0, efp)
		pelv_rot = Vector3(lerpf(-0.14, 0.0, efp), lerpf(0.32 * side_s, 0.0, efp), 0.0)
		chest_rot = Vector3(lerpf(-0.34, -0.06, efp), lerpf(0.62 * side_s, 0.0, efp), 0.0)
		ru_rot = Vector3(lerpf(0.32, -0.52, efp), lerpf(0.58 * side_s, -0.20, efp), lerpf(0.28 * side_s, -0.14, efp))
		lu_rot = Vector3(lerpf(0.45, -0.34, efp), 0.16, lerpf(0.34, 0.18, efp))
		if _swing_is_lunge or _swing_is_low:
			lt_rot = Vector3(lerpf(0.88, 0.16, efp), 0.0, -0.06)
			ls_rot = Vector3(lerpf(-1.00, -0.28, efp), 0.0, 0.0)
			rt_rot = Vector3(lerpf(-0.72, 0.12, efp), 0.0, 0.06)
			rs_rot = Vector3(lerpf(-0.50, -0.24, efp), 0.0, 0.0)
	elif not is_grounded:
		# Athletic airborne V-tuck jump stance!
		pelv_rot = Vector3(0.14, -0.24, 0.0)
		chest_rot = Vector3(0.24, -0.36, -0.05)
		ru_rot = Vector3(-1.82, -0.24, -0.34)
		lu_rot = Vector3(-1.22, 0.22, 0.26)
		lt_rot = Vector3(0.76, 0.0, -0.10)
		ls_rot = Vector3(-1.24, 0.0, 0.0)
		rt_rot = Vector3(0.38, 0.0, 0.10)
		rs_rot = Vector3(-0.96, 0.0, 0.0)
	elif _jump_charging:
		# Deep coiled crouch with real knee bend before explosive jump!
		var cf := clampf(_jump_charge_time / JUMP_CHARGE_MAX, 0.0, 1.0)
		pelv_y = -0.05 - cf * 0.16
		pelv_rot = Vector3(-0.20 - cf * 0.20, -0.16 * cf, 0.0)
		chest_rot = Vector3(-0.16 - cf * 0.22, -0.24 * cf, 0.0)
		ru_rot = Vector3(-0.48 - cf * 0.85, -0.22, -0.24)
		lu_rot = Vector3(-0.26 + cf * 0.52, 0.16, 0.22)
		lt_rot = Vector3(0.45 + cf * 0.62, 0.0, -0.08)
		ls_rot = Vector3(-0.82 - cf * 0.85, 0.0, 0.0)
		rt_rot = Vector3(0.38 + cf * 0.56, 0.0, 0.08)
		rs_rot = Vector3(-0.76 - cf * 0.80, 0.0, 0.0)
	elif _emote_state != 0 and _swing_state == SwingState.NONE:
		if _emote_state > 0:
			var hop := absf(sin(_emote_time * 8.5))
			pelv_y = hop * 0.09
			chest_rot = Vector3(0.12, sin(_emote_time * 6.0) * 0.26, sin(_emote_time * 6.0) * 0.08)
			h_rot = Vector3(0.14, 0.0, sin(_emote_time * 6.0) * 0.14)
			ru_rot = Vector3(-1.75, -0.18, -0.38)
			lu_rot = Vector3(-1.62, 0.18, 0.38)
			lt_rot = Vector3(hop * 0.52, 0.0, -0.08)
			ls_rot = Vector3(-hop * 0.95, 0.0, 0.0)
			rt_rot = Vector3(hop * 0.42, 0.0, 0.08)
			rs_rot = Vector3(-hop * 0.85, 0.0, 0.0)
		else:
			pelv_y = -0.06
			chest_rot = Vector3(-0.32, 0.0, 0.0)
			h_rot = Vector3(-0.28, sin(_emote_time * 7.5) * 0.18, 0.0)
			ru_rot = Vector3(-0.10, 0.0, -0.06)
			lu_rot = Vector3(-0.10, 0.0, 0.06)
	elif speed_abs > 0.22:
		# Authentic 8-Way Badminton Footwork: forward sprint, backpedal, chasse side-shuffle, and dash lean!
		var stride_amp := clampf(speed_abs / 4.8, 0.48, 1.15)
		var cadence := clampf(9.5 + speed_abs * 1.45, 9.5, 17.5)
		var ph := t * cadence
		var s := sin(ph)
		var c := cos(ph)
		var is_dash := _dash_timer > 0.0
		var is_strafe := absf(lat_spd) > absf(fwd_spd) * 1.15

		pelv_y = absf(s) * 0.052 * stride_amp - (0.09 if is_dash else 0.03)
		var lean_x := clampf(-fwd_spd * 0.042, -0.34, 0.22) - (0.20 if is_dash else 0.0)
		var bank_z := clampf(-lat_spd * 0.045, -0.28, 0.28)
		pelv_rot = Vector3(lean_x * 0.45, -s * 0.16 * stride_amp, bank_z * 0.55)
		chest_rot = Vector3(lean_x * 0.65, s * 0.22 * stride_amp + clampf(lat_spd * 0.038, -0.28, 0.28), bank_z * 0.55)

		if is_strafe:
			# Crisp lateral chasse badminton side-shuffle!
			var sp_s := absf(s) * 0.55 * stride_amp
			lt_rot = Vector3(0.24 + s * 0.30 * stride_amp, 0.0, -0.10 - sp_s)
			ls_rot = Vector3(-0.42 - sp_s * 0.85, 0.0, 0.0)
			rt_rot = Vector3(0.24 - s * 0.30 * stride_amp, 0.0, 0.10 + sp_s)
			rs_rot = Vector3(-0.42 - sp_s * 0.85, 0.0, 0.0)
		else:
			var sdir := 1.0 if fwd_spd >= -0.25 else -0.82
			lt_rot = Vector3(s * 0.92 * stride_amp * sdir, 0.0, -0.05)
			ls_rot = Vector3(-maxf(0.0, -c * sdir) * 1.28 * stride_amp - 0.18, 0.0, 0.0)
			rt_rot = Vector3(-s * 0.92 * stride_amp * sdir, 0.0, 0.05)
			rs_rot = Vector3(-maxf(0.0, c * sdir) * 1.28 * stride_amp - 0.18, 0.0, 0.0)

		# Athletic pumping arms while running (right arm keeps racket ready up-front!)
		lu_rot = Vector3(-0.28 + s * 0.72 * stride_amp, 0.16, 0.22)
		ru_rot = Vector3(-0.56 - s * 0.32 * stride_amp, -0.20, -0.16)
	else:
		# Active split-step badminton ready bounce!
		var sb := absf(sin(t * 4.4))
		pelv_y = -0.025 - sb * 0.024
		lt_rot = Vector3(0.20 + sb * 0.08, 0.0, -0.06)
		ls_rot = Vector3(-0.36 - sb * 0.14, 0.0, 0.0)
		rt_rot = Vector3(0.18 + sb * 0.08, 0.0, 0.06)
		rs_rot = Vector3(-0.34 - sb * 0.14, 0.0, 0.0)

	if _b_pelvis >= 0:
		var target_p := _pelvis_rest_pos + Vector3(0.0, pelv_y, 0.0)
		_skeleton.set_bone_pose_position(_b_pelvis, _skeleton.get_bone_pose_position(_b_pelvis).lerp(target_p, k))
	# Keep Forearm/Hand neutral (0) so thin chibi wrists/fingers stay 100% plump & un-deformed!
	_set_bone_slerp(_b_pelvis, pelv_rot, k)
	_set_bone_slerp(_b_chest, chest_rot, k)
	_set_bone_slerp(_b_head, h_rot, k)
	_set_bone_slerp(_b_lu_arm, lu_rot, k)
	_set_bone_slerp(_b_l_fore, Vector3.ZERO, k)
	_set_bone_slerp(_b_l_hand, Vector3.ZERO, k)
	_set_bone_slerp(_b_ru_arm, ru_rot, k)
	_set_bone_slerp(_b_r_fore, Vector3.ZERO, k)
	_set_bone_slerp(_b_r_hand, Vector3.ZERO, k)
	_set_bone_slerp(_b_l_thigh, lt_rot, k)
	_set_bone_slerp(_b_l_shin, ls_rot, k)
	_set_bone_slerp(_b_r_thigh, rt_rot, k)
	_set_bone_slerp(_b_r_shin, rs_rot, k)

	_step_live_expressions(dt, want_action)


func _step_live_expressions(dt: float, want_action: bool) -> void:
	if _face_overlay_mesh == null and _mood_icon_sprite == null:
		return
	var safe_dt := minf(dt, 0.05)
	_blink_timer -= safe_dt
	if _blink_remain > 0.0:
		_blink_remain -= safe_dt
	elif _blink_timer <= 0.0:
		_blink_remain = 0.13
		_blink_timer = 2.6 + fmod(absf(sin(_anim_time * 13.7 + float(player_id))), 1.0) * 2.1

	# Priority: Win Joy > Loss/Exhausted Dizzy > Smash/Skill Action > Auto-Blink > Natural Open TRELLIS Face
	var expr_key := ""
	var mood_key := ""
	if _emote_state > 0:
		expr_key = "happy"
		mood_key = "joy"
	elif _emote_state < 0 or stamina_exhausted:
		expr_key = "dizzy"
		mood_key = "sweat"
	elif want_action or _swing_state == SwingState.SKILL_CHARGE or _swing_state == SwingState.SKILL_WINDUP:
		expr_key = "action"
		if skill_ready or _swing_state == SwingState.SKILL_CHARGE:
			mood_key = "sparkle"
	else:
		if _blink_remain > 0.0:
			expr_key = "blink"
		if skill_ready:
			mood_key = "sparkle"
		elif stamina < 32.0:
			mood_key = "sweat"

	if _face_overlay_mesh != null and _face_overlay_mat != null:
		if _face_mat != null:
			_face_overlay_mesh.visible = false
		elif expr_key != _cur_expr_key:
			_cur_expr_key = expr_key
			if expr_key == "":
				_face_overlay_mesh.visible = false
			else:
				var p := "res://assets/textures/expressions/expr_%s.png" % expr_key
				var tex := _load_tex_cached(p)
				if tex != null:
					_face_overlay_mat.albedo_texture = tex
					_face_overlay_mesh.visible = true
				else:
					_face_overlay_mesh.visible = false

	if _mood_icon_sprite != null:
		if mood_key != _cur_mood_key:
			_cur_mood_key = mood_key
			if mood_key == "":
				_mood_icon_sprite.visible = false
			else:
				var mp := "res://assets/textures/expressions/mood_%s.png" % mood_key
				var mtex := _load_tex_cached(mp)
				if mtex != null:
					_mood_icon_sprite.texture = mtex
					_mood_icon_sprite.visible = true
				else:
					_mood_icon_sprite.visible = false
		if _mood_icon_sprite.visible:
			_mood_icon_sprite.position.y = 0.48 + sin(_anim_time * 6.4) * 0.035
			var sc := 0.92 + sin(_anim_time * 8.2) * 0.08
			_mood_icon_sprite.scale = Vector3.ONE * sc


func reset_to(pos: Vector3) -> void:
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	vel_xz = Vector2.ZERO
	_prev_vel_xz = Vector2.ZERO
	_accel_bank = Vector2.ZERO
	vel_y = 0.0
	is_grounded = true
	hit_cooldown = 0.0
	dash_cooldown = 0.0
	stamina = 100.0
	stamina_exhausted = false
	_stamina_regen_delay = 0.0
	_spam_heat = 0.0
	_spam_decay_timer = 0.0
	_jump_cooldown = 0.0
	_jump_charging = false
	_jump_charge_time = 0.0
	_jump_charge_hold_total = 0.0
	_prev_jump_held = false
	_jump_was_fake = false
	_jump_auto_leap = false
	_jump_peak_y = 0.0
	_landing_slow_timer = 0.0
	if _jump_charge_root != null:
		_jump_charge_root.visible = false
	_dash_timer = 0.0
	_dash_vel = Vector2.ZERO
	_swing_state = SwingState.NONE
	_swing_elapsed = 0.0
	_swing_skill_id = &""
	_swing_serve_style = &"clear"
	_skill_windup_prog = 0.0
	_last_contact_d_flat = 0.0
	_last_contact_dy = 0.0
	_last_contact_along_fwd = 0.0
	_last_contact_timing_err = 0.0
	_jump_buffer = 0.0
	_shot_buffer_timer = 0.0
	_lunge_timer = 0.0
	_lunge_vel = Vector2.ZERO
	_land_squash = 0.0
	_takeoff_stretch = 0.0
	_emote_state = 0
	_emote_time = 0.0
	clear_combat_statuses()
	_in_match_sim = true
	_visual_root.rotation = Vector3(0.0, 0.0 if team == 0 else PI, 0.0)
	_animate_chibi(1.0, Vector2.ZERO, false)


func enter_skill_cinematic(aim_world: Vector2, has_aim: bool, shuttle: Shuttlecock) -> void:
	# Dramatic Hero Ultimate Pose tailored to each Hero's unique archetype!
	var sk := get_hero_skill_cfg()
	var sid: StringName = sk["skill_id"]
	_swing_state = SwingState.SKILL_CHARGE
	_swing_elapsed = 0.0
	_swing_kind = &"smash"
	_swing_skill_id = sid
	_swing_aim_world = aim_world
	_swing_has_aim = has_aim
	_swing_is_jump_smash = sid != &"dragon_thunder"
	_swing_backhand = false
	_swing_is_lunge = false
	_swing_is_low = false
	_lunge_timer = 0.0
	vel_xz = Vector2.ZERO
	last_blink_origin = global_position

	var sk_max_x := MatchModeData.DOUBLES_HALF_WIDTH + 0.35
	var sk_max_z := MatchModeData.BACK_BOUNDARY_LINE - 0.10

	if sid == &"dragon_thunder":
		# Super-Saiyan Dragon Overdrive Transformation right on the spot!
		global_position.y = maxf(global_position.y, 0.35)
		is_grounded = false
		vel_y = 1.6
	elif sid == &"plasma_zigzag" and shuttle != null and shuttle.active_in_flight:
		# THUNDER BLINK: Instant Lightning Teleport across the entire court right onto the shuttle (strictly behind net!)
		var tx := clampf(shuttle.global_position.x, -sk_max_x, sk_max_x)
		var tz := clampf(shuttle.global_position.z + (0.48 if team == 0 else -0.48), 0.64 if team == 0 else -sk_max_z, sk_max_z if team == 0 else -0.64)
		global_position = Vector3(tx, clampf(maxf(0.45, shuttle.global_position.y - 1.15), 0.45, 1.45), tz)
		is_grounded = false
		vel_y = 1.4
	elif sid == &"imperial_phoenix" and shuttle != null and shuttle.active_in_flight:
		# PHOENIX REBIRTH: Miracle floor-rescue dive right beneath even a 12cm-high shuttle (strictly behind net!)
		var target_pos := Vector3(shuttle.global_position.x, global_position.y, shuttle.global_position.z)
		var delta_xz := Vector2(target_pos.x - global_position.x, target_pos.z - global_position.z)
		if delta_xz.length() > 0.45:
			var step := delta_xz.normalized() * minf(delta_xz.length() - 0.35, 4.2)
			global_position.x = clampf(global_position.x + step.x, -sk_max_x, sk_max_x)
			global_position.z = clampf(global_position.z + step.y, 0.64 if team == 0 else -sk_max_z, sk_max_z if team == 0 else -0.64)
		global_position.y = clampf(maxf(0.30, shuttle.global_position.y - 0.50), 0.30, 1.35)
		dash_cooldown = 0.0
		is_grounded = false
		vel_y = 1.8
	elif shuttle != null and shuttle.active_in_flight:
		var target_pos := Vector3(shuttle.global_position.x, global_position.y, shuttle.global_position.z)
		var delta_xz := Vector2(target_pos.x - global_position.x, target_pos.z - global_position.z)
		if delta_xz.length() > 0.55:
			var step := delta_xz.normalized() * minf(delta_xz.length() - 0.42, 2.55)
			global_position.x = clampf(global_position.x + step.x, -sk_max_x, sk_max_x)
			global_position.z = clampf(global_position.z + step.y, 0.64 if team == 0 else -sk_max_z, sk_max_z if team == 0 else -0.64)
		global_position.y = clampf(maxf(global_position.y, shuttle.global_position.y - 1.30), 0.72, 1.55)
		is_grounded = false
		vel_y = 1.4
	else:
		global_position.y = maxf(global_position.y, 0.95)
		is_grounded = false
		vel_y = 1.2

	set_aura_state(2.1, sk["primary_color"] as Color)
	_animate_chibi(0.5, Vector2.ZERO, false)


func exit_skill_cinematic() -> void:
	# Cleanly release Hero from SKILL_CHARGE / SKILL_WINDUP (CRITICAL for Iron Ren Overdrive & aborted cut-ins!)
	if _swing_state == SwingState.SKILL_CHARGE or _swing_state == SwingState.SKILL_WINDUP:
		_swing_state = SwingState.NONE
		_swing_elapsed = 0.0
		_swing_skill_id = &""
		_skill_windup_prog = 0.0
	var want_aura := 1.45 if _overdrive_timer > 0.0 else (0.52 if skill_ready else 0.0)
	var want_col := Color(1.0, 0.84, 0.16) if _overdrive_timer > 0.0 else _aura_color
	set_aura_state(want_aura, want_col)


func step_skill_charge_visual(real_dt: float) -> void:
	_anim_time += real_dt
	_animate_chibi(real_dt, Vector2.ZERO, false)
	var sh_sc := clampf(1.0 - global_position.y * 0.14, 0.45, 1.0) * _char_scale_mult
	_shadow_disc.position.y = -global_position.y + 0.016
	_shadow_disc.scale = Vector3(sh_sc, 1.0, sh_sc)
	_selection_ring.position.y = -global_position.y + 0.022
	_step_local_marker()
	if _skill_ready_ring != null:
		_skill_ready_ring.position.y = -global_position.y + 0.030


func enter_skill_windup() -> void:
	_swing_state = SwingState.SKILL_WINDUP
	_skill_windup_prog = 0.0


func step_skill_windup_visual(real_dt: float, progress: float) -> void:
	_anim_time += real_dt
	_skill_windup_prog = clampf(progress, 0.0, 1.0)
	_animate_chibi(real_dt, Vector2.ZERO, false)
	var sh_sc := clampf(1.0 - global_position.y * 0.14, 0.45, 1.0) * _char_scale_mult
	_shadow_disc.position.y = -global_position.y + 0.016
	_shadow_disc.scale = Vector3(sh_sc, 1.0, sh_sc)
	_selection_ring.position.y = -global_position.y + 0.022
	_step_local_marker()


func execute_skill_strike(shuttle: Shuttlecock, mode: MatchModeData, rules: MatchRules) -> void:
	var sk := get_hero_skill_cfg()
	var skill_id: StringName = sk["skill_id"]
	var drag_sc: float = float(sk["drag_scale"])
	var tf: float = float(sk["flight_time"])
	var curve_ax: float = float(sk["curve_accel_x"])
	var p_brake_t: float = float(sk.get("phantom_brake_time", -1.0))
	var p_brake_d: float = float(sk.get("phantom_brake_drag", 1.0))
	var zigzag_t: float = float(sk.get("zigzag_flip_time", -1.0))
	var grav_t: float = float(sk.get("gravity_boost_time", -1.0))
	var grav_m: float = float(sk.get("gravity_boost_mult", 1.0))
	var net_m: float = float(sk.get("net_margin", 0.14))

	var fwd_z := -1.0 if team == 0 else 1.0
	var rally_w := mode.get_rally_half_width()
	var tx: float
	var tz: float
	var tz_min := float(sk["target_z_min"])
	var tz_max := float(sk["target_z_max"])
	if is_human and _swing_has_aim:
		tx = clampf(_swing_aim_world.x, -rally_w * 0.92, rally_w * 0.92)
		if team == 0:
			tz = clampf(_swing_aim_world.y, tz_min, tz_max)
		else:
			tz = clampf(_swing_aim_world.y, absf(tz_max), absf(tz_min))
	else:
		var cross := -signf(global_position.x) if absf(global_position.x) > 0.45 else (1.0 if randf() < 0.5 else -1.0)
		tx = cross * randf_range(rally_w * 0.45, rally_w * 0.86)
		tz = fwd_z * randf_range(absf(tz_max), absf(tz_min))

	if absf(curve_ax) > 0.1:
		var curve_sign := 1.0 if tx >= global_position.x else -1.0
		if zigzag_t >= 0.0:
			# Zigzag fakes AWAY first, then snaps sharply TOWARD the aimed corner after polarity flip!
			curve_sign = -curve_sign
		curve_ax = absf(curve_ax) * curve_sign

	var contact_pos := shuttle.global_position if shuttle != null else (global_position + Vector3(0.0, 1.6, fwd_z * 0.4))
	contact_pos.y = maxf(contact_pos.y, 1.80)
	# Strictly keep strike origin on striker's half of the net so NO skill can ever self-fault on Z=0!
	if team == 0:
		contact_pos.z = maxf(contact_pos.z, 0.46)
	else:
		contact_pos.z = minf(contact_pos.z, -0.46)
	contact_pos.x = clampf(contact_pos.x, -rally_w - 0.45, rally_w + 0.45)
	if shuttle != null:
		shuttle.global_position = contact_pos

	var solved := ShuttleSolver.solve_guaranteed_skill_velocity(
		contact_pos,
		Vector2(tx, tz),
		tf,
		_physics,
		mode,
		drag_sc,
		curve_ax,
		p_brake_t,
		p_brake_d,
		zigzag_t,
		grav_t,
		grav_m,
		net_m,
		skill_id == &"phantom_mirage"
	)
	var v: Vector3 = solved["vel"]
	p_brake_t = float(solved["phantom_brake_time"])

	_swing_state = SwingState.FOLLOW
	_swing_elapsed = 0.0
	_swing_kind = &"smash"
	hit_cooldown = _physics.hit_cooldown
	set_aura_state(1.45 if _overdrive_timer > 0.0 else 0.0, Color(1.0, 0.84, 0.16) if _overdrive_timer > 0.0 else _aura_color)

	shuttle_struck.emit(self, contact_pos, v, &"smash", drag_sc, true, skill_id, curve_ax, p_brake_t, p_brake_d, true, str(sk["title"]) + "!", zigzag_t, grav_t, grav_m)
	# Nova Sora: Arm Real Spatial Black-Hole Portal Warp! Shuttle vanishes into Entry Portal and drops clearly from Exit Portal!
	if skill_id == &"gravity_nova" and shuttle != null:
		var shift_dir := -1.0 if tx >= 0.0 else 1.0
		var exit_x := clampf(tx + shift_dir * randf_range(1.15, 1.75), -(rally_w - 0.35), rally_w - 0.35)
		var exit_z := clampf(tz, -5.9 if fwd_z < 0.0 else 2.0, -2.0 if fwd_z < 0.0 else 5.9)
		shuttle.arm_spatial_warp(0.32, Vector3(exit_x, 3.35, exit_z))


func step_settle(dt: float) -> void:
	_anim_time += dt
	_emote_time += dt
	_land_squash = maxf(0.0, _land_squash - dt * 5.2)
	_takeoff_stretch = maxf(0.0, _takeoff_stretch - dt * 6.5)

	if not is_grounded:
		vel_y -= _physics.player_gravity * dt
		global_position.y += vel_y * dt
		if global_position.y <= 0.0:
			global_position.y = 0.0
			vel_y = 0.0
			is_grounded = true
			_land_squash = 0.72
			landed.emit(self, global_position)
	vel_xz = vel_xz.lerp(Vector2.ZERO, 1.0 - exp(-10.0 * dt))
	global_position.x += vel_xz.x * dt
	global_position.z += vel_xz.y * dt
	var sh_sc := clampf(1.0 - global_position.y * 0.14, 0.45, 1.0) * _char_scale_mult
	_shadow_disc.position.y = -global_position.y + 0.016
	_shadow_disc.scale = Vector3(sh_sc, 1.0, sh_sc)
	_selection_ring.position.y = -global_position.y + 0.022
	_step_local_marker()
	if _skill_ready_ring != null:
		_skill_ready_ring.visible = false
	if _smash_cue_ring != null:
		_smash_cue_ring.visible = false
	if _stamina_warn_ring != null:
		_stamina_warn_ring.visible = false
	if _jump_charge_root != null:
		_jump_charge_root.visible = false
	_jump_charging = false
	_jump_charge_time = 0.0
	_animate_chibi(dt, Vector2.ZERO, false)


func _spam_cost_mult() -> float:
	return 1.0 + maxf(0.0, _spam_heat - 0.5) * 0.35


func _consume_stamina(amount: float, delay_sec: float = 0.30) -> void:
	var cost := amount * (0.65 if _overdrive_timer > 0.0 else 1.0)
	stamina = maxf(0.0, stamina - cost)
	_stamina_regen_delay = maxf(_stamina_regen_delay, delay_sec)
	if stamina <= 14.0:
		stamina_exhausted = true


func refund_stamina(amount: float) -> void:
	stamina = minf(100.0, stamina + amount)
	if stamina_exhausted and stamina >= 25.0:
		stamina_exhausted = false


func sync_remote_stamina(host_stamina: float, host_exhausted: bool) -> void:
	var clamped := clampf(host_stamina, 0.0, 100.0)
	if absf(clamped - stamina) > 12.0:
		stamina = lerpf(stamina, clamped, 0.55)
	elif absf(clamped - stamina) > 4.0:
		stamina = lerpf(stamina, clamped, 0.25)
	if host_exhausted and stamina < 24.0:
		stamina_exhausted = true
	elif not host_exhausted and stamina >= 25.0:
		stamina_exhausted = false


func _step_stamina_and_jump_timers(dt: float, move_len_sq: float) -> void:
	_jump_cooldown = maxf(0.0, _jump_cooldown - dt)
	_landing_slow_timer = maxf(0.0, _landing_slow_timer - dt)
	_stamina_regen_delay = maxf(0.0, _stamina_regen_delay - dt)
	if _spam_decay_timer > 0.0:
		_spam_decay_timer = maxf(0.0, _spam_decay_timer - dt)
	elif _spam_heat > 0.0:
		_spam_heat = maxf(0.0, _spam_heat - dt * 1.35)
	if is_grounded and _stamina_regen_delay <= 0.0:
		var regen_rate := 30.0 if move_len_sq < 0.04 else 19.0
		stamina = minf(100.0, stamina + regen_rate * dt)
	if stamina_exhausted and stamina >= 25.0:
		stamina_exhausted = false


func _update_stamina_warn_ring() -> void:
	if _stamina_warn_ring == null:
		return
	var warn_thresh := 50.0 if PlatformProfile.is_mobile() else 35.0
	var show_warn := is_local_viewer and (stamina_exhausted or stamina < warn_thresh)
	_stamina_warn_ring.visible = show_warn
	if not show_warn:
		return
	_stamina_warn_ring.position.y = -global_position.y + 0.024
	if stamina_exhausted:
		var p := 0.55 + 0.45 * absf(sin(_anim_time * 12.0))
		_stamina_warn_mat.albedo_color = Color(1.0, 0.24, 0.24, p)
		var sc := 1.0 + 0.08 * sin(_anim_time * 12.0)
		_stamina_warn_ring.scale = Vector3(sc, 0.12, sc)
	else:
		var frac := clampf((warn_thresh - stamina) / maxf(warn_thresh - 15.0, 1.0), 0.25, 1.0)
		_stamina_warn_mat.albedo_color = Color(1.0, 0.72, 0.18, 0.65 * frac)
		_stamina_warn_ring.scale = Vector3(1.0, 0.12, 1.0)


func _update_jump_charge_bar() -> void:
	if _jump_charge_root == null or _jump_charge_fill == null:
		return
	var show_bar := is_local_viewer and _jump_charging and is_grounded
	_jump_charge_root.visible = show_bar
	if not show_bar:
		return
	var cf := clampf(_jump_charge_time / JUMP_CHARGE_MAX, 0.0, 1.0)
	var fill_frac := clampf(cf, 0.04, 1.0)
	_jump_charge_fill.scale = Vector3(fill_frac, 1.0, 1.0)
	_jump_charge_fill.position.x = -0.55 + 0.55 * fill_frac
	var col: Color
	if _jump_charge_time < JUMP_FAKE_THRESHOLD:
		col = Color(0.24, 0.90, 1.0, 0.98) # Cyan = Fake Jump zone
	elif cf < 0.85:
		col = Color(0.26, 0.96, 0.62, 0.98).lerp(Color(1.0, 0.86, 0.22, 0.98), (cf - 0.30) / 0.55)
	else:
		col = Color(1.0, 0.44, 0.14, 1.0) # Fiery Orange = MAX JUMP SMASH!
	_jump_charge_fill_mat.albedo_color = col
	_jump_charge_fill_mat.emission = col
	_jump_charge_fill_mat.emission_energy_multiplier = 1.9 if cf >= 0.85 else 1.25


func _launch_charged_jump(charge_sec: float, input: InputFrame, rules: MatchRules, shuttle: Shuttlecock, dist_to_sh: float) -> void:
	_jump_charging = false
	_jump_charge_time = 0.0
	_jump_charge_hold_total = 0.0
	if _jump_charge_root != null:
		_jump_charge_root.visible = false
	if _swing_state == SwingState.FOLLOW:
		_swing_state = SwingState.NONE

	var spam_h := clampf(1.0 - maxf(0.0, _spam_heat - 0.5) * 0.16, 0.64, 1.0)
	var od_h := 1.08 if _overdrive_timer > 0.0 else 1.0
	if charge_sec < JUMP_FAKE_THRESHOLD:
		# QUICK TAP SPACE -> FAKE JUMP (low crisp hop ~0.24m, fast landing, low stamina!)
		_jump_was_fake = true
		_consume_stamina(8.0 * _spam_cost_mult(), 0.40)
		vel_y = 3.25 * spam_h
		_takeoff_stretch = 0.42
	else:
		# HELD SPACE -> PROGRESSIVE HEIGHT JUMP (0.52m -> 1.05m proportional to hold duration!)
		_jump_was_fake = false
		var t := clampf((charge_sec - JUMP_FAKE_THRESHOLD) / maxf(0.01, JUMP_CHARGE_MAX - JUMP_FAKE_THRESHOLD), 0.0, 1.0)
		var base_vy := lerpf(4.65, 6.60, t)
		var stam_cost := lerpf(14.0, 27.0, t) * _spam_cost_mult()
		_consume_stamina(stam_cost, 0.55)
		vel_y = base_vy * spam_h * od_h
		_takeoff_stretch = lerpf(0.60, 0.90, t)

	is_grounded = false
	_jump_auto_leap = false
	_jump_peak_y = 0.0

	# Gentle Jump-Intercept micro-assist ONLY on charged real jumps (not fake jumps) when shuttle is in front!
	if not _jump_was_fake and rules != null and rules.phase == MatchRules.Phase.RALLY and shuttle != null and shuttle.active_in_flight and not shuttle.is_serve_toss and rules.last_hitter_team != team:
		var fwd_z := -1.0 if team == 0 else 1.0
		var along_fwd := (shuttle.global_position.z - global_position.z) * fwd_z
		var intercept_pos := shuttle.global_position + shuttle.velocity * 0.16
		var to_int := Vector2(intercept_pos.x - global_position.x, intercept_pos.z - global_position.z)
		var d_int := to_int.length()
		if along_fwd >= -0.25 and d_int > 0.30 and d_int <= 2.25 and shuttle.global_position.y >= 1.18 and shuttle.global_position.y <= 3.15:
			var assist_spd := minf(d_int * 1.20, 1.85)
			vel_xz = vel_xz.lerp(to_int.normalized() * assist_spd + input.move_xz * 2.0, 0.28)

	var smash_win := (not _jump_was_fake) and rules != null and rules.phase == MatchRules.Phase.RALLY and shuttle != null and shuttle.active_in_flight and not shuttle.is_serve_toss and dist_to_sh <= 2.95 and shuttle.global_position.y >= 1.22 and shuttle.global_position.y <= 3.15
	jumped.emit(self, global_position, smash_win)


func _try_takeoff_jump(dt: float, input: InputFrame, rules: MatchRules, shuttle: Shuttlecock, dist_to_sh: float) -> void:
	var jump_pressed := input.has_action(InputFrame.ACTION_JUMP)
	var jump_held := input.has_action(InputFrame.ACTION_JUMP_HELD)
	var rising_edge := jump_pressed or (jump_held and not _prev_jump_held)
	_prev_jump_held = jump_held

	if rising_edge:
		_jump_buffer = 0.16

	# Cancel charge cleanly if player swings, dashes, enters SERVE, or leaves ground
	var can_ground_charge := is_grounded and rules != null and rules.phase != MatchRules.Phase.SERVE and (_swing_state == SwingState.NONE or _swing_state == SwingState.FOLLOW)
	if not can_ground_charge:
		if rules != null and rules.phase == MatchRules.Phase.SERVE:
			_jump_buffer = 0.0
		if _jump_charging:
			_jump_charging = false
			_jump_charge_time = 0.0
			_jump_charge_hold_total = 0.0
		_update_jump_charge_bar()
		return

	# Already charging on ground: keep filling bar while Space is held; release Space to launch!
	if _jump_charging:
		if jump_held:
			_jump_charge_time = minf(_jump_charge_time + dt, JUMP_CHARGE_MAX)
			_jump_charge_hold_total += dt
			# Gentle tension stamina sip if holding at full max charge
			if _jump_charge_time >= JUMP_CHARGE_MAX:
				_consume_stamina(8.0 * dt, 0.35)
			if _jump_charge_hold_total >= JUMP_CHARGE_AUTO_RELEASE or stamina_exhausted:
				_launch_charged_jump(_jump_charge_time, input, rules, shuttle, dist_to_sh)
		else:
			_launch_charged_jump(_jump_charge_time, input, rules, shuttle, dist_to_sh)
		_update_jump_charge_bar()
		return

	# Start charging (or instant Fake Jump on ultra-fast <16ms tap where Space already released!)
	if _jump_buffer > 0.0 and _jump_cooldown <= 0.0:
		if stamina_exhausted or stamina < 10.0:
			_jump_buffer = 0.0
			_update_jump_charge_bar()
			return
		_jump_buffer = 0.0
		if jump_held:
			_jump_charging = true
			_jump_charge_time = 0.0
			_jump_charge_hold_total = 0.0
		else:
			# Ultra-fast tap pressed & released inside 1 frame -> immediate Fake Jump!
			_launch_charged_jump(0.02, input, rules, shuttle, dist_to_sh)
	_update_jump_charge_bar()


func _step_vertical_jump_physics(dt: float, _jump_held: bool = false) -> void:
	if is_grounded:
		return
	# Clean, smooth parabolic jump arc proportional to ground charge (ZERO mid-air velocity chopping!)
	var grav_mult := 1.15 if _jump_was_fake else (0.88 if absf(vel_y) < 1.5 else 1.04)
	vel_y -= _physics.player_gravity * grav_mult * dt
	global_position.y += vel_y * dt
	_jump_peak_y = maxf(_jump_peak_y, global_position.y)

	if global_position.y <= 0.0:
		global_position.y = 0.0
		vel_y = 0.0
		is_grounded = true
		var is_real_jump := (not _jump_was_fake) and _jump_peak_y >= 0.42
		if is_real_jump:
			_spam_heat = minf(_spam_heat + 1.0, 3.0)
			_spam_decay_timer = 2.2
			_jump_cooldown = 0.44 + maxf(0.0, _spam_heat - 1.0) * 0.28
			_landing_slow_timer = 0.16
			_land_squash = 0.82
		else:
			# Fake Jump lands fast & light, still adds light anti-mash heat + 0.22s cooldown
			_spam_heat = minf(_spam_heat + 0.40, 3.0)
			_spam_decay_timer = 1.8
			_jump_cooldown = 0.22 + maxf(0.0, _spam_heat - 0.5) * 0.10
			_land_squash = 0.42
		_jump_auto_leap = false
		landed.emit(self, global_position)


func step_simulation(
	dt: float,
	input: InputFrame,
	shuttle: Shuttlecock,
	mode: MatchModeData,
	rules: MatchRules,
	is_server: bool
) -> void:
	_in_match_sim = true
	_emote_state = 0
	_anim_time += dt
	hit_cooldown = maxf(0.0, hit_cooldown - dt)
	dash_cooldown = maxf(0.0, dash_cooldown - dt)
	_chill_timer = maxf(0.0, _chill_timer - dt)
	_overdrive_timer = maxf(0.0, _overdrive_timer - dt)
	_dash_locked_timer = maxf(0.0, _dash_locked_timer - dt)
	_time_slow_timer = maxf(0.0, _time_slow_timer - dt)
	_haste_timer = maxf(0.0, _haste_timer - dt)
	_jump_buffer = maxf(0.0, _jump_buffer - dt)
	_step_stamina_and_jump_timers(dt, input.move_xz.length_squared())
	var prev_shot_buf := _shot_buffer_timer
	_shot_buffer_timer = maxf(0.0, _shot_buffer_timer - dt)
	_skill_hint_cd = maxf(0.0, _skill_hint_cd - dt)
	if prev_shot_buf > 0.0 and _shot_buffer_timer <= 0.0 and _shot_buffer_is_skill:
		_shot_buffer_is_skill = false
		if is_local_viewer and skill_ready and _skill_hint_cd <= 0.0:
			_skill_hint_cd = 1.25
			var sk_act := "chạm TUYỆT KỸ!" if PlatformProfile.is_mobile() else "bấm [Q]!"
			var h_msg := ("Chờ cầu bay sang sân bạn rồi " + sk_act) if (rules.last_hitter_team == team or (team == 0 and shuttle.global_position.z < -0.15) or (team == 1 and shuttle.global_position.z > 0.15)) else ("Di chuyển lại gần cầu hơn rồi " + sk_act)
			skill_blocked.emit(self, h_msg)
	_land_squash = maxf(0.0, _land_squash - dt * 5.5)
	_takeoff_stretch = maxf(0.0, _takeoff_stretch - dt * 7.0)

	if shuttle != null:
		_gaze_world_target = shuttle.global_position
		_has_gaze_target = true

	# Update Hero Skill Ready ambient ring & rim aura!
	if _skill_ready_ring != null:
		_skill_ready_ring.visible = skill_ready and _swing_state != SwingState.SKILL_CHARGE
		if _skill_ready_ring.visible:
			_skill_ready_ring.position.y = -global_position.y + 0.030
			var sc := 1.0 + sin(_anim_time * 7.5) * 0.08
			_skill_ready_ring.scale = Vector3(sc, 0.14, sc)
	if _swing_state != SwingState.SKILL_CHARGE:
		var want_aura := 1.45 if _overdrive_timer > 0.0 else (0.52 if skill_ready else 0.0)
		var want_col := Color(1.0, 0.84, 0.16) if _overdrive_timer > 0.0 else _aura_color
		if absf(_aura_strength - want_aura) > 0.01:
			set_aura_state(want_aura, want_col)

	# Show live aim reticle & Jump-Smash readiness cue for local viewer human player!
	var dist_to_sh := Vector2(shuttle.global_position.x - global_position.x, shuttle.global_position.z - global_position.z).length()
	var on_my_half := (team == 0 and shuttle.global_position.z > -0.35) or (team == 1 and shuttle.global_position.z < 0.35)
	var smash_ready := rules.phase == MatchRules.Phase.RALLY and shuttle.active_in_flight and not shuttle.is_serve_toss and rules.last_hitter_team != team and shuttle.global_position.y >= 1.24 and shuttle.global_position.y <= 3.15 and on_my_half and dist_to_sh <= 3.1 and not stamina_exhausted

	if is_local_viewer and _smash_cue_ring != null:
		_smash_cue_ring.visible = smash_ready and is_grounded
		if _smash_cue_ring.visible:
			_smash_cue_ring.position.y = -global_position.y + 0.026
			var cs := 1.0 + sin(_anim_time * 13.0) * 0.10
			_smash_cue_ring.scale = Vector3(cs, 0.12, cs)
	_update_stamina_warn_ring()

	if _aim_reticle != null:
		_aim_reticle.visible = is_local_viewer and input.has_aim
		if _aim_reticle.visible:
			var is_mob_r := PlatformProfile.is_mobile()
			_aim_reticle.global_position = Vector3(input.aim_world.x, 0.028, input.aim_world.y)
			var base_sc := 1.05 if is_mob_r else 1.0
			var pulse := base_sc * (1.0 + sin(_anim_time * (12.0 if smash_ready else 4.0)) * (0.12 if smash_ready else 0.04))
			_aim_reticle.scale = Vector3(pulse, 1.0, pulse)
			if _aim_reticle_mat != null:
				var alpha_m := 0.96
				if skill_ready and smash_ready:
					_aim_reticle_mat.albedo_color = Color(_aura_color.r * 1.5, _aura_color.g * 1.5, _aura_color.b * 1.5, alpha_m)
				elif smash_ready or (is_mob_r and not is_grounded):
					_aim_reticle_mat.albedo_color = Color(1.0, 0.42, 0.14, alpha_m)
				else:
					_aim_reticle_mat.albedo_color = Color(0.24, 0.96, 1.0, alpha_m) if is_mob_r else Color(1.0, 0.90, 0.22, 0.94)

	# Ground Charge-and-Release Jump (tap Space < 0.14s = Fake Jump ~0.24m; hold Space up to 0.45s = up to ~1.05m Jump Smash!)
	_try_takeoff_jump(dt, input, rules, shuttle, dist_to_sh)

	# Buffer explicit strike / Ultimate Skill inputs using _physics.hit_buffer_window!
	var want_shot: StringName = &""
	var want_skill := false
	if input.has_action(InputFrame.ACTION_SKILL):
		if skill_ready and rules.phase == MatchRules.Phase.RALLY:
			want_skill = true
			want_shot = &"smash"
		elif is_local_viewer and _skill_hint_cd <= 0.0:
			_skill_hint_cd = 1.15
			if not skill_ready:
				skill_blocked.emit(self, "Nộ chưa đầy 100% — đánh cầu để nạp Tuyệt Kỹ!")
			elif rules.phase == MatchRules.Phase.SERVE:
				skill_blocked.emit(self, "Hãy phát cầu trước — Tuyệt Kỹ dùng trong pha đánh cầu!")
	elif input.has_action(InputFrame.ACTION_SMASH):
		want_shot = &"flick" if (rules.phase == MatchRules.Phase.SERVE and is_server) else &"smash"
	elif input.has_action(InputFrame.ACTION_DROP):
		want_shot = &"drop"
	elif input.has_action(InputFrame.ACTION_CLEAR):
		want_shot = &"smash" if not is_grounded else &"clear"
	elif rules.phase == MatchRules.Phase.SERVE and is_server and input.has_action(InputFrame.ACTION_JUMP):
		# PC Space during SERVE launches deceptive low-arc Flick Serve (jump is illegal during BWF serve!)
		want_shot = &"flick"

	# Never buffer non-server swings while waiting for opponent to serve (prevents frame-1 whiff!)
	if want_shot != &"" and not (rules.phase == MatchRules.Phase.SERVE and not is_server):
		_shot_buffer_timer = 0.34 if want_skill else _physics.hit_buffer_window
		_shot_buffer_kind = want_shot
		_shot_buffer_aim = input.aim_world
		_shot_buffer_has_aim = input.has_aim
		_shot_buffer_is_skill = want_skill

	# Consume buffered shot / Ultimate Skill as soon as legal!
	if _shot_buffer_timer > 0.0 and _swing_state == SwingState.NONE and hit_cooldown <= 0.0:
		if _shot_buffer_is_skill and skill_ready and rules.phase == MatchRules.Phase.RALLY:
			if _can_trigger_skill(shuttle, mode, rules):
				_shot_buffer_timer = 0.0
				_shot_buffer_is_skill = false
				skill_triggered.emit(self, get_hero_skill_cfg(), _shot_buffer_aim, _shot_buffer_has_aim)
				return
		elif rules.phase == MatchRules.Phase.SERVE and is_server:
			_shot_buffer_timer = 0.0
			_begin_serve_toss(_shot_buffer_kind, _shot_buffer_aim, _shot_buffer_has_aim, shuttle)
		elif rules.phase == MatchRules.Phase.RALLY:
			var manual_air := (not is_grounded) and (_shot_buffer_kind == &"smash" or _shot_buffer_kind == &"drop")
			_shot_buffer_timer = 0.0
			_begin_rally_swing(_shot_buffer_kind, _shot_buffer_aim, _shot_buffer_has_aim, shuttle, rules, manual_air)

	# Athletic Quick-Step Dash / Diving Lunge (Left Shift / Double-Tap on PC, DASH on Mobile; costs 22 stamina!)
	if input.has_action(InputFrame.ACTION_DASH) and dash_cooldown <= 0.0 and _dash_locked_timer <= 0.0 and (not stamina_exhausted) and stamina >= 18.0 and is_grounded and rules.phase == MatchRules.Phase.RALLY and _swing_state != SwingState.SKILL_CHARGE and _swing_state != SwingState.SKILL_WINDUP:
		var dash_dir := input.move_xz
		if dash_dir.length_squared() < 0.04 and shuttle != null and shuttle.active_in_flight:
			var to_land := Vector2(shuttle.predicted_landing.x - global_position.x, shuttle.predicted_landing.z - global_position.z)
			if to_land.length() > 0.2:
				dash_dir = to_land.normalized()
		if dash_dir.length_squared() >= 0.04:
			dash_dir = dash_dir.normalized()
			_jump_charging = false
			_jump_charge_time = 0.0
			_update_jump_charge_bar()
			_consume_stamina(22.0, 0.55)
			_dash_timer = 0.15
			var dash_spd := (DOUBLES_DASH_OD_SPEED if _overdrive_timer > 0.0 else DOUBLES_DASH_SPEED) if (mode != null and mode.is_doubles()) else (14.2 if _overdrive_timer > 0.0 else 12.2)
			_dash_vel = dash_dir * dash_spd
			dash_cooldown = 0.50 if _overdrive_timer > 0.0 else 0.95
			_takeoff_stretch = 0.35
			dashed.emit(self, global_position, Vector3(dash_dir.x, 0.0, dash_dir.y))

	# Movement (BWF Law 9.1.3: server keeps feet planted during serve toss motion!)
	var used_remote_pos := false
	if rules.phase == MatchRules.Phase.SERVE and is_server and _swing_state == SwingState.SERVE_TOSS:
		vel_xz = Vector2.ZERO
	elif (not is_local_viewer) and is_human and input.has_client_pos and _external_push_xz.length_squared() < 0.04 and _lunge_timer <= 0.0:
		# Authoritatively track Online Client's exact local position (clamped to court & legal speed)
		# so TCP jitter NEVER causes ghost sliding or position desync!
		used_remote_pos = true
		if _dash_timer > 0.0:
			_dash_timer = maxf(0.0, _dash_timer - dt)
		var cur_xz := Vector2(global_position.x, global_position.z)
		var diff_xz := input.client_pos_xz - cur_xz
		var dist := diff_xz.length()
		if dist > 0.004:
			var max_spd := 16.5 if (_dash_timer > 0.0 or dist > 0.75) else (_physics.move_speed * 1.45)
			var step_xz := diff_xz if dist <= max_spd * dt else (diff_xz / dist) * (max_spd * dt)
			global_position.x += step_xz.x
			global_position.z += step_xz.y
			vel_xz = step_xz / maxf(dt, 0.001)
		else:
			vel_xz = Vector2.ZERO
	elif _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - dt)
		vel_xz = _dash_vel
	elif _lunge_timer > 0.0:
		_lunge_timer = maxf(0.0, _lunge_timer - dt)
		vel_xz = _lunge_vel
	else:
		var mv := input.move_xz
		if mv.length() > 1.0:
			mv = mv.normalized()
		var chill_mult := 0.72 if _chill_timer > 0.0 else 1.0
		var time_mult := 0.65 if _time_slow_timer > 0.0 else 1.0
		var od_mult := 1.22 if _overdrive_timer > 0.0 else 1.0
		var haste_mult := 1.12 if _haste_timer > 0.0 else 1.0
		var focus_mult := 1.18 if focus_boost_active else 1.0
		var fatigue_mult := 0.84 if stamina_exhausted else (0.92 if stamina < 35.0 else 1.0)
		var land_mult := 0.80 if _landing_slow_timer > 0.0 else 1.0
		var charge_mult := 0.55 if _jump_charging else 1.0
		var doubles_spd := DOUBLES_MOVE_MULT if (mode != null and mode.is_doubles()) else 1.0
		var target_vel := mv * _physics.move_speed * doubles_spd * chill_mult * time_mult * od_mult * haste_mult * focus_mult * fatigue_mult * land_mult * charge_mult + _external_push_xz
		_external_push_xz = _external_push_xz.lerp(Vector2.ZERO, 1.0 - exp(-12.0 * dt))
		# Separate grounded acceleration vs crisp shoe-grip braking & direction-cut response (zero ice-skating!)
		var response: float
		if is_grounded:
			if mv.length_squared() < 0.01 and _external_push_xz.length_squared() < 0.01:
				response = 24.0
			elif vel_xz.dot(target_vel) < 0.0:
				response = 19.5
			else:
				response = 15.5
		else:
			response = 7.5
		vel_xz = vel_xz.lerp(target_vel, 1.0 - exp(-response * dt))
		if is_grounded and mv.length_squared() < 0.01 and _external_push_xz.length_squared() < 0.01 and vel_xz.length() < 0.14:
			vel_xz = Vector2.ZERO

	# Smooth lateral acceleration banking for lifelike lean-into-turns!
	var raw_acc := (vel_xz - _prev_vel_xz) / maxf(dt, 0.005)
	_prev_vel_xz = vel_xz
	_accel_bank = _accel_bank.lerp(raw_acc.limit_length(18.0), 1.0 - exp(-10.0 * dt))

	if not used_remote_pos:
		global_position.x += vel_xz.x * dt
		global_position.z += vel_xz.y * dt
	_step_vertical_jump_physics(dt, input.has_action(InputFrame.ACTION_JUMP_HELD))

	# Court boundaries:
	# - During SERVE: STRICT official BWF Law 9/10/11 service/receiving court lock for ALL players (never step out of court or touch lines!)
	# - During RALLY: full athletic chase area around court
	if rules.phase == MatchRules.Phase.SERVE:
		var sbox := rules.get_player_serve_box(team, role_index)
		var cx := clampf(global_position.x, float(sbox["x_min"]), float(sbox["x_max"]))
		var cz := clampf(global_position.z, float(sbox["z_min"]), float(sbox["z_max"]))
		if absf(cx - global_position.x) > 0.0001:
			vel_xz.x = 0.0
		if absf(cz - global_position.z) > 0.0001:
			vel_xz.y = 0.0
		global_position.x = cx
		global_position.z = cz
	else:
		var bound_x := mode.court_half_width + 3.20
		var bound_z_far := mode.court_half_length + 2.80
		var net_margin := 0.56
		global_position.x = clampf(global_position.x, -bound_x, bound_x)
		if team == 0:
			global_position.z = clampf(global_position.z, net_margin, bound_z_far)
		else:
			global_position.z = clampf(global_position.z, -bound_z_far, -net_margin)

	var base_yaw := 0.0 if team == 0 else PI
	var forward_sign := 1.0 if team == 0 else -1.0
	var lean_yaw := base_yaw - clampf(vel_xz.x * 0.045, -0.36, 0.36) * forward_sign
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, lean_yaw, 1.0 - exp(-15.0 * dt))

	var sh_sc := clampf(1.0 - global_position.y * 0.14, 0.45, 1.0) * _char_scale_mult
	_shadow_disc.position.y = -global_position.y + 0.016
	_shadow_disc.scale = Vector3(sh_sc, 1.0, sh_sc)
	_selection_ring.position.y = -global_position.y + 0.022
	_step_local_marker()

	if rules.phase == MatchRules.Phase.SERVE and is_server and _swing_state == SwingState.NONE:
		var fz := -1.0 if team == 0 else 1.0
		shuttle.hold_at(global_position + Vector3(-0.22 * forward_sign, 0.96, fz * 0.44))

	# Live aim steering during active windup / serve toss (enables 0ms right-thumb flick steering on Mobile & crisp mouse tracking on PC!)
	if input.has_aim and (_swing_state == SwingState.SERVE_TOSS or _swing_state == SwingState.WINDUP or _swing_state == SwingState.ACTIVE_SWEEP):
		_swing_aim_world = input.aim_world
		_swing_has_aim = true

	_step_swing_machine(dt, shuttle, mode, rules)

	var local_vel := Vector2(vel_xz.x * forward_sign, vel_xz.y * forward_sign)
	_animate_chibi(dt, local_vel, false)


func _can_trigger_skill(shuttle: Shuttlecock, mode: MatchModeData, rules: MatchRules) -> bool:
	var sk := get_hero_skill_cfg()
	var sid: StringName = sk["skill_id"]
	# Iron Ren: DRAGON OVERDRIVE is an instant ANYTIME Super-Saiyan Transformation Buff (no shuttle proximity needed!)
	if sid == &"dragon_thunder":
		return rules.phase == MatchRules.Phase.RALLY and _overdrive_timer <= 0.0
	if shuttle == null or not shuttle.active_in_flight or shuttle.is_serve_toss:
		return false
	if rules.last_hitter_team == team:
		return false
	if mode.is_doubles() and rules.is_serve_flight and team != rules.serving_team and role_index != rules.receiving_role:
		return false
	var on_my_half := (team == 0 and shuttle.global_position.z >= -0.15) or (team == 1 and shuttle.global_position.z <= 0.15)
	if not on_my_half:
		return false
	var d_flat := Vector2(shuttle.global_position.x - global_position.x, shuttle.global_position.z - global_position.z).length()
	# Volt Raiden: THUNDER BLINK global lightning teleport intercept from ANYWHERE on court (up to 9.5m!)
	if sid == &"plasma_zigzag":
		return d_flat <= 9.5 and shuttle.global_position.y >= 0.22
	# Emperor Kuro: PHOENIX REBIRTH miracle floor-rescue even 12cm above the floor!
	if sid == &"imperial_phoenix":
		return d_flat <= 4.8 and shuttle.global_position.y >= 0.12
	# Frost Yuki & Sakura Mei: generous terrain/time-domain cast radius
	if sid == &"glacier_freeze" or sid == &"sakura_tempest":
		return d_flat <= 4.35 and shuttle.global_position.y >= 0.35
	return d_flat <= SKILL_TRIGGER_XZ and shuttle.global_position.y >= 0.35


func _begin_serve_toss(shot_kind: StringName, aim_world: Vector2, has_aim: bool, shuttle: Shuttlecock) -> void:
	_swing_state = SwingState.SERVE_TOSS
	_swing_elapsed = 0.0
	_jump_buffer = 0.0
	if shot_kind == &"drop":
		_swing_serve_style = &"drop"
		_swing_kind = &"drop"
	elif shot_kind == &"flick" or shot_kind == &"smash":
		_swing_serve_style = &"flick"
		_swing_kind = &"drive"
	else:
		_swing_serve_style = &"clear"
		_swing_kind = &"clear"
	_swing_aim_world = aim_world
	_swing_has_aim = has_aim
	_swing_backhand = false
	_swing_is_jump_smash = false
	_swing_is_low = false
	_swing_is_lunge = false
	_swing_skill_id = &""
	var fz := -1.0 if team == 0 else 1.0
	var forward_sign := 1.0 if team == 0 else -1.0
	# Guarantee shuttle starts right in server's hand even if serve triggered on the very first reset frame!
	shuttle.global_position = global_position + Vector3(-0.22 * forward_sign, 0.96, fz * 0.44)
	shuttle.launch_serve_toss(Vector3(0.28 * forward_sign, 1.95, fz * 0.26))
	if is_human:
		slowmo_requested.emit(0.65, 0.22, 0.28)


func _begin_rally_swing(shot_kind: StringName, aim_world: Vector2, has_aim: bool, shuttle: Shuttlecock, rules: MatchRules, manual_air_strike: bool = false) -> void:
	_swing_state = SwingState.WINDUP
	_swing_elapsed = 0.0
	_swing_kind = shot_kind
	_swing_aim_world = aim_world
	_swing_has_aim = has_aim
	_swing_is_jump_smash = false
	_swing_is_lunge = false
	_swing_skill_id = &""

	var local_sh := to_local(shuttle.global_position)
	var forward_sign := 1.0 if team == 0 else -1.0
	_swing_backhand = (local_sh.x * forward_sign) < -0.14
	_swing_is_low = is_grounded and shuttle.global_position.y < 1.15
	_contact_local_target = Vector3(
		clampf(local_sh.x * forward_sign, -0.50, 0.50),
		clampf(shuttle.global_position.y - global_position.y, 0.40, 1.42),
		clampf(local_sh.z * forward_sign, -0.54, -0.22)
	)

	var d_vec := Vector2(shuttle.global_position.x - global_position.x, shuttle.global_position.z - global_position.z)
	var d_flat := d_vec.length()

	var eff_reach := DOUBLES_REACH_XZ if _doubles_mode else PHYSICAL_REACH_XZ
	var eff_lunge_max := DOUBLES_LUNGE_MAX_XZ if _doubles_mode else LUNGE_MAX_XZ
	var eff_lunge_spd := DOUBLES_MAX_LUNGE_SPEED if _doubles_mode else MAX_LUNGE_SPEED

	# Manual mid-air Jump Smash (Space -> LMB) with clear windup & generous active contact window!
	if manual_air_strike and shot_kind == &"smash":
		_swing_is_jump_smash = true
		_swing_windup_dur = 0.068 if global_position.y >= 0.30 else 0.082
		_swing_active_dur = SWING_ACTIVE_AIR
		if shuttle.active_in_flight and d_flat > eff_reach * 0.85 and d_flat <= eff_lunge_max + 0.14:
			var step_dist := maxf(0.0, d_flat - 0.82)
			var spd := clampf(step_dist / 0.10, 3.0, eff_lunge_spd)
			_lunge_timer = clampf(step_dist / spd, 0.04, 0.09)
			_lunge_vel = d_vec.normalized() * spd
		_apply_remote_swing_compensation()
		return

	# Manual mid-air Jump Drop Slice (Space -> RMB): wind up identically to a Jump Smash for a true visual feint!
	if manual_air_strike and shot_kind == &"drop":
		_swing_is_jump_smash = global_position.y >= 0.28
		_swing_windup_dur = 0.068
		_swing_active_dur = SWING_ACTIVE_AIR
		_apply_remote_swing_compensation()
		return

	# Subtle grounded step-in lunge (bounded speed <= eff_lunge_spd so player stays planted, never glides!)
	var smash_range := eff_lunge_max + (0.14 if shot_kind == &"smash" else 0.0)
	if shuttle.active_in_flight and d_flat > eff_reach * 0.82 and d_flat <= smash_range:
		var step_dist := maxf(0.0, d_flat - 0.82)
		var spd := clampf(step_dist / 0.11, 3.2, eff_lunge_spd)
		_lunge_timer = clampf(step_dist / spd, 0.05, 0.11)
		_lunge_vel = d_vec.normalized() * spd
		if is_grounded and step_dist >= 0.42:
			_swing_is_lunge = true
			lunged.emit(self, global_position, Vector3(_lunge_vel.x, 0.0, _lunge_vel.y).normalized())

	# Auto-leap Jump Smash path (used by AI bots & Mobile 1-tap SMASH pad; respects stamina & jump cooldown!)
	if shot_kind == &"smash" and shuttle.active_in_flight and d_flat <= smash_range and shuttle.global_position.y >= 1.28 and shuttle.global_position.y <= 3.05 and (not stamina_exhausted) and stamina >= 20.0 and _jump_cooldown <= 0.0:
		var high_overhead := shuttle.global_position.y >= 1.56
		_swing_windup_dur = SWING_WINDUP_SMASH if high_overhead else 0.108
		_swing_active_dur = SWING_ACTIVE_AIR
		_swing_is_jump_smash = true
		if is_grounded:
			_consume_stamina((22.0 if high_overhead else 16.0) * _spam_cost_mult(), 0.55)
			var spam_h := clampf(1.0 - maxf(0.0, _spam_heat - 0.5) * 0.16, 0.64, 1.0)
			vel_y = _physics.jump_velocity * spam_h * (0.98 if high_overhead else 0.78)
			is_grounded = false
			_jump_charging = false
			_jump_charge_time = 0.0
			_jump_auto_leap = true
			_jump_was_fake = false
			_jump_peak_y = 0.0
			_takeoff_stretch = 0.70
		jump_smash_launched.emit(self, global_position)
	else:
		_swing_windup_dur = SWING_WINDUP_NORMAL
		_swing_active_dur = SWING_ACTIVE_NORMAL
	_apply_remote_swing_compensation()


func _apply_remote_swing_compensation() -> void:
	# Remote Client already started their local racket windup `remote_lag_comp_sec` ago!
	# Eliminate the redundant second windup on Host so high-RTT hits register on frame 0 and return ~80ms faster!
	if remote_lag_comp_sec <= 0.025:
		return
	_swing_windup_dur = maxf(0.0, _swing_windup_dur - remote_lag_comp_sec)
	_swing_active_dur += minf(remote_lag_comp_sec * 0.45, 0.065)
	if _swing_windup_dur <= 0.001:
		_swing_state = SwingState.ACTIVE_SWEEP
		_swing_elapsed = 0.0


func _step_swing_machine(dt: float, shuttle: Shuttlecock, mode: MatchModeData, rules: MatchRules) -> void:
	if _swing_state == SwingState.NONE or _swing_state == SwingState.SKILL_CHARGE or _swing_state == SwingState.SKILL_WINDUP:
		return

	_swing_elapsed += dt

	if _swing_state == SwingState.SERVE_TOSS:
		if _swing_elapsed >= SERVE_TOSS_DURATION:
			_execute_serve_contact(shuttle, mode, rules)
			_swing_state = SwingState.FOLLOW
			_swing_elapsed = 0.0
			hit_cooldown = _physics.hit_cooldown
		return

	if _swing_state == SwingState.WINDUP:
		_track_shuttle_target(shuttle)
		# Early sweet-spot catch right at late windup if shuttle is already dead inside racket arc!
		if _swing_elapsed >= _swing_windup_dur * 0.65:
			_last_contact_timing_err = absf(_swing_windup_dur - _swing_elapsed) * 0.6
			if _check_contact_hit(shuttle, mode, rules):
				_execute_rally_contact(shuttle, mode, rules)
				_swing_state = SwingState.FOLLOW
				_swing_elapsed = 0.0
				hit_cooldown = _physics.hit_cooldown
				return
		if _swing_elapsed >= _swing_windup_dur:
			_swing_state = SwingState.ACTIVE_SWEEP
			_swing_elapsed = 0.0
			_last_contact_timing_err = 0.0
			if _check_contact_hit(shuttle, mode, rules):
				_execute_rally_contact(shuttle, mode, rules)
				_swing_state = SwingState.FOLLOW
				_swing_elapsed = 0.0
				hit_cooldown = _physics.hit_cooldown
		return

	if _swing_state == SwingState.ACTIVE_SWEEP:
		_track_shuttle_target(shuttle)
		_last_contact_timing_err = _swing_elapsed
		# Multi-frame continuous swept contact check across the active racket sweep!
		if _check_contact_hit(shuttle, mode, rules):
			_execute_rally_contact(shuttle, mode, rules)
			_swing_state = SwingState.FOLLOW
			_swing_elapsed = 0.0
			hit_cooldown = _physics.hit_cooldown
			return
		if _swing_elapsed >= _swing_active_dur:
			# Anti-Spam Whiff Penalty: drains stamina, builds spam heat, and extends swing recovery!
			_consume_stamina(12.0 * _spam_cost_mult(), 0.55)
			_spam_heat = minf(_spam_heat + 0.85, 3.0)
			_spam_decay_timer = 2.2
			swing_whiffed.emit(self)
			_swing_state = SwingState.FOLLOW
			_swing_elapsed = 0.0
			hit_cooldown = 0.42
		return

	if _swing_state == SwingState.FOLLOW:
		if _swing_elapsed >= SWING_FOLLOW_DURATION:
			_swing_state = SwingState.NONE
			_swing_elapsed = 0.0


func _track_shuttle_target(shuttle: Shuttlecock) -> void:
	if shuttle != null and shuttle.active_in_flight:
		var local_sh := to_local(shuttle.global_position)
		var fs := 1.0 if team == 0 else -1.0
		_contact_local_target = Vector3(
			clampf(local_sh.x * fs, -0.50, 0.50),
			clampf(shuttle.global_position.y - global_position.y, 0.40, 1.42),
			clampf(local_sh.z * fs, -0.54, -0.22)
		)


func _closest_point_on_segment(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.00001:
		return b
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return a + ab * t


func _check_contact_hit(shuttle: Shuttlecock, mode: MatchModeData, rules: MatchRules) -> bool:
	var can_hit_sh := shuttle != null and (shuttle.active_in_flight or (shuttle.is_floor_grace and remote_lag_comp_sec > 0.025))
	if rules.phase != MatchRules.Phase.RALLY or not can_hit_sh:
		return false
	if rules.last_hitter_team == team:
		return false
	if mode.is_doubles() and rules.is_serve_flight and team != rules.serving_team and role_index != rules.receiving_role:
		return false

	# Directional & Realistic 3D Strike Envelope:
	# - Generous forward & lateral reach in front of the player
	# - Strictly trimmed behind-the-back reach so shuttles that ALREADY flew past your shoulders CANNOT be hit backward!
	# - Realistic airborne top ceiling (~3.05-3.10m max) so high defensive Clears/Lobs cleanly sail over net-campers!
	var in_air := not is_grounded
	var racket_center_y := global_position.y + (1.32 if in_air else 1.10)
	var strike_center := Vector3(global_position.x, racket_center_y, global_position.z)
	var closest := _closest_point_on_segment(shuttle.prev_position, shuttle.global_position, strike_center)

	var fwd_z := -1.0 if team == 0 else 1.0
	var along_fwd := (closest.z - global_position.z) * fwd_z
	var d_flat := Vector2(closest.x - global_position.x, closest.z - global_position.z).length()
	var dy := absf(closest.y - racket_center_y)
	var dash_bonus := 0.36 if _dash_timer > 0.0 else 0.0
	var air_bonus_xz := 0.10 if in_air else 0.0
	# Forgiving counter-defense reach when returning an enemy Hero Ultimate Skill!
	var ult_def := shuttle.active_skill_id != &"" and rules.last_hitter_team != team
	var ult_bonus_xz := 0.42 if ult_def else 0.0
	var ult_bonus_y := 0.35 if ult_def else 0.0
	var base_reach_xz := DOUBLES_REACH_XZ if (mode != null and mode.is_doubles()) else PHYSICAL_REACH_XZ
	var max_xz := base_reach_xz + air_bonus_xz + dash_bonus + ult_bonus_xz
	var max_y := (0.78 if in_air else 1.28) + ult_bonus_y
	var max_behind := (0.40 if in_air else 0.56) + (0.24 if (ult_def or _dash_timer > 0.0) else 0.0)
	if shuttle.active_in_flight and d_flat <= max_xz and dy <= max_y and along_fwd >= -max_behind:
		_last_contact_d_flat = d_flat
		_last_contact_dy = dy
		_last_contact_along_fwd = along_fwd
		_use_lag_comp_pos = false
		return true

	# Host-Side Lag Compensation (Rewind): for remote human Clients on Cloud/high-RTT links,
	# check whether the shuttle passed cleanly through their racket arc during their network transit window!
	if remote_lag_comp_sec > 0.015:
		var rewind_win := remote_lag_comp_sec + (0.08 if shuttle.is_floor_grace else 0.045)
		var recent := shuttle.get_recent_positions(rewind_win)
		if recent.size() >= 2:
			var best_pt := closest
			var best_score := 9999.0
			for i: int in range(recent.size() - 1):
				var pt := _closest_point_on_segment(recent[i], recent[i + 1], strike_center)
				var pt_df := Vector2(pt.x - global_position.x, pt.z - global_position.z).length()
				var pt_dy := absf(pt.y - racket_center_y)
				var pt_along := (pt.z - global_position.z) * fwd_z
				if pt_df <= (max_xz + 0.20) and pt_dy <= (max_y + 0.16) and pt_along >= -(max_behind + 0.16):
					var sc := pt_df + pt_dy * 0.65
					if sc < best_score:
						best_score = sc
						best_pt = pt
			if best_score < 999.0:
				_last_contact_d_flat = Vector2(best_pt.x - global_position.x, best_pt.z - global_position.z).length()
				_last_contact_dy = absf(best_pt.y - racket_center_y)
				_last_contact_along_fwd = (best_pt.z - global_position.z) * fwd_z
				if _last_contact_d_flat <= 1.08:
					_last_contact_timing_err = minf(_last_contact_timing_err, 0.055)
				_use_lag_comp_pos = true
				_lag_comp_contact_pos = Vector3(best_pt.x, maxf(best_pt.y, 0.26), best_pt.z)
				return true
	return false


func _resolve_target_xz(mode: MatchModeData, rules: MatchRules, shot_kind: StringName, is_serve: bool) -> Vector2:
	var fwd_z := -1.0 if team == 0 else 1.0
	var rally_w := mode.get_rally_half_width()
	var tx: float
	var tz: float

	if is_serve and rules != null:
		# Official symmetric diagonal service box for BOTH Team 0 & Team 1, PC & Mobile, 1v1 & 2v2!
		var box := rules.get_valid_serve_box()
		var margin_x := 0.24 if is_human else 0.34
		var margin_z := 0.28 if is_human else 0.36
		var x_lo := float(box["x_min"]) + margin_x
		var x_hi := float(box["x_max"]) - margin_x
		var z_lo := float(box["z_min"]) + margin_z
		var z_hi := float(box["z_max"]) - margin_z

		if is_human and _swing_has_aim:
			tx = clampf(_swing_aim_world.x, x_lo, x_hi)
			var raw_sz := _swing_aim_world.y
			if _swing_serve_style == &"drop":
				# Short Tight Serve: crisp front part of the valid diagonal service box!
				if team == 0:
					tz = clampf(raw_sz, maxf(z_lo, -3.25), z_hi)
				else:
					tz = clampf(raw_sz, z_lo, minf(z_hi, 3.25))
			elif _swing_serve_style == &"flick":
				# Deceptive Flick Serve: ALWAYS whips fast into the back third of the diagonal service box!
				if team == 0:
					tz = clampf(raw_sz, z_lo, minf(z_hi, z_lo + 1.15))
				else:
					tz = clampf(raw_sz, maxf(z_lo, z_hi - 1.15), z_hi)
			else:
				# High Deep Serve: full legal depth inside the valid diagonal service box!
				tz = clampf(raw_sz, z_lo, z_hi)
			return Vector2(tx, tz)

		# Bot OR Mobile quick-tap serve (no manual swipe): clean tactical serve inside valid diagonal box!
		tx = randf_range(x_lo, x_hi)
		if _swing_serve_style == &"drop":
			tz = (z_hi - randf_range(0.14, 0.64)) if team == 0 else (z_lo + randf_range(0.14, 0.64))
		elif _swing_serve_style == &"flick":
			tz = (z_lo + randf_range(0.18, 0.78)) if team == 0 else (z_hi - randf_range(0.18, 0.78))
		else:
			tz = (z_lo + randf_range(0.22, 0.85)) if team == 0 else (z_hi - randf_range(0.22, 0.85))
		return Vector2(tx, tz)

	if _swing_has_aim:
		tx = clampf(_swing_aim_world.x, -rally_w * 0.94, rally_w * 0.94)
		var raw_z := _swing_aim_world.y
		if team == 0:
			if shot_kind == &"drop":
				tz = clampf(raw_z, -2.95, -1.10)
			elif shot_kind == &"smash":
				tz = clampf(raw_z, -6.1, -2.2)
			else:
				tz = clampf(minf(raw_z, -4.8), -mode.court_half_length * 0.94, -4.6)
		else:
			if shot_kind == &"drop":
				tz = clampf(raw_z, 1.10, 2.95)
			elif shot_kind == &"smash":
				tz = clampf(raw_z, 2.2, 6.1)
			else:
				tz = clampf(maxf(raw_z, 4.8), 4.6, mode.court_half_length * 0.94)
		return Vector2(tx, tz)

	var cross := -signf(global_position.x) if absf(global_position.x) > 0.45 else (1.0 if randf() < 0.5 else -1.0)
	tx = cross * randf_range(0.55, rally_w * 0.84)
	if shot_kind == &"drop":
		tz = fwd_z * randf_range(1.20, 2.20)
	elif shot_kind == &"smash":
		tz = fwd_z * randf_range(2.6, 5.3)
	else:
		tz = fwd_z * randf_range(5.3, mode.court_half_length - 0.40)
	return Vector2(tx, tz)


func _execute_serve_contact(shuttle: Shuttlecock, mode: MatchModeData, rules: MatchRules) -> void:
	var target_xz := _resolve_target_xz(mode, rules, _swing_kind, true)
	var is_flick := _swing_serve_style == &"flick"
	var is_short := _swing_serve_style == &"drop"
	var tf := 0.84 if is_flick else (0.88 if is_short else 1.44)
	var drag_sc := 0.86 if is_flick else 1.0
	var contact_pos := shuttle.global_position
	# Safeguard contact height & half-court Z so lag/frame-rate jitter can NEVER launch a serve from floor or net!
	contact_pos.y = clampf(contact_pos.y, 1.08, 1.45)
	if team == 0:
		contact_pos.z = maxf(contact_pos.z, 1.45)
	else:
		contact_pos.z = minf(contact_pos.z, -1.45)
	shuttle.global_position = contact_pos
	var margin := 0.24 if is_flick else (0.14 if is_short else 0.44)
	var v := ShuttleSolver.solve_guaranteed_serve_velocity(contact_pos, target_xz, tf, _physics, mode, rules, margin, drag_sc)
	var emit_kind := &"drive" if is_flick else _swing_kind
	var tag := "GIAO VẨY!" if is_flick else ""
	shuttle_struck.emit(self, contact_pos, v, emit_kind, drag_sc, false, &"", 0.0, -1.0, 1.0, is_flick, tag, -1.0, -1.0, 1.0)


func _execute_rally_contact(shuttle: Shuttlecock, mode: MatchModeData, rules: MatchRules) -> void:
	if _use_lag_comp_pos:
		_use_lag_comp_pos = false
		shuttle.global_position = _lag_comp_contact_pos
	var shot := _swing_kind
	var drag_sc := 1.0
	var tf := 1.42
	var target_y := _physics.shuttle_radius
	var is_jump := _swing_is_jump_smash
	var contact_pos := shuttle.global_position
	var contact_y := contact_pos.y
	var in_front := _last_contact_along_fwd >= -0.15

	# Contact Quality & Timing Evaluation:
	# - Off-Balance / Late Contact: scooping near floor (<0.62m), stretched outer rim (>1.24m), or caught behind shoulders
	# - Sweet-Spot Timing (is_perfect): in-front, centered on strings, timed cleanly near peak racket sweep
	# - Just-Defend Counter Window: crisp sweet-spot timing against an incoming fast Smash!
	var stretched_dash := (_dash_timer > 0.0 or _swing_is_lunge) and (_last_contact_d_flat > 1.18 or contact_y < 0.70)
	var is_off_balance := (_overdrive_timer <= 0.0) and (
		(is_grounded and contact_y < 0.62)
		or _last_contact_d_flat > 1.24
		or _last_contact_along_fwd < -0.18
		or stretched_dash
	)
	var is_perfect := (_overdrive_timer > 0.0) or (
		(not is_off_balance)
		and _last_contact_d_flat <= 1.06
		and _last_contact_dy <= 0.78
		and _last_contact_along_fwd >= -0.06
		and _last_contact_timing_err <= 0.065
	)
	var incoming_smash := (
		shuttle.last_shot_kind == &"smash"
		and rules != null
		and rules.last_hitter_team != team
		and shuttle.velocity.length() >= 8.5
	)
	var is_just_defend := (
		incoming_smash
		and (not is_off_balance)
		and (not stamina_exhausted)
		and _last_contact_d_flat <= 1.14
		and _last_contact_dy <= 0.88
		and _last_contact_along_fwd >= -0.08
		and _last_contact_timing_err <= 0.072
	)

	var shot_tag := ""
	var trick_curve_ax := 0.0
	var trick_brake_t := -1.0
	var trick_brake_d := 1.0
	var trick_mode: StringName = &""
	var risky_net_offset: float = 999.0 # When < 10.0, tunes exact Z=0 crossing height (real net-tape risk!)
	var use_guaranteed_solver := false

	# Tight Net Drop risk check (applies when attempting greedy tight RMB drop near the net under low stamina / off-balance / floor scoop)
	var near_net_drop := is_grounded and shot == &"drop" and absf(global_position.z) <= 3.15
	var aiming_tight_net := (not _swing_has_aim) or absf(_swing_aim_world.y) <= 2.25
	var net_risk_slop := 0.0
	if near_net_drop and aiming_tight_net and _overdrive_timer <= 0.0:
		if stamina_exhausted:
			net_risk_slop += 0.14
		elif stamina < 35.0:
			net_risk_slop += 0.06
		if contact_y < 0.72:
			net_risk_slop += 0.09
		elif contact_y < 0.92:
			net_risk_slop += 0.04
		if is_off_balance:
			net_risk_slop += 0.08
		if _last_contact_timing_err > 0.078:
			net_risk_slop += 0.04

	# Authentic Badminton NET KILL: ONLY on a loose shuttle hovering just above the tape (1.55–2.55m) IN FRONT of player!
	var is_net_kill := (not is_off_balance) and (not stamina_exhausted) and in_front and (shot == &"clear" or shot == &"smash") and absf(contact_pos.z) <= 2.05 and contact_y >= 1.55 and contact_y <= 2.55

	if is_just_defend and shot == &"drop":
		# JUST-DEFEND 1: SMASH BLOCK! — absorbs incoming smash power & drops dead tight right behind opponent's net!
		shot = &"drop"
		is_jump = false
		tf = 0.72 if absf(contact_pos.z) > 4.0 else 0.62
		drag_sc = 0.96
		trick_curve_ax = 4.5
		trick_brake_d = 2.65
		trick_mode = &"smash_block"
		use_guaranteed_solver = true
		is_perfect = true
		shot_tag = "SMASH BLOCK!"
	elif is_just_defend and (shot == &"clear" or (shot == &"smash" and is_grounded)) and contact_y >= 0.75 and contact_y <= 1.82:
		# JUST-DEFEND 2: PHẢN TẠT! (Counter-Drive) — crisp flat drive whipping smash momentum past the attacker!
		shot = &"drive"
		is_jump = false
		tf = 0.55
		drag_sc = 0.76
		trick_mode = &"counter_drive"
		use_guaranteed_solver = true
		is_perfect = true
		shot_tag = "PHẢN TẠT!"
	elif near_net_drop and aiming_tight_net and net_risk_slop >= 0.09:
		# TIGHT NET RISK: greedy tight drop near net while fatigued, scooping low, or off-balance risks tape/mesh fault!
		shot = &"drop"
		is_jump = false
		is_perfect = false
		tf = 0.80 if net_risk_slop < 0.14 else 0.96
		drag_sc = 0.94
		trick_mode = &"risky_net"
		risky_net_offset = 0.095 - net_risk_slop
		shot_tag = "LỆCH LƯỚI!"
	elif is_off_balance:
		# OFF-BALANCE / LATE CONTACT: forces defensive recovery (no smash/drive/trick burst!)
		is_jump = false
		is_perfect = false
		if shot == &"drop":
			tf = 1.12
			drag_sc = 1.0
			trick_mode = &"off_balance_drop"
		else:
			shot = &"clear"
			tf = 1.56
			drag_sc = 1.0
			trick_mode = &"off_balance_clear"
		shot_tag = "RƯỚN CỨU!"
	elif is_net_kill:
		shot = &"smash"
		tf = 0.40
		drag_sc = 0.70
		is_perfect = true
		shot_tag = "NET KILL!"
	elif shot == &"drop":
		# TRICK SHOT 1: Deceptive Air Slice Drop ("GIẢ ĐẬP BỎ NHỎ!") — jumps high like a Smash, then slices fast & steep cross-court!
		var is_air_feint := (not stamina_exhausted) and (not is_grounded) and global_position.y >= 0.28
		# TRICK SHOT 2: Tight Tumbling Net Shot ("CUỐN LƯỚI!" on sweet-spot / "BỎ NHỎ XOÁY!" on good touch)
		var is_net_spin := (not stamina_exhausted) and (absf(vel_xz.x) >= 1.25 or absf(global_position.z) <= 3.35)
		if is_air_feint:
			is_jump = false
			tf = 0.58
			drag_sc = 0.78
			trick_curve_ax = 11.5
			trick_brake_d = 2.20
			trick_mode = &"air_feint"
			use_guaranteed_solver = true
			is_perfect = true
			shot_tag = "GIẢ ĐẬP BỎ NHỎ!"
		elif is_net_spin:
			var ultra_tight := is_perfect and stamina >= 35.0 and contact_y >= 0.85 and aiming_tight_net
			tf = 0.82 if ultra_tight else (0.90 if contact_y >= 1.5 else 0.98)
			drag_sc = 0.92
			trick_curve_ax = 10.5
			trick_brake_d = 2.25 if ultra_tight else 1.90
			trick_mode = &"tight_net" if ultra_tight else &"net_spin"
			use_guaranteed_solver = true
			shot_tag = "CUỐN LƯỚI!" if ultra_tight else "BỎ NHỎ XOÁY!"
		else:
			# Normal backcourt drop: safe straight drop into mid-front court
			tf = 0.84 if not is_grounded else (0.94 if contact_y >= 1.6 else 1.06)
			trick_mode = &"normal_drop"
			if is_perfect:
				tf *= 0.94
				shot_tag = "PERFECT DROP!"
	elif shot == &"smash":
		# Fake Jump (low hop < 0.36m) cannot trigger overpowered MAX JUMP SMASH!
		var full_air_jump := is_jump and (not _jump_was_fake) and global_position.y >= 0.36
		var can_smash := (not stamina_exhausted) and ((full_air_jump and contact_y >= 1.12) or contact_y >= 1.62)
		if can_smash:
			is_jump = full_air_jump
			tf = 0.43 if is_jump else 0.51
			drag_sc = 0.73 if is_jump else 0.83
			if _swing_backhand and not is_jump:
				# TRICK SHOT 3: Backhand Cross-Court Whip Slice ("TRÁI TAY CHÉM CHÉO!")
				tf = 0.54
				drag_sc = 0.78
				trick_curve_ax = 11.5
				trick_mode = &"backhand_whip"
				use_guaranteed_solver = true
				shot_tag = "TRÁI TAY CHÉM CHÉO!"
			elif is_perfect:
				tf *= 0.93
				shot_tag = "MAX SMASH!" if is_jump else "PERFECT SMASH!"
		else:
			shot = &"drive"
			is_jump = false
			tf = 0.72 if stamina_exhausted else (0.68 if is_perfect else 0.74)
			if _swing_backhand and not stamina_exhausted:
				tf = 0.58
				drag_sc = 0.80
				trick_curve_ax = 11.5
				trick_mode = &"backhand_whip"
				use_guaranteed_solver = true
				shot_tag = "TRÁI TAY CHÉM CHÉO!"
			elif is_perfect and not stamina_exhausted:
				shot_tag = "PERFECT DRIVE!"
	else:
		# Ground LMB tactical triangle: Backhand Whip / Front-Court Flat Push / Mid-Court Fast Drive / Flick Lob / High Clear!
		var fwd_vel := -vel_xz.y if team == 0 else vel_xz.y
		var is_flat_push := (
			(not stamina_exhausted)
			and (not _swing_backhand)
			and absf(global_position.z) <= 3.25
			and contact_y >= 0.92
			and contact_y <= 1.72
			and (fwd_vel >= 1.35 or (is_perfect and absf(global_position.z) <= 2.65 and contact_y >= 1.08))
		)
		if (not stamina_exhausted) and _swing_backhand and contact_y >= 1.20:
			# TRICK SHOT 3 (Direct PC Grounded LMB!): Backhand Cross-Court Whip Slice — fast curving flat drive across court!
			shot = &"drive"
			tf = 0.58
			drag_sc = 0.80
			trick_curve_ax = 11.5
			trick_mode = &"backhand_whip"
			use_guaranteed_solver = true
			shot_tag = "TRÁI TAY CHÉM CHÉO!"
		elif is_flat_push:
			# FRONT-COURT FLAT PUSH ("ĐẨY CẦU PHẲNG!"): fast low-ceiling push deep into back corners to punish net campers!
			shot = &"drive"
			tf = 0.68 if is_perfect else 0.74
			drag_sc = 0.84
			trick_mode = &"flat_push"
			use_guaranteed_solver = true
			shot_tag = "ĐẨY CẦU PHẲNG!"
		elif (not stamina_exhausted) and contact_y >= 1.25 and contact_y <= 1.75 and fwd_vel > 2.8:
			shot = &"drive"
			tf = 0.70
			if is_perfect:
				shot_tag = "FAST DRIVE!"
		elif (not stamina_exhausted) and absf(global_position.z) <= 3.55 and vel_xz.length() >= 1.35:
			# TRICK SHOT 4: Deceptive Attacking Flick Lob ("VẨY CẦU ĐÁNH LỪA!") — fast curving whip over net player to back corner!
			tf = 0.86
			drag_sc = 0.84
			trick_curve_ax = 8.5
			trick_mode = &"flick_lob"
			use_guaranteed_solver = true
			shot_tag = "VẨY CẦU ĐÁNH LỪA!"
		else:
			tf = 1.34 if is_perfect else 1.46
			if is_perfect:
				shot_tag = "PERFECT!"

	# Stamina Cost per Shot Intensity + Skill-Based PERFECT Refund (+6 stamina!)
	if trick_mode == &"smash_block":
		_consume_stamina(3.0, 0.18)
	elif trick_mode == &"counter_drive":
		_consume_stamina(5.0, 0.22)
	elif trick_mode == &"flat_push":
		_consume_stamina(6.0, 0.25)
	elif is_off_balance:
		_consume_stamina(6.0, 0.30)
	elif shot == &"smash":
		_consume_stamina(10.0, 0.35)
	elif shot == &"drive":
		_consume_stamina(7.0, 0.28)
	else:
		_consume_stamina(4.0, 0.20)
	if is_perfect and not stamina_exhausted:
		refund_stamina(6.0)
	if stamina < 35.0 and trick_mode != &"risky_net":
		tf *= 1.08

	if _overdrive_timer > 0.0:
		tf *= 0.91
		drag_sc *= 0.94
		if shot_tag == "" or shot_tag == "PERFECT!":
			shot_tag = "⚡ DRAGON POWER!"

	_swing_kind = shot
	var target_xz := _resolve_target_xz(mode, rules, shot, false)
	var rally_w_t := mode.get_rally_half_width()
	# Tailor landing zones so every tactical technique occupies a distinct, readable court zone!
	if trick_mode == &"smash_block":
		target_xz.y = clampf(target_xz.y, -1.45, -0.95) if team == 0 else clampf(target_xz.y, 0.95, 1.45)
	elif trick_mode == &"counter_drive":
		target_xz.y = clampf(target_xz.y, -5.95, -4.10) if team == 0 else clampf(target_xz.y, 4.10, 5.95)
	elif trick_mode == &"flat_push":
		target_xz.y = clampf(target_xz.y, -6.05, -4.95) if team == 0 else clampf(target_xz.y, 4.95, 6.05)
	elif trick_mode == &"tight_net":
		target_xz.y = clampf(target_xz.y, -1.42, -0.88) if team == 0 else clampf(target_xz.y, 0.88, 1.42)
	elif trick_mode == &"net_spin":
		target_xz.y = clampf(target_xz.y, -1.65, -1.02) if team == 0 else clampf(target_xz.y, 1.02, 1.65)
	elif trick_mode == &"risky_net":
		target_xz.y = clampf(target_xz.y, -1.55, -0.95) if team == 0 else clampf(target_xz.y, 0.95, 1.55)
	elif trick_mode == &"off_balance_clear":
		# Weak defensive recovery lob lands shorter mid-backcourt so opponent earns attack initiative!
		target_xz.y = clampf(target_xz.y, -5.20, -3.90) if team == 0 else clampf(target_xz.y, 3.90, 5.20)
	elif trick_mode == &"off_balance_drop":
		target_xz.y = clampf(target_xz.y, -2.85, -1.85) if team == 0 else clampf(target_xz.y, 1.85, 2.85)
	elif trick_mode == &"air_feint":
		target_xz.y = clampf(target_xz.y, -2.55, -1.35) if team == 0 else clampf(target_xz.y, 1.35, 2.55)
		if absf(target_xz.x) < rally_w_t * 0.55:
			var side_f := -1.0 if global_position.x >= 0.0 else 1.0
			target_xz.x = clampf(target_xz.x + side_f * 0.75, -rally_w_t * 0.92, rally_w_t * 0.92)
	elif trick_mode == &"normal_drop":
		target_xz.y = clampf(target_xz.y, -2.95, -1.85) if team == 0 else clampf(target_xz.y, 1.85, 2.95)
	elif trick_mode == &"backhand_whip":
		target_xz.y = clampf(target_xz.y, -5.75, -3.20) if team == 0 else clampf(target_xz.y, 3.20, 5.75)

	# Compute net-crossing-safe air-brake timing AFTER target_xz is finalized (so backcourt Smash Block & drops always cross Z=0 before braking!)
	if trick_mode == &"smash_block" or trick_mode == &"tight_net" or trick_mode == &"net_spin" or trick_mode == &"air_feint":
		var t_net_est := ShuttleSolver.solve_time_to_net(contact_pos.z, target_xz.y, tf, _physics, drag_sc)
		var post_net_lead := 0.11 if (trick_mode == &"smash_block" or trick_mode == &"tight_net") else 0.08
		var base_frac := 0.56 if trick_mode == &"tight_net" else (0.58 if trick_mode == &"air_feint" else 0.60)
		trick_brake_t = maxf(t_net_est + post_net_lead, tf * base_frac) if t_net_est > 0.02 else (tf * base_frac)

	var min_clear := 0.095 if trick_mode == &"tight_net" else (
		0.095 if trick_mode == &"smash_block" else (
		0.11 if (trick_mode == &"counter_drive" or shot == &"smash") else (
		0.115 if trick_mode == &"net_spin" else (
		0.13 if (trick_mode == &"air_feint" or trick_mode == &"backhand_whip") else (
		0.20 if trick_mode == &"flat_push" else (
		0.24 if trick_mode == &"flick_lob" else (
		0.34 if trick_mode == &"off_balance_clear" else (
		0.16 if shot == &"drop" else 0.26))))))))

	var v: Vector3
	if risky_net_offset < 10.0:
		# Compromised tight net drop: exact crossing height reflects fatigue/scoop error (can clip tape or hit mesh!)
		var target_r := Vector3(target_xz.x, target_y, target_xz.y)
		v = ShuttleSolver.solve_shot_velocity(contact_pos, target_r, tf, _physics, drag_sc)
		v = ShuttleSolver.tune_net_crossing_height(contact_pos, target_r, v, tf, _physics, mode, drag_sc, risky_net_offset)
	elif use_guaranteed_solver or absf(trick_curve_ax) > 0.1:
		if absf(trick_curve_ax) > 0.1:
			# Orient lateral spin curve cleanly cross-court (or movement direction) and solve guaranteed in-bounds trajectory!
			var curve_sign := 1.0 if (target_xz.x - global_position.x) >= 0.0 else -1.0
			if absf(target_xz.x - global_position.x) < 0.35:
				if absf(vel_xz.x) > 0.4:
					curve_sign = signf(vel_xz.x)
				else:
					curve_sign = -1.0 if global_position.x >= 0.0 else 1.0
			trick_curve_ax = absf(trick_curve_ax) * curve_sign
		var solved := ShuttleSolver.solve_guaranteed_skill_velocity(
			contact_pos, target_xz, tf, _physics, mode, drag_sc,
			trick_curve_ax, trick_brake_t, trick_brake_d, -1.0, -1.0, 1.0, min_clear, false
		)
		v = solved["vel"]
		trick_brake_t = float(solved["phantom_brake_time"])
	else:
		var target := Vector3(target_xz.x, target_y, target_xz.y)
		v = ShuttleSolver.solve_shot_velocity(contact_pos, target, tf, _physics, drag_sc)
		if shot != &"smash" or contact_pos.y >= 1.55 or is_jump:
			v = ShuttleSolver.ensure_net_clearance(contact_pos, target, v, tf, _physics, mode, drag_sc, min_clear)

	shuttle_struck.emit(self, contact_pos, v, shot, drag_sc, is_jump, &"", trick_curve_ax, trick_brake_t, trick_brake_d, is_perfect, shot_tag, -1.0, -1.0, 1.0)


func step_local_client_prediction(dt: float, input: InputFrame, mode: MatchModeData, rules: MatchRules, shuttle: Shuttlecock) -> bool:
	# 0ms Client-Side Movement, Jump & Dash Prediction for Online Clients (Host remains 100% authoritative for hits/rules!)
	_in_match_sim = true
	_anim_time += dt
	var dashed_now := false
	dash_cooldown = maxf(0.0, dash_cooldown - dt)
	_jump_buffer = maxf(0.0, _jump_buffer - dt)
	_step_stamina_and_jump_timers(dt, input.move_xz.length_squared())
	_update_stamina_warn_ring()
	_takeoff_stretch = maxf(0.0, _takeoff_stretch - dt * 6.5)
	_land_squash = maxf(0.0, _land_squash - dt * 8.0)
	if _chill_timer > 0.0:
		_chill_timer = maxf(0.0, _chill_timer - dt)
	if _overdrive_timer > 0.0:
		_overdrive_timer = maxf(0.0, _overdrive_timer - dt)
	if _dash_locked_timer > 0.0:
		_dash_locked_timer = maxf(0.0, _dash_locked_timer - dt)
	if _time_slow_timer > 0.0:
		_time_slow_timer = maxf(0.0, _time_slow_timer - dt)
	if _haste_timer > 0.0:
		_haste_timer = maxf(0.0, _haste_timer - dt)
	if _swing_state == SwingState.NONE:
		var want_a := 1.45 if _overdrive_timer > 0.0 else (0.52 if skill_ready else 0.0)
		var want_c := Color(1.0, 0.84, 0.16) if _overdrive_timer > 0.0 else _aura_color
		if absf(_aura_strength - want_a) > 0.02:
			set_aura_state(want_a, want_c)
	if _emote_state != 0:
		_emote_time += dt
	if _swing_state == SwingState.WINDUP:
		_swing_elapsed += dt
		if _swing_elapsed >= _swing_windup_dur:
			_swing_state = SwingState.ACTIVE_SWEEP
			_swing_elapsed = 0.0
	elif _swing_state == SwingState.ACTIVE_SWEEP:
		_swing_elapsed += dt
		if _swing_elapsed >= _swing_active_dur:
			_swing_state = SwingState.FOLLOW
			_swing_elapsed = 0.0
	elif _swing_state == SwingState.FOLLOW:
		_swing_elapsed += dt
		if _swing_elapsed >= SWING_FOLLOW_DURATION:
			_swing_state = SwingState.NONE
			_swing_elapsed = 0.0
			_swing_skill_id = &""
			if _chill_timer <= 0.0:
				set_aura_state(0.0, _aura_color)

	# 0ms Instant Local Racket Swing Visual when clicking LMB/RMB (Host still decides authoritative contact!)
	var clicked_shot: StringName = &""
	if input.has_action(InputFrame.ACTION_SMASH):
		clicked_shot = &"drive" if (rules != null and rules.phase == MatchRules.Phase.SERVE) else &"smash"
	elif input.has_action(InputFrame.ACTION_DROP):
		clicked_shot = &"drop"
	elif input.has_action(InputFrame.ACTION_CLEAR):
		clicked_shot = &"smash" if not is_grounded else &"clear"
	elif rules != null and rules.phase == MatchRules.Phase.SERVE and rules.serving_team == team and rules.serving_role == role_index and input.has_action(InputFrame.ACTION_JUMP):
		clicked_shot = &"drive"
	if clicked_shot != &"" and _swing_state == SwingState.NONE and rules != null and (rules.phase == MatchRules.Phase.RALLY or rules.phase == MatchRules.Phase.SERVE):
		_swing_state = SwingState.WINDUP
		_swing_elapsed = 0.0
		_swing_kind = clicked_shot
		_swing_is_jump_smash = (not is_grounded) and clicked_shot == &"smash"
		_swing_windup_dur = 0.072 if not is_grounded else SWING_WINDUP_NORMAL
		_swing_active_dur = SWING_ACTIVE_AIR if not is_grounded else SWING_ACTIVE_NORMAL
		_swing_skill_id = &""
		if shuttle != null:
			var local_sh := to_local(shuttle.global_position)
			var fs_sw := 1.0 if team == 0 else -1.0
			_swing_backhand = (local_sh.x * fs_sw) < -0.14
			_swing_is_low = is_grounded and shuttle.global_position.y < 1.15
			_contact_local_target = Vector3(
				clampf(local_sh.x * fs_sw, -0.50, 0.50),
				clampf(shuttle.global_position.y - global_position.y, 0.40, 1.42),
				clampf(local_sh.z * fs_sw, -0.54, -0.22)
			)
	if _skill_ready_ring != null:
		_skill_ready_ring.visible = is_human and skill_ready
		_skill_ready_ring.position.y = -global_position.y + 0.030
		if _skill_ready_ring.visible:
			var sp := 1.0 + sin(_anim_time * 7.5) * 0.12
			_skill_ready_ring.scale = Vector3(sp, 1.0, sp)
			_skill_ready_ring.rotation.y += dt * 3.0
	if shuttle != null:
		_gaze_world_target = shuttle.global_position
		_has_gaze_target = true

	var dist_to_sh := Vector2(shuttle.global_position.x - global_position.x, shuttle.global_position.z - global_position.z).length() if shuttle != null else 99.0

	# Predict Ground Charge-and-Release Jump & Stamina immediately on Online Client (0ms!)
	_try_takeoff_jump(dt, input, rules, shuttle, dist_to_sh)

	# Predict Manual Dash immediately when player explicitly presses the Dash key/button (respecting stamina!)
	if rules != null and rules.phase == MatchRules.Phase.RALLY and is_grounded and dash_cooldown <= 0.0 and _dash_locked_timer <= 0.0 and (not stamina_exhausted) and stamina >= 18.0 and _swing_state != SwingState.SKILL_CHARGE and _swing_state != SwingState.SKILL_WINDUP:
		if input.has_action(InputFrame.ACTION_DASH):
			var dash_dir := input.move_xz
			if dash_dir.length_squared() < 0.04 and shuttle != null and shuttle.active_in_flight:
				var to_land := Vector2(shuttle.predicted_landing.x - global_position.x, shuttle.predicted_landing.z - global_position.z)
				if to_land.length() > 0.2:
					dash_dir = to_land.normalized()
			if dash_dir.length_squared() >= 0.04:
				dash_dir = dash_dir.normalized()
				_consume_stamina(22.0, 0.55)
				_dash_timer = 0.15
				var dash_spd := (DOUBLES_DASH_OD_SPEED if _overdrive_timer > 0.0 else DOUBLES_DASH_SPEED) if (mode != null and mode.is_doubles()) else (14.2 if _overdrive_timer > 0.0 else 12.2)
				_dash_vel = dash_dir * dash_spd
				dash_cooldown = 0.50 if _overdrive_timer > 0.0 else 0.95
				_takeoff_stretch = 0.35
				dashed_now = true
				dashed.emit(self, global_position, Vector3(dash_dir.x, 0.0, dash_dir.y))

	# Exact mirror of Host movement physics (identical acceleration, shoe-grip braking, fatigue & bounds!)
	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - dt)
		vel_xz = _dash_vel
	else:
		var mv := input.move_xz
		if mv.length() > 1.0:
			mv = mv.normalized()
		var chill_mult := 0.72 if _chill_timer > 0.0 else 1.0
		var time_mult := 0.65 if _time_slow_timer > 0.0 else 1.0
		var od_mult := 1.22 if _overdrive_timer > 0.0 else 1.0
		var haste_mult := 1.12 if _haste_timer > 0.0 else 1.0
		var fatigue_mult := 0.84 if stamina_exhausted else (0.92 if stamina < 35.0 else 1.0)
		var land_mult := 0.80 if _landing_slow_timer > 0.0 else 1.0
		var charge_mult := 0.55 if _jump_charging else 1.0
		var doubles_spd := DOUBLES_MOVE_MULT if (mode != null and mode.is_doubles()) else 1.0
		var target_vel := mv * _physics.move_speed * doubles_spd * chill_mult * time_mult * od_mult * haste_mult * fatigue_mult * land_mult * charge_mult
		var response: float
		if is_grounded:
			if mv.length_squared() < 0.01:
				response = 24.0
			elif vel_xz.dot(target_vel) < 0.0:
				response = 19.5
			else:
				response = 15.5
		else:
			response = 7.5
		vel_xz = vel_xz.lerp(target_vel, 1.0 - exp(-response * dt))
		if is_grounded and mv.length_squared() < 0.01 and vel_xz.length_squared() < 0.008:
			vel_xz = Vector2.ZERO

	global_position.x += vel_xz.x * dt
	global_position.z += vel_xz.y * dt
	_step_vertical_jump_physics(dt, input.has_action(InputFrame.ACTION_JUMP_HELD))

	clamp_to_court_bounds(mode, rules)

	var base_yaw := 0.0 if team == 0 else PI
	var forward_sign := 1.0 if team == 0 else -1.0
	var lean_yaw := base_yaw - clampf(vel_xz.x * 0.045, -0.36, 0.36) * forward_sign
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, lean_yaw, 1.0 - exp(-15.0 * dt))
	var sh_sc := clampf(1.0 - global_position.y * 0.14, 0.45, 1.0) * _char_scale_mult
	_shadow_disc.position.y = -global_position.y + 0.016
	_shadow_disc.scale = Vector3(sh_sc, 1.0, sh_sc)
	_selection_ring.position.y = -global_position.y + 0.022
	_step_local_marker()
	var local_vel := Vector2(vel_xz.x * forward_sign, vel_xz.y * forward_sign)
	_animate_chibi(dt, local_vel, false)
	return dashed_now


func clamp_to_court_bounds(mode: MatchModeData, rules: MatchRules) -> void:
	if rules != null and rules.phase == MatchRules.Phase.SERVE:
		var sbox := rules.get_player_serve_box(team, role_index)
		var cx := clampf(global_position.x, float(sbox["x_min"]), float(sbox["x_max"]))
		var cz := clampf(global_position.z, float(sbox["z_min"]), float(sbox["z_max"]))
		if absf(cx - global_position.x) > 0.0001:
			vel_xz.x = 0.0
		if absf(cz - global_position.z) > 0.0001:
			vel_xz.y = 0.0
		global_position.x = cx
		global_position.z = cz
	elif mode != null:
		var bound_x := mode.court_half_width + 3.20
		var bound_z_far := mode.court_half_length + 2.80
		var net_margin := 0.56
		global_position.x = clampf(global_position.x, -bound_x, bound_x)
		if team == 0:
			global_position.z = clampf(global_position.z, net_margin, bound_z_far)
		else:
			global_position.z = clampf(global_position.z, -bound_z_far, -net_margin)


func apply_remote_snapshot(dt: float, target_pos: Vector3, target_vel_xz: Vector2, target_grounded: bool, shuttle: Shuttlecock) -> void:
	# Smooth interpolation for remote online peers (zero jitter, live gaze + directional footwork!)
	_in_match_sim = true
	_anim_time += dt
	if _chill_timer > 0.0:
		_chill_timer = maxf(0.0, _chill_timer - dt)
	if _overdrive_timer > 0.0:
		_overdrive_timer = maxf(0.0, _overdrive_timer - dt)
	if _dash_locked_timer > 0.0:
		_dash_locked_timer = maxf(0.0, _dash_locked_timer - dt)
	if _time_slow_timer > 0.0:
		_time_slow_timer = maxf(0.0, _time_slow_timer - dt)
	if _haste_timer > 0.0:
		_haste_timer = maxf(0.0, _haste_timer - dt)
	if _swing_state == SwingState.NONE:
		var want_a := 1.45 if _overdrive_timer > 0.0 else (0.52 if skill_ready else 0.0)
		var want_c := Color(1.0, 0.84, 0.16) if _overdrive_timer > 0.0 else _aura_color
		if absf(_aura_strength - want_a) > 0.02:
			set_aura_state(want_a, want_c)
	if _emote_state != 0:
		_emote_time += dt
	if _swing_state == SwingState.FOLLOW:
		_swing_elapsed += dt
		if _swing_elapsed >= SWING_FOLLOW_DURATION:
			_swing_state = SwingState.NONE
			_swing_elapsed = 0.0
			_swing_skill_id = &""
			if _chill_timer <= 0.0:
				set_aura_state(0.0, _aura_color)
	if _skill_ready_ring != null:
		_skill_ready_ring.visible = is_human and skill_ready
		_skill_ready_ring.position.y = -global_position.y + 0.030
		if _skill_ready_ring.visible:
			var sp := 1.0 + sin(_anim_time * 7.5) * 0.12
			_skill_ready_ring.scale = Vector3(sp, 1.0, sp)
			_skill_ready_ring.rotation.y += dt * 3.0
	if shuttle != null:
		_gaze_world_target = shuttle.global_position
		_has_gaze_target = true
	if global_position.distance_squared_to(target_pos) > 9.0:
		global_position = target_pos
	else:
		global_position = global_position.lerp(target_pos, 1.0 - exp(-26.0 * dt))
	vel_xz = vel_xz.lerp(target_vel_xz, 1.0 - exp(-18.0 * dt))
	is_grounded = target_grounded
	var base_yaw := 0.0 if team == 0 else PI
	var forward_sign := 1.0 if team == 0 else -1.0
	var lean_yaw := base_yaw - clampf(vel_xz.x * 0.045, -0.36, 0.36) * forward_sign
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, lean_yaw, 1.0 - exp(-15.0 * dt))
	var sh_sc := clampf(1.0 - global_position.y * 0.14, 0.45, 1.0) * _char_scale_mult
	_shadow_disc.position.y = -global_position.y + 0.016
	_shadow_disc.scale = Vector3(sh_sc, 1.0, sh_sc)
	_selection_ring.position.y = -global_position.y + 0.022
	_step_local_marker()
	var local_vel := Vector2(vel_xz.x * forward_sign, vel_xz.y * forward_sign)
	_animate_chibi(dt, local_vel, false)


func trigger_remote_swing_visual(shot_kind: StringName, is_jump_smash: bool, is_backhand: bool, skill_id: StringName = &"") -> void:
	_swing_kind = shot_kind
	_swing_is_jump_smash = is_jump_smash
	_swing_backhand = is_backhand
	_swing_skill_id = skill_id
	if _swing_state == SwingState.FOLLOW and skill_id == &"":
		_swing_elapsed = minf(_swing_elapsed, 0.08)
	else:
		_swing_state = SwingState.FOLLOW
		_swing_elapsed = 0.0
	if skill_id == &"":
		set_aura_state(0.0, _aura_color)


func set_focus_boost(active: bool) -> void:
	focus_boost_active = active
	if _swing_state == SwingState.NONE:
		if active:
			set_aura_state(1.15, Color(0.18, 0.92, 1.0))
		elif _chill_timer <= 0.0:
			set_aura_state(0.52 if skill_ready else 0.0, _aura_color)


func update_local_aim_reticle(aim_world: Vector2, has_aim: bool) -> void:
	if _aim_reticle == null:
		return
	if is_local_viewer and has_aim:
		_aim_reticle.visible = true
		_aim_reticle.global_position = Vector3(aim_world.x, 0.025, aim_world.y)
	else:
		_aim_reticle.visible = false


func capture_replay_state() -> Dictionary:
	var p := global_position if is_inside_tree() else position
	return {
		"id": player_id,
		"pos": p,
		"vel_xz": vel_xz,
		"vel_y": vel_y,
		"grounded": is_grounded,
		"yaw": _visual_root.rotation.y if _visual_root != null else 0.0,
		"sw_st": int(_swing_state),
		"sw_el": _swing_elapsed,
		"sw_k": _swing_kind,
		"sw_bh": _swing_backhand,
		"sw_js": _swing_is_jump_smash,
		"sw_sk": _swing_skill_id,
		"aura_s": _aura_strength,
		"aura_c": _aura_color,
	}


func apply_replay_state(st: Dictionary, dt: float, shuttle: Shuttlecock) -> void:
	# Pure faithful highlight playback — ZERO celebration/slump emote, ZERO gameplay reticle clutter!
	_in_match_sim = true
	_emote_state = 0
	_emote_time = 0.0
	_anim_time += dt
	var pos := st["pos"] as Vector3
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	vel_xz = st["vel_xz"] as Vector2
	vel_y = float(st["vel_y"])
	is_grounded = bool(st["grounded"])
	if _visual_root != null:
		_visual_root.rotation.y = float(st["yaw"])
	_swing_state = int(st["sw_st"]) as SwingState
	_swing_elapsed = float(st["sw_el"])
	_swing_kind = st["sw_k"] as StringName
	_swing_backhand = bool(st["sw_bh"])
	_swing_is_jump_smash = bool(st["sw_js"])
	_swing_skill_id = st["sw_sk"] as StringName
	set_aura_state(float(st.get("aura_s", 0.0)), st.get("aura_c", _aura_color) as Color)
	if _aim_reticle != null:
		_aim_reticle.visible = false
	if _smash_cue_ring != null:
		_smash_cue_ring.visible = false
	if _skill_ready_ring != null:
		_skill_ready_ring.visible = false
	if _local_marker != null:
		_local_marker.visible = false
	if shuttle != null:
		_gaze_world_target = shuttle.global_position
		_has_gaze_target = true
	var sh_sc := clampf(1.0 - pos.y * 0.14, 0.45, 1.0) * _char_scale_mult
	_shadow_disc.position.y = -pos.y + 0.016
	_shadow_disc.scale = Vector3(sh_sc, 1.0, sh_sc)
	_selection_ring.position.y = -pos.y + 0.022
	var forward_sign := 1.0 if team == 0 else -1.0
	var local_vel := Vector2(vel_xz.x * forward_sign, vel_xz.y * forward_sign)
	_animate_chibi(dt, local_vel, false)
