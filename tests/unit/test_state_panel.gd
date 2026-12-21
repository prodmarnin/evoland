extends RefCounted
# Тесты UI государства StatePanel: сводка, ledger, outliner, tech tree и сигналы.

class SignalSpy extends RefCounted:
	var tax: Array = []
	var law: Array = []
	var research: Array = []
	var trade: Array = []
	var war: Array = []
	var peace: Array = []
	var recruit: Array = []
	var army_step: Array = []
	var selected: Array = []
	var closed: int = 0
	func on_tax(state_id: StringName, delta: float) -> void:
		tax.append([state_id, delta])
	func on_law(state_id: StringName, law_id: StringName) -> void:
		law.append([state_id, law_id])
	func on_research(state_id: StringName, tech_id: StringName) -> void:
		research.append([state_id, tech_id])
	func on_trade(state_id: StringName, target_id: StringName) -> void:
		trade.append([state_id, target_id])
	func on_war(state_id: StringName, target_id: StringName) -> void:
		war.append([state_id, target_id])
	func on_peace(state_id: StringName, target_id: StringName) -> void:
		peace.append([state_id, target_id])
	func on_recruit(state_id: StringName) -> void:
		recruit.append(state_id)
	func on_army_step(state_id: StringName) -> void:
		army_step.append(state_id)
	func on_selected(state_id: StringName) -> void:
		selected.append(state_id)
	func on_close() -> void:
		closed += 1

func _sample_genome() -> Dictionary:
	return {
		"size": 5.0, "speed": 5.0, "armor": 3.0, "endurance": 6.0, "agility": 6.0,
		"senses": 7.0, "camouflage": 4.0, "sociability": 8.0, "fecundity": 6.0, "intellect": 8.0,
	}

func _make_engine(seed: int = 42) -> Dictionary:
	var macro := MacroWorld.new(seed)
	var tech := TechnologyRegistry.new()
	tech.load_from_file()
	var civ := CivilizationEngine.new(seed, macro, tech)
	var cells: Array[Vector2i] = []
	for idx in range(macro.cell_count()):
		if macro.biome_id[idx] != MacroWorld.OCEAN and macro.elevation[idx] >= macro.sea_level:
			cells.append(Vector2i(idx % macro.grid_width, idx / macro.grid_width))
			if cells.size() >= 2:
				break
	var snapshot: Array[Dictionary] = []
	for i in range(cells.size()):
		var pop := PackedInt32Array()
		pop.resize(macro.cell_count())
		pop.fill(0)
		pop[macro.cell_index(cells[i])] = 200
		snapshot.append({
			"id": StringName("species_%d" % i), "name": "Вид %d" % i, "role": "grazer",
			"genome": _sample_genome(), "derived": Genome.derived_stats(_sample_genome()),
			"total_population": 200, "population": pop, "sapient": true, "extinct": false,
		})
	civ.tick_month(snapshot)
	return {"civ": civ, "macro": macro, "tech": tech, "snapshot": snapshot}

func _find_button(panel: Control, name_text: String) -> Button:
	return panel.find_child(name_text, true, false) as Button

func test_panel_builds_summary_ledger_outliner_and_tech(t) -> bool:
	var ctx := _make_engine(42)
	var civ: CivilizationEngine = ctx["civ"]
	var macro: MacroWorld = ctx["macro"]
	var ids: Array[StringName] = civ.get_state_ids()
	var sid: StringName = ids[0]
	var panel := StatePanel.new()
	panel.setup(civ, macro, sid)
	t.check(panel.find_child("SummaryLabel", true, false) is Label, "SummaryLabel создан")
	t.check(panel.find_child("LedgerLabel", true, false) is Label, "LedgerLabel создан")
	t.check(panel.find_child("OutlinerLabel", true, false) is Label, "OutlinerLabel создан")
	t.check(panel.find_child("MapView", true, false) is Control, "MapView создан")
	var summary: Label = panel.find_child("SummaryLabel", true, false)
	var state: Dictionary = civ.states[sid]
	t.check(summary.text.contains(str(state["name"])), "сводка содержит имя государства")
	for word in ["Казна", "Налог", "Стабильность", "Армия", "Исследования"]:
		t.check(summary.text.contains(word), "сводка содержит '%s'" % word)
	var ledger: Label = panel.find_child("LedgerLabel", true, false)
	for word in ["Доходы", "Налог", "Торговля", "Расходы", "Итого"]:
		t.check(ledger.text.contains(word), "ledger содержит '%s'" % word)
	var outliner: Label = panel.find_child("OutlinerLabel", true, false)
	for other_sid in ids:
		t.check(outliner.text.contains(str(civ.states[other_sid]["name"])), "outliner содержит государство")
	for settlement in civ.settlements:
		t.check(outliner.text.contains(str(settlement["name"])), "outliner содержит поселение")
	var tech_count := 0
	for child_name in ["TechButton_agriculture", "TechButton_masonry", "TechButton_writing",
			"TechButton_irrigation", "TechButton_bronze_working", "TechButton_statecraft",
			"TechButton_engineering"]:
		if _find_button(panel, child_name) != null:
			tech_count += 1
	t.eq(tech_count, 7, "все 7 технологий представлены кнопками")
	var writing: Button = _find_button(panel, "TechButton_writing")
	t.eq(writing.disabled, true, "writing заблокирована до agriculture")
	var agriculture: Button = _find_button(panel, "TechButton_agriculture")
	t.eq(agriculture.disabled, false, "agriculture доступна")
	panel.free()
	return true

