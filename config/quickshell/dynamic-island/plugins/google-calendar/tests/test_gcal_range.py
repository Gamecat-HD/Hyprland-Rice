"""Tests fuer das Nachladen ganzer Monate (`range`).

Google ist FakeGoogle auf 127.0.0.1. Die Uhr steht fest auf
2026-12-19 12:00 lokal; setUp pinnt `TZ=Europe/Berlin` (mit `time.tzset()`)
wie in test_gcal_sync.py.
"""

import contextlib
import io
import os
import socket
import stat
import tempfile
import time
import unittest
import unittest.mock
from datetime import datetime
from pathlib import Path
from urllib.parse import parse_qs, quote, urlsplit

from fakegoogle import FakeGoogle  # noqa: I001

from gcal import (  # noqa: E402
    Endpoints,
    Helper,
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


def timed(eid: str, title: str, start="2027-03-30T15:30:00+02:00", end="2027-03-30T16:30:00+02:00",
          **extra) -> dict:
    item = {"id": eid, "etag": '"et-' + eid + '"', "status": "confirmed", "summary": title,
            "start": {"dateTime": start, "timeZone": "Europe/Berlin"},
            "end": {"dateTime": end, "timeZone": "Europe/Berlin"},
            "htmlLink": "https://www.google.com/calendar/event?eid=" + eid,
            "reminders": {"useDefault": True}, "eventType": "default",
            "organizer": {"self": True}}
    item.update(extra)
    return item


CAL = {"id": ME, "defaultReminders": [{"method": "popup", "minutes": 30}]}


class RangeBase(unittest.TestCase):
    def setUp(self):
        env = unittest.mock.patch.dict(os.environ, {"no_proxy": "127.0.0.1,localhost",
                                                    "NO_PROXY": "127.0.0.1,localhost",
                                                    "TZ": "Europe/Berlin"})
        env.start()
        time.tzset()
        self.addCleanup(time.tzset)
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

    def queue_events(self, cal, items, status=200, **extra):
        body = None if status == 304 else {"items": items, "accessRole": "owner",
                                           "defaultReminders": [{"method": "popup", "minutes": 30}],
                                           **extra}
        self.fake.queue("GET", events_path(cal), status, body)

    def requests_to(self, path):
        return [r for r in self.fake.requests if urlsplit(r["path"]).path == path]

    def query(self, req) -> dict:
        return {k: v[0] for k, v in parse_qs(urlsplit(req["path"]).query).items()}

    def range_call(self, h, frm, to):
        return h.handle({"id": 1, "cmd": "range", "from": frm, "to": to})

    def month_file(self, key):
        return self.paths.cache / "months" / (key + ".json")

    def write_month(self, key, fetched, last_shown, events):
        write_private(self.month_file(key), {"fetched": fetched, "lastShown": last_shown,
                                             "events": events})

    def write_list(self, fetched=None):
        write_private(self.paths.cache / "calendarlist.json",
                      {"fetched": self.now[0] if fetched is None else fetched, "items": CAL_ITEMS})

    def dead_endpoints(self) -> Endpoints:
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
        base = f"http://127.0.0.1:{port}"
        return Endpoints(auth="", token=base + "/token", revoke="", api=base + "/calendar/v3")


class RangeTest(RangeBase):
    def test_range_fetches_whole_months(self):
        self.assertEqual(local_zone(), "Europe/Berlin")
        res = self.range_call(self._prepared(), "2027-03-30", "2027-04-02")
        self.assertTrue(res["ok"], res)
        self.assertEqual((res["from"], res["to"], res["stale"], res["error"]),
                         ("2027-03-01", "2027-05-01", False, ""))
        reqs = self.requests_to(events_path(ME))
        self.assertEqual(len(reqs), 2)
        q1, q2 = self.query(reqs[0]), self.query(reqs[1])
        # Maerz 2027: Beginn noch +01:00, ab 28.03. Sommerzeit (+02:00)
        self.assertEqual((q1["timeMin"], q1["timeMax"]),
                         ("2027-03-01T00:00:00+01:00", "2027-04-01T00:00:00+02:00"))
        self.assertEqual((q2["timeMin"], q2["timeMax"]),
                         ("2027-04-01T00:00:00+02:00", "2027-05-01T00:00:00+02:00"))
        for q in (q1, q2):
            self.assertEqual((q["singleEvents"], q["orderBy"], q["timeZone"]),
                             ("true", "startTime", "Europe/Berlin"))
            self.assertIn("defaultReminders", q["fields"])
            self.assertIn("attendees(self,responseStatus)", q["fields"])
            for never in ("description", "conferenceData", "attachments", "extendedProperties"):
                self.assertNotIn(never, q["fields"])
        self.assertIsNone(reqs[0]["headers"]["If-None-Match"])
        self.assertEqual(len(self.requests_to(events_path(TEAM))), 2)
        self.assertEqual(self.requests_to(events_path(HOLI)), [])     # nicht ausgewaehlt
        self.assertEqual(sorted(e["id"] for e in res["events"]),
                         ["m-apr", "m-mar", "t-apr", "t-mar"])
        march = read_json(self.month_file("2027-03"))
        april = read_json(self.month_file("2027-04"))
        self.assertEqual((march["fetched"], march["lastShown"]), (self.now[0], self.now[0]))
        self.assertEqual((april["fetched"], april["lastShown"]), (self.now[0], self.now[0]))
        self.assertEqual(sorted(e["id"] for e in march["events"]), ["m-mar", "t-mar"])
        self.assertEqual(sorted(e["id"] for e in april["events"]), ["m-apr", "t-apr"])

    def _prepared(self):
        self.queue_auth()
        self.queue_list()
        for cal, prefix in ((ME, "m"), (TEAM, "t")):
            self.queue_events(cal, [timed(prefix + "-mar", "Maerz", start="2027-03-30T10:00:00+02:00",
                                          end="2027-03-30T11:00:00+02:00")])
            self.queue_events(cal, [timed(prefix + "-apr", "April", start="2027-04-01T10:00:00+02:00",
                                          end="2027-04-01T11:00:00+02:00")])
        return self.helper()

    def test_range_fresh_month_from_cache(self):
        h = self.helper()
        self.queue_auth()
        self.queue_list()
        self.queue_events(ME, [timed("m1", "Mai", start="2027-05-10T10:00:00+02:00",
                                     end="2027-05-10T11:00:00+02:00")])
        self.queue_events(TEAM, [timed("t1", "Team Mai", start="2027-05-11T10:00:00+02:00",
                                       end="2027-05-11T11:00:00+02:00")])
        first = self.range_call(h, "2027-05-10", "2027-05-12")
        self.assertEqual((first["ok"], first["stale"]), (True, False))
        before = len(self.fake.requests)
        self.now[0] += 600                       # 10 min: noch frisch
        second = self.range_call(h, "2027-05-10", "2027-05-12")
        self.assertEqual((second["ok"], second["stale"]), (True, False))
        self.assertEqual(len(self.fake.requests), before)
        self.assertEqual(second["events"], first["events"])
        self.assertEqual(read_json(self.month_file("2027-05"))["lastShown"], self.now[0])
        self.now[0] += 360                       # 16 min: nicht mehr frisch
        self.queue_events(ME, [timed("m2", "Neu", start="2027-05-10T10:00:00+02:00",
                                     end="2027-05-10T11:00:00+02:00")])
        self.queue_events(TEAM, [])
        third = self.range_call(h, "2027-05-10", "2027-05-12")
        self.assertEqual((third["ok"], third["stale"]), (True, False))
        self.assertEqual([e["id"] for e in third["events"]], ["m2"])
        self.assertEqual(len(self.requests_to(events_path(ME))), 2)
        self.assertEqual(len(self.requests_to(events_path(TEAM))), 2)
        self.assertEqual(len(self.requests_to(LIST_PATH)), 1)
        month = read_json(self.month_file("2027-05"))
        self.assertEqual((month["fetched"], month["lastShown"]), (self.now[0], self.now[0]))

    def test_range_updates_last_shown(self):
        h = self.helper()
        self.queue_auth()
        self.queue_list()
        self.queue_events(ME, [timed("m1", "Juni", start="2027-06-15T10:00:00+02:00",
                                     end="2027-06-15T11:00:00+02:00")])
        self.queue_events(TEAM, [])
        self.range_call(h, "2027-06-15", "2027-06-16")
        before = read_json(self.month_file("2027-06"))
        self.now[0] += 600
        count = len(self.fake.requests)
        res = self.range_call(h, "2027-06-15", "2027-06-16")
        self.assertEqual((res["ok"], res["stale"]), (True, False))
        self.assertEqual(len(self.fake.requests), count)
        after = read_json(self.month_file("2027-06"))
        self.assertEqual(after["lastShown"], self.now[0])
        self.assertEqual(after["fetched"], before["fetched"])
        self.assertEqual(after["events"], before["events"])

    def test_range_offline_with_cache(self):
        cached = normalize(timed("m1", "Zahnarzt", start="2027-05-10T10:00:00+02:00",
                                 end="2027-05-10T11:00:00+02:00"), CAL)
        self.write_month("2027-05", self.now[0] - 1000, self.now[0] - 5000, [cached])
        self.write_list()
        res = self.range_call(self.helper(self.dead_endpoints()), "2027-05-10", "2027-05-12")
        self.assertEqual((res["ok"], res["stale"], res["error"]), (True, True, "network"))
        self.assertEqual(res["events"], [cached])
        self.assertEqual((res["from"], res["to"]), ("2027-05-01", "2027-06-01"))

    def test_range_offline_without_cache(self):
        res = self.range_call(self.helper(self.dead_endpoints()), "2027-05-10", "2027-05-12")
        self.assertEqual((res["ok"], res["stale"], res["error"], res["events"]),
                         (False, False, "network", []))
        self.assertEqual((res["from"], res["to"]), ("2027-05-01", "2027-06-01"))

    def test_range_files_are_0600(self):
        self.queue_auth()
        self.queue_list()
        self.queue_events(ME, [timed("m1", "Juli", start="2027-07-02T10:00:00+02:00",
                                     end="2027-07-02T11:00:00+02:00")])
        self.queue_events(TEAM, [])
        res = self.range_call(self.helper(), "2027-07-02", "2027-07-03")
        self.assertTrue(res["ok"], res)
        months = self.paths.cache / "months"
        self.assertEqual(stat.S_IMODE(months.stat().st_mode), 0o700)
        files = sorted(months.glob("*.json"))
        self.assertEqual([f.name for f in files], ["2027-07.json"])
        for f in files:
            self.assertEqual(stat.S_IMODE(f.stat().st_mode), 0o600)

    def test_range_filters_and_uses_selection(self):
        h = self.helper()
        self.assertEqual(h.handle({"id": 1, "cmd": "show", "calendar": ME, "on": False}), {"ok": True})
        self.queue_auth()
        self.queue_list()
        self.queue_events(TEAM, [
            timed("ok1", "Bleibt", start="2027-08-03T10:00:00+02:00",
                  end="2027-08-03T11:00:00+02:00"),
            timed("c1", "Abgesagt", status="cancelled",
                  start="2027-08-03T10:00:00+02:00", end="2027-08-03T11:00:00+02:00"),
            timed("d1", "Abgelehnt", attendees=[{"self": True, "responseStatus": "declined"}],
                  start="2027-08-03T10:00:00+02:00", end="2027-08-03T11:00:00+02:00"),
        ])
        res = self.range_call(h, "2027-08-03", "2027-08-04")
        self.assertEqual([e["id"] for e in res["events"]], ["ok1"])
        self.assertEqual(self.requests_to(events_path(ME)), [])
        self.assertEqual(len(self.requests_to(events_path(TEAM))), 1)

    def test_range_requires_from_before_to(self):
        h = self.helper()
        for bad in ({"from": "2027-05-10", "to": "2027-05-10"},
                    {"from": "2027-05-12", "to": "2027-05-10"},
                    {"from": "20270510", "to": "2027-05-12"},
                    {"from": "kein-datum", "to": "2027-05-12"},
                    {"to": "2027-05-12"}, {"from": "2027-05-10"}):
            res = h.handle({"id": 1, "cmd": "range", **bad})
            self.assertEqual(res, {"ok": False, "error": "api"})
        self.assertEqual(self.fake.requests, [])

    def test_range_local_zone_asked_once(self):
        h = self.helper()
        with unittest.mock.patch("gcal.local_zone", wraps=local_zone) as zone:
            self.queue_auth()
            self.queue_list()
            for cal in (ME, TEAM):
                self.queue_events(cal, [timed("e-" + cal, "Termin", start="2027-03-30T10:00:00+02:00",
                                              end="2027-03-30T11:00:00+02:00")])
                self.queue_events(cal, [])
            res = self.range_call(h, "2027-03-30", "2027-04-02")
        self.assertTrue(res["ok"], res)
        self.assertEqual(zone.call_count, 1)

    def test_range_crosses_year_boundary(self):
        h = self.helper()
        self.queue_auth()
        self.queue_list()
        self.queue_events(ME, [timed("d1", "Dezember", start="2027-12-30T10:00:00+01:00",
                                     end="2027-12-30T11:00:00+01:00")])
        self.queue_events(TEAM, [])
        self.queue_events(ME, [timed("j1", "Januar", start="2028-01-02T10:00:00+01:00",
                                     end="2028-01-02T11:00:00+01:00")])
        self.queue_events(TEAM, [])
        res = self.range_call(h, "2027-12-30", "2028-01-03")
        self.assertEqual((res["ok"], res["from"], res["to"]), (True, "2027-12-01", "2028-02-01"))
        self.assertEqual(sorted(e["id"] for e in res["events"]), ["d1", "j1"])
        reqs = self.requests_to(events_path(ME))
        self.assertEqual((self.query(reqs[0])["timeMax"], self.query(reqs[1])["timeMin"]),
                         ("2028-01-01T00:00:00+01:00", "2028-01-01T00:00:00+01:00"))

    def test_range_only_fetches_touched_month(self):
        h = self.helper()
        self.queue_auth()
        self.queue_list()
        self.queue_events(ME, [timed("m1", "Maerz", start="2027-03-30T10:00:00+02:00",
                                     end="2027-03-30T11:00:00+02:00")])
        self.queue_events(TEAM, [])
        res = self.range_call(h, "2027-03-30", "2027-04-01")     # bis exklusiv: nur Maerz
        self.assertEqual((res["ok"], res["from"], res["to"]), (True, "2027-03-01", "2027-04-01"))
        self.assertEqual(len(self.requests_to(events_path(ME))), 1)
        self.assertEqual(len(self.requests_to(events_path(TEAM))), 1)

    def test_range_caps_months_per_request(self):
        h = self.helper()
        res = self.range_call(h, "2027-01-31", "2027-04-02")       # Jan bis Apr: 4 Monate
        self.assertEqual(res, {"ok": False, "error": "api"})
        res = self.range_call(h, "0001-01-01", "9999-12-31")
        self.assertEqual(res, {"ok": False, "error": "api"})
        self.assertEqual(self.fake.requests, [])
        self.assertFalse((self.paths.cache / "months").exists())

    def test_range_three_months_allowed(self):
        h = self.helper()
        self.queue_auth()
        self.queue_list()
        for _ in range(3):
            self.queue_events(ME, [])
            self.queue_events(TEAM, [])
        res = self.range_call(h, "2027-01-31", "2027-03-02")
        self.assertEqual((res["ok"], res["from"], res["to"]), (True, "2027-01-01", "2027-04-01"))

    def test_show_on_makes_months_stale(self):
        h = self.helper()
        self.write_list()
        mine = normalize(timed("m1", "Mai", start="2027-05-10T10:00:00+02:00",
                               end="2027-05-10T11:00:00+02:00"), CAL)
        self.write_month("2027-05", self.now[0] - 60, self.now[0] - 60, [mine])
        self.write_month("2027-06", self.now[0] - 60, self.now[0] - 60, [])
        # Ausschalten laesst den Monat frisch (gefiltert wird ohnehin)
        self.assertEqual(h.handle({"id": 1, "cmd": "show", "calendar": TEAM, "on": False}), {"ok": True})
        res = self.range_call(h, "2027-05-10", "2027-05-12")
        self.assertEqual((res["ok"], [e["id"] for e in res["events"]]), (True, ["m1"]))
        self.assertEqual(self.fake.requests, [])
        # Einschalten: der neue Kalender fehlt in den Monaten, also neu holen
        self.assertEqual(h.handle({"id": 2, "cmd": "show", "calendar": HOLI, "on": True}), {"ok": True})
        for key in ("2027-05", "2027-06"):
            self.assertEqual(read_json(self.month_file(key))["fetched"], 0, key)
        june = read_json(self.month_file("2027-06"))
        self.assertEqual((june["lastShown"], june["events"]), (self.now[0] - 60, []))
        self.assertEqual(read_json(self.month_file("2027-05"))["events"], [mine])
        self.queue_auth()
        self.queue_events(ME, [timed("m1", "Mai", start="2027-05-10T10:00:00+02:00",
                                     end="2027-05-10T11:00:00+02:00")])
        self.queue_events(HOLI, [timed("h1", "Feiertag", start="2027-05-11T10:00:00+02:00",
                                       end="2027-05-11T11:00:00+02:00")])
        res = self.range_call(h, "2027-05-10", "2027-05-12")
        self.assertEqual((res["ok"], res["stale"]), (True, False))
        self.assertEqual(sorted(e["id"] for e in res["events"]), ["h1", "m1"])
        self.assertEqual(len(self.requests_to(events_path(HOLI))), 1)

    def test_show_on_without_months_folder(self):
        h = self.helper()
        self.assertEqual(h.handle({"id": 1, "cmd": "show", "calendar": HOLI, "on": True}), {"ok": True})
        self.assertFalse((self.paths.cache / "months").exists())

    def test_range_without_client_is_setup(self):
        (self.paths.state / "client.json").unlink()
        res = self.range_call(self.helper(), "2027-05-10", "2027-05-12")
        self.assertEqual((res["ok"], res["error"], res["events"]), (False, "setup", []))
        self.assertEqual(self.fake.requests, [])


if __name__ == "__main__":
    unittest.main()
