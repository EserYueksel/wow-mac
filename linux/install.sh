#!/usr/bin/env bash
# install.sh – World of Warcraft 3.3.5a auf Linux Mint / Ubuntu (x86-64): Wine (32-Bit-Prefix) + DXVK 2.7.1
# Teil von github.com/EserYueksel/wow-mac (Ordner linux/). Anleitung: linux/README.md
#
# Aufruf:  bash install.sh [/pfad/zum/WoW-Ordner]          einrichten ODER reparieren (dasselbe; wiederholbar)
#          bash install.sh --pruefen [/pfad/zum/WoW-Ordner] nur prüfen, nichts ändern, kein sudo
#          bash install.sh --doctor                         Diagnose nach ~/wow-logs/doctor-<Datum>.txt
#          bash install.sh --version
#          ohne Pfad wird der Ordner mit Wow.exe im Persönlichen Ordner gesucht.
#
# Was es tut:
#  - installiert Wine, winetricks, Vulkan-Bibliotheken und icoutils aus den Paketquellen (sudo nur, wenn etwas fehlt)
#  - legt ~/.wine-wow an (32 Bit, Windows 7, Tastatur wie im System)
#  - setzt DXVK 2.7.1 ein (offizielles Release github.com/doitsujin/dxvk, Prüfsumme fest)
#  - stellt in WTF/Config.wtf nur Grafik-Schlüssel ein (vorher Sicherung des WTF-Ordners)
#  - legt Starter (~/bin/wow-starten.sh), Menüeintrag und Desktop-Verknüpfung mit WoW-Symbol an
#    (der Starter startet bei jedem Aufruf eine weitere Instanz – wie unter Windows)
# Was es NICHT tut: nichts an Wow.exe, Data/, Interface/ oder WTF/Account ändern; nichts löschen.
set -u

WOWLINUX_VERSION="1.1.0"
PREFIX="$HOME/.wine-wow"
LOG="$HOME/wow-setup.log"
LOGDIR="$HOME/wow-logs"
STARTER="$HOME/bin/wow-starten.sh"
DXVK_V="2.7.1"
DXVK_SHA256="d85ce7c79f57ecd765aaa1b9e7007cb875e6fde9f6d331df799bce73d513ce87"
DXVK_URL="https://github.com/doitsujin/dxvk/releases/download/v${DXVK_V}/dxvk-${DXVK_V}.tar.gz"
PACKAGES="wine wine32 wine64 libwine libwine:i386 winetricks cabextract libvulkan1 libvulkan1:i386 mesa-vulkan-drivers mesa-vulkan-drivers:i386 vulkan-tools icoutils pciutils x11-xserver-utils x11-xkb-utils curl"
# Größen der vier großen Archive von 3.3.5a (Bytes) – kleiner heißt: unvollständig kopiert
MPQ_SIZES="common.MPQ:2884765590 common-2.MPQ:1814307386 expansion.MPQ:1923425368 lichking.MPQ:2581185567"
WARN=0

say()  { printf '\n== %s ==\n' "$*"; }
warn() { printf 'HINWEIS: %s\n' "$*"; WARN=1; }
die()  { printf '\nFEHLER: %s\n(Protokoll: %s)\n' "$*" "$LOG"; exit 1; }

