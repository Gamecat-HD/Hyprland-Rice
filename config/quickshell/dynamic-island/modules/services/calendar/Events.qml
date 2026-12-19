pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

import qs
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
// fetched } }), lead, reminders, firedPath; Methoden need(from, to) und
// refresh(maxAgeMs).
//
// Ohne Quelle ist alles leer und available false. Gerechnet wird
// ausschliesslich ueber eventlogic.js.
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
