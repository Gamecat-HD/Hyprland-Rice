# Stil aller Menüs (dynamic-island)

Stand 2026-12-18, Branch `menues-minimal`. Gilt für **jedes** Menü der Shell:
Notch und Launcher, Schnellsteuerung, Einstellungsfenster, Sperrbildschirm,
Lock- und Desktop-Editor, Plugin-Ansichten. Was nur das Fenster betrifft
(Leiste links, `GroupCard`, `Config.meta`, Arbeitsweise), steht weiter in
[`settings-style.md`](settings-style.md). Widerspricht sich etwas, gilt diese Datei.

Ziel: weniger Elemente, klare Hierarchie, mehr Platz für Inhalt. Farben,
Schrift und Radien bleiben, wie sie sind.

Code: `config/quickshell/dynamic-island/`, Pfade unten relativ dazu.
Umsetzung: `docs/superpowers/plans/2026-12-18-menues-minimal.md`.

## 1. Grundregeln

| # | Regel |
|---|---|
| G1 | **Eine Funktion, ein sichtbares Element.** Gibt es sie schon an einer anderen Stelle, die mit der **Maus** erreichbar ist, wird das Element entfernt. |
| G2 | **Ein Tastenkürzel zählt nicht als andere Stelle.** Alles muss mit der Maus bedienbar bleiben. |
| G3 | Ist es die einzige Stelle, wird das Element **deaktiviert**: Schalter, Standard aus, im Einstellungsfenster einschaltbar (Ablauf in `settings-style.md`, „Inhalt und Ordnung“). |
| G4 | **Menüs zeigen das Häufige** (auswählen, schalten, verbinden). **Verwalten steht im Fenster** (anlegen, ändern, löschen, Details). Menüs dürfen ins Fenster springen, das Fenster öffnet keine Menüs. |
| G5 | Ein Menü **endet mit seinem Inhalt**: keine Fußleiste, keine Statuszeile, kein Hinweis darunter. |
| G6 | Notch ist das einzige Layout. Es gibt keine Leisten-Pillen und keine Einstellung, die von einem Layout abhängt. |
| G7 | Sperrbildschirm: Entsperren, Fehlerzeile, Feststelltaste, Schütteln und Statusfarbe werden nie entfernt oder abschaltbar gemacht. |

## 2. Anti-KI-Look

Die Menüs dürfen nicht aussehen wie von einer KI zusammengesetzt.

> **Verboten: Kürzel- und Bedienhinweise.**
> Keine Fuß- oder Hinweiszeile, die Tastenkürzel in kleinem Text auflistet
> („↑↓ Navigieren · Enter Öffnen · Esc Schließen“), nirgends und in keiner Größe.
> Ebenso verboten: Tastenbuchstaben in Tooltips, Kürzel in Beschreibungen
> („… (SUPER+ALT+D)“), IPC-Befehle im Text, Sätze wie „Klick wählt, Doppelklick
> setzt“, „Esc bricht ab“, „Wähle einen Befehl aus der Liste“.
> Die Kürzel selbst bleiben funktionsfähig, nur ihre Anzeige verschwindet.
> **Ausnahme:** Ansichten, deren Inhalt die Kürzel sind: die Seite Tastenkürzel im
> Fenster und die Tastenkürzel-Übersicht der Notch (`launcher/KeybindsPanel.qml`).

Ebenfalls verboten:

- Chip- und Pillen-Wolken für Auswahl → Dropdown im Fenster.
- Pillen mit Symbol + Text für jede Aktion → Textknopf, Schalter oder ⋮.
- Erklär-Fußtexte, Dateipfade und Dateinamen als Text, Rohwerte („0 = nie“), ASCII-Umlaute.
- Untertitel, die den Titel wiederholen; Überschriften, die so heißen wie die Seite oder der Knopf, der sie geöffnet hat.
- Etiketten für Offensichtliches („Zuvor“, „Als Nächstes“, „Eingebaut“, „Installiert“).
- Deko-Symbole vor Titeln; mehrere Markierungen für denselben Zustand.
- ALL-CAPS, letterSpacing als Deko.
- Zähler ohne Nutzen (siehe 3.10).
- Dauerhaft sichtbare Leisten, Raster oder Legenden für seltene Zustände.

