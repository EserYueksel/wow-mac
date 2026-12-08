#!/bin/bash
# tests/lib.sh – winziges Prüfgerüst in reinem Bash (läuft mit /bin/bash 3.2 auf macOS und bash 5 auf Linux).
# Keine Abhängigkeiten. Wird von tests/run.sh geladen; jede Prüfdatei tests/t-*.sh läuft in einer eigenen Subshell.
#
#   t_eq ERWARTET IST [BESCHREIBUNG]     Zeichenketten gleich?
#   t_ne UNERWARTET IST [BESCHREIBUNG]   Zeichenketten verschieden?
#   t_ok BESCHREIBUNG BEFEHL [ARG...]    Befehl liefert 0?
#   t_fails BESCHREIBUNG BEFEHL [ARG...] Befehl liefert ungleich 0?
#   t_match MUSTER TEXT [BESCHREIBUNG]   TEXT enthält das erweiterte Grep-Muster?
#   t_skip BESCHREIBUNG                  Prüfung ausgelassen (zählt nicht als Fehler)
#
# Jede Prüfdatei setzt am Anfang T_NAME (Name der Gruppe). Die Zähler landen in $T_RESULT (eine Datei),
# damit run.sh sie über die Subshells hinweg einsammeln kann.

T_PASS=0; T_FAIL=0; T_SKIPPED=0
T_NAME="${T_NAME:-?}"

_t_report() {   # STATUS BESCHREIBUNG [DETAIL]
  case $1 in
    ok)   T_PASS=$((T_PASS + 1)); [ "${T_VERBOSE:-0}" = 1 ] && printf '  ok    %s\n' "$2" ;;
    fail) T_FAIL=$((T_FAIL + 1)); printf '  FEHLT %s\n' "$2"; [ -n "${3:-}" ] && printf '        %s\n' "$3" ;;
    skip) T_SKIPPED=$((T_SKIPPED + 1)); printf '  (aus) %s\n' "$2" ;;
  esac
  return 0
}

t_eq() {
  if [ "$1" = "$2" ]; then _t_report ok "${3:-gleich}"
  else _t_report fail "${3:-gleich}" "erwartet: [$1]  ist: [$2]"; fi
}
t_ne() {
  if [ "$1" != "$2" ]; then _t_report ok "${3:-verschieden}"
  else _t_report fail "${3:-verschieden}" "beide: [$1]"; fi
}
t_ok() {
  local d=$1; shift
  if "$@" >/dev/null 2>&1; then _t_report ok "$d"; else _t_report fail "$d" "Befehl schlug fehl: $*"; fi
}
t_fails() {
  local d=$1; shift
  if "$@" >/dev/null 2>&1; then _t_report fail "$d" "Befehl lief durch, sollte aber scheitern: $*"; else _t_report ok "$d"; fi
}
t_match() {
  # grep liest alles (kein -q): sonst bricht printf mit "Broken pipe" ab, sobald grep früh fündig wird
  if printf '%s\n' "$2" | grep -E -- "$1" >/dev/null 2>&1; then _t_report ok "${3:-enthält $1}"
  else _t_report fail "${3:-enthält $1}" "Muster [$1] fehlt in: [$(printf '%s' "$2" | head -c 300)]"; fi
}
t_skip() { _t_report skip "$1"; }

# Ein frisches, leeres HOME für Prüfungen, die Dateien anlegen (Zustand, Protokolle).
t_tmp_home() {
  local d; d=$(mktemp -d "${TMPDIR:-/tmp}/wowmac-test.XXXXXX") || return 1
  export HOME="$d"
  printf '%s' "$d"
}

t_done() {
  printf '%s %s %s %s\n' "$T_PASS" "$T_FAIL" "$T_SKIPPED" "$T_NAME" >> "$T_RESULT"
  printf '%-28s %3d ok, %d Fehler, %d ausgelassen\n' "$T_NAME" "$T_PASS" "$T_FAIL" "$T_SKIPPED"
}
