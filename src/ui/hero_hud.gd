class_name HeroHud
extends CanvasLayer
# HUD режима героя: здоровье/уровень/монеты/ресурсы, задание, подсказка
# взаимодействия и всплывающие сообщения. Стиль повторяет стратегический HUD.

var _built: bool = false
var _root: Control = null
var _title: Label = null
var _health_bar: ProgressBar = null
var _health_label: Label = null
var _stats_label: Label = null
var _quest_label: Label = null
var _prompt_panel: PanelContainer = null
var _prompt_label: Label = null
var _message_label: Label = null
var _message_until_ms: int = 0


func setup() -> void:
	if not _built:
		_build()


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


func _style_label(label: Label, font_size: int, color: Color = Color(0.92, 0.94, 0.96)) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.75))
	label.add_theme_constant_override("outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build() -> void:
	_built = true
	_root = Control.new()
	_root.name = "HeroRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var vitals := PanelContainer.new()
	vitals.name = "Vitals"
	vitals.anchor_left = 0.0
	vitals.anchor_right = 0.0
	vitals.anchor_top = 0.0
	vitals.anchor_bottom = 0.0
	vitals.offset_left = 14.0
	vitals.offset_right = 354.0
	vitals.offset_top = 14.0
	vitals.offset_bottom = 150.0
	vitals.mouse_filter = Control.MOUSE_FILTER_STOP
	vitals.add_theme_stylebox_override("panel", _panel_style(0.86, 14))
	_root.add_child(vitals)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	vitals.add_child(box)
	_title = Label.new()
	_style_label(_title, 18, Color(0.98, 0.86, 0.50))
	box.add_child(_title)
	_health_bar = ProgressBar.new()
	_health_bar.custom_minimum_size = Vector2(0.0, 16.0)
	_health_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.10, 0.06, 0.06, 0.92)
	bg.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.80, 0.26, 0.22)
	fill.set_corner_radius_all(6)
	_health_bar.add_theme_stylebox_override("background", bg)
	_health_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(_health_bar)
	_health_label = Label.new()
	_style_label(_health_label, 13, Color(0.96, 0.82, 0.80))
	box.add_child(_health_label)
	_stats_label = Label.new()
	_style_label(_stats_label, 14)
	box.add_child(_stats_label)
	var mode_hint := Label.new()
	mode_hint.text = "F / Tab · вернуться к обзору мира"
	_style_label(mode_hint, 12, Color(0.66, 0.76, 0.88))
	box.add_child(mode_hint)

	var quest_panel := PanelContainer.new()
	quest_panel.name = "Quest"
	quest_panel.anchor_left = 1.0
	quest_panel.anchor_right = 1.0
	quest_panel.anchor_top = 0.0
	quest_panel.anchor_bottom = 0.0
	quest_panel.offset_left = -344.0
	quest_panel.offset_right = -14.0
	quest_panel.offset_top = 14.0
	quest_panel.offset_bottom = 92.0
	quest_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	quest_panel.add_theme_stylebox_override("panel", _panel_style(0.84, 12))
	_root.add_child(quest_panel)
	var quest_box := VBoxContainer.new()
	quest_panel.add_child(quest_box)
	var quest_title := Label.new()
	quest_title.text = "ЗАДАНИЕ"
	_style_label(quest_title, 13, Color(0.72, 0.84, 0.96))
	quest_box.add_child(quest_title)
	_quest_label = Label.new()
	_quest_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_quest_label, 14)
	quest_box.add_child(_quest_label)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.name = "Prompt"
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.offset_left = -300.0
	_prompt_panel.offset_right = 300.0
	_prompt_panel.offset_top = -122.0
	_prompt_panel.offset_bottom = -80.0
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel", _panel_style(0.72, 10))
	_root.add_child(_prompt_panel)
	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_prompt_label, 15, Color(0.96, 0.92, 0.74))
	_prompt_panel.add_child(_prompt_label)
	_prompt_panel.visible = false

	_message_label = Label.new()
	_message_label.name = "Message"
	_message_label.anchor_left = 0.5
	_message_label.anchor_right = 0.5
	_message_label.anchor_top = 1.0
	_message_label.anchor_bottom = 1.0
	_message_label.offset_left = -340.0
	_message_label.offset_right = 340.0
	_message_label.offset_top = -164.0
	_message_label.offset_bottom = -130.0
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.visible = false
	_style_label(_message_label, 16, Color(1.0, 0.92, 0.65))
	_root.add_child(_message_label)

	var hint := Label.new()
	hint.name = "Hint"
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -40.0
	hint.offset_bottom = -10.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.text = "WASD — идти · Shift — бег · Space — прыжок · мышь — камера · колесо — зум · ЛКМ — удар · E — действие · R — зелье · Esc — обзор"
	_style_label(hint, 13, Color(0.88, 0.91, 0.95))
	_root.add_child(hint)


func refresh(state: HeroState, prompt: String, quest_text: String) -> void:
	if not _built or state == null:
		return
	_title.text = "ПУТНИК · уровень %d" % state.level
	_health_bar.max_value = state.max_health
	_health_bar.value = state.health
	_health_label.text = "Здоровье %d / %d" % [int(round(state.health)), int(round(state.max_health))]
	_stats_label.text = "Монеты %d · дерево %d · камень %d\nЗелья %d · клинок: %s" % [
		state.coins, state.resource_count(&"wood"), state.resource_count(&"stone"),
		state.potions, ["старый", "стальной", "рунный"][clampi(state.blade_level - 1, 0, 2)]]
	_quest_label.text = quest_text
	_prompt_label.text = prompt
	_prompt_panel.visible = prompt != ""


func show_message(text: String) -> void:
	if not _built:
		return
	_message_label.text = text
	_message_label.visible = true
	_message_until_ms = Time.get_ticks_msec() + 3800


func _process(_delta: float) -> void:
	if _built and _message_label != null and _message_label.visible:
		if Time.get_ticks_msec() > _message_until_ms:
			_message_label.visible = false
