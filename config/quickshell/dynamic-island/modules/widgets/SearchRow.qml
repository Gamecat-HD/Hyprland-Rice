import QtQuick

import qs
import qs.modules.services.config

// Suchzeile als Kopf eines Notch-/Launcher-Menues oder einer Plugin-Sektion
// (docs/menu-style.md 3.2): Symbol links, Feld, rechts hoechstens ein fester
// IconButton (plus je Plugin-Sektion einer), darunter eine Linie.
//
//     SearchRow {
//         id: searchRow
//         anchors { top: parent.top; left: parent.left; right: parent.right }
//         placeholder: I18n.tr("Suchen…")
//         onTextChanged: …
//         onEscapePressed: LauncherState.close()
//         onSubmitted: modifiers => panel.activate(panel.current)
//         onUpPressed: panel.move(-1)
//         onDownPressed: panel.move(1)
//
//         IconButton { icon: "settings"; onClicked: … }   // rechter Bereich
//     }
//     … anchors.top: searchRow.bottom   // Liste unter der Linie
//
// Nur das Aussehen und das Weiterreichen der Tasten. Fokus bleibt Sache des
// Verwenders: searchRow.forceActiveFocus() (FocusScope, gibt ihn ans Feld)
// oder searchRow.input fuer alles am TextInput selbst.
//
// Tasten: Esc, Enter/Return, Hoch/Runter, Tab/Shift+Tab gehen immer an die
// Signale und nicht ans Feld. Links/Rechts nur mit `arrowsNavigate`
// (Karussells), sonst bewegen sie den Textcursor. Alles andere kommt zuerst
// als keyPressed(event); setzt der Verwender event.accepted, bekommt das Feld
// die Taste nicht (Bild auf/ab, Strg+Kuerzel …).
FocusScope {
    id: row

    // Material-Symbols-Name und Farbe des Symbols links (primary nur im
    // Befehlsmodus `>` des Launchers)
    property string icon: "search"
    property color iconColor: Colors.fgSurfaceVariant
    // "… suchen…" mit Auslassungspunkten, schon uebersetzt
    property string placeholder: ""
    property alias text: field.text
    // Das Feld selbst (activeFocus, cursorPosition, selectAll() …)
    readonly property alias input: field
    // Links/Rechts als Signale statt Textcursor (Wallpaper, Theme, Wallhaven)
    property bool arrowsNavigate: false
    // Linie darunter (1 px alpha(outline, 0.35))
    property bool showLine: true

    // Rechter Bereich: Kinder landen in einer Reihe am rechten Rand
    default property alias trailing: trailingRow.data
    readonly property alias trailingWidth: trailingRow.width

    signal escapePressed()
    // Enter/Return; `modifiers` z. B. fuer Shift+Enter
    signal submitted(int modifiers)
    signal upPressed(int modifiers)
    signal downPressed(int modifiers)
    // nur mit arrowsNavigate
    signal leftPressed(int modifiers)
    signal rightPressed(int modifiers)
    signal tabPressed()
    signal backtabPressed()
    // Jede Taste zuerst hierhin; event.accepted = true haelt sie vom Feld fern
    signal keyPressed(var event)

    implicitHeight: 50 + (row.showLine ? 1 : 0)

    Item {
        id: bar

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: 50

        Text {
            id: glyph

            anchors {
                left: parent.left
                leftMargin: 16
                verticalCenter: parent.verticalCenter
            }
            text: row.icon
            color: row.iconColor
            font.family: "Material Symbols Outlined"
            font.pixelSize: 19
        }

        TextInput {
            id: field

            anchors {
                left: glyph.right
                leftMargin: 12
                right: trailingRow.left
                rightMargin: trailingRow.width > 0 ? 12 : 6
                verticalCenter: parent.verticalCenter
            }
            focus: true
            color: Colors.fgSurface
            font.family: Config.font
            font.pixelSize: 14
            selectionColor: Colors.alpha(Colors.primary, 0.35)
            selectedTextColor: Colors.fgSurface
            clip: true

            Keys.onPressed: event => {
                row.keyPressed(event);
                if (event.accepted)
                    return;
                const mods = event.modifiers;
                switch (event.key) {
                case Qt.Key_Escape:
                    row.escapePressed();
                    break;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    row.submitted(mods);
                    break;
                case Qt.Key_Up:
                    row.upPressed(mods);
                    break;
                case Qt.Key_Down:
                    row.downPressed(mods);
                    break;
                case Qt.Key_Tab:
                    row.tabPressed();
                    break;
                case Qt.Key_Backtab:
                    row.backtabPressed();
                    break;
                case Qt.Key_Left:
                    if (!row.arrowsNavigate)
                        return;
                    row.leftPressed(mods);
                    break;
                case Qt.Key_Right:
                    if (!row.arrowsNavigate)
                        return;
                    row.rightPressed(mods);
                    break;
                default:
                    return;
                }
                event.accepted = true;
            }

            Text {
                anchors.fill: parent
                visible: field.text === ""
                text: row.placeholder
                color: Colors.alpha(Colors.fgSurfaceVariant, 0.7)
                font: field.font
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
        }

        Row {
            id: trailingRow

            anchors {
                right: parent.right
                rightMargin: 10
                verticalCenter: parent.verticalCenter
            }
            spacing: 4
        }
    }

    Rectangle {
        anchors {
            top: bar.bottom
            left: parent.left
            right: parent.right
        }
        height: 1
        visible: row.showLine
        color: Colors.alpha(Colors.outline, 0.35)
    }
}
