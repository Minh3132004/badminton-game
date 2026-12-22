class_name BotInputProvider
extends InputProvider

# Smart 3-Tier Badminton AI (easy / normal / pro) with human-like reaction time & tactical placement!
var difficulty: String = "normal"
var _serve_delay: float = 0.0
var _react_timer: float = 0.0
var _last_seen_hitter: int = -1
var _rng := RandomNumberGenerator.new()


func _init(p_difficulty: String = "normal") -> void:
	difficulty = p_difficulty
	_rng.randomize()


func _speed_cap() -> float:
	match difficulty:
		"easy":
			return 0.74
		"pro":
			return 0.96
		_:
			return 0.86


func _react_delay_for(shuttle: Shuttlecock) -> float:
	var base := 0.30 if difficulty == "easy" else (0.09 if difficulty == "pro" else 0.18)
	if shuttle != null:
		# Realistic human-like reaction delay against Hero Ultimate Skills so well-aimed Ultimates feel rewarding!
		if shuttle.active_skill_id != &"":
			base += 0.28 if difficulty == "easy" else (0.12 if difficulty == "pro" else 0.20)
		elif shuttle.phantom_brake_time >= 0.0 and shuttle.last_shot_kind == &"drop":
			# Deceptive Air Feint / Spin Drop / Smash Block fools AI momentum!
			var feint_extra := 0.20 if difficulty == "easy" else (0.08 if difficulty == "pro" else 0.14)
			if absf(shuttle.curve_accel_x) >= 11.0 or shuttle.phantom_brake_drag >= 2.5:
				feint_extra += 0.06 if difficulty == "easy" else (0.03 if difficulty == "pro" else 0.05)
			base += feint_extra
		elif shuttle.last_shot_kind == &"drive" and shuttle.drag_scale <= 0.88:
			# Crisp Flick Serve / Counter-Drive / Flat Push catches AI briefly flat-footed!
			base += 0.16 if difficulty == "easy" else (0.05 if difficulty == "pro" else 0.10)
		elif absf(shuttle.curve_accel_x) >= 7.0:
			# Sharp curving Backhand Whip Slice / Attacking Flick Lob adds brief curve-read delay
			base += 0.14 if difficulty == "easy" else (0.05 if difficulty == "pro" else 0.10)
	return base


func _get_doubles_partner(me: PlayerUnit, teammates: Array[PlayerUnit]) -> PlayerUnit:
	for p: PlayerUnit in teammates:
		if p != me:
			return p
	return null


func _get_defend_stance(me: PlayerUnit, teammates: Array[PlayerUnit], home_pos: Vector3, opponents: Array, mode: MatchModeData, rules: MatchRules) -> Vector3:
	var opp_jumping := false
	for opp_v in opponents:
		var opp := opp_v as PlayerUnit
		if opp != null and (not opp.is_grounded) and opp.global_position.y >= 0.28:
			opp_jumping = true
			break

	var z_sign := 1.0 if me.team == 0 else -1.0
	if mode != null and mode.is_doubles():
		var partner := _get_doubles_partner(me, teammates)
		if partner != null:
			var rally_w := mode.get_rally_half_width()
			var p_depth := absf(partner.global_position.z)
			var p_x := partner.global_position.x
			var target_x: float
			var target_z_mag: float

			if opp_jumping:
				# Enemy preparing Jump Smash -> crisp Side-by-Side rear defense opposite partner's lane!
				var side_sign := -signf(p_x) if absf(p_x) >= 0.35 else (1.0 if home_pos.x >= 0.0 else -1.0)
				target_x = side_sign * (rally_w * 0.48)
				target_z_mag = 4.85
			elif p_depth < 2.85:
				# Partner pushed up to cover net -> AI drops back to anchor rear court!
				target_x = clampf(-p_x * 0.48, -rally_w * 0.54, rally_w * 0.54)
				target_z_mag = 5.10
			elif p_depth > 4.55 and rules != null and rules.last_hitter_team == me.team:
				# Partner attacking deep -> AI steps forward to front-mid net cover (Front-Back offense!)
				target_x = clampf(-p_x * 0.42, -rally_w * 0.46, rally_w * 0.46)
				target_z_mag = 2.35
			else:
				# Balanced mid-court Side-by-Side formation mirroring partner cleanly across the court!
				var side_sign := -signf(p_x) if absf(p_x) >= 0.35 else (1.0 if home_pos.x >= 0.0 else -1.0)
				target_x = side_sign * (rally_w * 0.48)
				target_z_mag = 3.95

			var cover := Vector3(
				clampf(target_x, -(rally_w - 0.55), rally_w - 0.55),
				0.0,
				clampf(z_sign * target_z_mag, -(mode.court_half_length - 0.65), mode.court_half_length - 0.65)
			)
			# Guarantee comfortable spacing (>= 1.60m) from partner so AI never crowds the human player!
			var to_c := Vector2(cover.x - partner.global_position.x, cover.z - partner.global_position.z)
			if to_c.length() < 1.60:
				var away := to_c.normalized() if to_c.length() > 0.05 else Vector2(1.0 if home_pos.x >= 0.0 else -1.0, 0.0)
				cover.x = clampf(partner.global_position.x + away.x * 1.65, -(rally_w - 0.55), rally_w - 0.55)
			return cover

	# Singles authentic badminton defense: when opponent jumps high for Jump Smash, brace slightly deeper!
	if opp_jumping:
		var back_z := clampf(home_pos.z + z_sign * 1.20, -(mode.court_half_length - 0.55), mode.court_half_length - 0.55)
		return Vector3(home_pos.x, 0.0, back_z)
	return home_pos


