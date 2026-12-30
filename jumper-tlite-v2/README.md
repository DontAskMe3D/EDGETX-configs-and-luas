# Jumper T-Lite V2

Lua-Werkzeuge für kleine Schwarz-Weiß-Funken (128 x 64) mit ExpressLRS. Gebaut für die Jumper T-Lite V2 mit EdgeTX 2.11.9.

> **Stand:** Alles ist an einem simulierten Sendemodul, Empfänger und Flugcontroller geprüft. Auf echter Hardware ist noch nicht alles getestet. Erster Versuch bitte **ohne Propeller**.

Passende Betaflight-Presets: [betaflight-presets](https://github.com/DontAskMe3D/betaflight-presets)

## Was ist drin?

| Werkzeug | Aufgabe |
| --- | --- |
| **Flug-Presets** | Race, Freestyle oder Long Range auf Knopfdruck, dazu Betaflight-Presets und jede Einstellung einzeln |
| **Finder Drohne** | Verlorene Drohne suchen: Töne nach Signalstärke, letzte Position, QR-Code fürs Handy |
| **Finder Test** | Derselbe Finder mit erfundenem Absturz zum Ausprobieren, sendet nichts und lässt echte Daten in Ruhe |
| **Spickzettel** | Drohnenklassen, Sendeleistungen, Flugzonen, Kontakte und Videokanäle ohne Internet: Deutschland, elf weitere Länder in Europa, USA, China und Türkei |
| **ELRS intern / ELRS extern** | Schaltet das Modell auf das interne oder externe Modul um |
| **ELRS WLAN / Bluetooth** | Startet WLAN oder den Bluetooth-Joystick im Sendemodul |
| **Alles legal** | Land wählen, dann Funke 50 mW (868 MHz: 25 mW), Videosender 25 mW, erlaubter Kanal. Bleibt in der Drohne gespeichert |
| **tasten** (Telemetrie) | Startet die Tools direkt per Trimmtaster |
| **gpslog** (Telemetrie) | Schreibt Flüge als GPX und merkt sich die letzte Position für den Finder |

## Installieren

1. Funke per USB anschließen und **USB Storage** wählen.
2. Den Ordner `SCRIPTS` aus diesem Verzeichnis auf die SD-Karte kopieren.
3. Auf der Funke **SYS → Tools** öffnen.

Für den Positionsspeicher zusätzlich im Modell unter **Display** eine Seite auf **Script → gpslog** stellen. Solange ein Tool offen ist, pausiert gpslog.

## Reihenfolge in der Tool-Liste

EdgeTX sortiert die Liste nach dem Namen. Damit häufige Tools oben stehen, beginnen die Namen hier mit drei unsichtbaren Zeichen: ein Sortierbyte, dann `0x1F 0x12` (zeichnet an Position 18 weiter). Das ist für Schwarz-Weiß-Funken gedacht, Farbfunken zeigen dort womöglich Kästchen. Der Name darf dadurch höchstens 13 Zeichen haben. Tools ohne diese Zeichen landen am Ende der Liste.

| Platz | Tool | Datei |
| --- | --- | --- |
| 1 | ExpressLRS* | `elrs.lua` |
| 2 | ELRS alt (V3)* | `elrsV3.lua` |
| 3 | Flug-Presets | `ELRS_Presets.lua` |
| 4 | Betafl. Setup* | `bf.lua` |
| 5 | Stick-Befehle* | `sticks.lua` |
| 6 | Spickzettel | `Spickzettel.lua` |
| 7 bis 9 | Lap Timer*, Field Notes*, Betafl. CMS* | `LapTimer.lua`, `FieldNotes.lua`, `bfCms.lua` |
| 10 | Finder Test | `ELRS_FinderTest.lua` |
| 11 | Wizard Loader* | `WizardLoader.lua` |
| 12 bis 17 | Finder Drohne, Alles legal, Bluetooth, ELRS WLAN, ELRS intern, ELRS extern | `ELRS_Finder.lua`, `ELRS_Legal.lua`, … |

\* Tools anderer Autoren, hier nicht enthalten. Ganz unten stehen die Tools, die auch auf Trimmtasten liegen.

## Flug-Presets

![Flug-Presets](bilder/presets.png)

Die Datei heißt `ELRS_Presets.lua`. Drehrad bewegt, **ENT** öffnet, **RTN** kurz geht eine Ebene zurück, **RTN** lang beendet.

| Punkt | Inhalt |
| --- | --- |
| **Race** | Funke 25 mW, Videosender 25 mW |
| **Freestyle** | Funke 100 mW, Videosender stärkste Stufe |
| **Long Range** | Funke 100 mW, Videosender stärkste Stufe |
| **Betaflight** | Rate- und Tune-Profil wechseln, Betaflight-Presets laden |
| **Funkmodul** | Band, Rate, Telemetrie, Antenne, Schalter und Leistung einzeln |
| **Video** | Band, Kanal, Leistung und Pit Mode der Drohne, Kanal an die Goggles senden |

Die Paketrate wählt das Skript passend zu Modul, Band und Empfänger. Die Werte stehen oben in `ELRS_Presets.lua` und lassen sich dort ändern. Race, Freestyle und Long Range ändern Rates und Tune **nicht** mit.

### Betaflight-Presets

Die Werte stammen aus [betaflight-presets](https://github.com/DontAskMe3D/betaflight-presets).

| Gruppe | Preset | Ab Betaflight |
| --- | --- | --- |
| Rates laden | Drei Profile (RACING, FREESTYL, CINEMA), Racing-Rates, Cinema, Mobula8 | 4.4 |
| Gaskurve | Race 25/65, wie ab Werk | 4.4 |
| Extras | Akku-Ausgleich, Dynamic Idle, GPS-Rückkehr (nur Werte) | 4.4 |
| Extras | Launch Control (nur Werte), Turtle-Stopp | 2026.12 |

- Vor dem Laden zeigt eine Seite, was das Preset ändert. Erst **ENT** lädt es.
- Das Skript liest den vorhandenen Block, ändert nur die genannten Werte und liest zur Kontrolle zurück. Gespeichert wird erst, wenn alles stimmt. Nach einem Fehler stellt Akku ab und an den alten Stand her.
- Geschrieben wird nur im disarmten Zustand.
- Schalter, Motoren, Kompass, Failsafe, OSD-Layouts und VTX-Tabelle stellt das Skript mit Absicht nicht um. Ein neuer Arm-Schalter könnte sonst sofort scharf machen. Dafür den Configurator nehmen.
- Betaflight nennt nur den Namen des **aktiven** Profils. Beim Blättern kommen die Namen aus der Liste `RATES` in `ELRS_Presets.lua`, und das nur, wenn der aktive Name dazu passt.
- „Stärkste Stufe“ richtet sich nach dem Namen in der VTX-Tabelle. Die Stufe `0` bei HDZero wird deshalb nie gewählt.

Das Skript nutzt MSP über CRSF. Die Befehle sind im Quelltext von Betaflight 4.4.1, 4.5.2, 2025.12.1 und 2026.12.1 nachgelesen und in einer Simulation geprüft. An einer echten Drohne ist das Laden der Betaflight-Presets noch nicht getestet, also vorher ein Backup machen und ohne Propeller anfangen.

- **Quellen der Rates:** RACING von [MinChan Kim](https://github.com/betaflight/firmware-presets/pull/99), FREESTYL nach [Oscar Liang](https://oscarliang.com/switch-rateprofile-betaflight/), CINEMA von [Alex Vanover](https://github.com/betaflight/firmware-presets/pull/96).

### Für eigene Änderungen

| Datei | Inhalt |
| --- | --- |
| `ELRS_Presets.lua` | Werte für Race, Freestyle und Long Range |
| `ELRSQ/pbf.lua` | Betaflight-Presets, Liste `GROUPS`. Wird erst geladen, wenn das Menü offen ist |
| `ELRSQ/pmenue.lua` | Menü und Bedienung |
| `ELRSQ/pkern.lua` | Funkprotokoll: ELRS-Parameter und MSP |

EdgeTX hat auf Schwarz-Weiß-Funken keine `table`-Bibliothek. Befehle wie `table.remove` enden dort mit „Syntax error“, auch wenn sie am PC laufen.

## Trimmtasten

Drohnen brauchen keine Trimmung, die vier Wippen sind also frei. Kurz halten startet:

| Taste | Tool |
| --- | --- |
| Links hoch / runter | Bluetooth / WLAN |
| Rechts hoch / runter | ELRS intern / extern |
| Rechts nach rechts | Alles legal |
| Links nach links | Finder |
| Links nach rechts | Kanal 9 (AUX5) ein/aus, kurzer Druck |
| Rechts nach links | Kanal 10 (AUX6) ein/aus, kurzer Druck |

Bluetooth, WLAN und Modulwechsel sind gesperrt, solange ein Empfänger verbunden ist.

Einrichten im Modell (Mode 2):

1. **Flugphase FM0:** alle vier Trimmungen auf `--`.
2. **Display:** Seite 3 auf **Script → tasten**.
3. **Logikschalter L2 bis L7:** `AND`, beide Eingänge derselbe Trimmtaster (Thr hoch, Thr runter, Ele hoch, Ele runter, Ail rechts, Rud links), Dauer 1,5 s, Verzögerung 0,7 s. **L8:** `Sticky` ohne Eingänge, Dauer 0,5 s.
4. **Spezialfunktionen:** L2 bis L7 auf **Set Screen 3**, L8 auf **Set Screen 0**.
5. **Kanal 9 und 10:** Logikschalter L9 und L10 als `Sticky`, beide Eingänge derselbe Trimmtaster (Rud rechts, Ail links). Im Mixer Kanal 9 auf Quelle **L9** und Kanal 10 auf Quelle **L10** mit Gewicht 100. Töne: L9 und L10 mit **Bp3** (1x), !L9 und !L10 mit **Bp1** (!1x).

Kanal 9 und 10 sind nach dem Einschalten immer aus. In Betaflight liegen sie auf AUX5 und AUX6. Die ELRS-Schaltermodi Hybrid und Wide übertragen sie, „Full Res 8ch“ nicht.

## Spickzettel

![Spickzettel](bilder/spickzettel.png)

- Aufbau wie Ordner: Land, Thema, Unterpunkt, Text. Jedes Land hat dieselben Themen: Kurz gesagt, Papiere, Drohnenklassen, Sendeleistung, Flugzonen, Antrag und Kontakt, Karte. Bei Deutschland kommt **Verein, mehr Rechte** dazu.
- Drehrad wählt oder blättert, **ENT** öffnet oder blättert seitenweise, **RTN** geht eine Ebene zurück. `>` heißt: Hier kommen weitere Unterpunkte.
- Die Texte sind einfache Dateien in `SCRIPTS/TOOLS/REGELN`. Das Format steht oben in `Spickzettel.lua`: `=` macht einen Punkt, `==` einen Unterpunkt, `#` eine Überschrift. Den Umbruch macht das Skript.
- Stand 30.12.2026, ohne Gewähr. Angaben, die nur aus Ratgebern stammen, sind mit `*` markiert. „Nicht geprüft“ steht dort, wo keine Quelle zu finden war.
- Die Presets **Freestyle** und **Long Range** stellen den Videosender auf die stärkste Stufe. In der EU sind ohne Amateurfunk-Zulassung nur 25 mW EIRP erlaubt.

## Alles legal

1. Mit **+/-** das Land wählen. Die Funke merkt es sich.
2. **ENT** stellt Funke und Videosender ein und speichert in der Drohne.
3. Akku einmal ab und an: Das Tool liest nach und zeigt **Neustart: bleibt so**.

**DJI:** DJI-Sender nehmen von der Funke keine Werte an. Das Tool stellt dann nur die Funke ein und zeigt `digital?`. In Europa regelt DJI die Leistung selbst, solange kein FCC-Modus freigeschaltet ist.

Die Grenzwerte stehen in `REGELN/werte.txt`. Sie gelten als Strahlungsleistung, also samt Antennengewinn. Darum stellt das Tool die Funke auf 50 mW: 100 mW ergeben mit einer 2-dBi-Antenne etwa 160 mW. Nicht prüfen kann das Tool, ob auf dem Sendemodul die EU-Firmware mit LBT läuft. Rechtlich verbindlich sind nur die Vorschriften des Landes.

## Finder Drohne

Beispielbilder aus der Simulation, die Koordinaten sind erfunden.

![Signalsuche](bilder/finder_vorschau.png)
![Position in Zahlen](bilder/finder_zahlen.png)
![Vermuteter Aufschlagpunkt](bilder/finder_absturz.png)

![Suchstrecke für die Karten-App](bilder/finder_strecke.png)

Auf der GPS-Seite schaltet **ENT** weiter: letzter Punkt, vermuteter Aufschlag, Suchstrecke, große Zahlen. Der QR-Code der Ansicht **Strecke** öffnet die [Karten-App](https://dontaskme3d.github.io/) mit Suchstreifen, eigenem Standort und GPX-Speichern ([Quelltext](https://github.com/DontAskMe3D/dontaskme3d.github.io)). Die Adresse steht oben in `ELRS_Finder.lua`.

**Höhe:** Betaflight bis 2025.12 sendet die Höhe über dem Start, 2026.12 die Höhe über dem Meer. Der GPS-Logger merkt sich darum die Höhe beim Armen und zieht sie ab. Fehlt dieser Wert, zeigt der Finder `?m` und rechnet mit 20 m.

Der Aufschlagpunkt ist eine grobe Schätzung aus Tempo, Flugrichtung und Höhe des letzten GPS-Punkts. Das Suchgebiet liegt danach als `/LOGS/suche.gpx` auf der SD-Karte.

## Nicht enthalten

Diese Skripte kommen direkt von ihren Autoren:

- [ELRS-Lua](https://github.com/ExpressLRS/Lua)
- [Betaflight TX Lua Scripts](https://github.com/betaflight/betaflight-tx-lua-scripts)
- [RadioMaster Lap Timer](https://github.com/RadioMasterRC/EdgeTX-LapTimer)

## Lizenz und Dank

Fremder Code steht unter der Lizenz seiner Autoren. Die Texte liegen in [`lizenzen`](lizenzen):

- Die Signalsuche im Finder baut auf dem **ELRS Finder** von [Sunil Chahal](https://github.com/iamsunilchahal/edgetx-lua-scripts-bw) auf.
- **gpslog** stammt von [Marcin Śmidowicz](https://github.com/poweredjj/gpslog) und steht unter der GPLv3. Am 29.12.2026 um den Positionsspeicher erweitert, auch diese Fassung steht unter der GPLv3.
