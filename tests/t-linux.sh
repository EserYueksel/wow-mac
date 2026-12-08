#!/bin/bash
# Prüft die Helfer des Linux-Installers (linux/install.sh wird nur bis zu den Funktionen geladen).
# shellcheck disable=SC2034   # T_NAME liest tests/lib.sh
T_NAME="linux/install.sh"
d=$(t_tmp_home)
WOWLINUX_FUNCTIONS_ONLY=1
# shellcheck source=../linux/install.sh
. "$ROOT/linux/install.sh"

t_eq 00000407 "$(kbd_code de)" "kbd_code de"
t_eq 00000409 "$(kbd_code us)" "kbd_code us"
t_eq 00000407 "$(kbd_code xy)" "kbd_code: unbekannt -> deutsch"

cfg="$d/Config.wtf"; printf 'SET gxApi "opengl"\nSET maxFPS "60"\n' > "$cfg"
set_cfg "$cfg" gxApi d3d9
set_cfg "$cfg" gxVSync 0
t_eq 'SET gxApi "d3d9"' "$(grep '^SET gxApi' "$cfg")" "set_cfg ersetzt eine Zeile"
t_eq 'SET gxVSync "0"' "$(tail -1 "$cfg")" "set_cfg hängt neue Schlüssel an"
t_eq 3 "$(wc -l < "$cfg" | tr -d ' ')" "set_cfg: keine doppelten Zeilen"

# Starter: Mehrfachstart erlaubt, Entprellung, Version, Optimus-Zeilen nur bei Optimus
write_starter "$d/bin/wow-starten.sh" "/home/x/WoW 3.3.5a" "/home/x/.wine-wow" 1
t_ok "Starter ist ausführbar" test -x "$d/bin/wow-starten.sh"
t_ok "Starter: Bash-Syntax" bash -n "$d/bin/wow-starten.sh"
t_eq "$WOWLINUX_VERSION" "$(bash "$d/bin/wow-starten.sh" --version)" "Starter --version"
t_fails "Starter sperrt keine zweite Instanz mehr" grep -q 'WoW läuft bereits' "$d/bin/wow-starten.sh"
t_match 'wow-start.last' "$(cat "$d/bin/wow-starten.sh")" "Starter entprellt Doppelklicks"
# Sechs Starts im selben Moment (Doppelklick als mehrere Aufrufe): genau ein WoW (wine-Attrappe zählt)
if command -v flock >/dev/null 2>&1; then
  mkdir -p "$d/fake" "$d/gd" "$d/rt"; printf '#!/bin/sh\necho x >> "%s/wine-aufrufe"\n' "$d" > "$d/fake/wine"; chmod +x "$d/fake/wine"
  write_starter "$d/bin/wow-gleichzeitig.sh" "$d/gd" "$d/pfx" 0
  for k in 1 2 3 4 5 6; do HOME="$d" XDG_RUNTIME_DIR="$d/rt" PATH="$d/fake:$PATH" bash "$d/bin/wow-gleichzeitig.sh" >/dev/null 2>&1 & done; wait
  t_eq 1 "$(wc -l < "$d/wine-aufrufe" | tr -d ' ')" "Starter: sechs gleichzeitige Starts -> genau ein WoW"
else
  t_skip "Starter gleichzeitig (flock fehlt, z. B. macOS)"
fi
t_match 'GAME_DIR=/home/x/WoW\\ 3.3.5a' "$(cat "$d/bin/wow-starten.sh")" "Spielordner mit Leerzeichen korrekt zitiert"
t_match '__NV_PRIME_RENDER_OFFLOAD=1' "$(cat "$d/bin/wow-starten.sh")" "Optimus-Zeilen bei Optimus"
write_starter "$d/bin/wow-starten-amd.sh" "/home/x/WoW" "/home/x/.wine-wow" 0
t_fails "keine Optimus-Zeilen ohne Optimus" grep -q '__NV_PRIME' "$d/bin/wow-starten-amd.sh"

# mpq_check: vollständig / zu klein / Duplikat
g="$d/game"; mkdir -p "$g/Data"
for m in $MPQ_SIZES; do truncate -s "${m##*:}" "$g/Data/${m%%:*}"; done
t_ok "mpq_check: vollständige Archive" mpq_check "$g"
truncate -s 1000 "$g/Data/common.MPQ"
t_fails "mpq_check: common.MPQ zu klein" mpq_check "$g"
truncate -s 2884765590 "$g/Data/common.MPQ"; : > "$g/Data/common (2).mpq"
t_fails "mpq_check: Duplikat „(2)“ erkannt" mpq_check "$g"

# packages_missing: nie installierte Pakete fehlen
t_match 'gibt-es-nicht-xyz' "$(PACKAGES='gibt-es-nicht-xyz' packages_missing)" "packages_missing nennt fehlende Pakete"
