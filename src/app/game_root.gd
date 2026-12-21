class_name GameRoot
extends Node3D
# Composition root этапа M1: собирает мир, стример, персонажа, HUD и сохранения.

const DEFAULT_SEED: int = 20261221
const SAVE_PATH: String = "user://saves/evoland_world.json"
const VIEW_RADIUS: int = 2
const COLLISION_RADIUS: int = 1

var registry: BlockRegistry
var recipes: RecipeRegistry
var macro_world: MacroWorld
var voxel_world: VoxelWorld
var streamer: ChunkStreamer
var player: PlayerController
var inventory: Inventory
var clock: SimulationClock
var evolution: EvolutionEngine
var creatures: CreatureManager
var weather: Dictionary = {}
var hud: GameHud
var sun: DirectionalLight3D
var world_env: WorldEnvironment

var _seed: int = DEFAULT_SEED
var _time_accumulator: float = 0.0
var _save_path: String = SAVE_PATH
var _weather_cell: Vector2i = Vector2i(-999999, -999999)
var _weather_day: int = -1
var _last_event_key: String = ""


func _ready() -> void:
	registry = BlockRegistry.new()
	if not registry.load_from_dir("res://data/blocks"):
		push_error("EVOLAND: не удалось загрузить блоки: %s" % registry.last_error)
		return
	recipes = RecipeRegistry.new()
	if not recipes.load_from_dir("res://data/crafting"):
		push_error("EVOLAND: не удалось загрузить рецепты: %s" % recipes.last_error)
	_seed = _parse_seed()
	clock = SimulationClock.new()
	clock.advance_micro(9600)  # 08:00 первого дня
	inventory = Inventory.new()
	_create_environment()
	_start_new_world(_seed)
	_create_player_and_hud()
	_update_evolution()
	_update_weather()
	_update_day_night()
	show_status("EVOLAND M2: эволюция и погода • C — крафт, F5/F9 — сейв/лоад, T — скорость")
	print("EVOLAND M2 ready: seed=%d, spawn=%s, blocks=%d, recipes=%d, species=%d" % [
		_seed, str(player.global_position), registry.size(), recipes.size(),
		evolution.order.size(),
	])


func _parse_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			var parsed: int = int(arg.substr(7))
			if parsed != 0:
				return parsed
	return DEFAULT_SEED


func _create_environment() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.65, 0.88)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 0.9)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


func _start_new_world(world_seed: int) -> void:
	macro_world = MacroWorld.new(world_seed)
	voxel_world = VoxelWorld.new(macro_world, registry)
	streamer = ChunkStreamer.new()
	streamer.name = "ChunkStreamer"
	add_child(streamer)
	streamer.configure(voxel_world, null, null, VIEW_RADIUS, COLLISION_RADIUS)
	var spawn: Vector3i = macro_world.find_spawn()
	var spawn_pos := Vector3(float(spawn.x) + 0.5, float(spawn.y) + 0.05, float(spawn.z) + 0.5)
	streamer.set_target_position(spawn_pos)
	streamer.load_column_now(spawn.x / 16, spawn.z / 16)
	streamer.tick_streamer()
	evolution = EvolutionEngine.new(world_seed, macro_world)
	creatures = CreatureManager.new()
	creatures.name = "Creatures"
	creatures.max_creatures = 10
	add_child(creatures)
	creatures.setup(evolution, macro_world)


func _create_player_and_hud() -> void:
	var spawn: Vector3i = macro_world.find_spawn()
	var spawn_pos := Vector3(float(spawn.x) + 0.5, float(spawn.y) + 0.05, float(spawn.z) + 0.5)
	player = PlayerController.new()
	player.name = "Player"
	player.setup(registry, voxel_world, streamer, inventory)
	add_child(player)
	player.global_position = spawn_pos
	player.yaw = 0.0
	player.pitch = -0.15
	player.third_person = false
	player.apply_view_state()
	streamer.target = player
	streamer.tick_streamer()
	if creatures != null:
		creatures.set_target_position(player.global_position)
		creatures.refresh_now()
	player.craft_requested.connect(craft_once)
	player.save_requested.connect(save_game)
	player.load_requested.connect(load_game)
	player.status_message.connect(show_status)
	hud = GameHud.new()
	hud.name = "HUD"
	hud.inventory = inventory
	hud.clock = clock
	hud.player = player
	hud.registry = registry
	hud.evolution = evolution
	hud.creatures = creatures
	hud.weather = weather
	add_child(hud)
	hud.refresh()


