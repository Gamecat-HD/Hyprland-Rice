# Umsetzungsplan: Menüs minimal

Stand 2026-12-18. Worktree `/home/gamecat/hyprland-rice-menues`, Branch
`menues-minimal` (Basis `main` f60a4d5). Shell-Code:
`config/quickshell/dynamic-island/`, alle Pfade unten relativ dazu.
`/home/gamecat/hyprland-rice` ist die Live-Shell und wird nicht angefasst.

Maßstab ist [`docs/menu-style.md`](../../menu-style.md). Vorher-Bilder:
`docs/mockups/menues-minimal/vorher/`. Zeilennummern gelten für f60a4d5 und
verschieben sich, sobald ein Paket eine Datei geändert hat: immer nach dem
genannten Bezeichner suchen.

Kürzel: **E** = entfernen (gibt es an anderer, mit der Maus erreichbarer
Stelle), **D** = deaktivieren (einzige Stelle: Schalter, Standard aus),
**V** = vereinfachen.

## 1. Vorgaben

- Keine neuen Features, keine neue Optik (Farben, Schrift, Radien bleiben).
- Ein Tastenkürzel zählt nicht als andere Stelle. Alles bleibt mit der Maus bedienbar.
- Sperrbildschirm: Entsperren, Fehlerzeile, Feststelltaste bleiben unberührt.
- Kürzel- und Bedienhinweise verschwinden überall (Abschnitt 4), die Kürzel selbst funktionieren weiter.
- `shell.json` wird nicht von Hand geändert. Wo Vorgaben wechseln, stellt eine einmalige Migration im Code um.

## 2. Getroffene Entscheidungen

Vom Nutzer (verbindlich):

| # | Entscheidung |
|---|---|
| N1 | WLAN/Bluetooth in der Steuerung bleiben als Liste mit Verbinden, Trennen, Neu verbinden und Sprung ins Fenster. Alles Erweiterte nur im Fenster. |
| N2 | Wallpaper-Menü: Farbstil-Leiste weg, Strg+←/→ weg, 3 große Kacheln (~258×145) bei Kartenbreite 1000, Terminal-Sektion ganz weg. |
| N3 | Geänderte Vorgaben kommen über eine einmalige Migration im Code. |
| N4 | Insel-Layout wird komplett entfernt, Notch ist das einzige Layout. |
| N5 | Launcher: `tune`-Knopf weg. Zwischenablage: Rechtsklick-Menü weg, Zeilenknöpfe bleiben. Stift in der Tastenkürzel-Übersicht bleibt. |
| N6 | Kürzel- und Bedienhinweise sind verboten (eigene Regel in `menu-style.md`). Ausnahme: Ansichten, deren Inhalt die Kürzel sind. |

Vom Planer nach Empfehlung der Analysten, sonst die minimalere Variante:

| # | Frage | Entscheidung | Grund |
|---|---|---|---|
| P1 | Dateinamen unter Wallpaper-Kacheln | nur unter der markierten | Empfehlung |
| P2 | Zufall-Knopf in Wallpaper- und Theme-Menü | E | Maus-Stellen: `settings/wallpaper/WallpaperHero.qml:209`, `ColorsPage.qml:115` |
| P3 | Theme-Menü | bleibt, Varianten-Leiste E, Kacheln größer | Analyst schlägt den Umbau vor, nicht das Streichen |
| P4 | Favoritenfilter-Stern im Launcher | D (`launcher.favoritesFilter`) | einzige Stelle |
| P5 | App-Beschreibungen im Launcher | D (`launcher.descriptions`), Zeile dann 36 | Empfehlung |
| P6 | Launcher-Aktionen „Monitore“, „Updates“ | E | Seiten im Fenster |
| P7 | Maße/Größe bei Bildern der Zwischenablage | E | reine Anzeige |
| P8 | Systemwerte in der Übersicht | D über vorhandenes `notch.stats`, Vorgabe aus + Migration | Empfehlung, N3 |
| P9 | Tray-Reihe der Steuerung | bleibt an (einzige Stelle im Notch-Layout), nur Symbole | keine Empfehlung; Maus-Regel |
| P10 | Sortier-Chip Wallhaven | E | Plugin-Einstellung `sorting` im Fenster |
| P11 | Titel-Symbol der Blätter-Seiten | E | Deko |
| P12 | „Nicht stören“ / „Alle löschen“ in der Notch | V: Schalterzeile und Textknopf | Empfehlung |
| P13 | Kopf WLAN/Bluetooth | Zurück, Titel, Zahnrad, Schalter; „Neu suchen“ E, Bluetooth sucht, solange die Ansicht offen ist | Variante B, N1 |
| P14 | Lautstärke/Helligkeit doppelt (Kachel und OSD) | Kacheln bleiben; OSD nur bei Änderung: `osd.hover` Vorgabe aus + Migration | „naheliegend“ laut Analyst |
| P15 | Ton-Ansicht | bleibt die eine Unteransicht; Zeile „Lautstärke“ E; Apps D (`quick.appVolumes`) | keine neue Seite = kein neues Feature |
| P16 | VPN-Anbieterwahl an der Kachel | bleibt; Pfeil nur bei mehr als einem Anbieter; „Eigenen Anbieter hinzufügen…“ E | Empfehlung Einstellungs-Analyst |
| P17 | Kachel „Einstellungen“ im Standard | **bleibt** (Abweichung vom Analysten) | nach N5 ist sie der Maus-Weg ins Fenster; das Zahnrad sitzt nur in Unteransichten |
| P18 | Mikrofon-Regler im Standard | E aus der Vorgabe; Migration nur, wenn `quick.rows` noch der alten Vorgabe entspricht | Ton-Ansicht hat ihn |
| P19 | Kachel-Editor | Pillen „Entfernen“ und „Zurücksetzen“ E; „Verfügbar“-Chips bleiben als Ziehquelle; Segment „Bearbeiten/Layout“ bleibt | Ziehen in die Ablage bzw. Zurücksetzen der Zeile; Reihen frei ziehen wäre ein Feature |
| P20 | Medien: „Zuvor“/„Als Nächstes“, `QueueTag`, Zähler der Warteschlange | E | minimalere Variante |
| P21 | Screenshot-Leiste | „Aufnehmen“ E (Kachel Aufnahme); „Text erkennen“ und „QR-Code“ D (`screenshot.extraTools`) | T/Q sind nur Tasten, also einzige Maus-Stelle |
| P22 | „Nicht stören“ und „Warteschlange offen“ im Fenster | E (`hidden: true`) | Zustände, die das Menü schaltet |
| P23 | „Abmelden“ im Fenster | **bleibt** (Abweichung vom Analysten) | das Power-Menü ist im Notch-Layout nur per Kürzel oder `>` erreichbar, das Fenster ist die Maus-Stelle |
| P24 | „Shell neu starten“ im Fenster | **bleibt** (Abweichung vom Analysten) | die Launcher-Aktion ist nach N5 nur per Tastatur erreichbar |
| P25 | Titelgewicht der Zeilen | 13 px **Normal** überall | eine Zeile in `SettingsRow.qml` statt vieler Editoren; DemiBold bleibt den Überschriften |
| P26 | Tastenkürzel-Seite | Versalien weg, Legende E, Filter-Chips → ein Dropdown, Banner gekürzt, Detail: eine Hauptaktion + ⋮, „Ausführen“ E | Empfehlung A4, N6 |
| P27 | Akkuverlauf | Zeitraum als Dropdown, Pfad-Hinweis E, zwei Kennzahlen („Reicht noch“, „Verbrauch“) | minimalere Variante |
| P28 | Info-Seite | Karte „Plugins“ und Zeile „Shell“ E, Rest bleibt | Empfehlung |
| P29 | Zeilen, die ein Layout brauchen | entfällt mit N4 (keine `requires` auf `appearance.layout` mehr) | – |
| P30 | Konto | Chips bleiben (Wunsch des Nutzers); Zeile „Angemeldet seit“ E | doppelt zum Chip |
| P31 | Launcher-Schalter im Fenster | Abschnitt `launcher` als Gruppe „Launcher“ auf der Seite Notch | keine neue Seite nötig |
| P32 | Hinweis „Passwort eingeben“ am Sperrbildschirm | D (`lock.hint`) | Empfehlung F1 |
| P33 | Zeile „Größe“ in den Optionsfeldern | E, kein Einrasten bei 100 % | Eck-Griffe; Einrasten wäre neu |
| P34 | Farbe/Akzent-Tupfer, Duplizieren-Knopf | bleiben | Empfehlung |
| P35 | „Nur im Editor“ (Plugin `desktop`) | im Fenster sichtbar, Name bleibt | kein Umdrehen der Logik |
| P36 | Rückgängig und Verwerfen-Rückfrage auf dem Desktop | nicht nachrüsten; Unterschied zum Lock-Editor ist dokumentierte Ausnahme | kein neues Feature |
| P37 | Drittel-Raster der Editoren | E | Hilfslinien beim Ziehen |
| P38 | Suchfeld der Widget-Auswahl | bleibt | Empfehlung |
| P39 | Entf-Taste in den Editoren | Entf und Rücktaste in beiden | nimmt nichts weg |
| P40 | Rahmen/Griffe zusammenlegen (R8, R9) | nicht in diesem Umbau | Umbau, kein Menü-Thema |
| P41 | Bluetooth „Geräte ohne Namen anzeigen“ | V: Eintrag im ⋮ der Geräteliste | einzige Stelle |

