// Tests fuer modules/services/calendar/eventlogic.js
// Ausfuehren mit TZ=Europe/Berlin, damit die lokalen Tagesgrenzen feststehen:
//   TZ=Europe/Berlin QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input modules/services/calendar/tests
import QtQuick
import QtTest 1.2
import "../eventlogic.js" as L

TestCase {
    name: "EventLogic"

    // Texte im Test: deutsch, ohne Uebersetzung; Wochentage wie die Shell sie kuerzt.
    readonly property var lx: ({
        tr: function(s) { return s },
        weekday: function(d) {
            return ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"][d.getDay()]
        }
    })

    // Feste Zeit: Samstag, 19. Dezember 2026, 15:20 Ortszeit.
    readonly property var now: new Date(2026, 11, 19, 15, 20)

    function pad2(n) { return (n < 10 ? "0" : "") + n }

    // Winter (+01:00) / Sommer (+02:00) fuer Europe/Berlin; die Tests brauchen nur Dezember und Juli.
    function offsetFor(dayKey) {
        var month = parseInt(dayKey.substr(5, 2), 10)
        return (month >= 4 && month <= 10) ? "+02:00" : "+01:00"
    }

    function addHour(hhmm) {
        var h = parseInt(hhmm.substr(0, 2), 10)
        var m = parseInt(hhmm.substr(3, 2), 10)
        var total = h * 60 + m + 60
        var nh = Math.floor(total / 60) % 24
        var nm = total % 60
        return pad2(nh) + ":" + pad2(nm)
    }

    function baseEvent(o) {
        return {
            id: o.id !== undefined ? o.id : "e1",
            calendar: o.calendar !== undefined ? o.calendar : "cal",
            title: o.title !== undefined ? o.title : "Termin",
            location: o.location !== undefined ? o.location : "",
            allDay: !!o.allDay,
            start: o.start,
            end: o.end,
            timeZone: "Europe/Berlin",
            etag: "",
            link: "",
            series: "",
            originalStart: "",
            own: true,
            guests: false,
            kind: "default",
            reminders: o.reminders ? o.reminders.slice() : [],
            reminderMode: "default"
        }
    }

    // Termin mit Uhrzeit aus vollstaendigen ISO-Zeiten.
    function timed(start, end, reminders, title, location) {
        return baseEvent({
            start: start,
            end: end,
            reminders: reminders,
            title: title,
            location: location
        })
    }

    // Ganztägiger Termin, Ende exklusiv.
    function allDay(start, end, reminders, title) {
        return baseEvent({
            allDay: true,
            start: start,
            end: end,
            reminders: reminders,
            title: title
        })
    }

    function allDayWith(reminders) {
        return allDay("2026-12-19", "2026-12-20", reminders)
    }

    function withReminders(reminders) {
        return timed("2026-12-19T15:30:00+01:00", "2026-12-19T16:00:00+01:00", reminders)
    }

    // Termin an einem Tag (JJJJ-MM-TT) zwischen zwei Uhrzeiten (HH:MM).
    function day(dateKey, start, end, reminders, title, location) {
        var off = offsetFor(dateKey)
        var e = end !== undefined ? end : addHour(start)
        return baseEvent({
            start: dateKey + "T" + start + ":00" + off,
            end: dateKey + "T" + e + ":00" + off,
            reminders: reminders,
            title: title,
            location: location !== undefined ? location : "Postfiliale Lindenstraße"
        })
    }

    // Termin am Testtag, 19.12.2026.
    function at(start, end, reminders, title, location) {
        return day("2026-12-19", start, end, reminders, title, location)
    }

    // Termin am Folgetag, 20.12.2026.
    function tomorrow(start, end, reminders, title, location) {
        return day("2026-12-20", start, end, reminders, title, location)
    }

    function test_parse_date_is_local() {
        compare(L.dayKey(new Date(L.parseTime("2026-12-19"))), "2026-12-19")
    }

    function test_dst_add_days() {
        compare(L.addDays("2026-03-28", 2), "2026-03-30")
        compare(L.addDays("2026-10-24", 2), "2026-10-26")
    }

    function test_dst_span() {
        compare(L.spanDays(timed("2026-03-28T22:00:00+01:00", "2026-03-29T10:00:00+02:00")),
                ["2026-03-28", "2026-03-29"])
    }

    function test_end_at_midnight_counts_to_previous_day() {
        compare(L.spanDays(timed("2026-12-19T22:00:00+01:00", "2026-12-20T00:00:00+01:00")),
                ["2026-12-19"])
    }

    function test_all_day_exclusive_end() {
        compare(L.spanDays(allDay("2026-12-19", "2026-12-21")), ["2026-12-19", "2026-12-20"])
    }

    function test_index_order() {
        var eLate = at("15:30", "16:00", [], "spaet")
        var eAll = allDay("2026-12-19", "2026-12-20", [], "ganztags")
        var eEarly = at("09:00", "10:00", [], "frueh")
        var eSameA = at("15:30", "16:00", [], "gleich-a")
        var eSameB = at("15:30", "16:00", [], "gleich-b")

        // Lieferreihenfolge absichtlich durcheinander; gleiche Zeit behaelt sie.
        var idx = L.indexByDay([eLate, eAll, eEarly, eSameA, eSameB])
        compare(idx["2026-12-19"].length, 5)
        compare(idx["2026-12-19"][0].title, "ganztags")
        compare(idx["2026-12-19"][1].title, "frueh")
        compare(idx["2026-12-19"][2].title, "spaet")
        compare(idx["2026-12-19"][3].title, "gleich-a")
        compare(idx["2026-12-19"][4].title, "gleich-b")
    }

    function test_title_fallback() {
        compare(L.titleOf({ title: "" }, lx), "(Ohne Titel)")
        compare(L.titleOf({}, lx), "(Ohne Titel)")
        compare(L.titleOf({ title: "Arzt" }, lx), "Arzt")
    }

    function test_time_label() {
        compare(L.timeLabel(timed("2026-12-19T15:30:00+01:00", "2026-12-19T16:00:00+01:00"), lx),
                "15:30–16:00")
        compare(L.timeLabel(allDay("2026-12-19", "2026-12-21"), lx), "Ganztägig")
        compare(L.timeLabel(timed("2026-12-19T22:00:00+01:00", "2026-12-20T02:00:00+01:00"), lx),
                "22:00–02:00")
    }

    function test_subline_table() {
        // now = 2026-12-19 15:20; Ort "Postfiliale Lindenstraße"
        compare(L.subline(at("15:30", "16:00"), now, lx),
                "In 10 Minuten · 15:30–16:00 · Postfiliale Lindenstraße")
        compare(L.subline(at("15:20", "16:00"), now, lx).split(" · ")[0], "Jetzt")
        compare(L.subline(at("17:40", "18:00"), now, lx).split(" · ")[0], "In 2 Stunden")
        compare(L.subline(tomorrow("15:30", "16:00"), now, lx).split(" · ")[0], "Morgen um 15:30")
        compare(L.subline(day("2026-12-21", "09:00"), now, lx).split(" · ")[0], "Am Mo 21. um 09:00")
        compare(L.subline(allDay("2026-12-20", "2026-12-21"), now, lx), "Ganztägig · Morgen")
        compare(L.subline(allDay("2026-12-19", "2026-12-20"), now, lx), "Ganztägig")
    }

    function test_subline_under_60_minutes() {
        // Unter 60 Minuten gilt auch ueber Mitternacht: 23:55 -> 00:05.
        var late = new Date(2026, 11, 19, 23, 55)
        compare(L.subline(day("2026-12-20", "00:05", "01:05"), late, lx),
                "In 10 Minuten · 00:05–01:05 · Postfiliale Lindenstraße")

        // 59:30 Minuten vor Beginn bleiben bei "In 59 Minuten" (nie "In 60 Minuten").
        var ev = timed("2026-12-19T16:19:30+01:00", "2026-12-19T17:00:00+01:00")
        compare(L.subline(ev, now, lx).split(" · ")[0], "In 59 Minuten")
    }

    function test_span_days_invalid_end() {
        // Fehlendes/Unlesbares Ende darf keine Endlosschleife ergeben und nicht werfen.
        compare(L.spanDays(allDay("2026-12-19", undefined)), ["2026-12-19"])
        compare(L.spanDays(timed("2026-12-19T15:30:00+01:00", undefined)), ["2026-12-19"])
        compare(L.spanDays(allDay("2026-12-19", "kaputt")), ["2026-12-19"])
        compare(L.spanDays(allDay(undefined, "2026-12-20")), [])
        compare(L.spanDays(timed(undefined, "2026-12-19T16:00:00+01:00")), [])
    }

    function test_day_heading() {
        compare(L.dayHeading("2026-12-19", "2026-12-19", lx), "Heute")
        compare(L.dayHeading("2026-12-20", "2026-12-19", lx), "Morgen")
        compare(L.dayHeading("2026-12-21", "2026-12-19", lx), "Mo 21.")
    }

    function test_decorate() {
        var ev = L.decorate(at("15:30", "16:00"))
        compare(ev.key, "cal|e1")
        compare(ev.startMs, L.parseTime("2026-12-19T15:30:00+01:00"))
        compare(ev.endMs, L.parseTime("2026-12-19T16:00:00+01:00"))
        compare(ev.days, ["2026-12-19"])
    }

    function test_reminder_minutes() {
        compare(L.reminderMinutes(withReminders([10, 30]), "google"), [10, 30])
        compare(L.reminderMinutes(withReminders([]), "15"), [15])
        compare(L.reminderMinutes(allDayWith([600]), "15"), [])
    }

    function test_due_and_fired() {
        var ev = at("15:30", "16:00", [10])
        var from = new Date(2026, 11, 19, 15, 19).getTime()
        var to = new Date(2026, 11, 19, 15, 20).getTime()

        var due = L.due([ev], "google", {}, from, to)
        compare(due.length, 1)
        compare(due[0].minutes, 10)
        compare(due[0].at, to)
        compare(due[0].ev.id, "e1")

        var fired = {}
        fired[L.firedKey(ev, 10)] = ev["startMs"] !== undefined ? ev.endMs : L.parseTime(ev.end)
        var dueAfter = L.due([ev], "google", fired, from, to)
        compare(dueAfter.length, 0)

        // from < at <= to: genau an der Untergrenze nicht faellig, an der Obergrenze schon.
        compare(L.due([ev], "google", {}, to, to).length, 0)
        compare(L.due([ev], "google", {}, to - 1, to).length, 1)
    }

    // Zeitgeber-Durchgang: normaler Takt -> due (Karte); Zeitsprung > 90 s
    // (Standby) -> Regeln vom Nachholen (Begonnenes nur Eintrag, Vorbei nichts).
    function test_check_pass() {
        var t = new Date(2026, 11, 19, 15, 20).getTime()

        // Normaler Takt (60 s): Erinnerung um 15:20 faellig -> Karte.
        var tick = L.checkPass([at("15:30", "16:00", [10])], "google", {}, t - 60000, t)
        compare(tick.catchUp, false)
        compare(tick.items.length, 1)
        compare(tick.items[0].card, true)
        compare(tick.items[0].minutes, [10])

        // Ohne vorige Pruefung: nur der Augenblick, nichts nachgeholt.
        compare(L.checkPass([at("15:30", "16:00", [10])], "google", {}, 0, t).items.length, 0)

        // Standby von 08:00 bis 15:20: dazwischen ein laufender, ein
        // vorbeier und ein kommender Termin.
        var night = new Date(2026, 11, 19, 8, 0).getTime()
        var running = at("15:00", "16:00", [10])
        running.id = "running"
        var ended = at("09:00", "10:00", [10])
        ended.id = "ended"
        var coming = at("15:25", "16:00", [10])
        coming.id = "coming"
        var jump = L.checkPass([running, ended, coming], "google", {}, night, t)
        compare(jump.catchUp, true)
        compare(jump.items.length, 2)
        var byId = {}
        for (var i = 0; i < jump.items.length; i++)
            byId[jump.items[i].ev.id] = jump.items[i]
        verify(!byId["ended"])
        compare(byId["running"].card, false)
        compare(byId["coming"].card, true)

        // Grenze: genau 90 s ist noch ein Takt, darueber ein Sprung.
        compare(L.checkPass([ended], "google", {}, t - 90000, t).catchUp, false)
        compare(L.checkPass([ended], "google", {}, t - 90001, t).catchUp, true)
    }

    function test_moved_event_new_key() {
        verify(L.firedKey(at("15:30"), 10) !== L.firedKey(at("16:00"), 10))
    }

    function test_catch_up() {
        var t = new Date(2026, 11, 19, 15, 25).getTime()

        // Noch nicht begonnen, Erinnerung (10 min vor 15:30 = 15:20) faellig -> Karte.
        var upcoming = L.catchUp([at("15:30", "16:00", [10])], "google", {}, t)
        compare(upcoming.length, 1)
        compare(upcoming[0].kind, "card")
        compare(upcoming[0].minutes, 10)

        // Laeuft schon (15:00-16:00), Erinnerung faellig -> nur Eintrag.
        var running = L.catchUp([at("15:00", "16:00", [10])], "google", {}, t)
        compare(running.length, 1)
        compare(running[0].kind, "entry")

        // Vorbei (Ende 15:10) -> nichts.
        var past = L.catchUp([at("14:00", "15:10", [10])], "google", {}, t)
        compare(past.length, 0)

        // Zwei faellige Erinnerungen desselben Termins (30 und 10 min vorher) -> eine Karte,
        // und zwar mit der juengsten faelligen (10 min vor Beginn).
        var two = L.catchUp([at("15:30", "16:00", [10, 30])], "google", {}, t)
        compare(two.length, 1)
        compare(two[0].kind, "card")
        compare(two[0].minutes, 10)

        // Schon gemeldete Erinnerung kommt nicht noch einmal.
        var fired = {}
        var ev = at("15:30", "16:00", [10])
        fired[L.firedKey(ev, 10)] = L.parseTime(ev.end)
        compare(L.catchUp([ev], "google", fired, t).length, 0)

        // Gleicher Termin mit zwei faelligen Erinnerungen: alle gelieferten Minuten
        // werden vermerkt, der naechste Aufruf liefert nichts mehr (Karte).
        var evCard = at("15:30", "16:00", [10, 30])
        var firedCard = {}
        var firstCard = L.catchUp([evCard], "google", firedCard, t)
        compare(firstCard.length, 1)
        compare(firstCard[0].kind, "card")
        compare(firstCard[0].minutes, 10)
        compare(firstCard[0].allMinutes.length, 2)
        for (var i = 0; i < firstCard[0].allMinutes.length; i++) {
            firedCard[L.firedKey(evCard, firstCard[0].allMinutes[i])] = L.parseTime(evCard.end)
        }
        compare(L.catchUp([evCard], "google", firedCard, t).length, 0)

        // Dasselbe fuer einen laufenden Termin (Eintrag).
        var evEntry = at("15:00", "16:00", [10, 30])
        var firedEntry = {}
        var firstEntry = L.catchUp([evEntry], "google", firedEntry, t)
        compare(firstEntry.length, 1)
        compare(firstEntry[0].kind, "entry")
        compare(firstEntry[0].minutes, 10)
        compare(firstEntry[0].allMinutes.length, 2)
        for (var j = 0; j < firstEntry[0].allMinutes.length; j++) {
            firedEntry[L.firedKey(evEntry, firstEntry[0].allMinutes[j])] = L.parseTime(evEntry.end)
        }
        compare(L.catchUp([evEntry], "google", firedEntry, t).length, 0)
    }

    function test_countdown() {
        compare(L.countdown([at("16:20", "17:00", [10])], "google", now).label, "60 min")
        compare(L.countdown([at("16:21", "17:00", [10])], "google", now), null)
        compare(L.countdown([at("15:30", "16:00", [])], "google", now), null)   // ohne Erinnerung
        compare(L.countdown([at("15:30", "16:00", [])], "10", now).label, "10 min")
        compare(L.countdown([at("15:20", "16:00", [5])], "google", now.getTime() + 30000).label, "now")
        compare(L.countdown([at("15:20", "16:00", [5])], "google", now.getTime() + 61000), null)
        compare(L.countdown([allDay("2026-12-19", "2026-12-20", [0])], "google", now), null)
        compare(L.countdown([at("15:40", "16:40", [5], "B"), at("15:40", "16:40", [5], "A")], "google", now).ev.title, "B")
    }

    // Nach vorn verschoben, neue Erinnerungszeit schon vorbei: catchUp nach dem
    // Abgleich meldet einmal als Karte, danach nichts mehr
    function test_catch_up_after_move_earlier() {
        var t = now.getTime()
        var before = at("16:00", "16:30", [30])          // 15:30, noch nicht faellig
        var fired = {}
        compare(L.catchUp([before], "google", fired, t).length, 0)
        var moved = at("15:30", "16:00", [30])           // jetzt 15:00, vorbei
        moved.id = before.id
        var first = L.catchUp([moved], "google", fired, t)
        compare(first.length, 1)
        compare(first[0].kind, "card")
        for (var i = 0; i < first[0].allMinutes.length; i++)
            fired[L.firedKey(moved, first[0].allMinutes[i])] = L.parseTime(moved.end)
        compare(L.catchUp([moved], "google", fired, t).length, 0)
        compare(L.due([moved], "google", fired, t - 3600000, t).length, 0)
        // Schon begonnen: nur Eintrag
        var started = at("15:10", "16:00", [30])
        compare(L.catchUp([started], "google", {}, t)[0].kind, "entry")
    }

    function test_next_due() {
        var t = now.getTime()
        var a = at("15:40", "16:00", [10, 30])   // 15:30 und 15:10 (vorbei)
        var b = at("15:35", "16:00", [0])        // 15:35
        compare(L.nextDue([a, b], "google", {}, t), L.parseTime(a.start) - 10 * 60000)
        var fired = {}
        fired[L.firedKey(a, 10)] = L.parseTime(a.end)
        compare(L.nextDue([a, b], "google", fired, t), L.parseTime(b.start))
        // fest 15 min: a um 15:25; b waere 15:20 = jetzt, also nicht mehr danach
        compare(L.nextDue([a, b], "15", fired, t), L.parseTime(a.start) - 15 * 60000)
        compare(L.nextDue([at("15:00", "16:00", [10])], "google", {}, t), null)
        compare(L.nextDue([], "google", {}, t), null)
    }

    // Gleicher Termin in zwei Kalendern: ein Eintrag, beide Minuten vereinigt
    function test_pass_plan_dedupes_calendars() {
        var a = L.decorate(at("15:30", "16:00", [10]))
        var b0 = at("15:30", "16:00", [10])
        b0.calendar = "familie"
        var b = L.decorate(b0)
        var plan = L.passPlan([{ ev: a, minutes: [10], card: true }, { ev: b, minutes: [10], card: true }])
        compare(plan.length, 1)
        compare(plan[0].ev.calendar, "cal")
        compare(plan[0].minutes, [10])
        compare(plan[0].card, true)
    }

    // Mehrere Minuten desselben Termins in einem Durchgang: ein Eintrag
    function test_pass_plan_merges_minutes() {
        var a = L.decorate(at("15:30", "16:00", [10, 30]))
        var plan = L.passPlan([{ ev: a, minutes: [30], card: true }, { ev: a, minutes: [10], card: true }])
        compare(plan.length, 1)
        compare(plan[0].minutes, [30, 10])
        compare(plan[0].card, true)
    }

    // Hoechstens eine Karte: frueheste Beginn, bei Gleichstand der erste
    function test_pass_plan_one_card() {
        var late = L.decorate(baseEvent({ id: "late", start: "2026-12-19T15:40:00+01:00", end: "2026-12-19T16:00:00+01:00", reminders: [20] }))
        var early = L.decorate(baseEvent({ id: "early", start: "2026-12-19T15:30:00+01:00", end: "2026-12-19T16:00:00+01:00", reminders: [10] }))
        var tie = L.decorate(baseEvent({ id: "tie", start: "2026-12-19T15:30:00+01:00", end: "2026-12-19T16:00:00+01:00", reminders: [10] }))
        var plan = L.passPlan([
            { ev: late, minutes: [20], card: true },
            { ev: early, minutes: [10], card: true },
            { ev: tie, minutes: [10], card: true }
        ])
        compare(plan.length, 3)
        compare(plan.map(function(p) { return p.ev.id }), ["late", "early", "tie"])
        compare(plan.map(function(p) { return p.card }), [false, true, false])
        // Nur Eintraege (laufender Termin beim Nachholen): keine Karte
        var entries = L.passPlan([{ ev: early, minutes: [10], card: false }])
        compare(entries[0].card, false)
        compare(L.passPlan([]), [])
    }

    function test_prune_fired_ignores_garbage() {
        var t = now.getTime()
        compare(L.pruneFired({ a: t - 3 * 86400000, b: t, c: "x" }, t), { b: t })
    }

    function test_month_days() {
        var d = L.monthDays(2026, 12)
        compare(d.length, 42)
        compare(d[0], "2026-11-30")
        compare(d[41], "2027-01-10")
    }

    function test_months_between() {
        compare(L.monthsBetween("2027-03-30", "2027-04-02"), ["2027-03", "2027-04"])
    }

    // ---- Uebersicht der Notch: laufend + gleich (2 h), hoechstens 2 ----
    readonly property real twoHours: 2 * 3600000

    function titles(list) {
        return list.map(function(e) { return e.title })
    }

    function ov(events) {
        return L.overviewEvents(events.map(L.decorate), now.getTime(), twoHours, 2)
    }

    function test_overview_empty_when_nothing_in_window() {
        compare(ov([]), [])
        compare(ov([at("18:00", "19:00", [], "Spaeter")]), [])
    }

    function test_overview_running_first_then_next() {
        // Sortiert nach Beginn; der laufende beginnt ohnehin frueher
        var r = ov([at("16:00", "17:00", [], "Gleich"), at("15:00", "16:00", [], "Laeuft")])
        compare(titles(r), ["Laeuft", "Gleich"])
    }

    function test_overview_running_sorted_by_start() {
        // Zwei laufende verdraengen den naechsten
        var r = ov([at("15:30", "16:00", [], "Gleich"), at("15:10", "18:00", [], "Lang"),
                    at("14:00", "16:00", [], "Frueh")])
        compare(titles(r), ["Frueh", "Lang"])
    }

    function test_overview_max_two_of_twenty() {
        var list = []
        for (var i = 0; i < 20; i++)
            list.push(at("15:" + pad2(21 + i), "16:30", [], "T" + i))
        compare(titles(ov(list)), ["T0", "T1"])
    }

    function test_overview_window_edge() {
        // 15:20 + 2 h = 17:20: genau 2 h zaehlt, 2 h 1 min nicht
        compare(titles(ov([at("17:20", "18:00", [], "Grenze")])), ["Grenze"])
        compare(ov([at("17:21", "18:00", [], "Drueber")]), [])
    }

    function test_overview_excludes_all_day_and_ended() {
        compare(ov([allDayWith([]), at("14:00", "15:20", [], "Vorbei"), at("13:00", "14:00", [], "Lange her")]), [])
    }

    function test_overview_ties_keep_delivery_order() {
        var r = ov([at("16:00", "17:00", [], "B"), at("16:00", "16:30", [], "A"), at("16:00", "18:00", [], "C")])
        compare(titles(r), ["B", "A"])
        var run = ov([at("15:00", "17:00", [], "X"), at("15:00", "16:00", [], "Y")])
        compare(titles(run), ["X", "Y"])
    }
}
