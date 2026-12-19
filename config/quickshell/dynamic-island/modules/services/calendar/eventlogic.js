.pragma library

// Reine Rechenlogik fuer Termine: Tage, Wortlaute, Erinnerungszeiten.
// Keine Qt-Typen ausser Date. Tage werden immer ueber lokale Kalenderdaten
// gerechnet (new Date(y, m, d + n)), nie ueber 86 400 000 ms.

function pad2(n) {
    return (n < 10 ? "0" : "") + n;
}

function dayKey(d) {
    return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate());
}

function parseDay(key) {
    var m = /^(\d{4})-(\d{2})-(\d{2})/.exec(key);
    return new Date(parseInt(m[1], 10), parseInt(m[2], 10) - 1, parseInt(m[3], 10));
}

function addDays(key, n) {
    var d = parseDay(key);
    return dayKey(new Date(d.getFullYear(), d.getMonth(), d.getDate() + n));
}

// ISO mit Offset oder "JJJJ-MM-TT" (lokale Mitternacht) -> ms seit Epoche.
function parseTime(s) {
    if (typeof s !== "string") return NaN;
    if (/^\d{4}-\d{2}-\d{2}$/.test(s)) return parseDay(s).getTime();
    var m = /^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d+))?)?(Z|[+-]\d{2}:?\d{2})?$/.exec(s);
    if (m) {
        var y = parseInt(m[1], 10);
        var mo = parseInt(m[2], 10) - 1;
        var d = parseInt(m[3], 10);
        var hh = parseInt(m[4], 10);
        var mi = parseInt(m[5], 10);
        var ss = m[6] ? parseInt(m[6], 10) : 0;
        var ms = m[7] ? parseInt((m[7] + "000").substr(0, 3), 10) : 0;
        if (m[8]) {
            var off = 0;
            if (m[8] !== "Z") {
                var sign = m[8].charAt(0) === "-" ? -1 : 1;
                var oh = parseInt(m[8].substr(1, 2), 10);
                var om = parseInt(m[8].substr(m[8].length - 2, 2), 10);
                off = sign * (oh * 60 + om) * 60000;
            }
            return Date.UTC(y, mo, d, hh, mi, ss, ms) - off;
        }
        return new Date(y, mo, d, hh, mi, ss, ms).getTime();
    }
    return new Date(s).getTime();
}

function formatHM(ms) {
    var d = new Date(ms);
    return pad2(d.getHours()) + ":" + pad2(d.getMinutes());
}

function spanDays(ev) {
    var out = [];
    if (ev.allDay) {
        var startKey;
        if (typeof ev.start === "string" && /^\d{4}-\d{2}-\d{2}$/.test(ev.start)) {
            startKey = ev.start;
        } else {
            var allStartMs = parseTime(ev.start);
            if (!isFinite(allStartMs)) return [];
            startKey = dayKey(new Date(allStartMs));
        }
        var allEndMs = parseTime(ev.end);
        if (!isFinite(allEndMs)) return [startKey];
        var endKey = dayKey(new Date(allEndMs));
        if (endKey <= startKey) return [startKey];
        var k = startKey;
        while (k < endKey && out.length < 366) {
            out.push(k);
            k = addDays(k, 1);
        }
        return out;
    }
    var startMs = parseTime(ev.start);
    if (!isFinite(startMs)) return [];
    var endMs = parseTime(ev.end);
    if (!isFinite(endMs)) return [dayKey(new Date(startMs))];
    var firstKey = dayKey(new Date(startMs));
    var lastKey = endMs > startMs ? dayKey(new Date(endMs - 1)) : firstKey;
    var cur = firstKey;
    while (cur <= lastKey && out.length < 366) {
        out.push(cur);
        cur = addDays(cur, 1);
    }
    return out;
}

function decorate(ev) {
    var out = {};
    for (var k in ev) out[k] = ev[k];
    out.key = (ev.calendar || "") + "|" + ev.id;
    out.startMs = parseTime(ev.start);
    out.endMs = parseTime(ev.end);
    out.days = spanDays(ev);
    return out;
}

