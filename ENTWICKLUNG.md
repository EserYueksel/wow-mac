# Entwicklung – Aufbau, Regeln, Prüfen, Veröffentlichen

Für alle, die am Installer arbeiten (auch für Claude-Sitzungen). Nutzer brauchen das nicht: für sie gilt die [README](README.md).

## Die Kette in einem Bild

```
Mac                                   │ Linux-VM (Ubuntu 26.04 arm64, UTM/QEMU)
──────────────────────────────────────┼────────────────────────────────────────────────────
install.sh  ─► WoW-Mac Installer.app  │
               (installer.applescript)│
                   │ preflight/install│
                   ▼                  │
             wowmac.sh ─► lib/cmd-install.sh                       ┌─ /etc/wow-mac.conf (+ conf.d/)
                   │  Ubuntu-Abbild + seed.iso (lib/seed.sh) ─────►│  cloud-init: write_files = GUEST_FILES
                   │  VM anlegen (lib/utm.sh, AppleScript)         │  runcmd: wow-provision (root)
                   │  wait_provision (lib/guest.sh) ◄──────────────│  /var/lib/wow-mac/status (SCHRITT|…, FERTIG)
                   ▼                                               │
             Start-Apps (lib/apps.sh, osacompile) ─ starten die VM │  Desktop-Symbole ─► wow-start (Spieler)
               (VM läuft schon: Frage „WoW starten?“ ─► wow-launch) │     wow-desktop-trust: Symbole gelten als sicher
                                                                   │     wow-resize (Sitzung): Auflösung = UTM-Fenster
             repair: guest_put_all + wow-provision erneut          │     wow-tastenwaechter (root): hängende Tasten
             doctor: Mac-Teil + wow-doctor aus der VM              │     wow-maus-reparieren, wow-doctor
```

Alles zwischen Mac und VM läuft über den **UTM-Gastagenten** (`qemu-guest-agent`) per AppleScript: `execute` startet ein Programm (liefert nur eine Prozess-ID, nie die Ausgabe), `open file … for reading` liest eine Datei. Wer ein Ergebnis braucht, lässt den Gast eine Datei schreiben und liest sie (`guest_result` in `lib/guest.sh` kapselt genau das).

## Ordner und Module

| Pfad | Aufgabe |
|---|---|
| `install.sh` | Einstieg per Terminal-Zeile: lädt das Repo, baut die Installer-App, öffnet sie |
| `installer/wowmac.sh` | nur der Befehlsverteiler (`install`, `repair`, `uninstall`, `status`, `doctor`, `selftest`, `version`, `preflight`, `check-wow`) |
| `installer/lib/common.sh` | lädt die Module in fester Reihenfolge – einziger Einstieg (`HERE=…/installer; . "$HERE/lib/common.sh"`) |
| `installer/lib/constants.sh` | Version, geprüfte Fremdversionen mit Prüfsummen, Orte, Bundle-Kennungen, Zeiten, **`GUEST_FILES`** |
| `installer/lib/logging.sh` | `log`, `status` (Fortschrittsdatei der App), `die`, `take_lock`, `step`/`detail` |
| `installer/lib/state.sh` | `state_get`/`state_set` für `state.env` (KEY=wert, nie per `source`) |
| `installer/lib/util.sh` | Prüfsummen, `ver_ge`, Namen, `download_verified`, `check_wow`, `iso_to_epoch` |
| `installer/lib/utm.sh` | UTM und VM per AppleScript: `utm_osa`, `vm_*`, `create_vm`, `vm_start` mit Klartext-Fehlern, UTM-Einstellungen |
| `installer/lib/guest.sh` | `guest_read/fetch/exec/put/result`, `guest_put_all`, `wait_provision`, `provision_is_fresh` |
| `installer/lib/seed.sh` | `render_user_data` (Vorlage ausfüllen), `make_seed_iso` |
| `installer/lib/apps.sh` | Tastatur/Sprache des Macs, Symbole (`make-icon.js`), `build_applet`, Dock, `install_apps` |
| `installer/lib/cmd-*.sh` | je ein Befehl: `preflight`, `install`, `repair`, `uninstall`, `status` (mit `selftest`, `doctor`) |
| `installer/guest/wow-common.sh` | **Bibliothek der Gast-Skripte**: Einstellungen, Protokoll, „läuft WoW?“, Instanzen, Bildschirm, Leistungsmodus-Rechnung |
| `installer/guest/wow-provision` | Einrichtung in der VM (root, sechs Schritte, wiederholbar); schreibt `/var/lib/wow-mac/status` |
| `installer/guest/wow-start` | startet WoW (Spieler); Mehrfachstart, Leistungsmodus, `Config.wtf`-Grafikschlüssel |
| `installer/guest/wow-launch` | vom Mac aus: wartet auf Sitzung und stabile Auflösung, ruft `wow-start` |
| `installer/guest/wow-resize` | Auflösung der VM = Größe des UTM-Fensters; Platzhalter-Agent; Selbstheilung |
| `installer/guest/wow-maus-reparieren` | Tastenzustand protokollieren, Tasten lösen (Desktop-Symbol „Maus reparieren“) |
| `installer/guest/wow-doctor` | Diagnosebericht der VM nach `/var/lib/wow-mac/doctor.txt` (holt `wowmac.sh doctor`) |
| `installer/guest/wow-desktop-trust` | Desktop-Symbole für xfdesktop als vertrauenswürdig kennzeichnen (GIO-Prüfsumme); Autostart und nach `wow-provision` |
| `installer/guest/wow-tastenwaechter` | Python, root: löst hängende Ctrl/Alt/Cmd nach dem Verlassen der VM |
| `installer/guest/user-data.tpl` | cloud-init-Vorlage; Platzhalter füllt `lib/seed.sh` |
| `installer/apps/*.applescript` | Installer-App, Start-App, Deinstallations-App; `progress.applescript.inc` wird angehängt |
| `linux/` | eigenständiger Installer für Linux Mint/Ubuntu (eine Datei, `curl … \| bash`), README und PDF (`tools/make-linux-pdf.py`) |
| `tests/` | Prüfungen in reinem Bash: `run.sh` (Läufer), `lib.sh` (Gerüst), `t-*.sh` (je ein Thema) |
| `tools/ci-check.sh` | die ganze Prüfung: Syntax (bash 3.2), ShellCheck, Python, `tests/`, AppleScript, Selbsttest |