# ---------------------------------------------------------------- Helfer (prüfbar, siehe tests/t-linux.sh)
# Windows-Tastaturkennung zum XKB-Layout (sonst kommen ä ö ü im WoW-Chat nicht an)
kbd_code() {
  case "$1" in
    de) echo 00000407;; us) echo 00000409;; gb) echo 00000809;; tr) echo 0000041f;;
    fr) echo 0000040c;; gr) echo 00000408;; ch) echo 00000807;; at) echo 00000c07;;
    *)  echo 00000407;;
  esac
}
# set_cfg DATEI SCHLÜSSEL WERT – eine SET-Zeile in Config.wtf setzen oder anhängen (ohne sed -i: GNU und BSD gleich)
set_cfg() {
  local f=$1 k=$2 v=$3
  if grep -q "^SET $k " "$f"; then
    awk -v k="$k" -v v="$v" '$1 == "SET" && $2 == k { print "SET " k " \"" v "\""; next } { print }' "$f" > "$f.neu" && mv -f "$f.neu" "$f"
  else
    printf 'SET %s "%s"\n' "$k" "$v" >> "$f"
  fi
}
file_size() { stat -c%s "$1" 2>/dev/null || stat -f%z "$1" 2>/dev/null || echo 0; }   # GNU, sonst BSD (Prüfungen auf macOS)
# find_game_dir – Ordner mit Wow.exe im Persönlichen Ordner (leer, wenn keiner)
find_game_dir() {
  local f
  f="$(find "$HOME" -maxdepth 5 -type f -iname 'Wow.exe' -not -path '*/.wine*' -not -path '*/.local/share/Trash/*' 2>/dev/null | head -1)"
  [ -n "$f" ] && printf '%s' "${f%/*}"
}
# mpq_check ORDNER – meldet unvollständige oder fehlende große Archive (als HINWEIS), liefert 1 bei Befund
mpq_check() {
  local d=$1 m f want p have rc=0 dup
  dup=$(find "$d/Data" -maxdepth 1 -iname '* ([0-9]*).mpq' 2>/dev/null | sed 's|.*/||')
  if [ -n "$dup" ]; then
    warn "Im Ordner Data liegen doppelte Dateien mit „(2)“ im Namen – das deutet auf einen abgebrochenen Kopiervorgang hin. Siehe README, Abschnitt „Failed to open archive common.MPQ“:
$dup"; rc=1
  fi
  for m in $MPQ_SIZES; do
    f="${m%%:*}"; want="${m##*:}"
    p="$(find "$d/Data" -maxdepth 1 -iname "$f" 2>/dev/null | head -1)"
    if [ -z "$p" ]; then warn "Data/$f fehlt."; rc=1
    else have="$(file_size "$p")"; [ "$have" -ge "$want" ] || { warn "Data/$f ist mit $have Bytes kleiner als üblich ($want) – vermutlich unvollständig kopiert."; rc=1; }; fi
  done
  return $rc
}
# screen_mode – "BREITExHÖHE HERTZ" des aktuellen Bildschirms (per xrandr), leer ohne X
screen_mode() {
  local line res ref
  line="$(xrandr --current 2>/dev/null | awk '/ connected/ {c=$1} /^ +[0-9]+x[0-9]+/ && c { for(i=2;i<=NF;i++) if ($i ~ /\*/) {print $1, $i; exit} }')"
  res="$(echo "$line" | awk '{print $1}')"
  ref="$(echo "$line" | awk '{print $2}' | sed 's/[^0-9.].*//' | cut -d. -f1)"
  [ -n "$res" ] && printf '%s %s' "$res" "${ref:-0}"
}
# packages_missing – Pakete aus PACKAGES (und bei NVIDIA der 32-Bit-Teil), die noch fehlen
packages_missing() {
  local p miss=""
  for p in $PACKAGES ${1:-}; do dpkg -s "$p" >/dev/null 2>&1 || miss="$miss $p"; done
  printf '%s' "${miss# }"
}
# write_starter ZIEL SPIELORDNER PREFIX OPTIMUS(0/1) – den Starter schreiben (Inhalt siehe unten)
# shellcheck disable=SC2016   # die einfach zitierten Zeilen gehören in den Starter, nicht hierher
write_starter() {
  local out=$1 game=$2 prefix=$3 optimus=$4
  mkdir -p "$(dirname "$out")"
  {
    echo '#!/usr/bin/env bash'
    echo "# Startet WoW 3.3.5a über Wine + DXVK (erzeugt von WoW-Linux $WOWLINUX_VERSION, github.com/EserYueksel/wow-mac)"
    echo '# Jeder Aufruf startet eine weitere Instanz (wie unter Windows); ein zweiter Klick innerhalb von'
    echo '# 5 Sekunden gilt als Versehen. Protokolle: ~/wow-logs/wow-<Datum>.log (die letzten 10 bleiben).'
    echo "WOWLINUX_VERSION=$WOWLINUX_VERSION"
    echo '[ "${1:-}" = "--version" ] && { echo "$WOWLINUX_VERSION"; exit 0; }'
    printf 'GAME_DIR=%q\n' "$game"
    printf 'PREFIX=%q\n' "$prefix"
    echo 'LOGDIR="$HOME/wow-logs"; LAST="${XDG_RUNTIME_DIR:-/tmp}/wow-start.last"'
    echo 'export WINEPREFIX="$PREFIX" WINEARCH=win32 WINEDEBUG=-all DXVK_LOG_LEVEL=none'
    if [ "$optimus" = 1 ]; then
      echo '# Optimus: WoW auf der NVIDIA-Karte rechnen lassen (Desktop bleibt auf der Intel-Grafik)'
      echo 'export __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia __VK_LAYER_NV_optimus=NVIDIA_only DXVK_FILTER_DEVICE_NAME=NVIDIA'
      echo 'export __GL_SHADER_DISK_CACHE=1 __GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1'
    fi
    echo '# Prüfen und Merken unter Sperre in einem Schritt: zwei Starts im selben Moment (Doppelklick) liefen sonst beide'
    echo 'exec 9>"$LAST.lock"; flock -w 10 9 2>/dev/null'
    echo 'if [ -e "$LAST" ] && [ $(( $(date +%s) - $(stat -c %Y "$LAST" 2>/dev/null || echo 0) )) -lt 5 ]; then'
    echo '  echo "WoW wurde gerade erst gestartet – bitte einen Moment warten (weitere Instanz: noch einmal klicken)."; exit 0'
    echo 'fi'
    echo 'touch "$LAST"; flock -u 9 2>/dev/null; exec 9>&-'
    echo 'mkdir -p "$LOGDIR"'
    echo 'ls -t "$LOGDIR"/wow-*.log 2>/dev/null | tail -n +11 | while IFS= read -r f; do rm -f "$f"; done'
    echo 'LOG="$LOGDIR/wow-$(date +%Y%m%d-%H%M%S)-$$.log"'
    echo 'cd "$GAME_DIR" || exit 1'
    echo 'echo "=== Start $(date -Is) (Starter $WOWLINUX_VERSION) ===" > "$LOG"'
    echo 'exec wine Wow.exe "$@" >> "$LOG" 2>&1'
  } > "$out"
  chmod +x "$out"
}

