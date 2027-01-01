pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
import qs.modules.services.config
import qs.modules.services.calendar
import qs.modules.widgets
import "../../../services/calendar/eventlogic.js" as L

// Ausklapp-Inhalt der Notch: Monat + Tagesstreifen als Karussell, darunter
// – nur auf heute – was gerade laeuft oder in 2 h beginnt (Events, Schalter
// notch.events). Klick auf einen Tag oder eine Zeile: dayActivated.
// Bringt alles Datums-Bezogene selbst mit – Datumsrechnung, Gesten (Rad und
// Ziehen), Einschub-Animation und die eigene Einrückung in der Karte. Die Notch
// sagt nur, wo es anfängt (`topOffset`) und worauf die Gesten gelten sollen.
Item {
    id: panel

    // ---- Schnittstelle zur Notch ----
    // Oberkante innerhalb der Karte (= Unterkante des Uhr-Bands)
    property real topOffset: 0
    // Rundung der Karte; die Vignette folgt ihr, sonst füllt sie die Ecken
    // wieder rechteckig auf
    property real cardRadius: 18
    // Abstand zur Kartenkante, damit Rand und Ecken frei bleiben
    property real inset: 2
    // Fläche fürs Mausrad. Ohne Zuweisung gilt nur das Panel selbst – die Notch
    // reicht ihre ganze Karte rein, sonst passiert nichts, solange der Zeiger
    // noch über der Uhr steht. Gezogen wird dagegen nur im Datumsstreifen
    // (siehe DragHandler unten).
    property Item gestureArea: panel
    // Von außen abschaltbar – die Notch legt das Ziehen still, solange ihre
    // eigene Geste (Launcher aufziehen) läuft.
    property bool dragEnabled: true
    // Grundton der Karte, in den die Randverlaeufe auslaufen (die Notch ist
    // schwarz bzw. beim hellen Schema im Theme-Hintergrund)
    property color fadeColor: Colors.background

    // Platz, den die Karte für das Panel bereithalten muss
    readonly property real outerWidth: implicitWidth + inset * 2
    readonly property real outerHeight: implicitHeight + inset
    // Damit die Notch beim Ziehen nicht zuklappt
    readonly property bool dragging: dragHandler.active

    // ---- Datum ----
    // Verschiebung gegenüber heute, in Tagen. Die Notch setzt das beim
    // Zuklappen zurück.
    property int dayOffset: 0
    // Kommt von der Uhr der Notch (spart eine zweite SystemClock je Monitor).
    // Ueber den Tages-Schluessel entkoppelt, damit die 17 Tages-Spalten nur
    // um Mitternacht neu rechnen statt jede Minute.
    property date currentDate: new Date()
    readonly property string todayKey: `${panel.currentDate.getFullYear()}-${panel.currentDate.getMonth()}-${panel.currentDate.getDate()}`
    readonly property date today: {
        const p = panel.todayKey.split("-");
        return new Date(Number(p[0]), Number(p[1]), Number(p[2]));
    }
    readonly property date focusDay: panel.addDays(today, dayOffset)
    readonly property string focusKey: L.dayKey(panel.focusDay)

    // Von aussen einstellbar: die angedockte Notch ist breiter und zeigt mehr Tage
    property real columnWidth: 26
    readonly property real columnSpacing: 2
    readonly property real step: columnWidth + columnSpacing
    property int visibleColumns: 7
    // gerendert wird -n..+n (eine mehr als sichtbar), außen frisst die Vignette
    property int sideColumns: Math.ceil(visibleColumns / 2)
    readonly property real topPadding: 8

    // ---- Termine ----
    // Nur mit angemeldetem Kalender; sonst bleibt das Panel wie ohne Termine
    readonly property bool eventsShown: Config.notch.events && Events.available
    readonly property string todayDay: L.dayKey(panel.today)
    // Was gleich ansteht: nur auf heute (Streifen nicht gedreht), laufende
    // und in den naechsten 2 h beginnende Termine mit Uhrzeit, hoechstens 2
    // (L.overviewEvents). Nicht geladener Tag: nichts. Rechnet mit
    // Events.now jede Minute neu – billig, es ist nur der heutige Tag.
    readonly property int maxRows: 2
    readonly property real overviewWindow: 2 * 3600000
    readonly property var overviewPick: panel.eventsShown && panel.dayOffset === 0 && Events.loaded(panel.todayDay)
                                        ? L.overviewEvents(Events.eventsOn(panel.todayDay), Events.now,
                                                           panel.overviewWindow, panel.maxRows)
                                        : []
    // Modell der Zeilen. Wird nur bei echtem Wechsel neu gesetzt, damit der
    // Minutentakt die Zeilen nicht jedes Mal neu baut.
    property var events: []
    property string eventsSig: "[]"

    function syncEvents(): void {
        const sig = JSON.stringify(panel.overviewPick);
        if (sig === panel.eventsSig)
            return;
        panel.eventsSig = sig;
        panel.events = panel.overviewPick;
    }

    onOverviewPickChanged: panel.syncEvents()

    // Klick auf einen Tag im Streifen oder eine Terminzeile: die Notch
    // oeffnet die Seite "Kalender" mit diesem Tag ("JJJJ-MM-TT"). Nur, wenn
    // die Notch es erlaubt (Kalenderseite in der Reihe, LauncherState.calendarPage);
    // sonst kein Klick und kein Zeigecursor.
    property bool dayClicks: false
    signal dayActivated(string day)

    readonly property real rowHeight: 36
    readonly property real rowSpacing: 2
    // Rand der Liste in der Karte (menu-style 3.13)
    readonly property real listMargin: 6
    readonly property int rows: Math.min(panel.events.length, panel.maxRows)
    readonly property real listTarget: panel.rows > 0 ? panel.rows * panel.rowHeight + (panel.rows - 1) * panel.rowSpacing : 0
    // Hoehe der Liste, 150 ms verzoegert: beim schnellen Drehen springt die
    // Karte nicht bei jedem Tag. Die Notch morpht ihre Hoehe hinterher.
    // Steht beim Erzeugen schon eine Liste an, gilt sie sofort (Component.onCompleted)
    property real listHeight: 0

    onListTargetChanged: listDelay.restart()

    Timer {
        id: listDelay

        interval: 150
        onTriggered: panel.listHeight = panel.listTarget
    }

    // Monate ausserhalb des Grundfensters nachladen (Events buendelt und
    // ignoriert, was schon da ist)
    function needVisible(): void {
        if (!panel.eventsShown)
            return;
        const half = Math.floor(panel.visibleColumns / 2);
        Events.need(L.dayKey(panel.addDays(panel.focusDay, -half)),
                    L.dayKey(panel.addDays(panel.focusDay, half + 1)));
    }

    onFocusKeyChanged: panel.needVisible()
    onEventsShownChanged: panel.needVisible()
    Component.onCompleted: {
        panel.syncEvents();
        panel.listHeight = panel.listTarget;
        panel.needVisible();
    }

    // Pixel-Versatz für die Einschub-Animation (siehe onDayOffsetChanged)
    property real slide: 0
    property int lastOffset: 0

    anchors {
        left: parent.left
        right: parent.right
        leftMargin: panel.inset
        rightMargin: panel.inset
    }
    y: panel.topOffset
    implicitWidth: visibleColumns * columnWidth + (visibleColumns - 1) * columnSpacing + 12
    implicitHeight: panel.listHeight > 0 ? list.y + panel.listHeight : strip.y + strip.height + 10
    clip: true

    function shiftDays(days: int): void {
        panel.dayOffset += days;
    }

    function addDays(from: date, days: int): date {
        return new Date(from.getFullYear(), from.getMonth(), from.getDate() + days);
    }

    // Der Inhalt springt sofort um einen Tag, der Streifen startet dafür um
    // eine Spalte versetzt und fährt zurück auf 0 -> sieht aus wie geschoben.
    onDayOffsetChanged: {
        const delta = panel.dayOffset - panel.lastOffset;
        panel.lastOffset = panel.dayOffset;
        panel.slide = Math.max(-2 * panel.step, Math.min(2 * panel.step, panel.slide + delta * panel.step));
        slideAnim.restart();
    }

    NumberAnimation {
        id: slideAnim

        target: panel
        property: "slide"
        to: 0
        duration: 180
        easing.type: Easing.OutCubic
    }

    // ---- Gesten ----
    WheelHandler {
        id: wheel

        parent: panel.gestureArea       // Trefferfläche, nicht Eltern-Objekt im QML-Baum
        enabled: panel.visible
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

        // Hi-Res-Räder (z.B. G502 im Free-Spin) liefern Bruchteile einer
        // Rastung pro Event. Einzeln gerundet wäre das immer 0 -> es würde gar
        // nichts passieren. Deshalb aufsummieren und erst bei einer vollen
        // Rastung einen Tag weiterschalten.
        property real accum: 0

        onWheel: event => {
            const angle = event.angleDelta.y + event.angleDelta.x;
            const pixels = event.pixelDelta.y + event.pixelDelta.x;
            wheel.accum += angle !== 0 ? angle / 120 : pixels / 40;

            const steps = wheel.accum > 0 ? Math.floor(wheel.accum) : Math.ceil(wheel.accum);
            if (steps !== 0) {
                wheel.accum -= steps;
                panel.shiftDays(-steps);
            }
            event.accepted = true;
        }
    }

    DragHandler {
        id: dragHandler

        parent: panel                 // das ganze Datumsfeld, aber nicht das Uhr-Band darüber
        enabled: panel.visible && panel.dragEnabled
        target: null                    // nur Geste, nichts wird verschoben
        yAxis.enabled: false

        property int startOffset: 0

        onActiveChanged: if (active) startOffset = panel.dayOffset
        onTranslationChanged: {
            if (!dragHandler.active)
                return;
            panel.dayOffset = dragHandler.startOffset - Math.round(dragHandler.activeTranslation.x / panel.step);
        }
    }

    // ---- Inhalt ----
    Text {
        id: header
        font.family: Config.font

        anchors.horizontalCenter: parent.horizontalCenter
        y: panel.topPadding
        text: panel.focusDay.toLocaleDateString(I18n.locale, "MMMM yyyy")
        color: Colors.fgSurfaceVariant
        font.pixelSize: 10
        font.weight: Font.Medium
    }

    Row {
        id: strip

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: panel.slide
        y: header.y + header.implicitHeight + 7
        // 4 px hoeher fuer die Termin-Punkte unter den Zahlen
        height: panel.eventsShown ? 44 : 40
        spacing: panel.columnSpacing

        Repeater {
            model: panel.sideColumns * 2 + 1

            DayColumn {
                id: dayColumn

                required property int index

                width: panel.columnWidth
                height: strip.height

                offset: index - panel.sideColumns
                day: panel.addDays(panel.focusDay, offset)
                today: panel.today
                hasEvents: panel.eventsShown && Events.hasEvents(L.dayKey(day))

                // Nur Tippen: wer zieht, ueberschreitet die Schwelle, dann
                // nimmt der DragHandler die Geste und der Tipp verfaellt
                TapHandler {
                    enabled: panel.dayClicks
                    gesturePolicy: TapHandler.DragThreshold
                    onTapped: panel.dayActivated(L.dayKey(dayColumn.day))
                }

                HoverHandler {
                    enabled: panel.dayClicks
                    cursorShape: Qt.PointingHandCursor
                }
            }
        }
    }

    // Was heute gleich ansteht (overviewPick): hoechstens 2 Zeilen, nichts
    // rollt. Sonst nichts, die Karte endet mit dem Streifen.
    Column {
        id: list

        x: panel.listMargin - panel.inset
        width: panel.width - 2 * x
        y: strip.y + strip.height + panel.listMargin
        height: panel.listHeight
        visible: panel.listHeight > 0
        clip: true
        spacing: panel.rowSpacing

        Repeater {
            model: panel.events

            EventRow {
                required property var modelData

                width: list.width
                event: modelData
                day: panel.todayDay
                showColor: Events.multiColor
                now: Events.now
                interactive: panel.dayClicks
                // Teil 1: die Zeile fuehrt immer auf die Kalenderseite
                // (Events.activate bleibt der Kalenderseite und Teil 2)
                onActivated: panel.dayActivated(panel.todayDay)
            }
        }
    }

    // Die Verlaeufe decken nur den Streifen ab (und reichen ohne Liste bis
    // zur runden Kartenecke)
    EdgeFade {
        anchors {
            left: parent.left
            top: strip.top
        }
        height: strip.height + (list.visible ? panel.listMargin : 10)
        cornerRadius: list.visible ? 0 : panel.cardRadius - panel.inset
        baseColor: panel.fadeColor
    }

    EdgeFade {
        anchors {
            right: parent.right
            top: strip.top
        }
        height: strip.height + (list.visible ? panel.listMargin : 10)
        mirrored: true
        cornerRadius: list.visible ? 0 : panel.cardRadius - panel.inset
        baseColor: panel.fadeColor
    }
}
