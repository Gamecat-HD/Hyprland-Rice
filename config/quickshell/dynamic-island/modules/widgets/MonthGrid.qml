pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.calendar
import "../services/calendar/eventlogic.js" as L

// Kleines Monatsblatt (Kalenderseite der Notch, spaeter die Auswahl hinter
// den Datumsfeldern des Kalenderfensters): Wochentage, darunter immer sechs
// Wochen ab Montag, damit beim Monatswechsel nichts springt.
//
//     MonthGrid {
//         year: 2026; month: 12            // Monat 1-basiert
//         selected: "2026-12-19"; today: "2026-12-19"
//         showDots: true
//         hasDot: day => Events.hasEvents(day)
//         onPicked: day => …
//         onMonthRequested: (year, month) => …
//     }
//
// Wochentage 11 px fgSurfaceVariant, Tage 12 px; heute in error (wie im
// Tagesstreifen), gewaehlter Tag mit Flaeche alpha(primary, 0.18), Tage
// anderer Monate mit Deckkraft 0,3, Punkt (3 px) unter Tagen mit Terminen.
// Das Mausrad wuenscht den Nachbarmonat (monthRequested); welcher Monat
// steht, bestimmt der Verwender.
Item {
    id: grid

    property int year: new Date().getFullYear()
    // 1-basiert
    property int month: new Date().getMonth() + 1
    // Tages-Schluessel "JJJJ-MM-TT"
    property string selected: ""
    property string today: ""
    property bool showDots: false
    property var hasDot: day => false

    signal picked(string day)
    // Ein anderer Monat ist gewuenscht (Mausrad). Nicht monthChanged: den
    // Namen belegt schon die Aenderungsmeldung von `month`.
    signal monthRequested(int year, int month)

    readonly property real cellWidth: 34
    readonly property real cellHeight: 30
    readonly property real headHeight: 26
    readonly property string monthPrefix: grid.year + "-" + L.pad2(grid.month) + "-"
    readonly property var days: L.monthDays(grid.year, grid.month)

    implicitWidth: 7 * grid.cellWidth
    implicitHeight: grid.headHeight + 6 * grid.cellHeight

    // Um `delta` Monate weiter (negativ zurueck)
    function shiftMonth(delta: int): void {
        const d = new Date(grid.year, grid.month - 1 + delta, 1);
        grid.monthRequested(d.getFullYear(), d.getMonth() + 1);
    }

    WheelHandler {
        id: wheel

        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

        // Hi-Res-Raeder liefern Bruchteile einer Rastung: aufsummieren
        property real accum: 0

        onWheel: event => {
            const angle = event.angleDelta.y + event.angleDelta.x;
            const pixels = event.pixelDelta.y + event.pixelDelta.x;
            wheel.accum += angle !== 0 ? angle / 120 : pixels / 40;
            const steps = wheel.accum > 0 ? Math.floor(wheel.accum) : Math.ceil(wheel.accum);
            if (steps !== 0) {
                wheel.accum -= steps;
                grid.shiftMonth(-steps);
            }
            event.accepted = true;
        }
    }

    // Wochentage ab Montag (der 1.1.2024 war ein Montag)
    Row {
        Repeater {
            model: 7

            Text {
                required property int index

                width: grid.cellWidth
                height: grid.headHeight
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: Events.lx.weekday(new Date(2024, 0, 1 + index))
                color: Colors.fgSurfaceVariant
                font.family: Config.font
                font.pixelSize: 11
            }
        }
    }

    Grid {
        y: grid.headHeight
        columns: 7

        Repeater {
            model: grid.days

            Item {
                id: cell

                required property string modelData

                readonly property bool inMonth: cell.modelData.startsWith(grid.monthPrefix)
                readonly property bool isToday: cell.modelData === grid.today
                readonly property bool isSelected: cell.modelData === grid.selected

                width: grid.cellWidth
                height: grid.cellHeight
                opacity: cell.inMonth ? 1 : 0.3

                Rectangle {
                    x: (cell.width - width) / 2
                    width: 26
                    height: 26
                    radius: 13
                    color: cell.isSelected ? Colors.alpha(Colors.primary, 0.18)
                         : cellHover.hovered ? Colors.alpha(Colors.fgSurface, 0.1)
                         : "transparent"

                    Behavior on color {
                        ColorAnimation { duration: Appearance.fadeDuration }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 0
                        height: 23
                        verticalAlignment: Text.AlignVCenter
                        text: Number(cell.modelData.substr(8, 2))
                        color: cell.isToday ? Colors.error : Colors.fgSurface
                        font.family: Config.font
                        font.pixelSize: 12
                        font.weight: cell.isToday ? Font.Bold : Font.Normal
                    }

                    Rectangle {
                        x: (parent.width - width) / 2
                        y: 20
                        width: 3
                        height: 3
                        radius: 1.5
                        visible: grid.showDots && grid.hasDot(cell.modelData)
                        color: Colors.alpha(Colors.fgSurface, 0.5)
                    }

                    HoverHandler {
                        id: cellHover

                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        onTapped: grid.picked(cell.modelData)
                    }
                }
            }
        }
    }
}
