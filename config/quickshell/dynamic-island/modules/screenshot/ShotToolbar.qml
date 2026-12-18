pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.widgets

// Werkzeugleiste am Ausschnitt: eine Reihe Symbolknoepfe, die Vorgabe-Aktion
// (Enter) gefuellt. "Text erkennen" und "QR-Code" erscheinen nur mit
// Config.screenshot.extraTools (Vorgabe aus; die Tasten T/Q wirken weiter).
// Klicks und Hover bleiben auf der Leiste – darunter liegt die Zeigerflaeche
// des Overlays, die sonst ein Fenster waehlen wuerde.
Surface {
    id: bar

    property string preset: "copy"
    // Leiste haengt ueber dem Ausschnitt: Tooltips dann nach oben
    property bool tipAbove: false

    signal picked(string action)

    readonly property bool hovered: hover.hovered

    readonly property var actions: {
        const base = [
            { id: "copy", icon: "content_copy", label: I18n.tr("Kopieren") },
            { id: "save", icon: "save", label: I18n.tr("Speichern") },
            { id: "edit", icon: "edit", label: I18n.tr("Bearbeiten") }
        ];
        if (!Config.screenshot.extraTools)
            return base;
        return base.concat([
            { id: "ocr", icon: "document_scanner", label: I18n.tr("Text erkennen") },
            { id: "qr", icon: "qr_code_scanner", label: I18n.tr("QR-Code") }
        ]);
    }

    implicitWidth: row.implicitWidth + 10
    implicitHeight: row.implicitHeight + 10
    clipContent: false
    maxRadius: height / 2

    HoverHandler {
        id: hover
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        cursorShape: Qt.ArrowCursor
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: bar.actions

            Item {
                id: slot

                required property var modelData

                implicitWidth: button.implicitWidth
                implicitHeight: button.implicitHeight

                ShotButton {
                    id: button

                    anchors.fill: parent
                    icon: slot.modelData.icon
                    label: slot.modelData.label
                    primary: slot.modelData.id === bar.preset
                    tipAbove: bar.tipAbove
                    onClicked: bar.picked(slot.modelData.id)
                }
            }
        }
    }
}
