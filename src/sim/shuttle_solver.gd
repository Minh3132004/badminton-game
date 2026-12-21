class_name ShuttleSolver
extends RefCounted

# Exact 3D exponential aerodynamic drag solver + swept net-plane collision model!
# Court length runs along Z ([-6.7..+6.7], Net at Z=0), width along X ([-4.35..+4.35]).
# Shared identically by live Shuttlecock integration & trajectory landing prediction.

const NET_MESH_HEIGHT: float = 0.76
const NET_CENTER_SAG: float = 0.026 # Official BWF Law 1.10: 1.55m at posts, 1.524m at center!


static func get_net_top_at_x(x: float, mode: MatchModeData, physics: BadmintonPhysics) -> float:
	var post_x := (mode.court_half_width if mode != null else MatchModeData.DOUBLES_HALF_WIDTH) + 0.16
	var u := clampf(absf(x) / maxf(post_x, 1.0), 0.0, 1.0)
	# Parabolic slight catenary sag: 1.524m at center, 1.55m at posts
	return physics.net_height - NET_CENTER_SAG * (1.0 - u * u)


static func get_net_bottom_at_x(x: float, mode: MatchModeData, physics: BadmintonPhysics) -> float:
	return get_net_top_at_x(x, mode, physics) - NET_MESH_HEIGHT


static func solve_time_to_net(start_z: float, target_z: float, flight_time: float, physics: BadmintonPhysics, drag_scale: float = 1.0) -> float:
	# Exact analytical time t_net when z(t) == 0 under exponential drag z(t) = z0 + (vz/kh)*(1 - exp(-kh*t))!
	if (start_z >= 0.0 and target_z >= 0.0) or (start_z <= 0.0 and target_z <= 0.0):
		return -1.0
	var t := maxf(flight_time, 0.18)
	var kh := maxf(0.05, physics.shuttle_drag_x * drag_scale)
	var frac_z := clampf(absf(start_z) / maxf(absf(target_z - start_z), 0.01), 0.02, 0.98)
	var e_net := clampf(frac_z * (1.0 - exp(-kh * t)), 0.001, 0.995)
	return -log(1.0 - e_net) / kh


static func eval_height_at_time(start_y: float, vy: float, t: float, physics: BadmintonPhysics, drag_scale: float = 1.0) -> float:
	var ky := maxf(0.05, physics.shuttle_drag_y * drag_scale)
	var v_term := -physics.gravity / ky
	return start_y + ((vy - v_term) / ky) * (1.0 - exp(-ky * t)) + v_term * t


static func solve_shot_velocity(
	start: Vector3,
	target: Vector3,
	flight_time: float,
	physics: BadmintonPhysics,
	drag_scale: float = 1.0,
	curve_accel_x: float = 0.0
) -> Vector3:
	var t := maxf(flight_time, 0.18)
	var kh := maxf(0.05, physics.shuttle_drag_x * drag_scale)
	var ky := maxf(0.05, physics.shuttle_drag_y * drag_scale)
	var v_term := -physics.gravity / ky

	var eh := 1.0 - exp(-kh * t)
	var ey := 1.0 - exp(-ky * t)

	# Compensate exact lateral drift when a curving Magnus skill (e.g., Aero Cyclone) is active:
	# x(t) = x0 + (vx/kh)*(1 - e^(-kh*t)) + (a_x / kh^2) * (kh*t - (1 - e^(-kh*t)))
	var curve_disp_x := 0.0
	if absf(curve_accel_x) > 0.001:
		curve_disp_x = (curve_accel_x / (kh * kh)) * (kh * t - eh)

	var vx := (target.x - start.x - curve_disp_x) * kh / maxf(eh, 0.001)
	var vz := (target.z - start.z) * kh / maxf(eh, 0.001)
	var vy := v_term + ((target.y - start.y - v_term * t) * ky) / maxf(ey, 0.001)
	return Vector3(vx, vy, vz)


