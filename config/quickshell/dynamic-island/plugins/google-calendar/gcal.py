#!/usr/bin/env python3
"""Google Kalender fuer die Shell (Plugin `google-calendar`).

Nur Python-Standardbibliothek. Der Helfer laeuft entweder kurz oder als
Dauerprozess:

    python3 -I gcal.py serve           Dauerprozess (JSON-Zeilen)
    python3 -I gcal.py client <datei>  Zugangsdatei pruefen und ablegen
    python3 -I gcal.py pick            Dateiauswahl (zenity, sonst kdialog)
    python3 -I gcal.py login           Anmeldung im Browser (PKCE, Loopback)

`serve` spricht auf stdin/stdout JSON-Zeilen, je Zeile eine Anfrage
{"id": <n>, "cmd": "<name>", ...} und je Zeile eine Antwort
{"id": <n>, ...}. Unbekannte Auftraege, kaputte Zeilen (auch kein UTF-8)
und Fehler ergeben {"id": <n>, "ok": false, "error": "api"}, der Prozess
laeuft weiter. `serve` endet bei EOF auf stdin. `serve` und `login` haengen
am Elternprozess (PDEATHSIG).

Befehle von `serve`:

    status   { ok: true, state: "setup"|"signedout"|"ok"|"auth", account }
    reload   wie status, verwirft vorher das Access-Token im Speicher
    logout   widerruft das Token (Fehler egal), loescht token.json,
             calendars.json, fired.json und den Cache-Ordner -> { ok: true }

Kurzprozesse schreiben je eine JSON-Zeile auf stdout:

    client   { ok: true } | { ok: false, error: "setup" }
    pick     { ok: true, path } | { ok: false }
    login    { state: "waiting", url }, danach { ok: true, account }
             oder { ok: false, error: "setup"|"api"|"network" }

`error` ist eines von "auth", "network", "api", "setup". Ins Log (stderr)
kommt nur der Name des Fehlers und ggf. der HTTP-Status, nie ein Inhalt.

Das Access-Token lebt nur im Speicher (`Api`), nie auf der Platte.

Dateien (nur 0600, Ordner 0700, atomar geschrieben):
  ~/.local/state/dynamic-island/plugins/google-calendar/
      client.json       OAuth-Client (installed)
      token.json        { refresh_token, account, invalid }  (nie Access-Token)
      calendars.json    { shown, lastUsed }
      fired.json        bereits erinnerte Termine
  ~/.cache/dynamic-island/plugins/google-calendar/
      events.json       Grundfenster
      calendarlist.json Kalenderliste
      months/JJJJ-MM.json  geladene Monate
"""

from __future__ import annotations

import base64
import ctypes
import hashlib
import hmac
import json
import os
import secrets
import shutil
import signal
import socketserver
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from http.client import HTTPException     # `http` ist hier die Funktion unten
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Callable, TextIO

SCOPES = (
    "https://www.googleapis.com/auth/calendar.events",
    "https://www.googleapis.com/auth/calendar.calendarlist.readonly",
)
HTTP_TIMEOUT = 30                       # s je Anfrage an Google
MAX_BODY = 5 * 1024 * 1024              # groesste Antwort von Google
MAX_CALLBACK_REQUEST = 64 * 1024        # groesste Anfrage an den Loopback
MAX_CLIENT_FILE = 64 * 1024             # groesste Zugangsdatei
LOGIN_TIMEOUT = 300                     # s Warten auf den Browser
TOKEN_MARGIN = 60                       # s vor Ablauf neu holen
PAGE_OK = "Angemeldet. Dieses Fenster kann geschlossen werden."
PAGE_FAIL = "Anmeldung fehlgeschlagen. Dieses Fenster kann geschlossen werden."
PAGE_NOT_FOUND = "Nicht gefunden."


@dataclass(frozen=True)
class Paths:
    state: Path
    cache: Path

    @classmethod
    def from_home(cls, home: Path) -> "Paths":
        return cls(
            state=home / ".local/state/dynamic-island/plugins/google-calendar",
            cache=home / ".cache/dynamic-island/plugins/google-calendar",
        )


@dataclass(frozen=True)
class Endpoints:
    auth: str
    token: str
    revoke: str
    api: str

    @classmethod
    def google(cls) -> "Endpoints":
        return cls(
            auth="https://accounts.google.com/o/oauth2/v2/auth",
            token="https://oauth2.googleapis.com/token",
            revoke="https://oauth2.googleapis.com/revoke",
            api="https://www.googleapis.com/calendar/v3",
        )


