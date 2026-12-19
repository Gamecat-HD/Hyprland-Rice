# Google Kalender in der Shell: Design

Stand 2026-12-19. Entwurf, nichts davon ist gebaut. Mockups:
[`docs/mockups/google-kalender/index.html`](../../mockups/google-kalender/index.html).

Grundlagen: `docs/menu-style.md` (Regeln G1–G7, Anti-KI-Look, Bausteine),
`docs/settings-style.md`, `config/quickshell/dynamic-island/NOTCH.md`,
`plugins/README.md` und aus dem Timeboxing-Projekt
`docs/recherche/google-kalender.md` (Recherche vom 17.12.),
`docs/2026-12-17-empfehlungen-und-kalender-design.md`, `src/gcal.rs`,
`src/bin/timeboxing-google.rs`.

Alles, was hier als **Vorschlag** markiert ist, habe ich ohne Rückfrage
entschieden. Was nur der Nutzer entscheiden kann, steht am Ende unter
„Offene Fragen“. Fünf Lücken aus dem Builder-Check hat der Orchestrator am
2026-12-19 entschieden; sie sind an ihrer Stelle eingearbeitet und mit
„(Entscheidung Orchestrator, vom Nutzer prüfbar)“ markiert.

Pfade ohne Präfix sind relativ zu `config/quickshell/dynamic-island/`.

## Wozu

Die Shell zeigt das Datum, aber nicht, was an dem Tag ansteht. Termine stehen im
Google Kalender, gesehen werden sie bisher nur am Handy oder im Browser. Die
Shell soll die Termine dort zeigen, wo man ohnehin aufs Datum schaut, und
rechtzeitig vor einem Termin Bescheid geben.

## Ziele

1. In der aufgeklappten Notch stehen unter dem Tagesstreifen die Termine des
   Tages, auf dem der Streifen steht.
2. Vor einem Termin meldet sich die Notch einmal und zählt danach eingeklappt
   bis zum Beginn herunter.
3. Eine Kalenderseite in der Notch zeigt den Monat und die Termine der
   nächsten Tage.
4. Anmelden, Kalender auswählen und Vorlaufzeit einstellen geht im
   Einstellungsfenster, einmalig und mit der Maus.
5. Ohne Netz und bei abgelaufener Anmeldung bleibt die Shell benutzbar und sagt
   an genau einer Stelle, was los ist.

## Nicht-Ziele

- Termine anlegen, ändern, löschen oder zu- und absagen. Die Shell liest nur.
  Ein Klick auf einen Termin öffnet ihn im Browser bei Google.
- Mehrere Google-Konten. Ein Konto, beliebig viele Kalender davon.
- Andere Anbieter (CalDAV, ICS, Outlook). Der Dienst im Kern ist so
  geschnitten, dass später eine zweite Quelle andocken kann, gebaut wird sie
  nicht.
- Wochenansicht oder Zeitraster mit Stundenlinien.
- Aufgaben (Google Tasks), Geburtstage aus Kontakten als eigene Funktion,
  Videokonferenz-Knöpfe, Teilnehmerlisten.
- Termine auf dem Sperrbildschirm (siehe Offene Frage 5).
- Kopplung an Timeboxing. Der Kalender „Timeboxing“ ist ein normaler
  Google-Kalender und erscheint dadurch von selbst.

## Anti-Ziele

- Kein Zugriff, der schreiben könnte. Der angefragte Scope ist lesend.
- Keine Termininhalte außerhalb des Rechners: kein eigener Server, keine
  Telemetrie, keine Titel im Log.
- Kein OAuth-Client, kein Token und keine Kalender-Kennung (das kann eine
  E-Mail-Adresse sein) im Repo, in `shell.json`, `plugins.json` oder in einem
  Plugin-Export (`.dip`).
- Kein Dauerprozess, der läuft, wenn das Plugin aus ist.
- Nichts, was `menu-style.md` verbietet: keine Kürzelhinweise, keine
  Pillen-Aktionen, keine Zähler („3 Termine“, „· 2 weitere“), keine
  Fußzeile, keine Legende der Kalenderfarben, kein Pfad im Text.
- Kein Aufklappen der Notch über einem Vollbild-Fenster und nicht bei
  „Nicht stören“.

## Rahmenbedingungen

- Notch ist das einzige Layout (G6). Blätter-Seiten sind `pageWidth` = 548 px
  breit und haben den Kopf aus `launcher/ViewPanel.qml`.
- Die Shell ist selbst der Notification-Server
  (`services/notifications/Notifications.qml`). Eine eingehende Nachricht
  spielt einen Klang und zählt an der Glocke; ein Aufklappen der Notch für
  Nachrichten gibt es seit „Menüs minimal“ nicht mehr
  (`notifications.peekSeconds` ist entfernt).
- Erweiterungen kommen als Plugin (`plugins/<id>/`). Abhängigkeiten laufen
  nur vom Plugin zum Kern, nie umgekehrt.
- Datenhelfer der Shell sind Python-Skripte nur mit Standardbibliothek
  (`plugins/weather/weather.py`); für einige gibt es zusätzlich eine
  Rust-Fassung in `config/dynamic-island/rust/`, die QML bevorzugt, wenn das
  Binary in `~/.local/bin` liegt. Der Rust-Workspace hat bisher keine
  HTTP- oder TLS-Abhängigkeit.
- Auf dem Rechner geprüft am 2026-12-19: `python3` 3.14, `cargo`/`rustc`,
  `xdg-open`, `notify-send`, `secret-tool` und KWallet (`kwalletd6`,
  per D-Bus aktivierbar) sind da. **Nicht** installiert: vdirsyncer, khal,
  gcalcli, GNOME Online Accounts, evolution-data-server, Akonadi/Merkuro.
- Das Repo ist öffentlich (GPL). Zugangsdaten des Nutzers dürfen nie
  hineingeraten.
- Google (aus der Timeboxing-Recherche, dort mit Quellen): Desktop-App-Client
  mit Loopback-Redirect und PKCE ist der vorgesehene Weg; der Geräte-Code-Flow
  kann keine Kalender-Scopes; inkrementelle Autorisierung gibt es bei
  Desktop-Apps nicht; im Personal mode gibt es keine 7-Tage-Grenze, keine
  Verifikation und nur das eigene Konto; Quota 600 Anfragen je Minute und
  Nutzer.

## Machbarkeit

**Ja, das geht, ohne neue Pakete.** Der schwierige Teil (OAuth am Desktop) ist
im Timeboxing-Projekt schon einmal gelöst und getestet, die Shell hat mit dem
Wetter-Plugin ein passendes Muster für einen Datenhelfer, und Notch,
Benachrichtigungen und Einstellungsfenster haben die nötigen Andockstellen.

Die Hürden, ehrlich:

