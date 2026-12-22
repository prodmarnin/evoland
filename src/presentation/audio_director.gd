class_name AudioDirector
extends Node
# Звуковой слой EVOLAND: процедурные SFX из assets/audio, петли ветра и воды,
# эмбиент-музыка и переключение настроения в режиме героя.

const AUDIO_ROOT: String = "res://assets/audio/"
const VOICES: int = 10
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
}

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _ambient: AudioStreamPlayer = null
var _water: AudioStreamPlayer = null
var _music: AudioStreamPlayer = null


func _ready() -> void:
	for id in SFX_PATHS.keys():
		_streams[id] = _load_stream(str(SFX_PATHS[id]))
	for i in range(VOICES):
		var player := AudioStreamPlayer.new()
		player.name = "Sfx%d" % i
		add_child(player)
		_players.append(player)
	_ambient = _make_loop("wind_loop.wav", -22.0)
	_water = _make_loop("water_loop.wav", -28.0)
	_music = _make_loop("music_world.wav", -18.0)


func _load_stream(file_name: String) -> AudioStream:
	var path: String = AUDIO_ROOT + file_name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as AudioStream


func _make_loop(file_name: String, volume_db: float) -> AudioStreamPlayer:
	var stream: AudioStream = _load_stream(file_name)
	if stream == null:
		return null
	var player := AudioStreamPlayer.new()
	player.name = file_name.get_basename()
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	player.finished.connect(func() -> void: player.play())
	player.play()
	return player


func play(id: StringName, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	var stream: AudioStream = _streams.get(id, null)
	if stream == null or _players.is_empty():
		return
	var player: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = clampf(pitch, 0.5, 2.0)
	player.play()


func set_hero_mode(active: bool) -> void:
	if _music != null:
		_music.volume_db = -14.0 if active else -18.0
		_music.pitch_scale = 1.04 if active else 1.0
	if _ambient != null:
		_ambient.volume_db = -20.0 if active else -22.0


func stop_all() -> void:
	for player in _players:
		player.stop()
