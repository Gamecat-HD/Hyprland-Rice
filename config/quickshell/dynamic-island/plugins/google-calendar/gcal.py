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
{"id": <n>, ...}. Unbekannte Auftraege und kaputte Zeilen (auch kein UTF-8)
ergeben {"id": <n>, "ok": false, "error": "api"}, der Prozess
laeuft weiter. `serve` endet bei EOF auf stdin. `serve` und `login` haengen
am Elternprozess (PDEATHSIG).

Befehle von `serve`:

    status   { ok: true, state: "setup"|"signedout"|"ok"|"auth", account }
    reload   wie status, verwirft vorher das Access-Token im Speicher
    logout   widerruft das Token (Fehler egal), loescht token.json,
             calendars.json, fired.json und den Cache-Ordner -> { ok: true }
    sync     Feld `force`; Kalenderliste (hoechstens stuendlich, mit force
             sofort) und Termine des Grundfensters (heute - 7 bis heute + 60,
             lokale Tage) je sichtbarem Kalender, mit If-None-Match
             -> { ok, updated, stale, error, from, to, calendars, events }.
             Fehler: letzter Stand mit stale: true (wie weather.py), ohne
             Cache ok: false; bei "auth"/"setup" nie Termine.
    range    Felder `from`, `to` (Tage "JJJJ-MM-TT", `to` exklusiv):
             holt jeden beruehrten Kalendermonat als Ganzes und legt ihn in
             months/JJJJ-MM.json ab (15 min frisch, `lastShown` bei jedem
             Aufruf). Antwort { ok, from, to, stale, error, events } mit
             from/to = Monatsgrenzen; Fehler wie sync, ohne Monatsdatei
             ok: false, events []. Hoechstens MAX_MONTHS (3) Monate je
             Auftrag, mehr -> { ok: false, error: "api" }.
    calendars  { ok, calendars: [{ id, name, color, primary, role, shown }] }
    show     Felder `calendar`, `on` (bool) -> { ok: true }; `on: true` macht
             alle Monatsdateien veraltet (der Kalender fehlt darin)
    fired    Feld `fired` ({ Schluessel: Zahl }) -> fired.json (0600);
             { ok: true, written } – abgemeldet wird nichts geschrieben

Fehler, die aus einem Befehl entkommen, ergeben ihren Code (GcalError.code),
alles andere "api".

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
import zoneinfo
from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone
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
WINDOW_BEFORE = 7                       # Tage vor heute im Grundfenster
WINDOW_AFTER = 60                       # Tage nach heute (Ende exklusiv)
LIST_MAX_AGE = 3600                     # s, Kalenderliste hoechstens einmal je Stunde
MONTH_FRESH = 15 * 60                   # s, nachgeladener Monat gilt so lange als frisch
MONTH_KEEP = 30 * 86400                 # s ohne Anzeige, dann wird ein Monat geloescht
MAX_PAGES = 50                          # Seiten je Liste, Schutz vor Endlosschleifen
MAX_MONTHS = 3                          # Monate je `range`-Auftrag
# Feldauswahl nach Spec "Abruf": nie description, Gaeste-Namen/-Adressen,
# conferenceData, attachments, extendedProperties.
EVENT_FIELDS = ("etag,accessRole,defaultReminders,nextPageToken,"
                "items(id,etag,status,summary,start,end,location,htmlLink,reminders,eventType,"
                "recurringEventId,originalStartTime,organizer(self),attendees(self,responseStatus))")
LIST_FIELDS = "items(id,summary,summaryOverride,backgroundColor,primary,selected,accessRole),nextPageToken"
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


# --- Abgleich --------------------------------------------------------------

def _zone_from_system() -> str:
    """IANA-Name aus /etc/localtime (Verweis in zoneinfo/) oder /etc/timezone, sonst ""."""
    target = os.path.realpath("/etc/localtime")
    if "/zoneinfo/" in target:
        name = target.split("/zoneinfo/", 1)[1]
        for prefix in ("posix/", "right/"):     # Google kennt nur die reinen IANA-Namen
            if name.startswith(prefix):
                name = name[len(prefix):]
        return name
    try:
        return Path("/etc/timezone").read_text(encoding="utf-8").strip()
    except (OSError, ValueError):
        return ""