function indexByDay(events) {
    var idx = {};
    var list = events || [];
    for (var i = 0; i < list.length; i++) {
        var ev = list[i];
        var evd = (ev.startMs !== undefined && ev.days) ? ev : decorate(ev);
        for (var j = 0; j < evd.days.length; j++) {
            var day = evd.days[j];
            if (!idx[day]) idx[day] = [];
            idx[day].push({ ev: evd, i: i });
        }
    }
    for (var day in idx) {
        idx[day].sort(function(a, b) {
            if (a.ev.allDay !== b.ev.allDay) return a.ev.allDay ? -1 : 1;
            if (a.ev.startMs !== b.ev.startMs) return a.ev.startMs - b.ev.startMs;
            return a.i - b.i;
        });
        var sorted = [];
        for (var n = 0; n < idx[day].length; n++) sorted.push(idx[day][n].ev);
        idx[day] = sorted;
    }
    return idx;
}

function titleOf(ev, L) {
    return (ev.title !== undefined && ev.title !== null && ev.title !== "") ? ev.title : L.tr("(Ohne Titel)");
}

function timeLabel(ev, L) {
    if (ev.allDay) return L.tr("Ganztägig");
    var s = ev.startMs !== undefined ? ev.startMs : parseTime(ev.start);
    var e = ev.endMs !== undefined ? ev.endMs : parseTime(ev.end);
    return formatHM(s) + "–" + formatHM(e);
}

function dayHeading(day, today, L) {
    if (day === today) return L.tr("Heute");
    if (day === addDays(today, 1)) return L.tr("Morgen");
    var d = parseDay(day);
    return L.weekday(d) + " " + d.getDate() + ".";
}

function subline(ev, now, L) {
    var nowMs = now instanceof Date ? now.getTime() : now;
    var startMs = ev.startMs !== undefined ? ev.startMs : parseTime(ev.start);
    var startKey = dayKey(new Date(startMs));
    var nowKey = dayKey(new Date(nowMs));

    if (ev.allDay) {
        var base = L.tr("Ganztägig");
        if (startKey === nowKey) return base;
        if (startKey === addDays(nowKey, 1)) return base + " · " + L.tr("Morgen");
        var ad = parseDay(startKey);
        return base + " · " + L.weekday(ad) + " " + ad.getDate() + ".";
    }

    var hm = formatHM(startMs);
    var diffMs = startMs - nowMs;
    var phrase;
    var hasTime = false;

    if (diffMs <= 0) {
        phrase = L.tr("Jetzt");
    } else if (diffMs < 3600000) {
        var mins = Math.ceil(diffMs / 60000);
        if (mins < 1) mins = 1;
        if (mins > 59) mins = 59;
        phrase = L.tr("In") + " " + mins + " " + (mins === 1 ? L.tr("Minute") : L.tr("Minuten"));
    } else if (startKey === nowKey) {
        var hrs = Math.round(diffMs / 3600000);
        if (hrs < 1) hrs = 1;
        phrase = L.tr("In") + " " + hrs + " " + (hrs === 1 ? L.tr("Stunde") : L.tr("Stunden"));
    } else if (startKey === addDays(nowKey, 1)) {
        phrase = L.tr("Morgen um") + " " + hm;
        hasTime = true;
    } else {
        var sd = parseDay(startKey);
        phrase = L.tr("Am") + " " + L.weekday(sd) + " " + sd.getDate() + ". " + L.tr("um") + " " + hm;
        hasTime = true;
    }

    var parts = [phrase];
    if (!hasTime) parts.push(timeLabel(ev, L));
    if (ev.location) parts.push(ev.location);
    return parts.join(" · ");
}

function reminderMinutes(ev, lead) {
    if (lead === "google") {
        var r = ev.reminders || [];
        return r.slice();
    }
    if (ev.allDay) return [];
    var n = parseInt(lead, 10);
    if (isNaN(n)) return [];
    return [n];
}

function firedKey(ev, minutes) {
    return ev.id + "|" + ev.start + "|" + minutes;
}

function hasOwn(obj, key) {
    return !!obj && Object.prototype.hasOwnProperty.call(obj, key);
}

function eventStartMs(ev) {
    return ev.startMs !== undefined ? ev.startMs : parseTime(ev.start);
}

function eventEndMs(ev) {
    return ev.endMs !== undefined ? ev.endMs : parseTime(ev.end);
}

function due(events, lead, fired, from, to) {
    var out = [];
    var list = events || [];
    for (var i = 0; i < list.length; i++) {
        var ev = list[i];
        var startMs = eventStartMs(ev);
        var mins = reminderMinutes(ev, lead);
        for (var j = 0; j < mins.length; j++) {
            var m = mins[j];
            var at = startMs - m * 60000;
            if (!(from < at && at <= to)) continue;
            if (hasOwn(fired, firedKey(ev, m))) continue;
            out.push({ ev: ev, minutes: m, at: at, i: i });
        }
    }
    out.sort(function(a, b) {
        if (a.at !== b.at) return a.at - b.at;
        return a.i - b.i;
    });
    var res = [];
    for (var n = 0; n < out.length; n++) {
        res.push({ ev: out[n].ev, minutes: out[n].minutes, at: out[n].at });
    }
    return res;
}

