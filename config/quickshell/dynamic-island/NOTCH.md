# Notch – Struktur & Erweiterung

Dokumentation der Notch-Komponente im Quickshell `dynamic-island` Setup.
Stand: Oktober 2026

---

## 1. Wo die Notch im Projekt liegt

```
quickshell/dynamic-island/
├── shell.qml                      # Einstiegspunkt (ShellRoot: Wallpaper, Bar, SettingsWindow)
├── Colors.qml                     # Farb-Singleton (pragma Singleton)
├── Appearance.qml                 # Gestalt-Singleton: Rundung, Rand, Schatten, Bewegung
├── themes/
│   ├── current                    # Textdatei mit aktivem Theme-Namen ("ink")
│   ├── ink.json / synthwave.json  # statische Theme-Fallbacks
└── modules/
    ├── bar/
    │   ├── Bar.qml                # PanelWindow pro Monitor → enthält die Notch
    │   └── components/
    │       ├── notch/             # ← DIE NOTCH
    │       │   ├── Notch.qml      # zentrale Komponente (376 Zeilen)
    │       │   ├── Clock.qml      # Uhr im oberen Band
    │       │   ├── DatePanel.qml  # Datums-Karussell + anstehende Termine (Hover-Inhalt)
    │       │   ├── DayColumn.qml  # einzelne Tagesspalte im Karussell (+ Terminpunkt)
    │       │   ├── ReminderCard.qml # Erinnerungskarte (Events.reminderFired)
    │       │   └── EdgeFade.qml   # Farbverlauf an den Karussell-Rändern
    │       ├── mediaPlayer/       # MediaPanel (Inhalt des Untermenues Medien)
    │       ├── notifications/     # Zeilen/Gruppen des Untermenues Benachrichtigungen
    │       ├── settings/          # Settings (Karte der Steuerung), SettingsTiles, WifiPanel …
    │       ├── stats/             # StatsCard (Untermenue System)
    │       └── statusBar/         # TrayGrid/TrayMenu (Tray in der Steuerung)
    ├── launcher/                  # LauncherPanel, WallpaperPanel, ThemePanel, CalendarPanel, LauncherState
    ├── services/                  # Singletons: audio, config, media, theme, calendar (Events), …
    ├── widgets/                   # Surface (Karten-Flaeche), Morph/Fade (Behaviors), EventRow, MonthGrid
    └── settings/                  # SettingsWindow
```

Es gibt **keine qmldir-Dateien** – Singletons (`Colors`, `Config`, `LauncherState`) werden über
`qs.modules.*`-Imports und `pragma Singleton` aufgelöst.

---

## 2. Aufbau der Notch (Notch.qml)

### 2.1 API nach außen (Zeilen 23–29)

Alle Werte kommen von `Bar.qml`:

```qml
required property real cardRadius
readonly property bool containsMouse: hoverSensor.hovered
readonly property alias clock: clock
```

### 2.2 Zustand

```qml
property bool expanded: false                                            // einziger mutabler Zustand
readonly property var hostScreen: notch.QsWindow.window?.screen ?? null
readonly property bool launcherOpen: LauncherState.open && LauncherState.screen === hostScreen
readonly property bool wallpaperOpen: launcherOpen && LauncherState.mode === "wallpaper"
readonly property bool themeOpen: launcherOpen && LauncherState.mode === "theme"
readonly property bool appsOpen: launcherOpen && !wallpaperOpen && !themeOpen
readonly property bool open: expanded || launcherOpen
```

**Zwei Öffnungsquellen teilen sich dieselbe Karte:**
1. **Hover** → Datums-Karussell (`expanded`)
2. **Launcher** (Drag nach unten oder Button) → Launcher/Wallpaper/Theme-Panel

Der Launcher hat Vorrang: `onLauncherOpenChanged: if (launcherOpen) expanded = false` (Z. 89).

### 2.3 Größenrechnung (Zeilen 50–67)

```qml
collapsedHeight: parent.height - verticalMargin
collapsedWidth:  clock.implicitWidth + 50

readonly property real expandedWidth: launcherOpen ? Math.max(collapsedWidth, launcherWidth)
                                                   : Math.max(collapsedWidth, panel.outerWidth)
readonly property real expandedHeight: launcherOpen ? launcherTop + launcherHeight
                                                    : collapsedHeight + clockDropMax + panel.outerHeight
```

- `maxDrop` (Z. 64) = **Maximalreserve**, die `Bar.qml` für die Fensterhöhe braucht
  (Maximum aus DatePanel + allen Launcher-Panels).
- Jedes Panel meldet selbst `outerWidth` / `outerHeight` / `maxOuterHeight`.

### 2.4 Öffnen/Schließen (Zeilen 74–106)

Zwei `Timer`:
- `openTimer`: 200 ms Verweilen → `expanded = true`
- `closeTimer`: 250 ms Nachlauf → `expanded = false` (außer `panel.dragging`)

Auslöser ist ein **`HoverSensor`** am Dateiende (Z. 373–375) – bewusst `HoverHandler`
statt `MouseArea`, damit klickbare Kinder den Hover nicht blockieren.

Animationen (Z. 108–113): `Behavior on width/height` mit
`NumberAnimation { duration: 220; easing.type: Easing.OutCubic }`.
Alles Ein-/Ausblenden läuft über `opacity` + `visible: opacity > 0` mit 160 ms Fade.
`clockDrop` (7 px): Die Uhr rutscht beim Aufklappen nach unten.

### 2.5 Die `pill` – sichtbares Herzstück

Ein `Surface` (modules/widgets, siehe Abschnitt 6) mit adaptivem Radius:

```qml
radius: Math.min(height / 2, maxRadius)   // Pille wird zur Karte ab 2 x radius Höhe
```

Verlauf, Rand und Schatten bringt Surface mit; die Kinder liegen in dessen Karte (`clip`).

**Enthaltene Elemente:**

