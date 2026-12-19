# Google Kalender, Teil 2: Kalenderfenster, Bearbeiten und Ziehen – Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ein eigenes Kalenderfenster zeigt Woche oder Monat; dort legt man Termine an, ändert und löscht sie im Formular oder durch Ziehen im Zeitraster.

**Architecture:** Der Fensterrahmen wird aus `modules/settings/` in `modules/widgets/CardWindow.qml` und `WindowHeader.qml` herausgelöst und von Einstellungs- und Kalenderfenster geteilt. Das Kalenderfenster liegt im Kern (`modules/calendar/`), liest und schreibt nur über `Events`; der Helfer `gcal.py` bekommt die Schreibbefehle (`get`, `create`, `update`, `move`, `delete`) mit PATCH, ETag und `sendUpdates=none`. Geometrie, Formularlogik und Ziehen sind reine Funktionen in `modules/calendar/layout.js` und `editlogic.js`, getestet mit `qmltestrunner`.

**Tech Stack:** QML/Quickshell (`FloatingWindow`, `LazyLoader`), Python 3.14 nur Standardbibliothek (`unittest`), Qt Quick Test (`/usr/lib/qt6/bin/qmltestrunner`), Render-Harness (`docs/*-shot/shot.sh`, neu `docs/calendar-shot/`), `i18n/check.py`, `compare` (ImageMagick) für Pixelgleichheit, für die Tastenkürzel-Änderung `config/dynamic-island/rust/compare/run.sh plugin`.

**Spec:** `docs/superpowers/specs/2026-12-19-google-kalender-design.md` (Stufen 5–7; Stufe 8 „Später: Desktop-Widget, Rust-Fassung“ ist laut Spec nicht Teil der ersten Umsetzung und hat hier keine Tasks). Voraussetzung: Teil 1, `docs/superpowers/plans/2026-12-19-google-kalender-1-anzeige.md`, ist umgesetzt.

Pfade ohne Präfix sind relativ zu `config/quickshell/dynamic-island/`.

## Global Constraints

- Alle Global Constraints aus Teil 1 gelten weiter (Worktree, Sandbox, Standardbibliothek, Scopes, Dateirechte, keine Titel in Befehlszeilen oder Log, Stil nach `menu-style.md`, `I18n.tr` + `en.js`).
- **Stufe 6 und 7 (Tasks 8–15) beginnen erst, wenn der 8-Tage-Test aus Teil 1, Task 10, bestanden ist.** Ist er durchgefallen, endet dieser Plan nach Task 7.
- Echte Termine werden erst angefasst, nachdem Task 13 im eigens angelegten Testkalender bestanden ist.
- Der Helfer schreibt nur per `events.insert`, `events.patch`, `events.move`, `events.delete`; nie PUT, nie das ganze Objekt; jede Anfrage mit `sendUpdates=none`; Änderungen und Löschen mit `If-Match`; bei 412 kein zweiter Versuch.
- `recurrence` nur bei `create` und beim PATCH eines Einzeltermins; an einer bestehenden Serie nie; Ausnahmen einer Serie nie anfassen.
- „Alle Termine“ ändert an einer Serie nur Titel, Ort, Erinnerung, Uhrzeit und Dauer, nie Tag, Regel oder Kalender.
- Bearbeitbar nur: Kalender mit Rolle `owner`/`writer`, `own`, ohne `guests`, `kind === "default"`, `Events.writable`.
- Kein Schreiben ohne Handlung des Nutzers; ohne Netz nichts vormerken.
- Kartengröße Vorgabe 1200 × 780, kleinste 820 × 560; unter 1000 px Breite liegt die Seitenleiste über dem Raster; Fenstertitel `dynamic-island-calendar`.
- Das Einstellungsfenster sieht nach Task 1 pixelgleich aus und verhält sich wie vorher.
- Kein vorbelegtes Tastenkürzel für „Kalender“.

## Review Focus

1. **Sommerzeit im Raster** (Woche mit dem 29.03. oder 25.10.): Blöcke stehen nach lokaler Uhrzeit (Stunden und Minuten), nicht nach ms-Abstand zur Mitternacht; ein 9:00-Termin steht am Umstelltag auf der 9-Uhr-Linie, Ziehen um 15 min ergibt 9:15. Test: Task 3 `test_dst_block_position`, Task 14 `test_drag_dst_day`.
2. **Viele überlappende Termine** (fünf gleichzeitig, Ketten A∩B, B∩C, A∌C): jeder Block bekommt eine Spur, Spuren einer Gruppe teilen die Breite gleich, keiner wird unsichtbar schmal (Titel wird gekürzt, nicht weggelassen). Test: Task 3 `test_lanes_five_overlapping`, `test_lanes_chain`.
3. **Eintippen im Zeit- und Datumsfeld** („9“, „930“, „9:30“, „09.30“, „24:00“, „25:61“, „19.12.“, „19.12.26“, „31.02.2027“): gültige Formen werden angenommen, ungültige zeigen den `error`-Rand und ändern nichts. Test: Task 12 `test_parse_time_input`, `test_parse_date_input`.
4. **„Ganztägig“ an- und ausschalten** an einem Termin mit Uhrzeit und umgekehrt: Das Ende bleibt gültig (ganztägig exklusiv mindestens ein Tag; zurück mit Uhrzeit eine Stunde ab 9:00 bzw. der alten Uhrzeit), kein Ende vor dem Beginn. Test: Task 12 `test_toggle_all_day_roundtrip`.
5. **Abgleich löscht den offenen Termin**: Ohne Änderungen schließt die Seitenleiste; mit ungespeicherten Änderungen bleibt sie offen und „Speichern“ läuft dann in den Weg „Termin inzwischen gelöscht“. Test: Task 12 `test_after_sync`.

---

## Dateien

| Datei | Verantwortung |
|---|---|
| `modules/services/hypr/Toplevels.qml` | Fenster nach Titel finden, fokussieren, mittig setzen, Größe setzen (bisher in `SettingsState`) |
| `modules/widgets/CardWindow.qml`, `WindowHeader.qml` | gemeinsamer Fensterrahmen und Kopfzeile |
| `modules/calendar/CalendarState.qml` | Singleton: offen, Bildschirm, Ansicht, Zeitraum, Auswahl, Größe, Schutz ungespeicherter Änderungen, IPC |
| `modules/calendar/CalendarWindow.qml`, `CalendarCard.qml` | Fenster und Karteninhalt (Kopf, Ansicht, Seitenleiste, Zustände) |
| `modules/calendar/WeekView.qml`, `MonthView.qml`, `EventBlock.qml` | Ansichten |
| `modules/calendar/EventEditor.qml`, `DateField.qml`, `TimeField.qml` | Seitenleiste und ihre Felder |
| `modules/calendar/layout.js`, `editlogic.js`, `tests/tst_*.qml` | reine Logik und ihre Tests |
| `plugins/google-calendar/gcal.py`, `tests/test_gcal_write.py` | Schreibbefehle des Helfers |
| `docs/calendar-shot/shot.sh`, `harness.qml` | Render-Weg für das Kalenderfenster |

