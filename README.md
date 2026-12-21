# EVOLAND

**EVOLAND** — песочница с воксельным миром, эволюцией и стратегией: игрок может
существовать как персонаж, управлять государством или действовать как бог, а все
три режима работают с одной живой симуляцией и одним миром.

Текущий этап: **M3 — цивилизация и прото-государство** (разумный вид →
поселение → государство из эволюции, материализация поселений в вокселях,
экономика еда/дерево/камень/инструменты, казна/налог/законы, 7 технологий DAG,
1–2 прото-государства с торговлей/войной/армией и AI, UI государства с картой,
outliner, ledger и tech tree). Ядро M1/M2 (воксельный мир, персонаж, сезоны/
погода, геном, популяции, видообразование/вымирание, разумность, локальные
существа) и фундамент M0 сохранены.

## Запуск игры (M3)

```bash
godot --path .                  # запустить EVOLAND
godot --path . -- --seed=777    # другой seed мира
```

Управление:

- `WASD` — движение (работает в RU/EN раскладке), `Space` — прыжок, `Shift` — бег, мышь — обзор
- `V` — переключить первое/третье лицо
- `ЛКМ` — сломать блок, `ПКМ` — поставить выбранный блок из хотбара
- `1–9` — выбрать слот, `C` — скрафтить первый доступный рецепт (wood → planks, 4 stone → stone_bricks)
- `G` — открыть/закрыть панель государства (мышь освобождается; `Esc` — закрыть)
- `F5` — сохранить мир, эволюцию и цивилизацию (`user://saves/evoland_world.json`,
  версия 3), `F9` — загрузить (v1/v2 мигрируют автоматически)
- `T` — скорость времени 1× → 10× → 100× → 1000× → 1× (эволюция тикает по игровым месяцам)
- `Esc` — освободить/захватить курсор мыши

Режим государства (`G`): верхняя сводка (казна, налог, стабильность, армия,
население, исследования), outliner государств и поселений, мини-карта 64×64 с
территориями и столицами, ledger доходов/расходов, дерево 7 технологий (кнопки
исследования), кнопки налога ±5%, законов (зерновой резерв, общественные
работы), торговли/войны/мира с соседом, найма и шага армии. Действия игрока и
AI идут через единое состояние `CivilizationEngine`; материализованные поселения
(дома из досок, древесины и каменного кирпича) сохраняются в дельтах мира.

## Графика и текстуры

- Блоки рисуются текстурным атласом `assets/textures/EVOLAND_ATLAS.png` (44 тайла
  64×64 из библиотеки `assets/textures/EVOLAND_TEXTURES/`, `BlockTextures`,
  привязки блоков — в `assets/textures/EVOLAND_ATLAS.json`): трава (верх/бок/низ),
  камень, земля, песок, вода, древесина, листва, руды, глина, снег, бедрок, доски,
  каменный кирпич; у большинства блоков 2–3 детерминированных варианта текстуры,
  у листвы — alpha-cutout. Атлас собирается детерминированно:
  `python3 tools/build_texture_atlas.py`.
- Существа (`CreatureManager`) — модульные меши (тело, голова, лапы, хвост, корона
  у разумных) с текстурами `CREATURES/*` и `EQUIPMENT/gold_inlay`.
- Окружение: процедурное небо (`ProceduralSkyMaterial`), солнце с тенями, туман,
  лёгкий glow, плавная смена дня/ночи и погоды (облачность/дождь/снег).
- При отсутствии атласа/текстур игра безопасно откатывается на vertex color.

HUD показывает время/сезон, погоду и температуру клетки, число живых видов
(включая разумные), суммарную популяцию, месяц эволюции, число существ рядом,
государства и поселения. События эволюции, основания государств/поселений,
технологий, торговли, войн, битв и мира выводятся сообщением.

Headless smoke-проверка сцены:

```bash
godot --headless --path . --fixed-fps 60 --quit-after 60 --scene res://scenes/main.tscn
```

## Требования

