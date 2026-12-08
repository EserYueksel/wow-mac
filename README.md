# WoW-Mac – World of Warcraft 3.3.5a auf dem Mac mit Apple-Chip

Ein Installer, der **World of Warcraft 3.3.5a** (WotLK, Client 12340, getestet auf einem 3.3.5a-Server mit Warden) auf Macs mit Apple-Chip spielbar macht – **ohne CrossOver, ohne Streaming, kostenlos**. Er richtet alles automatisch ein und lässt sich genauso sauber wieder entfernen.

> **Wichtig:** Die Spieldateien sind **nicht** enthalten. Du brauchst deinen eigenen WoW-3.3.5a-Ordner (mit `Wow.exe` und `Data/`).

> **Linux statt Mac?** Für Linux Mint und Ubuntu auf Intel/AMD-Rechnern gibt es einen eigenen, einfacheren Installer ohne VM: **[Anleitung für Linux](linux/README.md)**, auch als [ausführliche PDF](linux/WoW-auf-Linux-Mint-Anleitung.pdf).

---

## Warum eine Linux-VM?

Unter macOS laufen Windows-Spiele über Wine und **Rosetta 2**. Rosetta kann aber einen alten x86-Befehl (`ARPL`) nicht ausführen, den das Anti-Cheat-Modul (Warden) vieler 3.3.5a-Server beim Einloggen benutzt. Die Folge: Absturz mit Fehler **#132** direkt nach dem Login – egal ob CrossOver, Whisky oder Wine.

Der x86-Übersetzer **FEX** führt `ARPL` korrekt aus, läuft aber nur unter Linux. WoW-Mac baut deshalb diese Kette auf:

```
Mac  ──►  UTM (QEMU, Hypervisor)  ──►  Ubuntu 26.04 (arm64)  ──►  Hangover: Wine 11 + FEX  ──►  Wow.exe
                     │                                                         │
                     └── 3D über virgl → Apple Core OpenGL                     └── Spielordner vom Mac (VirtFS)
```

### Warum dieser Weg auch auf Dauer der bessere ist

- **Unabhängig von Rosetta 2.** Apple hat angekündigt, Rosetta 2 ab macOS 28 schrittweise einzustellen; bleiben soll nur ein Teil für ältere Spiele. macOS warnt seit Version 26.4 bereits bei Apps, die Rosetta brauchen. Alle Wege, die WoW direkt unter macOS starten (CrossOver, Whisky, Wine, darauf aufbauende Launcher), hängen an Rosetta. Ob und wie lange sie danach weiterlaufen, ist offen. WoW-Mac benutzt Rosetta an keiner Stelle: Die x86-Übersetzung macht FEX in der Linux-VM, und von Apple wird nur die Virtualisierung gebraucht, auf der UTM aufbaut.
- **Warden läuft ohne Tricks.** FEX führt `ARPL` so aus, wie es ein echter Prozessor tut. Es wird nichts am Spiel verändert und nichts in den Spielordner kopiert.
- **Offene Bausteine.** UTM, Ubuntu, Wine/Hangover und FEX sind frei verfügbar und werden weiterentwickelt; der Installer lädt sie von den offiziellen Quellen und prüft die Prüfsummen.

