class_name WorldGameRoot
extends Node3D
# Точка входа нового EVOLAND — «Живой мир»: стилизованная 3D-карта с высотным
# ландшафтом, текстурами, низкополигональными поселениями и фауной, обзорная
# камера и стратегический HUD. Воксельных блоков, копания и крафта нет.

const DEFAULT_SEED: int = 20261221
const DEFAULT_START_MONTHS: int = 180
const SAVE_PATH: String = "user://saves/evoland_living_world.json"
const TIME_SCALES: Array[int] = [1, 10, 100, 1000, 10000, 100000]
const DEFAULT_TIME_SCALE_INDEX: int = 3
const MAX_MONTH_STEPS_PER_FRAME: int = 2
const HERO_MAX_PREDATORS: int = 6
const RESOURCE_NODES_PER_ANCHOR: int = 4
const VILLAGERS_PER_SETTLEMENT: int = 3
const VILLAGER_NAMES: Array[String] = ["Ард", "Мира", "Тор", "Лея", "Гром", "Нива", "Орн", "Соль"]
# Полный игровой день (0.0 — полночь, 0.5 — полдень) в реальных секундах.
const DAY_CYCLE_SECONDS: float = 420.0
const DEFAULT_DAY_PHASE: float = 0.42

var macro_world: MacroWorld = null
var world_sim: WorldSimulation = null
var evolution: EvolutionEngine = null
var civilization: CivilizationEngine = null
var clock: SimulationClock = null
var terrain: StrategyTerrain = null
var infinite_terrain: InfiniteTerrain = null
var settlement_layer: Node3D = null
var fauna: FaunaView = null
var camera_rig: StrategyCamera = null
var hud: StrategyHud = null
var state_panel: StatePanel = null
var state_panel_open: bool = false
var sun: DirectionalLight3D = null
var fill_light: DirectionalLight3D = null
var world_env: WorldEnvironment = null
var hero: HeroController = null
var hero_state: HeroState = null
var hero_hud: HeroHud = null
var hero_mode: bool = false
var audio: AudioDirector = null
var weather_fx: WeatherFX = null
var graphics_level: int = GraphicsProfiles.Level.ULTRA
var season_index: int = 1
var day_phase: float = DEFAULT_DAY_PHASE
var _season_key: String = ""
var _audio_env_timer: float = 0.0
var _weather_fx_timer: float = 0.0
var gameplay_layer: Node3D = null
var villagers: Array[Villager] = []
var predators: Array[Predator] = []
var resource_nodes: Array[ResourceNode] = []
var _hero_spawn: Vector3 = Vector3.ZERO
var _wilds_props: Dictionary = {}
var _step_counter: int = 0

var _sky_material: ShaderMaterial = null
var _settlement_views: Dictionary = {}
var _selected_cell: Vector2i = Vector2i(-1, -1)
var _chronicle: Array[String] = []
var _seed: int = DEFAULT_SEED
var _start_months: int = DEFAULT_START_MONTHS
var _time_scale_index: int = DEFAULT_TIME_SCALE_INDEX
var _time_accumulator: float = 0.0
var _paused: bool = false
var _weather: Dictionary = {}
var _weather_cell: Vector2i = Vector2i(-999999, -999999)
var _weather_day: int = -1
var _hud_timer: float = 0.0
var _fauna_month: int = -999999
var _last_evo_event_key: String = ""
var _last_civ_event_key: String = ""
var _save_path: String = SAVE_PATH


func _ready() -> void:
	_seed = _parse_seed()
	_start_months = _parse_months()
	graphics_level = GraphicsProfiles.resolve()
	clock = SimulationClock.new()
	_create_environment()
	_build_fresh_world(_seed, _start_months)
	_create_camera()
	_create_hud()
	audio = AudioDirector.new()
	audio.name = "Audio"
	add_child(audio)
	weather_fx = WeatherFX.new()
	weather_fx.name = "WeatherFX"
	add_child(weather_fx)
	weather_fx.setup(GraphicsProfiles.particle_scale(graphics_level))
	weather_fx.thunder_struck.connect(_on_thunder_struck)
	_refresh_weather(true)
	_tick_atmosphere(0.0)
	_update_environment()
	_refresh_hud()
	print("EVOLAND living world ready: seed=%d, months=%d, species=%d, states=%d, settlements=%d" % [
		_seed, evolution.month_index, evolution.order.size(),
		civilization.state_order.size(), civilization.settlements.size(),
	])


func _parse_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			var parsed: int = int(arg.substr(7))
			if parsed != 0:
				return parsed
	return DEFAULT_SEED


func _parse_months() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--months="):
			var parsed: int = int(arg.substr(9))
			if parsed >= 0:
				return parsed
	return DEFAULT_START_MONTHS


func _current_scale() -> int:
	return TIME_SCALES[clampi(_time_scale_index, 0, TIME_SCALES.size() - 1)]


func _create_environment() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.light_color = Color(1.0, 0.85, 0.62)
	sun.light_energy = 1.60
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.light_angular_distance = 0.6
	sun.directional_shadow_max_distance = 420.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)
	# Холодный заполняющий свет с противоположной стороны: убирает «серые» тени.
	fill_light = DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.rotation_degrees = Vector3(-28.0, -145.0, 0.0)
	fill_light.light_color = Color(0.95, 0.72, 0.50)
	fill_light.light_energy = 0.38
	fill_light.shadow_enabled = false
	add_child(fill_light)
	var env := Environment.new()
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = load("res://assets/shaders/sky.gdshader") as Shader
	_sky_material.set_shader_parameter("top_color", Color(0.22, 0.44, 0.74))
	_sky_material.set_shader_parameter("horizon_color", Color(0.98, 0.80, 0.58))
	_sky_material.set_shader_parameter("ground_color", Color(0.16, 0.12, 0.10))
	_sky_material.set_shader_parameter("cloud_color", Color(0.98, 0.90, 0.76))
	_sky_material.set_shader_parameter("cloud_shadow_color", Color(0.55, 0.44, 0.34))
	_sky_material.set_shader_parameter("cloud_cover", 0.35)
	var sky := Sky.new()
	sky.sky_material = _sky_material
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.92, 0.78, 0.60)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.22
	env.fog_enabled = true
	env.fog_light_color = Color(0.88, 0.78, 0.64)
	env.fog_density = 0.0007
	env.fog_sky_affect = 0.20
	env.fog_aerial_perspective = 0.20
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 1.3
	env.ssao_power = 1.2
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 1.0
	env.ssr_enabled = true
	env.ssr_max_steps = 32
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.2
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 3
	env.sdfgi_min_cell_size = 0.25
	env.sdfgi_bounce_feedback = 0.5
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0012
	env.volumetric_fog_length = 64.0
	env.volumetric_fog_ambient_inject = 0.20
	env.volumetric_fog_anisotropy = 0.60
	env.volumetric_fog_albedo = Color(1.0, 0.90, 0.76)
	env.volumetric_fog_sky_affect = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_strength = 0.85
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.05
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.32
	env.adjustment_contrast = 1.08
	env.adjustment_brightness = 1.04
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)
	GraphicsProfiles.apply(env, sun, graphics_level)


