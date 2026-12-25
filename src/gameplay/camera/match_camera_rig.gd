class_name MatchCameraRig
extends Node3D

# AAA 60-144fps Unscaled Multi-Angle Cinematic 3D Badminton Camera Director:
# - BROADCAST: Wide telephoto broadcast view keeping 100% of court crisp & readable
# - AIM REF CAM: Dedicated unshaken/unzoomed reference camera so PC mouse aiming has ZERO jitter!
# - SKILL_CUTIN (1.15s): Instant hard-cut low-angle anime hero close-up orbit + Dutch tilt + dolly-zoom!
# - SKILL_WINDUP (0.22s): Tight over-the-shoulder strike tension push right before contact!
# - SKILL_IMPACT (0.20s): Explosive radial FOV punch + dramatic strike angle!
# - SKILL_CHASE (0.76s): Silky bullet-time side-rail chase tracking the blazing vector shuttle over the net!
# - VICTORY_ORBIT: Heroic celebratory orbit around the winning athlete with confetti!

@onready var camera: Camera3D = $Camera3D

enum CamMode { BROADCAST, JUMP_FOCUS, SKILL_CUTIN, SKILL_WINDUP, SKILL_IMPACT, SKILL_CHASE, VICTORY_ORBIT, VS_INTRO, INSTANT_REPLAY }

const BASE_FOV: float = 41.0
const NEUTRAL_POS: Vector3 = Vector3(0.0, 11.05, 15.65)
const NEUTRAL_LOOK: Vector3 = Vector3(0.0, 0.25, -0.35)

const PRESET_CONFIGS: Dictionary = {
	"balanced": {
		"pos": Vector3(0.0, 11.05, 15.65),
		"look": Vector3(0.0, 0.25, -0.35),
		"fov": 41.0,
		"jump_y": 10.50,
		"jump_z": 15.00,
		"jump_fov": 39.2,
		"track_x": 0.65,
		"track_z": 0.50,
	},
	"dynamic": {
		"pos": Vector3(0.0, 9.55, 16.45),
		"look": Vector3(0.0, 0.18, 0.75),
		"fov": 52.0,
		"jump_y": 8.95,
		"jump_z": 15.65,
		"jump_fov": 50.8,
		"track_x": 0.95,
		"track_z": 0.85,
		"dynamic": true,
	},
	"tactical": {
		"pos": Vector3(0.0, 13.70, 14.25),
		"look": Vector3(0.0, 0.15, -0.30),
		"fov": 44.5,
		"jump_y": 13.10,
		"jump_z": 13.65,
		"jump_fov": 42.8,
		"track_x": 0.55,
		"track_z": 0.45,
	},
}

# Supports Online PvP Mirrored Perspective! viewer_team=0 sits at +Z looking -Z; viewer_team=1 sits at -Z looking +Z!
var viewer_team: int = 0
var is_doubles_camera: bool = false
var camera_preset: String = "balanced"
var _preset_pos: Vector3 = NEUTRAL_POS
var _preset_look: Vector3 = NEUTRAL_LOOK
var _preset_fov: float = BASE_FOV
var _preset_jump_y: float = 10.05
var _preset_jump_z: float = 14.35
var _preset_jump_fov: float = 38.8
var _preset_track_x: float = 0.70
var _preset_track_z: float = 0.50
var _preset_is_dynamic: bool = false
var _orbit_yaw: float = 0.0
var _serve_glide_timer: float = 0.0
var _smooth_pos: Vector3 = NEUTRAL_POS
var _smooth_look: Vector3 = NEUTRAL_LOOK
var _smooth_fov: float = BASE_FOV
var _aim_ref_cam: Camera3D
var _mode: CamMode = CamMode.BROADCAST
var _shake: float = 0.0
var _shake_time: float = 0.0
var _punch_zoom: float = 0.0
var _smash_focus_active: bool = false
var _smash_focus_pos: Vector3 = Vector3.ZERO

var _cin_elapsed: float = 0.0
var _cin_duration: float = 1.15
var _cin_preset: StringName = &"meteor_soar"
var _cin_hero: Node3D = null
var _cin_team: int = 0
var _cin_impact_pos: Vector3 = Vector3.ZERO
var _cin_shot_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var _current_roll: float = 0.0
var _current_look: Vector3 = NEUTRAL_LOOK
var _hard_cut_pending: bool = false


