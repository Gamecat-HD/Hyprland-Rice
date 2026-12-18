pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
import qs.modules.services.config
import qs.modules.widgets

// Launcher-Inhalt der Notch: Suchfeld mit optionalem Favoriten-Schalter und Trefferliste.
// Steckt wie das DatePanel in der Karte der Notch – die sagt nur, wo es
// anfängt (`topOffset`) und wie rund die Kartenecken sind.
//
// Drei Quellen:
//   ohne Präfix   Desktop-Einträge (Favoriten zuerst)
//   `>`           Aktionen aus LauncherActions, sonst als Shell-Befehl
//   `>name ...`   eigener Listen-Modus, falls unter `modes` registriert
//
// Die Wallpaper-Auswahl ist bewusst NICHT hier drin, sondern eine eigene
// Ansicht mit eigenem Suchfeld (WallpaperPanel.qml) – die Notch zeigt je nach
// LauncherState.mode die eine oder die andere.
Item {
    id: panel

    // ---- Schnittstelle zur Notch ----
    property real topOffset: 0
    property real cardRadius: 18
    property real inset: 2
    property bool active: false          // true, solange der Launcher offen ist

    readonly property real outerWidth: implicitWidth + inset * 2
    readonly property real outerHeight: implicitHeight + inset
    // Höhe, die die Karte im schlimmsten Fall braucht (für die Fenster-Reserve)
    readonly property real maxOuterHeight: searchRow.height + maxListHeight + 12 + inset

    // Eigene Listen-Modi: { wallpaper: quelle, ... }
    // Eine Quelle braucht `results(query)` -> [{ name, desc, icon }]
    // und `activate(item)`.
    property var modes: ({})

    readonly property string prefix: ">"
    readonly property real maxListHeight: 340
    readonly property int maxResults: 40

    readonly property bool actionMode: searchRow.text.startsWith(prefix)
    readonly property string actionQuery: searchRow.text.slice(prefix.length)
    readonly property string modeName: actionMode ? actionQuery.split(" ")[0] : ""
    readonly property var modeSource: panel.modes[modeName] ?? null
    readonly property string modeQuery: actionQuery.slice(modeName.length + 1)

    property bool favoritesOnly: false

    // Treffer als schlichte Objekte: { kind, name, desc, icon, ... }
    readonly property var results: {
        if (panel.modeSource)
            return panel.modeResults();
        if (panel.actionMode)
            return panel.actionResults();
        return panel.appResults(searchRow.text.trim().toLowerCase());
    }

    anchors {
        left: parent.left
        right: parent.right
        leftMargin: panel.inset
        rightMargin: panel.inset
    }
    y: panel.topOffset
    implicitWidth: 620
    implicitHeight: searchRow.height + listWrapper.implicitHeight

    // Per LazyPanel entsteht die Ansicht bereits aktiv – dann gibt es kein
    // Wechsel-Signal, die Startarbeit (Fokus, Suchfeld) wird nachgeholt
    Component.onCompleted: {
        LauncherState.warmApps();
        if (panel.active)
            Qt.callLater(panel.activeChanged);
    }

    onActiveChanged: {
        if (active) {
            searchRow.text = "";
            panel.favoritesOnly = false;
            // Immer beim besten Treffer anfangen, auch wenn die Suche schon leer war
            panel.current = panel.results.length > 0 ? 0 : -1;
            panel.selectedKey = panel.hitKey(panel.results[panel.current]);
            // Zeigerposition von vor dem Schliessen zaehlt nicht
            pointer.last = Qt.point(-1, -1);
            settle.restart();
            // Nach dem Sichtbarwerden fokussieren (wichtig bei warmgehaltenem LazyPanel)
            Qt.callLater(() => { if (panel.active) searchRow.forceActiveFocus(); });
        }
    }

    // Kennung eines Treffers, um ihn in einer neu berechneten Liste wiederzufinden
    function hitKey(hit: var): string {
        return hit ? `${hit.kind}:${hit.id ?? hit.name}` : "";
    }

    // Markierte Zeile. Eigene Property statt ListView.currentIndex: die
    // ListView setzt ihren Index bei jedem neuen Modell selbst auf 0.
    property int current: -1
    // Suche (Text, Favoritenfilter) geaendert -> zurueck auf den besten Treffer.
    // Liest Quickshell nur die Desktop-Eintraege neu ein (passiert bei jeder
    // neuen Datei in ~ oder /, liefert jedes Mal ein neues Array), bleibt die
    // gewaehlte Zeile gewaehlt.
    property string selectedKey: ""
    property string lastSearch: ""

    onCurrentChanged: panel.selectedKey = panel.hitKey(panel.results[panel.current])

    onResultsChanged: {
        const searchNow = `${panel.favoritesOnly}|${searchRow.text}`;
        let index = -1;
        if (searchNow === panel.lastSearch && panel.selectedKey !== "")
            index = panel.results.findIndex(hit => panel.hitKey(hit) === panel.selectedKey);
        panel.lastSearch = searchNow;
        panel.current = index >= 0 ? index : panel.results.length > 0 ? 0 : -1;
        // Gleicher Index, anderer Treffer: onCurrentChanged kommt dann nicht
        panel.selectedKey = panel.hitKey(panel.results[panel.current]);
        // Liste wurde neu aufgebaut: synthetisches Hover unter dem ruhenden
        // Zeiger darf die Auswahl nicht an sich ziehen
        settle.restart();
    }

    // Kurz nach dem Oeffnen bzw. Neuaufbau der Liste merkt sich der Hover nur
    // die Zeigerposition (siehe HoverHandler unten)
    Timer {
        id: settle

        interval: Appearance.morphDuration + 80
    }

    // ---- Quellen ----
    // Einfaches Scoring auf dem vorberechneten Index aus LauncherState:
    // Namenstreffer schlagen Beschreibungstreffer, 0 fliegt raus
    function score(item: var, needle: string): int {
        if (needle === "")
            return 1;
        if (item.nameLower === needle)
            return 100;
        if (item.nameLower.startsWith(needle))
            return 80;
        if (item.nameLower.includes(needle))
            return 60;

        return item.haystack.includes(needle) ? 30 : 0;
    }

    function appResults(needle: string): var {
        const list = LauncherState.indexedApps;
        // Leere Suche (Start des Launchers): Index ist bereits sortiert –
        // Favoriten vorziehen und ohne Sortieren abschneiden
        if (needle === "") {
            const favs = [];
            const rest = [];
            for (const item of list) {
                const favorite = LauncherFavorites.isFavorite(item.id);
                if (panel.favoritesOnly && !favorite)
                    continue;
                const hit = {
                    points: favorite ? 11 : 1,
                    kind: "app",
                    name: item.name,
                    desc: item.desc,
                    icon: item.icon,
                    id: item.id,
                    favorite,
                    entry: item.entry
                };
                if (favorite)
                    favs.push(hit);
                else if (rest.length < panel.maxResults)
                    rest.push(hit);
            }
            return favs.concat(rest).slice(0, panel.maxResults);
        }

        const scored = [];
        for (const item of list) {
            const favorite = LauncherFavorites.isFavorite(item.id);
            if (panel.favoritesOnly && !favorite)
                continue;

            const points = panel.score(item, needle);
            if (points > 0)
                scored.push({
                    points: points + (favorite ? 10 : 0),   // Favoriten nach oben
                    kind: "app",
                    name: item.name,
                    desc: item.desc,
                    icon: item.icon,
                    id: item.id,
                    favorite,
                    entry: item.entry
                });
        }

        scored.sort((a, b) => b.points - a.points || a.name.localeCompare(b.name));
        return scored.slice(0, panel.maxResults);
    }

    function actionResults(): var {
        const hits = LauncherActions.search(panel.actionQuery).map(action => ({
            kind: "action",
            name: I18n.tr(action.name),
            // Ohne `desc` leer – I18n.tr ist auf string getypt und machte
            // aus undefined sonst den Text "undefined"
            desc: action.desc ? I18n.tr(action.desc) : "",
            icon: action.icon,
            action
        }));

        // Kein Treffer, aber etwas getippt -> als Shell-Befehl anbieten
        const raw = panel.actionQuery.trim();
        if (hits.length === 0 && raw !== "")
            hits.push({
                kind: "command",
                name: raw,
                desc: I18n.tr("Als Befehl ausführen"),
                icon: "terminal",
                command: raw
            });

        return hits;
    }

    function modeResults(): var {
        return panel.modeSource.results(panel.modeQuery).map(item => ({
            kind: "mode",
            name: item.name,
            desc: item.desc ?? "",
            icon: item.icon ?? "",
            item
        }));
    }

    // ---- Auslösen ----
    function activate(index: int): void {
        const hit = panel.results[index];
        if (!hit)
            return;

        if (hit.kind === "app") {
            hit.entry.execute();
        } else if (hit.kind === "action") {
            if (hit.action.mode) {
                // Autocomplete: Liste in den Modus schalten, offen lassen
                searchRow.text = `${panel.prefix}${hit.action.mode} `;
                return;
            }
            hit.action.run();
            // Aktionen, die die Karte umschalten statt etwas auszufuehren,
            // duerfen sie nicht gleich wieder zumachen
            if (hit.action.keepOpen)
                return;
        } else if (hit.kind === "command") {
            Quickshell.execDetached(["sh", "-lc", hit.command]);
        } else if (hit.kind === "mode") {
            panel.modeSource.activate(hit.item);
        }

        LauncherState.close();
    }

    function move(delta: int): void {
        const count = panel.results.length;
        if (count === 0)
            return;
        panel.current = (panel.current + delta + count) % count;
        list.positionViewAtIndex(panel.current, ListView.Contain);
    }

    function toggleFavorite(index: int): void {
        const hit = panel.results[index];
        if (hit?.kind === "app")
            LauncherFavorites.toggle(hit.id);
    }

    // ---- Suchzeile ----
    SearchRow {
        id: searchRow

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        icon: panel.modeSource ? "list" : panel.actionMode ? "terminal" : "search"
        iconColor: panel.actionMode ? Colors.primary : Colors.fgSurfaceVariant
        placeholder: panel.favoritesOnly ? I18n.tr("Favoriten durchsuchen…") : I18n.tr("Suchen…")

        onEscapePressed: LauncherState.close()
        onSubmitted: panel.activate(panel.current)
        onUpPressed: panel.move(-1)
        onDownPressed: panel.move(1)
        onTabPressed: panel.move(1)
        onBacktabPressed: panel.move(-1)

        // Favoriten-Filter (nur mit Config.launcher.favoritesFilter)
        IconButton {
            visible: Config.launcher.favoritesFilter
            // Unicode statt Material Symbols: die gefüllte Variante gibt es
            // dort nur über die FILL-Achse, und die greift mit dieser
            // Schriftdatei nicht (fontconfig meldet sie als nicht-variabel).
            icon: panel.favoritesOnly ? "★" : "☆"
            active: panel.favoritesOnly
            onClicked: {
                // Favoriten filtern nur Apps – aus den Aktionen geht es zurück
                if (panel.actionMode)
                    searchRow.text = "";
                panel.favoritesOnly = !panel.favoritesOnly;
                searchRow.forceActiveFocus();
            }
        }
    }

    // ---- Trefferliste ----
    Item {
        id: listWrapper

        anchors {
            top: searchRow.bottom
            left: parent.left
            right: parent.right
        }
        // Ohne Treffer traegt die Liste nichts bei (contentHeight == 0). Dann
        // waere der Wrapper nur 12px hoch, waehrend der Hinweis darunter rund
        // 16px braucht -- er ragte unten aus der Karte heraus und stand damit
        // ohne Hintergrund vor den Fenstern dahinter. Im leeren Fall richtet
        // sich die Hoehe deshalb nach dem Hinweis.
        implicitHeight: panel.results.length === 0
            ? emptyHint.implicitHeight + 24
            : Math.min(panel.maxListHeight, list.contentHeight + 12)

        ListView {
            id: list

            anchors.fill: parent
            anchors.margins: 6
            clip: true
            spacing: 2
            model: panel.results
            boundsBehavior: Flickable.StopAtBounds
            // Ohne Highlight-Item trotzdem aus: sonst fuehrt die ListView ein
            // unsichtbares Highlight dem aktuellen Eintrag nach (400 px/s, auch
            // highlightMoveDuration: 0 zaehlt als "nicht gesetzt") – bei ~600 px
            // Zeilenbreite zeichnete das Fenster nach jedem Oeffnen 1,5 s mit 180 Hz.
            highlightFollowsCurrentItem: false

            // Mausrad: weich animiert, drei Zeilen pro Rastung. Hi-Res-Räder
            // liefern Bruchteile davon, das ergibt hier von selbst ein
            // stufenloses Scrollen.
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

                onWheel: event => {
                    const angle = event.angleDelta.y + event.angleDelta.x;
                    const pixels = event.pixelDelta.y + event.pixelDelta.x;
                    const delta = angle !== 0 ? angle / 120 : pixels / 40;

                    const step = 46 * 3;
                    const max = Math.max(0, list.contentHeight - list.height);
                    const from = scrollAnim.running ? scrollAnim.to : list.contentY;
                    const to = Math.max(0, Math.min(max, from - delta * step));

                    scrollAnim.stop();
                    scrollAnim.from = list.contentY;
                    scrollAnim.to = to;
                    scrollAnim.start();
                    event.accepted = true;
                }
            }

            NumberAnimation {
                id: scrollAnim

                target: list
                property: "contentY"
                duration: 160
                easing.type: Easing.OutCubic
            }

            // Maus-Hover markiert nur bei echter Zeigerbewegung. Baut sich die
            // Liste beim Tippen neu auf, meldet die Zeile unter dem ruhenden
            // Zeiger sonst "entered" – und Enter startete die falsche App.
            // Das erste Ereignis kurz nach dem Oeffnen/Neuaufbau (`settle`) ist
            // so ein synthetisches und merkt nur die Position; spaeter zaehlt
            // schon das erste.
            HoverHandler {
                id: pointer

                property point last: Qt.point(-1, -1)

                // Beim Sprung von aussen kann `hovered` erst nach der Position kommen
                onHoveredChanged: pointer.track()
                onPointChanged: pointer.track()

                function track(): void {
                    const p = pointer.point.scenePosition;
                    if (!pointer.hovered || (p.x === pointer.last.x && p.y === pointer.last.y))
                        return;
                    const first = pointer.last.x < 0;
                    pointer.last = p;
                    if (first && settle.running)
                        return;
                    const c = list.mapToItem(list.contentItem, pointer.point.position);
                    const index = list.indexAt(c.x, c.y);
                    if (index >= 0)
                        panel.current = index;
                }
            }

            // modelData deklariert ResultItem selbst – hier nochmal `required`
            // zu schreiben würde es verschatten, dann bleibt es in der Basis
            // uninitialisiert und der Delegat stirbt.
            delegate: ResultItem {
                required property int index

                width: ListView.view.width
                position: index
                selected: panel.current === index

                onActivated: panel.activate(index)
                // Hover-Auswahl macht der HoverHandler der Liste (nur bei Bewegung)
                onFavoriteToggled: panel.toggleFavorite(index)
            }
        }

        EmptyText {
            id: emptyHint

            anchors.centerIn: parent
            // Leere Favoritenliste bleibt leer
            shown: panel.results.length === 0 && !panel.favoritesOnly
            text: I18n.tr("Keine Treffer")
        }
    }
}
