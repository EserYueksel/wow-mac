#!/bin/bash
# cmd-status.sh – "wowmac.sh status", "selftest" und "doctor" (Diagnose als eine Datei).
# Wird von lib/common.sh geladen.

do_status() {
  echo "WoW-Mac $WOWMAC_VERSION"
  if [ -f "$STATE" ]; then sed 's/^/  /' "$STATE"; else echo "  (nicht installiert)"; fi
  local vm; vm=$(state_get VM_NAME)
  [ -n "$vm" ] && [ -n "$(find_utm)" ] && echo "  VM-Status: $(vm_status "$vm")"
  [ -f "$STATUS" ] && echo "  Letzter Fortschritt: $(tr '\t' ' ' < "$STATUS")"
}

# ======================================================================= selftest
# Baut Symbole und eine Test-Start-App in einen Ordner (Prüfung auf GitHub und bei der Fehlersuche).
# Ändert nichts an einer Installation. Braucht UTM (für die AppleScript-Befehle des Starters).
# shellcheck disable=SC2034   # VM_NAME, APP_NAME liest build_applet (apps.sh)
do_selftest() {   # [ORDNER] [QUELLSYMBOL]
  local d=${1:-/tmp/wowmac-selftest} src=${2:-/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericApplicationIcon.icns}
  local a P
  mkdir -p "$d" || return 1
  VM_NAME="WoW-Linux"; APP_NAME="WoW Test"; a="$d/WoW Test Leistung.app"; P="$a/Contents/Info.plist"
  osascript -l JavaScript "$HERE/lib/make-icon.js" "$src" "$d/leistung.png" leistung >/dev/null || { echo "FEHLER: Symbolzeichnung (JXA)"; return 1; }
  [ "$(sips -g pixelWidth "$d/leistung.png" 2>/dev/null | awk '/pixelWidth/{print $2}')" = 1024 ] || { echo "FEHLER: Symbol nicht 1024 Pixel breit"; return 1; }
  make_app_icon "$src" normal "$d/start.icns" || { echo "FEHLER: Symbol normal"; return 1; }
  make_app_icon "$src" leistung "$d/leistung.icns" || { echo "FEHLER: Symbol Leistung"; return 1; }
  build_applet "$HERE/apps/starter.applescript" "$a" "$STARTER_ID.selftest" "$d/leistung.icns" 0.5 || { echo "FEHLER: Test-App nicht gebaut"; return 1; }
  [ ! -e "$a/Contents/Resources/Assets.car" ] || { echo "FEHLER: Assets.car überdeckt das Symbol"; return 1; }
  /usr/libexec/PlistBuddy -c "Print :CFBundleIconName" "$P" >/dev/null 2>&1 && { echo "FEHLER: CFBundleIconName gesetzt"; return 1; }
  cmp -s "$d/leistung.icns" "$a/Contents/Resources/applet.icns" || { echo "FEHLER: applet.icns nicht ersetzt"; return 1; }
  codesign -v "$a" 2>/dev/null || { echo "FEHLER: Signatur ungültig"; return 1; }
  osadecompile "$a/Contents/Resources/Scripts/main.scpt" | grep -q 'property vmName : "WoW-Linux"' || { echo "FEHLER: VM-Name fehlt im Starter"; return 1; }
  # Ab 1.3.0 startet die App beim ersten Klick nur die VM und schaltet nicht ins Vollbild; ab 1.4.0 fragt sie
  # bei laufender VM, ob (noch) ein WoW gestartet werden soll – nie ohne Frage. Hier festnageln.
  local scpt; scpt=$(osadecompile "$a/Contents/Resources/Scripts/main.scpt")
  case "$scpt" in *AXFullScreen*) echo "FEHLER: Starter schaltet automatisch ins Vollbild"; return 1;; esac
  case "$scpt" in *"Nur VM zeigen"*) ;; *) echo "FEHLER: Starter fragt nicht, bevor er WoW startet"; return 1;; esac
  case "$scpt" in *"/usr/local/bin/wow-launch"*launchScale*) ;; *) echo "FEHLER: Starter startet WoW nicht über wow-launch mit der Skalierung"; return 1;; esac
  case "$scpt" in *'property launchScale : "0.5"'*) ;; *) echo "FEHLER: Skalierung nicht in die App übernommen"; return 1;; esac
  [ "$(app_version "$a")" = "$WOWMAC_VERSION" ] || { echo "FEHLER: WoWMacVersion in der App fehlt oder stimmt nicht"; return 1; }
  # Startdaten der VM: Vorlage muss sich ohne Rest ausfüllen lassen (alle Gast-Dateien vorhanden)
  LOCALE=de_DE.UTF-8 TZ_NAME=Europe/Berlin XKB_L=de XKB_V=mac LANGPACK="  - language-pack-de" WINE_KBD=00000407 \
    render_user_data "$HERE/guest/user-data.tpl" "$d/user-data" "$HERE/guest" || { echo "FEHLER: user-data nicht vollständig ausgefüllt"; return 1; }
  grep -q '^  - path: /usr/local/bin/wow-start$' "$d/user-data" || { echo "FEHLER: wow-start fehlt in user-data"; return 1; }
  rm -f "$SUPPORT/build-WoW Test Leistung.applescript"
  echo "Selbsttest ok: $d"
}