function catchUp(events, lead, fired, now) {
    var nowMs = now instanceof Date ? now.getTime() : now;
    var out = [];
    var list = events || [];
    for (var i = 0; i < list.length; i++) {
        var ev = list[i];
        var startMs = eventStartMs(ev);
        var endMs = eventEndMs(ev);
        if (nowMs >= endMs) continue;
        var mins = reminderMinutes(ev, lead);
        var bestMinutes = null;
        var bestAt = null;
        var allMinutes = [];
        for (var j = 0; j < mins.length; j++) {
            var m = mins[j];
            var at = startMs - m * 60000;
            if (at > nowMs) continue;
            if (hasOwn(fired, firedKey(ev, m))) continue;
            allMinutes.push(m);
            if (bestAt === null || at > bestAt) {
                bestAt = at;
                bestMinutes = m;
            }
        }
        if (bestMinutes === null) continue;
        out.push({
            ev: ev,
            minutes: bestMinutes,
            allMinutes: allMinutes,
            kind: nowMs < startMs ? "card" : "entry"
        });
    }
    return out;
}

// Durchgang des Zeitgebers. Normal (hoechstens 90 s seit der letzten
// Pruefung): alles in (lastCheck, now] Faellige als Karte (due). Nach einem
// Zeitsprung (Standby, Uhr gestellt) gelten die Regeln vom Nachholen:
// je Termin hoechstens eine Meldung, Begonnenes nur als Eintrag, Vorbei
// nichts. lastCheck 0 (noch nie geprueft): nur der Augenblick.
// Rueckgabe { catchUp: bool, items: [{ ev, minutes: [..], card }] } fuer passPlan.
function checkPass(events, lead, fired, lastCheck, now) {
    if (lastCheck > 0 && now - lastCheck > 90000) {
        var c = catchUp(events, lead, fired, now);
        return {
            catchUp: true,
            items: c.map(function(r) {
                return { ev: r.ev, minutes: r.allMinutes, card: r.kind === "card" };
            })
        };
    }
    var from = lastCheck > 0 ? lastCheck : now;
    var d = due(events, lead, fired, from, now);
    return {
        catchUp: false,
        items: d.map(function(r) {
            return { ev: r.ev, minutes: [r.minutes], card: true };
        })
    };
}

// Ein Durchgang der Erinnerungen (Ergebnis von due oder catchUp, je Eintrag
// { ev, minutes: [..], card }) -> was gemeldet wird:
// - Derselbe Termin in zwei Kalendern (gleiche firedKeys) oder mehrmals
//   (gleicher key, mehrere Minuten faellig) zaehlt einmal; der zuerst
//   gelieferte bleibt, die Minuten werden vereinigt.
// - Hoechstens eine Karte: der frueheste Beginn, bei Gleichstand der zuerst
//   gelieferte. Alle anderen nur als Eintrag (card false).
// Rueckgabe in der Reihenfolge der Eingabe.
function passPlan(items) {
    var out = [];
    var byKey = {};
    var list = items || [];
    for (var i = 0; i < list.length; i++) {
        var it = list[i];
        var mins = it.minutes || [];
        var evKey = it.ev.key !== undefined ? "key:" + it.ev.key : "";
        var hit = evKey !== "" && hasOwn(byKey, evKey) ? byKey[evKey] : -1;
        for (var j = 0; j < mins.length && hit < 0; j++) {
            var k = firedKey(it.ev, mins[j]);
            if (hasOwn(byKey, k)) hit = byKey[k];
        }
        if (hit < 0) {
            hit = out.length;
            out.push({ ev: it.ev, minutes: [], card: false, want: !!it.card });
        } else if (it.card) {
            out[hit].want = true;
        }
        if (evKey !== "" && !hasOwn(byKey, evKey)) byKey[evKey] = hit;
        for (var n = 0; n < mins.length; n++) {
            var key = firedKey(it.ev, mins[n]);
            if (hasOwn(byKey, key)) continue;
            byKey[key] = hit;
            out[hit].minutes.push(mins[n]);
        }
    }
    var best = -1;
    for (var b = 0; b < out.length; b++) {
        if (!out[b].want) continue;
        if (best < 0 || eventStartMs(out[b].ev) < eventStartMs(out[best].ev)) best = b;
    }
    var res = [];
    for (var r = 0; r < out.length; r++)
        res.push({ ev: out[r].ev, minutes: out[r].minutes, card: r === best });
    return res;
}

