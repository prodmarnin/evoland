# Архитектура EVOLAND

Источник истины — [`00-technical-design.md`](00-technical-design.md). Здесь краткая
карта слоёв и правила зависимостей.

```
app/ (composition root, DI, bootstrap)
 ├── modes/          CharacterController, StateController, GodController
 ├── ui/ + presentation/  read-модели, команды, камера/ввод/рендер/звук
 ├── simulation/     Clock, Calendar, CommandBus, EventBus, SimulationRunner
 ├── save/           SaveManager, регионы, миграции (через ISaveable)
 ├── domain/         world, voxel, evolution, civilization, economy,
 │                   politics, military, character, ai
 └── core/ + data/   контракты, RNG, state hash, определения контента
```

## Правила

1. `core/` и `data/` не зависят от игровых модулей.
2. Домены не импортируют друг друга напрямую — только `core/contracts/`.
3. `simulation/` вызывает системы через `ISimSystem` в порядке `(phase, system_id)`.
4. Мутации — через `CommandBus` и `ICommand`; `EventBus` — только факты/уведомления.
5. UI/presentation читают read-модели и отправляют команды; прямых мутаций нет.
6. `save/` работает через `ISaveable`; домены не знают о `SaveManager`.
7. Внешние зависимости (время, файлы, RNG) инжектируются для headless-тестов.

## Текущее состояние (M0 + M1 + M2)

M0: `EvolRng`, `GameCalendar`, `SimulationClock`, контракты, `CommandBus`, `EventBus`,
`StateHash`, `SimulationContext`, `SimulationRunner`, headless-раннер и валидатор данных.

M1: `BlockRegistry`/`RecipeRegistry` (JSON), `MacroWorld` (высота/климат/биомы/реки/
ресурсы), `ChunkColumn`/`ChunkGenerator` (16×128×16, padded-швы, деревья, руды),
`ChunkMesher` (face culling, vertex color, отдельная коллизия только для твёрдых
блоков), `VoxelWorld` + дельты, `ChunkStreamer` (WorkerThreadPool, LOD-радиус,
коллизия вблизи), `TimeOfDay`, `Inventory`/`Crafting`, `PlayerController`,
`GameHud`, `GameRoot` и `scenes/main.tscn`.

M2: `Genome` (10 признаков, границы, derived stats, детерминированная мутация,
шаблоны видов в `data/evolution/species.json`), `WeatherSystem` (4 сезона по 90
дней, детерминированные погода/температура/осадки/ветер от seed, дня и климата
клетки, снег только при холоде), `EvolutionEngine` (популяции по 64×64 клеткам,
ёмкости биомов и сезонов, хищничество, отбор к оптимуму среды, мутации,
миграция, аллопатрическое видообразование с сохранением суммы популяций,
вымирание, порог разумности, журнал событий, сериализация и `state_hash`,
`materialize_local`), `CreatureManager` (простые меши существ около игрока из
материализованных макропопуляций, блуждание, выгрузка), `SaveManager` v2
(секция `evolution`, миграция v1→v2, валидация), интеграция в `GameRoot`/`GameHud`
(месячный тик по часам, погода в HUD и освещении/фоне, уведомления о событиях).

Следующие этапы: M3 (цивилизация/прото-государство), M4 (god mode, переключение
режимов, полировка).
