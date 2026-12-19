"""Tests fuer Helfer-Geruest, Dateien und serve-Schleife (gcal.py)."""

import io
import json
import stat
import sys
import tempfile
import unittest
from pathlib import Path

PLUGIN_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PLUGIN_DIR))

import gcal  # noqa: E402
from fakegoogle import FakeGoogle  # noqa: E402
from gcal import (  # noqa: E402
    Endpoints,
    Helper,
    Paths,
    main,
    read_json,
    serve,
    write_private,
)

CLIENT = {"installed": {"client_id": "id-1", "client_secret": "secret-1"}}


class ServeTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.paths = Paths.from_home(Path(self.tmp.name))
        self.fake = FakeGoogle()
        self.addCleanup(self.fake.__exit__, None, None, None)
        self.fake.__enter__()
        self.ep = self.fake.endpoints()

    def test_status_states(self):
        h = Helper(self.paths, self.ep)
        self.assertEqual(h.handle({"id": 1, "cmd": "status"})["state"], "setup")
        write_private(self.paths.state / "client.json", CLIENT)
        self.assertEqual(h.handle({"id": 2, "cmd": "status"})["state"], "signedout")
        write_private(self.paths.state / "token.json", {"refresh_token": "r", "account": "a@b", "invalid": False})
        self.assertEqual(h.handle({"id": 3, "cmd": "status"}), {"ok": True, "state": "ok", "account": "a@b"})
        write_private(self.paths.state / "token.json", {"refresh_token": "r", "account": "a@b", "invalid": True})
        self.assertEqual(h.handle({"id": 4, "cmd": "status"})["state"], "auth")

    def test_write_private_modes(self):
        p = self.paths.state / "x.json"
        write_private(p, {"a": 1})
        self.assertEqual(stat.S_IMODE(p.stat().st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(p.parent.stat().st_mode), 0o700)

    def test_serve_answers_in_order_with_id(self):
        out = io.StringIO()
        serve(Helper(self.paths, self.ep), io.StringIO('{"id":7,"cmd":"status"}\n{"id":8,"cmd":"status"}\n'), out)
        ids = [json.loads(l)["id"] for l in out.getvalue().splitlines()]
        self.assertEqual(ids, [7, 8])

    def test_serve_survives_garbage(self):           # Review Focus 3
        out = io.StringIO()
        serve(Helper(self.paths, self.ep), io.StringIO('kein json\n{"cmd":"status"}\n{"id":3,"cmd":"gibtsnicht"}\n{"id":4,"cmd":"status"}\n'), out)
        lines = [json.loads(l) for l in out.getvalue().splitlines()]
        self.assertEqual(lines[0], {"id": None, "ok": False, "error": "api"})
        self.assertEqual(lines[2], {"id": 3, "ok": False, "error": "api"})
        self.assertEqual(lines[3]["state"], "setup")

    def test_corrupt_files_count_as_missing(self):    # Review Focus 4
        write_private(self.paths.state / "client.json", CLIENT)
        (self.paths.state / "token.json").write_text("{halb")
        self.assertEqual(Helper(self.paths, self.ep).handle({"id": 1, "cmd": "status"})["state"], "signedout")
        self.assertIsNone(read_json(self.paths.cache / "events.json"))

    def test_main_rejects_args_after_serve(self):
        self.assertEqual(main(["serve", "x"]), 2)


if __name__ == "__main__":
    unittest.main()
