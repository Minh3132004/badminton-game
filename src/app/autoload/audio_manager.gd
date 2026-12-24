extends Node

const POOL_SIZE: int = 10
const BUS_SFX := &"SFX"
const BUS_CROWD := &"Crowd"
const BUS_VOICE := &"Voice"

signal commentator_line_started(speaker: String, is_female: bool, subtitle: String, hype: bool, duration: float)

# Full Dual-Caster Broadcast Script Catalog:
# Every category has multiple energetic, natural Vietnamese variants across BLV Nam Minh & BLV Hoai My.
const BLV_POOLS: Dictionary = {
	&"start": [
		{"id": &"blv_start_1", "f": false, "hype": true, "text": "Khán đài đang nóng hừng hực rồi anh em ơi! Trận đại chiến chính thức bắt đầu!"},
		{"id": &"blv_start_2", "f": true, "hype": false, "text": "Chào mừng quý vị tới nhà thi đấu! Hai tay vợt đang cực kỳ sung sức, hứa hẹn màn đôi công mãn nhãn!"},
		{"id": &"blv_start_3", "f": false, "hype": false, "text": "Cả hai đều muốn đánh phủ đầu ngay từ pha giao cầu đầu tiên! Lên nào!"},
	],
	&"final": [
		{"id": &"blv_final_1", "f": false, "hype": true, "text": "Trận chung kết trong mơ đã tới! Chỉ còn một bước nữa để chạm tay vào cúp vô địch!"},
		{"id": &"blv_final_2", "f": true, "hype": true, "text": "Không khí chung kết nghẹt thở quá anh ơi! Áp lực đè nặng lên từng đường cầu rồi!"},
	],
	&"ace": [
		{"id": &"blv_ace_1", "f": false, "hype": true, "text": "CHẾT ĐỨNG RỒI!! Cú giao cầu quá hiểm, đối thủ chẳng kịp nhúc nhích luôn!"},
		{"id": &"blv_ace_2", "f": true, "hype": true, "text": "Ái chà! Giao một quả ăn điểm trực tiếp quá sắc bén anh ơi!"},
		{"id": &"blv_ace_3", "f": false, "hype": true, "text": "Quá gọn gàng! Vừa tung vợt giao cầu xong là bỏ túi ngay một điểm!"},
	],
	&"smash": [
		{"id": &"blv_smash_1", "f": false, "hype": true, "text": "BÙM!! Quả đập cháy sân, cắm thẳng xuống vạch biên!"},
		{"id": &"blv_smash_2", "f": true, "hype": true, "text": "Ối giời ơi! Lực cổ tay kinh khủng thật, cầu đi như đạn bắn vậy!"},
		{"id": &"blv_smash_3", "f": false, "hype": true, "text": "Đập quá gắt! Không cho đối thủ một giây nào để thở luôn!"},
		{"id": &"blv_smash_4", "f": true, "hype": false, "text": "Cú vung vợt gọn lỏn mà uy lực thế này thì ai mà đỡ nổi anh ơi!"},
		{"id": &"blv_smash_5", "f": false, "hype": true, "text": "Bật nhảy cực kỳ thanh thoát! Đập chéo sân thẳng vào góc chết!"},
	],
	&"smash_400": [
		{"id": &"blv_400_1", "f": false, "hype": true, "text": "TRỜI ĐẤT ƠI!! Trên 400 km/h! Xé rách không khí luôn rồi!"},
		{"id": &"blv_400_2", "f": true, "hype": true, "text": "Kinh hoàng thật sự! Quả cầu bay nhanh đến mức mắt thường không kịp nhìn!"},
		{"id": &"blv_400_3", "f": false, "hype": true, "text": "SIÊU THANH RỒI ANH EM ƠI!! Một cú nã đại bác rung chuyển cả nhà thi đấu!"},
	],
	&"drop": [
		{"id": &"blv_drop_1", "f": false, "hype": false, "text": "Úi giời ơi! Bỏ nhỏ sát sạt mép lưới, ngọt như mía lùi luôn!"},
		{"id": &"blv_drop_2", "f": true, "hype": false, "text": "Cổ tay dẻo thật sự! Gạt nhẹ một cái là đối thủ chới với ngay!"},
		{"id": &"blv_drop_3", "f": false, "hype": false, "text": "Rất quái! Giả vờ đập mạnh rồi cắt nhỏ cực kỳ tinh tế!"},
	],
	&"net_kill": [
		{"id": &"blv_netkill_1", "f": false, "hype": true, "text": "CHỤP GỌN TRÊN LƯỚI!! Rình sẵn rồi vả một phát hết đường về!"},
		{"id": &"blv_netkill_2", "f": true, "hype": true, "text": "Sát thủ trên lưới là đây chứ đâu! Phản xạ quá sắc bén!"},
		{"id": &"blv_netkill_3", "f": false, "hype": true, "text": "Hở lưới một tẹo thôi là trả giá ngay lập tức! Quá lạnh lùng!"},
	],
	&"rally": [
		{"id": &"blv_rally_1", "f": false, "hype": true, "text": "RẤT GẮT!! Hai bên ăn miếng trả miếng điên cuồng, không ai chịu nhường ai!"},
		{"id": &"blv_rally_2", "f": true, "hype": true, "text": "Ôi trời ơi bền sức thật sự! Khán đài đang nín thở theo từng đường cầu!"},
		{"id": &"blv_rally_3", "f": false, "hype": true, "text": "Căng như dây đàn luôn rồi! Pha giằng co đẳng cấp quốc tế!"},
		{"id": &"blv_rally_4", "f": true, "hype": true, "text": "Chạy khắp mặt sân mà vẫn cứu được hết! Quá lì lợm anh ơi!"},
	],
	&"cord": [
		{"id": &"blv_cord_1", "f": false, "hype": false, "text": "Ái chà! Cầu leo dây lưới rồi lăn tọt sang sân kia, quá đỏ luôn!"},
		{"id": &"blv_cord_2", "f": true, "hype": false, "text": "Cú chạm mép lưới đầy duyên nợ! Đối thủ chỉ biết cười trừ thôi!"},
		{"id": &"blv_cord_3", "f": false, "hype": false, "text": "Ui may thế! Mép lưới vừa tặng miễn phí một pha cầu không thể đỡ!"},
	],
	&"out": [
		{"id": &"blv_out_1", "f": false, "hype": false, "text": "Ôi tiếc thế! Dư đúng một sợi tóc ra ngoài vạch vôi!"},
		{"id": &"blv_out_2", "f": true, "hype": false, "text": "Lực hơi mạnh tay một tẹo, cầu bay lố biên mất rồi!"},
		{"id": &"blv_out_3", "f": false, "hype": false, "text": "Chệch khung một chút xíu thôi, suýt nữa thì thành siêu phẩm!"},
	],
	&"miss": [
		{"id": &"blv_miss_1", "f": true, "hype": false, "text": "Rúc lưới rồi! Pha xử lý hơi vội vàng một chút!"},
		{"id": &"blv_miss_2", "f": false, "hype": false, "text": "Ấy dà, thiếu đúng một tẹo độ cao để qua lưới!"},
		{"id": &"blv_miss_3", "f": true, "hype": false, "text": "Cầu mắc lưới mất rồi! Áp lực đang khiến tay vợt hơi nóng vội!"},
	],
	&"sk_pow": [
		{"id": &"blv_sk_pow_1", "f": false, "hype": true, "text": "BÙNG NỔ RỒI!! Tuyệt kỹ tung ra, mặt sân như muốn nứt toác!"},
		{"id": &"blv_sk_pow_2", "f": true, "hype": true, "text": "Cẩn thận! Luồng uy lực kinh thiên động địa đang ập tới rồi anh ơi!"},
		{"id": &"blv_sk_pow_3", "f": false, "hype": true, "text": "Ra chiêu cực gắt! Không biết đối thủ xoay sở kiểu gì đây!"},
	],
	&"sk_od": [
		{"id": &"blv_sk_od_1", "f": false, "hype": true, "text": "BIẾN HÌNH RỒI!! Long Thần giác tỉnh, tốc độ và sức mạnh tăng vọt luôn!"},
		{"id": &"blv_sk_od_2", "f": true, "hype": true, "text": "Ôi trời ơi khí thế ngùn ngụt! Đối thủ coi chừng cơn bão sấm sét này!"},
	],
	&"sk_blink": [
		{"id": &"blv_sk_blink", "f": false, "hype": true, "text": "DỊCH CHUYỂN TỨC THỜI!! Tốc biến xuyên cả sân cứu quả cầu không tưởng!"},
	],
	&"sk_clone": [
		{"id": &"blv_sk_clone", "f": true, "hype": true, "text": "TRỜI ƠI ẢO QUÁ ANH ƠI!! 3 quả cầu bay cùng lúc về 3 góc sân, đỡ kiểu gì đây?!"},
	],
	&"sk_portal": [
		{"id": &"blv_sk_portal", "f": false, "hype": true, "text": "CỔNG KHÔNG GIAN!! Quả cầu vừa chui vào hố đen rồi rơi thẳng từ trên trời xuống!"},
	],
	&"sk_domain": [
		{"id": &"blv_sk_domain", "f": true, "hype": true, "text": "KHỐNG CHẾ TOÀN SÂN!! Tuyệt kỹ quá dị, đối thủ gần như bị khóa cứng!"},
	],
	&"sk_phoenix": [
		{"id": &"blv_sk_phoenix", "f": false, "hype": true, "text": "PHƯỢNG HOÀNG TUNG CÁNH!! Cứu quả cầu ngay sát mặt đất, thần kỳ không thể tin nổi!"},
	],
	&"sk_vampire": [
		{"id": &"blv_sk_vampire", "f": true, "hype": true, "text": "HÚT THẲNG NỘI NĂNG ĐỐI THỦ!! Một nước cờ quá cao tay và hiểm độc!"},
	],
	&"clash": [
		{"id": &"blv_clash_1", "f": false, "hype": true, "text": "VA CHẠM THẾ KỶ!! Hai tuyệt kỹ đâm sầm vào nhau tóe lửa giữa không trung!"},
		{"id": &"blv_clash_2", "f": true, "hype": true, "text": "PHẢN TUYỆT KỸ ĐỈNH CAO!! Ăn miếng trả miếng không ai chịu lùi nửa bước!"},
	],
	&"clutch": [
		{"id": &"blv_clutch_1", "f": false, "hype": true, "text": "CÒN CỨU ĐƯỢC!! Phản xạ siêu nhân là có thật anh em ơi!"},
		{"id": &"blv_clutch_2", "f": true, "hype": true, "text": "KHÔNG THỂ TIN VÀO MẮT MÌNH!! Đỡ gọn cả tuyệt kỹ rồi bật lại ngay lập tức!"},
		{"id": &"blv_clutch_3", "f": false, "hype": true, "text": "Bản lĩnh quá lì lợm! Tưởng ăn điểm chắc rồi mà vẫn bị hóa giải!"},
	],
	&"deuce": [
		{"id": &"blv_deuce_1", "f": false, "hype": true, "text": "HÒA NHAU RỒI!! Điểm cân bằng nghẹt thở, tim đập thình thịch luôn!"},
		{"id": &"blv_deuce_2", "f": true, "hype": true, "text": "Quá kịch tính! Bây giờ bản lĩnh tâm lý sẽ quyết định tất cả!"},
	],
	&"set_point": [
		{"id": &"blv_setpt_1", "f": false, "hype": true, "text": "SET POINT RỒI!! Chỉ còn đúng 1 điểm nữa để khép lại ván đấu này!"},
		{"id": &"blv_setpt_2", "f": true, "hype": true, "text": "Cơ hội vàng để kết thúc sét đấu! Liệu có chớp lấy được không đây?!"},
	],
	&"match_point": [
		{"id": &"blv_matchpt_1", "f": false, "hype": true, "text": "MATCH POINT!! Một điểm nữa thôi là vinh quang gọi tên!"},
		{"id": &"blv_matchpt_2", "f": true, "hype": true, "text": "Khoảnh khắc cân não nhất cả trận đấu! Cả nhà thi đấu đang đứng bật dậy rồi!"},
	],
	&"set_win": [
		{"id": &"blv_setwin_1", "f": false, "hype": true, "text": "Và sét đấu khép lại quá thuyết phục! Màn trình diễn thực sự áp đảo!"},
		{"id": &"blv_setwin_2", "f": true, "hype": true, "text": "Tuyệt vời! Thắng gọn gàng sét đấu này, lợi thế tinh thần đang lên rất cao!"},
	],
	&"match_win": [
		{"id": &"blv_win_1", "f": false, "hype": true, "text": "HẾT GIỜ!! Chiến thắng ngoạn mục trong tiếng hò reo vỡ òa của khán đài!"},
		{"id": &"blv_win_2", "f": true, "hype": true, "text": "Xứng đáng quá anh ơi! Một trận đấu đỉnh cao từ đầu đến cuối, nhà vô địch đích thực!"},
		{"id": &"blv_win_3", "f": false, "hype": true, "text": "Thật sự mãn nhãn! Chiến thắng đầy cảm xúc và bản lĩnh!"},
	],
	&"replay": [
		{"id": &"blv_rep_1", "f": true, "hype": false, "text": "Nhìn lại pha này mới thấy hết độ ảo diệu của cổ tay! Quá đẳng cấp!"},
		{"id": &"blv_rep_2", "f": false, "hype": false, "text": "Đúng là siêu phẩm để đời! Quỹ đạo cầu đi gắt thật sự!"},
		{"id": &"blv_rep_3", "f": true, "hype": false, "text": "Ôi trời ơi, chậm lại mới thấy cú vung vợt nhanh và gọn đến mức nào!"},
		{"id": &"blv_rep_4", "f": false, "hype": false, "text": "Không còn gì để chê! Góc máy này tôn trọn vẹn khoảnh khắc xuất thần!"},
	],
}