# ======================================================================= doctor
# Sammelt alles, was man zur Fehlersuche braucht, in EINE Datei: Mac, Installation, UTM, Protokolle
# und – wenn die VM läuft – den Bericht von wow-doctor aus der VM. Ändert nichts.
do_doctor() {
  local out vm utm f
  out="$LOGDIR/doctor-$(date +%Y%m%d-%H%M%S).txt"
  vm=$(state_get VM_NAME); utm=$(find_utm)
  {
    echo "WoW-Mac $WOWMAC_VERSION – Diagnose $(date '+%Y-%m-%d %H:%M:%S')"
    echo
    echo "== Mac"
    echo "Name: $(scutil --get ComputerName 2>/dev/null) ($(hostname))"
    echo "macOS: $(sw_vers -productVersion)  Chip: $(sysctl -n machdep.cpu.brand_string 2>/dev/null)  RAM: $(( $(sysctl -n hw.memsize) / 1073741824 )) GB  Kerne: $(sysctl -n hw.ncpu)"
    echo "Frei in $HOME: $(df -k "$HOME" | awk 'NR==2{print int($4/1048576)}') GB"
    echo
    echo "== Installation (state.env)"
    if [ -f "$STATE" ]; then sed 's/^/  /' "$STATE"; else echo "  keine"; fi
    for f in "$(state_get STARTER_APP)" "$(state_get PERF_APP)" "$(state_get UNINSTALLER_APP)"; do
      [ -n "$f" ] && [ -d "$f" ] && echo "  App: $f (Version $(app_version "$f"), Kennung $(defaults read "$f/Contents/Info.plist" CFBundleIdentifier 2>/dev/null))"
    done
    echo "  Installer-Dateien: $HERE"
    echo
    echo "== UTM"
    echo "Pfad: ${utm:-nicht gefunden}  Version: $([ -n "$utm" ] && utm_version "$utm")  läuft: $(utm_running && echo ja || echo nein)"
    echo "Einstellungen: Renderer=$(defaults read "$UTM_PREFS" QEMURendererBackend 2>/dev/null) Vollbild-Fangen=$(defaults read "$UTM_PREFS" FullScreenAutoCapture 2>/dev/null) Fokus-Fangen=$(defaults read "$UTM_PREFS" WindowFocusAutoCapture 2>/dev/null)"
    if [ -n "$vm" ] && [ -n "$utm" ] && utm_running; then
      echo "VM „${vm}“: Status $(vm_status "$vm"), Gastagent $(vm_agent_ok "$vm" && echo antwortet || echo "antwortet nicht")"
      echo "QEMU-Grafik: $(pgrep -fl spice 2>/dev/null | grep -o 'gl=[a-z]*' | sort -u | tr '\n' ' ')"
    else
      echo "VM „${vm:-?}“: UTM läuft nicht oder keine VM vermerkt"
    fi
    echo
    echo "== Letztes Installer-Protokoll"
    # shellcheck disable=SC2012   # eigene Dateinamen ohne Leerzeichen; das neueste Protokoll
    f=$(ls -t "$LOGDIR"/install-*.log "$LOGDIR"/repair-*.log 2>/dev/null | head -1)
    if [ -n "$f" ]; then echo "$f"; tail -25 "$f" | sed 's/^/  /'; else echo "  keins"; fi
    echo
    echo "== VM-Bericht (wow-doctor)"
    if [ -n "$vm" ] && utm_running && vm_agent_ok "$vm"; then
      local t
      t=$(mktemp /tmp/wowmac-doctor.XXXXXX)
      guest_exec "$vm" /usr/local/sbin/wow-doctor || echo "  wow-doctor ließ sich nicht starten (VM älter als 1.4.0? -> Reparieren)"
      for _ in $(seq 1 45); do
        sleep 1
        if guest_fetch "$vm" /var/lib/wow-mac/doctor.txt "$t" && tail -1 "$t" | grep -q '^ENDE'; then break; fi
      done
      if tail -1 "$t" 2>/dev/null | grep -q '^ENDE'; then sed '$d' "$t"; else echo "  kein vollständiger Bericht aus der VM (nach 45 s)"; fi
      rm -f "$t"
    else
      echo "  VM läuft nicht – für den VM-Teil die VM starten und erneut ausführen"
    fi
  } > "$out" 2>&1
  echo "Diagnose geschrieben: $out"
  [ "$GUI" = 1 ] || open -e "$out" 2>/dev/null || true
}