func _build_presentation_nodes() -> void:
	if terrain != null and is_instance_valid(terrain):
		remove_child(terrain)
		terrain.queue_free()
	if settlement_layer != null and is_instance_valid(settlement_layer):
		remove_child(settlement_layer)
		settlement_layer.queue_free()
	if fauna != null and is_instance_valid(fauna):
		remove_child(fauna)
		fauna.queue_free()
	_settlement_views.clear()
	terrain = StrategyTerrain.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.build(macro_world)
	if infinite_terrain != null and is_instance_valid(infinite_terrain):
		remove_child(infinite_terrain)
		infinite_terrain.queue_free()
	infinite_terrain = InfiniteTerrain.new()
	infinite_terrain.name = "InfiniteTerrain"
	add_child(infinite_terrain)
	infinite_terrain.setup(terrain, _seed)
	infinite_terrain.chunk_generated.connect(_on_wilds_chunk_generated)
	infinite_terrain.chunk_unloaded.connect(_on_wilds_chunk_unloaded)
	settlement_layer = Node3D.new()
	settlement_layer.name = "Settlements"
	add_child(settlement_layer)
	fauna = FaunaView.new()
	fauna.name = "Fauna"
	add_child(fauna)
	fauna.setup(terrain, macro_world)


func _build_fresh_world(world_seed: int, start_months: int) -> void:
	_seed = world_seed
	macro_world = MacroWorld.new(world_seed)
	world_sim = WorldSimulation.new(world_seed, macro_world)
	evolution = world_sim.evolution
	civilization = world_sim.civilization
	clock = SimulationClock.new()
	clock.advance_days(start_months * 30)
	clock.advance_micro(9600)
	_build_presentation_nodes()
	for i in range(start_months):
		world_sim.tick_month()
	_chronicle.clear()
	_seed_chronicle()
	_last_evo_event_key = _last_event_key_of(evolution.events)
	_last_civ_event_key = _last_event_key_of(civilization.events)
	_weather_cell = Vector2i(-999999, -999999)
	_weather_day = -1
	_fauna_month = -999999
	var spawn: Vector3i = macro_world.find_spawn()
	_selected_cell = macro_world.cell_of(spawn.x, spawn.z)
	if not macro_world.in_bounds_cell(_selected_cell):
		_selected_cell = Vector2i(macro_world.grid_width / 2, macro_world.grid_height / 2)
	_ensure_player_state()
	_sync_settlements()
	_sync_fauna()
	_rebuild_gameplay()
	_chronicle.append("Мир создан (seed %d)" % world_seed)


func _create_camera() -> void:
	camera_rig = StrategyCamera.new()
	camera_rig.name = "StrategyCamera"
	add_child(camera_rig)
	camera_rig.setup(terrain)
	if macro_world.in_bounds_cell(_selected_cell):
		camera_rig.set_focus_cell(_selected_cell)
	camera_rig.cell_selected.connect(_on_cell_selected)


func _create_hud() -> void:
	hud = StrategyHud.new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(macro_world, evolution, civilization)
	hud.pause_toggled.connect(_on_pause_toggled)
	hud.speed_cycle_requested.connect(_on_speed_cycle)
	hud.era_skip_requested.connect(_on_era_skip)
	hud.state_panel_requested.connect(func() -> void: _set_state_panel_open(not state_panel_open))
	hud.save_requested.connect(_save_game)
	hud.load_requested.connect(_load_game)
	hud.set_time_state(_paused, _current_scale())
	hud.set_chronicle(_chronicle)
	hud.set_selected_info(_selection_text())


func _seed_chronicle() -> void:
	var events: Array[Dictionary] = []
	for event in evolution.events:
		if int(event.get("month", 0)) >= maxi(1, evolution.month_index - 24):
			var text: String = _format_evolution_event(event)
			if text != "":
				events.append({"month": int(event["month"]), "text": text})
	for event in civilization.events:
		if int(event.get("month", 0)) >= maxi(1, civilization.month_index - 24):
			var text: String = _format_civ_event(event)
			if text != "":
				events.append({"month": int(event["month"]), "text": text})
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["month"]) < int(b["month"]))
	for i in range(maxi(0, events.size() - 8), events.size()):
		_chronicle.append(str(events[i]["text"]))


func _last_event_key_of(events: Array) -> String:
	if events.is_empty():
		return ""
	return _event_key(events[events.size() - 1])


func _event_key(event: Dictionary) -> String:
	return "%d|%s|%s|%s|%s|%s" % [
		int(event.get("month", 0)), str(event.get("type", "")),
		str(event.get("species", "")), str(event.get("parent", "")),
		str(event.get("state", "")), str(event.get("settlement", event.get("tech", event.get("partner", "")))),
	]


func _add_chronicle(text: String) -> void:
	if text == "":
		return
	_chronicle.append(text)
	while _chronicle.size() > 12:
		_chronicle.pop_front()
	if hud != null:
		hud.set_chronicle(_chronicle)


func _state_name(state_id_text: String) -> String:
	var sid := StringName(state_id_text)
	if civilization != null and civilization.states.has(sid):
		return str(civilization.states[sid]["name"])
	return state_id_text


func _settlement_name(settlement_id_text: String) -> String:
	if civilization != null:
		for settlement in civilization.settlements:
			if str(settlement["id"]) == settlement_id_text:
				return str(settlement["name"])
	return settlement_id_text


func _format_evolution_event(event: Dictionary) -> String:
	match str(event.get("type", "")):
		"speciation":
			var parent_id := StringName(str(event.get("parent", "")))
			var child_id := StringName(str(event.get("species", "")))
			var parent_name: String = str(evolution.species[parent_id]["name"]) if evolution.species.has(parent_id) else str(parent_id)
			var child_name: String = str(evolution.species[child_id]["name"]) if evolution.species.has(child_id) else str(child_id)
			return "Новый вид: %s (от %s)" % [child_name, parent_name]
		"extinction":
			var sid := StringName(str(event.get("species", "")))
			var extinct_name: String = str(evolution.species[sid]["name"]) if evolution.species.has(sid) else str(sid)
			return "Вымирание: %s" % extinct_name
		"sapience":
			var sap_id := StringName(str(event.get("species", "")))
			var sap_name: String = str(evolution.species[sap_id]["name"]) if evolution.species.has(sap_id) else str(sap_id)
			return "Разумность: %s" % sap_name
	return ""


func _format_civ_event(event: Dictionary) -> String:
	match str(event.get("type", "")):
		"state_founded":
			return "Основано государство: %s" % _state_name(str(event.get("state", "")))
		"settlement_founded":
			return "Основано поселение: %s" % _settlement_name(str(event.get("settlement", "")))
		"tech_unlocked":
			var tech_id := StringName(str(event.get("tech", "")))
			var tech_name: String = str(tech_id)
			if civilization.tech != null:
				var definition: Dictionary = civilization.tech.get_definition(tech_id)
				if not definition.is_empty():
					tech_name = str(definition["name"])
			return "Технология: %s" % tech_name
		"trade_agreement":
			return "Торговое соглашение: %s ↔ %s" % [
				_state_name(str(event.get("state", ""))), _state_name(str(event.get("partner", "")))]
		"war_declared":
			return "Война: %s против %s" % [
				_state_name(str(event.get("attacker", ""))), _state_name(str(event.get("defender", "")))]
		"battle":
			return "Битва: %s против %s (потери %d/%d)" % [
				_state_name(str(event.get("attacker", ""))), _state_name(str(event.get("defender", ""))),
				int(event.get("loss_attacker", 0)), int(event.get("loss_defender", 0))]
		"peace_signed":
			return "Мир: победитель %s, дань %.1f" % [
				_state_name(str(event.get("winner", ""))), float(event.get("tribute", 0.0))]
	return ""