def _valid_zone(name: str) -> bool:
    if not name or name.startswith("/"):
        return False
    try:
        zoneinfo.ZoneInfo(name)
    except (ValueError, OSError, zoneinfo.ZoneInfoNotFoundError):
        return False
    return True


def local_zone() -> str:
    """IANA-Name der Zeitzone des Rechners: `TZ`, dann /etc/localtime, sonst "UTC".

    Gerechnet wird ueber die Zone der C-Bibliothek (`datetime.astimezone()`),
    die denselben Quellen folgt; der Name geht nur als `timeZone` an Google.
    """
    for name in (os.environ.get("TZ", "").removeprefix(":"), _zone_from_system()):
        if _valid_zone(name):
            return name
    return "UTC"


def base_window(now: float) -> tuple[date, date]:
    """Grundfenster als lokale Tage: heute - 7 bis heute + 60 (exklusiv)."""
    today = datetime.fromtimestamp(now).date()
    return today - timedelta(days=WINDOW_BEFORE), today + timedelta(days=WINDOW_AFTER)


def _parse_day(value: object) -> date:
    """Tag "JJJJ-MM-TT" -> date; alles andere ist ein ungueltiger Auftrag."""
    if not isinstance(value, str):
        raise ValueError("range")
    try:
        day = date.fromisoformat(value)
    except ValueError:
        raise ValueError("range") from None
    if day.isoformat() != value:        # z. B. "20270301" ablehnen
        raise ValueError("range")
    return day


def _month_spans(first: date, last: date) -> list[tuple[date, date]]:
    """Beruehrte Monate in [first, last): je (Monatsanfang, Folgemonat)."""
    m = date(first.year, first.month, 1)
    end = last - timedelta(days=1)
    end_month = date(end.year, end.month, 1)
    spans: list[tuple[date, date]] = []
    while m <= end_month:
        nxt = date(m.year + 1, 1, 1) if m.month == 12 else date(m.year, m.month + 1, 1)
        spans.append((m, nxt))
        m = nxt
    return spans


def _month_key(first_of_month: date) -> str:
    return f"{first_of_month.year:04d}-{first_of_month.month:02d}"


def _local_midnight(day: date) -> str:
    return datetime(day.year, day.month, day.day).astimezone().isoformat(timespec="seconds")


def _local_iso(now: float) -> str:
    return datetime.fromtimestamp(now, tz=timezone.utc).astimezone().isoformat(timespec="seconds")


def _text(value: object) -> str:
    return value if isinstance(value, str) else ""


def _number(value: object) -> float | None:
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return float(value)
    return None


def _when(obj: object) -> tuple[str, bool] | None:
    """(Wert, ganztaegig) aus start/end/originalStartTime."""
    if not isinstance(obj, dict):
        return None
    if _text(obj.get("dateTime")):
        return obj["dateTime"], False
    if _text(obj.get("date")):
        return obj["date"], True
    return None


def _dicts(value: object) -> list[dict]:
    return [v for v in value if isinstance(v, dict)] if isinstance(value, list) else []


def _popup_minutes(entries: list[dict]) -> list[int]:
    return [e["minutes"] for e in entries
            if e.get("method") == "popup" and isinstance(e.get("minutes"), int)
            and not isinstance(e.get("minutes"), bool) and e["minutes"] >= 0]


