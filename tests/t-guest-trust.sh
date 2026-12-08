#!/bin/bash
# Prüft wow-desktop-trust (Desktop-Symbole als vertrauenswürdig kennzeichnen) mit einem nachgebauten gio.
# shellcheck disable=SC2034   # T_NAME liest tests/lib.sh
T_NAME="guest/wow-desktop-trust"
d=$(t_tmp_home); export HOME="$d"   # (t_tmp_home läuft in einer Unterschale: HOME hier selbst setzen)
mkdir -p "$d/Desktop" "$d/bin"
# shellcheck source=../installer/guest/wow-common.sh
. "$ROOT/installer/guest/wow-common.sh"

# Nachgebautes gio: merkt sich jeden Aufruf; "set" legt den Wert in einer Datei je Pfad ab, "info" gibt ihn aus.
cat > "$d/bin/gio" <<'E'
#!/bin/bash
echo "$*" >> "$GIO_CALLS"
[ "${GIO_FAIL:-0}" = 1 ] && exit 1
case "$1" in
  set)  [ "$2" = -t ] && [ "$3" = string ] || exit 2; printf '%s' "$6" > "$GIO_STORE/$(basename "$4")"; exit 0;;
  info) f="$GIO_STORE/$(basename "$4")"; [ -f "$f" ] && echo "  metadata::xfce-exe-checksum: $(cat "$f")"; exit 0;;
esac
exit 2
E
chmod +x "$d/bin/gio"
export GIO_CALLS="$d/gio-calls" GIO_STORE="$d/gio-store"; mkdir -p "$GIO_STORE"
export WOW_MAC_LIB="$ROOT/installer/guest/wow-common.sh"
trust() { PATH="$d/bin:$PATH" bash "$ROOT/installer/guest/wow-desktop-trust" "$@"; }

t_eq "$WOWMAC_GUEST_VERSION" "$(trust --version)" "--version antwortet"
t_match "WoW.desktop" "$WOW_DESKTOP_LAUNCHERS" "Liste nennt WoW.desktop"
t_eq 5 "$(printf '%s\n' "$WOW_DESKTOP_LAUNCHERS" | tr '|' '\n' | wc -l | tr -d ' ')" "fünf Desktop-Symbole in der Liste"
# Die Liste muss zu den Dateien passen, die wow-provision schreibt
_ifs=$IFS; IFS='|'
# shellcheck disable=SC2086
for n in $WOW_DESKTOP_LAUNCHERS; do IFS=$_ifs; t_ok "wow-provision schreibt $n" grep -F "Desktop/$n" "$ROOT/installer/guest/wow-provision"; done
IFS=$_ifs

# ---- Kennzeichnen ----
printf '[Desktop Entry]\nType=Application\nName=World of Warcraft\nExec=/usr/local/bin/wow-start\n' > "$d/Desktop/WoW.desktop"
printf '[Desktop Entry]\nType=Application\nName=Maus reparieren\nExec=/usr/local/bin/wow-maus-reparieren\n' > "$d/Desktop/Maus reparieren.desktop"
chmod -x "$d/Desktop/WoW.desktop"
out=$(trust); rc=$?
t_eq 0 "$rc" "Lauf gelingt"
t_match "vertrauenswürdig: WoW.desktop" "$out" "WoW.desktop gekennzeichnet"
t_match "vertrauenswürdig: Maus reparieren.desktop" "$out" "Datei mit Leerzeichen im Namen gekennzeichnet"
t_eq 2 "$(grep -c '^vertrauenswürdig' <<< "$out")" "nur vorhandene Dateien (fehlende werden übersprungen)"
t_ok "Datei ist jetzt ausführbar" test -x "$d/Desktop/WoW.desktop"
sum=$(file_sha256 "$d/Desktop/WoW.desktop")
t_eq 64 "${#sum}" "SHA-256 hat 64 Zeichen"
t_eq "$sum" "$(cat "$GIO_STORE/WoW.desktop")" "gio set erhält die SHA-256 des Inhalts als metadata::xfce-exe-checksum"
t_match "^set -t string $d/Desktop/WoW.desktop metadata::xfce-exe-checksum $sum\$" "$(cat "$GIO_CALLS")" "gio-Aufruf wie xfce_g_file_set_trusted"
t_ok "Protokoll geschrieben" grep -F "vertrauenswürdig: WoW.desktop" "$d/wow-logs/desktop-trust.log"
# Inhalt ändert sich (Reparieren): neuer Lauf, neue Prüfsumme
printf '# neu\n' >> "$d/Desktop/WoW.desktop"
trust >/dev/null
t_eq "$(file_sha256 "$d/Desktop/WoW.desktop")" "$(cat "$GIO_STORE/WoW.desktop")" "nach Änderung des Inhalts neue Prüfsumme"
t_ne "$sum" "$(cat "$GIO_STORE/WoW.desktop")" "… die sich von der alten unterscheidet"

# ---- Fehlerfälle ----
t_fails "desktop_trust: fehlende Datei -> Fehler" desktop_trust "$d/Desktop/gibt-es-nicht.desktop"
out=$(GIO_FAIL=1 trust); rc=$?
t_eq 1 "$rc" "gio scheitert -> Rückgabe 1"
t_match "FEHLER: WoW.desktop" "$out" "… und die Datei wird genannt"
# PATH ohne gio (aber mit dem, was das Skript sonst braucht)
mkdir -p "$d/nogio"
for t in mkdir date cut chmod sha256sum shasum tr basename; do p=$(command -v "$t" 2>/dev/null) && ln -s "$p" "$d/nogio/$t"; done
out=$(PATH="$d/nogio" HOME="$d" "$BASH" "$ROOT/installer/guest/wow-desktop-trust" 2>&1); rc=$?
t_eq 1 "$rc" "ohne gio -> Rückgabe 1"
t_match "gio fehlt" "$out" "… mit Hinweis"
