pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

import "components/notch"
import qs.modules.launcher
import qs.modules.services.config
import qs.modules.services.hypr
import qs.modules.services.bluetooth
import qs.modules.services.media
import qs.modules.services.audio
import qs.modules.services.idle
import qs.modules.services.system
import qs.modules.services.core

import qs

// Leiste oben – enthält selbst die Pro-Monitor-Logik.
// Die `required property modelData` im Delegaten wird von `Variants`
// automatisch mit dem jeweiligen Screen befüllt.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: bar

        required property ShellScreen modelData

        Connections {
            target: BluetoothService

            function onPairingActiveChanged(): void {
                if (!BluetoothService.pairingActive || BluetoothService.pageDemand.active || Hyprland.focusedMonitor?.name !== bar.modelData?.name)
                    return;
                // Die Settings-Karte lebt im Steuerungs-Untermenue. Erst
                // oeffnen – das Untermenue wird erst dabei gebaut.
                LauncherState.showMode(bar.modelData, "control");
                const target = notch.controlView?.settings;
                if (!target)
                    return;
                target.wifiOpen = false;
                target.audioOpen = false;
                target.bluetoothOpen = true;
            }
        }

        // Eckenrundung der Notch-Karte (Appearance.qml). Die Notch verlangt
        // den Wert und rechnet selbst, wie weit sie ihn ausreizt.
        readonly property real cardRadius: Appearance.radius

        readonly property real barHeight: 40

        // Solange der Launcher offen ist, zieht sich das Fenster ueber den
        // ganzen Bildschirm und faengt Klicks daneben ab – damit geht er zu,
        // wie man es erwartet. Frueher machte das ein HyprlandFocusGrab; der
        // nahm der Leiste aber JEDE Zeigereingabe (in der Trefferliste und in
        // den Karussells liess sich nichts anklicken). Ein eigenes
        // Backdrop-Fenster wiederum wurde von Hyprland zwar gemappt, aber
        // weder gezeichnet noch mit Eingaben beliefert – deshalb hier, im
        // Fenster, das beides nachweislich bekommt.
        readonly property bool catching: notch.launcherOpen

        // Die Leiste besteht nur aus der Notch. Medien, Steuerung,
        // Benachrichtigungen und System stehen als Untermenues darin,
        // aufrufbar per Kuerzel, Launcher-Befehl oder Blaettern.

        // Geteilte Dienste: jede Leiste (je Monitor eine) meldet ihren Wunsch
        // per DemandRequest an, der Dienst laeuft, solange irgendeine will.
        // Ein Binding je Leiste ging nicht – die Leiste des einen Monitors
        // ueberschrieb die des anderen.
        //
        // Verdeckt: Monitor aus (DPMS) oder echtes Vollbild ueber der Top-Ebene
        // (bei polkit-Abfrage liegt die Leiste auf Overlay und bleibt sichtbar)
        readonly property bool covered: Idle.screensOff
            || (!notch.authOpen && fullscreen)

        // Visualiser (eigener Prozess): nur, solange etwas spielt UND jemand
        // die Pegel tatsaechlich sieht – eingeklappte Notch (nur wenn zu und
        // nicht von Vollbild/DPMS verdeckt), Uebersicht mit Jetzt-laeuft oder
        // Medien-Untermenue mit aktivem Ring.
        DemandRequest {
            demand: Cava.demand
            active: !bar.covered && Media.playing
                    && ((notch.showVisualizer && !notch.open) || notch.wantsVisualizer)
        }

        // Systemwerte: Uebersicht oder System-Untermenue
        DemandRequest {
            demand: SystemStats.demand
            active: notch.wantsStats
        }

        // Abgelaufene Zeit pollen: Medien-Untermenue
        DemandRequest {
            demand: Media.positionDemand
            active: notch.wantsMediaPosition
        }

        // Unter echtem Vollbild zeichnet Hyprland die Top-Ebene nicht und schickt
        // ihr keine Frame-Callbacks. Hat die Leiste dort einmal gezeichnet (die
        // Uhr reicht), haelt Qt sie fuer verdeckt und committet nichts mehr, auch
        // nicht den Wechsel auf Overlay: Die Abfrage bliebe unsichtbar und das
        // Passwort landete im Spiel. Ein neues Fenster startet gleich auf Overlay.
        readonly property bool fullscreen: LauncherState.fullscreenScreens.includes(bar.modelData?.name ?? "")
        readonly property bool authOpen: notch.authOpen
        property bool remap: false
        // Zurueck auf Top laege sie ueber dem Vollbild (Hyprland verdeckt nur, was
        // beim Umschalten schon da war), deshalb bis zu dessen Ende ganz nach unten
        property bool sunk: false
        onAuthOpenChanged: {
            sunk = !authOpen && fullscreen;
            if (authOpen && fullscreen) {
                remap = true;
                Qt.callLater(() => bar.remap = false);
            }
        }
        onFullscreenChanged: if (!fullscreen) sunk = false
        visible: !remap

        screen: bar.modelData
        WlrLayershell.namespace: "dynamic-island-bar"
        // Authentifizierung muss auch ueber echten Vollbild-Fenstern liegen.
        WlrLayershell.layer: bar.authOpen ? WlrLayer.Overlay : bar.sunk ? WlrLayer.Bottom : WlrLayer.Top
        // Tastatur holt sich die Leiste nur, wenn wirklich getippt wird:
        // Launcher-Suchfeld oder WLAN-Passwort. Exclusive statt OnDemand, weil
        // der Launcher per Tastenkuerzel aufgeht – da ist kein Klick, der ihm
        // den Fokus geben koennte.
        // Das Power-Menue bekommt ihn fuer die Pfeiltasten auch, die
        // Tastenkuerzel-Uebersicht fuer ihr Suchfeld. Exclusive
        // bindet den gesamten Wayland-Seat und blockierte so Klicks auf dem
        // anderen Monitor – deshalb geht es zu, sobald der Fokus dorthin
        // wechselt (LauncherState).
        // Die Untermenues (Medien, Steuerung, Benachrichtigungen, System)
        // ebenfalls: Sie gehen meist per Kuerzel/IPC auf, und OnDemand gab
        // Hyprland erst nach einem Klick ab – Escape wirkte vorher nicht.
        WlrLayershell.keyboardFocus: notch.authOpen
                                     || notch.appsOpen || notch.wallpaperOpen || notch.themeOpen || notch.powerOpen
                                     || notch.keysOpen || notch.clipboardOpen || notch.pluginViewOpen
                                     || notch.mediaOpen || notch.controlOpen || notch.notificationsOpen || notch.systemOpen
                                     || notch.calendarOpen
                                     ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        anchors {
            top: true
            left: true
            right: true
        }

        // Die Layer-Surface bleibt immer gleich hoch. Ein Resize von Kartenhoehe
        // auf Bildschirmhoehe beim Launcher-Start liess den Compositor die
        // gesamte Leiste kurz neu skalieren. Die Maske macht den transparenten
        // Rest weiterhin klick-durchlaessig; reserviert werden nur 40 px.
        implicitHeight: bar.modelData?.height ?? 0
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: bar.barHeight
        color: "transparent"

        mask: Region {
            Region {
                width: bar.width
                // Beim Fangen gilt das ganze Fenster als Eingabeflaeche
                height: bar.catching ? bar.height : bar.barHeight
            }
            Region {
                item: notch
            }
        }

        // Die Fangflaeche. Zuerst deklariert, damit sie unter allem liegt:
        // Klicks auf Notch, Karten und Leiste gehoeren denen.
        MouseArea {
            anchors.fill: parent
            enabled: bar.catching
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onPressed: LauncherState.close()
        }

        Item {
            id: row

            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
            height: bar.barHeight

            // Qt Quick merkt sich je Item, ob alle Kinder in seinen Grenzen
            // liegen, und laesst Hover/Klicks ausserhalb dann am ganzen
            // Teilbaum vorbei. Die aufgeklappte Notch waechst weit aus den
            // 40 px heraus; ein (inaktiver) Handler mit Rand vergroessert die
            // Grenzen, mit denen Qt dabei rechnet, damit sie dort den Hover
            // nicht verliert.
            HoverHandler {
                enabled: false
                margin: 10000
            }

            Notch {
                id: notch
                cardRadius: bar.cardRadius
                covered: bar.covered
            }
        }
    }
}
