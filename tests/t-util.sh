#!/bin/bash
# Prüft die reinen Helfer des Mac-Installers (installer/lib): laufen ohne macOS-Werkzeuge.
# shellcheck disable=SC2034   # T_NAME liest tests/lib.sh
T_NAME="util/state/logging"
t_tmp_home >/dev/null
HERE="$ROOT/installer"
# shellcheck source=../installer/lib/common.sh
. "$ROOT/installer/lib/common.sh"

# ---- Versionsvergleich ----
t_ok  "ver_ge 5.0.8 >= 5.0.0" ver_ge 5.0.8 5.0.0
t_ok  "ver_ge 5.0.0 >= 5.0.0" ver_ge 5.0.0 5.0.0
t_fails "ver_ge 4.9.9 < 5.0.0" ver_ge 4.9.9 5.0.0
t_ok  "ver_ge 5.1 >= 5.0.8 (fehlende Stelle = 0)" ver_ge 5.1 5.0.8
t_ok  "ver_ge 5.0.8-beta >= 5.0.8 (Anhang ignoriert)" ver_ge 5.0.8-beta 5.0.8

# ---- Namen und Ersetzungen ----
t_ok    "valid_name: WoW 3.3.5a" valid_name "WoW 3.3.5a"
t_fails "valid_name: Umlaut" valid_name "WoW Spaß"
t_fails "valid_name: führender Punkt" valid_name ".WoW"
t_fails "valid_name: zu lang" valid_name "0123456789012345678901234567890123456789012"
t_eq "file%20a%25b" "file$(urlpath ' a%b')" "urlpath kodiert Leerzeichen und Prozent"
t_eq 'a\&b\|c' "$(sed_esc 'a&b|c')" "sed_esc schützt & und |"

# ---- Zeitstempel (BSD- oder GNU-date, je nach System) ----
e=$(iso_to_epoch "2026-12-02T16:04:53+00:00")
t_match '^[0-9]{10}$' "$e" "iso_to_epoch liefert Sekunden"
t_eq "" "$(iso_to_epoch "kein-datum")" "iso_to_epoch: unlesbar -> leer"

# ---- Frische der Einrichtung ----
now=$(date +%s)
fresh="START|$(date -u +%Y-%m-%dT%H:%M:%S+00:00)|1.4.0
SCHRITT|1|6|x"
t_ok "provision_is_fresh: START von jetzt" provision_is_fresh "$fresh" "$now"
old="START|2026-01-01T00:00:00+00:00|1.3.0
FERTIG|2026-01-01T00:10:00+00:00"
t_fails "provision_is_fresh: START von vor Wochen" provision_is_fresh "$old" "$now"
t_ok "provision_is_fresh: ohne START-Zeile gilt frisch" provision_is_fresh "FERTIG|x" "$now"
t_ok "provision_is_fresh: unlesbarer Zeitstempel gilt frisch" provision_is_fresh "START|???|1" "$now"

# ---- Zustand ----
state_set VM_NAME "WoW-Linux"
state_set WOW_DIR "/Users/x/Apps/WoW mit Leerzeichen=und Gleich"
state_set VM_NAME "WoW-Linux-2"
t_eq "WoW-Linux-2" "$(state_get VM_NAME)" "state_set überschreibt"
t_eq "/Users/x/Apps/WoW mit Leerzeichen=und Gleich" "$(state_get WOW_DIR)" "state_get: Wert mit = und Leerzeichen"
t_eq "" "$(state_get GIBT_ES_NICHT)" "state_get: unbekannt -> leer"
t_eq 2 "$(wc -l < "$STATE" | tr -d ' ')" "state.env hat je Schlüssel eine Zeile"

# ---- Fortschrittsdatei ----
status RUN 42 "Text" "Detail"
t_eq "$(printf 'RUN\t42\tText\tDetail')" "$(cat "$STATUS")" "status schreibt PHASE TAB PROZENT TAB TEXT TAB DETAIL"
status DONE 100 "Fertig"
t_eq "$(printf 'DONE\t100\tFertig\t')" "$(cat "$STATUS")" "status ohne Detail"

