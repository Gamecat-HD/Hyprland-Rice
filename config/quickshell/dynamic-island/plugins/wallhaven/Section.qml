pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

import qs
import qs.modules.services.config
import qs.modules.widgets

// Sektion des Plugins in der Wallpaper-Auswahl (Manifest panels.wallpaper):
// eigene Suchzeile und darunter das Treffer-Karussell (WallhavenList).
// Entsteht beim Aufklappen und wird beim Zuklappen wieder zerstoert – Suchtext
// und Treffer liegen im Dienst (plugin.main, Main.qml).
//
// Vertrag mit dem Panel (plugins/README.md, "Sektionen"): `plugin` und
// `host` kommen beim Laden; host.focused sagt, ob die Tastatur hier ist,
// zurueck gehen takeFocus/leaveFocus/toggle/close/cycleStyle.
//
// Tasten im Suchfeld:
//   Esc               Auswahl schliessen
//   Links/Rechts, Tab blaettern
//   Hoch/Runter       zurueck in die lokale Reihe
//   Enter             herunterladen + setzen; Shift+Enter nur herunterladen
//   Strg+W            Sektion zu (bzw. naechste)
Item {
    id: section

    required property var plugin
    required property var host

    readonly property var wh: section.plugin.main
    readonly property bool focused: section.host.focused

    implicitHeight: whRow.height + whWrapper.implicitHeight

    // Die Tastatur kommt (auch gleich beim Erzeugen): ins Suchfeld, und die
    // Vorschau der markierten Kachel nachholen. forceActiveFocus greift nur
    // bei sichtbarem Feld – beim Aufklappen blendet das Panel die Sektion
    // aber erst ein (opacity 0 -> visible false), deshalb notfalls warten,
    // bis das Feld sichtbar ist
    property bool wantFocus: false

    function focusIn(): void {
        section.wantFocus = true;
        section.applyFocus();
        whList.item?.previewNow();
    }

    function applyFocus(): void {
        if (section.wantFocus && whRow.visible) {
            section.wantFocus = false;
            whRow.forceActiveFocus();
        }
    }

    onFocusedChanged: {
        if (section.focused)
            section.focusIn();
        else
            section.wantFocus = false;
    }

    Component.onCompleted: {
        // Der letzte Suchtext bleibt stehen – ohne neue Anfrage, der Dienst
        // kennt ihn schon (die Tipp-Pause darf davon nicht anspringen)
        whRow.text = section.wh.query;
        searchDelay.stop();
        section.wh.refresh();
        if (section.focused)
            section.focusIn();
    }

    // Enter: steht eine Suche noch aus (Tipp-Pause), erst die; sonst den
    // markierten Treffer uebernehmen
    function apply(set: bool): void {
        if (searchDelay.running) {
            searchDelay.stop();
            section.wh.search(whRow.text, false);
        } else {
            whList.item?.apply(set);
        }
    }

    // Kurzer Stand rechts neben dem Suchfeld; die leeren Zustaende
    // (Suche, keine Treffer, Fehler) stehen gross im Karussellbereich
    readonly property string status: {
        if (section.wh.downloading)
            return I18n.tr("lädt herunter…");
        if (section.wh.prefetching)
            return I18n.tr("HQ-Vorschau lädt…");
        if (section.wh.error !== "" && section.wh.items.count > 0)
            return section.wh.error;
        return section.wh.searching && section.wh.items.count > 0 ? I18n.tr("lädt…") : "";
    }

    SearchRow {
        id: whRow

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        icon: "travel_explore"
        placeholder: I18n.tr("Wallhaven suchen…")
        arrowsNavigate: true

        // Tipp-Pause statt jeder Taste: die API erlaubt 45 Anfragen pro Minute
        onTextChanged: searchDelay.restart()
        // `visible` ist die wirksame Sichtbarkeit (samt Eltern)
        onVisibleChanged: section.applyFocus()

        onEscapePressed: section.host.close()
        onSubmitted: modifiers => section.apply(!(modifiers & Qt.ShiftModifier))
        onLeftPressed: whList.item?.moveBy(-1)
        onRightPressed: whList.item?.moveBy(1)
        onUpPressed: section.host.leaveFocus()
        onDownPressed: section.host.leaveFocus()
        onTabPressed: whList.item?.moveBy(1)
        onKeyPressed: event => {
            if (event.key === Qt.Key_W && (event.modifiers & Qt.ControlModifier)) {
                section.host.toggle();
                event.accepted = true;
            }
        }

        // Kurzer Stand rechts neben dem Suchfeld; die leeren Zustaende
        // (Suche, keine Treffer, Fehler) stehen gross im Karussellbereich
        Text {
            id: whStatus

            visible: text !== ""
            text: section.status
            font.family: Config.font
            font.pixelSize: 11
            color: section.wh.error !== "" ? Colors.error : Colors.fgSurfaceVariant
        }
    }

    Timer {
        id: searchDelay

        interval: 500
        onTriggered: section.wh.search(whRow.text, false)
    }

    Item {
        id: whWrapper

        anchors {
            top: whRow.bottom
            left: parent.left
            right: parent.right
        }
        implicitHeight: section.host.listHeight

        // Treffer-Karussell (WallhavenList.qml), gleiche Vignette wie die
        // lokale Reihe. Per Loader statt als Typ: Plugin-Dateien sehen sich
        // untereinander nicht als Typen (qs:-Schema ohne Verzeichnis-Import),
        // deshalb ueber den Pfad – Anfangswerte beim Laden, die Bindungen
        // danach.
        Loader {
            id: whList

            anchors.fill: parent
            anchors.margins: 6

            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: whEdgeMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }

            Component.onCompleted: whList.setSource(section.plugin.url("WallhavenList.qml"), {
                wh: section.wh,
                imageWidth: section.host.imageWidth,
                focused: section.focused
            })
            onLoaded: {
                whList.item.imageWidth = Qt.binding(() => section.host.imageWidth);
                whList.item.focused = Qt.binding(() => section.focused);
                whList.item.activated.connect(section.host.takeFocus);
                whList.item.wheeled.connect(section.host.takeFocus);
            }
            onStatusChanged: if (whList.status === Loader.Error) section.plugin.log("WallhavenList.qml laedt nicht")
        }

        EdgeMask {
            id: whEdgeMask

            anchors.fill: whList
            fade: 200
        }

        // Leere Zustaende mitten im Karussellbereich
        Column {
            anchors.centerIn: parent
            spacing: 4
            // Vor der ersten Suche bleibt die Flaeche leer
            visible: section.wh.items.count === 0 && (section.wh.searching || section.wh.error !== "" || section.wh.answered)

            Text {
                id: emptyIcon

                anchors.horizontalCenter: parent.horizontalCenter
                text: section.wh.searching ? "progress_activity"
                    : section.wh.error !== "" ? "cloud_off"
                    : section.wh.answered ? "search_off" : "travel_explore"
                font.family: "Material Symbols Outlined"
                font.pixelSize: 26
                color: section.wh.error !== "" ? Colors.error : Colors.fgSurfaceVariant

                RotationAnimation on rotation {
                    running: section.wh.searching && section.wh.items.count === 0
                    loops: Animation.Infinite
                    from: 0
                    to: 360
                    duration: 900
                    onStopped: emptyIcon.rotation = 0
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: section.wh.searching ? I18n.tr("Suche auf wallhaven.cc…")
                    : section.wh.error !== "" ? section.wh.error
                    : I18n.tr("Keine Treffer")
                font.family: Config.font
                font.pixelSize: 12
                color: section.wh.error !== "" ? Colors.error : Colors.fgSurfaceVariant
            }
        }
    }
}