# Prüfungen laden die Datei nur bis hierher (tests/t-linux.sh)
[ "${WOWLINUX_FUNCTIONS_ONLY:-0}" = 1 ] && return 0 2>/dev/null

MODE=install
case "${1:-}" in
  --version) echo "$WOWLINUX_VERSION"; exit 0;;
  --pruefen|--check) MODE=check; shift;;
  --doctor) MODE=doctor; shift;;
  --reparieren|--repair) shift;;
esac

# ---------------------------------------------------------------- doctor
if [ "$MODE" = doctor ]; then
  mkdir -p "$LOGDIR"; OUT="$LOGDIR/doctor-$(date +%Y%m%d-%H%M%S).txt"
  {
    echo "WoW-Linux $WOWLINUX_VERSION – Diagnose $(date -Is)"
    . /etc/os-release 2>/dev/null; echo "System: ${PRETTY_NAME:-?}, Kernel $(uname -r), Sitzung ${XDG_SESSION_TYPE:-?}"
    echo "Grafik: $(lspci 2>/dev/null | grep -Ei 'vga|3d|display' | tr '\n' ';')"
    echo "NVIDIA: $(nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2>&1 | head -1)"
    echo "Prime: $(prime-select query 2>&1)"
    echo "Secure Boot: $(mokutil --sb-state 2>&1 | head -1)"
    echo "Wine: $(wine --version 2>&1)  Prefix: $([ -f "$PREFIX/system.reg" ] && echo vorhanden || echo fehlt)"
    echo "DXVK d3d9.dll: $(stat -c%s "$PREFIX/drive_c/windows/system32/d3d9.dll" 2>/dev/null || echo fehlt) Bytes"
    echo "Fehlende Pakete: $(packages_missing || true)"
    echo "Starter: $([ -x "$STARTER" ] && "$STARTER" --version || echo fehlt)"
    echo "Bildschirm: $(screen_mode)"
    echo "Vulkan: $(vulkaninfo --summary 2>&1 | grep -E 'deviceName' | head -3 | tr '\n' ';')"
    echo "WoW läuft: $(pgrep -xi 'wow.exe' >/dev/null 2>&1 && echo ja || echo nein)"
    G=$(grep -E '^GAME_DIR=' "$STARTER" 2>/dev/null | head -1 | cut -d= -f2-)
    echo "Spielordner (laut Starter): ${G:-?}"
    [ -n "$G" ] && eval "G=$G" && grep -E '^SET (gx|max)' "$G/WTF/Config.wtf" 2>/dev/null
    echo "-- Einrichtungsprotokoll (letzte 15 Zeilen):"; tail -15 "$LOG" 2>/dev/null
    # shellcheck disable=SC2012   # eigene Dateinamen; das neueste Spielprotokoll
    f=$(ls -t "$LOGDIR"/wow-*.log 2>/dev/null | head -1); echo "-- $f (letzte 15 Zeilen):"; [ -n "$f" ] && tail -15 "$f"
  } > "$OUT" 2>&1
  echo "Diagnose geschrieben: $OUT"; exit 0
