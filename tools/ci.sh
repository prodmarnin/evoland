#!/usr/bin/env bash
# Локальный quality gate EVOLAND: импорт Godot, headless-тесты, валидатор данных,
# Python-тесты инструментов и проверка логов на ошибки.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

GODOT_BIN="${GODOT_BIN:-godot}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/evoland-ci.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT
IMPORT_LOG="$TMP_DIR/import.log"
TEST_LOG="$TMP_DIR/test.log"

echo "[1/5] Godot import..."
if ! timeout 90 "$GODOT_BIN" --headless --path . --import >"$IMPORT_LOG" 2>&1; then
  echo "ОШИБКА: godot --import завершился неуспешно" >&2
  tail -40 "$IMPORT_LOG" >&2
  exit 1
fi

echo "[2/5] Headless-тесты..."
if ! timeout 90 "$GODOT_BIN" --headless --path . --script res://tests/test_runner.gd >"$TEST_LOG" 2>&1; then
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

echo "[3/5] Валидатор данных..."
python3 tools/validate_data.py --data data

echo "[4/5] Selftest и unit-тесты инструментов..."
python3 tools/validate_data.py --selftest
python3 -m unittest discover -s tools -p 'test_*.py'

echo "[5/5] Готово."
echo "CI OK"
