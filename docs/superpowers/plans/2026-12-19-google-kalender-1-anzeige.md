# Google Kalender, Teil 1: Helfer, Dienst und Anzeige in der Notch – Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Die Shell meldet sich bei Google an, gleicht Termine ab und zeigt sie in der Notch (Übersicht, Erinnerungen, Kalenderseite); eingerichtet wird im Einstellungsfenster.

**Architecture:** Ein langlebiger Python-Helfer `plugins/google-calendar/gcal.py` (nur Standardbibliothek) spricht als einziger Teil mit Google und redet mit dem Plugin-Dienst `Main.qml` über JSON-Zeilen. Das Plugin meldet sich beim neuen, anbieterneutralen Kern-Singleton `modules/services/calendar/Events.qml` an; Notch, Kalenderseite und Erinnerungen lesen nur `Events`. Reine Rechenlogik (Tage, Wortlaute, Erinnerungszeiten) liegt in `modules/services/calendar/eventlogic.js` und ist mit `qmltestrunner` getestet.

**Tech Stack:** Python 3.14 (nur Standardbibliothek, `unittest`), QML/Quickshell, Qt Quick Test (`/usr/lib/qt6/bin/qmltestrunner`), Render-Harness `docs/notch-shot/shot.sh` und `docs/settings-shot/shot.sh`, `i18n/check.py`.

**Spec:** `docs/superpowers/specs/2026-12-19-google-kalender-design.md` (umgesetzt werden die Stufen 1–4 aus „Vorgeschlagene Reihenfolge beim Bauen“). Mockups: `docs/mockups/google-kalender/index.html`. Teil 2 (Stufen 5–7): `docs/superpowers/plans/2026-12-19-google-kalender-2-fenster.md`.

Pfade ohne Präfix sind relativ zu `config/quickshell/dynamic-island/`; `docs/…` und `config/…` relativ zur Wurzel des Repos.

## Global Constraints

- Arbeiten nur in einem Git-Worktree (`git worktree add -b google-kalender ~/projects/hyprland-rice-kalender main`). `/home/user/hyprland-rice` ist die laufende Shell (`~/.config/quickshell/dynamic-island` zeigt darauf) und wird nicht angefasst; untracked `config/hypr/custom/` und `config/hypr/monitors.lua.bak` nie anfassen.
- Die Shell nie außerhalb der Sandbox starten (`qs -p …` beendet sonst die laufende Shell). Geprüft wird nur über `docs/*-shot/shot.sh`.
- Helfer nur mit Python-Standardbibliothek; keine neuen Pakete, kein `pip`.
- Scopes, genau diese zwei, von Anfang an: `https://www.googleapis.com/auth/calendar.events` und `https://www.googleapis.com/auth/calendar.calendarlist.readonly`.
- Verbindungen nur zu `accounts.google.com` (Browser), `oauth2.googleapis.com`, `www.googleapis.com`.
- Kein OAuth-Client, Token oder Kalender-Kennung im Repo, in `shell.json`, `plugins.json` oder im `.dip`; in `plugins.json` stehen nur `reminders` und `lead`.
- Access-Token nur im Speicher von `gcal.py serve`, nie auf der Platte (auch nicht tmpfs).
- Kalender-Kennungen, Titel und Orte nie in einer Befehlszeile und nie im Log; der Dauerprozess startet mit genau `python3 -I gcal.py serve`.
- Alle Dateien, die der Helfer schreibt: 0600, Ordner 0700, atomar (temporäre Datei + `os.replace`).
- Zustandsordner `~/.local/state/dynamic-island/plugins/google-calendar/` (`client.json`, `token.json`, `calendars.json`, `fired.json`), Cache `~/.cache/dynamic-island/plugins/google-calendar/` (`events.json`, `calendarlist.json`, `months/JJJJ-MM.json`).
- Grundfenster heute − 7 Tage bis heute + 60 Tage; Abgleich alle 5 min; Kalenderliste höchstens einmal je Stunde; Monate 15 min frisch, nach 30 Tagen ohne Anzeige gelöscht; Cache gilt 24 h.
- Plugin `google-calendar`, Name „Google Kalender“, `builtin`, `defaultEnabled: false`; getrennt von `plugins/calendar/`.
- Abhängigkeiten nur Plugin → Kern; `Events` kennt kein Google.
- Alle Maße und Farben nach `docs/menu-style.md`; neue Texte über `I18n.tr`, englische Fassung in `i18n/en.js`; `python3 i18n/check.py` meldet 0 fehlende.
- Keine Kürzelhinweise, Zähler („3 Termine“, „weitere“), Fußzeilen, Legenden, Pfade im Text; Titel nie eingeklappt und nie auf dem Sperrbildschirm.
- Neue QML-Dateien brauchen nach dem Merge einen Neustart der Shell (`dynamic-island shell -k; dynamic-island shell -d`); das steht im Abschlussbericht, ausgeführt wird es vom Nutzer.

## Review Focus

1. **Sommerzeitwechsel** (29.03.2026, 25.10.2026): Tage werden über lokale Kalenderdaten gezählt, nie über `+ 86 400 000 ms`; ein Termin über die Umstellnacht liegt auf den richtigen Tagen, Vorlauf und Countdown stimmen. Test: Task 5 `test_dst_span`, `test_dst_add_days`.
2. **Ganztägige Daten ohne Uhrzeit** (`"2026-12-19"`): werden als lokale Mitternacht gelesen, nicht als UTC (sonst rutscht der Termin bei negativem Offset auf den Vortag). Test: Task 5 `test_parse_date_is_local`.
3. **Kaputte oder unbekannte Auftragszeile** auf stdin (kein JSON, fehlende `id`, unbekannter `cmd`): der Helfer antwortet mit `{ ok: false, error: "api" }` und läuft weiter, statt abzustürzen und offene Aufträge zu verlieren. Test: Task 1 `test_serve_survives_garbage`.
4. **Beschädigte oder halb geschriebene Datei** (`events.json`, `token.json`, `calendars.json`, `fired.json` leer oder kein JSON): wird behandelt wie „nicht vorhanden“, nichts stürzt ab, `status` liefert einen gültigen Zustand. Test: Task 1 `test_corrupt_files_count_as_missing`; Task 5 `test_prune_fired_ignores_garbage`.
5. **Termine mit fehlenden Feldern** (ohne `summary`, ohne `location`, ohne `organizer`, `attendees` ohne `self`, `reminders` ohne `overrides`): werden normalisiert statt verworfen; ohne Titel zeigt jede Ansicht „(Ohne Titel)“. Test: Task 3 `test_normalize_minimal_event`; Task 5 `test_title_fallback`.

---

## Dateien

| Datei | Verantwortung |
|---|---|
| `plugins/google-calendar/gcal.py` | Helfer: Dateien, OAuth (Kurzprozesse `client`, `login`, `pick`), Dauerprozess `serve` mit `status`, `reload`, `sync`, `range`, `calendars`, `show`, `logout` |
| `plugins/google-calendar/tests/fakegoogle.py` | nachgebauter Google-Server für die Tests (HTTP auf 127.0.0.1) |
| `plugins/google-calendar/tests/test_gcal_*.py` | `unittest`-Tests des Helfers |
| `plugins/google-calendar/plugin.json`, `Main.qml`, `SettingsPage.qml`, `README.md` | Plugin: Manifest, Dienst, Einstellungsseite, Schritte in der Cloud Console |
| `modules/services/calendar/eventlogic.js` | reine Logik ohne Qt-Typen (`.pragma library`) |
| `modules/services/calendar/tests/tst_eventlogic.qml` | Qt-Quick-Tests dazu |
| `modules/services/calendar/Events.qml` | Kern-Singleton: Daten, Index je Tag, Nachladen, Erinnerungen |
| `modules/widgets/EventRow.qml`, `MonthGrid.qml` | Terminzeile, kleines Monatsblatt |
| `modules/bar/components/notch/ReminderCard.qml` | Erinnerungskarte |
| `modules/launcher/CalendarPanel.qml` | Blätter-Seite „Kalender“ |
| geändert: `DatePanel.qml`, `DayColumn.qml`, `Notch.qml`, `LauncherState.qml`, `Config.qml`, `Notifications.qml`, `SessionModes.qml`, `modules/lock/Lock.qml`, `Plugins.qml`, `SettingsCard.qml`, `plugins/plugin.schema.json`, `plugins/README.md`, `NOTCH.md`, `i18n/en.js`, `docs/menu-style.md` | Andockstellen |
| `docs/notch-shot/FakeCalendar.qml`, geändert `docs/notch-shot/shot.sh`, `harness.qml`, `docs/settings-shot/shot.sh` | Attrappen-Quelle und Zustände für die Render-Prüfung |