## 3. Änderungen je Menü

Die Paketnummer in Klammern sagt, wer es umsetzt (Abschnitt 6).

### 3.1 Wallpaper- und Theme-Auswahl (Paket 2)

| Was | Art | Stelle |
|---|---|---|
| Stil-Leiste samt `separator2`, `lockedHint`, `styles`, `pinnedStyle`, `resolvedStyle` | E | `modules/launcher/WallpaperPanel.qml:162-186`, `:472-643` |
| Strg+←/→; `host.cycleStyle` bleibt als leere Funktion (Vertrag der Sektionen) | E | `WallpaperPanel.qml:151-154`, `:272-283` |
| Zufall-Knopf | E | `WallpaperPanel.qml:357-394` |
| Suchzeile → `SearchRow` | V | `WallpaperPanel.qml:225-395` |
| 3 Kacheln: `listHeight 192`, `imageWidth 258` (Bild 258×145), Karte bleibt 1000×243 | V | `WallpaperPanel.qml:57`, `:64`, `WallpaperList.qml:52` |
| Dateiname nur unter der markierten Kachel | V | `WallpaperList.qml:206-224` |
| Terminal-Sektion: `panels.wallpaper` aus dem Manifest, `Section.qml` löschen | E | `plugins/terminal/plugin.json:29-31`, `plugins/terminal/Section.qml` |
| Theme: Varianten-Leiste samt Hinweis | E | `modules/launcher/ThemePanel.qml:230-364` |
| Theme: Zufall-Knopf | E | `ThemePanel.qml:120-157` |
| Theme: Suchzeile → `SearchRow`; `listHeight 173`, `cardHeight 110`, `cardWidth 170`, Kreise mitskalieren | V | `ThemePanel.qml:59-158`, `ThemeList.qml:22`, `:141-172` |
| Wallhaven: Sortier-Chip, `sortings`, `sortOpen` | E | `plugins/wallhaven/Section.qml:84-93`, `:207-275` |
| Wallhaven: Suchzeile → `SearchRow` (Höhe 50, Linie 0.35) | V | `plugins/wallhaven/Section.qml:110-290` |
| Wallhaven: Launcher-Beschreibung „SUPER+ALT+W“ | E (Hinweis) | `plugins/wallhaven/Main.qml:70` |
| Vertrag: `cycleStyle`, `panels.wallpaper` des Terminal-Plugins | Doku | `plugins/README.md:82-90`, `:390`, `plugins/plugin.schema.json` |

### 3.2 Launcher, Zwischenablage, Tastenkürzel-Übersicht (Paket 3)

| Was | Art | Stelle |
|---|---|---|
| Knopf `tune` | E | `modules/launcher/LauncherPanel.qml:313-331` |
| Favoritenfilter-Stern, sichtbar nur mit `Config.launcher.favoritesFilter` | D | `LauncherPanel.qml:333-354` |
| Suchzeile → `SearchRow` | V | `LauncherPanel.qml:254-355` |
| Beschreibung nur mit `Config.launcher.descriptions`; Zeile 36 statt 44. Bei Aktionen und „Als Befehl ausführen“ bleibt sie. | D | `modules/launcher/ResultItem.qml:25`, `:162-191` |
| Balken links an der markierten Zeile | E | `ResultItem.qml:68-83`, `clipboard/ClipRow.qml:123-137` |
| Aktionen „Monitore“, „Updates“ | E | `modules/launcher/LauncherActions.qml:57-63`, `:69-74` |
| Rechtsklick-Menü der Zwischenablage, Datei löschen | E | `modules/launcher/ClipboardPanel.qml:540-575`, `clipboard/ClipMenu.qml` |
| Maße und Größe neben Bildern | E | `clipboard/ClipRow.qml:257-278` |
| Suchzeile → `SearchRow`, Knöpfe → `IconButton`, `ClipIconButton.qml` löschen | V | `ClipboardPanel.qml:267-390`, `clipboard/ClipRow.qml:303-327`, `clipboard/ClipIconButton.qml` |
| Tastenkürzel: Suchzeile → `SearchRow` (Symbol 19 px `fgSurfaceVariant`, Platzhalter „Tastenkürzel suchen…“), Stift als `IconButton` bleibt | V | `modules/launcher/KeybindsPanel.qml:235-318` |
| Leertexte → `EmptyText` | V | `LauncherPanel.qml`, `ClipboardPanel.qml`, `KeybindsPanel.qml:433` |

Power-Menü und pkexec-Dialog: keine Änderung.

### 3.3 Blätter-Seiten der Notch (Pakete 4 und 5)

| Was | Art | Stelle | Paket |
|---|---|---|---|
| Titel-Symbol im Kopf | E | `modules/launcher/ViewPanel.qml:69-76` | 4 |
| `ToolChip`; „Nicht stören“ als Zeile mit `SettingsSwitch`, „Alle löschen“ als `TextButton` (nur mit Nachrichten) | V | `modules/launcher/NotificationsPanel.qml:34-127` | 4 |
| Leertext „Keine Benachrichtigungen“ mittig, `EmptyText` | V | `NotificationsPanel.qml:99` | 4 |
| ✕ je Zeile nur beim Überfahren, Platz bleibt | V | `modules/bar/components/notifications/NotificationRow.qml:265-290` | 4 |
| Zähler der Gruppe nur eingeklappt | V | `notifications/NotificationGroup.qml:99` | 4 |
| CPU-Name über den Balken | E (Info-Seite) | `modules/bar/components/stats/StatsCard.qml:28-38` | 4 |
| Monitor-Reiter nur ab zwei Reitern | V | `plugins/overview/NotchView.qml:196-249` | 4 |
| Quellenwahl nur bei mehr als einer Quelle | V | `modules/bar/components/mediaPlayer/MediaPanel.qml:76-232` | 5 |
| „Warteschlange · %1 weitere“ → „Warteschlange“ | V | `MediaPanel.qml:670` | 5 |
| Etiketten „Zuvor“ / „Als Nächstes“ | E | `MediaPanel.qml:626`, `:640` | 5 |
| `QueueTag` samt Datei | E | `mediaPlayer/QueueRow.qml:169-200`, `QueueTag.qml` | 5 |
| Songtext-Kopf nur als Statuszeile bei „Lade…“ / „Kein Songtext“ | V | `mediaPlayer/LyricsView.qml:98-170` | 5 |

Übersicht (aufgeklappte Notch): nur die Vorgabe `notch.stats` wechselt (Paket 0).

### 3.4 Schnellsteuerung (Paket 6)