fi

exec > >(tee -a "$LOG") 2>&1
echo "=== WoW-Linux $WOWLINUX_VERSION – $(date) – $MODE ==="
[ "$(id -u)" = 0 ] && { echo "FEHLER: Bitte NICHT mit sudo starten – das Skript fragt selbst nach dem Passwort."; exit 1; }
[ "$(uname -m)" = x86_64 ] || { echo "FEHLER: Nur für x86-64-Rechner (Intel/AMD). Für Macs mit Apple-Chip siehe README im Hauptordner."; exit 1; }
command -v apt-get >/dev/null || { echo "FEHLER: apt fehlt – gedacht für Linux Mint, Ubuntu und Debian-Abkömmlinge."; exit 1; }

# ---------------------------------------------------------------- 1
say "1. Prüfen"
GAME_DIR="${1:-}"
[ -n "$GAME_DIR" ] || GAME_DIR="$(find_game_dir)"
{ [ -n "$GAME_DIR" ] && [ -f "$GAME_DIR/Wow.exe" ]; } || die "Wow.exe nicht gefunden. Bitte den WoW-Ordner angeben: bash $0 /pfad/zum/WoW-Ordner"
[ -d "$GAME_DIR/Data" ] || die "Ordner Data fehlt in: $GAME_DIR"
echo "WoW-Ordner: $GAME_DIR"
[ -w "$GAME_DIR" ] || die "Keine Schreibrechte im WoW-Ordner (Einstellungen könnten nicht gespeichert werden)."
echo "Wow.exe md5: $(md5sum "$GAME_DIR/Wow.exe" | cut -d' ' -f1)"
# shellcheck disable=SC1091
. /etc/os-release; echo "System: $PRETTY_NAME, Kernel $(uname -r)"
echo "Sitzung: ${XDG_SESSION_TYPE:-?}"
[ "${XDG_SESSION_TYPE:-}" = "x11" ] || warn "Keine X11-Sitzung. Bei springender Kamera bitte beim Anmelden X11 wählen."
if pgrep -xi 'wow.exe' >/dev/null 2>&1; then
  if [ "$MODE" = check ]; then warn "WoW läuft gerade."; else die "WoW läuft noch. Bitte zuerst beenden."; fi
fi
mpq_check "$GAME_DIR" || true
FREE_GB=$(df -BG --output=avail "$HOME" | tail -1 | tr -dc 0-9); echo "Frei: ${FREE_GB} GB"
[ "${FREE_GB:-0}" -ge 3 ] || die "Zu wenig Platz (mindestens 3 GB frei nötig)."

if ! command -v lspci >/dev/null; then
  [ "$MODE" = check ] || sudo apt-get install -y pciutils >/dev/null
fi
GPU_INFO="$(lspci 2>/dev/null | grep -Ei 'vga|3d|display')"; echo "$GPU_INFO"
HAS_NVIDIA=0; echo "$GPU_INFO" | grep -qi nvidia && HAS_NVIDIA=1
HAS_OTHER=0;  echo "$GPU_INFO" | grep -Eqi 'intel|amd|ati' && HAS_OTHER=1
OPTIMUS=0; [ "$HAS_NVIDIA" = 1 ] && [ "$HAS_OTHER" = 1 ] && OPTIMUS=1
echo "NVIDIA: $HAS_NVIDIA, zweite Grafik: $HAS_OTHER, Optimus: $OPTIMUS"

