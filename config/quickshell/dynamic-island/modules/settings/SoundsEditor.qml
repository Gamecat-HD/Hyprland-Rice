pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.sounds
import qs.modules.widgets
import qs.modules.settings.system

// Block unter "Klänge > Eigene Klänge" (Config.meta editor "sounds"): je
// Klang eine Zeile zum Probehoeren, eine eigene Datei waehlen (oder aus dem
// Dateimanager auf die Zeile ziehen) und zurueck zum eingebauten.
// Umwandeln und Ablage macht Sounds/soundmgr.py.
Column {
    id: root

    spacing: 2
    bottomPadding: 8

    readonly property var entries: [
        { name: "message", title: "Neue Nachricht" },
        { name: "shutter", title: "Screenshot" },
        { name: "plug", title: "Ladekabel an" },
        { name: "unplug", title: "Ladekabel ab" },
        { name: "lock", title: "Sperren" },
        { name: "unlock", title: "Entsperren" },
        { name: "connect", title: "Bluetooth verbunden" },
        { name: "disconnect", title: "Bluetooth getrennt" }
    ]

    Repeater {
        model: root.entries

        Rectangle {
            id: row

            required property var modelData
            readonly property string name: row.modelData.name
            readonly property bool own: Sounds.isCustom(row.name)
            readonly property bool busy: Sounds.busyName === row.name

            width: root.width
            height: 38
            radius: 10
            color: drop.containsDrag ? Colors.alpha(Colors.primary, 0.14)
                 : rowHover.hovered ? Colors.alpha(Colors.fgSurface, 0.05) : "transparent"
            border.width: drop.containsDrag ? 1 : 0
            border.color: Colors.primary

            HoverHandler {
                id: rowHover
            }

            // Datei aus dem Dateimanager hierher ziehen
            DropArea {
                id: drop

                anchors.fill: parent
                keys: ["text/uri-list"]
                onDropped: d => {
                    if (d.hasUrls && d.urls.length > 0)
                        Sounds.importFile(row.name, d.urls[0].toString());
                }
            }

            // Abspielen
            IconButton {
                id: playButton

                anchors {
                    left: parent.left
                    leftMargin: 4
                    verticalCenter: parent.verticalCenter
                }
                icon: "play_arrow"
                iconSize: 17
                iconColor: Colors.primary
                baseColor: Colors.alpha(Colors.primary, 0.12)
                hoverColor: Colors.alpha(Colors.primary, 0.22)
                onClicked: Sounds.playNow(row.name)
            }

            Text {
                anchors.left: playButton.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr(row.modelData.title)
                color: Colors.fgSurface
                font.family: Config.font
                font.pixelSize: 13
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                // Eigene Datei: zuruecksetzen auf den eingebauten Klang
                IconButton {
                    visible: row.own && !row.busy
                    icon: "restart_alt"
                    onClicked: Sounds.reset(row.name)
                }

                TextButton {
                    label: row.busy ? "…" : row.own ? I18n.tr("Eigener Klang") : I18n.tr("Datei wählen")
                    tonal: row.own
                    enabled: Sounds.busyName === ""
                    onClicked: Sounds.choose(row.name)
                }
            }
        }
    }

    Text {
        visible: Sounds.lastError !== ""
        width: parent.width
        leftPadding: 4
        topPadding: 4
        text: Sounds.lastError
        color: Colors.error
        font.family: Config.font
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }
}
