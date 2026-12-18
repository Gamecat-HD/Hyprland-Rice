import QtQuick

import qs
import qs.modules.services.config

// Ueberschrift eines Abschnitts in einem Notch-Menue (docs/menu-style.md
// 3.11): 11 px DemiBold fgSurfaceVariant, keine Versalien, kein Symbol.
// Nur setzen, wenn das Menue mindestens zwei Abschnitte hat.
//
//     SectionLabel { text: I18n.tr("Ausgabe") }
//
// Hoehe 22, Text mittig; links 10 px eingerueckt (wie bisher in der
// Ton-Ansicht), mit `inset` anpassbar.
Item {
    id: label

    property alias text: caption.text
    // Einzug links, passend zur Liste darunter
    property real inset: 10

    implicitWidth: caption.implicitWidth + label.inset
    implicitHeight: 22

    Text {
        id: caption

        anchors {
            left: parent.left
            leftMargin: label.inset
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        color: Colors.fgSurfaceVariant
        font.family: Config.font
        font.pixelSize: 11
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }
}