const UMPIRE_VOICE_KEYS: Array[String] = [
	"ump_love_all", "ump_service_over", "ump_out", "ump_fault_net",
	"ump_fault_short", "ump_fault_box", "ump_fault_under",
	"ump_deuce", "ump_set_point", "ump_match_point", "ump_game_set", "ump_game_match",
]

const LAZY_SFX_PATHS: Dictionary = {
	&"skill_charge": "res://assets/audio/sfx/skill_charge_surge.wav",
	&"skill_solar_meteor": "res://assets/audio/sfx/skill_impact_meteor.wav",
	&"skill_aero_cyclone": "res://assets/audio/sfx/skill_impact_cyclone.wav",
	&"skill_phantom_mirage": "res://assets/audio/sfx/skill_impact_mirage.wav",
	&"skill_phantom_brake": "res://assets/audio/sfx/skill_phantom_brake.wav",
	&"skill_dragon_thunder": "res://assets/audio/sfx/skill_impact_thunder.wav",
	&"skill_glacier_freeze": "res://assets/audio/sfx/skill_impact_glacier.wav",
	&"skill_plasma_zigzag": "res://assets/audio/sfx/skill_impact_plasma.wav",
	&"skill_plasma_flip": "res://assets/audio/sfx/skill_plasma_flip.wav",
	&"skill_sakura_tempest": "res://assets/audio/sfx/skill_impact_sakura.wav",
	&"skill_venom_cobra": "res://assets/audio/sfx/skill_impact_viper.wav",
	&"skill_gravity_nova": "res://assets/audio/sfx/skill_impact_nova.wav",
	&"skill_imperial_phoenix": "res://assets/audio/sfx/skill_impact_phoenix.wav",
	&"clutch_counter": "res://assets/audio/sfx/clutch_counter.wav",
	&"christmas_chime": "res://assets/audio/sfx/christmas_chime.wav",
	&"crowd_win_set": "res://assets/audio/sfx/crowd_cheer_real.ogg",
	&"crowd_win_match": "res://assets/audio/sfx/crowd_hurray_real.ogg",
	&"crowd_win_applause": "res://assets/audio/sfx/crowd_win_real.ogg",
}

