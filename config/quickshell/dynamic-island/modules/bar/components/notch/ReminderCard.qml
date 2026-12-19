pragma ComponentBehavior: Bound

import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.calendar
import "../../../services/calendar/eventlogic.js" as L

// Erinnerungskarte der Notch (Events.reminderFired). Aufbau wie der Kopf
// des pkexec-Dialogs (AuthPanel): Symbol im 38-px-Kreis, Titel 13 px,
// darunter die Unterzeile 11 px. Kein Kopf, keine Knoepfe, nimmt nie den
// Fokus; ein Klick oeffnet den Termin (Events.activate). Die Uhr der Notch
// steht darueber als Ueberschrift, die Karte beginnt darunter (topOffset).
Item {
    id: card

    property var event: null
    property string subline: ""

    property real topOffset: 0
    property real cardRadius: 18
    property real inset: 2
    property bool active: false

    readonly property real outerWidth: implicitWidth + inset * 2
    readonly property real outerHeight: implicitHeight + inset
    readonly property alias maxOuterHeight: card.outerHeight

    // Rand einer Karte mit Text (menu-style 3.13); oben steht die Uhr
    readonly property real edge: 14
    // Abstand unter der Uhr: Kreis bei y 48, Karte 102 hoch (Mockup)
    readonly property real gap: 9

    // Breite gibt die Notch vor (pageWidth); hier nur der Mindestwert
    implicitWidth: 440
    implicitHeight: gap + circle.height + edge

    // Texte fuer eventlogic.js
    readonly property var lx: ({ tr: s => I18n.tr(s) })

    signal clicked

    anchors {
        left: parent.left
        right: parent.right
        leftMargin: inset
        rightMargin: inset
    }
    y: topOffset

    Rectangle {
        id: circle

        x: card.edge - card.inset
        y: card.gap
        width: 38
        height: 38
        radius: 19
        color: Colors.alpha(Colors.primary, 0.18)

        Text {
            anchors.centerIn: parent
            text: "event"
            color: Colors.primary
            font.family: "Material Symbols Outlined"
            font.pixelSize: 20
        }
    }

    Column {
        anchors {
            left: circle.right
            right: parent.right
            leftMargin: 12
            rightMargin: card.edge - card.inset
            verticalCenter: circle.verticalCenter
        }
        spacing: 2

        Text {
            width: parent.width
            text: card.event ? L.titleOf(card.event, card.lx) : ""
            color: Colors.fgSurface
            font.family: Config.font
            font.pixelSize: 13
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: card.subline
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }

    // Ganze Karte klickbar; nur Zeiger, kein Fokus
    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        enabled: card.active
        onTapped: {
            if (card.event)
                Events.activate(card.event);
            card.clicked();
        }
    }
}
