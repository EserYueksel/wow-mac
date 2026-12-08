#!/bin/bash
# Prüft die Startdaten der VM: Vorlage guest/user-data.tpl wird vollständig ausgefüllt, alle Gast-Dateien
# landen als Base64 darin und kommen byte-gleich wieder heraus.
# shellcheck disable=SC2034   # T_NAME liest tests/lib.sh
T_NAME="seed (user-data)"
d=$(t_tmp_home)
HERE="$ROOT/installer"
# shellcheck source=../installer/lib/common.sh
. "$ROOT/installer/lib/common.sh"

LOCALE=de_DE.UTF-8; TZ_NAME=Europe/Berlin; XKB_L=de; XKB_V=mac; LANGPACK="  - language-pack-de"; WINE_KBD=00000407; GUEST_UID=501
t_ok "render_user_data läuft durch" render_user_data "$HERE/guest/user-data.tpl" "$d/user-data" "$HERE/guest"
t_eq "" "$(grep -o '__[A-Z_]*__' "$d/user-data" | head -1)" "kein Platzhalter bleibt übrig"
t_match '^#cloud-config$' "$(head -1 "$d/user-data")" "beginnt mit #cloud-config"
t_match '^locale: de_DE.UTF-8$' "$(cat "$d/user-data")" "Sprache eingesetzt"
t_match '^  - language-pack-de$' "$(cat "$d/user-data")" "Sprachpaket eingesetzt"
t_match '^    uid: 501$' "$(cat "$d/user-data")" "UID eingesetzt"
t_match 'variant: "mac"' "$(cat "$d/user-data")" "Tastaturvariante in Anführungszeichen"
t_match "WOWMAC_VERSION=$WOWMAC_VERSION" "$(cat "$d/user-data")" "Installer-Version in /etc/wow-mac.conf"
t_match "HANGOVER_SHA256=$HANGOVER_SHA256" "$(cat "$d/user-data")" "Hangover-Prüfsumme in /etc/wow-mac.conf"
t_eq "$(guest_files | wc -l | tr -d ' ')" "$(grep -c '^  - path: /usr/local/' "$d/user-data")" "ein write_files-Eintrag je Gast-Datei"
t_match '^  - \[/usr/local/sbin/wow-provision\]$' "$(cat "$d/user-data")" "runcmd startet wow-provision"
t_match '^  - xinput$' "$(cat "$d/user-data")" "Paket xinput (Maus-Diagnose) wird installiert"

# Rundreise: Base64 von wow-start aus der user-data entspricht der Datei im Repo
b=$(awk '/^  - path: \/usr\/local\/bin\/wow-start$/{f=1} f && /^    content: /{print $2; exit}' "$d/user-data")
printf '%s' "$b" | base64 --decode > "$d/wow-start.zurueck" 2>/dev/null
t_ok "wow-start kommt byte-gleich aus der user-data zurück" cmp -s "$d/wow-start.zurueck" "$HERE/guest/wow-start"

# Ohne Sprachpaket (Englisch) fehlt die Zeile – und sonst nichts
LANGPACK="" render_user_data "$HERE/guest/user-data.tpl" "$d/user-data-en" "$HERE/guest"
t_fails "englisch: keine language-pack-Zeile" grep -q 'language-pack' "$d/user-data-en"
t_eq "$(grep -c . "$d/user-data")" "$(( $(grep -c . "$d/user-data-en") + 1 ))" "englisch: genau eine Zeile weniger"

# Fehlende Gast-Datei -> Fehler statt halber Startdaten
mkdir -p "$d/halb"; cp "$HERE/guest/user-data.tpl" "$d/halb/"
t_fails "fehlende Gast-Datei lässt render_user_data scheitern" render_user_data "$d/halb/user-data.tpl" "$d/kaputt" "$d/halb"