---

## Stufe 5: Kalenderfenster, nur Anzeige

### Task 1: Fensterrahmen herauslösen

**Files:**
- Create: `modules/services/hypr/Toplevels.qml`, `modules/widgets/CardWindow.qml`, `modules/widgets/WindowHeader.qml`
- Modify: `modules/settings/SettingsWindow.qml` (dünner Aufruf von `CardWindow`), `modules/settings/SettingsState.qml` (Fensterfunktionen rufen `Toplevels` mit `"dynamic-island-settings"`), `modules/settings/SettingsCard.qml` (Kopfzeile über `WindowHeader`)

**Interfaces:**
- Produces:
  - `Toplevels.find(title: string): var`, `Toplevels.focus(title: string): bool`, `Toplevels.center(title: string): void`, `Toplevels.resize(title: string, w: int, h: int): void`, `Toplevels.visibleOnActive(title: string): bool`
  - `CardWindow` (Wurzel `FloatingWindow`, ohne `LazyLoader`): `windowTitle: string`, `screen`, `cardSize: size`, `minimumCardSize: size`, `readonly property real inset: 28`, `default property alias content`, `property alias overlay` (Platz über der Karte, z. B. für die Verschiebe-Fläche des Einstellungsfensters), `signal sizeRemembered(size cardSize)`, `signal closeRequested()`, `function startMove(): void`; enthält Maske auf die Karte, die acht Griffe (`component Grip`), `fitToScreen`, verzögertes Merken (600 ms)
  - `WindowHeader`: `title: string` (24 px Medium), `backVisible: bool`, `menuEntries: var` (Format von `SettingsMenuButton.entries`), `default property alias controls` (vor dem ⋮), `signal backRequested()`, `signal closeRequested()`, `signal moveRequested()` (gedrückt auf der freien Kopffläche)

- [ ] **Step 1: Vorher-Bilder** (aus `main`): `for p in look notch bar quick alerts network bluetooth battery lock monitors keybinds region info @plugins; do OUT=$S/vorher docs/settings-shot/shot.sh "$p" "s-$p.png"; done` (`$S` = Scratch-Ordner); dazu `… 600 600` für die schmale Leiste und eine Plugin-Seite (`@page:terminal/looks`).
- [ ] **Step 2: Implement** – reines Umräumen; Verhalten, Maße, Kommentare zum Warum wandern mit.
- [ ] **Step 3: Verify** – dieselben Bilder nach `$S/nachher`; je Paar `compare -metric AE vorher/x.png nachher/x.png null:` → `0`. Log `LOG=40` ohne `is not a type`.
- [ ] **Step 4: Commit** – `git commit -m "Fensterrahmen aus den Einstellungen herausgeloest (CardWindow, WindowHeader)"`

### Task 2: Zustand, Fenster, Regel und Render-Weg

**Files:**
- Create: `modules/calendar/CalendarState.qml` (`pragma Singleton`), `CalendarWindow.qml`, `CalendarCard.qml`
- Create: `docs/calendar-shot/shot.sh` (Kopie des Musters von `settings-shot/shot.sh`, kopiert zusätzlich `docs/notch-shot/FakeCalendar.qml`), `docs/calendar-shot/harness.qml` (rendert `CalendarCard` in einem `Window`, registriert `FakeCalendar` bei `CAL=1`, setzt Zustände aus `STATE`)
- Modify: `shell.qml` (`import qs.modules.calendar` – als `qs.`-Import, damit Plugin-QML das Modul importieren darf, siehe `plugins/README.md` „Imports“ – und `CalendarWindow {}`), `config/hypr/rice.lua` (zweite Regel, gleichlautend mit der für `dynamic-island-settings`, `title = "dynamic-island-calendar"`), `docs/notch-shot/FakeCalendar.qml` (Eigenschaft `fakeState`: `"ok"`, `"offline"`, `"auth"` aus der Umgebung `CALSTATE`)

**Interfaces:**
- Consumes: `CardWindow`, `WindowHeader`, `Toplevels` (Task 1); `Events` (Teil 1)
- Produces – `CalendarState`:
  - `open: bool`, `screen: ShellScreen`, `view: string` (`"woche" | "monat"`, gemerkt), `anchor: string` (Tag im angezeigten Zeitraum), `day: string` (gewählter Tag), `selected: var` (Termin, Entwurf oder `null`)
  - `readonly defaultSize: Qt.size(1200, 780)`, `readonly minimumSize: Qt.size(820, 560)`, `cardSize: size`, `rememberSize(s: size): void`; Ansicht und Größe in `~/.local/state/dynamic-island/calendar-window.json`
  - `show(target: ShellScreen): void`, `showDay(day: string): void`, `showEvent(ev: var): void`, `close(): void`, `step(dir: int): void`, `goToday(): void`, `setView(v: string): void`
  - `dirty: bool` (setzt die Seitenleiste), `guard(action: var): void` (ohne `dirty` sofort ausführen, sonst an `pending` hängen, die Seitenleiste fragt „Änderungen verwerfen?“), `pending: var`, `confirmPending(): void`, `dropPending(): void`
  - `IpcHandler { target: "calendar" }` mit `show()`, `toggle()`, `close()`, `day(day: string)`
  - Fenster öffnet auf `LauncherState.focusedScreen()`; ist es offen, nur umstellen und `Toplevels.focus("dynamic-island-calendar")`; beim Öffnen `Events.source?.refresh(60000)`
- `CalendarCard` Kopf nach Spec Ansicht 5 „Rahmen“: Titel = Zeitraum, Zurück/Vor, „Heute“ (Platz reserviert), `SettingsDropdown` „Woche“/„Monat“, „Neuer Termin“ (`filled`; in Stufe 5 gesperrt), ⋮ „Jetzt abgleichen“ (`Events.source.syncNow()`), „Einstellungen“ (`SettingsState.openPage(Plugins.pageSection("google-calendar/calendar"), {})`); Schließen. Zurück, Vor, „Heute“, Ansichtswechsel und Schließen laufen über `CalendarState.guard`.

- [ ] **Step 1: Implement** (Woche/Monat zunächst als leere Flächen).
- [ ] **Step 2: Verify** – `CAL=1 docs/calendar-shot/shot.sh woche fenster-kopf.png 1256 836` → Kopf wie Mockup `fenster-woche.png`; `LOG=40` ohne Fehler.
- [ ] **Step 3: Commit** – `git commit -m "Kalenderfenster: Zustand, Fenster, Hyprland-Regel, Render-Weg"`

### Task 3: Geometrie `layout.js`

**Files:**
- Create: `modules/calendar/layout.js`
- Test: `modules/calendar/tests/tst_layout.qml`