func _collect_new_events() -> void:
	if evolution != null and not evolution.events.is_empty():
		var ev: Dictionary = evolution.events[evolution.events.size() - 1]
		var ev_key: String = _event_key(ev)
		if ev_key != _last_evo_event_key:
			_last_evo_event_key = ev_key
			if int(ev.get("month", -1)) == evolution.month_index:
				_add_chronicle(_format_evolution_event(ev))
	if civilization != null and not civilization.events.is_empty():
		var cev: Dictionary = civilization.events[civilization.events.size() - 1]
		var ckey: String = _event_key(cev)
		if ckey != _last_civ_event_key:
			_last_civ_event_key = ckey
			if int(cev.get("month", -1)) == civilization.month_index:
				_add_chronicle(_format_civ_event(cev))


func _ensure_player_state() -> void:
	if civilization == null or civilization.state_order.is_empty():
		return
	if civilization.player_state_id == &"" or not civilization.states.has(civilization.player_state_id):
		civilization.set_player_state(civilization.state_order[0])
	if state_panel != null:
		state_panel.state_id = civilization.player_state_id


func _sync_settlements() -> void:
	if civilization == null or terrain == null or settlement_layer == null:
		return
	for settlement in civilization.settlements:
		var sid: StringName = settlement["id"]
		var state_id: StringName = settlement["state_id"]
		var state: Dictionary = civilization.states.get(state_id, {})
		var state_index: int = civilization.state_order.find(state_id)
		if not _settlement_views.has(sid):
			var view := SettlementView.new()
			view.name = "Settlement_%s" % str(sid)
			settlement_layer.add_child(view)
			view.setup(terrain, settlement, state, maxi(state_index, 0))
			_settlement_views[sid] = view
		else:
			var view: SettlementView = _settlement_views[sid]
			view.update(settlement, state, maxi(state_index, 0))
	_refresh_audio_settlements()


func _sync_fauna() -> void:
	if fauna != null and evolution != null:
		fauna.rebuild(evolution)
		_fauna_month = evolution.month_index


