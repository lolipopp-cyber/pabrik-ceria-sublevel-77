#!/bin/bash
# Menjalankan semua bagian tes, 2 proses sekaligus, simpanan terpisah dari pemain.
cd "$(dirname "$0")/.." || exit 1
T=${TEST_TMP:-$(mktemp -d)}; export T
part() {
  export XDG_DATA_HOME="$T/$1"; mkdir -p "$XDG_DATA_HOME"
  timeout "${LIMIT:-75}" godot --headless --fixed-fps 30 --path . --script res://tests/smoke.gd -- "$1" >"$T/$1.log" 2>&1 &
  local p=$!
  while kill -0 $p 2>/dev/null; do sleep 1; grep -q 'SCRIPT ERROR' "$T/$1.log" && { kill $p; break; }; done
  wait $p; echo "[$1] exit $? ${SECONDS}s"; grep -vE '^Godot Engine|^$' "$T/$1.log" | sort | uniq -c | sort -rn | cut -c1-240 | head -${LINES_MAX:-14}
}
export -f part
printf '%s\n' ${@:-rakit main 1-20 21-40 41-60 61-80} | xargs -P 2 -I{} bash -c 'part {}'
