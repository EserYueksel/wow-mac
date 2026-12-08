#!/bin/bash
# wow-common.sh – gemeinsame Bibliothek der Gast-Skripte in der Linux-VM (Ubuntu, bash 5).
# Liegt unter /usr/local/lib/wow-mac/wow-common.sh; jedes Skript lädt sie als Erstes:
#   . /usr/local/lib/wow-mac/wow-common.sh || exit 1
# Hier steht alles, was mehr als ein Skript braucht: Einstellungen laden, Protokoll, "läuft WoW?",
# Bildschirmgröße und -modus, Leistungsmodus-Rechnung, Dateien im Laufzeitordner. Kein Code außerhalb von
# Funktionen außer den Konstanten – die Bibliothek tut beim Laden nichts.

WOWMAC_GUEST_VERSION="1.4.0"          # muss WOWMAC_VERSION in installer/lib/constants.sh entsprechen (prüft tests/)

# shellcheck disable=SC2034   # die Skripte lesen diese Werte
WOW_GAME_DIR=/mnt/wow                 # VirtFS-Freigabe des Spielordners vom Mac
WOW_PROC_PATTERN='C:\\WoW\\Wow.exe'   # pgrep -f: so heißt der Wine-Prozess des Spiels
# HOME kann fehlen: der UTM-Gastagent startet wow-launch, wow-doctor und wow-provision (set -u!) mit leerer
# Umgebung. Deshalb hier und in wow_conf_load nie ein nacktes $HOME.
WOW_LOGDIR="${HOME:-/tmp}/wow-logs"
# Laufzeitordner der Sitzung (verschwindet beim Abmelden) und die Dateien darin. Skripte, die als root
# für den Spieler-Benutzer arbeiten (wow-launch, wow-doctor), rufen wow_rt_set /run/user/<UID> auf.
# shellcheck disable=SC2034   # die Skripte lesen diese Dateinamen
wow_rt_set() {   # ORDNER
  WOW_RT=$1
  WOW_SCALE_FILE="$WOW_RT/wow-scale"           # "FAKTOR BREITExHÖHE": Leistungsmodus aktiv für diese gemeldete Größe
  WOW_ORIGMODE_FILE="$WOW_RT/wow-origmode"     # Modusname vor dem Leistungsmodus (die letzte Instanz stellt ihn zurück)
  WOW_LASTSTART_FILE="$WOW_RT/wow-start.last"  # Zeitstempel des letzten Starts (Entprellung gegen Doppelklick)
  WOW_INSTANCES_DIR="$WOW_RT/wow-instances"    # eine Datei je laufender Instanz (Name = PID von wow-start)
}
wow_rt_set "${XDG_RUNTIME_DIR:-/tmp}"
WOW_START_DEBOUNCE_S=5                # ein zweiter Klick innerhalb dieser Zeit gilt als Versehen
WOW_LOG=""                            # gesetzt von wow_log_open

# ---- --version: jedes Skript antwortet damit, der Mac vergleicht (wowmac.sh repair/doctor) ----
version_flag() { [ "${1:-}" = "--version" ] && { echo "$WOWMAC_GUEST_VERSION"; exit 0; }; return 0; }

