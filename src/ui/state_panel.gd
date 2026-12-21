class_name StatePanel
extends Control
# UI государства EVOLAND (M3): сводка, outliner, мини-карта, ledger, дерево
# технологий и кнопки управления. UI не мутирует домены: только сигналы.

signal close_requested
signal tax_change_requested(state_id: StringName, delta: float)
signal law_toggle_requested(state_id: StringName, law_id: StringName)
signal research_requested(state_id: StringName, tech_id: StringName)
signal trade_requested(state_id: StringName, target_id: StringName)
signal war_requested(state_id: StringName, target_id: StringName)
signal peace_requested(state_id: StringName, target_id: StringName)
signal recruit_requested(state_id: StringName)
signal army_step_requested(state_id: StringName)
signal state_selected(state_id: StringName)

const STATE_COLORS: Array[Color] = [
	Color(0.86, 0.35, 0.30), Color(0.28, 0.58, 0.90), Color(0.35, 0.78, 0.42),
	Color(0.88, 0.72, 0.25),
]
const BIOME_MAP_COLORS: Array[Color] = [
	Color(0.12, 0.26, 0.42), Color(0.66, 0.60, 0.42), Color(0.32, 0.52, 0.28),
	Color(0.18, 0.38, 0.20), Color(0.62, 0.52, 0.32), Color(0.55, 0.62, 0.66),
	Color(0.42, 0.40, 0.38),
]

var civilization: CivilizationEngine = null
var macro: MacroWorld = null
var state_id: StringName = &""

var _built: bool = false
var _summary_label: Label
var _ledger_label: Label
var _outliner_label: Label
var _map_view: Control
var _states_box: HBoxContainer
var _tech_list: VBoxContainer
var _tech_buttons: Dictionary = {}
var _tax_minus: Button
var _tax_plus: Button
var _law_grain: Button
var _law_works: Button
var _trade_button: Button
var _war_button: Button
var _peace_button: Button
var _recruit_button: Button
var _army_step_button: Button
var _close_button: Button


func _ready() -> void:
	if not _built and civilization != null:
		_build()
	refresh()


func setup(p_civilization: CivilizationEngine, p_macro: MacroWorld,
		p_state_id: StringName = &"") -> void:
	civilization = p_civilization
	macro = p_macro
	state_id = p_state_id
	if (state_id == &"" or civilization == null or not civilization.states.has(state_id)) \
			and civilization != null and not civilization.state_order.is_empty():
		state_id = civilization.state_order[0]
	if not _built:
		_build()
	refresh()


func _style_label(label: Label, font_size: int, color: Color = Color(0.93, 0.94, 0.92)) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)


func _make_button(node_name: String, text: String, min_size: Vector2 = Vector2(200.0, 36.0)) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = min_size
	button.add_theme_font_size_override("font_size", 15)
	return button