Erlaubt bleiben: Untertitel, die eine Option oder ein Verhalten erklären,
Fehler, Lösch-Rückfragen, Live-Status, Symbole, die einen Zustand zeigen.

## 3. Regeln mit Werten und Baustein

Farben über `Colors.*`, Dauer und Radien über `Appearance.*`, Schrift nur über
`Config.font` / `Config.displayFont`. `alpha(x, a)` meint `Colors.alpha(Colors.x, a)`.

### 3.1 Kopfzeile

| Fall | Werte | Baustein |
|---|---|---|
| Menü mit Suche | Die Suchzeile ist der Kopf, kein Titel darüber. | `modules/widgets/SearchRow.qml` (neu) |
| Blätter-Seite der Notch (Medien, Steuerung, Benachrichtigungen, System) | Höhe 34, Titel 13 px `fgSurface` mittig, **kein Symbol**; rechts Seitenpunkte und Glocke. | `modules/launcher/ViewPanel.qml` |
| Unteransicht (WLAN, Bluetooth, Ton) | Höhe 36, Zurück links, Titel 14 px DemiBold, rechts optional Neu suchen (`refresh`, dreht während der Suche; nur WLAN/Bluetooth), höchstens **ein** weiterer Symbolknopf (Zahnrad = Sprung ins Fenster) und **ein** Schalter. | `modules/bar/components/settings/PanelHeader.qml` |
| Menü mit eindeutigem Inhalt (Power, pkexec, Kachel-Menü, Widget-Auswahl) | kein Kopf | – |
| Fenster | Titel 24 px Medium, Zurück nur auf Unterseiten, rechts ⋮ und Schließen. Keine zweite Navigationszeile (Krümel) darunter. | `modules/settings/SettingsCard.qml` |

Nie im Titel: Zähler, Status, der Name des Knopfs, der das Menü geöffnet hat.

### 3.2 Suchzeile

| Teil | Wert |
|---|---|
| Höhe | 50 |
| Symbol links | 19 px, `fgSurfaceVariant`, 16 px Rand (primary nur im Befehlsmodus `>` des Launchers) |
| Feld | 14 px, `fgSurface` |
| Platzhalter | „… suchen…“ mit Auslassungspunkten, `alpha(fgSurfaceVariant, 0.7)` |
| Rechts | höchstens **ein** fester Symbolknopf (30 px, 10 px Rand); dazu je Plugin-Sektion einer |
| Linie darunter | 1 px `alpha(outline, 0.35)` |

Baustein: `modules/widgets/SearchRow.qml` (neu) für alle Notch-/Launcher-Menüs
und Plugin-Sektionen. Im Fenster und in Editoren ist ein Suchfeld ein
`settings/account/AccountField` (Höhe 30, Radius 8).

### 3.3 Listenzeile

| Art | Höhe | Schrift | Radius | Baustein |
|---|---|---|---|---|
| Ergebnis ohne Untertitel | 36 | 13 px | 10 | `launcher/ResultItem.qml`, `launcher/clipboard/ClipRow.qml` |
| Ergebnis mit Untertitel | 44 | 13 px + 11 px `fgSurfaceVariant` | 10 | `launcher/ResultItem.qml` |
| Gerät/Netz in der Steuerung | 52 | 13 px + 11 px | wie Baustein | `settings/connect/DeviceRow.qml` (`tile: true`), auch für Ton-Geräte |
| Menüeintrag | 32 | 12 px | 8 (Karte 12) | `bar/components/settings/TileMenu.qml` |
| Zeile im Fenster | 50, mit Untertitel 60 | 13 px + 11 px | Container 16 | `settings/SettingsRow.qml` |

Listen: Abstand der Zeilen 2, Rand der Liste 6. Rechts in einer Zeile genau
ein Bedienelement; bei mehreren die Reihenfolge **Schalter → ⋮ → ›**, fehlende
Plätze bleiben frei. Knöpfe einer Zeile erscheinen nur an der markierten oder
überfahrenen Zeile, ihr Platz bleibt reserviert.

### 3.4 Markierung

Je Zustand genau **ein** Mittel, nie Fläche + Balken + Rand + Symbol zusammen.