# --- Dateien ---------------------------------------------------------------

def _private_dirs(folder: Path) -> None:
    """Legt `folder` samt fehlender Eltern mit 0700 an; `folder` wird 0700."""
    missing = []
    p = folder
    while not p.exists():
        missing.append(p)
        p = p.parent
    for d in reversed(missing):
        try:
            d.mkdir(mode=0o700)
        except FileExistsError:
            pass
        os.chmod(d, 0o700)      # mkdir-Modus wird von der umask beschnitten
    os.chmod(folder, 0o700)


def write_private(path: Path, data: object) -> None:
    """Schreibt JSON atomar, Datei 0600, Ordner 0700."""
    _private_dirs(path.parent)
    fd, tmp_name = tempfile.mkstemp(dir=path.parent, prefix=".tmp-")
    tmp = Path(tmp_name)
    owned = False               # gehoert fd schon dem Dateiobjekt?
    try:
        os.fchmod(fd, 0o600)
        f = os.fdopen(fd, "w", encoding="utf-8")
        owned = True
        with f:
            json.dump(data, f, ensure_ascii=False)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except BaseException:
        if not owned:
            try:
                os.close(fd)
            except OSError:
                pass
        try:
            tmp.unlink()
        except OSError:
            pass
        raise


def read_json(path: Path) -> object | None:
    """Fehlende, leere oder kaputte Datei gilt als nicht vorhanden."""
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def _client_from(data: object) -> dict | None:
    """Der `installed`-Teil einer Desktop-Client-Datei, sonst None."""
    if not isinstance(data, dict):
        return None
    inst = data.get("installed")
    if not isinstance(inst, dict):
        return None
    cid, secret = inst.get("client_id"), inst.get("client_secret")
    if not (isinstance(cid, str) and cid.strip() and isinstance(secret, str) and secret.strip()):
        return None
    return inst


def load_client(paths: Paths) -> dict | None:
    return _client_from(read_json(paths.state / "client.json"))


def install_client(paths: Paths, src: Path) -> dict:
    """`gcal.py client <datei>`: prueft die Datei aus der Console, legt Kopie ab."""
    try:
        with open(src, "rb") as f:
            raw = f.read(MAX_CLIENT_FILE + 1)
        if len(raw) > MAX_CLIENT_FILE:
            return {"ok": False, "error": "setup"}
        data = json.loads(raw)
    except (OSError, ValueError):
        return {"ok": False, "error": "setup"}
    if _client_from(data) is None:
        return {"ok": False, "error": "setup"}
    try:
        write_private(paths.state / "client.json", data)
    except OSError:
        return {"ok": False, "error": "setup"}
    return {"ok": True}


def pick_file(run: Callable = subprocess.run) -> dict:
    """`gcal.py pick`: Dateiauswahl, zenity, sonst kdialog."""
    dialogs = (
        ["zenity", "--file-selection", "--file-filter=*.json"],
        ["kdialog", "--getopenfilename", str(Path.home()), "*.json"],
    )
    for argv in dialogs:
        try:
            proc = run(argv, capture_output=True, text=True)
        except FileNotFoundError:
            continue
        except (OSError, subprocess.SubprocessError):
            return {"ok": False}
        path = (proc.stdout or "").rstrip("\n")
        if proc.returncode != 0 or not path:
            return {"ok": False}
        return {"ok": True, "path": path}
    return {"ok": False}


# --- HTTP ------------------------------------------------------------------

class GcalError(Exception):
    """Fehler mit Code fuer die Antwort; die Meldung traegt nie Inhalt."""
    code = "api"


class AuthError(GcalError):
    code = "auth"


class NetError(GcalError):
    code = "network"


class ApiError(GcalError):
    code = "api"

    def __init__(self, status: int, body: dict | None = None):
        super().__init__(status)
        self.status = status
        self.body = body if body is not None else {}


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):  # noqa: ARG002
        return None             # 3xx kommt als Status zurueck


def _opener() -> urllib.request.OpenerDirector:
    """Ohne Weiterleitung; Proxy-Variablen der Umgebung gelten wie bei urllib.

    Je Anfrage neu gebaut, damit eine geaenderte Umgebung sofort gilt.
    """
    return urllib.request.build_opener(_NoRedirect())

