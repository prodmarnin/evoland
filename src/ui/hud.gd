class_name GameHud
extends CanvasLayer
# HUD персонажа: время/дата/скорость, позиция, FPS, хотбар 9 слотов, подсказки, статус.

var inventory: Inventory = null
var clock: SimulationClock = null
var player: PlayerController = null
var registry: BlockRegistry = null
var evolution: EvolutionEngine = null
var civilization: CivilizationEngine = null
var creatures: CreatureManager = null
var weather: Dictionary = {}

var _built: bool = false
var _status_label: Label
var _help_label: Label
var _message_label: Label
var _crosshair: ColorRect
var _hotbar: HBoxContainer
var _slot_panels: Array[PanelContainer] = []
var _slot_labels: Array[Label] = []
var _style_normal: StyleBoxFlat
var _style_selected: StyleBoxFlat
var _status_message: String = ""
var _status_until_msec: int = 0

const SEASON_NAMES := {
	&"spring": "весна",
	&"summer": "лето",
	&"autumn": "осень",
	&"winter": "зима",
}


func _ready() -> void:
	_build()


func _style_label(label: Label, font_size: int) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.92))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_slot_styles() -> void:
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.07, 0.08, 0.1, 0.78)
	_style_normal.border_color = Color(0.3, 0.35, 0.42, 0.9)
	_style_normal.border_width_left = 1
	_style_normal.border_width_right = 1
	_style_normal.border_width_top = 1
	_style_normal.border_width_bottom = 1
	_style_normal.corner_radius_top_left = 4
	_style_normal.corner_radius_top_right = 4
	_style_normal.corner_radius_bottom_left = 4
	_style_normal.corner_radius_bottom_right = 4
	_style_selected = _style_normal.duplicate()
	_style_selected.bg_color = Color(0.14, 0.12, 0.07, 0.88)
	_style_selected.border_color = Color(0.95, 0.78, 0.35, 1.0)
	_style_selected.border_width_left = 2
	_style_selected.border_width_right = 2
	_style_selected.border_width_top = 2
	_style_selected.border_width_bottom = 2


func _build() -> void:
	if _built:
		return
	_built = true
	_build_slot_styles()

	_status_label = Label.new()
	_status_label.position = Vector2(12.0, 8.0)
	_status_label.size = Vector2(1100.0, 110.0)
	_style_label(_status_label, 15)
	add_child(_status_label)

	_help_label = Label.new()
	_help_label.text = "WASD — движение, Space — прыжок, Shift — бег, V — 1/3 лицо\n" \
		+ "ЛКМ — сломать блок, ПКМ — поставить, 1–9 — слот, C — крафт, G — государство\n" \
		+ "F5 — сохранить, F9 — загрузить, T — скорость времени, Esc — курсор"
	_style_label(_help_label, 13)
	add_child(_help_label)

	_message_label = Label.new()
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.visible = false
	_style_label(_message_label, 16)
	add_child(_message_label)

	_crosshair = ColorRect.new()
	_crosshair.color = Color(1.0, 1.0, 1.0, 0.85)
	_crosshair.size = Vector2(4.0, 4.0)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair)

	_hotbar = HBoxContainer.new()
	_hotbar.add_theme_constant_override("separation", 4)
	_hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hotbar)
	for i in range(9):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(96.0, 46.0)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", _style_normal)
		var label := Label.new()
		label.custom_minimum_size = Vector2(88.0, 40.0)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.92))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(label)
		_hotbar.add_child(panel)
		_slot_panels.append(panel)
		_slot_labels.append(label)
	refresh()


func show_status(text: String) -> void:
	_status_message = text
	_status_until_msec = Time.get_ticks_msec() + 2800
	if _built:
		_message_label.text = text
		_message_label.visible = true