| Hürde | Einschätzung |
|---|---|
| **Einrichtung bei Google** | Einmalig von Hand in der Cloud Console: Projekt im Personal mode, Calendar API einschalten, Desktop-Client anlegen, JSON herunterladen. Das kann die Shell nicht abnehmen. Der Nutzer hat es für Timeboxing schon einmal gemacht. |
| **Scope** | Termintitel brauchen einen lesenden Scope. Das ist die eigentliche Entscheidung, siehe unten. |
| **Token-Speicher** | Refresh-Token liegt dauerhaft auf der Platte. Datei mit Rechten 0600 reicht für einen Einzelplatzrechner und entspricht der Timeboxing-Regel; KWallet wäre möglich, kann aber beim Start nach dem Passwort fragen (Offene Frage 4). |
| **Offline** | Unkritisch. Die Termine liegen im Cache, Erinnerungen laufen aus dem Cache weiter. Nur Änderungen kommen später an. |
| **Abfragefrequenz** | Google kann einem Rechner ohne öffentliche Adresse nichts zuschicken (Push braucht einen HTTPS-Webhook), also wird gepollt. Alle 5 Minuten je sichtbarem Kalender eine Anfrage: bei fünf Kalendern rund 60 Anfragen je Stunde gegen ein Limit von 600 je Minute. Kosten entstehen im Standard-Tier nicht. |
| **Neuer Termin kurz vor Beginn** | Wer am Handy einen Termin anlegt, der in weniger als 5 Minuten beginnt, bekommt am PC unter Umständen keine Erinnerung mehr. Hinnehmbar. |
| **Doppelte Erinnerung** | Das Handy meldet denselben Termin weiterhin. Google bietet keine Möglichkeit, das abzugleichen. Siehe „Erinnerungen“. |
| **Ablauf der Anmeldung** | Wenn die Zusagen des Personal mode auch für unseren Scope gelten (siehe „Risiko“ unten), läuft das Token nicht nach 7 Tagen ab. Es wird ungültig bei Widerruf, nach 6 Monaten ohne Nutzung oder wenn der Client gelöscht wird. Die Shell muss den Fall sauber anzeigen, er ist dann aber selten. |

### Risiko: Personal mode und sensitiver Scope

Die Timeboxing-Recherche belegt „keine Verifikation, keine 7-Tage-Grenze, kein
Warnbildschirm“ im Personal mode nur für die Scopes, die Timeboxing nutzt, und
die sind nicht sensitiv. `calendar.events.readonly` ist sensitiv (Googles
eigenes Beispiel für einen sensitiven Scope ist das Lesen von
Kalenderterminen). Ob die Zusagen des Personal mode dafür genauso gelten, ist
**nicht belegt** und lässt sich nur am echten Konto klären. Das ist das größte
offene Risiko des Entwurfs: Eine Anmeldung, die jede Woche abläuft, wäre nicht
benutzbar.

**Früher Prüfschritt, Teil von Stufe 1, bevor irgendeine Ansicht gebaut wird:**

1. Erster echter Login mit dem fertigen Helfer und den zwei Scopes. Notieren:
   Zeigt Google einen Warnbildschirm („nicht überprüfte App“)? Werden beide
   Scopes erteilt? Wie führt die Console sie unter „Data Access“?
2. Das Token liegen lassen und weiter abgleichen. **Nach 8 Tagen prüfen:**
   Liefert `sync` noch `ok`, oder `auth` (`invalid_grant`)?
3. Erst wenn Schritt 2 besteht, gilt Stufe 1 als abgeschlossen. Die Stufen 2
   bis 4 dürfen in den 8 Tagen parallel entstehen, weil sie nur `Events`
   lesen und vom Weg der Anmeldung nicht abhängen.

**Rückfallweg, falls das Token nach 7 Tagen abläuft oder der Login scheitert**
(in dieser Reihenfolge):

1. Neues Projekt mit Zielgruppe „External“, Status „In production“, ohne
   Verifikation. Für sensitive Scopes zeigt Google dann einmal den
   Warnbildschirm; die 7-Tage-Grenze ist laut Recherche an „Testing“
   gekoppelt, nicht an „In production“. Für eine privat genutzte App ist das
   nach Googles Regeln zulässig. Am Helfer ändert sich nichts, nur die
   Client-Datei. Danach derselbe 8-Tage-Test.
2. Hält auch das nicht: Quelle wechseln auf die geheimen iCal-Adressen der
   Kalender (nur lesen, kein OAuth, laut Recherche dafür tauglich). Der
   Helfer bekäme dann einen `.ics`-Leser samt Serienterminen statt der API,
   die Adressen lägen mit 0600 im State-Ordner. `Events`, alle Ansichten und
   die Erinnerungen blieben gleich, weil sie nur den Kern-Dienst kennen.
   Verloren gingen Kalenderfarben und möglicherweise die
   Standard-Erinnerungen; das wäre ein eigener kleiner Entwurf.

### Der Konflikt mit der Timeboxing-Entscheidung

Timeboxing nutzt nur `calendar.app.created` und `calendar.freebusy`, und der
Nutzer hat dort festgelegt: „Titel anderer Termine sieht die App nie.“ Eine
Kalenderansicht ohne Titel ist wertlos, die Shell braucht also

- `https://www.googleapis.com/auth/calendar.events.readonly`
  („View events on all your calendars“) für die Termine und
- `https://www.googleapis.com/auth/calendar.calendarlist.readonly`
  („See the list of Google calendars you’re subscribed to“) für Namen und
  Farben der Kalender und die Auswahl.

Beides ist nur lesend. `calendar.readonly` würde auch gehen, ist aber breiter
(Einstellungen, Freigaben) und bringt nichts, was die Shell braucht.
Die Standard-Erinnerungen eines Kalenders liefert `events.list` im Feld
`defaultReminders` mit, dafür ist kein weiterer Scope nötig (geprüft in der
Google-Referenz am 2026-12-19).

Das widerspricht der Timeboxing-Entscheidung nicht zwingend: Dort ging es um
eine App, die auf einem Server läuft und Daten an eine KI weitergibt. Die
Shell läuft lokal und gibt nichts weiter. Es ist trotzdem eine neue
Berechtigung für ein Programm auf dem Rechner, und der Nutzer muss sie bewusst
erteilen (Offene Frage 1).

### Kann die Shell den OAuth-Client von Timeboxing mitnutzen?

Technisch ja: Die Scopes stehen in der Anfrage, nicht am Client. Derselbe
Desktop-Client kann mit anderen Scopes ein zweites, eigenes Refresh-Token
bekommen (eigener Consent, das Timeboxing-Token bleibt gültig).

**Vorschlag: nicht mitnutzen, sondern ein eigenes Projekt im Personal mode mit
eigenem Desktop-Client.** Gründe:

- Google führt Zustimmungen je Projekt, nicht je Programm. Hat das Projekt
  einmal die Erlaubnis, Titel zu lesen, kann jeder Client dieses Projekts sie
  anfragen. Die Zusage „Timeboxing sieht nie Titel“ wäre dann nur noch eine
  Frage des Codes, nicht mehr der Berechtigung. (Das Verhalten kenne ich aus
  Googles Beschreibung gemeinsamer Zustimmungen innerhalb eines Projekts; ich
  habe es nicht am echten Konto geprüft.)
- Der Zugriff der Shell lässt sich im Google-Konto einzeln widerrufen, ohne
  Timeboxing abzuklemmen.
- Die Client-Datei von Timeboxing muss dafür nicht angefasst werden.

Aufwand: einmal rund fünf Minuten in der Console.

### Ist der Timeboxing-Code wiederverwendbar?