**Interfaces:**
- Consumes: `eventlogic.js` (`parseDay`, `addDays`, `dayKey`, `spanDays`) aus Teil 1
- Produces (`L` wie in Teil 1: `{ tr, weekday, month: m => string }`):
  - `weekStart(day: string): string` (Montag), `rangeDays(view, anchor): string[]` (7 bzw. 42), `stepAnchor(view, anchor, dir): string`, `contains(view, anchor, day): bool`
  - `rangeTitle(view, anchor, L): string`
  - `minutesOfDay(ms: number): int` (lokale Uhrzeit, `getHours() * 60 + getMinutes()`)
  - `splitWeek(events, days): { bar: [{ ev, col, span, row }], grid: { tag: [{ ev, top, height, lane, lanes }] }, barRows: int }` – Stundenhöhe 44, kleinste Blockhöhe 18; in die Leiste kommen ganztägige und Termine mit Uhrzeit über Mitternacht oder mehrere Tage (Ende 0:00 zählt zum Vortag)
  - `assignLanes(items: [{ start, end }]): [{ lane, lanes }]` (Gruppen überlappender Termine, gleiche Breite je Gruppe, früherer Beginn links)
  - `initialScroll(nowMinutes: int, isTodayVisible: bool, viewport: real): real` (jetzt, sonst 8:00 im oberen Drittel)

- [ ] **Step 1: Write the failing tests:**

```qml
function test_range_title() {
    compare(T.rangeTitle("woche", "2026-12-16", Lx), "14.–20. Dezember 2026")
    compare(T.rangeTitle("woche", "2026-12-30", Lx), "28. Dezember – 3. Januar 2027")
    compare(T.rangeTitle("woche", "2026-12-02", Lx), "30. November – 6. Dezember 2026")
    compare(T.rangeTitle("monat", "2026-12-16", Lx), "Dezember 2026")
}
function test_step_and_contains() { compare(T.stepAnchor("woche", "2026-12-16", 1), "2026-12-23"); compare(T.stepAnchor("monat", "2027-01-31", 1), "2027-02-01"); verify(!T.contains("woche", "2026-12-23", "2026-12-19")) }
function test_block_geometry() { var g = T.splitWeek([timed("2026-12-16", "15:30", "16:00")], week); compare(g.grid["2026-12-16"][0].top, 15.5 * 44); compare(g.grid["2026-12-16"][0].height, 22) }
function test_min_height() { compare(T.splitWeek([timed("2026-12-16", "15:30", "15:35")], week).grid["2026-12-16"][0].height, 18) }
function test_dst_block_position() { var w = T.rangeDays("woche", "2026-03-29"); compare(T.splitWeek([timed("2026-03-29", "09:00", "10:00")], w).grid["2026-03-29"][0].top, 9 * 44) }   // Review Focus 1
function test_overnight_goes_to_bar() { var g = T.splitWeek([timedSpan("2026-12-16T22:00", "2026-12-17T01:00")], week); compare(g.bar[0].span, 2); compare(Object.keys(g.grid).length, 0) }
function test_end_midnight_stays_in_grid() { compare(T.splitWeek([timedSpan("2026-12-16T22:00", "2026-12-17T00:00")], week).bar.length, 0) }
function test_bar_rows_stack() { /* zwei überlappende ganztägige → row 0 und 1, barRows 2; keine → barRows 0 */ }
function test_lanes_two() { compare(T.assignLanes([{ start: 0, end: 60 }, { start: 30, end: 90 }]), [{ lane: 0, lanes: 2 }, { lane: 1, lanes: 2 }]) }
function test_lanes_chain() { /* A 0–60, B 30–90, C 70–120: eine Gruppe, A und C teilen Spur 0, lanes 2 */ }                // Review Focus 2
function test_lanes_five_overlapping() { var r = T.assignLanes(five()); compare(r.map(x => x.lanes), [5, 5, 5, 5, 5]); compare(r.map(x => x.lane), [0, 1, 2, 3, 4]) }
function test_initial_scroll() { compare(T.initialScroll(15 * 60, true, 660), 15 * 44 - 220); compare(T.initialScroll(0, false, 660), 8 * 44 - 220) }
```

- [ ] **Step 2: Run** `QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input modules/calendar/tests` – Expected: FAIL.
- [ ] **Step 3: Implement** `layout.js` (`.pragma library`, `.import "../services/calendar/eventlogic.js" as E`).
- [ ] **Step 4: Run** – Expected: 0 failed.
- [ ] **Step 5: Commit** – `git commit -m "Kalenderfenster: Geometrie fuer Woche und Monat"`

### Task 4: Wochenansicht

**Files:**
- Create: `modules/calendar/WeekView.qml`, `modules/calendar/EventBlock.qml`
- Modify: `modules/calendar/CalendarCard.qml`

**Interfaces:**
- Consumes: `layout.splitWeek`, `rangeDays`, `initialScroll`; `Events.eventsOn`, `loaded`, `need`, `multiColor`, `tintOf`, `now`; `CalendarState.selected`, `showEvent`
- Produces:
  - `WeekView { property string anchor; property var selected; signal eventClicked(var ev) }`
  - `EventBlock { required property var ev; property bool selected; property bool showTime; property bool movable: false; property real colorOpacity }` (Radius 8, Fläche gedämpfte Kalenderfarbe 0,32 bzw. `alpha(primary, 0.24)` bei einem Kalender, Titel 12 px `fgSurface`, Zeit 11 px `fgSurfaceVariant` ab 38 px Höhe, gewählt Rand 1,5 px `primary`, Hover eine Stufe kräftiger; in der Leiste 22 hoch, Radius 6, Uhrzeit vor dem Titel bei Terminen mit Uhrzeit)

Werte aus der Spec Ansicht 5 „Woche“: Spaltenkopf 34 („Mo 14“, heute `error` fett), Ganztagsleiste (ohne Einträge eine leere Zeile), Linie `alpha(outline, 0.35)`, Stundenspalte 52, Linien `alpha(outline, 0.15)`, Jetzt-Linie 2 px `error` mit Punkt 8 px nur in der Spalte von heute, überlappend 2 px Abstand. Nicht geladene Tage: keine Blöcke, keine Ladeanzeige (`Events.need` für die Woche).

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Verify** – `CAL=1 docs/calendar-shot/shot.sh woche fenster-woche.png 1256 836` → nach Mockup `fenster-woche.png`; `… 900 700` (schmal) ohne Überlappungen im Kopf.
- [ ] **Step 3: Commit** – `git commit -m "Kalenderfenster: Wochenansicht"`

### Task 5: Monatsansicht

**Files:**
- Create: `modules/calendar/MonthView.qml`
- Modify: `modules/calendar/CalendarCard.qml`

**Interfaces:**
- Consumes: `layout.rangeDays("monat", …)`, `eventlogic.dayHeading`; `EventRow` und Tagesüberschriften wie `CalendarPanel` (Teil 1); `CalendarState.day`
- Produces: `MonthView { property string anchor; property string day; signal dayPicked(string day); signal eventClicked(var ev) }`

