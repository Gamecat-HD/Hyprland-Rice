pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.calendar
import "../services/calendar/eventlogic.js" as L

// Eine Terminzeile (docs/menu-style.md 3.3 „Ergebnis ohne Untertitel“):
// links optional der Kalenderpunkt, dann die Zeit in fester Spalte, daneben
// der Titel mit Auslassung. Kein Bedienelement rechts; die Zeile selbst ist
// der Knopf (activated).
//
// Zustaende, je einer mit einem Mittel: vorbei (nur heute) = Deckkraft 0,45, laufend =
// Zeit in primary, Hover = alpha(fgSurface, 0.04).
Rectangle {
    id: row

    required property var event
    // Kalenderpunkt nur, wenn mindestens zwei Kalender angezeigt werden
    property bool showColor: false
    // Jetzt in ms (Events.now), fuer vorbei/laufend
    property real now: Date.now()
    // Feste Spalte fuer die Zeit, damit die Titel buendig stehen
    property real timeWidth: 78
    // Tag, unter dem die Zeile steht ("JJJJ-MM-TT"); leer = Tag des Beginns
    property string day: ""
    // Aus: kein Klick, kein Zeigecursor, kein Hover-Ton (reine Anzeige)
    property bool interactive: true

    signal activated(var event)

    // Gedimmt werden nur vergangene Termine von heute
    readonly property string listedDay: row.day !== "" ? row.day : L.dayKey(new Date(row.event.startMs))
    readonly property bool past: row.event.endMs <= row.now && row.listedDay === L.dayKey(new Date(row.now))
    readonly property bool running: !row.event.allDay && row.event.startMs <= row.now && row.now < row.event.endMs

    implicitHeight: 36
    radius: 10
    opacity: row.past ? 0.45 : 1
    color: hover.hovered ? Colors.alpha(Colors.fgSurface, 0.04) : "transparent"

    Behavior on color {
        ColorAnimation { duration: 90 }
    }

    HoverHandler {
        id: hover

        enabled: row.interactive
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        enabled: row.interactive
        onTapped: row.activated(row.event)
    }

    Rectangle {
        id: dot

        anchors {
            left: parent.left
            leftMargin: 10
            verticalCenter: parent.verticalCenter
        }
        visible: row.showColor
        width: 6
        height: 6
        radius: 3
        color: row.event.tint ?? Events.tintOf(row.event.calendar ?? "")
    }

    Text {
        id: time

        anchors {
            left: row.showColor ? dot.right : parent.left
            leftMargin: row.showColor ? 8 : 10
            verticalCenter: parent.verticalCenter
        }
        width: row.timeWidth
        font.family: Config.font
        font.pixelSize: 11
        color: row.running ? Colors.primary : Colors.fgSurfaceVariant
        text: L.timeLabel(row.event, I18n)
        elide: Text.ElideRight
    }

    Text {
        anchors {
            left: time.right
            leftMargin: 6
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
        }
        font.family: Config.font
        font.pixelSize: 13
        color: Colors.fgSurface
        text: L.titleOf(row.event, I18n)
        elide: Text.ElideRight
    }
}
