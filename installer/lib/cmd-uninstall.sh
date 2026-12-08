#!/bin/bash
# cmd-uninstall.sh – "wowmac.sh uninstall": alles sauber entfernen; der Spielordner bleibt unberührt.
# Wird von lib/common.sh geladen.

# shellcheck disable=SC2034   # GUI, TOTAL_STEPS, CUR_STEP, VM_NAME, APP_NAME gehören den anderen Modulen
do_uninstall() {
  local RM_UTM=0 RESTORE=0
  while [ $# -gt 0 ]; do
    case $1 in --remove-utm) RM_UTM=1;; --restore-config) RESTORE=1;; --gui) GUI=1;; *) echo "Unbekannte Option: $1"; exit 2;; esac; shift
  done
  start_logging uninstall; take_lock
  TOTAL_STEPS=5
  VM_NAME=$(state_get VM_NAME); APP_NAME=$(state_get APP_NAME)
  local VM_ID UTM_APP; VM_ID=$(state_get VM_ID); UTM_APP=$(find_utm)

  CUR_STEP=1; status RUN 5 "VM beenden und löschen" ""; log "== VM"
  [ -n "$VM_NAME" ] && [ -n "$UTM_APP" ] && utm_ensure
  if [ -n "$VM_NAME" ] && [ -n "$UTM_APP" ] && vm_exists "$VM_NAME"; then
    local id; id=$(vm_id "$VM_NAME")
    if [ -n "$VM_ID" ] && [ "$id" = "$VM_ID" ]; then
      vm_poweroff "$VM_NAME" || log "   VM ließ sich nicht sauber beenden – wird hart gestoppt"
      if vm_delete "$VM_NAME"; then log "   VM $VM_NAME gelöscht"; else die "Die VM konnte nicht gelöscht werden."; fi
    else
      log "   VM \"$VM_NAME\" gehört nicht zu dieser Installation – bleibt unangetastet"
    fi
  else
    log "   keine VM zu löschen"
  fi

  status RUN 30 "Apps und Dock-Eintrag entfernen" ""; log "== Apps"
  local app un; app=$(state_get STARTER_APP); un=$(state_get UNINSTALLER_APP)
  if [ -n "$app" ] && [ -e "$app" ] && is_our_app "$app" "$STARTER_ID"; then dock_remove "$app"; to_trash "$app"; log "   $app -> Papierkorb"; fi
  local papp; papp=$(state_get PERF_APP)
  if [ -n "$papp" ] && [ -e "$papp" ] && is_our_app "$papp" "$STARTER_ID.leistung"; then dock_remove "$papp"; to_trash "$papp"; log "   $papp -> Papierkorb"; fi
  tccutil reset All "$STARTER_ID.leistung" >/dev/null 2>&1
  tccutil reset All "$STARTER_ID" >/dev/null 2>&1; tccutil reset All "$UNINSTALLER_ID" >/dev/null 2>&1

  status RUN 50 "UTM-Einstellungen zurücksetzen" ""; log "== UTM-Einstellungen"
  utm_prefs_restore

  if [ "$RM_UTM" = 1 ]; then
    status RUN 65 "UTM entfernen" ""; log "== UTM"
    if [ -z "$UTM_APP" ]; then log "   UTM nicht gefunden"
    elif [ "$(state_get UTM_INSTALLED_BY_US)" != 1 ]; then log "   UTM war schon vor der Installation da – bleibt"
    else
      local cnt; cnt=$(utm_osa 'return count of virtual machines' 2>/dev/null || echo 1)
      if [ "$cnt" != 0 ]; then log "   In UTM sind noch $cnt andere VMs – UTM bleibt"
      else utm_quit; to_trash "$UTM_APP" && log "   UTM -> Papierkorb"; fi
    fi
  fi

  if [ "$RESTORE" = 1 ]; then
    status RUN 80 "WoW-Einstellungen zurücksetzen" ""; log "== Config.wtf"
    local bk WOW; bk=$(state_get CONFIG_BACKUP); WOW=$(state_get WOW_DIR)
    if [ -n "$bk" ] && [ -f "$bk" ] && [ -f "$WOW/WTF/Config.wtf" ]; then
      cp -p "$WOW/WTF/Config.wtf" "$WOW/WTF/Config.wtf.vor-deinstallation" && cp -p "$bk" "$WOW/WTF/Config.wtf" && log "   Config.wtf zurückgesetzt (aktuelle Fassung: Config.wtf.vor-deinstallation)"
    else log "   keine Sicherung gefunden"; fi
  fi

  status RUN 90 "Hilfsdateien entfernen" ""; log "== Hilfsdateien"
  rm -rf "$CACHE"
  [ -n "$un" ] && [ -e "$un" ] && is_our_app "$un" "$UNINSTALLER_ID" && to_trash "$un"
  local ia="$APPS_DIR/WoW-Mac Installer.app"
  if [ -e "$ia" ] && is_our_app "$ia" "$INSTALLER_ID"; then to_trash "$ia" && log "   Installer-App -> Papierkorb"; fi
  local keep="$LOGDIR"
  rm -rf "$SUPPORT/app" "$SUPPORT/build" "$SUPPORT/seed" "$SUPPORT/wow-icon.png" "$SUPPORT/wow.icns" \
         "$SUPPORT/icon-start.icns" "$SUPPORT/icon-leistung.icns" "$STATE"
  log "== FERTIG. Der Spielordner wurde nicht verändert. Protokolle bleiben in $keep"
  status DONE 100 "Deinstallation abgeschlossen" "Der Spielordner wurde nicht verändert."
}