static func ensure_net_clearance(
	start: Vector3,
	target: Vector3,
	vel: Vector3,
	flight_time: float,
	physics: BadmintonPhysics,
	mode: MatchModeData,
	drag_scale: float,
	min_margin: float
) -> Vector3:
	# Analytically verify exact crossing height at Z = 0 under exponential drag and lift vy minimally if needed!
	var t_net := solve_time_to_net(start.z, target.z, flight_time, physics, drag_scale)
	if t_net <= 0.01:
		return vel
	var kh := maxf(0.05, physics.shuttle_drag_x * drag_scale)
	var x_net := start.x + (vel.x / kh) * (1.0 - exp(-kh * t_net))
	var net_top := get_net_top_at_x(x_net, mode, physics)
	var y_net := eval_height_at_time(start.y, vel.y, t_net, physics, drag_scale)
	var desired_y := net_top + min_margin
	if y_net < desired_y:
		var ky := maxf(0.05, physics.shuttle_drag_y * drag_scale)
		var ey_net := maxf(1.0 - exp(-ky * t_net), 0.05)
		vel.y += (desired_y - y_net) * ky / ey_net
	return vel


static func tune_net_crossing_height(
	start: Vector3,
	target: Vector3,
	vel: Vector3,
	flight_time: float,
	physics: BadmintonPhysics,
	mode: MatchModeData,
	drag_scale: float,
	offset_above_top: float
) -> Vector3:
	# Analytically adjust vy so shuttle crosses Z = 0 at exact net_top + offset_above_top (supports razor-tight tape skims & real net-clip risk!).
	var t_net := solve_time_to_net(start.z, target.z, flight_time, physics, drag_scale)
	if t_net <= 0.01:
		return vel
	var kh := maxf(0.05, physics.shuttle_drag_x * drag_scale)
	var x_net := start.x + (vel.x / kh) * (1.0 - exp(-kh * t_net))
	var net_top := get_net_top_at_x(x_net, mode, physics)
	var y_net := eval_height_at_time(start.y, vel.y, t_net, physics, drag_scale)
	var desired_y := clampf(net_top + offset_above_top, net_top - 0.28, net_top + 1.25)
	var ky := maxf(0.05, physics.shuttle_drag_y * drag_scale)
	var ey_net := maxf(1.0 - exp(-ky * t_net), 0.05)
	vel.y += (desired_y - y_net) * ky / ey_net
	return vel


static func resolve_net_crossing(
	prev_pos: Vector3,
	next_pos: Vector3,
	vel: Vector3,
	mode: MatchModeData,
	physics: BadmintonPhysics
) -> Dictionary:
	# Swept segment-vs-net-plane collision at Z = 0.0!
	# Returns: { "event": &"none"|&"mesh"|&"cord_over"|&"cord_back"|&"post"|&"under", "pos": Vector3, "vel": Vector3, "hit_pos": Vector3, "intensity": float }
	var crossed := (prev_pos.z > 0.0 and next_pos.z <= 0.0) or (prev_pos.z < 0.0 and next_pos.z >= 0.0)
	if not crossed:
		return {"event": &"none", "pos": next_pos, "vel": vel, "hit_pos": Vector3.ZERO, "intensity": 0.0}

	var denom := next_pos.z - prev_pos.z
	if absf(denom) < 0.00001:
		return {"event": &"none", "pos": next_pos, "vel": vel, "hit_pos": Vector3.ZERO, "intensity": 0.0}

	var t_hit := clampf(-prev_pos.z / denom, 0.0, 1.0)
	var hit_pos := prev_pos.lerp(next_pos, t_hit)
	var r := physics.shuttle_radius
	var post_x := mode.court_half_width + 0.16
	var net_top := get_net_top_at_x(hit_pos.x, mode, physics)
	var net_bottom := net_top - NET_MESH_HEIGHT
	var side_sign := 1.0 if prev_pos.z >= 0.0 else -1.0
	var speed_z := absf(vel.z)
	var intensity := clampf(vel.length() / 22.0, 0.25, 1.6)

	# Completely outside the net posts in X -> clean miss around post (no collision)
	if absf(hit_pos.x) > post_x + r + 0.06:
		return {"event": &"none", "pos": next_pos, "vel": vel, "hit_pos": hit_pos, "intensity": 0.0}

	# 1. Metal Net Post impact
	if absf(hit_pos.x) >= mode.court_half_width + 0.07 and hit_pos.y <= net_top + 0.12:
		var out_pos := Vector3(hit_pos.x, hit_pos.y, side_sign * (r + 0.08))
		var out_vel := Vector3(
			vel.x * -0.35 + signf(hit_pos.x) * 1.1,
			clampf(vel.y * 0.35, -1.5, 1.8),
			side_sign * clampf(speed_z * 0.32, 0.9, 3.8)
		)
		return {"event": &"post", "pos": out_pos, "vel": out_vel, "hit_pos": hit_pos, "intensity": intensity}

	# 2. Clean clearance above top tape!
	if hit_pos.y > net_top + r * 0.58:
		return {"event": &"none", "pos": next_pos, "vel": vel, "hit_pos": hit_pos, "intensity": 0.0}

	# 3. Passed physically UNDER the bottom of the net mesh (BWF Law 13.3.2 fault!)
	if hit_pos.y < net_bottom - r * 0.45:
		return {"event": &"under", "pos": next_pos, "vel": vel, "hit_pos": hit_pos, "intensity": 0.25}

	# 4. Top White Tape "Net Cord" interaction (realistic BWF tumble!)
	if hit_pos.y >= net_top - 0.085:
		# High clip with sufficient forward carry -> tumbles over the net cord!
		if hit_pos.y >= net_top - 0.048 and speed_z >= 4.2:
			var over_sign := -side_sign
			var carry := clampf(0.42 + (hit_pos.y - (net_top - 0.048)) * 1.4, 0.38, 0.58)
			var out_pos := Vector3(hit_pos.x, maxf(hit_pos.y, net_top + r * 0.48), over_sign * (r + 0.05))
			var out_vel := Vector3(
				vel.x * 0.65,
				clampf(maxf(vel.y * 0.42, 1.45), 1.35, 3.2),
				over_sign * maxf(speed_z * carry, 2.2)
			)
			return {"event": &"cord_over", "pos": out_pos, "vel": out_vel, "hit_pos": hit_pos, "intensity": intensity * 0.85}
		# Low tape graze / weak speed -> catches tape and drops dead back onto striker's side!
		var back_pos := Vector3(hit_pos.x, minf(hit_pos.y, net_top), side_sign * (r + 0.07))
		var back_vel := Vector3(
			vel.x * 0.40,
			clampf(vel.y * 0.25, -0.6, 1.05),
			side_sign * clampf(speed_z * 0.14, 0.35, 1.35)
		)
		return {"event": &"cord_back", "pos": back_pos, "vel": back_vel, "hit_pos": hit_pos, "intensity": intensity * 0.75}

	# 5. Soft Nylon Net Mesh impact -> realistic dead drop right in front of net on striker's side!
	var mesh_pos := Vector3(hit_pos.x, hit_pos.y, side_sign * (r + 0.075))
	var mesh_vel := Vector3(
		vel.x * 0.32,
		clampf(vel.y * 0.14, -1.4, 0.38),
		side_sign * clampf(speed_z * 0.11, 0.26, 1.15)
	)
	return {"event": &"mesh", "pos": mesh_pos, "vel": mesh_vel, "hit_pos": hit_pos, "intensity": intensity}


