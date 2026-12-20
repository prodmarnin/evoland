# Данные EVOLAND

Здесь лежат JSON-определения контента. Формат файла:

```json
{
  "kind": "block",
  "version": 1,
  "definitions": [
    {"id": "stone"},
    {"id": "grass_block"}
  ]
}
```

Допустимые `kind`: `block`, `biome`, `species_template`, `technology`,
`building`, `resource`. ID — `lowercase` в `snake_case`/`kebab-case`
(`^[a-z0-9]+(?:[_-][a-z0-9]+)*$`), уникальны в пределах `kind`.

Для `kind: "technology"` дополнительно обязательны:
- `cost` — число > 0;
- `prerequisites` — список ID технологий; ссылки должны существовать, граф
  зависимостей — быть DAG (без циклов).

Каталог `schemas/` валидатором не разбирается как данные (там будут JSON Schema).

Проверка:

```bash
python3 tools/validate_data.py --data data
python3 tools/validate_data.py --selftest
```

Реальные определения блоков/биомов/видов/технологий появятся на этапах M1–M3.
