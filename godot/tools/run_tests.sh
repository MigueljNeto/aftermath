#!/usr/bin/env bash
# Roda os testes do projeto Godot sem janela (gdUnit4).
# Uso: godot/tools/run_tests.sh [caminho res:// dos testes, padrão res://tests]
# Código de saída: 0 = todos passaram; diferente de 0 = falha ou erro.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
# Importa os recursos (necessário num checkout limpo, sem a pasta .godot/).
"$GODOT" --headless --path . --import >/dev/null 2>&1
exec "$GODOT" --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
	-a "${1:-res://tests}" --ignoreHeadlessMode