var _streams: Dictionary = {}
var _voices: Dictionary = {}
var _voice_paths: Dictionary = {}
var _threaded_audio_req: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _skill_player_a: AudioStreamPlayer
var _skill_player_b: AudioStreamPlayer
var _umpire_player: AudioStreamPlayer
var _blv_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
var _crowd_cheer_player: AudioStreamPlayer
var _cheer_tween: Tween
var _duck_tween: Tween
var _blv_queue_timer: Timer
var _queued_blv: Dictionary = {}
var _shuffle_bags: Dictionary = {}
var _recent_voice_ids: Array[StringName] = []
var _next_idx: int = 0
var _blv_cur_priority: int = 0
var _blv_last_msec: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_setup_audio_buses()
	apply_volumes()

	# Core low-latency racket, athletic & UI SFX preloaded once at startup;
	# Hero Ultimate SFX + 77 Umpire/BLV voices are lazy-loaded on first play and cached (cuts cold startup RAM & stall!).
	_load_sfx(&"clear", "res://assets/audio/sfx/racket_clear.wav")
	_load_sfx(&"clear_2", "res://assets/audio/sfx/racket_clear_2.wav")
	_load_sfx(&"drop", "res://assets/audio/sfx/racket_drop.wav")
	_load_sfx(&"smash", "res://assets/audio/sfx/racket_smash.wav")
	_load_sfx(&"jump_smash", "res://assets/audio/sfx/racket_jump_smash.wav")
	_load_sfx(&"drive", "res://assets/audio/sfx/racket_clear_2.wav")
	_load_sfx(&"net", "res://assets/audio/sfx/net_clip.wav")
	_load_sfx(&"serve", "res://assets/audio/sfx/whistle_serve.wav")
	_load_sfx(&"point", "res://assets/audio/sfx/whistle_point.wav")
	_load_sfx(&"click", "res://assets/audio/sfx/ui_click.wav")
	_load_sfx(&"skill_ready", "res://assets/audio/sfx/skill_ready_chime.wav")
	_load_sfx(&"perfect_hit", "res://assets/audio/sfx/perfect_hit.wav")
	_load_sfx(&"jump_whoosh", "res://assets/audio/sfx/jump_whoosh.wav")
	_load_sfx(&"dash_step", "res://assets/audio/sfx/dash_step.wav")
	_load_sfx(&"emote_pop", "res://assets/audio/sfx/emote_pop.wav")
	_load_sfx(&"online_join", "res://assets/audio/sfx/online_join.wav")

	# Live arena crowd ambience (looping Vorbis saves >1.5 MB vs PCM WAV!)
	_load_sfx(&"crowd_ambience", "res://assets/audio/sfx/crowd_ambience.ogg")
	if _streams.has(&"crowd_ambience") and _streams[&"crowd_ambience"] is AudioStreamOggVorbis:
		(_streams[&"crowd_ambience"] as AudioStreamOggVorbis).loop = true

	# Index paths for 12 BWF Umpire Voices + 65 Dual-Caster Vietnamese Sports Voices (lazy-loaded on first playback!)
	for uk: String in UMPIRE_VOICE_KEYS:
		_voice_paths[StringName(uk)] = "res://assets/audio/voices/%s.ogg" % uk
	for pool_key: StringName in BLV_POOLS.keys():
		var arr: Array = BLV_POOLS[pool_key]
		for entry in arr:
			var d := entry as Dictionary
			var vid: StringName = d["id"]
			_voice_paths[vid] = "res://assets/audio/voices/%s.ogg" % String(vid)

	for i: int in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		p.bus = BUS_SFX
		add_child(p)
		_pool.append(p)

	_skill_player_a = AudioStreamPlayer.new()
	_skill_player_a.name = "SkillChargePlayer"
	_skill_player_a.bus = BUS_SFX
	add_child(_skill_player_a)

	_skill_player_b = AudioStreamPlayer.new()
	_skill_player_b.name = "SkillImpactPlayer"
	_skill_player_b.bus = BUS_SFX
	add_child(_skill_player_b)

	_umpire_player = AudioStreamPlayer.new()
	_umpire_player.name = "UmpireVoicePlayer"
	_umpire_player.bus = BUS_VOICE
	_umpire_player.finished.connect(_on_umpire_voice_finished)
	add_child(_umpire_player)

	_blv_player = AudioStreamPlayer.new()
	_blv_player.name = "CommentatorVoicePlayer"
	_blv_player.bus = BUS_VOICE
	add_child(_blv_player)

	_blv_queue_timer = Timer.new()
	_blv_queue_timer.name = "BlvQueueTimer"
	_blv_queue_timer.one_shot = true
	_blv_queue_timer.ignore_time_scale = true
	_blv_queue_timer.timeout.connect(_flush_queued_blv)
	add_child(_blv_queue_timer)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "CrowdAmbiencePlayer"
	_ambience_player.bus = BUS_CROWD
	_ambience_player.volume_db = -14.0
	add_child(_ambience_player)

	_crowd_cheer_player = AudioStreamPlayer.new()
	_crowd_cheer_player.name = "CrowdCheerPlayer"
	_crowd_cheer_player.bus = BUS_CROWD
	add_child(_crowd_cheer_player)

	UserSettings.settings_changed.connect(apply_volumes)
	GameBus.net_clipped.connect(func(_pos: Vector3) -> void: play(&"net", -4.5, _rng.randf_range(0.96, 1.05)))
	GameBus.serve_ready.connect(func() -> void: play(&"serve", -10.0, 1.0))
	GameBus.point_scored.connect(func(_w: int, _r: String) -> void: play(&"point", -9.0, 1.0))
	GameBus.ui_clicked.connect(func() -> void: play(&"click", -8.0, 1.0))


