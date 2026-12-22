class_name AudioDirector
extends Node3D
# Звуковая экосистема EVOLAND: шины Master/Ambience/Nature/Weather/SFX/
# Civilization/Animals/Music, пул SFX, слои окружения по биому/погоде/времени
# суток/сезону, пространственный 3D-звук поселений и животных (ограниченный пул).

const AUDIO_ROOT: String = "res://assets/audio/"
const VOICES: int = 12
const MAX_3D_VOICES: int = 14
const BUSES: Array[String] = ["Ambience", "Nature", "Weather", "SFX", "Civilization", "Animals", "Music"]
const SFX_PATHS := {
	&"click": "ui_click.wav",
	&"pickup": "pickup.wav",
	&"coin": "coin.wav",
	&"step_grass": "step_grass.wav",
	&"step_stone": "step_stone.wav",
	&"swing": "sword_swing.wav",
	&"hit_flesh": "hit_flesh.wav",
	&"hit_wood": "hit_wood.wav",
	&"jump": "jump.wav",
	&"land": "land.wav",
	&"growl": "growl.wav",
	&"talk": "talk.wav",
	&"quest": "quest_done.wav",
	&"thunder": "thunder.wav",
	&"hammer": "hammer.wav",
	&"saw": "saw.wav",
	&"bell": "bell.wav",
	&"wolf_howl": "wolf_howl.wav",
	&"deer_call": "deer_call.wav",
	&"owl_hoot": "owl_hoot.wav",
	&"eagle_cry": "eagle_cry.wav",
}
const LOOP_PATHS := {
	&"wind": ["wind_loop.wav", "Ambience"],
	&"water": ["water_loop.wav", "Ambience"],
	&"birds": ["birds_loop.wav", "Nature"],
	&"insects": ["insects_loop.wav", "Nature"],
	&"forest": ["forest_loop.wav", "Nature"],
	&"frogs": ["frogs_loop.wav", "Animals"],
	&"rain": ["rain_loop.wav", "Weather"],
	&"storm": ["storm_loop.wav", "Weather"],
	&"snow_wind": ["snow_wind_loop.wav", "Weather"],
	&"fire": ["fire_loop.wav", "Civilization"],
	&"forge": ["forge_loop.wav", "Civilization"],
	&"crowd": ["crowd_loop.wav", "Civilization"],
}

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _loops: Dictionary = {}
var _ambient: AudioStreamPlayer = null
var _water: AudioStreamPlayer = null
var _music: AudioStreamPlayer = null
var _voices_3d: Array[AudioStreamPlayer3D] = []
var _next_3d: int = 0
var _focus: Vector3 = Vector3.ZERO
var _settlements: Array[Vector3] = []
var _social_timer: float = 3.0
var _nature_timer: float = 6.0
var _rng_state: int = 90210
var _civilization_near: float = 0.0
var _env_timer: float = 0.0
var _env_args: Dictionary = {}
var _music_target: float = -18.0


static func ensure_buses() -> void:
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, &"Master")


func _ready() -> void:
	ensure_buses()
	for id in SFX_PATHS.keys():
		_streams[id] = _load_stream(str(SFX_PATHS[id]))
	for i in range(VOICES):
		var player := AudioStreamPlayer.new()
		player.name = "Sfx%d" % i
		player.bus = &"SFX"
		add_child(player)
		_players.append(player)
	for id in LOOP_PATHS.keys():
		var info: Array = LOOP_PATHS[id]
		var player := _make_loop(str(info[0]), str(info[1]))
		if player != null:
			_loops[id] = {"player": player, "target": -80.0}
	_ambient = _loop_player(&"wind")
	_water = _loop_player(&"water")
	_music = _make_loop("music_world.wav", "Music")
	if _music != null:
		_music.volume_db = -80.0
		_music_target = -10.0
	# Стартовые цели окружения (тихий день).
	_apply_targets({
		&"wind": -24.0, &"water": -32.0, &"birds": -22.0, &"forest": -80.0,
		&"insects": -80.0, &"frogs": -80.0, &"rain": -80.0, &"storm": -80.0,
		&"snow_wind": -80.0, &"fire": -80.0, &"forge": -80.0, &"crowd": -80.0,
	})


func _load_stream(file_name: String) -> AudioStream:
	var path: String = AUDIO_ROOT + file_name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as AudioStream


