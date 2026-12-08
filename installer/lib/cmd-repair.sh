#!/bin/bash
# cmd-repair.sh – "wowmac.sh repair": Reparieren = Aktualisieren. Neue Skripte in die VM, Einrichtung
# wiederholen, Start-Apps neu bauen. WoW darf dabei nicht laufen (die Einrichtung beendet Wine).
# Wird von lib/common.sh geladen.

# Eine vorhandene VM übernehmen, zu der state.env nichts (mehr) weiß: nach einer früheren
# Deinstallation oder bei einer von Hand gebauten VM. Ohne das legte der Installer eine zweite an.
repair_adopt() {
  local cand a found_app=""
  if [ -z "$VM_NAME" ] || ! vm_exists "$VM_NAME"; then
    for cand in "$VM_NAME" "WoW-Linux"; do
      [ -n "$cand" ] || continue
      vm_exists "$cand" && { VM_NAME="$cand"; break; }
    done
  fi
  { [ -n "$VM_NAME" ] && vm_exists "$VM_NAME"; } || die "In UTM ist keine VM zum Übernehmen zu finden."
  state_set VM_NAME "$VM_NAME"
  state_set VM_ID "$(vm_id "$VM_NAME")"
  # Vorhandene Start-Apps erkennen, damit die Reparatur sie ersetzt statt ein zweites Paar
  # unter anderem Namen anzulegen. Maßgeblich ist, auf welche VM ihr Skript zeigt.
  for a in "$APPS_DIR"/*.app /Applications/*.app; do
    [ -d "$a" ] || continue
    case "$(basename "$a")" in *Leistung.app|*deinstallieren.app|*Installer.app) continue;; esac
    [ -f "$a/Contents/Resources/Scripts/main.scpt" ] || continue
    if osadecompile "$a/Contents/Resources/Scripts/main.scpt" 2>/dev/null | grep -q "vmName : \"$VM_NAME\""; then
      found_app="$a"; break
    fi
  done
  if [ -n "$found_app" ]; then
    APP_NAME=$(basename "$found_app" .app)
    state_set APP_NAME "$APP_NAME"; state_set STARTER_APP "$found_app"
    log "   vorhandene Start-App übernommen: $found_app"
    if [ -e "$(dirname "$found_app")/$APP_NAME Leistung.app" ]; then
      state_set PERF_APP "$(dirname "$found_app")/$APP_NAME Leistung.app"; PERF=1
      log "   vorhandene Leistungs-App übernommen"
    fi
  fi
  # Spielordner: aus der laufenden VM ablesen (QEMU-Freigabe); sonst bleibt er unbekannt – die VM behält
  # ihre Freigabe ohnehin (UTM merkt sie sich), und ein geratener Pfad wäre bei fremden Macs falsch.
  if [ -z "$(state_get WOW_DIR)" ]; then
    local shared; shared=$(vm_shared_dir)
    if [ -n "$shared" ] && [ -d "$shared" ]; then state_set WOW_DIR "$shared"; log "   Spielordner aus der Freigabe der VM: $shared"
    else log "   Spielordner unbekannt (VM läuft nicht) – die Freigabe der VM bleibt, wie sie ist"; fi
  fi
  state_set PROVISION_DONE 1; state_set INSTALL_DONE 1
  log "   VM „${VM_NAME}“ übernommen (keine zweite VM angelegt)"
}

# shellcheck disable=SC2034   # GUI, CUR_STEP, CUR_TEXT, VM_NAME, APP_NAME gehören den anderen Modulen
do_repair() {
  local PERF=0 ADOPT=0
  while [ $# -gt 0 ]; do case $1 in --gui) GUI=1;; --perf-app) PERF=1;; --adopt) ADOPT=1;; esac; shift; done
  start_logging repair; take_lock
  VM_NAME=$(state_get VM_NAME); APP_NAME=$(state_get APP_NAME); [ -n "$APP_NAME" ] || APP_NAME="WoW 3.3.5a"
  utm_ensure || die "UTM lässt sich nicht starten."
  [ "$ADOPT" = 1 ] && repair_adopt
  { [ -n "$VM_NAME" ] && vm_exists "$VM_NAME"; } || die "Die VM dieser Installation fehlt in UTM. Bitte zuerst „WoW-Mac deinstallieren“ öffnen und danach neu installieren."

  CUR_STEP=7; CUR_TEXT="VM starten"; status RUN 5 "$CUR_TEXT" ""; log "== $CUR_TEXT"
  local was_running=1
  if [ "$(vm_status "$VM_NAME")" = stopped ]; then was_running=0; [ -n "$(state_get WOW_DIR)" ] && vm_share "$VM_NAME" "$(state_get WOW_DIR)"; fi
  vm_start "$VM_NAME"
  vm_wait_agent "$VM_NAME" || die "Die VM antwortet nicht (Gastagent). Bitte die VM in UTM ausschalten und erneut reparieren."
  if [ "$was_running" = 1 ]; then   # die Einrichtung beendet Wine-Prozesse -> nie bei laufendem Spiel
    guest_wow_running "$VM_NAME"
    case $? in
      0) die "WoW läuft gerade. Bitte das Spiel zuerst beenden (Esc → Spiel beenden) und dann erneut reparieren.";;
      2) die "Ob WoW in der VM läuft, ließ sich nicht prüfen. Bitte WoW beenden, die VM in UTM ausschalten und erneut reparieren.";;
    esac
  fi

  CUR_TEXT="Skripte in der VM erneuern"; status RUN 15 "$CUR_TEXT" ""; log "== $CUR_TEXT"
  guest_put_all "$VM_NAME" "$HERE/guest" || die "Die Skripte ließen sich in der VM nicht erneuern (Gastagent). Bitte die VM in UTM ausschalten und erneut reparieren."

  # Versionswerte nachtragen. /etc/wow-mac.conf entsteht nur bei der Erstinstallation (cloud-init);
  # VMs aus älteren Fassungen oder aus Handarbeit kennen HANGOVER_VERSION und HANGOVER_SHA256 nicht.
  # wow-provision lief dann wegen "set -u" stumm auf Grund, und der Mac wartete auf einen toten Prozess.
  local cf
  cf=$(mktemp) || die "Kein Platz für eine temporäre Datei."
  {
    echo "# von wowmac.sh repair erzeugt – ergänzt /etc/wow-mac.conf"
    echo "HANGOVER_VERSION=$HANGOVER_VERSION"
    echo "HANGOVER_SHA256=$HANGOVER_SHA256"
    echo "WOWMAC_VERSION=$WOWMAC_VERSION"
  } > "$cf"
  if guest_put "$VM_NAME" "$cf" /etc/wow-mac.conf.d/10-version.conf; then
    log "   /etc/wow-mac.conf.d/10-version.conf erneuert (Hangover $HANGOVER_VERSION)"
  else
    log "   WARNUNG: /etc/wow-mac.conf.d/10-version.conf ließ sich nicht schreiben"
  fi
  rm -f "$cf"

  CUR_STEP=8; CUR_TEXT="Einrichtung in der VM wiederholen"; status RUN 30 "$CUR_TEXT" ""; log "== $CUR_TEXT"
  local before; before=$(guest_read "$VM_NAME" /var/lib/wow-mac/status | grep -c '^START|')
  guest_exec "$VM_NAME" /usr/local/sbin/wow-provision || die "Einrichtung konnte nicht gestartet werden (Gastagent)."
  wait_provision "$before" || exit 1
  state_set PROVISION_DONE 1
  log "   Skripte in der VM: $(guest_versions "$VM_NAME" | tr '\n' ' ')"

  CUR_STEP=10; CUR_TEXT="Start-Apps erneuern"; status RUN 95 "$CUR_TEXT" ""; log "== $CUR_TEXT"
  local papp perf=$PERF pdock=0
  papp=$(state_get PERF_APP); [ -n "$papp" ] && [ -e "$papp" ] && perf=1
  [ "$PERF" = 1 ] && [ ! -e "$APPS_DIR/$APP_NAME Leistung.app" ] && [ "$(state_get DOCK_ADDED)" = 1 ] && pdock=1
  install_apps 0 "$perf" "$pdock" || die "Die Start-Apps konnten nicht erneuert werden."
  state_set INSTALLED_VERSION "$WOWMAC_VERSION"
  status DONE 100 "Reparatur abgeschlossen (Version $WOWMAC_VERSION). Beim nächsten Start fragt macOS eventuell noch einmal, ob die Start-App UTM steuern darf – bitte erlauben." ""
  log "== Reparatur fertig"
}
