pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.services.config

import qs

// Auswahlknopf: zeigt den aktuellen Wert, Klick klappt die Liste auf
// (SettingsMenu). Ersetzt Chip-Wolken fuer Auswahlen mit vielen Werten.
//
//   options   Werte (beliebiger Typ)
//   current   gewaehlter Wert (Vergleich per String)
//   labelOf   Anzeigename eines Werts, Vorgabe String(v)
//   fontOf    Schrift je Wert (Schriftauswahl), Vorgabe Config.font
//   iconOf    Symbol je Wert in der Liste (der gewaehlte zeigt den Haken)
//   above     Liste ueber statt unter dem Knopf (Leisten am unteren Rand)
//   picked(v) Signal bei Auswahl
Rectangle {
    id: drop

    property var options: []
    property var current: undefined
    property var labelOf: v => String(v)
    property var fontOf: null
    property var iconOf: null
    property bool above: false
    // Liste sichtbar (bis das Ausblenden fertig ist) – Verwender ausserhalb
    // des Einstellungsfensters sperren damit, was unter der Liste liegt
    readonly property bool menuOpen: menu.visible
    // Zusaetzliche Eintraege unter einer Trennlinie (z.B. "Benutzerdefiniert")
    property var extraEntries: []
    // Stil-Vorschau je Eintrag (Config.meta `preview`, z.B. "clock")
    property string entryPreview: ""
    property real maxWidth: 240
    signal picked(var value)

    readonly property bool hasEntries: drop.options.length > 0 || drop.extraEntries.length > 0
    readonly property string currentLabel: {
        const raw = drop.current === undefined || drop.current === null ? "" : drop.labelOf(drop.current);
        const text = raw === undefined || raw === null ? "" : String(raw);
        return text === "" ? "—" : text;
    }

    // Breite der laengsten Beschriftung (fett wie der aktive Eintrag), damit
    // die Liste nichts abschneidet (SettingsMenu misst nur die normale Schrift)
    readonly property real widestLabel: labelSizer.implicitWidth

    Column {
        id: labelSizer

        visible: false

        Repeater {
            model: drop.options

            Text {
                required property var modelData

                text: {
                    const raw = drop.labelOf(modelData);
                    return raw === undefined || raw === null ? "—" : String(raw);
                }
                font.family: drop.fontOf ? String(drop.fontOf(modelData)) : Config.font
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
        }

        Repeater {
            model: drop.extraEntries

            Text {
                required property var modelData

                text: String(modelData?.text ?? "")
                font.family: Config.font
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
        }
    }

    // Hoehe der Liste wie in SettingsMenu (Eintraege 32, Trennlinie 9, Rand 10)
    readonly property real popupHeight: Math.min(380, drop.options.length * 32
        + (drop.extraEntries.length > 0 ? 9 + drop.extraEntries.length * 32 : 0) + 10)
    // Am unteren Rand (z. B. Visualiser-Stil) oeffnet die Liste oberhalb des
    // Knopfs, statt von der Fensterkante auf ihn geschoben zu werden
    property bool effectiveAbove: drop.above

    function wantsAbove(): bool {
        if (drop.above)
            return true;
        const p = drop.mapToItem(null, 0, 0);
        const wh = drop.Window.height;
        if (wh <= 0)
            return false;
        const margin = 8;
        const roomBelow = wh - (p.y + drop.height) - margin;
        const roomAbove = p.y - margin;
        if (roomBelow >= drop.popupHeight)
            return false;
        if (roomAbove >= drop.popupHeight)
            return true;
        return roomAbove > roomBelow;
    }

    implicitWidth: Math.min(drop.maxWidth, valueText.implicitWidth + 44)
    implicitHeight: 30
    radius: 8
    enabled: drop.hasEntries
    opacity: drop.enabled && drop.hasEntries ? 1 : 0.4
    color: menu.opened ? Colors.alpha(Colors.fgSurface, 0.12)
         : dropHover.hovered ? Colors.alpha(Colors.fgSurface, 0.1)
         : Colors.alpha(Colors.fgSurface, 0.06)
    border.width: drop.activeFocus ? 2 : 0
    border.color: Colors.alpha(Colors.primary, 0.8)
    activeFocusOnTab: drop.enabled && drop.hasEntries

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            if (!menu.opened)
                menu.open();
            event.accepted = true;
        }
    }

    Behavior on color {
        ColorAnimation { duration: 120 }
    }

    Text {
        id: valueText

        anchors {
            left: parent.left
            leftMargin: 12
            right: arrow.left
            rightMargin: 4
            verticalCenter: parent.verticalCenter
        }
        text: drop.currentLabel
        color: Colors.fgSurface
        font.family: drop.fontOf && drop.current !== undefined ? drop.fontOf(drop.current) : Config.font
        font.pixelSize: 12
        elide: Text.ElideRight
    }

    Text {
        id: arrow

        anchors {
            right: parent.right
            rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        text: "expand_more"
        color: Colors.fgSurfaceVariant
        font.family: "Material Symbols Outlined"
        font.pixelSize: 18
        rotation: menu.opened ? 180 : 0

        Behavior on rotation {
            NumberAnimation { duration: 140 }
        }
    }

    HoverHandler {
        id: dropHover

        cursorShape: drop.enabled && drop.hasEntries ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    TapHandler {
        enabled: drop.enabled && drop.hasEntries
        onTapped: menu.opened ? menu.close() : menu.open()
    }

    SettingsMenu {
        id: menu

        onAboutToShow: drop.effectiveAbove = drop.wantsAbove()
        y: (drop.effectiveAbove ? -drop.popupHeight : drop.height) + (drop.effectiveAbove ? -4 : 4)
        minWidth: Math.max(drop.width, drop.widestLabel + (drop.entryPreview !== "" ? 112 : 68))
        entries: drop.options.map(v => ({
            text: drop.labelOf(v),
            value: v,
            preview: drop.entryPreview,
            current: String(v) === String(drop.current),
            font: drop.fontOf ? drop.fontOf(v) : undefined,
            icon: drop.iconOf ? drop.iconOf(v) : undefined,
            action: () => drop.picked(v)
        })).concat(drop.extraEntries.length > 0 ? [{ separator: true }].concat(drop.extraEntries) : [])
    }
}