_FORM = {"Content-Type": "application/x-www-form-urlencoded", "Accept": "application/json"}


def http(method: str, url: str, data: bytes | None = None,
         headers: dict | None = None) -> tuple[int, dict, bytes]:
    """Eine Anfrage; liefert (Status, Kopfzeilen klein, Rumpf) fuer jeden Status.

    NetError ohne Verbindung oder bei Zeitueberschreitung, ApiError(status)
    bei mehr als MAX_BODY Bytes.
    """
    req = urllib.request.Request(url, data=data, method=method, headers=headers or {})
    try:
        resp = _opener().open(req, timeout=HTTP_TIMEOUT)
    except urllib.error.HTTPError as exc:
        resp = exc
    except (urllib.error.URLError, OSError, HTTPException):
        raise NetError() from None
    try:
        with resp:
            status = resp.code
            hdrs = {k.lower(): v for k, v in resp.headers.items()}
            raw = resp.read(MAX_BODY + 1)
    except (OSError, HTTPException):
        raise NetError() from None
    if len(raw) > MAX_BODY:
        raise ApiError(status)
    return status, hdrs, raw


def _json_body(status: int, raw: bytes) -> dict:
    """Rumpf als dict; leer -> {}; kein JSON-Objekt -> ApiError(status)."""
    if not raw.strip():
        return {}
    try:
        data = json.loads(raw)
    except ValueError:
        raise ApiError(status) from None
    if not isinstance(data, dict):
        raise ApiError(status)
    return data


def _json_lenient(raw: bytes) -> dict:
    try:
        data = json.loads(raw)
    except ValueError:
        return {}
    return data if isinstance(data, dict) else {}


def _form(fields: dict) -> bytes:
    return urllib.parse.urlencode(fields).encode("ascii")


class Api:
    """Aufrufe an die Calendar-API; Access-Token nur im Speicher."""

    def __init__(self, paths: Paths, endpoints: Endpoints,
                 clock: Callable[[], float] = time.time):
        self.paths = paths
        self.endpoints = endpoints
        self.clock = clock
        self._token: str | None = None
        self._expires = 0.0
        self._refresh = ""      # Refresh-Token, mit dem _token geholt wurde

    def forget(self) -> None:
        self._token = None
        self._expires = 0.0

    def access_token(self) -> str:
        if self._token and self.clock() < self._expires - TOKEN_MARGIN:
            return self._token
        self.forget()
        client = load_client(self.paths)
        token_path = self.paths.state / "token.json"
        token = read_json(token_path)
        if client is None or not isinstance(token, dict):
            raise AuthError()
        refresh = token.get("refresh_token")
        if not isinstance(refresh, str) or not refresh or token.get("invalid"):
            raise AuthError()
        status, _h, raw = http("POST", self.endpoints.token, _form({
            "grant_type": "refresh_token",
            "refresh_token": refresh,
            "client_id": client["client_id"],
            "client_secret": client["client_secret"],
        }), _FORM)
        if status != 200:
            if status in (400, 401) and _json_lenient(raw).get("error") == "invalid_grant":
                self._mark_invalid(refresh)
                raise AuthError()
            raise ApiError(status)
        data = _json_body(status, raw)
        access = data.get("access_token")
        if not isinstance(access, str) or not access:
            raise ApiError(status)
        try:
            lifetime = float(data.get("expires_in", 3600))
        except (TypeError, ValueError):
            lifetime = 3600.0
        self._token = access
        self._expires = self.clock() + lifetime
        self._refresh = refresh
        return access

    def _mark_invalid(self, refresh: str) -> None:
        """token.json -> invalid: true, nur wenn dort noch dieses Refresh-Token steht."""
        token_path = self.paths.state / "token.json"
        current = read_json(token_path)
        if isinstance(current, dict) and current.get("refresh_token") == refresh:
            current["invalid"] = True
            write_private(token_path, current)

    def request(self, method: str, path: str, params: dict | None = None,
                body: object = None, headers: dict | None = None) -> tuple[int, dict, dict]:
        """(Status, Kopfzeilen klein, JSON) fuer 2xx/3xx (304 -> {}).

        401 holt einmal ein neues Access-Token; bleibt es 401, gilt die
        Anmeldung als ungueltig (token.json invalid: true) -> AuthError.
        Jeder andere Status ab 400 -> ApiError(status, body).
        """
        url = self.endpoints.api + path
        if params:
            url += "?" + urllib.parse.urlencode(params, doseq=True)
        hdrs = {"Accept": "application/json", **(headers or {})}
        data = None
        if body is not None:
            data = json.dumps(body, ensure_ascii=False).encode("utf-8")
            hdrs["Content-Type"] = "application/json"
        for attempt in range(2):
            hdrs["Authorization"] = "Bearer " + self.access_token()
            refresh = self._refresh
            status, rhdrs, raw = http(method, url, data, hdrs)
            if status == 401:
                self.forget()
                if attempt == 1:            # 401 nach Erneuern: Spec "auth"
                    self._mark_invalid(refresh)
                continue
            if status >= 400:
                raise ApiError(status, _json_lenient(raw))
            return status, rhdrs, _json_body(status, raw)
        raise AuthError()