| Was | Art | Stelle |
|---|---|---|
| Kopf WLAN/Bluetooth: „Neu suchen“ weg; Bluetooth sucht, solange die Ansicht offen ist | E | `modules/bar/components/settings/PanelHeader.qml:100-105`, `WifiPanel.qml:55-57`, `BluetoothPanel.qml:49-51` |
| Zeilen in der Notch: nur Verbinden (mit Passwortzeile, wenn nötig), Trennen, Neu verbinden. Prüfen, dass `tile: true` nichts Erweitertes zeigt (Frequenz, Passwort ändern, Vergessen, Details, ⋮). | prüfen | `modules/settings/connect/NetworkRow.qml:48-83`, `BluetoothRow.qml:40-42` |
| Ton: Kopf → `PanelHeader` (Titel „Ton“ über `I18n.tr`) | V | `settings/AudioPanel.qml:21-73` |
| Ton: Zeile „Lautstärke“ | E | `AudioPanel.qml:123-131` |
| Ton: gewähltes Gerät = Haken rechts + Text `primary` (kein Rand, Kreis, Radio) | V | `AudioPanel.qml:362-448` |
| Ton: Überschriften → `SectionLabel`, Leertext → `EmptyText` | V | `AudioPanel.qml:112-121`, `:156-165`, `:201-211` |
| Ton: Abschnitt „Apps“ nur mit `Config.quick.appVolumes` | D | `AudioPanel.qml:200-226` |
| Aufnahme-Unterzeile nur während der Aufnahme („Läuft %1“) | V | `settings/SettingsTiles.qml:808-811` |
| No-Sleep-Menü: „Aus“ + Trennlinie weg; ein Text „Unbegrenzt“ | E / V | `SettingsTiles.qml:693-696`, `:757-774` |
| VPN-Menü: „Eigenen Anbieter hinzufügen…“ + Trennlinie weg; Pfeil nur bei mehr als einem Anbieter | E / V | `SettingsTiles.qml:635-690` |
| WLAN-Unterzeile nur SSID, `TextMetrics`-Logik weg | V | `SettingsTiles.qml:118-126`, `:468-479` |
| Pfeilknöpfe: ein Baustein (`IconButton` 34), Knopf nur, wenn er etwas anderes tut als die Kachel; Energie verliert den Pfeil | V | `SettingsTiles.qml:493-527`, `:556-585`, `:932-955` |
| Namen: „WLAN“ statt „Wi-Fi“, „Ton“ statt „Audio“ | V | `SettingsTiles.qml:465`, `modules/services/config/QuickLayout.qml:28-39` |
| Tray-Reihe: immer Kompaktform (nur Symbol), Abstand 10 | V | `modules/bar/components/statusBar/TrayGrid.qml:28-31`, `:150-162` |
| Kachel-Editor: Pillen „Zurücksetzen“ und „Entfernen“ | E | `settings/edit/EditHeader.qml:16-48` |
| Kachel-Editor: Symbol `check_circle` in leerer Ablage; Überschrift → `SectionLabel` | E / V | `settings/edit/EditAvailable.qml:17`, `:129-138` |
| Feste Listenhöhe 268 an einer Stelle | V | `WifiPanel.qml:27`, `BluetoothPanel.qml:22`, `AudioPanel.qml:15`, `Settings.qml:104` |

„Zurücksetzen“ des Kachel-Aufbaus läuft über das Zurücksetzen-Symbol der Zeile
„Aufbau der Karte“ (`SettingsRow`). Paket 6 prüft im Render, dass es bei einer
Zeile mit `editor:` erscheint. Wenn nicht: `TextButton` „Zurücksetzen“ ohne
Symbol in `EditHeader`, nur bei abweichendem Aufbau.

### 3.5 Screenshot-Leiste (Paket 7)

| Was | Art | Stelle |
|---|---|---|
| „Aufnehmen“ | E | `modules/screenshot/ShotToolbar.qml:29` |
| „Text erkennen“, „QR-Code“ nur mit `Config.screenshot.extraTools` | D | `ShotToolbar.qml:27-28` |
| Tastenbuchstabe im Tooltip (`key`) | E (Hinweis) | `ShotToolbar.qml:24-29`, `:82`, `modules/screenshot/ShotButton.qml:16`, `:110-111` |

Die Tasten C/S/E/T/Q/R im Overlay bleiben.

### 3.6 Lock- und Desktop-Editor, Sperrbildschirm (Pakete 8 und 9)

| Was | Art | Stelle | Paket |
|---|---|---|---|
| Zeile „Größe“ | E | `modules/desktop/WidgetOptions.qml:39-41`, `:188-221`; `modules/lock/edit/LockElementOptions.qml:24-31`, `:86-119` | 8 |
| Zeile „Monitor“ nur bei mehr als einem Monitor | V | `WidgetOptions.qml:287-347` | 8 |
| Rückfragen: sicher links, gefährlich rechts | V | `WidgetOptions.qml:126-137`, `modules/desktop/EditBar.qml:148-160` | 8 |
| Uhr/Medien-Karte: eine Zeile „<Name>“ mit Schalter, kein Kopf | V | `LockElementOptions.qml:59-83` | 8 |
| Etikett am Rahmen nur beim Überfahren (nicht gewählt) und beim Skalieren, 11 px | V | `modules/lock/edit/EditHandle.qml:124-144`, `modules/desktop/WidgetHost.qml:262-285` | 8 |
| Einrast-Texte („gleiche Breite“, „Höhe wie %1“) | E (Hinweis) | `WidgetHost.qml:279-282` | 8 |
| Drittel-Raster | E | `modules/lock/edit/EditStage.qml:180-204`, `modules/desktop/DesktopScreen.qml:253-277` | 8 |
| Rechtsklick-Marke auch im Lock-Editor | V | `DesktopScreen.qml:356-377` → `EditStage.qml` | 8 |
| Rücktaste löscht auch im Lock-Editor | V | `EditStage.qml:111-112` | 8 |
| Rückfrage „Anordnung zurücksetzen?“ (ein Text) | V | `modules/lock/edit/LockEditBar.qml:139-142` | 8 |
| Widget-Auswahl: Titel, Schließen-X, Zähler-Pille „N×“ samt `counts`, Überschriften „Grundausstattung“/„Komponenten“ | E | `modules/desktop/WidgetPicker.qml:72-77`, `:116-122`, `:182-204`, `:227-246`, `:330-363` | 8 |
| Hinweis „Passwort eingeben“ nur mit `Config.lock.hint` | D | `modules/lock/LockScreen.qml:62-89`, `:325-341`, `:433-450` | 9 |
| Einstieg Sperre: Zeile „Anordnung“ mit `TextButton` „Bearbeiten“, Statustext weg | V | `modules/settings/LockLayoutEditor.qml:20-68` | 9 |
| Einstieg Desktop: Statustext mit Dateiname weg, `TextButton` „Bearbeiten“ (nicht primary) | V | `modules/settings/DesktopSceneEditor.qml:17-72` | 9 |
| Plugin `desktop`: „(SUPER+ALT+D)“ aus der Beschreibung; `hidden` der Einstellung „Nur im Editor“ aufheben, Untertitel kürzen auf „Widgets nur beim Anordnen zeigen“ | E (Hinweis) / V | `plugins/desktop/plugin.json:9`, `:31-36` | 9 |

Nicht anfassen: PAM, Passwortpuffer, Fehlerzeile, Feststelltaste, `LockNotch.qml`.

### 3.7 Einstellungsfenster (Pakete 0, 10, 11, 12)

| Was | Art | Stelle | Paket |
|---|---|---|---|
| Zähler „%1 Treffer“ der Suche | E | `modules/settings/SettingsCard.qml:1541-1554` | 0 |
| Zeilentitel Normal statt DemiBold | V | `modules/settings/SettingsRow.qml:227` | 0 |
| „0 = nie“/„0 = aus“: Wort am Regler über `meta.zero`, Untertitel weg | V | `SettingsRow.qml:120-122`, `Config.qml:248,252,264,295,296,360,368,376` | 0 |
| Kopfkommentar (altes Mehrspalten-Layout) | Doku | `SettingsCard.qml:32-37` | 0 |
| VPN: Marke „Eingebaut“, Status „Installiert“, Fußtext; Vorlagen als Dropdown „Vorlage“ im Formular; Bearbeiten/Löschen je Anbieter im ⋮; eigene `ActionButton`/`Toggle`/`Field` → Bausteine | E / V | `modules/settings/VpnEditor.qml:236-264`, `:302-319`, `:350-395`, `:709`, `:769`, `:839` | 10 |
| Bluetooth: „Geräte ohne Namen …“ ins ⋮ | V | `modules/settings/BluetoothEditor.qml:175-183` | 10 |
| Klänge: `TextButton` „Datei wählen“, Schrift 13 px, Überschrift über dem Container | V | `modules/settings/SoundsEditor.qml:95-103`, `:138-166` | 10 |
| Akkuverlauf: Zeitraum als `SettingsDropdown`, Pfad-Hinweis weg, zwei Kennzahlen | V / E | `modules/settings/BatteryHistoryEditor.qml:30-35`, `:164-174`, `:230-240`, `:596-621` | 10 |
| Monitore: „Bild spiegeln“ / „Klonen von“, −/+ an der Skalierung weg, eigene Knopf-Kopien → Bausteine | V / E | `modules/settings/MonitorsEditor.qml:299`, `:348`, `:386`, `:812-831`, `:851`, `:874` | 10 |
| Konto: Zeile „Angemeldet seit“ (steht als Chip); „Abmelden“ bleibt | E | `modules/settings/AccountEditor.qml:438-441` | 10 |
| Info: Karte „Plugins“, Zeile „Shell“ | E | `modules/settings/SystemEditor.qml:190-196`, `:199-251` | 10 |
| Updates: Fehler einzeilig „Prüfung fehlgeschlagen“; „Shell neu starten“ bleibt | V | `modules/settings/system/ShellUpdateCard.qml:48`, `:233` | 10 |
| Login: eigene `TextButton`-Kopie → `system/TextButton` | V | `modules/settings/LoginEditor.qml:68` | 10 |
| Tastenkürzel: Versalien/letterSpacing | E | `modules/settings/keybinds/VirtualKeyboard.qml:256-263` | 11 |
| Tastenkürzel: Legende | E | `modules/settings/KeybindsEditor.qml:481-513` | 11 |
| Tastenkürzel: Banner „Neue Kombination für „%1““ und „Freie Taste für „%1“ wählen“ | E (Hinweis) | `KeybindsEditor.qml:418-427` | 11 |
| Tastenkürzel: Filter-Chips → ein `SettingsDropdown` neben dem Suchfeld | V | `modules/settings/keybinds/CommandList.qml:100-134` | 11 |
| Tastenkürzel: Leerzustand ohne Satz | E (Hinweis) | `modules/settings/keybinds/CommandDetail.qml:141` | 11 |
| Tastenkürzel: Detail = „Neu aufnehmen“ + ⋮; „Ausführen“ weg (auch im Kontextmenü) | V / E | `CommandDetail.qml:220-275`, `:346-350`, `:441-520`, `KeybindsEditor.qml:219-252` | 11 |
| Bibliothek: Krümelzeile (Ordnername in den Fenstertitel, Zurück des Kopfs geht eine Ebene hoch) | E | `modules/settings/WallpaperManager.qml:506-559` | 12 |
| Bibliothek: Zähler „%1 Bilder“, Hero „Durchsuchen“, Zufall-Knopf, Erklärtexte in Popover und Leerzustand | E | `WallpaperManager.qml:564`, `:732-747`, `:764-774`, `:1404-1418` | 12 |
| Bibliothek: Detailleiste = „Setzen“ + ⋮ (Verschieben, Stil, Terminal-Look, Papierkorb); eigene Knopf-Kopien → Bausteine | V | `WallpaperManager.qml:269`, `:340`, `:1241`, `:1329-1381`, `:1428-1439` | 12 |
| Plugins: Fehler einzeilig, Versions-Eintrag im ⋮ weg, Texte mit Pfaden, „Eingebaut: …“ und Erklärsatz weg | E / V | `modules/settings/PluginManager.qml:189`, `:248`, `:305-323`, `:767`, `:810`, `:896-904`, `:948`, `:985-987` | 12 |
| Plugin `weather`: IPC-Befehl aus der Beschreibung | E (Hinweis) | `plugins/weather/plugin.json:9` | 12 |