| Zustand | Mittel |
|---|---|
| Cursor in einer Liste (Tastatur oder Hover, wandert) | Fläche `alpha(primary, 0.14)`. Hover setzt die Auswahl, es gibt keinen zweiten Hover-Ton. Kein Balken links. |
| Gewählt/aktiv als Zustand (verbundenes Gerät, aktive Seite der Leiste) | Fläche `alpha(primary, 0.18)` |
| Gewählte Option in einem Menü oder Dropdown | Haken rechts, Text in `primary` |
| Hover ohne Auswahl (Zeilen, Knöpfe) | `alpha(fgSurface, 0.04)` auf Zeilen, `alpha(fgSurface, 0.1)` auf Symbolknöpfen |
| Gewähltes Symbol | gefüllt (außer Symbole, die gefüllt zum Klumpen werden) |

### 3.5 Symbolknopf

| Größe | Wo | Symbol |
|---|---|---|
| 30 px, rund | Kopfzeilen, Suchzeile, Listenzeilen | 18 px |
| 34 px, rund | in Kacheln der Steuerung | 18 px |

Farbe `fgSurfaceVariant`, aktiv `primary`, Hover `alpha(fgSurface, 0.1)`,
gefährlich `error`. Ein Knopf steht nur da, wenn er etwas anderes tut als die
Fläche, auf der er sitzt (kein Pfeil als Deko). Kein Tooltip mit Tastenbuchstabe.

Baustein: `modules/widgets/IconButton.qml` (neu, `size: 30 | 34`). Er ersetzt
`launcher/clipboard/ClipIconButton.qml`, die Inline-Knöpfe der Suchzeilen, die
Knöpfe in `PanelHeader` und `MiniButton` samt Handkopien in `SettingsTiles.qml`.
Ausnahmen mit eigenem Maß: Editor-Leisten (`desktop/EditButton.qml`) und die
Screenshot-Leiste (`screenshot/ShotButton.qml`).

### 3.6 Textknopf statt Pille

| Fall | Werte | Baustein |
|---|---|---|
| Aktion (Zeile, Menü, Rückfrage) | Höhe 30, Radius 8, `alpha(fgSurface, 0.08)`, Text 12 px Medium, **kein Symbol** | `settings/system/TextButton.qml` |
| Hauptaktion | `filled` (`primary` / `fgPrimary`), höchstens eine je Ansicht | dito |
| Sichtbare Nebenaktion | `tonal` (`alpha(primary, 0.24)`, Text `primary`) | dito |
| Gefährlich | `danger`, immer mit Rückfrage (3.12) | dito |
| Große Aktion, nur im Fenster | Höhe 48, Radius 24, `alpha(primary, 0.14)` | Hero in `settings/wallpaper/WallpaperHero.qml` |
| Seltene Aktionen | im ⋮ | `settings/SettingsMenuButton.qml` |
| An/Aus | Schalter 40×22 (`primary` an, `alpha(fgSurface, 0.18)` aus) | `settings/SettingsSwitch.qml` |
| Auswahl aus mehreren Werten | Dropdown | `settings/SettingsDropdown.qml` |

Eine Pille (Radius = halbe Höhe) ist nie ein Knopf für eine Aktion. Eigene
Kopien (`ActionButton`, `Toggle`, `Quiet`, `Field`, `ToolChip`, `KbChip`)
werden beim Anfassen der Datei durch diese Bausteine ersetzt.

### 3.7 Chips

Chips sind nur in diesen vier Fällen erlaubt:

| Fall | Stelle |
|---|---|
| Live-Status | Geräte-Akkus der Übersicht (`notch/BatteryGlance.qml`), Systemwerte falls eingeschaltet (`notch/SystemGlance.qml`) |
| Ziehquelle | „Verfügbar“ im Kachel-Editor (`bar/components/settings/edit/EditAvailable.qml`) |
| Reiter, sobald es mindestens zwei gibt | Monitore der Workspace-Übersicht (`plugins/overview/NotchView.qml`) |
| Ausdrücklich gewollt | Konto-Chips unter dem Login (`settings/AccountEditor.qml`) |