def normalize(item: object, cal: dict) -> dict | None:
    """Termin von Google -> Termin-Form; None fuer Abgesagtes, selbst
    Abgelehntes, `workingLocation` und Eintraege ohne id oder Beginn."""
    if not isinstance(item, dict):
        return None
    if item.get("status") == "cancelled" or item.get("eventType") == "workingLocation":
        return None
    attendees = _dicts(item.get("attendees"))
    if any(a.get("self") is True and a.get("responseStatus") == "declined" for a in attendees):
        return None
    start = _when(item.get("start"))
    if start is None or not _text(item.get("id")):
        return None
    end = _when(item.get("end")) or start
    organizer = item.get("organizer")
    original = _when(item.get("originalStartTime"))

    rem = item.get("reminders")
    rem = rem if isinstance(rem, dict) else {}
    overrides = _dicts(rem.get("overrides"))
    if rem.get("useDefault", not overrides) is True:
        minutes, mode = _popup_minutes(_dicts(cal.get("defaultReminders"))), "default"
    else:
        minutes = _popup_minutes(overrides)
        single_popup = len(overrides) == 1 and len(minutes) == 1
        mode = "custom" if not overrides or single_popup else "other"

    return {
        "id": item["id"],
        "calendar": _text(cal.get("id")),
        "title": _text(item.get("summary")),
        "location": _text(item.get("location")),
        "allDay": start[1],
        "start": start[0],
        "end": end[0],
        "timeZone": _text(item["start"].get("timeZone")),
        "etag": _text(item.get("etag")),
        "link": _text(item.get("htmlLink")),
        "series": _text(item.get("recurringEventId")),
        "originalStart": original[0] if original else "",
        "own": organizer.get("self") is True if isinstance(organizer, dict) else True,
        "guests": any(a.get("self") is not True for a in attendees),
        "kind": _text(item.get("eventType")) or "default",
        "reminders": minutes,
        "reminderMode": mode,
    }


def _item_shown(cid: str, item: dict | None, shown: dict) -> bool:
    """Auswahl in calendars.json, sonst Googles `selected`, sonst false."""
    if cid in shown:
        return shown[cid]
    return item.get("selected") is True if isinstance(item, dict) else False


def _calendar(item: dict, shown: dict) -> dict | None:
    """Eintrag der Kalenderliste -> Kalender-Form; Auswahl, sonst Googles `selected`."""
    cid = _text(item.get("id"))
    if not cid:
        return None
    return {
        "id": cid,
        "name": _text(item.get("summaryOverride")) or _text(item.get("summary")),
        "color": _text(item.get("backgroundColor")),
        "primary": item.get("primary") is True,
        "role": _text(item.get("accessRole")),
        "shown": _item_shown(cid, item, shown),
    }


# --- Dauerprozess ----------------------------------------------------------

def _describe(exc: BaseException) -> str:
    """Name des Fehlers fuer das Log, bei ApiError mit Status; nie Inhalt."""
    if isinstance(exc, ApiError):
        return f"ApiError {exc.status}"
    return type(exc).__name__