### Termin-Form (gilt für Helfer, `Events` und alle Ansichten, auch in Teil 2)

`gcal.py` liefert jeden Termin schon anbieterneutral; `Events` ergänzt nur abgeleitete Felder.

```
Termin = {
  id, calendar,              # Google-ID (bei Serien die Instanz-ID), Kalender-Kennung
  title, location,           # "" wenn leer
  allDay,                    # bool
  start, end,                # mit Uhrzeit: ISO mit Offset "2026-12-19T15:30:00+01:00"; ganztägig "2026-12-19", Ende exklusiv
  timeZone,                  # "" wenn Google keine nennt
  etag, link,                # ETag, htmlLink
  series, originalStart,     # recurringEventId / originalStartTime ("" wenn kein Serientermin)
  own, guests,               # organizer.self (fehlt organizer: true); gibt es Gäste außer mir
  kind,                      # eventType, Vorgabe "default"
  reminders,                 # [Minuten] der Popup-Erinnerungen, Standard des Kalenders schon eingesetzt
  reminderMode               # "default" | "custom" | "other" (mehrere oder E-Mail: im Formular „Eigene“)
}
Kalender = { id, name, color, primary, role, shown }   # role = accessRole
```

`Events` ergänzt: `key` (`calendar + "|" + id`), `startMs`, `endMs`, `days` (Tages-Schlüssel), `tint` (gemischte Farbe).

Tages-Schlüssel ist überall `"JJJJ-MM-TT"` (Monat 1-basiert), damit er zum Helfer passt; `DatePanel.todayKey` bleibt wie es ist.

---

## Stufe 1: Helfer, Dienst, Einstellungsseite

### Task 1: Helfer-Gerüst, Dateien und `serve`-Schleife

**Files:**
- Create: `plugins/google-calendar/gcal.py`
- Create: `plugins/google-calendar/tests/fakegoogle.py`
- Test: `plugins/google-calendar/tests/test_gcal_serve.py`

