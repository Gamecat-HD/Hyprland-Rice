pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.widgets

// Schnelleinstellungen im Steuerungs-Untermenue der Notch (ControlPanel):
// Kacheln und die Unteransichten WLAN, Bluetooth und Ton. Immer aufgeklappt,
// ohne eigene Flaeche – die Notch ist Hintergrund und entscheidet, wann die
// Ansicht geht. Die Kinder liegen in der Karte von Surface.
Surface {
    id: settings

    // Schnittstelle (ControlPanel setzt cardRadius)
    required property real cardRadius

    // Unteransichten der Karte: WLAN-, Bluetooth- und Ton-Liste. Zu macht sie
    // der Zurueck-Pfeil. Waehrend ein Passwort oder eine PIN getippt wird,
    // haengt die Tastatur an der Leiste (siehe Bar.qml, notch.controlTyping).
    property bool wifiOpen: false
    property bool bluetoothOpen: false
    property bool audioOpen: false
    readonly property bool typingPassword: wifiOpen && (wifi?.passwordSsid ?? "") !== ""
    readonly property bool typingPin: bluetoothOpen && (bluetooth?.pairingInputOpen ?? false)

    // Die Unterseiten werden erst beim Oeffnen gebaut (und nach dem Ausblenden
    // wieder entladen). Ihre bekannte Mindesthoehe reserviert Settings selbst,
    // damit die Karte beim Wechsel nicht springt.
    readonly property Item wifi: wifiLoader.item
    readonly property Item bluetooth: bluetoothLoader.item
    readonly property Item audio: audioLoader.item

    readonly property real expandedWidth: 520
    // Feste Listenhoehe aller Unteransichten (WLAN, Bluetooth, Ton)
    readonly property real listHeight: 268
    // Mindesthoehe einer Unteransicht (PanelHeader 36 + 6 Abstand + Liste)
    readonly property real subPanelMinHeight: 36 + 6 + settings.listHeight

    // Groesster Fall der WLAN-Ansicht – so viel reserviert die Steuerung
    // (ControlPanel.maxContentHeight), sonst schneidet sie die Liste ab.
    readonly property real maxHeight: 10 + 36 + 6 + settings.listHeight + 26 + 10

    // Platz, den ein offenes Dropdown UNTER der Karte braucht – die Notch
    // clippt ihren Inhalt, die Ansicht muss dafuer wachsen. Nur der Teil, der
    // wirklich unten herausragt: liegt das Dropdown innerhalb der Karte (der
    // Normalfall), waechst nichts.
    readonly property real dropdownReserve: {
        const menu = tiles.sleepMenuOpen ? tiles.sleepMenu
                   : tiles.vpnMenuOpen ? tiles.vpnMenu
                   : tiles.powerMenuOpen ? tiles.powerMenu
                   : null;
        if (!menu || !menu.visible)
            return 0;
        // Abhaengigkeiten fuer die Neuberechnung: Groesse von Menue und Karte
        const bottom = menu.mapToItem(settings, 0, menu.height).y + 0 * settings.height;
        return Math.max(0, Math.ceil(bottom - settings.height + 8));
    }

    anchors.top: parent.top
    width: expandedWidth
    // Immer gleich hoch: die groesste Ansicht (Kacheln bzw. WLAN/BT/Audio).
    // Unterseiten und Dropdowns lassen die Notch so nicht springen.
    height: 20 + Math.max(tiles.implicitHeight, settings.subPanelMinHeight,
                          wifiLoader.implicitHeight, bluetoothLoader.implicitHeight,
                          audioLoader.implicitHeight)

    maxRadius: cardRadius
    clipContent: false   // muss offen sein: das Dropdown haengt unten raus
    // Keine eigene Karte, die Notch ist die Flaeche
    baseColor: "transparent"
    lift: 0
    shadow: false

    Morph on height {}

    // Der Kachel-Inhalt der Karte (WLAN, Bluetooth, VPN,
    // No-Sleep + Game-/DND-Kreise), fuellt die Karte komplett – oben beginnt
    // direkt die erste Reihe, kein Whitespace.
    SettingsTiles {
        id: tiles

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: 10
        }
        opacity: !settings.wifiOpen && !settings.bluetoothOpen && !settings.audioOpen ? 1 : 0
        visible: opacity > 0

        onOpenWifi: {
            settings.bluetoothOpen = false;
            settings.audioOpen = false;
            settings.wifiOpen = true;
        }
        onOpenBluetooth: {
            settings.wifiOpen = false;
            settings.audioOpen = false;
            settings.bluetoothOpen = true;
        }
        onOpenAudio: {
            settings.wifiOpen = false;
            settings.bluetoothOpen = false;
            settings.audioOpen = true;
        }

        Behavior on opacity {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
    }

    // Die Kachel-Menues ragen unten aus der Karte heraus: ohne diese Waechter
    // ueberspringt Qt die Karte bei Klicks dort (siehe OverhangGuard). Einer
    // landet in der Karte (default property), einer direkt an der Surface.
    OverhangGuard {}

    Component {
        id: overhangGuard

        OverhangGuard {}
    }

    Component.onCompleted: overhangGuard.createObject(settings)

    Loader {
        id: wifiLoader

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: 10
        }
        active: settings.wifiOpen || opacity > 0
        opacity: settings.wifiOpen ? 1 : 0
        visible: opacity > 0

        sourceComponent: WifiPanel {
            listHeight: settings.listHeight
            active: settings.wifiOpen

            onClosed: settings.wifiOpen = false
        }

        Behavior on opacity {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
    }

    Loader {
        id: bluetoothLoader

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: 10
        }
        active: settings.bluetoothOpen || opacity > 0
        opacity: settings.bluetoothOpen ? 1 : 0
        visible: opacity > 0

        sourceComponent: BluetoothPanel {
            listHeight: settings.listHeight
            active: settings.bluetoothOpen

            onClosed: settings.bluetoothOpen = false
        }

        Behavior on opacity {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
    }

    Loader {
        id: audioLoader

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: 10
        }
        active: settings.audioOpen || opacity > 0
        opacity: settings.audioOpen ? 1 : 0
        visible: opacity > 0

        sourceComponent: AudioPanel {
            listHeight: settings.listHeight
            active: settings.audioOpen

            onClosed: settings.audioOpen = false
        }

        Behavior on opacity {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
    }
}