def _log(exc: BaseException) -> None:
    sys.stderr.write(f"gcal: {_describe(exc)}\n")
    sys.stderr.flush()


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
            "sync": self._sync,
            "range": self._range,
            "calendars": self._calendars,
            "show": self._show,
            "fired": self._fired,
        }

    def handle(self, msg: dict) -> dict:
        try:
            cmd = msg.get("cmd")
            method = self._commands.get(cmd) if isinstance(cmd, str) else None
            if method is None:
                raise KeyError(cmd)
            return method(msg)
        except Exception as exc:  # noqa: BLE001
            _log(exc)
            return {"ok": False, "error": exc.code if isinstance(exc, GcalError) else "api"}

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

    def _fired(self, msg: dict) -> dict:
        """fired.json schreiben (0600, atomar); nur angemeldet, damit eine
        von logout geloeschte Datei nicht zurueckkommt."""
        data = msg.get("fired")
        if not isinstance(data, dict):
            raise ValueError("fired")
        token = read_json(self.paths.state / "token.json")
        if not isinstance(token, dict) or not token.get("refresh_token"):
            return {"ok": True, "written": False}
        clean = {k: v for k, v in data.items()
                 if isinstance(k, str) and isinstance(v, (int, float))
                 and not isinstance(v, bool) and v == v and abs(v) != float("inf")}
        write_private(self.paths.state / "fired.json", clean)
        return {"ok": True, "written": True}

    # Kalenderliste und Auswahl

    def _selection(self) -> dict:
        """calendars.json; kaputt oder fehlend -> leere Auswahl."""
        data = read_json(self.paths.state / "calendars.json")
        data = data if isinstance(data, dict) else {}
        shown = data.get("shown")
        shown = shown if isinstance(shown, dict) else {}
        return {
            "shown": {k: v for k, v in shown.items() if isinstance(k, str) and isinstance(v, bool)},
            "lastUsed": _text(data.get("lastUsed")),
        }

    def _list_cache(self) -> tuple[float, list[dict]] | None:
        data = read_json(self.paths.cache / "calendarlist.json")
        if not isinstance(data, dict) or not isinstance(data.get("items"), list):
            return None
        fetched = _number(data.get("fetched"))
        return (fetched if fetched is not None else 0.0), _dicts(data["items"])

    def _maybe_fetch_listing(self, listing: tuple[float, list[dict]] | None,
                             now: float, force: bool = False) -> tuple[float, list[dict]]:
        """Kalenderliste hoechstens stuendlich holen; `force` sofort."""
        if force or listing is None or not 0 <= now - listing[0] < LIST_MAX_AGE:
            items = self._fetch_calendar_list()
            write_private(self.paths.cache / "calendarlist.json", {"fetched": now, "items": items})
            return now, items
        return listing

    def _calendar_rows(self, items: list[dict]) -> list[dict]:
        shown = self._selection()["shown"]
        return [c for c in (_calendar(i, shown) for i in items) if c is not None]

    def _shown_check(self, items: list[dict]) -> Callable[[str], bool]:
        """Sichtbarkeit je Kalender-Kennung, wie `_calendar`: Auswahl, sonst
        Googles `selected`, sonst false."""
        by_id = {}
        for item in items:
            cid = _text(item.get("id"))
            if cid:
                by_id[cid] = item
        selected = self._selection()["shown"]

        def check(cid: str) -> bool:
            return _item_shown(cid, by_id.get(cid), selected)

        return check

    def _calendars(self, msg: dict) -> dict:
        listing = self._list_cache()
        return {"ok": True, "calendars": self._calendar_rows(listing[1] if listing else [])}

    def _show(self, msg: dict) -> dict:
        cid, on = msg.get("calendar"), msg.get("on")
        if not _text(cid) or not isinstance(on, bool):
            raise ValueError("show")
        sel = self._selection()
        sel["shown"][cid] = on
        write_private(self.paths.state / "calendars.json", sel)
        if on:
            self._expire_months()
        return {"ok": True}

    def _expire_months(self) -> None:
        """Alle Monatsdateien veraltet machen (`fetched` 0): Ein eben
        eingeschalteter Kalender fehlt darin, der naechste `range` holt neu.
        Termine und `lastShown` bleiben, bis dahin zeigt der Cache weiter."""
        try:
            files = list((self.paths.cache / "months").glob("*.json"))
        except OSError:
            return
        for path in files:
            data = read_json(path)
            if isinstance(data, dict):
                write_private(path, {**data, "fetched": 0})
            else:
                path.unlink(missing_ok=True)

    def _fetch_calendar_list(self) -> list[dict]:
        params = {"fields": LIST_FIELDS}
        items: list[dict] = []
        for _page in range(MAX_PAGES):
            _status, _h, body = self.api.request("GET", "/users/me/calendarList", params)
            items += [i for i in _dicts(body.get("items")) if _text(i.get("id"))]
            nxt = _text(body.get("nextPageToken"))
            if not nxt:
                return items
            params = {**params, "pageToken": nxt}
        raise ApiError(200)     # mehr Seiten als MAX_PAGES

    # Abgleich

    def _events_cache(self) -> dict | None:
        data = read_json(self.paths.cache / "events.json")
        if not isinstance(data, dict):
            return None
        if not all(_text(data.get(k)) for k in ("updated", "from", "to")):
            return None
        etags = data.get("etags")
        if not isinstance(etags, dict) or not isinstance(data.get("events"), list):
            return None
        return {
            "updated": data["updated"], "from": data["from"], "to": data["to"],
            "etags": {k: v for k, v in etags.items() if isinstance(k, str) and _text(v)},
            "events": _dicts(data["events"]),
        }

    def _fetch_events(self, cid: str, first: date, last: date,
                      etag: str | None, zone: str) -> tuple[str, list[dict]] | None:
        """(ETag, Termine) eines Kalenders im Fenster; None bei 304 auf `etag`."""
        path = "/calendars/" + urllib.parse.quote(cid, safe="") + "/events"
        params = {
            "timeMin": _local_midnight(first),
            "timeMax": _local_midnight(last),
            "singleEvents": "true",
            "orderBy": "startTime",
            "timeZone": zone,
            "maxResults": "2500",
            "fields": EVENT_FIELDS,
        }
        new_etag = ""
        defaults: object = None
        events: list[dict] = []
        for page in range(MAX_PAGES):
            headers = {"If-None-Match": etag} if etag and page == 0 else None
            status, hdrs, body = self.api.request("GET", path, params, headers=headers)
            if status == 304:
                if headers:
                    return None
                raise ApiError(status)
            if page == 0:
                new_etag = _text(hdrs.get("etag")) or _text(body.get("etag"))
            if defaults is None:
                defaults = body.get("defaultReminders")
            cal = {"id": cid, "defaultReminders": defaults}
            for item in _dicts(body.get("items")):
                ev = normalize(item, cal)
                if ev is not None:
                    events.append(ev)
            nxt = _text(body.get("nextPageToken"))
            if not nxt:
                return new_etag, events
            params = {**params, "pageToken": nxt}
        raise ApiError(200)     # mehr Seiten als MAX_PAGES

    def _prune_months(self, now: float) -> None:
        """Loescht Monatsdateien, die laenger als 30 Tage nicht angezeigt wurden."""
        try:
            files = list((self.paths.cache / "months").glob("*.json"))
        except OSError:
            return
        for path in files:
            data = read_json(path)
            shown = _number(data.get("lastShown")) if isinstance(data, dict) else None
            if shown is None:
                try:
                    shown = path.stat().st_mtime
                except OSError:
                    continue
            if now - shown > MONTH_KEEP:
                path.unlink(missing_ok=True)

    def _month_cache(self, key: str) -> dict | None:
        data = read_json(self.paths.cache / "months" / (key + ".json"))
        if not isinstance(data, dict) or not isinstance(data.get("events"), list):
            return None
        fetched = _number(data.get("fetched"))
        if fetched is None:
            return None
        last_shown = _number(data.get("lastShown"))
        return {
            "fetched": fetched,
            "lastShown": last_shown if last_shown is not None else fetched,
            "events": _dicts(data["events"]),
        }

    def _sync(self, msg: dict) -> dict:
        """Kalenderliste (hoechstens stuendlich, `force` sofort) und Termine des
        Grundfensters je sichtbarem Kalender; bei Fehler der Cache mit `stale`."""
        force = msg.get("force") is True
        now = self.clock()
        first, last = base_window(now)
        frm, to = first.isoformat(), last.isoformat()
        self._prune_months(now)
        cache = self._events_cache()
        listing = self._list_cache()
        if load_client(self.paths) is None:
            return self._failed("setup", cache, listing, frm, to)
        try:
            listing = self._maybe_fetch_listing(listing, now, force)
            calendars = self._calendar_rows(listing[1])
            zone = local_zone()
            same_window = cache is not None and (cache["from"], cache["to"]) == (frm, to)
            etags: dict[str, str] = {}
            events: list[dict] = []
            for cal in calendars:
                if not cal["shown"]:
                    continue
                cid = cal["id"]
                old = cache["etags"].get(cid) if same_window else None
                got = self._fetch_events(cid, first, last, old, zone)
                if got is None:         # 304: Stand aus dem Cache
                    etags[cid] = old
                    events += [e for e in cache["events"] if e.get("calendar") == cid]
                    continue
                if got[0]:
                    etags[cid] = got[0]
                events += got[1]
        except GcalError as exc:
            _log(exc)
            return self._failed(exc.code, cache, listing, frm, to)
        updated = _local_iso(now)
        write_private(self.paths.cache / "events.json",
                      {"updated": updated, "from": frm, "to": to, "etags": etags, "events": events})
        return {"ok": True, "updated": updated, "stale": False, "error": "",
                "from": frm, "to": to, "calendars": calendars, "events": events}

    def _failed(self, code: str, cache: dict | None, listing: tuple | None,
                frm: str, to: str) -> dict:
        """Wie weather.py: letzter Stand mit `stale`, ohne Cache `ok: false`.
        Bei `auth` und `setup` keine Termine (Spec "Fehler")."""
        items = listing[1] if listing else []
        calendars = self._calendar_rows(items)
        if cache is not None and code not in ("auth", "setup"):
            is_shown = self._shown_check(items)
            events = [e for e in cache["events"] if is_shown(_text(e.get("calendar")))]
            return {"ok": True, "updated": cache["updated"], "stale": True, "error": code,
                    "from": cache["from"], "to": cache["to"], "calendars": calendars, "events": events}
        return {"ok": False, "updated": cache["updated"] if cache else "", "stale": False,
                "error": code, "from": frm, "to": to, "calendars": calendars, "events": []}

    # Monate nachladen

    def _fetch_month(self, cid: str, first: date, last: date, zone: str) -> list[dict]:
        """Termine eines Kalenders ueber einen ganzen Monat, ohne ETag."""
        got = self._fetch_events(cid, first, last, None, zone)
        return got[1] if got is not None else []

    def _range(self, msg: dict) -> dict:
        """Ganze Kalendermonate fuer [from, to) holen; je Monat eine Datei
        months/JJJJ-MM.json, 15 min frisch, `lastShown` bei jedem Aufruf."""
        first = _parse_day(msg.get("from"))
        last = _parse_day(msg.get("to"))
        if last <= first:
            raise ValueError("range")
        end = last - timedelta(days=1)
        if (end.year - first.year) * 12 + end.month - first.month >= MAX_MONTHS:
            raise ValueError("range")
        spans = _month_spans(first, last)
        frm, to = spans[0][0].isoformat(), spans[-1][1].isoformat()
        now = self.clock()
        listing = self._list_cache()
        if load_client(self.paths) is None:
            return self._range_failed("setup", spans, listing, frm, to)
        try:
            listing = self._maybe_fetch_listing(listing, now)
            calendars = self._calendar_rows(listing[1])
            shown_ids = [c["id"] for c in calendars if c["shown"]]
            zone = local_zone()
            events: list[dict] = []
            for month, nxt in spans:
                key = _month_key(month)
                cached = self._month_cache(key)
                if cached is not None and 0 <= now - cached["fetched"] < MONTH_FRESH:
                    month_events = cached["events"]
                    fetched = cached["fetched"]
                else:
                    month_events = []
                    for cid in shown_ids:
                        month_events += self._fetch_month(cid, month, nxt, zone)
                    fetched = now
                write_private(self.paths.cache / "months" / (key + ".json"),
                              {"fetched": fetched, "lastShown": now, "events": month_events})
                events += month_events
        except GcalError as exc:
            _log(exc)
            return self._range_failed(exc.code, spans, listing, frm, to)
        is_shown = self._shown_check(listing[1])
        events = [e for e in events if is_shown(_text(e.get("calendar")))]
        return {"ok": True, "from": frm, "to": to, "stale": False, "error": "", "events": events}

    def _range_failed(self, code: str, spans: list[tuple[date, date]],
                      listing: tuple | None, frm: str, to: str) -> dict:
        """Fehler wie bei sync: vorhandene Monatsdateien mit `stale` liefern,
        bei `auth`/`setup` und ohne Cache `ok: false` mit leeren Terminen.
        Liest die Monatsdateien absichtlich neu von der Platte: Scheitert
        erst ein spaeterer Monat, sind die vorher in diesem Auftrag frisch
        geholten Monate schon geschrieben und kommen so mit."""
        cached: list[dict] = []
        found = False
        for month, _nxt in spans:
            data = self._month_cache(_month_key(month))
            if data is not None:
                found = True
                cached += data["events"]
        if found and code not in ("auth", "setup"):
            is_shown = self._shown_check(listing[1] if listing else [])
            events = [e for e in cached if is_shown(_text(e.get("calendar")))]
            return {"ok": True, "from": frm, "to": to, "stale": True, "error": code, "events": events}
        return {"ok": False, "from": frm, "to": to, "stale": False, "error": code, "events": []}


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
