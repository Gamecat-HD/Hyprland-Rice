pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.calendar
import qs.modules.services.plugins
import qs.modules.widgets
import qs.modules.settings
import qs.modules.settings.system
import "../services/calendar/eventlogic.js" as L

// Blaetter-Seite "Kalender" der Notch (nur mit angemeldetem Kalender in der
// Reihe, LauncherState.views). Links das Monatsblatt, rechts die Termine ab
// dem gewaehlten Tag bis zum Ende des angezeigten Monats bzw. des
// Grundfensters (was weiter reicht). Nur Anzeige: ein Klick auf einen
// Termin oeffnet ihn (Events.activate).
//
// Nicht geladene Monate (ausserhalb des Grundfensters, noch unterwegs oder
// ohne Netz und Cache): keine Punkte, rechts nichts, auch kein Leertext.
// Fest hoch (sechs Wochen), damit beim Monatswechsel nichts springt.
ViewPanel {
    id: root

    // Platz fuer den Symbolknopf ins Kalenderfenster (Teil 2). Ohne ihn
    // beginnt die Liste oben und die Seite ist 16 px niedriger.
    property bool jumpButton: false

    title: I18n.tr("Kalender")
    contentWidth: 516
    contentHeight: root.sheetHeight + (root.jumpButton ? 16 : 0)

    readonly property real sheetWidth: 238
    readonly property real monthRowHeight: 30
    readonly property real sheetHeight: root.monthRowHeight + grid.implicitHeight
    // Abstand Blatt – Linie – Liste
    readonly property real gutter: 7

    // ---- Tage ----
    readonly property string todayKey: L.dayKey(new Date(Events.now))
    readonly property string thisMonth: root.todayKey.substr(0, 7)
    property int year: Number(root.todayKey.substr(0, 4))
    property int month: Number(root.todayKey.substr(5, 2))
    readonly property string shownMonth: root.year + "-" + L.pad2(root.month)
    // Gewaehlter Tag; Vorgabe heute
    property string selected: root.todayKey

    // Monat zeigen; der gewaehlte Tag rueckt mit (laufender Monat: heute,
    // sonst der Erste), damit die Liste zum Blatt passt
    function showMonth(y: int, m: int): void {
        root.year = y;
        root.month = m;
        root.selected = root.shownMonth === root.thisMonth ? root.todayKey : root.shownMonth + "-01";
    }

    function pick(day: string): void {
        const y = Number(day.substr(0, 4));
        const m = Number(day.substr(5, 2));
        if (y !== root.year || m !== root.month) {
            root.year = y;
            root.month = m;
        }
        root.selected = day;
    }

    // Das ganze Blatt mit den Randtagen nachladen (Events buendelt und
    // ignoriert, was im Grundfenster liegt). Direkt aus year/month gerechnet,
    // nicht aus grid.days (die Bindung dort ist evtl. noch alt)
    function needShown(): void {
        const days = L.monthDays(root.year, root.month);
        Events.need(days[0], L.addDays(days[days.length - 1], 1));
    }

    // Verzoegert: year und month werden nacheinander gesetzt, der Zwischenstand
    // (neues Jahr, alter Monat) darf nichts anfragen. callLater fasst
    // mehrere Aufrufe zu einem mit dem Endstand zusammen.
    onShownMonthChanged: Qt.callLater(root.needShown)

    Component.onCompleted: {
        // Aus der Uebersicht mit einem Tag geoeffnet (LauncherState.showCalendar)
        if (LauncherState.calendarDay !== "") {
            root.pick(LauncherState.calendarDay);
            LauncherState.calendarDay = "";
        }
        root.needShown();
        // Abgleich, wenn der Stand aelter als 60 s ist
        Events.source?.refresh(60000);
    }

    // ---- Zustand rechts ----
    readonly property bool expired: Events.state === "auth"
    readonly property bool offline: !root.expired && Events.state === "offline" && !Events.fresh

    // Ende der Liste (exklusiv): Ende des Monats oder des Grundfensters
    readonly property string listEnd: {
        const monthEnd = Events.monthEnd(root.shownMonth);
        const windowEnd = Events.source?.to ?? "";
        return windowEnd > monthEnd ? windowEnd : monthEnd;
    }

    // { days: [{ day, events }], complete } – Tage ohne Termine fallen weg;
    // am ersten nicht geladenen Tag endet die Liste (complete false)
    readonly property var listing: {
        const out = [];
        if (root.expired || root.offline)
            return { days: out, complete: false };
        for (let d = root.selected; d < root.listEnd; d = L.addDays(d, 1)) {
            if (!Events.loaded(d))
                return { days: out, complete: false };
            const evs = Events.eventsOn(d);
            if (evs.length > 0)
                out.push({ day: d, events: evs });
        }
        return { days: out, complete: true };
    }

    // ---- Links: Monatsblatt ----
    Item {
        id: sheet

        width: root.sheetWidth
        height: root.sheetHeight

        Item {
            id: monthRow

            width: parent.width
            height: root.monthRowHeight

            Row {
                x: 8
                height: parent.height
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: new Date(root.year, root.month - 1, 1).toLocaleDateString(I18n.locale, "MMMM yyyy")
                    color: Colors.fgSurface
                    font.family: Config.font
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                TextButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.shownMonth !== root.thisMonth
                    label: I18n.tr("Heute")
                    onClicked: root.pick(root.todayKey)
                }
            }

            Row {
                anchors.right: parent.right
                height: parent.height

                IconButton {
                    icon: "chevron_left"
                    onClicked: grid.shiftMonth(-1)
                }

                IconButton {
                    icon: "chevron_right"
                    onClicked: grid.shiftMonth(1)
                }
            }
        }

        MonthGrid {
            id: grid

            y: monthRow.height
            year: root.year
            month: root.month
            selected: root.selected
            today: root.todayKey
            showDots: !root.expired
            hasDot: day => Events.loaded(day) && Events.hasEvents(day)
            onPicked: day => root.pick(day)
            onMonthRequested: (y, m) => root.showMonth(y, m)
        }
    }

    Rectangle {
        id: divider

        x: root.sheetWidth + root.gutter
        y: 4
        width: 1
        height: root.contentHeight - 4
        color: Colors.alpha(Colors.outline, 0.15)
    }

    // ---- Rechts: Termine ----
    Item {
        id: side

        x: divider.x + 1 + root.gutter
        width: parent.width - x
        height: root.contentHeight

        // Platzhalter fuer den Sprung ins Kalenderfenster (Teil 2)
        Item {
            id: jumpRow

            width: parent.width
            height: root.jumpButton ? 32 : 0
        }

        Flickable {
            id: list

            y: jumpRow.height
            width: parent.width
            height: parent.height - y
            clip: true
            contentHeight: column.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            visible: !root.expired && !root.offline

            Column {
                id: column

                width: list.width
                spacing: 2

                Repeater {
                    model: root.listing.days

                    Column {
                        id: dayBlock

                        required property var modelData

                        width: column.width
                        spacing: 2

                        // Ueberschrift nur, wenn mindestens zwei Tage zu sehen sind
                        SectionLabel {
                            width: parent.width
                            visible: root.listing.days.length >= 2
                            text: L.dayHeading(dayBlock.modelData.day, root.todayKey, Events.lx)
                        }

                        Repeater {
                            model: dayBlock.modelData.events

                            EventRow {
                                required property var modelData

                                width: dayBlock.width
                                event: modelData
                                day: dayBlock.modelData.day
                                showColor: Events.multiColor
                                now: Events.now
                                onActivated: ev => {
                                    LauncherState.close();
                                    Events.activate(ev);
                                }
                            }
                        }
                    }
                }
            }
        }

        // Leer nur, wenn der ganze Zeitraum geladen ist
        EmptyText {
            anchors.centerIn: list
            text: root.offline ? I18n.tr("Kein Netz") : I18n.tr("Keine Termine")
            shown: root.offline || (!root.expired && root.listing.complete && root.listing.days.length === 0)
        }

        // Anmeldung abgelaufen: Zustand in error, ein Textknopf zur Seite
        // "Kalender" im Einstellungsfenster
        Column {
            anchors.centerIn: list
            spacing: 10
            visible: root.expired

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: I18n.tr("Anmeldung abgelaufen")
                color: Colors.error
                font.family: Config.font
                font.pixelSize: 12
            }

            TextButton {
                anchors.horizontalCenter: parent.horizontalCenter
                label: I18n.tr("Neu anmelden")
                onClicked: {
                    LauncherState.close();
                    SettingsState.openPage(Plugins.pageSection("google-calendar/calendar"), {});
                }
            }
        }
    }
}