- `src/bin/timeboxing-google.rs` (Loopback-Listener auf `127.0.0.1` mit
  freiem Port, PKCE S256, `state` mit Vergleich in konstanter Zeit,
  `access_type=offline`, `prompt=consent`, Prüfung der erteilten Scopes,
  Zeit- und Größenlimits, atomar schreiben): **als Vorlage ja, eins zu eins
  nur in Rust.** Die Tests dort sind die Prüfliste für die Shell-Fassung.
- `src/gcal.rs`, Teil `Client` (Access-Token holen und cachen, `invalid_grant`
  erkennen, Fehler aus Antworten lesen): ebenso als Vorlage.
- `src/gcal.rs`, Teil `sync` (SQLite, Timeboxen, `syncToken`, Schreiben mit
  ETag): **nein.** Die Shell schreibt nicht und braucht ein Zeitfenster statt
  eines vollständigen Abgleichs.

## Approaches

### A. Eigener Helfer im Plugin, Python nur mit Standardbibliothek (empfohlen)

Ein Skript `gcal.py` im Plugin-Ordner macht Anmeldung (Loopback + PKCE) und
Abruf über die Calendar API, QML startet es wie beim Wetter als kurzen Prozess.

- Dafür: keine neuen Pakete und keine neuen Abhängigkeiten; dasselbe Muster wie
  `weather.py`; das Plugin bleibt ein Ordner und lässt sich exportieren;
  genau die Scopes und Felder, die wir wollen; Erinnerungen und Farben kommen
  direkt aus der API.
- Dagegen: OAuth wird ein zweites Mal geschrieben (rund 300 Zeilen, nach der
  Vorlage aus Timeboxing, mit denselben Tests).

### B. Eigener Helfer als Rust-Binary im Workspace der Shell

Wie A, aber als `dynamic-island-calendar` in `config/dynamic-island/rust/`,
mit dem Code aus Timeboxing.

- Dafür: der Anmelde-Code ist getestet und wird nur verschoben; passt zur
  Richtung „Helfer nach Rust“.
- Dagegen: der Workspace bekäme zum ersten Mal einen HTTP-Client samt
  TLS-Stack (`ureq` + `rustls`), das verlängert jeden Bau durch
  `shellupdate.sh` und `install.sh`; das Binary liegt außerhalb des
  Plugin-Ordners; nach der Konvention der Shell gibt es zu jedem Rust-Helfer
  ohnehin eine Python-Fassung als Rückfall, die müsste also trotzdem
  geschrieben werden.

### C. Vorhandene Werkzeuge

vdirsyncer + khal (CalDAV), gcalcli oder GNOME Online Accounts mit
evolution-data-server.

- Nichts davon ist installiert. Jede Variante bringt Pakete, eigene
  Konfigurationsdateien und einen eigenen Token-Speicher mit.
- vdirsyncer und gcalcli brauchen nach meinem Kenntnisstand ebenfalls einen
  eigenen OAuth-Client aus der Cloud Console (nicht nachgeprüft); die
  Einrichtung bei Google spart man also nicht.
- Die Shell müsste trotzdem einen Helfer haben, der `.ics`-Dateien oder
  Programmausgaben liest, Serientermine auflöst und Erinnerungen berechnet.
  Die Anmeldung fände im Terminal statt, nicht im Einstellungsfenster.
- GNOME Online Accounts zieht den GNOME-Unterbau auf ein System mit KWallet
  und fragt breitere Rechte an, als wir brauchen.

### D. Daten über den Timeboxing-Server

- Der Server darf nur Frei/Belegt lesen. Die Shell bekäme Blöcke ohne Titel.
- Um Titel zu liefern, müsste Timeboxing genau die Berechtigung bekommen, die
  der Nutzer dort ausgeschlossen hat.
- Die Shell hinge an der Erreichbarkeit und Anmeldung eines privaten Servers.

### Empfehlung

**A.** Später kann B als Rust-Fassung desselben Protokolls dazukommen, so wie
bei `idle`, `bluetooth-agent` und `looks`. C und D lösen das Problem nicht
oder nur mit mehr Teilen.

## Design

### Aufbau

```
Google  ──HTTPS──  gcal.py  ──JSON (stdout)──  Plugin google-calendar (Main.qml)
                                                       │ meldet sich an
                                               Kern: services/calendar/Events.qml
                                                       │ liest
              ┌───────────────┬────────────────────────┼──────────────────┐
        Notch-Übersicht   Notch eingeklappt      Kalenderseite     Desktop-Widget
        (DatePanel)       (Countdown)            (CalendarPanel)   (später)
```

| Teil | Ort | Aufgabe |
|---|---|---|
| Helfer | `plugins/google-calendar/gcal.py` | Anmeldung, Abruf, Cache, Kalenderauswahl, Abmelden. Einziger Teil, der mit Google spricht und das Token kennt. |
| Plugin-Dienst | `plugins/google-calendar/Main.qml` | Startet den Helfer nach Zeitplan und auf Anfrage von `Events` (Nachladen), hält das Ergebnis, meldet sich bei `Events` an, stellt den Launcher-Befehl „Kalender“. |
| Einstellungsseite | `plugins/google-calendar/SettingsPage.qml` (Manifest `pages`) | Konto, Kalenderauswahl, Erinnerungen. |
| Termin-Dienst | `modules/services/calendar/Events.qml` (neu, Singleton, Kern) | Anbieterneutral: Termine, Kalender, Zustand, nächste Erinnerung. Löst Erinnerungen aus. Weiß nichts von Google. |
| Terminzeile | `modules/widgets/EventRow.qml` (neu) | Eine Zeile für Übersicht und Kalenderseite. |
| Übersicht | `modules/bar/components/notch/DatePanel.qml`, `DayColumn.qml`, `Notch.qml` | Liste unter dem Streifen, Punkt an Tagen mit Terminen, Countdown eingeklappt, Erinnerungskarte. |
| Kalenderseite | `modules/launcher/CalendarPanel.qml` (neu), `LauncherState.qml`, `LauncherActions` | Blätter-Seite „Kalender“, Launcher-Befehl. |
| Einstellungen | `modules/services/config/Config.qml` (`notch.*` + `meta`), `i18n/en.js` | Schalter für die Anzeigen in der Notch. |

Der Kern-Dienst ist der Grund, warum `DatePanel` (Kern) Termine zeigen kann,
ohne ein Plugin zu kennen: Das Plugin ruft `Events.register(...)`, der Kern
liest nur `Events`. Ist das Plugin aus oder nicht angemeldet, ist
`Events.available` falsch und die Shell sieht aus wie heute.

**Vorschlag:** neues Plugin `google-calendar` (Name „Google Kalender“,
`builtin`, Vorgabe **aus**), getrennt vom bestehenden `plugins/calendar/`
(Desktop-Widget „Kalender“).

### Daten und Dienst

**Helfer `gcal.py`**, Aufruf wie beim Wetter mit `python3 -I`. Befehle:

