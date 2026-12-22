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

M3: `TechnologyRegistry` (JSON-DAG из 7 технологий), `EconomyEngine` (биомные
доходы, производство/потребление, налоги, исследования, рост), `CivilizationEngine`
(поселения и государства из разумных видов, экономика/рост/строительство, казна,
налог/законы, исследования, дипломатия/торговля/война/армия, события,
сериализация/`state_hash`), `StateAI` (решения по интересам), `WorldSimulation`
(месячный тик «эволюция → цивилизация → AI»), `SettlementMaterializer` (дома
поселений в воксельных дельтах), `StatePanel` (карта/outliner/ledger/tech tree/
кнопки управления), `SaveManager` v3 (секция `civilization`, миграции v1/v2→v3),
интеграция в `GameRoot`/`GameHud`/`PlayerController` (G — панель государства,
блокировка ввода, уведомления о событиях цивилизации).

- **Визуал:** `ChunkMesher` строит UV-развёртку по атласу `EVOLAND_ATLAS.png`
  (`BlockTextures`: 44 тайла, верх/бок/низ, 2–3 варианта на блок, alpha-cutout
  листвы); `ChunkStreamer` использует текстурный `StandardMaterial3D`
  (nearest-фильтр, fallback на vertex color); `CreatureManager` — модульные меши
  существ с текстурами `CREATURES`/`EQUIPMENT`; `GameRoot` — процедурное небо,
  туман, glow и погодная облачность. Коллизия чанков строится с лицевой
  обмоткой Godot (`collision_faces` разворачивает треугольники), поэтому
  персонаж устойчиво стоит на террейне; ввод WASD поддерживает RU/EN раскладки
  и проверяется `tools/player_smoke.gd` в CI.

Следующие этапы: M4 (god mode, переключение режимов, полировка).

## Переделка в «Живой мир» (2026-12-22, ADR-0007)

Главная сцена переведена с воксельного от первого лица на обзорную 3D-стратегию:
`WorldGameRoot`, `StrategyTerrain` (сглаженный ландшафт по биомам с текстурами,
вода-шейдер, MultiMesh-деревья/камни/трава), `SettlementView` (низкополигональные
поселения), `FaunaView` (стада/хищники), `StrategyCamera` (WASD/поворот/зум/выбор
клетки), `StrategyHud`, `StrategySaveManager`. Воксельные блоки, копание, крафт и
хотбар в игре отсутствуют; legacy-модули M1 оставлены только для тестов.
Проверки: 2047 проверок Godot / 157 тестов в 36 файлах, 15 Python-тестов,
`input_smoke` (WASD/RU/Q-E) и `m3_reference` зелёные, windowed Vulkan P106-100
снял кадр 1280×720 без ошибок (26 973 цвета).

## Режим героя и визуальный стиль (2026-12-22, ADR-0008)

Поверх «Живого мира» добавлен играбельный слой от третьего лица:
`HeroController` (ходьба/бег/прыжок по высотной сетке, орбитальная камера,
удар), `HeroState`, `Villager`, `ResourceNode`, `Predator`, `HeroHud` и
переключение `F`/`Tab` в `WorldGameRoot`. Секция `hero` в сейве
`StrategySaveManager` необязательна (версия 1 совместима со старыми сейвами).
Шейдеры `terrain`/`foliage`/`character`/`sky` подключены к ландшафту,
растительности, персонажам/фауне и небу; палитра Evoland — в
`MaterialLibrary.PALETTE`. Проверки: 2120 проверок Godot / 165 тестов в
38 файлах, `input_smoke` включает героя (движение, прыжок, добыча, удар),
полный `bash tools/ci.sh` зелёный.

## Бесконечные внешние земли (2026-12-22, ADR-0009)

За кромкой симулируемого ядра мир продолжается: `ProceduralWilds` даёт
детерминированные высоты/биомы от seed и мировых координат, `InfiniteTerrain`
стримит чанки 8×8 клеток вокруг героя или камеры (биомные меши, деревья, трава,
камни, следующий за фокусом океан) и выгружает дальние. `StrategyTerrain.
sample_height` смешивает кромку ядра с процедурным рельефом на 48 мировых
единиц, поэтому шва нет. Симуляция эволюции/цивилизации остаётся в ядре;
внешние земли — исследовательский слой. Проверки: 2755 проверок Godot /
172 теста в 40 файлах, `input_smoke` подтверждает 25 внешних чанков
(`wilds_chunks=25`), полный CI зелёный.

## Воксельные террасы и кубический стиль (2026-12-22)

После замечания «игра плоская» сглаженный ландшафт заменён воксельными
террасами: `StrategyTerrain.sample_height` квантует высоту по шагу 1.5, а
`build_region_meshes` строит верхние грани клеток и вертикальные обрывы к
низким соседям с каменным материалом. Этот же мешер используют бесконечные
чанки (`InfiniteTerrain` больше не собирает меши сам). Деревья, камни,
животные и гуманоиды собраны из кубических примитивов (`BoxMesh`), а окружение
получило ACES-тонмаппинг, SSAO, объёмный туман, glow и мягкие тени.