| Element | Zeilen | Funktion |
|---|---|---|
| `DragHandler launcherDrag` | 129–148 | Zug nach unten (Schwelle 55 px) → `LauncherState.show(screen)` |
| `Clock` | 150–166 | Uhr im oberen Band, `y` hängt an `clockDrop`; aufgeklappt in `Colors.primary` |
| `mediaArt` / `mediaBars` | | Live-Activity: Cover links, 3 Cava-Pegel rechts, solange `Media.playing` (Schalter `bar.notchMedia`); nur eingeklappt |
| `NotchBatteryRing` | | Akku-Ring entlang der Kante (`notch.batteryStyle` "ring", nur eingeklappt) |
| `bell` | | Glocke oben rechts → Untermenue Benachrichtigungen |
| `DatePanel` (`id: panel`) | 308–321 | Datums-Karussell |
| `LauncherPanel` (`id: launcher`) | 323–335 | `active: notch.appsOpen` |
| `WallpaperPanel` (`id: wallpapers`) | 337–349 | `active: notch.wallpaperOpen` |
| `ThemePanel` (`id: themes`) | 351–363 | `active: notch.themeOpen` |
| `ReminderCard` (`id: reminderView`) | | Erinnerungskarte (`Events.reminderFired` → `showReminder`), 8 s, Überfahren hält sie, Klick öffnet den Termin; ganz unten in jeder Vorrang-Kette (`reminderOpen`) |
| Countdown in `compactRight` | | eingeklappt statt des Datums: `event` + `Events.countdown.label` („Jetzt“ bei Beginn) in `primary` (`Config.notch.reminder`), verdrängt die Pegel; das Cover bleibt |

> Hinweis: Die Medien-Karte ist das Untermenue „Medien“ der Notch (`MediaViewPanel` → `MediaPanel`).

### 2.6 Die Panel-Dateien

**Clock.qml** (23 Zeilen): Reines `Text`-Label, `SystemClock` mit `precision: SystemClock.Minutes`,
Format `"HH:mm"`. Positionierung/Animation macht komplett die Notch.

**DatePanel.qml** – **Referenzmuster für Panels**. Seine Schnittstelle zur Notch:

```qml
property real topOffset: 0           // wo in der Karte das Panel beginnt
property real cardRadius: 18
property real inset: 2
property Item gestureArea: panel     // Fläche fürs Mausrad (Notch reicht die ganze Karte rein)
property bool dragEnabled: true

readonly property real outerWidth: implicitWidth + inset * 2
readonly property real outerHeight: implicitHeight + inset
readonly property bool dragging: dragHandler.active   // hält die Notch offen

property int dayOffset: 0            // Notch setzt das beim Zuklappen zurück (Notch.qml Z. 87)
```

Innerhalb: `WheelHandler` mit Hi-Res-Akkumulation, `DragHandler` für horizontales Ziehen,
`Repeater` mit `model: panel.sideColumns * 2 + 1` über `DayColumn`, zwei `EdgeFade`-Vignetten.
Mit angemeldetem Kalender und `notch.events` ist der Streifen 44 statt 40 px hoch, und
`DayColumn` setzt an Tagen mit Terminen einen 3-px-Punkt unter die Pille. Darunter hängt nur
auf heute (`dayOffset === 0`) eine Liste mit dem, was gleich ansteht (`Column` + `Repeater`
mit `EventRow`, höchstens zwei Zeilen à 36 px, rollt nicht); sonst endet die Karte mit dem
Streifen. Die Listenhöhe folgt der Anzahl Zeilen 150 ms verzögert (`listDelay`), die Notch
morpht über ihr `Morph on height` hinterher. `needVisible()` lädt beim Tageswechsel und beim
Start den sichtbaren Bereich (±7 Tage) über `Events.need` nach; das Mausrad dreht überall
die Tage. Tippen auf einen Tag (`TapHandler` je Spalte, nur Tippen – wer zieht, gibt die Geste
an den `DragHandler`) oder auf eine Zeile meldet `dayActivated(day)`; die Notch öffnet damit
die Kalenderseite (`LauncherState.showCalendar(screen, day)`). Klick und Zeigecursor gibt es nur,
wenn die Kalenderseite in der Reihe steht (`dayClicks: LauncherState.calendarPage`, also
angemeldet und `notch.pageCalendar` an); sonst tut der Klick nichts, auch `showCalendar` nicht.

**DayColumn.qml**: Wochentag + Datums-Pille. Styling folgt dem Abstand zur Mitte
(`opacity: [1, 0.72, 0.48, 0.3, 0.18][distance]`), heute = `Colors.error` (rot),
Fokus = `Colors.primary`.

**EdgeFade.qml**: `Rectangle` mit horizontalem `Gradient` (Kartenfarbe → transparent,
36 px), `mirrored` + `cornerRadius` (damit der Verlauf die runde Ecke nicht rechteckig füllt).
Wird **ausschließlich** von DatePanel genutzt.

### 2.7 Termine, Erinnerungen und Kalenderseite (seit Dezember 2026)

**Grundlage.** Der anbieterneutrale Kern-Singleton `modules/services/calendar/Events.qml`
hält Termine, Kalender, Zustand und die nächste Erinnerung; ein Plugin (für Google Kalender
`plugins/google-calendar/`) meldet sich mit `Events.register(source)` an. Ohne angemeldete
Quelle ist `Events.available` falsch, und Notch, Kalenderseite und Erinnerungen verhalten sich
wie vorher. Die reine Rechenlogik (Tage, Wortlaute, Erinnerungszeiten) steht in
`modules/services/calendar/eventlogic.js`. Eine Terminzeile ist `modules/widgets/EventRow.qml`:
36 px hoch, Radius 10, links optional ein 6-px-Kalenderpunkt (nur bei mindestens zwei
angezeigten Kalendern), Zeit in fester 78-px-Spalte (11 px, laufender Termin in `primary`),
Titel 13 px mit Auslassung. Vergangene Termine von heute sind auf Deckkraft 0,45 gedimmt
(kommt nur auf der Kalenderseite vor), Hover legt `alpha(fgSurface, 0.04)` darunter; die ganze
Zeile ist klickbar (`activated(event)`; `interactive: false` nimmt Klick, Cursor und Hover). Die Kalenderseite ruft damit `Events.activate(event)`
(in Teil 1 noch ohne Handler), die Übersicht öffnet die Kalenderseite.

**Schalter in `Config.qml`** (Notch-Seite, `meta`):

