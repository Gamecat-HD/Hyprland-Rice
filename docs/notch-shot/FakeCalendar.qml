import QtQuick
import Quickshell
import "modules/services/calendar/eventlogic.js" as L

// Attrappe einer Kalender-Quelle fuer die Render-Pruefung (CAL=1, siehe
// harness.qml): Schnittstelle wie in modules/services/calendar/Events.qml
// beschrieben, zwei Kalender, Termine relativ zu jetzt. need() laedt nichts.
// CAL=1 normal, CAL=empty ohne Termine, CAL=offline ohne Netz mit altem
// Stand (> 24 h), CAL=auth Anmeldung abgelaufen, CAL=later heute nichts
// in den naechsten 2 h (Uebersicht ohne Liste, nur Punkte).
QtObject {
    id: fake

    readonly property real t0: Math.floor(Date.now() / 60000) * 60000
    readonly property string today: L.dayKey(new Date(fake.t0))

    readonly property string mode: Quickshell.env("CAL") || "1"

    property string state: fake.mode === "auth" ? "auth" : "ok"
    property string error: fake.mode === "offline" ? "network" : ""
    property real updated: fake.mode === "offline" ? Date.now() - 25 * 3600000 : Date.now()
    property var calendars: [
        { id: "privat", name: "Privat", color: "#7986cb", primary: true, role: "owner", shown: true },
        { id: "familie", name: "Familie", color: "#f6bf26", primary: false, role: "writer", shown: true }
    ]
    property string from: L.addDays(fake.today, -7)
    property string to: L.addDays(fake.today, 60)
    property var months: ({})
    property string lead: "google"
    property bool reminders: true
    property string firedPath: ""

    // Lokale Zeit mit Offset, wie gcal.py sie liefert
    function iso(ms: real): string {
        const d = new Date(ms);
        const off = -d.getTimezoneOffset();
        const sign = off < 0 ? "-" : "+";
        const a = Math.abs(off);
        return L.dayKey(d) + "T" + L.formatHM(ms) + ":00" + sign + L.pad2(Math.floor(a / 60)) + ":" + L.pad2(a % 60);
    }

    // Uhrzeit hh:mm an einem Tag (Schluessel) in ms
    function at(day: string, hh: int, mm: int): real {
        const d = L.parseDay(day);
        return new Date(d.getFullYear(), d.getMonth(), d.getDate(), hh, mm).getTime();
    }

    function ev(id: string, calendar: string, title: string, startMs: real, endMs: real, extra: var): var {
        const out = {
            id: id, calendar: calendar, title: title, location: "", allDay: false,
            start: fake.iso(startMs), end: fake.iso(endMs), timeZone: "", etag: "", link: "",
            series: "", originalStart: "", own: true, guests: false, kind: "default",
            reminders: [], reminderMode: "default"
        };
        for (const k in extra)
            out[k] = extra[k];
        return out;
    }

    property var events: {
        if (fake.mode === "empty")
            return [];
        const m = 60000;
        const t = fake.t0;
        const tomorrow = L.addDays(fake.today, 1);
        const far = L.addDays(fake.today, 70);
        const allDay = {
            id: "ganztags", calendar: "familie", title: "Weihnachtsmarkt", location: "", allDay: true,
            start: fake.today, end: tomorrow, timeZone: "", etag: "", link: "",
            series: "", originalStart: "", own: true, guests: false, kind: "default",
            reminders: [], reminderMode: "default"
        };
        if (fake.mode === "later")
            return [
                fake.ev("vorbei", "privat", "Brunch mit Jonas", t - 180 * m, t - 120 * m, {}),
                fake.ev("spaeter", "privat", "Paket abholen", t + 150 * m, t + 180 * m, {}),
                allDay
            ];
        return [
            fake.ev("vorbei", "privat", "Brunch mit Jonas", t - 180 * m, t - 120 * m, {}),
            fake.ev("laeuft", "familie", "Telefonat mit Oma", t - 30 * m, t + 5 * m, {}),
            fake.ev("bald", "privat", "Paket abholen", t + 10 * m, t + 40 * m,
                    { location: "Packstation 112", reminders: [10] }),
            fake.ev("morgen", "familie", "Kino", fake.at(tomorrow, 20, 15), fake.at(tomorrow, 22, 30), {}),
            allDay,
            fake.ev("spaeter", "privat", "Zahnarzt", fake.at(far, 9, 0), fake.at(far, 9, 30), {})
        ];
    }

    // Angefragte Zeitraeume, zur Pruefung des Nachladens (LOG=… zeigt sie)
    property var needLog: []

    function need(from: string, to: string): void {
        fake.needLog = fake.needLog.concat([from + ".." + to]);
        console.info("FakeCalendar need", from, to);
    }

    function refresh(maxAgeMs: real): void {
    }
}