# --- Anmeldung -------------------------------------------------------------

def new_verifier() -> str:
    """PKCE-Verifier, 64 Zeichen aus [A-Za-z0-9_-]."""
    return secrets.token_urlsafe(48)


def challenge_for(verifier: str) -> str:
    digest = hashlib.sha256(verifier.encode("ascii")).digest()
    return base64.urlsafe_b64encode(digest).rstrip(b"=").decode("ascii")


def auth_url(client: dict, endpoints: Endpoints, redirect: str, state: str, challenge: str) -> str:
    params = {
        "client_id": client["client_id"],
        "redirect_uri": redirect,
        "response_type": "code",
        "scope": " ".join(SCOPES),
        "state": state,
        "code_challenge": challenge,
        "code_challenge_method": "S256",
        "access_type": "offline",
        "prompt": "consent",
    }
    return endpoints.auth + "?" + urllib.parse.urlencode(params, quote_via=urllib.parse.quote)


def _exchange(client: dict, endpoints: Endpoints, redirect: str, code: str,
              verifier: str) -> tuple[str, str]:
    """Tauscht den Code; liefert (refresh_token, access_token)."""
    status, _h, raw = http("POST", endpoints.token, _form({
        "grant_type": "authorization_code",
        "code": code,
        "client_id": client["client_id"],
        "client_secret": client["client_secret"],
        "redirect_uri": redirect,
        "code_verifier": verifier,
    }), _FORM)
    if status != 200:
        raise ApiError(status)
    data = _json_body(status, raw)
    refresh, access = data.get("refresh_token"), data.get("access_token")
    if not (isinstance(refresh, str) and refresh and isinstance(access, str) and access):
        raise ApiError(status)
    scope = data.get("scope")
    granted = scope.split() if isinstance(scope, str) else []
    if not all(s in granted for s in SCOPES):
        raise ApiError(status)
    return refresh, access


def _primary_account(endpoints: Endpoints, access: str) -> str:
    """Kennung des primaeren Kalenders (= Adresse des Kontos), sonst ""."""
    params = {"minAccessRole": "owner", "fields": "items(id,primary),nextPageToken"}
    for _page in range(10):
        url = endpoints.api + "/users/me/calendarList?" + urllib.parse.urlencode(params)
        status, _h, raw = http("GET", url, None,
                               {"Authorization": "Bearer " + access, "Accept": "application/json"})
        if status != 200:
            raise ApiError(status)
        data = _json_body(status, raw)
        items = data.get("items")
        for item in items if isinstance(items, list) else []:
            if isinstance(item, dict) and item.get("primary") is True and isinstance(item.get("id"), str):
                return item["id"]
        nxt = data.get("nextPageToken")
        if not isinstance(nxt, str) or not nxt:
            break
        params["pageToken"] = nxt
    return ""


class _TooLarge(Exception):
    pass


class _LimitedReader:
    """rfile des Loopbacks mit Obergrenze fuer die ganze Anfrage."""

    def __init__(self, raw, limit: int):
        self._raw = raw
        self._left = limit

    def _take(self, data: bytes) -> bytes:
        self._left -= len(data)
        if self._left < 0:
            raise _TooLarge()
        return data

    def readline(self, size: int = -1) -> bytes:
        cap = self._left + 1 if size is None or size < 0 else min(size, self._left + 1)
        return self._take(self._raw.readline(cap))

    def read(self, size: int = -1) -> bytes:
        cap = self._left + 1 if size is None or size < 0 else min(size, self._left + 1)
        return self._take(self._raw.read(cap))

    def close(self) -> None:    # StreamRequestHandler.finish() schliesst rfile
        self._raw.close()