Werte: sechs Wochen, Linien `alpha(outline, 0.15)`, Tag 12 px (heute `error` fett, fremde Monate 0,3), Titel je 18 hoch 11 px mit Farbpunkt ab zwei Kalendern, so viele wie passen, kein „weitere“; gewählter Tag Fläche `alpha(primary, 0.18)` Radius 10; Mausrad wechselt den Monat (über `CalendarState.guard`); rechts 360 breit `EventRow`-Liste ab dem gewählten Tag mit Überschriften; leer „Keine Termine“.

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Verify** – `CAL=1 docs/calendar-shot/shot.sh monat fenster-monat.png 1256 836` → nach Mockup `fenster-monat.png`.
- [ ] **Step 3: Commit** – `git commit -m "Kalenderfenster: Monatsansicht"`

### Task 6: Seitenleiste zum Ansehen und die Zustände des Fensters

**Files:**
- Create: `modules/calendar/EventEditor.qml` (zunächst nur Anzeige, alle Felder gesperrt)
- Modify: `modules/calendar/CalendarCard.qml`, `i18n/en.js`, `docs/menu-style.md` (3.9: „Kalenderfenster | Kein Kalender verbunden“)

**Interfaces:**
- Consumes: `CalendarState.selected`, `guard`; `Events.state`, `available`, `updated`, `fresh`
- Produces: `EventEditor { property var ev; property bool readOnly: true; signal closeRequested() }` mit dem Aufbau der Spec-Tabelle „Seitenleiste“ (360 breit, Rand 14, Linie `alpha(outline, 0.15)`; Kopfzeile 30 mit ⋮ „In Google öffnen“ (`Qt.openUrlExternally(ev.link)`) und Schließen; Felder mit Deckkraft 0,4; ohne „Speichern“). Unter 1000 px Kartenbreite liegt sie über dem Raster.

Zustände (Spec „Ohne Netz oder mit abgelaufener Anmeldung“): `!Events.available` → kein Raster, mittig „Kein Kalender verbunden“ (12 px `fgSurfaceVariant`) und Textknopf „Einrichten“ (Höhe 30, Radius 8, schlicht) → Einstellungsseite; `state === "auth"` → mittig „Anmeldung abgelaufen“ in `error` und „Neu anmelden“; `state === "offline"` → im Kopf links von Zurück/Vor „Kein Netz, Stand von %1“ 12 px `fgSurfaceVariant`, ohne `fresh` leeres Raster. „Neuer Termin“ bleibt in allen drei Zuständen gesperrt. Esc schließt erst die Seitenleiste, dann das Fenster (beides über `guard`).

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Verify** – `CAL=1 docs/calendar-shot/shot.sh ansehen …` (Harness wählt einen Termin), `docs/calendar-shot/shot.sh abgemeldet …` (ohne `CAL`), `CAL=1 CALSTATE=auth … abgelaufen`, `CAL=1 CALSTATE=offline … offline` → nach Mockups `fenster-bearbeiten.png` (gesperrt), `fenster-abgemeldet.png`, `fenster-gesperrt.png`; `python3 i18n/check.py` → 0 fehlen.
- [ ] **Step 3: Commit** – `git commit -m "Kalenderfenster: Seitenleiste zum Ansehen, Zustaende"`

### Task 7: Wege ins Fenster und Launcher-Befehl

**Files:**
- Modify: `modules/calendar/CalendarState.qml` (`Component.onCompleted`: `Events.activateHandler = ev => CalendarState.showEvent(ev)`)
- Modify: `modules/bar/components/notch/DatePanel.qml`, `Notch.qml` (nach `Events.activate` aus Übersicht, Kalenderseite und Karte die Notch zuklappen: `expanded = false`, `LauncherState.close()`)
- Modify: `modules/launcher/CalendarPanel.qml` (`jumpButton: Events.available`; Symbolknopf `open_in_full` 30 px rechts in der Monatszeile → `CalendarState.showDay(gewählter Tag)`; Klick auf Zeilen → `Events.activate`)
- Modify: `plugins/google-calendar/Main.qml` (`actions: [{ name: "Kalender", icon: "calendar_month", run: () => CalendarState.show(LauncherState.focusedScreen()) }]`, `ipc("open")`), `plugin.json` (`"keybinds": { "open": { "title": "Kalender", "group": "Werkzeuge", "ipc": "open" } }` ohne `keys`)
- Modify: `plugins/google-calendar/SettingsPage.qml` (⋮ „Kalender öffnen“)
- Modify: `modules/services/plugins/Plugins.qml` (`keys: b.keys ?? ""`), `modules/services/hypr/Keybinds.qml` (`luaText`: Binds mit leerem `keys` nicht schreiben), `plugins/plugin.schema.json` (`keys` nicht mehr Pflicht), `plugins/README.md` (`keys` optional: ohne Vorgabe, belegbar auf der Seite Tastenkürzel)
- Modify: `config/dynamic-island/src/dynamic_island/subcommands/plugin.py` und `config/dynamic-island/rust/cli/src/plugin.rs` (fehlendes `keys` erlaubt; vorhandenes muss weiter ein nicht leerer String sein), `config/dynamic-island/rust/compare/plugin_scenarios.py` (Szenario: Bind ohne `keys` ist gültig)

**Interfaces:**
- Consumes: `Events.activateHandler`, `Events.activate` (Teil 1, Task 12); `CalendarPanel.jumpButton` (Teil 1, Task 14); `CalendarState.show`, `showDay`, `showEvent`
- Produces: Launcher-Aktion „Kalender“ (auch ohne Anmeldung, sobald das Plugin an ist), Eintrag „Kalender“ ohne Tasten auf der Seite Tastenkürzel; Klick auf Termin in Übersicht, Kalenderseite, Karte und Eintrag unter der Glocke öffnet das Fenster auf dem Tag mit dem Termin in der Seitenleiste (über `guard`)

- [ ] **Step 1: Write the failing scenario** in `plugin_scenarios.py`: Manifest mit `"keybinds": {"open": {"title": "Kalender", "ipc": "open"}}` → `plugin validate` gültig; `{"keys": "  "}` bleibt ungültig.
- [ ] **Step 2: Run** `cargo build --release` (in `config/dynamic-island/rust`), dann `compare/run.sh plugin` – Expected: Szenario zeigt in beiden Fassungen „ungültig“ (rot).
- [ ] **Step 3: Implement** alle Dateien oben.
- [ ] **Step 4: Verify** – `compare/run.sh plugin` → `GLEICH`, neues Szenario gültig; `docs/settings-shot/shot.sh keybinds tasten.png` mit Plugin an (`PRE`) → Zeile „Kalender“ ohne Tasten; `CAL=1 docs/notch-shot/shot.sh calendar notch-kalender-knopf.png 900 640` → Knopf nach Mockup `notch-kalender.png`.
- [ ] **Step 5: Commit** – `git commit -m "Kalenderfenster: Launcher-Befehl ohne Kuerzel, Spruenge aus der Notch"`

## Stufe 6: Bearbeiten im Formular

### Task 8: Freigabe prüfen

