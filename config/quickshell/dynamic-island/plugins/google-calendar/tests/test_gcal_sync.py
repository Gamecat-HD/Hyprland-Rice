"""Tests fuer Abgleich (`sync`), Kalenderliste, Auswahl und `normalize`.

Google ist FakeGoogle auf 127.0.0.1. Die Uhr steht fest auf
2026-12-19 12:00 lokal. Damit die Tests nicht von der Zeitzone des
Rechners abhaengen, pinnt setUp `TZ=Europe/Berlin` (mit `time.tzset()`)
und stellt danach den alten Wert wieder her; `local_zone()` liest `TZ`
zuerst, das lokale Fenster rechnet ueber die C-Zeitzone (tzset).
"""

import contextlib
import io
import os
import socket
import tempfile
import time
import unittest
import unittest.mock
from datetime import datetime
from pathlib import Path
from urllib.parse import parse_qs, quote, urlsplit

from fakegoogle import FakeGoogle  # noqa: I001

import gcal  # noqa: E402
from gcal import (  # noqa: E402
    AuthError,
    Endpoints,
    Helper,
    NetError,
    Paths,
    local_zone,
    normalize,
    read_json,
    write_private,
)

CLIENT = {"installed": {"client_id": "id-1", "client_secret": "secret-1"}}
LIST_PATH = "/calendar/v3/users/me/calendarList"
ME = "ich@example.org"
TEAM = "team-geheim@group.calendar.google.com"
HOLI = "feiertage@group.v.calendar.google.com"
CAL_ITEMS = [
    {"id": ME, "summary": ME, "backgroundColor": "#4285f4", "primary": True,
     "selected": True, "accessRole": "owner"},
    {"id": TEAM, "summary": "Team", "summaryOverride": "Mein Team", "backgroundColor": "#0b8043",
     "selected": True, "accessRole": "writer"},
    {"id": HOLI, "summary": "Feiertage", "backgroundColor": "#d50000", "accessRole": "reader"},
]


def events_path(cal: str) -> str:
    return "/calendar/v3/calendars/" + quote(cal, safe="") + "/events"


def timed(eid: str, title: str, start="2026-12-19T15:30:00+01:00", end="2026-12-19T16:30:00+01:00",
          **extra) -> dict:
    item = {"id": eid, "etag": '"et-' + eid + '"', "status": "confirmed", "summary": title,
            "start": {"dateTime": start, "timeZone": "Europe/Berlin"},
            "end": {"dateTime": end, "timeZone": "Europe/Berlin"},
            "htmlLink": "https://www.google.com/calendar/event?eid=" + eid,
            "reminders": {"useDefault": True}, "eventType": "default",
            "organizer": {"self": True}}
    item.update(extra)
    return item


ITEM_SERIES_WITH_REMINDER_OVERRIDES = timed(
    "abc_20261219T143000Z", "Stand-up", location="Raum 3",
    recurringEventId="abc",
    originalStartTime={"dateTime": "2026-12-19T15:30:00+01:00", "timeZone": "Europe/Berlin"},
    reminders={"useDefault": False, "overrides": [{"method": "popup", "minutes": 10}]},
    attendees=[{"self": True, "responseStatus": "accepted"}],
)
CAL = {"id": ME, "defaultReminders": [{"method": "popup", "minutes": 30}]}


