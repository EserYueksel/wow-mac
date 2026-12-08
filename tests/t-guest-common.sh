#!/bin/bash
# Prüft die gemeinsame Bibliothek der Gast-Skripte (installer/guest/wow-common.sh) mit nachgebautem xrandr.
# shellcheck disable=SC2034   # T_NAME liest tests/lib.sh
T_NAME="guest/wow-common"
d=$(t_tmp_home)
export XDG_RUNTIME_DIR="$d/rt"; mkdir -p "$XDG_RUNTIME_DIR"
# shellcheck source=../installer/guest/wow-common.sh
. "$ROOT/installer/guest/wow-common.sh"
# shellcheck source=../installer/lib/constants.sh
. "$ROOT/installer/lib/constants.sh"

t_eq "$WOWMAC_VERSION" "$WOWMAC_GUEST_VERSION" "Gast-Bibliothek und Installer haben dieselbe Version"

# ---- Leistungsmodus-Rechnung ----
t_eq "2560 720 0.50" "$(scale_dims 5120 1440 0.5 1024)" "5120x1440 halbiert"
t_eq "1920 1080 1.00" "$(scale_dims 1920 1080 1 1024)" "Faktor 1: unverändert"
t_eq "1416 883 1.00" "$(scale_dims 1416 883 0.5 1416)" "Fenster so breit wie die Untergrenze: kein Leistungsmodus"
r=$(scale_dims 1416 883 0.5 1024); read -r w h e <<< "$r"
t_eq "0.72" "$e" "Untergrenze hebt den Faktor an (1024/1416 -> 0.72)"
t_eq 0 "$(( w % 8 ))" "Breite ist ein Vielfaches von 8"
t_eq 0 "$(( h % 2 ))" "Höhe ist ein Vielfaches von 2"
t_ok "Breite nicht unter der Untergrenze" [ "$w" -ge 1016 ]
# Derselbe Faktor ergibt dieselbe Größe – so rechnet wow-resize später nach
r2=$(scale_dims 1416 883 "$e" 1); t_eq "$r" "$r2" "wow-resize kommt mit dem gerundeten Faktor auf dieselbe Größe"
t_eq "1280 800 0.50" "$(scale_dims 2560 1600 0.5 1024)" "2560x1600 halbiert"
t_ok "valid_scale 0.5" valid_scale 0.5
t_ok "valid_scale 0.75" valid_scale 0.75
t_fails "valid_scale 1" valid_scale 1
t_fails "valid_scale 0.5x" valid_scale 0.5x

# ---- Leistungsmodus merken und gewünschte Größe ----
t_eq "5120x1440" "$(wanted_size 5120x1440)" "ohne Leistungsmodus: gemeldete Größe"
scale_remember 0.50 5120x1440
t_eq "0.50 5120x1440" "$(scale_read)" "scale_read liefert Faktor und Basis"
t_eq "2560x720" "$(wanted_size 5120x1440)" "Leistungsmodus: Vollbildgröße wird verkleinert"
t_eq "1416x883" "$(wanted_size 1416x883)" "Leistungsmodus: andere Größe (Fenster) bleibt"
scale_forget
t_fails "scale_forget entfernt die Datei" scale_read
printf 'kaputt\n' > "$WOW_SCALE_FILE"
t_fails "scale_read: unbrauchbarer Inhalt -> Fehler" scale_read
t_eq "5120x1440" "$(wanted_size 5120x1440)" "unbrauchbare Datei wird ignoriert"
scale_forget
t_fails "wanted_size: Unsinn -> Fehler" wanted_size "abc"

# ---- Instanzen ----
t_eq 0 "$(instances_count)" "keine Instanz"
instances_register
t_eq 1 "$(instances_count)" "eine Instanz (diese Shell)"
: > "$WOW_INSTANCES_DIR/999999"
t_eq 1 "$(instances_count)" "verwaister Eintrag wird nicht gezählt"
t_fails "verwaister Eintrag wird entfernt" test -e "$WOW_INSTANCES_DIR/999999"
instances_unregister
t_eq 0 "$(instances_count)" "nach dem Abmelden: keine"

# ---- Entprellung ----
t_fails "start_too_recent: noch kein Start" start_too_recent
touch "$WOW_LASTSTART_FILE"
t_ok "start_too_recent: gerade gestartet" start_too_recent
WOW_START_DEBOUNCE_S=0
t_fails "start_too_recent: Entprellzeit 0" start_too_recent

# ---- wow_rt_set leitet alle Dateinamen ab ----
wow_rt_set /run/user/1000
t_eq "/run/user/1000/wow-scale /run/user/1000/wow-instances" "$WOW_SCALE_FILE $WOW_INSTANCES_DIR" "wow_rt_set"

# ---- Bildschirm mit nachgebautem xrandr ----
xrandr() { cat <<'X'
Screen 0: minimum 16 x 16, current 2560 x 720, maximum 32767 x 32767
Virtual-1 connected primary 2560x720+0+0 0mm x 0mm
   wow_2560x720  60.00*+
   5120x1440     60.00 +
   1280x800      60.00
X
}
t_eq "Virtual-1" "$(display_output)" "display_output"
t_eq "2560x720" "$(display_size)" "display_size"
t_eq "wow_2560x720" "$(display_mode_name)" "display_mode_name (Zeile mit *)"

# ---- Protokoll ----
wow_log_open test
wow_log "hallo"
t_match '^[0-9:.]+ hallo$' "$(cat "$WOW_LOG")" "wow_log mit Zeitstempel"
for i in 1 2 3 4 5; do : > "$WOW_LOGDIR/wow-2026-0$i.log"; done
wow_logs_prune wow- 3
t_eq 3 "$(find "$WOW_LOGDIR" -name 'wow-*.log' | wc -l | tr -d ' ')" "wow_logs_prune behält nur drei"

# ---- Laden ohne HOME und mit set -u (so startet der Gastagent wow-provision) ----
t_ok "Bibliothek lädt ohne HOME unter set -u" env -u HOME bash -uc ". '$ROOT/installer/guest/wow-common.sh' && wow_conf_load && version_flag && [ -n \"\$WOW_LOGDIR\" ]"
t_ok "Bibliothek lädt mit leerem XDG_RUNTIME_DIR unter set -u" env -u XDG_RUNTIME_DIR bash -uc ". '$ROOT/installer/guest/wow-common.sh' && [ \"\$WOW_RT\" = /tmp ]"
t_ok "wow-provision: Kopf läuft ohne HOME unter set -u bis zur Konfiguration" env -u HOME bash -uc "cd '$ROOT/installer/guest' && . ./wow-common.sh && wow_conf_load && U=\"\${WOW_USER:-}\" && H=\"/home/\$U\" && [ -n \"\$H\" ]"

# ---- Gleichzeitige Starts: nur einer darf durch (braucht flock wie in der VM; macOS hat keins) ----
if command -v flock >/dev/null 2>&1; then
  wow_rt_set "$XDG_RUNTIME_DIR"; rm -f "$WOW_LASTSTART_FILE"; WOW_START_DEBOUNCE_S=5
  for k in 1 2 3 4 5 6; do ( start_claim && echo ja ) & done > "$d/claims"; wait
  t_eq 1 "$(grep -c ja "$d/claims")" "sechs gleichzeitige Starts: genau einer läuft"
  t_fails "direkt danach: abgewiesen" start_claim
else
  t_skip "gleichzeitige Starts (flock fehlt, z. B. macOS – die VM hat es)"
fi
