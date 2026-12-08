#!/bin/bash
# utm.sh – UTM und die VM: finden, starten, per AppleScript steuern, Einstellungen setzen.
# Wird von lib/common.sh geladen. Argumente gehen immer über argv an osascript (keine Probleme mit
# Leer- oder Sonderzeichen). Kurze AppleScript-Variablennamen kollidieren mit Wörterbuchbegriffen
# ("set st to status of …" scheitert) – deshalb vmStatus, vmName usw.

find_utm() {
  local p
  p=$(state_get UTM_APP); [ -n "$p" ] && [ -d "$p" ] && { echo "$p"; return; }
  for p in /Applications/UTM.app "$APPS_DIR/UTM.app"; do [ -d "$p" ] && { echo "$p"; return; }; done
  mdfind "kMDItemCFBundleIdentifier == '$UTM_BUNDLE_ID'" 2>/dev/null | grep -v '^/Volumes/' | head -1
}
utm_version() { defaults read "$1/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null; }
utm_running() { pgrep -x UTM >/dev/null 2>&1; }

# utm_osa SKRIPT [ARG...]  – SKRIPT ist der Rumpf von "on run argv", schon innerhalb von "tell UTM"
utm_osa() {
  local body=$1; shift
  osascript - "$@" <<OSA
on run argv
  tell application id "$UTM_BUNDLE_ID"
$body
  end tell
end run
OSA
}

utm_started_vms() {   # Anzahl laufender VMs (nur wenn UTM läuft, sonst 0)
  utm_running || { echo 0; return; }
  utm_osa 'set n to 0
repeat with v in virtual machines
  if status of v is not stopped then set n to n + 1
end repeat
return n' 2>/dev/null || echo 0
}
utm_ensure() {   # UTM starten (falls nötig) und nach dem Start kurz warten – direkt nach dem Start ist UTM empfindlich
  utm_running && return 0
  open -g -a "$(find_utm)" 2>/dev/null || open -g -b "$UTM_BUNDLE_ID" 2>/dev/null
  for _ in $(seq 1 40); do utm_running && break; sleep 1; done
  sleep 6
  utm_running
}
utm_quit() {
  utm_running || return 0
  osascript -e "tell application id \"$UTM_BUNDLE_ID\" to quit" >/dev/null 2>&1
  for _ in $(seq 1 30); do utm_running || return 0; sleep 1; done
  return 1
}

vm_exists() { [ "$(utm_osa 'if exists virtual machine named (item 1 of argv) then return "ja"
return "nein"' "$1" 2>/dev/null)" = "ja" ]; }
vm_status() { utm_osa 'return (status of virtual machine named (item 1 of argv)) as text' "$1" 2>/dev/null; }
vm_id()     { utm_osa 'return id of virtual machine named (item 1 of argv)' "$1" 2>/dev/null; }
vm_agent_ok() { utm_osa 'with timeout of 15 seconds
  query ip of virtual machine named (item 1 of argv)
end timeout
return "ok"' "$1" >/dev/null 2>&1; }
vm_delete() { utm_osa 'delete virtual machine named (item 1 of argv)
return "ok"' "$1" >/dev/null 2>&1; }
vm_snapshot() { utm_osa 'create snapshot virtual machine named (item 1 of argv) named (item 2 of argv)
return "ok"' "$1" "$2" >/dev/null 2>&1; }

create_vm() {   # NAME PLATTE SEED WOW-ORDNER RAM KERNE -> gibt die VM-ID aus
  osascript - "$@" <<'OSA'
on run argv
  set vmName to item 1 of argv
  set diskF to POSIX file (item 2 of argv)
  set seedF to POSIX file (item 3 of argv)
  set wowF to POSIX file (item 4 of argv)
  set ramMB to (item 5 of argv) as integer
  set nCpu to (item 6 of argv) as integer
  tell application id "com.utmapp.UTM"
    set vm to make new virtual machine with properties {backend:qemu, configuration:{name:vmName, architecture:"aarch64", memory:ramMB, cpu cores:nCpu, hypervisor:true, uefi:true, directory share mode:VirtFS, drives:{{interface:VirtIO, source:diskF}, {removable:true, source:seedF}}, displays:{{hardware:"virtio-gpu-gl-pci", dynamic resolution:true}}, qemu additional arguments:{{argument string:"-audiodev coreaudio,id=wowsnd"}, {argument string:"-device intel-hda"}, {argument string:"-device hda-output,audiodev=wowsnd"}, {argument string:"-spice gl=core"}}}}
    update registry of vm with {wowF}
    return id of vm
  end tell
end run
OSA
}

vm_share() {   # VM ORDNER – Spielordner (neu) als VirtFS-Freigabe eintragen; UTM merkt sich die Freigabe als Lesezeichen
  osascript - "$1" "$2" <<'OSA' >/dev/null 2>&1
on run argv
  set wowF to POSIX file (item 2 of argv)
  tell application id "com.utmapp.UTM"
    update registry of virtual machine named (item 1 of argv) with {wowF}
  end tell
end run
OSA
}

# Spielordner einer laufenden VM: der Pfad der VirtFS-Freigabe steht in der QEMU-Befehlszeile
# (-fsdev local,id=…,path=/…,security_model=…). Argument nur für die Prüfungen (Befehlszeile statt ps).
# Leer, wenn die VM nicht läuft oder keine Freigabe hat – dann bleibt der Ordner unbekannt, nie geraten.
vm_shared_dir() {   # [BEFEHLSZEILE]
  local cmd=${1:-}
  [ -n "$cmd" ] || cmd=$(ps -axo command 2>/dev/null | grep -m1 -- '-fsdev ')
  # erste Freigabe: Text nach dem ersten " -fsdev ", darin path=… bis zum nächsten Komma (Leerzeichen erlaubt)
  printf '%s\n' "$cmd" | awk -F' -fsdev ' 'NF > 1 { s = $2; if (s !~ /path=/) exit; sub(/.*path=/, "", s); sub(/,.*/, "", s); print s; exit }'
}

# Prüft am laufenden QEMU-Prozess, ob UTM wirklich Apple Core OpenGL nutzt (gl=core statt gl=es)
check_renderer() {
  local gl; gl=$(pgrep -fl spice 2>/dev/null | grep -o 'gl=[a-z]*' | sort -u | tr '\n' ' ')
  log "   QEMU-Grafik: ${gl:-unbekannt}"
  case "$gl" in *gl=es*) log "   WARNUNG: UTM nutzt nicht Apple Core OpenGL – die Einstellung greift erst nach einem Neustart von UTM";; esac
}

# Text der Dialoge, die UTM gerade zeigt (z. B. der QEMU-Fehler beim Start). Braucht die Berechtigung für
# UI-Skripte (Bedienungshilfen); fehlt sie, kommt nichts zurück – dann entscheidet der VM-Status allein.
utm_dialog_text() {
  osascript - 2>/dev/null <<'OSA' | tr '\n' ' '
with timeout of 8 seconds
  tell application "System Events"
    if not (exists process "UTM") then return ""
    set t to ""
    repeat with w in windows of process "UTM"
      try
        repeat with e in (entire contents of w)
          try
            if class of e is static text then set t to t & (value of e) & " | "
          end try
        end repeat
      end try
    end repeat
    return t
  end tell
end timeout
OSA
}

FOLDER_ACCESS_HELP="UTM darf nicht mehr auf deinen WoW-Ordner zugreifen, deshalb startet die VM nicht (QEMU: „Operation not permitted“ – passiert gern nach einem macOS-Update). So holst du den Zugriff zurück: UTM öffnen, die VM auswählen (sie muss gestoppt sein), auf „Edit“ gehen, links „Sharing“ wählen und bei „Path“ auf „Browse…“ denselben Ordner noch einmal auswählen, dann „Save“. Danach UTM beenden und erneut reparieren. Hinweis: „Festplattenvollzugriff“ in den Systemeinstellungen hilft hier NICHT – UTM aus dem App Store erreicht einen Ordner nur über die Auswahl im Dateidialog."

vm_start() {   # VM – startet die VM; ein zweiter Versuch, falls UTM dabei abstürzt (Fehler -609)
  local vm=$1 err="" try st dlg
  for try in 1 2; do
    utm_ensure || die "UTM lässt sich nicht starten."
    case "$(vm_status "$vm")" in started|starting) return 0;; esac
    err=$(utm_osa 'start virtual machine named (item 1 of argv)' "$vm" 2>&1 >/dev/null) && return 0
    log "   Start-Versuch $try: $err"
    # -1712 ein zweites Mal zu versuchen kostet nur weitere zwei Minuten Zeitüberschreitung.
    case "$err" in *-1712*|*"AppleEvent timed out"*) break;; esac
    case "$err" in *-609*|*"Connection is invalid"*|*-1708*) sleep 5; continue;; esac
    break
  done
  # Fehlerbilder, die je eine Stunde gekostet haben, bekommen Klartext statt QEMU-Rohzeile.
  case "$err" in
    *"Operation not permitted"*|*"virtio-9p"*|*fsdev*) die "$FOLDER_ACCESS_HELP";;
    *-1712*|*"AppleEvent timed out"*)
      # Am 08.12. lief der Startbefehl in die Zeitüberschreitung, weil UTM den QEMU-Fehler als Dialog zeigte
      # (verlorener Ordnerzugriff) und der Steuerbefehl so lange wartete. Erst den Dialog lesen (wenn UI-Skripte
      # erlaubt sind), dann den Zustand: steht die VM danach auf "stopped", hat UTM den Start abgelehnt.
      dlg=$(utm_dialog_text); st=$(vm_status "$vm")
      [ -n "$dlg" ] && log "   UTM zeigt: $(printf '%s' "$dlg" | cut -c1-300)"
      case "$dlg" in *"Operation not permitted"*|*fsdev*|*virtfs*) die "$FOLDER_ACCESS_HELP";; esac
      case "$st" in
        started|starting) return 0;;
        stopped) die "UTM hat den Start der VM abgelehnt und zeigt den Grund in seinem Fenster. Häufigste Ursache: $FOLDER_ACCESS_HELP";;
      esac
      die "UTM antwortet nicht auf Steuerbefehle. Das passiert meist, wenn in UTM ein Fenster oder eine Rückfrage offen ist – oder wenn die VM bereits läuft. Bitte UTM ganz beenden (Cmd-Q), die VM NICHT selbst starten und dann erneut reparieren; der Installer startet beides selbst.";;
  esac
  die "Die VM startet nicht: $(printf '%s' "$err" | sed 's/.*QEMU error: //' | cut -c1-300)"
}