func show_status(text: String) -> void:
	if hud != null:
		hud.show_status(text)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event: InputEventKey = event
		var key: int = key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
		if key == KEY_T and clock != null:
			var next_scale: int = 1
			match clock.time_scale:
				1: next_scale = 10
				10: next_scale = 100
				100: next_scale = 1000
				_: next_scale = 1
			clock.set_time_scale(next_scale)
			show_status("Скорость времени: %d×" % next_scale)


func _process(delta: float) -> void:
	if clock != null and not clock.paused:
		_time_accumulator += delta * float(SimulationClock.MICRO_HZ) * float(clock.time_scale)
		var steps: int = int(floor(_time_accumulator))
		if steps > 0:
			_time_accumulator -= float(steps)
			clock.advance_micro(steps)
	_update_evolution()
	_update_weather()
	if creatures != null and player != null:
		creatures.set_target_position(player.global_position)
		creatures.tick(delta)
	_update_day_night()
	if hud != null:
		hud.refresh()


func _update_evolution(max_steps: int = 8) -> void:
	if clock == null or evolution == null:
		return
	var target_month: int = clock.day() / 30
	var steps: int = 0
	while evolution.month_index < target_month and steps < max_steps:
		evolution.tick_month()
		steps += 1
		_notify_last_event()
	if hud != null:
		hud.evolution = evolution


func _notify_last_event() -> void:
	if evolution == null or evolution.events.is_empty():
		return
	var event: Dictionary = evolution.events[evolution.events.size() - 1]
	if int(event.get("month", -1)) != evolution.month_index:
		return
	var key: String = "%d|%s|%s|%s" % [
		int(event.get("month", 0)), str(event.get("type", "")),
		str(event.get("species", "")), str(event.get("parent", "")),
	]
	if key == _last_event_key:
		return
	_last_event_key = key
	match str(event.get("type", "")):
		"speciation":
			var parent_id := StringName(str(event.get("parent", "")))
			var child_id := StringName(str(event.get("species", "")))
			var parent_name: String = str(evolution.species[parent_id]["name"]) if evolution.species.has(parent_id) else str(parent_id)
			var child_name: String = str(evolution.species[child_id]["name"]) if evolution.species.has(child_id) else str(child_id)
			show_status("Новый вид: %s (от %s)" % [child_name, parent_name])
		"extinction":
			var sid := StringName(str(event.get("species", "")))
			var extinct_name: String = str(evolution.species[sid]["name"]) if evolution.species.has(sid) else str(sid)
			show_status("Вымирание: %s" % extinct_name)
		"sapience":
			var sap_id := StringName(str(event.get("species", "")))
			var sap_name: String = str(evolution.species[sap_id]["name"]) if evolution.species.has(sap_id) else str(sap_id)
			show_status("Разумность: %s" % sap_name)


func _update_weather() -> void:
	if clock == null or macro_world == null or player == null:
		return
	var cell: Vector2i = macro_world.cell_of(
		int(floor(player.global_position.x)), int(floor(player.global_position.z)))
	var day: int = clock.day()
	if cell == _weather_cell and day == _weather_day and not weather.is_empty():
		return
	_weather_cell = cell
	_weather_day = day
	weather = WeatherSystem.weather_at(_seed, day, cell, macro_world)
	if hud != null:
		hud.weather = weather


func _update_day_night() -> void:
	if clock == null or sun == null or world_env == null:
		return
	var fraction: float = TimeOfDay.fraction_of_day(clock.micro_tick())
	var elevation: float = TimeOfDay.sun_elevation_deg(fraction)
	var daylight: float = TimeOfDay.daylight_factor(fraction)
	sun.rotation_degrees = Vector3(-clampf(elevation, 8.0, 75.0), 35.0, 0.0)
	var precip: float = clampf(float(weather.get("precipitation", 0.0)), 0.0, 1.0)
	var kind := StringName(str(weather.get("kind", &"clear")))
	var overcast: float = clampf(precip * 0.9, 0.0, 0.65)
	sun.light_energy = (0.05 + daylight * 1.15) * (1.0 - overcast * 0.55)
	var env: Environment = world_env.environment
	if env != null:
		var night_color := Color(0.03, 0.05, 0.12)
		var day_color := Color(0.45, 0.65, 0.88)
		var sky_color: Color = night_color.lerp(day_color, daylight)
		if overcast > 0.0:
			var cloud := Color(0.58, 0.62, 0.68) if kind != &"snow" else Color(0.80, 0.84, 0.90)
			sky_color = sky_color.lerp(cloud, overcast * daylight)
		env.background_color = sky_color
		env.ambient_light_energy = (0.18 + daylight * 0.55) * (1.0 - overcast * 0.25)
		env.ambient_light_color = Color(0.45, 0.55, 0.78).lerp(Color(0.78, 0.84, 0.92), daylight)