func sample(dt: float, ctx: Dictionary) -> InputFrame:
	var me: PlayerUnit = ctx["player"]
	var teammates: Array[PlayerUnit] = ctx["teammates"]
	var opponents: Array = ctx.get("opponents", [])
	var shuttle: Shuttlecock = ctx["shuttle"]
	var mode: MatchModeData = ctx["mode"]
	var rules: MatchRules = ctx["rules"]
	var home_pos: Vector3 = ctx["home_pos"]
	var is_server: bool = ctx["is_server"]

	var frame := InputFrame.new()
	frame.tick = int(ctx["tick"])

	if rules.phase == MatchRules.Phase.SERVE:
		_react_timer = 0.0
		_last_seen_hitter = -1
		if is_server:
			_serve_delay += dt
			var wait_s := 1.05 if difficulty == "easy" else (0.75 if difficulty == "pro" else 0.90)
			if _serve_delay >= wait_s:
				_serve_delay = 0.0
				var srv_roll := _rng.randf()
				var flick_p := 0.10 if difficulty == "easy" else (0.30 if difficulty == "pro" else 0.20)
				if srv_roll < flick_p:
					frame.action_bits |= InputFrame.ACTION_SMASH # Flick Serve!
				elif srv_roll < flick_p + 0.42:
					frame.action_bits |= InputFrame.ACTION_DROP  # Short Tight Serve!
				else:
					frame.action_bits |= InputFrame.ACTION_CLEAR # High Deep Serve!
		else:
			_move_to(frame, me.global_position, rules.get_player_serve_position(me.team, me.role_index), 0.24, 0.85)
		return frame

	_serve_delay = 0.0
	if rules.phase != MatchRules.Phase.RALLY or not shuttle.active_in_flight:
		_move_to(frame, me.global_position, home_pos, 0.28, _speed_cap())
		return frame

	var defend_pos := _get_defend_stance(me, teammates, home_pos, opponents, mode, rules)
	# Trigger brief human-like reaction window whenever the opposing team strikes!
	if rules.last_hitter_team != _last_seen_hitter:
		_last_seen_hitter = rules.last_hitter_team
		if rules.last_hitter_team != me.team:
			_react_timer = _react_delay_for(shuttle)
	if _react_timer > 0.0:
		_react_timer = maxf(0.0, _react_timer - dt)
		_move_to(frame, me.global_position, defend_pos, 0.35, 0.48)
		return frame

	# Hold athletic defense stance while incoming shuttle hasn't crossed the net yet (no psychic pre-net sprinting!)
	if rules.last_hitter_team != me.team and not shuttle.has_crossed_net() and shuttle.time_to_land > 0.34:
		_move_to(frame, me.global_position, defend_pos, 0.30, 0.56)
		return frame

	var land := shuttle.get_perceived_landing()
	var coming_to_me := (me.team == 0 and land.z > -0.1) or (me.team == 1 and land.z < 0.1)
	var out_read_clarity := 0.90 if difficulty == "easy" else (0.64 if difficulty == "pro" else 0.78)
	if coming_to_me and not shuttle.predicted_in_bounds and not shuttle.is_serve_toss and shuttle.landing_clarity >= out_read_clarity:
		if rules.is_serve_flight:
			_move_to(frame, me.global_position, home_pos, 0.30, _speed_cap())
			return frame
		var rw := mode.get_rally_half_width()
		var leave_margin := 0.55 if difficulty == "easy" else (0.24 if difficulty == "pro" else 0.35)
		if absf(land.x) > rw + leave_margin or absf(land.z) > mode.court_half_length + leave_margin:
			_move_to(frame, me.global_position, home_pos, 0.30, _speed_cap())
			return frame

	if mode.is_doubles() and rules.is_serve_flight and me.team != rules.serving_team:
		if me.role_index != rules.receiving_role:
			_move_to(frame, me.global_position, home_pos, 0.32, _speed_cap())
			return frame
	elif not coming_to_me or not _is_best_chaser(me, teammates, land, mode):
		_move_to(frame, me.global_position, defend_pos, 0.34, _speed_cap())
		return frame

	var rally_w := mode.get_rally_half_width()
	var target := Vector3(
		clampf(land.x, -rally_w - 0.35, rally_w + 0.35),
		0.0,
		clampf(land.z, -mode.court_half_length - 0.35, mode.court_half_length + 0.35)
	)
	_move_to(frame, me.global_position, target, 0.20, _speed_cap())

	# Pro AI can quick-dash to rescue sharp wide drops (respecting stamina!)
	var dist_to_land := Vector2(target.x - me.global_position.x, target.z - me.global_position.z).length()
	if difficulty == "pro" and dist_to_land > 3.1 and shuttle.time_to_land < 0.48 and shuttle.time_to_land > 0.14 and me.dash_cooldown <= 0.0 and not me.stamina_exhausted and me.stamina >= 26.0:
		frame.action_bits |= InputFrame.ACTION_DASH

	# Aim away from primary opponent on normal/pro for fun tactical rallies!
	var opp_x := 0.0
	if not opponents.is_empty():
		opp_x = (opponents[0] as PlayerUnit).global_position.x
	var open_side := -1.0 if opp_x >= 0.0 else 1.0
	if difficulty == "easy" and _rng.randf() < 0.60:
		open_side = _rng.randf_range(-0.65, 0.65)
	var fwd_z := -1.0 if me.team == 0 else 1.0
	frame.aim_world = Vector2(
		clampf(open_side * _rng.randf_range(0.8, rally_w * 0.85), -rally_w * 0.88, rally_w * 0.88),
		fwd_z * _rng.randf_range(3.2, 5.8)
	)
	frame.has_aim = true

	var d_flat := Vector2(shuttle.global_position.x - me.global_position.x, shuttle.global_position.z - me.global_position.z).length()
	var along_fwd := (shuttle.global_position.z - me.global_position.z) * fwd_z
	var dy := absf(shuttle.global_position.y - (me.global_position.y + 1.1))

	var skill_chance := 0.10 if difficulty == "easy" else (0.55 if difficulty == "pro" else 0.28)
	if me.skill_ready and me.hit_cooldown <= 0.0:
		var sid: StringName = me.get_hero_skill_cfg().get("skill_id", &"")
		var can_bot_cast := false
		if sid == &"dragon_thunder":
			can_bot_cast = (not me.is_overdrive_active()) and _rng.randf() < (skill_chance * 0.08)
		elif sid == &"plasma_zigzag":
			can_bot_cast = d_flat >= 2.6 and d_flat <= 8.5 and shuttle.global_position.y >= 0.35 and shuttle.global_position.y <= 1.8 and _rng.randf() < skill_chance
		elif sid == &"imperial_phoenix":
			can_bot_cast = d_flat <= 4.2 and shuttle.global_position.y >= 0.16 and shuttle.global_position.y <= 1.15 and _rng.randf() < skill_chance
		else:
			can_bot_cast = d_flat <= 2.55 and shuttle.global_position.y >= 1.15 and _rng.randf() < skill_chance
		if can_bot_cast:
			frame.action_bits |= InputFrame.ACTION_SKILL
			return frame

	if d_flat <= 1.48 and along_fwd >= -0.48 and dy <= 1.32 and me.hit_cooldown <= 0.0:
		var roll := _rng.randf()
		var smash_p := 0.14 if difficulty == "easy" else (0.48 if difficulty == "pro" else 0.30)
		var drop_p := 0.26 if difficulty == "easy" else (0.60 if difficulty == "pro" else 0.46)
		var defending_smash := shuttle.last_shot_kind == &"smash" and rules.last_hitter_team != me.team and shuttle.velocity.length() >= 8.5
		if defending_smash and (not me.stamina_exhausted) and difficulty != "easy" and roll < (0.48 if difficulty == "pro" else 0.30):
			# Pro/Normal AI mixes Just-Defend Smash Blocks & Counter-Drives when defending a smash!
			if _rng.randf() < 0.52:
				frame.action_bits |= InputFrame.ACTION_DROP
				frame.aim_world.y = fwd_z * _rng.randf_range(1.05, 1.40)
			else:
				frame.action_bits |= InputFrame.ACTION_CLEAR
				frame.aim_world.y = fwd_z * _rng.randf_range(4.4, 5.7)
		elif shuttle.global_position.y >= 1.68 and shuttle.global_position.y <= 2.95 and (not me.stamina_exhausted) and me.stamina >= 30.0 and roll < smash_p:
			frame.action_bits |= InputFrame.ACTION_SMASH
			frame.aim_world.y = fwd_z * _rng.randf_range(2.8, 5.1)
		elif absf(me.global_position.z) < 3.7 and (not me.stamina_exhausted) and me.stamina >= 35.0 and shuttle.global_position.y >= 0.85 and roll < drop_p:
			frame.action_bits |= InputFrame.ACTION_DROP
			frame.aim_world.y = fwd_z * _rng.randf_range(1.25, 2.25)
		else:
			frame.action_bits |= InputFrame.ACTION_CLEAR
			frame.aim_world.y = fwd_z * _rng.randf_range(5.2, mode.court_half_length - 0.45)

	return frame