func _exit_tree() -> void:
	if _cheer_tween != null:
		_cheer_tween.kill()
		_cheer_tween = null
	if _duck_tween != null:
		_duck_tween.kill()
		_duck_tween = null
	if _blv_queue_timer != null:
		_blv_queue_timer.stop()
	_queued_blv.clear()
	for p: AudioStreamPlayer in _pool:
		if p != null:
			p.stop()
			p.stream = null
	for p: AudioStreamPlayer in [_skill_player_a, _skill_player_b, _umpire_player, _blv_player, _ambience_player, _crowd_cheer_player]:
		if p != null:
			p.stop()
			p.stream = null
	_streams.clear()
	_voices.clear()


func _setup_audio_buses() -> void:
	if AudioServer.get_bus_index(BUS_SFX) == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS_SFX)
		AudioServer.set_bus_send(idx, &"Master")
	if AudioServer.get_bus_index(BUS_CROWD) == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS_CROWD)
		AudioServer.set_bus_send(idx, &"Master")
	if AudioServer.get_bus_index(BUS_VOICE) == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS_VOICE)
		AudioServer.set_bus_send(idx, &"Master")

	var has_lim := false
	for i: int in range(AudioServer.get_bus_effect_count(0)):
		if AudioServer.get_bus_effect(0, i) is AudioEffectLimiter:
			has_lim = true
			break
	if not has_lim:
		var lim := AudioEffectLimiter.new()
		lim.ceiling_db = -1.0
		lim.threshold_db = -3.5
		lim.soft_clip_db = 1.5
		AudioServer.add_bus_effect(0, lim)