| Befehl | Wirkung | Ausgabe (JSON, eine Zeile je Meldung) |
|---|---|---|
| `status` | liest nur lokale Dateien | `{ state: "setup" \| "signedout" \| "ok" \| "auth", account }` |
| `client <datei>` | prüft die Datei aus der Console (Typ `installed`) und legt eine Kopie mit 0600 ab | `{ ok }` oder `{ ok: false, error }` |
| `login` | startet den Loopback-Listener, meldet die Adresse, wartet höchstens 5 Minuten | erst `{ state: "waiting", url }`, dann `{ ok, account }` |
| `sync [--force]` | holt Kalenderliste und Termine des Grundfensters, schreibt den Cache | `{ ok, updated, stale, error, calendars, events }` |
| `range <von> <bis>` | holt die Termine eines Zeitraums außerhalb des Grundfensters (Tage als `JJJJ-MM-TT`, `bis` exklusiv), schreibt den Cache je Monat | `{ ok, from, to, stale, error, events }`; ohne Netz und ohne Cache `{ ok: false, error: "network" }` |
| `calendars` | liest die Kalenderliste samt Auswahl aus dem State-Ordner | `{ ok, calendars: [{ id, name, color, shown }] }` |
| `show <id> <on\|off>` | schreibt die Auswahl eines Kalenders in den State-Ordner | `{ ok }` |
| `logout` | widerruft das Token bei Google, löscht Token und Cache | `{ ok }` |

- Den Browser öffnet QML mit der gemeldeten Adresse (`Qt.openUrlExternally`).
  Die Antwortseite im Browser sagt in einem Satz, dass man das Fenster
  schließen kann.
- `error` ist eines von `auth` (Token ungültig, `invalid_grant` oder 401 nach
  Erneuern), `network`, `api` (alles andere, mit Statuscode im Log, ohne
  Inhalt), `setup`.
- Schlägt ein Abruf fehl, liefert der Helfer den Cache mit `stale: true`
  (wie `weather.py`).
- Alle Befehle der Tabelle, auch `range`, `calendars` und `show`, gehören zu
  Stufe 1 (Entscheidung Orchestrator, vom Nutzer prüfbar).

**Abruf.** Das **Grundfenster** ist heute − 7 Tage bis heute + 60 Tage. Je
sichtbarem Kalender
`events.list` mit `timeMin` = heute − 7 Tage, `timeMax` = heute + 60 Tage,
`singleEvents=true`, `orderBy=startTime`, `timeZone` = Zeitzone des Rechners
und einer `fields`-Auswahl. Serientermine löst damit Google auf.

**Vorschlag: Zeitfenster statt `syncToken`.** `syncToken` verträgt sich nicht
mit `timeMin`/`timeMax`, würde also den ganzen Kalender samt Vergangenheit
abgleichen und lokal halten. Für eine Anzeige, die nur liest, ist das Fenster
einfacher, sparsamer mit Daten und immer vollständig. Unveränderte Kalender
kosten über `If-None-Match` nur eine leere Antwort.

Geholt wird nur, was gezeigt wird:
`id, status, summary, start, end, location, htmlLink, reminders,
eventType, attendees(self, responseStatus)` sowie `defaultReminders` des
Kalenders. Aus der Kalenderliste: `id, summary, summaryOverride,
backgroundColor, primary, selected`.

Nicht gezeigt werden: abgesagte Termine, Termine, die der Nutzer abgelehnt
hat, und `workingLocation`-Einträge.

**Nachladen außerhalb des Grundfensters** (Entscheidung Orchestrator, vom Nutzer prüfbar)**.**
Blättert die Kalenderseite auf einen Monat oder dreht der Streifen auf einen
Tag, der nicht im Grundfenster liegt, lädt die Shell nach:

- `Events.need(von, bis)` meldet den Bedarf; das Plugin ruft `range`.
  Die Kalenderseite fragt den angezeigten Monat an (das ganze Blatt mit den
  Randtagen der Nachbarmonate), der Streifen den Monat des Tages in der Mitte
  und, wenn die sichtbaren Spalten über die Monatsgrenze reichen, den
  Nachbarmonat dazu.
- Der Helfer holt und speichert **ganze Kalendermonate**, eine Datei je Monat
  mit 0600, mit derselben `fields`-Auswahl und denselben Filtern wie `sync`.
- Ein nachgeladener Monat gilt 15 Minuten als frisch; danach wird er beim
  nächsten Anzeigen neu geholt und bis dahin aus dem Cache gezeigt. Der
  5-Minuten-Abgleich betrifft nur das Grundfenster.
- Monatsdateien, die länger als 30 Tage nicht angezeigt wurden, löscht der
  Helfer beim nächsten `sync`. Abmelden löscht alle.
- Schnelles Blättern bündelt die Anfragen (kurze Verzögerung, nur der
  zuletzt angezeigte Zeitraum wird geholt).
- **Solange geladen wird, zeigt die Shell für diesen Zeitraum nichts:** keine
  Punkte, keine Termine, keinen Leertext, keinen Spinner, keine Ladezeile.
  Ohne Netz und ohne Cache für den Monat bleibt es dabei. „Keine Termine“
  steht nur da, wenn der Zeitraum geladen und wirklich leer ist.
- Erinnerungen entstehen nur aus dem Grundfenster.

**Zeitplan** (im Plugin-Dienst):

- alle 5 Minuten, solange die Sitzung entsperrt ist;
- sofort nach Entsperren und nach dem Aufwachen;
- beim Öffnen der Kalenderseite, wenn der Stand älter als 60 Sekunden ist;
- die Kalenderliste nur einmal je Stunde;
- nach einem Fehler in 2, 4, 8 … höchstens 30 Minuten wieder; bei `auth`
  gar nicht mehr, bis der Nutzer sich neu anmeldet.

**`Events` (Kern)** bietet: `available`, `state`
(`"ok" | "offline" | "auth"`), `updated`, `calendars`, `eventsOn(tag)`,
`hasEvents(tag)`, `loaded(tag)` (falsch, solange der Tag weder im
Grundfenster noch in einem geladenen Monat liegt), `need(von, bis)`, `next`
(nächster Termin heute), `countdown` (Termin, auf den eingeklappt
heruntergezählt wird, oder `null`). Tage werden über einen Tages-Schlüssel abgefragt, so
wie `DatePanel.todayKey`, damit die Spalten nicht jede Minute neu rechnen.

### Erinnerungen

**Wann.** Einstellung „Vorlaufzeit“ mit den Werten
„Wie in Google“, „Zum Beginn“, „5 Minuten“, „10 Minuten“, „15 Minuten“,
„30 Minuten“.

- **Vorschlag: Vorgabe „Wie in Google“.** Die Shell nimmt die
  Popup-Erinnerungen des Termins (eigene oder die Standard-Erinnerungen des
  Kalenders). Was man am Handy einstellt, gilt damit auch am PC, und ein
  Termin ohne Erinnerung bleibt still. E-Mail-Erinnerungen werden ignoriert.
- Bei einer festen Vorlaufzeit bekommt jeder Termin mit Uhrzeit genau eine
  Erinnerung; ganztägige Termine bekommen dann keine.
- **„Wie in Google“ im Detail** (Entscheidung Orchestrator, vom Nutzer prüfbar)**:** Hat ein
  Termin mehrere Popup-Erinnerungen, löst **jede** Karte und Klang aus. Unter
  der Glocke gibt es je Termin aber genau **einen** Eintrag; die nächste
  Erinnerung desselben Termins aktualisiert ihn (neue Unterzeile, rückt nach
  oben), statt einen zweiten daneben zu legen.