func craft_once() -> void:
	if inventory == null or recipes == null:
		return
	var crafted: StringName = Crafting.craft_first_available(inventory, recipes.get_recipes())
	if crafted == &"":
		show_status("Нет доступных рецептов (нужны wood или 4 stone)")
	else:
		show_status("Создано: %s" % str(crafted))
	if hud != null:
		hud.refresh()


func save_game() -> void:
	if voxel_world == null or player == null or inventory == null or clock == null:
		return
	var player_state := {
		"position": player.global_position,
		"yaw": player.yaw,
		"pitch": player.pitch,
		"third_person": player.third_person,
	}
	var data: Dictionary = SaveManager.build_state(voxel_world, player_state, inventory, clock, evolution)
	var error: Error = SaveManager.save_atomic(_save_path, data)
	if error == OK:
		show_status("Сохранено: %s" % _save_path)
	else:
		show_status("Ошибка сохранения: код %d" % error)


func load_game() -> void:
	var loaded: Dictionary = SaveManager.load_save(_save_path)
	if loaded.is_empty():
		show_status("Сохранение не найдено или повреждено")
		return
	var meta: Dictionary = loaded["world"]
	if int(meta.get("generator_version", -1)) != MacroWorld.GENERATOR_VERSION:
		show_status("Несовместимая версия генератора мира")
		return
	var macro := MacroWorld.new(
		int(meta["seed"]), int(meta["size_x"]), int(meta["size_z"]),
		int(meta["height"]), int(meta["sea_level"]), int(meta["cell_size"]))
	var new_world := VoxelWorld.new(macro, registry)
	var deltas_value: Variant = loaded["deltas"]
	if typeof(deltas_value) != TYPE_ARRAY or not new_world.apply_saved_deltas(deltas_value):
		show_status("Повреждены дельты мира в сохранении")
		return
	var new_clock := SimulationClock.new()
	if not new_clock.deserialize(loaded["clock"]):
		show_status("Повреждены часы в сохранении")
		return
	var new_inventory := Inventory.new()
	if not new_inventory.deserialize(loaded["inventory"]):
		show_status("Повреждён инвентарь в сохранении")
		return

	# Применяем восстановленное состояние.
	macro_world = macro
	voxel_world = new_world
	clock = new_clock
	inventory = new_inventory
	_seed = int(meta["seed"])
	var restored_evolution := EvolutionEngine.new(_seed, macro_world, [], false)
	var evolution_value: Variant = loaded.get("evolution", {})
	if typeof(evolution_value) == TYPE_DICTIONARY and not bool(evolution_value.get("needs_init", false)):
		if not restored_evolution.deserialize_state(evolution_value):
			restored_evolution = EvolutionEngine.new(_seed, macro_world)
	else:
		restored_evolution = EvolutionEngine.new(_seed, macro_world)
	evolution = restored_evolution
	if creatures == null:
		creatures = CreatureManager.new()
		creatures.name = "Creatures"
		creatures.max_creatures = 10
		add_child(creatures)
	creatures.setup(evolution, macro_world)
	_weather_cell = Vector2i(-999999, -999999)
	_weather_day = -1
	_last_event_key = ""
	streamer.configure(voxel_world, streamer.material, player, VIEW_RADIUS, COLLISION_RADIUS)
	player.voxel_world = voxel_world
	player.streamer = streamer
	player.inventory = inventory
	var pdata: Dictionary = loaded["player"]
	var pos: Array = pdata["position"]
	player.global_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
	player.yaw = float(pdata["yaw"])
	player.pitch = float(pdata["pitch"])
	player.third_person = bool(pdata["third_person"])
	player.apply_view_state()
	streamer.target = player
	var pc: Vector2i = voxel_world.column_coord_of(
		int(floor(player.global_position.x)), int(floor(player.global_position.z)))
	streamer.load_column_now(pc.x, pc.y)
	streamer.tick_streamer()
	hud.inventory = inventory
	hud.clock = clock
	hud.player = player
	hud.evolution = evolution
	hud.creatures = creatures
	_update_evolution(240)
	_update_weather()
	hud.weather = weather
	if creatures != null:
		creatures.set_target_position(player.global_position)
		creatures.refresh_now()
	_update_day_night()
	hud.refresh()
	show_status("Мир загружен")


func _exit_tree() -> void:
	if creatures != null and is_instance_valid(creatures):
		creatures.shutdown()
	if streamer != null and is_instance_valid(streamer):
		streamer.shutdown()