func _ready() -> void:
	camera.fov = BASE_FOV
	camera.current = true
	global_position = NEUTRAL_POS
	_current_look = NEUTRAL_LOOK
	camera.look_at(NEUTRAL_LOOK, Vector3.UP)

	_aim_ref_cam = Camera3D.new()
	_aim_ref_cam.name = "AimRefCamera"
	_aim_ref_cam.fov = BASE_FOV
	_aim_ref_cam.current = false
	_aim_ref_cam.top_level = true
	add_child(_aim_ref_cam)
	_aim_ref_cam.global_position = NEUTRAL_POS
	_aim_ref_cam.look_at(NEUTRAL_LOOK, Vector3.UP)


func is_cinematic_active() -> bool:
	return _mode == CamMode.SKILL_CUTIN or _mode == CamMode.SKILL_WINDUP or _mode == CamMode.SKILL_IMPACT or _mode == CamMode.SKILL_CHASE


func add_shake(amount: float, zoom_punch: float = 0.0) -> void:
	var us := get_node_or_null("/root/UserSettings")
	if us == null or bool(us.get("screen_shake_enabled")):
		var mob_mul := 0.60 if PlatformProfile.is_mobile() else 1.0
		_shake = minf(0.44, _shake + amount * mob_mul)
	_punch_zoom = minf(1.20, _punch_zoom + zoom_punch)


func set_smash_focus(active: bool, focus_pos: Vector3) -> void:
	_smash_focus_active = active
	_smash_focus_pos = focus_pos
	if active and _mode == CamMode.BROADCAST:
		_mode = CamMode.JUMP_FOCUS
	elif not active and _mode == CamMode.JUMP_FOCUS:
		_mode = CamMode.BROADCAST


func start_skill_cutin(hero: Node3D, team: int, preset: StringName, duration: float = 1.15) -> void:
	_mode = CamMode.SKILL_CUTIN
	_cin_hero = hero
	_cin_team = team
	_cin_preset = preset
	_cin_elapsed = 0.0
	_cin_duration = maxf(0.35, duration)
	_hard_cut_pending = true


func start_skill_windup(hero: Node3D, team: int, duration: float = 0.22) -> void:
	_mode = CamMode.SKILL_WINDUP
	_cin_hero = hero
	_cin_team = team
	_cin_elapsed = 0.0
	_cin_duration = maxf(0.12, duration)
	_hard_cut_pending = true


func trigger_skill_impact(contact_pos: Vector3, shot_vel: Vector3, team: int, duration: float = 0.12) -> void:
	# Return immediately to clean Broadcast court perspective on impact so defender keeps 100% spatial awareness!
	_mode = CamMode.BROADCAST
	_cin_impact_pos = contact_pos
	_cin_shot_dir = shot_vel.normalized() if shot_vel.length_squared() > 0.01 else Vector3(0.0, -0.3, -1.0 if team == 0 else 1.0)
	_cin_team = team
	_cin_elapsed = 0.0
	_cin_duration = maxf(0.06, duration)
	_hard_cut_pending = false
	add_shake(0.22, 0.35)


func start_skill_chase(shot_vel: Vector3, team: int, duration: float = 0.48) -> void:
	# Stay on clean Broadcast court view (no disorienting sideways rail camera!) so player can read & defend Ultimates!
	_mode = CamMode.BROADCAST
	_cin_shot_dir = shot_vel.normalized() if shot_vel.length_squared() > 0.01 else Vector3(0.0, -0.2, -1.0 if team == 0 else 1.0)
	_cin_team = team
	_cin_elapsed = 0.0
	_cin_duration = maxf(0.20, duration)
	_hard_cut_pending = false


func start_victory_orbit(winner_hero: Node3D, team: int) -> void:
	_mode = CamMode.VICTORY_ORBIT
	_cin_hero = winner_hero
	_cin_team = team
	_cin_elapsed = 0.0
	_hard_cut_pending = false


func start_vs_intro(duration: float = 1.55) -> void:
	_mode = CamMode.VS_INTRO
	_cin_elapsed = 0.0
	_cin_duration = maxf(0.6, duration)
	_hard_cut_pending = true


func start_instant_replay(focus_team: int = 0) -> void:
	_mode = CamMode.INSTANT_REPLAY
	_cin_team = focus_team
	_cin_elapsed = 0.0
	_hard_cut_pending = true


func end_cinematic() -> void:
	_mode = CamMode.BROADCAST
	_smash_focus_active = false
	_cin_hero = null
	_hard_cut_pending = false