class _CallbackHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    timeout = 5                 # s je Verbindung

    def setup(self):
        super().setup()
        self.rfile = _LimitedReader(self.rfile, MAX_CALLBACK_REQUEST)

    def handle(self):           # genau eine Anfrage je Verbindung
        try:
            self.handle_one_request()
        except (_TooLarge, OSError):
            pass
        self.close_connection = True

    def log_message(self, format, *args):  # noqa: A002
        pass                    # die Adresse enthaelt den Code

    def _page(self, status: int, sentence: str) -> None:
        body = ("<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\">"
                f"<title>Google Kalender</title></head><body><p>{sentence}</p></body></html>"
                ).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        url = urllib.parse.urlsplit(self.path)
        if url.path != "/":
            self._page(404, PAGE_NOT_FOUND)
            return
        query = urllib.parse.parse_qs(url.query, keep_blank_values=True)
        ok = self.server.on_callback(query)
        self._page(200 if ok else 400, PAGE_OK if ok else PAGE_FAIL)


class _LoopbackServer(HTTPServer):
    allow_reuse_address = False

    def __init__(self, on_callback: Callable[[dict], bool]):
        self.on_callback = on_callback
        super().__init__(("127.0.0.1", 0), _CallbackHandler)

    def server_bind(self):
        socketserver.TCPServer.server_bind(self)   # ohne getfqdn
        host, port = self.server_address[:2]
        self.server_name, self.server_port = host, port

    def handle_error(self, request, client_address):
        pass                    # kein Traceback ins Log


def run_login(paths: Paths, endpoints: Endpoints, emit: Callable[[dict], None],
              timeout: float = LOGIN_TIMEOUT) -> dict:
    """Anmeldung mit PKCE ueber 127.0.0.1; oeffnet keinen Browser.

    Meldet ueber `emit` einmal { state: "waiting", url }; wer `emit` ruft,
    oeffnet die Adresse. Liefert { ok: true, account } oder
    { ok: false, error }. Geschrieben wird nur bei Erfolg (token.json).
    """
    client = load_client(paths)
    if client is None:
        return {"ok": False, "error": "setup"}
    verifier = new_verifier()
    state = secrets.token_urlsafe(32)
    outcome: dict = {}
    redirect = ""

    def on_callback(query: dict) -> bool:
        def one(key: str) -> str | None:
            values = query.get(key)
            return values[0] if values else None

        if one("error") is not None:
            outcome.update(ok=False, error="api")
            return False
        got = (one("state") or "").encode("utf-8")
        if not hmac.compare_digest(got, state.encode("utf-8")):
            outcome.update(ok=False, error="api")
            return False
        code = one("code")
        if not code:
            outcome.update(ok=False, error="api")
            return False
        try:
            refresh, access = _exchange(client, endpoints, redirect, code, verifier)
            account = _primary_account(endpoints, access)
            write_private(paths.state / "token.json",
                          {"refresh_token": refresh, "account": account, "invalid": False})
        except GcalError as exc:
            sys.stderr.write(f"gcal: {_describe(exc)}\n")
            outcome.update(ok=False, error=exc.code)
            return False
        except Exception as exc:  # noqa: BLE001  (z. B. OSError beim Schreiben)
            sys.stderr.write(f"gcal: {type(exc).__name__}\n")
            outcome.update(ok=False, error="api")
            return False
        outcome.update(ok=True, account=account)
        return True

    try:
        server = _LoopbackServer(on_callback)
    except OSError:
        return {"ok": False, "error": "network"}
    try:
        redirect = f"http://127.0.0.1:{server.server_address[1]}"
        emit({"state": "waiting", "url": auth_url(client, endpoints, redirect, state, challenge_for(verifier))})
        deadline = time.monotonic() + timeout
        while not outcome:
            left = deadline - time.monotonic()
            if left <= 0:
                return {"ok": False, "error": "network"}
            server.timeout = min(left, 0.25)
            server.handle_request()
        return dict(outcome)
    finally:
        server.server_close()


# --- Dauerprozess ----------------------------------------------------------

def _describe(exc: BaseException) -> str:
    """Name des Fehlers fuer das Log, bei ApiError mit Status; nie Inhalt."""
    if isinstance(exc, ApiError):
        return f"ApiError {exc.status}"
    return type(exc).__name__


