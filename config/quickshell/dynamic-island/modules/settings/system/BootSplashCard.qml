pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

import qs
import qs.modules.services.config
import qs.modules.settings

// Boot-Animation waehlen. Den Befehl `boot-splash` gibt es nur auf NixOS mit
// dem passenden Systemmodul; fehlt er, bleibt der Abschnitt unsichtbar.
SectionCard {
    id: card

    // aktuelle Animation, "" = kein boot-splash auf diesem Rechner
    property string look: ""
    readonly property var names: ({
        "netz": I18n.tr("Netz"),
        "orbit": I18n.tr("Orbit"),
        "fortschritt": I18n.tr("Fortschritt")
    })

    visible: card.look !== ""
    title: I18n.tr("Startbildschirm")

    Process {
        id: reader

        running: true
        command: ["sh", "-c", "boot-splash 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: card.look = text.trim()
        }
    }

    // fragt ueber Polkit nach dem Passwort; danach gilt, was wirklich gesetzt ist
    Process {
        id: writer

        onExited: reader.running = true
    }

    Item {
        width: parent?.width ?? 200
        height: 60

        Column {
            anchors {
                left: parent.left
                leftMargin: 16
                right: drop.left
                rightMargin: 16
                verticalCenter: parent.verticalCenter
            }
            spacing: 2

            Text {
                width: parent.width
                text: I18n.tr("Animation beim Hochfahren")
                color: Colors.fgSurface
                font.family: Config.font
                font.pixelSize: 13
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: I18n.tr("Gilt ab dem nächsten Start, fragt nach dem Passwort")
                color: Colors.fgSurfaceVariant
                font.family: Config.font
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        SettingsDropdown {
            id: drop

            anchors {
                right: parent.right
                rightMargin: 16
                verticalCenter: parent.verticalCenter
            }
            enabled: !writer.running
            options: Object.keys(card.names)
            current: card.look
            labelOf: v => card.names[v] ?? v
            onPicked: v => {
                if (v !== card.look)
                    writer.exec(["boot-splash", v]);
            }
        }
    }
}
