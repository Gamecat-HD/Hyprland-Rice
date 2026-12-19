pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

import qs
import qs.modules.services.config
import qs.modules.services.notifications
import qs.modules.services.sounds
import qs.modules.services.system
import "eventlogic.js" as L

// Termine fuer die ganze Shell, unabhaengig vom Anbieter.
//
// Eine Quelle (ein Plugin) meldet sich mit register(source) an und liefert
// die Termine schon in der gemeinsamen Form; Events ergaenzt nur abgeleitete
// Felder (key, startMs, endMs, days, tint) und baut daraus einen Index je
// Tag. Notch, Kalenderseite und Erinnerungen lesen nur von hier.
//
// Erwartete Eigenschaften der Quelle: state ("setup"|"signedout"|"waiting"|
// "ok"|"auth"), error (""|"network"|"api"|"auth"), updated (ms), calendars,
// events, from, to (Tage, to exklusiv), months ({ "JJJJ-MM": { events,
// fetched } }), lead, reminders, firedPath; Methoden need(from, to),
// refresh(maxAgeMs) und optional saveFired(obj) (schreibt fired.json mit den
// Rechten der Quelle; ohne die Methode schreibt Events selbst per FileView).
//
// Ohne Quelle ist alles leer und available false. Gerechnet wird
// ausschliesslich ueber eventlogic.js.
//
// Erinnerungen: Zeitgeber auf die naechste faellige Erinnerung (hoechstens
// 60 s), bei Start, Entsperren und woke wird nachgeholt. Je Faelligkeit ein
// Eintrag unter der Glocke (je Termin einer, Notifications.postLocal), der
// Klang und – nur ungesperrt – reminderFired fuer die Karte der Notch; je
// Durchgang hoechstens ein Klang und eine Karte (L.passPlan). Gemeldetes
// steht sofort in fired.json (firedPath der Quelle).
//
// Benutzung:  import qs.modules.services.calendar
Singleton {
    id: root

    // Angemeldete Quelle oder null
    property var source: null

    function register(src: var): void {
        root.source = src;
    }

    function unregister(src: var): void {
        if (root.source === src)
            root.source = null;
    }

    // Termin oeffnen (Klick auf eine Terminzeile). Wer den Termin zeigen
    // kann (das Kalenderfenster), setzt activateHandler auf eine Funktion
    // (ev) => …; ohne Handler passiert nichts.
    property var activateHandler: null

    function activate(ev: var): void {
        if (typeof root.activateHandler === "function")
            root.activateHandler(ev);
    }

    readonly property bool available: !!root.source
                                      && (root.source.state === "ok" || root.source.state === "auth")

    // "ok" | "offline" | "auth"
    readonly property string state: {
        const s = root.source;
        if (!s)
            return "ok";
        if (s.state === "auth" || s.error === "auth")
            return "auth";
        if (s.error === "network")
            return "offline";
        return "ok";
    }

    readonly property real updated: root.source?.updated ?? 0
    // Stand juenger als 24 h
    readonly property bool fresh: root.updated > 0 && root.now - root.updated < 24 * 3600000

    // Nur die angezeigten Kalender
    readonly property var calendars: {
        const list = root.source?.calendars ?? [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].shown !== false)
                out.push(list[i]);
        }
        return out;
    }
    readonly property bool multiColor: root.calendars.length >= 2

    // Ausgeblendete Kalender (shown === false); alles andere wird gezeigt
    readonly property var hidden: {
        const list = root.source?.calendars ?? [];
        const out = {};
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].shown === false)
                out[list[i].id] = true;
        }
        return out;
    }

    // Kalenderkennung -> Farbe der Quelle
    readonly property var colors: {
        const list = root.source?.calendars ?? [];
        const out = {};
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].color)
                out[list[i].id] = list[i].color;
        }
        return out;
    }

    // Farbe der Quelle zu 30 % mit fgSurfaceVariant gemischt
    function tintOf(calendarId: string): color {
        const c = root.colors[calendarId];
        if (!c)
            return Colors.fgSurfaceVariant;
        return Colors.mix(Qt.color(c), Colors.fgSurfaceVariant, 0.3);
    }

    // { "JJJJ-MM-TT": [Termin, ...] } – haengt nur an events, months und der
    // Auswahl, nicht an der Uhr
    readonly property var index: root.buildIndex(root.source?.events ?? [], root.source?.months ?? {},
                                                 root.hidden, root.colors)

    function buildIndex(events: var, months: var, hidden: var, colors: var): var {
        const seen = {};
        const list = [];
        const add = evs => {
            for (let i = 0; i < (evs?.length ?? 0); i++) {
                const ev = evs[i];
                if (!ev || hidden[ev.calendar])
                    continue;
                const d = L.decorate(ev);
                if (seen[d.key])
                    continue;
                seen[d.key] = true;
                d.tint = root.tintOf(ev.calendar ?? "");
                list.push(d);
            }
        };
        add(events);
        for (const m in months)
            add(months[m]?.events);
        return L.indexByDay(list);
    }

    function eventsOn(day: string): var {
        const idx = root.index;
        if (!root.fresh || root.state === "auth")
            return [];
        return idx[day] ?? [];
    }

    function hasEvents(day: string): bool {
        return root.eventsOn(day).length > 0;
    }

    function loaded(day: string): bool {
        const s = root.source;
        if (!s || !day)
            return false;
        if (root.updated > 0 && s.from && s.to && day >= s.from && day < s.to)
            return true;
        const months = s.months ?? {};
        return !!months[day.substr(0, 7)];
    }

    // Naechster Termin heute mit Uhrzeit, der noch nicht vorbei ist
    readonly property var next: {
        const nowMs = root.now;
        const list = root.eventsOn(L.dayKey(new Date(nowMs)));
        for (let i = 0; i < list.length; i++) {
            const ev = list[i];
            if (!ev.allDay && ev.endMs > nowMs)
                return ev;
        }
        return null;
    }

    // Nachladen: Wuensche 300 ms buendeln (als Menge von Monaten), dann nur
    // die Monate an die Quelle, die nicht ganz im Grundfenster [from, to)
    // liegen – zusammenhaengende Monate als ein Aufruf
    property var pendingMonths: ({})

    function need(from: string, to: string): void {
        if (!from || !to || to <= from)
            return;
        const months = L.monthsBetween(from, L.addDays(to, -1));
        for (let i = 0; i < months.length; i++)
            root.pendingMonths[months[i]] = true;
        needTimer.restart();
    }

    // Erster Tag des Folgemonats von "JJJJ-MM"
    function monthEnd(month: string): string {
        return L.monthsBetween(month + "-01", L.addDays(month + "-01", 31))[1] + "-01";
    }

    function flushNeed(): void {
        const months = Object.keys(root.pendingMonths).sort();
        root.pendingMonths = {};
        const s = root.source;
        if (!s || typeof s.need !== "function")
            return;
        let first = "";
        let last = "";
        for (let i = 0; i < months.length; i++) {
            const start = months[i] + "-01";
            const end = root.monthEnd(months[i]);
            if (!!s.from && !!s.to && start >= s.from && end <= s.to)
                continue;
            if (first !== "" && start !== last) {
                s.need(first, last);
                first = "";
            }
            if (first === "")
                first = start;
            last = end;
        }
        if (first !== "")
            s.need(first, last);
    }

    Timer {
        id: needTimer

        interval: 300
        onTriggered: root.flushNeed()
    }

    // ---- Erinnerungen -------------------------------------------------------

    readonly property string lead: root.source?.lead ?? "google"
    readonly property bool remindersOn: !!root.source && root.source.reminders !== false
    readonly property string firedPath: root.source?.firedPath ?? ""
    readonly property bool signedOut: root.source?.state === "signedout"

    // Texte fuer eventlogic.js (Wochentag wie im Tagesstreifen)
    readonly property var lx: ({
        tr: s => I18n.tr(s),
        weekday: d => d.toLocaleDateString(I18n.locale, "ddd").replace(".", "")
    })

    // Termine des Grundfensters, ergaenzt, ohne ausgeblendete Kalender
    readonly property var upcoming: {
        const evs = root.source?.events ?? [];
        const hidden = root.hidden;
        const seen = {};
        const out = [];
        for (let i = 0; i < evs.length; i++) {
            const ev = evs[i];
            if (!ev || hidden[ev.calendar])
                continue;
            const d = L.decorate(ev);
            if (seen[d.key])
                continue;
            seen[d.key] = true;
            d.tint = root.tintOf(ev.calendar ?? "");
            out.push(d);
        }
        return out;
    }

    // Keine Erinnerung bei abgelaufener Anmeldung, ohne Netz nur mit
    // frischem Stand
    readonly property bool remindable: root.remindersOn && root.state !== "auth" && root.fresh
    readonly property bool canRemind: root.remindable && root.firedReady

    // { ev, label } (label "now" oder "N min") oder null
    readonly property var countdown: root.remindable ? L.countdown(root.upcoming, root.lead, root.now) : null

    // Karte zeigen duerfen (nicht gesperrt, nicht "Nicht stoeren"); ob die
    // Notch frei ist, entscheidet sie selbst
    signal reminderFired(var ev, string subline)

    // Gemeldet: { firedKey: endMs }
    property var fired: ({})
    // Pfad, dessen fired.json zuletzt gelesen wurde
    property string firedLoadedFrom: ""
    // fired.json gelesen (ohne Pfad gibt es nichts zu lesen)
    readonly property bool firedReady: root.firedPath === "" || root.firedLoadedFrom === root.firedPath
    // Bis hierhin ist geprueft (ms)
    property real lastCheck: 0
    // Termine mit Eintrag unter der Glocke: { key: true }
    property var posted: ({})

    // Nach dem Abmelden loescht der Helfer fired.json; nichts mehr schreiben
    onSignedOutChanged: {
        if (root.signedOut)
            root.fired = {};
    }

    // Abgemeldet, nicht eingerichtet oder Quelle weg (Plugin aus): keine
    // Termine mehr unter der Glocke (den Hinweis der Quelle raeumt sie selbst)
    readonly property bool gone: !root.source || root.source.state === "signedout" || root.source.state === "setup"

    onGoneChanged: {
        if (root.gone)
            root.dropAll();
    }

    onCanRemindChanged: {
        if (root.canRemind)
            root.catchUpNow();
        else
            remindTimer.stop();
    }

    // Neue Daten (Abgleich): auch nachholen, damit ein nach vorn verschobener
    // Termin, dessen Erinnerung schon vorbei ist, sich noch einmal meldet.
    // Doppelt kommt nichts (fired), Begonnenes nur als Eintrag (catchUp)
    onUpcomingChanged: {
        root.dropGone();
        if (root.canRemind)
            root.catchUpNow();
        else
            root.scheduleReminder();
    }

    onWoke: root.catchUpNow()

    Connections {
        target: SessionModes

        function onLockedChanged(): void {
            if (!SessionModes.locked)
                root.catchUpNow();
        }
    }

    function readFired(text: string): void {
        let obj = {};
        try {
            obj = JSON.parse(text);
        } catch (e) {
            obj = {};
        }
        root.fired = L.pruneFired(obj, Date.now());
        root.firedLoadedFrom = firedFile.path;
    }

    FileView {
        id: firedFile

        path: root.firedPath
        printErrors: false
        atomicWrites: true
        onLoaded: root.readFired(firedFile.text())
        // Fehlt oder unlesbar: wie leer
        onLoadFailed: root.readFired("")
    }

    // Sofort schreiben, sobald etwas gemeldet ist: ein Neuladen gleich
    // danach meldet sonst noch einmal. Alte Schluessel fallen dabei weg.
    function saveFired(): void {
        if (root.firedPath === "" || root.signedOut || !root.firedReady)
            return;
        const data = L.pruneFired(root.fired, Date.now());
        if (typeof root.source?.saveFired === "function")
            root.source.saveFired(data);
        else
            firedFile.setText(JSON.stringify(data) + "\n");
    }

    // Ein Durchgang (due oder catchUp): doppelte Termine (zwei Kalender)
    // einmal, je Termin ein Eintrag, Klang einmal, hoechstens eine Karte
    // (frueheste Beginn), gemeldet wird alles auf einmal (fired.json)
    function firePass(items: var): void {
        const plan = L.passPlan(items);
        if (plan.length === 0)
            return;
        const next = Object.assign({}, root.fired);
        for (let i = 0; i < plan.length; i++) {
            for (let j = 0; j < plan[i].minutes.length; j++)
                next[L.firedKey(plan[i].ev, plan[i].minutes[j])] = plan[i].ev.endMs;
        }
        root.fired = next;
        root.saveFired();
        const at = Date.now();
        let card = null;
        for (let i = 0; i < plan.length; i++) {
            root.post(plan[i].ev, at);
            if (plan[i].card)
                card = plan[i].ev;
        }
        if (!card || SessionModes.locked || Notifications.dnd)
            return;
        if (Config.sounds.notifications)
            Sounds.play("message");
        root.reminderFired(card, L.subline(card, at, root.lx));
    }

    // Nachholen (Start, Entsperren, Aufwachen): je Termin hoechstens eine
    // Meldung; laeuft der Termin schon, nur der Eintrag
    function catchUpNow(): void {
        if (!root.canRemind)
            return;
        const now = Date.now();
        root.lastCheck = now;
        const list = L.catchUp(root.upcoming, root.lead, root.fired, now);
        root.firePass(list.map(r => ({ ev: r.ev, minutes: r.allMinutes, card: r.kind === "card" })));
        root.scheduleReminder();
    }

    // Zeitgeber: alles seit der letzten Pruefung Faellige melden. Nach
    // Standby laeuft der Zeitgeber (monoton) mit alter Restzeit weiter und
    // kann vor woke feuern; ein Sprung > 90 s wird darum wie Nachholen
    // behandelt (L.checkPass), sonst kaeme alles der Nacht als Karte
    function check(): void {
        const now = Date.now();
        if (!root.canRemind) {
            root.lastCheck = now;
            return;
        }
        const pass = L.checkPass(root.upcoming, root.lead, root.fired, root.lastCheck, now);
        root.lastCheck = now;
        root.firePass(pass.items);
        root.scheduleReminder();
    }

    function post(ev: var, at: real): void {
        // Je Termin ein Eintrag: der alte geht, der neue steht oben. Die
        // Texte erst beim Anzeigen (Sprache), der Abstand bleibt der vom
        // Zeitpunkt der Meldung
        const old = Notifications.findLocal(ev.key);
        if (old)
            Notifications.dismiss(old);
        Notifications.postLocal({
            appName: I18n.tr("Kalender"),
            summary: () => L.titleOf(ev, root.lx),
            body: () => L.subline(ev, at, root.lx),
            key: ev.key,
            symbol: "event",
            activate: () => root.activate(ev)
        }, true);
        root.posted = Object.assign({}, root.posted, { [ev.key]: true });
    }

    // Abgesagt oder geloescht: Eintrag weg, sobald ein Abgleich ihn nicht
    // mehr liefert (nur mit gueltigem Stand, nicht bei abgelaufener Anmeldung)
    function dropGone(): void {
        const s = root.source;
        if (!s || s.state !== "ok" || root.state === "auth" || root.updated <= 0)
            return;
        const keys = {};
        for (let i = 0; i < root.upcoming.length; i++)
            keys[root.upcoming[i].key] = true;
        const next = {};
        let changed = false;
        for (const k in root.posted) {
            if (keys[k]) {
                next[k] = true;
                continue;
            }
            changed = true;
            const e = Notifications.findLocal(k);
            if (e)
                Notifications.dismiss(e);
        }
        if (changed)
            root.posted = next;
    }

    // Alle Eintraege unter der Glocke weg (Abmelden, Plugin aus)
    function dropAll(): void {
        for (const k in root.posted) {
            const e = Notifications.findLocal(k);
            if (e)
                Notifications.dismiss(e);
        }
        root.posted = {};
    }

    function scheduleReminder(): void {
        if (!root.canRemind) {
            remindTimer.stop();
            return;
        }
        const now = Date.now();
        const at = L.nextDue(root.upcoming, root.lead, root.fired, now);
        // Hoechstens 60 s, damit Verschiebungen und neue Termine greifen
        remindTimer.interval = at === null ? 60000 : Math.max(250, Math.min(60000, at - now + 20));
        remindTimer.restart();
    }

    Timer {
        id: remindTimer

        onTriggered: root.check()
    }

    // Uhr fuer Bindungen: springt zu jeder vollen Minute
    property real now: Date.now()

    // Zeitsprung > 90 s zwischen zwei 30-s-Ticks (Standby, Uhr gestellt)
    signal woke

    property real lastTick: Date.now()

    Timer {
        id: minuteTimer

        running: true
        interval: 60000 - (Date.now() % 60000) + 50
        onTriggered: {
            root.now = Date.now();
            interval = 60000 - (root.now % 60000) + 50;
            restart();
        }
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: {
            const t = Date.now();
            const jumped = Math.abs(t - root.lastTick) > 90000;
            root.lastTick = t;
            if (jumped) {
                root.now = t;
                minuteTimer.interval = 60000 - (t % 60000) + 50;
                minuteTimer.restart();
                root.woke();
            }
        }
    }
}