# ---------------------------------------------------------------- 2
say "2. NVIDIA-Treiber"
NV_VER=""
if [ "$HAS_NVIDIA" = 1 ]; then
  if nvidia-smi >/dev/null 2>&1; then
    nvidia-smi --query-gpu=name,driver_version --format=csv,noheader
    NV_VER="$(nvidia-smi --query-gpu=driver_version --format=csv,noheader | head -1 | cut -d. -f1)"
    command -v prime-select >/dev/null && echo "Prime: $(prime-select query 2>&1)"
    [ "$(prime-select query 2>/dev/null)" = "intel" ] && die "Prime steht auf intel. In den NVIDIA-Einstellungen (Systemleiste) On-Demand wählen, neu starten, Skript erneut starten."
  else
    if ! dpkg -l 2>/dev/null | grep -qE '^ii +nvidia-driver-[0-9]'; then
      die "Kein NVIDIA-Treiber installiert. Bitte in der Treiberverwaltung den empfohlenen NVIDIA-Treiber wählen, neu starten und das Skript erneut starten (README, Schritt 1)."
    fi
    if mokutil --sb-state 2>/dev/null | grep -qi enabled && [ -f /var/lib/shim-signed/mok/MOK.der ] \
       && mokutil --test-key /var/lib/shim-signed/mok/MOK.der 2>/dev/null | grep -qi 'not enrolled'; then
      die "Der NVIDIA-Treiber ist installiert, darf aber nicht laden: Secure Boot ist an und der Schlüssel des Treibers wurde nie bestätigt.
So geht es (Secure Boot bleibt an):
  1. sudo mokutil --import /var/lib/shim-signed/mok/MOK.der   (danach ein Einmal-Passwort ausdenken, nur Kleinbuchstaben ohne y/z und Ziffern)
  2. Neu starten -> blauer Bildschirm \"Perform MOK management\": sofort eine Taste drücken
  3. Enroll MOK -> Continue -> Yes -> Einmal-Passwort -> Reboot
  4. Prüfen: nvidia-smi   – dann dieses Skript erneut starten (README, Schritt 1)"
    fi
    die "Der NVIDIA-Treiber ist installiert, aber nicht geladen (nvidia-smi geht nicht). Bitte neu starten; hilft das nicht, siehe README, Schritt 1."
  fi
else
  echo "keine NVIDIA-Karte – Mesa-Treiber (AMD/Intel)"
fi
NV_PKG=""; [ -n "$NV_VER" ] && NV_PKG="libnvidia-gl-$NV_VER:i386"

# ---------------------------------------------------------------- 3
say "3. Pakete"
MISSING="$(packages_missing "$NV_PKG")"
if [ "$MODE" = check ]; then
  if [ -n "$MISSING" ]; then echo "Es fehlen: $MISSING"; else echo "Alle Pakete vorhanden."; fi
  echo "Wine: $(wine --version 2>&1)"
  echo "DXVK d3d9.dll: $(stat -c%s "$PREFIX/drive_c/windows/system32/d3d9.dll" 2>/dev/null || echo fehlt) Bytes"
  echo "Starter: $([ -x "$STARTER" ] && "$STARTER" --version || echo fehlt)"
  say "Prüfung beendet (nichts geändert)"
  [ "$WARN" = 1 ] && echo "Es gab Hinweise (oben mit HINWEIS markiert)."
  exit 0
fi
if [ -n "$MISSING" ]; then
  echo "Installiert aus den Mint/Ubuntu-Quellen (sudo-Passwort wird abgefragt):$MISSING"
  sudo dpkg --add-architecture i386 || die "i386-Architektur ließ sich nicht einschalten"
  sudo apt-get update || warn "apt update meldete Fehler (siehe oben) – es geht trotzdem weiter"
  # shellcheck disable=SC2086   # die Paketliste soll in Wörter zerfallen
  sudo apt-get install -y $MISSING || die "apt-Installation fehlgeschlagen (Meldung oben lesen). Bei libnvidia-gl-*:i386: muss zur Treiberversion passen."
else
  echo "Alle Pakete schon vorhanden – kein sudo nötig."
fi
echo "Wine: $(wine --version 2>&1)"

# ---------------------------------------------------------------- 4
say "4. Vulkan-Test"
NVENV=""
[ "$OPTIMUS" = 1 ] && NVENV="__NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia __VK_LAYER_NV_optimus=NVIDIA_only"
# shellcheck disable=SC2086   # NVENV sind mehrere VAR=WERT-Wörter
VK="$(env $NVENV vulkaninfo --summary 2>&1)"
echo "$VK" | grep -E 'deviceName|driverName|apiVersion' | head -8
if [ "$HAS_NVIDIA" = 1 ]; then
  echo "$VK" | grep -q 'deviceName.*NVIDIA' || warn "Vulkan sieht die NVIDIA-Karte nicht. WoW würde langsam über die Intel-Grafik laufen."