func _environment_line() -> String:
	var parts: Array[String] = []
	if not weather.is_empty():
		var kind := StringName(str(weather.get("kind", &"clear")))
		var temp_c: int = int(round(lerpf(-25.0, 40.0, float(weather.get("temperature", 0.5)))))
		var wind_pct: int = int(round(clampf(float(weather.get("wind", 0.0)), 0.0, 1.0) * 100.0))
		parts.append("погода: %s, %d°C, ветер %d%%" % [WeatherSystem.weather_name(kind), temp_c, wind_pct])
	if evolution != null:
		var alive: int = 0
		var sapient: int = 0
		var total: int = 0
		for rec in evolution.species_snapshot():
			if bool(rec["extinct"]):
				continue
			alive += 1
			total += int(rec["total_population"])
			if bool(rec["sapient"]):
				sapient += 1
		parts.append("виды: %d (разумных %d), жизнь: %d, месяц: %d" % [alive, sapient, total, evolution.month_index])
	if creatures != null:
		parts.append("существ рядом: %d" % creatures.get_creature_count())
	if civilization != null:
		parts.append("государства: %d, поселения: %d" % [
			civilization.state_order.size(), civilization.settlements.size()])
	if parts.is_empty():
		return "мир: —"
	return " | ".join(parts)


func refresh() -> void:
	if not _built:
		return
	var viewport_size := Vector2(1280.0, 720.0)
	if is_inside_tree():
		viewport_size = get_viewport().get_visible_rect().size
	_crosshair.position = viewport_size * 0.5 - Vector2(2.0, 2.0)
	_help_label.position = Vector2(12.0, viewport_size.y - 92.0)

	if clock != null:
		var parts: Dictionary = clock.calendar_parts()
		var fraction: float = TimeOfDay.fraction_of_day(clock.micro_tick())
		var time_text: String = TimeOfDay.clock_text(fraction)
		var season_key := StringName(str(parts.get("season_name", &"")))
		var season_text: String = SEASON_NAMES.get(season_key, str(season_key))
		var line1 := "EVOLAND • %s • %d г., %d мес., %d дн. (%s) • скорость %d×" % [
			time_text, int(parts.get("year", 1)), int(parts.get("month", 1)),
			int(parts.get("day", 1)), season_text, clock.time_scale,
		]
		var pos_text := "позиция: —"
		var chunks_text := "чанки: —"
		if player != null and is_instance_valid(player):
			var p: Vector3 = player.global_position
			pos_text = "позиция: %.1f, %.1f, %.1f" % [p.x, p.y, p.z]
			if player.streamer != null:
				chunks_text = "чанки: %d (очередь %d)" % [
					player.streamer.get_loaded_count(), player.streamer.get_pending_count(),
				]
		var env_line := _environment_line()
		_status_label.text = "%s\n%s | %s | FPS: %d\n%s" % [
			line1, pos_text, chunks_text, Engine.get_frames_per_second(), env_line,
		]
	else:
		_status_label.text = "EVOLAND"

	var now := Time.get_ticks_msec()
	if now <= _status_until_msec and _status_message != "":
		_message_label.text = _status_message
		_message_label.visible = true
		_message_label.reset_size()
		_message_label.position = Vector2(viewport_size.x * 0.5 - _message_label.size.x * 0.5, viewport_size.y - 120.0)
	else:
		_message_label.visible = false

	if inventory != null:
		for i in range(9):
			var slot: Dictionary = inventory.get_slot(i)
			var count: int = int(slot.get("count", 0))
			if count > 0:
				var item_id := StringName(str(slot.get("id", "")))
				var display_name: String = str(item_id)
				if registry != null:
					var numeric_id: int = registry.get_id(item_id)
					if numeric_id >= 0:
						display_name = registry.get_display_name(numeric_id)
				_slot_labels[i].text = "%d\n%s ×%d" % [i + 1, display_name, count]
			else:
				_slot_labels[i].text = "%d\n—" % (i + 1)
			var selected: bool = i == inventory.selected_index
			_slot_panels[i].add_theme_stylebox_override("panel", _style_selected if selected else _style_normal)
	_hotbar.reset_size()
	_hotbar.position = Vector2((viewport_size.x - _hotbar.size.x) * 0.5, viewport_size.y - 58.0)