- **Ganztägige Termine** (Entscheidung Orchestrator, vom Nutzer prüfbar): Karte und Eintrag zur
  Zeit der Erinnerung aus Google, **kein** Countdown.

**Unterzeile** von Karte und Eintrag (Entscheidung Orchestrator, vom Nutzer prüfbar): erst
der Abstand, dann Zeit, dann Ort, getrennt mit „ · “.

| Abstand zum Beginn | Wortlaut |
|---|---|
| unter 60 Minuten | „In 10 Minuten“ (bei 0: „Jetzt“) |
| ab 60 Minuten, Beginn heute | „In 2 Stunden“ (auf volle Stunden gerundet) |
| Beginn morgen | „Morgen um 15:30“ |
| Beginn später | „Am Mo 21. um 09:00“ |
| ganztägig | „Ganztägig · Morgen“ bzw. „Ganztägig · Mo 21.“ (heute: nur „Ganztägig“) |

Steht der Abstand schon mit Uhrzeit da („Morgen um 15:30“), folgt die Zeit
nicht noch einmal, nur das Ende entfällt. Beispiel für heute:
„In 10 Minuten · 15:30–16:00 · Postfiliale Lindenstraße“.

**Wo.** Drei Stufen, alle in der Notch, keine neue Fläche:

1. **Meldung.** Zum Zeitpunkt der Erinnerung klappt die Notch auf dem
   Bildschirm mit dem Fokus für 8 Sekunden auf und zeigt eine Karte: Symbol
   im Kreis, Titel, darunter die Unterzeile. Dazu der Klang „Neue Nachricht“.
   Überfahren hält sie offen, ein Klick öffnet den Termin im Browser. Die
   Karte nimmt nie den Tastaturfokus.
   **Die Karte klappt nur auf, wenn die Notch eingeklappt und frei ist**
   (Entscheidung Orchestrator, vom Nutzer prüfbar). Ist sie belegt (pkexec-Dialog,
   Launcher, Zwischenablage, Wallpaper- oder Theme-Auswahl, Power-Menü,
   Plugin-Ansicht, offene Übersicht oder eine Blätter-Seite), gibt es keine
   Karte, nur Klang und Eintrag. **Die Karte wird nicht nachgeholt**, wenn
   die Notch später frei wird. In der Vorrang-Kette von `Notch.qml` steht sie
   damit ganz unten: Alles, was die Notch öffnet, verdrängt auch eine gerade
   gezeigte Karte sofort.
2. **Countdown** (Entscheidung Orchestrator, vom Nutzer prüfbar)**.** Eingeklappt steht
   rechts, wo sonst das Datum steht, ein Kalendersymbol und die Zeit bis zum
   Beginn („10 min“), in `primary`. Er läuft **immer ab 60 Minuten vor
   Beginn**, unabhängig davon, wann die Erinnerung fällig ist, und nur für
   Termine mit Uhrzeit, die mindestens eine Popup-Erinnerung haben oder für
   die die feste Vorlaufzeit gilt. Ab dem Beginn steht dort eine Minute lang
   „Jetzt“, dann wieder das Datum. Läuft Musik, hat der Countdown Vorrang vor
   den Pegeln; das Cover links bleibt. Ist die Notch gerade offen, erscheint
   er, sobald sie wieder eingeklappt ist.
3. **Eintrag.** Gleichzeitig mit der Meldung landet die Erinnerung als
   normale Benachrichtigung der App „Kalender“ in der Liste unter der Glocke,
   je Termin einer. Dort findet man sie, wenn man gerade nicht hingesehen
   hat.

**Vorschlag: kein Schlummern.** Der Countdown ist die bleibende Erinnerung;
ein Knopf „Später erinnern“ wäre ein zweites Element für dieselbe Funktion
(G1). Die Karte hat deshalb keine Knöpfe (Offene Frage 6).

**Sonderfälle:**

| Fall | Verhalten |
|---|---|
| „Nicht stören“ an | kein Aufklappen, kein Klang; Countdown und Eintrag bleiben |
| Notch belegt (Dialog, Launcher, Übersicht, Blätter-Seite) | keine Karte, auch nicht später; Klang und Eintrag sofort, Countdown sobald eingeklappt (Entscheidung Orchestrator, vom Nutzer prüfbar) |
| Vollbild-Fenster oder Game Mode | kein Aufklappen; Klang, Countdown und Eintrag bleiben |
| Bildschirm gesperrt | kein Klang, nur Eintrag (der Zähler am Sperrbildschirm zählt ihn mit); nach dem Entsperren läuft der Countdown, falls der Termin noch nicht begonnen hat |
| PC war aus oder im Standby | Beim Start und beim Aufwachen wird nachgeholt: Termin noch nicht begonnen → Meldung jetzt, einmal. Termin läuft schon → nur Eintrag. Termin vorbei → nichts. |
| Termin wird verschoben | Die Erinnerung gilt für die neue Zeit; war sie schon gemeldet, meldet sie sich für die neue Zeit noch einmal |
| Termin wird abgesagt | laufender Countdown und der Eintrag unter der Glocke verschwinden beim nächsten Abgleich |
| Zwei Termine gleichzeitig | zwei Einträge; Karte und Countdown zeigen den früheren, bei gleicher Zeit den zuerst gelieferten |
| Mehrere Erinnerungen an einem Termin | jede meldet sich; der eine Eintrag unter der Glocke wird aktualisiert. Wurde er weggewischt, entsteht er bei der nächsten Erinnerung neu |
| Shell wird neu geladen | Gemeldetes steht in `fired.json`, Schlüssel = Termin-ID + Startzeit + Minuten-Vorlauf (Entscheidung Orchestrator, vom Nutzer prüfbar); nichts kommt doppelt, und eine verschobene Startzeit ergibt einen neuen Schlüssel |

**Doppelte mit dem Handy.** Technisch nicht vermeidbar: Google gleicht weder
ab, wo eine Erinnerung gezeigt, noch wo sie weggewischt wurde. Was die Shell
tut: Ist der Bildschirm gesperrt, bleibt sie still und überlässt dem Handy das
Melden. Wer am PC sitzt, bekommt beide. Wem das zu viel ist, schaltet eine
Seite ab: „Erinnerungen“ in der Shell oder die Benachrichtigungen der
Kalender-App am Handy.

### Ansichten

Alle Maße folgen `menu-style.md`. Neue Texte laufen über `I18n.tr`.

#### 1. Übersicht der Notch (`DatePanel`)

Mockup: „Übersicht mit Terminen“.

- **Liste unter dem Tagesstreifen**, zeigt die Termine des Tages in der Mitte
  des Streifens. Dreht man den Streifen, folgt die Liste.
- Zeile nach 3.3 „Ergebnis ohne Untertitel“: Höhe 36, Radius 10, Abstand 2,
  Rand der Liste 6. Links die Zeit in 11 px `fgSurfaceVariant` in fester
  Spalte („15:30–16:00“, bei ganztägigen „Ganztägig“), daneben der Titel in
  13 px `fgSurface`, mit Auslassung gekürzt. Kein Bedienelement rechts; die
  Zeile selbst öffnet den Termin im Browser.
