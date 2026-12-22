class_name StrategyHud
extends CanvasLayer
# HUD обзора живого мира: верхняя панель времени/погоды/скорости, биосфера и
# хроника, карточка выбранной клетки, подсказки и кнопки управления.

signal pause_toggled
signal speed_cycle_requested
signal era_skip_requested
signal state_panel_requested
signal save_requested
signal load_requested

const SEASON_RU := {
	&"spring": "весна", &"summer": "лето", &"autumn": "осень", &"winter": "зима",
}
const BIOME_RU := {
	&"ocean": "океан", &"beach": "берег", &"plains": "равнины", &"forest": "лес",
	&"desert": "пустыня", &"tundra": "тундра", &"mountains": "горы",
}

var macro: MacroWorld = null
var evolution: EvolutionEngine = null
var civilization: CivilizationEngine = null

var _built: bool = false
var _root: Control
var _date_label: Label
var _weather_label: Label
var _speed_button: Button
var _pause_button: Button
var _bio_label: Label
var _chronicle_label: Label
var _select_panel: PanelContainer
var _select_label: Label
var _message_label: Label
var _message_until_ms: int = 0


func setup(p_macro: MacroWorld, p_evolution: EvolutionEngine, p_civilization: CivilizationEngine) -> void:
	macro = p_macro
	evolution = p_evolution
	civilization = p_civilization
	if not _built:
		_build()
	refresh_biosphere()


func _panel_style(alpha: float = 0.86, radius: int = 12) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.06, 0.085, alpha)
	style.border_color = Color(0.35, 0.45, 0.58, 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style


func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style


func _style_label(label: Label, font_size: int, color: Color = Color(0.92, 0.94, 0.96)) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.75))
	label.add_theme_constant_override("outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _make_button(node_name: String, text: String, min_width: float = 80.0) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(min_width, 32.0)
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", Color(0.94, 0.96, 0.98))
	button.add_theme_stylebox_override("normal", _button_style(Color(0.10, 0.13, 0.18, 0.95), Color(0.32, 0.42, 0.55, 0.5)))
	button.add_theme_stylebox_override("hover", _button_style(Color(0.16, 0.22, 0.30, 0.98), Color(0.45, 0.65, 0.90, 0.8)))
	button.add_theme_stylebox_override("pressed", _button_style(Color(0.20, 0.30, 0.42, 1.0), Color(0.55, 0.75, 1.0, 0.9)))
	button.add_theme_stylebox_override("disabled", _button_style(Color(0.08, 0.09, 0.11, 0.8), Color(0.2, 0.22, 0.25, 0.4)))
	return button


func _build() -> void:
	if _built:
		return
	_built = true
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Верхняя панель.
	var top := PanelContainer.new()
	top.name = "TopBar"
	top.anchor_left = 0.0
	top.anchor_right = 1.0
	top.anchor_top = 0.0
	top.anchor_bottom = 0.0
	top.offset_left = 14.0
	top.offset_right = -14.0
	top.offset_top = 14.0
	top.offset_bottom = 66.0
	top.mouse_filter = Control.MOUSE_FILTER_STOP
	top.add_theme_stylebox_override("panel", _panel_style(0.88, 14))
	_root.add_child(top)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top.add_child(top_row)
	var title := Label.new()
	title.text = "EVOLAND · Живой мир"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.50))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(title)
	_date_label = Label.new()
	_style_label(_date_label, 15)
	top_row.add_child(_date_label)
	_weather_label = Label.new()
	_style_label(_weather_label, 15, Color(0.78, 0.88, 0.98))
	top_row.add_child(_weather_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(spacer)
	_speed_button = _make_button("SpeedButton", "Скорость: 1×", 128.0)
	_speed_button.pressed.connect(func() -> void: speed_cycle_requested.emit())
	top_row.add_child(_speed_button)
	_pause_button = _make_button("PauseButton", "Пауза", 90.0)
	_pause_button.pressed.connect(func() -> void: pause_toggled.emit())
	top_row.add_child(_pause_button)
	var era_button := _make_button("EraButton", "+10 лет", 86.0)
	era_button.pressed.connect(func() -> void: era_skip_requested.emit())
	top_row.add_child(era_button)
	var state_button := _make_button("StateButton", "Государство (G)", 150.0)
	state_button.pressed.connect(func() -> void: state_panel_requested.emit())
	top_row.add_child(state_button)
	var save_button := _make_button("SaveButton", "Сейв", 68.0)
	save_button.pressed.connect(func() -> void: save_requested.emit())
	top_row.add_child(save_button)
	var load_button := _make_button("LoadButton", "Лоад", 68.0)
	load_button.pressed.connect(func() -> void: load_requested.emit())
	top_row.add_child(load_button)

	# Левая панель биосферы и хроники.
	var left := PanelContainer.new()
	left.name = "LeftPanel"
	left.anchor_left = 0.0
	left.anchor_right = 0.0
	left.anchor_top = 0.0
	left.anchor_bottom = 0.0
	left.offset_left = 14.0
	left.offset_right = 344.0
	left.offset_top = 78.0
	left.offset_bottom = 390.0
	left.mouse_filter = Control.MOUSE_FILTER_STOP
	left.add_theme_stylebox_override("panel", _panel_style(0.82, 12))
	_root.add_child(left)
	var left_box := VBoxContainer.new()
	left_box.add_theme_constant_override("separation", 6)
	left.add_child(left_box)
	var bio_title := Label.new()
	bio_title.text = "БИОСФЕРА"
	_style_label(bio_title, 14, Color(0.72, 0.84, 0.96))
	left_box.add_child(bio_title)
	_bio_label = Label.new()
	_style_label(_bio_label, 14)
	left_box.add_child(_bio_label)
	var chron_title := Label.new()
	chron_title.text = "ХРОНИКА"
	_style_label(chron_title, 14, Color(0.72, 0.84, 0.96))
	left_box.add_child(chron_title)
	_chronicle_label = Label.new()
	_chronicle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chronicle_label.custom_minimum_size = Vector2(300.0, 120.0)
	_style_label(_chronicle_label, 13, Color(0.86, 0.89, 0.92))
	left_box.add_child(_chronicle_label)

	# Карточка выбранной клетки.
	_select_panel = PanelContainer.new()
	_select_panel.name = "SelectionPanel"
	_select_panel.anchor_left = 1.0
	_select_panel.anchor_right = 1.0
	_select_panel.anchor_top = 1.0
	_select_panel.anchor_bottom = 1.0
	_select_panel.offset_left = -384.0
	_select_panel.offset_right = -14.0
	_select_panel.offset_top = -300.0
	_select_panel.offset_bottom = -58.0
	_select_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_select_panel.add_theme_stylebox_override("panel", _panel_style(0.84, 12))
	_root.add_child(_select_panel)
	_select_label = Label.new()
	_select_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_select_label, 14)
	_select_panel.add_child(_select_label)

	# Подсказка управления.
	var hint := Label.new()
	hint.name = "HintLabel"
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 0.0
	hint.offset_right = 0.0
	hint.offset_top = -40.0
	hint.offset_bottom = -10.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.text = "ЛКМ — клетка · ПКМ — вращать · Колесо — зум · WASD — камера · Q/E — поворот · F — герой · Пробел — пауза · T — скорость · G — государство · F5/F9 — сейв/лоад"
	_style_label(hint, 13, Color(0.88, 0.91, 0.95))
	_root.add_child(hint)

	# Всплывающее сообщение.
	_message_label = Label.new()
	_message_label.name = "MessageLabel"
	_message_label.anchor_left = 0.5
	_message_label.anchor_right = 0.5
	_message_label.anchor_top = 1.0
	_message_label.anchor_bottom = 1.0
	_message_label.offset_left = -320.0
	_message_label.offset_right = 320.0
	_message_label.offset_top = -86.0
	_message_label.offset_bottom = -54.0
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.visible = false
	_style_label(_message_label, 17, Color(1.0, 0.92, 0.65))
	_root.add_child(_message_label)