class SyncBase(unittest.TestCase):
    def setUp(self):
        env = unittest.mock.patch.dict(os.environ, {"no_proxy": "127.0.0.1,localhost",
                                                    "NO_PROXY": "127.0.0.1,localhost",
                                                    "TZ": "Europe/Berlin"})
        env.start()
        time.tzset()
        self.addCleanup(time.tzset)             # nach env.stop: alte Zone zurueck
        self.addCleanup(env.stop)
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.paths = Paths.from_home(Path(self.tmp.name))
        self.fake = FakeGoogle()
        self.fake.__enter__()
        self.addCleanup(self.fake.__exit__, None, None, None)
        self.ep = self.fake.endpoints()
        self.err = io.StringIO()
        redirect = contextlib.redirect_stderr(self.err)
        redirect.__enter__()
        self.addCleanup(redirect.__exit__, None, None, None)
        self.now = [datetime(2026, 12, 19, 12, 0).timestamp()]
        write_private(self.paths.state / "client.json", CLIENT)
        write_private(self.paths.state / "token.json",
                      {"refresh_token": "R-1", "account": ME, "invalid": False})

    def helper(self, ep: Endpoints | None = None) -> Helper:
        return Helper(self.paths, ep or self.ep, clock=lambda: self.now[0])

    def queue_auth(self):
        self.fake.queue("POST", "/token", 200, {"access_token": "AT-1", "expires_in": 3600})

    def queue_list(self, items=None):
        self.fake.queue("GET", LIST_PATH, 200, {"items": CAL_ITEMS if items is None else items})

    def queue_events(self, cal, items, etag=None, status=200, **extra):
        body = None if status == 304 else {"items": items, "accessRole": "owner",
                                           "defaultReminders": [{"method": "popup", "minutes": 30}],
                                           **extra}
        headers = {"ETag": etag} if etag else {}
        self.fake.queue("GET", events_path(cal), status, body, headers)

    def requests_to(self, path):
        return [r for r in self.fake.requests if urlsplit(r["path"]).path == path]

    def query(self, req) -> dict:
        return {k: v[0] for k, v in parse_qs(urlsplit(req["path"]).query).items()}

    def sync(self, h, force=False):
        return h.handle({"id": 1, "cmd": "sync", "force": force})

    def dead_endpoints(self) -> Endpoints:
        with socket.socket() as s:                        # freier Port, auf dem niemand lauscht
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
        base = f"http://127.0.0.1:{port}"
        return Endpoints(auth="", token=base + "/token", revoke="", api=base + "/calendar/v3")

    def write_cache(self, events, updated="2026-12-19T11:55:00+01:00"):
        write_private(self.paths.cache / "events.json", {
            "updated": updated, "from": "2026-12-12", "to": "2027-02-17",
            "etags": {ME: '"e1"'}, "events": events})
        write_private(self.paths.cache / "calendarlist.json",
                      {"fetched": self.now[0] - 60, "items": CAL_ITEMS})