Die Bibliothek braucht für den Ordnernamen im Titel eine Schnittstelle zum Kopf
(`SettingsCard`). Paket 0 legt sie an: `SettingsState.pageTitleOverride`
(string, leer = normaler Titel) und `SettingsState.pageBack` (Funktion oder
`null`), der Kopf in `SettingsCard.qml` wertet beide aus.

### 3.8 Insel-Layout (Pakete 0 und 1)

| Was | Stelle | Paket |
|---|---|---|
| `appearance.layout` aus Adapter und `meta`; alle `requires: { "appearance.layout": … }` | `modules/services/config/Config.qml:92-96`, `:108-112`, `:116-175`, `:316`, `:782` | 0 |
| Schlüssel nur für Pillen: `bar.stats`, `bar.tray`, `bar.settings`, `bar.media`, `bar.notifications`, `bar.workspaces`, `notifications.peekSeconds` | `Config.qml:84`, `:92-96`, `:313-317`, Adapter `bar`/`notifications` | 0 |
| Titel „Notch-Layout“ → „Notch“; Beschreibungen der Kategorien Notch und Leiste | `Config.qml:471`, `modules/settings/SettingsCard.qml:55-56` | 0 |
| Die drei Weichen auf fest „Notch“ stellen, damit zwischen Paket 0 und 1 nichts ins Insel-Layout fällt | `Appearance.qml:42`, `modules/bar/Bar.qml:84`, `modules/bar/components/notch/Notch.qml:41` | 0 |
| Pillen-Loader samt Ankern, `pillSettings`, Weichen `notchMode` | `modules/bar/Bar.qml:36-55`, `:79-110`, `:225-345` | 1 |
| Dateien löschen: `stats/StatsPill.qml`, `statusBar/StatusBar.qml`, `mediaPlayer/MediaPlayer.qml`, `notifications/NotificationPill.qml`, `workspaceSelector/` (3 Dateien), `settings/Wifi.qml`, `settings/VpnIcon.qml`, `settings/Audioslider.qml` | `modules/bar/components/…` | 1 |
| `Settings.qml`: Pillen-Teil (Statuszeile, Ringe, `peek`-Timer, Weiche `embedded`) – es bleibt die eingebettete Karte | `modules/bar/components/settings/Settings.qml:34-37`, `:62`, `:79-91`, `:140-163`, `:171-200`, `:210-380`, `:534` | 1 |
| `Notch.qml`: `docked` auflösen (immer wahr), Knöpfe Wallpaper/Power neben der Uhr, Akku-Ringe der Pille, Aufnahme-Punkt der Pille | `modules/bar/components/notch/Notch.qml:41-350`, `:406-424`, `:584`, `:816-845`, `:1205-1280`, `:1341-1346`, `:1590-1603` | 1 |
| `Surface.nested`, `Appearance.notchLayout`, Farbweiche | `modules/widgets/Surface.qml:44-45`, `Appearance.qml:42`, `modules/launcher/MediaViewPanel.qml:36` | 1 |
| Doku | `NOTCH.md:326 ff.` | 1 |

Vor jedem Löschen: `grep -rn '\b<Name>\b' --include='*.qml' .` muss leer sein.
`TrayMenu.qml`, `NotificationRow/Group`, `StatsCard`, `MediaPanel` bleiben (die
Notch-Seiten nutzen sie). Die Stile `"insel"` der Desktop-Widgets
(`plugins/desktop/widgets/ClockWidget.qml`, `VisualizerWidget.qml`) sind
Widget-Stile, kein Layout, und bleiben.

## 4. Kürzel- und Bedienhinweise: alle Funde

Durchsucht: `config/quickshell/dynamic-island/` samt `plugins/` und `i18n/`
(Begriffe hint, Hinweis, footer, Esc, Enter, ↑ ↓ ← →, Tab, Strg, Ctrl, kbd,
keycap, Tooltip, SUPER+, Klick, Ziehen, Taste). Eine Fußzeile der Art
„↑↓ Navigieren · Enter Öffnen“ gibt es im Code nicht (mehr); in `en.js` liegen
aber noch Reste davon.

| # | Fund | Stelle | Aktion | Paket |
|---|---|---|---|---|
| H1 | „Drücke die neue Kombination für „%1“ – Esc bricht ab“ | `modules/settings/KeybindsEditor.qml:423` | kürzen: „Neue Kombination für „%1““ | 11 |
| H2 | „Klicke eine freie Taste für „%1“ – Super, Strg, Alt und Shift wechseln die Ebene“ | `KeybindsEditor.qml:425` | kürzen: „Freie Taste für „%1“ wählen“ | 11 |
| H3 | „Wähle einen Befehl aus der Liste oder klicke eine belegte Taste.“ | `modules/settings/keybinds/CommandDetail.qml:141` | entfernen | 11 |
| H4 | Tastenbuchstabe im Tooltip der Screenshot-Leiste | `modules/screenshot/ShotButton.qml:110-111`, `ShotToolbar.qml:24-29` | entfernen | 7 |
| H5 | Launcher-Beschreibung „SUPER+ALT+W“ | `plugins/wallhaven/Main.qml:70` | entfernen | 2 |
| H6 | „… je Wallpaper angeordnet (SUPER+ALT+D).“ | `plugins/desktop/plugin.json:9` | Klammer entfernen | 9 |
| H7 | „… (Kachel Desktop-Widgets); einzeln im Optionsfeld des Editors“ | `plugins/desktop/plugin.json:34` | kürzen | 9 |
| H8 | „… oder fest: qs -c dynamic-island ipc call plugins call weather ort "Köln".“ | `plugins/weather/plugin.json:9` | Satz entfernen | 12 |
| H9 | „Passwort eingeben“ unter der Notch am Sperrbildschirm | `modules/lock/LockScreen.qml:331` | Standard aus (`lock.hint`) | 9 |
| H10 | „Stile nur mit Schema „Dynamisch““ | `modules/launcher/WallpaperPanel.qml:500-518`, `ThemePanel.qml:230 ff.` | entfällt mit der Leiste | 2 |
| H11 | „%1 · gleiche Breite“, „%1 · gleiche Höhe“, „ · Breite wie %1“, „ · Höhe wie %1“ | `modules/desktop/WidgetHost.qml:279-282` | entfernen | 8 |
| H12 | Erklärtexte in Popover und Leerzustand der Bibliothek | `modules/settings/WallpaperManager.qml:764-774`, `:1404-1418` | entfernen | 12 |
| H13 | Texte mit Pfaden, „Eingebaut: …“ und Erklärsatz | `modules/settings/PluginManager.qml:810`, `:896-904`, `:948`, `:985-987` | entfernen | 12 |
| H14 | Fußtext zu `sh -c`/polkit | `modules/settings/VpnEditor.qml:387-395` | entfernen | 10 |
| H15 | „6 Geräte ohne Leserecht – in /var/lib/upower nur als root lesbar“ | `modules/settings/BatteryHistoryEditor.qml:164-174` | entfernen | 10 |
| H16 | Untertitel „0 = nie“ / „0 = aus“ | `modules/services/config/Config.qml:248,252,264,295,296,360,368,376` | durch Wort am Regler ersetzen | 0 |
| H17 | Verwaiste Übersetzungen: „Bild anklicken für Details, Doppelklick setzt es als Hintergrund.“ (194), Wallhaven mit „SUPER+ALT+W oder Strg+W“ (1046), Übersicht mit „(SUPER+Tab)“ (1149, 1166), „Klick: hin · Fenster ziehen: verschieben · … · Esc: zu“ (1157), „Fertig – Enter zum Schließen“ (1195), „Ziehen ordnet an, Klick wählt“ (1196), „Klick wählt“ (1197) | `i18n/en.js` | entfernen | 13 |
| H18 | Übersetzungen zu H1–H3, H10, H11 | `i18n/en.js:219`, `:265`, `:984` u. a. | entfernen, sobald der Code sie nicht mehr nutzt | 13 |