func apply_volumes() -> void:
	var master_muted := (not UserSettings.sfx_enabled) or UserSettings.master_volume <= 0.005
	AudioServer.set_bus_mute(0, master_muted)
	if not master_muted:
		AudioServer.set_bus_volume_db(0, linear_to_db(UserSettings.master_volume))

	var sfx_idx := AudioServer.get_bus_index(BUS_SFX)
	if sfx_idx >= 0:
		AudioServer.set_bus_mute(sfx_idx, UserSettings.sfx_volume <= 0.005)
		if UserSettings.sfx_volume > 0.005:
			AudioServer.set_bus_volume_db(sfx_idx, linear_to_db(UserSettings.sfx_volume))

	var cr_idx := AudioServer.get_bus_index(BUS_CROWD)
	if cr_idx >= 0:
		AudioServer.set_bus_mute(cr_idx, UserSettings.crowd_volume <= 0.005)
		if UserSettings.crowd_volume > 0.005:
			AudioServer.set_bus_volume_db(cr_idx, linear_to_db(UserSettings.crowd_volume))

	var vc_idx := AudioServer.get_bus_index(BUS_VOICE)
	if vc_idx >= 0:
		var any_voice := UserSettings.commentary_enabled or UserSettings.umpire_voice_enabled
		var v_mute := (not any_voice) or UserSettings.voice_volume <= 0.005
		AudioServer.set_bus_mute(vc_idx, v_mute)
		if not v_mute:
			AudioServer.set_bus_volume_db(vc_idx, linear_to_db(UserSettings.voice_volume))