func test_panel_emits_signals_and_refreshes(t) -> bool:
	var ctx := _make_engine(42)
	var civ: CivilizationEngine = ctx["civ"]
	var macro: MacroWorld = ctx["macro"]
	var ids: Array[StringName] = civ.get_state_ids()
	var sid: StringName = ids[0]
	var other: StringName = ids[1]
	var panel := StatePanel.new()
	panel.setup(civ, macro, sid)
	var spy := SignalSpy.new()
	panel.tax_change_requested.connect(spy.on_tax)
	panel.law_toggle_requested.connect(spy.on_law)
	panel.research_requested.connect(spy.on_research)
	panel.trade_requested.connect(spy.on_trade)
	panel.war_requested.connect(spy.on_war)
	panel.peace_requested.connect(spy.on_peace)
	panel.recruit_requested.connect(spy.on_recruit)
	panel.army_step_requested.connect(spy.on_army_step)
	panel.state_selected.connect(spy.on_selected)
	panel.close_requested.connect(spy.on_close)

	var tax_plus: Button = _find_button(panel, "TaxPlusButton")
	t.check(tax_plus != null, "кнопка налога +")
	tax_plus.pressed.emit()
	t.eq(spy.tax.size(), 1, "сигнал налога")
	t.eq(spy.tax[0][0], sid, "налог: state_id")
	t.almost_eq(float(spy.tax[0][1]), 0.05, 0.0001, "налог: +0.05")
	civ.set_tax_rate(sid, 0.2)
	panel.refresh()
	var summary: Label = panel.find_child("SummaryLabel", true, false)
	t.check(summary.text.contains("20%"), "сводка обновилась после налога")

	var law_grain: Button = _find_button(panel, "LawGrainButton")
	t.check(law_grain != null, "кнопка закона grain_reserve")
	law_grain.pressed.emit()
	t.eq(spy.law.size(), 1, "сигнал закона")
	t.eq(spy.law[0][1], &"grain_reserve", "закон grain_reserve")
	civ.set_law(sid, &"grain_reserve", true)
	panel.refresh()
	law_grain = _find_button(panel, "LawGrainButton")
	t.check(law_grain.text.contains("вкл"), "кнопка закона показывает вкл")

	var tech_agri: Button = _find_button(panel, "TechButton_agriculture")
	tech_agri.pressed.emit()
	t.eq(spy.research.size(), 1, "сигнал исследования")
	t.eq(spy.research[0][1], &"agriculture", "технология agriculture")

	var trade_btn: Button = _find_button(panel, "TradeButton")
	t.check(trade_btn != null and not trade_btn.disabled, "кнопка торговли доступна")
	trade_btn.pressed.emit()
	t.eq(spy.trade.size(), 1, "сигнал торговли")
	t.eq(spy.trade[0][1], other, "цель торговли")
	var war_btn: Button = _find_button(panel, "WarButton")
	t.check(war_btn != null and not war_btn.disabled, "кнопка войны доступна")
	war_btn.pressed.emit()
	t.eq(spy.war.size(), 1, "сигнал войны")
	t.eq(spy.war[0][1], other, "цель войны")
	var recruit_btn: Button = _find_button(panel, "RecruitButton")
	t.check(recruit_btn != null, "кнопка найма")
	recruit_btn.pressed.emit()
	t.eq(spy.recruit.size(), 1, "сигнал найма")
	t.eq(spy.recruit[0], sid, "наём: state_id")
	var step_btn: Button = _find_button(panel, "ArmyStepButton")
	t.check(step_btn != null, "кнопка шага армии")
	step_btn.pressed.emit()
	t.eq(spy.army_step.size(), 1, "сигнал шага армии")

	civ.declare_war(sid, other)
	panel.refresh()
	var peace_btn: Button = _find_button(panel, "PeaceButton")
	t.check(peace_btn != null and not peace_btn.disabled, "кнопка мира доступна в войне")
	peace_btn.pressed.emit()
	t.eq(spy.peace.size(), 1, "сигнал мира")
	t.eq(spy.peace[0][1], other, "цель мира")
	var trade_after: Button = _find_button(panel, "TradeButton")
	t.check(trade_after == null or trade_after.disabled, "торговля недоступна во время войны")

	var state_btn: Button = _find_button(panel, "StateButton_%s" % str(other))
	t.check(state_btn != null, "кнопка выбора второго государства")
	state_btn.pressed.emit()
	t.eq(spy.selected.size(), 1, "сигнал выбора государства")
	t.eq(spy.selected[0], other, "выбрано второе государство")

	var close_btn: Button = _find_button(panel, "CloseButton")
	close_btn.pressed.emit()
	t.eq(spy.closed, 1, "сигнал закрытия")
	panel.free()
	return true

func test_panel_empty_civilization_safe(t) -> bool:
	var macro := MacroWorld.new(42)
	var tech := TechnologyRegistry.new()
	tech.load_from_file()
	var civ := CivilizationEngine.new(42, macro, tech)
	var panel := StatePanel.new()
	panel.setup(civ, macro, &"")
	var summary: Label = panel.find_child("SummaryLabel", true, false)
	t.check(summary.text.contains("Нет государств"), "пустая цивилизация показывает заглушку")
	var trade_btn: Button = _find_button(panel, "TradeButton")
	t.check(trade_btn == null or trade_btn.disabled, "торговля недоступна без государств")
	panel.refresh()
	panel.free()
	return true
