#!/bin/bash
# state.sh – Zustand der Installation: Zeilen KEY=wert in $STATE (Wert bis Zeilenende, beliebige
# Zeichen außer Zeilenumbruch). Die Datei wird nie per "source" eingelesen.
# Wird von lib/common.sh geladen.

state_get() { [ -f "$STATE" ] && grep "^$1=" "$STATE" | tail -1 | cut -d= -f2-; }
state_set() {
  local k=$1 v tmp="$STATE.tmp"
  v=$(printf '%s' "$2" | tr '\n' ' ')
  { [ -f "$STATE" ] && grep -v "^$k=" "$STATE"; printf '%s=%s\n' "$k" "$v"; } > "$tmp" && mv "$tmp" "$STATE"
}