**Eine Datei in die VM bringen** heißt genau eine Zeile in `GUEST_FILES` (`lib/constants.sh`): cloud-init (`render_user_data`), „Reparieren“ (`guest_put_all`) und die Prüfungen lesen dieselbe Liste. Die Bibliothek steht zuerst, weil die Skripte sie laden.

## Regeln

- **Mac-Seite: `/bin/bash` 3.2.** Keine assoziativen Arrays, kein `${var,,}`, kein `mapfile`, kein `|&`. `read -a`, `[[ ]]`, Prozessersetzung sind in Ordnung. `date -j -f` ist BSD, `date -d` GNU – `iso_to_epoch` kennt beide. `stat -f %z` (BSD) vs. `stat -c %s` (GNU) nie verwechseln. Und: Folgt auf einen Variablennamen direkt ein Nicht-ASCII-Zeichen (`„$vm“`), hält bash 3.2 das Zeichen für einen Teil des Namens → „unbound variable“. Dort immer `${vm}` schreiben; `tools/ci-check.sh` (Stufe 1b) findet solche Stellen.
- **VM-Seite: bash 5, GNU-Werkzeuge**, aber: **keine Gleitkomma-Formatierung mit bashs `printf`** – in einer deutschen VM schreibt es `0,50`. Rechnen und formatieren immer mit `awk` (`scale_dims`).
- **`set -u` überall, kein `set -e`** im Installer: Fehler werden ausdrücklich behandelt (`die`, `|| return 1`), damit die Fortschrittsdatei und die Klartext-Meldung immer entstehen. `set -e` nur in kleinen Einstiegsskripten (`install.sh`, `ci-check.sh`).
- **Jedes Schreiben in der VM endet mit `sync`.** UTMs „Stop“ ist ein Stromausfall; `/` hängt mit `commit=5` (vorher 30) – Dateien blieben sonst mit 0 Bytes zurück, bei korrektem Zeitstempel und korrekten Rechten (drei Wochen Fehlersuche im November 2026). `guest_put` prüft byte-genau nach, `wow-provision` prüft seine Dateien auf Inhalt.
- **Nichts im Spielordner löschen**, `Config.wtf` nur bei beendetem Spiel ändern, nur Grafik-/FPS-Schlüssel. `WTF/Account` ist tabu, auch im `doctor`.
- **Nur offizielle Quellen** mit festen Prüfsummen (`constants.sh`): UTM, Ubuntu-Cloud-Image, Hangover; DXVK beim Linux-Installer.
- **Meldungen auf Deutsch, Klartext statt Rohfehler.** Ein QEMU-Fehler wird übersetzt (`vm_start`: verlorener Ordnerzugriff, UTM antwortet nicht). Typografische Anführungszeichen sind gewollt (`.shellcheckrc` nimmt SC1111 aus).
- **ShellCheck muss sauber sein** (`tools/ci-check.sh` bricht bei Warnungen und Fehlern ab; Hinweise der Stufe info/style sind beratend, weil sie sich je Version unterscheiden). Ausnahmen nur per `# shellcheck disable=…` mit Begründung in derselben Zeile.
- **Versionen:** `WOWMAC_VERSION` in `lib/constants.sh` und `WOWMAC_GUEST_VERSION` in `guest/wow-common.sh` müssen gleich sein (prüft `tests/t-guest-common.sh`); der Linux-Installer hat seine eigene `WOWLINUX_VERSION`. Jedes Gast-Skript antwortet auf `--version`.
- **Keine Servernamen** im Repo (der Installer ist für jeden 3.3.5a-Server).
- Kommentare erklären das **Warum** und nennen das Datum, an dem ein Fehlerbild auftrat – Fassungsnummern in Kommentaren gibt es nicht mehr, die Versionsgeschichte steht in der README unter „Änderungen“.