- **Zustände, je einer mit einem Mittel:** vergangene Termine von heute mit
  Deckkraft 0,45; beim laufenden Termin steht die Zeit in `primary`; Hover
  `alpha(fgSurface, 0.04)`.
- **Kalenderfarbe** als Punkt von 6 px vor der Zeit, **nur wenn mindestens
  zwei Kalender angezeigt werden**. Die Farbe kommt von Google und wird zu
  30 % mit `fgSurfaceVariant` gemischt, damit sie nicht aus dem Farbschema
  fällt.
- Höchstens 4 Zeilen sichtbar, darüber hinaus rollt die Liste. Kein Zähler,
  kein „weitere“.
- **Vorschlag: Ein Tag ohne Termine zeigt nichts.** Die Karte endet dann wie
  heute mit dem Streifen (G5). Ein „Keine Termine“ bei jedem Überfahren der
  Notch wäre ein Etikett für Offensichtliches.
- **Punkt unter der Tageszahl** (3 px, `alpha(fgSurface, 0.5)`) an Tagen mit
  Terminen. Der Streifen wird dafür 4 px höher. So sieht man beim Drehen, wo
  etwas ist.
- Dreht man den Streifen über das Grundfenster hinaus, wird nachgeladen.
  Bis die Daten da sind, zeigt der Streifen dort keine Punkte und die Liste
  nichts; ohne Netz bleibt es so (Entscheidung Orchestrator, vom Nutzer prüfbar).
- Reihenfolge in der Übersicht: Streifen, Termine, „Jetzt läuft“, Akkus.
- Schalter: `notch.events` („Termine“, Gruppe „Aufgeklappt“ der Notch-Seite,
  Vorgabe an, wirkt nur mit angemeldetem Kalender).

#### 2. Eingeklappte Notch

Mockup: „Countdown eingeklappt“. Beschrieben unter „Erinnerungen“ (läuft ab
60 Minuten vor Beginn). Schalter:
`notch.reminder` („Erinnerung“, Gruppe „Eingeklappt“, Vorgabe an). Der Titel
des Termins steht eingeklappt nie da: zu breit, und bei geteiltem Bildschirm
für andere sichtbar.

#### 3. Erinnerungskarte

Mockup: „Erinnerung“. Aufbau wie der Kopf des pkexec-Dialogs
(`notch/AuthPanel.qml`): Symbol `event` im 38-px-Kreis `alpha(primary, 0.18)`,
daneben der Titel in 13 px und darunter eine Zeile in 11 px
`fgSurfaceVariant` (Wortlaut siehe „Unterzeile“ unter „Erinnerungen“). Rand
14. Kein Kopf, keine Knöpfe. Breite `pageWidth`. Erscheint nur bei
eingeklappter, freier Notch.

#### 4. Kalenderseite (`CalendarPanel`)

Mockup: „Kalenderseite“.

**Vorschlag: eine Blätter-Seite „Kalender“, am Ende der Reihe.** Sie ist mit
dem Mausrad und den Seitenpunkten erreichbar wie jede andere Seite; von der
Übersicht aus ist sie einen Schritt rückwärts entfernt. Die Reihenfolge der
bestehenden Seiten bleibt.

- Kopf aus `ViewPanel`: Höhe 34, Titel „Kalender“ 13 px mittig, kein Symbol.
- **Links das Monatsblatt** (238 px): darüber der Monat in 12 px Medium und
  zwei Symbolknöpfe (30 px, `chevron_left`/`chevron_right`); Wochentage in
  11 px `fgSurfaceVariant`; Tage in 12 px. Heute in `error` wie im
  Streifen, gewählter Tag mit Fläche `alpha(primary, 0.18)`, Tage anderer
  Monate mit Deckkraft 0,3, Punkt unter Tagen mit Terminen. Das Mausrad über
  dem Blatt wechselt den Monat. Steht das Blatt nicht auf dem laufenden
  Monat, erscheint neben dem Monatsnamen ein Textknopf „Heute“.
- **Rechts die Termine** ab dem gewählten Tag, tageweise, mit denselben
  Zeilen wie in der Übersicht. Überschrift je Tag nach 3.11 (11 px DemiBold:
  „Heute“, „Morgen“, „Mo 21.“), nur wenn mindestens zwei Tage zu sehen
  sind. Die Liste rollt bis zum Ende des geladenen Zeitraums.
- Leer: „Keine Termine“ nach 3.9 (neuer Eintrag in der Tabelle dort), nur
  wenn der Zeitraum geladen ist.
- Monat außerhalb des Grundfensters: wird beim Anzeigen nachgeladen. Bis
  dahin steht das Blatt ohne Punkte da und rechts steht nichts, auch kein
  Leertext; ohne Netz und ohne Cache bleibt es so (Entscheidung Orchestrator, vom Nutzer prüfbar).
  Die Liste rechts endet am Ende des angezeigten Monats bzw. des
  Grundfensters, je nachdem, was weiter reicht.
- Nur lesen. Ein Klick auf eine Zeile öffnet den Termin im Browser. Es gibt
  keinen Knopf zum Anlegen und keinen Sprung ins Fenster, solange alles
  läuft.
- **Launcher-Befehl „Kalender“** (Entscheidung Orchestrator, vom Nutzer prüfbar): öffnet die
  Seite wie `>system` die Systemseite, auch wenn sie in der Blätter-Reihe
  abgeschaltet ist oder kein Kalender angemeldet ist. Es gibt ihn, sobald das
  Plugin eingeschaltet ist. **Kein vorbelegtes Tastenkürzel**; der Befehl
  steht auf der Seite Tastenkürzel ohne Tasten und kann dort eine bekommen.
- **Zustand „nicht angemeldet“** (Entscheidung Orchestrator, vom Nutzer prüfbar) (Mockup
  „Nicht angemeldet“ unter Kalenderseite): Das Monatsblatt steht ohne Punkte
  da, rechts statt der Termine der Leertext „Kein Kalender verbunden“ (12 px,
  `fgSurfaceVariant`, neuer Eintrag in der Tabelle 3.9) und darunter der
  Textknopf „Einrichten“ (Höhe 30, Radius 8, schlicht), der die Seite
  „Kalender“ im Einstellungsfenster öffnet (G4). Erreichbar ist der Zustand
  nur über den Launcher-Befehl oder ein eigenes Kürzel, weil die Seite ohne
  Anmeldung nicht in der Blätter-Reihe steht.
- Die Seite ist fest hoch (Blatt mit sechs Wochen), damit beim Monatswechsel
  nichts springt.
- Schalter: `notch.pageCalendar` („Kalender“, Gruppe „Seiten“, Vorgabe an).
  Ohne angemeldeten Kalender fällt die Seite aus dem Blättern wie eine
  abgeschaltete; der Launcher-Befehl öffnet sie in beiden Fällen trotzdem.
- Feiertage zeigt die Seite in dieser Stufe nicht; die bleiben im
  Desktop-Widget.

#### 5. Desktop-Widget `calendar` (spätere Stufe)

