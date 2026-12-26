pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Warteschlange der SSH-Abfragen (SSH_ASKPASS -> scripts/ssh-askpass). Wann
// welche in der Notch steht, entscheidet Auth, dort kommt polkit dazu.
//
// Der Socket liegt in XDG_RUNTIME_DIR (0700), die Antwort geht nur ueber die
// Verbindung zurueck, aus der die Frage kam. Grenze: eine zweite Shell mit
// demselben XDG_RUNTIME_DIR uebernimmt den Socket und nimmt ihn beim Beenden
// mit; bis die erste neu laedt, fragt dann zenity.
Singleton {
    id: root

    // Offene Anfragen (AskRequest), aelteste zuerst
    property var queue: []
    // Zuletzt beantwortete Fragen als "aufrufer prompt": ssh stellt nach einer
    // falschen Antwort genau dieselbe noch einmal
    property var answered: []

    signal answerSent(request: var)

    function key(request: var): string {
        return request.caller + " " + request.prompt;
    }

    function add(request: var): void {
        // ssh-agent lebt lange und fragt nach der PIN auch ohne Fehler wieder
        request.retry = request.kind === "secret"
            && (request.prompt.startsWith("Bad passphrase")
                || (request.program !== "ssh-agent" && answered.includes(key(request))));
        queue = [...queue, request];
    }

    function replied(request: var, sent: bool): void {
        if (sent) {
            answered = [...answered, key(request)].slice(-20);
            answerSent(request);
        }
        remove(request);
    }

    function remove(request: var): void {
        if (queue.includes(request))
            queue = queue.filter(r => r !== request);
    }

    SocketServer {
        active: true
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/dynamic-island-askpass.sock"
        handler: AskRequest {}
    }
}