Der Preis dafür: eine VM, die etwa 10–12 GB Platz und einen Teil des Arbeitsspeichers belegt, ein etwas längerer Start und weniger FPS als auf einem Windows-PC (siehe [Leistung](#leistung-gemessen-macbook-air-m4)).

---

## Voraussetzungen

| | |
|---|---|
| Mac | Apple-Chip (M1 oder neuer) |
| macOS | 13 oder neuer (getestet: macOS 27 auf MacBook Air M4) |
| Arbeitsspeicher | 16 GB empfohlen, 8 GB geht |
| Speicher | ca. 20 GB frei |
| Internet | ca. 1,5 GB Download während der Einrichtung |
| Spiel | eigener WoW-3.3.5a-Ordner (Client 12340) |

Passwörter werden nicht abgefragt, Homebrew wird nicht gebraucht.

---

## Installation

### Variante A – eine Zeile im Terminal (empfohlen)

Terminal öffnen (Programme → Dienstprogramme → Terminal), diese Zeile einfügen und Enter drücken:

```bash
curl -fsSL https://raw.githubusercontent.com/EserYueksel/wow-mac/main/install.sh | bash
```

Die Zeile lädt den Installer, baut daraus die App **„WoW-Mac Installer“** und öffnet sie. Weil die App auf deinem Mac gebaut wird, gibt es keine Gatekeeper-Rückfrage.

### Variante B – App herunterladen

Unter **Releases** die Datei `WoW-Mac-Installer.zip` laden, entpacken und öffnen. Da die App nicht mit einer kostenpflichtigen Apple-Entwickler-ID beglaubigt ist, blockiert macOS sie beim ersten Mal: dann **Systemeinstellungen → Datenschutz & Sicherheit → „Dennoch öffnen“** klicken. (Gatekeeper bleibt dabei für alles andere an.)

### Was der Installer fragt

1. deinen **WoW-Ordner** (wird geprüft: `Wow.exe`, `Data/`, nicht nur halb aus iCloud geladen)
2. ob der Ordner **bleiben oder verschoben** werden soll
3. den **Namen der Start-App** (Standard: „WoW 3.3.5a“) und ob sie ins Dock soll
4. ob du zusätzlich die Start-App **„… Leistung“** (grüner Blitz, siehe [Leistungsmodus](#leistungsmodus)) möchtest

Danach läuft alles allein (20–40 Minuten), mit Fortschrittsanzeige. Der Mac bleibt dabei wach. Bricht etwas ab, einfach den Installer erneut starten – **er setzt dort fort**.

### Was installiert wird

| Teil | Version | Quelle | Prüfung |
|---|---|---|---|
| UTM (nur falls nicht vorhanden) | 5.0.8 | github.com/utmapp/UTM | SHA-256 + Apple-Signatur (Team WDNLXAD4W8) |
| Ubuntu Cloud-Image arm64 | 26.04 (release-20261016) | cloud-images.ubuntu.com | SHA-256 |
| Hangover (Wine 11 + FEX) | 11.16 | github.com/AndreRH/hangover | SHA-256 |
| Ubuntu-Pakete (Xfce, Mesa, PipeWire …) | aktuell | Ubuntu-Archiv | apt-Signaturen |
| Start-App(s), Deinstallations-App | – | lokal gebaut | – |

Die Linux-VM liegt in UTM (`WoW-Linux`), die Platte wächst nur bei Bedarf (typisch 10–12 GB). Nach der Einrichtung legt der Installer in UTM den Schnappschuss **„Frisch installiert“** an, falls deine UTM-Version das per Skript erlaubt.

---

### Einmalig in UTM einschalten

macOS schützt die Einstellungen anderer Apps, deshalb kann der Installer diese zwei Dinge nicht selbst setzen (er zeigt am Ende einen Hinweis):

1. **UTM → Einstellungen → Eingabe (Input):** „Capture input automatically when entering full screen“ und „Capture input automatically when window is focused“ einschalten. Ohne das dreht sich die Kamera im Spiel beim Klicken wild im Kreis.
2. **Empfohlen bei sehr großen Monitoren:** UTM → Einstellungen → Display → *Renderer Backend*: „Apple Core OpenGL“ – bei 5120×1440 etwa 50 % mehr FPS als die Standardeinstellung.

## Erster Start

Starte die App im Dock. Beim ersten Mal fragt macOS, ob sie **UTM** steuern darf → **Erlauben**.

Dann bootet die VM (ca. 30 Sekunden) und zeigt den Linux-Desktop **im Fenster**. Jetzt:

1. Das Fenster auf die Größe ziehen, in der du spielen willst – oder mit **ctrl-cmd-F** ins Vollbild schalten. Die Auflösung der VM folgt der Fenstergröße.
2. In der VM auf **„World of Warcraft“** doppelklicken (oder **„World of Warcraft (Leistung)“** für mehr FPS).
3. Einmal ins Spiel klicken, damit die Maus „gefangen“ wird – dann Login und Spielen wie gewohnt.

Dass WoW nicht von allein startet, ist Absicht: so steht die Auflösung fest, bevor WoW sie übernimmt. Zum Beenden von Linux gibt es das Symbol **„VM herunterfahren“**.

## Bedienung

| | |
|---|---|
| VM starten | Start-App im Dock (läuft die VM schon, fragt die App, ob sie ein WoW starten soll) |
| WoW starten | in der VM: Symbol „World of Warcraft“ bzw. „World of Warcraft (Leistung)“ |
| Vollbild | **ctrl-cmd-F** (oder grüner Knopf links oben) |
| Linux herunterfahren | in der VM: Symbol „VM herunterfahren“ |
| Maus fangen / freigeben | ins Spiel klicken / **Ctrl + Option** |
| Mehrere Instanzen | die **Start-App im Dock noch einmal anklicken** → „WoW starten“ – jeder Klick startet ein weiteres WoW (wie unter Windows; die „… Leistung“-App entsprechend im Leistungsmodus). Das geht auch, während das erste WoW den Linux-Desktop verdeckt; ist der Desktop sichtbar, tut es auch das Symbol „World of Warcraft“. Zwischen den Fenstern wechselt **Wahltaste + Tab** (Alt+Tab in der VM). Der Leistungsmodus gehört der ersten Instanz; die letzte stellt den Bildschirm zurück |
| Linksklick klemmt | Symbol **„Maus reparieren“** in der VM (per Rechtsklick → Öffnen): protokolliert den Tastenzustand nach `~/wow-logs/maus-*.log` und löst alle Tasten |
| Beenden | im Spiel **Esc → Spiel beenden** (nicht das UTM-Fenster schließen) – oder Symbol **„WoW beenden und VM aus“** |
| Vollbild verlassen | **Ctrl + Option**, dann mit der Maus an den oberen Rand → grüner Knopf (oder Menü „View → Exit Full Screen“) |
| Fenstergröße ändern | das UTM-Fenster an einer Ecke ziehen – auch im laufenden Spiel, in jedem Format. Nach dem Loslassen dauert es einige Sekunden, bis WoW in der neuen Größe zeichnet. Klickt die Maus daneben, siehe Punkt 10 unter [Häufige Probleme](#häufige-probleme) |
| Monitor oder Laptop | die Auflösung ist immer die Größe des UTM-Fensters (Vollbild = ganzer Bildschirm) |
| Tastatur | wird vom Mac übernommen (z. B. deutsche Mac-Tastatur: ä ö ü ß @ € [ ] mit Wahltaste) |
| AddOns | wie immer in `Interface/AddOns` im WoW-Ordner |

## Leistung (gemessen, MacBook Air M4)

| Bildschirm | Ort | normal | Leistungsmodus |
|---|---|---|---|
| 1280×800 (Fenster) | Dalaran | ca. 69 FPS | – |
| 5120×1440 (Ultrawide) | Dalaran | ca. 36 FPS | **ca. 52 FPS** |
| 5120×1440 (Ultrawide) | offene Welt | ca. 24–32 FPS | **ca. 60 FPS** |

Sehr hohe Auflösungen kosten viel, weil jedes Bild durch die VM muss. Die Auflösung im WoW-Grafikmenü hat keine Wirkung: WoW zeichnet immer in der Größe des UTM-Fensters. Mehr FPS gibt es deshalb auf zwei Wegen: das Fenster kleiner ziehen oder den Leistungsmodus nehmen.

### Leistungsmodus

Das Desktop-Symbol **„World of Warcraft (Leistung)“** in der VM stellt den Linux-Bildschirm vor dem Start auf die **halbe Breite und Höhe** (z. B. 2560×720 statt 5120×1440). WoW zeichnet dann nur ein Viertel der Pixel, und UTM vergrößert das Bild selbst. Das Ergebnis: deutlich mehr FPS, dafür ein etwas weicheres Bild. Nach dem Beenden von WoW wird die alte Auflösung wiederhergestellt – und falls das misslingt, zieht `wow-resize` sie innerhalb weniger Sekunden selbst zurück.

Verkleinert wird höchstens bis auf **1024 Pixel Breite** (`WOW_MIN_WIDTH`). Bei einem kleinen Fenster ergäbe die reine Halbierung sonst z. B. 704×440 – unbrauchbar unscharf, ohne nennenswerten Gewinn. Ist das Fenster selbst schmaler als die Untergrenze, entfällt der Leistungsmodus.

Den Faktor kann man in der VM in `~/.config/wow-mac.conf` festlegen (`WOW_SCALE=0.5`, auch `0.75` geht); das Desktop-Symbol gibt 0,5 vor.

---

## Häufige Probleme

1. **Standbild oder schwarzes Bild** – bis Version 1.1.1 hing die Grafik der VM, sobald das UTM-Fenster gezogen oder das Vollbild gewechselt wurde. Ab 1.2.0 behoben („Reparieren“ genügt). Falls es doch passiert: in UTM die VM stoppen und die Start-App erneut öffnen.
2. **WoW schließt sich, wenn im Grafikmenü „Fenstermodus“ oder „Maximiert“ umgeschaltet wird** – diese beiden Einstellungen nicht anfassen; die Start-App setzt sie bei jedem Start richtig.
3. **Kein Ton** – Mac-Lautstärke prüfen; die VM gibt den Ton direkt über CoreAudio aus. Sonst VM neu starten.
4. **Maus gefangen** – **Ctrl + Option** drückt sie frei.
5. **Gelegentliche Abstürze** – in der VM in `~/.config/wow-mac.conf` die Zeile `FEX_TSOENABLED=1` eintragen (stabiler, aber deutlich langsamer).
6. **Irgendetwas ist kaputt** – WoW beenden, Installer erneut öffnen → **„Reparieren“**. Das erneuert die Startskripte in der VM, wiederholt die Einrichtung und baut die Start-Apps neu; Spielstand und Einstellungen bleiben. Danach fragt macOS eventuell noch einmal, ob die Start-App UTM steuern darf.
7. **Start-App zeigt eine graue Schriftrolle statt des WoW-Symbols** – betraf Version 1.0.0 unter macOS 26 und neuer. Mit „Reparieren“ aus Version 1.1.0 behoben.
8. **M schaltet die Musik aus, S den Ton, D lässt WoW verschwinden** – nach dem Freigeben der Maus mit Ctrl + Option (oder Cmd + Tab) bekommt die VM das Loslassen der Tasten nicht mit, Ctrl und Alt bleiben für Linux und WoW „gedrückt“. Aus M wird Ctrl+M (Musik), aus S Ctrl+S (Ton), aus D Ctrl+Alt+D (Desktop anzeigen). Ab Version 1.1.1 löst ein Tastenwächter in der VM hängende Sondertasten selbst, und die Tastenkürzel der VM-Oberfläche sind abgeschaltet. Ältere Installationen entweder mit „Reparieren“ aktualisieren oder – schneller, WoW darf dabei laufen – bei laufender VM diese Zeile ins Terminal:
   ```bash
   curl -fsSL https://raw.githubusercontent.com/EserYueksel/wow-mac/main/tools/tasten-fix.sh | bash
   ```
9. **Meldung „WoW konnte nicht gestartet werden … Can’t get virtual machine“ beim ersten Klick** – bis Version 1.1.1 fragte die Start-App die VM ab, bevor ein frisch gestartetes UTM seine Liste geladen hatte. Ab 1.2.0 wartet sie darauf („Reparieren“ genügt).
10. **Nach dem Ziehen zeigt WoW nur einen Ausschnitt oder bleibt klein** – das Fenster noch einmal ein Stück ziehen. Die Anpassung braucht die Pakete `xvfb`, `xdotool` und `wmctrl` in der VM; „Reparieren“ installiert sie nach.
11. **Linksklick wirkt neben dem Zeiger oder gar nicht** – damit UTM die Fenstergröße an die VM meldet, muss ein SPICE-Agent verbunden sein; UTM schickt dann die Mausposition über diesen Agenten, der bei dieser Lösung an einem unsichtbaren Platzhalter-Bildschirm hängt. Wer das bemerkt, entscheidet sich für eines von beidem. In der VM ein Terminal öffnen und für **richtige Maus** (Fenster zieht die Auflösung dann nicht mehr mit):
    ```
    touch ~/.config/wow-mac-noagent
    systemctl --user restart wow-resize
    ```
    Zurück zum **mitziehenden Fenster**:
    ```
    rm ~/.config/wow-mac-noagent
    systemctl --user restart wow-resize
    ```
    `spice-vdagent` hat keine Option, nur seine Bildschirmverwaltung abzuschalten, sonst wäre beides zugleich möglich. Klemmt der Linksklick, zuerst das Symbol **„Maus reparieren“** (ab 1.4.0) benutzen – es protokolliert, ob eine Maustaste hängt, und löst sie.
12. **Einstellungen sind nach dem Ausschalten wieder weg, Dateien haben 0 Bytes** – die VM wurde hart ausgeschaltet (UTMs Stopp-Knopf ist ein Stromausfall), bevor das Dateisystem die Daten weggeschrieben hatte. Ab 1.3.2 schreibt die Einrichtung ausdrücklich weg und stellt die Verzögerung von 30 auf 5 Sekunden. Zum Beenden das Symbol **„WoW beenden und VM aus“** benutzen – es beendet Wine sofort und ist damit schneller als auf WoWs eigenes Beenden zu warten.
13. **Die VM startet nicht, QEMU meldet `Operation not permitted`** – UTM hat den Zugriff auf den Spielordner verloren, etwa nach einem Systemupdate. In UTM bei gestoppter VM: Bearbeiten → **Sharing** → bei **Path** auf **Browse…**, denselben Ordner erneut auswählen, **Save**. „Festplattenvollzugriff“ in den Systemeinstellungen hilft **nicht**: UTM aus dem App Store erreicht einen Ordner ausschließlich über die Auswahl im Dateidialog.
14. **„Reparieren“ bleibt beim Punkt „VM starten“ hängen** – UTM nimmt keine Steuerbefehle an, solange ein Fenster oder eine Rückfrage offen ist oder die VM schon läuft. UTM ganz beenden (⌘Q), die VM **nicht** selbst starten, dann reparieren; der Installer startet beides selbst. Steht die VM nach zwei Minuten immer noch auf „Stopped“, hat UTM den Start abgelehnt und zeigt den Grund in seinem Fenster – fast immer Punkt 13 (seit 1.4.0 sagt der Installer das auch so).
15. **Die VM bleibt nach dem Spielen in einer kleinen Auflösung** – bis 1.2.0 blieb der Modus des Leistungsmodus stehen, wenn ihn WoW beim Beenden nicht zurückstellte. Ab 1.3.0 zieht `wow-resize` das innerhalb weniger Sekunden selbst zurück („Reparieren“ genügt).
16. **Beim Klick auf ein Desktop-Symbol fragt Xfce „Nicht vertrauenswürdiger Anwendungsstarter“** – Xfce merkt sich je Symbol eine Prüfsumme; nach „Reparieren“ (neu geschriebene Datei) passte sie bis 1.3.2 nicht mehr. Einmal **„Als sicher kennzeichnen und starten“** klicken, dann ist Ruhe. Ab 1.4.0 kennzeichnet `wow-desktop-trust` die Symbole selbst – beim Anmelden und nach jedem Reparieren.
17. **Zweite WoW-Instanz, aber das erste WoW verdeckt den Linux-Desktop** – die Start-App im Dock noch einmal anklicken → **„WoW starten“** (ab 1.4.0). Zwischen den Fenstern wechselt Wahltaste + Tab.

## Diagnose

Geht etwas nicht, schreibt dieser Befehl im Terminal alles Wichtige in **eine** Datei (Mac, Installation, UTM, letztes Protokoll – und, wenn die VM läuft, den Bericht aus der VM: Versionen der Skripte, Bildschirm, Maus- und Tastenzustand, Prozesse, Dienste, Protokolle):

```bash
bash ~/Library/Application\ Support/WoW-Mac/app/installer/wowmac.sh doctor
```

Die Datei liegt danach in `~/Library/Logs/WoW-Mac/` und öffnet sich im Texteditor. Kontodaten stehen nicht darin (aus `Config.wtf` nur Grafik- und FPS-Werte). `wowmac.sh status` zeigt den Zustand kurz, `wowmac.sh version` die Version.

## Aktualisieren

Die Zeile aus [Variante A](#variante-a--eine-zeile-im-terminal-empfohlen) erneut ausführen. Der Installer erkennt die bestehende Einrichtung; **„Reparieren“** bringt sie auf den neuen Stand, ohne die VM neu aufzusetzen.

### Änderungen

- **1.4.0** – **Mehrere WoW-Instanzen** in der VM: Jeder Start ist ein weiteres WoW (bisher: „WoW läuft bereits“) – über das Desktop-Symbol oder, weil ein laufendes WoW den Desktop verdeckt, über die **Start-App im Dock**: läuft die VM schon, fragt sie „WoW starten?“ (nie ohne Frage, und beim ersten Klick weiterhin nur die VM). Ein zweiter Start innerhalb von 5 Sekunden gilt als Versehen. Der Leistungsmodus gehört der ersten Instanz, weitere lassen den Bildschirmmodus stehen, die letzte stellt ihn zurück. Dafür ist **Alt+Tab** (Wahltaste+Tab) in der VM wieder erlaubt – das einzige Tastenkürzel, das bleibt. Die Desktop-Symbole gelten für Xfce als vertrauenswürdig (`wow-desktop-trust`, beim Anmelden und nach „Reparieren“), sonst fragte Xfce nach jedem Reparieren „Nicht vertrauenswürdiger Anwendungsstarter“.
  **Umbau für Wartbarkeit** (Verhalten sonst unverändert): `wowmac.sh` (970 Zeilen) ist in Module unter `installer/lib/` zerlegt (ein Thema je Datei: UTM, Gast, Startdaten, Apps, je ein Befehl); die drei Gast-Skripte teilen sich die Bibliothek `wow-common.sh` statt dreimal dieselbe Auflösungs- und Leistungsmodus-Rechnung; jedes Gast-Skript meldet `--version`, und „Reparieren“ protokolliert, welche Fassung in der VM steht. Neu: Prüfungen in `tests/` (reines Bash, laufen auf GitHub mit macOS **und** Linux), ShellCheck in der Prüfung, `wowmac.sh doctor` (Diagnose als eine Datei, mit VM-Bericht `wow-doctor`), Desktop-Symbol **„Maus reparieren“** (`wow-maus-reparieren`: Tastenzustand protokollieren, Tasten lösen), `ENTWICKLUNG.md` mit Aufbau und Regeln.
  Behoben: „Übernehmen und reparieren“ liest den Spielordner aus der Freigabe der laufenden VM, statt einen Pfad zu raten (der geratene passte nur auf einen Mac). Die Reparatur zählt jetzt die installierte Version mit (`INSTALLED_VERSION`), der Installer zeigt beim Öffnen „1.3.0 ist eingerichtet, dies ist 1.4.0“. Lehnt UTM den Start der VM ab (QEMU-Fehler als Dialog, der Steuerbefehl lief bisher nur in eine Zeitüberschreitung), nennt der Installer die wahrscheinliche Ursache im Klartext – verlorener Zugriff auf den WoW-Ordner, mit den Schritten zur Behebung. Scheitert in der VM gleich zu Beginn etwas, bricht „Reparieren“ nach 90 Sekunden ab statt 20 Minuten zu warten; die Gast-Skripte laufen auch mit der leeren Umgebung des UTM-Gastagenten (kein nacktes `$HOME` mehr – daran hing die Einrichtung still). `wowmac.sh doctor` brach auf dem Mac mit „unbound variable“ ab (bash 3.2 hält ein typografisches Anführungszeichen hinter `$vm` für Teil des Namens). `tools/tasten-fix.sh` holt den Tastenwächter aus dem Repo statt eine eigene Kopie mitzuführen.
  Bestehende Installationen: „Reparieren“.
- **Linux 1.1.0** – Mehrere Instanzen (jeder Start ein weiteres WoW, 5 s Entprellung), ein Protokoll je Instanz in `~/wow-logs/`, `--pruefen` (nur nachsehen, kein sudo), `--reparieren` (dasselbe wie ein erneuter Lauf; Pakete und DXVK, die schon stimmen, werden nicht erneut geladen – dann auch kein Passwort), `--doctor` (Diagnose-Datei), `--version`; der Starter kennt seine Version. Anleitung und PDF entsprechend.
- **Linux 1.0.0** – Neuer Ordner `linux/`: Installer für Linux Mint / Ubuntu (Wine + DXVK 2.7.1, Optimus-Unterstützung, Hilfe bei Secure Boot, Prüfung auf unvollständig kopierte Spieldateien) mit Schritt-für-Schritt-Anleitung.
- **1.3.2** – Der wichtigste Fund dieser Reihe: **Dateien in der VM gingen nach dem Schreiben verloren.** UTMs „Stop“ ist ein Stromausfall, und das Ubuntu-Abbild hängt `/` mit `commit=30` ein – bis zu 30 Sekunden geschriebene Daten stehen nur im Speicher. Wurde die VM kurz nach einer Einrichtung ausgeschaltet, blieben Autostart-Einträge und Desktop-Symbole mit **0 Bytes** zurück, bei korrektem Zeitstempel und korrekten Rechten. Deshalb wirkte eine Installation „fertig“ und war es nicht.
  Jetzt: `sync` nach jedem Schreiben in der VM (`guest_put`) und vor dem Fertigmelden der Einrichtung; die Einrichtung prüft ihre eigenen Dateien auf **Inhalt** und benennt leer gebliebene; `/` wird auf `commit=5` gestellt (live und in `/etc/fstab`, mit Sicherung und Prüfung); und `wait_provision` erkennt ein `FERTIG` aus einem früheren Lauf am Zeitstempel, statt es für den eigenen Erfolg zu halten.
  Neues Desktop-Symbol **„WoW beenden und VM aus“**: beendet Wine sofort (`wineserver -k`), schreibt alles weg und fährt herunter – für alle, die die VM bisher hart ausgeschaltet haben, weil WoW langsam beendet.
  Außerdem: Start-Apps werden in `/Applications`, `~/Applications` und per Spotlight gesucht, statt ein zweites Paar samt zweitem Dock-Eintrag anzulegen. Und zwei Fehlermeldungen sprechen Klartext – verlorener Zugriff auf den Spielordner (mit Anleitung; „Festplattenvollzugriff“ hilft bei UTM aus dem App Store **nicht**) und „UTM antwortet nicht“ bei bereits laufender VM oder offenem Dialog, ohne zweite Zeitüberschreitung.
  Bestehende Installationen: „Reparieren“ – und die VM danach über das neue Symbol beenden.
- **1.3.1** – Drei Fehler behoben, die beim Aktualisieren eines vorhandenen Macs auffielen.
  Der Installer sieht jetzt **in UTM nach**, statt nur einem Vermerk in seiner eigenen Statusdatei zu glauben. Steht dort eine passende VM, ohne dass eine abgeschlossene Einrichtung vermerkt ist – etwa nach einer früheren Deinstallation oder bei einer von Hand gebauten VM –, bietet er „Übernehmen und reparieren“ an (`repair --adopt`). Vorhandene Start-Apps werden dabei an der VM erkannt, auf die ihr Skript zeigt, und ersetzt. Vorher hielt er den Mac für unbenutzt und legte eine **zweite VM** daneben an; aufgefallen war das erst mitten in der Installation, in Schritt 4 von 10, am Namenskonflikt.
  `/etc/wow-mac.conf` in der VM wird beim Reparieren **ergänzt** (`/etc/wow-mac.conf.d/10-version.conf`). Die Datei entstand bisher nur bei der Erstinstallation, sodass ältere VMs `HANGOVER_VERSION` und `HANGOVER_SHA256` nicht kannten. `wow-provision` läuft mit `set -u` und brach deshalb **stumm** ab, sobald es den Dateinamen des Hangover-Archivs bilden wollte.
  `wow-provision` prüft die nötigen Werte jetzt selbst und schreibt im Fehlerfall eine lesbare Meldung in die Statusdatei, statt von bash beendet zu werden.
  Der Installer erkennt außerdem, wenn sich die Einrichtung in der VM **20 Minuten lang nicht mehr rührt**, bricht ab und zeigt die letzten Zeilen des Protokolls. Vorher wartete er bis zu 90 Minuten auf einen bereits beendeten Vorgang.
  Bestehende Installationen: „Reparieren“.
- **1.3.0** – Die Start-App startet nur noch die VM: kein automatisches Vollbild und kein automatischer WoW-Start mehr. So lässt sich das Fenster erst auf die gewünschte Größe ziehen (oder mit ctrl-cmd-F ins Vollbild schalten); WoW startet man danach in der VM über eines der Desktop-Symbole „World of Warcraft“ oder „World of Warcraft (Leistung)“. Neu außerdem das Symbol „VM herunterfahren“.
  Behoben: `wow-resize` startete **nie** automatisch, weil sein Autostart-Eintrag `NoDisplay=true` enthielt und die Arbeitsumgebung ihn deshalb übersprang – das Mitziehen des Fensters war also seit 1.2.0 stillschweigend aus. Zusätzlich läuft `wow-resize` jetzt als systemd-Benutzerdienst, und die Einrichtung meldet leer gebliebene Autostart-Dateien statt sie zu verschweigen.
  `wow-launch` startet WoW erst, wenn die Auflösung endgültig steht (vorher eine feste Wartezeit von 3 s – stand das Fenster dann noch nicht fest, übernahm WoW eine falsche Auflösung und behielt sie, im Leistungsmodus zusätzlich halbiert).
  Der Leistungsmodus verkleinert nicht mehr unbegrenzt: es bleiben mindestens `WOW_MIN_WIDTH` Pixel Breite übrig (Standard 1024). Bei einem kleinen Fenster kam vorher z. B. 704×440 heraus.
  `wow-resize` prüft laufend, ob Auflösung und Fenstergröße zusammenpassen, und zieht sonst nach – damit bleibt die VM nach dem Beenden von WoW nicht mehr in der kleineren Auflösung des Leistungsmodus stehen. Die Größe muss dreimal hintereinander gleich gemeldet werden, bevor umgeschaltet wird (weniger Wechsel beim Ziehen), und es schreibt ein Protokoll nach `~/wow-logs/wow-resize.log`.
  Bekannte Einschränkung: Damit UTM die Fenstergröße an die VM meldet, muss ein SPICE-Agent verbunden sein. Dann schaltet UTM in den „client mouse mode“ und schickt die Mausposition über den Agenten – der bei dieser Lösung an einem Platzhalter-Bildschirm hängt, wodurch Klicks neben dem sichtbaren Zeiger landen können. Wer das bemerkt, legt in der VM die Datei `~/.config/wow-mac-noagent` an und startet `wow-resize` neu: dann stimmt die Maus, das Fenster zieht die Auflösung aber nicht mehr mit. `spice-vdagent` hat keine Option, nur seine Bildschirmverwaltung abzuschalten.
  Bestehende Installationen: „Reparieren“.
- **1.2.0** – Das UTM-Fenster lässt sich frei ziehen, auch im laufenden Spiel und in jedem Format; Vollbild an/aus ohne Hänger. Dafür stellt ein eigenes kleines Skript in der VM (`wow-resize`) die Auflösung ein und passt das WoW-Fenster an; die Bildschirmfunktion von `spice-vdagent`, die den Grafiktreiber hängen ließ, ist abgeschaltet. Die Start-App wartet nach einem Kaltstart von UTM, bis die VM bekannt ist (keine Fehlermeldung mehr beim ersten Klick). Bestehende Installationen: „Reparieren“.
- **1.1.1** – Tastenwächter in der VM: Nach dem Freigeben der Maus mit Ctrl + Option blieben Ctrl/Alt in der VM hängen (M schaltete die Musik aus, S den Ton, D minimierte WoW). Der Wächter löst hängende Sondertasten selbst; zusätzlich sind die Tastenkürzel der VM-Oberfläche (Xfce) abgeschaltet. Für ältere Installationen: `tools/tasten-fix.sh`.
- **1.1.0** – Leistungsmodus als zweite Start-App („… Leistung“, grüner Blitz). Start-App-Symbole unter macOS 26+ repariert (macOS legte sein Standardsymbol darüber) und auf eine Kachel im macOS-Raster gesetzt. „Reparieren“ aktualisiert jetzt auch die Startskripte in der VM und die Start-Apps und prüft vorher, ob WoW läuft. Selbsttest `wowmac.sh selftest` (läuft auch bei jedem Push auf GitHub).
- **1.0.0** – erste Version.

Protokolle liegen in `~/Library/Logs/WoW-Mac/`.

## Deinstallation

App **„WoW-Mac deinstallieren“** öffnen (in deinem Benutzerordner unter *Programme*). Sie entfernt die VM, die Start-App samt Dock-Eintrag, die geänderten UTM-Einstellungen und alle Hilfsdateien. UTM selbst wird nur auf Wunsch entfernt – und nur, wenn der Installer es eingerichtet hat und keine anderen VMs mehr darin sind. **Der WoW-Ordner bleibt unverändert**; auf Wunsch wird `WTF/Config.wtf` auf den Stand vor der Installation zurückgesetzt.

Im Terminal geht es auch:

```bash
bash ~/Library/Application\ Support/WoW-Mac/app/installer/wowmac.sh uninstall
```

---

## Fair Play

WoW-Mac verändert **keine** Spieldateien und keine `Wow.exe`, injiziert nichts und automatisiert nichts. Geändert werden nur Grafikwerte in `WTF/Config.wtf` (`gxApi`, `gxResolution`, `gxWindow`, `gxMaximize`, `gxVSync`); vorher wird `WTF/Config.wtf.vor-wowmac` gesichert. Halte dich an die Regeln deines Servers.

## Technik (für Neugierige)

Diese Stolpersteine löst der Installer automatisch:

| Problem | Lösung |
|---|---|
| Rosetta 2 kann `ARPL` nicht (#132 beim Login) | FEX in Linux statt Rosetta in macOS |
| Wine 11 füllt bei OpenGL < 3.0 die Erweiterungstabelle falsch → Standbild in der Welt | `MESA_GL_VERSION_OVERRIDE=3.0COMPAT` |
| 3 FPS | `FEX_X87REDUCEDPRECISION=1`, `FEX_TSOENABLED=0`, `FEX_MULTIBLOCK=1` |
| Bildrate rastet bei 30/40/60 ein | `vblank_mode=0`, `gxVSync 0` |
| DXVK/Vulkan stürzt in der VM ab | WoW im OpenGL-Modus über virgl, Renderer „Apple Core OpenGL“ |
| Ton bricht weg (SPICE) | Ton direkt über CoreAudio (`-audiodev coreaudio`) |
| Maus dreht durch (Tablet-Modus) | UTM fängt die Maus automatisch (relativ) |
| Grafiktreiber virtio-gpu hängt, wenn `spice-vdagent` die Auflösung umstellt (`flip_done timed out`) | eigenes Skript `wow-resize` liest die von UTM gemeldete Fenstergröße (bevorzugter Modus in `/sys/class/drm/…/modes`) und setzt den Modus selbst; `spice-vdagent` läuft nur noch an einem Platzhalter-Bildschirm (Xvfb), damit UTM das Fenster frei ziehen lässt |
| Wine gibt dem WoW-Fenster eine feste Größe vor | `wow-resize` setzt die Vorgabe am Fenster zurück, ändert die Größe und kennzeichnet es wieder als Vollbildfenster (xprop, xdotool, wmctrl) – ohne Eingriff ins Spiel |
| Sperrbildschirm in der VM | entfernt (der VM-Benutzer hat kein Passwort) |

Aufbau des Repos:

```
install.sh                    Einstieg per Terminal-Zeile
installer/wowmac.sh           Befehlsverteiler (install, repair, uninstall, status, doctor, selftest)
installer/lib/                ein Modul je Thema: constants, logging, state, util, utm, guest, seed, apps, cmd-*
                              dazu qcow2-grow.sh (Platte vergrößern ohne qemu-img) und make-icon.js (Symbol, JXA)
installer/guest/              läuft in der VM: wow-common.sh (Bibliothek), wow-provision (Einrichtung), wow-start,
                              wow-launch, wow-resize (Fenstergröße), wow-maus-reparieren, wow-desktop-trust, wow-doctor, Tastenwächter
installer/apps/               AppleScript-Vorlagen für Installer, Start-App, Deinstallation
linux/                        Installer für Linux Mint / Ubuntu (Wine + DXVK, ohne VM), mit eigener Anleitung
tests/                        Prüfungen in reinem Bash (bash tests/run.sh); tools/ci-check.sh führt alles aus
ENTWICKLUNG.md                Aufbau, Regeln, wie man prüft und veröffentlicht
```

## Lizenz und Hinweise

Der Code in diesem Repository steht unter der MIT-Lizenz (siehe `LICENSE`). Während der Installation werden fremde Programme von ihren offiziellen Quellen geladen; es gelten deren Lizenzen: UTM (Apache-2.0), QEMU (GPL-2.0), Ubuntu, Wine (LGPL-2.1), FEX (MIT), Hangover.

*World of Warcraft* ist eine Marke von Blizzard Entertainment. Dieses Projekt steht in keiner Verbindung zu Blizzard Entertainment oder zu einem Server.

---

## English summary

WoW-Mac makes **World of Warcraft 3.3.5a** playable on Apple Silicon Macs without CrossOver or streaming. Rosetta 2 cannot execute the `ARPL` instruction used by the Warden anti-cheat of many 3.3.5a servers (crash #132 at login), so the installer sets up a small Ubuntu VM in UTM and runs the game with Hangover (Wine 11 + FEX), which handles `ARPL` correctly. Install with:

```bash
curl -fsSL https://raw.githubusercontent.com/EserYueksel/wow-mac/main/install.sh | bash
```

**Linux (Mint 22 / Ubuntu 24.04, x86-64):** a separate, simpler installer (Wine + DXVK 2.7.1, no VM) is in [`linux/`](linux/README.md):

```bash
curl -fsSL https://raw.githubusercontent.com/EserYueksel/wow-mac/main/linux/install.sh | bash -s -- ~/Documents/WoW_3.3.5a
```

You need your own WoW 3.3.5a folder; no game files are included. On the Mac, uninstall with the bundled “WoW-Mac deinstallieren” app – your game folder is never modified (apart from graphics keys in `WTF/Config.wtf`, which are backed up first).
