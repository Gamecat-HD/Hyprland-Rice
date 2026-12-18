pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
import qs.modules.services.config

// Sitzungsmenue der Notch. Aufbau und Masse folgen den Auswahlkarten fuer
// Wallpaper und Themes; statt eines Karussells gibt es eine Reihe Aktionen.
Item {
    id: panel

    property real topOffset: 0
    property real cardRadius: 18
    property real inset: 2
    property bool active: false

    readonly property real outerWidth: implicitWidth + inset * 2
    readonly property real outerHeight: implicitHeight + inset
    readonly property alias maxOuterHeight: panel.outerHeight

    // `danger`: im Zustand "Nochmal druecken" rot mit Rahmen statt Akzentfarbe
    // `confirm`: braucht einen zweiten Druck (beendet die Sitzung)
    readonly property var actions: [
        { label: "Sperren", icon: "lock",
          command: [Quickshell.env("HOME") + "/.config/dynamic-island/scripts/lock.sh"] },
        { label: "Abmelden", icon: "logout", confirm: true,
          command: [Quickshell.env("HOME") + "/.config/dynamic-island/scripts/session-exit.sh", "logout"] },
        { label: "Standby", icon: "bedtime",
          command: ["systemctl", "suspend"] },
        { label: "Neustart", icon: "restart_alt", danger: true, confirm: true,
          command: [Quickshell.env("HOME") + "/.config/dynamic-island/scripts/session-exit.sh", "reboot"] },
        { label: "Ausschalten", icon: "power_settings_new", danger: true, confirm: true,
          command: [Quickshell.env("HOME") + "/.config/dynamic-island/scripts/session-exit.sh", "poweroff"] }
    ]

    // Etwas breiter als die Blaetter-Seiten (548): Kacheln mit Luft
    implicitWidth: 660
    implicitHeight: actionArea.height

    anchors {
        left: parent.left
        right: parent.right
        leftMargin: panel.inset
        rightMargin: panel.inset
    }
    y: panel.topOffset

    // Markierte Aktion – Pfeiltasten/Tab wandern, Maus-Hover setzt sie mit,
    // damit nie zwei Kacheln gleichzeitig leuchten. Startet auf "Sperren",
    // damit ein versehentliches Enter nichts Endgueltiges ausloest.
    property int current: 0
    // Aktion mit `confirm`, die auf den zweiten Druck wartet (-1 = keine)
    property int armed: -1
    // Letzte Zeigerposition (Fensterkoordinaten): Hover zaehlt nur bei echter
    // Bewegung, nicht wenn die Karte unter dem ruhenden Zeiger aufgeht
    property point lastPointer: Qt.point(-1, -1)

    // Andere Auswahl = Bestaetigung verfaellt
    onCurrentChanged: panel.armed = -1
    // Offene Bestaetigung verfaellt nach 5 s von selbst
    onArmedChanged: if (panel.armed >= 0) disarm.restart(); else disarm.stop()

    // Waehrend die Karte aufgeht, liefert Qt synthetische Hover-Ereignisse
    // (der Zeiger ruht, die Kacheln wandern unter ihm durch). Die zaehlen nie
    // als Bewegung; danach markiert schon das erste Ereignis.
    Timer {
        id: settle

        interval: Appearance.morphDuration + 80
    }

    Timer {
        id: disarm

        interval: 5000
        onTriggered: panel.armed = -1
    }

    // Per LazyPanel entsteht die Ansicht bereits aktiv – dann gibt es kein
    // Wechsel-Signal, die Startarbeit (Fokus, Suchfeld) wird nachgeholt
    Component.onCompleted: if (panel.active) Qt.callLater(panel.activeChanged)

    onActiveChanged: {
        if (active) {
            panel.current = 0;
            panel.armed = -1;
            // Zeigerbewegung bei geschlossener Karte zaehlt nicht als Hover
            panel.lastPointer = Qt.point(-1, -1);
            settle.restart();
            Qt.callLater(() => { if (panel.active) panel.forceActiveFocus(); });
        } else {
            panel.armed = -1;
        }
    }

    function move(dir: int): void {
        const n = panel.actions.length;
        panel.current = ((panel.current + dir) % n + n) % n;
    }

    // Escape nimmt erst eine offene Bestaetigung zurueck, dann schliesst es
    Keys.onEscapePressed: {
        if (panel.armed >= 0)
            panel.armed = -1;
        else
            LauncherState.close();
    }
    Keys.onLeftPressed: panel.move(-1)
    Keys.onRightPressed: panel.move(1)
    Keys.onUpPressed: panel.move(-1)
    Keys.onDownPressed: panel.move(1)
    Keys.onTabPressed: panel.move(1)
    Keys.onBacktabPressed: panel.move(-1)
    Keys.onReturnPressed: panel.trigger(panel.current)
    Keys.onEnterPressed: panel.trigger(panel.current)
    Keys.onSpacePressed: panel.trigger(panel.current)

    // Sitzungsende braucht einen zweiten Druck auf dieselbe Kachel
    function trigger(index: int): void {
        const action = panel.actions[index];
        if (action.confirm && panel.armed !== index) {
            panel.current = index;
            panel.armed = index;
            return;
        }
        panel.run(action.command);
    }

    function run(command: var): void {
        LauncherState.close();
        Quickshell.execDetached(command);
    }

    // Eine Gruppe wie die Leiste des Einstellungsfensters: Kacheln 2 px
    // auseinander, aussen rund, innen fast eckig; markiert = Akzentgrund
    // mit gefuelltem Symbolkreis.
    Item {
        id: actionArea

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: 120

        Row {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 2

            Repeater {
                model: panel.actions

                Rectangle {
                    id: action

                    required property var modelData
                    required property int index

                    readonly property bool hovered: panel.current === action.index
                    // Wartet auf den zweiten Druck
                    readonly property bool armed: panel.armed === action.index
                    // Rot erst im bestaetigungspflichtigen Zustand – bloss
                    // markiert sieht jede Kachel gleich aus
                    readonly property bool danger: action.armed && action.modelData.danger === true
                    readonly property color hue: action.danger ? Colors.error : Colors.primary
                    readonly property real outer: Math.min(panel.cardRadius - 4, 16)

                    width: (actionArea.width - 20 - 2 * (panel.actions.length - 1)) / panel.actions.length
                    height: actionArea.height - 20
                    topLeftRadius: action.index === 0 ? action.outer : 6
                    bottomLeftRadius: action.index === 0 ? action.outer : 6
                    topRightRadius: action.index === panel.actions.length - 1 ? action.outer : 6
                    bottomRightRadius: action.index === panel.actions.length - 1 ? action.outer : 6
                    color: action.hovered ? Colors.alpha(action.hue, 0.18) : Colors.alpha(Colors.fgSurface, 0.04)
                    border.width: action.danger ? 1.5 : 0
                    border.color: Colors.error

                    Behavior on color {
                        ColorAnimation { duration: 130 }
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 10

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 38
                            height: 38
                            radius: 19
                            color: action.hovered ? action.hue : Colors.alpha(Colors.fgSurface, 0.06)

                            Behavior on color {
                                ColorAnimation { duration: 130 }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: action.modelData.icon
                                color: action.hovered ? (action.danger ? Colors.fgError : Colors.fgPrimary)
                                                      : Colors.fgSurfaceVariant
                                font.family: "Material Symbols Outlined"
                                // Kein FILL-Umschalten: gefuellt rendern bedtime/lock
                                // mit Loechern (Qt + variable Material Symbols)
                                font.pixelSize: 20
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            font.family: Config.font
                            // Wartet die Kachel auf den zweiten Druck, steht der
                            // Hinweis statt des Namens da (keine Zusatzzeile, die
                            // Kachel bleibt unter dem Zeiger ruhig)
                            text: action.armed ? I18n.tr("Nochmal drücken") : I18n.tr(action.modelData.label)
                            color: action.armed ? action.hue : action.hovered ? Colors.fgSurface : Colors.fgSurfaceVariant
                            font.pixelSize: 12
                            font.weight: action.armed ? Font.DemiBold : Font.Normal
                        }
                    }

                    MouseArea {
                        id: tile

                        anchors.fill: parent
                        hoverEnabled: true
                        // Nur echte Zeigerbewegung markiert – nicht das Aufgehen
                        // der Karte unter dem ruhenden Zeiger. Verglichen wird in
                        // Fensterkoordinaten: beim Aufklappen wandert die Karte,
                        // die Position relativ zum Panel aendert sich dann auch
                        // ohne Bewegung (nach einem Klick kamen so mehrere
                        // verschiedene Punkte an, die Kachel darunter wurde markiert).
                        // Springt der Zeiger von aussen in die Kachel, meldet die
                        // MouseArea nur `entered`, kein positionChanged – beides zaehlt
                        onPositionChanged: mouse => tile.pointerAt(mouse.x, mouse.y)
                        onEntered: tile.pointerAt(tile.mouseX, tile.mouseY)

                        function pointerAt(x: real, y: real): void {
                            const p = tile.mapToItem(null, x, y);
                            if (p.x === panel.lastPointer.x && p.y === panel.lastPointer.y)
                                return;
                            const first = panel.lastPointer.x < 0;
                            panel.lastPointer = p;
                            if (!first || !settle.running)
                                panel.current = action.index;
                        }
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.trigger(action.index)
                    }
                }
            }
        }
    }
}
