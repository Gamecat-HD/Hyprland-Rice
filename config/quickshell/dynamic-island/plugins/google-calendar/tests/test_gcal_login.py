"""Tests fuer Zugangsdatei, Anmeldung (PKCE, Loopback), Api und Abmelden.

Pruefliste nach timeboxing-google.rs; Google ist FakeGoogle auf 127.0.0.1.
Der Browser wird nie geoeffnet: der Test ruft die gemeldete redirect_uri
selbst mit urllib auf.
"""

import contextlib
import io
import json
import os
import queue
import socket
import stat
import tempfile
import threading
import unittest
import unittest.mock
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import parse_qs, urlparse

# fakegoogle traegt den Plugin-Ordner selbst in sys.path ein; deshalb steht
# es vor `gcal` und dieser Test setzt sys.path nicht selbst.
from fakegoogle import FakeGoogle  # noqa: I001

from gcal import (  # noqa: E402
    Api,
    ApiError,
    AuthError,
    Endpoints,
    Helper,
    NetError,
    Paths,
    auth_url,
    http,
    challenge_for,
    install_client,
    new_verifier,
    pick_file,
    read_json,
    run_login,
    write_private,
)

EVENTS = "https://www.googleapis.com/auth/calendar.events"
LIST = "https://www.googleapis.com/auth/calendar.calendarlist.readonly"
SCOPES_JOINED = EVENTS + " " + LIST
CLIENT = {"installed": {"client_id": "id-1", "client_secret": "secret-1"}}
LIST_PATH = "/calendar/v3/users/me/calendarList"

_NO_PROXY = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def call(url: str) -> int:
    """Ruft den Loopback auf wie ein Browser; liefert den HTTP-Status."""
    try:
        with _NO_PROXY.open(url, timeout=10) as resp:
            resp.read()
            return resp.status
    except urllib.error.HTTPError as exc:
        exc.read()
        exc.close()
        return exc.code


class LoginBase(unittest.TestCase):
    def setUp(self):
        # Der Helfer beachtet Proxy-Variablen; FakeGoogle auf 127.0.0.1 nie ueber einen Proxy.
        env = unittest.mock.patch.dict(os.environ, {"no_proxy": "127.0.0.1,localhost",
                                                    "NO_PROXY": "127.0.0.1,localhost"})
        env.start()
        self.addCleanup(env.stop)
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.paths = Paths.from_home(Path(self.tmp.name))
        self.fake = FakeGoogle()
        self.fake.__enter__()
        self.addCleanup(self.fake.__exit__, None, None, None)
        self.ep = self.fake.endpoints()
        # Fehler-Log des Helfers abfangen (Test-Ausgabe bleibt sauber) und pruefen.
        self.err = io.StringIO()
        redirect = contextlib.redirect_stderr(self.err)
        redirect.__enter__()
        self.addCleanup(redirect.__exit__, None, None, None)

    def start_login(self, timeout: float = 10):
        """Startet run_login im Hintergrund; liefert (thread, result, redirect, state)."""
        write_private(self.paths.state / "client.json", CLIENT)
        lines: queue.Queue = queue.Queue()
        result: dict = {}

        def run():
            result["r"] = run_login(self.paths, self.ep, lines.put, timeout=timeout)

        thread = threading.Thread(target=run, daemon=True)
        thread.start()
        first = lines.get(timeout=5)
        self.assertEqual(first["state"], "waiting")
        q = parse_qs(urlparse(first["url"]).query)
        return thread, result, q["redirect_uri"][0], q["state"][0]

    def finish(self, thread, result) -> dict:
        thread.join(timeout=15)
        self.assertFalse(thread.is_alive())
        return result["r"]

    def queue_token(self, refresh="R-1", scope=SCOPES_JOINED, access="AT-login-123"):
        body = {"access_token": access, "expires_in": 3599, "token_type": "Bearer"}
        if refresh is not None:
            body["refresh_token"] = refresh
        if scope is not None:
            body["scope"] = scope
        self.fake.queue("POST", "/token", 200, body)

    def queue_list(self):
        self.fake.queue("GET", LIST_PATH, 200, {"items": [
            {"id": "andere@group.calendar.google.com", "primary": False},
            {"id": "ich@example.org", "primary": True},
        ]})

    def all_bytes(self) -> bytes:
        data = b""
        for p in Path(self.tmp.name).rglob("*"):
            if p.is_file():
                data += p.read_bytes()
        return data