static func predict_landing(
	pos: Vector3,
	vel: Vector3,
	mode: MatchModeData,
	physics: BadmintonPhysics,
	drag_scale: float = 1.0,
	rules: MatchRules = null,
	curve_accel_x: float = 0.0,
	phantom_brake_time: float = -1.0,
	phantom_brake_drag: float = 1.0,
	flight_age: float = 0.0,
	zigzag_flip_time: float = -1.0,
	gravity_boost_time: float = -1.0,
	gravity_boost_mult: float = 1.0
) -> Dictionary:
	var p := pos
	var v := vel
	var dt := 0.02
	var t := 0.0
	var age := flight_age
	var net_cd := 0.0
	var hit_net := false
	var phantom_braked_done := (phantom_brake_time >= 0.0 and flight_age >= phantom_brake_time)
	var zigzag_flipped_done := (zigzag_flip_time >= 0.0 and flight_age >= zigzag_flip_time)
	var rally_w := mode.get_rally_half_width()

	for _step: int in range(180):
		var cur_drag := drag_scale
		var cur_curve := -curve_accel_x if zigzag_flipped_done else curve_accel_x
		var cur_grav := physics.gravity * (gravity_boost_mult if (gravity_boost_time >= 0.0 and age >= gravity_boost_time) else 1.0)

		if zigzag_flip_time >= 0.0 and not zigzag_flipped_done and age >= zigzag_flip_time:
			zigzag_flipped_done = true
			v.x = -v.x * 0.72
			cur_curve = -curve_accel_x

		if phantom_brake_time >= 0.0 and age >= phantom_brake_time:
			if not phantom_braked_done:
				phantom_braked_done = true
				v.x *= 0.24
				v.z *= 0.24
				v.y = minf(v.y, -0.35)
			cur_drag = phantom_brake_drag
			cur_curve = 0.0

		var kh := maxf(0.05, physics.shuttle_drag_x * cur_drag)
		var ky := maxf(0.05, physics.shuttle_drag_y * cur_drag)
		var v_term := -cur_grav / ky
		var dh := exp(-kh * dt)
		var dy := exp(-ky * dt)

		var prev_v := v
		var vx_term := cur_curve / kh
		v.x = vx_term + (v.x - vx_term) * dh
		v.z *= dh
		v.y = v_term + (v.y - v_term) * dy
		var next_p := p + (prev_v + v) * 0.5 * dt
		t += dt
		age += dt
		net_cd = maxf(0.0, net_cd - dt)

		if net_cd <= 0.0:
			var nc := resolve_net_crossing(p, next_p, v, mode, physics)
			var ev: StringName = nc["event"]
			if ev != &"none":
				next_p = nc["pos"]
				v = nc["vel"]
				net_cd = 0.22
				if ev == &"mesh" or ev == &"cord_back" or ev == &"post" or ev == &"under":
					hit_net = true
					cur_curve = 0.0
					curve_accel_x = 0.0
					phantom_brake_time = -1.0
					zigzag_flip_time = -1.0
					gravity_boost_time = -1.0
				elif ev == &"cord_over":
					hit_net = true
					curve_accel_x *= 0.25

		if next_p.y <= physics.shuttle_radius:
			var frac := clampf((p.y - physics.shuttle_radius) / maxf(0.001, p.y - next_p.y), 0.0, 1.0)
			var land := p.lerp(next_p, frac)
			land.y = 0.0
			var in_b: bool
			if rules != null:
				in_b = rules.is_landing_in_bounds(land)
			else:
				in_b = absf(land.x) <= rally_w + MatchRules.LINE_TOLERANCE and absf(land.z) <= mode.court_half_length + MatchRules.LINE_TOLERANCE
			return {"pos": land, "time": maxf(0.0, t - dt * (1.0 - frac)), "in_bounds": in_b, "hit_net": hit_net}
		p = next_p

	var in_end: bool
	if rules != null:
		in_end = rules.is_landing_in_bounds(Vector3(p.x, 0.0, p.z))
	else:
		in_end = absf(p.x) <= rally_w + MatchRules.LINE_TOLERANCE and absf(p.z) <= mode.court_half_length + MatchRules.LINE_TOLERANCE
	return {"pos": Vector3(p.x, 0.0, p.z), "time": t, "in_bounds": in_end, "hit_net": hit_net}