static func _gameplay_hash(x: int, y: int, salt: int) -> int:
	var h: int = salt & 0x7FFFFFFF
	h = (h * 131 + (x & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = (h * 131 + (y & 0x7FFFFFFF)) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return h ^ (h >> 16)


func _walkable(pos: Vector3) -> bool:
	if macro_world == null or terrain == null:
		return false
	var cell: Vector2i = terrain.world_to_cell(pos.x, pos.z)
	if not macro_world.in_bounds_cell(cell):
		return false
	var idx: int = macro_world.cell_index(cell)
	return macro_world.elevation[idx] > macro_world.sea_level and macro_world.biome_id[idx] != MacroWorld.OCEAN


func _nearest_settlement_distance(pos: Vector3) -> float:
	var best: float = INF
	if civilization == null or terrain == null:
		return best
	for settlement in civilization.settlements:
		var center: Vector3 = terrain.cell_center_world(settlement["cell"])
		best = minf(best, Vector2(center.x - pos.x, center.z - pos.z).length())
	return best


func _rebuild_gameplay() -> void:
	hero_mode = false
	if hero_hud != null and is_instance_valid(hero_hud):
		hero_hud.visible = false
		remove_child(hero_hud)
		hero_hud.queue_free()
	if gameplay_layer != null and is_instance_valid(gameplay_layer):
		remove_child(gameplay_layer)
		gameplay_layer.queue_free()
	hero = null
	hero_state = null
	hero_hud = null
	gameplay_layer = null
	villagers.clear()
	predators.clear()
	resource_nodes.clear()
	_wilds_props.clear()
	if terrain == null:
		return
	if hud != null:
		hud.visible = true
	if camera_rig != null:
		camera_rig.input_blocked = state_panel_open
		if camera_rig.camera != null:
			camera_rig.camera.current = true
	gameplay_layer = Node3D.new()
	gameplay_layer.name = "Gameplay"
	add_child(gameplay_layer)
	_hero_spawn = terrain.cell_center_world(_selected_cell)
	hero = HeroController.new()
	hero.name = "Hero"
	gameplay_layer.add_child(hero)
	hero.setup(terrain)
	_hero_spawn = hero.find_clear_position(_hero_spawn)
	hero.place_at(_hero_spawn)
	hero.attack_performed.connect(_on_hero_attack)
	hero.interact_requested.connect(_on_hero_interact)
	hero.jumped.connect(_on_hero_jumped)
	hero.landed.connect(_on_hero_landed)
	hero.footstep.connect(_on_hero_footstep)
	hero_state = HeroState.new()
	hero_state.add_resource(&"wood", 2)
	hero_hud = HeroHud.new()
	hero_hud.name = "HeroHUD"
	add_child(hero_hud)
	hero_hud.setup()
	hero_hud.visible = false
	hero_hud.refresh(hero_state, "", _hero_quest_text())
	_spawn_villagers()
	_spawn_resources()
	_spawn_predators()
	if infinite_terrain != null:
		for key: Vector2i in infinite_terrain.chunks.keys():
			_on_wilds_chunk_generated(key, infinite_terrain.chunk_origin(key))


func _spawn_villagers() -> void:
	if civilization == null or gameplay_layer == null or terrain == null:
		return
	var roles: Array[StringName] = [&"elder", &"merchant", &"villager"]
	for si in range(civilization.settlements.size()):
		var settlement: Dictionary = civilization.settlements[si]
		var cell: Vector2i = settlement["cell"]
		var center: Vector3 = terrain.cell_center_world(cell)
		var state: Dictionary = civilization.states.get(settlement["state_id"], {})
		var state_index: int = maxi(civilization.state_order.find(settlement["state_id"]), 0)
		var color: Color = SettlementView.STATE_COLORS[
			clampi(state_index, 0, SettlementView.STATE_COLORS.size() - 1)]
		for vi in range(VILLAGERS_PER_SETTLEMENT):
			var h: int = _gameplay_hash(cell.x * 11 + si, cell.y * 7 + vi, 31)
			var angle: float = float(h % 628) / 100.0
			var radius: float = 3.2 + float((h / 7) % 26) / 10.0
			var pos := Vector3(center.x + cos(angle) * radius, 0.0,
				center.z + sin(angle) * radius)
			if not _walkable(pos):
				continue
			var villager := Villager.new()
			villager.name = "Villager_%d_%d" % [si, vi]
			gameplay_layer.add_child(villager)
			villager.setup(terrain, pos, roles[vi % roles.size()],
				VILLAGER_NAMES[h % VILLAGER_NAMES.size()], str(settlement["name"]),
				str(state.get("name", "")), state_index, color, h)
			villagers.append(villager)


func _spawn_resources() -> void:
	if gameplay_layer == null or terrain == null:
		return
	var anchors: Array[Vector3] = [_hero_spawn]
	if civilization != null:
		for settlement in civilization.settlements:
			anchors.append(terrain.cell_center_world(settlement["cell"]))
	for ai in range(anchors.size()):
		var anchor: Vector3 = anchors[ai]
		for ri in range(RESOURCE_NODES_PER_ANCHOR):
			var h: int = _gameplay_hash(ai * 13 + ri, ri * 29 + 5, 71)
			var angle: float = float(h % 628) / 100.0
			var radius: float = 9.0 + float((h / 7) % 14)
			var pos := Vector3(anchor.x + cos(angle) * radius, 0.0,
				anchor.z + sin(angle) * radius)
			if not _walkable(pos):
				continue
			var node := ResourceNode.new()
			node.name = "Resource_%d_%d" % [ai, ri]
			gameplay_layer.add_child(node)
			node.setup(terrain,
				ResourceNode.Kind.TREE if ri % 2 == 0 else ResourceNode.Kind.ROCK, pos, h)
			resource_nodes.append(node)


func _spawn_predators() -> void:
	if gameplay_layer == null or macro_world == null or hero == null or terrain == null:
		return
	var forest_cells: Array[Vector2i] = []
	for cz in range(macro_world.grid_height):
		for cx in range(macro_world.grid_width):
			var cell := Vector2i(cx, cz)
			var idx: int = macro_world.cell_index(cell)
			if macro_world.biome_id[idx] == MacroWorld.FOREST and macro_world.elevation[idx] > macro_world.sea_level:
				forest_cells.append(cell)
	var spawned: int = 0
	if not forest_cells.is_empty():
		var step: int = maxi(1, forest_cells.size() / HERO_MAX_PREDATORS)
		for i in range(0, forest_cells.size(), step):
			if spawned >= HERO_MAX_PREDATORS:
				break
			var center: Vector3 = terrain.cell_center_world(forest_cells[i])
			if _nearest_settlement_distance(center) < 20.0:
				continue
			_spawn_predator_at(center, spawned)
			spawned += 1
	if spawned == 0:
		_spawn_predator_at(_hero_spawn + Vector3(18.0, 0.0, 18.0), 0)


func _spawn_predator_at(pos: Vector3, index: int) -> void:
	if not _walkable(pos):
		return
	var h: int = _gameplay_hash(int(pos.x), int(pos.z), 97)
	var predator := Predator.new()
	predator.name = "Predator_%d" % index
	gameplay_layer.add_child(predator)
	predator.setup(terrain, pos, hero, h)
	predator.attacked_hero.connect(_on_hero_damaged)
	predators.append(predator)


func _on_wilds_chunk_generated(key: Vector2i, origin: Vector3) -> void:
	if gameplay_layer == null or terrain == null or _wilds_props.has(key):
		return
	var chunk_size: float = float(InfiniteTerrain.CHUNK_CELLS) * StrategyTerrain.CELL_WORLD
	var span: int = int(chunk_size - 12.0)
	var props: Array[Node3D] = []
	for i in range(2):
		var h: int = _gameplay_hash(key.x * 7 + i, key.y * 11 + i, 409)
		var px: float = origin.x + 6.0 + float(h % span)
		var pz: float = origin.z + 6.0 + float((h / 101) % span)
		if ProceduralWilds.height_at(_seed, px, pz) < 0.6:
			continue
		var biome: int = ProceduralWilds.biome_at(_seed, px, pz)
		var node := ResourceNode.new()
		node.name = "WildsResource_%d_%d_%d" % [key.x, key.y, i]
		gameplay_layer.add_child(node)
		node.setup(terrain, ResourceNode.Kind.TREE
			if (biome == MacroWorld.FOREST or biome == MacroWorld.PLAINS)
			else ResourceNode.Kind.ROCK, Vector3(px, 0.0, pz), h)
		resource_nodes.append(node)
		props.append(node)
	var predator_roll: int = _gameplay_hash(key.x, key.y, 419)
	if hero != null and predator_roll % 3 == 0:
		var px: float = origin.x + 8.0 + float(predator_roll % span)
		var pz: float = origin.z + 8.0 + float((predator_roll / 101) % span)
		if ProceduralWilds.height_at(_seed, px, pz) > 0.6:
			var predator := Predator.new()
			predator.name = "WildsPredator_%d_%d" % [key.x, key.y]
			gameplay_layer.add_child(predator)
			predator.setup(terrain, Vector3(px, 0.0, pz), hero, predator_roll)
			predator.attacked_hero.connect(_on_hero_damaged)
			predators.append(predator)
			props.append(predator)
	_wilds_props[key] = props


func _on_wilds_chunk_unloaded(key: Vector2i) -> void:
	var props: Array = _wilds_props.get(key, [])
	for node in props:
		if node is Predator:
			predators.erase(node)
		elif node is ResourceNode:
			resource_nodes.erase(node)
		if is_instance_valid(node):
			node.queue_free()
	_wilds_props.erase(key)


func _set_hero_mode(active: bool) -> void:
	if hero == null or hero_hud == null or hero_state == null:
		return
	if active and state_panel_open:
		_set_state_panel_open(false)
	hero_mode = active
	hero.set_active(active)
	if camera_rig != null:
		camera_rig.input_blocked = active or state_panel_open
		if camera_rig.camera != null:
			camera_rig.camera.current = not active
	if hud != null:
		hud.visible = not active
	hero_hud.visible = active
	if audio != null:
		audio.set_hero_mode(active)
	if active:
		_time_scale_index = 0
		if hud != null:
			hud.set_time_state(_paused, _current_scale())
		if infinite_terrain != null:
			infinite_terrain.update_focus(hero.position.x, hero.position.z, 8)
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hero_hud.refresh(hero_state, _hero_prompt(), _hero_quest_text())
	else:
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if state_panel_open:
			_set_state_panel_open(false)


func _use_potion() -> void:
	if hero_state == null or hero_hud == null:
		return
	if hero_state.use_potion():
		if audio != null:
			audio.play(&"pickup", -8.0)
		hero_hud.show_message("Зелье выпито · здоровье %d" % int(round(hero_state.health)))
	else:
		hero_hud.show_message("Нет зелья или здоровье полное")


func _hero_quest_text() -> String:
	if hero_state == null:
		return ""
	var text: String = hero_state.quest_text()
	var objective: String = _hero_objective()
	if objective != "":
		text += "\n" + objective
	return text


func _hero_objective() -> String:
	if civilization == null or hero == null or terrain == null or civilization.settlements.is_empty():
		return ""
	var best: float = INF
	var settlement_name := ""
	for settlement in civilization.settlements:
		var center: Vector3 = terrain.cell_center_world(settlement["cell"])
		var d: float = Vector2(center.x - hero.position.x, center.z - hero.position.z).length()
		if d < best:
			best = d
			settlement_name = str(settlement["name"])
	return "Ближайшее поселение: %s · %d м" % [settlement_name, int(round(best))]


func _on_hero_jumped() -> void:
	if audio != null:
		audio.play(&"jump", -10.0)


func _on_hero_landed() -> void:
	if audio != null:
		audio.play(&"land", -10.0)


func _on_hero_footstep() -> void:
	if audio == null or hero == null or terrain == null:
		return
	_step_counter += 1
	var on_stone: bool = false
	var cell: Vector2i = terrain.world_to_cell(hero.position.x, hero.position.z)
	if macro_world != null and macro_world.in_bounds_cell(cell):
		var biome: int = macro_world.biome_id[macro_world.cell_index(cell)]
		on_stone = biome == MacroWorld.MOUNTAINS or biome == MacroWorld.DESERT
	audio.play(&"step_stone" if on_stone else &"step_grass", -16.0,
		1.0 + float(_step_counter % 3) * 0.05)


func _hero_prompt() -> String:
	if hero == null or not hero_mode:
		return ""
	var best: String = ""
	var best_dist: float = INF
	for villager in villagers:
		if not is_instance_valid(villager):
			continue
		var d: float = hero.position.distance_to(villager.position)
		if d < 3.2 and d < best_dist:
			best_dist = d
			best = villager.interaction_prompt()
	for node in resource_nodes:
		if not is_instance_valid(node):
			continue
		var d: float = hero.position.distance_to(node.position)
		if d < 2.8 and d < best_dist:
			best_dist = d
			best = node.interaction_prompt()
	return best


func _on_hero_interact() -> void:
	if hero == null or hero_state == null or hero_hud == null:
		return
	var nearest_villager: Villager = null
	var best: float = 3.2
	for villager in villagers:
		if not is_instance_valid(villager):
			continue
		var d: float = hero.position.distance_to(villager.position)
		if d < best:
			best = d
			nearest_villager = villager
	if nearest_villager != null:
		_talk_to(nearest_villager)
		return
	var nearest_node: ResourceNode = null
	best = 2.8
	for node in resource_nodes:
		if not is_instance_valid(node):
			continue
		var d: float = hero.position.distance_to(node.position)
		if d < best:
			best = d
			nearest_node = node
	if nearest_node != null:
		var amount: int = nearest_node.harvest()
		if amount > 0:
			var res_id: StringName = nearest_node.resource_id()
			hero_state.add_resource(res_id, amount)
			if audio != null:
				audio.play(&"hit_wood", -6.0, 1.25 if res_id == &"stone" else 1.0)
				audio.play(&"pickup", -10.0)
			hero_hud.show_message("Получено: %s +%d" % [
				"дерево" if res_id == &"wood" else "камень", amount])
		else:
			hero_hud.show_message("Ресурс ещё восстанавливается")


func _talk_to(villager: Villager) -> void:
	if villager == null or hero_state == null or hero_hud == null:
		return
	villager.talk()
	if audio != null:
		audio.play(&"talk", -8.0)
	match villager.role:
		&"elder":
			if hero_state.quest_stage == HeroState.QUEST_NONE:
				hero_state.accept_quest()
				hero_hud.show_message("Старейшина: «Принеси %d дерева — награда %d монет»" % [
					HeroState.QUEST_TARGET, HeroState.QUEST_REWARD])
			elif hero_state.quest_stage == HeroState.QUEST_ACTIVE:
				if hero_state.complete_quest():
					if audio != null:
						audio.play(&"quest", -5.0)
					hero_hud.show_message("Задание выполнено! +%d монет, уровень %d" % [
						HeroState.QUEST_REWARD, hero_state.level])
				else:
					hero_hud.show_message("Старейшина: «Дерево %d/%d»" % [
						hero_state.resource_count(&"wood"), HeroState.QUEST_TARGET])
			else:
				hero_hud.show_message("Старейшина: «Мир живёт своей жизнью, путник»")
		&"merchant":
			var earned: int = hero_state.sell_all(&"wood", 2)
			if earned > 0:
				if audio != null:
					audio.play(&"coin", -6.0)
				hero_hud.show_message("Торговец купил дерево: +%d монет" % earned)
			elif hero_state.buy_blade():
				if audio != null:
					audio.play(&"coin", -6.0)
				hero_hud.show_message("Куплен лучший клинок · урон %d" % int(hero_state.attack_damage()))
			elif hero_state.buy_potion():
				if audio != null:
					audio.play(&"coin", -6.0)
				hero_hud.show_message("Куплено зелье (%d в сумке)" % hero_state.potions)
			else:
				hero_hud.show_message("Торговец: «Принеси дерево или монеты»")
		_:
			hero_hud.show_message("%s из %s: «Государство %s растёт»" % [
				villager.display_name, villager.settlement_name, villager.state_name])


func _on_hero_attack() -> void:
	if hero == null or hero_state == null:
		return
	if audio != null:
		audio.play(&"swing", -9.0)
	var forward: Vector3 = hero.forward_dir()
	var damage: float = hero_state.attack_damage()
	for predator in predators:
		if not is_instance_valid(predator) or not predator.is_alive():
			continue
		var to: Vector3 = predator.position - hero.position
		to.y = 0.0
		if to.length() > 3.4:
			continue
		if to.length() > 0.01 and forward.dot(to.normalized()) < 0.1:
			continue
		if predator.take_hit(damage):
			hero_state.coins += 5
			if audio != null:
				audio.play(&"hit_flesh", -4.0)
			if hero_hud != null:
				hero_hud.show_message("Хищник повержен · +5 монет")


func _on_hero_damaged(amount: float) -> void:
	if hero_state == null or hero == null:
		return
	if audio != null:
		audio.play(&"growl", -10.0)
	hero.flash_hit()
	if hero_state.take_damage(amount):
		_respawn_hero()
	elif hero_hud != null:
		hero_hud.show_message("Удар! Здоровье %d" % int(round(hero_state.health)))


func _respawn_hero() -> void:
	if hero_state == null or hero == null:
		return
	hero_state.heal(hero_state.max_health)
	hero_state.coins = maxi(0, hero_state.coins - 5)
	hero.place_at(_hero_spawn)
	hero.vertical_offset = 0.0
	hero.vertical_velocity = 0.0
	if audio != null:
		audio.play(&"land", -6.0)
	if hero_hud != null:
		hero_hud.show_message("Герой возрождён у поселения (−5 монет)")


func _restore_hero_state(data: Dictionary) -> void:
	if hero == null or hero_state == null:
		return
	var raw_state: Variant = data.get("state", {})
	if typeof(raw_state) == TYPE_DICTIONARY:
		hero_state.deserialize(raw_state)
	var raw_pos: Variant = data.get("position", {})
	if typeof(raw_pos) == TYPE_DICTIONARY:
		hero.apply_state(raw_pos)
	if bool(data.get("mode", false)):
		_set_hero_mode(true)
	if hero_hud != null:
		hero_hud.refresh(hero_state, _hero_prompt(), _hero_quest_text())


func _on_cell_selected(cell: Vector2i) -> void:
	if not macro_world.in_bounds_cell(cell):
		return
	_selected_cell = cell
	if hud != null:
		hud.set_selected_info(_selection_text())


func _selection_text() -> String:
	if macro_world == null or not macro_world.in_bounds_cell(_selected_cell):
		return "Клетка не выбрана"
	var region: Dictionary = macro_world.get_region(_selected_cell)
	var biome := StringName(str(region.get("biome", &"")))
	var biome_ru: String = str(StrategyHud.BIOME_RU.get(biome, str(biome)))
	var temp_c: int = int(round(lerpf(-25.0, 40.0, float(region.get("temperature", 0.5)))))
	var moist: int = int(round(float(region.get("moisture", 0.5)) * 100.0))
	var river_text: String = " · река" if bool(region.get("river", false)) else ""
	var lines: Array[String] = [
		"КЛЕТКА %d, %d · %s" % [_selected_cell.x, _selected_cell.y, biome_ru],
		"Высота %d · %d°C · влажность %d%%%s" % [int(region.get("height", 0)), temp_c, moist, river_text],
	]
	var found_settlement := false
	if civilization != null:
		for settlement in civilization.settlements:
			if settlement["cell"] == _selected_cell:
				found_settlement = true
				var state: Dictionary = civilization.states.get(settlement["state_id"], {})
				lines.append("Поселение: %s" % str(settlement["name"]))
				lines.append("Государство: %s · население %d" % [
					str(state.get("name", "—")), int(settlement["population"])])
				break
	if not found_settlement:
		lines.append("Государство: —")
	if evolution != null:
		var idx: int = macro_world.cell_index(_selected_cell)
		var species_lines: Array[String] = []
		for sid in evolution.order:
			var sp: Dictionary = evolution.species[sid]
			if bool(sp["extinct"]):
				continue
			var pop: PackedInt32Array = sp["population"]
			if pop[idx] > 0:
				var mark: String = " (разумный)" if bool(sp["sapient"]) else ""
				species_lines.append("%s%s — %d" % [str(sp["name"]), mark, pop[idx]])
		lines.append("Жизнь: " + ("; ".join(species_lines) if not species_lines.is_empty() else "—"))
	return "\n".join(lines)


func _refresh_weather(force: bool = false) -> void:
	if clock == null or macro_world == null:
		return
	var cell: Vector2i = _selected_cell
	if hero_mode and hero != null and terrain != null:
		var hero_cell: Vector2i = terrain.world_to_cell(hero.position.x, hero.position.z)
		if hero_cell.x >= 0:
			cell = hero_cell
	elif camera_rig != null and terrain != null:
		var cam_cell: Vector2i = terrain.world_to_cell(camera_rig.focus.x, camera_rig.focus.y)
		if cam_cell.x >= 0:
			cell = cam_cell
	if not macro_world.in_bounds_cell(cell):
		return
	var day: int = clock.day()
	if not force and cell == _weather_cell and day == _weather_day and not _weather.is_empty():
		return
	_weather_cell = cell
	_weather_day = day
	_weather = WeatherSystem.weather_at(_seed, day, cell, macro_world)


func _update_environment() -> void:
	if world_env == null or sun == null:
		return
	var season: int = WeatherSystem.season_index_for_day(clock.day()) if clock != null else 1
	season_index = season
	var hour_angle: float = (day_phase - 0.25) * TAU
	var sun_h: float = sin(hour_angle)
	var daylight: float = clampf(sun_h, 0.0, 1.0)
	var night: float = clampf(-sun_h, 0.0, 1.0)
	var precip: float = clampf(float(_weather.get("precipitation", 0.0)), 0.0, 1.0)
	var kind := StringName(str(_weather.get("kind", &"clear")))
	var overcast: float = clampf(precip * 0.9, 0.0, 0.65)
	var snowfall: float = precip if kind == &"snow" else (0.22 if season == 3 else 0.0)
	var season_key: String = "%d|%.2f" % [season, snowfall]
	if season_key != _season_key:
		_season_key = season_key
		MaterialLibrary.apply_season(season, snowfall)
	# Рассвет/утро/полдень/закат/ночь: солнце идёт по дуге, ночью светит луна.
	var sun_pitch: float = -lerp(8.0, 58.0, daylight)
	sun.rotation_degrees = Vector3(sun_pitch if daylight > 0.0 else -50.0, 35.0, 0.0)
	var low_sun: float = clampf(1.0 - absf(sun_h) / 0.30, 0.0, 1.0)
	sun.light_color = Color(1.0, 0.93, 0.80).lerp(Color(1.0, 0.56, 0.30), low_sun)
	sun.light_energy = (0.22 + 1.48 * daylight) * (1.0 - overcast * 0.42)
	if fill_light != null:
		var moon_w: float = smoothstep(0.0, 0.3, night)
		fill_light.light_color = Color(0.95, 0.72, 0.50).lerp(Color(0.42, 0.55, 0.88), moon_w)
		fill_light.light_energy = (0.38 * (1.0 - overcast * 0.30)) * (1.0 - moon_w) + 0.34 * moon_w
	var env: Environment = world_env.environment
	if env == null:
		return
	var day_w: float = smoothstep(0.0, 0.28, sun_h)
	var night_w: float = smoothstep(0.0, 0.22, -sun_h)
	var dusk_w: float = clampf(1.0 - absf(sun_h) / 0.32, 0.0, 1.0)
	var sky_top: Color = Color(0.02, 0.04, 0.12).lerp(Color(0.22, 0.44, 0.74), day_w) \
		.lerp(Color(0.26, 0.22, 0.42), dusk_w * 0.75)
	var sky_horizon: Color = Color(0.07, 0.10, 0.20).lerp(Color(0.98, 0.80, 0.58), day_w) \
		.lerp(Color(1.0, 0.52, 0.26), dusk_w * 0.85)
	if overcast > 0.0:
		var cloud_top := Color(0.28, 0.26, 0.24) if kind != &"snow" else Color(0.52, 0.50, 0.48)
		var cloud_horizon := Color(0.50, 0.46, 0.42) if kind != &"snow" else Color(0.74, 0.72, 0.70)
		cloud_top = cloud_top.lerp(Color(0.05, 0.06, 0.09), night_w * 0.8)
		cloud_horizon = cloud_horizon.lerp(Color(0.10, 0.12, 0.18), night_w * 0.8)
		sky_top = sky_top.lerp(cloud_top, overcast)
		sky_horizon = sky_horizon.lerp(cloud_horizon, overcast)
	var flash: float = weather_fx.flash_level() if weather_fx != null else 0.0
	if flash > 0.0:
		sky_top = sky_top.lerp(Color(0.85, 0.88, 1.0), flash * 0.8)
		sky_horizon = sky_horizon.lerp(Color(0.95, 0.95, 1.0), flash * 0.8)
	if _sky_material != null:
		_sky_material.set_shader_parameter("top_color", sky_top)
		_sky_material.set_shader_parameter("horizon_color", sky_horizon)
		_sky_material.set_shader_parameter("ground_color", sky_horizon.darkened(0.55))
		_sky_material.set_shader_parameter("cloud_cover", clampf(0.28 + overcast * 0.85, 0.0, 1.0))
	env.fog_light_color = sky_horizon.lerp(Color(0.30, 0.34, 0.46), night_w * 0.5)
	env.ambient_light_color = Color(0.92, 0.78, 0.60).lerp(Color(0.55, 0.55, 0.60), overcast) \
		.lerp(Color(0.14, 0.18, 0.32), night_w * 0.85)
	env.ambient_light_energy = (0.85 - overcast * 0.18) * (1.0 - night_w * 0.68) + flash * 0.9


func _atmosphere_focus() -> Vector3:
	if hero_mode and hero != null:
		return hero.position
	if camera_rig != null and terrain != null:
		return Vector3(camera_rig.focus.x, terrain.sample_height(camera_rig.focus.x, camera_rig.focus.y),
			camera_rig.focus.y)
	return _hero_spawn


func _tick_atmosphere(delta: float) -> void:
	if not _paused:
		day_phase = fposmod(day_phase + delta / DAY_CYCLE_SECONDS, 1.0)
	if clock != null:
		season_index = WeatherSystem.season_index_for_day(clock.day())
	var focus: Vector3 = _atmosphere_focus()
	if weather_fx != null:
		weather_fx.update_focus(focus)
		var precip: float = clampf(float(_weather.get("precipitation", 0.0)), 0.0, 1.0)
		var wind: float = clampf(float(_weather.get("wind", 0.0)), 0.0, 1.0)
		var kind := StringName(str(_weather.get("kind", &"clear")))
		var sun_h: float = sin((day_phase - 0.25) * TAU)
		weather_fx.update_atmosphere(kind, precip, wind, season_index,
			clampf(-sun_h, 0.0, 1.0), delta)
	if audio != null:
		audio.set_focus(focus)
		_audio_env_timer += delta
		if _audio_env_timer >= 0.25:
			_audio_env_timer = 0.0
			_update_audio_environment(focus)


func _update_audio_environment(focus: Vector3) -> void:
	if audio == null or terrain == null:
		return
	var cell: Vector2i = terrain.world_to_cell(focus.x, focus.z)
	var biome: int = MacroWorld.PLAINS
	if cell.x >= 0 and macro_world != null and macro_world.in_bounds_cell(cell):
		biome = macro_world.biome_id[macro_world.cell_index(cell)]
	elif cell.x >= 0:
		biome = ProceduralWilds.biome_at(_seed, focus.x, focus.z)
	var sun_h: float = sin((day_phase - 0.25) * TAU)
	var precip: float = clampf(float(_weather.get("precipitation", 0.0)), 0.0, 1.0)
	var wind: float = clampf(float(_weather.get("wind", 0.0)), 0.0, 1.0)
	var kind := StringName(str(_weather.get("kind", &"clear")))
	audio.set_environment(biome, season_index, kind, clampf(-sun_h, 0.0, 1.0), precip, wind)


func _on_thunder_struck() -> void:
	if audio != null:
		audio.play(&"thunder", -2.0, 0.9 + float(weather_fx._storm_counter % 3) * 0.06)


func _refresh_audio_settlements() -> void:
	if audio == null:
		return
	var positions: Array = []
	if settlement_layer != null:
		for child in settlement_layer.get_children():
			if child is Node3D:
				positions.append((child as Node3D).global_position)
	audio.set_settlement_positions(positions)


func _refresh_hud() -> void:
	if hud == null:
		return
	hud.set_datetime(clock, _weather)
	hud.refresh_biosphere()
	hud.set_time_state(_paused, _current_scale())
	hud.set_selected_info(_selection_text())


func _process(delta: float) -> void:
	if clock != null and not _paused:
		_time_accumulator += delta * float(SimulationClock.MICRO_HZ) * float(_current_scale())
		var steps: int = int(floor(_time_accumulator))
		if steps > 0:
			_time_accumulator -= float(steps)
			clock.advance_micro(steps)
	_update_months(MAX_MONTH_STEPS_PER_FRAME)
	if infinite_terrain != null:
		if hero_mode and hero != null:
			infinite_terrain.update_focus(hero.position.x, hero.position.z)
		elif camera_rig != null:
			infinite_terrain.update_focus(camera_rig.focus.x, camera_rig.focus.y)
	_refresh_weather()
	_tick_atmosphere(delta)
	_update_environment()
	_hud_timer += delta
	if _hud_timer >= 0.15:
		_hud_timer = 0.0
		_refresh_hud()
	if hero_mode and hero_hud != null and hero_state != null:
		hero_hud.refresh(hero_state, _hero_prompt(), _hero_quest_text())


func _update_months(max_steps: int) -> void:
	if clock == null or world_sim == null:
		return
	var target_month: int = clock.day() / 30
	var steps: int = 0
	while evolution.month_index < target_month and steps < max_steps:
		world_sim.tick_month()
		steps += 1
		_collect_new_events()
	if steps > 0:
		_ensure_player_state()
		_sync_settlements()
		if evolution.month_index - _fauna_month >= 6:
			_sync_fauna()
		if state_panel_open and state_panel != null:
			state_panel.refresh()
		_refresh_hud()


func _advance_years(years: int) -> void:
	if world_sim == null or clock == null:
		return
	var months: int = years * 12
	clock.advance_days(months * 30)
	for i in range(months):
		world_sim.tick_month()
		_collect_new_events()
	_ensure_player_state()
	_sync_settlements()
	_sync_fauna()
	if state_panel_open and state_panel != null:
		state_panel.refresh()
	_refresh_weather(true)
	_update_environment()
	_refresh_hud()
	if hud != null:
		hud.show_status("Прошло %d лет: %s" % [years, _world_summary()])


func _world_summary() -> String:
	var states: int = civilization.state_order.size() if civilization != null else 0
	var settlements: int = civilization.settlements.size() if civilization != null else 0
	return "государств %d, поселений %d, видов %d" % [states, settlements, evolution.order.size() if evolution != null else 0]


func _input_key(event: InputEvent) -> int:
	if event is InputEventKey:
		var key_event: InputEventKey = event
		return key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
	return 0


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: int = _input_key(event)
	if key == KEY_F or key == KEY_TAB:
		_set_hero_mode(not hero_mode)
		return
	if key == KEY_G:
		_set_state_panel_open(not state_panel_open)
		return
	if state_panel_open:
		if key == KEY_ESCAPE:
			_set_state_panel_open(false)
		return
	if hero_mode:
		match key:
			KEY_ESCAPE:
				_set_hero_mode(false)
			KEY_T:
				_on_speed_cycle()
			KEY_R:
				_use_potion()
			KEY_F5:
				_save_game()
			KEY_F9:
				_load_game()
		return
	match key:
		KEY_T:
			_on_speed_cycle()
		KEY_SPACE:
			_on_pause_toggled()
		KEY_ESCAPE:
			if state_panel_open:
				_set_state_panel_open(false)
		KEY_F5:
			_save_game()
		KEY_F9:
			_load_game()


func _on_pause_toggled() -> void:
	_paused = not _paused
	if audio != null:
		audio.play(&"click", -14.0)
	if hud != null:
		hud.set_time_state(_paused, _current_scale())
		hud.show_status("Пауза" if _paused else "Симуляция продолжена")


func _on_speed_cycle() -> void:
	_time_scale_index = (_time_scale_index + 1) % TIME_SCALES.size()
	if audio != null:
		audio.play(&"click", -14.0)
	if hud != null:
		hud.set_time_state(_paused, _current_scale())
		hud.show_status("Скорость времени: %d×" % _current_scale())


func _on_era_skip() -> void:
	_advance_years(10)


func _set_state_panel_open(open: bool) -> void:
	if open and civilization == null:
		return
	if audio != null:
		audio.play(&"click", -14.0)
	state_panel_open = open
	if camera_rig != null:
		camera_rig.input_blocked = open or hero_mode
	if hero != null and hero_mode:
		hero.set_active(not open)
	if hero_mode and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	if open:
		if state_panel == null:
			state_panel = StatePanel.new()
			state_panel.name = "StatePanel"
			add_child(state_panel)
			_connect_state_panel()
		_ensure_player_state()
		state_panel.setup(civilization, macro_world, civilization.player_state_id)
		state_panel.visible = true
	else:
		if state_panel != null:
			state_panel.visible = false


func _connect_state_panel() -> void:
	state_panel.close_requested.connect(func() -> void: _set_state_panel_open(false))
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
	_refresh_hud()


func _on_panel_tax_change(p_state_id: StringName, delta: float) -> void:
	if civilization == null or not civilization.states.has(p_state_id):
		return
	var rate: float = float(civilization.states[p_state_id]["tax_rate"])
	var new_rate: float = clampf(rate + delta, 0.0, 0.5)
	if civilization.set_tax_rate(p_state_id, new_rate) and hud != null:
		hud.show_status("Ставка налога: %d%%" % int(round(new_rate * 100.0)))
	_refresh_panel_and_hud()


func _on_panel_law_toggle(p_state_id: StringName, law_id: StringName) -> void:
	if civilization != null and civilization.toggle_law(p_state_id, law_id) and hud != null:
		hud.show_status("Закон изменён: %s" % str(law_id))
	_refresh_panel_and_hud()


func _on_panel_research(p_state_id: StringName, tech_id: StringName) -> void:
	if civilization != null and civilization.set_research(p_state_id, tech_id) and hud != null:
		hud.show_status("Исследование: %s" % str(tech_id))
	_refresh_panel_and_hud()


func _on_panel_trade(p_state_id: StringName, target_id: StringName) -> void:
	var ok: bool = civilization != null and civilization.propose_trade(p_state_id, target_id)
	if hud != null:
		hud.show_status("Торговое соглашение заключено" if ok else "Отказ: нужны хорошие отношения и мир")
	_refresh_panel_and_hud()


func _on_panel_war(p_state_id: StringName, target_id: StringName) -> void:
	var ok: bool = civilization != null and civilization.declare_war(p_state_id, target_id)
	if hud != null:
		hud.show_status("Война объявлена" if ok else "Война невозможна")
	_refresh_panel_and_hud()


func _on_panel_peace(p_state_id: StringName, target_id: StringName) -> void:
	var ok: bool = civilization != null and civilization.propose_peace(p_state_id, target_id)
	if hud != null:
		hud.show_status("Мир заключён" if ok else "Мир отклонён")
	_refresh_panel_and_hud()


func _on_panel_recruit(p_state_id: StringName) -> void:
	var ok: bool = civilization != null and civilization.recruit_army(p_state_id, 5)
	if hud != null:
		hud.show_status("Нанято 5 солдат" if ok else "Недостаточно казны для найма")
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
	var ok: bool = target_cell.x >= 0 and civilization.army_step_toward(p_state_id, target_cell)
	if hud != null:
		hud.show_status("Армия продвинулась" if ok else "Армия не может шагнуть к цели")
	_refresh_panel_and_hud()


func _on_panel_state_selected(p_state_id: StringName) -> void:
	if civilization != null and civilization.set_player_state(p_state_id):
		if state_panel != null:
			state_panel.state_id = p_state_id
		if hud != null:
			hud.show_status("Выбрано государство: %s" % str(civilization.states[p_state_id]["name"]))
	_refresh_panel_and_hud()


func _save_game() -> void:
	if macro_world == null or clock == null or evolution == null or civilization == null:
		return
	if audio != null:
		audio.play(&"click", -14.0)
	var camera_state: Dictionary = camera_rig.get_state() if camera_rig != null else {}
	var hero_data: Dictionary = {}
	if hero != null and hero_state != null:
		hero_data = {
			"state": hero_state.serialize(),
			"position": hero.get_state(),
			"mode": hero_mode,
		}
	var data: Dictionary = StrategySaveManager.build_state(
		macro_world, clock, evolution, civilization, camera_state, _selected_cell, hero_data)
	var error: Error = StrategySaveManager.save_atomic(_save_path, data)
	if hud != null:
		hud.show_status("Сохранено: %s" % _save_path if error == OK else "Ошибка сохранения: код %d" % error)


func _load_game() -> void:
	if audio != null:
		audio.play(&"click", -14.0)
	var loaded: Dictionary = StrategySaveManager.load_save(_save_path)
	if loaded.is_empty():
		if hud != null:
			hud.show_status("Сохранение не найдено или повреждено")
		return
	var meta: Dictionary = loaded["world"]
	if int(meta.get("generator_version", -1)) != MacroWorld.GENERATOR_VERSION:
		if hud != null:
			hud.show_status("Несовместимая версия генератора мира")
		return
	var new_macro := MacroWorld.new(int(meta["seed"]), int(meta["size_x"]), int(meta["size_z"]),
		int(meta["height"]), int(meta["sea_level"]), int(meta["cell_size"]))
	var new_evolution := EvolutionEngine.new(int(meta["seed"]), new_macro, [], false)
	if not new_evolution.deserialize_state(loaded["evolution"]):
		if hud != null:
			hud.show_status("Повреждена эволюция в сохранении")
		return
	var tech := TechnologyRegistry.new()
	tech.load_from_file()
	var new_civilization := CivilizationEngine.new(int(meta["seed"]), new_macro, tech, false)
	if not new_civilization.deserialize_state(loaded["civilization"]):
		if hud != null:
			hud.show_status("Повреждена цивилизация в сохранении")
		return
	var new_clock := SimulationClock.new()
	if not new_clock.deserialize(loaded["clock"]):
		if hud != null:
			hud.show_status("Повреждены часы в сохранении")
		return
	var new_sim := WorldSimulation.new(int(meta["seed"]), new_macro, false)
	new_sim.evolution = new_evolution
	new_sim.civilization = new_civilization
	_seed = int(meta["seed"])
	macro_world = new_macro
	world_sim = new_sim
	evolution = new_evolution
	civilization = new_civilization
	clock = new_clock
	_build_presentation_nodes()
	_selected_cell = _cell_from_saved(loaded["selected_cell"])
	if not macro_world.in_bounds_cell(_selected_cell):
		_selected_cell = Vector2i(macro_world.grid_width / 2, macro_world.grid_height / 2)
	_chronicle.clear()
	_chronicle.append("Мир загружен из сохранения")
	_last_evo_event_key = _last_event_key_of(evolution.events)
	_last_civ_event_key = _last_event_key_of(civilization.events)
	_weather_cell = Vector2i(-999999, -999999)
	_weather_day = -1
	_fauna_month = -999999
	_paused = false
	_time_scale_index = DEFAULT_TIME_SCALE_INDEX
	_time_accumulator = 0.0
	_ensure_player_state()
	_sync_settlements()
	_sync_fauna()
	if camera_rig != null:
		camera_rig.setup(terrain)
		camera_rig.apply_state(loaded["camera"])
		camera_rig.input_blocked = state_panel_open
	if hud != null:
		hud.setup(macro_world, evolution, civilization)
		hud.set_time_state(_paused, _current_scale())
		hud.set_chronicle(_chronicle)
	if state_panel != null:
		state_panel.setup(civilization, macro_world, civilization.player_state_id)
		state_panel.visible = state_panel_open
	_rebuild_gameplay()
	if loaded.has("hero") and typeof(loaded["hero"]) == TYPE_DICTIONARY:
		_restore_hero_state(loaded["hero"])
	_refresh_weather(true)
	_tick_atmosphere(0.0)
	_update_environment()
	_refresh_hud()
	if hud != null:
		hud.show_status("Мир загружен из сохранения")


func _cell_from_saved(raw: Variant) -> Vector2i:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() != 2:
		return Vector2i(-1, -1)
	return Vector2i(int(raw[0]), int(raw[1]))
