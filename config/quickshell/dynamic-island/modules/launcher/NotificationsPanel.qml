pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
import qs.modules.services.config
import qs.modules.services.core
import qs.modules.services.notifications
import qs.modules.bar.components.notifications
import qs.modules.widgets
import qs.modules.settings
import qs.modules.settings.system

// Untermenue "Benachrichtigungen" der Notch: die gruppierte Liste, dazu
// Nicht-stoeren und Alle-loeschen.
// Aufruf: SUPER+N, IPC `launcher notifications`, Blaettern.
ViewPanel {
    id: root

    readonly property real maxListHeight: 440
    // Schalterzeile fuer "Nicht stoeren" (Config.notch.notifTools)
    readonly property bool tools: Config.notch.notifTools
    readonly property real toolbarHeight: root.tools ? 34 : 0
    // Die Liste waechst mit ihrem echten Inhalt (auch aufgeklappte Gruppen)
    // bis maxListHeight, danach scrollt sie. Hier geht das mit
    // list.contentHeight, weil die Hoehe der Liste ihre Inhaltshoehe nicht
    // beeinflusst. Leer bleibt ihr Platz fuer den mittigen Leertext.
    readonly property real listHeight: Math.min(root.maxListHeight,
        Math.max(54, list.contentHeight))

    title: I18n.tr("Benachrichtigungen")
    contentWidth: 380
    contentHeight: root.toolbarHeight + root.listHeight
    maxContentHeight: root.toolbarHeight + root.maxListHeight

    // Altersangaben ("5m") nur aktualisieren, solange das Panel sichtbar ist
    DemandRequest {
        demand: Notifications.demand
        active: root.visible
    }

    // ---- Schalterzeile ----
    Item {
        width: parent.width
        height: root.toolbarHeight
        visible: height > 0

        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: 2
            spacing: 10

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Nicht stören")
                color: Colors.fgSurface
                font.family: Config.font
                font.pixelSize: 13
            }

            SettingsSwitch {
                anchors.verticalCenter: parent.verticalCenter
                checked: Notifications.dnd
                onToggled: Notifications.toggleDnd()
            }
        }

        TextButton {
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            label: I18n.tr("Alle löschen")
            visible: Notifications.count > 0
            onClicked: Notifications.clear()
        }
    }

    // ---- Liste ----
    ListView {
        id: list

        y: root.toolbarHeight
        width: parent.width
        height: root.listHeight
        clip: true
        spacing: 2
        // Alle Zeilen erzeugen, damit contentHeight die echte Hoehe ist und
        // nicht aus den sichtbaren geschaetzt wird
        cacheBuffer: 4000
        model: ScriptModel {
            values: Notifications.groups
        }
        // Kein Highlight-Nachfuehren (siehe LauncherPanel.qml)
        highlightFollowsCurrentItem: false
        boundsBehavior: Flickable.StopAtBounds

        // Nur senkrecht scrollen – waagerecht gehoert der Notch. Das Rad
        // gleitet zum Ziel (scrollAnim) statt in 54-px-Spruengen; das
        // Touchpad liefert ohnehin feine Pixel-Schritte und geht direkt.
        property real targetY: 0

        NumberAnimation {
            id: scrollAnim

            target: list
            property: "contentY"
            duration: 180
            easing.type: Easing.OutCubic
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

            onWheel: event => {
                const angle = event.angleDelta.y;
                const pixels = event.pixelDelta.y;
                if (angle === 0 && pixels === 0) {
                    event.accepted = false;
                    return;
                }
                event.accepted = true;
                const max = Math.max(0, list.contentHeight - list.height);

                if (pixels !== 0) {
                    scrollAnim.stop();
                    list.contentY = Math.max(0, Math.min(max, list.contentY - pixels));
                    list.targetY = list.contentY;
                    return;
                }

                // Laeuft gerade keine Animation, vom aktuellen Stand ausgehen
                if (!scrollAnim.running)
                    list.targetY = list.contentY;
                list.targetY = Math.max(0, Math.min(max, list.targetY - angle / 120 * 60));
                scrollAnim.to = list.targetY;
                scrollAnim.restart();
            }
        }

        delegate: NotificationGroup {
            width: ListView.view.width
        }

    }

    EmptyText {
        anchors.centerIn: list
        width: list.width
        text: I18n.tr("Keine Benachrichtigungen")
        shown: Notifications.count === 0
    }
}
