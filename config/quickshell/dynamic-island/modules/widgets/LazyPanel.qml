pragma ComponentBehavior: Bound
import QtQuick

// Ansicht der Notch, die erst beim Oeffnen gebaut wird (Launcher, Power,
// Untermenues, ...). Frueher lebten alle Ansichten dauerhaft – je Monitor –
// und wurden nur unsichtbar geschaltet: der Launcher durchsuchte schon beim
// Start alle Programme, das Steuerungs-Untermenue trug eine zweite komplette
// Settings-Karte samt Pollern.
//
//     LazyPanel {
//         id: launcher
//         open: notch.appsOpen
//         sourceComponent: LauncherPanel { topOffset: notch.launcherTop; active: true }
//     }
//
// Die Ansicht entsteht mit `active` bereits true – Startarbeit (Fokus,
// Suchfeld leeren) gehoert deshalb auch in ihr Component.onCompleted.
// Nur die Breite wird vorgegeben: die Hoehe bestimmt die Ansicht selbst.
Loader {
    id: root

    property bool open: false
    // Nach dem Schliessen noch so viele ms warmhalten (0 = sofort entladen).
    // Fuer haeufig geoeffnete Ansichten (Launcher, Untermenues): sofortiges
    // Wieder-Oeffnen/Blaettern ohne dauerhaften Speicherverbrauch im Leerlauf.
    property int keepAlive: 0

    readonly property real outerWidth: root.item?.outerWidth ?? 0
    readonly property real outerHeight: root.item?.outerHeight ?? 0

    property bool keeping: false

    // keeping bereits beim Oeffnen setzen: beim Schliessen wird die active-
    // Bindung sonst moeglicherweise vor onOpenChanged neu ausgewertet und
    // entlaedt das Panel sofort statt es warmzuhalten.
    Component.onCompleted: if (root.open && root.keepAlive > 0) root.keeping = true

    onOpenChanged: {
        if (root.open) {
            keepTimer.stop();
            if (root.keepAlive > 0)
                root.keeping = true;
        } else if (root.keeping) {
            keepTimer.restart();
        }
    }

    Timer {
        id: keepTimer

        interval: root.keepAlive
        onTriggered: root.keeping = false
    }

    width: parent?.width ?? 0
    active: root.open || root.keeping
    visible: root.open
    opacity: root.open ? 1 : 0

    Fade on opacity {}
}