class SyncTest(SyncBase):
    def full_sync(self, h, force=False):
        self.queue_auth()
        self.queue_list()
        self.queue_events(ME, [timed("m1", "Zahnarzt")], etag='"e-me"')
        self.queue_events(TEAM, [timed("t1", "Teamrunde")], etag='"e-team"')
        return self.sync(h, force)

    def test_sync_window_and_params(self):
        self.assertEqual(local_zone(), "Europe/Berlin")
        res = self.full_sync(self.helper())
        self.assertTrue(res["ok"], res)
        self.assertEqual((res["from"], res["to"], res["stale"], res["error"]),
                         ("2026-12-12", "2027-02-17", False, ""))
        self.assertEqual(res["updated"], "2026-12-19T12:00:00+01:00")
        q = self.query(self.requests_to(events_path(ME))[0])
        self.assertEqual(q["timeMin"], "2026-12-12T00:00:00+01:00")
        self.assertEqual(q["timeMax"], "2027-02-17T00:00:00+01:00")
        self.assertEqual((q["singleEvents"], q["orderBy"], q["timeZone"]),
                         ("true", "startTime", "Europe/Berlin"))
        self.assertIn("defaultReminders", q["fields"])
        self.assertIn("accessRole", q["fields"])
        for never in ("description", "conferenceData", "attachments", "extendedProperties",
                      "email", "displayName", "recurrence"):
            self.assertNotIn(never, q["fields"])
        self.assertIn("attendees(self,responseStatus)", q["fields"])
        self.assertIn("organizer(self)", q["fields"])
        lq = self.query(self.requests_to(LIST_PATH)[0])
        self.assertEqual(lq["fields"],
                         "items(id,summary,summaryOverride,backgroundColor,primary,selected,accessRole),"
                         "nextPageToken")
        self.assertEqual(sorted(e["id"] for e in res["events"]), ["m1", "t1"])
        self.assertEqual({c["id"]: (c["name"], c["color"], c["primary"], c["role"], c["shown"])
                          for c in res["calendars"]},
                         {ME: (ME, "#4285f4", True, "owner", True),
                          TEAM: ("Mein Team", "#0b8043", False, "writer", True),
                          HOLI: ("Feiertage", "#d50000", False, "reader", False)})
        cache = read_json(self.paths.cache / "events.json")
        self.assertEqual((cache["updated"], cache["from"], cache["to"], cache["etags"]),
                         (res["updated"], "2026-12-12", "2027-02-17", {ME: '"e-me"', TEAM: '"e-team"'}))
        self.assertEqual(cache["events"], res["events"])
        self.assertEqual(read_json(self.paths.cache / "calendarlist.json"),
                         {"fetched": self.now[0], "items": CAL_ITEMS})

    def test_window_counts_local_days_across_dst(self):
        # 2026-03-26 12:00: timeMin 03-19 (+01:00), timeMax 05-25 (+02:00), beide lokale Mitternacht
        self.now[0] = datetime(2026, 3, 26, 12, 0).timestamp()
        res = self.full_sync(self.helper())
        q = self.query(self.requests_to(events_path(ME))[0])
        self.assertEqual((q["timeMin"], q["timeMax"]),
                         ("2026-03-19T00:00:00+01:00", "2026-05-25T00:00:00+02:00"))
        self.assertEqual((res["from"], res["to"]), ("2026-03-19", "2026-05-25"))

    def test_calendar_list_only_hourly(self):
        h = self.helper()
        self.full_sync(h)
        self.now[0] += 600
        self.queue_events(ME, [], status=304)
        self.queue_events(TEAM, [], status=304)
        self.assertEqual(self.sync(h)["stale"], False)
        self.assertEqual(len(self.requests_to(LIST_PATH)), 1)
        self.queue_list()
        self.queue_events(ME, [], status=304)
        self.queue_events(TEAM, [], status=304)
        self.assertEqual(self.sync(h, force=True)["stale"], False)
        self.assertEqual(len(self.requests_to(LIST_PATH)), 2)
        self.now[0] += 3600
        self.queue_auth()                       # Access-Token ist abgelaufen
        self.queue_list()
        self.queue_events(ME, [], status=304)
        self.queue_events(TEAM, [], status=304)
        res = self.sync(h)
        self.assertEqual((res["ok"], res["stale"]), (True, False))
        self.assertEqual(len(self.requests_to(LIST_PATH)), 3)

    def test_paging_follows_next_page_token(self):
        self.queue_auth()
        self.queue_list([CAL_ITEMS[0]])
        self.queue_events(ME, [timed("p1", "Eins")], etag='"e1"', nextPageToken="seite-2")
        self.queue_events(ME, [timed("p2", "Zwei")])
        res = self.sync(self.helper())
        self.assertEqual([e["id"] for e in res["events"]], ["p1", "p2"])
        reqs = self.requests_to(events_path(ME))
        self.assertEqual(len(reqs), 2)
        self.assertNotIn("pageToken", self.query(reqs[0]))
        q2 = self.query(reqs[1])
        self.assertEqual(q2["pageToken"], "seite-2")
        self.assertEqual(q2["timeMin"], "2026-12-12T00:00:00+01:00")
        self.assertIsNone(reqs[1]["headers"]["If-None-Match"])
        self.assertEqual(read_json(self.paths.cache / "events.json")["etags"], {ME: '"e1"'})

    def test_304_keeps_cached_events(self):
        h = self.helper()
        first = self.full_sync(h)
        self.now[0] += 300
        self.queue_events(ME, [], status=304)
        self.queue_events(TEAM, [timed("t2", "Neu")], etag='"e-team-2"')
        res = self.sync(h)
        self.assertEqual(self.requests_to(events_path(ME))[-1]["headers"]["If-None-Match"], '"e-me"')
        self.assertEqual(self.requests_to(events_path(TEAM))[-1]["headers"]["If-None-Match"], '"e-team"')
        self.assertEqual([e["id"] for e in res["events"] if e["calendar"] == ME],
                         [e["id"] for e in first["events"] if e["calendar"] == ME])
        self.assertEqual([e["id"] for e in res["events"] if e["calendar"] == TEAM], ["t2"])
        self.assertEqual(read_json(self.paths.cache / "events.json")["etags"],
                         {ME: '"e-me"', TEAM: '"e-team-2"'})
        self.assertFalse(res["stale"])

    def test_etag_not_sent_when_window_moved(self):
        h = self.helper()
        self.full_sync(h)
        self.now[0] += 86400                    # neuer Tag, neues Fenster
        self.queue_auth()
        self.queue_list()
        self.queue_events(ME, [timed("m2", "Neu")], etag='"e-me-2"')
        self.queue_events(TEAM, [], etag='"e-team-2"')
        res = self.sync(h)
        self.assertTrue(res["ok"], res)
        self.assertIsNone(self.requests_to(events_path(ME))[-1]["headers"]["If-None-Match"])
        self.assertEqual((res["from"], res["to"]), ("2026-12-13", "2027-02-18"))

    def test_hidden_calendar_not_fetched(self):
        h = self.helper()
        self.assertEqual(h.handle({"id": 1, "cmd": "show", "calendar": TEAM, "on": False}), {"ok": True})
        self.assertEqual(read_json(self.paths.state / "calendars.json"),
                         {"shown": {TEAM: False}, "lastUsed": ""})
        self.queue_auth()
        self.queue_list()
        self.queue_events(ME, [timed("m1", "Zahnarzt")])
        res = self.sync(h)
        self.assertEqual(self.requests_to(events_path(TEAM)), [])
        self.assertEqual([e["calendar"] for e in res["events"]], [ME])
        self.assertFalse({c["id"]: c["shown"] for c in res["calendars"]}[TEAM])

    def test_selection_default_is_google_selected(self):
        h = self.helper()
        self.assertEqual(h.handle({"id": 1, "cmd": "calendars"}), {"ok": True, "calendars": []})
        self.full_sync(h)
        self.assertEqual(self.requests_to(events_path(HOLI)), [])
        cals = h.handle({"id": 2, "cmd": "calendars"})
        self.assertTrue(cals["ok"])
        self.assertEqual({c["id"]: c["shown"] for c in cals["calendars"]}, {ME: True, TEAM: True, HOLI: False})
        self.assertEqual(h.handle({"id": 3, "cmd": "show", "calendar": HOLI, "on": True}), {"ok": True})
        self.assertEqual(h.handle({"id": 4, "cmd": "show", "calendar": ME, "on": False}), {"ok": True})
        cals = h.handle({"id": 5, "cmd": "calendars"})
        self.assertEqual({c["id"]: c["shown"] for c in cals["calendars"]}, {ME: False, TEAM: True, HOLI: True})

    def test_show_keeps_last_used_and_rejects_bad_fields(self):
        write_private(self.paths.state / "calendars.json", {"shown": {ME: True}, "lastUsed": TEAM})
        h = self.helper()
        self.assertEqual(h.handle({"id": 1, "cmd": "show", "calendar": HOLI, "on": True}), {"ok": True})
        self.assertEqual(read_json(self.paths.state / "calendars.json"),
                         {"shown": {ME: True, HOLI: True}, "lastUsed": TEAM})
        for bad in ({"calendar": "", "on": True}, {"calendar": HOLI, "on": "ja"}, {"on": True}):
            self.assertEqual(h.handle({"id": 2, "cmd": "show", **bad}), {"ok": False, "error": "api"})

    def test_network_error_returns_stale_cache(self):
        cached = normalize(timed("m1", "Zahnarzt"), CAL)
        self.write_cache([cached])
        res = self.sync(self.helper(self.dead_endpoints()))
        self.assertEqual((res["ok"], res["stale"], res["error"]), (True, True, "network"))
        self.assertEqual(res["events"], [cached])
        self.assertEqual(res["updated"], "2026-12-19T11:55:00+01:00")
        self.assertEqual((res["from"], res["to"]), ("2026-12-12", "2027-02-17"))
        self.assertEqual(len(res["calendars"]), 3)

    def test_stale_cache_leaves_out_hidden_calendars(self):
        self.write_cache([normalize(timed("m1", "A"), CAL), normalize(timed("t1", "B"), {"id": TEAM})])
        write_private(self.paths.state / "calendars.json", {"shown": {TEAM: False}, "lastUsed": ""})
        res = self.sync(self.helper(self.dead_endpoints()))
        self.assertEqual([e["id"] for e in res["events"]], ["m1"])

    def test_network_error_without_cache(self):
        res = self.sync(self.helper(self.dead_endpoints()))
        self.assertEqual((res["ok"], res["stale"], res["error"], res["events"]),
                         (False, False, "network", []))

    def test_api_error_returns_stale_cache(self):
        self.write_cache([normalize(timed("m1", "Zahnarzt"), CAL)])
        self.queue_auth()
        self.fake.queue("GET", events_path(ME), 503, {})
        res = self.sync(self.helper())
        self.assertEqual((res["ok"], res["stale"], res["error"], len(res["events"])), (True, True, "api", 1))

    def test_invalid_grant_is_auth(self):
        # Anmeldung abgelaufen: keine Termine, auch nicht aus dem Cache (Spec "Fehler").
        self.write_cache([normalize(timed("m1", "Zahnarzt"), CAL)])
        self.fake.queue("POST", "/token", 400, {"error": "invalid_grant"})
        res = self.sync(self.helper())
        self.assertEqual((res["ok"], res["error"], res["events"]), (False, "auth", []))
        self.assertTrue(read_json(self.paths.state / "token.json")["invalid"])

    def test_without_client_is_setup(self):
        (self.paths.state / "client.json").unlink()
        res = self.sync(self.helper())
        self.assertEqual((res["ok"], res["error"]), (False, "setup"))
        self.assertEqual(self.fake.requests, [])

    def test_filters(self):
        self.queue_auth()
        self.queue_list([CAL_ITEMS[0]])
        self.queue_events(ME, [
            timed("ok1", "Bleibt"),
            timed("c1", "Abgesagt", status="cancelled"),
            timed("d1", "Abgelehnt", attendees=[{"self": True, "responseStatus": "declined"},
                                                {"responseStatus": "accepted"}]),
            timed("w1", "Zuhause", eventType="workingLocation"),
            timed("ok2", "Andere lehnen ab", attendees=[{"self": True, "responseStatus": "accepted"},
                                                        {"responseStatus": "declined"}]),
        ])
        res = self.sync(self.helper())
        self.assertEqual([e["id"] for e in res["events"]], ["ok1", "ok2"])
        self.assertTrue(res["events"][1]["guests"])

    def test_months_older_than_30_days_removed(self):
        months = self.paths.cache / "months"
        write_private(months / "2026-01.json", {"fetched": 0, "lastShown": self.now[0] - 31 * 86400,
                                                "events": []})
        write_private(months / "2026-02.json", {"fetched": 0, "lastShown": self.now[0] - 29 * 86400,
                                                "events": []})
        self.full_sync(self.helper())
        self.assertFalse((months / "2026-01.json").exists())
        self.assertTrue((months / "2026-02.json").exists())

    def test_no_titles_in_stderr(self):
        self.queue_auth()
        self.queue_list()
        self.queue_events(ME, [timed("m1", "Geheimer Termin", location="Geheimer Ort")])
        self.fake.queue("GET", events_path(TEAM), 500, {"error": {"message": "Geheimer Termin"}})
        res = self.sync(self.helper())
        self.assertEqual((res["ok"], res["error"]), (False, "api"))
        log = self.err.getvalue()
        self.assertIn("500", log)
        for secret in ("Geheim", ME, TEAM, "team-geheim", quote(TEAM, safe="")):
            self.assertNotIn(secret, log)

    def test_handle_honours_error_code(self):
        h = self.helper()
        for exc, code in ((NetError(), "network"), (AuthError(), "auth"), (KeyError("x"), "api")):
            def boom(msg, exc=exc):
                raise exc
            h._commands["boom"] = boom
            self.assertEqual(h.handle({"id": 1, "cmd": "boom"}), {"ok": False, "error": code})

    def test_stale_cache_unknown_calendar_not_shown(self):
        ohne_liste = "geloescht@group.calendar.google.com"
        self.write_cache([normalize(timed("m1", "A"), CAL),
                          normalize(timed("u1", "Unbekannt"), {"id": ohne_liste})])
        res = self.sync(self.helper(self.dead_endpoints()))
        self.assertEqual((res["ok"], res["stale"], res["error"]), (True, True, "network"))
        self.assertEqual([e["id"] for e in res["events"]], ["m1"])

    def test_stale_cache_uses_selection_for_unlisted_calendar(self):
        ohne_liste = "geloescht@group.calendar.google.com"
        self.write_cache([normalize(timed("u1", "Auswahl"), {"id": ohne_liste})])
        write_private(self.paths.state / "calendars.json",
                      {"shown": {ohne_liste: True}, "lastUsed": ""})
        res = self.sync(self.helper(self.dead_endpoints()))
        self.assertEqual([e["id"] for e in res["events"]], ["u1"])

    def test_sync_local_zone_asked_once(self):
        with unittest.mock.patch("gcal.local_zone", wraps=local_zone) as zone:
            res = self.full_sync(self.helper())
        self.assertTrue(res["ok"], res)
        self.assertEqual(zone.call_count, 1)


