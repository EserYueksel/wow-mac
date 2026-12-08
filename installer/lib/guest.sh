#!/bin/bash
# guest.sh – Dateien und Befehle in der VM über den UTM-Gastagenten (qemu-guest-agent), und das
# Warten auf die Einrichtung (wow-provision). Wird von lib/common.sh geladen.
#
# Wichtig: "execute" liefert nur eine Prozess-ID, nie die Ausgabe. Wer ein Ergebnis braucht, lässt
# den Gast eine Datei schreiben und liest sie mit guest_read. UTMs "Stop" ist ein Stromausfall –
# deshalb endet jedes Schreiben im Gast mit sync (siehe guest_put).

# guest_read VM PFAD – Inhalt einer Gastdatei (leer, wenn es sie nicht gibt)
guest_read() { utm_osa 'with timeout of 30 seconds
  set f to open file of virtual machine named (item 1 of argv) at (item 2 of argv) for reading
  return read f
end timeout' "$1" "$2" 2>/dev/null; }

# guest_fetch VM GASTPFAD MACPFAD – kopiert eine (kleine) Gastdatei auf den Mac (Base64, ohne Sandbox-Freigaben)
guest_fetch() {
  local b
  b=$(utm_osa 'with timeout of 60 seconds
  set f to open file of virtual machine named (item 1 of argv) at (item 2 of argv) for reading
  return read f base64 encoding true
end timeout' "$1" "$2" 2>/dev/null) || return 1
  [ -n "$b" ] && printf '%s' "$b" | base64 --decode > "$3" 2>/dev/null && [ -s "$3" ]
}

# guest_exec VM PROGRAMM [ARG...]  – startet ein Programm im Gast (als root), wartet nicht
guest_exec() {
  local vm=$1 prog=$2; shift 2
  utm_osa 'set args to {}
repeat with i from 3 to count of argv
  set end of args to item i of argv
end repeat
execute of virtual machine named (item 1 of argv) at (item 2 of argv) with arguments args
return "ok"' "$vm" "$prog" "$@" >/dev/null 2>&1
}

# guest_sh VM BEFEHLSZEILE [ARG...] – wie guest_exec, aber über /bin/sh -c (Argumente als $1, $2 …)
guest_sh() { local vm=$1 cmd=$2; shift 2; guest_exec "$vm" /bin/sh -c "$cmd" sh "$@"; }

# guest_put VM MACDATEI GASTPFAD – legt eine kleine Datei im Gast ab (root, ausführbar) und prüft sie byte-genau.
# sync ist hier nicht optional: ohne sync überlebt eine gerade geschriebene Datei das Ausschalten nicht –
# sie bleibt mit 0 Bytes zurück, während Zeitstempel und Rechte stimmen. Die Prüfung unten liest sonst
# den Seitencache und meldet Erfolg für etwas, das nie auf der Platte landet.
guest_put() {
  local vm=$1 src=$2 dst=$3 b t
  b=$(base64 < "$src" | tr -d '\n')
  # shellcheck disable=SC2016   # $1/$2 sind für die Shell im Gast bestimmt
  guest_sh "$vm" 'mkdir -p "$(dirname "$2")" && printf "%s" "$1" | base64 -d > "$2.neu" && chmod 755 "$2.neu" && mv -f "$2.neu" "$2" && sync' "$b" "$dst" || return 1
  t=$(mktemp /tmp/wowmac-put.XXXXXX) || return 1
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    sleep 1
    if guest_fetch "$vm" "$dst" "$t" && cmp -s "$t" "$src"; then rm -f "$t"; return 0; fi
  done
  rm -f "$t"; return 1
}

# guest_result VM BEFEHLSZEILE [ARG...] – führt eine Befehlszeile im Gast aus und gibt ihre Ausgabe zurück
# (über eine Ergebnisdatei; wartet bis zu 20 s). Liefert 2, wenn der Gast nicht antwortet.
guest_result() {
  local vm=$1 cmd=$2 f r; shift 2
  f="/run/wowmac-$$-$(date +%s).txt"
  # shellcheck disable=SC2016   # $1 ist für die Shell im Gast bestimmt
  guest_sh "$vm" "{ $cmd ; } > \"\$1.tmp\" 2>&1; printf '\nENDE\n' >> \"\$1.tmp\"; mv -f \"\$1.tmp\" \"\$1\"" "$f" "$@" || return 2
  for _ in $(seq 1 20); do
    sleep 1; r=$(guest_read "$vm" "$f")
    case "$r" in *ENDE)
      printf '%s\n' "$r" | sed '$d'
      # shellcheck disable=SC2016   # $1 ist für die Shell im Gast bestimmt
      guest_sh "$vm" 'rm -f "$1"' "$f"
      return 0;;
    esac
  done
  return 2
}

# guest_wow_running VM – 0 = WoW läuft in der VM, 1 = läuft nicht, 2 = unbekannt (Gastagent antwortet nicht)
guest_wow_running() {
  local r
  r=$(guest_result "$1" 'if pgrep -fi "wow\.exe" >/dev/null; then echo ja; else echo nein; fi') || return 2
  case "$r" in ja*) return 0;; nein*) return 1;; esac
  return 2
}

