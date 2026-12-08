#!/bin/bash
# ci-check.sh – die Prüfung des Repos (läuft auf GitHub in .github/workflows/check.yml und lokal):
#   1. Bash-Syntax aller Skripte (auf macOS mit /bin/bash 3.2)
#   2. ShellCheck, wenn vorhanden (auf GitHub installiert; lokal: brew/apt/pip install shellcheck)
#   3. Python-Syntax des Tastenwächters
#   4. die Prüfungen in tests/ (reines Bash)
#   5. AppleScript- und JavaScript-Übersetzung (nur macOS)
#   6. mit UTM: Bau der Start-App samt Symbol (wowmac.sh selftest, nur macOS)
# Aufruf: bash tools/ci-check.sh        Ausstieg 1 beim ersten Fehler
set -eu
cd "$(dirname "$0")/.."

SHELL_FILES="install.sh installer/wowmac.sh installer/lib/*.sh installer/build-installer-app.sh
installer/guest/wow-common.sh installer/guest/wow-start installer/guest/wow-launch installer/guest/wow-resize
installer/guest/wow-provision installer/guest/wow-maus-reparieren installer/guest/wow-doctor installer/guest/wow-desktop-trust
tools/ci-check.sh tools/tasten-fix.sh linux/install.sh linux/uninstall.sh tests/run.sh tests/lib.sh tests/t-*.sh"

echo "== 1. Bash-Syntax"
# shellcheck disable=SC2086   # die Liste soll in Dateinamen zerfallen
for f in $SHELL_FILES; do /bin/bash -n "$f" && echo "Syntax ok: $f"; done

echo '== 1b. bash-3.2-Falle: $name direkt vor einem Nicht-ASCII-Zeichen'
# macOS' bash 3.2 hält in UTF-8-Umgebungen Bytes ab 0x80 für Namenszeichen: steht ein typografisches
# Anführungszeichen direkt hinter dem Namen, gehört es für bash zum Namen -> "unbound variable" (so am
# 08.12.2026 in wowmac.sh doctor passiert). Deshalb an solchen Stellen immer die geschweifte Form.
# shellcheck disable=SC2086
if perl -ne 'print "$ARGV:$.: $_" if /\$[A-Za-z_][A-Za-z0-9_]*[^\x00-\x7F]/; close ARGV if eof' $SHELL_FILES | grep .; then
  echo 'Variable direkt vor einem Nicht-ASCII-Zeichen – bitte als ${name} schreiben.'; exit 1
fi
echo "keine"

echo "== 2. ShellCheck"
if command -v shellcheck >/dev/null; then
  # shellcheck disable=SC2086
  # -S warning: Warnungen und Fehler müssen weg; Hinweise (info/style) unterscheiden sich je ShellCheck-Version
  # (0.9 auf Ubuntu 24.04, 0.11 per brew) und würden den Lauf sonst mal hier, mal dort brechen.
  if ! shellcheck -x -S warning $SHELL_FILES; then echo "ShellCheck meldet Befunde – bitte beheben (oder begründet per Direktive ausnehmen)."; exit 1; fi
  echo "ShellCheck ok ($(shellcheck --version | sed -n 's/^version: //p'))"
else
  echo "shellcheck nicht installiert – übersprungen (lokal: brew install shellcheck / apt install shellcheck)"
fi

echo "== 3. Python"
python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' installer/guest/wow-tastenwaechter && echo "Syntax ok: installer/guest/wow-tastenwaechter"

echo "== 4. Prüfungen (tests/)"
/bin/bash tests/run.sh

[ "$(uname -s)" = Darwin ] || { echo "== 5./6. AppleScript und Start-App: nur auf macOS"; exit 0; }

echo "== 5. AppleScript und JavaScript"
T=$(mktemp -d)
cat installer/apps/installer.applescript installer/apps/progress.applescript.inc > "$T/i.applescript"
cat installer/apps/uninstaller.applescript installer/apps/progress.applescript.inc > "$T/u.applescript"
sed -e 's/__VMNAME__/WoW-Linux/g' -e 's/__APPNAME__/WoW Test/g' -e 's/__SCALE__/1/g' installer/apps/starter.applescript > "$T/s.applescript"
# UTM finden; frisch per brew installiert ist es dem System (LaunchServices) noch nicht bekannt -> anmelden
HAVE_UTM=0
for U in /Applications/UTM.app "$HOME/Applications/UTM.app"; do
  if [ -d "$U" ]; then
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$U" 2>/dev/null || true
    HAVE_UTM=1; echo "UTM gefunden: $U"; break
  fi
done
for f in "$T"/*.applescript; do
  xattr -w com.apple.TextEncoding "utf-8;134217984" "$f" 2>/dev/null || true
  if [ "$(basename "$f")" = s.applescript ] && [ "$HAVE_UTM" = 0 ]; then echo "UTM fehlt – Starter wird nicht übersetzt"; continue; fi
  osacompile -o "$T/$(basename "$f" .applescript).scpt" "$f" && echo "AppleScript ok: $(basename "$f")"
done
osadecompile "$T/i.scpt" | grep -q "Wähle deinen WoW" && echo "Umlaute ok"
osacompile -l JavaScript -o "$T/icon.scpt" installer/lib/make-icon.js && echo "JavaScript ok: make-icon.js"

echo "== 6. Start-App bauen (Selbsttest)"
if [ "$HAVE_UTM" = 1 ]; then
  mkdir -p "$T/home"
  HOME="$T/home" bash installer/wowmac.sh selftest "$T/selftest"
  ls -la "$T/selftest"
  if [ -n "${CI_ARTIFACTS:-}" ]; then mkdir -p "$CI_ARTIFACTS" && cp "$T/selftest/leistung.png" "$CI_ARTIFACTS/"; fi
else
  echo "UTM fehlt – Selbsttest übersprungen"
fi
rm -rf "$T"
echo "== alles ok"