class NormalizeTest(unittest.TestCase):
    def test_normalize_full_event(self):
        ev = normalize(ITEM_SERIES_WITH_REMINDER_OVERRIDES, CAL)
        self.assertEqual(ev["series"], "abc")
        self.assertEqual(ev["reminders"], [10])
        self.assertEqual(ev["reminderMode"], "custom")
        self.assertFalse(ev["guests"])
        self.assertEqual(ev, {
            "id": "abc_20261219T143000Z", "calendar": ME, "title": "Stand-up", "location": "Raum 3",
            "allDay": False, "start": "2026-12-19T15:30:00+01:00", "end": "2026-12-19T16:30:00+01:00",
            "timeZone": "Europe/Berlin", "etag": '"et-abc_20261219T143000Z"',
            "link": "https://www.google.com/calendar/event?eid=abc_20261219T143000Z",
            "series": "abc", "originalStart": "2026-12-19T15:30:00+01:00",
            "own": True, "guests": False, "kind": "default",
            "reminders": [10], "reminderMode": "custom",
        })

    def test_normalize_minimal_event(self):       # Review Focus 5
        ev = normalize({"id": "x", "etag": "e", "start": {"date": "2026-12-19"}, "end": {"date": "2026-12-20"},
                        "reminders": {"useDefault": True}},
                       {"id": "c", "defaultReminders": [{"method": "popup", "minutes": 30}]})
        self.assertEqual((ev["title"], ev["location"], ev["allDay"], ev["own"], ev["reminders"], ev["reminderMode"]),
                         ("", "", True, True, [30], "default"))
        self.assertEqual((ev["start"], ev["end"], ev["timeZone"], ev["series"], ev["originalStart"],
                          ev["link"], ev["kind"], ev["guests"]),
                         ("2026-12-19", "2026-12-20", "", "", "", "", "default", False))

    def test_normalize_odd_fields(self):
        cal = {"id": "c"}
        base = {"id": "x", "etag": "e", "start": {"date": "2026-12-19"}, "end": {"date": "2026-12-20"}}
        self.assertEqual(normalize({**base, "reminders": {"useDefault": False}}, cal)["reminders"], [])
        self.assertEqual(normalize({**base, "reminders": {"useDefault": False}}, cal)["reminderMode"], "custom")
        self.assertEqual(normalize(base, cal)["reminderMode"], "default")      # reminders fehlt
        self.assertEqual(normalize(base, cal)["reminders"], [])                # kein Standard bekannt
        self.assertFalse(normalize({**base, "organizer": {}}, cal)["own"])     # organizer ohne self
        self.assertTrue(normalize({**base, "attendees": [{"responseStatus": "accepted"}]}, cal)["guests"])
        self.assertIsNone(normalize({"id": "x", "start": {}, "end": {}}, cal))
        self.assertIsNone(normalize("kein Termin", cal))

    def test_reminder_mode_other(self):
        cal = {"id": "c", "defaultReminders": [{"method": "popup", "minutes": 30}]}
        base = {"id": "x", "etag": "e", "start": {"date": "2026-12-19"}, "end": {"date": "2026-12-20"}}
        two = normalize({**base, "reminders": {"useDefault": False, "overrides": [
            {"method": "popup", "minutes": 10}, {"method": "popup", "minutes": 60}]}}, cal)
        self.assertEqual((two["reminders"], two["reminderMode"]), ([10, 60], "other"))
        mail = normalize({**base, "reminders": {"useDefault": False, "overrides": [
            {"method": "email", "minutes": 1440}]}}, cal)
        self.assertEqual((mail["reminders"], mail["reminderMode"]), ([], "other"))
        mixed_default = normalize({**base, "reminders": {"useDefault": True}},
                                  {"id": "c", "defaultReminders": [{"method": "email", "minutes": 10},
                                                                   {"method": "popup", "minutes": 5}]})
        self.assertEqual((mixed_default["reminders"], mixed_default["reminderMode"]), ([5], "default"))