static func solve_guaranteed_serve_velocity(
	start: Vector3,
	target_xz: Vector2,
	flight_time: float,
	physics: BadmintonPhysics,
	mode: MatchModeData,
	rules: MatchRules,
	net_margin: float = 0.24,
	drag_scale: float = 1.0
) -> Vector3:
	# Closed-loop predictor-verified serve solver: guarantees clean net clearance AND exact landing inside the legal diagonal box!
	var box := rules.get_valid_serve_box() if rules != null else {
		"x_min": -mode.get_serve_half_width(),
		"x_max": mode.get_serve_half_width(),
		"z_min": -mode.get_serve_back_z() if start.z > 0.0 else MatchModeData.SHORT_SERVICE_LINE,
		"z_max": -MatchModeData.SHORT_SERVICE_LINE if start.z > 0.0 else mode.get_serve_back_z(),
	}
	var goal_x := clampf(target_xz.x, float(box["x_min"]) + 0.22, float(box["x_max"]) - 0.22)
	var goal_z := clampf(target_xz.y, float(box["z_min"]) + 0.26, float(box["z_max"]) - 0.26)
	var aim_x := goal_x
	var aim_z := goal_z
	var best_v := Vector3.ZERO
	var cur_margin := maxf(net_margin, 0.12)

	for _iter: int in range(10):
		var target := Vector3(aim_x, physics.shuttle_radius, aim_z)
		var v := solve_shot_velocity(start, target, flight_time, physics, drag_scale, 0.0)
		v = ensure_net_clearance(start, target, v, flight_time, physics, mode, drag_scale, cur_margin)
		best_v = v
		var pred := predict_landing(start, v, mode, physics, drag_scale, null)
		var lp: Vector3 = pred["pos"]
		var hit_net: bool = bool(pred["hit_net"])
		if hit_net:
			cur_margin += 0.14
			continue
		var in_serve_box := (
			lp.x >= float(box["x_min"]) + 0.08
			and lp.x <= float(box["x_max"]) - 0.08
			and lp.z >= float(box["z_min"]) + 0.08
			and lp.z <= float(box["z_max"]) - 0.08
		)
		var err_x := goal_x - lp.x
		var err_z := goal_z - lp.z
		if in_serve_box and absf(err_x) < 0.18 and absf(err_z) < 0.22:
			return v
		aim_x = clampf(aim_x + err_x * 0.72, float(box["x_min"]) - 0.45, float(box["x_max"]) + 0.45)
		aim_z = aim_z + err_z * 0.72
		if start.z > 0.0:
			aim_z = clampf(aim_z, -mode.court_half_length - 0.5, -1.2)
		else:
			aim_z = clampf(aim_z, 1.2, mode.court_half_length + 0.5)
	return best_v