vm_poweroff() {   # VM – sauber herunterfahren, notfalls hart stoppen
  local vm=$1
  [ "$(vm_status "$vm")" = stopped ] && return 0
  guest_exec "$vm" /usr/bin/systemctl poweroff || utm_osa 'stop virtual machine named (item 1 of argv) by request' "$vm" >/dev/null 2>&1
  for _ in $(seq 1 90); do [ "$(vm_status "$vm")" = stopped ] && return 0; sleep 2; done
  utm_osa 'stop virtual machine named (item 1 of argv) by force' "$vm" >/dev/null 2>&1
  for _ in $(seq 1 15); do [ "$(vm_status "$vm")" = stopped ] && return 0; sleep 2; done
  return 1
}

vm_wait_agent() {   # VM – wartet, bis der Gastagent antwortet (0) oder die Zeit um ist (1)
  for _ in $(seq 1 "$AGENT_WAIT_TRIES"); do vm_agent_ok "$1" && return 0; sleep 2; done; return 1
}

# ---- UTM-Einstellungen (Renderer, Maus automatisch fangen) ----
# macOS schützt die Daten anderer Apps: ist die Datei nicht lesbar oder nicht setzbar, merkt sich der
# Installer das (UTM_PREFS_MANUAL=1) und zeigt am Ende einen Hinweis statt stumm zu scheitern.
utm_prefs_apply() {
  local kv k typ want cur needw=0 readable=1 okw=1
  if [ -e "$UTM_PREFS.plist" ] && ! cat "$UTM_PREFS.plist" >/dev/null 2>&1; then readable=0; fi
  for kv in $UTM_PREF_KEYS; do
    k=${kv%%:*}; want=${kv##*:}
    if [ "$readable" = 1 ]; then cur=$(defaults read "$UTM_PREFS" "$k" 2>/dev/null) || cur="__unset__"; else cur="__unknown__"; fi
    [ -n "$(state_get "PREV_$k")" ] || state_set "PREV_$k" "$cur"
    [ "$cur" = "$want" ] || needw=1
  done
  if [ "$needw" = 1 ] && [ "$readable" = 0 ]; then
    for kv in $UTM_PREF_KEYS; do state_set "PREV_${kv%%:*}" "__unknown__"; done
    log "   UTM-Einstellungen nicht lesbar (macOS-Schutz für App-Daten) – Hinweis folgt am Ende"
    state_set UTM_PREFS_MANUAL 1
    needw=0
  fi
  if [ "$needw" = 1 ]; then
    if [ "$(utm_started_vms)" = 0 ]; then utm_quit; sleep 3; else log "   UTM läuft mit VMs – Einstellungen gelten für neu gestartete VMs"; fi
    for kv in $UTM_PREF_KEYS; do
      k=${kv%%:*}; typ=${kv#*:}; typ=${typ%%:*}; want=${kv##*:}
      if [ "$typ" = int ]; then defaults write "$UTM_PREFS" "$k" -int "$want" 2>/dev/null; else defaults write "$UTM_PREFS" "$k" -bool true 2>/dev/null; fi
      [ "$(defaults read "$UTM_PREFS" "$k" 2>/dev/null)" = "$want" ] || okw=0
    done
    if [ "$okw" = 1 ]; then state_set UTM_PREFS_MANUAL 0
    else
      for kv in $UTM_PREF_KEYS; do state_set "PREV_${kv%%:*}" "__unknown__"; done
      # Dann setzt die VM den Renderer selbst (-spice gl=core), und der Nutzer schaltet das
      # automatische Fangen der Maus einmal in UTM ein (Hinweis am Ende).
      log "   UTM-Einstellungen nicht direkt setzbar (macOS-Schutz für App-Daten) – Hinweis folgt am Ende"
      state_set UTM_PREFS_MANUAL 1
    fi
  fi
  log "   Renderer=$(defaults read "$UTM_PREFS" QEMURendererBackend 2>/dev/null) Vollbild-Fangen=$(defaults read "$UTM_PREFS" FullScreenAutoCapture 2>/dev/null) Fokus-Fangen=$(defaults read "$UTM_PREFS" WindowFocusAutoCapture 2>/dev/null)"
}

utm_prefs_restore() {   # beim Deinstallieren: die vorherigen Werte zurück
  local kv k prev
  for kv in $UTM_PREF_KEYS; do
    k=${kv%%:*}; prev=$(state_get "PREV_$k")
    case "$prev" in
      ""|__unknown__) ;;
      __unset__) defaults delete "$UTM_PREFS" "$k" 2>/dev/null; log "   $k entfernt";;
      *) if [ "$k" = QEMURendererBackend ]; then defaults write "$UTM_PREFS" "$k" -int "$prev"
         else defaults write "$UTM_PREFS" "$k" -bool "$([ "$prev" = 1 ] && echo true || echo false)"; fi
         log "   $k wieder $prev";;
    esac
  done
}
