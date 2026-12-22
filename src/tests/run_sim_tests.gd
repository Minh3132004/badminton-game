extends SceneTree

# Headless verification suite for Badminton PC/Mobile:
# - Assets & Shaders existence
# - Analytical exponential-drag ShuttleSolver + Swept Net Collision (clean, cord_over, mesh, under-net)
# - Official BWF Singles (1v1) & Doubles (2v2) Rules + Server Standing Box + Under-Net Fault
# - Hero Ultimate Skills (Aero Cyclone curve, Phantom Mirage air-brake) & Prediction parity
# - InputFrame binary round-trip (with ACTION_SKILL) & PC/Mobile providers

var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all_tests()
	return false


func _run_all_tests() -> void:
	var physics := load("res://data/tuning/default_physics.tres") as BadmintonPhysics
	_assert(physics != null, "default_physics.tres loaded")

	for p: String in [
		"res://assets/models/characters/athlete_yuna.glb",
		"res://assets/models/characters/athlete_kai.glb",
		"res://assets/models/characters/athlete_hana.glb",
		"res://assets/models/characters/athlete_ren.glb",
		"res://assets/models/rackets/racket_pro.glb",
		"res://assets/models/shuttle/shuttlecock.glb",
		"res://assets/textures/preview_racket_solar.png",
		"res://assets/textures/court_badminton_green.png",
		"res://assets/audio/sfx/racket_clear.wav",
		"res://assets/audio/sfx/racket_clear_2.wav",
		"res://assets/audio/sfx/racket_drop.wav",
		"res://assets/audio/sfx/racket_smash.wav",
		"res://assets/audio/sfx/racket_jump_smash.wav",
		"res://assets/audio/sfx/skill_charge_surge.wav",
		"res://assets/audio/sfx/skill_impact_meteor.wav",
		"res://assets/audio/sfx/skill_impact_cyclone.wav",
		"res://assets/audio/sfx/skill_impact_mirage.wav",
		"res://assets/audio/sfx/skill_phantom_brake.wav",
		"res://assets/audio/sfx/skill_impact_thunder.wav",
		"res://assets/audio/sfx/skill_impact_glacier.wav",
		"res://assets/audio/sfx/skill_impact_plasma.wav",
		"res://assets/audio/sfx/skill_plasma_flip.wav",
		"res://assets/audio/sfx/skill_impact_sakura.wav",
		"res://assets/audio/sfx/skill_impact_viper.wav",
		"res://assets/audio/sfx/skill_impact_nova.wav",
		"res://assets/audio/sfx/skill_impact_phoenix.wav",
		"res://assets/audio/sfx/emote_pop.wav",
		"res://assets/audio/sfx/online_join.wav",
		"res://assets/audio/sfx/skill_ready_chime.wav",
		"res://assets/textures/preview_racket_glacier.png",
		"res://assets/textures/preview_racket_plasma.png",
		"res://assets/textures/preview_racket_sakura.png",
		"res://assets/textures/preview_racket_phoenix.png",
		"res://assets/textures/court_kyoto_sakura.png",
		"res://assets/textures/court_cyber_dome.png",
		"res://assets/textures/court_christmas_concert.png",
		"res://assets/textures/preview_court_christmas.png",
		"res://assets/materials/mat_court_sakura.tres",
		"res://assets/materials/mat_court_cyber.tres",
		"res://assets/materials/mat_court_christmas.tres",
		"res://assets/audio/sfx/christmas_chime.wav",
		"res://assets/audio/sfx/perfect_hit.wav",
		"res://assets/audio/sfx/jump_whoosh.wav",
		"res://assets/audio/sfx/dash_step.wav",
		"res://assets/audio/sfx/clutch_counter.wav",
		"res://assets/audio/sfx/crowd_ambience.ogg",
		"res://assets/audio/sfx/crowd_cheer_real.ogg",
		"res://assets/audio/sfx/crowd_hurray_real.ogg",
		"res://assets/audio/sfx/crowd_win_real.ogg",
		"res://assets/shaders/chibi_toon.gdshader",
		"res://assets/shaders/crowd_chibi_toon.gdshader",
		"res://assets/shaders/ink_outline.gdshader",
		"res://assets/shaders/vector_trail.gdshader",
		"res://assets/shaders/net_ripple.gdshader",
		"res://assets/shaders/anime_speedlines.gdshader",
		"res://assets/shaders/light_beam.gdshader",
		"res://assets/audio/voices/ump_love_all.ogg",
		"res://assets/audio/voices/ump_service_over.ogg",
		"res://assets/audio/voices/ump_out.ogg",
		"res://assets/audio/voices/ump_fault_net.ogg",
		"res://assets/audio/voices/ump_fault_short.ogg",
		"res://assets/audio/voices/ump_fault_box.ogg",
		"res://assets/audio/voices/ump_fault_under.ogg",
		"res://assets/audio/voices/ump_deuce.ogg",
		"res://assets/audio/voices/ump_set_point.ogg",
		"res://assets/audio/voices/ump_match_point.ogg",
		"res://assets/audio/voices/ump_game_set.ogg",
		"res://assets/audio/voices/ump_game_match.ogg",
		"res://assets/audio/voices/blv_start_1.ogg",
		"res://assets/audio/voices/blv_start_2.ogg",
		"res://assets/audio/voices/blv_start_3.ogg",
		"res://assets/audio/voices/blv_final_1.ogg",
		"res://assets/audio/voices/blv_final_2.ogg",
		"res://assets/audio/voices/blv_ace_1.ogg",
		"res://assets/audio/voices/blv_ace_2.ogg",
		"res://assets/audio/voices/blv_ace_3.ogg",
		"res://assets/audio/voices/blv_smash_1.ogg",
		"res://assets/audio/voices/blv_smash_2.ogg",
		"res://assets/audio/voices/blv_smash_3.ogg",
		"res://assets/audio/voices/blv_smash_4.ogg",
		"res://assets/audio/voices/blv_smash_5.ogg",
		"res://assets/audio/voices/blv_400_1.ogg",
		"res://assets/audio/voices/blv_400_2.ogg",
		"res://assets/audio/voices/blv_400_3.ogg",
		"res://assets/audio/voices/blv_drop_1.ogg",
		"res://assets/audio/voices/blv_drop_2.ogg",
		"res://assets/audio/voices/blv_drop_3.ogg",
		"res://assets/audio/voices/blv_netkill_1.ogg",
		"res://assets/audio/voices/blv_netkill_2.ogg",
		"res://assets/audio/voices/blv_netkill_3.ogg",
		"res://assets/audio/voices/blv_rally_1.ogg",
		"res://assets/audio/voices/blv_rally_2.ogg",
		"res://assets/audio/voices/blv_rally_3.ogg",
		"res://assets/audio/voices/blv_rally_4.ogg",
		"res://assets/audio/voices/blv_cord_1.ogg",
		"res://assets/audio/voices/blv_cord_2.ogg",
		"res://assets/audio/voices/blv_cord_3.ogg",
		"res://assets/audio/voices/blv_out_1.ogg",
		"res://assets/audio/voices/blv_out_2.ogg",
		"res://assets/audio/voices/blv_out_3.ogg",
		"res://assets/audio/voices/blv_miss_1.ogg",
		"res://assets/audio/voices/blv_miss_2.ogg",
		"res://assets/audio/voices/blv_miss_3.ogg",
		"res://assets/audio/voices/blv_sk_pow_1.ogg",
		"res://assets/audio/voices/blv_sk_pow_2.ogg",
		"res://assets/audio/voices/blv_sk_pow_3.ogg",
		"res://assets/audio/voices/blv_sk_od_1.ogg",
		"res://assets/audio/voices/blv_sk_od_2.ogg",
		"res://assets/audio/voices/blv_sk_blink.ogg",
		"res://assets/audio/voices/blv_sk_clone.ogg",
		"res://assets/audio/voices/blv_sk_portal.ogg",
		"res://assets/audio/voices/blv_sk_domain.ogg",
		"res://assets/audio/voices/blv_sk_phoenix.ogg",
		"res://assets/audio/voices/blv_sk_vampire.ogg",
		"res://assets/audio/voices/blv_clash_1.ogg",
		"res://assets/audio/voices/blv_clash_2.ogg",
		"res://assets/audio/voices/blv_clutch_1.ogg",
		"res://assets/audio/voices/blv_clutch_2.ogg",
		"res://assets/audio/voices/blv_clutch_3.ogg",
		"res://assets/audio/voices/blv_deuce_1.ogg",
		"res://assets/audio/voices/blv_deuce_2.ogg",
		"res://assets/audio/voices/blv_setpt_1.ogg",
		"res://assets/audio/voices/blv_setpt_2.ogg",
		"res://assets/audio/voices/blv_matchpt_1.ogg",
		"res://assets/audio/voices/blv_matchpt_2.ogg",
		"res://assets/audio/voices/blv_setwin_1.ogg",
		"res://assets/audio/voices/blv_setwin_2.ogg",
		"res://assets/audio/voices/blv_win_1.ogg",
		"res://assets/audio/voices/blv_win_2.ogg",
		"res://assets/audio/voices/blv_win_3.ogg",
		"res://assets/audio/voices/blv_rep_1.ogg",
		"res://assets/audio/voices/blv_rep_2.ogg",
		"res://assets/audio/voices/blv_rep_3.ogg",
		"res://assets/audio/voices/blv_rep_4.ogg",
	]:
		_assert(ResourceLoader.exists(p), "Asset/Shader exists: %s" % p)

	# 1. 3D Behind-Court ShuttleSolver drag accuracy + analytical net-clearance test
	var singles := MatchModeData.new()
	singles.mode_id = &"1v1"
	singles.players_per_team = 1
	var start := Vector3(-1.2, 1.8, 4.2)
	var target := Vector3(1.8, 0.16, -5.4)
	var v_clear := ShuttleSolver.solve_shot_velocity(start, target, 1.22, physics, 1.0)
	v_clear = ShuttleSolver.ensure_net_clearance(start, target, v_clear, 1.22, physics, singles, 1.0, 0.28)
	var pred := ShuttleSolver.predict_landing(start, v_clear, singles, physics, 1.0)
	var err := Vector2(pred["pos"].x - target.x, pred["pos"].z - target.z).length()
	_assert(err < 0.30 and bool(pred["in_bounds"]) and not bool(pred["hit_net"]), "ShuttleSolver 3D drag accuracy & clean net clearance (err=%.3fm)" % err)

	# 1b. Exact Swept Net-Plane Collision Tests (clean over, net cord tumble over, mesh rebound, under-net fault!)
	var nc_clean := ShuttleSolver.resolve_net_crossing(Vector3(0.0, 2.05, 0.35), Vector3(0.0, 1.85, -0.35), Vector3(0.0, -3.0, -24.0), singles, physics)
	_assert(nc_clean["event"] == &"none", "Fast high smash crossing Z=0 at y=1.95 clears net cleanly without false bounce")

	var net_center_top := ShuttleSolver.get_net_top_at_x(0.0, singles, physics)
	var nc_cord := ShuttleSolver.resolve_net_crossing(Vector3(0.0, net_center_top - 0.01, 0.20), Vector3(0.0, net_center_top - 0.01, -0.20), Vector3(0.0, -0.5, -10.0), singles, physics)
	_assert(nc_cord["event"] == &"cord_over" and (nc_cord["vel"] as Vector3).z < 0.0 and (nc_cord["pos"] as Vector3).z < 0.0, "High fast tape graze triggers realistic cord_over tumble")

	var nc_mesh := ShuttleSolver.resolve_net_crossing(Vector3(0.0, 1.15, 0.25), Vector3(0.0, 1.12, -0.25), Vector3(1.0, -1.0, -18.0), singles, physics)
	_assert(nc_mesh["event"] == &"mesh" and (nc_mesh["pos"] as Vector3).z > 0.0 and (nc_mesh["vel"] as Vector3).z > 0.0 and (nc_mesh["vel"] as Vector3).z < 2.2, "Net mesh impact rebounds softly back onto striker's side")

	var nc_under := ShuttleSolver.resolve_net_crossing(Vector3(0.0, 0.45, 0.25), Vector3(0.0, 0.40, -0.25), Vector3(0.0, -1.0, -12.0), singles, physics)
	_assert(nc_under["event"] == &"under", "Shuttle passing below net bottom (0.45m) detected as under-net fault")

	# 1c. Hero Ultimate Skills: Aero Cyclone curved landing accuracy & Phantom Mirage brake-drop!
	var sk_kai := HeroSkillDB.get_skill_for_outfit("striker_blue")
	var v_curve := ShuttleSolver.solve_shot_velocity(Vector3(0.0, 2.75, 3.6), Vector3(2.4, physics.shuttle_radius, -4.4), 0.44, physics, 0.62, 22.0)
	var pred_curve := ShuttleSolver.predict_landing(Vector3(0.0, 2.75, 3.6), v_curve, singles, physics, 0.62, null, 22.0)
	var err_curve := Vector2(pred_curve["pos"].x - 2.4, pred_curve["pos"].z - (-4.4)).length()
	_assert(sk_kai["skill_id"] == &"aero_cyclone" and not bool(pred_curve["hit_net"]) and err_curve < 0.12, "Aero Cyclone Magnus curve solver & predictor match (err=%.3fm)" % err_curve)

	var p_start := Vector3(0.0, 2.1, 3.8)
	var p_net_tgt := Vector3(-1.1, physics.net_height + 0.24, -0.50)
	var p_bt := clampf((absf(p_start.z) + 0.50) / 19.5, 0.11, 0.28)
	var v_mirage := ShuttleSolver.solve_shot_velocity(p_start, p_net_tgt, p_bt, physics, 0.65, 0.0)
	v_mirage = ShuttleSolver.ensure_net_clearance(p_start, p_net_tgt, v_mirage, p_bt, physics, singles, 0.65, 0.16)
	var pred_mirage := ShuttleSolver.predict_landing(p_start, v_mirage, singles, physics, 0.65, null, 0.0, p_bt, 4.8)
	_assert((pred_mirage["pos"] as Vector3).z < -0.45 and (pred_mirage["pos"] as Vector3).z > -2.8, "Phantom Mirage clears net and drops sharply right behind net (z=%.2f)" % (pred_mirage["pos"] as Vector3).z)

	# 1d. Complete 10-Hero Roster & All 10 Signature Skills Validation!
	_assert(HeroSkillDB.HERO_ORDER.size() == 10, "Roster has exactly 10 playable Heroes")
	for oid: String in HeroSkillDB.HERO_ORDER:
		var sk := HeroSkillDB.get_skill_for_outfit(oid)
		var hk := str(sk.get("hero_key", ""))
		_assert(ResourceLoader.exists(str(sk.get("portrait", ""))), "Hero %s portrait exists" % oid)
		_assert(ResourceLoader.exists("res://assets/textures/face_%s.png" % hk), "Hero %s face texture exists" % oid)
		_assert(ResourceLoader.exists("res://assets/textures/face_%s_action.png" % hk), "Hero %s action face exists" % oid)
		_assert(ResourceLoader.exists("res://assets/textures/jersey_%s.png" % hk), "Hero %s jersey texture exists" % oid)
		_assert(HeroSkillDB.get_skill_by_id(sk["skill_id"] as StringName)["hero_key"] == hk, "Hero %s reverse skill lookup works" % oid)

	# Plasma Zigzag polarity flip physics check
	var v_zig := ShuttleSolver.solve_shot_velocity(Vector3(0.0, 2.35, 3.4), Vector3(1.8, physics.shuttle_radius, -4.2), 0.42, physics, 0.56, 0.0)
	v_zig.x -= 6.0
	var pred_zig := ShuttleSolver.predict_landing(Vector3(0.0, 2.35, 3.4), v_zig, singles, physics, 0.56, null, -20.0, -1.0, 1.0, 0.0, 0.21)
	var pred_no_zig := ShuttleSolver.predict_landing(Vector3(0.0, 2.35, 3.4), v_zig, singles, physics, 0.56, null, -20.0, -1.0, 1.0, 0.0, -1.0)
	_assert(absf((pred_zig["pos"] as Vector3).x - (pred_no_zig["pos"] as Vector3).x) > 1.2, "Volt Raiden Plasma Zigzag dramatically reverses lateral path mid-flight")

	# Gravity Nova high-arc slam boost check
	var v_nova := ShuttleSolver.solve_shot_velocity(Vector3(0.0, 2.5, 3.5), Vector3(-1.2, 2.4, -3.6), 0.50, physics, 0.54, 0.0)
	var pred_nova := ShuttleSolver.predict_landing(Vector3(0.0, 2.5, 3.5), v_nova, singles, physics, 0.54, null, 0.0, -1.0, 1.0, 0.0, -1.0, 0.24, 2.60)
	var pred_flat := ShuttleSolver.predict_landing(Vector3(0.0, 2.5, 3.5), v_nova, singles, physics, 0.54, null, 0.0, -1.0, 1.0, 0.0, -1.0, -1.0, 1.0)
	_assert(float(pred_nova["time"]) < float(pred_flat["time"]) - 0.12, "Nova Sora Gravity Nova slams down sharply faster after apex boost")

	# Mirrored Team 1 Mobile Input test (Online Player 2 perspective)
	var mob_p2 := MobileInputProvider.new()
	mob_p2.set_viewer_team(1)
	mob_p2.trigger_smash(-0.8, true)
	var mob_p2_f := mob_p2.sample(0.016, {"tick": 1, "hud": null, "mode": singles, "viewport": null})
	_assert(mob_p2_f.aim_world.x > 1.5 and mob_p2_f.aim_world.y > 1.5, "Online Team 1 MobileInputProvider mirrors aim into +Z/+X court cleanly")

	# 1e. Live 3D Instantiation Verification: All 10 Heroes (with 3D accessories & textures) + All 5 Arenas!
	var player_scene := load("res://src/gameplay/player/player_unit.tscn") as PackedScene
	var rk_def := {"id": "solar_flame", "frame_color": "#f24a3a", "accent_color": "#ffd638", "trail_color": "#ff7828"}
	for idx: int in range(HeroSkillDB.HERO_ORDER.size()):
		var oid := HeroSkillDB.HERO_ORDER[idx]
		var sk := HeroSkillDB.get_skill_for_outfit(oid)
		var u := player_scene.instantiate() as PlayerUnit
		root.add_child(u)
		u.setup(idx, 0, 0, true, physics, {"id": oid, "model_path": str(sk["model_path"])}, rk_def)
		u.reset_to(Vector3(0.0, 0.0, 3.0))
		u.set_chill_slow(1.5)
		if idx == 0:
			var snap := u.capture_replay_state()
			u.set_point_emote(true)
			u.apply_replay_state(snap, 0.016, null)
			_assert(u._emote_state == 0, "Instant Replay strictly clears celebration emote during playback")
		if oid == "sakura_white":
			u.set_overdrive(8.5)
			_assert(u.is_overdrive_active(), "Iron Ren Dragon Overdrive transformation activates cleanly")
			SkillDomainVFX.attach_overdrive_aura(u, 2.0)
		if oid == "emperor_kuro":
			SkillDomainVFX.attach_phoenix_wings(u, 2.0)
		_assert(u.outfit_id == oid and u.get_hero_skill_cfg()["skill_id"] == sk["skill_id"], "3D Hero instantiated cleanly: %s" % oid)
		u.queue_free()

	# 1e-2. Verify ALL 3D Skill Domain VFX & Black Hole Spatial Warp mechanics instantiate cleanly!
	var vfx_host := Node3D.new()
	root.add_child(vfx_host)
	SkillDomainVFX.spawn_lava_crater(vfx_host, Vector3(0.0, 0.0, -3.5), 0, 1.0)
	SkillDomainVFX.spawn_tornado_vortex(vfx_host, Vector3(0.5, 0.0, -3.5), 0, 1.0)
	SkillDomainVFX.spawn_decoy_shuttle(vfx_host, Vector3(0.0, 2.2, 2.0), Vector3(-2.0, 0.1, -4.5), 0.5)
	SkillDomainVFX.spawn_shadow_clone(vfx_host, Vector3(-1.0, 0.0, 3.0), Color(0.68, 0.24, 1.0), 1.0)
	SkillDomainVFX.spawn_glacier_domain(vfx_host, 1, 0, 1.0)
	SkillDomainVFX.spawn_thunder_blink(vfx_host, Vector3(-2.5, 0.0, 4.0), Vector3(1.5, 0.5, 2.0))
	SkillDomainVFX.spawn_sakura_domain(vfx_host, 1, 0, 1.0)
	SkillDomainVFX.spawn_toxic_pool(vfx_host, Vector3(0.0, 0.0, -4.0), 0, 1.0)
	SkillDomainVFX.spawn_energy_siphon(vfx_host, Vector3(0.0, 0.0, -3.0), Vector3(0.0, 0.0, 3.0))
	SkillDomainVFX.spawn_cosmic_portal(vfx_host, Vector3(0.0, 2.5, 0.0), false, 1.0)
	SkillDomainVFX.spawn_cosmic_portal(vfx_host, Vector3(1.6, 3.4, -3.5), true, 1.0)
	_assert(vfx_host.get_child_count() >= 11, "All 11 bespoke 3D SkillDomainVFX effects instantiated cleanly")
	vfx_host.queue_free()

	# Verify Nova Sora Spatial Warp arming + live physics verification runs inside match_scene!
	var sh_warp := Shuttlecock.new()
	root.add_child(sh_warp)
	sh_warp.configure(physics, rk_def)
	sh_warp.arm_spatial_warp(0.22, Vector3(1.8, 3.4, -3.6))
	_assert(absf(sh_warp._warp_trigger_age - 0.22) < 0.001 and absf(sh_warp._warp_exit_pos.x - 1.8) < 0.01, "Nova Sora Black-Hole Spatial Warp arms entry/exit portal cleanly")
	sh_warp.queue_free()

	var court_node := CourtArena.new()
	root.add_child(court_node)
	for cid_cfg: Dictionary in [
		{"id": "indoor_maple", "floor_material": "res://assets/materials/mat_court_maple.tres", "surround_color": "#1c4976"},
		{"id": "sunset_beach", "floor_material": "res://assets/materials/mat_court_beach.tres", "surround_color": "#d8aa6e"},
		{"id": "tokyo_night", "floor_material": "res://assets/materials/mat_court_neon.tres", "surround_color": "#10162c"},
		{"id": "kyoto_sakura", "floor_material": "res://assets/materials/mat_court_sakura.tres", "surround_color": "#3d223c"},
		{"id": "cyber_dome", "floor_material": "res://assets/materials/mat_court_cyber.tres", "surround_color": "#08142a"},
		{"id": "christmas_concert", "floor_material": "res://assets/materials/mat_court_christmas.tres", "surround_color": "#0b162c"},
	]:
		for vt: int in [0, 1]:
			court_node.rebuild(singles, cid_cfg, physics, vt)
			court_node.update_jumbotron(11, 9, "SET 2 · TEST", "⚡ 442 KM/H!", Color(1.0, 0.84, 0.24))
			court_node.trigger_umpire_signal(&"point", vt, 1.5)
			court_node.step_arena(0.016, Vector3(0.0, 2.0, 0.0), 8)
			# Verify NO solid backdrop wall/jumbotron/torii obstructs camera sightline on EITHER Team 0 (+Z) or Team 1 (-Z)!
			var cam_z := 16.0 if vt == 0 else -16.0
			var blocked := false
			for child: Node in court_node._geometry_root.get_children():
				if child is MeshInstance3D:
					var mi := child as MeshInstance3D
					if mi.mesh == null or mi.mesh.get_aabb().size.length() < 1.0:
						continue
					var p := mi.position
					var same_side := (cam_z > 0.0 and p.z > 9.0) or (cam_z < 0.0 and p.z < -9.0)
					if same_side and absf(p.x) < 4.5 and p.y > 1.2 and p.y < 10.5:
						blocked = true
						printerr("[FAIL] Camera sightline blocked for vt=%d on %s by mesh at %s" % [vt, str(cid_cfg["id"]), str(p)])
			_assert(not blocked and court_node.get_child_count() > 0, "3D Arena vt=%d camera unobstructed & clean: %s" % [vt, str(cid_cfg["id"])])
	court_node.queue_free()

	# 1f. MatchRules Drama State (Deuce, Set Point, Match Point, Sudden Death) & Rank Tiers!
	var rd := MatchRules.new(singles, physics)
	_assert(rd.get_drama_state()["kind"] == &"none", "0-0 has no drama state")
	rd.scores[0] = 20; rd.scores[1] = 20
	_assert(rd.get_drama_state()["kind"] == &"deuce", "20-20 detected as DEUCE")
	rd.scores[0] = 20; rd.scores[1] = 17
	_assert(rd.get_drama_state()["kind"] == &"set_point", "20-17 in Set 1 detected as SET POINT")
	rd.sets[0] = 1
	_assert(rd.get_drama_state()["kind"] == &"match_point", "20-17 when leading 1 set detected as MATCH POINT")
	rd.scores[0] = 29; rd.scores[1] = 29
	_assert(rd.get_drama_state()["kind"] == &"match_point", "29-29 sudden death cap detected as MATCH POINT")

	var ps_script := load("res://src/storage/profile_store.gd")
	_assert(str(ps_script.get_rank_tier(0)["name"]) == "ĐỒNG", "Rank tier 0 = ĐỒNG")
	_assert(str(ps_script.get_rank_tier(1049)["name"]) == "ĐỒNG", "Rank tier 1049 = ĐỒNG")
	_assert(str(ps_script.get_rank_tier(1050)["name"]) == "BẠC", "Rank tier 1050 = BẠC")
	_assert(str(ps_script.get_rank_tier(1250)["name"]) == "VÀNG", "Rank tier 1250 = VÀNG")
	_assert(str(ps_script.get_rank_tier(1450)["name"]) == "BẠCH KIM", "Rank tier 1450 = BẠCH KIM")
	_assert(str(ps_script.get_rank_tier(1650)["name"]) == "KIM CƯƠNG", "Rank tier 1650 = KIM CƯƠNG")
	_assert(str(ps_script.get_rank_tier(1850)["name"]) == "CAO THỦ", "Rank tier 1850 = CAO THỦ")
	_assert(str(ps_script.get_rank_tier(2000)["name"]) == "ĐẠI CAO THỦ", "Rank tier 2000 = ĐẠI CAO THỦ")
	_assert(str(ps_script.get_rank_tier(2299)["name"]) == "ĐẠI CAO THỦ", "Rank tier 2299 = ĐẠI CAO THỦ")
	_assert(str(ps_script.get_rank_tier(2300)["name"]) == "THÁCH ĐẤU", "Rank tier 2300 = THÁCH ĐẤU")

	# 2. Official BWF SINGLES (1v1) Rules Tests + Strict Serve/Receive Box Enforcement
	var r1 := MatchRules.new(singles, physics)
	var sbox := r1.get_server_standing_box()
	_assert(float(sbox["x_min"]) >= MatchRules.SERVE_FOOT_MARGIN and float(sbox["x_max"]) <= MatchModeData.SINGLES_HALF_WIDTH - MatchRules.SERVE_FOOT_MARGIN and float(sbox["z_min"]) >= MatchModeData.SHORT_SERVICE_LINE + MatchRules.SERVE_FOOT_MARGIN and float(sbox["z_max"]) <= MatchModeData.BACK_BOUNDARY_LINE - MatchRules.SERVE_FOOT_MARGIN, "BWF Singles Server box strictly inside right box without touching lines at 0-0")
	var rbox := r1.get_player_serve_box(1, 0)
	_assert(float(rbox["x_max"]) <= -MatchRules.SERVE_FOOT_MARGIN and float(rbox["x_min"]) >= -(MatchModeData.SINGLES_HALF_WIDTH - MatchRules.SERVE_FOOT_MARGIN) and float(rbox["z_max"]) <= -(MatchModeData.SHORT_SERVICE_LINE + MatchRules.SERVE_FOOT_MARGIN), "BWF Singles Diagonal Receiver strictly locked in opposite box during SERVE")

	r1.on_serve_launched(0)
	r1.on_shuttle_grounded(Vector3(-1.2, 0.0, -6.30))
	_assert(r1.scores[0] == 1 and r1.last_point_reason == "ACE +1", "BWF Singles deep diagonal serve (6.30m) is ACE")

	r1.start_serve()
	r1.on_serve_launched(0)
	r1.on_shuttle_grounded(Vector3(-1.2, 0.0, -3.50))
	_assert(r1.scores[1] == 1 and r1.last_point_reason == "SAI Ô GIAO", "BWF Singles wrong diagonal serve box is FAULT")

	r1.start_serve()
	r1.on_serve_launched(1)
	r1.on_shuttle_grounded(Vector3(-1.1, 0.0, 1.35))
	_assert(r1.scores[0] == 2 and r1.last_point_reason == "NGẮN!", "BWF Short serve (<1.98m) is FAULT")

	r1.start_serve()
	r1.on_serve_launched(0)
	r1.on_shuttle_hit(1)
	r1.on_shuttle_hit(0)
	r1.on_shuttle_grounded(Vector3(3.10, 0.0, -4.0))
	_assert(r1.scores[1] == 2 and r1.last_point_reason == "OUT", "BWF Singles outer tramline (3.10m) is OUT")

	# Under-net fault test
	r1.start_serve()
	r1.on_serve_launched(1)
	r1.on_shuttle_under_net()
	_assert(r1.scores[0] == 3 and r1.last_point_reason == "DƯỚI LƯỚI", "BWF Under-net pass awards fault point cleanly")

	# 3. Official BWF DOUBLES (2v2) Rules Tests
	var doubles := MatchModeData.new()
	doubles.mode_id = &"2v2"
	doubles.players_per_team = 2
	var r2 := MatchRules.new(doubles, physics)
	var d_sbox := r2.get_player_serve_box(0, 0)
	var d_pbox := r2.get_player_serve_box(0, 1)
	var d_rbox := r2.get_player_serve_box(1, 0)
	_assert(float(d_sbox["z_max"]) <= MatchModeData.DOUBLES_LONG_SERVICE_LINE - MatchRules.SERVE_FOOT_MARGIN and float(d_sbox["x_max"]) <= MatchModeData.DOUBLES_HALF_WIDTH - MatchRules.SERVE_FOOT_MARGIN, "BWF Doubles Server locked inside Wide & Short service box")
	_assert(float(d_rbox["z_min"]) >= -(MatchModeData.DOUBLES_LONG_SERVICE_LINE - MatchRules.SERVE_FOOT_MARGIN) and float(d_rbox["x_max"]) <= -MatchRules.SERVE_FOOT_MARGIN, "BWF Doubles Diagonal Receiver locked inside opposite Wide & Short box")
	_assert(float(d_pbox["x_min"]) >= -(MatchModeData.DOUBLES_HALF_WIDTH - MatchRules.SERVE_FOOT_MARGIN) and float(d_pbox["x_max"]) <= -MatchRules.SERVE_FOOT_MARGIN and float(d_pbox["z_min"]) >= MatchModeData.SHORT_SERVICE_LINE + MatchRules.SERVE_FOOT_MARGIN and float(d_pbox["z_max"]) <= MatchModeData.BACK_BOUNDARY_LINE - MatchRules.SERVE_FOOT_MARGIN, "BWF Doubles Partner locked cleanly inside assigned Left box without crossing center line during SERVE")
	r2.on_serve_launched(0)
	r2.on_shuttle_grounded(Vector3(-3.10, 0.0, -4.50))
	_assert(r2.scores[0] == 1 and r2.serving_team == 0 and r2.serving_role == 0, "BWF Doubles wide serve (3.10m) is IN")
	_assert(int(r2.court_side[0][0]) == -1 and int(r2.court_side[0][1]) == 1 and int(r2.court_side[1][0]) == 1, "BWF Doubles serving team swaps sides on score")

	r2.start_serve()
	r2.on_serve_launched(0)
	r2.on_shuttle_grounded(Vector3(1.2, 0.0, -6.75))
	_assert(r2.scores[1] == 1 and r2.last_point_reason == "OUT (ĐÔI)", "BWF Doubles serve past long service line is FAULT")
	_assert(r2.serving_team == 1 and r2.serving_role == 1 and int(r2.court_side[1][1]) == -1, "BWF Doubles service-over selects player already on odd/even box without swapping")

	r2.start_serve()
	r2.on_serve_launched(1)
	r2.on_shuttle_hit(0)
	r2.on_shuttle_grounded(Vector3(3.10, 0.0, -6.80))
	_assert(r2.scores[0] == 2 and r2.last_point_reason == "+1", "BWF Doubles rally full width (3.10m) & length (6.80m) is IN")

	# 4. Official BWF Scoring: 20-20 Deuce, 29-29 Sudden Death Cap at 30, Best of 3 Sets!
	var r3 := MatchRules.new(singles, physics)
	r3.scores[0] = 20
	r3.scores[1] = 20
	r3.on_serve_launched(0)
	r3.on_shuttle_grounded(Vector3(-1.0, 0.0, -4.0))
	_assert(r3.phase == MatchRules.Phase.POINT_SCORED and r3.sets[0] == 0, "BWF 21-20 does NOT win set (must lead by 2)")
	r3.scores[0] = 29
	r3.scores[1] = 29
	r3.start_serve()
	r3.on_serve_launched(0)
	r3.on_shuttle_grounded(Vector3(1.0, 0.0, -4.0))
	_assert(r3.phase == MatchRules.Phase.SET_OVER and r3.sets[0] == 1, "BWF 30-29 sudden death cap wins Set 1")
	r3.start_next_set()
	r3.scores[0] = 20
	r3.scores[1] = 15
	r3.on_serve_launched(0)
	r3.on_shuttle_grounded(Vector3(-1.0, 0.0, -4.0))
	_assert(r3.phase == MatchRules.Phase.MATCH_OVER and r3.sets[0] == 2, "BWF winning 2 sets wins Match (Best of 3)")

	# 5. InputFrame binary round-trip (with ACTION_SKILL!) + PC Space=JUMP / Q=SKILL + Mobile Swipe-Aim
	var src := InputFrame.new()
	src.tick = 99
	src.move_xz = Vector2(-0.6, 0.8)
	src.aim_world = Vector2(2.1, -4.8)
	src.has_aim = true
	src.action_bits = InputFrame.ACTION_SMASH | InputFrame.ACTION_DROP | InputFrame.ACTION_JUMP | InputFrame.ACTION_SKILL | InputFrame.ACTION_DASH
	var dst := InputFrame.from_bytes(src.to_bytes())
	_assert(dst.tick == 99 and dst.move_xz.is_equal_approx(src.move_xz) and dst.aim_world.is_equal_approx(src.aim_world) and dst.has_aim and dst.action_bits == src.action_bits, "InputFrame round-trip with ACTION_SKILL & ACTION_DASH")

	var pc_prov := PCInputProvider.new()
	var sp_ev := InputEventKey.new()
	sp_ev.keycode = KEY_SPACE
	sp_ev.pressed = true
	pc_prov.handle_desktop_event(sp_ev)
	var pc_frame := pc_prov.sample(0.016, {"tick": 1, "hud": null, "mode": singles, "viewport": null})
	_assert(pc_frame.has_action(InputFrame.ACTION_JUMP) and not pc_frame.has_action(InputFrame.ACTION_SMASH) and not pc_frame.has_action(InputFrame.ACTION_CLEAR), "PC Space triggers JUMP ONLY")

	var q_ev := InputEventKey.new()
	q_ev.keycode = KEY_Q
	q_ev.pressed = true
	pc_prov.handle_desktop_event(q_ev)
	var pc_q_frame := pc_prov.sample(0.016, {"tick": 2, "hud": null, "mode": singles, "viewport": null})
	_assert(pc_q_frame.has_action(InputFrame.ACTION_SKILL), "PC Q triggers ACTION_SKILL")

	var us_node := root.get_node_or_null("/root/UserSettings")
	var orig_dk: int = int(us_node.get("dash_keycode")) if us_node != null else KEY_SHIFT
	if us_node != null:
		us_node.set("dash_keycode", KEY_SHIFT)
	pc_prov.dash_keycode = KEY_SHIFT
	var sh_ev := InputEventKey.new()
	sh_ev.keycode = KEY_SHIFT
	sh_ev.pressed = true
	pc_prov.handle_desktop_event(sh_ev)
	var pc_sh_frame := pc_prov.sample(0.016, {"tick": 3, "hud": null, "mode": singles, "viewport": null})
	_assert(pc_sh_frame.has_action(InputFrame.ACTION_DASH), "PC default SHIFT triggers ACTION_DASH")

	# Custom Dash Keybind test: bind KEY_E -> triggers ACTION_DASH only (NOT ACTION_SKILL), and rejects WASD/Space!
	if us_node != null:
		_assert(not bool(us_node.call("is_valid_dash_keycode", KEY_W)) and not bool(us_node.call("is_valid_dash_keycode", KEY_SPACE)), "Custom dash key rejects movement/jump keys")
		_assert(bool(us_node.call("is_valid_dash_keycode", KEY_E)) and str(us_node.call("get_dash_key_label", KEY_E)) == "E", "Custom dash key accepts KEY_E and formats label")
		us_node.set("dash_keycode", KEY_E)
	pc_prov.dash_keycode = KEY_E
	pc_prov.clear_pending_inputs()
	var ce_ev := InputEventKey.new()
	ce_ev.keycode = KEY_E
	ce_ev.pressed = true
	pc_prov.handle_desktop_event(ce_ev)
	var pc_ce_frame := pc_prov.sample(0.016, {"tick": 4, "hud": null, "mode": singles, "viewport": null})
	_assert(pc_ce_frame.has_action(InputFrame.ACTION_DASH) and not pc_ce_frame.has_action(InputFrame.ACTION_SKILL), "Custom Dash Key (E) triggers ACTION_DASH cleanly without firing ACTION_SKILL")
	if us_node != null:
		us_node.set("dash_keycode", orig_dk)

	var mob_prov := MobileInputProvider.new()
	mob_prov.trigger_smash(-0.8, true)
	var mob_frame := mob_prov.sample(0.016, {"tick": 1, "hud": null, "mode": singles, "viewport": null})
	_assert(mob_frame.has_action(InputFrame.ACTION_SMASH) and mob_frame.has_aim and mob_frame.aim_world.x < -1.5, "MobileInputProvider swipe-aim smash")
	mob_prov.set_jump_pressed(true)
	var mob_j1 := mob_prov.sample(0.016, {"tick": 2, "hud": null, "mode": singles, "viewport": null})
	var mob_j2 := mob_prov.sample(0.016, {"tick": 3, "hud": null, "mode": singles, "viewport": null})
	mob_prov.set_jump_pressed(false)
	var mob_j3 := mob_prov.sample(0.016, {"tick": 4, "hud": null, "mode": singles, "viewport": null})
	_assert(mob_j1.has_action(InputFrame.ACTION_JUMP) and mob_j1.has_action(InputFrame.ACTION_JUMP_HELD) and (not mob_j2.has_action(InputFrame.ACTION_JUMP)) and mob_j2.has_action(InputFrame.ACTION_JUMP_HELD) and (not mob_j3.has_action(InputFrame.ACTION_JUMP_HELD)), "MobileInputProvider Jump hold-and-release parity")

	# 5b. Binary WORLD_SNAPSHOT compact packing round-trip + Tournament boss racket ID verification!
	var om_script := load("res://src/net/online_manager.gd")
	var sample_snap := {
		"s_pos": Vector3(1.25, 2.40, -3.15),
		"s_vel": Vector3(-4.50, 6.20, -11.80),
		"s_act": true,
		"s_toss": false,
		"s_age": 0.42,
		"s_seq": 17,
		"pl": [
			[0, Vector3(0.8, 0.0, 3.6), Vector2(1.5, -0.4), true, 0.25, 42, 82.5, false],
			[1, Vector3(-1.1, 0.65, -3.4), Vector2(-2.1, 0.9), false, 0.0, 39, 12.0, true],
		],
		"chg": [64.5, 100.0],
		"rally": 9,
		"ph": int(MatchRules.Phase.RALLY),
		"st": 1,
		"sr": 0,
		"rr": 1,
		"cside": [[-1, 1], [1, -1]],
		"sf": false,
		"lh": 0,
		"sc": [14, 12],
		"sets": [1, 0],
		"cs": 2,
	}
	var packed_snap: PackedByteArray = om_script.pack_world_snapshot(sample_snap, 777)
	var unpacked_snap: Dictionary = om_script.unpack_world_snapshot(packed_snap)
	_assert(packed_snap.size() > 30 and packed_snap.size() < 160, "Binary WORLD_SNAPSHOT compact size (%d B < 160 B)" % packed_snap.size())
	_assert(int(unpacked_snap.get("tick", 0)) == 777 and int(unpacked_snap.get("s_seq", 0)) == 17 and int(unpacked_snap.get("rally", 0)) == 9, "Binary WORLD_SNAPSHOT metadata round-trip")
	_assert((unpacked_snap["s_pos"] as Vector3).distance_to(sample_snap["s_pos"] as Vector3) < 0.01 and (unpacked_snap["pl"] as Array).size() == 2 and int(unpacked_snap.get("rr", -1)) == 1 and int(((unpacked_snap.get("cside", []) as Array)[0] as Array)[0]) == -1, "Binary WORLD_SNAPSHOT shuttle, players & doubles serve sides round-trip")
	var tm_node := root.get_node_or_null("/root/TournamentManager")
	var cat_node := root.get_node_or_null("/root/CatalogDB")
	if tm_node != null and cat_node != null:
		tm_node.call("start_new_cup")
		var tm_seeds: Array = tm_node.get("seeds")
		var boss_rk := str((tm_seeds[7] as Dictionary).get("racket_id", "")) if tm_seeds.size() >= 8 else ""
		_assert(boss_rk == "imperial_phoenix" and (cat_node.get("rackets") as Dictionary).has(boss_rk), "Tournament Final Boss uses valid imperial_phoenix racket ID")

	# 6. DEEP LIVE-PHYSICS 10-HERO ULTIMATE SKILL MATRIX (ALL 10 HEROES × BOTH TEAMS × FRONT/MID/BACK COURT!)
	var sh_test := Shuttlecock.new()
	root.add_child(sh_test)
	sh_test.configure(physics, rk_def)
	var u_test := player_scene.instantiate() as PlayerUnit
	root.add_child(u_test)

	var test_spots: Array[Vector3] = [
		Vector3(0.0, 2.0, 1.35),   # Front-net
		Vector3(-1.9, 2.2, 3.85),  # Mid-left
		Vector3(2.2, 2.1, 6.20),   # Deep-right
	]
	var skill_pass_count := 0
	for oid: String in HeroSkillDB.HERO_ORDER:
		var sk := HeroSkillDB.get_skill_for_outfit(oid)
		var sid: StringName = sk["skill_id"]
		for team_i: int in [0, 1]:
			var z_sign := 1.0 if team_i == 0 else -1.0
			var r_sk := MatchRules.new(singles, physics)
			r_sk.phase = MatchRules.Phase.RALLY
			r_sk.last_hitter_team = 1 - team_i
			u_test.setup(team_i, team_i, 0, true, physics, {"id": oid, "model_path": str(sk["model_path"])}, rk_def)
			u_test.skill_ready = true

			if sid == &"dragon_thunder":
				# Verify Iron Ren Overdrive NEVER soft-locks!
				u_test.reset_to(Vector3(0.0, 0.0, z_sign * 3.5))
				u_test.enter_skill_cinematic(Vector2(0.0, -z_sign * 4.0), true, sh_test)
				u_test.set_overdrive(8.5)
				u_test.exit_skill_cinematic()
				_assert(u_test._swing_state == PlayerUnit.SwingState.NONE and u_test.is_overdrive_active(), "Iron Ren T%d Overdrive exits SKILL_CHARGE cleanly without soft-lock" % team_i)
				# Confirm Iron Ren can immediately jump & swing right after transforming!
				u_test.global_position.y = 0.0
				u_test.is_grounded = true
				sh_test.global_position = Vector3(0.2, 1.5, z_sign * 3.2)
				sh_test.launch(Vector3(0.0, -1.0, z_sign * 2.0), &"clear")
				var f_od := InputFrame.new()
				f_od.action_bits = InputFrame.ACTION_CLEAR
				f_od.aim_world = Vector2(1.0, -z_sign * 4.5)
				f_od.has_aim = true
				u_test.step_simulation(0.016, f_od, sh_test, singles, r_sk, false)
				_assert(u_test._swing_state != PlayerUnit.SwingState.NONE and u_test._swing_state != PlayerUnit.SwingState.SKILL_CHARGE, "Iron Ren T%d can immediately strike after Overdrive" % team_i)
				skill_pass_count += 1
				continue

			for spot: Vector3 in test_spots:
				var sh_pos := Vector3(spot.x * z_sign, spot.y, spot.z * z_sign)
				if sid == &"imperial_phoenix":
					sh_pos.y = 0.20 # Miracle floor rescue test (20cm above floor!)
				var p_start_pos := Vector3(clampf(sh_pos.x + 0.6, -3.5, 3.5), 0.0, clampf(sh_pos.z + z_sign * 0.8, -6.2, 6.2))
				if sid == &"plasma_zigzag":
					p_start_pos = Vector3(-sh_pos.x, 0.0, z_sign * 5.8) # Global Thunder Blink across court!
				elif sid == &"imperial_phoenix":
					p_start_pos = Vector3(sh_pos.x + 2.8 * (1.0 if sh_pos.x < 0.0 else -1.0), 0.0, clampf(sh_pos.z + z_sign * 1.4, -6.2, 6.2))

				u_test.reset_to(p_start_pos)
				sh_test.global_position = sh_pos
				sh_test.launch(Vector3(0.0, -0.5, z_sign * 1.0), &"clear")
				_assert(u_test._can_trigger_skill(sh_test, singles, r_sk), "Hero %s T%d can trigger skill at %s" % [oid, team_i, str(sh_pos)])

				var aim_w := Vector2(clampf(-sh_pos.x * 0.85, -3.2, 3.2), -z_sign * 4.8)
				u_test.enter_skill_cinematic(aim_w, true, sh_test)
				_assert(absf(u_test.global_position.z) >= 0.58, "Hero %s T%d stays strictly behind net on cast (z=%.2f)" % [oid, team_i, u_test.global_position.z])

				# Capture emitted strike parameters directly and simulate live Shuttlecock.step_physics!
				var captured: Array = []
				var cb := func(_p, cpos, nvel, skind, dsc, _js, s_id, cax, pbt, pbd, _pf, _tg, zft, gbt, gbm) -> void:
					captured.append({"cpos": cpos, "vel": nvel, "kind": skind, "dsc": dsc, "sid": s_id, "cax": cax, "pbt": pbt, "pbd": pbd, "zft": zft, "gbt": gbt, "gbm": gbm})
				u_test.shuttle_struck.connect(cb, CONNECT_ONE_SHOT)
				u_test.execute_skill_strike(sh_test, singles, r_sk)
				_assert(captured.size() == 1, "Hero %s T%d emitted shuttle_struck" % [oid, team_i])
				if captured.is_empty():
					continue
				var c: Dictionary = captured[0]
				# Keep arm_spatial_warp if Nova Sora armed it right after shuttle_struck
				var saved_warp_age := sh_test._warp_trigger_age
				var saved_warp_exit := sh_test._warp_exit_pos
				sh_test.global_position = c["cpos"] as Vector3
				sh_test.launch(c["vel"] as Vector3, c["kind"] as StringName, float(c["dsc"]), c["sid"] as StringName, float(c["cax"]), float(c["pbt"]), float(c["pbd"]), float(c["zft"]), float(c["gbt"]), float(c["gbm"]))
				if sid == &"gravity_nova" and saved_warp_age >= 0.0:
					sh_test.arm_spatial_warp(saved_warp_age, saved_warp_exit)

				var landed_info: Array = []
				var under_net := [false]
				var warp_seen := [false]
				var flip_seen := [false]
				var brake_seen := [false]
				var g_cb := func(gp: Vector3, hn: bool) -> void: landed_info.append({"pos": gp, "net": hn})
				var u_cb := func(_up: Vector3) -> void: under_net[0] = true
				var w_cb := func(_ep: Vector3, _xp: Vector3) -> void: warp_seen[0] = true
				var f_cb := func(_fp: Vector3) -> void: flip_seen[0] = true
				var b_cb := func(_bp: Vector3) -> void: brake_seen[0] = true
				sh_test.grounded.connect(g_cb)
				sh_test.passed_under_net.connect(u_cb)
				sh_test.portal_warped.connect(w_cb)
				sh_test.plasma_flipped.connect(f_cb)
				sh_test.phantom_braked.connect(b_cb)

				for _st: int in range(240):
					if not sh_test.active_in_flight:
						break
					sh_test.step_physics(1.0 / 60.0, singles, r_sk)

				sh_test.grounded.disconnect(g_cb)
				sh_test.passed_under_net.disconnect(u_cb)
				sh_test.portal_warped.disconnect(w_cb)
				sh_test.plasma_flipped.disconnect(f_cb)
				sh_test.phantom_braked.disconnect(b_cb)

				_assert(not under_net[0] and landed_info.size() == 1, "Hero %s T%d landed cleanly without under-net fault (spot=%s)" % [oid, team_i, str(spot)])
				if landed_info.size() == 1:
					var lp: Vector3 = landed_info[0]["pos"]
					var hn: bool = bool(landed_info[0]["net"])
					var opp_ok := (team_i == 0 and lp.z < -0.5) or (team_i == 1 and lp.z > 0.5)
					var in_b := r_sk.is_landing_in_bounds(lp)
					_assert(opp_ok and in_b and not hn, "Hero %s T%d skill IN-BOUNDS & net-clean (spot=%s -> land=(%.2f, %.2f), hit_net=%s)" % [oid, team_i, str(spot), lp.x, lp.z, str(hn)])
					if sid == &"gravity_nova":
						_assert(warp_seen[0], "Nova Sora T%d Black-Hole Spatial Warp actually fired!" % team_i)
					elif sid == &"plasma_zigzag":
						_assert(flip_seen[0], "Volt Raiden T%d Plasma Zigzag mid-air flip actually fired!" % team_i)
					elif sid == &"phantom_mirage":
						_assert(brake_seen[0], "Phantom Hana T%d Mirage air-brake actually fired!" % team_i)
					skill_pass_count += 1

	# 7. EXHAUSTIVE LIVE-PHYSICS SERVE MATRIX (Team 0 & Team 1 × 1v1 & 2v2 × PC Aim & Mobile Tap × Clear/Drop/Flick × Even & Odd!)
	var serve_cases := 0
	for mode_obj: MatchModeData in [singles, doubles]:
		for srv_team: int in [0, 1]:
			for score_parity: int in [0, 1]:
				for has_aim: bool in [true, false]:
					for shot_k: StringName in [&"clear", &"drop", &"flick"]:
						var rs := MatchRules.new(mode_obj, physics)
						rs.serving_team = srv_team
						rs.scores[srv_team] = score_parity
						rs.start_serve()
						u_test.setup(srv_team, srv_team, rs.serving_role, true, physics, {"id": "blaze_red", "model_path": "res://assets/models/characters/athlete_yuna.glb"}, rk_def)
						u_test.reset_to(rs.get_player_serve_position(srv_team, rs.serving_role))
						var fz_s := -1.0 if srv_team == 0 else 1.0
						var fs_s := 1.0 if srv_team == 0 else -1.0
						sh_test.hold_at(u_test.global_position + Vector3(-0.22 * fs_s, 0.96, fz_s * 0.44))

						# Test even tricky / hostile mouse aim positions (wrong side, too short, too far!)
						var aim_test := Vector2(3.5 * fs_s, fz_s * (1.1 if shot_k == &"drop" else 6.6))
						var srv_captured: Array = []
						var s_cb := func(_p, cpos, nvel, skind, dsc, _js, _sid, _cax, _pbt, _pbd, _pf, tg, _zft, _gbt, _gbm) -> void:
							srv_captured.append({"cpos": cpos, "vel": nvel, "kind": skind, "dsc": dsc, "tag": tg})
						u_test.shuttle_struck.connect(s_cb, CONNECT_ONE_SHOT)

						var f_srv := InputFrame.new()
						if shot_k == &"drop":
							f_srv.action_bits = InputFrame.ACTION_DROP
						elif shot_k == &"flick":
							# Test PC Space (ACTION_JUMP) when aimed, and Mobile/Bot ACTION_SMASH when un-aimed!
							f_srv.action_bits = InputFrame.ACTION_JUMP if has_aim else InputFrame.ACTION_SMASH
						else:
							f_srv.action_bits = InputFrame.ACTION_CLEAR
						f_srv.aim_world = aim_test
						f_srv.has_aim = has_aim
						u_test.step_simulation(1.0 / 60.0, f_srv, sh_test, mode_obj, rs, true)
						# Step through SERVE_TOSS duration (0.20s -> ~14 ticks)
						var empty_f := InputFrame.new()
						for _t: int in range(18):
							if not srv_captured.is_empty():
								break
							u_test.step_simulation(1.0 / 60.0, empty_f, sh_test, mode_obj, rs, true)
							sh_test.step_physics(1.0 / 60.0, mode_obj, rs)
						_assert(srv_captured.size() == 1, "Serve launched cleanly (mode=%s T%d par=%d aim=%s kind=%s)" % [String(mode_obj.mode_id), srv_team, score_parity, str(has_aim), String(shot_k)])
						if srv_captured.size() == 1:
							var sc: Dictionary = srv_captured[0]
							if shot_k == &"flick":
								_assert(sc["kind"] == &"drive" and str(sc["tag"]) == "GIAO VẨY!", "Flick Serve emits drive + GIAO VẨY! tag")
							rs.on_serve_launched(srv_team)
							sh_test.global_position = sc["cpos"] as Vector3
							sh_test.launch(sc["vel"] as Vector3, sc["kind"] as StringName, float(sc["dsc"]))
							var s_land: Array = []
							var sg_cb := func(gp: Vector3, hn: bool) -> void: s_land.append({"pos": gp, "net": hn})
							sh_test.grounded.connect(sg_cb)
							for _st: int in range(240):
								if not sh_test.active_in_flight:
									break
								sh_test.step_physics(1.0 / 60.0, mode_obj, rs)
							sh_test.grounded.disconnect(sg_cb)
							_assert(s_land.size() == 1, "Serve landed cleanly")
							if s_land.size() == 1:
								var gp: Vector3 = s_land[0]["pos"]
								var hn: bool = bool(s_land[0]["net"])
								rs.on_shuttle_grounded(gp, hn)
								_assert(rs.last_point_winner == srv_team and rs.last_point_reason == "ACE +1" and not hn, "Serve 100%% LEGAL ACE (mode=%s T%d par=%d aim=%s kind=%s -> reason=%s land=(%.2f, %.2f) net=%s)" % [String(mode_obj.mode_id), srv_team, score_parity, str(has_aim), String(shot_k), rs.last_point_reason, gp.x, gp.z, str(hn)])
								serve_cases += 1

	# 8. Nano Banana Skill Icons (10) + Chibi Emote Stickers (6) + Trick Shots + Court Scorch + Overhead Emote checks
	for oid: String in HeroSkillDB.HERO_ORDER:
		var sk_ic := HeroSkillDB.get_skill_for_outfit(oid)
		var ip := str(sk_ic.get("icon", ""))
		_assert(ip != "" and ResourceLoader.exists(ip), "Hero %s Nano Banana skill icon exists: %s" % [oid, ip])
		_assert(sk_ic.has("celebration_style"), "Hero %s has 3D celebration_style" % oid)
	for ep: String in HeroSkillDB.QUICK_EMOTE_ICONS:
		_assert(ResourceLoader.exists(ep), "Nano Banana Chibi Emote sticker exists: %s" % ep)
	# Verify all 4 upgraded Trick Shot trajectories (fast Air Feint Drop, ultra-tight Net Spin Drop, Backhand Whip Drive, fast Flick Lob) stay in-bounds & net-clean!
	var trick_cases := [
		{"name": "Air Feint Drop (Back)", "start": Vector3(0.4, 2.45, 4.2), "tgt": Vector2(-1.85, -1.75), "tf": 0.58, "drag": 0.78, "cax": -11.5, "pbt": 0.58 * 0.58, "pbd": 2.20, "nm": 0.13},
		{"name": "Air Feint Drop (Mid)", "start": Vector3(-0.9, 2.30, 3.0), "tgt": Vector2(1.70, -1.55), "tf": 0.58, "drag": 0.78, "cax": 11.5, "pbt": 0.58 * 0.58, "pbd": 2.20, "nm": 0.13},
		{"name": "Net Spin Drop (Tight)", "start": Vector3(-1.0, 1.95, 2.6), "tgt": Vector2(1.50, -1.12), "tf": 0.90, "drag": 0.92, "cax": 10.5, "pbt": 0.90 * 0.62, "pbd": 1.90, "nm": 0.10},
		{"name": "Net Spin Drop (Low)", "start": Vector3(1.1, 1.25, 2.4), "tgt": Vector2(-1.45, -1.20), "tf": 0.98, "drag": 0.92, "cax": -10.5, "pbt": 0.98 * 0.62, "pbd": 1.90, "nm": 0.10},
		{"name": "Backhand Whip Drive", "start": Vector3(-1.4, 1.85, 3.9), "tgt": Vector2(1.85, -4.6), "tf": 0.58, "drag": 0.80, "cax": 11.5, "pbt": -1.0, "pbd": 1.0, "nm": 0.13},
		{"name": "Flick Lob", "start": Vector3(0.9, 1.65, 2.5), "tgt": Vector2(-1.75, -5.8), "tf": 0.86, "drag": 0.84, "cax": -8.5, "pbt": -1.0, "pbd": 1.0, "nm": 0.24},
	]
	for tc: Dictionary in trick_cases:
		var ts_s := ShuttleSolver.solve_guaranteed_skill_velocity(
			tc["start"] as Vector3, tc["tgt"] as Vector2, float(tc["tf"]), physics, singles,
			float(tc["drag"]), float(tc["cax"]), float(tc["pbt"]), float(tc["pbd"]), -1.0, -1.0, 1.0, float(tc["nm"]), false
		)
		var tp_p := ShuttleSolver.predict_landing(
			tc["start"] as Vector3, ts_s["vel"] as Vector3, singles, physics,
			float(tc["drag"]), null, float(tc["cax"]), float(ts_s["phantom_brake_time"]), float(tc["pbd"])
		)
		var tpos: Vector3 = tp_p["pos"]
		_assert(not bool(tp_p["hit_net"]) and bool(tp_p["in_bounds"]) and tpos.z < -0.5, "Trick Shot '%s' clears net & lands in-bounds (land=(%.2f, %.2f))" % [str(tc["name"]), tpos.x, tpos.z])
	u_test.show_overhead_emote(HeroSkillDB.QUICK_EMOTE_ICONS[0])

	# 9. Timing Mastery (SMASH BLOCK, PHẢN TẠT Counter-Drive, RƯỚN CỨU Off-Balance) + Net Play (CUỐN LƯỚI, LỆCH LƯỚI Risk, ĐẨY CẦU PHẲNG)!
	u_test.setup(0, 0, 0, true, physics, {"id": "blaze_red", "model_path": "res://assets/models/characters/athlete_yuna.glb"}, rk_def)
	var r_tm := MatchRules.new(singles, physics)
	r_tm.phase = MatchRules.Phase.RALLY
	r_tm.last_hitter_team = 1

	# 9a. SMASH BLOCK! (timed RMB against incoming smash -> tight behind opponent net, net-clean & in-bounds)
	u_test.reset_to(Vector3(0.0, 0.0, 4.3))
	sh_test.global_position = Vector3(0.18, 1.15, 3.85)
	sh_test.launch(Vector3(0.0, -3.5, 14.5), &"smash", 0.73)
	u_test._swing_kind = &"drop"
	u_test._swing_aim_world = Vector2(-1.2, -1.2)
	u_test._swing_has_aim = true
	u_test._swing_is_jump_smash = false
	u_test._swing_backhand = false
	u_test._swing_is_lunge = false
	u_test._last_contact_d_flat = 0.48
	u_test._last_contact_dy = 0.05
	u_test._last_contact_along_fwd = 0.45
	u_test._last_contact_timing_err = 0.020
	var sb_cap: Array = []
	u_test.shuttle_struck.connect(func(_p, cpos, nvel, skind, dsc, _js, _sid, cax, pbt, pbd, pf, tg, _z, _g1, _g2) -> void:
		sb_cap.append({"cpos": cpos, "vel": nvel, "kind": skind, "dsc": dsc, "cax": cax, "pbt": pbt, "pbd": pbd, "pf": pf, "tag": tg}), CONNECT_ONE_SHOT)
	u_test._execute_rally_contact(sh_test, singles, r_tm)
	_assert(sb_cap.size() == 1 and str(sb_cap[0]["tag"]) == "SMASH BLOCK!" and bool(sb_cap[0]["pf"]), "Just-Defend RMB on Smash triggers SMASH BLOCK!")
	if sb_cap.size() == 1:
		var sbd: Dictionary = sb_cap[0]
		var sb_pred := ShuttleSolver.predict_landing(sbd["cpos"] as Vector3, sbd["vel"] as Vector3, singles, physics, float(sbd["dsc"]), null, float(sbd["cax"]), float(sbd["pbt"]), float(sbd["pbd"]))
		var sbp: Vector3 = sb_pred["pos"]
		_assert(not bool(sb_pred["hit_net"]) and bool(sb_pred["in_bounds"]) and sbp.z < -0.75 and sbp.z > -2.0, "SMASH BLOCK drops dead behind net from backcourt (land=(%.2f, %.2f))" % [sbp.x, sbp.z])

	# 9b. PHẢN TẠT! (timed LMB chest-height against incoming smash -> fast flat counter-drive in bounds)
	u_test.reset_to(Vector3(0.0, 0.0, 4.1))
	sh_test.global_position = Vector3(0.22, 1.25, 3.65)
	sh_test.launch(Vector3(0.0, -3.2, 14.0), &"smash", 0.73)
	u_test._swing_kind = &"clear"
	u_test._swing_aim_world = Vector2(1.75, -5.2)
	u_test._swing_has_aim = true
	u_test._swing_is_jump_smash = false
	u_test._swing_backhand = false
	u_test._last_contact_d_flat = 0.50
	u_test._last_contact_dy = 0.15
	u_test._last_contact_along_fwd = 0.45
	u_test._last_contact_timing_err = 0.022
	var cd_cap: Array = []
	u_test.shuttle_struck.connect(func(_p, cpos, nvel, skind, dsc, _js, _sid, _cax, _pbt, _pbd, pf, tg, _z, _g1, _g2) -> void:
		cd_cap.append({"cpos": cpos, "vel": nvel, "kind": skind, "dsc": dsc, "pf": pf, "tag": tg}), CONNECT_ONE_SHOT)
	u_test._execute_rally_contact(sh_test, singles, r_tm)
	_assert(cd_cap.size() == 1 and str(cd_cap[0]["tag"]) == "PHẢN TẠT!" and cd_cap[0]["kind"] == &"drive", "Just-Defend LMB on chest-height Smash triggers PHẢN TẠT! counter-drive")
	if cd_cap.size() == 1:
		var cdd: Dictionary = cd_cap[0]
		var cd_pred := ShuttleSolver.predict_landing(cdd["cpos"] as Vector3, cdd["vel"] as Vector3, singles, physics, float(cdd["dsc"]))
		var cdp: Vector3 = cd_pred["pos"]
		_assert(not bool(cd_pred["hit_net"]) and bool(cd_pred["in_bounds"]) and cdp.z < -3.6, "PHẢN TẠT! drives deep in-bounds (land=(%.2f, %.2f))" % [cdp.x, cdp.z])

	# 9c. RƯỚN CỨU! (low off-balance contact forces safe defensive clear instead of smash/drive)
	u_test.reset_to(Vector3(0.0, 0.0, 4.4))
	sh_test.global_position = Vector3(1.10, 0.48, 4.0)
	sh_test.launch(Vector3(0.0, -2.5, 4.0), &"drop", 1.0)
	u_test._swing_kind = &"smash"
	u_test._swing_aim_world = Vector2(1.5, -5.5)
	u_test._swing_has_aim = true
	u_test._swing_is_jump_smash = false
	u_test._last_contact_d_flat = 1.18
	u_test._last_contact_dy = 0.62
	u_test._last_contact_along_fwd = 0.40
	u_test._last_contact_timing_err = 0.04
	var ob_cap: Array = []
	u_test.shuttle_struck.connect(func(_p, cpos, nvel, skind, dsc, _js, _sid, _cax, _pbt, _pbd, pf, tg, _z, _g1, _g2) -> void:
		ob_cap.append({"cpos": cpos, "vel": nvel, "kind": skind, "dsc": dsc, "pf": pf, "tag": tg}), CONNECT_ONE_SHOT)
	u_test._execute_rally_contact(sh_test, singles, r_tm)
	_assert(ob_cap.size() == 1 and str(ob_cap[0]["tag"]) == "RƯỚN CỨU!" and ob_cap[0]["kind"] == &"clear" and not bool(ob_cap[0]["pf"]), "Off-balance floor scoop downgrades to defensive RƯỚN CỨU! clear")

	# 9d. ĐẨY CẦU PHẲNG! (front-court forward LMB pushes fast flat into deep back corners)
	u_test.reset_to(Vector3(0.4, 0.0, 2.3))
	u_test.vel_xz = Vector2(0.0, -3.2)
	sh_test.global_position = Vector3(0.55, 1.32, 1.95)
	sh_test.launch(Vector3(0.0, -1.5, 3.0), &"drop", 1.0)
	u_test._swing_kind = &"clear"
	u_test._swing_aim_world = Vector2(-1.85, -5.8)
	u_test._swing_has_aim = true
	u_test._swing_backhand = false
	u_test._last_contact_d_flat = 0.38
	u_test._last_contact_dy = 0.22
	u_test._last_contact_along_fwd = 0.35
	u_test._last_contact_timing_err = 0.02
	var fp_cap: Array = []
	u_test.shuttle_struck.connect(func(_p, cpos, nvel, skind, dsc, _js, _sid, _cax, _pbt, _pbd, _pf, tg, _z, _g1, _g2) -> void:
		fp_cap.append({"cpos": cpos, "vel": nvel, "kind": skind, "dsc": dsc, "tag": tg}), CONNECT_ONE_SHOT)
	u_test._execute_rally_contact(sh_test, singles, r_tm)
	_assert(fp_cap.size() == 1 and str(fp_cap[0]["tag"]) == "ĐẨY CẦU PHẲNG!" and fp_cap[0]["kind"] == &"drive", "Front-court forward LMB triggers ĐẨY CẦU PHẲNG!")
	if fp_cap.size() == 1:
		var fpd: Dictionary = fp_cap[0]
		var fp_pred := ShuttleSolver.predict_landing(fpd["cpos"] as Vector3, fpd["vel"] as Vector3, singles, physics, float(fpd["dsc"]))
		var fpp: Vector3 = fp_pred["pos"]
		_assert(not bool(fp_pred["hit_net"]) and bool(fp_pred["in_bounds"]) and fpp.z < -4.5, "ĐẨY CẦU PHẲNG! clears net cleanly and pushes deep backcourt (land=(%.2f, %.2f))" % [fpp.x, fpp.z])

	# 9e. Tight Net Risk/Reward: exhausted floor-scoop greedy RMB risks net clip; safe LMB lift clears cleanly!
	u_test.reset_to(Vector3(0.2, 0.0, 2.0))
	u_test.stamina = 8.0
	u_test.stamina_exhausted = true
	sh_test.global_position = Vector3(0.3, 0.56, 1.65)
	sh_test.launch(Vector3(0.0, -2.0, 2.0), &"drop", 1.0)
	u_test._swing_kind = &"drop"
	u_test._swing_aim_world = Vector2(-0.8, -1.15)
	u_test._swing_has_aim = true
	u_test._last_contact_d_flat = 0.36
	u_test._last_contact_dy = 0.54
	u_test._last_contact_along_fwd = 0.35
	u_test._last_contact_timing_err = 0.04
	var rn_cap: Array = []
	u_test.shuttle_struck.connect(func(_p, cpos, nvel, _skind, dsc, _js, _sid, _cax, _pbt, _pbd, _pf, tg, _z, _g1, _g2) -> void:
		rn_cap.append({"cpos": cpos, "vel": nvel, "dsc": dsc, "tag": tg}), CONNECT_ONE_SHOT)
	u_test._execute_rally_contact(sh_test, singles, r_tm)
	_assert(rn_cap.size() == 1 and str(rn_cap[0]["tag"]) == "LỆCH LƯỚI!", "Exhausted low-scoop greedy tight net drop triggers LỆCH LƯỚI! net risk")
	if rn_cap.size() == 1:
		var rnd: Dictionary = rn_cap[0]
		var rn_pred := ShuttleSolver.predict_landing(rnd["cpos"] as Vector3, rnd["vel"] as Vector3, singles, physics, float(rnd["dsc"]))
		_assert(bool(rn_pred["hit_net"]), "Exhausted low-scoop greedy tight net drop physically hits net!")

	# Same exhausted floor-scoop spot with LMB (defensive lift) clears net cleanly!
	u_test._swing_kind = &"clear"
	var sf_cap: Array = []
	u_test.shuttle_struck.connect(func(_p, cpos, nvel, _skind, dsc, _js, _sid, _cax, _pbt, _pbd, _pf, tg, _z, _g1, _g2) -> void:
		sf_cap.append({"cpos": cpos, "vel": nvel, "dsc": dsc, "tag": tg}), CONNECT_ONE_SHOT)
	u_test._execute_rally_contact(sh_test, singles, r_tm)
	if sf_cap.size() == 1:
		var sfd: Dictionary = sf_cap[0]
		var sf_pred := ShuttleSolver.predict_landing(sfd["cpos"] as Vector3, sfd["vel"] as Vector3, singles, physics, float(sfd["dsc"]))
		_assert(not bool(sf_pred["hit_net"]) and (sf_pred["pos"] as Vector3).z < -2.0, "Safe defensive LMB clear from exhausted low-scoop clears net cleanly")

	# 10. Deceptive / Delayed Landing-X Perception System (Delayed Reveal + Uncertainty Zone + False/Drifting X + No IN/OUT Spoil!)
	sh_test.deceptive_mode_practice = false
	# 10a. Hidden while shuttle is still on striker's side of the net
	var s10_start := Vector3(0.4, 2.40, 4.1)
	var s10_solved := ShuttleSolver.solve_guaranteed_skill_velocity(s10_start, Vector2(-1.65, -1.60), 0.58, physics, singles, 0.78, -11.5, 0.42, 2.20, -1.0, -1.0, 1.0, 0.13, false)
	var s10_vel: Vector3 = s10_solved["vel"]
	var s10_pbt: float = float(s10_solved["phantom_brake_time"])
	sh_test.global_position = s10_start
	sh_test.launch(s10_vel, &"drop", 0.78, &"", -11.5, s10_pbt, 2.20, -1.0, -1.0, 1.0, true, "GIẢ ĐẬP BỎ NHỎ!")
	sh_test.step_physics(1.0 / 60.0, singles, r_tm)
	_assert(not sh_test.has_crossed_net() and sh_test.landing_reveal_alpha <= 0.001, "Landing X stays completely hidden before crossing net")

	# 10b. Air Feint Drop projects a deeper false landing BEFORE air-brake fires, then snaps tight AFTER air-brake!
	var saw_false_deep := false
	var saw_low_clarity_pre_brake := false
	var saw_post_brake_snap := false
	var saw_final_lock := false
	for _k: int in range(180):
		if not sh_test.active_in_flight:
			break
		sh_test.step_physics(1.0 / 60.0, singles, r_tm)
		if not sh_test._phantom_brake_fired:
			if sh_test.get_perceived_landing().z < sh_test.predicted_landing.z - 0.55:
				saw_false_deep = true
			if sh_test.landing_clarity <= 0.35:
				saw_low_clarity_pre_brake = true
		else:
			if sh_test.get_perceived_landing().distance_to(sh_test.predicted_landing) < 0.25:
				saw_post_brake_snap = true
			if sh_test.time_to_land <= 0.12 and sh_test.landing_clarity >= 0.75 and sh_test.landing_reveal_alpha >= 0.9:
				saw_final_lock = true
	_assert(saw_false_deep and saw_low_clarity_pre_brake, "Air Feint Drop shows deeper false landing & low clarity before air-brake")
	_assert(saw_post_brake_snap and saw_final_lock, "Air Feint Drop snaps perceived landing to true spot after brake and locks into crisp X near impact")

	# 10c. Weak off-balance RƯỚN CỨU! lob reveals immediately upon crossing net with zero uncertainty offset
	var ob_start := Vector3(0.0, 0.90, 4.4)
	var ob_v := ShuttleSolver.solve_shot_velocity(ob_start, Vector3(0.2, physics.shuttle_radius, -4.5), 1.56, physics, 1.0)
	ob_v = ShuttleSolver.ensure_net_clearance(ob_start, Vector3(0.2, physics.shuttle_radius, -4.5), ob_v, 1.56, physics, singles, 1.0, 0.34)
	sh_test.global_position = ob_start
	sh_test.launch(ob_v, &"clear", 1.0, &"", 0.0, -1.0, 1.0, -1.0, -1.0, 1.0, false, "RƯỚN CỨU!")
	_assert(sh_test._visual_offset_xz.length_squared() < 0.0001, "Weak RƯỚN CỨU! lob has zero uncertainty center offset")
	var revealed_fast := false
	for _k2: int in range(90):
		if not sh_test.active_in_flight:
			break
		sh_test.step_physics(1.0 / 60.0, singles, r_tm)
		if sh_test.has_crossed_net() and sh_test._post_net_age <= 0.06 and sh_test.landing_reveal_alpha > 0.05:
			revealed_fast = true
			break
	_assert(revealed_fast, "Weak RƯỚN CỨU! lob reveals immediately upon crossing the net")

	# 10d. Uniform X color (NO IN/OUT color spoil!)
	var out_v := ShuttleSolver.solve_shot_velocity(Vector3(0.0, 1.8, 3.0), Vector3(3.4, physics.shuttle_radius, -5.0), 0.95, physics, 1.0)
	sh_test.global_position = Vector3(0.0, 1.8, 3.0)
	sh_test.launch(out_v, &"clear", 1.0)
	for _k3: int in range(45):
		if not sh_test.active_in_flight:
			break
		sh_test.step_physics(1.0 / 60.0, singles, r_tm)
	var col_out: Color = sh_test._landing_mat.get_shader_parameter("ring_color")
	var in_v := ShuttleSolver.solve_shot_velocity(Vector3(0.0, 1.8, 3.0), Vector3(0.4, physics.shuttle_radius, -5.0), 0.95, physics, 1.0)
	sh_test.global_position = Vector3(0.0, 1.8, 3.0)
	sh_test.launch(in_v, &"clear", 1.0)
	for _k4: int in range(45):
		if not sh_test.active_in_flight:
			break
		sh_test.step_physics(1.0 / 60.0, singles, r_tm)
	var col_in: Color = sh_test._landing_mat.get_shader_parameter("ring_color")
	_assert(col_out.is_equal_approx(col_in), "Landing X uses identical color for IN and OUT shots (no IN/OUT spoil)")

	var scorch_host := Node3D.new()
	root.add_child(scorch_host)
	SwingVFX.spawn_court_scorch(scorch_host, Vector3(0.0, 0.0, -2.5), Color(1.0, 0.56, 0.18))
	SwingVFX.spawn_spin_swirl(scorch_host, Vector3(0.0, 1.8, -0.4), Vector3(1.2, -1.0, -6.0))
	SwingVFX.spawn_dust_puff(scorch_host, Vector3(0.0, 0.0, 2.0), Vector3.ZERO, Color(0.98, 0.85, 0.60, 0.72))
	scorch_host.queue_free()

	# 11. 2v2 Doubles 5-Point Optimization Suite (wide court, scale & local gold marker, calmer speed, AI rotation)!
	_assert(absf(singles.court_half_width - 3.35) < 0.001 and absf(doubles.court_half_width - 3.85) < 0.001, "Singles keeps 3.35m outer court while Doubles opens wide to 3.85m (7.70m total)")
	var u_dbl_me := player_scene.instantiate() as PlayerUnit
	var u_dbl_mate := player_scene.instantiate() as PlayerUnit
	root.add_child(u_dbl_me)
	root.add_child(u_dbl_mate)
	u_dbl_me.setup(10, 0, 0, true, physics, {"id": "blaze_red", "model_path": "res://assets/models/characters/athlete_yuna.glb"}, rk_def)
	u_dbl_mate.setup(11, 0, 1, false, physics, {"id": "striker_blue", "model_path": "res://assets/models/characters/athlete_kai.glb"}, rk_def)
	u_dbl_me.configure_match_visuals(true, true, true)
	u_dbl_mate.configure_match_visuals(true, false, true)
	_assert(u_dbl_me._local_marker != null and u_dbl_me._local_marker.visible and (not u_dbl_mate._local_marker.visible), "2v2 shows floating golden local marker ONLY on local player")
	_assert(absf(u_dbl_me._char_scale_mult - PlayerUnit.DOUBLES_CHAR_SCALE_MULT) < 0.001 and u_dbl_me._sel_ring_mat.albedo_color.r > 0.9, "2v2 scales chibi to 0.86x and highlights local player with bright gold ring")
	# Verify 2v2 AI partner dynamically drops back when human rushes the net!
	var bot_2v2 := BotInputProvider.new("normal")
	var r_dform := MatchRules.new(doubles, physics)
	r_dform.phase = MatchRules.Phase.RALLY
	r_dform.last_hitter_team = 0
	u_dbl_me.reset_to(Vector3(1.5, 0.0, 2.0))
	u_dbl_mate.reset_to(Vector3(-1.2, 0.0, 3.6))
	var cover_back := bot_2v2._get_defend_stance(u_dbl_mate, [u_dbl_me, u_dbl_mate], Vector3(-1.85, 0.0, 3.85), [], doubles, r_dform)
	_assert(cover_back.z > 4.6 and cover_back.x < 0.0, "2v2 AI partner drops to rear cover opposite human when human rushes net (cover=%s)" % str(cover_back))
	u_dbl_me.reset_to(Vector3(-1.8, 0.0, 5.2))
	var cover_front := bot_2v2._get_defend_stance(u_dbl_mate, [u_dbl_me, u_dbl_mate], Vector3(1.85, 0.0, 3.85), [], doubles, r_dform)
	_assert(cover_front.z < 2.8 and cover_front.x > 0.0, "2v2 AI partner steps up to net cover opposite human when human attacks from deep (cover=%s)" % str(cover_front))
	u_dbl_me.queue_free()
	u_dbl_mate.queue_free()

	u_test.queue_free()
	sh_test.queue_free()
	print("[BadmintonSimTests] Deep Physics Matrix Verified: %d skill casts + %d live serves!" % [skill_pass_count, serve_cases])

	if _failures == 0:
		print("[BadmintonSimTests] ALL BWF RULES, NET PHYSICS, SKILLS & SIM TESTS PASSED")
		quit(0)
	else:
		printerr("[BadmintonSimTests] FAILED: %d" % _failures)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("[FAIL] %s" % msg)