func _build() -> void:
	if _built:
		return
	_built = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50

	var background := ColorRect.new()
	background.color = Color(0.04, 0.055, 0.075, 0.95)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 10)
	margin.add_child(root_box)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root_box.add_child(top_bar)
	var title := Label.new()
	title.text = "ГОСУДАРСТВО (G)"
	_style_label(title, 24, Color(0.98, 0.86, 0.48))
	top_bar.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)
	_close_button = _make_button("CloseButton", "Закрыть (G)", Vector2(150.0, 36.0))
	_close_button.pressed.connect(_on_close_pressed)
	top_bar.add_child(_close_button)

	_summary_label = Label.new()
	_summary_label.name = "SummaryLabel"
	_style_label(_summary_label, 17)
	root_box.add_child(_summary_label)

	_states_box = HBoxContainer.new()
	_states_box.name = "StateButtonsBox"
	_states_box.add_theme_constant_override("separation", 8)
	root_box.add_child(_states_box)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root_box.add_child(body)

	var left_column := VBoxContainer.new()
	left_column.add_theme_constant_override("separation", 8)
	body.add_child(left_column)
	_map_view = Control.new()
	_map_view.name = "MapView"
	_map_view.custom_minimum_size = Vector2(300.0, 300.0)
	_map_view.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_map_view.draw.connect(_draw_map)
	left_column.add_child(_map_view)

	_outliner_label = Label.new()
	_outliner_label.name = "OutlinerLabel"
	_style_label(_outliner_label, 15)
	left_column.add_child(_outliner_label)

	var right_column := VBoxContainer.new()
	right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_column.add_theme_constant_override("separation", 8)
	body.add_child(right_column)

	var tech_title := Label.new()
	tech_title.text = "ТЕХНОЛОГИИ"
	_style_label(tech_title, 18, Color(0.98, 0.86, 0.48))
	right_column.add_child(tech_title)
	_tech_list = VBoxContainer.new()
	_tech_list.name = "TechList"
	_tech_list.add_theme_constant_override("separation", 4)
	right_column.add_child(_tech_list)
	if civilization != null and civilization.tech != null:
		for tid in civilization.tech.ids():
			var tech_button := _make_button("TechButton_%s" % str(tid), str(tid), Vector2(360.0, 34.0))
			tech_button.pressed.connect(_on_tech_pressed.bind(tid))
			_tech_list.add_child(tech_button)
			_tech_buttons[tid] = tech_button

	var actions_title := Label.new()
	actions_title.text = "УПРАВЛЕНИЕ"
	_style_label(actions_title, 18, Color(0.98, 0.86, 0.48))
	right_column.add_child(actions_title)
	var tax_row := HBoxContainer.new()
	tax_row.add_theme_constant_override("separation", 8)
	right_column.add_child(tax_row)
	_tax_minus = _make_button("TaxMinusButton", "Налог −5%", Vector2(170.0, 36.0))
	_tax_minus.pressed.connect(_on_tax_pressed.bind(-0.05))
	tax_row.add_child(_tax_minus)
	_tax_plus = _make_button("TaxPlusButton", "Налог +5%", Vector2(170.0, 36.0))
	_tax_plus.pressed.connect(_on_tax_pressed.bind(0.05))
	tax_row.add_child(_tax_plus)

	var law_row := HBoxContainer.new()
	law_row.add_theme_constant_override("separation", 8)
	right_column.add_child(law_row)
	_law_grain = _make_button("LawGrainButton", "Зерновой резерв: выкл", Vector2(220.0, 36.0))
	_law_grain.pressed.connect(_on_law_pressed.bind(&"grain_reserve"))
	law_row.add_child(_law_grain)
	_law_works = _make_button("LawWorksButton", "Общественные работы: выкл", Vector2(260.0, 36.0))
	_law_works.pressed.connect(_on_law_pressed.bind(&"public_works"))
	law_row.add_child(_law_works)

	var diplomacy_row := HBoxContainer.new()
	diplomacy_row.add_theme_constant_override("separation", 8)
	right_column.add_child(diplomacy_row)
	_trade_button = _make_button("TradeButton", "Торговля", Vector2(190.0, 36.0))
	_trade_button.pressed.connect(_on_trade_pressed)
	diplomacy_row.add_child(_trade_button)
	_war_button = _make_button("WarButton", "Война", Vector2(150.0, 36.0))
	_war_button.pressed.connect(_on_war_pressed)
	diplomacy_row.add_child(_war_button)
	_peace_button = _make_button("PeaceButton", "Мир", Vector2(150.0, 36.0))
	_peace_button.pressed.connect(_on_peace_pressed)
	diplomacy_row.add_child(_peace_button)

	var army_row := HBoxContainer.new()
	army_row.add_theme_constant_override("separation", 8)
	right_column.add_child(army_row)
	_recruit_button = _make_button("RecruitButton", "Нанять 5 солдат (10)", Vector2(220.0, 36.0))
	_recruit_button.pressed.connect(_on_recruit_pressed)
	army_row.add_child(_recruit_button)
	_army_step_button = _make_button("ArmyStepButton", "Шаг армии к цели", Vector2(200.0, 36.0))
	_army_step_button.pressed.connect(_on_army_step_pressed)
	army_row.add_child(_army_step_button)

	_ledger_label = Label.new()
	_ledger_label.name = "LedgerLabel"
	_style_label(_ledger_label, 15)
	right_column.add_child(_ledger_label)


func _other_state_id() -> StringName:
	if civilization == null:
		return &""
	for sid in civilization.state_order:
		if sid != state_id:
			return sid
	return &""


func _set_actions_enabled(enabled: bool) -> void:
	for button in [_tax_minus, _tax_plus, _law_grain, _law_works, _trade_button, _war_button,
			_peace_button, _recruit_button, _army_step_button]:
		if button != null:
			button.disabled = not enabled
	if not enabled:
		for tid in _tech_buttons.keys():
			(_tech_buttons[tid] as Button).disabled = true


