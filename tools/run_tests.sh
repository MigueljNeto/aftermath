#!/usr/bin/env bash
# Roda os testes do projeto Godot sem janela (gdUnit4).
# Uso: tools/run_tests.sh [-v] [caminho res:// dos testes, padrão res://tests]
#   -v  saída completa do gdUnit4 (padrão: só falhas, erros de script e o resumo)
# Código de saída: 0 = todos passaram; diferente de 0 = falha ou erro.
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
VERBOSE=0
if [[ "${1:-}" == "-v" ]]; then
	VERBOSE=1
	shift
fi
# Importa os recursos (necessário num checkout limpo, sem a pasta .godot/).
"$GODOT" --headless --path . --import >/dev/null 2>&1
# Saves dos testes numa pasta própria, longe dos saves do jogador.
export AFTERMATH_SAVE_DIR="${AFTERMATH_SAVE_DIR:-user://test_saves}"
CMD=("$GODOT" --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a "${1:-res://tests}" --ignoreHeadlessMode)
if [[ $VERBOSE -eq 1 ]]; then
	exec "${CMD[@]}"
fi
LOG="$(mktemp)"
"${CMD[@]}" >"$LOG" 2>&1
CODE=$?
sed 's/\x1b\[[0-9;]*m//g' "$LOG" | awk '
	/ FAILED/ && / > / { show = 1 }
	/Parse Error|Compile Error|SCRIPT ERROR/ { print; next }
	show && /^Statistics:|PASSED|STARTED/ { show = 0 }
	show && NF { print }
	/^Overall Summary:/ { print }
'
rm -f "$LOG"
exit $CODE
