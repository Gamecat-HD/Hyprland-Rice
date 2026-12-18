import QtQuick

import qs
import qs.modules.services.config

// Leertext eines Menues (docs/menu-style.md 3.9): 12 px fgSurfaceVariant,
// ohne Symbol, ohne Anleitung, ohne Pfad. Ein Wortlaut je Sache: „Keine
// Treffer“, „Keine Benachrichtigungen“, „Verlauf ist leer“, „Nichts spielt
// gerade“ (schon uebersetzt uebergeben).
//
//     EmptyText {
//         anchors.centerIn: list        // mittig im Inhaltsbereich
//         text: I18n.tr("Keine Treffer")
//         shown: list.count === 0
//     }
//
// Mit gesetzter Breite bricht der Text um und bleibt zentriert.
Text {
    id: empty

    // Sichtbar mit Einblenden (statt `visible` hart zu schalten)
    property bool shown: true

    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    wrapMode: Text.Wrap
    color: Colors.fgSurfaceVariant
    font.family: Config.font
    font.pixelSize: 12
    opacity: empty.shown && empty.text !== "" ? 1 : 0
    visible: opacity > 0

    Behavior on opacity {
        NumberAnimation { duration: Appearance.fadeDuration }
    }
}