func refresh() -> void:
	if not _built:
		return
	if civilization == null or civilization.state_order.is_empty():
		state_id = &""
		_summary_label.text = "Нет государств — цивилизация ещё не возникла"
		_ledger_label.text = "ЛЕДЖЕР (месяц)\nДоходы:\n  Налог: 0.00\n  Торговля: 0.00\nРасходы:\n  Армия: 0.00\nИтого: 0.00"
		_outliner_label.text = "ГОСУДАРСТВА И ПОСЕЛЕНИЯ\n—"
		_set_actions_enabled(false)
		for child in _states_box.get_children():
			_states_box.remove_child(child)
			child.free()
		_map_view.queue_redraw()
		return
	if state_id == &"" or not civilization.states.has(state_id):
		state_id = civilization.state_order[0]
	_set_actions_enabled(true)
	var state: Dictionary = civilization.states[state_id]
	var view: Dictionary = civilization.state_view(state_id)
	var current_name := "—"
	var current_id := StringName(str(state["current_research"]))
	if civilization.tech != null and current_id != &"":
		var current_def: Dictionary = civilization.tech.get_definition(current_id)
		if not current_def.is_empty():
			current_name = str(current_def["name"])
	var capital: Vector2i = view["capital_cell"]
	_summary_label.text = "%s — %s\nКазна: %.1f | Налог: %d%% | Стабильность: %d%% | Армия: %d (%d, %d) | Население: %d | Исследования: %.1f (%s)" % [
		str(state["name"]), str(state["species_id"]),
		float(view["treasury"]), int(round(float(view["tax_rate"]) * 100.0)),
		int(round(float(view["stability"]) * 100.0)), int(view["army"]),
		capital.x, capital.y, int(view["population_total"]),
		float(view["research_points"]), current_name,
	]
	var ledger: Dictionary = view["ledger"]
	_ledger_label.text = "ЛЕДЖЕР (месяц)\nДоходы:\n  Налог: %.2f\n  Торговля: %.2f\nРасходы:\n  Армия: %.2f\nИтого: %.2f\nЕда/дерево/камень/инструменты: %.1f / %.1f / %.1f / %.1f" % [
		float(ledger.get("tax_income", 0.0)), float(ledger.get("trade_income", 0.0)),
		float(ledger.get("army_upkeep", 0.0)), float(ledger.get("net", 0.0)),
		_capital_stock("food", 0.0), _capital_stock("wood", 0.0),
		_capital_stock("stone", 0.0), _capital_stock("tools", 0.0),
	]
	var lines: Array[String] = ["ГОСУДАРСТВА И ПОСЕЛЕНИЯ"]
	for sid in civilization.state_order:
		var st: Dictionary = civilization.states[sid]
		var marker := "★" if sid == state_id else "•"
		lines.append("%s %s (казна %.1f, налог %d%%, армия %d)" % [
			marker, str(st["name"]), float(st["treasury"]),
			int(round(float(st["tax_rate"]) * 100.0)), int(st["army"]),
		])
	for settlement in civilization.settlements:
		var built := " [построено]" if bool(settlement["materialized"]) else ""
		var cell: Vector2i = settlement["cell"]
		lines.append("  %s — %s, нас. %d, клетка %d,%d%s" % [
			str(settlement["name"]), str(settlement["species_id"]),
			int(settlement["population"]), cell.x, cell.y, built,
		])
	_outliner_label.text = "\n".join(lines)

	# Выбор государства.
	for child in _states_box.get_children():
		_states_box.remove_child(child)
		child.free()
	for sid in civilization.state_order:
		var state_button := _make_button("StateButton_%s" % str(sid),
			("★ " if sid == state_id else "") + str(civilization.states[sid]["name"]),
			Vector2(220.0, 32.0))
		state_button.pressed.connect(_on_state_pressed.bind(sid))
		_states_box.add_child(state_button)

	# Дерево технологий.
	if civilization.tech != null:
		for tid in _tech_buttons.keys():
			var button: Button = _tech_buttons[tid]
			var definition: Dictionary = civilization.tech.get_definition(tid)
			if definition.is_empty():
				button.disabled = true
				continue
			var unlocked: bool = (state["tech_unlocked"] as Array).has(tid)
			var available: bool = civilization.tech.is_available(tid, state["tech_unlocked"])
			var is_current: bool = current_id == tid
			var status := "[изучено]" if unlocked else ("[изучается]" if is_current else ("[доступно]" if available else "[закрыто]"))
			button.text = "%s %s — %.0f" % [status, str(definition["name"]), float(definition["cost"])]
			button.disabled = unlocked or not available

	# Законы.
	var laws: Dictionary = state["laws"]
	_law_grain.text = "Зерновой резерв: %s" % ("вкл" if bool(laws.get("grain_reserve", false)) else "выкл")
	_law_works.text = "Общественные работы: %s" % ("вкл" if bool(laws.get("public_works", false)) else "выкл")

	# Дипломатия и армия.
	var other: StringName = _other_state_id()
	if other == &"":
		_trade_button.text = "Торговля: нет соседей"
		_trade_button.disabled = true
		_war_button.text = "Война: нет соседей"
		_war_button.disabled = true
		_peace_button.text = "Мир: нет соседей"
		_peace_button.disabled = true
	else:
		var other_name: String = str(civilization.states[other]["name"])
		var at_war: bool = (state["wars"] as Array).has(other)
		var partner: bool = (state["trade_partners"] as Array).has(other)
		if partner:
			_trade_button.text = "Торговое соглашение: %s" % other_name
		else:
			_trade_button.text = "Торговля с %s" % other_name
		_trade_button.disabled = at_war or partner
		_war_button.text = "Война с %s" % other_name
		_war_button.disabled = at_war
		_peace_button.text = "Мир с %s" % other_name
		_peace_button.disabled = not at_war
	_map_view.queue_redraw()


