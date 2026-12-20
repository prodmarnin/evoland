# EVOLAND

**EVOLAND** — песочница с воксельным миром, эволюцией и стратегией: игрок может
существовать как персонаж, управлять государством или действовать как бог, а все
три режима работают с одной живой симуляцией и одним миром.

Текущий этап: **M1 — воксельный мир и персонаж** (макро-генерация 1024×1024×128,
чанки 16×16×128, асинхронный стриминг, персонаж 1/3 лица, добыча/установка
блоков, инвентарь/крафт, день/ночь, сохранение мира с дельтами). Фундамент M0
(контракты, RNG, часы, `SimulationRunner`, тесты) сохранён и используется.

## Запуск игры (M1)

```bash
godot --path .                  # запустить EVOLAND
godot --path . -- --seed=777    # другой seed мира
```

Управление:

- `WASD` — движение, `Space` — прыжок, `Shift` — бег, мышь — обзор
- `V` — переключить первое/третье лицо
- `ЛКМ` — сломать блок, `ПКМ` — поставить выбранный блок из хотбара
- `1–9` — выбрать слот, `C` — скрафтить первый доступный рецепт (wood → planks, 4 stone → stone_bricks)
- `F5` — сохранить мир (`user://saves/evoland_world.json`), `F9` — загрузить
- `T` — скорость времени 1× → 10× → 100× → 1000× → 1×
- `Esc` — освободить/захватить курсор мыши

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

# Полный локальный quality gate (тесты, данные, smoke сцены, seed-sweep)
bash tools/ci.sh

# Seed-sweep отдельно
godot --headless --path . --script res://tools/seed_sweep.gd -- --seeds=200 --chunks=20
```

Ожидаемый результат тестов: строка `Results: N passed, 0 failed` и код возврата 0.

## Структура

```
src/core/        контракты, RNG, state hash, общие типы
src/simulation/  часы, календарь, CommandBus, EventBus, SimulationRunner, TimeOfDay
src/data/        реестры блоков и рецептов (JSON)
src/world/       макро-мир (высота/климат/биомы/реки/ресурсы) и генератор чанков (M1)
src/voxel/       чанки, мешер, VoxelWorld с дельтами, асинхронный ChunkStreamer (M1)
src/evolution/   геномы, виды, популяции, отбор (M2+)
src/civilization/ поселения, культуры, демография (M3+)
src/economy/     производство, запасы, торговля, бюджеты (M3+)
src/politics/    государства, законы, технологии, дипломатия (M3+)
src/military/    армии, движение, снабжение, бои (M3+)
src/character/   персонаж, инвентарь, крафт (M1+)
src/ai/          utility/strategic AI, pathfinding (M2+)
src/save/        сохранения, регионы, миграции (M1+)
src/ui/          HUD, карта, outliner, ledger, tech tree (M1+/M3+)
src/presentation/ камера, ввод, рендер, звук, VFX (M1+)
src/modes/       Character / State / God контроллеры (M4)
src/app/         composition root, bootstrap, debug overlay
data/            JSON-определения контента
tests/           headless-тесты (unit, integration, determinism, performance)
tools/           валидатор данных, CI, будущие seed-sweep/бенчмарки
docs/            технический проект, ADR, архитектура, план MVP
```

## Документация

- [`docs/00-technical-design.md`](docs/00-technical-design.md) — технический проект EVOLAND.
- [`docs/superpowers/plans/2026-12-21-evland-m0.md`](docs/superpowers/plans/2026-12-21-evland-m0.md) — план M0.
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