func _req_threaded_audio(path: String) -> void:
	if path == "" or _threaded_audio_req.has(path) or DisplayServer.get_name() == "headless":
		return
	if ResourceLoader.exists(path):
		_threaded_audio_req[path] = true
		ResourceLoader.load_threaded_request(path)


func prewarm_hero_skills(skill_ids: Array[StringName]) -> void:
	# Non-blocking background preload of active match Hero Ultimates + key Umpire lines (0ms gameplay hitch!)
	for sid: StringName in skill_ids:
		var key := StringName("skill_" + String(sid))
		if LAZY_SFX_PATHS.has(key):
			_req_threaded_audio(str(LAZY_SFX_PATHS[key]))
	for common_k: StringName in [&"skill_charge", &"clutch_counter", &"crowd_win_set", &"crowd_win_match"]:
		if LAZY_SFX_PATHS.has(common_k):
			_req_threaded_audio(str(LAZY_SFX_PATHS[common_k]))
	for uk: String in ["ump_love_all", "ump_service_over", "ump_out", "ump_fault_net", "ump_set_point", "ump_match_point"]:
		if _voice_paths.has(StringName(uk)):
			_req_threaded_audio(str(_voice_paths[StringName(uk)]))


func _load_sfx(id: StringName, path: String) -> void:
	if ResourceLoader.exists(path):
		_streams[id] = load(path)


func _get_sfx(id: StringName) -> AudioStream:
	if _streams.has(id):
		return _streams[id] as AudioStream
	if LAZY_SFX_PATHS.has(id):
		var path := str(LAZY_SFX_PATHS[id])
		if ResourceLoader.exists(path):
			var status := ResourceLoader.load_threaded_get_status(path)
			var st: AudioStream = (ResourceLoader.load_threaded_get(path) if status == ResourceLoader.THREAD_LOAD_LOADED else load(path)) as AudioStream
			_streams[id] = st
			return st
		_streams[id] = null
	return null


func _get_voice(id: StringName) -> AudioStream:
	if _voices.has(id):
		return _voices[id] as AudioStream
	if _voice_paths.has(id):
		var path := str(_voice_paths[id])
		if ResourceLoader.exists(path):
			var status := ResourceLoader.load_threaded_get_status(path)
			var st: AudioStream = (ResourceLoader.load_threaded_get(path) if status == ResourceLoader.THREAD_LOAD_LOADED else load(path)) as AudioStream
			_voices[id] = st
			return st
		_voices[id] = null
	return null


func play_umpire_voice(id: StringName) -> bool:
	if not UserSettings.sfx_enabled or not UserSettings.umpire_voice_enabled or _umpire_player == null:
		return false
	var st := _get_voice(id)
	if st == null:
		return false
	if _blv_player != null and _blv_player.playing:
		_blv_player.volume_db = -9.0
	_umpire_player.stream = st
	_umpire_player.volume_db = 0.8
	_umpire_player.pitch_scale = 1.0
	_umpire_player.play()
	return true