func set_doubles_mode(enabled: bool) -> void:
	is_doubles_camera = enabled


func _mobile_cam_offsets(is_dynamic: bool = false) -> Dictionary:
	# Desktop PC returns zero offsets — 100% unchanged!
	# Mobile pulls closer & pitches slightly down (verified across 16:9 & 21:9, 1v1 & 2v2 with zero baseline or 5.5m apex clipping!)
	# so the court, players & shuttlecock fill ~25% more screen height on 6-inch mobile browsers!
	if not PlatformProfile.is_mobile():
		return {"dy": 0.0, "dz": 0.0, "dfov": 0.0, "look_z": 0.0}
	if is_dynamic:
		return {"dy": 0.10, "dz": -0.55, "dfov": -1.3, "look_z": 0.50}
	return {"dy": 0.25, "dz": -0.75, "dfov": 0.5, "look_z": 0.85}


func set_camera_preset(preset: String, snap: bool = false) -> void:
	var mapped := "balanced" if (preset == "behind" or preset == "action") else preset
	var key := mapped if PRESET_CONFIGS.has(mapped) else "balanced"
	camera_preset = key
	var cfg: Dictionary = PRESET_CONFIGS[key]
	_preset_pos = cfg["pos"] as Vector3
	_preset_look = cfg["look"] as Vector3
	_preset_fov = float(cfg["fov"])
	_preset_jump_y = float(cfg["jump_y"])
	_preset_jump_z = float(cfg["jump_z"])
	_preset_jump_fov = float(cfg["jump_fov"])
	_preset_track_x = float(cfg["track_x"])
	_preset_track_z = float(cfg["track_z"])
	_preset_is_dynamic = bool(cfg.get("dynamic", false))
	if snap:
		_orbit_yaw = 0.0
		var zs := 1.0 if viewer_team == 0 else -1.0
		var mob := _mobile_cam_offsets(_preset_is_dynamic)
		var dy_off := (1.15 if (is_doubles_camera and not _preset_is_dynamic) else (0.90 if is_doubles_camera else 0.0)) + float(mob["dy"])
		var dz_off := (1.45 if (is_doubles_camera and not _preset_is_dynamic) else (1.35 if is_doubles_camera else 0.0)) + float(mob["dz"])
		var dfov := (1.6 if is_doubles_camera else 0.0) + float(mob["dfov"])
		var np := Vector3(0.0, _preset_pos.y + dy_off, (_preset_pos.z + dz_off) * zs)
		var nl := Vector3(0.0, _preset_look.y, (_preset_look.z + float(mob["look_z"])) * zs)
		global_position = np
		_current_look = nl
		_smooth_pos = np
		_smooth_look = nl
		_smooth_fov = _preset_fov + dfov
		if camera != null:
			camera.fov = _smooth_fov
			camera.look_at(nl, Vector3.UP)
		if _aim_ref_cam != null:
			_aim_ref_cam.fov = _smooth_fov
			_aim_ref_cam.global_position = np
			_aim_ref_cam.look_at(nl, Vector3.UP)


func notify_serve_transition() -> void:
	_serve_glide_timer = 0.45


func set_viewer_team(team_idx: int) -> void:
	viewer_team = 1 if team_idx == 1 else 0
	_orbit_yaw = 0.0
	var zs := 1.0 if viewer_team == 0 else -1.0
	var mob := _mobile_cam_offsets(_preset_is_dynamic)
	var dy_off := (1.15 if (is_doubles_camera and not _preset_is_dynamic) else (0.90 if is_doubles_camera else 0.0)) + float(mob["dy"])
	var dz_off := (1.45 if (is_doubles_camera and not _preset_is_dynamic) else (1.35 if is_doubles_camera else 0.0)) + float(mob["dz"])
	var dfov := (1.6 if is_doubles_camera else 0.0) + float(mob["dfov"])
	var np := Vector3(0.0, _preset_pos.y + dy_off, (_preset_pos.z + dz_off) * zs)
	var nl := Vector3(0.0, _preset_look.y, (_preset_look.z + float(mob["look_z"])) * zs)
	global_position = np
	_current_look = nl
	_smooth_pos = np
	_smooth_look = nl
	_smooth_fov = _preset_fov + dfov
	if camera != null:
		camera.fov = _smooth_fov
		camera.look_at(nl, Vector3.UP)
	if _aim_ref_cam != null:
		_aim_ref_cam.fov = _smooth_fov
		_aim_ref_cam.global_position = np
		_aim_ref_cam.look_at(nl, Vector3.UP)


