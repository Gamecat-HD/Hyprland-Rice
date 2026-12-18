pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import qs.modules.services.config

import qs

// Aufklappliste fuer das Einstellungs-Fenster (SettingsDropdown, SettingsMenuButton).
// Ein Controls-Popup: liegt in der Overlay-Ebene des Fensters, wird also von
// keinem Flickable/clip abgeschnitten, und schliesst bei Klick daneben/Escape.
//
// entries: [{ text, icon?, current?, danger?, enabled?, font?, action }]
// Ein Eintrag { separator: true } zeichnet eine Trennlinie.
Popup {
    id: menu

    property var entries: []
    // Mindestbreite (Dropdown: so breit wie sein Knopf)
    property real minWidth: 160
    readonly property bool hasIcons: menu.entries.some(e => (e.icon ?? "") !== "" || e.current !== undefined)

    padding: 5
    margins: 8
    width: Math.min(360, Math.max(menu.minWidth, sizer.implicitWidth + menu.padding * 2))
    height: Math.min(contentList.contentHeight + menu.padding * 2, 380)
    // Parent ist der Knopf (SettingsDropdown/SettingsMenuButton): ein Druck
    // auf ihn schliesst nicht schon beim Druecken, sondern erst der TapHandler
    // beim Loslassen (zweiter Klick schliesst also, statt neu zu oeffnen).
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
    modal: false
    focus: true

    onOpened: {
        let i = menu.entries.findIndex(e => e?.current === true);
        if (i < 0)
            i = menu.entries.findIndex(e => e && e.separator !== true && e.enabled !== false);
        contentList.currentIndex = i;
    }

    function moveCurrent(dir: int): void {
        let i = contentList.currentIndex + dir;
        while (i >= 0 && i < menu.entries.length) {
            const e = menu.entries[i];
            if (e && e.separator !== true && e.enabled !== false) {
                contentList.currentIndex = i;
                contentList.positionViewAtIndex(i, ListView.Contain);
                return;
            }
            i += dir;
        }
    }

    function activateCurrent(): void {
        const e = menu.entries[contentList.currentIndex];
        if (!e || e.separator === true || e.enabled === false)
            return;
        menu.close();
        e.action?.();
    }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 110 }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: 90 }
    }

    background: Rectangle {
        radius: 12
        color: Colors.surfaceContainer
        border.width: 1
        border.color: Colors.outlineVariant

        // Faengt Klicks auf den Rand (padding) ab, siehe TapHandler der Eintraege
        TapHandler {
            gesturePolicy: TapHandler.WithinBounds
        }
    }

    // Misst den breitesten Eintrag
    Column {
        id: sizer

        visible: false

        Repeater {
            model: menu.entries

            Text {
                required property var modelData

                leftPadding: (menu.hasIcons ? 40 : 12)
                             + (((modelData.preview ?? "") !== "") ? (menu.hasIcons ? 46 : 74) : 0)
                rightPadding: 16
                text: modelData.text ?? ""
                font.family: modelData.font ?? Config.font
                font.pixelSize: 12
            }
        }
    }

    contentItem: ListView {
        id: contentList

        implicitHeight: contentHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        focus: true
        keyNavigationEnabled: false
        model: menu.entries

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Up) {
                menu.moveCurrent(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                menu.moveCurrent(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                menu.activateCurrent();
                event.accepted = true;
            }
        }

        delegate: Item {
            id: entry

            required property var modelData
            readonly property bool separator: entry.modelData.separator === true
            readonly property bool usable: !entry.separator && entry.modelData.enabled !== false
            readonly property bool hasPreview: !entry.separator && (entry.modelData.preview ?? "") !== ""
            readonly property bool current: ListView.isCurrentItem

            width: ListView.view.width
            height: entry.separator ? 9 : 32

            Rectangle {
                anchors.centerIn: parent
                width: parent.width - 12
                height: 1
                visible: entry.separator
                color: Colors.alpha(Colors.outline, 0.3)
            }

            Rectangle {
                anchors.fill: parent
                visible: !entry.separator
                radius: 8
                color: (entryHover.hovered || entry.current) && entry.usable ? Colors.alpha(Colors.fgSurface, 0.08) : "transparent"
            }

            Loader {
                active: entry.hasPreview
                visible: entry.hasPreview
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: previewComponent
            }

            Component {
                id: previewComponent

                StylePreview {
                    kind: entry.modelData.preview ?? ""
                    style: String(entry.modelData.value ?? "")
                    color: entry.modelData.danger ? Colors.error : Colors.fgSurface
                    accent: entry.modelData.current ? Colors.primary : Colors.fgSurfaceVariant
                }
            }

            Text {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: !entry.separator && menu.hasIcons && !entry.hasPreview
                text: entry.modelData.current === true ? "check" : (entry.modelData.icon ?? "")
                color: entry.modelData.danger ? Colors.error : entry.modelData.current ? Colors.primary : Colors.fgSurfaceVariant
                font.family: "Material Symbols Outlined"
                font.pixelSize: 16
            }

            Text {
                anchors {
                    left: parent.left
                    leftMargin: (menu.hasIcons ? 40 : 12)
                                + (entry.hasPreview ? (menu.hasIcons ? 46 : 74) : 0)
                    right: parent.right
                    rightMargin: 12
                    verticalCenter: parent.verticalCenter
                }
                visible: !entry.separator
                text: entry.modelData.text ?? ""
                color: entry.modelData.danger ? Colors.error : entry.modelData.current ? Colors.primary : Colors.fgSurface
                opacity: entry.usable ? 1 : 0.4
                font.family: entry.modelData.font ?? Config.font
                font.pixelSize: 12
                font.weight: entry.modelData.current ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }

            HoverHandler {
                id: entryHover

                cursorShape: entry.usable ? Qt.PointingHandCursor : Qt.ArrowCursor
            }

            // WithinBounds: greift den Druck exklusiv. Mit der Vorgabe
            // (DragThreshold) greift er nur passiv – Qt liefert den Druck dann
            // auch an die Handler unter der Liste (non-modal Popup), und ein
            // Klick auf einen Eintrag loeste zusaetzlich den Knopf darunter
            // aus. Auch auf Trennlinien/gesperrten Eintraegen aktiv, damit
            // diese Klicks ebenfalls nicht durchfallen.
            TapHandler {
                gesturePolicy: TapHandler.WithinBounds
                onTapped: {
                    if (!entry.usable)
                        return;
                    menu.close();
                    entry.modelData.action?.();
                }
            }
        }
    }
}