# ---- Einstellungen: Systemweit (vom Installer), Nachträge (Reparieren), eigene Abweichungen des Spielers ----
wow_conf_load() {
  local f
  # shellcheck disable=SC1090,SC1091
  [ -r /etc/wow-mac.conf ] && . /etc/wow-mac.conf
  for f in /etc/wow-mac.conf.d/*.conf; do
    # shellcheck disable=SC1090
    [ -r "$f" ] && . "$f"
  done
  # shellcheck disable=SC1090
  # shellcheck disable=SC1090
  [ -n "${HOME:-}" ] && [ -r "$HOME/.config/wow-mac.conf" ] && . "$HOME/.config/wow-mac.conf"
  return 0
}

# ---- Protokoll mit Zeitstempeln nach ~/wow-logs ----
wow_log_open() {   # NAME [append] – legt ~/wow-logs/NAME.log an (leert sie, außer mit "append")
  mkdir -p "$WOW_LOGDIR" 2>/dev/null
  WOW_LOG="$WOW_LOGDIR/$1.log"
  [ "${2:-}" = append ] || : > "$WOW_LOG" 2>/dev/null
}
# Zeitstempel mit Millisekunden (GNU date in der VM). BSD date (macOS, nur in den Prüfungen) kennt die
# Breitenangabe %3N nicht und schreibt "3N" – dann ohne Millisekunden.
case "$(date '+%H:%M:%S.%3N' 2>/dev/null)" in *[!0-9:.]*|'') WOW_TS_FMT='+%H:%M:%S';; *) WOW_TS_FMT='+%H:%M:%S.%3N';; esac
wow_log() { [ -n "$WOW_LOG" ] && printf '%s %s\n' "$(date "$WOW_TS_FMT")" "$*" >> "$WOW_LOG" 2>/dev/null; return 0; }
wow_logs_prune() {   # PRÄFIX ANZAHL – nur die neuesten ANZAHL Protokolle PRÄFIX*.log behalten
  local f
  # shellcheck disable=SC2012   # eigene Dateinamen ohne Leerzeichen; ls -t ist auf GNU und BSD gleich
  ls -t "$WOW_LOGDIR/$1"*.log 2>/dev/null | tail -n +"$(( $2 + 1 ))" | while IFS= read -r f; do rm -f "$f"; done
  return 0
}

# ---- Läuft WoW? ----
wow_running() { pgrep -f "$WOW_PROC_PATTERN" >/dev/null 2>&1; }

# ---- Desktop-Symbole ----
# xfdesktop (ab Xfce 4.18) fragt bei jedem Klick „Nicht vertrauenswürdiger Anwendungsstarter“, solange eine
# .desktop-Datei nicht ausführbar ist oder ihre gemerkte Prüfsumme nicht zum Inhalt passt – also nach jedem
# „Reparieren“, das die Dateien neu schreibt. Gemerkt wird die SHA-256 des Inhalts als GIO-Metadatum
# metadata::xfce-exe-checksum (so setzt es libxfce4util xfce_g_file_set_trusted, der Knopf „Als sicher
# kennzeichnen“). gio braucht dafür den Sitzungsbus (gvfs), also den Spieler-Benutzer in seiner Sitzung.
# shellcheck disable=SC2034   # wow-provision und wow-desktop-trust lesen die Liste
WOW_DESKTOP_LAUNCHERS="WoW.desktop|WoW Leistung.desktop|WoW beenden und VM aus.desktop|Maus reparieren.desktop|VM herunterfahren.desktop"
file_sha256() { { sha256sum "$1" 2>/dev/null || shasum -a 256 "$1" 2>/dev/null; } | cut -c1-64; }   # GNU, sonst macOS (Prüfungen)
desktop_trust() {   # DATEI – ausführbar machen und die Prüfsumme als Vertrauensmerkmal eintragen
  local f=$1 sum
  [ -f "$f" ] || return 1
  chmod +x "$f" 2>/dev/null
  sum=$(file_sha256 "$f")
  [ ${#sum} -eq 64 ] || return 1
  gio set -t string "$f" metadata::xfce-exe-checksum "$sum"
}

# ---- Instanzen: jede wow-start-Instanz meldet sich an, damit die letzte den Bildschirm zurückstellt ----
instances_register()   { mkdir -p "$WOW_INSTANCES_DIR" && : > "$WOW_INSTANCES_DIR/$$"; }
instances_unregister() { rm -f "$WOW_INSTANCES_DIR/$$"; }
instances_count() {   # lebende Instanzen (verwaiste Einträge, deren Prozess fehlt, werden dabei entfernt)
  local f n=0
  for f in "$WOW_INSTANCES_DIR"/*; do
    [ -e "$f" ] || continue
    if kill -0 "$(basename "$f")" 2>/dev/null; then n=$((n + 1)); else rm -f "$f"; fi
  done
  echo "$n"
}
file_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }   # GNU, sonst BSD (Prüfungen auf macOS)
start_too_recent() {   # 0 = der letzte Start ist jünger als WOW_START_DEBOUNCE_S Sekunden
  [ -e "$WOW_LASTSTART_FILE" ] || return 1
  [ $(( $(date +%s) - $(file_mtime "$WOW_LASTSTART_FILE") )) -lt "$WOW_START_DEBOUNCE_S" ]
}
# Prüfen und Merken in einem Schritt, unter Sperre: Zwei Starts in derselben Millisekunde (Doppelklick, der
# als zwei Aufrufe ankommt) sahen sonst beide "noch kein Start" und liefen beide. 0 = dieser Start darf laufen.
start_claim() {
  local rc=0
  if command -v flock >/dev/null 2>&1 && exec 9>"$WOW_RT/wow-start.lock"; then
    flock -w 10 9
    if start_too_recent; then rc=1; else touch "$WOW_LASTSTART_FILE"; fi
    flock -u 9; exec 9>&-
    return $rc
  fi
  start_too_recent && return 1
  touch "$WOW_LASTSTART_FILE"
}

# ---- Bildschirm ----
display_output()    { xrandr 2>/dev/null | awk '/ connected/{print $1; exit}'; }
display_size()      { xrandr 2>/dev/null | grep -o 'current [0-9]* x [0-9]*' | awk '{print $2"x"$4}'; }
display_mode_name() { xrandr 2>/dev/null | awk '/\*/{print $1; exit}'; }
display_sysfs()     { # [AUSGANG] – sysfs-Ordner des Ausgangs (card*-Virtual-1)
  local o=${1:-$(display_output)} s
  [ -n "$o" ] || return 1
  for s in /sys/class/drm/card*-"$o"; do [ -r "$s/modes" ] && { echo "$s"; return 0; }; done
  return 1
}
display_reported()  { # [AUSGANG] – die von UTM gemeldete Fenstergröße = bevorzugter Modus (erste Zeile in sysfs)
  local s; s=$(display_sysfs "${1:-}") || return 1
  head -1 "$s/modes" 2>/dev/null
}

# scale_dims BREITE HÖHE FAKTOR MINDESTBREITE -> "BREITE HÖHE WIRKSAMER_FAKTOR"
# Leistungsmodus-Rechnung, an einer Stelle für wow-start und wow-resize: Breite auf ein Vielfaches
# von 8, Höhe auf ein Vielfaches von 2; unter die Mindestbreite wird nicht verkleinert (FAKTOR wird
# dann angehoben); ergibt das keinen Gewinn mehr (Faktor >= 1), kommt "1.00" und die Originalgröße.
# Der wirksame Faktor wird VOR der Rechnung auf zwei Stellen gerundet: wow-resize rechnet später mit
# genau diesem gerundeten Wert weiter, und beide müssen auf dieselbe Größe kommen (sonst schaltet die
# Selbstheilung endlos zwischen zwei Modi hin und her).
scale_dims() {
  awk -v w="$1" -v h="$2" -v s="$3" -v m="$4" 'BEGIN{
    e = s + 0
    if (w * e < m) { e = m / w }
    e = sprintf("%.2f", e) + 0
    if (e >= 1) { printf "%d %d 1.00\n", w, h; exit }
    nw = int(w * e / 8) * 8; nh = int(h * e / 2) * 2
    printf "%d %d %.2f\n", nw, nh, e
  }'
}
valid_scale() { printf '%s' "$1" | grep -Eq '^0\.[0-9]{1,2}$'; }   # nur 0.01 … 0.99 sind ein Leistungsmodus