Neue Option „Termine“ (Schalter, Vorgabe aus): Punkte im Monatsblatt und die
Liste „Nächste Feiertage“ wird zu einer gemeinsamen Liste der nächsten
Einträge. Kein Mockup, nicht Teil der ersten Umsetzung.

### Einstellungen und Einrichtung

Mockups: „Einstellungen“, „Nicht angemeldet“, „Anmeldung abgelaufen“.

Eine Seite **„Kalender“** im Einstellungsfenster, als eigener Eintrag in der
Leiste (Unterzeile „Google-Konto, Erinnerungen“, Symbol `calendar_month`).
Sie zeichnet ihre Gruppen selbst im Stil von `GroupCard` und `SettingsRow`.

**Gruppe „Google-Konto“**

| Zustand | Zeilen |
|---|---|
| Keine Zugangsdatei | „Zugangsdatei“, Unterzeile „Desktop-Client aus der Google Cloud Console“, rechts Textknopf „Datei wählen“ (öffnet die Dateiauswahl wie der Wallpaper-Import). Darunter „Anmeldung“, Unterzeile „Öffnet den Browser“, rechts „Anmelden“ (`filled`, gesperrt, bis die Datei da ist). |
| Datei da, nicht angemeldet | wie oben, Unterzeile der ersten Zeile „Hinterlegt“, „Anmelden“ ist frei |
| Anmeldung läuft | Unterzeile „Warte auf den Browser…“, rechts „Abbrechen“ |
| Angemeldet | eine Zeile: Titel ist die Adresse des Kontos, Unterzeile „Abgeglichen um 14:50“, rechts ⋮ mit „Jetzt abgleichen“ und „Abmelden“ (`danger`) |
| Abmelden gewählt | die Zeile wechselt zur Rückfrage „Abmelden?“, links „Abbrechen“, rechts „Abmelden“ (3.12) |
| Anmeldung abgelaufen | Titel ist die Adresse, Unterzeile „Anmeldung abgelaufen“ in `error`, rechts „Neu anmelden“ (`filled`) |
| Kein Netz | Unterzeile „Kein Netz, Stand von 14:50“ |

Die Adresse des Kontos ist die Kennung des Hauptkalenders aus der
Kalenderliste; ein zusätzlicher Scope für das Profil ist nicht nötig.

**Gruppe „Anzeigen“** (nur angemeldet): je Kalender eine Zeile mit Farbpunkt,
Name und Schalter. Vorgabe ist, was in Google angehakt ist. Abgeschaltete
Kalender werden nicht mehr abgerufen.
Die Auswahl liegt **nicht** in `plugins.json`, sondern im State-Ordner des
Plugins (`calendars.json`, 0600) und wird nur über den Helfer gelesen und
geschrieben (`calendars`, `show`) (Entscheidung Orchestrator, vom Nutzer prüfbar).
Kalender-Kennungen können E-Mail-Adressen sein; so landet nichts
Persönliches im `.dip`-Export.

**Gruppe „Erinnerungen“** (nur angemeldet): „Erinnerungen“ (Schalter) und
„Vorlaufzeit“ (Dropdown, siehe oben). Nur diese beiden Werte stehen in
`plugins.json`.

Was die Notch zeigt (`notch.events`, `notch.reminder`, `notch.pageCalendar`),
steht auf der Notch-Seite bei den anderen Anzeigen und nicht noch einmal hier
(G1).

**Einrichtung aus Sicht des Nutzers:**

1. Einmalig bei Google: Projekt im Personal mode, Calendar API, Desktop-Client,
   JSON herunterladen. Die Schritte stehen in der README des Plugins, nicht in
   der Oberfläche.
2. Plugin einschalten, Seite „Kalender“ öffnen, „Datei wählen“.
3. „Anmelden“: der Browser öffnet Googles Zustimmungsseite, danach steht im
   Browser, dass man das Fenster schließen kann, und die Seite im Fenster
   zeigt das Konto und die Kalender.

### Fehler

Jeder Zustand steht an **einer** Stelle je Ansicht, als Text, ohne Symbol,
ohne Banner.

| Zustand | Übersicht | Kalenderseite | Fenster | Glocke |
|---|---|---|---|---|
| Kein Netz, Cache jünger als 24 h | Termine aus dem Cache | wie immer | Unterzeile „Kein Netz, Stand von …“ | nichts |
| Kein Netz, Cache älter als 24 h | keine Termine | rechts statt der Liste: „Kein Netz“ | wie oben | nichts |
| Anmeldung abgelaufen | keine Termine | rechts statt der Liste: „Anmeldung abgelaufen“ in `error` und Textknopf „Neu anmelden“, der die Seite im Fenster öffnet | siehe oben | **eine** Benachrichtigung „Anmeldung bei Google abgelaufen“, einmal je Vorfall |
| Google antwortet mit Fehler | Cache, solange jünger als 24 h | wie immer | Unterzeile „Google antwortet nicht, Stand von …“ | nichts |
| Nicht angemeldet (Seite über den Launcher-Befehl geöffnet) | wie heute | rechts: „Kein Kalender verbunden“ und Textknopf „Einrichten“ | Gruppe „Google-Konto“ | nichts |
| Zeitraum außerhalb des Grundfensters lädt oder ist ohne Netz nicht im Cache | keine Punkte, keine Termine | keine Punkte, rechts nichts | nichts | nichts |
| Zugangsdatei ungültig | – | – | Unterzeile der Zeile in `error`: „Keine Desktop-Client-Datei“ | nichts |
| Anmeldung abgebrochen oder Zeit abgelaufen | – | – | Zeile springt zurück auf „Anmelden“ | nichts |

Bei abgelaufener Anmeldung laufen keine Erinnerungen aus dem Cache weiter:
Ein Termin könnte inzwischen verschoben sein, und eine falsche Erinnerung ist
schlechter als keine. Bei „kein Netz“ laufen sie weiter, solange der Cache
jünger als 24 Stunden ist.

### Datenschutz

**Lokal gespeichert**

| Was | Wo | Rechte |
|---|---|---|
| Kopie der Client-Datei | `~/.local/state/dynamic-island/plugins/google-calendar/client.json` | 0600, Ordner 0700 |
| Refresh-Token | ebenda, `token.json` | 0600 |
| Auswahl der Kalender (Kennungen, können E-Mail-Adressen sein) | ebenda, `calendars.json` (Entscheidung Orchestrator, vom Nutzer prüfbar) | 0600 |
| Gemeldete Erinnerungen (Termin-ID, Startzeit, Minuten-Vorlauf) | ebenda, `fired.json`, Einträge fallen 2 Tage nach dem Termin heraus | 0600 |
| Termine im Grundfenster −7 … +60 Tage: Titel, Zeiten, Ort, Link zu Google, Erinnerungen, Kalender | `~/.cache/dynamic-island/plugins/google-calendar/events.json` | 0600, Ordner 0700 |
| Termine nachgeladener Monate, dieselben Felder (Entscheidung Orchestrator, vom Nutzer prüfbar) | ebenda, eine Datei je angesehenem Monat (`months/JJJJ-MM.json`); gelöscht 30 Tage nach dem letzten Anzeigen und beim Abmelden | 0600, Ordner 0700 |
| Kalenderliste: Name, Farbe, Kennung | ebenda | 0600 |
| Schalter „Erinnerungen“, Vorlaufzeit | `plugins.json` | wie bisher |