- [ ] **Step 1:** In der Spec unter „Risiko“ steht das Ergebnis des 8-Tage-Tests aus Teil 1, Task 10. Steht dort „bestanden“, weiter mit Task 9. Sonst: Plan hier beenden und dem Nutzer melden.

### Task 9: Helfer liest und legt an, löscht

**Files:**
- Modify: `plugins/google-calendar/gcal.py`
- Test: `plugins/google-calendar/tests/test_gcal_write.py`

**Interfaces:**
- Consumes: `Api`, `normalize`, Cache aus Teil 1 (Tasks 2–4)
- Produces:
  - `get` (Felder `calendar`, `id`) → `{ ok, event, series }`; `series` = `null` oder `{ id, etag, rule, start, end, timeZone }`, `rule` ∈ `"daily"|"weekdays"|"weekly"|"monthly"|"yearly"|"custom"`
  - `create` (Feld `draft` = `{ calendar, title, location, allDay, start, end, reminders, recurrence }`) → `{ ok, event }`
  - `delete` (Felder `calendar`, `id`, `etag`, `scope`, `series`, `seriesEtag`) → `{ ok }`, 410 = Erfolg, 412 → `{ ok: false, error: "conflict", event }`, 404 → `{ ok: false, error: "gone" }`
  - `RRULES = { "daily": "RRULE:FREQ=DAILY", "weekdays": "RRULE:FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR", "weekly": "RRULE:FREQ=WEEKLY", "monthly": "RRULE:FREQ=MONTHLY", "yearly": "RRULE:FREQ=YEARLY" }`; Erkennung über genau diese Regeln (BYDAY-Reihenfolge egal), sonst `"custom"`
  - Erinnerung im Auftrag: `"calendar"` → `{ useDefault: true }`, `"none"` → `{ useDefault: false, overrides: [] }`, Zahl → `{ useDefault: false, overrides: [{ method: "popup", minutes }] }`; fehlt das Feld, wird `reminders` nicht gesendet
  - `sync` bekommt optional `only: [kalender]` (nach Schreibbefehlen nur der betroffene Kalender)
  - `remember` (Feld `calendar`) → `{ ok }`, schreibt `lastUsed` in `calendars.json`; `calendars` liefert zusätzlich `lastUsed`
  - Schreibantworten tragen sich sofort in `events.json` bzw. die Monatsdatei ein

- [ ] **Step 1: Write the failing tests:**

```python
def test_every_write_has_send_updates_none(self):  # create, delete: Query enthält sendUpdates=none
def test_create_body(self):                         # Titel leer → summary "(Ohne Titel)"; timeZone = Zone des Rechners; recurrence ["RRULE:FREQ=WEEKLY"] bei "weekly"
def test_create_all_day_exclusive_end(self):        # allDay start "2026-12-19" end "2026-12-20" → {"date": …}, keine dateTime
def test_create_writes_cache(self):                 # Antwort-Termin steht danach in events.json
def test_get_instance_with_series(self):            # Instanz mit recurringEventId → series.rule "weekly", series.etag aus GET der Serie
def test_get_custom_rule(self):                     # "RRULE:FREQ=WEEKLY;INTERVAL=2" → "custom"
def test_delete_if_match(self):                     # If-Match = etag; scope "all" → DELETE auf series mit seriesEtag
def test_delete_410_is_ok(self):
def test_delete_412_conflict_no_retry(self):        # genau ein DELETE, danach GET; Antwort conflict mit neuem event
def test_delete_404_gone(self):
def test_sync_only_one_calendar(self):              # only ["c2"] → kein events.list für c1, c1-Termine bleiben aus dem Cache
def test_remember_last_used(self):                  # remember c2 → calendars.json hat lastUsed "c2", Datei 0600
```

- [ ] **Step 2: Run** `python3 -m unittest discover -s plugins/google-calendar/tests -v` – Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** – Expected: PASS (auch alle Tests aus Teil 1).
- [ ] **Step 5: Commit** – `git commit -m "Google Kalender: Helfer get, create, delete"`

### Task 10: Helfer ändert und verschiebt

**Files:**
- Modify: `plugins/google-calendar/gcal.py`
- Test: `plugins/google-calendar/tests/test_gcal_write.py`

**Interfaces:**
- Consumes: Task 9 (`get`, `RRULES`, Erinnerungs-Abbildung)
- Produces:
  - `update` (Felder `calendar`, `id`, `etag`, `scope` `"this"|"all"`, `series`, `seriesEtag`, `changes` ⊆ `{ title, location, allDay, start, end, reminders, recurrence }`) → `{ ok, event }`, 412 → `conflict` mit neuem Stand, 404/410 → `gone`
  - `move` (Felder `calendar`, `id`, `etag`, `to`, `changes`) → erst `events.move`, dann PATCH der `changes` mit dem ETag der Move-Antwort; Fehler danach → `{ ok: false, error, moved: true, event }`; Serientermine → `{ ok: false, error: "api" }` ohne Anfrage
  - Zeitfelder in `changes`: mit Uhrzeit ISO mit Offset des Rechners, ganztägig `"JJJJ-MM-TT"` (Ende exklusiv)

- [ ] **Step 1: Write the failing tests:**

```python
def test_patch_contains_only_changes(self):          # changes {"title": "Neu"} → Rumpf genau {"summary": "Neu"}, Methode PATCH, nie PUT
def test_patch_if_match(self):
def test_412_returns_conflict_once(self):            # genau ein PATCH; event = frisch geholter Stand
def test_time_zone_is_kept(self):                    # Termin in "America/New_York": neue Zeit 15:00+01:00 → dateTime "09:00:00-05:00", timeZone "America/New_York"
def test_all_day_toggle_sends_date(self):            # allDay True → start {"date": …, "dateTime": None}
def test_scope_all_moves_time_not_day(self):         # Serie beginnt 2026-12-07 10:00; changes start 2026-12-16 11:00 end 12:30 (gleicher Wochentag-Termin)
                                                     # → PATCH auf series: start 2026-12-07T11:00, end 2026-12-07T12:30, mit If-Match seriesEtag
def test_scope_all_rejects_day_change(self):         # changes.allDay oder anderer Tag als die Instanz → {ok: False, error: "api"}, keine Anfrage
def test_scope_all_never_touches_exceptions(self):   # keine Anfrage an /instances, kein DELETE
def test_recurrence_never_on_existing_series(self):  # scope this/all mit changes.recurrence → wird nicht gesendet (Rumpf ohne "recurrence")
def test_recurrence_on_single_event(self):           # Einzeltermin + "weekly" → Rumpf recurrence ["RRULE:FREQ=WEEKLY"]
def test_move_then_patch(self):                      # Reihenfolge POST …/move?destination=c2, dann PATCH mit If-Match = ETag der Move-Antwort
def test_move_patch_fails_reports_moved(self):       # PATCH 500 → {ok: False, error: "api", moved: True, event: <Stand aus c2>}
def test_move_fails_changes_nothing(self):           # move 403 → kein PATCH, {ok: False, error: "api"} ohne moved
def test_move_series_refused(self):
```

