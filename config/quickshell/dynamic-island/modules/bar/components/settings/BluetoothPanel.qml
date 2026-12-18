pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
import qs.modules.services.bluetooth
import qs.modules.services.config
import qs.modules.services.core
import qs.modules.settings.connect
import qs.modules.widgets

// Bluetooth-Auswahl der Settings-Karte: ein Klick verbindet bzw. koppelt.
// Gesucht wird, solange die Ansicht offen ist. Alles Seltenere (Audioprofil, umbenennen, Adapter, ...) steht auf der Seite
// Bluetooth im Einstellungsfenster.
Item {
    id: panel

    property bool active: false
    signal closed()

    // Settings.qml haengt den Tastaturfokus hieran (typingPin)
    readonly property bool pairingInputOpen: panel.active && BluetoothService.pairingInputRequired
    // Setzt Settings.qml (eine Hoehe fuer alle Unteransichten)
    required property real listHeight

    implicitHeight: header.height + 6 + panel.listHeight

    // Die sortierte Liste gibt es nur auf Anfrage. `visible` haelt sie waehrend
    // des Ausblendens, damit die Liste nicht vorher leer wird
    DemandRequest {
        demand: BluetoothService.demand
        active: panel.active || panel.visible
    }

    Component.onCompleted: if (panel.active) Qt.callLater(panel.activeChanged)

    onActiveChanged: {
        list.contentY = 0;
        if (active) {
            panel.syncDiscovery();
            return;
        }
        BluetoothService.setDiscovering(false);
        if (BluetoothService.pairingDevice)
            BluetoothService.cancelPairing();
    }

    // Suchen, solange die Ansicht offen und Bluetooth an ist (setDiscovering
    // schaltet den Adapter sonst selbst ein)
    function syncDiscovery(): void {
        if (panel.active && BluetoothService.enabled && !BluetoothService.discovering)
            BluetoothService.setDiscovering(true);
    }

    Connections {
        target: BluetoothService

        function onEnabledChanged(): void {
            panel.syncDiscovery();
        }
    }

    PanelHeader {
        id: header

        width: parent.width
        title: "Bluetooth"
        page: "bluetooth"
        checked: BluetoothService.enabled
        refreshable: true
        busy: BluetoothService.discovering
        onBack: panel.closed()
        onRefreshClicked: BluetoothService.setDiscovering(!BluetoothService.discovering)
        onToggled: BluetoothService.setEnabled(!BluetoothService.enabled)
    }

    DeviceList {
        id: list

        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: panel.listHeight
        model: ScriptModel {
            values: BluetoothService.enabled ? BluetoothService.devices.filter(d => !BluetoothService.isRareDevice(d)) : []
        }

        delegate: BluetoothRow {
            required property var modelData
            required property int index

            width: list.width
            tile: true
            device: modelData
            first: index === 0
            last: index === list.count - 1
        }

        EmptyText {
            anchors.centerIn: parent
            shown: list.count === 0 && !pairing.visible
            text: !BluetoothService.enabled ? I18n.tr("Bluetooth ist aus")
                : BluetoothService.discovering ? I18n.tr("Suche nach Geräten…") : I18n.tr("Keine Geräte gefunden")
        }
    }

    // Eingaben hinter der Kopplung abfangen
    MouseArea {
        anchors.fill: list
        visible: pairing.visible
        onWheel: wheel => wheel.accepted = true
    }

    PairingCard {
        id: pairing

        anchors.centerIn: list
        width: Math.min(parent.width - 40, 370)
        visible: panel.active && BluetoothService.pairingActive
        border.width: 1
        border.color: Colors.outlineVariant
    }
}