**Interfaces:**
- Produces:
  - `Paths(state: Path, cache: Path)`, `Paths.from_home(home: Path) -> Paths` (Ordner wie in den Global Constraints)
  - `Endpoints(auth: str, token: str, revoke: str, api: str)`, `Endpoints.google() -> Endpoints` (`https://accounts.google.com/o/oauth2/v2/auth`, `https://oauth2.googleapis.com/token`, `https://oauth2.googleapis.com/revoke`, `https://www.googleapis.com/calendar/v3`)
  - `write_private(path: Path, data: object) -> None`, `read_json(path: Path) -> object | None` (fehlend, leer oder kein JSON → `None`)
  - `class Helper(paths: Paths, endpoints: Endpoints, clock: Callable[[], float] = time.time)` mit `handle(msg: dict) -> dict`
  - `serve(helper: Helper, inp: TextIO, out: TextIO) -> None`; `main(argv: list[str]) -> int`
  - `status` → `{ ok: true, state: "setup"|"signedout"|"ok"|"auth", account }`
  - `fakegoogle.FakeGoogle()`: Kontextmanager, `.endpoints() -> Endpoints` (http://127.0.0.1:<port>/…), `.requests: list[dict]` (Methode, Pfad, Kopf, Rumpf), `.queue(method: str, path: str, status: int, body: object, headers: dict = {})` für vorbereitete Antworten (FIFO je Methode+Pfad, sonst 404)

- [ ] **Step 1: Write the failing tests** in `test_gcal_serve.py` (`setUp`: `tempfile.TemporaryDirectory`, `Paths.from_home(tmp)`, `Endpoints` aus `FakeGoogle`; `sys.path` um den Plugin-Ordner ergänzen):

```python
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run (in `config/quickshell/dynamic-island`): `python3 -m unittest discover -s plugins/google-calendar/tests -v`
Expected: FAIL (`ModuleNotFoundError: gcal`)

- [ ] **Step 3: Implement** `Paths`, `Endpoints`, `write_private`, `read_json`, `Helper.handle` (Tabelle `cmd → Methode`, unbekannt oder Ausnahme → `{ ok: false, error: "api" }`, Fehlerklasse ohne Inhalt nach stderr), `serve` (Zeile für Zeile, Antwort immer mit `id` der Zeile oder `None`, `flush` nach jeder Zeile, Ende bei EOF), `main` (`serve` ohne weitere Argumente; setzt vorher PDEATHSIG über `ctypes.CDLL("libc.so.6").prctl(1, signal.SIGTERM)` wie `idlehelper.py`). Kopf-Docstring mit Protokoll wie in `weather.py`. `fakegoogle.py` auf `http.server.ThreadingHTTPServer`.

- [ ] **Step 4: Run tests to verify they pass** – gleicher Befehl, Expected: alle PASS.

- [ ] **Step 5: Commit**

```bash
git add config/quickshell/dynamic-island/plugins/google-calendar
git commit -m "Google Kalender: Helfer-Geruest mit serve-Schleife, Dateien 0600"
```

### Task 2: Zugangsdatei, Anmeldung und Abmelden

**Files:**
- Modify: `plugins/google-calendar/gcal.py`
- Test: `plugins/google-calendar/tests/test_gcal_login.py`

**Interfaces:**
- Consumes: Task 1 (`Paths`, `Endpoints`, `write_private`, `read_json`, `Helper`)
- Produces:
  - Kurzprozess `gcal.py client <datei>` → eine Zeile `{ ok }` oder `{ ok: false, error: "setup" }`; Kopie nach `state/client.json`
  - Kurzprozess `gcal.py pick` → eine Zeile `{ ok, path }` (zenity `--file-selection --file-filter=*.json`, sonst kdialog; abgebrochen: `{ ok: false }`)
  - Kurzprozess `gcal.py login` → erst `{ state: "waiting", url }`, dann `{ ok: true, account }` oder `{ ok: false, error }`
  - `run_login(paths, endpoints, emit: Callable[[dict], None], timeout: float = 300) -> dict`
  - `new_verifier() -> str` (43–128 Zeichen), `challenge_for(verifier: str) -> str` (S256, base64url ohne `=`), `auth_url(client: dict, endpoints, redirect: str, state: str, challenge: str) -> str`
  - `class Api(paths, endpoints, clock)`: `access_token() -> str` (cacht im Speicher bis 60 s vor Ablauf), `request(method, path, params=None, body=None, headers=None) -> tuple[int, dict, dict]`; Fehler `AuthError`, `NetError`, `ApiError(status)`. Grenzen: Zeitlimit 30 s, Antwort höchstens 5 MiB.
  - `reload` → wie `status` (verwirft das Access-Token im Speicher)
  - `logout` → widerruft (`POST revoke`, Fehler ignoriert), löscht `token.json`, `calendars.json`, `fired.json`, den ganzen Cache-Ordner; `client.json` bleibt → `{ ok: true }`

- [ ] **Step 1: Write the failing tests** (Prüfliste aus `timeboxing-google.rs`, gegen `FakeGoogle`; der Loopback-Aufruf geschieht im Test mit `urllib` auf die gemeldete `redirect_uri`):

```python
def test_pkce_rfc7636_example(self):   # RFC 7636 Anhang B, wie in timeboxing-google.rs
    self.assertEqual(challenge_for("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"), "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    self.assertTrue(43 <= len(new_verifier()) <= 128)
def test_auth_url_has_all_parameters(self):
    q = parse_qs(urlparse(auth_url(CLIENT["installed"], self.ep, "http://127.0.0.1:5000", "s", "c")).query)
    self.assertEqual(q["scope"], [SCOPES_JOINED]); self.assertEqual(q["access_type"], ["offline"])
    self.assertEqual(q["prompt"], ["consent"]); self.assertEqual(q["code_challenge_method"], ["S256"])
def test_client_rejects_non_installed(self):   # {"web": …} → error "setup", keine Datei
def test_client_copy_is_0600(self):
def test_wrong_state_is_rejected(self):        # Callback mit falschem state → 400, Login endet mit error "api", keine token.json
def test_other_path_gets_404_then_callback_counts(self):
def test_timeout_ends_login(self):             # timeout=0.5 → {ok: False, error: "network"}, Listener geschlossen
def test_missing_refresh_token_writes_nothing(self):
def test_missing_scope_writes_nothing(self):   # Token-Antwort ohne calendar.events in "scope"
def test_full_login_writes_token_and_account(self):
    # Token-Tausch liefert refresh_token + beide Scopes; calendarList liefert primary "ich@example.org"
    # → {ok: True, account: "ich@example.org"}; token.json 0600 mit refresh_token, account, invalid False
    # und OHNE access_token
def test_request_too_large_is_api_error(self): # Antwort 6 MiB → ApiError
def test_invalid_grant_marks_token_invalid(self):
    # Token-Endpunkt 400 {"error":"invalid_grant"} → AuthError; token.json hat danach invalid True; status → "auth"
def test_401_after_refresh_is_auth(self):
def test_logout_revokes_and_cleans(self):
    # danach: kein token/calendars/fired, kein Cache-Ordner, client.json da; FakeGoogle sah POST /revoke
def test_access_token_never_on_disk(self):
    # nach login + einem Api.request: kein Byte des Access-Tokens in irgendeiner Datei unter tmp
```

- [ ] **Step 2: Run** `python3 -m unittest discover -s plugins/google-calendar/tests -v` – Expected: neue Tests FAIL.

- [ ] **Step 3: Implement.** Listener auf `127.0.0.1:0` mit `http.server`, `state` per `secrets.token_urlsafe(32)`, Vergleich mit `hmac.compare_digest`, Anfrage höchstens 64 KiB, Antwortseite im Browser ein Satz: „Angemeldet. Dieses Fenster kann geschlossen werden.“ bzw. „Anmeldung fehlgeschlagen. Dieses Fenster kann geschlossen werden.“. Nach dem Tausch: erteilte Scopes prüfen, `calendarList` mit `minAccessRole=owner` lesen, `primary`-Kennung als `account`. HTTP über `urllib.request` mit `timeout=30` und gelesener Länge ≤ 5 MiB.

- [ ] **Step 4: Run tests** – Expected: alle PASS.

- [ ] **Step 5: Commit** – `git commit -m "Google Kalender: Anmeldung mit PKCE, Zugangsdatei, Abmelden"`

### Task 3: Abgleich (`sync`), Kalenderliste und Auswahl

**Files:**
- Modify: `plugins/google-calendar/gcal.py`
- Test: `plugins/google-calendar/tests/test_gcal_sync.py`

**Interfaces:**
- Consumes: Task 2 (`Api`, `AuthError`, `NetError`, `ApiError`)
- Produces:
  - `normalize(item: dict, cal: dict) -> dict | None` (Termin-Form; `None` für `status == "cancelled"`, selbst abgelehnt, `eventType == "workingLocation"`)
  - `sync` (Feld `force: bool`) → `{ ok, updated, stale, error, from, to, calendars, events }`; `updated` ISO-Zeit des letzten gelungenen Abgleichs, `from`/`to` Grenzen des Grundfensters als `"JJJJ-MM-TT"` (`to` exklusiv)
  - `calendars` → `{ ok, calendars }`; `show` (Felder `calendar`, `on`) → `{ ok }`
  - Cache-Dateien `events.json` = `{ updated, from, to, etags: {kalender: etag}, events }`, `calendarlist.json` = `{ fetched, items }`; `calendars.json` = `{ shown: {kalender: bool}, lastUsed: "" }`

- [ ] **Step 1: Write the failing tests:**

```python
def test_sync_window_and_params(self):
    # Uhr fest auf 2026-12-19 12:00 lokal; events.list-Parameter:
    # timeMin 2026-12-12T00:00 lokal, timeMax 2027-02-17T00:00 lokal, singleEvents true,
    # orderBy startTime, timeZone = lokale Zone, fields enthält "defaultReminders" und KEIN "description"
    # Antwort: from "2026-12-12", to "2027-02-17"
def test_calendar_list_only_hourly(self):     # zweiter sync nach 10 min: kein GET /users/me/calendarList; mit force doch
def test_paging_follows_next_page_token(self):
def test_304_keeps_cached_events(self):       # If-None-Match mit gespeichertem ETag gesendet, 304 → Termine aus dem Cache
def test_hidden_calendar_not_fetched(self):   # show off → kein events.list für ihn, seine Termine fehlen in der Antwort
def test_selection_default_is_google_selected(self):
def test_network_error_returns_stale_cache(self):  # → ok True, stale True, error "network", Termine aus events.json
def test_network_error_without_cache(self):   # → ok False, error "network", events []
def test_invalid_grant_is_auth(self):         # → ok False, error "auth"
def test_filters(self):                       # cancelled, declined (attendees self responseStatus declined), workingLocation fehlen
def test_normalize_full_event(self):
    ev = normalize(ITEM_SERIES_WITH_REMINDER_OVERRIDES, CAL)
    self.assertEqual(ev["series"], "abc"); self.assertEqual(ev["reminders"], [10])
    self.assertEqual(ev["reminderMode"], "custom"); self.assertFalse(ev["guests"])
def test_normalize_minimal_event(self):       # Review Focus 5
    ev = normalize({"id": "x", "etag": "e", "start": {"date": "2026-12-19"}, "end": {"date": "2026-12-20"},
                    "reminders": {"useDefault": True}}, {"id": "c", "defaultReminders": [{"method": "popup", "minutes": 30}]})
    self.assertEqual((ev["title"], ev["location"], ev["allDay"], ev["own"], ev["reminders"], ev["reminderMode"]),
                     ("", "", True, True, [30], "default"))
def test_reminder_mode_other(self):           # zwei Popups oder ein email → "other"; reminders = nur Popup-Minuten
def test_months_older_than_30_days_removed(self):   # months/2026-01.json mit lastShown vor 31 Tagen fehlt nach sync
def test_no_titles_in_stderr(self):           # sync mit Fehler 500: stderr enthält "500", aber keinen Titel und keine Kalender-Kennung
```

- [ ] **Step 2: Run** – Expected: FAIL.
- [ ] **Step 3: Implement** `sync`, `calendars`, `show`, `normalize`. Feldauswahl genau wie in der Spec („Abruf“). Kalenderfarbe aus `backgroundColor`, Name `summaryOverride` vor `summary`. `stale` und `error` wie `weather.py`. Zeitzone des Rechners über `datetime.now().astimezone().tzinfo` und `/etc/localtime` → IANA-Name (Fallback `"UTC"`).
- [ ] **Step 4: Run tests** – Expected: alle PASS.
- [ ] **Step 5: Commit** – `git commit -m "Google Kalender: Abgleich des Grundfensters, Kalenderauswahl"`

### Task 4: Nachladen ganzer Monate (`range`)

**Files:**
- Modify: `plugins/google-calendar/gcal.py`
- Test: `plugins/google-calendar/tests/test_gcal_range.py`

**Interfaces:**
- Consumes: Task 3 (`normalize`, Auswahl, `Api`)
- Produces: `range` (Felder `from`, `to`, Tage `"JJJJ-MM-TT"`, `to` exklusiv) → `{ ok, from, to, stale, error, events }`; holt jeden berührten Kalendermonat als Ganzes; Monatsdatei `months/JJJJ-MM.json` = `{ fetched, lastShown, events }`

- [ ] **Step 1: Write the failing tests:**

```python
def test_range_fetches_whole_months(self):     # from 2027-03-30 to 2027-04-02 → zwei events.list je Kalender (März, April), Antwort from "2027-03-01", to "2027-05-01"
def test_range_fresh_month_from_cache(self):   # zweiter Aufruf nach 10 min: keine Anfrage; nach 16 min: neue Anfrage
def test_range_updates_last_shown(self):
def test_range_offline_with_cache(self):       # → ok True, stale True, error "network", Termine aus der Datei
def test_range_offline_without_cache(self):    # → {ok: False, error: "network"} mit events []
def test_range_files_are_0600(self):
```

- [ ] **Step 2: Run** – Expected: FAIL.
- [ ] **Step 3: Implement** `range` mit denselben Parametern und Filtern wie `sync`, nur `timeMin`/`timeMax` = Monatsgrenzen.
- [ ] **Step 4: Run tests** – Expected: PASS.
- [ ] **Step 5: Commit** – `git commit -m "Google Kalender: Monate ausserhalb des Grundfensters nachladen"`

### Task 5: Rechenlogik `eventlogic.js`

**Files:**
- Create: `modules/services/calendar/eventlogic.js`
- Test: `modules/services/calendar/tests/tst_eventlogic.qml`

**Interfaces:**
- Produces (alle Zeiten in ms seit Epoche, Tage als `"JJJJ-MM-TT"`; `L = { tr: s => string, weekday: Date => string }` für Texte, Tests geben `tr: s => s` und deutsche Kürzel):
  - `dayKey(d: Date): string`, `parseDay(key: string): Date` (lokale Mitternacht), `addDays(key: string, n: int): string`
  - `parseTime(s: string): number` (ISO mit Offset, oder `"JJJJ-MM-TT"` als lokale Mitternacht)
  - `decorate(ev: object): object` → Termin plus `key`, `startMs`, `endMs`, `days`
  - `spanDays(ev): string[]` (Ende genau 0:00 zählt zum Vortag; ganztägig: Ende exklusiv)
  - `indexByDay(events: array): object` → `{ tag: [Termin] }`, ganztägige zuerst, dann nach Beginn, sonst Lieferreihenfolge
  - `titleOf(ev, L): string` (leer → `L.tr("(Ohne Titel)")`)
  - `timeLabel(ev, L): string` → `"15:30–16:00"`, ganztägig `L.tr("Ganztägig")`; über Mitternacht `"22:00–02:00"`
  - `dayHeading(day, today, L): string` → `"Heute"`, `"Morgen"`, `"Mo 21."`
  - `subline(ev, now, L): string` (Tabelle „Unterzeile“ der Spec)
  - `reminderMinutes(ev, lead: string): int[]` (`lead`: `"google"` oder `"0"`, `"5"`, `"10"`, `"15"`, `"30"`)
  - `firedKey(ev, minutes): string` = `id + "|" + start + "|" + minutes`
  - `due(events, lead, fired: object, from: number, to: number): array` → `[{ ev, minutes, at }]` mit `from < at ≤ to`, nicht in `fired`, nach `at` sortiert
  - `catchUp(events, lead, fired, now): array` → `[{ ev, minutes, kind: "card" | "entry" }]` (Spec „PC war aus“: noch nicht begonnen → `card`, einmal je Termin mit der jüngsten fälligen Erinnerung; läuft → `entry`; vorbei → nichts)
  - `countdown(events, lead, now): object | null` → `{ ev, label }`, `label` `"10 min"` (aufgerundete Minuten) oder `L`-frei `"now"` für die Minute ab Beginn
  - `pruneFired(fired: object, now): object` (Einträge `{ key: endMs }`, fällt 2 Tage nach `endMs` heraus; Nicht-Zahlen fallen heraus)
  - `monthDays(year: int, month: int): string[]` (42 Tage, Montag zuerst; `month` 1-basiert)
  - `monthsBetween(from: string, to: string): string[]` (`"JJJJ-MM"`)

- [ ] **Step 1: Write the failing tests** (`TestCase { name: "EventLogic" }`, `import "../eventlogic.js" as L`); feste Zeit über `new Date(2026, 11, 19, 15, 20)`:

```qml
function test_parse_date_is_local() { compare(L.dayKey(new Date(L.parseTime("2026-12-19"))), "2026-12-19") }   // Review Focus 2
function test_dst_add_days() { compare(L.addDays("2026-03-28", 2), "2026-03-30"); compare(L.addDays("2026-10-24", 2), "2026-10-26") }  // Review Focus 1
function test_dst_span() { compare(L.spanDays(timed("2026-03-28T22:00:00+01:00", "2026-03-29T10:00:00+02:00")), ["2026-03-28", "2026-03-29"]) }
function test_end_at_midnight_counts_to_previous_day() { compare(L.spanDays(timed("2026-12-19T22:00:00+01:00", "2026-12-20T00:00:00+01:00")), ["2026-12-19"]) }
function test_all_day_exclusive_end() { compare(L.spanDays(allDay("2026-12-19", "2026-12-21")), ["2026-12-19", "2026-12-20"]) }
function test_index_order() { /* ganztägig vor 09:00 vor 15:30; gleiche Zeit: Lieferreihenfolge */ }
function test_title_fallback() { compare(L.titleOf({ title: "" }, Lx), "(Ohne Titel)") }   // Review Focus 5
function test_time_label() { compare(L.timeLabel(timed("…15:30…", "…16:00…"), Lx), "15:30–16:00"); compare(L.timeLabel(allDay(…), Lx), "Ganztägig") }
function test_subline_table() {
    // now = 2026-12-19 15:20; Ort "Postfiliale Lindenstraße"
    compare(L.subline(at("15:30", "16:00"), now, Lx), "In 10 Minuten · 15:30–16:00 · Postfiliale Lindenstraße")
    compare(L.subline(at("15:20", "16:00"), now, Lx).split(" · ")[0], "Jetzt")
    compare(L.subline(at("17:40", "18:00"), now, Lx).split(" · ")[0], "In 2 Stunden")
    compare(L.subline(tomorrow("15:30", "16:00"), now, Lx).split(" · ")[0], "Morgen um 15:30")
    compare(L.subline(day("2026-12-21", "09:00"), now, Lx).split(" · ")[0], "Am Mo 21. um 09:00")
    compare(L.subline(allDay("2026-12-20", "2026-12-21"), now, Lx), "Ganztägig · Morgen")
    compare(L.subline(allDay("2026-12-19", "2026-12-20"), now, Lx), "Ganztägig")
}
function test_reminder_minutes() { compare(L.reminderMinutes(withReminders([10, 30]), "google"), [10, 30]); compare(L.reminderMinutes(withReminders([]), "15"), [15]); compare(L.reminderMinutes(allDayWith([600]), "15"), []) }
function test_due_and_fired() { /* Termin 15:30, [10] → at 15:20; due(from 15:19, to 15:20) liefert ihn; mit fired[firedKey] nicht */ }
function test_moved_event_new_key() { verify(L.firedKey(at("15:30"), 10) !== L.firedKey(at("16:00"), 10)) }
function test_catch_up() { /* now 15:25: Beginn 15:30 → card; Beginn 15:00 Ende 16:00 → entry; Ende 15:10 → nichts; zwei fällige Erinnerungen eines Termins → eine card */ }
function test_countdown() {
    compare(L.countdown([at("16:20", "17:00", [10])], "google", now).label, "60 min")
    compare(L.countdown([at("16:21", "17:00", [10])], "google", now), null)
    compare(L.countdown([at("15:30", "16:00", [])], "google", now), null)   // ohne Erinnerung
    compare(L.countdown([at("15:30", "16:00", [])], "10", now).label, "10 min")
    compare(L.countdown([at("15:20", "16:00", [5])], "google", now + 30000).label, "now")
    compare(L.countdown([at("15:20", "16:00", [5])], "google", now + 61000), null)
    compare(L.countdown([allDay("2026-12-19", "2026-12-20", [0])], "google", now), null)
    compare(L.countdown([at("15:40", …, [5], "B"), at("15:40", …, [5], "A")], "google", now).ev.title, "B")  // gleiche Zeit: zuerst geliefert
}
function test_prune_fired_ignores_garbage() { compare(L.pruneFired({ a: now - 3 * 86400000, b: now, c: "x" }, now), { b: now }) }   // Review Focus 4
function test_month_days() { var d = L.monthDays(2026, 12); compare(d.length, 42); compare(d[0], "2026-11-30"); compare(d[41], "2027-01-10") }
function test_months_between() { compare(L.monthsBetween("2027-03-30", "2027-04-02"), ["2027-03", "2027-04"]) }
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input modules/services/calendar/tests`
(Achtung: `/usr/bin/qmltestrunner` ist nicht der Qt-6-Läufer und endet stumm mit Code 1.)
Expected: FAIL (Funktionen fehlen)

- [ ] **Step 3: Implement** `eventlogic.js` (`.pragma library`, keine Qt-Typen außer `Date`). Tage immer über `new Date(y, m, d + n)`.
- [ ] **Step 4: Run tests** – Expected: `Totals: … 0 failed`.
- [ ] **Step 5: Commit** – `git commit -m "Kalender: Rechenlogik fuer Tage, Wortlaute und Erinnerungen"`

### Task 6: Kern-Dienst `Events` (lesend)

**Files:**
- Create: `modules/services/calendar/Events.qml` (`pragma Singleton`)
- Modify: `modules/services/system/SessionModes.qml` (neu `property bool locked: false`), `modules/lock/Lock.qml` (setzt `SessionModes.locked` an beiden Stellen, an denen es `Sounds.locked(…)` ruft)

**Interfaces:**
- Consumes: Task 5 (`eventlogic.js`); die Quelle (Task 7) mit diesen Eigenschaften: `state` (`"setup"|"signedout"|"waiting"|"ok"|"auth"`), `error` (`""|"network"|"api"|"auth"`), `updated` (ms), `calendars`, `events`, `from`, `to`, `months` (`{ "JJJJ-MM": { events, fetched } }`), `lead` (string), `reminders` (bool), `firedPath` (string); Methoden `need(from: string, to: string)`, `refresh(maxAgeMs: int)`
- Produces:
  - `register(source: var): void`, `unregister(source: var): void`
  - `available: bool` (Quelle da und `state` `"ok"` oder `"auth"`)
  - `state: string` (`"ok" | "offline" | "auth"`; `"offline"` wenn `error === "network"`)
  - `updated: real`, `fresh: bool` (Stand jünger als 24 h), `source: var`
  - `calendars: var` (nur angezeigte), `multiColor: bool` (mindestens zwei angezeigt)
  - `eventsOn(day: string): var`, `hasEvents(day: string): bool`, `loaded(day: string): bool`, `need(from: string, to: string): void` (300 ms gebündelt, nur Monate außerhalb `from`/`to` der Quelle)
  - `next: var` (nächster Termin heute mit Uhrzeit, der noch nicht vorbei ist, oder `null`)
  - `tintOf(calendarId: string): color` (Google-Farbe zu 30 % mit `Colors.fgSurfaceVariant` gemischt)
  - `now: real` (minütlich, für Bindungen)
  - `woke()` als Signal (Zeitsprung > 90 s zwischen zwei 30-s-Ticks)

Regeln: Ohne `fresh` oder bei `state === "auth"` liefern `eventsOn`/`hasEvents` leer bzw. `false`. `loaded(day)` ist wahr, wenn `day` in `[from, to)` liegt und schon ein Abgleich da ist, oder in einem Monat aus `months`. Der Index wird nur neu gebaut, wenn sich `events`, `months` oder die Auswahl ändern (Bindungen hängen an der Eigenschaft `index`, die `eventsOn` liest).

- [ ] **Step 1: Implement** `Events.qml` nach dem Interface; Rechnung ausschließlich über `eventlogic.js`.
- [ ] **Step 2: Verify** – Ladeprobe in der Sandbox: `LOG=40 docs/notch-shot/shot.sh overview /tmp/…/ev.png` (von der Repo-Wurzel; `OUT` in den Scratch-Ordner) – Expected: Bild entsteht, Log ohne `is not a type`, `ReferenceError`, `TypeError` aus `calendar/`.
- [ ] **Step 3: Commit** – `git commit -m "Kalender: Kern-Dienst Events (lesend), SessionModes.locked"`

### Task 7: Plugin `google-calendar` (Manifest, Dienst, README)

**Files:**
- Create: `plugins/google-calendar/plugin.json`, `Main.qml`, `README.md`
- Test: `plugins/google-calendar/tests/test_gcal_serve.py` (Ergänzung)

**Interfaces:**
- Consumes: `gcal.py`-Protokoll (Tasks 1–4), `Events.register/unregister` (Task 6)
- Produces (an `plugin.main`, für `SettingsPage.qml` und `Events`): alle Quellen-Eigenschaften aus Task 6, dazu `account: string`, `clientError: string` (`""|"invalid"`), `loginRunning: bool`, `waitingUrl: string`; Methoden `pickClient()`, `login()`, `cancelLogin()`, `logout()`, `syncNow()`, `setShown(calendarId: string, on: bool)`, `request(cmd: string, fields: var, done: var): void` (Teil 2 nutzt es für Schreibbefehle), `setLead(value: string)`, `setReminders(on: bool)`
- Manifest: `id` `google-calendar`, `name` „Google Kalender“, `api` 1, `builtin` true, `defaultEnabled` false, `icon` `calendar_month`, `main` `Main.qml`, `pages.calendar` = `{ "title": "Kalender", "desc": "Google-Konto, Erinnerungen", "icon": "calendar_month", "component": "SettingsPage.qml", "sidebar": true }` (Felder `desc`/`sidebar` kommen mit Task 8), keine `settings`.

Verhalten von `Main.qml`:
- `Process` `serve` mit `command: ["python3", "-I", root.plugin.dir + "/gcal.py", "serve"]`, `stdinEnabled`, `stdout: SplitParser`; offene Aufträge in `{ id: done }`; `onExited`: alle offenen mit `{ ok: false, error: "api" }` beenden, nach 5 s neu starten, solange das Plugin an ist.
- Kurzprozesse `pick`, `client`, `login` je als eigener `Process`; `cancelLogin()` beendet den Login-Prozess; nach `login` und `client` schickt der Dienst `reload`; `waitingUrl` → `Qt.openUrlExternally`.
- Zeitplan: alle 5 min `sync`, solange `!SessionModes.locked`; sofort bei `SessionModes.locked → false` und bei `Events.woke`; `refresh(60000)` macht `sync`, wenn `updated` älter ist; nach Fehler 2, 4, 8 … höchstens 30 min; bei `error === "auth"` kein Abgleich mehr bis `login`.
- `need(from, to)` → `range` für jeden Monat aus `monthsBetween`, der nicht frisch in `months` liegt (15 min).
- `reminders`/`lead` aus `plugin.settings` (Vorgabe `true` / `"google"`), geschrieben mit `plugin.set` (landen so in `plugins.json`, ohne Zeilen unter „Plugins“).
- `Component.onCompleted`: `Events.register(root)`; `Component.onDestruction` und `onDisable()`: `Events.unregister(root)`, Prozess beenden.
- Die Benachrichtigung „Anmeldung bei Google abgelaufen“ kommt erst mit Task 12 (braucht `Notifications.postLocal`).

- [ ] **Step 1: Write the failing test** (sichert „in der Befehlszeile steht nur `serve`“):

```python
def test_main_qml_starts_serve_without_arguments(self):
    qml = (PLUGIN / "Main.qml").read_text()
    self.assertIn('command: ["python3", "-I", root.plugin.dir + "/gcal.py", "serve"]', qml)
    self.assertEqual(qml.count('"serve"'), 1)
def test_manifest_has_no_settings_and_is_off(self):
    m = json.loads((PLUGIN / "plugin.json").read_text())
    self.assertNotIn("settings", m); self.assertFalse(m["defaultEnabled"]); self.assertTrue(m["builtin"])
```

- [ ] **Step 2: Run** `python3 -m unittest discover -s plugins/google-calendar/tests -v` – Expected: die zwei Tests FAIL.
- [ ] **Step 3: Implement** `plugin.json`, `Main.qml`; `README.md` mit den Console-Schritten (Projekt im Personal mode bzw. Zielgruppe, Calendar API, Desktop-Client, JSON herunterladen; Rückfallweg „External / In production“ aus der Spec) und dem Protokoll von `gcal.py`.
- [ ] **Step 4: Verify** – Tests PASS; `config/dynamic-island/bin/dynamic-island plugin validate config/quickshell/dynamic-island/plugins/google-calendar` – Expected: gültig (die CLI prüft bei `pages` nichts außer dem Manifest-Grundgerüst; `desc`/`sidebar` stören nicht). `LOG=40 PRE='…' docs/notch-shot/shot.sh overview x.png` mit `PRE`, der das Plugin in `~/.config/dynamic-island/plugins.json` einschaltet (`"enabled": {"google-calendar": true}`) → Log ohne Fehler aus `google-calendar`.
- [ ] **Step 5: Commit** – `git commit -m "Google Kalender: Plugin-Dienst mit Zeitplan und Anmeldung"`

### Task 8: Plugin-Seiten als eigener Eintrag in der Leiste

**Files:**
- Modify: `modules/services/plugins/Plugins.qml` (`pages` reicht `desc` und `sidebar` durch)
- Modify: `modules/settings/SettingsCard.qml` (`sidebarGroups`: Seiten mit `sidebar: true` als eigene Gruppe vor `["plugins", "info"]`; `sidebarEntry(key)` löst `"@page:…"` zu `{ key, title, desc, icon }` auf)
- Modify: `plugins/plugin.schema.json` (`pages.*.desc: string`, `pages.*.sidebar: boolean`), `plugins/README.md` (Abschnitt `pages`)
- Check: `config/dynamic-island/src/dynamic_island/subcommands/plugin.py` und `config/dynamic-island/rust/cli/src/plugin.rs` – prüfen `pages` bisher nicht; falls doch, beide gleich lockern

**Interfaces:**
- Produces: Manifest-Felder `pages.<name>.desc`, `pages.<name>.sidebar`; Leisteneintrag mit Schlüssel `Plugins.pageSection("google-calendar/calendar")`

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Verify** – `docs/settings-shot/shot.sh look before-look.png` vor und nach der Änderung ohne aktives Plugin: Bilder gleich (`compare -metric AE a.png b.png null:` → `0`). Danach mit aktivem Plugin (Task 9, `PRE`) prüfen.
- [ ] **Step 3: Commit** – `git commit -m "Einstellungen: Plugin-Seiten mit eigenem Leisteneintrag"`

### Task 9: Einstellungsseite „Kalender“

**Files:**
- Create: `plugins/google-calendar/SettingsPage.qml`
- Modify: `docs/settings-shot/shot.sh` (Umgebung `PRE` wie in `notch-shot/shot.sh`: `bash -c "${PRE:-true}; timeout 25 qs …"`)
- Modify: `i18n/en.js`

**Interfaces:**
- Consumes: `plugin.main` aus Task 7; Bausteine `qs.modules.settings` (`SettingsSwitch`, `SettingsDropdown`, `SettingsMenuButton`), `qs.modules.settings.system` (`TextButton`), Stil von `GroupCard`/`SettingsRow` (Zeile 50, Gruppenüberschrift 13 px DemiBold `fgSurfaceVariant`)
- Produces: Seite mit den Gruppen „Google-Konto“, „Anzeigen“, „Erinnerungen“ genau nach Spec „Einstellungen und Einrichtung“, alle Zustände der Tabelle dort; ⋮ „Kalender öffnen“ ist in Teil 1 nicht vorhanden (kommt mit Teil 2, Task 7 dort). Vorlaufzeit-Optionen und gespeicherte Werte: „Wie in Google“ `google`, „Zum Beginn“ `0`, „5 Minuten“ `5`, „10 Minuten“ `10`, „15 Minuten“ `15`, „30 Minuten“ `30`.

Zuordnung der Unterzeilen: `error === "network"` → „Kein Netz, Stand von %1“; `error === "api"` → „Google antwortet nicht, Stand von %1“; sonst „Abgeglichen um %1“ (`%1` = `HH:mm`). `clientError` → „Keine Desktop-Client-Datei“ in `error`.

- [ ] **Step 1: Implement** `SettingsPage.qml` und Einträge in `en.js`.
- [ ] **Step 2: Verify** – je Zustand ein Bild (Plugin über `PRE` einschalten: `~/.config/dynamic-island/plugins.json` im Wegwerf-HOME mit `"enabled": {"google-calendar": true}`):
  - `setup`: keine Dateien
  - `signedout`: `client.json` mit `{"installed": {"client_id": "x", "client_secret": "y"}}`
  - `offline`: zusätzlich `token.json` und `events.json` (Netz ist in der Sandbox aus → „Kein Netz, Stand von …“)
  - `auth`: `token.json` mit `"invalid": true`

  Befehl je Zustand: `PRE='…' docs/settings-shot/shot.sh @page:google-calendar/calendar settings-kalender-<zustand>.png`; Expected: Bilder entsprechen den Mockups `settings-kalender-*.png`; `python3 i18n/check.py` → 0 fehlen.
- [ ] **Step 3: Commit** – `git commit -m "Google Kalender: Einstellungsseite"`

### Task 10: Prüfschritt Stufe 1 (Nutzer, echtes Konto)

Kein Code. Der Ausführende bereitet vor und **übergibt an den Nutzer**; Stufe 1 gilt erst nach Schritt 3 als abgeschlossen. Die Stufen 2–4 (Tasks 11–15) laufen in den 8 Tagen weiter.

- [ ] **Step 1:** Nutzer: Branch mergen oder Worktree als Shell starten, Shell neu starten, Projekt in der Cloud Console anlegen (README), Plugin an, Datei wählen, Anmelden. Notieren: Warnbildschirm ja/nein, beide Scopes erteilt, Eintrag unter „Data Access“. Prüfbar: Kalender erscheinen, `qs -c dynamic-island ipc call plugins call google-calendar status _` zeigt `ok`, Abmelden räumt Zustands- und Cache-Ordner (außer `client.json`).
- [ ] **Step 2:** Token liegen lassen; Datum des Logins in die Spec unter „Risiko“ eintragen.
- [ ] **Step 3: Nach 8 Tagen:** `sync` liefert `ok` → Ergebnis in der Spec festhalten, Stufe 1 abgeschlossen. Liefert es `auth`: Rückfallweg 1 der Spec (neues Projekt „External / In production“), derselbe Test; Teil 2 Stufe 6 bleibt gesperrt.

## Stufe 2: Übersicht der Notch

### Task 11: Terminzeile, Liste und Punkte in der Übersicht

**Files:**
- Create: `modules/widgets/EventRow.qml`
- Create: `docs/notch-shot/FakeCalendar.qml`
- Modify: `modules/bar/components/notch/DatePanel.qml`, `DayColumn.qml`, `Notch.qml` (nur falls `panelBottom` nicht schon über `panel.outerHeight` mitwächst)
- Modify: `modules/services/config/Config.qml` (`notch.events: true`, Meta `"notch.events": { title: "Termine", group: "Aufgeklappt" }`), `i18n/en.js`
- Modify: `docs/notch-shot/shot.sh` (kopiert `FakeCalendar.qml` nach `$WORK/copy/`), `docs/notch-shot/harness.qml` (bei `CAL=1`: `Qt.createComponent("FakeCalendar.qml")`, Objekt an `Events.register`)

**Interfaces:**
- Consumes: `Events.eventsOn`, `hasEvents`, `loaded`, `need`, `multiColor`, `tintOf`, `now` (Task 6); `eventlogic.timeLabel`, `titleOf`
- Produces:
  - `EventRow { required property var event; property bool showColor; property real now; property real timeWidth: 78; signal activated(var event) }` – Höhe 36, Radius 10, Zeit 11 px `fgSurfaceVariant` (laufend: `primary`), Titel 13 px `fgSurface` mit Auslassung, Punkt 6 px nur mit `showColor`, vergangen Deckkraft 0,45, Hover `alpha(fgSurface, 0.04)`
  - `DayColumn.hasEvents: bool` (Punkt 3 px `alpha(fgSurface, 0.5)` unter der Zahl, Streifen 4 px höher)
  - `FakeCalendar.qml`: Quelle nach Task 6 mit zwei Kalendern und Terminen relativ zu jetzt (vergangen, laufend, in 10 min mit Ort und Erinnerung 10, morgen, ganztägig heute, einer am +70. Tag für das Nachladen), `need()` lädt nichts
- Klick auf eine Zeile: `DatePanel` ruft `Events.activate(event)`; ohne Handler (Teil 1) passiert nichts (Spec Stufe 2). Das Zuklappen der Notch kommt mit Teil 2.

Verhalten: Liste unter dem Streifen, Rand 6, Abstand 2, höchstens 4 Zeilen sichtbar, darüber rollt sie; leerer oder nicht geladener Tag: nichts (Karte endet mit dem Streifen). Reihenfolge der Übersicht bleibt Streifen, Termine, „Jetzt läuft“, Akkus. Höhenwechsel mit `Morph` und 150 ms Verzögerung. `Events.need(erster sichtbarer Tag, letzter + 1)` bei jeder Änderung von `focusDay`.

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Verify** (Repo-Wurzel):
  - `CAL=1 docs/notch-shot/shot.sh overview notch-uebersicht.png 900 640` → Liste mit Zeiten, Farbpunkten, vergangener Termin gedämpft; vergleichen mit Mockup `notch-uebersicht.png`
  - `docs/notch-shot/shot.sh overview notch-uebersicht-ohne.png` (ohne `CAL`) → Übersicht unverändert gegenüber `main` (`compare -metric AE` mit einem Bild aus `main` → `0`)
  - `python3 i18n/check.py` → 0 fehlen
- [ ] **Step 3: Commit** – `git commit -m "Notch: Termine in der Uebersicht, Punkte im Streifen"`

## Stufe 3: Erinnerungen

### Task 12: Erinnerungen im Dienst, Eintrag unter der Glocke

**Files:**
- Modify: `modules/services/calendar/Events.qml`
- Modify: `modules/services/notifications/Notifications.qml`
- Modify: `plugins/google-calendar/Main.qml` (einmalige Benachrichtigung „Anmeldung bei Google abgelaufen“ beim Übergang zu `error === "auth"`, App „Kalender“, über `postLocal` mit `quiet: false`; zurückgesetzt nach gelungenem `login`)

**Interfaces:**
- Consumes: `eventlogic.due`, `catchUp`, `countdown`, `pruneFired`, `subline`, `firedKey`; Quelle `lead`, `reminders`, `firedPath`; `Notifications.dnd`, `SessionModes.locked`, `Sounds.play("message")`
- Produces:
  - `Notifications.postLocal(spec: var, quiet: bool): var` – `spec = { appName, summary, body, key, activate: function }`; legt einen Eintrag `{ notif, time, local: true }` an, dessen `notif` die Felder hat, die `NotificationRow` liest (`appName`, `summary`, `body`, `appIcon: ""`, `image: ""`, `urgency: NotificationUrgency.Normal`, `hints: {}`, `actions: [{ identifier: "default", text: "", invoke }]`, `dismiss()`); `quiet` unterdrückt `arrived` (also den Klang aus `Sounds`)
  - `Notifications.findLocal(key: string): var`
  - `Events.countdown: var` (`{ ev, label }` oder `null`; leer bei `state === "auth"`, ohne `fresh` oder mit `reminders === false`)
  - `signal reminderFired(var ev, string subline)` (nur, wenn eine Karte erscheinen darf: nicht gesperrt; Vollbild/Notch entscheidet die Notch)
  - `Events.activateHandler: var` (Funktion oder `null`) und `Events.activate(ev: var): void` (ruft den Handler, sonst nichts) für Klicks auf Zeile, Karte und Eintrag; in Teil 1 ist kein Handler gesetzt, Teil 2 setzt ihn

Regeln (Spec „Erinnerungen“, „Sonderfälle“): Zeitgeber auf die nächste fällige Erinnerung (höchstens 60 s, damit Verschiebungen greifen); bei Start, Entsperren und `woke` `catchUp`. Je Fälligkeit: Eintrag (vorhandenen Eintrag desselben Termins über `findLocal(ev.key)` entfernen und neu oben anlegen), Klang selbst über `Sounds.play("message")` nur ohne „Nicht stören“ und ungesperrt, Eintrag stets mit `quiet: true`; `reminderFired` nur ungesperrt. `fired.json` über `FileView` auf `firedPath`, beim Laden `pruneFired`; wechselt die Quelle zu `signedout`, wird die Liste im Speicher geleert (sonst schriebe `Events` die gerade von `logout` gelöschte Datei neu). Abgesagt/gelöscht: beim nächsten Abgleich verschwinden Eintrag und Countdown (Eintrag über `findLocal` entfernen, wenn der Termin fehlt). Keine Erinnerung bei `state === "auth"`; bei `"offline"` nur mit `fresh`.

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Verify** – `CAL=1 LOG=40 docs/notch-shot/shot.sh notifications notch-glocke.png 900 640` (Attrappen-Termin in 10 min mit Erinnerung 10 → beim Start `catchUp` → Eintrag „Kalender“ in der Liste); Expected: Eintrag sichtbar, Log ohne Fehler. Glocke zählt ihn mit.
- [ ] **Step 3: Commit** – `git commit -m "Kalender: Erinnerungen, Eintrag unter der Glocke"`

### Task 13: Countdown und Erinnerungskarte in der Notch

**Files:**
- Create: `modules/bar/components/notch/ReminderCard.qml`
- Modify: `modules/bar/components/notch/Notch.qml`
- Modify: `modules/services/config/Config.qml` (`notch.reminder: true`, Meta `"notch.reminder": { title: "Erinnerung", group: "Eingeklappt" }`), `i18n/en.js`
- Modify: `docs/notch-shot/harness.qml` (Zustand `reminder`: `notch.showReminder(FakeCalendar-Termin, Unterzeile)`)

**Interfaces:**
- Consumes: `Events.countdown`, `Events.reminderFired`, `Events.activate` (Task 12); `LauncherState.focusedScreen()`, `LauncherState.fullscreenOn(screen)`, `SessionModes.gameMode`, `Notifications.dnd`
- Produces:
  - `Notch.showReminder(ev: var, subline: string): void`, `Notch.reminderOpen: bool`
  - `ReminderCard { property var event; property string subline; topOffset, cardRadius, inset, active; outerWidth, outerHeight }` (Schnittstelle wie `AuthPanel`): Symbol `event` im 38-px-Kreis `alpha(primary, 0.18)`, Titel 13 px, Unterzeile 11 px `fgSurfaceVariant`, Rand 14, Breite `pageWidth`, kein Kopf, keine Knöpfe, nimmt nie den Fokus, Klick → `Events.activate(event)`

Regeln: `reminderOpen` gehört zu `open`, steht in jeder Vorrang-Kette ganz unten (`expandedWidth`/`expandedHeight` nach `authOpen` und `launcherOpen`); eine Karte erscheint nur auf `hostScreen === LauncherState.focusedScreen()`, wenn die Notch zu ist und weder Vollbild, Game Mode noch „Nicht stören“ gilt; 8 s offen, Überfahren hält sie; alles, was die Notch öffnet, schließt sie sofort; nicht nachholen. Countdown: eingeklappt rechts statt des Datums Symbol `event` und `Events.countdown.label` („now“ → `I18n.tr("Jetzt")`) in `primary`, nur mit `Config.notch.reminder`; verdrängt den Visualiser (`showVisualizer` zusätzlich `&& !countdownShown`), das Cover links bleibt.

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Verify:**
  - `CAL=1 docs/notch-shot/shot.sh collapsed notch-countdown.png` → „10 min“ rechts, vergleichen mit Mockup `notch-eingeklappt.png`
  - `CAL=1 docs/notch-shot/shot.sh reminder notch-erinnerung.png` → Karte nach Mockup `notch-erinnerung.png`
  - `docs/notch-shot/shot.sh collapsed notch-ohne.png` gleich dem Bild aus `main`
- [ ] **Step 3: Commit** – `git commit -m "Notch: Countdown und Erinnerungskarte"`

## Stufe 4: Kalenderseite der Notch

### Task 14: Monatsblatt und Blätter-Seite „Kalender“

**Files:**
- Create: `modules/widgets/MonthGrid.qml`, `modules/launcher/CalendarPanel.qml`
- Modify: `modules/launcher/LauncherState.qml` (`views` hängt `["calendar", Config.notch.pageCalendar && Events.available]` ans Ende; `exclusiveModes` um `"calendar"`; `IpcHandler` um `calendar()`)
- Modify: `modules/bar/components/notch/Notch.qml` (`calendarOpen`, in `viewOpen`, `LazyPanel` mit `CalendarPanel`, Breite/Höhe in `launcherWidth`/`launcherHeight`)
- Modify: `modules/services/config/Config.qml` (`notch.pageCalendar: true`, Meta `"notch.pageCalendar": { title: "Kalender", group: "Seiten" }`), `i18n/en.js`, `docs/menu-style.md` (3.9: „Kalender | Keine Termine“)

**Interfaces:**
- Consumes: `eventlogic.monthDays`, `dayHeading`; `Events.*` aus Task 6; `EventRow` (Task 11); `ViewPanel` (Kopf 34, Titel 13 px mittig); `IconButton`, `TextButton`, `SectionLabel`, `EmptyText`
- Produces:
  - `MonthGrid { property int year; property int month; property string selected; property string today; property bool showDots; property var hasDot: day => bool; signal picked(string day); signal monthChanged(int year, int month) }` – Wochentage 11 px `fgSurfaceVariant`, Tage 12 px, heute `error`, gewählt Fläche `alpha(primary, 0.18)`, fremde Monate Deckkraft 0,3, Punkt unter Tagen mit Terminen, Mausrad wechselt den Monat; feste sechs Wochen
  - `CalendarPanel` (Schnittstelle wie `ViewPanel`-Seiten): links Blatt 238 px mit Monat 12 px Medium, `chevron_left`/`chevron_right` (30 px), Textknopf „Heute“ nur abseits des laufenden Monats; rechts Termine ab dem gewählten Tag (Vorgabe heute) bis zum Ende des angezeigten Monats bzw. des Grundfensters, je Tag Überschrift nur bei mindestens zwei Tagen; Leertext „Keine Termine“ nur, wenn geladen; `state === "offline"` und nicht `fresh` → rechts „Kein Netz“; `state === "auth"` → rechts „Anmeldung abgelaufen“ in `error` und Textknopf „Neu anmelden“ (`SettingsState.openPage(Plugins.pageSection("google-calendar/calendar"), {})`); `property bool jumpButton: false` hält die Zeile für den Symbolknopf aus Teil 2 frei (ohne ihn nicht da, Seite 16 px niedriger)
  - `Events.need(erster Tag des Blatts, letzter + 1)` bei jedem Monatswechsel; nicht geladen → keine Punkte, rechts nichts
  - beim Öffnen der Seite `Events.source?.refresh(60000)` (Abgleich, wenn der Stand älter als 60 s ist)

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Verify:**
  - `CAL=1 docs/notch-shot/shot.sh calendar notch-kalender.png 900 640` → nach Mockup `notch-kalender.png`
  - `docs/notch-shot/shot.sh calendar notch-kalender-aus.png` (ohne Quelle) → Seite nicht erreichbar, Bild zeigt die eingeklappte Notch
  - `for s in media control notifications system; do docs/notch-shot/shot.sh $s n-$s.png; done` → gleich den Bildern aus `main`
  - `python3 i18n/check.py` → 0 fehlen
- [ ] **Step 3: Commit** – `git commit -m "Notch: Blaetter-Seite Kalender mit Nachladen"`

### Task 15: Abschluss Teil 1

**Files:**
- Modify: `NOTCH.md` (Termine, Countdown, Karte, Seite „Kalender“), `plugins/README.md` (Plugin `google-calendar` in der Übersicht, falls es dort eine Liste gibt), `docs/settings-style.md` (Seite „Kalender“ unter den geprüften Seiten), `i18n/en.js`

- [ ] **Step 1:** Prüfliste `menu-style.md` Abschnitt 5 für Übersicht, Karte, Countdown, Kalenderseite, Einstellungsseite durchgehen; Abweichungen beheben.
- [ ] **Step 2: Verify** – `python3 -m unittest discover -s plugins/google-calendar/tests -v` → PASS; `QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input modules/services/calendar/tests` → 0 failed; `python3 i18n/check.py --unused` → 0 fehlen, keine neuen ungenutzten; alle Bilder aus Tasks 9, 11, 13, 14 neu und nach `docs/mockups/google-kalender/nachher/` (Vorher/Nachher, Punkt 9 der Prüfliste).
- [ ] **Step 3: Commit** – `git commit -m "Google Kalender Teil 1: Doku und Nachher-Bilder"`

---

## Self-Review

- **Spec-Abdeckung:** Helfer (Befehle der Stufe 1: `status`, `client`, `login`, `reload`, `sync`, `range`, `calendars`, `show`, `logout`) → Tasks 1–4; Pflicht-Tests aus „Was dem Bauenden überlassen bleibt“ (falscher `state`, fehlendes Refresh-Token, Scope, `invalid_grant`, Zeit, Größe, 304, Blättern, `range` mit/ohne Cache, 0600, Befehlszeile nur `serve`, Access-Token auf keiner Datei, Reihenfolge der `id`) → Tasks 1–4, 7. `Events` lesend → 6; Zeitplan, Neustart, Backoff → 7; Einstellungsseite und Leisteneintrag → 8, 9; 8-Tage-Test → 10; Übersicht → 11; Erinnerungen samt Sonderfällen (DnD, belegt, Vollbild, gesperrt, Standby, verschoben, abgesagt, gleichzeitig, mehrere, Neuladen) → 12, 13; Kalenderseite und Nachladen → 14; Fehlertabelle: Übersicht/Kalenderseite/Einstellungen/Glocke → 6, 9, 12, 14. Launcher-Befehl, Sprünge ins Fenster und alles Schreibende → Teil 2.
- **Lücken behoben:** Sperrzustand gab es im Kern nicht (`SessionModes.locked` ergänzt); Benachrichtigungen spielten bei jeder Ankunft den Klang (lokale Einträge mit `quiet`); Plugin-Seiten hatten keinen Leisteneintrag (Task 8); `fired.json` konnte nach Abmelden neu entstehen (Regel in Task 12); Anmeldeablauf überlebte keinen Neustart (`invalid` in `token.json`).
- **Typen:** Termin-Form, Quellen-Eigenschaften und `Events`-API sind einmal definiert und in Teil 2 unverändert übernommen.
- **Proportion:** rund 600 Zeilen gegen 1350 Zeilen Spec (beide Pläne zusammen rund 1050 Zeilen, etwa 78 %); Code nur für Tests und Protokollformen.