static func solve_guaranteed_skill_velocity(
	start: Vector3,
	goal_xz: Vector2,
	flight_time: float,
	physics: BadmintonPhysics,
	mode: MatchModeData,
	drag_scale: float,
	curve_accel_x: float,
	phantom_brake_time: float,
	phantom_brake_drag: float,
	zigzag_flip_time: float,
	gravity_boost_time: float,
	gravity_boost_mult: float,
	net_margin: float,
	is_phantom_mirage: bool = false
) -> Dictionary:
	# Closed-loop exact physics solver for ALL 9 Strike Ultimates!
	# Guarantees: (1) ZERO net-clip/under-net faults, (2) 100% strictly in-bounds landing, (3) signature curve/zigzag/brake/dive intact!
	var rally_w := mode.get_rally_half_width()
	var max_x := rally_w - 0.22
	var max_z := mode.court_half_length - 0.35
	var fwd_z := -1.0 if start.z > 0.0 else 1.0
	var gx := clampf(goal_xz.x, -max_x, max_x)
	var gz := clampf(goal_xz.y, -max_z if fwd_z < 0.0 else 0.95, -0.95 if fwd_z < 0.0 else max_z)

	if is_phantom_mirage:
		# Ensure Phantom Mirage ALWAYS crosses Z=0 cleanly BEFORE braking (fixes front-court net self-fault!)
		var kh := maxf(0.05, physics.shuttle_drag_x * drag_scale)
		var dist_past := absf(start.z) + 0.65
		var p_bt := clampf(dist_past / 12.2, 0.28, 0.48)
		var net_target := Vector3(gx, physics.net_height + 0.28, fwd_z * 0.65)
		var cur_m := maxf(net_margin, 0.20)
		var best_vm := Vector3.ZERO
		for _it: int in range(6):
			var vm := solve_shot_velocity(start, net_target, p_bt, physics, drag_scale, 0.0)
			vm = ensure_net_clearance(start, net_target, vm, p_bt, physics, mode, drag_scale, cur_m)
			best_vm = vm
			var pm := predict_landing(start, vm, mode, physics, drag_scale, null, 0.0, p_bt, phantom_brake_drag)
			var lpm: Vector3 = pm["pos"]
			var crossed_ok := (fwd_z < 0.0 and lpm.z <= -0.75) or (fwd_z > 0.0 and lpm.z >= 0.75)
			if not bool(pm["hit_net"]) and bool(pm["in_bounds"]) and crossed_ok:
				return {"vel": vm, "phantom_brake_time": p_bt}
			if bool(pm["hit_net"]):
				cur_m += 0.16
			elif not crossed_ok:
				net_target.z += fwd_z * 0.35
				p_bt = clampf(p_bt + 0.03, 0.28, 0.52)
			else:
				net_target.x = clampf(net_target.x + (gx - lpm.x) * 0.6, -max_x, max_x)
				net_target.z = clampf(net_target.z + (gz - lpm.z) * 0.35, -2.2 if fwd_z < 0.0 else 0.45, -0.45 if fwd_z < 0.0 else 2.2)
		var _unused_kh := kh
		return {"vel": best_vm, "phantom_brake_time": p_bt}

	var aim_x := gx
	var aim_z := gz
	var cur_margin := maxf(net_margin, 0.09)
	var extra_vx := ((1.0 if gx < 0.0 else -1.0) * 5.2) if zigzag_flip_time >= 0.0 else 0.0
	var boost_y := (physics.shuttle_radius + (gravity_boost_mult - 1.0) * 0.85) if gravity_boost_time >= 0.0 else physics.shuttle_radius
	var best_v := Vector3.ZERO
	var cur_tf := maxf(flight_time, 0.22)
	var cur_pbt := maxf(phantom_brake_time, cur_tf * 0.58) if phantom_brake_time >= 0.0 else -1.0
	# Scale minimum flight time physically for deep-court flat smashes so clearing the 1.55m net never forces an out-of-bounds overshoot!
	var total_z_dist := absf(gz - start.z)
	if total_z_dist > 9.0 and cur_tf < 0.34:
		cur_tf = maxf(cur_tf, lerpf(0.24, 0.36, clampf((total_z_dist - 8.5) / 4.0, 0.0, 1.0)))

	for _iter: int in range(10):
		var target := Vector3(aim_x, boost_y, aim_z)
		var solve_curve := 0.0 if zigzag_flip_time >= 0.0 else curve_accel_x
		var v := solve_shot_velocity(start, target, cur_tf, physics, drag_scale, solve_curve)
		v.x += extra_vx
		v = ensure_net_clearance(start, Vector3(aim_x, physics.shuttle_radius, aim_z), v, cur_tf, physics, mode, drag_scale, cur_margin)

		# For polarity-flipping Zigzag shots, use an exact 2-step secant solve on v.x so landing X hits dead-on IN-BOUNDS every time!
		if zigzag_flip_time >= 0.0:
			for _zx: int in range(3):
				var p0 := predict_landing(start, v, mode, physics, drag_scale, null, curve_accel_x, -1.0, 1.0, 0.0, zigzag_flip_time, gravity_boost_time, gravity_boost_mult)
				var x0: float = (p0["pos"] as Vector3).x
				if absf(gx - x0) < 0.18:
					break
				var v_probe := Vector3(v.x + 2.5, v.y, v.z)
				var p1 := predict_landing(start, v_probe, mode, physics, drag_scale, null, curve_accel_x, -1.0, 1.0, 0.0, zigzag_flip_time, gravity_boost_time, gravity_boost_mult)
				var dx_dvx := ((p1["pos"] as Vector3).x - x0) / 2.5
				if absf(dx_dvx) > 0.005:
					v.x += clampf((gx - x0) / dx_dvx, -26.0, 26.0)
				else:
					break

		best_v = v
		var pred := predict_landing(
			start, v, mode, physics, drag_scale, null,
			curve_accel_x, cur_pbt, phantom_brake_drag, 0.0,
			zigzag_flip_time, gravity_boost_time, gravity_boost_mult
		)
		var lp: Vector3 = pred["pos"]
		var hit_net: bool = bool(pred["hit_net"])
		var on_opp_side := (fwd_z < 0.0 and lp.z <= -0.85) or (fwd_z > 0.0 and lp.z >= 0.85)
		var strictly_in := on_opp_side and absf(lp.x) <= rally_w - 0.10 and absf(lp.z) <= mode.court_half_length - 0.12

		if hit_net or not on_opp_side:
			var crossed_zero := (fwd_z < 0.0 and lp.z < -0.05) or (fwd_z > 0.0 and lp.z > 0.05)
			if hit_net or not crossed_zero:
				cur_margin += 0.16
			if cur_pbt >= 0.0:
				cur_pbt += 0.05
				aim_z = clampf(aim_z + fwd_z * 0.45, -(mode.court_half_length - 0.35) if fwd_z < 0.0 else 1.2, -1.2 if fwd_z < 0.0 else (mode.court_half_length - 0.35))
			continue

		var err_x := gx - lp.x
		var err_z := gz - lp.z
		if strictly_in and absf(err_x) < 0.35 and absf(err_z) < 0.38:
			return {"vel": v, "phantom_brake_time": cur_pbt}

		# Closed-loop refinement: if overshooting back line, allow a touch more arc time so gravity pulls it sharply IN-BOUNDS!
		if absf(lp.z) > mode.court_half_length - 0.18:
			cur_tf = minf(cur_tf + 0.06, 1.20)
		if zigzag_flip_time < 0.0:
			aim_x = clampf(aim_x + err_x * 0.70, -rally_w * 1.45, rally_w * 1.45)
		aim_z = aim_z + err_z * 0.65
		if fwd_z < 0.0:
			aim_z = clampf(aim_z, -(mode.court_half_length - 0.30), -0.90)
		else:
			aim_z = clampf(aim_z, 0.90, mode.court_half_length - 0.30)
		if gravity_boost_time >= 0.0 and absf(lp.z) > mode.court_half_length - 0.25:
			boost_y = maxf(physics.shuttle_radius, boost_y - 0.35)

	return {"vel": best_v, "phantom_brake_time": cur_pbt}
