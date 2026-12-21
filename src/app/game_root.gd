class_name GameRoot
extends Node3D
# Composition root: мир, стример, персонаж, HUD, эволюция, цивилизация, UI государства.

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
var civilization: CivilizationEngine
var world_sim: WorldSimulation
var state_panel: StatePanel
var creatures: CreatureManager
var weather: Dictionary = {}
var hud: GameHud
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var _sky_material: ProceduralSkyMaterial = null

var _seed: int = DEFAULT_SEED
var _time_accumulator: float = 0.0
var _save_path: String = SAVE_PATH
var _weather_cell: Vector2i = Vector2i(-999999, -999999)
var _weather_day: int = -1
var _last_event_key: String = ""
var _last_civ_event_key: String = ""
var state_panel_open: bool = false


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
	show_status("EVOLAND M3: G — государство • C — крафт, F5/F9 — сейв/лоад, T — скорость")
	print("EVOLAND M3 ready: seed=%d, spawn=%s, blocks=%d, recipes=%d, species=%d" % [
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
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	var env := Environment.new()
	_sky_material = ProceduralSkyMaterial.new()
	_sky_material.sky_top_color = Color(0.16, 0.40, 0.78)
	_sky_material.sky_horizon_color = Color(0.60, 0.78, 0.95)
	_sky_material.sky_curve = 0.12
	_sky_material.ground_bottom_color = Color(0.06, 0.08, 0.10)
	_sky_material.ground_horizon_color = Color(0.42, 0.52, 0.62)
	_sky_material.ground_curve = 0.08
	_sky_material.sun_angle_max = 20.0
	_sky_material.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = _sky_material
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 0.9)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.75, 0.88)
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.35
	env.fog_aerial_perspective = 0.4
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_strength = 0.85
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.05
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
	world_sim = WorldSimulation.new(world_seed, macro_world)
	evolution = world_sim.evolution
	civilization = world_sim.civilization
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
	hud.civilization = civilization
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
		if key == KEY_G:
			_set_state_panel_open(not state_panel_open)
			return
		if state_panel_open:
			if key == KEY_ESCAPE:
				_set_state_panel_open(false)
			return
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
	if clock == null or world_sim == null or evolution == null or civilization == null:
		return
	var target_month: int = clock.day() / 30
	var steps: int = 0
	while evolution.month_index < target_month and steps < max_steps:
		world_sim.tick_month()
		steps += 1
		_notify_last_event()
		_notify_civ_event()
	if steps > 0:
		_ensure_player_state()
		_materialize_settlements()
		if state_panel_open and state_panel != null:
			state_panel.refresh()
	if hud != null:
		hud.evolution = evolution
		hud.civilization = civilization


func _ensure_player_state() -> void:
	if civilization == null or civilization.state_order.is_empty():
		return
	if civilization.player_state_id == &"" or not civilization.states.has(civilization.player_state_id):
		civilization.set_player_state(civilization.state_order[0])
	if state_panel != null:
		state_panel.state_id = civilization.player_state_id


func _materialize_settlements() -> void:
	if civilization == null or voxel_world == null or registry == null or macro_world == null:
		return
	for settlement in civilization.settlements:
		if bool(settlement.get("materialized", false)):
			continue
		SettlementMaterializer.materialize(voxel_world, registry, settlement, macro_world, streamer)


func _state_name_text(state_id_text: String) -> String:
	if civilization == null:
		return state_id_text
	var sid := StringName(state_id_text)
	if civilization.states.has(sid):
		return str(civilization.states[sid]["name"])
	return state_id_text


func _settlement_name_text(settlement_id_text: String) -> String:
	if civilization != null:
		for settlement in civilization.settlements:
			if str(settlement["id"]) == settlement_id_text:
				return str(settlement["name"])
	return settlement_id_text