| Schlüssel | Gruppe | Vorgabe | Wirkung |
|---|---|---|---|
| `notch.events` | Aufgeklappt | an | Anstehende Termine (laufend oder in 2 h) und Punkte in der Übersicht; wirkt nur mit angemeldetem Kalender |
| `notch.reminder` | Eingeklappt | an | Countdown eingeklappt statt des Datums; wirkt nur mit angemeldetem Kalender |
| `notch.pageCalendar` | Seiten | an | Blätter-Seite „Kalender“ in der Reihe; ohne angemeldeten Kalender fällt sie aus `LauncherState.views` |

**Übersicht (`DatePanel`, `DayColumn`).** Die Liste unter dem Streifen zeigt nur, was gleich
ansteht: Der Streifen steht auf heute, und heute läuft gerade ein Termin mit Uhrzeit oder
beginnt in den nächsten 2 Stunden (`startMs <= now + 2 h` und `endMs > now`). Höchstens zwei
Zeilen: laufende zuerst, dann die nächsten, jeweils nach Beginn (bei Gleichstand in der
gelieferten Reihenfolge); vorbei und ganztägig nie, auch bei 20 Terminen am Tag nicht
(`L.overviewEvents(events, now, windowMs, max)`). Nichts ist gedimmt, die Zeit eines laufenden
Termins steht in `primary`, der Kalenderpunkt nur bei `Events.multiColor`. Neu gerechnet wird
mit `Events.now` jede Minute (nur der heutige Tag); die Zeilen werden nur neu gebaut, wenn sich
die Auswahl wirklich ändert (Vergleich in `syncEvents()`). So erscheint die Liste 2 h vor einem
Termin und verschwindet mit seinem Ende. Gedreht auf einen anderen Tag: keine Liste, die Punkte
bleiben; die Höhe der Karte folgt um 150 ms verzögert. Ein Klick auf einen Tag im Streifen oder
auf eine Zeile öffnet die Kalenderseite mit diesem Tag (Zeilen: heute); ist sie abgeschaltet
(`notch.pageCalendar`), tut der Klick nichts und es gibt keinen Zeigecursor. `LauncherState.calendarDay`
trägt den Tag, `CalendarPanel` liest und leert ihn beim Entstehen. Außerhalb des Grundfensters
wird nachgeladen, bis dahin keine Punkte. Die Reihenfolge in der Übersicht bleibt Streifen, Termine,
„Jetzt läuft“, Systemwerte, Akkus.

**Erinnerungskarte (`ReminderCard.qml`).** Symbol `event` in einem 38-px-Kreis
`alpha(primary, 0.18)`, daneben Titel 13 px `fgSurface` (ohne Titel: „(Ohne Titel)“) und
Unterzeile 11 px `fgSurfaceVariant`. Rand 14, 9 px unter der Uhr, Breite `pageWidth` (548),
kein Kopf, keine Knöpfe, kein Tastaturfokus. Ein Klick ruft `Events.activate` und schließt
die Karte. Sie steht 8 s offen; solange der Zeiger auf der Notch liegt, läuft die Zeit nicht,
beim Verlassen beginnen die 8 s neu. `reminderOpen` gehört zu `open`, `reminderShown` gilt nur
bei eingeklappter, freier Notch (`!expanded && !launcherOpen && !authOpen`); alles, was die
Notch öffnet, schließt die Karte sofort. Der `Connections`-Handler auf `Events.reminderFired`
prüft `reminderAllowed`: Notch zu, Host-Schirm ist der fokussierte Schirm, kein Vollbild
(`LauncherState.fullscreenOn`), kein Game Mode (`SessionModes.gameMode`), kein „Nicht stören“
(`Notifications.dnd`), keine bereits offene Karte. Was nicht darf, wird nicht nachgeholt.
Die Uhr bleibt als Überschrift (1,3×) über der Karte sichtbar.

**Countdown eingeklappt.** Rechts in `compactRight` stehen statt des Datums Symbol `event`
(14 px) und `Events.countdown.label` („now“ → `I18n.tr("Jetzt")`) in `primary`, 12 px Medium;
gerechnet wird nur für Termine mit Uhrzeit ab 60 Minuten vor Beginn, ab dem Beginn eine Minute
lang „Jetzt“, dann wieder das Datum. Der Titel steht eingeklappt nie da. Der Countdown hängt an
zwei Bedingungen: `Config.notch.reminder` muss an sein (Notch liest `Events.countdown` sonst
nicht), und `Events.countdown` ist leer, sobald `Events.remindable` falsch ist. `remindable`
verlangt eine Quelle mit eingeschaltetem Plugin-Schalter „Erinnerungen“
(`Events.remindersOn`, also `source.reminders !== false`), eine nicht abgelaufene Anmeldung
(`state !== "auth"`) und einen frischen Stand (Cache jünger als 24 h); ohne Quelle oder ohne
Netz mit älterem Cache bleibt es ebenfalls leer. Außerdem überspringt `eventlogic.countdown`
ganztägige Termine und Termine ohne Erinnerung: Bei der Vorlaufzeit „Wie in Google“
(`lead === "google"`) zählen nur Termine mit mindestens einer Popup-Erinnerung in
`ev.reminders`; mit fester Vorlaufzeit (0, 5, 10, 15 oder 30 Minuten) zählt jeder Termin mit
Uhrzeit. Ein ungültiger Vorlaufzeitwert ergibt keine Erinnerung. Der Countdown verdrängt Datum
und Visualiser; das Cover links bleibt.

