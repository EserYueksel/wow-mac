#!/bin/bash
# cmd-install.sh – "wowmac.sh install": einrichten, wiederholbar, setzt nach Abbruch fort.
# Wird von lib/common.sh geladen. Die zehn Schritte sind nummeriert; der Fortschritt (logging.sh)
# gewichtet sie nach Dauer, Schritt 8 (Einrichtung in der VM) dauert am längsten.

# shellcheck disable=SC2034   # GUI, CUR_STEP, CUR_TEXT, VM_NAME, APP_NAME gehören den anderen Modulen
do_install() {
  local WOW="" MOVE_TO="" DOCK=1 UPDATE_UTM=0 DISK_GB=64 VM_SET=0 FRESH=0 PERF=0
  VM_NAME=$(state_get VM_NAME); APP_NAME=$(state_get APP_NAME)
  while [ $# -gt 0 ]; do
    case $1 in
      --wow-dir) WOW=$2; shift;; --move-to) MOVE_TO=$2; shift;; --app-name) APP_NAME=$2; shift;;
      --vm-name) VM_NAME=$2; VM_SET=1; shift;; --disk-gb) DISK_GB=$2; shift;; --no-dock) DOCK=0;;
      --update-utm) UPDATE_UTM=1;; --gui) GUI=1;; --fresh) FRESH=1;; --perf-app) PERF=1;;   # GUI liest logging.sh
      *) echo "Unbekannte Option: $1"; exit 2;;
    esac; shift
  done
  local VM_EXPLICIT=$VM_SET
  [ -n "$(state_get VM_NAME)" ] && VM_EXPLICIT=1
  [ -n "$VM_NAME" ] || VM_NAME="WoW-Linux"
  [ -n "$APP_NAME" ] || APP_NAME="WoW 3.3.5a"
  [ -n "$WOW" ] || WOW=$(state_get WOW_DIR)
  start_logging install
  take_lock
  status RUN 0 "Start" ""

  # ---------------------------------------------------------------- 1
  step 1 "Voraussetzungen prüfen"
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || die "Dieser Mac hat keinen Apple-Chip (M1 oder neuer). Der Weg über Linux und FEX funktioniert nur dort."
  local major; major=$(sw_vers -productVersion | cut -d. -f1)
  [ "$major" -ge 13 ] || die "macOS $(sw_vers -productVersion) ist zu alt. Nötig ist macOS 13 oder neuer."
  valid_name "$VM_NAME" || die "Ungültiger VM-Name: $VM_NAME"
  valid_name "$APP_NAME" || die "Ungültiger App-Name: $APP_NAME (erlaubt: Buchstaben, Ziffern, Leerzeichen, . _ -)"
  local free; free=$(df -k "$HOME" | awk 'NR==2{print int($4/1048576)}')
  [ "$(state_get VM_ID)" ] || [ "$free" -ge 20 ] || die "Zu wenig freier Speicher: $free GB frei, nötig sind mindestens 20 GB."
  curl -sSfI -m 15 https://github.com >/dev/null 2>&1 || die "Keine Internetverbindung (github.com nicht erreichbar)."
  local ram_total cpus RAM_MB NCPU
  ram_total=$(( $(sysctl -n hw.memsize) / 1048576 )); cpus=$(sysctl -n hw.ncpu)
  RAM_MB=$(vm_ram_mb "$ram_total"); NCPU=$(vm_cpus "$cpus")
  log "   RAM für die VM: $RAM_MB MB, Kerne: $NCPU, frei: $free GB"

  # ---------------------------------------------------------------- 2
  step 2 "WoW-Ordner prüfen"
  [ -n "$WOW" ] || die "Kein WoW-Ordner angegeben."
  WOW=$(cd "$WOW" 2>/dev/null && pwd -P) || die "WoW-Ordner nicht gefunden."
  local msg; msg=$(check_wow "$WOW") || die "$msg"
  if [ -n "$MOVE_TO" ]; then
    local dest; MOVE_TO=$(cd "$MOVE_TO" 2>/dev/null && pwd -P) || die "Zielordner nicht gefunden."
    dest="$MOVE_TO/$(basename "$WOW")"
    if [ "$dest" != "$WOW" ]; then
      [ -e "$dest" ] && die "Am Ziel gibt es schon einen Ordner $(basename "$WOW")."
      if [ "$(stat -f %d "$WOW")" = "$(stat -f %d "$MOVE_TO")" ]; then
        detail "Verschiebe den WoW-Ordner nach $MOVE_TO"
        mv "$WOW" "$dest" || die "Verschieben fehlgeschlagen."
      else
        local need have
        need=$(du -sk "$WOW" | awk '{print int($1/1048576)+1}'); have=$(df -k "$MOVE_TO" | awk 'NR==2{print int($4/1048576)}')
        [ "$have" -gt "$need" ] || die "Am Ziel ist zu wenig Platz ($have GB frei, nötig $need GB)."
        detail "Kopiere den WoW-Ordner auf das andere Laufwerk ($need GB) – das dauert"
        ditto "$WOW" "$dest" || die "Kopieren fehlgeschlagen."
        [ "$(find "$dest" -type f | wc -l)" -eq "$(find "$WOW" -type f | wc -l)" ] || die "Kopie unvollständig – der Originalordner bleibt unverändert."
        log "   Kopie vollständig. Der Originalordner bleibt liegen und kann von Hand gelöscht werden: $WOW"
        state_set OLD_WOW_DIR "$WOW"
      fi
      WOW=$dest
    fi
  fi
  case "$(fs_type "$WOW")" in apfs|hfs|"") ;; *) log "   WARNUNG: Dateisystem $(fs_type "$WOW") – empfohlen ist APFS." ;; esac
  if [ -f "$WOW/WTF/Config.wtf" ] && [ -z "$(state_get CONFIG_BACKUP)" ]; then
    cp -p "$WOW/WTF/Config.wtf" "$WOW/WTF/Config.wtf.vor-wowmac" && state_set CONFIG_BACKUP "$WOW/WTF/Config.wtf.vor-wowmac"
  fi
  state_set WOW_DIR "$WOW"; state_set APP_NAME "$APP_NAME"
  log "   WoW-Ordner: $WOW"

  # ---------------------------------------------------------------- 3
  step 3 "UTM prüfen bzw. installieren"
  local UTM_APP ver
  UTM_APP=$(find_utm); ver=""; [ -n "$UTM_APP" ] && ver=$(utm_version "$UTM_APP")
  if [ -n "$UTM_APP" ] && ver_ge "$ver" "$UTM_MIN_VERSION"; then
    log "   UTM $ver vorhanden: $UTM_APP"
  else
    if [ -n "$UTM_APP" ] && [ "$UPDATE_UTM" != 1 ]; then die "UTM $ver ist zu alt (nötig: $UTM_MIN_VERSION oder neuer). Bitte UTM aktualisieren und den Installer erneut starten."; fi
    [ "$(utm_started_vms)" = 0 ] || die "In UTM laufen noch VMs. Bitte diese beenden und den Installer erneut starten."
    utm_quit
    local D="$CACHE/UTM-$UTM_VERSION.dmg" MNT TARGET
    download_verified "$UTM_URL" "$D" "$UTM_SHA256" "UTM $UTM_VERSION" 300 || die "UTM konnte nicht geladen werden (github.com)."
    MNT=$(mktemp -d /tmp/wowmac-utm.XXXXXX)
    hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$MNT" "$D" >/dev/null || die "UTM-Abbild lässt sich nicht öffnen."
    if ! codesign --verify --deep --strict "$MNT/UTM.app" 2>/dev/null || ! codesign -dv "$MNT/UTM.app" 2>&1 | grep -q "TeamIdentifier=$UTM_TEAM_ID"; then
      hdiutil detach "$MNT" -quiet; die "Die Signatur von UTM stimmt nicht – Abbruch."
    fi
    TARGET=/Applications; [ -w /Applications ] || TARGET="$APPS_DIR"; mkdir -p "$TARGET"
    [ -n "$UTM_APP" ] && to_trash "$UTM_APP"
    ditto "$MNT/UTM.app" "$TARGET/UTM.app" || { hdiutil detach "$MNT" -quiet; die "UTM konnte nicht nach $TARGET kopiert werden."; }
    hdiutil detach "$MNT" -quiet
    UTM_APP="$TARGET/UTM.app"
    "$LSREGISTER" -f "$UTM_APP" 2>/dev/null
    [ -z "$(state_get UTM_INSTALLED_BY_US)" ] && state_set UTM_INSTALLED_BY_US 1
    log "   UTM $UTM_VERSION installiert: $UTM_APP"
  fi
  [ -z "$(state_get UTM_INSTALLED_BY_US)" ] && state_set UTM_INSTALLED_BY_US 0
  state_set UTM_APP "$UTM_APP"

  # ---------------------------------------------------------------- 4
  step 4 "UTM einstellen (Grafik: Apple Core OpenGL, Maus automatisch fangen)"
  if [ ! -d "$HOME/Library/Containers/$UTM_BUNDLE_ID" ]; then
    detail "UTM wird einmal gestartet (legt seine Einstellungen an)"
    open -g -a "$UTM_APP"; for _ in $(seq 1 30); do utm_running && break; sleep 1; done; sleep 4
  fi
  utm_prefs_apply

  utm_ensure || die "UTM lässt sich nicht starten."
  local VM_ID; VM_ID=$(state_get VM_ID)
  if [ -n "$VM_ID" ] && vm_exists "$VM_NAME" && [ "$(state_get PROVISION_DONE)" != 1 ] && \
     { [ "$FRESH" = 1 ] || [ ! -f "$(state_get SEED_ISO)" ]; }; then
    # Noch nicht fertig eingerichtete VM neu anlegen (auf Wunsch oder weil ihre Startdaten fehlen)
    log "   VM $VM_NAME ist unvollständig – wird neu angelegt"
    vm_poweroff "$VM_NAME"
    vm_delete "$VM_NAME" || die "Die unvollständige VM $VM_NAME ließ sich nicht entfernen."
    state_set VM_ID ""; VM_ID=""
  fi
  if [ -n "$VM_ID" ] && vm_exists "$VM_NAME"; then
    log "   VM $VM_NAME gibt es schon (aus einem früheren Lauf) – setze fort"
  else
    if vm_exists "$VM_NAME"; then
      [ "$VM_EXPLICIT" = 1 ] && die "In UTM gibt es schon eine VM namens \"$VM_NAME\", die nicht von diesem Installer stammt. Bitte einen anderen Namen wählen."
      local base=$VM_NAME n=2
      while vm_exists "$base-$n"; do n=$((n+1)); done
      VM_NAME="$base-$n"
      log "   Den Namen $base gibt es in UTM schon – die neue VM heißt $VM_NAME"
    fi
    VM_ID=""
    # ---------------------------------------------------------------- 5
    step 5 "Ubuntu-Abbild laden und prüfen"
    local IMG="$CACHE/$UBU_IMG"
    if ! download_verified "$UBU_REL/$UBU_IMG" "$IMG" "$UBU_SHA256" "Ubuntu 26.04" 900; then
      log "   feste Version nicht ladbar – versuche die aktuelle Version"
      local sums sha2
      sums=$(curl -fsSL --retry 3 "$UBU_FALLBACK/SHA256SUMS") || die "Ubuntu-Abbild nicht erreichbar (cloud-images.ubuntu.com)."
      sha2=$(printf '%s\n' "$sums" | awk -v f="$UBU_IMG" '$2==f || $2=="*"f {print $1; exit}')
      [ ${#sha2} -eq 64 ] || die "Prüfsumme für das Ubuntu-Abbild nicht gefunden."
      IMG="$CACHE/aktuell-$UBU_IMG"
      download_verified "$UBU_FALLBACK/$UBU_IMG" "$IMG" "$sha2" "Ubuntu 26.04 (aktuell)" 900 || die "Ubuntu-Abbild konnte nicht geladen werden."
    fi

    # ---------------------------------------------------------------- 6
    step 6 "VM-Platte und Startdaten vorbereiten"
    local B="$SUPPORT/build"
    rm -rf "$B"; mkdir -p "$B/seed"
    cp -c "$IMG" "$B/wow-linux.qcow2" 2>/dev/null || cp "$IMG" "$B/wow-linux.qcow2" || die "Kopieren des Abbilds fehlgeschlagen."
    bash "$HERE/lib/qcow2-grow.sh" "$B/wow-linux.qcow2" "$DISK_GB" || die "VM-Platte konnte nicht vergrößert werden."
    detect_locale
    log "   Tastatur: $KBD_NAME -> $XKB_L/$XKB_V (Wine $WINE_KBD), Sprache $LOCALE, Zeitzone $TZ_NAME"
    render_user_data "$HERE/guest/user-data.tpl" "$B/seed/user-data" "$HERE/guest" || die "Startdaten (user-data) konnten nicht erzeugt werden."
    printf 'instance-id: wowmac-%s\nlocal-hostname: wow-linux\n' "$(date +%Y%m%d%H%M%S)" > "$B/seed/meta-data"
    # UTM kopiert Wechsellaufwerke nicht in die VM, sondern verweist nur darauf -> dauerhaft ablegen
    local SEED="$SUPPORT/seed/$VM_NAME.iso"
    mkdir -p "$SUPPORT/seed"
    make_seed_iso "$B/seed" "$SEED" || die "Startdaten (seed.iso) konnten nicht erstellt werden."
    state_set SEED_ISO "$SEED"

    # ---------------------------------------------------------------- 7
    step 7 "VM in UTM anlegen und starten"
    VM_ID=$(create_vm "$VM_NAME" "$B/wow-linux.qcow2" "$SEED" "$WOW" "$RAM_MB" "$NCPU" 2>&1) \
      || die "Die VM konnte in UTM nicht angelegt werden: $VM_ID"
    case "$VM_ID" in *-*-*-*-*) ;; *) die "Unerwartete Antwort von UTM: $VM_ID";; esac
    state_set VM_NAME "$VM_NAME"; state_set VM_ID "$VM_ID"; state_set PROVISION_DONE ""
    log "   VM angelegt: $VM_NAME ($VM_ID)"
    rm -rf "$B"
  fi

  if [ "$(state_get PROVISION_DONE)" != 1 ]; then
    [ "$(vm_status "$VM_NAME")" = stopped ] && { vm_share "$VM_NAME" "$WOW" || log "   WARNUNG: Freigabe des Spielordners ließ sich nicht erneuern"; }
    vm_start "$VM_NAME" || exit 1
    # ---------------------------------------------------------------- 8
    step 8 "Linux, Wine und FEX einrichten (dauert 15–30 Minuten)"
    local before=""
    if [ -n "$(state_get PROV_FAIL_STARTS)" ]; then
      detail "Letzter Versuch brach in der VM ab – Einrichtung wird wiederholt"
      vm_wait_agent "$VM_NAME"
      before=$(guest_read "$VM_NAME" /var/lib/wow-mac/status | grep -c '^START|')
      guest_exec "$VM_NAME" /usr/local/sbin/wow-provision || die "Einrichtung konnte nicht neu gestartet werden (Gastagent)."
    fi
    sleep 20; check_renderer
    wait_provision "$before" || exit 1
    state_set PROV_FAIL_STARTS ""
    state_set PROVISION_DONE 1
    # ---------------------------------------------------------------- 9
    step 9 "VM abschließen"
    guest_fetch "$VM_NAME" /var/lib/wow-mac/wow-icon.png "$SUPPORT/wow-icon.png" && log "   Programmsymbol aus Wow.exe übernommen"
    vm_poweroff "$VM_NAME"
    if vm_snapshot "$VM_NAME" "Frisch installiert"; then log "   UTM-Snapshot \"Frisch installiert\" angelegt"
    else log "   (kein Snapshot – UTM-Version unterstützt das per Skript nicht)"; fi
  fi

  # ---------------------------------------------------------------- 10
  step 10 "Start-App und Deinstallation anlegen"
  install_apps "$DOCK" "$PERF" || die "Die Apps konnten nicht angelegt werden."
  state_set INSTALL_DONE 1
  state_set INSTALLED_VERSION "$WOWMAC_VERSION"
  log "== FERTIG. Start: $APPS_DIR/$APP_NAME.app"
  status DONE 100 "Fertig" "$APPS_DIR/$APP_NAME.app"
}

# ---- VM-Ausstattung aus dem Mac ableiten (rein rechnerisch, prüfbar) ----
vm_ram_mb() {   # GESAMT-RAM-MB -> die Hälfte, mindestens 4096, höchstens 8192
  local r=$(( $1 / 2 )); [ $r -gt 8192 ] && r=8192; [ $r -lt 4096 ] && r=4096; echo $r
}
vm_cpus() {     # KERNE-DES-MACS -> alle bis auf zwei, mindestens 2, höchstens 6
  local c=$(( $1 - 2 )); [ $c -gt 6 ] && c=6; [ $c -lt 2 ] && c=2; echo $c
}
