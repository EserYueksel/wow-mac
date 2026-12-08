#!/bin/bash
# wowmac.sh – World of Warcraft 3.3.5a auf einem Mac mit Apple-Chip:
#   UTM (QEMU) + Ubuntu-26.04-VM + Hangover (Wine 11 + FEX) + OpenGL über virgl.
#
#   wowmac.sh preflight                 Voraussetzungen prüfen (Ausgabe KEY=WERT, für die App)
#   wowmac.sh check-wow ORDNER          WoW-Ordner prüfen
#   wowmac.sh install [Optionen]        einrichten – wiederholbar, setzt nach Abbruch fort
#   wowmac.sh repair [--perf-app]       reparieren bzw. aktualisieren: neue Skripte in die VM,
#                                       Einrichtung wiederholen, Start-Apps neu bauen (WoW vorher beenden)
#   wowmac.sh uninstall [Optionen]      alles sauber entfernen (Spielordner bleibt unberührt)
#   wowmac.sh status                    Zustand anzeigen
#   wowmac.sh doctor                    Diagnose (Mac, UTM, VM) in eine Datei unter ~/Library/Logs/WoW-Mac
#   wowmac.sh selftest [ORDNER]         Symbole und eine Test-Start-App bauen und prüfen (ändert nichts)
#   wowmac.sh version                   Version ausgeben
#
# Optionen für install:
#   --wow-dir ORDNER     WoW-3.3.5a-Ordner (mit Wow.exe und Data/)
#   --move-to ORDNER     WoW-Ordner vorher dorthin verschieben
#   --app-name NAME      Name der Start-App (Standard: "WoW 3.3.5a")
#   --vm-name NAME       Name der VM in UTM (Standard: "WoW-Linux")
#   --disk-gb N          Größe der VM-Platte (Standard 64, wächst nur bei Bedarf)
#   --no-dock            Start-App nicht ins Dock legen
#   --update-utm         zu alte UTM-Version durch die getestete ersetzen
#   --fresh              eine unterbrochene, noch nicht eingerichtete VM verwerfen und neu anlegen
#   --perf-app           zusätzlich die Start-App "<Name> Leistung" anlegen (halbe interne Auflösung, mehr FPS)
#   --gui                von der Installer-App gestartet (keine Dialoge, nur Statusdatei)
# Optionen für uninstall:
#   --remove-utm         UTM ebenfalls entfernen (nur wenn der Installer es installiert hat und keine
#                        anderen VMs mehr darin sind)
#   --restore-config     WTF/Config.wtf auf den Stand vor der Installation zurücksetzen
#   --gui
#
# Aufbau: die Arbeit steckt in lib/ (ein Modul je Thema, siehe lib/common.sh); diese Datei verteilt nur.
set -u
HERE=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=installer/lib/common.sh
. "$HERE/lib/common.sh"

cmd=${1:-help}; [ $# -gt 0 ] && shift
case "$cmd" in
  preflight) do_preflight ;;
  check-wow) check_wow "${1:-}" && echo OK ;;
  install)   do_install "$@" ;;
  repair)    do_repair "$@" ;;
  uninstall) do_uninstall "$@" ;;
  status)    do_status ;;
  doctor)    do_doctor "$@" ;;
  selftest)  do_selftest "$@" ;;
  version)   echo "$WOWMAC_VERSION" ;;
  stop)      p=$(cat "$SUPPORT/lock/pid" 2>/dev/null)
             if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then pkill -P "$p" 2>/dev/null; kill "$p" 2>/dev/null; sleep 2; kill -0 "$p" 2>/dev/null && kill -9 "$p"; echo "gestoppt"; else echo "läuft nicht"; fi
             rm -rf "$SUPPORT/lock" ;;
  detect)    detect_locale; echo "Tastatur=$KBD_NAME XKB=$XKB_L/$XKB_V Wine=$WINE_KBD Sprache=$LOCALE Paket=${LANGPACK:-keins} Zeitzone=$TZ_NAME" ;;
  *) sed -n '2,33p' "$0" | sed 's/^# \{0,1\}//' ;;
esac