fi

# ---------------------------------------------------------------- 5
say "5. Wine-Umgebung (32 Bit) in $PREFIX"
export WINEPREFIX="$PREFIX" WINEARCH=win32 WINEDEBUG=-all
if [ ! -f "$PREFIX/system.reg" ]; then
  wineboot -u || die "Wine-Umgebung konnte nicht angelegt werden"
  wineserver -w
fi
grep -q '#arch=win32' "$PREFIX/system.reg" || die "$PREFIX ist kein 32-Bit-Prefix. Bitte umbenennen (z. B. ~/.wine-wow-alt) und erneut starten."
wine reg add 'HKCU\Software\Wine' /v Version /t REG_SZ /d win7 /f >/dev/null || warn "Windows-7-Modus nicht gesetzt"
XKB="$(setxkbmap -query 2>/dev/null | awk '/^layout/{print $2}' | cut -d, -f1)"
KBD=$(kbd_code "${XKB:-de}")
echo "Tastatur: ${XKB:-?} -> $KBD"
wine reg add 'HKCU\Keyboard Layout\Preload' /v 1 /t REG_SZ /d "$KBD" /f >/dev/null || warn "Tastatur-Layout nicht gesetzt"
for d in d3d9 d3d10core d3d11 d3d8 dxgi; do
  wine reg add 'HKCU\Software\Wine\DllOverrides' /v "$d" /t REG_SZ /d native /f >/dev/null
done
for d in mscoree mshtml; do
  wine reg add 'HKCU\Software\Wine\DllOverrides' /v "$d" /t REG_SZ /d "" /f >/dev/null
done
wineserver -w

# ---------------------------------------------------------------- 6
say "6. DXVK $DXVK_V"
SYS32="$PREFIX/drive_c/windows/system32"
SZ="$(stat -c%s "$SYS32/d3d9.dll" 2>/dev/null || echo 0)"
if [ "$SZ" -gt 1000000 ] && [ -f "$PREFIX/dxvk-version" ] && [ "$(cat "$PREFIX/dxvk-version")" = "$DXVK_V" ]; then
  echo "DXVK $DXVK_V ist schon eingesetzt (d3d9.dll: $SZ Bytes)."