func _make_loop(file_name: String, bus: String) -> AudioStreamPlayer:
	var stream: AudioStream = _load_stream(file_name)
	if stream == null:
		return null
	var player := AudioStreamPlayer.new()
	player.name = "Loop_%s" % file_name.get_basename()
	player.stream = stream
	player.bus = StringName(bus)
	player.volume_db = -80.0
	add_child(player)
	player.finished.connect(func() -> void: player.play())
	return player


func _loop_player(id: StringName) -> AudioStreamPlayer:
	if _loops.has(id):
		return _loops[id]["player"]
	return null


func _apply_targets(targets: Dictionary) -> void:
	for id in targets.keys():
		if _loops.has(id):
			_loops[id]["target"] = float(targets[id])


func play(id: StringName, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	var stream: AudioStream = _streams.get(id, null)
	if stream == null or _players.is_empty():
		return
	var player: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = stream
	player.bus = &"SFX"
	player.volume_db = volume_db
	player.pitch_scale = clampf(pitch, 0.5, 2.0)
	player.play()


func play_3d(id: StringName, pos: Vector3, volume_db: float = -6.0, pitch: float = 1.0,
		bus: String = "SFX", max_distance: float = 70.0) -> void:
	var stream: AudioStream = _streams.get(id, null)
	if stream == null:
		return
	if _voices_3d.is_empty() or _voices_3d.size() < MAX_3D_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "Voice3D_%d" % _voices_3d.size()
		voice.unit_size = 14.0
		voice.max_distance = max_distance
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(voice)
		_voices_3d.append(voice)
	# Ищем свободный голос; если все заняты — переиспользуем по кругу.
	var voice: AudioStreamPlayer3D = null
	for i in range(_voices_3d.size()):
		var idx: int = (_next_3d + i) % _voices_3d.size()
		if not _voices_3d[idx].playing:
			voice = _voices_3d[idx]
			_next_3d = (idx + 1) % _voices_3d.size()
			break
	if voice == null:
		voice = _voices_3d[_next_3d]
		_next_3d = (_next_3d + 1) % _voices_3d.size()
	voice.stream = stream
	voice.bus = StringName(bus)
	voice.global_position = pos
	voice.volume_db = volume_db
	voice.pitch_scale = clampf(pitch, 0.5, 2.0)
	voice.max_distance = max_distance
	voice.play()


func set_hero_mode(active: bool) -> void:
	_music_target = -11.0 if active else -17.0
	if _music != null:
		_music.pitch_scale = 1.04 if active else 1.0


func set_focus(pos: Vector3) -> void:
	_focus = pos


func set_settlement_positions(positions: Array) -> void:
	_settlements.clear()
	for p in positions:
		if p is Vector3:
			_settlements.append(p)


func set_environment(biome: int, season: int, weather_kind: StringName,
		night: float, precipitation: float, wind: float) -> void:
	# Пересчёт целей слоёв; плавность обеспечивает _process.
	_env_args = {
		"biome": biome, "season": season, "kind": weather_kind,
		"night": night, "precip": precipitation, "wind": wind,
	}
	_env_timer = 0.0
	_recompute_environment()


func _recompute_environment() -> void:
	if _env_args.is_empty():
		return
	var biome: int = int(_env_args["biome"])
	var season: int = int(_env_args["season"])
	var kind: StringName = _env_args["kind"]
	var night: float = float(_env_args["night"])
	var precip: float = float(_env_args["precip"])
	var wind: float = float(_env_args["wind"])
	var targets := {
		&"wind": -23.0 + wind * 7.0, &"water": -32.0,
		&"forest": -80.0, &"birds": -80.0, &"insects": -80.0, &"frogs": -80.0,
		&"rain": -80.0, &"storm": -80.0, &"snow_wind": -80.0,
		&"fire": -80.0, &"forge": -80.0, &"crowd": -80.0,
	}
	if biome == MacroWorld.FOREST:
		targets[&"forest"] = -19.0
	if night < 0.55 and (biome == MacroWorld.FOREST or biome == MacroWorld.PLAINS
			or biome == MacroWorld.BEACH or biome == MacroWorld.MOUNTAINS):
		targets[&"birds"] = -20.0 - night * 6.0
	if night < 0.45 and (season == 0 or season == 1) \
			and (biome == MacroWorld.PLAINS or biome == MacroWorld.FOREST):
		targets[&"insects"] = -23.0
	if (season == 0 or season == 1) and (biome == MacroWorld.FOREST
			or biome == MacroWorld.PLAINS or biome == MacroWorld.BEACH):
		targets[&"frogs"] = -22.0 if night > 0.35 else -27.0
	match kind:
		&"rain":
			targets[&"rain"] = -9.0 - precip * 6.0
			targets[&"birds"] = -80.0
		&"storm":
			targets[&"rain"] = -13.0 - precip * 4.0
			targets[&"storm"] = -5.0 - precip * 4.0
			targets[&"wind"] = -16.0
			targets[&"birds"] = -80.0
		&"snow":
			targets[&"snow_wind"] = -9.0 - precip * 6.0
			targets[&"birds"] = -80.0
			targets[&"insects"] = -80.0
			targets[&"frogs"] = -80.0
	# Цивилизация рядом: огонь/кузница/толпа тем слышнее, чем ближе поселение.
	if _civilization_near > 0.05:
		var cold: float = 1.0 if (season == 3 or night > 0.5) else 0.5
		targets[&"fire"] = -22.0 + 10.0 * _civilization_near * cold
		targets[&"forge"] = -24.0 + 10.0 * _civilization_near
		targets[&"crowd"] = -26.0 + 12.0 * _civilization_near * (1.0 - night * 0.5)
	_apply_targets(targets)


func _rand() -> float:
	_rng_state = (_rng_state * 1103515245 + 12345) & 0x7fffffff
	return float(_rng_state % 10000) / 10000.0


func _process(delta: float) -> void:
	# Плавное изменение громкости слоёв.
	for id in _loops.keys():
		var entry: Dictionary = _loops[id]
		var player: AudioStreamPlayer = entry["player"]
		var target: float = float(entry["target"])
		player.volume_db = move_toward(player.volume_db, target, 22.0 * delta)
		if target > -70.0 and not player.playing:
			player.play()
		elif target <= -79.0 and player.volume_db <= -72.0 and player.playing:
			player.stop()
	if _music != null:
		_music.volume_db = move_toward(_music.volume_db, _music_target, 8.0 * delta)
		if _music_target > -70.0 and not _music.playing:
			_music.play()
	# Близость поселений и социальные 3D-события.
	_env_timer += delta
	if _env_timer >= 0.4:
		_env_timer = 0.0
		var near: float = 0.0
		for pos in _settlements:
			var d: float = Vector2(pos.x - _focus.x, pos.z - _focus.z).length()
			if d < 85.0:
				near = maxf(near, 1.0 - d / 85.0)
		if absf(near - _civilization_near) > 0.05:
			_civilization_near = near
			_recompute_environment()
		_update_civilization_near()
	if not _settlements.is_empty() and _civilization_near > 0.05:
		_social_timer -= delta
		if _social_timer <= 0.0:
			_social_timer = 2.5 + _rand() * 5.0
			var pos: Vector3 = _settlements[int(_rand() * float(_settlements.size())) % _settlements.size()]
			if Vector2(pos.x - _focus.x, pos.z - _focus.z).length() < 80.0:
				var roll: int = int(_rand() * 100.0)
				var sound: StringName = &"hammer"
				if roll > 78:
					sound = &"bell"
				elif roll > 45:
					sound = &"saw"
				play_3d(sound, pos, -7.0 - _rand() * 4.0, 0.9 + _rand() * 0.2, "Civilization")
	# Природные 3D-события вокруг игрока.
	if not _loops.is_empty():
		_nature_timer -= delta
		if _nature_timer <= 0.0:
			_nature_timer = 7.0 + _rand() * 9.0
			var birds_target: float = float(_loops[&"birds"]["target"]) if _loops.has(&"birds") else -80.0
			var night: float = float(_env_args.get("night", 0.0))
			var sound: StringName = &"deer_call"
			if night > 0.5:
				sound = &"wolf_howl" if _rand() < 0.5 else &"owl_hoot"
			elif birds_target > -40.0:
				sound = &"eagle_cry"
			else:
				if _rand() < 0.4:
					sound = &"wolf_howl"
			var ang: float = _rand() * TAU
			var radius: float = 18.0 + _rand() * 20.0
			var pos := Vector3(_focus.x + cos(ang) * radius, _focus.y + 1.5, _focus.z + sin(ang) * radius)
			play_3d(sound, pos, -16.0 - _rand() * 6.0, 0.9 + _rand() * 0.25, "Animals", 90.0)


func _update_civilization_near() -> void:
	# Цель огня/кузницы зависит ещё и от сезона/ночи — пересчитываем при смене.
	_recompute_environment()


func stop_all() -> void:
	for player in _players:
		player.stop()
	for id in _loops.keys():
		(_loops[id]["player"] as AudioStreamPlayer).stop()
	for voice in _voices_3d:
		voice.stop()
	if _music != null:
		_music.stop()