class PkceTest(LoginBase):
    def test_pkce_rfc7636_example(self):   # RFC 7636 Anhang B
        self.assertEqual(challenge_for("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"),
                         "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        v = new_verifier()
        self.assertTrue(43 <= len(v) <= 128)
        self.assertRegex(v, r"^[A-Za-z0-9._~-]+$")
        self.assertNotEqual(v, new_verifier())

    def test_auth_url_has_all_parameters(self):
        url = auth_url(CLIENT["installed"], self.ep, "http://127.0.0.1:5000", "s", "c")
        self.assertTrue(url.startswith(self.ep.auth + "?"))
        q = parse_qs(urlparse(url).query)
        self.assertEqual(q["scope"], [SCOPES_JOINED])
        self.assertEqual(q["access_type"], ["offline"])
        self.assertEqual(q["prompt"], ["consent"])
        self.assertEqual(q["code_challenge_method"], ["S256"])
        self.assertEqual(q["code_challenge"], ["c"])
        self.assertEqual(q["state"], ["s"])
        self.assertEqual(q["client_id"], ["id-1"])
        self.assertEqual(q["redirect_uri"], ["http://127.0.0.1:5000"])
        self.assertEqual(q["response_type"], ["code"])


class ClientTest(LoginBase):
    def write_src(self, data) -> Path:
        src = Path(self.tmp.name) / "Downloads" / "client_secret.json"
        src.parent.mkdir(parents=True, exist_ok=True)
        src.write_text(data if isinstance(data, str) else json.dumps(data))
        return src

    def test_client_rejects_non_installed(self):
        src = self.write_src({"web": {"client_id": "a", "client_secret": "b"}})
        self.assertEqual(install_client(self.paths, src), {"ok": False, "error": "setup"})
        self.assertFalse((self.paths.state / "client.json").exists())

    def test_client_rejects_garbage_and_missing(self):
        for data in ("{kaputt", {"installed": {"client_id": "", "client_secret": "b"}},
                     {"installed": {"client_id": "a"}}, [1, 2]):
            self.assertEqual(install_client(self.paths, self.write_src(data))["error"], "setup")
        self.assertEqual(install_client(self.paths, Path(self.tmp.name) / "fehlt.json")["error"], "setup")
        self.assertFalse((self.paths.state / "client.json").exists())

    def test_client_copy_is_0600(self):
        src = self.write_src(CLIENT)
        self.assertEqual(install_client(self.paths, src), {"ok": True})
        dst = self.paths.state / "client.json"
        self.assertEqual(read_json(dst), CLIENT)
        self.assertEqual(stat.S_IMODE(dst.stat().st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(dst.parent.stat().st_mode), 0o700)


class PickTest(LoginBase):
    def test_pick_uses_zenity(self):
        seen = []

        class R:
            returncode = 0
            stdout = "/home/x/client.json\n"

        def run(argv, **kw):
            seen.append(argv)
            return R()

        self.assertEqual(pick_file(run), {"ok": True, "path": "/home/x/client.json"})
        self.assertEqual(seen[0][:3], ["zenity", "--file-selection", "--file-filter=*.json"])

    def test_pick_falls_back_to_kdialog_and_cancel(self):
        seen = []

        class R:
            returncode = 1
            stdout = ""

        def run(argv, **kw):
            seen.append(argv[0])
            if argv[0] == "zenity":
                raise FileNotFoundError
            return R()

        self.assertEqual(pick_file(run), {"ok": False})
        self.assertEqual(seen, ["zenity", "kdialog"])

    def test_pick_without_any_dialog(self):
        def run(argv, **kw):
            raise FileNotFoundError
        self.assertEqual(pick_file(run), {"ok": False})


class LoginTest(LoginBase):
    def test_login_without_client_is_setup(self):
        out = []
        self.assertEqual(run_login(self.paths, self.ep, out.append, timeout=1), {"ok": False, "error": "setup"})
        self.assertEqual(out, [])

    def test_wrong_state_is_rejected(self):
        thread, result, redirect, _state = self.start_login()
        self.assertEqual(call(redirect + "/?code=c&state=falsch"), 400)
        self.assertEqual(self.finish(thread, result), {"ok": False, "error": "api"})
        self.assertFalse((self.paths.state / "token.json").exists())
        self.assertEqual(self.fake.requests, [])

    def test_user_denied_ends_login(self):
        thread, result, redirect, state = self.start_login()
        self.assertEqual(call(redirect + "/?error=access_denied&state=" + state), 400)
        self.assertEqual(self.finish(thread, result), {"ok": False, "error": "api"})
        self.assertFalse((self.paths.state / "token.json").exists())

    def test_other_path_gets_404_then_callback_counts(self):
        thread, result, redirect, state = self.start_login()
        self.assertEqual(call(redirect + "/favicon.ico"), 404)
        self.assertTrue(thread.is_alive())
        self.queue_token()
        self.queue_list()
        self.assertEqual(call(redirect + "/?code=abc&state=" + state), 200)
        self.assertEqual(self.finish(thread, result), {"ok": True, "account": "ich@example.org"})

    def test_oversized_request_is_dropped_and_login_goes_on(self):
        thread, result, redirect, state = self.start_login()
        port = urlparse(redirect).port
        with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
            s.sendall(b"GET /?" + b"a" * (70 * 1024) + b" HTTP/1.1\r\n\r\n")
            with contextlib.suppress(OSError):
                s.recv(1024)
        self.assertTrue(thread.is_alive())
        self.queue_token()
        self.queue_list()
        self.assertEqual(call(redirect + "/?code=abc&state=" + state), 200)
        self.assertTrue(self.finish(thread, result)["ok"])

    def test_timeout_ends_login(self):
        thread, result, redirect, _state = self.start_login(timeout=0.5)
        self.assertEqual(self.finish(thread, result), {"ok": False, "error": "network"})
        port = urlparse(redirect).port
        with self.assertRaises(OSError):
            socket.create_connection(("127.0.0.1", port), timeout=2).close()

    def test_missing_refresh_token_writes_nothing(self):
        thread, result, redirect, state = self.start_login()
        self.queue_token(refresh=None)
        self.assertEqual(call(redirect + "/?code=abc&state=" + state), 400)
        self.assertEqual(self.finish(thread, result), {"ok": False, "error": "api"})
        self.assertEqual(self.err.getvalue(), "gcal: ApiError 200\n")   # Status, kein Inhalt
        self.assertFalse((self.paths.state / "token.json").exists())

    def test_missing_scope_writes_nothing(self):
        thread, result, redirect, state = self.start_login()
        self.queue_token(scope=LIST)
        self.assertEqual(call(redirect + "/?code=abc&state=" + state), 400)
        self.assertEqual(self.finish(thread, result), {"ok": False, "error": "api"})
        self.assertEqual(self.err.getvalue(), "gcal: ApiError 200\n")
        self.assertFalse((self.paths.state / "token.json").exists())

    def test_token_exchange_error_is_api(self):
        thread, result, redirect, state = self.start_login()
        self.fake.queue("POST", "/token", 400, {"error": "invalid_grant"})
        self.assertEqual(call(redirect + "/?code=abc&state=" + state), 400)
        self.assertEqual(self.finish(thread, result), {"ok": False, "error": "api"})
        self.assertEqual(self.err.getvalue(), "gcal: ApiError 400\n")
        self.assertFalse((self.paths.state / "token.json").exists())

    def test_full_login_writes_token_and_account(self):
        thread, result, redirect, state = self.start_login()
        self.queue_token()
        self.queue_list()
        self.assertEqual(call(redirect + "/?code=abc%2F1&state=" + state), 200)
        self.assertEqual(self.finish(thread, result), {"ok": True, "account": "ich@example.org"})
        tok = self.paths.state / "token.json"
        self.assertEqual(read_json(tok), {"refresh_token": "R-1", "account": "ich@example.org", "invalid": False})
        self.assertEqual(stat.S_IMODE(tok.stat().st_mode), 0o600)
        self.assertNotIn(b"AT-login-123", self.all_bytes())
        form = parse_qs(self.fake.requests[0]["body"])
        self.assertEqual(form["grant_type"], ["authorization_code"])
        self.assertEqual(form["code"], ["abc/1"])
        self.assertEqual(form["redirect_uri"], [redirect])
        self.assertEqual(form["client_id"], ["id-1"])
        self.assertEqual(form["client_secret"], ["secret-1"])
        self.assertTrue(43 <= len(form["code_verifier"][0]) <= 128)
        lst = self.fake.requests[1]
        self.assertEqual(parse_qs(urlparse(lst["path"]).query)["minAccessRole"], ["owner"])
        self.assertEqual(lst["headers"]["Authorization"], "Bearer AT-login-123")
        self.assertEqual(self.err.getvalue(), "")


class ApiTest(LoginBase):
    def signed_in(self, invalid=False):
        write_private(self.paths.state / "client.json", CLIENT)
        write_private(self.paths.state / "token.json",
                      {"refresh_token": "R-1", "account": "ich@example.org", "invalid": invalid})

    def queue_refresh(self, access="AT-1", expires=3600):
        self.fake.queue("POST", "/token", 200, {"access_token": access, "expires_in": expires})

    def test_request_returns_status_headers_json(self):
        self.signed_in()
        self.queue_refresh()
        self.fake.queue("GET", "/calendar/v3/x", 200, {"a": 1}, {"ETag": '"e1"'})
        status, headers, body = Api(self.paths, self.ep).request("GET", "/x", params={"q": "1 2"})
        self.assertEqual((status, body, headers.get("etag")), (200, {"a": 1}, '"e1"'))
        req = self.fake.requests[-1]
        self.assertEqual(req["headers"]["Authorization"], "Bearer AT-1")
        self.assertEqual(parse_qs(urlparse(req["path"]).query), {"q": ["1 2"]})
        form = parse_qs(self.fake.requests[0]["body"])
        self.assertEqual(form["grant_type"], ["refresh_token"])
        self.assertEqual(form["refresh_token"], ["R-1"])

    def test_request_sends_json_body(self):
        self.signed_in()
        self.queue_refresh()
        self.fake.queue("PATCH", "/calendar/v3/x", 200, {})
        Api(self.paths, self.ep).request("PATCH", "/x", body={"summary": "T"}, headers={"If-Match": '"e"'})
        req = self.fake.requests[-1]
        self.assertEqual(json.loads(req["body"]), {"summary": "T"})
        self.assertEqual(req["headers"]["If-Match"], '"e"')
        self.assertEqual(req["headers"]["Content-Type"], "application/json")

    def test_304_and_empty_body(self):
        self.signed_in()
        self.queue_refresh()
        self.fake.queue("GET", "/calendar/v3/x", 304, None)
        status, _h, body = Api(self.paths, self.ep).request("GET", "/x")
        self.assertEqual((status, body), (304, {}))

    def test_error_status_is_api_error(self):
        self.signed_in()
        self.queue_refresh()
        self.fake.queue("GET", "/calendar/v3/x", 412, {"error": {"code": 412}})
        with self.assertRaises(ApiError) as cm:
            Api(self.paths, self.ep).request("GET", "/x")
        self.assertEqual(cm.exception.status, 412)
        self.assertEqual(cm.exception.body, {"error": {"code": 412}})

    def test_access_token_cached_until_60s_before_expiry(self):
        self.signed_in()
        now = [1000.0]
        api = Api(self.paths, self.ep, clock=lambda: now[0])
        self.queue_refresh("AT-1", 3600)
        self.queue_refresh("AT-2", 3600)
        self.assertEqual(api.access_token(), "AT-1")
        now[0] += 3600 - 61
        self.assertEqual(api.access_token(), "AT-1")
        now[0] += 2
        self.assertEqual(api.access_token(), "AT-2")
        self.assertEqual(len(self.fake.requests), 2)

    def test_request_too_large_is_api_error(self):
        self.signed_in()
        self.queue_refresh()
        self.fake.queue("GET", "/calendar/v3/big", 200, b"x" * (6 * 1024 * 1024))
        with self.assertRaises(ApiError):
            Api(self.paths, self.ep).request("GET", "/big")

    def test_invalid_grant_marks_token_invalid(self):
        self.signed_in()
        self.fake.queue("POST", "/token", 400, {"error": "invalid_grant"})
        with self.assertRaises(AuthError):
            Api(self.paths, self.ep).access_token()
        self.assertIs(read_json(self.paths.state / "token.json")["invalid"], True)
        self.assertEqual(read_json(self.paths.state / "token.json")["refresh_token"], "R-1")
        self.assertEqual(Helper(self.paths, self.ep).handle({"id": 1, "cmd": "status"})["state"], "auth")

    def test_invalid_token_is_auth_without_network(self):
        self.signed_in(invalid=True)
        with self.assertRaises(AuthError):
            Api(self.paths, self.ep).access_token()
        self.assertEqual(self.fake.requests, [])

    def test_signed_out_is_auth(self):
        write_private(self.paths.state / "client.json", CLIENT)
        with self.assertRaises(AuthError):
            Api(self.paths, self.ep).access_token()

    def test_401_after_refresh_is_auth(self):
        self.signed_in()
        self.queue_refresh("AT-1")
        self.fake.queue("GET", "/calendar/v3/x", 401, {"error": {"code": 401}})
        self.queue_refresh("AT-2")
        self.fake.queue("GET", "/calendar/v3/x", 401, {"error": {"code": 401}})
        with self.assertRaises(AuthError):
            Api(self.paths, self.ep).request("GET", "/x")
        auths = [r["headers"].get("Authorization") for r in self.fake.requests if r["method"] == "GET"]
        self.assertEqual(auths, ["Bearer AT-1", "Bearer AT-2"])
        tok = read_json(self.paths.state / "token.json")
        self.assertIs(tok["invalid"], True)               # uebersteht einen Neustart des Helfers
        self.assertEqual(tok["refresh_token"], "R-1")
        self.assertEqual(Helper(self.paths, self.ep).handle({"id": 1, "cmd": "status"})["state"], "auth")
        with self.assertRaises(AuthError):                # auch ein neues Api fragt Google nicht mehr
            Api(self.paths, self.ep).access_token()
        self.assertEqual(len(self.fake.requests), 4)

    def test_401_then_ok_after_refresh(self):
        self.signed_in()
        self.queue_refresh("AT-1")
        self.fake.queue("GET", "/calendar/v3/x", 401, {})
        self.queue_refresh("AT-2")
        self.fake.queue("GET", "/calendar/v3/x", 200, {"ok": 1})
        self.assertEqual(Api(self.paths, self.ep).request("GET", "/x")[2], {"ok": 1})

    def test_access_token_never_on_disk(self):
        thread, result, redirect, state = self.start_login()
        self.queue_token(access="AT-login-secret")
        self.queue_list()
        self.assertEqual(call(redirect + "/?code=abc&state=" + state), 200)
        self.assertTrue(self.finish(thread, result)["ok"])
        self.queue_refresh("AT-refresh-secret")
        self.fake.queue("GET", "/calendar/v3/x", 200, {})
        Api(self.paths, self.ep).request("GET", "/x")
        data = self.all_bytes()
        self.assertNotIn(b"AT-login-secret", data)
        self.assertNotIn(b"AT-refresh-secret", data)

    def test_no_connection_is_net_error(self):
        with socket.socket() as s:                        # freier Port, auf dem niemand lauscht
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
        with self.assertRaises(NetError):
            http("GET", f"http://127.0.0.1:{port}/x")
        self.signed_in()
        dead = Endpoints(auth="", token=f"http://127.0.0.1:{port}/token", revoke="", api="")
        with self.assertRaises(NetError):
            Api(self.paths, dead).access_token()

    def test_proxy_from_environment_is_used(self):
        # FakeGoogle spielt den Proxy: die Anfrage an einen fremden Namen landet dort.
        proxy = self.ep.api.split("/calendar")[0]
        with unittest.mock.patch.dict(os.environ, {"http_proxy": proxy, "HTTP_PROXY": proxy,
                                                    "no_proxy": "", "NO_PROXY": ""}):
            self.fake.queue("GET", "/calendar/v3/x", 200, {"via": "proxy"})
            status, _h, raw = http("GET", "http://kalender.invalid/calendar/v3/x")
        self.assertEqual((status, json.loads(raw)), (200, {"via": "proxy"}))
        self.assertEqual(self.fake.requests[-1]["path"], "http://kalender.invalid/calendar/v3/x")


class HelperTest(LoginBase):
    def fill(self):
        write_private(self.paths.state / "client.json", CLIENT)
        write_private(self.paths.state / "token.json", {"refresh_token": "R-1", "account": "a@b", "invalid": False})
        write_private(self.paths.state / "calendars.json", {"shown": {}})
        write_private(self.paths.state / "fired.json", {})
        write_private(self.paths.cache / "events.json", {})
        write_private(self.paths.cache / "months" / "2026-12.json", {})

    def test_reload_drops_access_token(self):
        self.fill()
        h = Helper(self.paths, self.ep)
        self.fake.queue("POST", "/token", 200, {"access_token": "AT-1", "expires_in": 3600})
        self.fake.queue("POST", "/token", 200, {"access_token": "AT-2", "expires_in": 3600})
        self.assertEqual(h.api.access_token(), "AT-1")
        self.assertEqual(h.handle({"id": 1, "cmd": "reload"}), {"ok": True, "state": "ok", "account": "a@b"})
        self.assertEqual(h.api.access_token(), "AT-2")

    def test_logout_revokes_and_cleans(self):
        self.fill()
        self.fake.queue("POST", "/revoke", 200, {})
        h = Helper(self.paths, self.ep)
        self.assertEqual(h.handle({"id": 1, "cmd": "logout"}), {"ok": True})
        for name in ("token.json", "calendars.json", "fired.json"):
            self.assertFalse((self.paths.state / name).exists(), name)
        self.assertFalse(self.paths.cache.exists())
        self.assertEqual(read_json(self.paths.state / "client.json"), CLIENT)
        revokes = [r for r in self.fake.requests if r["method"] == "POST" and r["path"] == "/revoke"]
        self.assertEqual(len(revokes), 1)
        self.assertEqual(parse_qs(revokes[0]["body"]), {"token": ["R-1"]})
        self.assertEqual(h.handle({"id": 2, "cmd": "status"})["state"], "signedout")
        self.assertEqual(self.err.getvalue(), "")

    def test_logout_ignores_revoke_failure(self):
        self.fill()
        self.fake.queue("POST", "/revoke", 500, {})
        self.assertEqual(Helper(self.paths, self.ep).handle({"id": 1, "cmd": "logout"}), {"ok": True})
        self.assertFalse((self.paths.state / "token.json").exists())

    def test_logout_when_signed_out(self):
        write_private(self.paths.state / "client.json", CLIENT)
        self.assertEqual(Helper(self.paths, self.ep).handle({"id": 1, "cmd": "logout"}), {"ok": True})
        self.assertEqual(self.fake.requests, [])


if __name__ == "__main__":
    unittest.main()
