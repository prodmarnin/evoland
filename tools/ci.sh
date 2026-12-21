#!/usr/bin/env bash
# Локальный quality gate EVOLAND: импорт Godot, headless-тесты, валидатор данных,
# Python-тесты инструментов, smoke главной сцены и seed-sweep генерации мира.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

GODOT_BIN="${GODOT_BIN:-godot}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/evoland-ci.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT
IMPORT_LOG="$TMP_DIR/import.log"
TEST_LOG="$TMP_DIR/test.log"
SCENE_LOG="$TMP_DIR/scene.log"
SWEEP_LOG="$TMP_DIR/sweep.log"
BENCH_LOG="$TMP_DIR/evolution_bench.log"
M3_LOG="$TMP_DIR/m3_reference.log"

echo "[1/8] Godot import..."
if ! timeout 90 "$GODOT_BIN" --headless --path . --import >"$IMPORT_LOG" 2>&1; then
  echo "ОШИБКА: godot --import завершился неуспешно" >&2
  tail -40 "$IMPORT_LOG" >&2
  exit 1
fi

echo "[2/8] Headless-тесты..."
if ! timeout 120 "$GODOT_BIN" --headless --path . --script res://tests/test_runner.gd >"$TEST_LOG" 2>&1; then
  echo "ОШИБКА: headless-тесты завершились неуспешно" >&2
  tail -60 "$TEST_LOG" >&2
  exit 1
fi
if ! grep -Eq '^Results: [1-9][0-9]* passed, 0 failed$' "$TEST_LOG"; then
  echo "ОШИБКА: нет строки 'Results: N passed, 0 failed'" >&2
  tail -40 "$TEST_LOG" >&2
  exit 1
fi
if grep -nE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|Parse Error:)' "$IMPORT_LOG" "$TEST_LOG" >/dev/null; then
  echo "ОШИБКА: в логах Godot найдены ошибки:" >&2
  grep -nE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|Parse Error:)' "$IMPORT_LOG" "$TEST_LOG" >&2 || true
  exit 1
fi
tail -3 "$TEST_LOG"

echo "[3/8] Валидатор данных..."
python3 tools/validate_data.py --data data

echo "[4/8] Selftest и unit-тесты инструментов..."
python3 tools/validate_data.py --selftest
python3 -m unittest discover -s tools -p 'test_*.py'

echo "[5/8] Headless smoke главной сцены..."
if ! timeout 60 "$GODOT_BIN" --headless --path . --fixed-fps 60 --quit-after 30 --scene res://scenes/main.tscn >"$SCENE_LOG" 2>&1; then
  echo "ОШИБКА: главная сцена завершилась неуспешно" >&2
  tail -60 "$SCENE_LOG" >&2
  exit 1
fi
if ! grep -q "EVOLAND M3 ready" "$SCENE_LOG"; then
  echo "ОШИБКА: главная сцена не вывела маркер готовности" >&2
  tail -40 "$SCENE_LOG" >&2
  exit 1
fi
if grep -nE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|Parse Error:)' "$SCENE_LOG" >/dev/null; then
  echo "ОШИБКА: в логе главной сцены найдены ошибки:" >&2
  grep -nE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|Parse Error:)' "$SCENE_LOG" >&2 || true
  exit 1
fi
grep "EVOLAND M3 ready" "$SCENE_LOG"

echo "[6/8] Seed sweep (200 seed, 20 чанков)..."
if ! timeout 120 "$GODOT_BIN" --headless --path . --script res://tools/seed_sweep.gd -- --seeds=200 --chunks=20 >"$SWEEP_LOG" 2>&1; then
  echo "ОШИБКА: seed sweep провален" >&2
  cat "$SWEEP_LOG" >&2
  exit 1
fi
if ! grep -Eq '^Seed sweep: .*failures=0' "$SWEEP_LOG"; then
  echo "ОШИБКА: в seed sweep есть провалы" >&2
  cat "$SWEEP_LOG" >&2
  exit 1
fi
tail -2 "$SWEEP_LOG"

echo "[7/8] Бенчмарк эволюции (200 лет, ≤ 30 с)..."
if ! timeout 90 "$GODOT_BIN" --headless --path . --script res://tools/evolution_benchmark.gd -- --years=200 >"$BENCH_LOG" 2>&1; then
  echo "ОШИБКА: бенчмарк эволюции провален" >&2
  cat "$BENCH_LOG" >&2
  exit 1
fi
if ! grep -Eq '^Evolution benchmark: .*failures=0' "$BENCH_LOG"; then
  echo "ОШИБКА: в бенчмарке эволюции есть провалы" >&2
  cat "$BENCH_LOG" >&2
  exit 1
fi
if grep -nE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|Parse Error:)' "$BENCH_LOG" >/dev/null; then
  echo "ОШИБКА: в логе бенчмарка найдены ошибки:" >&2
  grep -nE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|Parse Error:)' "$BENCH_LOG" >&2 || true
  exit 1
fi
grep "Evolution benchmark" "$BENCH_LOG"

echo "[8/8] Эталонная проверка M3 (seed 2026/42, 60 лет, налог/закон/технология)..."
if ! timeout 120 "$GODOT_BIN" --headless --path . --script res://tools/m3_reference.gd >"$M3_LOG" 2>&1; then
  echo "ОШИБКА: эталонная проверка M3 провалена" >&2
  cat "$M3_LOG" >&2
  exit 1
fi
if ! grep -Eq '^M3 reference: .*failures=0' "$M3_LOG"; then
  echo "ОШИБКА: в эталонной проверке M3 есть провалы" >&2
  cat "$M3_LOG" >&2
  exit 1
fi
if grep -nE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|Parse Error:)' "$M3_LOG" >/dev/null; then
  echo "ОШИБКА: в логе проверки M3 найдены ошибки:" >&2
  grep -nE '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|Parse Error:)' "$M3_LOG" >&2 || true
  exit 1
fi
grep "M3 reference" "$M3_LOG"
echo "CI OK"