Geprüft und **kein** Hinweis (bleibt): „Nochmal drücken“ im Power-Menü
(`PowerPanel.qml:216`, Rückfrage); Tastenkappen in `KeybindsPanel.qml` und auf
der Seite Tastenkürzel samt `KeyTooltip` (Inhalt); Beschriftungen der
Symbolknöpfe dort (`KbIconButton.hint`, benennt den Knopf, kein Kürzel);
Tastennamen in `HyprBinds.qml`/`KeyCapture.qml`; Untertitel „Sonst per Klick“
(`Config.qml:124`, erklärt die Option); Kommentare im Code.

## 5. Einstellungen und Migration

### 5.1 Neue Schlüssel

| Schlüssel | Vorgabe | Seite / Gruppe | Titel (i18n-Schlüssel) | Untertitel |
|---|---|---|---|---|
| `launcher.favoritesFilter` | `false` | Notch / „Launcher“ | „Favoritenfilter“ | „Stern in der Suchzeile“ |
| `launcher.descriptions` | `false` | Notch / „Launcher“ | „App-Beschreibungen“ | – |
| `quick.appVolumes` | `false` | Schnelleinstellungen / „Anzeigen“ | „App-Lautstärken“ | „In der Ton-Ansicht“ |
| `lock.hint` | `false` | Sperren & Standby / „Sperrbildschirm“ | „Passwort-Hinweis“ | – |
| `screenshot.extraTools` | `false` | Leiste / „Screenshot“ | „Text erkennen und QR-Code“ | „Knöpfe in der Screenshot-Leiste“ |
| `system.configVersion` | `2` | – (`hidden: true`) | – | – |

Neuer Abschnitt `launcher`: Alias in `Config.qml:26-47`, `sectionOrder`,
`sectionIcons` (`search`), `sectionMeta` („Launcher“), in
`SettingsCard.categories` bei `notch` (`sections: ["notch", "media", "launcher"]`).
Neuer Abschnitt `screenshot` genauso (`screenshot_region`, „Screenshot“), bei
der Kategorie `bar`.

### 5.2 Geänderte Vorgaben und Sichtbarkeit

| Schlüssel | Alt → Neu | Migration |
|---|---|---|
| `notch.stats` | `true` → `false` | ja |
| `osd.hover` | `true` → `false` | ja |
| `quick.rows` | ohne Zeile `"mic:4"` | nur wenn der gespeicherte Wert exakt der alten Vorgabe entspricht |
| `notifications.dnd` | `hidden: true` | nein (Schlüssel bleibt, `Notifications.qml` nutzt ihn) |
| `media.queueOpen` | `hidden: true` | nein |
| Plugin `desktop`, `hidden` („Nur im Editor“) | im Fenster sichtbar | nein (Paket 9, `plugin.json`) |

### 5.3 Entfernte Schlüssel

`appearance.layout`, `bar.stats`, `bar.tray`, `bar.settings`, `bar.media`,
`bar.notifications`, `bar.workspaces`, `notifications.peekSeconds`.
`bar.workspaceCount` bleibt (`NotchWorkspaces.qml:36`), `bar.battery*` bleiben.
Paket 0 prüft jeden Schlüssel per `grep` gegen den Stand nach Paket 1; was die
Notch doch liest, bleibt. `save()` schreibt über `file.writeAdapter()` nur, was
der Adapter kennt: entfernte Schlüssel verschwinden beim ersten Schreiben von
selbst aus `shell.json`.

### 5.4 Migration (`Config.qml`, Paket 0)

- `readonly property int configVersion: 2` am Singleton, `property int configVersion: 2` im `JsonObject system`.
- In `reread()` nach dem Parsen und **vor** dem Normalisieren (`missingKeys()`/`save()`):
  `const have = parsed.system?.configVersion ?? 1`. Fehlt der Schlüssel, ist es eine Datei von vor dem Umbau.
- Bei `have < root.configVersion` läuft `migrate(parsed, have)` genau einmal:
  1. `adapter.notch.stats = false`
  2. `adapter.osd.hover = false`
  3. `quick.rows`: ist `parsed.quick.rows` gleich der alten Vorgabe (sieben Zeilen mit `"mic:4"`), auf die neue setzen
  4. `adapter.system.configVersion = root.configVersion`, dann `root.save()`
  Die Insel-Schlüssel brauchen keinen Schritt (5.3). `appearance.layout: "insel"` in einer alten Datei wird damit wirkungslos.
- Neue Installation (`FileNotFound`, leere Datei): keine Migration, die Datei entsteht mit Version 2.
- Kaputte Datei (`fileError`): nichts tun, wie bisher.
- Schutz gegen die Schleife Schreiben → Dateiwächter → Lesen: Die Migration hängt an derselben Stelle wie `normalised` und läuft je Start höchstens einmal.
- Künftige Umstellungen: Version hochzählen, einen weiteren `if (have < n)`-Block anhängen.

Prüfen in der Sandbox mit `PRE` (ändert nur das Wegwerf-HOME): eine alte
`shell.json` mit `"layout": "insel"`, `"stats": true`, ohne `configVersion`
hinlegen, `notch-shot` rendern, danach muss die Übersicht ohne Systemwerte und
im Notch-Layout erscheinen.

### 5.5 Neue und geänderte Texte (`i18n/en.js`, Paket 0)

Paket 0 trägt alle ein; die übrigen Pakete benutzen **nur** diese Texte. Fehlt
einem Paket ein Text, meldet es ihn an Paket 13, statt `en.js` anzufassen.

| Deutsch | Englisch |
|---|---|
| „Launcher“ | “Launcher” |
| „Favoritenfilter“ | “Favorites filter” |
| „Stern in der Suchzeile“ | “Star in the search row” |
| „App-Beschreibungen“ | “App descriptions” |
| „App-Lautstärken“ | “App volumes” |
| „In der Ton-Ansicht“ | “In the sound view” |
| „Passwort-Hinweis“ | “Password hint” |
| „Screenshot“ | “Screenshot” |
| „Text erkennen und QR-Code“ | “Text recognition and QR code” |
| „Knöpfe in der Screenshot-Leiste“ | “Buttons in the screenshot toolbar” |
| „Notch“ (Abschnittstitel) | “Notch” |
| „Ton“ | “Sound” |
| „WLAN“ | “Wi-Fi” |
| „Unbegrenzt“ | “Unlimited” |
| „Läuft %1“ | “Running %1” |
| „Nie“ / „Aus“ | “Never” / “Off” |
| „Tastenkürzel suchen…“ | “Search shortcuts…” |
| „Wallhaven suchen…“ | “Search Wallhaven…” |
| „Keine Benachrichtigungen“ | “No notifications” |
| „Anordnung“ | “Arrangement” |
| „Anordnung zurücksetzen?“ | “Reset arrangement?” |
| „Neue Kombination für „%1““ | “New combination for “%1”” |
| „Freie Taste für „%1“ wählen“ | “Pick a free key for “%1”” |
| „Filter“ | “Filter” |
| „Zeitraum“ | “Period” |
| „Vorlage“ | “Template” |
| „Bild spiegeln“ | “Mirror image” |
| „Klonen von“ | “Clone from” |
| „Prüfung fehlgeschlagen“ | “Check failed” |
| „Widgets nur beim Anordnen zeigen“ | “Show widgets only while arranging” |
| „Widgets auf dem Hintergrund, je Wallpaper angeordnet.“ | “Widgets on the background, arranged per wallpaper.” |
| Wetter-Beschreibung ohne IPC-Satz | entsprechend gekürzt |