func _capital_stock(key: String, default_value: float) -> float:
	if civilization == null or not civilization.states.has(state_id):
		return default_value
	var capital_id: StringName = civilization.states[state_id]["capital_settlement"]
	for settlement in civilization.settlements:
		if settlement["id"] == capital_id:
			return float(settlement["stockpile"].get(key, default_value))
	return default_value


func _on_close_pressed() -> void:
	close_requested.emit()


func _on_tax_pressed(delta: float) -> void:
	tax_change_requested.emit(state_id, delta)


func _on_law_pressed(law_id: StringName) -> void:
	law_toggle_requested.emit(state_id, law_id)


func _on_tech_pressed(tech_id: StringName) -> void:
	research_requested.emit(state_id, tech_id)


func _on_trade_pressed() -> void:
	var other: StringName = _other_state_id()
	if other != &"":
		trade_requested.emit(state_id, other)


func _on_war_pressed() -> void:
	var other: StringName = _other_state_id()
	if other != &"":
		war_requested.emit(state_id, other)


func _on_peace_pressed() -> void:
	var other: StringName = _other_state_id()
	if other != &"":
		peace_requested.emit(state_id, other)


func _on_recruit_pressed() -> void:
	recruit_requested.emit(state_id)


func _on_army_step_pressed() -> void:
	army_step_requested.emit(state_id)


func _on_state_pressed(sid: StringName) -> void:
	state_selected.emit(sid)


func _draw_map() -> void:
	if _map_view == null:
		return
	var map_size: Vector2 = _map_view.size
	if map_size.x < 10.0 or map_size.y < 10.0:
		map_size = _map_view.custom_minimum_size
	var bg := Color(0.06, 0.09, 0.12)
	_map_view.draw_rect(Rect2(Vector2.ZERO, map_size), bg)
	if macro == null:
		return
	var gw: int = macro.grid_width
	var gh: int = macro.grid_height
	if gw <= 0 or gh <= 0:
		return
	var cell_w: float = map_size.x / float(gw)
	var cell_h: float = map_size.y / float(gh)
	for idx in range(macro.cell_count()):
		var cx: int = idx % gw
		var cy: int = idx / gw
		var biome: int = macro.biome_id[idx]
		var color: Color = BIOME_MAP_COLORS[biome] if biome >= 0 and biome < BIOME_MAP_COLORS.size() else Color(0.2, 0.2, 0.2)
		_map_view.draw_rect(Rect2(cx * cell_w, cy * cell_h, ceilf(cell_w), ceilf(cell_h)), color)
	if civilization == null:
		return
	for sid_idx in range(civilization.state_order.size()):
		var sid: StringName = civilization.state_order[sid_idx]
		var state_color: Color = STATE_COLORS[sid_idx % STATE_COLORS.size()]
		for settlement in civilization.settlements:
			if settlement["state_id"] != sid:
				continue
			var center: Vector2i = settlement["cell"]
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					if abs(dx) + abs(dy) > 2:
						continue
					var tx: int = center.x + dx
					var ty: int = center.y + dy
					if tx < 0 or ty < 0 or tx >= gw or ty >= gh:
						continue
					var rect := Rect2(tx * cell_w, ty * cell_h, ceilf(cell_w), ceilf(cell_h))
					_map_view.draw_rect(rect, Color(state_color.r, state_color.g, state_color.b, 0.38))
			var center_rect := Rect2(center.x * cell_w - 1.0, center.y * cell_h - 1.0,
				ceilf(cell_w) + 2.0, ceilf(cell_h) + 2.0)
			_map_view.draw_rect(center_rect, Color(1.0, 0.95, 0.75, 0.95))
	var current: Vector2i = civilization.states[state_id]["army_cell"] if civilization.states.has(state_id) else Vector2i(-1, -1)
	if current.x >= 0 and current.y >= 0:
		var army_rect := Rect2(current.x * cell_w + 1.0, current.y * cell_h + 1.0,
			maxf(2.0, cell_w - 2.0), maxf(2.0, cell_h - 2.0))
		_map_view.draw_rect(army_rect, Color(1.0, 0.45, 0.25, 1.0))
