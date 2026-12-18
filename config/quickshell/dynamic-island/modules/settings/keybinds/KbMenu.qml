pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config

// Kontextmenue der Tastenkürzel-Seite (Vorbild: launcher/clipboard/ClipMenu).
// Zeilen als [{ title, icon, danger?, confirm?, action }]; `confirm` fragt
// beim ersten Klick nach ("Wirklich löschen?") und fuehrt erst beim zweiten
// aus. Mit der Tastatur: Pfeile, Enter, Esc. Der Editor setzt x/y und `open`
// und schliesst bei Klick daneben (MouseArea im Overlay).
Rectangle {
    id: menu

    property bool open: false
    property var rows: []
    // Tastatur-Auswahl (-1 = keine), bewaffnete Bestaetigungszeile
    property int current: -1
    property int armed: -1

    signal closed

    readonly property real pad: 5

    visible: opacity > 0
    // Breit genug fuer „Weitere Taste auf Tastatur wählen“
    width: 260
    height: column.implicitHeight + menu.pad * 2
    radius: 12
    color: Colors.surfaceContainer
    border.width: 1
    border.color: Colors.outlineVariant

    opacity: menu.open ? 1 : 0
    scale: menu.open ? 1 : 0.96
    transformOrigin: menu.upward ? Item.BottomLeft : Item.TopLeft

    // Nach oben geklappt (siehe fitIntoView)
    property bool upward: false

    Behavior on opacity {
        NumberAnimation { duration: Appearance.fadeDuration; easing.type: Easing.OutCubic }
    }
    Behavior on scale {
        NumberAnimation { duration: Appearance.fadeDuration; easing.type: Easing.OutCubic }
    }

    onOpenChanged: {
        menu.current = -1;
        menu.armed = -1;
        if (menu.open) {
            menu.fitIntoView();
            menu.forceActiveFocus();
        }
    }

    // Der Editor klemmt nur an sein Overlay, das so hoch ist wie die ganze
    // Seite – die Seite scrollt aber in einer clippenden Liste. Ragt das Menue
    // unten aus dem sichtbaren Teil, klappt es ueber dem Klickpunkt (y) auf.
    function fitIntoView(): void {
        menu.upward = false;
        // Die neuen Zeilen sind noch nicht angeordnet – sonst ist height alt
        column.forceLayout();
        // Sichtbarer Bereich = Schnitt aller clippenden Vorfahren (in
        // Fensterkoordinaten); der aeusserste ist meist die scrollende Liste
        let viewTop = -Infinity;
        let viewBottom = Infinity;
        for (let p = menu.parent; p; p = p.parent) {
            if (!p.clip)
                continue;
            viewTop = Math.max(viewTop, p.mapToItem(null, 0, 0).y);
            viewBottom = Math.min(viewBottom, p.mapToItem(null, 0, p.height).y);
        }
        if (viewBottom === Infinity)
            return;
        // Oben links ist Drehpunkt der Skalierung -> unverzerrt
        const top = menu.mapToItem(null, 0, 0).y;
        if (top + menu.height <= viewBottom)
            return;
        // y ist der Klickpunkt – ausser der Editor hat schon an den unteren
        // Overlay-Rand geklemmt: dann nur um den Ueberhang hoch, sonst klappt
        // das Menue ueber dem Klickpunkt auf. Nie ueber den oberen Rand.
        const clamped = menu.parent && menu.y + menu.height >= menu.parent.height - 1;
        const newTop = clamped ? viewBottom - menu.height : top - menu.height;
        menu.y = Math.round(menu.y + Math.max(viewTop, newTop) - top);
        menu.upward = !clamped;
    }

    function close(): void {
        if (!menu.open)
            return;
        menu.open = false;
        menu.closed();
    }

    function activate(i: int): void {
        const row = menu.rows[i];
        if (!row)
            return;
        if (row.confirm === true && menu.armed !== i) {
            menu.armed = i;
            menu.current = i;
            return;
        }
        menu.close();
        row.action();
    }

    function move(step: int): void {
        if (menu.rows.length === 0)
            return;
        menu.current = (menu.current + step + menu.rows.length) % menu.rows.length;
    }

    focus: menu.open
    Keys.onUpPressed: menu.move(-1)
    Keys.onDownPressed: menu.move(1)
    Keys.onReturnPressed: menu.activate(menu.current)
    Keys.onEnterPressed: menu.activate(menu.current)
    Keys.onEscapePressed: menu.close()
    Keys.onTabPressed: menu.move(1)
    Keys.onBacktabPressed: menu.move(-1)

    // Klicks bleiben hier
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }

    // Faengt auch den Rand (pad) ab, siehe TapHandler der Zeilen
    TapHandler {
        acceptedButtons: Qt.AllButtons
        gesturePolicy: TapHandler.WithinBounds
    }

    Column {
        id: column

        anchors {
            fill: parent
            margins: menu.pad
        }
        spacing: 1

        Repeater {
            model: menu.rows

            Rectangle {
                id: row

                required property var modelData
                required property int index

                readonly property bool danger: row.modelData.danger === true
                readonly property bool isArmed: menu.armed === row.index
                readonly property bool highlighted: rowHover.hovered || menu.current === row.index

                width: parent.width
                height: 30
                radius: 8
                color: row.isArmed ? Colors.alpha(Colors.error, row.highlighted ? 0.22 : 0.14)
                     : row.highlighted ? Colors.alpha(row.danger ? Colors.error : Colors.fgSurface, 0.1)
                     : "transparent"

                Behavior on color {
                    ColorAnimation { duration: Appearance.fadeDuration }
                }

                Text {
                    id: rowIcon

                    anchors {
                        left: parent.left
                        leftMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    text: row.isArmed ? "warning" : (row.modelData.icon ?? "")
                    color: row.danger ? Colors.error : Colors.fgSurfaceVariant
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 15
                }

                Text {
                    anchors {
                        left: rowIcon.right
                        leftMargin: 8
                        right: parent.right
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    text: row.isArmed ? I18n.tr("Wirklich löschen?") : row.modelData.title
                    color: row.danger ? Colors.error : Colors.fgSurface
                    font.family: Config.font
                    font.pixelSize: 12
                    font.weight: row.isArmed ? Font.DemiBold : Font.Normal
                    elide: Text.ElideRight
                }

                HoverHandler {
                    id: rowHover

                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: if (hovered) menu.current = row.index
                }

                // WithinBounds: greift den Druck exklusiv (wie SettingsMenu,
                // 9aed4bc). Mit der Vorgabe (DragThreshold) nur passiv – Qt
                // liefert den Druck dann auch an die Handler unter dem Menue
                // (Listenzeile, Taste), und deren TapHandler loeste beim
                // Loslassen mit aus: die Auswahl sprang auf die Zeile darunter.
                TapHandler {
                    gesturePolicy: TapHandler.WithinBounds
                    onTapped: menu.activate(row.index)
                }
            }
        }
    }
}