Schon vorhanden und weiter benutzt: „Bearbeiten“, „Nicht stören“, „Alle
löschen“, „Abbrechen“, „Zurücksetzen“, „Keine Treffer“, „Warteschlange“,
„Nur im Editor“. Paket 0 prüft jeden Eintrag gegen `en.js` und legt nur
Fehlendes an. Verwaiste Einträge löscht erst Paket 13.

## 6. Arbeitspakete

Reihenfolge: **0 → 1 → (2 bis 12 parallel) → 13**. Parallele Pakete ändern
ausschließlich ihre eigenen Dateien. `Config.qml`, `i18n/*`, `SettingsCard.qml`,
`SettingsRow.qml`, `SettingsState.qml` und `modules/widgets/*` gehören Paket 0
(bzw. 13 für das Aufräumen). Jedes Paket: eigener Commit, davor
`python i18n/check.py` (0 fehlen) und die genannten Renders.

### Paket 0: Fundament (zuerst, allein) · Schwierigkeit 4

**Ziel:** Alle Schlüssel, die Migration, alle Texte und die gemeinsamen
Bausteine stehen, bevor jemand ein Menü anfasst.

**Dateien (nur dieses Paket):**
`modules/services/config/Config.qml`, `i18n/en.js`, `i18n/check.py` (falls nötig),
`modules/settings/SettingsCard.qml`, `modules/settings/SettingsRow.qml`,
`modules/settings/SettingsState.qml`,
neu `modules/widgets/SearchRow.qml`, `IconButton.qml`, `EmptyText.qml`, `SectionLabel.qml`;
je eine Zeile in `Appearance.qml:42`, `modules/bar/Bar.qml:84`,
`modules/bar/components/notch/Notch.qml:41` (Weiche fest auf Notch).

**Schritte:**
1. Bausteine nach `menu-style.md` 3.2, 3.5, 3.9, 3.11 anlegen. `SearchRow`: Properties `icon`, `iconColor`, `placeholder`, `text` (Alias), `default property alias` für den rechten Bereich, Signale für Tasten wie in den sechs bisherigen Suchzeilen (`LauncherPanel.qml:254-355` als Vorlage); der Fokus bleibt Sache des Verwenders. `IconButton`: `icon`, `size` (30|34), `active`, `danger`, `filled`, Signal `clicked`. Eigene Dateien mit `required property`, keine Inline-Komponenten.
2. Neue Abschnitte und Schlüssel aus 5.1, Vorgaben aus 5.2, `hidden` für `notifications.dnd` und `media.queueOpen`.
3. Insel aus der Konfiguration: 5.3 und 3.8 (Zeilen „Paket 0“), alle `requires` auf `appearance.layout` streichen (andere Bedingungen im selben Objekt bleiben).
4. Migration nach 5.4.
5. `meta.zero` (Wort bei 0) in `SettingsRow.formatNumber`, Untertitel „0 = …“ streichen (H16).
6. `SettingsRow.qml:227` auf `Font.Normal`; Zähler „%1 Treffer“ und Kopfkommentar in `SettingsCard.qml`; `pageTitleOverride`/`pageBack` in `SettingsState` und im Kopf.
7. Texte aus 5.5 in `en.js`.

**Abhängigkeiten:** keine.

**Prüfung:** `python i18n/check.py`. `settings-shot`: `notch` (Gruppe „Launcher“, keine Layout-Zeile, nichts gedimmt), `bar` (keine Gruppe „Module“, Gruppe „Screenshot“), `quick` (Gruppe „Anzeigen“), `lock` (Zeile „Passwort-Hinweis“, Regler zeigen „Nie“), `alerts` (kein „Nicht stören“), `bluetooth` (Titel nicht mehr fett). `notch-shot`: `collapsed`, `overview` (ohne Systemwerte), `apps` unverändert lauffähig. Migrationstest mit `PRE` (5.4). Log mit `LOG=40` auf „is not a type“ und „undefined“ prüfen.

### Paket 1: Insel-Layout entfernen (nach 0, allein) · Schwierigkeit 4

**Ziel:** Kein Code-Pfad für das Insel-Layout mehr.

**Dateien:** `modules/bar/Bar.qml`, `modules/bar/components/notch/Notch.qml`,
`modules/bar/components/settings/Settings.qml`, `modules/widgets/Surface.qml`,
`Appearance.qml`, `modules/launcher/MediaViewPanel.qml` (Zeile 36), `NOTCH.md`;
löschen: `modules/bar/components/stats/StatsPill.qml`, `statusBar/StatusBar.qml`,
`mediaPlayer/MediaPlayer.qml`, `notifications/NotificationPill.qml`,
`workspaceSelector/WorkspaceSelector.qml`, `Workspace.qml`, `SpecialWorkspaces.qml`,
`settings/Wifi.qml`, `settings/VpnIcon.qml`, `settings/Audioslider.qml`.

**Schritte:** Tabelle 3.8 (Zeilen „Paket 1“). In `Notch.qml` `docked` durch
`true` ersetzen und die toten Zweige streichen, nicht nur die Property
stehen lassen. `Settings.qml`: `embedded` entfällt, die Karte ist immer
eingebettet; `ControlPanel.qml` setzt `embedded: true` dann wirkungslos, die
Zeile räumt Paket 6 ab. `DemandRequest`-Bedingungen in `Bar.qml:96-110`
auf den Notch-Zweig kürzen.

**Abhängigkeiten:** Paket 0.

**Prüfung:** `grep -rnE 'notchMode|notchLayout|\.docked\b|pillSettings|"insel"' --include='*.qml' modules Appearance.qml` zeigt nur noch `Surface.docked` (Form der Karte) und nichts aus `Config`. `notch-shot`: alle Zustände (Abschnitt 7) rendern wie in `vorher/`, bis auf die Systemwerte. Log ohne „is not a type“, „Cannot read property“.

### Paket 2: Wallpaper, Theme, Wallhaven, Terminal-Sektion · Schwierigkeit 3

**Dateien:** `modules/launcher/WallpaperPanel.qml`, `WallpaperList.qml`, `ThemePanel.qml`, `ThemeList.qml`, `Carousel.qml`;
`plugins/wallhaven/Section.qml`, `WallhavenList.qml`, `Main.qml`;
`plugins/terminal/plugin.json`, `plugins/terminal/Section.qml` (löschen);
`plugins/README.md`, `plugins/plugin.schema.json`; `docs/notch-shot/shot.sh` (nur der Kommentar zu `wallpaper:terminal`).

**Schritte:** Tabelle 3.1. `Carousel.visibleItems` braucht eine ungerade Zahl (3 ganze + 2 angeschnittene Kacheln). `host.listHeight`/`host.imageWidth` weiter an die Wallhaven-Sektion reichen. `LauncherState.wallpaperSection` nicht anfassen (gehört Paket 3); ohne Manifest-Eintrag bietet das Menü die Terminal-Sektion nicht mehr an.

**Abhängigkeiten:** 0, 1.

**Prüfung:** `notch-shot` `wallpaper`, `theme`, `wallpaper:wallhaven`, Breite 1100. Karte 1000 breit, 3 Kacheln, keine Leiste unten, höchstens ein Knopf je Plugin in der Suchzeile, Name nur unter der Mitte. `wallpaper:terminal` darf kein Bild mit Sektion mehr liefern. Mit `PRE` ein festes Schema setzen: kein Hinweistext, keine Höhenänderung.

### Paket 3: Launcher, Zwischenablage, Tastenkürzel-Übersicht · Schwierigkeit 3

**Dateien:** `modules/launcher/LauncherPanel.qml`, `ResultItem.qml`, `LauncherActions.qml`, `LauncherState.qml`, `LauncherFavorites.qml`, `ClipboardPanel.qml`, `KeybindsPanel.qml`, `clipboard/ClipRow.qml`; löschen `clipboard/ClipMenu.qml`, `clipboard/ClipIconButton.qml`.

**Schritte:** Tabelle 3.2. Nach dem Entfernen des Rechtsklick-Menüs die Masken-/Reserve-Logik dafür in `ClipboardPanel.qml` mit abräumen.

**Abhängigkeiten:** 0, 1.

**Prüfung:** `notch-shot` `apps`, `clipboard`, `keys`. Suchzeile: Lupe, Feld, sonst nichts (Launcher); Zeilen 36 hoch ohne Untertitel; Markierung nur als Fläche. Mit `PRE` `launcher.descriptions`/`favoritesFilter` auf `true`: Stern und Untertitel erscheinen. `>` zeigt die Aktionen ohne „Monitore“/„Updates“.

### Paket 4: Notch-Seiten Benachrichtigungen, System, Workspace-Übersicht · Schwierigkeit 2

