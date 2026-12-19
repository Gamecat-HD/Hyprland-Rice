#!/usr/bin/env python3
"""Google Kalender fuer die Shell (Plugin `google-calendar`).

Nur Python-Standardbibliothek. Der Helfer laeuft entweder kurz oder als
Dauerprozess:

    python3 -I gcal.py serve

`serve` spricht auf stdin/stdout JSON-Zeilen, je Zeile eine Anfrage
{"id": <n>, "cmd": "<name>", ...} und je Zeile eine Antwort
{"id": <n>, ...}. Unbekannte Auftraege, kaputte Zeilen und Fehler ergeben
{"id": <n>, "ok": false, "error": "api"}, der Prozess laeuft weiter.
`serve` endet bei EOF auf stdin. Der Prozess haengt am Elternprozess
(PDEATHSIG).

Antwort von `status`:

    { ok: true, state: "setup"|"signedout"|"ok"|"auth", account }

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

import ctypes
import json
import os
import signal
import sys
import tempfile
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, TextIO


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


def write_private(path: Path, data: object) -> None:
    """Schreibt JSON atomar, Datei 0600, Ordner 0700."""
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    os.chmod(path.parent, 0o700)
    fd, tmp_name = tempfile.mkstemp(dir=path.parent, prefix=".tmp-")
    tmp = Path(tmp_name)
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except BaseException:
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


class Helper:
    def __init__(self, paths: Paths, endpoints: Endpoints,
                 clock: Callable[[], float] = time.time):
        self.paths = paths
        self.endpoints = endpoints
        self.clock = clock
        self._commands = {
            "status": self._status,
        }

    def handle(self, msg: dict) -> dict:
        try:
            cmd = msg.get("cmd")
            method = self._commands.get(cmd) if isinstance(cmd, str) else None
            if method is None:
                raise KeyError(cmd)
            return method(msg)
        except Exception as exc:  # noqa: BLE001
            sys.stderr.write(f"gcal: {type(exc).__name__}\n")
            sys.stderr.flush()
            return {"ok": False, "error": "api"}

    def _status(self, msg: dict) -> dict:
        client = read_json(self.paths.state / "client.json")
        if not isinstance(client, dict) or not isinstance(client.get("installed"), dict):
            return {"ok": True, "state": "setup", "account": ""}
        token = read_json(self.paths.state / "token.json")
        if not isinstance(token, dict) or not token.get("refresh_token"):
            return {"ok": True, "state": "signedout", "account": ""}
        account = token.get("account")
        account = account if isinstance(account, str) else ""
        if token.get("invalid"):
            return {"ok": True, "state": "auth", "account": account}
        return {"ok": True, "state": "ok", "account": account}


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


def main(argv: list[str]) -> int:
    if not argv or argv[0] != "serve" or len(argv) > 1:
        sys.stderr.write("Aufruf: gcal.py serve\n")
        return 2
    ctypes.CDLL("libc.so.6").prctl(1, signal.SIGTERM)
    serve(Helper(Paths.from_home(Path.home()), Endpoints.google()), sys.stdin, sys.stdout)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