func raycast_to_court_stable(screen_pos: Vector2) -> Dictionary:
	var ref := _aim_ref_cam if _aim_ref_cam != null else camera
	if ref == null:
		return {"hit": false, "pos": Vector3.ZERO}
	var origin := ref.project_ray_origin(screen_pos)
	var dir := ref.project_ray_normal(screen_pos)
	var opp_back_z := -(MatchModeData.BACK_BOUNDARY_LINE - 0.10) if viewer_team == 0 else (MatchModeData.BACK_BOUNDARY_LINE - 0.10)
	if dir.y >= -0.02:
		var denom := minf(dir.z, -0.05) if viewer_team == 0 else maxf(dir.z, 0.05)
		var t_back := (opp_back_z - origin.z) / denom
		var p_back := origin + dir * maxf(t_back, 1.0)
		return {"hit": true, "pos": Vector3(p_back.x, 0.0, opp_back_z)}
	var t := -origin.y / dir.y
	if t <= 0.0:
		return {"hit": false, "pos": Vector3.ZERO}
	return {"hit": true, "pos": origin + dir * t}


func update_rig(real_dt: float, shuttle_pos: Vector3, player_pos: Vector3, is_serving: bool = false) -> void:
	var dt := minf(real_dt, 0.05)
	_shake_time += dt
	_shake = maxf(0.0, _shake - dt * 2.8)
	_serve_glide_timer = maxf(0.0, _serve_glide_timer - dt)
	var zoom_decay := 3.2 if _smash_focus_active else 6.8
	_punch_zoom = lerpf(_punch_zoom, 0.0, 1.0 - exp(-zoom_decay * dt))

	# 1. Stabilized Auto-Framed Broadcast & Comfort-First Dynamic Camera (ZERO horizon roll, ZERO wobble!)
	var zs := 1.0 if viewer_team == 0 else -1.0
	var mob := _mobile_cam_offsets(_preset_is_dynamic)
	var base_pos: Vector3
	var base_look: Vector3
	var eff_base_fov: float = _preset_fov

	if _preset_is_dynamic:
		# Wide-Arena Full-Court Dynamic Camera (Just Volleyball style spacious framing on ALL 4 sides!):
		# - Shows 100% of BOTH court halves PLUS wide unobstructed outer free-zone behind near baseline,
		#   left/right sidelines & far baseline (never clips the near back line off the bottom edge!)
		# - Pulls wide on Serve; glides smoothly closer as you attack the net (0 deg horizon roll, zero wobble!)
		var p_depth := clampf(player_pos.z * zs, 0.70, 9.20)
		var net_prox := clampf(1.0 - (p_depth - 1.10) / 6.20, 0.0, 1.0)
		var wing_raw := clampf((absf(player_pos.x) - 0.90) / 2.40, 0.0, 1.0)
		var wing_smooth := wing_raw * wing_raw * (3.0 - 2.0 * wing_raw)
		var wing_signed := signf(player_pos.x * zs) * wing_smooth

		var target_yaw_deg: float
		var orbit_r: float
		var orbit_h: float
		var dbl_r := (1.35 if is_doubles_camera else 0.0) + float(mob["dz"])
		var dbl_h := (0.90 if is_doubles_camera else 0.0) + float(mob["dy"])
		var dbl_f := (1.5 if is_doubles_camera else 0.0) + float(mob["dfov"])
		if is_serving:
			target_yaw_deg = 0.0
			orbit_r = 16.40 + dbl_r
			orbit_h = 9.75 + dbl_h
			base_look = Vector3(0.0, 0.15, (0.90 + float(mob["look_z"])) * zs)
			eff_base_fov = 52.5 + dbl_f
		else:
			target_yaw_deg = clampf(wing_signed * (5.0 + 3.5 * net_prox), -8.5, 8.5)
			var pivot_x := clampf(player_pos.x * 0.18, -1.05, 1.05)
			var pivot_y := clampf(0.22 + clampf(shuttle_pos.y * 0.035, 0.0, 0.22), 0.18, 0.48)
			var pivot_z_mag := clampf((p_depth - 4.2) * 0.22 + 0.75 + float(mob["look_z"]), -0.25, 2.35)
			base_look = Vector3(pivot_x, pivot_y, pivot_z_mag * zs)
			orbit_r = lerpf(15.65, 13.45, net_prox) + dbl_r
			orbit_h = lerpf(9.25, 7.85, net_prox) + dbl_h
			eff_base_fov = 52.0 + dbl_f

		_orbit_yaw = lerpf(_orbit_yaw, deg_to_rad(target_yaw_deg), 1.0 - exp(-2.6 * dt))
		var cam_off := Vector3(sin(_orbit_yaw) * orbit_r * zs, orbit_h, cos(_orbit_yaw) * orbit_r * zs)
		base_pos = base_look + cam_off
		base_pos.y = maxf(base_pos.y, 6.20)
	else:
		_orbit_yaw = lerpf(_orbit_yaw, 0.0, 1.0 - exp(-5.0 * dt))
		var dbl_y := (1.15 if is_doubles_camera else 0.0) + float(mob["dy"])
		var dbl_z := (1.45 if is_doubles_camera else 0.0) + float(mob["dz"])
		eff_base_fov = _preset_fov + (1.6 if is_doubles_camera else 0.0) + float(mob["dfov"])
		var track_x := clampf(player_pos.x * 0.09 + shuttle_pos.x * 0.07, -_preset_track_x, _preset_track_x)
		var track_z_back := clampf((player_pos.z * zs - 4.4) * 0.11, -0.15, _preset_track_z)
		base_pos = Vector3(track_x, _preset_pos.y + dbl_y, (_preset_pos.z + dbl_z + track_z_back) * zs)
		base_look = Vector3(track_x * 0.22, _preset_look.y, (_preset_look.z + float(mob["look_z"]) + track_z_back * 0.22) * zs)

	var desired_pos := base_pos
	var desired_look := base_look if _preset_is_dynamic else Vector3(base_look.x, base_look.y + clampf(shuttle_pos.y * 0.04, 0.0, 0.26), base_look.z)
	var desired_fov := eff_base_fov
	var desired_roll := 0.0
	var follow_rate := 4.6 if _preset_is_dynamic else 6.8
	if _serve_glide_timer > 0.0 and _mode == CamMode.BROADCAST:
		follow_rate = 4.2
	elif _mode == CamMode.BROADCAST and _smooth_pos.distance_squared_to(desired_pos) > 4.0:
		follow_rate = 8.5

	match _mode:
		CamMode.JUMP_FOCUS:
			# Subtle steady aerial focus — preserves full court readability without jarring zoom or tilt!
			var fx := clampf(_smash_focus_pos.x * 0.18, -0.9, 0.9)
			var j_dy := (1.05 if is_doubles_camera else 0.0) + float(mob["dy"])
			var j_dz := (1.35 if is_doubles_camera else 0.0) + float(mob["dz"])
			var j_df := (1.5 if is_doubles_camera else 0.0) + float(mob["dfov"])
			desired_pos = Vector3(fx, _preset_jump_y + j_dy, (_preset_jump_z + j_dz) * zs)
			desired_look = Vector3(_smash_focus_pos.x * 0.22, clampf(_smash_focus_pos.y * 0.28 + 0.20, 0.35, 1.15), base_look.z)
			desired_fov = _preset_jump_fov + j_df
			desired_roll = 0.0
			follow_rate = 7.4

		CamMode.SKILL_CUTIN:
			# Full silky 60-144 FPS dramatic anime hero close-up orbit — 10 unique Hero camera angles!
			_cin_elapsed += dt
			var p := clampf(_cin_elapsed / _cin_duration, 0.0, 1.0)
			var ease_p := 1.0 - pow(1.0 - p, 2.6)
			var hpos := _cin_hero.global_position if (_cin_hero != null and is_instance_valid(_cin_hero)) else player_pos
			var fwd := -1.0 if _cin_team == 0 else 1.0
			var focus_head := hpos + Vector3(0.0, 1.15, 0.0)

			match _cin_preset:
				&"cyclone_whip":
					var ang := lerpf(-1.15, 0.95, ease_p)
					var rad := lerpf(3.45, 2.25, ease_p)
					desired_pos = focus_head + Vector3(sin(ang) * rad, lerpf(-0.48, 0.58, ease_p), fwd * cos(ang) * rad)
					desired_look = focus_head + Vector3(0.0, 0.08, 0.0)
					desired_fov = lerpf(33.0, 23.0, ease_p)
					desired_roll = deg_to_rad(lerpf(10.0, -6.5, ease_p))
				&"mirage_slice":
					var side_x := 1.0 if hpos.x <= 0.0 else -1.0
					desired_pos = focus_head + Vector3(side_x * lerpf(3.1, 1.75, ease_p), lerpf(-0.62, 0.18, ease_p), fwd * lerpf(2.0, 2.85, ease_p))
					desired_look = focus_head + Vector3(0.0, -0.04, 0.0)
					desired_fov = lerpf(30.0, 21.5, ease_p)
					desired_roll = deg_to_rad(lerpf(-11.0, -4.5, ease_p) * side_x)
				&"thunder_drive":
					var side_x := -1.0 if hpos.x >= 0.0 else 1.0
					desired_pos = focus_head + Vector3(side_x * lerpf(2.5, 1.10, ease_p), lerpf(-0.78, -0.22, ease_p), fwd * lerpf(3.8, 1.95, ease_p))
					desired_look = focus_head + Vector3(0.0, 0.14, 0.0)
					desired_fov = lerpf(38.0, 20.5, ease_p)
					desired_roll = deg_to_rad(7.5 * side_x)
				&"glacier_spiral":
					var ang := lerpf(0.95, -0.85, ease_p)
					var rad := lerpf(3.6, 2.1, ease_p)
					desired_pos = focus_head + Vector3(sin(ang) * rad, lerpf(1.45, -0.15, ease_p), fwd * cos(ang) * rad)
					desired_look = focus_head
					desired_fov = lerpf(32.0, 22.0, ease_p)
					desired_roll = deg_to_rad(lerpf(-8.0, 6.0, ease_p))
				&"plasma_snap":
					var snap_side := -1.0 if p < 0.45 else 1.0
					desired_pos = focus_head + Vector3(snap_side * 2.15, lerpf(-0.55, 0.35, ease_p), fwd * lerpf(2.7, 2.0, ease_p))
					desired_look = focus_head + Vector3(0.0, 0.05, 0.0)
					desired_fov = lerpf(30.0, 21.0, ease_p)
					desired_roll = deg_to_rad(9.5 * snap_side)
				&"sakura_crane":
					var ang := lerpf(-0.65, 0.72, ease_p)
					desired_pos = focus_head + Vector3(sin(ang) * 3.1, lerpf(1.65, -0.35, ease_p), fwd * cos(ang) * 2.8)
					desired_look = focus_head + Vector3(0.0, 0.15, 0.0)
					desired_fov = lerpf(34.0, 23.5, ease_p)
					desired_roll = deg_to_rad(lerpf(5.0, -5.0, ease_p))
				&"viper_tunnel":
					desired_pos = focus_head + Vector3(lerpf(-1.6, 1.4, ease_p), -0.68, fwd * lerpf(3.4, 2.0, ease_p))
					desired_look = focus_head + Vector3(0.0, 0.04, 0.0)
					desired_fov = lerpf(26.0, 20.0, ease_p)
					desired_roll = deg_to_rad(-8.5)
				&"nova_orbit":
					var ang := lerpf(-1.5, 1.5, ease_p)
					var rad := lerpf(3.5, 2.15, ease_p)
					desired_pos = focus_head + Vector3(sin(ang) * rad, lerpf(0.95, -0.30, ease_p), fwd * cos(ang) * rad)
					desired_look = focus_head + Vector3(0.0, 0.12, 0.0)
					desired_fov = lerpf(36.0, 22.0, ease_p)
					desired_roll = deg_to_rad(sin(ease_p * PI) * 11.5)
				&"phoenix_crown":
					var ang := lerpf(0.85, -0.85, ease_p)
					desired_pos = focus_head + Vector3(sin(ang) * 2.8, lerpf(-0.92, 0.25, ease_p), fwd * cos(ang) * 2.55)
					desired_look = focus_head + Vector3(0.0, 0.28, 0.0)
					desired_fov = lerpf(36.0, 20.5, ease_p)
					desired_roll = deg_to_rad(lerpf(-10.0, 8.0, ease_p))
				_:
					var ang := lerpf(0.78, -0.62, ease_p)
					var rad := lerpf(3.45, 2.20, ease_p)
					desired_pos = focus_head + Vector3(sin(ang) * rad, lerpf(-0.86, -0.10, ease_p), fwd * cos(ang) * rad)
					desired_look = focus_head + Vector3(0.0, 0.24, 0.0)
					desired_fov = lerpf(34.0, 22.5, ease_p)
					desired_roll = deg_to_rad(lerpf(-9.0, 5.5, ease_p))

			desired_pos.y = maxf(desired_pos.y, 0.48)
			follow_rate = 18.0

		CamMode.SKILL_WINDUP:
			# Cut #2: Tight dramatic Over-the-Shoulder push watching the racket whip into the shuttle!
			_cin_elapsed += dt
			var p := clampf(_cin_elapsed / _cin_duration, 0.0, 1.0)
			var hpos := _cin_hero.global_position if (_cin_hero != null and is_instance_valid(_cin_hero)) else player_pos
			var back_z := 1.0 if _cin_team == 0 else -1.0
			var side_sign := -1.0 if hpos.x >= 0.0 else 1.0
			desired_pos = hpos + Vector3(side_sign * lerpf(1.75, 1.45, p), lerpf(1.95, 1.65, p), back_z * lerpf(2.85, 2.15, p))
			desired_look = shuttle_pos.lerp(hpos + Vector3(0.0, 1.45, -back_z * 2.5), 0.35)
			desired_fov = lerpf(29.0, 23.0, p)
			desired_roll = deg_to_rad(6.0 * side_sign)
			follow_rate = 22.0

		CamMode.SKILL_IMPACT:
			# Explosive radial FOV kick on contact frame!
			_cin_elapsed += dt
			var p := clampf(_cin_elapsed / _cin_duration, 0.0, 1.0)
			var back_z := 1.0 if _cin_team == 0 else -1.0
			var side_sign := -1.0 if _cin_impact_pos.x >= 0.0 else 1.0
			desired_pos = _cin_impact_pos + Vector3(side_sign * 2.1, 0.80, back_z * 3.1)
			desired_pos.y = maxf(desired_pos.y, 1.25)
			desired_look = _cin_impact_pos + _cin_shot_dir * lerpf(1.2, 6.2, p)
			desired_fov = lerpf(22.5, 45.0, 1.0 - pow(1.0 - p, 2.0))
			desired_roll = deg_to_rad(5.5 * side_sign * (1.0 - p))
			follow_rate = 24.0

		CamMode.SKILL_CHASE:
			# Cut #3: Luscious bullet-time side-rail chase tracking the blazing vector shuttle over the net!
			_cin_elapsed += dt
			var p := clampf(_cin_elapsed / _cin_duration, 0.0, 1.0)
			var back_z := 1.0 if _cin_team == 0 else -1.0
			var rail_side := 1.0 if shuttle_pos.x <= 0.0 else -1.0
			var chase_z_lo := -9.5 if viewer_team == 0 else -13.5
			var chase_z_hi := 13.5 if viewer_team == 0 else 9.5
			var chase_pos := Vector3(
				clampf(shuttle_pos.x * 0.50 + rail_side * 4.5, -7.4, 7.4),
				clampf(shuttle_pos.y + 1.50, 2.30, 6.2),
				clampf(shuttle_pos.z + back_z * 5.0, chase_z_lo, chase_z_hi)
			)
			var chase_look := shuttle_pos + Vector3(0.0, -0.15, -back_z * 1.4)
			var blend_back := smoothstep_f(0.58, 1.0, p)
			desired_pos = chase_pos.lerp(base_pos, blend_back)
			desired_look = chase_look.lerp(base_look, blend_back)
			desired_fov = lerpf(43.5, _preset_fov, blend_back)
			desired_roll = deg_to_rad(lerpf(3.4 * rail_side, 0.0, blend_back))
			follow_rate = 13.5

		CamMode.VICTORY_ORBIT:
			_cin_elapsed += dt
			var hpos := _cin_hero.global_position if (_cin_hero != null and is_instance_valid(_cin_hero)) else player_pos
			var ang := _cin_elapsed * 0.72 + (0.4 if _cin_team == 0 else PI + 0.4)
			desired_pos = hpos + Vector3(sin(ang) * 4.2, 2.15 + sin(_cin_elapsed * 1.2) * 0.18, cos(ang) * 4.2)
			desired_look = hpos + Vector3(0.0, 1.05, 0.0)
			desired_fov = 34.0
			desired_roll = 0.0
			follow_rate = 5.5

		CamMode.VS_INTRO:
			# Grand sweeping stadium intro dolly down to the high-angle broadcast view!
			_cin_elapsed += dt
			var p := clampf(_cin_elapsed / _cin_duration, 0.0, 1.0)
			var ep := smoothstep_f(0.0, 1.0, p)
			var start_p := Vector3(-5.8 * zs, _preset_pos.y + 2.4, (_preset_pos.z + 2.6) * zs)
			desired_pos = start_p.lerp(base_pos, ep)
			desired_look = Vector3(0.0, 1.2, 0.0).lerp(base_look, ep)
			desired_fov = lerpf(_preset_fov + 5.5, _preset_fov, ep)
			desired_roll = deg_to_rad(lerpf(-3.2, 0.0, ep))
			follow_rate = 10.0
			if p >= 1.0:
				_mode = CamMode.BROADCAST

		CamMode.INSTANT_REPLAY:
			# Olympic/BWF Side-Court Hawk-Eye Slow-Mo Instant Replay Tracking Dolly!
			_cin_elapsed += dt
			var side_x := 7.4 if _cin_team == 0 else -7.4
			desired_pos = Vector3(
				side_x,
				clampf(shuttle_pos.y * 0.55 + 1.85, 2.1, 4.8),
				clampf(shuttle_pos.z * 0.65, -4.5, 4.5)
			)
			desired_look = shuttle_pos.lerp(Vector3(0.0, 1.4, 0.0), 0.25)
			desired_fov = 31.5
			desired_roll = deg_to_rad(2.2 if side_x > 0.0 else -2.2)
			follow_rate = 12.0

	if _hard_cut_pending:
		_smooth_pos = desired_pos
		_smooth_look = desired_look
		_smooth_fov = clampf(desired_fov, 19.0, 62.0)
		_current_roll = desired_roll
		_hard_cut_pending = false
	else:
		var k := 1.0 - exp(-follow_rate * dt)
		_smooth_pos = _smooth_pos.lerp(desired_pos, k)
		_smooth_look = _smooth_look.lerp(desired_look, 1.0 - exp(-(follow_rate + 3.0) * dt))
		_smooth_fov = lerpf(_smooth_fov, clampf(desired_fov, 19.0, 62.0), 1.0 - exp(-12.0 * dt))
		var roll_rate := 16.0 if absf(desired_roll) < 0.001 else 10.0
		_current_roll = lerpf(_current_roll, desired_roll, 1.0 - exp(-roll_rate * dt))

	# Keep AimRefCamera 1:1 synchronized with unshaken smoothed camera for rock-solid mouse aiming!
	if _aim_ref_cam != null:
		if _mode == CamMode.BROADCAST or _mode == CamMode.JUMP_FOCUS:
			_aim_ref_cam.global_position = _smooth_pos
			_aim_ref_cam.fov = _smooth_fov
			if _smooth_pos.distance_squared_to(_smooth_look) > 0.001:
				_aim_ref_cam.look_at(_smooth_look, Vector3.UP)
		else:
			_aim_ref_cam.global_position = _aim_ref_cam.global_position.lerp(base_pos, 1.0 - exp(-10.0 * dt))
			_aim_ref_cam.fov = lerpf(_aim_ref_cam.fov, eff_base_fov, 1.0 - exp(-10.0 * dt))
			if _aim_ref_cam.global_position.distance_squared_to(base_look) > 0.001:
				_aim_ref_cam.look_at(base_look, Vector3.UP)

	var view_dir := (_smooth_look - _smooth_pos).normalized() if _smooth_pos.distance_squared_to(_smooth_look) > 0.001 else Vector3(0.0, 0.0, -zs)
	var punch_offset := view_dir * (_punch_zoom * 0.62) if (_mode == CamMode.BROADCAST or _mode == CamMode.JUMP_FOCUS) else Vector3.ZERO
	global_position = _smooth_pos + punch_offset
	_current_look = _smooth_look
	camera.fov = clampf(_smooth_fov - (_punch_zoom * 1.8 if (_mode == CamMode.BROADCAST or _mode == CamMode.JUMP_FOCUS) else 0.0), 19.0, 62.0)

	if _shake > 0.001:
		var amp := _shake * _shake * 0.26
		camera.position = Vector3(
			sin(_shake_time * 38.0) * amp,
			cos(_shake_time * 29.0) * amp * 0.85,
			0.0
		)
	else:
		camera.position = Vector3.ZERO

	var dist_sq := global_position.distance_squared_to(_current_look)
	if dist_sq > 0.001:
		camera.look_at(_current_look, Vector3.UP)
		if absf(_current_roll) > 0.0005:
			camera.rotate_object_local(Vector3.FORWARD, _current_roll)


func smoothstep_f(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.0001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