class Helper:
    def __init__(self, paths: Paths, endpoints: Endpoints,
                 clock: Callable[[], float] = time.time):
        self.paths = paths
        self.endpoints = endpoints
        self.clock = clock
        self.api = Api(paths, endpoints, clock)
        self._commands = {
            "status": self._status,
            "reload": self._reload,
            "logout": self._logout,
        }

    def handle(self, msg: dict) -> dict:
        try:
            cmd = msg.get("cmd")
            method = self._commands.get(cmd) if isinstance(cmd, str) else None
            if method is None:
                raise KeyError(cmd)
            return method(msg)
        except Exception as exc:  # noqa: BLE001
            sys.stderr.write(f"gcal: {_describe(exc)}\n")
            sys.stderr.flush()
            return {"ok": False, "error": "api"}

    def _status(self, msg: dict) -> dict:
        if load_client(self.paths) is None:
            return {"ok": True, "state": "setup", "account": ""}
        token = read_json(self.paths.state / "token.json")
        if not isinstance(token, dict) or not token.get("refresh_token"):
            return {"ok": True, "state": "signedout", "account": ""}
        account = token.get("account")
        account = account if isinstance(account, str) else ""
        if token.get("invalid"):
            return {"ok": True, "state": "auth", "account": account}
        return {"ok": True, "state": "ok", "account": account}

    def _reload(self, msg: dict) -> dict:
        self.api.forget()
        return self._status(msg)

    def _logout(self, msg: dict) -> dict:
        self.api.forget()
        token = read_json(self.paths.state / "token.json")
        refresh = token.get("refresh_token") if isinstance(token, dict) else None
        if isinstance(refresh, str) and refresh:
            try:
                http("POST", self.endpoints.revoke, _form({"token": refresh}), _FORM)
            except GcalError:
                pass            # Widerruf ist Hoeflichkeit; geloescht wird trotzdem
        for name in ("token.json", "calendars.json", "fired.json"):
            (self.paths.state / name).unlink(missing_ok=True)
        shutil.rmtree(self.paths.cache, ignore_errors=True)
        return {"ok": True}


def _answer(out: TextIO, result: dict, rid: object) -> None:
    out.write(json.dumps({"id": rid, **result}, ensure_ascii=False) + "\n")
    out.flush()


def serve(helper: Helper, inp: TextIO, out: TextIO) -> None:
    for line in inp:
        rid = None
        try:
            msg = json.loads(line)
        except ValueError:
            _answer(out, {"ok": False, "error": "api"}, None)
            continue
        if not isinstance(msg, dict):
            _answer(out, {"ok": False, "error": "api"}, None)
            continue
        rid = msg.get("id")
        if "id" not in msg or not isinstance(msg.get("cmd"), str):
            _answer(out, {"ok": False, "error": "api"}, rid)
            continue
        _answer(out, helper.handle(msg), rid)


def _die_with_parent() -> None:
    try:
        ctypes.CDLL("libc.so.6").prctl(1, signal.SIGTERM)   # PR_SET_PDEATHSIG
    except OSError:
        pass


def _print_line(obj: dict) -> None:
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


USAGE = "Aufruf: gcal.py serve | client <datei> | pick | login\n"


def main(argv: list[str]) -> int:
    cmd = argv[0] if argv else ""
    valid = {"serve": 1, "client": 2, "pick": 1, "login": 1}
    if valid.get(cmd) != len(argv):
        sys.stderr.write(USAGE)
        return 2
    sys.stdout.reconfigure(encoding="utf-8")
    if cmd == "serve":
        _die_with_parent()
        # Kaputte Bytes werden zu U+FFFD, die Zeile ist dann kein JSON -> "api".
        sys.stdin.reconfigure(encoding="utf-8", errors="replace")
        serve(Helper(Paths.from_home(Path.home()), Endpoints.google()), sys.stdin, sys.stdout)
        return 0
    if cmd == "client":
        result = install_client(Paths.from_home(Path.home()), Path(argv[1]))
        _print_line(result)
        return 0 if result.get("ok") else 1
    if cmd == "pick":
        result = pick_file()
        _print_line(result)
        return 0 if result.get("ok") else 1
    _die_with_parent()          # login
    result = run_login(Paths.from_home(Path.home()), Endpoints.google(), _print_line)
    _print_line(result)
    return 0 if result.get("ok") else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
