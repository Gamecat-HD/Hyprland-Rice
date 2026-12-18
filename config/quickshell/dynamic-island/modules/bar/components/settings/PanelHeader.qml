pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.settings
import qs.modules.widgets

// Kopf einer Unteransicht der Steuerung (WLAN, Bluetooth, Ton), siehe
// docs/menu-style.md 3.1: Zurueck links, Titel, rechts hoechstens das
// Zahnrad (Sprung zur Seite im Einstellungsfenster) und ein Schalter.
Item {
    id: header

    required property string title
    // Seite im Einstellungsfenster; leer = kein Zahnrad
    property string page: ""
    // An/aus-Schalter rechts (WLAN, Bluetooth); ohne ihn faellt er weg
    property bool switchable: true
    property bool checked: false
    // Neu suchen (WLAN, Bluetooth): Symbol links vom Zahnrad, nur bei
    // eingeschaltetem Funkmodul aktiv; bei busy dreht es sich
    property bool refreshable: false
    property bool busy: false

    signal back()
    signal refreshClicked()
    signal toggled()

    implicitHeight: 36

    IconButton {
        id: backButton

        anchors.verticalCenter: parent.verticalCenter
        icon: "chevron_left"
        iconSize: 20
        onClicked: header.back()
    }

    Text {
        anchors {
            left: backButton.right
            leftMargin: 6
            right: header.refreshable ? refreshButton.left : settingsButton.left
            rightMargin: 6
            verticalCenter: parent.verticalCenter
        }
        text: header.title
        color: Colors.fgBackground
        font.family: Config.font
        font.pixelSize: 14
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }

    IconButton {
        id: refreshButton

        anchors {
            right: header.page !== "" ? settingsButton.left : parent.right
            rightMargin: header.page !== "" ? 4 : 0
            verticalCenter: parent.verticalCenter
        }
        visible: header.refreshable
        enabled: header.checked
        icon: "refresh"
        spinning: header.busy
        onClicked: header.refreshClicked()
    }

    IconButton {
        id: settingsButton

        anchors {
            right: header.switchable ? toggle.left : parent.right
            rightMargin: header.switchable ? 10 : 0
            verticalCenter: parent.verticalCenter
        }
        visible: header.page !== ""
        icon: "settings"
        onClicked: SettingsState.openPage(header.page, {})
    }

    SettingsSwitch {
        id: toggle

        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        visible: header.switchable
        checked: header.checked
        onToggled: header.toggled()
    }
}