func _notify_civ_event() -> void:
	if civilization == null or civilization.events.is_empty():
		return
	var event: Dictionary = civilization.events[civilization.events.size() - 1]
	var key: String = "%d|%s|%s|%s|%s" % [
		int(event.get("month", 0)), str(event.get("type", "")),
		str(event.get("state", "")), str(event.get("settlement", "")),
		str(event.get("target", event.get("partner", event.get("tech", "")))),
	]
	if key == _last_civ_event_key:
		return
	_last_civ_event_key = key
	if int(event.get("month", -1)) != civilization.month_index:
		return
	match str(event.get("type", "")):
		"state_founded":
			show_status("Основано государство: %s" % _state_name_text(str(event.get("state", ""))))
		"settlement_founded":
			show_status("Основано поселение: %s" % _settlement_name_text(str(event.get("settlement", ""))))
		"tech_unlocked":
			var tech_id := StringName(str(event.get("tech", "")))
			var tech_name: String = str(tech_id)
			if civilization.tech != null:
				var definition: Dictionary = civilization.tech.get_definition(tech_id)
				if not definition.is_empty():
					tech_name = str(definition["name"])
			show_status("Открыта технология: %s" % tech_name)
		"trade_agreement":
			show_status("Торговое соглашение: %s ↔ %s" % [
				_state_name_text(str(event.get("state", ""))),
				_state_name_text(str(event.get("partner", "")))])
		"war_declared":
			show_status("Война: %s против %s" % [
				_state_name_text(str(event.get("attacker", ""))),
				_state_name_text(str(event.get("defender", "")))])
		"battle":
			show_status("Битва: %s против %s (потери %d / %d)" % [
				_state_name_text(str(event.get("attacker", ""))),
				_state_name_text(str(event.get("defender", ""))),
				int(event.get("loss_attacker", 0)), int(event.get("loss_defender", 0))])
		"peace_signed":
			show_status("Мир: победитель %s, дань %.1f" % [
				_state_name_text(str(event.get("winner", ""))), float(event.get("tribute", 0.0))])
		"law_changed":
			if str(event.get("state", "")) == str(civilization.player_state_id):
				show_status("Закон изменён: %s" % str(event.get("law", "")))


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
	sun.light_color = Color(1.0, 0.96, 0.88).lerp(Color(1.0, 0.68, 0.40),
		clampf(1.0 - daylight * 1.8, 0.0, 1.0) * 0.6)
	sun.light_energy = (0.05 + daylight * 1.15) * (1.0 - overcast * 0.55)
	var env: Environment = world_env.environment
	if env != null:
		var night_top := Color(0.008, 0.015, 0.05)
		var day_top := Color(0.16, 0.40, 0.78)
		var night_horizon := Color(0.025, 0.04, 0.09)
		var day_horizon := Color(0.60, 0.78, 0.95)
		var sky_top: Color = night_top.lerp(day_top, daylight)
		var sky_horizon: Color = night_horizon.lerp(day_horizon, daylight)
		if overcast > 0.0:
			var cloud_top := Color(0.28, 0.32, 0.38) if kind != &"snow" else Color(0.56, 0.60, 0.66)
			var cloud_horizon := Color(0.52, 0.56, 0.62) if kind != &"snow" else Color(0.76, 0.80, 0.86)
			sky_top = sky_top.lerp(cloud_top, overcast * daylight)
			sky_horizon = sky_horizon.lerp(cloud_horizon, overcast * daylight)
		if _sky_material != null:
			_sky_material.sky_top_color = sky_top
			_sky_material.sky_horizon_color = sky_horizon
			_sky_material.ground_horizon_color = sky_horizon.darkened(0.32)
			_sky_material.ground_bottom_color = Color(0.05, 0.07, 0.09).lerp(Color(0.10, 0.12, 0.14), daylight)
		env.fog_light_color = sky_horizon.lerp(Color(0.65, 0.75, 0.85), 0.25)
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
	var data: Dictionary = SaveManager.build_state(voxel_world, player_state, inventory, clock, evolution, civilization)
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

	var restored_tech := TechnologyRegistry.new()
	restored_tech.load_from_file()
	var civil_value: Variant = loaded.get("civilization", {})
	var restored_civilization: CivilizationEngine
	var needs_civ_init: bool = true
	if typeof(civil_value) == TYPE_DICTIONARY and not bool(civil_value.get("needs_init", false)):
		restored_civilization = CivilizationEngine.new(_seed, macro_world, restored_tech, false)
		if restored_civilization.deserialize_state(civil_value):
			needs_civ_init = false
		else:
			restored_civilization = CivilizationEngine.new(_seed, macro_world, restored_tech)
	else:
		restored_civilization = CivilizationEngine.new(_seed, macro_world, restored_tech)
	if needs_civ_init:
		# Миграция v1/v2: досчитываем цивилизацию по итоговому срезу эволюции.
		var guard: int = 0
		var target_month: int = restored_evolution.month_index
		while restored_civilization.month_index < target_month and guard < 2400:
			restored_civilization.tick_month(restored_evolution.sapient_populations())
			guard += 1
	civilization = restored_civilization
	world_sim = WorldSimulation.new(_seed, macro_world, false)
	world_sim.evolution = evolution
	world_sim.civilization = civilization
	if creatures == null:
		creatures = CreatureManager.new()
		creatures.name = "Creatures"
		creatures.max_creatures = 10
		add_child(creatures)
	creatures.setup(evolution, macro_world)
	_weather_cell = Vector2i(-999999, -999999)
	_weather_day = -1
	_last_event_key = ""
	_last_civ_event_key = ""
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
	hud.civilization = civilization
	hud.creatures = creatures
	_ensure_player_state()
	_update_evolution(240)
	_materialize_settlements()
	if state_panel != null:
		state_panel.setup(civilization, macro_world, civilization.player_state_id)
		if not state_panel_open:
			state_panel.visible = false
	_update_weather()
	hud.weather = weather
	if creatures != null:
		creatures.set_target_position(player.global_position)
		creatures.refresh_now()
	_update_day_night()
	hud.refresh()
	show_status("Мир загружен")


