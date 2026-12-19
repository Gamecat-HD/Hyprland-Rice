"""Nachgebauter Google-Server fuer die Tests des Helfers (nur 127.0.0.1).

    with FakeGoogle() as fake:
        ep = fake.endpoints()          # Endpoints auf http://127.0.0.1:<port>/...
        fake.queue("POST", "/token", 200, {"access_token": "..."})
        ...

Antworten werden je (Methode, Pfad ohne Abfrage) FIFO ausgegeben; ohne
vorbereitete Antwort kommt 404. Jede eingehende Anfrage landet in
`fake.requests` als { method, path, headers, body }; `headers` ist die
`HTTPMessage` der Anfrage (Namen ohne Ruecksicht auf Gross/Klein,
fehlender Name ergibt None), `body` ist Text.

`queue(..., body)`: dict/list wird JSON (mit Content-Type), str/bytes gehen
roh hinaus, `None` heisst leerer Rumpf (z. B. fuer 304).

Das Modul traegt den Plugin-Ordner selbst in `sys.path` ein, damit
`import gcal` nicht von der Reihenfolge der Importe im Test abhaengt.
"""

from __future__ import annotations

import json
import sys
import threading
import urllib.parse
from collections import deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

_PLUGIN_DIR = str(Path(__file__).resolve().parent.parent)
if _PLUGIN_DIR not in sys.path:
    sys.path.insert(0, _PLUGIN_DIR)

from gcal import Endpoints  # noqa: E402


def _match_path(path: str) -> str:
    return urllib.parse.urlsplit(path).path


class FakeGoogle:
    def __init__(self):
        self._lock = threading.Lock()
        self._queues: dict[tuple[str, str], deque] = {}
        self.requests: list[dict] = []
        self._server = None
        self._thread = None

    def __enter__(self):
        fake = self

        class Handler(BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, format, *args):  # noqa: A002
                pass

            def _serve(self):
                length = int(self.headers.get("Content-Length") or 0)
                raw = self.rfile.read(length) if length > 0 else b""
                body = raw.decode("utf-8", "replace")
                with fake._lock:
                    fake.requests.append({
                        "method": self.command,
                        "path": self.path,
                        "headers": self.headers,
                        "body": body,
                    })
                    queue = fake._queues.get((self.command, _match_path(self.path)))
                    item = queue.popleft() if queue else None
                if item is None:
                    status, payload, headers = 404, b'{"error":"not_queued"}', {"Content-Type": "application/json"}
                else:
                    status, payload, headers = item
                self.send_response(status)
                for name, value in headers.items():
                    self.send_header(name, value)
                self.send_header("Content-Length", str(len(payload)))
                self.end_headers()
                self.wfile.write(payload)

            do_GET = _serve
            do_POST = _serve
            do_PUT = _serve
            do_PATCH = _serve
            do_DELETE = _serve

        self._server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self._server.daemon_threads = True
        self._thread = threading.Thread(
            target=self._server.serve_forever, kwargs={"poll_interval": 0.05}, daemon=True
        )
        self._thread.start()
        return self

    def __exit__(self, *exc):
        if self._server is not None:
            self._server.shutdown()
            self._server.server_close()
            self._server = None
        if self._thread is not None:
            self._thread.join(timeout=5)
            self._thread = None
        return False

    def endpoints(self) -> Endpoints:
        host, port = self._server.server_address[:2]
        base = f"http://{host}:{port}"
        return Endpoints(
            auth=base + "/o/oauth2/v2/auth",
            token=base + "/token",
            revoke=base + "/revoke",
            api=base + "/calendar/v3",
        )

    def queue(self, method: str, path: str, status: int, body: object,
              headers: dict | None = None) -> None:
        headers = headers or {}
        if body is None:
            payload = b""
            hdrs = dict(headers)
        elif isinstance(body, bytes):
            payload = body
            hdrs = dict(headers)
        elif isinstance(body, str):
            payload = body.encode("utf-8")
            hdrs = dict(headers)
        else:
            payload = json.dumps(body, ensure_ascii=False).encode("utf-8")
            hdrs = {"Content-Type": "application/json", **headers}
        with self._lock:
            key = (method.upper(), _match_path(path))
            self._queues.setdefault(key, deque()).append((status, payload, hdrs))