**Blätter-Seite „Kalender“ (`modules/launcher/CalendarPanel.qml`).** Neuer Launcher-Modus
`"calendar"` am Ende von `LauncherState.views` (nur mit `Config.notch.pageCalendar &&
Events.available`), in `exclusiveModes` (Bar.qml gibt der Seite Exclusive-Tastaturfokus, Escape
schließt) und per IPC `launcher calendar` erreichbar. `LauncherState.showMode("calendar")` ohne
`Events.available` tut nichts; fällt die Quelle weg, während die Seite offen ist (`calendarGone`),
schließt sie. Die Seite ist ein `ViewPanel` (Titel „Kalender“, Breite `pageWidth` 548, feste
Höhe): links das Monatsblatt `modules/widgets/MonthGrid.qml` (238 px, sieben Spalten à 34 px,
Wochentage 11 px `fgSurfaceVariant`, immer sechs Wochen ab Montag, Tage 12 px; heute in
`error` und fett, gewählter Tag mit Fläche `alpha(primary, 0.18)`, Tage anderer Monate mit
Deckkraft 0,3, 3-px-Punkt an Tagen mit Terminen, Hover `alpha(fgSurface, 0.1)`). Darüber die
Monatszeile (30 px): Monat 12 px Medium, Symbolknöpfe `chevron_left`/`chevron_right`, ein
Textknopf „Heute“ nur außerhalb des laufenden Monats; Mausrad über dem Blatt wechselt den Monat
(`MonthGrid.monthRequested(year, month)`). Rechts die Termine ab dem gewählten Tag bis zum Ende
des angezeigten Monats bzw. des Grundfensters, was weiter reicht: Tage ohne Termine fallen weg,
`SectionLabel`-Tagesüberschriften nur bei mindestens zwei Tagen, `EventRow` mit Listentag; die
Liste endet am ersten nicht geladenen Tag. Ein Klick auf eine Zeile schließt die Seite
(`LauncherState.close()`) und ruft `Events.activate`. Zustände rechts: „Keine Termine“
(`EmptyText`) nur, wenn der ganze Zeitraum geladen und leer ist; „Kein Netz“ bei
`state === "offline"` und nicht frischem Stand; „Anmeldung abgelaufen“ in `Colors.error` mit
Textknopf „Neu anmelden“, der die Seite „Kalender“ im Einstellungsfenster öffnet
(`SettingsState.openPage(Plugins.pageSection("google-calendar/calendar"), {})`), das Blatt bleibt
benutzbar, ohne Punkte. Beim Öffnen und jedem Monatswechsel lädt die Seite das ganze Blatt über
`Events.need` nach und stößt `Events.source?.refresh(60000)` an. Einen Sprungknopf ins
Kalenderfenster gibt es in Teil 1 noch nicht (`jumpButton: false`, die Liste beginnt oben).
Anlegen und Ändern gibt es in der Notch nicht (G4).

---

## 3. Integration in die Bar

**Importkette:** `shell.qml` → `Bar {}` → `Bar.qml` instanziiert mittig:

```qml
Notch {
    id: notch
    cardRadius: bar.cardRadius
}
```

**Rückrichtung (Notch → Bar):**

| Property | Wirkung in Bar.qml |
|---|---|
| `notch.launcherOpen` | `catching`: Bar-Fenster füllt den Screen, fängt Klicks daneben (`MouseArea` → `LauncherState.close()`); Keyboard-Focus → `WlrKeyboardFocus.Exclusive` |
| `notch.maxDrop` | bestimmt die Fensterhöhe: `implicitHeight: bar.catching ? height : barHeight + Math.max(notch.maxDrop, media.maxDrop, settings.maxDrop, …)` – Layer-Surfaces können nicht überzeichnen, deshalb ist das Fenster höher als die sichtbare Leiste |
| — | Input-Maske: `Region { item: notch }` hält die ausgeklappte Karte klickbar, obwohl sie unter der Leistenhöhe liegt |

**Querverbindungen:** Notch ↔ Launcher läuft über den **Singleton `LauncherState`**
(`modules/launcher/LauncherState.qml`) – nötig, weil beide in verschiedenen Fenstern leben.
Bietet `show(screen)`, `showWallpapers()`, `showThemes()`, `close()` und einen
`IpcHandler { target: "launcher" }` für IPC-Zugriff.

---

## 4. Konfiguration