**Dateien:** `modules/launcher/ViewPanel.qml`, `NotificationsPanel.qml`, `SystemPanel.qml`, `modules/bar/components/notifications/NotificationRow.qml`, `NotificationGroup.qml`, `modules/bar/components/stats/StatsCard.qml`, `StatRow.qml`, `plugins/overview/NotchView.qml`.

**Schritte:** Tabelle 3.3 (Paket 4).

**Abhängigkeiten:** 0, 1.

**Prüfung:** `notch-shot` `notifications`, `system`, `media`, `control` (Kopf ohne Symbol auf allen vier), `plugin:overview` (ein Monitor: keine Reiter). Auf „Benachrichtigungen“ steht nur noch eine Glocke (rechts im Kopf).

### Paket 5: Medien · Schwierigkeit 2

**Dateien:** `modules/bar/components/mediaPlayer/MediaPanel.qml`, `LyricsView.qml`, `QueueRow.qml`, `QueueList.qml`, `VinylCover.qml`, `MediaButton.qml`; löschen `QueueTag.qml`. (`MediaViewPanel.qml` gehört nach Paket 1 niemandem mehr und bleibt unverändert.)

**Schritte:** Tabelle 3.3 (Paket 5).

**Abhängigkeiten:** 0, 1.

**Prüfung:** `notch-shot` `media` (Leerzustand). Befüllte Zustände zeigt die Sandbox nicht (kein MPRIS): Quellenwahl, Warteschlange und Songtext am Code gegenlesen und nach dem Merge live ansehen.

### Paket 6: Schnellsteuerung · Schwierigkeit 4

**Dateien:** `modules/bar/components/settings/SettingsTiles.qml`, `Settings.qml`, `PanelHeader.qml`, `WifiPanel.qml`, `BluetoothPanel.qml`, `AudioPanel.qml`, `TileMenu.qml`, `DeviceList.qml`, `LevelSlider.qml`, `OverhangGuard.qml`, `edit/*`; `modules/bar/components/statusBar/TrayGrid.qml`, `TrayMenu.qml`; `modules/launcher/ControlPanel.qml`; `modules/services/config/QuickLayout.qml`; `modules/settings/QuickTilesEditor.qml`; `modules/settings/connect/*`.

**Schritte:** Tabelle 3.4. `SettingsTiles.qml` (1288 Zeilen) dient Steuerung **und** Kachel-Editor: nach jeder Änderung beide rendern. `QuickLayout.qml:34`: die Kachel „Einstellungen“ bleibt in der Vorgabe (P17). `connect/*` nur ändern, wenn `tile: true` noch etwas Erweitertes zeigt; die Zeilen ohne `tile` (Fenster) bleiben, wie sie sind.

**Abhängigkeiten:** 0, 1 (Paket 1 hat `Settings.qml` vom Pillen-Teil befreit).

**Prüfung:** `notch-shot` `control`; `settings-shot` `quick`, `network`, `bluetooth`. Kacheln: Unterzeilen ohne „ · “, Pfeil nur bei Unteransicht oder Menü, Tray nur Symbole. Editor: keine Pille, Ablage ohne Symbol. WLAN-, Bluetooth- und Ton-Ansicht zeigt die Sandbox nur leer (kein D-Bus): Kopf (Zurück, Titel, Zahnrad, Schalter) prüfen, Listen nach dem Merge live.

### Paket 7: Screenshot-Leiste · Schwierigkeit 1

**Dateien:** `modules/screenshot/ShotToolbar.qml`, `ShotButton.qml`, `ScreenshotView.qml`.

**Schritte:** Tabelle 3.5.

**Abhängigkeiten:** 0.

**Prüfung:** Kein eigener Render-Zustand. Am Code prüfen: Leiste hat drei Knöpfe, mit `screenshot.extraTools` fünf; die Tasten T/Q/R wirken weiter (`ScreenshotView.qml`, Tastenbehandlung unverändert). Nach dem Merge live ansehen.

### Paket 8: Lock- und Desktop-Editor · Schwierigkeit 3

**Dateien:** `modules/desktop/WidgetOptions.qml`, `WidgetPicker.qml`, `WidgetHost.qml`, `DesktopScreen.qml`, `EditBar.qml`, `EditRow.qml`, `EditButton.qml`; `modules/lock/edit/EditStage.qml`, `EditHandle.qml`, `LockEditBar.qml`, `LockElementOptions.qml`, `EditWindow.qml`.

**Schritte:** Tabelle 3.6 (Paket 8). Die Namen `confirmReset`, `confirmDelete`, `confirmDrop` behalten (Harness). Jede Änderung an Etikett und Raster an beiden Stellen (`EditHandle.qml` und `WidgetHost.qml`, `EditStage.qml` und `DesktopScreen.qml`).

**Abhängigkeiten:** 0.

**Prüfung:** `lock-shot` mit `SELECT=clock|media|widget|leer` und `CONFIRM=1`; `desktop-shot` mit und ohne `CONFIRM=1`. Keine Rasterlinien, „Uhr“ steht einmal, Optionsfeld ohne „Größe“, Auswahl beginnt mit dem Suchfeld und hat ein Raster ohne Überschriften, Rückfragen: „Abbrechen“ links.

### Paket 9: Sperrbildschirm-Hinweis und Einstiege · Schwierigkeit 2

**Dateien:** `modules/lock/LockScreen.qml`, `modules/settings/LockLayoutEditor.qml`, `modules/settings/DesktopSceneEditor.qml`, `plugins/desktop/plugin.json`.

**Schritte:** Tabelle 3.6 (Paket 9). In `LockScreen.qml` nur die Sichtbarkeit des Hinweises an `Config.lock.hint` binden; Timer, PAM und Puffer nicht anfassen.

**Abhängigkeiten:** 0.

**Prüfung:** `settings-shot` `lock`, `plugin:desktop`: je eine Zeile mit Textknopf „Bearbeiten“, kein Dateiname, kein Statustext, Schalter „Nur im Editor“ sichtbar. Sperrbildschirm selbst hat keinen Render: Diff gegenlesen, dass außer der Sichtbarkeit nichts geändert ist.

### Paket 10: Einstellungsseiten (VPN, Bluetooth, Klänge, Akku, Monitore, Konto, Info, Login) · Schwierigkeit 3

**Dateien:** `modules/settings/VpnEditor.qml`, `BluetoothEditor.qml`, `NetworkEditor.qml`, `SoundsEditor.qml`, `BatteryHistoryEditor.qml`, `MonitorsEditor.qml`, `AccountEditor.qml`, `SystemEditor.qml`, `LoginEditor.qml`, `modules/settings/system/ShellUpdateCard.qml`.

**Schritte:** Tabelle 3.7 (Paket 10). Eigene Knopf-/Schalter-/Feld-Kopien durch `system/TextButton`, `SettingsSwitch`, `account/AccountField`, `SettingsMenuButton` ersetzen (diese Bausteine selbst nicht ändern).

**Abhängigkeiten:** 0.

**Prüfung:** `settings-shot` `network`, `bluetooth`, `alerts`, `battery`, `monitors`, `account`, `info`, `login`. Keine Pille mit Symbol + Text, kein Pfad, keine Marke „Eingebaut“. Dropdowns und ⋮ fehlen im Bild (Overlay): am Code prüfen.

### Paket 11: Seite Tastenkürzel · Schwierigkeit 4

**Dateien:** `modules/settings/KeybindsEditor.qml`, `modules/settings/keybinds/*`.

**Schritte:** Tabelle 3.7 (Paket 11), H1–H3. Die Tastatur-Ansicht und die Tastenkappen bleiben (Inhalt der Seite).

**Abhängigkeiten:** 0.

**Prüfung:** `settings-shot` `keybinds` (1400×900 und 1000×700). Keine Legende, keine Chip-Reihe, keine Versalien, Leerzustand ohne Satz. Aufnahme und „Auf Tastatur wählen“ lassen sich nicht rendern: Banner-Texte am Code prüfen, nach dem Merge einmal live aufnehmen.

### Paket 12: Bibliothek und Plugin-Verwaltung · Schwierigkeit 4

**Dateien:** `modules/settings/WallpaperManager.qml`, `PluginManager.qml`, `modules/settings/wallpaper/*`, `plugins/weather/plugin.json`.

**Schritte:** Tabelle 3.7 (Paket 12). Ordnername über `SettingsState.pageTitleOverride`, Zurück über `SettingsState.pageBack` (aus Paket 0); beim Verlassen der Seite beide zurücksetzen. Der Zufall-Knopf im Hero (`wallpaper/WallpaperHero.qml:207-210`) **bleibt**: er ist die Maus-Stelle, auf die sich P2 stützt.

**Abhängigkeiten:** 0.