Nie für eine Auswahl (→ Dropdown), nie für Aktionen (→ Textknopf), nie als
Filterleiste (→ Dropdown), nie zwei Chip-Reihen direkt untereinander.

### 3.8 Regler

| Wo | Bauart | Baustein |
|---|---|---|
| Kachel der Steuerung | 54 hoch, Fläche = Füllung | `bar/components/settings/LevelSlider.qml` |
| Liste (Ton: Mikrofon, Apps) | Spur 8 px mit Name und Prozent | `LevelRow` in `bar/components/settings/AudioPanel.qml` |
| Rand des Bildschirms | senkrecht, Griff mit Symbol | `osd/OsdSlider.qml` |
| Fenster | Regler der Zeile | `settings/SettingsRow.qml` |
| Nur Anzeige | Balken 6 px | `bar/components/stats/StatRow.qml` |

Prozentzahlen stehen nur dort, wo man stellt. Derselbe Wert hat je Ansicht
einen Regler. Das Mausrad wirkt nur direkt auf dem Regler. Hat 0 eine
Bedeutung, zeigt der Regler das Wort („Nie“, „Aus“) statt „0 min“ plus
Erklärung (`meta.zero` in `Config.meta`).

### 3.9 Leertexte

12 px, `fgSurfaceVariant`, mittig im Inhaltsbereich, ohne Symbol, ohne
Anleitung, ohne Pfad. Ein Wortlaut je Sache:

| Sache | Text |
|---|---|
| Suche ohne Ergebnis | „Keine Treffer“ |
| Benachrichtigungen | „Keine Benachrichtigungen“ |
| Zwischenablage | „Verlauf ist leer“ |
| Medien | „Nichts spielt gerade“ |
| Kalender | „Keine Termine“ |

Baustein: `modules/widgets/EmptyText.qml` (neu).

### 3.10 Zähler

Eine Zahl steht nur, wenn sie sich live ändert **und** nicht daneben abzählbar
ist: Punkt mit Zahl an der Glocke und am Sperrbildschirm, „App · 3“ an einer
**eingeklappten** Gruppe von Benachrichtigungen, Prozent am Akku. Keine Zähler
in Titeln, Überschriften, Rückfragen, Suchfeldern („12 Treffer“, „%1 Bilder“,
„· 12 weitere“, „2×“), keine Maße und Dateigrößen in Listen.

### 3.11 Überschriften und Etiketten

| Fall | Werte | Baustein |
|---|---|---|
| Abschnitt in einem Notch-Menü | 11 px DemiBold `fgSurfaceVariant`, nur wenn es mindestens zwei Abschnitte gibt | `modules/widgets/SectionLabel.qml` (neu) |
| Gruppe im Fenster | 13 px DemiBold `fgSurfaceVariant` über dem Container | `settings/GroupCard.qml` |
| Unterzeile einer Kachel | ein Zustand in einem Wort oder Namen, nichts hinter „ · “ | `bar/components/settings/SettingsTiles.qml` |
| Etikett am Rahmen im Editor | 11 px, nur beim Überfahren eines nicht gewählten Elements und beim Skalieren („Uhr · 120 %“) | `lock/edit/EditHandle.qml`, `desktop/WidgetHost.qml` |

Der Name eines Elements steht einmal. Begriffe haben eine Schreibweise:
„WLAN“, „Benachrichtigungen“, „Ton“.

### 3.12 Rückfragen

- An Ort und Stelle (die Zeile oder Leiste wechselt), kein eigenes Fenster.
- Ein Text, der mit „?“ endet, ohne Zähler und ohne Aufzählung („Anordnung zurücksetzen?“).
- **Sichere Aktion links** („Abbrechen“, schlichter Textknopf), **gefährliche rechts** (`danger`).
- Bei Kacheln und Symbolknöpfen: zweiter Klick mit geändertem Text („Nochmal drücken“, „Verlauf leeren?“).

Bausteine: `settings/system/TextButton.qml`, in Editor-Leisten
`desktop/EditButton.qml`. Die Property-Namen `confirmReset`, `confirmDelete`,
`confirmDrop` bleiben (Render-Harness).

### 3.13 Abstände

