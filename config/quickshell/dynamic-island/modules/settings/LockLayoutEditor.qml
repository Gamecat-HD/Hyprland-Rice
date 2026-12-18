pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland

import qs
import qs.modules.lock
import qs.modules.settings.system

// Einstieg unter "Sperrbildschirm > Anordnung" (Config.meta editor "lock"):
// der Knopf zum Bearbeiten. Das eigentliche Anordnen passiert auf dem
// Sperrbildschirm selbst (modules/lock/LockEditor.qml).
Item {
    id: root

    implicitHeight: editButton.implicitHeight

    TextButton {
        id: editButton

        anchors.right: parent.right
        label: I18n.tr("Bearbeiten")
        onClicked: LockLayout.edit(Hyprland.focusedMonitor?.name ?? "")
    }
}