// Zeitpunkt (ms) der naechsten noch nicht gemeldeten Erinnerung nach now,
// null wenn keine kommt
function nextDue(events, lead, fired, now) {
    var nowMs = now instanceof Date ? now.getTime() : now;
    var best = null;
    var list = events || [];
    for (var i = 0; i < list.length; i++) {
        var ev = list[i];
        var startMs = eventStartMs(ev);
        var mins = reminderMinutes(ev, lead);
        for (var j = 0; j < mins.length; j++) {
            var at = startMs - mins[j] * 60000;
            if (!(at > nowMs)) continue;
            if (hasOwn(fired, firedKey(ev, mins[j]))) continue;
            if (best === null || at < best) best = at;
        }
    }
    return best;
}

function countdown(events, lead, now) {
    var nowMs = now instanceof Date ? now.getTime() : now;
    var best = null;
    var list = events || [];
    for (var i = 0; i < list.length; i++) {
        var ev = list[i];
        if (ev.allDay) continue;
        if (reminderMinutes(ev, lead).length === 0) continue;
        var startMs = eventStartMs(ev);
        if (nowMs < startMs - 3600000 || nowMs >= startMs + 60000) continue;
        if (best === null || startMs < best.startMs) {
            best = { ev: ev, startMs: startMs };
        }
    }
    if (best === null) return null;
    var label = nowMs >= best.startMs
        ? "now"
        : Math.ceil((best.startMs - nowMs) / 60000) + " min";
    return { ev: best.ev, label: label };
}

// Termine fuer die Uebersicht der Notch: laufende und solche, die innerhalb
// von windowMs beginnen (startMs <= now + windowMs, endMs > now). Ganztaegige
// und vorbei nie. Laufende zuerst, dann die naechsten, jeweils nach Beginn,
// bei Gleichstand in der Reihenfolge der Eingabe. Hoechstens max Eintraege.
function overviewEvents(events, now, windowMs, max) {
    var nowMs = now instanceof Date ? now.getTime() : now;
    var hits = [];
    var list = events || [];
    for (var i = 0; i < list.length; i++) {
        var ev = list[i];
        if (ev.allDay) continue;
        var startMs = eventStartMs(ev);
        var endMs = eventEndMs(ev);
        if (!(endMs > nowMs) || !(startMs <= nowMs + windowMs)) continue;
        hits.push({ ev: ev, startMs: startMs, running: startMs <= nowMs, i: i });
    }
    hits.sort(function(a, b) {
        if (a.running !== b.running) return a.running ? -1 : 1;
        if (a.startMs !== b.startMs) return a.startMs - b.startMs;
        return a.i - b.i;
    });
    var out = [];
    for (var n = 0; n < hits.length && n < max; n++) out.push(hits[n].ev);
    return out;
}

function pruneFired(fired, now) {
    var nowMs = now instanceof Date ? now.getTime() : now;
    var out = {};
    if (!fired || typeof fired !== "object") return out;
    for (var k in fired) {
        if (!hasOwn(fired, k)) continue;
        var v = fired[k];
        if (typeof v !== "number" || !isFinite(v)) continue;
        if (nowMs > v + 2 * 86400000) continue;
        out[k] = v;
    }
    return out;
}

function monthDays(year, month) {
    var first = new Date(year, month - 1, 1);
    var offset = (first.getDay() + 6) % 7; // Montag = 0
    var out = [];
    for (var i = 0; i < 42; i++) {
        out.push(dayKey(new Date(year, month - 1, 1 - offset + i)));
    }
    return out;
}

function monthsBetween(from, to) {
    var a = from.substr(0, 7).split("-");
    var b = to.substr(0, 7).split("-");
    var y = parseInt(a[0], 10);
    var m = parseInt(a[1], 10);
    var ey = parseInt(b[0], 10);
    var em = parseInt(b[1], 10);
    var out = [];
    while (y < ey || (y === ey && m <= em)) {
        out.push(y + "-" + pad2(m));
        m++;
        if (m > 12) {
            m = 1;
            y++;
        }
    }
    return out;
}