func _is_best_chaser(me: PlayerUnit, teammates: Array[PlayerUnit], land: Vector3, mode: MatchModeData) -> bool:
	var d_me := Vector2(me.global_position.x - land.x, me.global_position.z - land.z).length()
	if mode != null and mode.is_doubles():
		for p: PlayerUnit in teammates:
			if p == me:
				continue
			var d_p := Vector2(p.global_position.x - land.x, p.global_position.z - land.z).length()
			# Clear Doubles handoff: give human partner priority on balls in their lane or comfortable reach
			# so AI rotates cleanly into cover formation instead of colliding at mid-court!
			if p.is_human:
				var in_human_lane := (absf(p.global_position.x) >= 0.30 and signf(land.x) == signf(p.global_position.x))
				if d_p <= 2.35 or (d_p <= d_me + 0.85 and (in_human_lane or absf(land.x) <= 1.15)):
					return false
			elif d_p + 0.25 < d_me:
				return false
		return true

	var best: PlayerUnit = null
	var best_d := INF
	for p: PlayerUnit in teammates:
		var d := Vector2(p.global_position.x - land.x, p.global_position.z - land.z).length()
		if p.is_human:
			d *= 0.80
		if d < best_d:
			best_d = d
			best = p
	return best == me


func _move_to(frame: InputFrame, from_p: Vector3, to_p: Vector3, dz: float, spd_mult: float = 1.0) -> void:
	var delta := Vector2(to_p.x - from_p.x, to_p.z - from_p.z)
	if delta.length() > dz:
		frame.move_xz = delta.normalized() * spd_mult