## Prüfen

```bash
bash tests/run.sh              # nur die Prüfungen (Sekunden, keine Abhängigkeiten)
T_VERBOSE=1 bash tests/run.sh guest   # ausführlich, nur Dateien mit "guest" im Namen
bash tools/ci-check.sh         # alles: Syntax, ShellCheck, Python, tests/, auf macOS auch AppleScript und Selbsttest
```

ShellCheck lokal: `brew install shellcheck` (macOS), `apt install shellcheck` oder `pip install shellcheck-py` (Linux). Ohne ShellCheck läuft `ci-check.sh` weiter und sagt, dass er übersprungen wurde.

Eine neue Prüfdatei `tests/t-thema.sh` setzt `T_NAME`, lädt, was sie prüft, und benutzt `t_eq`, `t_ok`, `t_fails`, `t_match` (siehe `tests/lib.sh`). Externe Programme werden als Shell-Funktion nachgebaut (`xrandr() { … }` in `t-guest-common.sh`); echte Dateien entstehen in einem frischen `HOME` (`t_tmp_home`).

Was die Prüfungen **nicht** abdecken: alles, was UTM, eine laufende VM oder Wine braucht. Das prüft der Selbsttest auf GitHub (Start-App mit Symbol bauen) und sonst nur der echte Mac: „Reparieren“, VM starten, WoW starten, zwei Instanzen, Leistungsmodus, Fenster ziehen.

## Auf GitHub

`.github/workflows/check.yml` läuft bei jedem Push: macOS (Syntax mit bash 3.2, ShellCheck, `tests/`, AppleScript, Start-App mit UTM) und Linux (ShellCheck, `tests/`, Linux-Installer an einem Attrappen-Spielordner samt `--reparieren`, `--pruefen`, `--doctor`, Deinstallation). Der Linux-Teil kann 30 Minuten dauern – das ist GitHubs Umgebung.

`.github/workflows/release.yml` baut beim Veröffentlichen eines Releases `WoW-Mac Installer.app` mit den Installer-Dateien im Bundle und hängt `WoW-Mac-Installer.zip` an; von Hand auslösbar (`workflow_dispatch`, Eingabe = Tag), falls das Ereignis nicht feuert.

## Veröffentlichen

1. `WOWMAC_VERSION` (`lib/constants.sh`) und `WOWMAC_GUEST_VERSION` (`guest/wow-common.sh`) anheben, README „Änderungen“ ergänzen; Linux: `WOWLINUX_VERSION`, PDF neu bauen (`python3 tools/make-linux-pdf.py linux/WoW-auf-Linux-Mint-Anleitung.pdf`, braucht reportlab und DejaVu).
2. Zweig pushen, Prüfung abwarten (grün auf macOS **und** Linux), dann nach `main`.
3. Release mit Tag `vX.Y.Z` anlegen (im Browser; die Release-App wird angehängt). Bestehende Macs: Installer öffnen → „Reparieren“.

Commits: Autor ist der Repo-Inhaber mit seiner GitHub-noreply-Adresse (`117454427+EserYueksel@users.noreply.github.com`) – **niemals eine geratene Adresse** wie `eser@users.noreply.github.com`, die gehört einem fremden Konto und machte ihn im Dezember 2026 zum „Contributor“. Mitwirkende KI-Sitzungen stehen als `Co-Authored-By` in der Nachricht.