func _draw_from_pool(pool_id: StringName) -> Dictionary:
	if not BLV_POOLS.has(pool_id):
		return {}
	var full: Array = BLV_POOLS[pool_id]
	if full.is_empty():
		return {}
	if full.size() == 1:
		return full[0] as Dictionary

	var bag: Array = _shuffle_bags.get(pool_id, [])
	if bag.is_empty():
		bag = full.duplicate()
		# Fisher-Yates shuffle + avoid immediate repeat of last played item in history!
		for i: int in range(bag.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var tmp = bag[i]
			bag[i] = bag[j]
			bag[j] = tmp
		if not _recent_voice_ids.is_empty() and bag.size() > 1:
			var last_vid := _recent_voice_ids[_recent_voice_ids.size() - 1]
			if (bag[0] as Dictionary)["id"] == last_vid:
				var first = bag.pop_front()
				bag.append(first)
	var picked := bag.pop_front() as Dictionary
	_shuffle_bags[pool_id] = bag
	return picked


func play_commentator_pool(pool_id: StringName, priority: int = 1, cooldown_ms: int = 2800, custom_prefix: String = "") -> bool:
	if not UserSettings.sfx_enabled or not UserSettings.commentary_enabled or _blv_player == null:
		return false
	var now := Time.get_ticks_msec()
	if _blv_player.playing and priority <= _blv_cur_priority:
		return false
	if not _blv_player.playing and priority < 2 and (now - _blv_last_msec) < cooldown_ms:
		return false

	var entry := _draw_from_pool(pool_id)
	if entry.is_empty():
		return false
	var vid: StringName = entry["id"]
	if not _voice_paths.has(vid) and not _voices.has(vid):
		return false
	var is_f := bool(entry.get("f", false))
	var hype := bool(entry.get("hype", false))
	var txt := str(entry.get("text", ""))
	if custom_prefix != "":
		txt = "%s %s" % [custom_prefix, txt]

	# If BWF Umpire is currently speaking over PA, queue cleanly right after!
	if _umpire_player != null and _umpire_player.playing:
		if _queued_blv.is_empty() or priority >= int(_queued_blv.get("priority", 0)):
			_queued_blv = {"id": vid, "priority": priority, "f": is_f, "text": txt, "hype": hype}
		return true

	return _start_blv_now(vid, priority, is_f, txt, hype)


func _start_blv_now(id: StringName, priority: int, is_female: bool, subtitle: String, hype: bool) -> bool:
	if _blv_player == null:
		return false
	var st := _get_voice(id)
	if st == null:
		return false
	_blv_cur_priority = priority
	_blv_last_msec = Time.get_ticks_msec()
	_recent_voice_ids.append(id)
	if _recent_voice_ids.size() > 10:
		_recent_voice_ids.pop_front()
	_blv_player.stream = st
	_blv_player.volume_db = 1.2
	_blv_player.pitch_scale = _rng.randf_range(0.985, 1.02)
	_blv_player.play()
	var speaker := "BLV HOÀI MY" if is_female else "BLV NAM MINH"
	if subtitle != "":
		commentator_line_started.emit(speaker, is_female, subtitle, hype, 4.3 if hype else 3.6)
	return true


func _on_umpire_voice_finished() -> void:
	if _blv_player != null and _blv_player.playing:
		_blv_player.volume_db = 1.2
	if not _queued_blv.is_empty() and _blv_queue_timer != null:
		_blv_queue_timer.start(0.14)


func _flush_queued_blv() -> void:
	if _queued_blv.is_empty():
		return
	if not UserSettings.sfx_enabled or not UserSettings.commentary_enabled:
		_queued_blv.clear()
		return
	var q := _queued_blv.duplicate()
	_queued_blv.clear()
	_start_blv_now(q["id"] as StringName, int(q["priority"]), bool(q["f"]), str(q["text"]), bool(q["hype"]))


func is_commentator_speaking() -> bool:
	return _blv_player != null and _blv_player.playing


func stop_voices() -> void:
	_queued_blv.clear()
	if _blv_queue_timer != null:
		_blv_queue_timer.stop()
	if _umpire_player != null and _umpire_player.playing:
		_umpire_player.stop()
	if _blv_player != null and _blv_player.playing:
		_blv_player.stop()
	_blv_cur_priority = 0


func set_crowd_ambience(active: bool) -> void:
	if _ambience_player == null:
		return
	if not active or not _streams.has(&"crowd_ambience"):
		if _ambience_player.playing:
			_ambience_player.stop()
		stop_crowd_reactions()
		return
	var st = _streams[&"crowd_ambience"]
	if _ambience_player.stream != st:
		_ambience_player.stream = st
	_ambience_player.volume_db = -14.0
	if not _ambience_player.playing:
		_ambience_player.play()


func set_cinematic_duck(active: bool) -> void:
	if _ambience_player == null:
		return
	if _duck_tween != null:
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.set_ignore_time_scale(true)
	_duck_tween.tween_property(_ambience_player, "volume_db", -24.0 if active else -14.0, 0.14 if active else 0.35)


func stop_crowd_reactions() -> void:
	if _cheer_tween != null:
		_cheer_tween.kill()
		_cheer_tween = null
	if _crowd_cheer_player != null and _crowd_cheer_player.playing:
		_crowd_cheer_player.stop()


func play_racket_hit(shot_kind: StringName, is_jump_smash: bool, is_perfect: bool = false) -> void:
	play_shot(shot_kind, is_jump_smash, is_perfect)


func play_shot(shot_kind: StringName, is_jump_smash: bool, is_perfect: bool = false) -> void:
	if not UserSettings.sfx_enabled:
		return
	if shot_kind == &"smash":
		if is_jump_smash:
			play(&"jump_smash", -0.8, _rng.randf_range(0.98, 1.04))
		else:
			play(&"smash", -1.8, _rng.randf_range(0.97, 1.04))
	elif shot_kind == &"drop":
		play(&"drop", -5.0, _rng.randf_range(0.96, 1.05))
	else:
		var cid: StringName = &"clear_2" if (_streams.has(&"clear_2") and _rng.randf() < 0.5) else &"clear"
		play(cid, -3.2, _rng.randf_range(0.96, 1.05))
	if is_perfect and _streams.has(&"perfect_hit"):
		play(&"perfect_hit", -3.0, _rng.randf_range(0.98, 1.04))


func play_jump(smash_window: bool = false) -> void:
	if not UserSettings.sfx_enabled:
		return
	if _streams.has(&"jump_whoosh"):
		play(&"jump_whoosh", -3.5 if smash_window else -6.0, 1.08 if smash_window else 0.96)


func play_dash() -> void:
	if not UserSettings.sfx_enabled:
		return
	if _streams.has(&"dash_step"):
		play(&"dash_step", -3.2, _rng.randf_range(0.95, 1.08))


func play_skill_ready() -> void:
	if not UserSettings.sfx_enabled:
		return
	if _streams.has(&"skill_ready"):
		play(&"skill_ready", -2.5, 1.0)


func play_clutch_counter() -> void:
	if not UserSettings.sfx_enabled:
		return
	play(&"clutch_counter", -1.0, 1.0)


func play_phantom_brake() -> void:
	if not UserSettings.sfx_enabled:
		return
	play(&"skill_phantom_brake", -1.2, 1.0)


func play_plasma_flip() -> void:
	if not UserSettings.sfx_enabled:
		return
	play(&"skill_plasma_flip", -1.0, 1.0)


func play_emote() -> void:
	if not UserSettings.sfx_enabled:
		return
	play(&"emote_pop", -4.5, _rng.randf_range(0.95, 1.08))


func play_online_join() -> void:
	if not UserSettings.sfx_enabled:
		return
	play(&"online_join", -3.0, 1.0)


func play_christmas_chime() -> void:
	if not UserSettings.sfx_enabled:
		return
	play(&"christmas_chime", -5.5, 1.0)


func play_skill_charge() -> void:
	if not UserSettings.sfx_enabled or _skill_player_a == null:
		return
	set_cinematic_duck(true)
	var st := _get_sfx(&"skill_charge")
	if st != null:
		_skill_player_a.stream = st
		_skill_player_a.volume_db = 1.0
		_skill_player_a.pitch_scale = 1.0
		_skill_player_a.play()


func play_skill_impact(skill_id: StringName = &"solar_meteor") -> void:
	if not UserSettings.sfx_enabled or _skill_player_b == null:
		return
	var sid := StringName("skill_" + String(skill_id))
	var st := _get_sfx(sid)
	if st == null:
		st = _get_sfx(&"skill_solar_meteor")
	if st != null:
		_skill_player_b.stream = st
		_skill_player_b.volume_db = 1.8
		_skill_player_b.pitch_scale = 1.0
		_skill_player_b.play()
	play(&"jump_smash", -1.5, 1.02)


func play_victory_cheer(is_match_win: bool) -> void:
	if not UserSettings.sfx_enabled or _crowd_cheer_player == null:
		return
	var id: StringName = &"crowd_win_match" if is_match_win else &"crowd_win_set"
	var st := _get_sfx(id)
	if st == null:
		st = _get_sfx(&"crowd_win_applause")
	if st == null:
		return
	if _cheer_tween != null:
		_cheer_tween.kill()
	_crowd_cheer_player.stream = st
	_crowd_cheer_player.volume_db = -5.0 if is_match_win else -7.5
	_crowd_cheer_player.pitch_scale = 1.0
	_crowd_cheer_player.play()
	_cheer_tween = create_tween()
	_cheer_tween.set_ignore_time_scale(true)
	_cheer_tween.tween_interval(3.0 if is_match_win else 2.2)
	_cheer_tween.tween_property(_crowd_cheer_player, "volume_db", -42.0, 0.9)
	_cheer_tween.tween_callback(_crowd_cheer_player.stop)


func play(id: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not UserSettings.sfx_enabled or _pool.is_empty():
		return
	var st := _get_sfx(id)
	if st == null:
		return
	var p := _pool[_next_idx]
	_next_idx = (_next_idx + 1) % _pool.size()
	p.stream = st
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
