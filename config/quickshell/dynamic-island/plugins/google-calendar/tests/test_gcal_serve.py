"""Tests fuer Helfer-Geruest, Dateien und serve-Schleife (gcal.py)."""

import contextlib
import io
import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
import unittest.mock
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
        env = unittest.mock.patch.dict(os.environ, {"no_proxy": "127.0.0.1,localhost",
                                                    "NO_PROXY": "127.0.0.1,localhost"})
        env.start()
        self.addCleanup(env.stop)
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

    def test_fired_writes_private_and_filters(self):
        h = Helper(self.paths, self.ep)
        p = self.paths.state / "fired.json"
        # Abgemeldet (kein Token): nichts schreiben, sonst kaeme die von
        # logout geloeschte Datei zurueck
        self.assertEqual(h.handle({"id": 1, "cmd": "fired", "fired": {"a|s|10": 5}}),
                         {"ok": True, "written": False})
        self.assertFalse(p.exists())
        write_private(self.paths.state / "token.json", {"refresh_token": "r", "account": "a@b", "invalid": False})
        res = h.handle({"id": 2, "cmd": "fired",
                        "fired": {"a|s|10": 5, "b|s|0": 7.5, "bad": "x", "flag": True, "inf": None}})
        self.assertEqual(res, {"ok": True, "written": True})
        self.assertEqual(read_json(p), {"a|s|10": 5, "b|s|0": 7.5})
        self.assertEqual(stat.S_IMODE(p.stat().st_mode), 0o600)
        # Auch eine vorher mit 0644 angelegte Datei wird 0600
        os.chmod(p, 0o644)
        h.handle({"id": 3, "cmd": "fired", "fired": {}})
        self.assertEqual(stat.S_IMODE(p.stat().st_mode), 0o600)
        self.assertEqual(read_json(p), {})
        # Kein Objekt -> api, Datei bleibt
        self.assertEqual(h.handle({"id": 4, "cmd": "fired", "fired": [1]}), {"ok": False, "error": "api"})
        self.assertEqual(read_json(p), {})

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
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            serve(Helper(self.paths, self.ep), io.StringIO('kein json\n{"cmd":"status"}\n{"id":3,"cmd":"gibtsnicht"}\n{"id":4,"cmd":"status"}\n'), out)
        self.assertEqual(err.getvalue(), "gcal: KeyError\n")   # nur der Klassenname, kein Inhalt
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
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(main(["serve", "x"]), 2)
        self.assertIn("Aufruf", err.getvalue())

    def test_write_private_creates_all_folders_0700(self):
        p = self.paths.cache / "months" / "2026-12.json"
        write_private(p, {"a": 1})
        for d in (self.paths.cache / "months", self.paths.cache):
            self.assertEqual(stat.S_IMODE(d.stat().st_mode), 0o700, d)
        self.assertEqual(stat.S_IMODE(p.stat().st_mode), 0o600)

    def test_write_private_failure_leaves_no_temp_file(self):
        p = self.paths.state / "x.json"
        with self.assertRaises(TypeError):
            write_private(p, {"a": object()})
        self.assertEqual(list(self.paths.state.iterdir()), [])

    def test_serve_survives_invalid_utf8(self):
        env = {k: v for k, v in os.environ.items() if k not in ("HOME",)}
        env["HOME"] = self.tmp.name
        proc = subprocess.run(
            [sys.executable, "-I", str(PLUGIN_DIR / "gcal.py"), "serve"],
            input=b'\xff\xfe kaputt\n{"id":1,"cmd":"status"}\n',
            capture_output=True, env=env, timeout=20,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        lines = [json.loads(l) for l in proc.stdout.decode("utf-8").splitlines()]
        self.assertEqual(lines[0], {"id": None, "ok": False, "error": "api"})
        self.assertEqual(lines[1], {"id": 1, "ok": True, "state": "setup", "account": ""})
        self.assertEqual(proc.stderr, b"")

    def test_main_qml_starts_serve_without_arguments(self):
        qml = (PLUGIN_DIR / "Main.qml").read_text()
        self.assertIn('command: ["python3", "-I", root.plugin.dir + "/gcal.py", "serve"]', qml)
        self.assertEqual(qml.count('"serve"'), 1)

    def test_manifest_has_no_settings_and_is_off(self):
        m = json.loads((PLUGIN_DIR / "plugin.json").read_text())
        self.assertNotIn("settings", m)
        self.assertFalse(m["defaultEnabled"])
        self.assertTrue(m["builtin"])

    def test_fake_body_none_is_empty(self):
        import urllib.request
        self.fake.queue("GET", "/calendar/v3/x", 200, None)
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        with opener.open(self.ep.api + "/x", timeout=5) as resp:
            self.assertEqual(resp.read(), b"")
            self.assertIsNone(resp.headers.get("Content-Type"))

if __name__ == "__main__":
    unittest.main()