| Was | Wert |
|---|---|
| Rand einer Liste in der Karte | 6 |
| Rand und Abstand im Kachelraster (auch Tray-Reihe) | 10 |
| Rand einer Karte mit Text, Reglern oder Formular | 14 |
| Rand eines Dialogs (pkexec) | 20 |
| Abstand zwischen Listenzeilen | 2 |
| Trennlinie unter dem Kopf | 1 px `alpha(outline, 0.35)` |
| Trennlinie zwischen Zeilen im Fenster | 1 px `alpha(outline, 0.15)`, 16 px eingerückt |
| Fläche einer Gruppe | `alpha(fgSurface, 0.04)`, kein Rand |
| Kartenbreiten der Notch | 620 (Launcher, Zwischenablage), 660 (Power), 1000 (Wallpaper, Theme), Blätter-Seiten `pageWidth` |
| Editor-Leiste | Höhe 46, Radius 14, 36 px vom Rand |

Auf der Bühne eines Editors ist dauerhaft nichts außer Rahmen und Leiste.
Hilfslinien erscheinen nur während der Geste.

### 3.14 Schrift und Gewicht

| Rolle | Größe | Gewicht |
|---|---|---|
| Seitentitel im Fenster | 24 px | Medium |
| Titel einer Unteransicht | 14 px | DemiBold |
| Suchfeld | 14 px | Normal |
| Titel einer Zeile, Kachel, eines Ergebnisses | 13 px | **Normal** |
| Überschrift einer Gruppe (Fenster) | 13 px | DemiBold |
| Text auf Knöpfen, Menüeinträge, Leertexte | 12 px | Medium (Knopf), sonst Normal |
| Untertitel, Abschnitt im Notch-Menü, Etikett | 11 px | Normal, Abschnitt DemiBold |

Kleiner als 11 px wird kein Text gesetzt. DemiBold tragen nur Überschriften,
nie Zeilentitel (`SettingsRow` wird auf Normal angeglichen).

## 4. Bausteine auf einen Blick

| Zweck | Baustein |
|---|---|
| Suchzeile | `modules/widgets/SearchRow.qml` (neu) |
| Symbolknopf | `modules/widgets/IconButton.qml` (neu) |
| Leertext | `modules/widgets/EmptyText.qml` (neu) |
| Abschnitt im Notch-Menü | `modules/widgets/SectionLabel.qml` (neu) |
| Textknopf | `modules/settings/system/TextButton.qml` |
| Schalter | `modules/settings/SettingsSwitch.qml` |
| Dropdown | `modules/settings/SettingsDropdown.qml` |
| ⋮-Menü | `modules/settings/SettingsMenuButton.qml` (Popup `SettingsMenu.qml`) |
| Menü an einer Kachel | `modules/bar/components/settings/TileMenu.qml` |
| Kopf einer Unteransicht | `modules/bar/components/settings/PanelHeader.qml` |
| Kopf einer Blätter-Seite | `modules/launcher/ViewPanel.qml` |
| Geräte- und Netzzeile | `modules/settings/connect/DeviceRow.qml` |
| Textfeld | `modules/settings/account/AccountField.qml` |
| Passwortfeld | `modules/widgets/PasswordField.qml` |
| Zeile und Knopf in Editoren | `modules/desktop/EditRow.qml`, `EditButton.qml` |

Neue Dateien brauchen nach dem Merge einen Neustart der Shell
(`dynamic-island shell -k; dynamic-island shell -d`).

## 5. Prüfliste für ein Menü

1. Steht irgendwo ein Kürzel, ein Bedienhinweis oder eine Fußzeile? → weg.
2. Gibt es jedes Element nur einmal, und geht alles mit der Maus?
3. Kopf nach 3.1, höchstens ein Knopf in der Suchzeile?
4. Je Zustand eine Markierung, je Zeile ein Bedienelement?
5. Pillen nur nach 3.7, Aktionen als Textknopf?
6. Kein Zähler, kein Pfad, kein Etikett für Offensichtliches?
7. Rückfragen: sicher links, gefährlich rechts?
8. Texte über `I18n.tr`, `python i18n/check.py` ohne Fehlende?
9. Vorher/Nachher gerendert (`docs/*-shot/shot.sh`)?