- [ ] **Step 2: Run** – Expected: FAIL.
- [ ] **Step 3: Implement** (Umrechnung mit `zoneinfo.ZoneInfo`).
- [ ] **Step 4: Run** – Expected: PASS.
- [ ] **Step 5: Commit** – `git commit -m "Google Kalender: Helfer update und move mit ETag, Serien, Zeitzonen"`

### Task 11: Schreibaufträge in `Events` und im Plugin

**Files:**
- Modify: `modules/services/calendar/Events.qml`, `plugins/google-calendar/Main.qml`

**Interfaces:**
- Consumes: `request(cmd: string, fields: var, done: var)` des Plugins (Teil 1, Task 7); Helferbefehle aus Tasks 9–10
- Produces (`Events`):
  - `writable: bool` (Quelle hat `canWrite: true` und `state === "ok"`)
  - `calendarOf(id: string): var`, `canEdit(ev: var): bool` (über `editlogic.canEdit`)
  - `fetch(ev: var, done: var): void`, `create(draft: var, done: var): void`, `update(ev: var, changes: var, scope: string, done: var): void`, `move(ev: var, calendarId: string, changes: var, done: var): void`, `remove(ev: var, scope: string, done: var): void`
  - `busy: bool`; Aufträge laufen einzeln nacheinander
  - `done(result)` mit `result = { ok, error: ""|"conflict"|"gone"|"network"|"auth"|"api", event, moved }`
- Plugin: `canWrite: true`, `lastUsed: string`; nach Erfolg ersetzt/ergänzt/entfernt es den Termin sofort in `events` bzw. `months` und startet `sync` mit `only: [kalender]`; nach `create` schickt es `remember` (Task 9)

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Verify** – Helfertests PASS; `CAL=1 LOG=40 docs/calendar-shot/shot.sh woche x.png` ohne Fehler (`FakeCalendar` bekommt `canWrite: true` und ein `request`, das Erfolg meldet).
- [ ] **Step 3: Commit** – `git commit -m "Kalender: Schreibauftraege in Events"`

### Task 12: Formularlogik `editlogic.js`

**Files:**
- Create: `modules/calendar/editlogic.js`
- Test: `modules/calendar/tests/tst_editlogic.qml`

**Interfaces:**
- Consumes: `eventlogic.js`
- Produces:
  - `canEdit(ev, cal, writable): bool`
  - `reminderKey(ev): string` (`"calendar"|"none"|"0"|"5"|"10"|"15"|"30"|"60"|"1440"|"custom"`)
  - `formOf(ev): object`, `newDraft(day: string, calendar: string, minutes: int | null): object` (eine Stunde, auf halber Stunde; `null` = ganztägig)
  - `diff(original: object, form: object): object` (nur angefasste Felder; Kalenderwechsel als eigenes Feld `calendar`)
  - `seriesChoice(ev, changes, rule: object): string` → `""` (keine Serie), `"both"`, `"thisOnly"` (Tag oder `allDay` geändert; mit `rule.timeAllNeedsNoExceptions && series.hasExceptions` auch bei Uhrzeit oder Dauer)
  - `parseTimeInput(s: string): string | null` (`"HH:MM"`), `parseDateInput(s: string, ref: string): string | null`
  - `withStart(form, newStart): object` (Dauer bleibt), `endValid(form): bool`, `toggleAllDay(form): object`
  - `afterSync(selected, dirty: bool, byKey: object): string` (`"keep"|"replace"|"close"`)
  - `resultLine(result): object` → `{ text, error: bool, then: "reload"|"close"|"keep"|"reloadMoved" }` nach Spec-Tabelle „Konflikt und Fehler beim Speichern“

- [ ] **Step 1: Write the failing tests:**

```qml
function test_can_edit_table() { /* owner+own+ohne Gäste+default → true; reader; fremder Veranstalter; mit Gästen; birthday; writable false → false */ }
function test_reminder_key() { compare(E.reminderKey({ reminderMode: "default" }), "calendar"); compare(E.reminderKey({ reminderMode: "custom", reminders: [60] }), "60"); compare(E.reminderKey({ reminderMode: "other", reminders: [10, 30] }), "custom") }
function test_diff_only_touched() { compare(E.diff(form, Object.assign({}, form, { title: "Neu" })), { title: "Neu" }) }
function test_series_choice() { compare(E.seriesChoice(serie, { title: "x" }, rule), "both"); compare(E.seriesChoice(serie, { start: otherDay }, rule), "thisOnly"); compare(E.seriesChoice(serie, { allDay: true }, rule), "thisOnly"); compare(E.seriesChoice(single, { title: "x" }, rule), "") }
function test_parse_time_input() {                                                       // Review Focus 3
    compare(E.parseTimeInput("9"), "09:00"); compare(E.parseTimeInput("930"), "09:30"); compare(E.parseTimeInput("9:30"), "09:30")
    compare(E.parseTimeInput("09.30"), "09:30"); compare(E.parseTimeInput("24:00"), null); compare(E.parseTimeInput("25:61"), null)
}
function test_parse_date_input() { compare(E.parseDateInput("19.12.", "2026-12-01"), "2026-12-19"); compare(E.parseDateInput("19.12.26", "2026-12-01"), "2026-12-19"); compare(E.parseDateInput("31.02.2027", "2026-12-01"), null) }
function test_start_moves_end() { var f = E.withStart(form1530to1600, "2026-12-19T16:00"); compare(f.end, "2026-12-19T16:30") }
function test_end_before_start_invalid() { verify(!E.endValid({ allDay: false, start: "…T16:00", end: "…T15:00" })) }
function test_toggle_all_day_roundtrip() {                                               // Review Focus 4
    var a = E.toggleAllDay(form1530to1600); compare([a.start, a.end], ["2026-12-19", "2026-12-20"])
    var b = E.toggleAllDay(a); compare([b.start, b.end], ["2026-12-19T15:30", "2026-12-19T16:00"])
    var c = E.toggleAllDay(allDayForm("2026-12-19", "2026-12-20")); compare([c.start, c.end], ["2026-12-19T09:00", "2026-12-19T10:00"])
}
function test_after_sync() {                                                             // Review Focus 5
    compare(E.afterSync(ev, false, {}), "close"); compare(E.afterSync(ev, true, {}), "keep")
    compare(E.afterSync(ev, false, byKeyWithNewerEtag), "replace"); compare(E.afterSync(ev, true, byKeyWithNewerEtag), "keep")
}
function test_result_lines() {
    compare(E.resultLine({ ok: false, error: "conflict" }).text, "Inzwischen geändert, neuer Stand geladen")
    compare(E.resultLine({ ok: false, error: "gone" }).then, "close")
    compare(E.resultLine({ ok: false, error: "network" }).text, "Kein Netz, nicht gespeichert")
    compare(E.resultLine({ ok: false, error: "api" }).text, "Google hat die Änderung abgelehnt")
    compare(E.resultLine({ ok: false, error: "api", moved: true }).text, "Verschoben, Änderungen nicht gespeichert")
}
```