### `modules/services/config/Config.qml`
Persistiert als `~/.config/dynamic-island/shell.json` (`FileView` + `JsonAdapter`, `watchChanges`).
Die Notch ist das einzige Element der Leiste und **nicht abschaltbar** („ohne sie gäbe es weder
Uhr noch Launcher"). Was sie zeigt, schalten die Schluessel unter `notch.*`; den Akku liest sie
aus `Config.bar.battery`.
Das `meta`-Objekt liefert Klartext-Beschriftungen – **neue Keys erscheinen automatisch im Settings-Menü**.

### `Colors.qml`
Alle Farben. Dynamische Quelle `~/.local/state/dynamic-island/scheme.json`
(wallpaper-basiert, Material-You), statischer Fallback `themes/<name>.json`.
Rollen: `Colors.background`, `Colors.primary`, `Colors.error`, `Colors.outlineVariant`
+ Helfer `alpha()`, `mix()`, `shade()`.

### Hartkodierte Größen (dezentral)
- `cardRadius` = `Appearance.radius` (20), `barHeight: 40` → Bar.qml
- Spaltenbreite 26, inset 2 → DatePanel.qml
- `clockDropMax: 7`, `launcherTop: 10` → Notch.qml

---

## 5. Wie du die Notch erweiterst

### A) Neues Panel im ausgeklappten Inhalt (Muster: DatePanel)

Beispiel „KalenderPanel":

1. **Neue Datei** `modules/bar/components/notch/CalendarPanel.qml` mit der Standard-Schnittstelle
   (aus DatePanel.qml Z. 14–35): `topOffset`, `cardRadius`, `inset`, `gestureArea`, `dragEnabled`
   + `readonly outerWidth/outerHeight`, bei großem Inhalt zusätzlich `maxOuterHeight`
   (Muster: LauncherPanel.qml Z. 31).

2. **In Notch.qml einfügen** (Kind von `pill`, neben DatePanel ~Z. 321):

   ```qml
   CalendarPanel {
       id: calendar
       topOffset: notch.collapsedHeight + notch.clockDrop
       cardRadius: notch.cardRadius
       gestureArea: pill
       dragEnabled: !launcherDrag.active
       opacity: notch.expanded && !notch.launcherOpen ? 1 : 0   // eigene Sichtbedingung!
       visible: opacity > 0
       Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
   }
   ```

3. **In die Größenrechnung einrechnen**, falls das Panel mit `expanded` erscheint:
   `expandedWidth` (Z. 59–60, `Math.max(collapsedWidth, panel.outerWidth)` erweitern)
   und ggf. `maxDrop` (Z. 64–67).

4. **Geste vorhanden?** → `dragEnabled: !launcherDrag.active` setzen und `dragging`
   des Panels im `closeTimer` respektieren (Z. 101).

5. **Offset-State?** → Reset in `onExpandedChanged` ergänzen
   (Präzedenz: `panel.dayOffset = 0`, Z. 87).

### B) Neuer Launcher-Modus (Muster: WallpaperPanel/ThemePanel)

1. Neues Panel in `modules/launcher/` mit Schnittstelle
   `topOffset/cardRadius/inset/active` + `outerWidth/outerHeight/maxOuterHeight`.
2. Neuen `mode`-String in **`LauncherState.qml`** (Z. 17–22) dokumentieren und
   `showXxx(target)` ergänzen (Muster: `showThemes`, Z. 59–61); optional IPC-Endpoint (Z. 74–96).
3. In **Notch.qml**: `readonly property bool xxxOpen` (Muster Z. 37–39), Panel als
   `LazyPanel { open: notch.xxxOpen; sourceComponent: XxxPanel { …; active: true } }`
   (Muster: `launcher`), Maße in `launcherWidth`/`launcherHeight` über `xxx.outerWidth/outerHeight`
   des LazyPanels ergänzen. Startarbeit des Panels (Fokus, Suchfeld leeren) muss auch im
   `Component.onCompleted` laufen – es entsteht bereits mit `active: true` (siehe Abschnitt 7).

### C) Kleinste Variante: Launcher-Listenmodus ohne eigenes Panel

`LauncherPanel` unterstützt eigene Listenquellen per `property var modes: ({})`
(LauncherPanel.qml Z. 33–36). Eine Quelle braucht nur:

- `results(query)` → `[{name, desc, icon}]`
- `activate(item)`

Erreichbar über `>name …` im Suchfeld. **Das kleinste Erweiterungs-Interface des gesamten Systems.**

### D) Neuer Button in der Notch

Muster: die Glocke (`bell` in Notch.qml):

- `Item` mit Material-Symbols-Ligatur, Trefferflaeche groesser als das Symbol
- `HoverHandler` (Cursor) + `TapHandler` (kein MouseArea – wegen des DragHandlers!)
- Fade-Bindung an die Sichtbarkeit der Kopfzeile (`notch.overviewShown || notch.viewOpen`)
- Anker an der Uhr-Zeile (`verticalCenter: clock.verticalCenter`)

### ⚠ Wichtig: Sichtbarkeits-Matrix

Alle Panels sind **permanent instanziiert** und nur per `opacity`/`visible` verborgen.
Die Karte misst sich am `Math.max` der aktiven Inhalte. Derzeit zeigt sich **genau eine**
Ansicht gleichzeitig:

| Zustand | sichtbares Panel |
|---|---|
| `expanded && !launcherOpen` | DatePanel |
| `appsOpen` | LauncherPanel |
| `wallpaperOpen` | WallpaperPanel |
| `themeOpen` | ThemePanel |

Ein neues Panel braucht also eine klare eigene Bedingung in dieser Matrix – sonst
überlagert es ein bestehendes oder vergrößert die Karte permanent.

---

## 6. Optik-System (seit Oktober 2026)

Die Notch und die Karten darin teilen sich drei Bausteine:

| Baustein | Datei | Aufgabe |
|---|---|---|
| `Appearance` | `Appearance.qml` (Singleton, `import qs`) | Rundung (20), Rand, Verlauf (`lift`), Schatten, Dauer und **Overshoot** der Bewegung |
| `Surface` | `modules/widgets/Surface.qml` | Die Flaeche: Schatten (MultiEffect auf schwarzer Form, ausserhalb der Karte) + Karte mit Verlauf, Rand, `clip`. Kinder landen in der Karte (`default property`). `clipContent: false`, wenn etwas herausragen soll (Settings-Dropdown). `baseColor` fuer andere Grundtoene (Medien-Karte). `radius` liefert die aktuelle Rundung fuer Masken. |
| `Morph` / `Fade` | `modules/widgets/Morph.qml`, `Fade.qml` | Behaviors: `Morph on width {}` federt (OutBack mit `Appearance.overshoot`), `Fade on opacity {}` blendet weich. Morph nie auf Werte legen, die bis 0 gehen – der Overshoot wuerde negativ. |

Vorbild ist saneAspects "Dynamite" (eine Insel, die mit echtem Nachschwingen morpht).
Das Nachschwingen stellt man im Einstellungs-Menue ein: `appearance.bounce` = aus / leicht / mittel / stark.

Wer eine neue Karte baut: `Surface { anchors.fill: parent; maxRadius: cardRadius }` statt eines
Rectangles, Groessen mit `Morph on …`, Inhalte mit `Fade on opacity`. Karten in der Notch werfen keinen
eigenen Schatten (`Surface.shadow` ist nur fuer `docked` an).

Der Visualiser (Cava) wird in Bar.qml eingeschaltet, sobald etwas spielt und die Live-Activity, die
Uebersicht oder das Medien-Untermenue ihn zeigt – ein einziges `DemandRequest`.

### Gestalt der Notch

Die Notch ist das einzige Layout.

| | |
|---|---|
| Notch | Nur die Notch, angedockt an der Oberkante, im Stil von saneAspect: **schwarz** (`Appearance.notchColor`), ohne Rand und Verlauf, mit gewoelbten **Schultern** (`NotchShoulder.qml`, links/rechts *ausserhalb* der Notch-Breite, Radius 10 zu / 16 auf). Schatten erst aufgeklappt (`Surface.shadowStrength`). Eingeklappt 32 px hoch, eine breite Leiste: links Workspace-Staebchen (`NotchWorkspaces.qml`, `notch.workspaces`), mittig die Uhr, rechts Aufnahme-Punkt, Nachrichten-Zaehler (`notch.messages`) und Datum (`notch.date`). Laeuft Musik (`notch.media`), ersetzt das Cover die Workspaces und die Cava-Pegel das Datum. Beide Seiten sind gleich breit (`compactSide`), die Uhr bleibt mittig. Hover: waechst um `Appearance.notchHoverLift` nach unten und doppelt zur Seite (`growth`) statt zu skalieren. Aufgeklappt wird die Uhr 1.3x zur Ueberschrift; Karten darin sind flach ohne Schatten. An Fables erweiterte Einstellungen angebunden: Animationsdauern ueber `Appearance.morphDuration`/`fadeDuration` (appearance.speed), Schulter-Radius aufgeklappt = 0.8 x appearance.radius, Workspace-Staebchen = bar.workspaceCount, Uhr 12h/24h, Schatten-Schalter. |

### Uebersicht + Untermenues (Stand 2026-10-12 abends)

Die **Untermenues** in der Notch sind Launcher-Modi wie Apps/Power (`LauncherState.views`):

| Ansicht | Datei | Kuerzel | Launcher |
|---|---|---|---|
| Uebersicht (Hover) | Notch.qml: Uhr + Glocke (Indikator), DatePanel, `NowPlayingRow`, `SystemGlance` | – | – |
| Medien | `launcher/MediaViewPanel.qml` (MediaPanel: Player-Auswahl, Ring-Visualiser, Fortschritt) | – (SUPER+M = Music-Workspace) | `>medien` |
| Steuerung | `launcher/ControlPanel.qml` (Tray + `Settings`) | SUPER+A | `>steuerung` |
| Benachrichtigungen | `launcher/NotificationsPanel.qml` (Liste, Nicht stoeren, Alle loeschen) | SUPER+N | `>benachrichtigungen` |
| System | `launcher/SystemPanel.qml` (`stats/StatsCard.qml`) | SUPER+I | `>system` |
| Power | `launcher/PowerPanel.qml` | SUPER+X | `>power` |

- Gemeinsame Basis `launcher/ViewPanel.qml` (Titelzeile + Inhalt, Schnittstelle wie PowerPanel).
- **Blaettern:** `flipWheel` auf der Karte (Mausrad bzw. Kippen/Wischen, Hi-Res-Akkumulation, 280 ms Sperre).
  Datums-Karussell und Listen nehmen ihr Rad selbst (`DatePanel.gestureArea` = Panel).
  `LauncherState.step()` blaettert; zurueck auf die Uebersicht schliesst den Launcher und setzt `expanded`.
- Seiten-Indikator `pager` (Punkte) unten in Uebersicht und Untermenues.
- Kuerzel rufen `LauncherState.toggleMode()` (nochmal = zu). Untermenues nehmen keinen Exclusive-Fokus,
  ausser beim WLAN-Passwort/BT-PIN in der Steuerung (`notch.controlTyping`).
- Geteilte Dienste mit genau einem Binding in Bar.qml: `Cava.enabled`, `SystemStats.watching`, `Media.trackPosition`.
- Eingeklappt: `notch.media` = Cover, neu `notch.visualizer` = Pegel (statt Datum).

**(ersetzt, siehe unten)** ~~`WorkspaceStrip.qml` direkt unter der Uhr in der Uebersicht: Nummern der Workspaces
dieses Monitors (Klick = wechseln, schliesst einen offenen Special vorher) und die existierenden Special-Workspaces als
Symbole (Klick = toggeln, aktiver = tertiaere Pille). Symbole aus `SpecialIcons.js` (geteilt mit `NotchWorkspaces.qml`,
das eingeklappt ein offenes Special als Symbol hinter den Staebchen zeigt).

**Blaettern ueberarbeitet:** eine Geste = eine Seite (`flipWheel.spent`, frei erst nach 220 ms Ruhe, `gestureEnd`),
Touchpad-Schwelle 70 px, Richtungswechsel verwirft den Rest. Der Inhalt gleitet in Scrollrichtung herein
(`notch.slide` + `slideIn`, `Translate` auf Uebersicht-Elementen und Untermenues).

**Nachbesserung:** Specials stehen nur in der Workspace-Leiste, wenn auf dem Monitor einer offen ist (als Pille hinten
in der Reihe). Blaettern nur noch ueber der Kopfzeile (`flipZone`, Hoehe bis zur Workspace-Leiste): die Karte haengt oben
fest, die Seiten sind unterschiedlich hoch – unten springt alles, oben nie. Seiten-Punkte oben links auf Uhr-Hoehe
(`headerCenter`), Untermenue-Titel mittig. Benachrichtigungsliste scrollt animiert (`scrollAnim`). Kein Kuerzel fuer
Medien mehr (SUPER+M gehoert dem Music-Workspace).

**Stand 2026-10-12 spaet:** Alle Blaetter-Seiten haben dieselbe Breite (`pageWidth` 548 = Steuerung), nichts verschiebt sich
seitlich. Kopfzeile auf allen Seiten gleich: links die Workspace-Staebchen (`NotchWorkspaces`, bleiben beim Aufklappen
stehen und sind klickbar), Mitte Uhr bzw. Titel, rechts Seiten-Punkte + Glocke. `WorkspaceStrip.qml` ist wieder weg.
Specials: ist einer offen, legt sich ueber die Staebchen eine kleine Pille mit allen Specials (aktiver
tertiaer, Klick toggelt). Blaettern: Schwelle halbe Rastung (60) bzw. 50 px, feste Sperre 350 ms (`flipCooldown`), Zaehler
verfaellt nach 500 ms Pause (`accumDecay`). Medien-Untermenue: `MediaPanel` in fester 320-px-Spalte.

**Feinschliff:** Kein Leerraum auf den Seiten – Datums-Karussell angedockt mit 15 sichtbaren Tagen (`visibleColumns`,
`columnWidth` jetzt von aussen setzbar), Medien-Zeilen ueber die volle Breite mit gedeckeltem Cover
(`MediaPanel.maxCoverSize`), leere Benachrichtigungsliste ohne Listenflaeche. Blaettern laeuft ueber den Rand
(`LauncherState.step` mit Modulo), Schwelle Viertel-Rastung (30) bzw. 30 px, Sperre 300 ms. Special-Overlay exakt so breit
wie die Staebchen-Reihe, die Specials teilen sich die Breite.

**Specials als Staebchen:** Statt Symbol-Overlay stehen offene Specials im Stil der Workspace-Anzeige da: die
Workspace-Staebchen blenden fast aus (0.12), an ihrer Stelle die Specials als Staebchen, jeder in eigener Farbe
(`specialColor`: Musik gruen, Kommunikation blau, Sysmon orange, Stern violett, Helligkeit am Theme), der offene hoch.
`SpecialIcons.js` entfernt.

**Kontrast:** `Appearance.notchColor` ist schwarz, ausser das Farbschema hat dunkle Schrift (`darkText`, Luminanz von
`Colors.fgBackground` < 0.45) – dann der helle Theme-Hintergrund. `wallTopLuma` misst per `magick` bei jedem
Wallpaper-Wechsel (auch Vorschau) die Helligkeit des oberen Mittelstreifens; liegt sie naeher als 0.14 an der Notch-Farbe,
bekommt die Notch eine 1-px-Kontur (`notchBorder`), die Schultern ziehen sie entlang der Kurve weiter
(`NotchShoulder.strokeWidth`), die obere Kante liegt ausserhalb (`y: -borderWidth`).
**Klick auf den aktiven Workspace** toggelt den allgemeinen Special (`special:special`). **Blaettern ohne Sperre.**

**Hi-Res-Rad richtig:** eine Seite je voller Rastung (120 Einheiten; die G502 liefert ~8 x 15), Touchpad 60 px, keine
Sperre, Zaehler verfaellt nach 500 ms. **Steuerung:** `Settings.dropdownReserve` rechnet nur noch den Teil, der wirklich
unter der Karte herausragt (`mapToItem`) – vorher wuchs die Ansicht beim Oeffnen jedes Dropdowns um dessen volle Hoehe.
**Benachrichtigungen:** Liste waechst mit `list.contentHeight` (alle Zeilen per `cacheBuffer` erzeugt) bis 440 px.

**Steuerung fest hoch:** `Settings.height` (groesste von Kacheln/WLAN/BT/Audio + Rand);
Unterseiten und Dropdowns aendern die Notch-Hoehe nicht mehr (gemessen: 438 px in allen Zustaenden).
**Rad ueber den Workspace-Staebchen:** springt je Rastung zum naechsten/vorigen Workspace mit Fenstern (leere werden
uebersprungen, am Ende von vorn). `flipZone` liegt dafuer mit `z: -1` unter den Staebchen.

**Steuerung erweitert (2026-10-12 abends):** Audio-Dienst kennt Eingangspegel (`sourceVolume`, `setSourceVolume`,
`toggleSourceMute`), Pegel je Knoten (`setNodeVolume`, `toggleNodeMute`) und die Wiedergabe-Streams der Apps
(`streams`, `streamLabel`). Audio-Menue: Pegel-Zeile (`LevelRow`) fuer gewaehltes Aus- und Eingabegeraet, Abschnitt
APPS mit Lautstaerke je App (Symbol = stumm). Neue Kacheln `mic` (Mikrofon-Regler, Symbol-Klick = stumm) und `power`
(Energieprofil zyklisch) in QuickLayout/SettingsTiles. **WLAN schneller:** `Network.refresh()` liest sofort den Cache
(`--rescan no`, ~60 ms statt 6 s) und stoesst die Suche separat an (`nmcli device wifi rescan`, kehrt sofort zurueck),
danach zweimal nachlesen; `scanning` dreht den Aktualisieren-Knopf. Die Steuerung laedt die Liste schon beim Oeffnen vor.

**Glocke anklickbar:** Klick auf die Glocke oben rechts oeffnet das Untermenue Benachrichtigungen, aus diesem heraus geht
es per Klick zurueck zur Uebersicht.

**Tray in der Steuerung:** `statusBar/TrayGrid.qml`: eine Kachel je App mit Symbol und
Namen (Titel/Tooltip, sonst aus der ID abgeleitet – Discord liefert keinen Titel), gleich breit ueber die Zeile (max. 4,
dann Umbruch). Passive Apps gedimmt und hinten, "braucht Aufmerksamkeit" mit Akzentpunkt. Links = oeffnen, rechts = Menue
(TrayMenu-Popup), Mitte = secondaryActivate; Hover oeffnet hier nichts.

**Tray einzeilig:** TrayGrid zeigt alle Apps in einer Zeile; unter 96 px je Kachel nur das Symbol, unter 44 px scrollt die
Zeile seitlich (Flickable, Mausrad). **Energie-Kachel** nur mit Systemakku waehlbar, sonst gedimmt mit "Nur mit Akku".
**Akku in der Notch** (Test mit simuliertem Akku ergab: dort gab es keine Anzeige):
eingeklappt Symbol + Prozent in `compactRight`, in der Uebersicht ein Chip in `SystemGlance`; <= 20 % ohne Laden rot.
Beides haengt an `Power.hasSystemBattery && Config.bar.battery`.

**Seitlich wischen (2026-10-13):** `swipe` (DragHandler auf `pill`, nur X-Achse, `target: null`). Der Druckpunkt
entscheidet (`swipe.kindAt`): auf der Jetzt-laeuft-Zeile der Uebersicht oder auf der eingeklappten Notch mit Cover
wechselt die Geste den **Song** (`notch.skipSong`, links = naechster), ueberall sonst – auch im Medien-Untermenue, das hat
eigene Skip-Knoepfe – blaettert sie die **Seiten** wie das Mausrad (`notch.flip`, gemeinsamer Pfad mit `flipWheel`).
Beim Blaettern folgt der Inhalt gedaempft (`slide`, Faktor 0.4, max. 48 px). Beim Song gleitet nur der **Hintergrund**
der Jetzt-laeuft-Zeile 1:1 mit dem Zeiger (`NowPlayingRow.shift` = `songSlide`, bis `flipDistance` = Zeilenbreite + 16),
Cover, Text und Knopf bleiben stehen; daneben haengt eine leere Dummy-Flaeche (`ghost`, gleicher Cover-Blend, bewusst
ohne Text – MPRIS kennt den naechsten Titel nicht, Spotify/Firefox: `HasTrackList` false), die mit hereinkommt (`pull` =
`songPull` -1..1 steuert Sichtbarkeit/Deckkraft). Beim Wechsel faehrt `songFlip` den Versatz bis `flipDistance`, der
Player wechselt derweil, `onFinished` springt auf 0 – beide Flaechen sehen gleich aus, der Sprung faellt nicht auf.
Hintergrund (`CardBackground`): Cover 48 px decodiert, per MultiEffect verwaschen, nach rechts in `fadeColor` =
Kartenfarbe ausgeblendet.
Schwelle beim Loslassen 60 px, darunter schnappt alles zurueck (`slideIn`/`songSlideIn` mit `from` = aktueller Versatz).
Datumsstreifen und Fortschrittsbalken behalten ihre eigenen seitlichen Zuege: ihre Handler liegen tiefer im Baum und
greifen zuerst zu, DragHandler nehmen sich gegenseitig nichts weg. Der Launcher-Zug (nur Y) stoert nicht – die Achse, die
zuerst die Schwelle reisst, gewinnt. `closeTimer` wartet auch auf `swipe.active`.

## 7. Performance-Regeln (seit 2026-10-12)

Gemessen mit laufender Musik, zwei Monitore, Notch-Layout: qs-CPU 12,7 % → 6 %, Kindprozesse 7,5 % → 0,6 %
(102 → 8 neue Prozesse/min), CPU-Zeit beim Start 2,4 s → 1,1 s, RssAnon 435 → 246 MB.

- **Nichts Unsichtbares bauen.** Notch-Ansichten sind `LazyPanel`
  (`modules/widgets/LazyPanel.qml`), die Settings-Unterseiten Loader (immer da, weil die
  Notch die größte Höhe reserviert), das Einstellungsfenster ein `LazyLoader` nur auf dem Ziel-Monitor.
- **Geteilte Dienste per `Demand`.** `modules/services/core/Demand.qml` + `DemandRequest.qml`: jeder
  Verbraucher meldet `DemandRequest { demand: Cava.demand; active: … }` an, der Dienst läuft, solange
  irgendeiner will. Nie mehr ein `Binding` je Monitor auf eine Singleton-Property – der zuletzt
  geänderte Monitor gewann. Dienste mit Demand: Cava, SystemStats, Media (`positionDemand`), Network,
  WifiStatus, Brightness, Vpn.
- **Wer etwas aktuell hält, darf nicht an einer Ansicht hängen.** `lastIpcObject` (offener Special,
  Fensterzahl) hält `services/hypr/HyprIpc.qml` frisch; gelesen wird über `HyprIpc.specialOn()` /
  `windowsOn()`. Bis 2026-10-13 hing das im Workspace-Selektor der Leiste – der lief nicht immer
  mit, und die Specials in der Notch blieben unsichtbar.
- **Nicht pollen, was ein Ereignis hat.** WLAN-Kurzstatus kommt aus `services/network/WifiStatus.qml`
  (`nmcli monitor`, Signal alle 15 s nur bei Bedarf). No-Sleep/Game-Mode leben in
  `services/system/SessionModes.qml` (ein Zustand für alle Kachel-Instanzen).
- **Animationen nur sichtbar.** Eine laufende Animation lässt das ganze (bildschirmgroße) Leistenfenster
  neu zeichnen, auf DP-2 mit 180 Hz. Visualiser/Ring folgen cava nur bei `visible`, `loops: Animation.Infinite`
  immer mit `&& item.visible` im `running`.
- **Bilder mit `sourceSize`.** Wallpaper wird in Bildschirmgröße decodiert und über `cache: true` geteilt.
- Messskripte: CPU/Kindprozesse über `/proc/<pid>/stat` (utime/stime, cutime/cstime) und
  `/proc/<pid>/task/*/children`, Startzeit = Neustart bis „Configuration Loaded“.


## 8. Plugins (seit 2026-10-22)

Erweiterungen ohne Eingriff in den Kern: Ordner `plugins/<id>/` mit
`plugin.json` (+ optional `Main.qml`, Kachel-QML). Format, API, Austausch-
formate und CLI stehen in `plugins/README.md`.

- Kern: `modules/services/plugins/Plugins.qml` (Singleton; findet Ordner per
  FolderListModel, haelt `plugins.json`, IPC `plugins`) und `PluginHost.qml`
  (je Plugin: Manifest pruefen, `main` asynchron per `Qt.createComponent`
  laden/zerstoeren, Kontext `plugin`). `shell.qml` haelt den Singleton am Leben.
- Plugin-QML liegt im Shell-Ordner und kann deshalb alle `qs.*`-Module
  importieren, die die Shell selbst schon importiert.
- Beitraege: Einstellungs-Gruppe `plugin:<id>` (Menue liest/schreibt ueber
  `Plugins.get/set/reset/isDefault/satisfied`, die normale Gruppen an Config
  weiterreichen), Launcher-Aktionen (`actions` des Main-Objekts →
  `LauncherActions.all`), Schnellkacheln (`Plugins.tiles` →
  `QuickLayout.extraTiles`; die Abhaengigkeit laeuft nur plugins → config).
- Zustand pro Rechner: `~/.config/dynamic-island/plugins.json` (nicht im Git).
- Erstes Plugin: `plugins/terminal/` (vorher `services/system/TerminalTheme.qml`
  + Config-Gruppe `terminal`; Werte per `migrateFrom` einmalig uebernommen).
- Kalender: `plugins/google-calendar/` (builtin, Vorgabe aus) bringt den Helfer `gcal.py`,
  den Dienst `Main.qml` (meldet sich bei `Events` an) und über `pages` mit `"sidebar": true`
  einen eigenen Eintrag „Kalender“ im Einstellungsfenster mit; getrennt vom Desktop-Widget
  `plugins/calendar/`. Schalter und Seiten der Notch siehe 2.7.
- Austausch: `dynamic-island plugin export|import` (`.dip` = tar.gz mit
  `dip.json`, SHA-256 je Datei; Einstellungen allein als JSON).
- Desktop-Widgets sind seit 2026-10-23 das Plugin `plugins/desktop/`
  (`builtin`, Einstellungen pause/fps aus der alten Config-Gruppe `desktop`
  uebernommen). Sein `Main.qml` startet die Ebene aus `modules/desktop`
  (bleibt im Kern: die Dateien brauchen sich gegenseitig als Typen, deshalb
  importiert `shell.qml` das Modul nur noch). Uhr/Visualiser/Songtext liegen
  in `plugins/desktop/widgets/`. Bonsai, Matrix und Terminal-Widget sind
  Komponenten (`"parent": "desktop"`): laufen nur mit dem Plugin und stehen in
  der Verwaltung in dessen Untermenue „Widgets“, mit eigenem Import.
- Tastenkuerzel (seit 2026-10-23): Manifest `keybinds` → `Plugins.keybinds` →
  `Keybinds.pluginBinds` (Binding, wieder nur plugins → hypr). `Keybinds.qml`
  haelt auch die Aenderungen aus der Uebersicht (SUPER+K, Bearbeiten) in
  `keybinds.json`, erzeugt `~/.local/state/dynamic-island/keybinds.lua` und
  ruft `hyprctl eval 'sync_keybinds()'` (hypr/hyprland.lua). IPC `keybinds`
  (list/set/disable/enable/reset/add/remove).