**Nie gespeichert und nie abgerufen:** Beschreibungen, Teilnehmer und deren
Adressen (nur die eigene Zu- oder Absage), Anhänge, Konferenz-Links,
Termine aus Monaten, die weder im Grundfenster liegen noch angesehen wurden. Das stellt die `fields`-Auswahl schon bei der
Anfrage sicher.

**Nie:** Access-Token auf der Platte (nur im Speicher des Helfers); Token,
Client-Geheimnis, Kalender-Kennungen oder Titel im Log, in `shell.json`, in
`plugins.json`, im Repo oder im Plugin-Export; Verbindungen zu anderen Adressen als
`accounts.google.com` (im Browser), `oauth2.googleapis.com` und
`www.googleapis.com`.

**Abmelden** widerruft das Token bei Google und löscht Token, Cache
(Grundfenster und Monatsdateien), Kalenderauswahl und `fired.json`. Die
Client-Datei bleibt, damit man sich wieder anmelden kann.

**Sichtbarkeit:** Titel stehen in der Übersicht, auf der Kalenderseite, in
der Erinnerungskarte und im Eintrag unter der Glocke, also auch in
Bildschirmaufnahmen. Eingeklappt und auf dem Sperrbildschirm steht nie ein
Titel.

## Vorgeschlagene Reihenfolge beim Bauen

1. Helfer mit dem ganzen Protokoll (auch `range`, `calendars`, `show`),
   Plugin-Dienst, `Events`, Einstellungsseite. Prüfbar: anmelden, Kalender
   erscheinen, `sync` und `range` liefern Termine, abmelden räumt auf.
   **Dazu der 8-Tage-Test aus „Risiko: Personal mode und sensitiver Scope“**;
   erst mit ihm ist die Stufe abgeschlossen.
2. Übersicht: Liste und Punkte.
3. Erinnerungen: Karte, Countdown, Eintrag, Sonderfälle.
4. Kalenderseite mit Nachladen, Launcher-Befehl und Zustand „nicht
   angemeldet“.
5. Später: Desktop-Widget, Rust-Fassung des Helfers.

Jede Stufe ist für sich benutzbar.

## Was dem Bauenden überlassen bleibt

- Aufbau von `gcal.py` im Inneren, Namen der Funktionen, genaue Form des
  JSON, solange die Befehle und Zustände oben stimmen.
- Tests des Helfers gegen einen nachgebauten Google-Server (Vorlage: die
  Tests in `timeboxing-google.rs` und `gcal.rs`), mindestens: falscher
  `state`, fehlendes Refresh-Token, nicht erteilter Scope, `invalid_grant`,
  Zeitüberschreitung, zu große Antwort, 304, Blättern über mehrere Seiten,
  `range` ohne Netz mit und ohne Cache, Rechte 0600 aller geschriebenen
  Dateien.
- Wie die Seite „Kalender“ in die Leiste kommt (Plugin ohne `settings` im
  Manifest oder ein anderer Weg) und wie Schalter und Vorlaufzeit in
  `plugins.json` landen.
- Wie der Launcher-Befehl ohne vorbelegte Tasten auf die Seite Tastenkürzel
  kommt (Manifest `keybinds` mit leerem `keys` oder ein anderer Weg) und wie
  er die Seite öffnet, wenn sie nicht in `LauncherState.views` steht.
- Wie ein vorhandener Eintrag unter der Glocke aktualisiert wird (ersetzen
  über die Kennung der Benachrichtigung oder alten Eintrag entfernen).
- Die Verzögerung beim Bündeln der Nachlade-Anfragen und das Dateiformat
  der Monatsdateien.
- Wie `Events` das Aufwachen und Zeitsprünge erkennt und wie der Zeitgeber
  für die nächste Erinnerung gebaut ist.
- Wie Vollbild und Game Mode abgefragt werden (`SessionModes`, Hyprland).
- Die Bewegung, wenn die Übersicht beim Drehen des Streifens ihre Höhe
  ändert (Vorschlag: `Morph`, mit kurzer Verzögerung, damit schnelles Drehen
  nicht flattert).
- Ob der Eintrag unter der Glocke über `notify-send` oder direkt über den
  Dienst `Notifications` entsteht.
- Die Mischung der Kalenderfarbe und die genaue Breite der Zeitspalte.
- Zustände für `docs/notch-shot/shot.sh` und `docs/settings-shot/shot.sh`
  mit Attrappen-Terminen.
- README des Plugins mit den Schritten in der Cloud Console.

## Offene Fragen an den Nutzer

1. **Darf die Shell die Titel aller Termine lesen?** Ohne
   `calendar.events.readonly` gibt es keine Kalenderansicht, nur
   Belegt-Blöcke. Mein Vorschlag: ja, mit den zwei lesenden Scopes. Die
   Timeboxing-Entscheidung bleibt davon unberührt, weil die Shell ein anderes
   Programm ist, lokal läuft und nichts weitergibt.
2. **Eigenes Google-Projekt für die Shell oder das von Timeboxing
   mitnutzen?** Mein Vorschlag: eigenes Projekt im Personal mode mit eigenem
   Desktop-Client. So bleibt „Timeboxing sieht nie Titel“ eine Frage der
   Berechtigung und der Zugriff der Shell ist einzeln widerrufbar. Kostet
   einmal rund fünf Minuten in der Console.
3. **Vorlaufzeit: „Wie in Google“ als Vorgabe?** Mein Vorschlag: ja. Die
   Alternative ist eine feste Zeit für alle Termine (dann eher 10 Minuten).
4. **Token als Datei mit 0600 oder in KWallet?** Mein Vorschlag: Datei, wie
   bei Timeboxing. KWallet schützt besser gegen andere Programme unter
   demselben Benutzer, kann aber beim Start der Shell nach dem Passwort
   fragen, und ich habe nicht geprüft, ob es sich in der Hyprland-Sitzung von
   selbst öffnet.
5. **Sperrbildschirm:** Mein Vorschlag: dort erscheint nichts Eigenes, die
   Erinnerung zählt nur am vorhandenen Zähler mit. Alternative: eine Zeile
   „Termin um 15:30“ ohne Titel.
6. **Schlummern:** Mein Vorschlag: nein, der Countdown ersetzt es.
   Alternative: zwei Textknöpfe in der Karte („Später erinnern“ links, „OK“
   rechts).
7. **Wo steht die Kalenderseite beim Blättern?** Mein Vorschlag: am Ende
   (von der Übersicht einen Schritt rückwärts), damit sich die gewohnte
   Reihenfolge nicht ändert. Alternative: direkt nach der Übersicht.
8. **Leerer Tag in der Übersicht:** Mein Vorschlag: nichts zeigen.
   Alternative: „Keine Termine“ als Leertext, dafür ändert die Karte beim
   Drehen des Streifens seltener ihre Höhe.
9. **Feiertage auf der Kalenderseite?** Mein Vorschlag: in der ersten
   Fassung nein. Wer sie dort will, kann in Google den Kalender „Feiertage in
   Deutschland“ einschalten, dann kommen sie als ganztägige Termine von
   selbst.