func set_datetime(clock: SimulationClock, weather: Dictionary) -> void:
	if not _built or clock == null:
		return
	var parts: Dictionary = clock.calendar_parts()
	var season_key := StringName(str(parts.get("season_name", &"")))
	var season: String = SEASON_RU.get(season_key, str(season_key))
	_date_label.text = "Год %d · %s · день %d" % [
		int(parts.get("year", 1)), season, int(parts.get("day", 1))]
	if not weather.is_empty():
		var kind := StringName(str(weather.get("kind", &"clear")))
		var temp_c: int = int(round(lerpf(-25.0, 40.0, float(weather.get("temperature", 0.5)))))
		_weather_label.text = "%s · %d°C" % [WeatherSystem.weather_name(kind), temp_c]
	else:
		_weather_label.text = ""


func refresh_biosphere() -> void:
	if not _built:
		return
	var alive_species: int = 0
	var sapient: int = 0
	var total_pop: int = 0
	if evolution != null:
		for sid in evolution.order:
			var sp: Dictionary = evolution.species[sid]
			if bool(sp["extinct"]):
				continue
			alive_species += 1
			total_pop += int(sp["total_population"])
			if bool(sp["sapient"]):
				sapient += 1
	var states: int = civilization.state_order.size() if civilization != null else 0
	var settlements: int = civilization.settlements.size() if civilization != null else 0
	_bio_label.text = "Видов: %d (разумных %d)\nЖизнь: %d особей\nГосударств: %d · поселений: %d\nЭволюция: месяц %d" % [
		alive_species, sapient, total_pop, states, settlements,
		evolution.month_index if evolution != null else 0]


func set_chronicle(lines: Array[String]) -> void:
	if not _built:
		return
	var shown: Array[String] = []
	var start: int = maxi(0, lines.size() - 6)
	for i in range(start, lines.size()):
		shown.append("• " + lines[i])
	_chronicle_label.text = "\n".join(shown) if not shown.is_empty() else "—"


func set_selected_info(text: String) -> void:
	if not _built:
		return
	_select_label.text = text
	_select_panel.visible = true


func set_time_state(paused: bool, scale: int) -> void:
	if not _built:
		return
	_pause_button.text = "Пуск" if paused else "Пауза"
	_speed_button.text = "Скорость: %d×" % scale


func show_status(text: String) -> void:
	if not _built:
		return
	_message_label.text = text
	_message_label.visible = true
	_message_until_ms = Time.get_ticks_msec() + 3600


func _process(_delta: float) -> void:
	if _built and _message_label != null and _message_label.visible:
		if Time.get_ticks_msec() > _message_until_ms:
			_message_label.visible = false
