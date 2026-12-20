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

## Текущее состояние (M0)

Реализованы: `EvolRng`, `GameCalendar`, `SimulationClock`, контракты,
`CommandBus`, `EventBus`, `StateHash`, `SimulationContext`, `SimulationRunner`,
headless-раннер тестов и валидатор данных. Доменные модули — задел на M1+.