# ---- Schrittgewichte steigen monoton ----
prev=-1; mono=1
for i in 1 2 3 4 5 6 7 8 9 10; do b=$(step_base $i); [ "$b" -gt "$prev" ] || mono=0; prev=$b; done
t_eq 1 "$mono" "step_base ist streng steigend"

# ---- VM-Ausstattung ----
t_eq 8192 "$(vm_ram_mb 32768)" "32 GB Mac -> 8 GB VM"
t_eq 8192 "$(vm_ram_mb 16384)" "16 GB Mac -> 8 GB VM"
t_eq 4096 "$(vm_ram_mb 8192)"  "8 GB Mac -> 4 GB VM (Untergrenze)"
t_eq 6 "$(vm_cpus 10)" "10 Kerne -> 6"
t_eq 2 "$(vm_cpus 4)"  "4 Kerne -> 2"
t_eq 2 "$(vm_cpus 2)"  "2 Kerne -> 2 (Untergrenze)"

# ---- Tastatur und Sprache ----
kbd_map "German"; t_eq "de mac 00000407" "$XKB_L $XKB_V $WINE_KBD" "kbd_map German"
kbd_map "Swiss German"; t_eq "ch de_mac 00000807" "$XKB_L $XKB_V $WINE_KBD" "kbd_map Swiss German (Leerzeichen egal)"
t_fails "kbd_map: unbekannt -> Annahme (Rückgabe 1)" kbd_map "Klingon"
kbd_map "Klingon"; t_eq "us" "$XKB_L" "kbd_map: unbekannt -> us"
locale_for_lang de; t_eq "de_DE.UTF-8|  - language-pack-de" "$LOCALE|$LANGPACK" "locale_for_lang de"
locale_for_lang en; t_eq "en_US.UTF-8|" "$LOCALE|$LANGPACK" "locale_for_lang en (kein Sprachpaket)"
locale_for_lang xx; t_eq "en_US.UTF-8" "$LOCALE" "locale_for_lang: unbekannt -> en_US"

# ---- Gast-Dateiliste ----
t_eq 9 "$(guest_files | wc -l | tr -d ' ')" "GUEST_FILES: neun Dateien"
missing=""
while IFS= read -r line; do [ -f "$ROOT/installer/guest/${line%%:*}" ] || missing="$missing ${line%%:*}"; done <<EOF
$(guest_files)
EOF
t_eq "" "$missing" "jede Datei aus GUEST_FILES liegt in installer/guest"
t_eq "/usr/local/lib/wow-mac/wow-common.sh" "$(guest_files | head -1 | cut -d: -f2)" "Bibliothek steht zuerst"

# ---- Spielordner aus der QEMU-Befehlszeile (Übernehmen einer vorhandenen VM) ----
q='/Applications/UTM.app/Contents/XPCServices/QEMUHelper.xpc/Contents/MacOS/QEMUHelper qemu-aarch64-softmmu -L /x -S -spice unix=on,gl=core -fsdev local,id=virtfs0,path=/Users/jemand/Spiele/WoW 3.3.5a,security_model=mapped-xattr -device virtio-9p-pci,fsdev=virtfs0,mount_tag=share -fsdev local,id=virtfs1,path=/tmp/anderer,security_model=none'
t_eq "/Users/jemand/Spiele/WoW 3.3.5a" "$(vm_shared_dir "$q")" "Freigabepfad mit Leerzeichen aus -fsdev gelesen (erste Freigabe)"
t_eq "" "$(vm_shared_dir "qemu-system-aarch64 -m 8192 -device virtio-gpu-gl-pci")" "ohne Freigabe: leer"
t_eq "" "$(vm_shared_dir " ")" "Leere Befehlszeile: leer"
t_eq 0 "$(grep -c 'rising' "$ROOT/installer/lib/cmd-repair.sh")" "kein geratener Spielordner mehr im Übernehmen-Pfad"
