pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.modules.services.theme

import qs
import qs.modules.bar.components.notch
import qs.modules.services.config
import qs.modules.widgets

// Theme-Auswahl der Notch: eigenes Suchfeld und darunter das Farb-Karussell.
//
// Aufbau wie WallpaperPanel.qml – dritte Ansicht derselben Karte, gesteuert
// ueber LauncherState.mode. Anders als die Wallpaper-Auswahl hat sie keinen
// eigenen Knopf in der Leiste: erreichbar ist sie ueber `>theme` im Launcher.
Item {
    id: panel

    // ---- Schnittstelle zur Notch ----
    property real topOffset: 0
    property real cardRadius: 18
    property real inset: 2
    property bool active: false

    readonly property real outerWidth: implicitWidth + inset * 2
    readonly property real outerHeight: implicitHeight + inset
    // Die Hoehe steht fest, Reserve und Ist sind dasselbe (siehe WallpaperPanel)
    readonly property alias maxOuterHeight: panel.outerHeight

    // Feste Hoehe des Kachelbereichs – das Karussell steckt in einem Loader
    // und ist im geschlossenen Zustand gar nicht da.
    readonly property real listHeight: 173
    readonly property real cardWidth: 170
    readonly property real cardHeight: 110

    implicitWidth: 1000
    implicitHeight: searchRow.height + listWrapper.height

    anchors {
        left: parent.left
        right: parent.right
        leftMargin: panel.inset
        rightMargin: panel.inset
    }
    y: panel.topOffset

    // Per LazyPanel entsteht die Ansicht bereits aktiv – dann gibt es kein
    // Wechsel-Signal, die Startarbeit (Fokus, Suchfeld) wird nachgeholt
    Component.onCompleted: if (panel.active) Qt.callLater(panel.activeChanged)

    onActiveChanged: {
        if (active) {
            searchRow.text = "";
            searchRow.forceActiveFocus();
        }
    }

    // ---- Suchzeile ----
    SearchRow {
        id: searchRow

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        icon: "palette"
        placeholder: I18n.tr("Theme suchen…")
        arrowsNavigate: true

        onEscapePressed: LauncherState.close()
        onSubmitted: themes.item?.apply()
        // Die Pfeile blaettern im Karussell statt den Textcursor zu bewegen
        onLeftPressed: themes.item?.moveBy(-1)
        onRightPressed: themes.item?.moveBy(1)
        onUpPressed: themes.item?.moveBy(-1)
        onDownPressed: themes.item?.moveBy(1)
        onTabPressed: themes.item?.moveBy(1)
    }

    // ---- Karussell ----
    Item {
        id: listWrapper

        anchors {
            top: searchRow.bottom
            left: parent.left
            right: parent.right
        }
        height: panel.listHeight

        Loader {
            id: themes

            anchors.fill: parent
            anchors.margins: 6
            active: panel.active

            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: edgeMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }

            sourceComponent: ThemeList {
                cardWidth: panel.cardWidth
                cardHeight: panel.cardHeight
                query: searchRow.text
                onApplied: LauncherState.close()
            }
        }

        // Vignette nach aussen: die Reihe blendet zu den Kartenraendern hin aus
        // (Maske auf dem Inhalt, siehe EdgeMask – eine Flaeche in der
        // Theme-Farbe darueber stand auf der schwarzen Notch als grauer Balken)
        EdgeMask {
            id: edgeMask

            anchors.fill: themes
            fade: 200
        }

        // Leerzustand: keine Treffer oder (noch) keine Schemata
        Text {
            anchors.centerIn: parent
            width: parent.width - 32
            visible: themes.item !== null && !Themes.loading && themes.item.entries.length === 0
            text: searchRow.text.trim() !== "" ? I18n.tr("Keine Treffer")
                : I18n.tr("Keine Themes gefunden")
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 12
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }
    }
}