else
  TMP="$(mktemp -d)"
  curl -fL --retry 3 -sS -o "$TMP/dxvk.tar.gz" "$DXVK_URL" || die "Download fehlgeschlagen: $DXVK_URL"
  echo "$DXVK_SHA256  $TMP/dxvk.tar.gz" | sha256sum -c --status || die "Prüfsumme von DXVK stimmt nicht – abgebrochen."
  tar -xzf "$TMP/dxvk.tar.gz" -C "$TMP" || die "Entpacken fehlgeschlagen"
  BAK="$PREFIX/dxvk-backup-$(date +%F-%H%M%S)"; mkdir -p "$BAK"
  for f in "$TMP/dxvk-$DXVK_V/x32"/*.dll; do
    n="$(basename "$f")"
    [ -f "$SYS32/$n" ] && cp -a "$SYS32/$n" "$BAK/$n"
    cp -f "$f" "$SYS32/$n" && echo "eingesetzt: $n"
  done
  rm -rf "$TMP"
  SZ="$(stat -c%s "$SYS32/d3d9.dll")"; echo "d3d9.dll: $SZ Bytes"
  [ "$SZ" -gt 1000000 ] || die "d3d9.dll ist zu klein – DXVK nicht aktiv."
  echo "$DXVK_V" > "$PREFIX/dxvk-version"
fi

# ---------------------------------------------------------------- 7
say "7. Grafik-Einstellungen (WTF/Config.wtf)"
BK="$GAME_DIR/WTF_Backup_Linux_$(date +%F-%H%M%S)"
if [ -d "$GAME_DIR/WTF" ]; then cp -a "$GAME_DIR/WTF" "$BK" && echo "WTF gesichert: $BK"; fi
mkdir -p "$GAME_DIR/WTF"
CFG="$GAME_DIR/WTF/Config.wtf"; [ -f "$CFG" ] || : > "$CFG"
read -r RES REF <<< "$(screen_mode)"
echo "Bildschirm: ${RES:-?} @ ${REF:-?} Hz"
set_cfg "$CFG" gxApi d3d9
[ -n "${RES:-}" ] && set_cfg "$CFG" gxResolution "$RES"
[ -n "${REF:-}" ] && [ "${REF:-0}" -ge 30 ] 2>/dev/null && set_cfg "$CFG" gxRefresh "$REF"
set_cfg "$CFG" gxVSync 0
set_cfg "$CFG" maxFPS 120
set_cfg "$CFG" maxFPSBk 15
set_cfg "$CFG" EnableVoiceChat 0
set_cfg "$CFG" EnableMicrophone 0
grep -E '^SET (gxApi|gxResolution|gxRefresh|gxWindow|gxMaximize|gxVSync|maxFPS|maxFPSBk) ' "$CFG"

# ---------------------------------------------------------------- 8
say "8. Starter, Symbol und Menüeintrag"
mkdir -p "$HOME/bin" "$HOME/.local/share/applications" "$HOME/.local/share/icons" "$LOGDIR"
[ -f "$STARTER" ] && cp -a "$STARTER" "$STARTER.alt-$(date +%F-%H%M%S)"
write_starter "$STARTER" "$GAME_DIR" "$PREFIX" "$OPTIMUS"
echo "Starter: $STARTER (Version $("$STARTER" --version))"

ICON="$HOME/.local/share/icons/wow-335a.png"
T="$(mktemp -d)"
wrestool -x -t 14 -o "$T" "$GAME_DIR/Wow.exe" 2>/dev/null
I="$(find "$T" -maxdepth 1 -name '*.ico' | head -1)"
if [ -n "$I" ]; then
  icotool -x -o "$T" "$I" 2>/dev/null
  B="$(find "$T" -maxdepth 1 -name '*.png' | awk -F_ '{split($NF,a,"x"); print a[1]" "$0}' | sort -n | tail -1 | cut -d' ' -f2-)"
  [ -n "$B" ] && cp "$B" "$ICON"
fi
rm -rf "$T"
ICON_LINE=""
if [ -s "$ICON" ]; then ICON_LINE="Icon=$ICON"; else warn "Kein Symbol gefunden – der Menüeintrag hat ein Standardsymbol."; fi
DESK="$HOME/.local/share/applications/wow-335a.desktop"
cat > "$DESK" <<EOF
[Desktop Entry]
Type=Application
Name=World of Warcraft 3.3.5a
Comment=World of Warcraft 3.3.5a (jeder Start eine weitere Instanz)
Exec=$STARTER
Path=$GAME_DIR
Terminal=false
Categories=Game;
StartupWMClass=wow.exe
$ICON_LINE
EOF
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
DDIR="$(xdg-user-dir DESKTOP 2>/dev/null)"; { [ -n "$DDIR" ] && [ "$DDIR" != "$HOME" ]; } || DDIR="$HOME/Desktop"
if [ -d "$DDIR" ] && [ "${WOW_DESKTOP:-1}" = 1 ]; then
  cp -f "$DESK" "$DDIR/" && chmod +x "$DDIR/wow-335a.desktop"
  gio set "$DDIR/wow-335a.desktop" metadata::trusted true 2>/dev/null || true
  echo "Desktop-Verknüpfung: $DDIR/wow-335a.desktop"
fi
echo "Menüeintrag: $DESK"

# ---------------------------------------------------------------- fertig
say "Fertig"
[ "$WARN" = 1 ] && echo "Es gab Hinweise (oben mit HINWEIS markiert)."
echo "Start: Doppelklick auf dem Desktop oder Menü -> Spiele -> World of Warcraft 3.3.5a (oder ~/bin/wow-starten.sh)"
echo "Mehrere Instanzen: einfach noch einmal starten (Wechsel mit Alt+Tab)."
echo "Protokolle: $LOG (Einrichtung), $LOGDIR/wow-*.log (je Instanz), $GAME_DIR/Errors/ (Spiel)"
echo "Diagnose: bash $0 --doctor   –   nur prüfen: bash $0 --pruefen"
echo "FPS im Spiel: /run print(GetFramerate()) in den Chat eintippen."
echo "Hängt das Beenden: WINEPREFIX=$PREFIX wineserver -k"