func _set_state_panel_open(open: bool) -> void:
	if open and civilization == null:
		return
	state_panel_open = open
	if open:
		if state_panel == null:
			state_panel = StatePanel.new()
			state_panel.name = "StatePanel"
			add_child(state_panel)
			_connect_state_panel()
		_ensure_player_state()
		state_panel.setup(civilization, macro_world, civilization.player_state_id)
		state_panel.visible = true
		if player != null:
			player.set_ui_blocked(true)
		if DisplayServer.get_name() != "headless":
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		if state_panel != null:
			state_panel.visible = false
		if player != null:
			player.set_ui_blocked(false)


func _connect_state_panel() -> void:
	state_panel.close_requested.connect(_on_panel_close_requested)
	state_panel.tax_change_requested.connect(_on_panel_tax_change)
	state_panel.law_toggle_requested.connect(_on_panel_law_toggle)
	state_panel.research_requested.connect(_on_panel_research)
	state_panel.trade_requested.connect(_on_panel_trade)
	state_panel.war_requested.connect(_on_panel_war)
	state_panel.peace_requested.connect(_on_panel_peace)
	state_panel.recruit_requested.connect(_on_panel_recruit)
	state_panel.army_step_requested.connect(_on_panel_army_step)
	state_panel.state_selected.connect(_on_panel_state_selected)


func _refresh_panel_and_hud() -> void:
	if state_panel != null and state_panel_open:
		state_panel.refresh()
	if hud != null:
		hud.civilization = civilization
		hud.refresh()


func _on_panel_close_requested() -> void:
	_set_state_panel_open(false)


func _on_panel_tax_change(p_state_id: StringName, delta: float) -> void:
	if civilization == null or not civilization.states.has(p_state_id):
		return
	var rate: float = float(civilization.states[p_state_id]["tax_rate"])
	if civilization.set_tax_rate(p_state_id, clampf(rate + delta, 0.0, 0.5)):
		show_status("Ставка налога: %d%%" % int(round((rate + delta) * 100.0)))
	_refresh_panel_and_hud()


func _on_panel_law_toggle(p_state_id: StringName, law_id: StringName) -> void:
	if civilization != null and civilization.toggle_law(p_state_id, law_id):
		show_status("Закон изменён: %s" % str(law_id))
	_refresh_panel_and_hud()


func _on_panel_research(p_state_id: StringName, tech_id: StringName) -> void:
	if civilization != null and civilization.set_research(p_state_id, tech_id):
		show_status("Исследование: %s" % str(tech_id))
	_refresh_panel_and_hud()


func _on_panel_trade(p_state_id: StringName, target_id: StringName) -> void:
	if civilization != null and civilization.propose_trade(p_state_id, target_id):
		show_status("Торговое соглашение заключено")
	else:
		show_status("Отказ: нужны хорошие отношения и мир")
	_refresh_panel_and_hud()


func _on_panel_war(p_state_id: StringName, target_id: StringName) -> void:
	if civilization != null and civilization.declare_war(p_state_id, target_id):
		show_status("Война объявлена")
	else:
		show_status("Война невозможна")
	_refresh_panel_and_hud()


func _on_panel_peace(p_state_id: StringName, target_id: StringName) -> void:
	if civilization != null and civilization.propose_peace(p_state_id, target_id):
		show_status("Мир заключён")
	else:
		show_status("Мир отклонён")
	_refresh_panel_and_hud()


func _on_panel_recruit(p_state_id: StringName) -> void:
	if civilization != null and civilization.recruit_army(p_state_id, 5):
		show_status("Нанято 5 солдат")
	else:
		show_status("Недостаточно казны для найма")
	_refresh_panel_and_hud()


func _settlement_cell_by_id(settlement_id: StringName) -> Vector2i:
	if civilization == null:
		return Vector2i(-1, -1)
	for settlement in civilization.settlements:
		if settlement["id"] == settlement_id:
			return settlement["cell"]
	return Vector2i(-1, -1)


func _on_panel_army_step(p_state_id: StringName) -> void:
	if civilization == null or not civilization.states.has(p_state_id):
		return
	var state: Dictionary = civilization.states[p_state_id]
	var target_cell := Vector2i(-1, -1)
	if not (state["wars"] as Array).is_empty():
		var enemy_id := StringName(str(state["wars"][0]))
		if civilization.states.has(enemy_id):
			target_cell = _settlement_cell_by_id(civilization.states[enemy_id]["capital_settlement"])
	else:
		for sid in civilization.state_order:
			if sid != p_state_id:
				target_cell = _settlement_cell_by_id(civilization.states[sid]["capital_settlement"])
				break
	if target_cell.x >= 0 and civilization.army_step_toward(p_state_id, target_cell):
		show_status("Армия продвинулась")
	else:
		show_status("Армия не может шагнуть к цели")
	_refresh_panel_and_hud()


func _on_panel_state_selected(p_state_id: StringName) -> void:
	if civilization != null and civilization.set_player_state(p_state_id):
		if state_panel != null:
			state_panel.state_id = p_state_id
		show_status("Выбрано государство: %s" % str(civilization.states[p_state_id]["name"]))
	_refresh_panel_and_hud()


func _exit_tree() -> void:
	if creatures != null and is_instance_valid(creatures):
		creatures.shutdown()
	if streamer != null and is_instance_valid(streamer):
		streamer.shutdown()
