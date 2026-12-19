pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

import qs
import qs.modules.services.calendar
import qs.modules.services.notifications
import qs.modules.services.plugins
import qs.modules.services.system
import "../../modules/services/calendar/eventlogic.js" as L

// Dienst des Plugins `google-calendar`: haelt den Dauerprozess gcal.py am
// Laufen, gleicht nach Zeitplan ab und meldet sich als Quelle bei Events an.
// Protokoll des Helfers: Kopf von gcal.py und README.md.
//
// Fuer Events (Quelle, siehe Events.qml): state, error, updated, calendars,
// events, from, to, months, lead, reminders, firedPath, need(), refresh(),
// saveFired().
// Fuer die Einstellungsseite: account, clientError, loginRunning,
// waitingUrl, pickClient(), login(), cancelLogin(), logout(), syncNow(),
// setShown(), setLead(), setReminders(); request() fuer weitere Befehle.
//
// Kalender-Kennungen, Titel und Orte gehen nur ueber stdin an den Helfer,
// nie in eine Befehlszeile und nie ins Log.
Scope {
    id: root

    required property var plugin

    readonly property string script: root.plugin.dir + "/gcal.py"

    // ---- Quelle fuer Events -------------------------------------------------

    // Stand laut Helfer: "setup" | "signedout" | "ok" | "auth"
    property string helperState: "setup"
    // "setup" | "signedout" | "waiting" | "ok" | "auth"
    readonly property string state: root.loginRunning ? "waiting" : root.helperState
    // "" | "network" | "api" | "auth" (letzter Abgleich)
    property string error: ""
    // Zeitpunkt des letzten erfolgreichen Abgleichs (ms), 0 = nie
    property real updated: 0
    property var calendars: []
    property var events: []
    // Grundfenster (Tage, to exklusiv)
    property string from: ""
    property string to: ""
    // Nachgeladene Monate: { "JJJJ-MM": { events, fetched } } (fetched in ms)
    property var months: ({})

    // Nur diese zwei Werte stehen in plugins.json. plugin.settings kennt nur
    // Schluessel aus dem Manifest (das keine `settings` hat), deshalb direkt
    // aus dem Zustand von Plugins gelesen; geschrieben wird mit plugin.set.
    readonly property var stored: Plugins.state.settings?.[root.plugin.id] ?? ({})
    readonly property bool reminders: root.stored.reminders ?? true
    readonly property string lead: root.stored.lead ?? "google"
    readonly property string firedPath: root.plugin.statePath("fired.json")

    // fired.json schreibt der Helfer (0600, abgemeldet gar nicht); Events
    // liest sie selbst
    function saveFired(fired: var): void {
        root.request("fired", { fired: fired }, res => {
            if (!res?.ok)
                root.plugin.log("fired.json nicht geschrieben");
        });
    }

    // ---- Fuer die Einstellungsseite -----------------------------------------

    property string account: ""
    // "" | "invalid" (gewaehlte Datei ist keine Desktop-Client-Datei)
    property string clientError: ""
    readonly property bool loginRunning: loginProc.running
    property string waitingUrl: ""

    // ---- Auftraege an den Dauerprozess --------------------------------------

    property int nextId: 1
    // id -> Rueckruf (oder null)
    property var pending: ({})
    // Plugin laeuft noch (nach onDisable/Zerstoerung kein Neustart mehr)
    property bool alive: true

    function request(cmd: string, fields: var, done: var): void {
        if (!serve.running) {
            root.finish(done, { ok: false, error: "api" });
            return;
        }
        const id = root.nextId++;
        root.pending[id] = done ?? null;
        serve.write(JSON.stringify(Object.assign({}, fields ?? {}, { id: id, cmd: cmd })) + "\n");
    }

    function finish(done: var, res: var): void {
        if (typeof done !== "function")
            return;
        try {
            done(res);
        } catch (e) {
            root.plugin.log(`Rueckruf: ${e}`);
        }
    }

    function answer(line: string): void {
        let res;
        try {
            res = JSON.parse(line);
        } catch (e) {
            root.plugin.log("gcal.py: Antwort ist kein JSON");
            return;
        }
        const id = res?.id;
        if (id === null || id === undefined || !(id in root.pending))
            return;
        const done = root.pending[id];
        delete root.pending[id];
        root.finish(done, res);
    }

    // Offene Auftraege gelten als fehlgeschlagen; ein Schreibauftrag wird
    // nicht wiederholt
    function failPending(): void {
        const open = root.pending;
        root.pending = {};
        for (const id in open)
            root.finish(open[id], { ok: false, error: "api" });
    }

    Process {
        id: serve

        command: ["python3", "-I", root.plugin.dir + "/gcal.py", "serve"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.answer(line)
        }
        // Der Helfer schreibt nur Fehlernamen und Statuscodes, nie Inhalte
        stderr: SplitParser {
            onRead: line => root.plugin.log(line)
        }
        onStarted: root.request("status", {}, res => root.applyStatus(res))
        onExited: (code, status) => {
            root.failPending();
            root.syncing = false;
            root.forceQueued = false;
            root.loadingMonths = {};
            if (!root.alive)
                return;
            root.plugin.log(`gcal.py beendet (Code ${code}), Neustart in 5 s`);
            root.error = "api";
            serveRestart.restart();
        }
    }

    Timer {
        id: serveRestart

        interval: 5000
        onTriggered: {
            if (root.alive)
                serve.running = true;
        }
    }

    // ---- Zustand ------------------------------------------------------------

    function applyStatus(res: var): void {
        if (!res?.ok)
            return;
        root.account = res.account ?? "";
        root.helperState = res.state ?? "setup";
        if (root.helperState === "ok") {
            root.clearAuthNotice();
            if (!SessionModes.locked)
                root.sync(false);
        } else if (root.helperState === "auth") {
            // Schon beim Start abgelaufen: auch melden (einmal je Vorfall)
            root.notifyAuth();
        } else {
            // Abgemeldet oder nicht eingerichtet: Hinweis erledigt
            root.clearAuthNotice();
            root.clearData();
        }
        root.schedule();
    }

    function clearData(): void {
        root.calendars = [];
        root.events = [];
        root.months = {};
        root.from = "";
        root.to = "";
        root.updated = 0;
        root.error = "";
        root.failures = 0;
    }

    // ---- Abgleich -----------------------------------------------------------

    property bool syncing: false
    // syncNow() waehrend eines normalen Abgleichs: danach erzwungen nachholen
    property bool forceQueued: false
    // Fehlversuche in Folge (Abstand 2, 4, 8 … hoechstens 30 min)
    property int failures: 0

    readonly property bool canSync: root.alive && root.helperState === "ok"

    function sync(force: bool): void {
        if (!root.canSync)
            return;
        if (root.syncing) {
            if (force)
                root.forceQueued = true;
            return;
        }
        root.syncing = true;
        root.request("sync", { force: force }, res => root.applySync(res));
    }

    function applySync(res: var): void {
        root.syncing = false;
        if (res.error === "auth" || res.error === "setup") {
            root.forceQueued = false;
            root.lost(res);
            return;
        }
        root.error = res.error ?? "";
        if (res.ok) {
            root.calendars = res.calendars ?? [];
            root.events = res.events ?? [];
            root.from = res.from ?? "";
            root.to = res.to ?? "";
            const t = Date.parse(res.updated ?? "");
            root.updated = isNaN(t) ? 0 : t;
        } else if (Array.isArray(res.calendars) && res.calendars.length > 0) {
            root.calendars = res.calendars;
        }
        root.failures = res.ok && !res.stale && !res.error ? 0 : root.failures + 1;
        root.schedule();
        if (root.forceQueued) {
            root.forceQueued = false;
            root.sync(true);
        }
        // Monate, die vor dem ersten Abgleich (oder vor der neuen Anmeldung)
        // gewuenscht wurden, jetzt holen
        if (res.ok && root.needReplay && root.lastNeed) {
            root.needReplay = false;
            root.need(root.lastNeed.from, root.lastNeed.to);
        }
    }

    // Anmeldung abgelaufen (oder Zugangsdatei weg), aus sync oder range:
    // keine Termine mehr, Monate nach der neuen Anmeldung neu holen
    function lost(res: var): void {
        const wasAuth = root.error === "auth";
        root.helperState = res.error;
        root.error = res.error;
        root.events = [];
        root.months = {};
        root.loadingMonths = {};
        root.calendars = res.calendars ?? root.calendars;
        root.needReplay = true;
        root.schedule();
        if (res.error === "auth" && !wasAuth)
            root.notifyAuth();
    }

    // Einmal je Vorfall; zurueckgesetzt nach gelungener Anmeldung
    property bool authNotified: false

    function notifyAuth(): void {
        if (root.authNotified)
            return;
        root.authNotified = true;
        Notifications.postLocal({
            appName: I18n.tr("Kalender"),
            summary: I18n.tr("Anmeldung bei Google abgelaufen"),
            body: "",
            key: "google-calendar:auth",
            symbol: "event"
        }, false);
    }

    // Wieder angemeldet: der Hinweis unter der Glocke ist erledigt
    function clearAuthNotice(): void {
        root.authNotified = false;
        const old = Notifications.findLocal("google-calendar:auth");
        if (old)
            Notifications.dismiss(old);
    }

    function delay(): int {
        if (root.failures === 0)
            return 5 * 60000;
        return Math.min(Math.pow(2, root.failures) * 60000, 30 * 60000);
    }

    // Naechsten Abgleich stellen: alle 5 min, nach Fehlern laenger; gesperrt
    // und bei abgelaufener Anmeldung gar nicht
    function schedule(): void {
        if (!root.canSync || SessionModes.locked) {
            syncTimer.stop();
            return;
        }
        syncTimer.interval = root.delay();
        syncTimer.restart();
    }

    Timer {
        id: syncTimer

        onTriggered: root.sync(false)
    }

    function syncNow(): void {
        root.sync(true);
    }

    // Stand aelter als maxAgeMs: abgleichen (Kalenderseite, Fenster)
    function refresh(maxAgeMs: real): void {
        if (!SessionModes.locked && Date.now() - root.updated > maxAgeMs)
            root.sync(false);
    }

    Connections {
        target: SessionModes

        function onLockedChanged(): void {
            if (SessionModes.locked)
                syncTimer.stop();
            else
                root.sync(false);
        }
    }

    Connections {
        target: Events

        // Gesperrt nicht; das Entsperren gleicht ohnehin ab
        function onWoke(): void {
            if (!SessionModes.locked)
                root.sync(false);
        }
    }

    // ---- Monate ausserhalb des Grundfensters --------------------------------

    // Monate, die gerade geholt werden: { "JJJJ-MM": true }
    property var loadingMonths: ({})
    // Letzter Wunsch, nach dem Einschalten eines Kalenders noch einmal
    property var lastNeed: null
    // lastNeed wurde nicht geholt (vor dem ersten Abgleich, gesperrt,
    // abgelaufene Anmeldung): nach dem naechsten gelungenen Abgleich holen
    property bool needReplay: false

    function nextMonth(month: string): string {
        const y = parseInt(month.substr(0, 4), 10);
        const m = parseInt(month.substr(5, 2), 10);
        return m === 12 ? `${y + 1}-01` : `${y}-${String(m + 1).padStart(2, "0")}`;
    }

    // Monate aus [from, to), die nicht frisch (15 min) vorliegen, einzeln holen
    function need(from: string, to: string): void {
        if (!from || !to || to <= from)
            return;
        root.lastNeed = { from: from, to: to };
        if (!root.canSync || SessionModes.locked) {
            root.needReplay = true;
            return;
        }
        const list = L.monthsBetween(from, L.addDays(to, -1));
        const now = Date.now();
        for (let i = 0; i < list.length; i++) {
            const month = list[i];
            const have = root.months[month];
            if (root.loadingMonths[month] || (have && now - have.fetched < 15 * 60000))
                continue;
            root.loadingMonths[month] = true;
            root.request("range", { from: month + "-01", to: root.nextMonth(month) + "-01" },
                         res => root.applyRange(month, res));
        }
    }

    function applyRange(month: string, res: var): void {
        delete root.loadingMonths[month];
        if (res.error === "auth" || res.error === "setup") {
            root.lost(res);
            return;
        }
        // Ohne Cache bleibt der Monat ungeladen (die Ansicht zeigt nichts)
        if (!res.ok)
            return;
        const next = Object.assign({}, root.months);
        // Veraltet aus dem Cache: zeigen, beim naechsten Anzeigen neu holen
        next[month] = { events: res.events ?? [], fetched: res.stale ? 0 : Date.now() };
        root.months = next;
    }

    // ---- Kalenderauswahl ----------------------------------------------------

    function setShown(calendarId: string, on: bool): void {
        root.request("show", { calendar: calendarId, on: on }, res => {
            if (!res.ok)
                return;
            root.calendars = root.calendars.map(c => c.id === calendarId ? Object.assign({}, c, { shown: on }) : c);
            if (!on)
                return;
            // Der Kalender fehlt in Grundfenster und Monaten: alles neu holen
            const stale = {};
            for (const m in root.months)
                stale[m] = Object.assign({}, root.months[m], { fetched: 0 });
            root.months = stale;
            root.sync(false);
            if (root.lastNeed)
                root.need(root.lastNeed.from, root.lastNeed.to);
        });
    }

    // ---- Einstellungen ------------------------------------------------------

    function setLead(value: string): void {
        root.plugin.set("lead", value);
    }

    function setReminders(on: bool): void {
        root.plugin.set("reminders", on);
    }

    // ---- Zugangsdatei, Anmeldung, Abmelden ----------------------------------

    function reload(): void {
        root.request("reload", {}, res => root.applyStatus(res));
    }

    function pickClient(): void {
        if (pickProc.running || clientProc.running)
            return;
        pickProc.command = ["python3", "-I", root.script, "pick"];
        pickProc.running = true;
    }

    Process {
        id: pickProc

        stdout: StdioCollector {
            onStreamFinished: {
                let res = null;
                try {
                    res = JSON.parse(text);
                } catch (e) {
                    return;
                }
                // Abgebrochen: nichts aendern
                if (!res?.ok || !res.path)
                    return;
                clientProc.command = ["python3", "-I", root.script, "client", res.path];
                clientProc.running = true;
            }
        }
    }

    Process {
        id: clientProc

        stdout: StdioCollector {
            onStreamFinished: {
                let res = null;
                try {
                    res = JSON.parse(text);
                } catch (e) {
                    res = null;
                }
                root.clientError = res?.ok ? "" : "invalid";
                if (res?.ok)
                    root.reload();
            }
        }
    }

    function login(): void {
        if (loginProc.running)
            return;
        root.waitingUrl = "";
        loginProc.command = ["python3", "-I", root.script, "login"];
        loginProc.running = true;
    }

    function cancelLogin(): void {
        loginProc.running = false;
    }

    Process {
        id: loginProc

        stdout: SplitParser {
            onRead: line => {
                let res = null;
                try {
                    res = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (res?.state === "waiting") {
                    root.waitingUrl = res.url ?? "";
                    if (root.waitingUrl !== "")
                        Qt.openUrlExternally(root.waitingUrl);
                    return;
                }
                // Neues Token liegt in token.json: der Dauerprozess liest es
                // neu und gleicht dann ab (applyStatus)
                if (res?.ok) {
                    root.failures = 0;
                    root.clearAuthNotice();
                    root.reload();
                } else if (res?.error) {
                    root.plugin.log(`Anmeldung: ${res.error}`);
                }
            }
        }
        onExited: root.waitingUrl = ""
    }

    function logout(): void {
        root.request("logout", {}, res => {
            root.clearData();
            root.account = "";
            root.request("status", {}, st => root.applyStatus(st));
        });
    }

    // ---- Lebenslauf ---------------------------------------------------------

    function stop(): void {
        root.alive = false;
        serveRestart.stop();
        syncTimer.stop();
        // Plugin aus: Hinweis weg (Events raeumt die Termine selbst)
        root.clearAuthNotice();
        Events.unregister(root);
        loginProc.running = false;
        pickProc.running = false;
        clientProc.running = false;
        serve.running = false;
    }

    function onDisable(): void {
        root.stop();
    }

    Component.onCompleted: {
        Events.register(root);
        serve.running = true;
    }
    Component.onDestruction: root.stop()
}
