#!/bin/bash
# tests/run.sh [MUSTER] – führt alle Prüfungen tests/t-*.sh aus (oder nur die, deren Name MUSTER enthält).
# Reines Bash, keine Abhängigkeiten; läuft auf macOS (/bin/bash 3.2) und Linux. Ausstieg 1 bei Fehlern.
#   T_VERBOSE=1 bash tests/run.sh      zeigt auch die gelungenen Prüfungen
set -u
HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "$HERE/.." && pwd -P)
export ROOT
T_RESULT=$(mktemp "${TMPDIR:-/tmp}/wowmac-tests.XXXXXX") || exit 1
export T_RESULT
filter=${1:-}
n=0
for t in "$HERE"/t-*.sh; do
  [ -f "$t" ] || continue
  case "$(basename "$t")" in *"$filter"*) ;; *) continue;; esac
  n=$((n + 1))
  # Jede Datei in einer eigenen Subshell: eigenes HOME, eigene Funktionen, kein Durchsickern
  # shellcheck disable=SC1090,SC1091
  ( set -u; cd "$ROOT" && . "$HERE/lib.sh" && . "$t"; t_done ) || printf '%-28s ABBRUCH (Skript selbst gescheitert)\n' "$(basename "$t")"
done
pass=0; fail=0; skip=0
while read -r p f s _; do pass=$((pass + p)); fail=$((fail + f)); skip=$((skip + s)); done < "$T_RESULT"
rm -f "$T_RESULT"
printf '%s\nPrüfdateien: %d  –  %d ok, %d Fehler, %d ausgelassen\n' "----------------------------------------------" "$n" "$pass" "$fail" "$skip"
[ "$n" -gt 0 ] || { echo "Keine Prüfdateien gefunden."; exit 1; }
[ "$fail" -eq 0 ]
