pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Boot-Animation (Plymouth) ueber den Befehl `boot-splash`. Den gibt es nur
// auf NixOS mit dem passenden Systemmodul; fehlt er, bleibt `look` leer und
// die Zeile in den Einstellungen weg.
Singleton {
    id: root

    property string look: ""

    // Fragt ueber Polkit nach dem Passwort
    function set(look: string): void {
        if (look !== root.look && !writer.running)
            writer.exec(["boot-splash", look]);
    }

    Process {
        id: reader

        running: true
        command: ["sh", "-c", "boot-splash 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: root.look = text.trim()
        }
    }

    Process {
        id: writer

        // Abgebrochen oder nicht: danach gilt, was wirklich gesetzt ist
        onExited: reader.running = true
    }
}