class ZoneTest(unittest.TestCase):
    def test_local_zone_falls_back(self):
        with unittest.mock.patch.dict(os.environ, {"TZ": "Kein/Ort"}):
            with unittest.mock.patch("gcal._zone_from_system", return_value=""):
                self.assertEqual(local_zone(), "UTC")
            with unittest.mock.patch("gcal._zone_from_system", return_value="America/New_York"):
                self.assertEqual(local_zone(), "America/New_York")
        with unittest.mock.patch.dict(os.environ, {"TZ": ":Asia/Tokyo"}):
            self.assertEqual(local_zone(), "Asia/Tokyo")

    def test_zone_from_system_strips_posix_and_right(self):
        for target, expected in (
                ("/usr/share/zoneinfo/posix/Europe/Berlin", "Europe/Berlin"),
                ("/usr/share/zoneinfo/right/America/New_York", "America/New_York"),
                ("/usr/share/zoneinfo/Europe/Berlin", "Europe/Berlin")):
            with unittest.mock.patch("gcal.os.path.realpath", return_value=target):
                self.assertEqual(gcal._zone_from_system(), expected)
                with unittest.mock.patch.dict(os.environ, {"TZ": ""}):
                    self.assertEqual(local_zone(), expected)


if __name__ == "__main__":
    unittest.main()
