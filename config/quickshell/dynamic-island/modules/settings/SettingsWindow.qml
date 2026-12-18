pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

// Einstellungs-Fenster. Der Inhalt – Gruppenleiste, Zeilen, Plugin-
// Verwaltung – ist SettingsCard.qml; hier steht nur das Fenster, das sie
// traegt.
//
// Ein normales schwebendes Fenster (xdg-toplevel), keine Layer-Oberflaeche:
// es bekommt Fokus wie jede App, laesst sich mit SUPER + Ziehen verschieben,
// und SUPER + C schliesst es nur, wenn es selbst das aktive Fenster ist.
// Hyprland setzt es schwebend und mittig und laesst Rand, Schatten und
// Transparenz weg (Fenster-Regel "dynamic-island-settings" in
// rice.lua). Das Fenster ist etwas groesser als die Karte, damit
// deren Schatten Platz hat; Klicks nimmt nur die Karte an (mask).
//
// Groesse: an den Kanten und Ecken der Karte ziehen (oder SUPER + rechte
// Maustaste), verschieben auch am Kopf der Gruppenleiste. Ohne Hyprland-Rand
// gibt es keine Greifkante des Compositors – die Griffe unten bitten ihn
// per xdg-toplevel um das Ziehen (startSystemResize/-Move). Die letzte
// Groesse merkt sich SettingsState.
//
// Gebaut wird es erst beim Oeffnen (LazyLoader) und beim Schliessen wieder
// verworfen.
LazyLoader {
    active: SettingsState.open

    FloatingWindow {
        id: win

        readonly property real inset: 28
        readonly property real grip: 6
        readonly property real corner: 18
        // Bildschirmgroesse in logischen Pixeln (aendert sich bei Skalierung/Drehung)
        readonly property real screenW: SettingsState.screen?.width ?? 0
        readonly property real screenH: SettingsState.screen?.height ?? 0
        readonly property real minW: Math.min(SettingsState.minimumSize.width + win.inset * 2,
                                              screenW > 0 ? screenW : Infinity)
        readonly property real minH: Math.min(SettingsState.minimumSize.height + win.inset * 2,
                                              screenH > 0 ? screenH : Infinity)
        // Nur die Anpassung ans Bildschirmende soll nicht als neue Wunschgroesse gelten
        property bool fitting: false
        // Fenster musste wegen kleinerem Bildschirm schrumpfen; bei groesserem
        // Bildschirm (zurueckgedreht) wieder auf die Wunschgroesse wachsen
        property bool clamped: false

        function fitToScreen(recenter: bool): void {
            if (win.screenW <= 0 || win.screenH <= 0)
                return;
            const naturalW = SettingsState.cardSize.width + win.inset * 2;
            const naturalH = SettingsState.cardSize.height + win.inset * 2;
            const fromW = win.clamped ? naturalW : win.width;
            const fromH = win.clamped ? naturalH : win.height;
            const w = Math.min(fromW, win.screenW);
            const h = Math.min(fromH, win.screenH);
            const changed = w !== win.width || h !== win.height;
            if (changed) {
                if (w < win.width || h < win.height || w === win.screenW)
                    win.clamped = true;
                saveSize.stop();
                win.fitting = true;
                SettingsState.resizeWindow(w, h);
                win.fitting = false;
            }
            // Nach Drehung/Skalierung liegt das Fenster sonst ausserhalb des
            // Bildschirms, obwohl es passt (Compositor merkt sich den Mittelpunkt)
            if (recenter)
                SettingsState.centerWindow();
        }

        title: "dynamic-island-settings"
        color: "transparent"

        // Anfangsgroesse = zuletzt gewaehlte, hoechstens so gross wie der Monitor
        implicitWidth: Math.min(SettingsState.cardSize.width + win.inset * 2,
                                win.screenW > 0 ? win.screenW : Infinity)
        implicitHeight: Math.min(SettingsState.cardSize.height + win.inset * 2,
                                 win.screenH > 0 ? win.screenH : Infinity)
        minimumSize: Qt.size(win.minW, win.minH)

        mask: Region {
            item: card
        }

        // Vom Compositor geschlossen (SUPER + C, Fenster-Menue …)
        onClosed: SettingsState.close()
        onVisibleChanged: {
            if (visible)
                card.reset();
        }
        // Entsteht bereits sichtbar – dann kommt kein Wechsel-Signal
        Component.onCompleted: {
            if (visible)
                Qt.callLater(win.visibleChanged);
            Qt.callLater(() => win.fitToScreen(false));
        }

        // Skalierung/Drehung aendert die logische Bildschirmgroesse: Fenster
        // sofort wieder hineinpassen, damit die Leisten unten erreichbar bleiben
        Connections {
            target: SettingsState.screen

            function onGeometryChanged(): void {
                win.fitToScreen(true);
            }
        }

        // Neue Groesse merken, sobald das Ziehen vorbei ist; die Anpassung
        // ans Bildschirmende (auch asynchron per Compositor) zaehlt nicht
        function scheduleSave(): void {
            if (win.fitting)
                return;
            if (win.clamped && (win.width >= win.screenW || win.height >= win.screenH))
                return;
            saveSize.restart();
        }

        onWidthChanged: win.scheduleSave()
        onHeightChanged: win.scheduleSave()

        Timer {
            id: saveSize

            interval: 600
            onTriggered: {
                if (win.visible && win.width > 0 && win.height > 0)
                    SettingsState.rememberSize(Qt.size(win.width - win.inset * 2, win.height - win.inset * 2));
            }
        }

        SettingsCard {
            id: card

            anchors {
                fill: parent
                margins: win.inset
            }
            shown: win.visible
        }

        // ---- Griffe ----
        // Liegen innerhalb der Karte (nur dort nimmt das Fenster Klicks an),
        // als schmaler Streifen ueber deren Rand
        component Grip: MouseArea {
            required property int edges

            cursorShape: {
                const h = edges & (Qt.LeftEdge | Qt.RightEdge);
                const v = edges & (Qt.TopEdge | Qt.BottomEdge);
                if (h && v)
                    return (edges === (Qt.LeftEdge | Qt.TopEdge) || edges === (Qt.RightEdge | Qt.BottomEdge))
                        ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor;
                return h ? Qt.SizeHorCursor : Qt.SizeVerCursor;
            }
            onPressed: win.startSystemResize(edges)
        }

        Item {
            anchors.fill: card

            Grip {
                edges: Qt.TopEdge
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: win.corner; rightMargin: win.corner }
                height: win.grip
            }
            Grip {
                edges: Qt.BottomEdge
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: win.corner; rightMargin: win.corner }
                height: win.grip
            }
            Grip {
                edges: Qt.LeftEdge
                anchors { top: parent.top; bottom: parent.bottom; left: parent.left; topMargin: win.corner; bottomMargin: win.corner }
                width: win.grip
            }
            Grip {
                edges: Qt.RightEdge
                anchors { top: parent.top; bottom: parent.bottom; right: parent.right; topMargin: win.corner; bottomMargin: win.corner }
                width: win.grip
            }
            Grip {
                edges: Qt.LeftEdge | Qt.TopEdge
                anchors { left: parent.left; top: parent.top }
                width: win.corner
                height: win.corner
            }
            Grip {
                edges: Qt.RightEdge | Qt.TopEdge
                anchors { right: parent.right; top: parent.top }
                width: win.corner
                height: win.corner
            }
            Grip {
                edges: Qt.LeftEdge | Qt.BottomEdge
                anchors { left: parent.left; bottom: parent.bottom }
                width: win.corner
                height: win.corner
            }
            Grip {
                edges: Qt.RightEdge | Qt.BottomEdge
                anchors { right: parent.right; bottom: parent.bottom }
                width: win.corner
                height: win.corner
            }

            // Verschieben am Seitentitel (in der Leiste oben steht die Suche),
            // neben dem Zurueck-Pfeil – der lag frueher darunter und war tot;
            // schmal steht die Suche neben dem Titel, dort genau ueber der
            // Titelbreite (sonst ueberdeckte die Flaeche den Suchfeld-Anfang)
            MouseArea {
                anchors {
                    left: parent.left
                    top: parent.top
                    leftMargin: card.compact ? card.titleX : card.sidebarWidth + 56
                    topMargin: card.compact ? card.titleY : win.grip
                }
                width: card.compact ? card.titleWidth : Math.max(0, card.width - card.sidebarWidth - 166)
                height: card.compact ? card.titleHeight : 64
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.ArrowCursor
                onPressed: win.startSystemMove()
            }
        }
    }
}
