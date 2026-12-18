pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

import qs.modules.services.idle

// Abdunkeln vor dem automatischen Sperren (Idle.warning). Dunkelt ueber die
// ganze Warnzeit langsam ab; jede Bewegung bricht ab und hellt schnell auf.
// Nimmt keine Eingaben an, Maus und Tastatur gehen durch.
// Per LazyLoader gebaut: ausserhalb der Warnphase existieren keine
// Vollbild-Fenster und keine Render-Threads.
Scope {
    Variants {
        model: Quickshell.screens

        Scope {
            id: entry

            required property ShellScreen modelData
            property bool keeping: false

            Connections {
                target: Idle

                function onWarningChanged(): void {
                    if (Idle.warning)
                        entry.keeping = true;
                }
            }

            Component.onCompleted: if (Idle.warning) entry.keeping = true

            LazyLoader {
                active: Idle.warning || entry.keeping

                PanelWindow {
                    id: win

                    screen: entry.modelData

                    anchors {
                        top: true
                        bottom: true
                        left: true
                        right: true
                    }
                    exclusiveZone: -1
                    WlrLayershell.layer: WlrLayer.Overlay
                    WlrLayershell.namespace: "dynamic-island-idle"
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    color: "transparent"
                    mask: Region {}
                    visible: true

                    // Erst die Dauer, dann das Ziel umstellen – haengen beide direkt
                    // an Idle.warning, startet die Animation evtl. mit der alten Dauer
                    property bool fadingIn: false
                    property bool dimmed: false

                    // Entsteht beim Start der Warnphase: naechsten Tick abdunkeln,
                    // damit das Behavior weich von 0 nach 0.6 laeuft
                    Component.onCompleted: {
                        win.fadingIn = Idle.warning;
                        if (Idle.warning)
                            Qt.callLater(() => {
                                if (Idle.warning)
                                    win.dimmed = true;
                                else if (shade.opacity === 0)
                                    entry.keeping = false;
                            });
                    }

                    Connections {
                        target: Idle
                        function onWarningChanged(): void {
                            win.fadingIn = Idle.warning;
                            win.dimmed = Idle.warning;
                            if (!Idle.warning && shade.opacity === 0)
                                entry.keeping = false;
                        }
                    }

                    Rectangle {
                        id: shade

                        anchors.fill: parent
                        color: "black"
                        opacity: win.dimmed ? 0.6 : 0

                        onOpacityChanged: {
                            if (shade.opacity === 0 && !Idle.warning)
                                entry.keeping = false;
                        }

                        Behavior on opacity {
                            NumberAnimation {
                                duration: win.fadingIn ? Idle.warnSeconds * 1000 : 250
                                easing.type: win.fadingIn ? Easing.InQuad : Easing.OutCubic
                            }
                        }
                    }
                }
            }
        }
    }
}
