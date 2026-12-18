pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.desktop
import qs.modules.lock
import qs.modules.services.config
import qs.modules.settings

// Optionen von Uhr und Medien-Karte im Anordnungs-Editor, angedockt an den
// Auswahlrahmen: eine Zeile mit Name und Schalter (EditRow).
Rectangle {
    id: pop

    required property string name
    property string title: ""

    readonly property bool hiddenHere: LockLayout.hidden(pop.name)
    readonly property bool hovered: popHover.hovered

    implicitWidth: 320
    implicitHeight: body.implicitHeight + 10
    width: implicitWidth
    height: implicitHeight
    radius: 14
    color: Colors.alpha(Colors.background, 0.96)
    border.width: 2
    border.color: Colors.primary

    HoverHandler {
        id: popHover
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }

    Column {
        id: body

        x: 16
        y: 4
        width: pop.width - 32

        EditRow {
            separator: false
            label: pop.title

            SettingsSwitch {
                anchors.verticalCenter: parent.verticalCenter
                checked: !pop.hiddenHere
                onToggled: LockLayout.setHidden(pop.name, !pop.hiddenHere)
            }
        }
    }
}
