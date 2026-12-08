#!/bin/bash
# logging.sh – Protokoll, Fortschrittsdatei für die Installer-App, Fehlerausstieg, Sperre.
# Wird von lib/common.sh geladen.

LOGFILE=/dev/null
CAFF_PID=""
CUR_STEP=0; CUR_TEXT=""
LAST_KEY=""

ts()  { date "+%Y-%m-%d %H:%M:%S"; }
log() { echo "[$(ts)] $*"; }

# Fortschritt für die Installer-App: PHASE<TAB>PROZENT<TAB>TEXT<TAB>DETAIL (atomar geschrieben)
status() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "${4:-}" > "$STATUS.tmp" && mv "$STATUS.tmp" "$STATUS"; }

die() {
  log "FEHLER: $*"
  status FAIL 0 "$*" "Protokoll: $LOGFILE"
  [ "$GUI" = 1 ] || osa_alert "WoW-Mac: Fehler" "$*" || true
  exit 1
}

# ---- Dialoge (nur im Terminal-Modus; die App fragt selbst) ----
osa_alert() { osascript - "$1" "$2" <<'OSA' >/dev/null 2>&1
on run argv
  display alert (item 1 of argv) message (item 2 of argv) as critical buttons {"OK"} default button 1
end run
OSA
}

start_logging() {   # NAME – Protokolldatei anlegen; im GUI-Modus geht alles nur dorthin
  LOGFILE="$LOGDIR/$1-$(date +%Y%m%d-%H%M%S).log"
  if [ "$GUI" = 1 ]; then exec >>"$LOGFILE" 2>&1; else exec > >(tee -a "$LOGFILE") 2>&1; fi
  log "WoW-Mac $WOWMAC_VERSION – $1 – macOS $(sw_vers -productVersion) – $(sysctl -n machdep.cpu.brand_string 2>/dev/null)"
}

take_lock() {   # nur ein Installer-Lauf zugleich; hält den Mac wach (caffeinate), räumt beim Ende auf
  if ! mkdir "$SUPPORT/lock" 2>/dev/null; then
    local p; p=$(cat "$SUPPORT/lock/pid" 2>/dev/null)
    if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then die "Der Installer läuft bereits."; fi
    rm -rf "$SUPPORT/lock"; mkdir "$SUPPORT/lock" || die "Sperre nicht möglich"
  fi
  echo $$ > "$SUPPORT/lock/pid"
  trap 'rm -rf "$SUPPORT/lock"; [ -n "$CAFF_PID" ] && kill "$CAFF_PID" 2>/dev/null' EXIT
  trap 'log "Abgebrochen."; status FAIL 0 "Abgebrochen." ""; exit 143' TERM INT HUP
  caffeinate -dimsu -w $$ & CAFF_PID=$!
}

# ---- Schritte und Fortschritt (grob nach Dauer gewichtet; Schritt 8 dauert am längsten) ----
step_base() { case $1 in 1) echo 0;; 2) echo 2;; 3) echo 4;; 4) echo 12;; 5) echo 14;; 6) echo 24;; 7) echo 26;; 8) echo 30;; 9) echo 90;; *) echo 95;; esac; }
step_span() { case $1 in 3) echo 8;; 5) echo 10;; 8) echo 60;; *) echo 2;; esac; }
step() { CUR_STEP=$1; CUR_TEXT=$2; log "== Schritt $1/$TOTAL_STEPS: $2"; status RUN "$(step_base "$1")" "$2" ""; }
detail() {   # TEXT [PROZENT_DES_SCHRITTS] – ins Protokoll nur, wenn sich mehr als die Zahlen ändert
  local p=${2:-0} key; key=$(printf '%s' "$1" | tr -d '0-9')
  [ "$key" = "$LAST_KEY" ] || { log "   $1"; LAST_KEY=$key; }
  status RUN $(( $(step_base "$CUR_STEP") + $(step_span "$CUR_STEP") * p / 100 )) "$CUR_TEXT" "$1"
}