**Prüfung:** `settings-shot` `@wallpapers`, `look`, `@colors`, `@plugins`, `plugin:weather`. Bibliothek: eine Navigationsebene, kein Zähler, kein Hero-Knopf „Durchsuchen“. Detailleiste und geöffneter Ordner sind im Render nicht erreichbar: am Code prüfen.

### Paket 13: Abschluss (zuletzt, allein) · Schwierigkeit 2

**Ziel:** Aufräumen, was erst nach allen Paketen geht, und der Nachher-Satz.

**Dateien:** `i18n/en.js`, `docs/settings-style.md`, `docs/menu-style.md`, `docs/*-shot/shot.sh` und `harness.qml` (nur wenn ein Zustand entfallen ist), `README.md`, `README.de.md`, `docs/mockups/menues-minimal/nachher/*`.

**Schritte:**
1. Verwaiste Übersetzungen löschen (H17, H18 und alles, was die Pakete freigesetzt haben): jeden deutschen Schlüssel aus `en.js` per `grep -rF` in `*.qml`, `*.json`, `*.js` suchen, was nirgends vorkommt und nicht aus `Config.meta` stammt, fliegt raus. Danach `python i18n/check.py`.
2. Nachgemeldete Texte der Pakete eintragen.
3. `settings-style.md`: Abschnitt „Noch nicht nach diesem Stil geprüft“ auf den Rest kürzen, Vermerk zu `StylePreview.qml` streichen (wird von `SettingsMenu.qml:163` benutzt), Insel/Notch-Layout aus dem Text nehmen.
4. README: Layout-Umschaltung und Screenshots des Insel-Layouts entfernen, falls erwähnt.
5. Alle Renders nach Abschnitt 7, Vergleich mit `vorher/`.

**Abhängigkeiten:** 2 bis 12.

## 7. Prüfung

> **Warnung:** `qs` nie außerhalb der Sandbox starten. Der Harness beendet
> sich mit `pkill -x qs`; außerhalb von `bwrap` (eigener PID-Namespace) würde
> das die laufende Live-Shell beenden. Immer nur über die `shot.sh`-Skripte
> rendern, nie die `qs`-Zeile daraus von Hand ausführen, nie
> `qs -p <worktree>` oder `qs -c dynamic-island` zum Testen starten.

```bash
cd /home/gamecat/hyprland-rice-menues
export SRC=/home/gamecat/hyprland-rice-menues/config/quickshell/dynamic-island
export OUT=/home/gamecat/hyprland-rice-menues/docs/mockups/menues-minimal/nachher
N=$OUT

# Notch: shot.sh <zustand> <datei> [b h], Bild landet in $OUT
for s in collapsed overview media control notifications system power apps clipboard keys theme wallpaper auth; do
    docs/notch-shot/shot.sh "$s" "notch-$s.png"
done
docs/notch-shot/shot.sh wallpaper:wallhaven notch-wallpaper-wallhaven.png
docs/notch-shot/shot.sh plugin:overview     notch-plugin-overview.png

# Einstellungsfenster: shot.sh <seite> <datei> [b h]
for p in look notch bar quick alerts network bluetooth battery lock monitors keybinds region info account users login; do
    docs/settings-shot/shot.sh "$p" "settings-$p.png"
done
docs/settings-shot/shot.sh @plugins    settings-plugins.png
docs/settings-shot/shot.sh @wallpapers settings-wallpapers.png
docs/settings-shot/shot.sh @colors     settings-colors.png
for id in desktop overview terminal wallhaven weather; do
    docs/settings-shot/shot.sh "plugin:$id" "settings-plugin-$id.png"
done

# Lock- und Desktop-Editor: shot.sh <pfad.png> [b h]
docs/lock-shot/shot.sh "$N/lock-editor.png"
SELECT=media  docs/lock-shot/shot.sh "$N/lock-editor-media.png"
SELECT=widget docs/lock-shot/shot.sh "$N/lock-editor-widget.png"
SELECT=leer   docs/lock-shot/shot.sh "$N/lock-editor-leer.png"
CONFIRM=1     docs/lock-shot/shot.sh "$N/lock-editor-confirm.png"
docs/desktop-shot/shot.sh "$N/desktop-editor.png"
CONFIRM=1 docs/desktop-shot/shot.sh "$N/desktop-editor-confirm.png"
```

Die Dateinamen entsprechen denen in `vorher/`, damit sich die Paare direkt
vergleichen lassen. Welche Zustände der Notch-Harness kennt, steht in
`docs/notch-shot/harness.qml` (`STATE` = `collapsed`, `overview` oder ein
Modus aus `LauncherState`); `theme` und `wallpaper` vor dem ersten Lauf dort
gegenprüfen. Ein Lauf scheitert ab und zu ohne Bild: wiederholen. Mit `LOG=40`
gibt das Skript die letzten Log-Zeilen aus.

Worauf achten:

1. Log ohne „is not a type“, „Cannot read property“, „Unable to assign“.
2. Prüfliste aus `menu-style.md` Abschnitt 5 je Bild.
3. Kein Menü ist höher als vorher; Wallpaper-Karte bleibt 1000×243.
4. `python config/quickshell/dynamic-island/i18n/check.py`: 0 fehlen.
5. `grep -rnE 'Esc bricht|SUPER\+|Doppelklick|ipc call' --include='*.qml' --include='*.json' config/quickshell/dynamic-island | grep -v '^\S*:\s*//'` zeigt keinen angezeigten Text mehr (Kommentare und Manifest-Felder `keybinds` ausgenommen).

Was die Sandbox nicht zeigt (kein D-Bus, MPRIS, Hyprland, kein Overlay):
Dropdowns, ⋮-Menüs, WLAN-/Bluetooth-/Ton-Listen, Musik, Benachrichtigungen,
Tray, Sperrbildschirm, Screenshot-Leiste. Diese Stellen nach dem Merge in die
Live-Shell einmal von Hand durchgehen (neue Dateien:
`dynamic-island shell -k; dynamic-island shell -d`).

## 8. Risiken und offene Punkte

- **Launcher-Aktionen ohne Maus-Weg (N5):** Ohne `tune` öffnet nur noch `>` die Aktionsliste. Die Aktionen selbst (Shell neu laden, Wallpaper, Theme, Power …) haben damit teils keinen Maus-Weg mehr. Vom Nutzer so entschieden; die Kachel „Einstellungen“ bleibt deshalb im Standard (P17).
- **Zwischenablage (N5):** „Ganz anzeigen“ geht nach dem Entfernen des Rechtsklick-Menüs nur noch mit Tab.
- **Wallpaper/Theme/Power aus der Notch:** Mit dem Insel-Layout fallen die Knöpfe neben der Uhr weg (`Notch.qml:816-845`). Im Notch-Layout gab es sie nie; Maus-Wege sind das Fenster (Aussehen, Farben). Für das Power-Menü gibt es im Notch-Layout keinen Maus-Weg (`showPower` ruft nur der Insel-Knopf auf) – das ist der heutige Stand, kein neuer Verlust, sollte der Nutzer aber wissen. Deshalb bleiben „Abmelden“ und „Shell neu starten“ im Fenster (P23, P24).
- **Screenshot „Aufnehmen“ (P21):** Annahme, dass die Kachel „Aufnahme“ dieselbe Bereichsaufnahme starten kann. Wenn nicht, gehört der Knopf zu `screenshot.extraTools`.
- **Seite für `screenshot.extraTools`:** liegt mangels eigener Seite unter „Leiste“. Passt nur mäßig.
- **Theme-Menü (P3):** behalten, obwohl es ohne Empfehlung auch ganz entfallen könnte.
- **Migration:** `quick.rows` wird nur bei unveränderter Vorgabe umgestellt; wer sein Raster angepasst hat, behält den Mikrofon-Regler. `osd.hover` und `notch.stats` werden bei allen einmalig ausgeschaltet.
- **Entfernte Schlüssel (5.3):** `bar.workspaces` und `notifications.peekSeconds` sind nach `grep` nur in Pillen benutzt; Paket 0 prüft das vor dem Streichen noch einmal.
- **Zeilennummern** aus den Analysen sind nicht alle gegen den Code gegengeprüft (vor allem `Settings.qml`, `Notch.qml`, `WallpaperManager.qml`, `keybinds/*`).
- **Größte Brocken:** Paket 1 (`Notch.qml`, 1634 Zeilen, `docked` an rund 50 Stellen), Paket 6 (`SettingsTiles.qml`), Paket 11, Paket 12.
- **`SearchRow`:** sechs Suchzeilen mit je eigener Tastenlogik. Der Baustein übernimmt nur das Aussehen; wer mehr hineinzieht, riskiert Fokus-Fehler (exklusiver Fokus der Notch, Commit c94e363).
