pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Polkit

Singleton {
    id: root

    readonly property bool active: agent.isActive || ask !== null
    readonly property bool registered: agent.isRegistered
    readonly property var flow: ask ?? agent.flow
    property ShellScreen screen: null

    // Gezeigte SSH-Abfrage (AskRequest) oder null. Polkit und SSH kommen
    // nacheinander dran: wer steht, bleibt bis zur Antwort. Nur ein Hinweis
    // (notice) macht Platz und kommt danach wieder.
    property var ask: null

    function focusedScreen(): ShellScreen {
        const name = Hyprland.focusedMonitor?.name ?? "";
        return Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0] ?? null;
    }

    function update(): void {
        const queue = Askpass.queue;
        if (settle.running) {
            // Falsche Passphrase: die neue Frage loest die alte direkt ab
            const again = queue.find(r => r.retry && r.caller === ask.caller);
            if (!again)
                return;
            settle.stop();
            ask = again;
            return;
        }
        if (ask?.open && ask.kind !== "notice")
            return;
        const next = agent.isActive ? null : queue.find(r => r.kind !== "notice") ?? queue[0] ?? null;
        if (next && !ask)
            screen = focusedScreen();
        ask = next;
        if (!active)
            screen = null;
    }

    PolkitAgent {
        id: agent

        onAuthenticationRequestStarted: if (!root.ask) root.screen = root.focusedScreen()
        onIsActiveChanged: root.update()
    }

    Connections {
        target: Askpass

        function onQueueChanged(): void {
            root.update();
        }

        // Kurz stehen lassen (Punkte als Welle): ob die Passphrase stimmt,
        // zeigt sich erst daran, dass ssh nicht noch einmal fragt
        function onAnswerSent(request: var): void {
            if (request === root.ask && request.kind === "secret")
                settle.restart();
        }
    }

    Timer {
        id: settle

        interval: 500
        onTriggered: root.update()
    }
}