# guest_versions VM – Versionen der Skripte in der VM ("wow-start=1.4.0 …"); leer, wenn unbekannt
guest_versions() {
  # shellcheck disable=SC2016   # die Schleife läuft in der Shell des Gastes
  guest_result "$1" 'for f in /usr/local/bin/wow-start /usr/local/bin/wow-launch /usr/local/bin/wow-resize /usr/local/sbin/wow-provision; do printf "%s=%s\n" "$(basename "$f")" "$("$f" --version 2>/dev/null || echo "?")"; done' 2>/dev/null
}

# Liest die Statusdatei der Einrichtung: liefert "FERTIG", "FEHLER|…", "SCHRITT|n|tot|text" oder leer
provision_status_line() {   # VM
  guest_read "$1" /var/lib/wow-mac/status | grep -v '^WARNUNG|' | tail -1
}

# Ist der letzte START-Eintrag der Statusdatei aus diesem Lauf (nicht älter als T0 - 120 s)?
# Am 02.12. meldete die Reparatur "abgeschlossen", obwohl die Statuszeilen des Laufs nie auf der
# Platte landeten: gelesen wurde ein FERTIG von drei Wochen zuvor. Im Zweifel (Zeitstempel unlesbar)
# gilt der Lauf als frisch – eine Prüfung, die blockiert, ist schlechter als gar keine.
provision_is_fresh() {   # STATUSTEXT T0
  local laststart lt
  laststart=$(printf '%s\n' "$1" | grep '^START|' | tail -1 | cut -d'|' -f2)
  [ -n "$laststart" ] || return 0
  lt=$(iso_to_epoch "$laststart")
  [ -n "$lt" ] || return 0
  [ "$lt" -ge $(( $2 - 120 )) ]
}