# mode_apply AUSGANG BREITE HÖHE – eigenen Modus "wow_BxH" anlegen und einschalten, alte eigene Modi entfernen
mode_apply() {
  local o=$1 w=$2 h=$3 n="wow_${2}x${3}" ht vt clk old
  [ "$(display_size)" = "${w}x${h}" ] && return 0
  if ! xrandr | grep -q "^ *$n "; then
    ht=$((w + 160)); vt=$((h + 30)); clk=$(awk -v a="$ht" -v b="$vt" 'BEGIN{printf "%.2f", a*b*60/1000000}')
    xrandr --newmode "$n" "$clk" "$w" $((w + 48)) $((w + 80)) "$ht" "$h" $((h + 3)) $((h + 8)) "$vt" -hsync +vsync 2>/dev/null
    xrandr --addmode "$o" "$n" 2>/dev/null
  fi
  timeout 30 xrandr --output "$o" --mode "$n" || return 1
  for old in $(xrandr | awk '$1 ~ /^wow_[0-9]+x[0-9]+$/ {print $1}'); do
    [ "$old" = "$n" ] || { xrandr --delmode "$o" "$old" 2>/dev/null; xrandr --rmmode "$old" 2>/dev/null; }
  done
}

# Leistungsmodus merken/vergessen (für wow-resize, das die Größe mitzieht)
scale_remember() { printf '%s %s\n' "$1" "$2" > "$WOW_SCALE_FILE"; }   # FAKTOR BREITExHÖHE
scale_forget()   { rm -f "$WOW_SCALE_FILE"; }
scale_read()     { # -> "FAKTOR BREITExHÖHE" oder nichts
  [ -r "$WOW_SCALE_FILE" ] || return 1
  local sc base; read -r sc base < "$WOW_SCALE_FILE" || return 1
  valid_scale "$sc" || return 1
  printf '%s %s\n' "$sc" "$base"
}
# wanted_size BREITExHÖHE (von UTM gemeldet) -> die Größe, die der Bildschirm haben soll (mit Leistungsmodus gerechnet)
wanted_size() {
  local w=${1%x*} h=${1#*x} sc base r
  case "$w$h" in ''|*[!0-9]*) return 1;; esac
  if r=$(scale_read); then
    read -r sc base <<< "$r"
    if [ "$base" = "$1" ]; then
      read -r w h _ <<< "$(scale_dims "$w" "$h" "$sc" 1)"
    fi
  fi
  echo "${w}x${h}"
}