- **Godot 4.7.x standard** (GDScript, без .NET/C#): в среде разработки установлена
  `Godot 4.7.1.stable.fedora`.
- Python 3.10+ — для инструментов валидации/seed-sweep (только dev-time).
- Bash, Git.

## Быстрый старт

```bash
# Импорт ресурсов и кэша class_name (обязателен на свежем checkout)
godot --headless --path . --import

# Все headless-тесты
godot --headless --path . --script res://tests/test_runner.gd

# Валидатор данных
python3 tools/validate_data.py --data data
python3 tools/validate_data.py --selftest

# Полный локальный quality gate (тесты, данные, smoke сцены, seed-sweep, бенчмарк)
bash tools/ci.sh

# Seed-sweep отдельно
godot --headless --path . --script res://tools/seed_sweep.gd -- --seeds=200 --chunks=20

# Бенчмарк эволюции (200 игровых лет headless ≤ 30 с)
godot --headless --path . --script res://tools/evolution_benchmark.gd -- --years=200

# Эталонная проверка M3 (seed 2026/42, 60 лет, налог/закон/технология)
godot --headless --path . --script res://tools/m3_reference.gd

# Player smoke (пол, WASD, RU-раскладка)
godot --headless --path . --fixed-fps 60 --script res://tools/player_smoke.gd

# Пересобрать атлас текстур блоков (детерминированно)
python3 tools/build_texture_atlas.py
```

Ожидаемый результат тестов: строка `Results: N passed, 0 failed` и код возврата 0.

## Структура

```
src/core/        контракты, RNG, state hash, общие типы
src/simulation/  часы, календарь, CommandBus, EventBus, SimulationRunner, TimeOfDay
src/data/        реестры блоков и рецептов (JSON)
src/world/       макро-мир (высота/климат/биомы/реки/ресурсы), сезоны и погода (M2)
src/voxel/       чанки, мешер (UV + текстуры), BlockTextures, VoxelWorld, ChunkStreamer (M1/M2)
src/evolution/   геном, шаблоны видов, EvolutionEngine, локальные существа (M2)
src/civilization/ CivilizationEngine (поселения/государства), SettlementMaterializer (M3)
src/economy/     EconomyEngine: биомные доходы, производство, налоги, рост (M3)
src/politics/    TechnologyRegistry и data/politics/technologies.json (DAG, M3)
src/military/    армии, движение, снабжение, бои (M3 — базово в CivilizationEngine)
src/character/   персонаж, инвентарь, крафт (M1+)
src/ai/          StateAI: налог/законы/торговля/война/мир/армия (M3)
src/save/        сохранения v3, миграции (M1+/M2+/M3)
src/ui/          HUD, StatePanel (сводка, карта, ledger, tech tree)(M1+/M3)
src/presentation/ камера, ввод, рендер, звук, VFX (M1+)
src/modes/       Character / State / God контроллеры (M4)
src/app/         composition root, bootstrap, debug overlay
assets/          EVOLAND_TEXTURES (787 PNG) и EVOLAND_ATLAS.png/json
data/            JSON-определения контента
tests/           headless-тесты (unit, integration, determinism, performance)
tools/           валидатор данных, CI, seed-sweep, бенчмарки, player_smoke, атлас текстур
docs/            технический проект, ADR, архитектура, план MVP
```

## Документация

- [`docs/00-technical-design.md`](docs/00-technical-design.md) — технический проект EVOLAND.
- [`docs/superpowers/plans/2026-12-21-evland-m0.md`](docs/superpowers/plans/2026-12-21-evland-m0.md) — план M0.
- [`docs/superpowers/plans/2026-12-21-evland-m1.md`](docs/superpowers/plans/2026-12-21-evland-m1.md) — план M1.
- [`docs/superpowers/plans/2026-12-21-evland-m2.md`](docs/superpowers/plans/2026-12-21-evland-m2.md) — план M2.
- [`docs/superpowers/plans/2026-12-21-evland-m3.md`](docs/superpowers/plans/2026-12-21-evland-m3.md) — план M3.
- [`docs/architecture.md`](docs/architecture.md) — слои и правила зависимостей.
- [`docs/simulation-model.md`](docs/simulation-model.md) — время, тики, LOD, детерминизм.
- [`docs/mvp-plan.md`](docs/mvp-plan.md) — план MVP M0–M4 и критерии приёмки.
- [`docs/adr/`](docs/adr/) — принятые архитектурные решения.

## Принципы разработки

1. Сначала тест (RED), затем минимальная реализация (GREEN), затем рефакторинг.
2. Никаких `TODO`/фиктивных механик вместо работающих.
3. Детерминизм: собственный RNG, фиксированный порядок фаз, `state_hash` в тестах.
4. Домены общаются только через контракты/команды/события, без циклических импортов.
5. Работающие модули не переписываются без необходимости; решения фиксируются в ADR.
