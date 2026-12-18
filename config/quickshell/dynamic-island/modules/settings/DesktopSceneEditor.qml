pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland

import qs
import qs.modules.services.desktop
import qs.modules.settings.system

// Knopf in der Gruppe des Plugins `desktop` (Einstellung `scenes`, editor
// "desktop") zum Bearbeiten. Das eigentliche Anordnen passiert direkt auf dem
// Desktop (EditBar.qml).
Item {
    id: root

    implicitHeight: editButton.implicitHeight

    TextButton {
        id: editButton

        anchors.right: parent.right
        label: I18n.tr("Bearbeiten")
        onClicked: Scenes.edit(Hyprland.focusedMonitor?.name ?? "")
    }
}
