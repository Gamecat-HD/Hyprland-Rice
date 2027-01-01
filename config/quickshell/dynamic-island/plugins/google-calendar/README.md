# Google Kalender

Zeigt Termine aus Google Kalender in der Notch (Übersicht, Kalenderseite,
Erinnerungen). Eingerichtet wird auf der Seite „Kalender“ im
Einstellungsfenster. Getrennt vom Desktop-Widget `plugins/calendar/`.

Mit Google spricht nur der Helfer `gcal.py` (Python, nur
Standardbibliothek). Verbindungen gehen nur zu `accounts.google.com` (im
Browser), `oauth2.googleapis.com` und `www.googleapis.com`.

## Einrichtung bei Google (einmalig)

Die Shell braucht einen eigenen OAuth-Client vom Typ „Desktop-App“. Den legt
man einmal von Hand in der Google Cloud Console an:

1. **Projekt** anlegen (oder ein vorhandenes nehmen) und dort die
   **Zielgruppe** festlegen: Personal mode, also nur das eigene Konto.
2. **Google Calendar API** für das Projekt einschalten
   (APIs & Dienste → Bibliothek → „Google Calendar API“ → Aktivieren).
3. Unter „Data Access“ die zwei Scopes eintragen, genau diese:
   - `https://www.googleapis.com/auth/calendar.events`
   - `https://www.googleapis.com/auth/calendar.calendarlist.readonly`
4. **Client** anlegen: Anmeldedaten → OAuth-Client-ID → Anwendungstyp
   „Desktop-App“.
5. Die **JSON-Datei herunterladen** (sie beginnt mit `{"installed": …`).

In der Shell: Plugin „Google Kalender“ einschalten, Seite „Kalender“ öffnen,
„Datei wählen“ und die heruntergeladene Datei angeben, dann „Anmelden“. Der
Browser öffnet Googles Zustimmungsseite; danach steht dort, dass man das
Fenster schließen kann. Die heruntergeladene Datei wird nicht mehr gebraucht,
die Shell hat eine Kopie (0600) abgelegt.

### Rückfallweg

`calendar.events` ist ein sensitiver Scope. Ob die Zusagen des Personal mode
(keine Verifikation, keine 7-Tage-Grenze) auch dafür gelten, ist nicht
belegt. Läuft die Anmeldung nach 7 Tagen ab oder scheitert sie:

1. Neues Projekt mit Zielgruppe **„External“**, Status **„In production“**,
   ohne Verifikation. Google zeigt dann bei der Anmeldung einmal den
   Warnbildschirm „nicht überprüfte App“; die 7-Tage-Grenze hängt an
   „Testing“, nicht an „In production“. Für eine privat genutzte App ist das
   zulässig. Neue Client-Datei herunterladen und in der Shell neu wählen; am
   Helfer ändert sich nichts. Danach wieder 8 Tage beobachten.
2. Hält auch das nicht: Wechsel auf die geheimen iCal-Adressen der Kalender
   (nur lesen). Das ist ein eigener Entwurf und hier nicht gebaut.

## Dateien

Alle Dateien 0600, Ordner 0700, atomar geschrieben. Nichts davon steht in
`shell.json`, `plugins.json` oder einem `.dip`-Export; in `plugins.json`
stehen nur `reminders` und `lead`.

```
~/.local/state/dynamic-island/plugins/google-calendar/
    client.json       Kopie der Client-Datei
    token.json        Refresh-Token und Konto (nie das Access-Token)
    calendars.json    welche Kalender angezeigt werden
    fired.json        schon erinnerte Termine
~/.cache/dynamic-island/plugins/google-calendar/
    events.json       Grundfenster (heute − 7 bis heute + 60 Tage)
    calendarlist.json Kalenderliste
    months/JJJJ-MM.json  nachgeladene Monate
```

Das Access-Token lebt nur im Speicher von `gcal.py serve`.

## Protokoll von `gcal.py`

Der Dienst `Main.qml` startet einen Dauerprozess, solange das Plugin an ist:

```
python3 -I gcal.py serve
```

In der Befehlszeile steht nur `serve`; alles andere (auch
Kalender-Kennungen, Titel, Orte) geht über stdin. Je Auftrag eine JSON-Zeile
`{"id": 7, "cmd": "sync", …}`, je Antwort eine Zeile mit derselben `id`
(`{"id": 7, "ok": true, …}`). Aufträge laufen nacheinander. Kaputte Zeilen
und unbekannte Befehle ergeben `{"ok": false, "error": "api"}`, der Prozess
läuft weiter. Er endet bei EOF auf stdin und mit der Shell.

| `cmd` | Felder | Antwort |
|---|---|---|
| `status` | – | `{ ok, state: "setup"\|"signedout"\|"ok"\|"auth", account }` |
| `reload` | – | wie `status`; liest Client-Datei und Token neu (nach `login`/`client`) |
| `sync` | `force` (bool) | `{ ok, updated, stale, error, from, to, calendars, events }` |
| `range` | `from`, `to` (`JJJJ-MM-TT`, `to` exklusiv, höchstens 3 Monate) | `{ ok, from, to, stale, error, events }` |
| `calendars` | – | `{ ok, calendars: [{ id, name, color, primary, role, shown }] }` |
| `show` | `calendar`, `on` (bool) | `{ ok }` |
| `fired` | `fired` (`{ Schlüssel: Zahl }`) | `{ ok, written }`; schreibt `fired.json` (0600), abgemeldet nicht |
| `logout` | – | `{ ok }`; widerruft das Token, löscht Token, Auswahl und Cache |

Kurzprozesse, je eine JSON-Zeile auf stdout:

| Aufruf | Antwort |
|---|---|
| `gcal.py pick` | `{ ok, path }` oder `{ ok: false }` (Dateiauswahl, zenity oder kdialog) |
| `gcal.py client <datei>` | `{ ok }` oder `{ ok: false, error: "setup" }` |
| `gcal.py login` | erst `{ state: "waiting", url }`, dann `{ ok, account }` oder `{ ok: false, error }`; wartet höchstens 5 min, Abbrechen = Prozess beenden |

`error` ist eines von `auth` (Anmeldung ungültig), `network`, `api` (alles
andere), `setup` (keine Client-Datei). Schlägt ein Abruf fehl, kommt der
Cache mit `stale: true`. Ins Log kommt nur der Name des Fehlers und ggf. der
HTTP-Status, nie ein Inhalt.

## Zeitplan im Dienst

- Abgleich alle 5 min, solange die Sitzung entsperrt ist; sofort nach dem
  Entsperren und nach dem Aufwachen (`Events.woke`).
- `refresh(ms)`: Abgleich, wenn der Stand älter ist (Kalenderseite).
- Nach Fehlern in 2, 4, 8 … höchstens 30 min; bei `auth` gar nicht mehr bis
  zur nächsten Anmeldung.
- `need(von, bis)` holt jeden Monat, der nicht seit 15 min vorliegt, einzeln
  mit `range`.
- Stirbt `gcal.py serve`, gelten offene Aufträge als fehlgeschlagen (`api`)
  und der Prozess startet nach 5 s neu.

## Tests

```
cd config/quickshell/dynamic-island
python3 -m unittest discover -s plugins/google-calendar/tests -v
```