- [ ] **Step 2: Run** `QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input modules/calendar/tests` – Expected: FAIL.
- [ ] **Step 3: Implement.** `rule` ist ein Objekt `{ timeAllNeedsNoExceptions: false }` aus `CalendarState`; Task 13 schaltet es je nach Prüfergebnis.
- [ ] **Step 4: Run** – Expected: 0 failed.
- [ ] **Step 5: Commit** – `git commit -m "Kalenderfenster: Formularlogik"`

### Task 13: Seitenleiste zum Bearbeiten

**Files:**
- Create: `modules/calendar/DateField.qml`, `modules/calendar/TimeField.qml`
- Modify: `modules/calendar/EventEditor.qml`, `CalendarCard.qml`, `CalendarState.qml`, `i18n/en.js`

**Interfaces:**
- Consumes: `editlogic.*` (Task 12), `Events.canEdit`, `fetch`, `create`, `update`, `move`, `remove`, `writable`, `busy` (Task 11), `CalendarState.guard`, `dirty`, `pending`; `MonthGrid` (Teil 1); `AccountField`, `SettingsDropdown`, `SettingsSwitch`, `SettingsMenuButton`, `TextButton`
- Produces: `EventEditor { property var ev; property var draft; readonly property bool dirty; property string confirm: "" /* "", "series", "seriesThis", "delete", "deleteSeries", "discard" */; property string line; property bool lineError }` (die Namen `confirm` und `line` setzt der Render-Harness)
  - `DateField { property string value; property string ref; property bool invalid; signal edited(string value) }` (Anzeige „Sa 19.12.2026“, Klick klappt `MonthGrid` darunter auf)
  - `TimeField { property string value; property bool invalid; signal edited(string value) }` (Mausrad ±15 min)

Verhalten genau nach Spec Ansicht 5 „Seitenleiste“, „Rückfragen“, „Was sich ändern lässt“, „Konflikt und Fehler beim Speichern“: beim Öffnen eines Serientermins `Events.fetch` (Regel und Serien-ETag); Erinnerung- und Wiederholungs-Optionen wie in der Spec, gesperrt mit Deckkraft 0,4 ohne Erklärung; „Kalender“ nur Kalender mit Schreibrecht, bei Serien gesperrt; neuer Termin: Hauptkalender, sonst `lastUsed`, Fokus im Titel; „Neuer Termin“ legt in der Woche heute (liegt heute nicht im Zeitraum: am Montag) zur nächsten halben Stunde an, im Monat am gewählten Tag um 9:00, jeweils eine Stunde (Annahme, die Spec nennt nur den Tag); „Speichern“ (`filled`) erst bei `dirty`; Enter im Titel speichert; „Neuer Termin“ im Kopf wird schlicht, solange die Seitenleiste offen ist, und ist frei, wenn `Events.writable`; während `Events.busy` Felder und „Speichern“ gesperrt; nach Speichern bleibt sie mit neuem Stand offen, nach Löschen schließt sie; Hintergrund-Abgleich über `afterSync`; `dirty` an `CalendarState.dirty`, `pending` löst „Änderungen verwerfen?“ aus.

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Verify** (Render): `CAL=1 docs/calendar-shot/shot.sh <zustand> fenster-<zustand>.png 1256 836` für `bearbeiten`, `neu`, `serie` (`confirm: "series"`), `loeschen` (`confirm: "delete"`), `verwerfen`, `konflikt` (`line` gesetzt) → nach Mockups `fenster-bearbeiten.png`, `fenster-neu.png`, `fenster-serie.png`, `fenster-loeschen.png`; `python3 i18n/check.py` → 0 fehlen.
- [ ] **Step 3: Prüfschritt am Testkalender (Nutzer, nach Merge und Neustart der Shell):** eigenen Kalender „Test“ in Google anlegen, in der Shell anzeigen; dort anlegen, ändern (Titel, Zeit, Ort, Erinnerung, Wiederholung bei Einzeltermin), in einen anderen Kalender verschieben, löschen; in Google gegenprüfen, dass Beschreibung und Gäste eines vorher in Google angelegten Termins erhalten blieben und keine Mail ging. Konflikt: Termin in Google ändern, dann in der Shell speichern → „Inzwischen geändert, neuer Stand geladen“.
- [ ] **Step 4: Prüfschritt Ausnahmen (Nutzer):** im Testkalender wöchentliche Serie anlegen, zwei Termine einzeln verschieben, dann über „Alle Termine“ die Uhrzeit ändern; in Google nachsehen, ob die beiden Ausnahmen als Dubletten stehen. Ergebnis in der Spec unter „Serien mit Ausnahmen“ festhalten.
- [ ] **Step 5 (nur wenn Dubletten entstehen):** Test zuerst in `test_gcal_write.py`: `test_get_reports_exceptions` (Serie mit verschobener Instanz → `series.hasExceptions` true, ermittelt über `events.instances` der Serie mit `originalStartTime` ≠ `start`); dann `get` erweitern und in `CalendarState` `timeAllNeedsNoExceptions: true` setzen; `tst_editlogic.qml` um `test_series_choice_with_exceptions` ergänzen (`"thisOnly"` bei Uhrzeitänderung, `"both"` bei Titeländerung).
- [ ] **Step 6: Commit** – `git commit -m "Kalenderfenster: Bearbeiten im Formular"`

## Stufe 7: Ziehen

### Task 14: Ziehen im Zeitraster

**Files:**
- Modify: `modules/calendar/layout.js`, `tests/tst_layout.qml`, `WeekView.qml`, `EventBlock.qml`

**Interfaces:**
- Consumes: `Events.update`, `canEdit`, `busy`; `editlogic.seriesChoice`, `resultLine`; `CalendarState.selected`, `dirty`
- Produces (`layout.js`):
  - `GESTURE_PX = 6`, `SNAP_MIN = 15`, `isGesture(dx: real, dy: real): bool`
  - `dragMove(ev, dayDelta: int, minuteDelta: int): { start, end }` (Raster 15 min, auch über Tage)
  - `dragResize(ev, minuteDelta: int): { start, end }` (mindestens 15 min, höchstens 24:00 desselben Tages)
  - `draftAtClick(day: string, minutes: int): { start, end }` (eine Stunde, Beginn auf halber Stunde abgerundet)
  - `draftFromDrag(day: string, m1: int, m2: int): { start, end }` (auf 15 min, Reihenfolge egal)
  - `yToMinutes(y: real): int`

- [ ] **Step 1: Write the failing tests:**

