pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Zustand des Einstellungs-Fensters. Eigener Singleton aus demselben Grund
// wie bei LauncherState: der Knopf sitzt in der Leiste, das Fenster ist ein
// anderes – die beiden sehen sich sonst nicht.
Singleton {
    id: root

    property bool open: false
    property ShellScreen screen: null

    // Zuletzt gewaehlte Groesse der Karte (das Fenster laesst sich ziehen,
    // SettingsWindow.qml). Liegt hier statt im Fenster, weil das bei jedem
    // Schliessen verworfen wird – und muss schon gelesen sein, bevor es
    // beim Oeffnen seine Anfangsgroesse nimmt.
    readonly property size defaultSize: Qt.size(880, 640)
    // Schmal genug, dass die Leiste zur Symbolspalte wird (SettingsCard.compact)
    readonly property size minimumSize: Qt.size(520, 520)
    property size cardSize: root.defaultSize

    function rememberSize(size: size): void {
        const w = Math.round(Math.max(root.minimumSize.width, size.width));
        const h = Math.round(Math.max(root.minimumSize.height, size.height));
        if (w === root.cardSize.width && h === root.cardSize.height)
            return;
        root.cardSize = Qt.size(w, h);
        sizeFile.setText(JSON.stringify({ width: w, height: h }) + "\n");
    }

    FileView {
        id: sizeFile

        path: Quickshell.env("HOME") + "/.local/state/dynamic-island/settings-size.json"
        printErrors: false
        blockLoading: true
        onLoaded: {
            try {
                const s = JSON.parse(text());
                if (s.width > 0 && s.height > 0)
                    root.cardSize = Qt.size(Math.max(root.minimumSize.width, s.width),
                                            Math.max(root.minimumSize.height, s.height));
            } catch (e) {}
        }
    }

    // Das eigene Fenster (Titel aus SettingsWindow.qml / rice.lua)
    function settingsToplevel(): var {
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject ?? {};
            const title = (t.title ?? "") || (o.title ?? "");
            if (title === "dynamic-island-settings")
                return t;
        }
        return null;
    }

    function addressOf(t: var): string {
        const a = t?.lastIpcObject?.address ?? "";
        if (a !== "")
            return a;
        const raw = t?.address ?? "";
        return raw.startsWith("0x") ? raw : `0x${raw}`;
    }

    // Fokussiert das offene Fenster, auch wenn es auf einem anderen
    // Workspace liegt (Deep-Links/Show sollen sichtbar wirken)
    function focusWindow(): bool {
        const t = root.settingsToplevel();
        if (!t)
            return false;
        const addr = root.addressOf(t);
        if (addr === "" || addr === "0x")
            return false;
        Hyprland.dispatch(Hyprland.usingLua
            ? `hl.dsp.focus({ window = "address:${addr}" })`
            : `focuswindow address:${addr}`);
        return true;
    }

    // Groesse des eigenen Fensters setzen: Quickshell gibt die Groesse eines
    // bereits sichtbaren FloatingWindow nicht per width/height an den
    // Compositor weiter, deshalb ueber Hyprland (Adresse, nicht Fokus)
    function centerWindow(): void {
        const t = root.settingsToplevel();
        if (!t)
            return;
        if (Hyprland.usingLua) {
            const addr = root.addressOf(t);
            if (addr === "" || addr === "0x")
                return;
            Hyprland.dispatch(`hl.dsp.window.center({ window = "address:${addr}" })`);
        } else {
            root.focusWindow();
            Hyprland.dispatch("centerwindow");
        }
    }

    function resizeWindow(w: int, h: int): void {
        const t = root.settingsToplevel();
        if (!t)
            return;
        const rw = Math.max(1, Math.round(w));
        const rh = Math.max(1, Math.round(h));
        if (Hyprland.usingLua) {
            const addr = root.addressOf(t);
            if (addr === "" || addr === "0x")
                return;
            Hyprland.dispatch(`hl.dsp.window.resize({ x = ${rw}, y = ${rh}, window = "address:${addr}" })`);
        } else {
            if (!root.focusWindow())
                return;
            Hyprland.dispatch(`resizeactive exact ${rw} ${rh}`);
        }
    }

    // Liegt das Fenster sichtbar auf dem aktiven Workspace des fokussierten
    // Monitors? Nur dann schliesst toggle es, sonst holt es es nach vorn.
    function visibleOnActive(): bool {
        const t = root.settingsToplevel();
        if (!t)
            return false;
        const o = t.lastIpcObject ?? {};
        if (o.hidden === true || o.mapped === false)
            return false;
        const ws = t.workspace ?? o.workspace ?? null;
        const active = Hyprland.focusedMonitor?.activeWorkspace ?? null;
        if (!ws || !active)
            return false;
        return ws.name === active.name || (ws.id !== undefined && ws.id === active.id);
    }

    function show(target: ShellScreen): void {
        if (root.open) {
            root.focusWindow();
            return;
        }
        root.screen = target;
        root.open = true;
    }

    function close(): void {
        root.open = false;
        root.clearPageHeader();
    }

    // Kopf der Karte fuer Seiten mit eigener Navigation (Bibliothek: Ordner).
    // pageTitleOverride ersetzt den Seitentitel (leer = normaler Titel),
    // pageBack ist eine Funktion fuer den Zurueck-Knopf (eine Ebene hoch;
    // null = normales Zurueck). Die Seite setzt beide und raeumt sie beim
    // Verlassen ab; SettingsCard.select() und close() raeumen sicherheitshalber mit.
    property string pageTitleOverride: ""
    property var pageBack: null

    function clearPageHeader(): void {
        root.pageTitleOverride = "";
        root.pageBack = null;
    }

    function toggle(target: ShellScreen): void {
        if (!root.open) {
            root.show(target);
            return;
        }
        if (root.visibleOnActive())
            root.close();
        else if (!root.focusWindow())
            root.close();
    }

    function focusedScreen(): ShellScreen {
        const name = Hyprland.focusedMonitor?.name ?? "";
        return Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0] ?? null;
    }

    function toggleOnFocused(): void {
        root.toggle(root.focusedScreen());
    }

    // Sprung zu einer Gruppe oder Seite der Karte, mit Argumenten fuer die
    // Seite ("@page:terminal/looks" mit { look: "miku" }; auch "@wallpapers",
    // "@plugins" oder eine Gruppe wie "bar" gehen). Oeffnet das Fenster auf
    // dem fokussierten Bildschirm. Die Karte entsteht erst mit dem Fenster
    // und holt sich den Wunsch beim Entstehen (takeRequest) – ist sie schon
    // offen, reagiert sie auf die Aenderung von `request`.
    property var request: null

    function openPage(section: string, args: var): void {
        root.request = { section, args: args ?? {}, serial: (root.request?.serial ?? 0) + 1 };
        root.show(root.focusedScreen());
    }

    function takeRequest(): var {
        const r = root.request;
        root.request = null;
        return r;
    }

    // Ein Editor (z. B. das VpnEditor-Formular) bittet die offene Karte, den
    // Abschnitt sichtbar zu machen; bottom = bis zum unteren Ende der Gruppe.
    property string revealSection: ""
    property string revealGroup: ""
    property bool revealBottom: false
    property int revealSerial: 0

    function reveal(section: string, group: string, bottom: bool): void {
        root.revealSection = section;
        root.revealGroup = group;
        root.revealBottom = bottom;
        root.revealSerial++;
    }

    // Erreichbar ueber:  qs -c dynamic-island ipc call settings toggle
    IpcHandler {
        target: "settings"

        function toggle(): void {
            root.toggleOnFocused();
        }

        function open(): void {
            root.show(root.focusedScreen());
        }

        function close(): void {
            root.close();
        }

        // qs -c dynamic-island ipc call settings page "@page:terminal/looks"
        function page(section: string): void {
            root.openPage(section, {});
        }
    }
}
