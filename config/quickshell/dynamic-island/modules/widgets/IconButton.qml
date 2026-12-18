import QtQuick

import qs

// Runder Symbolknopf (docs/menu-style.md 3.5): 30 px in Kopf-, Such- und
// Listenzeilen, 34 px in Kacheln der Steuerung, Symbol 18 px.
//
//     IconButton { icon: "settings"; onClicked: … }
//
// Farbe fgSurfaceVariant, aktiv primary, gefaehrlich error, Hover
// alpha(fgSurface, 0.1). Kein Tooltip (schon gar nicht mit Tastenbuchstabe).
// Der Klick greift exklusiv (ReleaseWithinBounds): die Flaeche darunter
// (Kachel, Zeile) schaltet nicht mit.
Item {
    id: button

    // Material-Symbols-Name
    property string icon: ""
    // 30 | 34
    property int size: 30
    property real iconSize: 18
    // Zustand an (angeheftet, Filter an …): Symbol primary
    property bool active: false
    // Gefaehrliche Aktion: Symbol error, Hover mit error-Ton
    property bool danger: false
    // Scharf gestellt (zweiter Klick bestaetigt, z. B. "Verlauf leeren?")
    property bool armed: false
    // Gefuelltes Symbol (gewaehlter Zustand)
    property bool filled: false
    // false = unsichtbar, der Platz bleibt (Knoepfe nur an der markierten
    // oder ueberfahrenen Zeile, ohne dass der Nachbar wegrutscht)
    property bool shown: true
    // Etwas liegt darueber (Kachel-Menue): kein Klick, keine Dimmung
    property bool blocked: false
    // Suche laeuft: das Symbol dreht sich
    property bool spinning: false

    // Farben; auf farbigen Flaechen (Kachel an) vom Verwender ueberschreibbar
    property color iconColor: button.armed || button.danger && hover.hovered ? Colors.error
                            : button.active ? Colors.primary
                            : Colors.fgSurfaceVariant
    property color baseColor: button.armed ? Colors.alpha(Colors.error, 0.22) : "transparent"
    property color hoverColor: button.armed ? Colors.alpha(Colors.error, 0.32)
                             : Colors.alpha(button.danger ? Colors.error : Colors.fgSurface, 0.1)

    readonly property bool hovered: hover.hovered

    signal clicked()

    implicitWidth: button.size
    implicitHeight: button.size
    // Nur Deckkraft, nicht `visible`: ein Row liesse den Platz sonst fallen
    opacity: !button.shown ? 0 : button.enabled ? 1 : 0.4

    Behavior on opacity {
        NumberAnimation { duration: Appearance.fadeDuration }
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: hover.hovered && !button.blocked ? button.hoverColor : button.baseColor

        Behavior on color {
            ColorAnimation { duration: Appearance.fadeDuration }
        }
    }

    Text {
        id: glyph

        anchors.centerIn: parent
        text: button.icon
        color: button.iconColor
        font.family: "Material Symbols Outlined"
        font.pixelSize: button.iconSize
        font.variableAxes: ({ FILL: button.filled ? 1 : 0 })
        transformOrigin: Item.Center

        RotationAnimator {
            target: glyph
            running: button.spinning && glyph.visible
            from: 0
            to: 360
            duration: 900
            loops: Animation.Infinite
            onRunningChanged: if (!running) glyph.rotation = 0
        }
    }

    HoverHandler {
        id: hover

        enabled: button.shown && !button.blocked
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        enabled: button.shown && !button.blocked
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: button.clicked()
    }
}