```qml
function test_is_gesture() { verify(!T.isGesture(3, 4)); verify(T.isGesture(6, 0)) }
function test_drag_move_snaps() { compare(T.dragMove(at("09:00", "10:00"), 0, 22).start, "2026-12-16T09:15") }
function test_drag_move_other_day() { compare(T.dragMove(at("09:00", "10:00"), 2, 0).start, "2026-12-18T09:00") }
function test_drag_dst_day() { compare(T.dragMove(onDay("2026-03-28", "09:00", "10:00"), 1, 15).start, "2026-03-29T09:15") }   // Review Focus 1
function test_resize_limits() { compare(T.dragResize(at("09:00", "10:00"), -70).end, "2026-12-16T09:15"); compare(T.dragResize(at("23:00", "23:30"), 120).end, "2026-12-17T00:00") }
function test_draft_click() { compare(T.draftAtClick("2026-12-16", 9 * 60 + 47), { start: "2026-12-16T09:30", end: "2026-12-16T10:30" }) }
function test_draft_drag() { compare(T.draftFromDrag("2026-12-16", 11 * 60 + 5, 9 * 60 + 50), { start: "2026-12-16T09:45", end: "2026-12-16T11:00" }) }
```

- [ ] **Step 2: Run** – Expected: FAIL.
- [ ] **Step 3: Implement** Funktionen und Gesten in `WeekView`/`EventBlock` nach Spec „Ziehen im Raster“ und „Nach dem Loslassen“: Griffzone 6 px an der Unterkante, Hilfslinien nur während der Geste, Esc bricht ab, vorläufiger Platz, kein zweites Ziehen während des Auftrags, Fehler → zurückspringen und Seitenleiste mit `resultLine`; Serientermin → Seitenleiste mit Rückfrage (`seriesChoice`, bei Tageswechsel `"thisOnly"`), „Abbrechen“ springt zurück; offene Seitenleiste für denselben Termin → nur Felder ändern; gesperrte Termine und andere Blöcke bei `dirty` nicht ziehbar (normaler Zeiger); ohne Netz nichts.
- [ ] **Step 4: Run tests** – Expected: 0 failed. Render: `CAL=1 docs/calendar-shot/shot.sh woche …` unverändert gegenüber Task 4 (`compare -metric AE` → 0).
- [ ] **Step 5: Commit** – `git commit -m "Kalenderfenster: Ziehen im Zeitraster"`

### Task 15: Ziehen in der Ganztagsleiste und Abschluss

**Files:**
- Modify: `modules/calendar/layout.js`, `tests/tst_layout.qml`, `WeekView.qml`
- Modify: `NOTCH.md`, `plugins/README.md`, `docs/settings-style.md` (Abschnitt „Kalenderfenster“: gemeinsamer Rahmen `CardWindow`), `i18n/en.js`

**Interfaces:**
- Produces (`layout.js`): `barMove(ev, dayDelta: int): { start, end }` (Uhrzeiten bleiben), `barResize(ev, dayDelta: int): { start, end }` (nur ganztägig, mindestens ein Tag), `barDraft(day1: string, day2: string): { start, end }` (ganztägig, exklusives Ende)

- [ ] **Step 1: Write the failing tests:** `test_bar_move_keeps_times` (Termin 22:00–01:00 um +1 Tag → 22:00–01:00 am Folgetag), `test_bar_resize_min_one_day` (−5 Tage → Ende = Beginn + 1), `test_bar_draft_order` (`barDraft("2026-12-18", "2026-12-16")` → `{ start: "2026-12-16", end: "2026-12-19" }`).
- [ ] **Step 2: Run** – Expected: FAIL.
- [ ] **Step 3: Implement** nach Spec „Ziehen in der Ganztagsleiste“ (Griff 6 px nur bei ganztägigen; kein Ziehen zwischen Leiste und Raster).
- [ ] **Step 4: Verify** – alle Tests: `python3 -m unittest discover -s plugins/google-calendar/tests -v`, `QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input modules/calendar/tests`, `… -input modules/services/calendar/tests` → PASS; `python3 i18n/check.py --unused` → 0 fehlen; Prüfliste `menu-style.md` Abschnitt 5 und die Tabelle „Prüfliste nach menu-style.md“ der Spec durchgehen; Nachher-Bilder aller `calendar-shot`-Zustände nach `docs/mockups/google-kalender/nachher/`.
- [ ] **Step 5: Live-Prüfung (Nutzer, nach Merge und Neustart):** Einstellungsfenster öffnen, Größe ziehen, schließen, wieder öffnen (Größe gemerkt, Verschieben am Kopf geht); Kalenderfenster über Launcher „Kalender“ öffnen (schwebt mittig, ohne Rand), Größe unter 1000 px ziehen (Seitenleiste liegt über dem Raster), Esc schließt Seitenleiste, dann Fenster; Tastenkürzel für „Kalender“ auf der Seite Tastenkürzel vergeben und benutzen.
- [ ] **Step 6: Commit** – `git commit -m "Kalenderfenster: Ziehen in der Ganztagsleiste, Doku"`

---

## Self-Review

- **Spec-Abdeckung:** Fenster teilen → Task 1; `CalendarState`, Fenster, Regel, IPC → 2; Woche (Kopf, Leiste, Raster, Jetzt-Linie, Blöcke, Überlappung) → 3, 4; Monat → 5; Seitenleiste ansehen, „nicht angemeldet“, „abgelaufen“, „ohne Netz“, Esc → 6; Launcher-Befehl ohne Kürzel, Sprünge aus Übersicht, Kalenderseite, Karte, Glocke, Symbolknopf, ⋮ „Kalender öffnen“ → 7; Freigabe nach 8-Tage-Test → 8; Helfer `get/create/update/move/delete` mit allen Pflicht-Tests der Spec (PATCH nur Änderungen, `If-Match`, 412 ohne zweiten Versuch, 410 als Erfolg, „Alle“ ohne Tageswechsel, `timeZone` bleibt, keine `recurrence` an Serien, `move` vor PATCH, `moved: true`, exklusives Ende) → 9, 10; ein Auftrag zur Zeit, sofort eintragen, Abgleich nach Schreiben → 11; Formular, Rückfragen, Sperren, Konflikte, ungespeicherte Änderungen, Prüfschritte Testkalender und Ausnahmen → 12, 13; Ziehen → 14, 15. Stufe 8 bewusst ohne Tasks.
- **Lücken behoben:** Keybind ohne Tasten war in Python-CLI, Rust-CLI und Schema verboten (Task 7 ändert alle drei samt Vergleichsszenario); „zuletzt benutzter Kalender“ brauchte einen Schreibweg in `calendars.json` (`remember`, Task 11); Abgleich nach Schreiben „für den betroffenen Kalender“ brauchte `sync` mit `only` (Task 9); der Klick auf Notch-Termine brauchte einen Weg vom Kern-Dienst zum Fenster ohne Abhängigkeit `services → calendar` (`Events.activateHandler`, gesetzt von `CalendarState`).
- **Typen:** `Events`-API, Termin-Form, Quellen-Eigenschaften, `request(cmd, fields, done)`, `Events.activateHandler`, `CalendarPanel.jumpButton`, `MonthGrid`, `EventRow`, `FakeCalendar.qml` heißen wie in Teil 1.
- **Proportion:** rund 450 Zeilen (Teil 1 rund 600, zusammen etwa 78 % der Spec); Code nur in Tests und Protokollformen.
