//@ pragma UseQApplication
import QtQuick
import QtQuick.Window
import Quickshell
import qs
import qs.modules.launcher
import qs.modules.bar.components.notch
import qs.modules.services.calendar
import "modules/services/calendar/eventlogic.js" as L

// Notch offscreen: STATE = collapsed | overview | <LauncherState-Modus>
// | plugin:<id> (Notch-Ansicht eines Plugins) | wallpaper:<id> (Sektion der Wallpaper-Auswahl)
// | calendar:<n> (Kalenderseite mit heute + n Tagen gewaehlt, wie ein Klick in der Uebersicht)
// | reminder (Erinnerungskarte zum FakeCalendar-Termin "Paket abholen", nur mit CAL=1)
// CAL=1|empty|offline|auth|later: FakeCalendar.qml als Kalender-Quelle an Events anmelden
ShellRoot {
    id: shell

    property var calendar: null

    Component.onCompleted: {
        if ((Quickshell.env("CAL") ?? "") !== "") {
            const c = Qt.createComponent("FakeCalendar.qml");
            if (c.status !== Component.Ready)
                console.warn("FakeCalendar:", c.errorString());
            shell.calendar = c.createObject(shell);
            Events.register(shell.calendar);
        }
    }

    Window {
        id: win
        visible: true
        width: Number(Quickshell.env("W") || 900)
        height: Number(Quickshell.env("H") || 520)
        color: "#3a4250"

        Item {
            id: row
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: 40

            Notch {
                id: notch
                cardRadius: Appearance.radius
            }
        }
    }
    Timer {
        interval: 1500; running: true
        onTriggered: {
            const s = Quickshell.env("STATE") || "collapsed";
            if (s === "overview") notch.expanded = true;
            else if (s === "reminder") {
                const ev = Events.upcoming.find(e => e.id === "bald");
                if (ev)
                    notch.showReminder(ev, L.subline(ev, Date.now(), Events.lx));
                else
                    console.warn("reminder: kein Termin (CAL=1?)");
            }
            else if (s.startsWith("calendar:"))
                LauncherState.showCalendar(null, L.addDays(L.dayKey(new Date()), Number(s.slice(9))));
            else if (s.startsWith("plugin:")) LauncherState.showPluginView(null, s.slice(7));
            else if (s.startsWith("wallpaper:")) LauncherState.showWallpaperSection(null, s.slice(10));
            else if (s !== "collapsed" && !s.startsWith("auth")) LauncherState.showMode(null, s);
        }
    }
    Timer {
        interval: Number(Quickshell.env("DELAY") || 5000); running: true
        onTriggered: win.contentItem.grabToImage(r => { r.saveToFile(Quickshell.env("OUT")); Quickshell.execDetached(["pkill","-x","qs"]); })
    }
}