# Wartet auf die Einrichtung im Gast. $1 = Anzahl START-Zeilen, die schon vorher in der Statusdatei standen.
wait_provision() {
  local before=${1:-} t0 el s last n tot txt L done_n tot_p frac starts
  local sig="" sig_prev="" sig_t sig_check plog base_lines lines
  t0=$(date +%s); sig_t=$t0; sig_check=$t0
  # Zeilenzahl der Statusdatei beim Start: Kommt danach eine FEHLER-Zeile, ohne dass eine neue START-Zeile
  # davorsteht (die Einrichtung brach ab, bevor sie START schreiben konnte – am 08.12. an einer fehlenden
  # Umgebungsvariable), muss sie trotzdem gemeldet werden statt 20 Minuten auf Stillstand zu warten.
  base_lines=$(guest_read "$VM_NAME" /var/lib/wow-mac/status | grep -c .)
  # Startwache: Hat sich nach 90 s weder die Statusdatei noch das Protokoll gerührt, ist wow-provision gar
  # nicht angelaufen (z. B. Shell-Abbruch beim Laden, bevor irgendetwas geschrieben wird) – sofort melden,
  # nicht 20 Minuten warten. Nur beim Reparieren (before gesetzt); beim ersten Start bootet Ubuntu noch.
  local plog_base="" start_checked=0
  [ -n "$before" ] && plog_base=$(guest_read "$VM_NAME" /var/log/wow-provision.log | wc -c)
  while :; do
    el=$(( $(date +%s) - t0 ))
    [ $el -gt "$PROVISION_MAX_S" ] && die "Die Einrichtung in der VM dauert ungewöhnlich lange (über 90 Minuten). Bitte Internetverbindung prüfen und den Installer erneut starten – er setzt fort."
    case "$(vm_status "$VM_NAME")" in stopped) die "Die VM wurde während der Einrichtung beendet. Bitte den Installer erneut starten – er setzt fort.";; esac
    # Stillstandswache: bricht wow-provision ab (z. B. an einem fehlenden Wert), kommt keine Statuszeile
    # mehr. Rühren sich 20 Minuten lang weder Statusdatei noch Protokoll, ist Schluss – mit den letzten
    # Zeilen des Protokolls, damit die Ursache sichtbar wird. (Höchstens einmal pro Minute nachsehen.)
    if [ $(( $(date +%s) - sig_check )) -ge 60 ] && vm_agent_ok "$VM_NAME"; then
      sig_check=$(date +%s)
      plog=$(guest_read "$VM_NAME" /var/log/wow-provision.log)
      sig="$(printf '%s' "$plog" | wc -c)"
      if [ "$sig" != "$sig_prev" ]; then sig_prev="$sig"; sig_t=$(date +%s); fi
      if [ $(( $(date +%s) - sig_t )) -gt "$PROVISION_STALL_S" ]; then
        printf '   Protokoll der Einrichtung, letzte Zeilen:\n'
        printf '%s\n' "$plog" | tail -8 | sed 's/^/      /'
        die "Die Einrichtung in der VM rührt sich seit 20 Minuten nicht mehr und ist vermutlich abgebrochen. Letzte Meldung: $(printf '%s' "$plog" | tail -1 | cut -c1-200). Bitte den Installer erneut starten – er wiederholt die Einrichtung."
      fi
    fi
    if vm_agent_ok "$VM_NAME"; then
      s=$(guest_read "$VM_NAME" /var/lib/wow-mac/status)
      starts=$(printf '%s\n' "$s" | grep -c '^START|')
      lines=$(printf '%s\n' "$s" | grep -c .)
      if [ -n "$before" ] && [ "$start_checked" = 0 ] && [ $el -ge 90 ]; then
        start_checked=1
        if [ "$lines" -le "$base_lines" ] && [ "$(guest_read "$VM_NAME" /var/log/wow-provision.log | wc -c)" = "$plog_base" ]; then
          die "Die Einrichtung in der VM ist nicht angelaufen: 90 Sekunden lang weder eine Statuszeile noch ein Protokolleintrag. Bitte „wowmac.sh doctor“ ausführen und die Diagnose ansehen; danach erneut reparieren."
        fi
      fi
      last=$(printf '%s\n' "$s" | tail -1)
      case "$last" in FEHLER*)
        [ "$lines" -gt "$base_lines" ] && die "In der VM: ${last#FEHLER|} (Installer erneut starten – er wiederholt die Einrichtung)";;
      esac
      if [ -n "$s" ] && { [ -z "$before" ] || [ "$starts" -gt "$before" ]; } && provision_is_fresh "$s" "$t0"; then
        last=$(printf '%s\n' "$s" | grep -v '^WARNUNG|' | tail -1)
        case "$last" in
          FERTIG*) detail "Einrichtung in der VM abgeschlossen" 100; return 0;;
          FEHLER*) state_set PROV_FAIL_STARTS "$starts"; die "In der VM: ${last#FEHLER|} (Installer erneut starten – er wiederholt die Einrichtung)";;
          SCHRITT*) n=$(echo "$last" | cut -d'|' -f2); tot=$(echo "$last" | cut -d'|' -f3); txt=$(echo "$last" | cut -d'|' -f4)
                    detail "WoW-Einrichtung $n/$tot: $txt" $(( 60 + 40 * (n - 1) / tot ));;
          *) detail "WoW-Einrichtung startet";;
        esac
      else
        L=$(guest_read "$VM_NAME" /var/log/cloud-init-output.log)
        tot_p=$(printf '%s\n' "$L" | sed -n 's/^\([0-9]*\) upgraded, \([0-9]*\) newly installed.*/\1 \2/p' | awk '{s+=$1+$2} END {print s+0}')
        done_n=$(printf '%s\n' "$L" | grep -c -E '^Setting up |wird eingerichtet')
        if [ "$tot_p" -gt 0 ]; then
          frac=$(( done_n * 100 / tot_p )); [ $frac -gt 100 ] && frac=100
          detail "Ubuntu-Pakete werden installiert: $done_n von $tot_p ($(( el / 60 )) Min.)" $(( 60 * frac / 100 ))
        else
          detail "Ubuntu wird vorbereitet ($(( el / 60 )) Min.)" 2
        fi
      fi
    else
      detail "Ubuntu startet zum ersten Mal ($(( el / 60 )) Min.)" 1
    fi
    sleep 5
  done
}

# ---- Gast-Dateien: eine Liste für cloud-init, Reparatur und Versionsprüfung (GUEST_FILES in constants.sh) ----
guest_files() { printf '%s\n' "$GUEST_FILES"; }   # Zeilen QUELLE:ZIEL

# Erzeugt den write_files-Block für cloud-init (YAML, Einrückung 2) aus GUEST_FILES, Inhalt Base64
render_guest_write_files() {   # QUELLORDNER
  local line src dst b
  guest_files | while IFS= read -r line; do
    src=${line%%:*}; dst=${line#*:}
    [ -f "$1/$src" ] || { echo "FEHLT:$1/$src" >&2; return 1; }
    b=$(base64 < "$1/$src" | tr -d '\n')
    printf '  - path: %s\n    permissions: "0755"\n    encoding: b64\n    content: %s\n' "$dst" "$b"
  done
}

# Spielt alle Gast-Dateien per guest_put in die VM (Reparieren); bricht beim ersten Fehler ab
guest_put_all() {   # VM QUELLORDNER
  local line src dst
  while IFS= read -r line; do
    src=${line%%:*}; dst=${line#*:}
    guest_put "$1" "$2/$src" "$dst" || { log "   $dst ließ sich in der VM nicht erneuern."; return 1; }
    log "   $dst erneuert"
  done <<EOF
$(guest_files)
EOF
}
