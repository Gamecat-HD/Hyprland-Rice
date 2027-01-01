# Google Kalender in der Shell: Design

Stand 2026-12-19. Entwurf, nichts davon ist gebaut. Mockups:
[`docs/mockups/google-kalender/index.html`](../../mockups/google-kalender/index.html).

Grundlagen: `docs/menu-style.md` (Regeln G1–G7, Anti-KI-Look, Bausteine),
`docs/settings-style.md`, `config/quickshell/dynamic-island/NOTCH.md`,
`plugins/README.md` und aus dem Timeboxing-Projekt
`docs/recherche/google-kalender.md` (Recherche vom 17.12.),
`docs/2026-12-17-empfehlungen-und-kalender-design.md`, `src/gcal.rs`,
`src/bin/timeboxing-google.rs`.

Der Nutzer hat den Entwurf am 2026-12-19 gesehen, alle Vorschläge angenommen
(Abschnitt „Entschieden“ am Ende) und zwei Erweiterungen bestellt: **Termine
anlegen und bearbeiten** und ein **eigenes Kalenderfenster**. Beides ist
eingearbeitet. Was weiter als **Vorschlag** markiert ist, habe ich im Rahmen
dieser Erweiterung ohne Rückfrage entschieden. Zwölf Lücken aus zwei
Builder-Checks hat der Orchestrator entschieden (Leitlinie beim zweiten: echte
Serien nie beschädigen, im Zweifel sperren und auf „In Google öffnen“
verweisen). Alle sind an ihrer Stelle eingearbeitet und mit
„(Entscheidung Orchestrator, vom Nutzer prüfbar)“ markiert.

**Überarbeitung 2026-12-19 (Nutzerwunsch: an Google und Rice orientiert):**
Die Seitenleiste des Kalenderfensters ist neu entworfen (Ansicht 5,
„Seitenleiste“, „Rückfragen“, „Konflikt und Fehler beim Speichern“, Prüfliste).

Pfade ohne Präfix sind relativ zu `config/quickshell/dynamic-island/`.

## Wozu

Die Shell zeigt das Datum, aber nicht, was an dem Tag ansteht. Termine stehen im
Google Kalender, gesehen werden sie bisher nur am Handy oder im Browser. Die
Shell soll die Termine dort zeigen, wo man ohnehin aufs Datum schaut,
rechtzeitig vor einem Termin Bescheid geben und ein Fenster haben, in dem man
die Woche sieht und Termine anlegt und ändert, ohne den Browser zu öffnen.

## Ziele

1. In der aufgeklappten Notch stehen unter dem Tagesstreifen die Termine,
   die gerade laufen oder gleich beginnen.
2. Vor einem Termin meldet sich die Notch einmal und zählt danach eingeklappt
   bis zum Beginn herunter.
3. Eine Kalenderseite in der Notch zeigt den Monat und die Termine der
   nächsten Tage.
4. Anmelden, Kalender auswählen und Vorlaufzeit einstellen geht im
   Einstellungsfenster, einmalig und mit der Maus.
5. Ein Kalenderfenster zeigt Woche oder Monat. Dort legt man Termine an,
   ändert und löscht sie, im Formular oder durch Ziehen im Zeitraster.
6. Ohne Netz und bei abgelaufener Anmeldung bleibt die Shell benutzbar und sagt
   an genau einer Stelle je Ansicht, was los ist.

## Nicht-Ziele

- Anlegen oder Ändern in der Notch. Die Notch zeigt und erinnert (G4), ein
  Klick auf einen Termin öffnet ihn im Kalenderfenster.
- Gäste einladen, zu- und absagen, Beschreibung, Anhänge, Videokonferenz,
  Farbe eines einzelnen Termins. Dafür gibt es „In Google öffnen“.
- Termine mit Gästen ändern (siehe „Was sich ändern lässt“; entschieden).
- „Dieser und alle folgenden“ bei Serienterminen, eigene Wiederholungsregeln
  über die Liste im Dropdown hinaus, und die Regel oder den Kalender einer
  bestehenden Serie ändern. Dafür gibt es „In Google öffnen“.
- Bearbeiten ohne Netz mit Warteschlange für später.
- Kalender anlegen, umbenennen, freigeben oder löschen.
- Tages-, Jahres- oder Agenda-Ansicht im Fenster; Suche.
- Mehrere Google-Konten. Ein Konto, beliebig viele Kalender davon.
- Andere Anbieter (CalDAV, ICS, Outlook). Der Dienst im Kern ist so
  geschnitten, dass später eine zweite Quelle andocken kann, gebaut wird sie
  nicht.
- Aufgaben (Google Tasks), Geburtstage aus Kontakten als eigene Funktion,
  Videokonferenz-Knöpfe, Teilnehmerlisten.
- Termine auf dem Sperrbildschirm.
- Kopplung an Timeboxing. Der Kalender „Timeboxing“ ist ein normaler
  Google-Kalender und erscheint dadurch von selbst.

## Anti-Ziele

- Kein Schreiben ohne ausdrückliche Handlung des Nutzers: Die Shell ändert
  nur, was im Fenster gespeichert, gezogen oder gelöscht wird. Abgleich und
  Erinnerungen schreiben nie.
- Keine E-Mail an Dritte: Die Shell löst keine Einladungen oder
  Änderungsmails an Gäste aus.
- Kein Überschreiben von Feldern, die die Shell nicht kennt: Geändert wird
  per PATCH und nur das, was der Nutzer angefasst hat.
- Keine Termininhalte außerhalb des Rechners: kein eigener Server, keine
  Telemetrie, keine Titel im Log.
- Kein OAuth-Client, kein Token und keine Kalender-Kennung (das kann eine
  E-Mail-Adresse sein) im Repo, in `shell.json`, `plugins.json` oder in einem
  Plugin-Export (`.dip`).
- Kein Helferprozess, der läuft, wenn das Plugin aus ist.
- Keine Serie beschädigen: Was die Shell an einer Serie nicht sicher ändern
  kann, sperrt sie.
- Nichts, was `menu-style.md` verbietet: keine Kürzelhinweise, keine
  Pillen-Aktionen, keine Zähler („3 Termine“, „· 2 weitere“), keine
  Fußzeile, keine Legende der Kalenderfarben, kein Pfad im Text.
- Kein Aufklappen der Notch über einem Vollbild-Fenster und nicht bei
  „Nicht stören“.

## Rahmenbedingungen

- Notch ist das einzige Layout (G6). Blätter-Seiten sind `pageWidth` = 548 px
  breit und haben den Kopf aus `launcher/ViewPanel.qml`.
- Das Einstellungsfenster ist ein eigenes Toplevel: `settings/SettingsWindow.qml`
  ist ein `FloatingWindow` in einem `LazyLoader` (gebaut beim Öffnen, verworfen
  beim Schließen), mit dem Fenstertitel `dynamic-island-settings`, an dem eine
  Hyprland-Regel in `config/hypr/rice.lua` hängt (schwebend, mittig, ohne Rand
  und Schatten). Die Karte liegt 28 px eingerückt (Platz für ihren Schatten),
  Größe ändern geht über eigene Griffe (`startSystemResize`), die Größe merkt
  sich `SettingsState`. Kopf, Leiste und Inhalt stecken zusammen in
  `settings/SettingsCard.qml`.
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
- Zwei Helfer der Shell laufen schon als **langlebiger Prozess mit Zeilen
  über stdin/stdout**: `modules/services/idle/idlehelper.py` (gestartet von
  `Idle.qml`, beendet sich mit der Shell über PDEATHSIG) und
  `modules/services/bluetooth/agent.py` (gestartet von
  `BluetoothService.qml`, JSON je Zeile in beide Richtungen). Beide über
  `Process { stdinEnabled: true; stdout: SplitParser {} }` und `write()`.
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

**Ja, das geht, ohne neue Pakete, auch mit Schreiben.** Der schwierige Teil (OAuth am Desktop) ist
im Timeboxing-Projekt schon einmal gelöst und getestet, die Shell hat mit dem
Wetter-Plugin ein passendes Muster für einen Datenhelfer, und Notch,
Benachrichtigungen und Einstellungsfenster haben die nötigen Andockstellen.
Das Schreiben mit ETag ist in `gcal.rs` ebenfalls schon einmal gebaut. Der
größte neue Posten ist nicht Google, sondern die Oberfläche: Zeitraster mit
Ziehen, Formular und ein zweites Fenster.

Die Hürden, ehrlich:

| Hürde | Einschätzung |
|---|---|
| **Einrichtung bei Google** | Einmalig von Hand in der Cloud Console: Projekt im Personal mode, Calendar API einschalten, Desktop-Client anlegen, JSON herunterladen. Das kann die Shell nicht abnehmen. Der Nutzer hat es für Timeboxing schon einmal gemacht. |
| **Scope** | Lesen und Schreiben von Terminen braucht `calendar.events`. Vom Nutzer entschieden, siehe unten. |
| **Schreiben** | Jede Änderung ist eine einzelne Anfrage mit ETag; Konflikte meldet Google mit 412. Serientermine brauchen die Unterscheidung Instanz/Serie. Ohne Netz geht Schreiben nicht, eine Warteschlange gibt es bewusst nicht. |
| **Fremde Felder** | Termine haben Felder, die die Shell nicht kennt (Beschreibung, Gäste, Konferenz, Anhänge, versteckte Felder von Timeboxing). Mit PATCH und nur geänderten Feldern bleiben sie erhalten; ein PUT würde sie löschen und ist deshalb verboten. |
| **Token-Speicher** | Refresh-Token liegt dauerhaft auf der Platte. Datei mit Rechten 0600 reicht für einen Einzelplatzrechner und entspricht der Timeboxing-Regel; KWallet wäre möglich, kann aber beim Start nach dem Passwort fragen (entschieden: Datei). |
| **Offline** | Unkritisch. Die Termine liegen im Cache, Erinnerungen laufen aus dem Cache weiter. Nur Änderungen kommen später an. |
| **Abfragefrequenz** | Google kann einem Rechner ohne öffentliche Adresse nichts zuschicken (Push braucht einen HTTPS-Webhook), also wird gepollt. Alle 5 Minuten je sichtbarem Kalender eine Anfrage: bei fünf Kalendern rund 60 Anfragen je Stunde gegen ein Limit von 600 je Minute. Kosten entstehen im Standard-Tier nicht. |
| **Neuer Termin kurz vor Beginn** | Wer am Handy einen Termin anlegt, der in weniger als 5 Minuten beginnt, bekommt am PC unter Umständen keine Erinnerung mehr. Hinnehmbar. |
| **Doppelte Erinnerung** | Das Handy meldet denselben Termin weiterhin. Google bietet keine Möglichkeit, das abzugleichen. Siehe „Erinnerungen“. |
| **Ablauf der Anmeldung** | Wenn die Zusagen des Personal mode auch für unseren Scope gelten (siehe „Risiko“ unten), läuft das Token nicht nach 7 Tagen ab. Es wird ungültig bei Widerruf, nach 6 Monaten ohne Nutzung oder wenn der Client gelöscht wird. Die Shell muss den Fall sauber anzeigen, er ist dann aber selten. |

### Risiko: Personal mode und sensitiver Scope

Die Timeboxing-Recherche belegt „keine Verifikation, keine 7-Tage-Grenze, kein
Warnbildschirm“ im Personal mode nur für die Scopes, die Timeboxing nutzt, und
die sind nicht sensitiv. `calendar.events` ist sensitiv (die Recherche führt
es in zwei Konsolenberichten ausdrücklich unter den sensitiven Scopes, und
Googles eigenes Beispiel für einen sensitiven Scope ist schon das Lesen von
Kalenderterminen). Mit dem Schreibrecht ändert sich an dieser Einstufung
nichts, das Risiko ist dasselbe wie beim lesenden Scope. Ob die Zusagen des Personal mode dafür genauso gelten, ist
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
   bis 5 dürfen in den 8 Tagen parallel entstehen, weil sie nur `Events`
   lesen und vom Weg der Anmeldung nicht abhängen. Stufe 6 (Bearbeiten)
   beginnt erst, wenn der Test bestanden ist: Fällt er durch und bleibt nur
   iCal, wäre sie umsonst gebaut.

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
   Verloren gingen Kalenderfarben, möglicherweise die Standard-Erinnerungen
   und **das Bearbeiten ganz** (iCal kann nur lesen); das Fenster wäre dann
   nur Anzeige. Das wäre ein eigener kleiner Entwurf.

### Scopes und die Timeboxing-Entscheidung

Timeboxing nutzt nur `calendar.app.created` und `calendar.freebusy`, und der
Nutzer hat dort festgelegt: „Titel anderer Termine sieht die App nie.“ Für die
Shell hat er anders entschieden (2026-12-19): Sie darf Termine lesen **und
schreiben**. Angefragt werden

- `https://www.googleapis.com/auth/calendar.events`
  („View and edit events on all your calendars“) für Termine lesen, anlegen,
  ändern, löschen und
- `https://www.googleapis.com/auth/calendar.calendarlist.readonly`
  („See the list of Google calendars you’re subscribed to“) für Namen, Farben
  und **Zugriffsrolle** der Kalender (wo darf geschrieben werden) und die
  Auswahl.

Der volle Scope `calendar` würde auch gehen, erlaubt aber zusätzlich Kalender
löschen und Freigaben ändern und bringt nichts, was die Shell braucht.
Die Standard-Erinnerungen eines Kalenders liefert `events.list` im Feld
`defaultReminders` mit (geprüft in der Google-Referenz am 2026-12-19).

Beide Scopes werden von Anfang an angefragt, auch wenn das Bearbeiten erst in
einer späteren Stufe gebaut wird: Desktop-Apps können Scopes nicht nachträglich
erweitern, sonst wäre eine zweite Anmeldung nötig.

Die Timeboxing-Entscheidung bleibt unberührt: Dort ging es um eine App, die
auf einem Server läuft und Daten an eine KI weitergibt. Die Shell läuft lokal,
gibt nichts weiter und hat ein eigenes Google-Projekt. Der Kalender
„Timeboxing“ erscheint in der Shell wie jeder andere und lässt sich dort auch
ändern; das passt zum Timeboxing-Entwurf, der Änderungen an seinen Boxen aus
Google übernimmt, und die versteckten Felder der Boxen bleiben durch PATCH
erhalten.

### Kann die Shell den OAuth-Client von Timeboxing mitnutzen?

Technisch ja: Die Scopes stehen in der Anfrage, nicht am Client. Derselbe
Desktop-Client kann mit anderen Scopes ein zweites, eigenes Refresh-Token
bekommen (eigener Consent, das Timeboxing-Token bleibt gültig).

**Entschieden: nicht mitnutzen, sondern ein eigenes Projekt im Personal mode
mit eigenem Desktop-Client.** Gründe:

- Google führt Zustimmungen je Projekt, nicht je Programm. Hat das Projekt
  einmal die Erlaubnis, Termine zu lesen und zu ändern, kann jeder Client dieses Projekts sie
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
- `src/gcal.rs`, Schreiben (`perform_action`, `event_body`: `If-Match`,
  Behandlung von 409, 410 und 412, kein blinder Neuversuch mit altem ETag):
  **als Vorlage ja.** Unterschied: Timeboxing schreibt ganze eigene Termine,
  die Shell ändert fremde Termine und sendet deshalb nur geänderte Felder.
- `src/gcal.rs`, Teil `sync` (SQLite, Timeboxen, `syncToken`): **nein.** Die
  Shell braucht ein Zeitfenster statt eines vollständigen Abgleichs.

## Approaches

### A. Eigener Helfer im Plugin, Python nur mit Standardbibliothek (empfohlen)

Ein Skript `gcal.py` im Plugin-Ordner macht Anmeldung (Loopback + PKCE) und
Abruf und Schreiben über die Calendar API. Es läuft als ein langlebiger
Prozess, solange das Plugin an ist, und spricht JSON-Zeilen mit QML, so wie
`idlehelper.py` und der Bluetooth-Agent.

- Dafür: keine neuen Pakete und keine neuen Abhängigkeiten; dasselbe Muster wie
  `weather.py`; das Plugin bleibt ein Ordner und lässt sich exportieren;
  genau die Scopes und Felder, die wir wollen; Erinnerungen und Farben kommen
  direkt aus der API.
- Dagegen: OAuth wird ein zweites Mal geschrieben (rund 300 Zeilen, nach der
  Vorlage aus Timeboxing, mit denselben Tests). Ein Python-Prozess läuft
  dauerhaft mit (wie schon für Idle und Bluetooth).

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
- Schreiben ginge mit vdirsyncer nur als Abgleich ganzer `.ics`-Dateien,
  ohne ETag-Konflikt je Handlung und mit dem Risiko, fremde Felder zu
  verlieren; gcalcli kann nur wenige Felder ändern.
- Die Shell müsste trotzdem einen Helfer haben, der `.ics`-Dateien oder
  Programmausgaben liest, Serientermine auflöst und Erinnerungen berechnet.
  Die Anmeldung fände im Terminal statt, nicht im Einstellungsfenster.
- GNOME Online Accounts zieht den GNOME-Unterbau auf ein System mit KWallet
  und fragt breitere Rechte an, als wir brauchen.

### D. Daten über den Timeboxing-Server

- Der Server darf nur Frei/Belegt lesen und nur in seinen eigenen Kalender
  schreiben. Die Shell bekäme Blöcke ohne Titel und könnte nichts ändern.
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
Google  ──HTTPS──  gcal.py  ──JSON──  Plugin google-calendar (Main.qml)
                                              │ meldet sich an, führt Schreibaufträge aus
                                      Kern: services/calendar/Events.qml
                                              │ lesen                       ▲ create / update / remove
        ┌──────────────┬──────────────────────┼────────────────┐            │
  Notch-Übersicht  Notch eingeklappt   Kalenderseite     Kalenderfenster ───┘
  (DatePanel)      (Countdown)         (CalendarPanel)   (modules/calendar)
```

| Teil | Ort | Aufgabe |
|---|---|---|
| Helfer | `plugins/google-calendar/gcal.py` | Anmeldung, Abruf, Cache, Kalenderauswahl, Anlegen/Ändern/Löschen, Abmelden. Einziger Teil, der mit Google spricht und das Token kennt. |
| Plugin-Dienst | `plugins/google-calendar/Main.qml` | Startet den Helfer nach Zeitplan und auf Anfrage von `Events` (Nachladen), hält das Ergebnis, meldet sich bei `Events` an, führt dessen Schreibaufträge aus, stellt den Launcher-Befehl „Kalender“. |
| Einstellungsseite | `plugins/google-calendar/SettingsPage.qml` (Manifest `pages`) | Konto, Kalenderauswahl, Erinnerungen. |
| Termin-Dienst | `modules/services/calendar/Events.qml` (neu, Singleton, Kern) | Anbieterneutral: Termine, Kalender, Zustand, nächste Erinnerung. Löst Erinnerungen aus. Reicht Schreibaufträge an die angemeldete Quelle weiter. Weiß nichts von Google. |
| Terminzeile | `modules/widgets/EventRow.qml` (neu) | Eine Zeile für Übersicht, Kalenderseite und Monatsansicht des Fensters. |
| Monatsblatt | `modules/widgets/MonthGrid.qml` (neu) | Das kleine Monatsblatt der Kalenderseite; dient im Fenster auch als Auswahl hinter dem Datum in der Zeile „Zeit“ der Seitenleiste. |
| Fensterrahmen | `modules/widgets/CardWindow.qml`, `WindowHeader.qml` (neu, aus `settings/` herausgelöst) | Gemeinsamer Rahmen für Einstellungs- und Kalenderfenster, siehe unten. |
| Kalenderfenster | `modules/calendar/` (neu): `CalendarState.qml`, `CalendarWindow.qml`, `CalendarCard.qml`, `WeekView.qml`, `MonthView.qml`, `EventBlock.qml`, `EventEditor.qml`, `EventTitleField.qml`; `shell.qml`; `config/hypr/rice.lua` | Woche, Monat, Seitenleiste zum Bearbeiten. |
| Übersicht | `modules/bar/components/notch/DatePanel.qml`, `DayColumn.qml`, `Notch.qml` | Liste unter dem Streifen, Punkt an Tagen mit Terminen, Countdown eingeklappt, Erinnerungskarte. |
| Kalenderseite | `modules/launcher/CalendarPanel.qml` (neu), `LauncherState.qml` | Blätter-Seite „Kalender“ mit Sprung ins Fenster. |
| Einstellungen | `modules/services/config/Config.qml` (`notch.*` + `meta`), `i18n/en.js` | Schalter für die Anzeigen in der Notch. |

Der Kern-Dienst ist der Grund, warum `DatePanel` (Kern) Termine zeigen kann,
ohne ein Plugin zu kennen: Das Plugin ruft `Events.register(...)`, der Kern
liest nur `Events`. Ist das Plugin aus oder nicht angemeldet, ist
`Events.available` falsch und die Shell sieht aus wie heute.

**Vorschlag:** neues Plugin `google-calendar` (Name „Google Kalender“,
`builtin`, Vorgabe **aus**), getrennt vom bestehenden `plugins/calendar/`
(Desktop-Widget „Kalender“).

**Das Kalenderfenster liegt im Kern, nicht im Plugin.** Es liest und schreibt
nur über `Events` und weiß nichts von Google; das Plugin bleibt die Quelle.
Grund: Ein Fenster braucht einen Zustand, den Notch und Launcher erreichen
(`CalendarState`), eine Instanz in `shell.qml` und eine Fenster-Regel in
Hyprland, und Plugin-Dateien sehen sich gegenseitig nicht als Typen
(`plugins/README.md`), was bei sieben zusammenhängenden Dateien nur mit
Loadern ginge.

**Fenster teilen** (geprüft in `modules/settings/` am 2026-12-19, siehe
Rahmenbedingungen). **Vorschlag:**

- `modules/widgets/CardWindow.qml`: das, was heute in `SettingsWindow.qml`
  nichts mit Einstellungen zu tun hat. `FloatingWindow` mit transparentem
  Grund, Einrückung 28, Maske auf die Karte, die acht Größen-Griffe
  (`component Grip`), Einpassen in den Bildschirm (`fitToScreen`),
  verzögertes Merken der Größe. Eigenschaften: `windowTitle`, `screen`,
  `cardSize`, `minimumCardSize`, Signal `sizeRemembered`, Inhalt als
  Standard-Eigenschaft. `SettingsWindow.qml` wird ein dünner Aufruf davon und
  verhält sich wie bisher.
- `modules/widgets/WindowHeader.qml`: die Kopfzeile aus `SettingsCard.qml`
  (Zurück nur auf Unterseiten, Titel 24 px Medium, rechts ⋮ und Schließen)
  mit einem Platz für eigene Bedienelemente vor dem ⋮ und der Fläche zum
  Verschieben des Fensters.
- `CalendarWindow.qml` = `LazyLoader { active: CalendarState.open; CardWindow { … CalendarCard {} } }`
  mit dem Fenstertitel `dynamic-island-calendar`. `rice.lua` bekommt dafür
  eine zweite Regel, gleichlautend mit der für `dynamic-island-settings`.
- `CalendarState.qml` (Singleton, nach dem Muster von `SettingsState`):
  `open`, `screen`, `view` (`"woche" | "monat"`, gemerkt), `anchor`
  (angezeigter Zeitraum), `selected` (Termin in der Seitenleiste oder
  Entwurf), gemerkte Größe; `show()`, `showEvent(termin)`, `close()`;
  `IpcHandler { target: "calendar" }`.
- Vorgabe der Kartengröße 1200 × 780, kleinste 820 × 560. Unter 1000 px
  Breite legt sich die Seitenleiste über das Raster statt daneben.

Das Herauslösen ist reines Umräumen ohne sichtbare Änderung am
Einstellungsfenster und steht als eigener Schritt am Anfang von Stufe 5.

### Daten und Dienst

**Helfer `gcal.py`** (Entscheidung Orchestrator, vom Nutzer prüfbar)**.** Ein
**langlebiger Prozess**, solange das Plugin an ist, nach dem Vorbild von
`idlehelper.py` und `bluetooth/agent.py`:

- Start durch `Main.qml` mit `python3 -I gcal.py serve`, `stdinEnabled`,
  `stdout` über `SplitParser`. Er beendet sich mit der Shell (PDEATHSIG) und
  wenn stdin schließt; beim Ausschalten des Plugins beendet ihn QML.
- **Eine JSON-Zeile je Auftrag** auf stdin (`{ "id": 7, "cmd": "sync", … }`),
  **eine JSON-Zeile je Antwort** auf stdout mit derselben `id`. Aufträge
  laufen nacheinander. Alle Angaben, auch Kalender-Kennungen, Titel und Orte,
  stehen in dieser Zeile; in der Befehlszeile steht nur `serve`.
- **Das Access-Token lebt nur im Speicher dieses Prozesses**, nie auf der
  Platte, auch nicht in einem tmpfs. Deshalb der langlebige Prozess: Ein
  Kurzprozess je Auftrag müsste es bei jedem Start neu holen oder ablegen.
- Stirbt der Prozess, startet QML ihn nach 5 Sekunden neu; offene Aufträge
  gelten als fehlgeschlagen (`api`), ein Schreibauftrag wird **nicht**
  wiederholt.
- **`login` und `client` bleiben eigene Kurzprozesse** (`gcal.py login`,
  `gcal.py client <datei>`). Begründung: Die Anmeldung wartet bis zu fünf
  Minuten auf den Browser und muss abbrechbar sein. Als eigener Prozess
  bricht „Abbrechen“ sie durch Beenden ab, der Loopback-Listener lebt nie im
  Dauerprozess, und der blockiert derweil nicht. Übergeben wird über die
  Datei mit dem Refresh-Token, die ohnehin auf der Platte liegt; danach
  schickt QML dem Dauerprozess `reload`. Der Pfad der Client-Datei in der
  Befehlszeile ist nichts Persönliches aus dem Kalender.

Befehle (`cmd`; was in spitzen Klammern steht, sind Felder der Zeile):

| Befehl | Wirkung | Antwort |
|---|---|---|
| `status` | liest nur lokale Dateien | `{ state: "setup" \| "signedout" \| "ok" \| "auth", account }` |
| `client <datei>` (Kurzprozess) | prüft die Datei aus der Console (Typ `installed`) und legt eine Kopie mit 0600 ab | `{ ok }` oder `{ ok: false, error }` |
| `login` (Kurzprozess) | startet den Loopback-Listener, meldet die Adresse, wartet höchstens 5 Minuten | erst `{ state: "waiting", url }`, dann `{ ok, account }` |
| `reload` | liest Client-Datei und Refresh-Token neu (nach `login`) | wie `status` |
| `sync [--force]` | holt Kalenderliste und Termine des Grundfensters, schreibt den Cache | `{ ok, updated, stale, error, calendars, events }` |
| `range <von> <bis>` | holt die Termine eines Zeitraums außerhalb des Grundfensters (Tage als `JJJJ-MM-TT`, `bis` exklusiv), schreibt den Cache je Monat | `{ ok, from, to, stale, error, events }`; ohne Netz und ohne Cache `{ ok: false, error: "network" }` |
| `calendars` | liest die Kalenderliste samt Auswahl aus dem State-Ordner | `{ ok, calendars: [{ id, name, color, shown }] }` |
| `show <kalender> <on\|off>` | schreibt die Auswahl eines Kalenders in den State-Ordner | `{ ok }` |
| `get` | holt einen Termin frisch; bei einer Instanz auch die Serie (Wiederholungsregel, deren ETag) | `{ ok, event, series }` |
| `create` | legt einen Termin an (`events.insert`) | `{ ok, event }` |
| `update` | ändert einen Termin (`events.patch` mit `If-Match`), `scope` = `"this"` oder `"all"` | `{ ok, event }`; bei 412 `{ ok: false, error: "conflict", event }` mit dem neuen Stand; bei 404/410 `{ ok: false, error: "gone" }` |
| `move` | verschiebt einen **Einzeltermin** in einen anderen Kalender (`events.move`) | wie `update` |
| `delete` | löscht (`events.delete` mit `If-Match`), `scope` wie oben; 410 gilt als Erfolg | `{ ok }` oder `conflict` wie oben |
| `logout` | widerruft das Token bei Google, löscht Token und Cache | `{ ok }` |

- Den Browser öffnet QML mit der gemeldeten Adresse (`Qt.openUrlExternally`).
  Die Antwortseite im Browser sagt in einem Satz, dass man das Fenster
  schließen kann.
- `error` ist eines von `auth` (Token ungültig, `invalid_grant` oder 401 nach
  Erneuern), `network`, `api` (alles andere, mit Statuscode im Log, ohne
  Inhalt), `setup`.
- Schlägt ein Abruf fehl, liefert der Helfer den Cache mit `stale: true`
  (wie `weather.py`).
- Die Lese- und Verwaltungsbefehle der Tabelle, auch `range`, `calendars`
  und `show`, gehören zu Stufe 1 (Entscheidung Orchestrator, vom Nutzer prüfbar).
  `get`, `create`, `update`, `move` und `delete` kommen mit Stufe 6.
- **Schreibregeln des Helfers:**
  - `update` sendet **nur die Felder aus `changes`** als PATCH. Nie PUT, nie
    das ganze Objekt. So bleiben Beschreibung, Gäste, Konferenz-Daten,
    Anhänge und versteckte Felder (`extendedProperties`) unangetastet.
  - Jede Änderung und jedes Löschen trägt `If-Match` mit dem ETag, den die
    Oberfläche zuletzt gesehen hat. Bei 412 holt der Helfer den Termin neu
    und liefert ihn mit `conflict`; **er wiederholt nichts von sich aus.**
  - `sendUpdates=none` bei jeder Anfrage. Die Shell löst keine Mails aus.
  - `scope: "this"` arbeitet auf der Instanz (Google legt daraus eine
    Ausnahme der Serie an), `scope: "all"` auf dem Serientermin
    (`recurringEventId`) mit dessen ETag aus `get`.
  - **`scope: "all"` und Zeit** (Entscheidung Orchestrator, vom Nutzer prüfbar)**:** Für
    „Alle“ sind nur **Uhrzeit und Dauer** änderbar, kein Tageswechsel. Der
    Helfer setzt auf dem Serientermin die neue Uhrzeit am unveränderten
    ersten Tag und die neue Dauer; einen Auftrag, der für „Alle“ den Tag
    ändern will, lehnt er ab. Ausnahmen der Serie fasst er nie an: kein
    Mitverschieben, kein Löschen.
  - **Wiederholungsregel** (Entscheidung Orchestrator, vom Nutzer prüfbar)**:**
    `recurrence` schreibt der Helfer nur bei `create` und beim PATCH eines
    Einzeltermins (der dadurch zum Beginn einer Serie wird). Die Regel einer
    bestehenden Serie ändert oder entfernt er nie; damit ist jedes Speichern
    genau ein PATCH, und die Frage nach UNTIL oder COUNT stellt sich nicht.
  - **Kalenderwechsel** (Entscheidung Orchestrator, vom Nutzer prüfbar)**:** nur bei
    Einzelterminen. Erst `move`, dann das PATCH der übrigen Felder mit dem
    ETag aus der Antwort von `move`. Scheitert `move`, ist nichts geändert.
    Scheitert danach das PATCH, liefert der Helfer `{ ok: false, error,
    moved: true, event }` mit dem Stand aus dem neuen Kalender.
  - **Zeitzone** (Entscheidung Orchestrator, vom Nutzer prüfbar)**:** Die vorhandene
    `timeZone` eines Termins oder einer Serie bleibt beim Ändern erhalten;
    der Helfer rechnet die neue Zeit in diese Zone um und sendet sie mit
    Offset und derselben `timeZone`. Die Zone des Rechners gilt nur für neue
    Termine. Ganztägige gehen als `date` mit exklusivem Ende hinaus.
    Angezeigt wird immer in der Zeit des Rechners.
  - Antworten auf Schreibbefehle haben dieselbe Form wie Termine aus `sync`;
    der Helfer trägt sie sofort in den Cache ein.

**Abruf.** Das **Grundfenster** ist heute − 7 Tage bis heute + 60 Tage. Je
sichtbarem Kalender
`events.list` mit `timeMin` = heute − 7 Tage, `timeMax` = heute + 60 Tage,
`singleEvents=true`, `orderBy=startTime`, `timeZone` = Zeitzone des Rechners
und einer `fields`-Auswahl. Serientermine löst damit Google auf.

**Vorschlag: Zeitfenster statt `syncToken`.** `syncToken` verträgt sich nicht
mit `timeMin`/`timeMax`, würde also den ganzen Kalender samt Vergangenheit
abgleichen und lokal halten. Das Fenster ist einfacher, sparsamer mit Daten
und immer vollständig; fürs Schreiben braucht es keinen `syncToken`, weil der
ETag je Termin den Konflikt erkennt. Unveränderte Kalender
kosten über `If-None-Match` nur eine leere Antwort.

Geholt wird nur, was gezeigt oder fürs Bearbeiten gebraucht wird:
`id, etag, status, summary, start, end, location, htmlLink, reminders,
eventType, recurringEventId, originalStartTime, organizer(self),
attendees(self, responseStatus)` sowie `defaultReminders` und `accessRole`
des Kalenders. Aus der Kalenderliste: `id, summary, summaryOverride,
backgroundColor, primary, selected, accessRole`. `get` holt für die Serie
zusätzlich `recurrence` und deren `etag`.

Weiterhin **nicht** geholt: `description`, Namen und Adressen von Gästen
(`attendees` liefert durch die Auswahl nur „bin ich das“ und die Antwort,
daraus folgt auch, ob ein Termin Gäste hat), `conferenceData`,
`attachments`, `extendedProperties`.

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
- beim Öffnen der Kalenderseite und des Kalenderfensters, wenn der Stand
  älter als 60 Sekunden ist;
- nach jedem Schreibbefehl einmal für den betroffenen Kalender;
- die Kalenderliste nur einmal je Stunde;
- nach einem Fehler in 2, 4, 8 … höchstens 30 Minuten wieder; bei `auth`
  gar nicht mehr, bis der Nutzer sich neu anmeldet.

**`Events` (Kern)** bietet: `available`, `state`
(`"ok" | "offline" | "auth"`), `updated`, `calendars`, `eventsOn(tag)`,
`hasEvents(tag)`, `loaded(tag)` (falsch, solange der Tag weder im
Grundfenster noch in einem geladenen Monat liegt), `need(von, bis)`, `next`
(nächster Termin heute), `countdown` (Termin, auf den eingeklappt
heruntergezählt wird, oder `null`).
Zum Schreiben: `writable` (wahr, wenn eine Quelle angemeldet ist, die
schreiben kann, und `state` `"ok"` ist), `canEdit(termin)`, `fetch(termin)`,
`create(entwurf)`, `update(termin, änderungen, umfang)`, `move(termin,
kalender)`, `remove(termin, umfang)`. Jeder Auftrag meldet sein Ergebnis an
den Aufrufer zurück (`ok`, `conflict` mit neuem Stand, `gone`, `network`,
`auth`, `api`); `Events` trägt das Ergebnis sofort in seine Daten ein, damit
Raster, Notch und Erinnerungen ohne Warten auf den nächsten Abgleich stimmen.
Es läuft immer nur ein Schreibauftrag; weitere warten, bis er fertig ist.
Ein Abgleich im Hintergrund ersetzt nie den Stand, den eine offene
Seitenleiste mit ungespeicherten Änderungen bearbeitet (siehe Ansicht 5). Tage werden über einen Tages-Schlüssel abgefragt, so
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
   Überfahren hält sie offen, ein Klick öffnet den Termin im Kalenderfenster.
   Die Karte nimmt nie den Tastaturfokus.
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
   hat. Ein Klick auf den Eintrag öffnet den Termin im Kalenderfenster.

**Vorschlag: kein Schlummern.** Der Countdown ist die bleibende Erinnerung;
ein Knopf „Später erinnern“ wäre ein zweites Element für dieselbe Funktion
(G1). Die Karte hat deshalb keine Knöpfe (vom Nutzer bestätigt).

**Sonderfälle:**

| Fall | Verhalten |
|---|---|
| „Nicht stören“ an | kein Aufklappen, kein Klang; Countdown und Eintrag bleiben |
| Notch belegt (Dialog, Launcher, Übersicht, Blätter-Seite) | keine Karte, auch nicht später; Klang und Eintrag sofort, Countdown sobald eingeklappt (Entscheidung Orchestrator, vom Nutzer prüfbar) |
| Vollbild-Fenster oder Game Mode | kein Aufklappen; Klang, Countdown und Eintrag bleiben |
| Bildschirm gesperrt | kein Klang, nur Eintrag (der Zähler am Sperrbildschirm zählt ihn mit); nach dem Entsperren läuft der Countdown, falls der Termin noch nicht begonnen hat |
| PC war aus oder im Standby | Beim Start und beim Aufwachen wird nachgeholt: Termin noch nicht begonnen → Meldung jetzt, einmal. Termin läuft schon → nur Eintrag. Termin vorbei → nichts. |
| Termin wird verschoben (in Google oder im Kalenderfenster) | Die Erinnerung gilt für die neue Zeit; war sie schon gemeldet, meldet sie sich für die neue Zeit noch einmal |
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

Mockups: „Termine unter dem Tagesstreifen“ und „Ohne Liste“.

**Die Übersicht zeigt Termine nur, wenn es gleich losgeht** (Entscheidung
Nutzer (Variante B), 2026-12-19). Den ganzen Tag zeigt die Kalenderseite der
Notch (Ansicht 4); eine zweite vollständige Tagesliste hier wäre dieselbe
Funktion an zwei Stellen (G1). Die frühere Regel (Liste folgt dem Streifen,
höchstens 4 Zeilen, darüber rollt sie, vergangene gedimmt) gilt nicht mehr.

- **Liste unter dem Tagesstreifen**, sichtbar nur, wenn beides zutrifft:
  Der Streifen steht auf **heute**, und heute läuft gerade ein Termin mit
  Uhrzeit oder einer beginnt in den **nächsten 2 Stunden**. Sonst gibt es
  keine Liste, die Karte endet mit dem Streifen. Die 2 Stunden sind fest,
  keine Einstellung.
- **Höchstens 2 Zeilen:** zuerst die laufenden Termine, dann der nächste
  beginnende, jeweils nach Beginn sortiert; nach der zweiten Zeile ist
  Schluss. Die Liste rollt nicht. Kein Zähler, kein „weitere“. Ein Tag mit
  20 Terminen zeigt hier also trotzdem höchstens die 2 Zeilen, die jetzt
  zählen.
- **Nie in der Übersicht:** vergangene Termine, ganztägige Termine und
  Termine anderer Tage. Ein Termin fällt mit seinem Ende aus der Liste.
- Dreht man den Streifen auf einen anderen Tag, verschwindet die Liste; die
  Punkte unter den Tagen bleiben. Zurück auf heute ist sie wieder da.
- Zeile nach 3.3 „Ergebnis ohne Untertitel“: Höhe 36, Radius 10, Abstand 2,
  Rand der Liste 6. Links die Zeit in 11 px `fgSurfaceVariant` in fester
  Spalte („15:30–16:00“), daneben der Titel in 13 px `fgSurface`, mit
  Auslassung gekürzt. Kein Bedienelement rechts.
- **Klick:** Eine Zeile und jeder Tag im Streifen öffnen die Blätter-Seite
  „Kalender“ der Notch (Ansicht 4) mit diesem Tag gewählt; bei einer Zeile
  ist das heute. Ab Stufe 5 öffnet die Zeile stattdessen den Termin im
  Kalenderfenster (Seitenleiste), und die Notch klappt dabei zu; der Klick
  auf einen Tag führt weiter auf die Kalenderseite. Ist die Kalenderseite
  abgeschaltet (`notch.pageCalendar`), tut der Klick bis Stufe 5 nichts;
  ohne angemeldeten Kalender tut der Klick auf einen Tag nichts, wie heute.
- **Zustände, je einer mit einem Mittel:** Beim laufenden Termin steht die
  Zeit in `primary`; Hover `alpha(fgSurface, 0.04)`. Gedimmt wird in der
  Übersicht nichts, weil vergangene Termine wegfallen.
- **Kalenderfarbe** als Punkt von 6 px vor der Zeit, **nur wenn mindestens
  zwei Kalender angezeigt werden**. Die Farbe kommt von Google und wird zu
  30 % mit `fgSurfaceVariant` gemischt, damit sie nicht aus dem Farbschema
  fällt.
- **Ohne passenden Termin zeigt die Übersicht nichts.** Die Karte endet dann
  wie heute mit dem Streifen (G5). Ein „Keine Termine“ bei jedem Überfahren
  der Notch wäre ein Etikett für Offensichtliches.
- **Punkt unter der Tageszahl** (3 px, `alpha(fgSurface, 0.5)`) an Tagen mit
  Terminen, auch an ganztägigen. Der Streifen wird dafür 4 px höher. So
  sieht man beim Drehen, wo etwas ist.
- Dreht man den Streifen über das Grundfenster hinaus, wird nachgeladen.
  Bis die Daten da sind, zeigt der Streifen dort keine Punkte; ohne Netz
  bleibt es so (Entscheidung Orchestrator, vom Nutzer prüfbar).
- Die Liste rechnet minutengenau mit: Ein Termin erscheint 2 Stunden vor
  Beginn und verschwindet mit seinem Ende, auch während die Übersicht offen
  ist.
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
14. Kein Kopf, keine Knöpfe; ein Klick öffnet den Termin im Kalenderfenster. Breite `pageWidth`. Erscheint nur bei
eingeklappter, freier Notch.

#### 4. Kalenderseite der Notch (`CalendarPanel`)

Mockup: „Kalenderseite der Notch“.

**Vorschlag: eine Blätter-Seite „Kalender“, am Ende der Reihe.** Sie ist mit
dem Mausrad und den Seitenpunkten erreichbar wie jede andere Seite; von der
Übersicht aus ist sie einen Schritt rückwärts entfernt. Die Reihenfolge der
bestehenden Seiten bleibt.
Ein Klick auf einen Tag im Streifen der Übersicht (und bis Stufe 5 auf eine
Terminzeile dort) öffnet sie direkt, mit diesem Tag gewählt und dem Blatt auf
seinem Monat (Entscheidung Nutzer (Variante B), 2026-12-19).

- Kopf aus `ViewPanel`: Höhe 34, Titel „Kalender“ 13 px mittig, kein Symbol.
- **Links das Monatsblatt** (238 px): darüber der Monat in 12 px Medium und
  zwei Symbolknöpfe (30 px, `chevron_left`/`chevron_right`); Wochentage in
  11 px `fgSurfaceVariant`; Tage in 12 px. Heute in `error` wie im
  Streifen, gewählter Tag mit Fläche `alpha(primary, 0.18)`, Tage anderer
  Monate mit Deckkraft 0,3, Punkt unter Tagen mit Terminen. Das Mausrad über
  dem Blatt wechselt den Monat. Steht das Blatt nicht auf dem laufenden
  Monat, erscheint neben dem Monatsnamen ein Textknopf „Heute“.
- **Sprung ins Kalenderfenster:** ein Symbolknopf (`open_in_full`, 30 px,
  Baustein `IconButton`) rechts in der Monatszeile, über der Terminliste.
  Er ist der eine Symbolknopf der Seite (3.1) und steht in der ersten
  Inhaltszeile, weil der Kopf einer Blätter-Seite nach 3.1 nur Titel,
  Seitenpunkte und Glocke trägt. Es gibt ihn nur, wenn ein Kalender
  angemeldet ist. Die Terminliste beginnt dadurch eine Zeile tiefer, die
  Seite ist 16 px höher als ohne ihn.
- **Rechts die Termine** ab dem gewählten Tag, tageweise, mit denselben
  Zeilen wie in der Übersicht; hier stehen auch ganztägige („Ganztägig“ in
  der Zeitspalte) und vergangene Termine von heute, die vergangenen mit
  Deckkraft 0,45. Überschrift je Tag nach 3.11 (11 px DemiBold:
  „Heute“, „Morgen“, „Mo 21.“), nur wenn mindestens zwei Tage zu sehen
  sind. Die Liste rollt bis zum Ende des geladenen Zeitraums.
- Leer: „Keine Termine“ nach 3.9 (neuer Eintrag in der Tabelle dort), nur
  wenn der Zeitraum geladen ist.
- Monat außerhalb des Grundfensters: wird beim Anzeigen nachgeladen. Bis
  dahin steht das Blatt ohne Punkte da und rechts steht nichts, auch kein
  Leertext; ohne Netz und ohne Cache bleibt es so (Entscheidung Orchestrator, vom Nutzer prüfbar).
  Die Liste rechts endet am Ende des angezeigten Monats bzw. des
  Grundfensters, je nachdem, was weiter reicht.
- Nur Anzeige (G4). Ein Klick auf eine Zeile öffnet den Termin im
  Kalenderfenster. Anlegen und Ändern gibt es hier nicht.
- Der Launcher-Befehl „Kalender“ öffnet seit der Erweiterung das
  Kalenderfenster, nicht mehr diese Seite (siehe Ansicht 5). Der Zustand
  „nicht angemeldet“ liegt deshalb jetzt im Fenster; die Seite steht ohne
  Anmeldung nicht in der Blätter-Reihe und ist dann nicht erreichbar.
- Die Seite ist fest hoch (Blatt mit sechs Wochen), damit beim Monatswechsel
  nichts springt.
- Schalter: `notch.pageCalendar` („Kalender“, Gruppe „Seiten“, Vorgabe an).
  Ohne angemeldeten Kalender fällt die Seite aus dem Blättern wie eine
  abgeschaltete.
- Feiertage zeigt die Seite in dieser Stufe nicht; die bleiben im
  Desktop-Widget.

#### 5. Kalenderfenster (`modules/calendar/`)

Mockups: Abschnitt „Kalenderfenster“ (Woche, Monat, Termin bearbeiten, Neuer
Termin, Rückfragen, Gesperrt und nicht angemeldet). Hier wird verwaltet (G4):
anlegen, ändern, löschen.

**Öffnen**

- **Launcher-Befehl „Kalender“** (Entscheidung Orchestrator, vom Nutzer prüfbar; Ziel seit der
  Erweiterung das Fenster): Es gibt ihn, sobald das Plugin eingeschaltet ist,
  auch ohne Anmeldung. **Kein vorbelegtes Tastenkürzel**; der Befehl steht
  auf der Seite Tastenkürzel ohne Tasten und kann dort eine bekommen.
- Klick auf einen Termin in der Notch (Übersicht, Kalenderseite,
  Erinnerungskarte, Eintrag unter der Glocke): öffnet das Fenster auf dem Tag
  des Termins mit dem Termin in der Seitenleiste. Für die Zeilen der
  Übersicht löst das den Sprung auf die Kalenderseite ab, den sie bis dahin
  haben; ein Klick auf einen Tag im Streifen öffnet weiter die Kalenderseite
  der Notch (Entscheidung Nutzer (Variante B), 2026-12-19).
- Symbolknopf der Kalenderseite: öffnet das Fenster auf dem dort gewählten
  Tag.
- Das Fenster öffnet auf dem Bildschirm mit dem Fokus. Ist es schon offen,
  wird es nur umgestellt, nicht neu gebaut.

**Rahmen** wie das Einstellungsfenster (`CardWindow`, `WindowHeader`), aber
ohne Leiste links: Das Fenster hat nur einen Inhalt. Eine Zeile im Kopf, keine
zweite darunter:

| Teil | Werte |
|---|---|
| Titel | **der Zeitraum**, 24 px Medium: „14.–20. Dezember 2026“, über eine Monatsgrenze „28. Dezember – 3. Januar 2027“, im Monat „Dezember 2026“. Kein „Kalender“ als Titel: So hieße schon der Befehl, der das Fenster öffnet (Anti-KI-Look). |
| Zurück, Vor | zwei Symbolknöpfe 30 px (`chevron_left`, `chevron_right`), eine Woche bzw. ein Monat |
| „Heute“ | schlichter Textknopf, **nur sichtbar, wenn der Zeitraum heute nicht enthält**; sein Platz bleibt reserviert, damit nichts springt |
| Ansicht | `SettingsDropdown` mit „Woche“ und „Monat“; Vorgabe Woche, die Wahl wird gemerkt |
| „Neuer Termin“ | Textknopf `filled`, die eine Hauptaktion. **Solange die Seitenleiste offen ist, ist er schlicht**, weil dann „Speichern“ die Hauptaktion ist (3.6: höchstens eine je Ansicht). |
| ⋮ | „Jetzt abgleichen“, „Einstellungen“ (öffnet die Seite „Kalender“ im Einstellungsfenster) |
| Schließen | wie im Einstellungsfenster |

Welche Kalender zu sehen sind, bestimmt allein die Gruppe „Anzeigen“ im
Einstellungsfenster (G1); im Kalenderfenster gibt es keine zweite Liste.

**Woche** (Vorgabe)

- Sieben Spalten Montag bis Sonntag. Spaltenkopf 34 hoch: Wochentag und Tag
  in 12 px `fgSurfaceVariant` („Mo 14“), heute in `error` und fett wie im
  Tagesstreifen.
- **Ganztagsleiste** unter dem Spaltenkopf: Blöcke 22 hoch, Radius 6, über
  alle Tage des Termins; mehrere liegen untereinander, die Leiste ist so hoch
  wie nötig (ohne ganztägige Termine eine leere Zeile, damit das Raster beim
  Blättern nicht springt). Darunter eine Linie `alpha(outline, 0.35)`.
- **Termine mit Uhrzeit über Mitternacht oder mehrere Tage**
  (Entscheidung Orchestrator, vom Nutzer prüfbar) stehen ebenfalls in der
  Ganztagsleiste, über alle ihre Tage, mit der Uhrzeit des Beginns vor dem
  Titel („22:00 Konzert“). Ein Ende genau um 0:00 zählt noch zum Vortag. Im
  Raster gibt es damit **immer genau einen Block je Termin**, und jeder Block
  liegt ganz in einer Tagesspalte.
- **Zeitraster:** Stundenspalte links 52 breit, Uhrzeit 11 px
  `fgSurfaceVariant` auf Höhe der Linie; eine Stunde 44 px; Linien
  `alpha(outline, 0.15)` je Stunde und zwischen den Tagen. Das Raster rollt
  über 24 Stunden und steht beim Öffnen so, dass jetzt (sonst 8 Uhr) im
  oberen Drittel liegt.
- **Linie für jetzt:** 2 px in `error` über die Spalte von heute, mit einem
  Punkt von 8 px am linken Ende. Sie ist das eine Mittel für „vergangen“;
  Blöcke davor werden im Raster nicht zusätzlich gedimmt.
- **Block:** Radius 8, Fläche in der gedämpften Kalenderfarbe mit Deckkraft
  0,32 (bei nur einem angezeigten Kalender `alpha(primary, 0.24)`), Titel
  12 px `fgSurface`, darunter die Zeit in 11 px `fgSurfaceVariant`, sobald
  der Block mindestens 38 px hoch ist. Kein Balken, kein Symbol, kein Rand.
  Kleinste Höhe 18 px. Hover: Fläche eine Stufe kräftiger.
- **Gewählt** (in der Seitenleiste offen): Rand 1,5 px `primary`. Nur das.
- **Überlappende Termine** stehen nebeneinander und teilen sich die Spalte
  zu gleichen Teilen (2 px Abstand); die frühere Startzeit steht links.
- **Ziehen im Raster:**
  - Block ziehen verschiebt ihn, im Raster von 15 Minuten, auch auf einen
    anderen Tag. Unterkante ziehen (Griffzone 6 px) ändert die Länge,
    mindestens 15 Minuten und höchstens bis 24:00 desselben Tages.
  - Klick in eine freie Stelle legt einen Entwurf von einer Stunde an, der
    auf der halben Stunde einrastet; Ziehen in einer freien Stelle legt
    einen Entwurf in der gezogenen Länge an. Beides öffnet die Seitenleiste
    für einen neuen Termin.
  - Eine Geste beginnt erst nach 6 px Weg, vorher ist es ein Klick. Esc bricht
    sie ab. Während der Geste zeigt der Block seine neue Zeit; Hilfslinien
    gibt es nur währenddessen.
- **Ziehen in der Ganztagsleiste** (Entscheidung Orchestrator, vom Nutzer prüfbar):
  - Block waagerecht ziehen verschiebt ihn um ganze Tage. Am rechten Rand
    ziehen (Griffzone 6 px) verlängert oder kürzt ihn in Tagen, mindestens
    ein Tag.
  - Termine mit Uhrzeit, die dort stehen, lassen sich nur tageweise
    verschieben (die Uhrzeiten bleiben); ihre Länge ändert man in der
    Seitenleiste, einen Griff am Rand haben sie nicht.
  - Klick in die Leiste legt einen ganztägigen Entwurf an, Ziehen einen über
    mehrere Tage.
  - **Zwischen Leiste und Raster wird nicht gezogen.** Aus ganztägig wird
    ein Termin mit Uhrzeit (und umgekehrt) nur über den Schalter „Ganztägig“
    in der Seitenleiste.
- **Nach dem Loslassen** (Entscheidung Orchestrator, vom Nutzer prüfbar):
  - Der Block steht **sofort vorläufig am neuen Platz**, der Auftrag läuft.
    Solange er läuft, lässt sich der Block nicht noch einmal ziehen. Bei
    Erfolg bleibt er, bei einem Fehler springt er zurück und die Seitenleiste
    öffnet mit der Zeile aus „Konflikt und Fehler beim Speichern“.
  - Bei einem **Serientermin** öffnet stattdessen die Seitenleiste mit der
    Rückfrage; der Block steht derweil am neuen Platz und springt bei
    „Abbrechen“ zurück. **Auf einen anderen Tag gezogen** gilt das nur für
    diesen einen Termin: Die Rückfrage bietet dann nur „Abbrechen“ und „Nur
    dieser Termin“. Innerhalb desselben Tages (neue Uhrzeit, neue Länge)
    gibt es auch „Alle Termine“.
  - Ist die Seitenleiste für den gezogenen Termin oder Entwurf offen, ändert
    Ziehen nur die Felder; gespeichert wird dann mit „Speichern“.
  - Hat die Seitenleiste ungespeicherte Änderungen, ist das Ziehen **anderer**
    Blöcke gesperrt (siehe „Ungespeicherte Änderungen“).
- Gesperrte Termine (unten) lassen sich nicht ziehen, der Zeiger bleibt der
  normale.

**Monat**

Wie die Kalenderseite der Notch, nur größer.

- Links das Monatsblatt über die ganze Höhe, sechs Wochen, Linien
  `alpha(outline, 0.15)`. Je Zelle der Tag in 12 px (heute `error` und fett,
  Tage anderer Monate mit Deckkraft 0,3) und darunter **die Titel der
  Termine**, je 18 px hoch, 11 px, mit Farbpunkt ab zwei Kalendern, so viele
  wie in die Zelle passen. Kein „weitere“, keine Zahl (3.10): Die
  vollständige Liste steht rechts.
- Gewählter Tag: Fläche `alpha(primary, 0.18)` auf der Zelle, Radius 10.
  Klick auf eine Zelle wählt den Tag. Das Mausrad über dem Blatt wechselt den
  Monat.
- Rechts, 360 breit, die Termine ab dem gewählten Tag mit `EventRow` und
  Tagesüberschriften wie auf der Kalenderseite. Leer: „Keine Termine“.
- Klick auf einen Titel im Blatt oder eine Zeile rechts öffnet die
  Seitenleiste **an der Stelle der Liste**.
- „Neuer Termin“ legt am gewählten Tag an. Ziehen gibt es im Monat nicht.

**Seitenleiste** (`EventEditor`) – **Überarbeitung 2026-12-19 (Nutzerwunsch:
an Google und Rice orientiert).** Mockups: „Neuer Termin“, „Termin
bearbeiten“, „Ganztägig“, „Rückfragen“, „Weitere Zustände der Seitenleiste“,
„Vorher und nachher“. Die erste Fassung (Titel im Kasten, zwei Gruppenkarten
mit Etikett links und Wert rechts, „Speichern“ unten rechts) ist damit
ersetzt.

360 breit, rechts in der Karte, durch eine Linie `alpha(outline, 0.15)`
abgesetzt; das Raster wird entsprechend schmaler. Rand 14 (3.13, Formular),
Inhalt also 332 breit. Die Leiste endet mit ihrem Inhalt: Unter der Fläche
steht nichts, auch keine Aktionszeile (G5).

| Von oben | Maße | Aufbau |
|---|---|---|
| Kopfzeile | 30 hoch | rechtsbündig: „Speichern“ (`TextButton` `filled`), 8 Abstand, ⋮ und Schließen (`IconButton` 30). Kein Titel: Der Titel des Termins steht direkt darunter. Wechselt für Rückfragen. |
| Meldung | 11 px, 8 darüber | nur wenn es etwas zu melden gibt (Konflikt, Fehler), höchstens zwei Zeilen |
| Titel | 10 darunter, 40 hoch | Textfeld **ohne Kasten**, 20 px Medium `fgSurface`, 16 eingerückt. Platzhalter „Titel hinzufügen“ in `alpha(fgSurfaceVariant, 0.7)`. |
| Fläche | 12 darunter | **eine** Fläche für alles Weitere: Radius 16, `alpha(fgSurface, 0.04)`, kein Rand, Innenrand 6. Zeilen 36 hoch, Radius 10, Abstand 2, **keine Trennlinien**. Zwischen „Ganztägig“ und „Ort“ 8 zusätzlich; der Abstand gliedert in Zeit und Angaben. |

Zeilen der Fläche, von oben. Jede beginnt mit einem Platz von 30 für ihr
Zeichen (Symbol 18 px `fgSurfaceVariant`), danach der Wert in 13 px
`fgSurface` über die ganze Breite:

| Zeile | Vorne | Inhalt | Rechts |
|---|---|---|---|
| Zeit | `schedule` | „So, 20. Dez. · 11:00 – 12:00“: Datum, Beginn und Ende sind drei anklickbare Teile | – |
| Ganztägig | frei | Wort „Ganztägig“ | `SettingsSwitch` |
| Ort | `location_on` | Textfeld über die ganze Breite, Platzhalter „Ort hinzufügen“ | – |
| Kalender | Farbpunkt 10 px in der Kalenderfarbe | Name des Kalenders | `expand_more` |
| Erinnerung | `notifications` | „10 Minuten vorher“ | `expand_more` |
| Wiederholung | `repeat` | „Wiederholt sich nicht“ | `expand_more` |

**Bausteine.** Es bleiben die vorhandenen, in der Fläche in einer flachen
Fassung (neue Eigenschaft `flat`, keine neuen Dateien außer dem Titelfeld):

- „Ort“ ist ein `AccountField` mit `flat: true`: keine eigene Füllung,
  Schrift 13 px; Verhalten wie bisher (Esc stellt den alten Text wieder her).
- „Kalender“, „Erinnerung“ und „Wiederholung“ sind `SettingsDropdown` mit
  `flat: true`: so breit wie die Zeile, keine eigene Füllung, Wert linksbündig
  in 13 px, Pfeil rechts; die Liste ist unverändert `SettingsMenu` (gewählter
  Eintrag: Haken rechts, Text in `primary`, 3.4). Im Dropdown „Kalender“ hat
  jeder Eintrag seinen Farbpunkt.
- Die Zeile selbst ist das Bedienelement: Hover `alpha(fgSurface, 0.04)`,
  aufgeklappt `alpha(fgSurface, 0.1)`, Tastaturfokus und Tippen ein Rand
  1 px `alpha(primary, 0.5)` (wie `AccountField`). Die Zeile „Ganztägig“
  schaltet bei einem Klick irgendwo auf der Zeile.
- Das Titelfeld ist ein eigener kleiner Baustein (`EventTitleField`), siehe
  „Grenzfälle“.

**Titel**

- Linie statt Kasten, 16 eingerückt wie der Text: **leer** 1 px
  `alpha(outline, 0.35)`, **Fokus** 2 px `primary`, **Hover** 1 px
  `alpha(outline, 0.35)`. Ein ausgefüllter Titel ohne Fokus hat keine Linie
  und liest sich als Überschrift der Leiste.
- Bei einem neuen Termin liegt der Fokus hier. Ein zu langer Titel läuft im
  Feld seitlich mit dem Cursor, ohne Fokus endet er mit „…“.
- Ein Termin ohne Titel wird als „(Ohne Titel)“ gespeichert, wie in Google.

**Zeit**

- **Schreibweise:** Datum „So, 20. Dez.“ (Wochentag ohne Punkt, Monat
  abgekürzt; das Jahr steht nur dabei, wenn es nicht das laufende ist:
  „So, 3. Jan. 2027“), Uhrzeit „11:00“, dazwischen „ · “ und „ – “ in
  `fgSurfaceVariant`. Ziffern mit fester Breite.
- **Das Enddatum steht nur, wenn es gebraucht wird:** endet der Termin an
  einem anderen Tag, hat die Zeile zwei Textzeilen („Mo, 21. Dez. · 22:40 –“
  und darunter „Di, 22. Dez. · 07:25“) und ist entsprechend höher. Sonst
  steht das Datum einmal.
- **Ganztägig an:** Die Uhrzeiten entfallen, es stehen immer beide Daten:
  „Mi, 16. Dez. – Do, 17. Dez.“ (bei einem Tag zweimal derselbe). Beim
  Einschalten gilt der Tag des Beginns, beim Ausschalten bekommt der Termin
  die nächste halbe Stunde und eine Stunde Dauer.
- **Teile:** Jeder Teil ist 26 hoch mit 6 Innenrand und Radius 6. Hover
  `alpha(fgSurface, 0.04)`; der Teil, der gerade bearbeitet wird, hat die
  Fläche `alpha(fgSurface, 0.1)` und den Rand 1 px `alpha(primary, 0.5)`.
- **Datum:** Ein Klick klappt das kleine Monatsblatt (`MonthGrid`) darunter
  auf (Karte wie `SettingsMenu`: Radius 12, `surfaceContainer`, Rand
  `outlineVariant`; heute in `error`, gewählt `alpha(primary, 0.18)`); ein
  Klick auf einen Tag wählt und schließt. Eintippen geht auch: Der Teil zeigt
  dann „20.12.2026“ zum Überschreiben; angenommen wird „20“, „20.12.“ und
  „20.12.2026“.
- **Uhrzeit** (wie in Google): Ein Klick markiert die Zeit zum Überschreiben
  und klappt darunter eine Liste in **Schritten von 15 Minuten** auf
  (`SettingsMenu`, die aktuelle Zeit steht in der Mitte und trägt den Haken).
  Für den Beginn läuft sie von 00:00 bis 23:45. Für das Ende beginnt sie
  15 Minuten nach dem Beginn und läuft über Mitternacht bis 23:45 Stunden
  danach. **Freie Eingabe:** „9“, „930“, „9:30“, „9.30“, „0930“ ergeben
  09:30, also auch Minuten außerhalb des Rasters; Enter oder Verlassen
  übernimmt, Unlesbares stellt den alten Wert wieder her. Das Mausrad direkt
  auf dem Teil stellt in Schritten von 15 Minuten. Dauern stehen in der
  Liste nicht.
- **Regeln:** Verschiebt man Datum oder Beginn, wandert das Ende mit (die
  Dauer bleibt). Ein Ende, das als Uhrzeit nicht nach dem Beginn liegt, gilt
  für den **nächsten Tag**; das Enddatum erscheint dann (zweite Textzeile).
  Eine rote Fehlermarke gibt es dafür nicht mehr. Im Monatsblatt des
  Enddatums sind Tage vor dem Beginn gedämpft und nicht wählbar.
- **Zeitzone** (Entscheidung Orchestrator, vom Nutzer prüfbar)**:** Die Teile
  zeigen Rechnerzeit; ein Termin aus einer anderen Zone behält sie beim
  Speichern. Nur bei einem solchen Termin steht unter der Zeit eine Zeile in
  11 px `fgSurfaceVariant` mit seiner Ortszeit: „16:40 – 01:25 in New York“.
  Sie ist Anzeige, kein Feld.
- **Bei Serienterminen** (Entscheidung Orchestrator, vom Nutzer prüfbar)**:**
  Ändert man nur Uhrzeit oder Dauer, bietet die Rückfrage beide Wege. Ändert
  man den **Tag**, gilt das nur für diesen Termin: Die Rückfrage zeigt
  „Abbrechen“ und „Nur dieser Termin“. Dasselbe gilt für den Schalter
  „Ganztägig“.

**Angaben**

- **Kalender** (Entscheidung Orchestrator, vom Nutzer prüfbar)**:** nur
  Kalender mit Schreibrecht. Bei einem neuen Termin der Hauptkalender, danach
  der zuletzt benutzte. Bei einem bestehenden **Einzeltermin** verschiebt die
  Wahl ihn beim Speichern in den anderen Kalender (erst verschieben, dann die
  übrigen Änderungen). Bei **allen Serienterminen ist die Zeile gesperrt**,
  für die einzelne Instanz wie für die Serie.
- **Erinnerung:** Die Zeile nennt immer die Vorlaufzeit selbst, nie einen
  Verweis. Liste: „Keine Erinnerung“, „Zum Beginn“, „5 Minuten vorher“,
  „10 Minuten vorher“, „15 Minuten vorher“, „30 Minuten vorher“, „1 Stunde
  vorher“, „1 Tag vorher“.
  - Gilt für den Termin die Standard-Erinnerung seines Kalenders (immer bei
    einem neuen Termin), zeigt die Zeile deren Wert aus `defaultReminders`,
    zum Beispiel „10 Minuten vorher“, oder „Keine Erinnerung“. Solange man
    nichts wählt, bleibt der Termin beim Standard seines Kalenders
    (`useDefault`); wechselt man den Kalender, zeigt die Zeile dessen Wert.
    Erst eine Wahl aus der Liste schreibt eine eigene Erinnerung. „Wie im
    Kalender“ gibt es als Eintrag nicht mehr.
  - Steht ein Wert nicht in der Liste (etwa 45 Minuten), zeigt die Zeile ihn
    ausgeschrieben. Hat ein Termin mehrere Erinnerungen oder eine per E-Mail,
    steht dort „Eigene Erinnerung“; beides bleibt unangetastet, solange man
    nichts wählt.
  - **Ganztägige Termine:** Google meldet deren Standard-Erinnerung nicht.
    Die Liste hat dann nur „Wie in Google“ (Vorgabe, derselbe Wortlaut wie
    bei der Vorlaufzeit im Einstellungsfenster) und „Keine Erinnerung“.
- **Wiederholung** (Entscheidung Orchestrator, vom Nutzer prüfbar)**:**
  - Bei einem **Einzeltermin** und beim Anlegen wählbar: „Wiederholt sich
    nicht“, „Täglich“, „Werktags“, „Wöchentlich“, „Monatlich“, „Jährlich“.
    Wer bei einem Einzeltermin eine Wiederholung setzt, macht ihn zum Beginn
    einer Serie.
  - Bei **jedem Serientermin gesperrt**. Die Zeile zeigt die Regel der
    Serie: einen der Namen oben oder „Eigene Wiederholung“ für alles andere.
    Ändern oder Aufheben der Regel geht über „In Google öffnen“ im ⋮.
- **Gesperrte Zeile** (Entscheidung Nutzer 2026-12-19: gesperrt bleibt
  lesbar)**:** Symbol und Wert in **voller Deckkraft**, aber ohne Pfeil,
  ohne Hover, nicht aufklappbar, nicht in der Tab-Reihenfolge, der Zeiger
  bleibt der normale. **Der fehlende Pfeil ist das eine Zeichen für „nicht
  änderbar“**, bei einer einzelnen Zeile (Serie) genauso wie bei einem ganz
  gesperrten Termin. Kein Schloss-Symbol, kein erklärender Text, keine
  Dämpfung.

**Kopfzeile**

- **„Speichern“ steht nur da, wenn es etwas zu speichern gibt:** bei einem
  neuen Termin von Anfang an, bei einem bestehenden ab der ersten Änderung.
  Ein gesperrtes „Speichern“ gibt es nicht. Sein Platz links von ⋮ ist frei,
  wenn es fehlt; ⋮ und Schließen bleiben, wo sie sind. Es ist die eine
  gefüllte Aktion des Fensters („Neuer Termin“ ist schlicht, solange die
  Seitenleiste offen ist).
- **⋮** (nur bei bestehendem Termin): „In Google öffnen“ (für alles, was die
  Shell nicht kann) und „Löschen“ (`danger`).
- **Schließen** schließt die Seitenleiste; ein unveränderter Entwurf
  verschwindet dabei ohne Rückfrage.
- Nach dem Speichern bleibt die Seitenleiste mit dem neuen Stand offen
  („Speichern“ ist dann wieder weg), nach dem Löschen schließt sie.

**Ungespeicherte Änderungen** (Entscheidung Orchestrator, vom Nutzer prüfbar)**.**
Alles, was den Inhalt der Seitenleiste ersetzen oder wegnehmen würde, löst
zuerst die Rückfrage „Änderungen verwerfen?“ aus, links „Weiter bearbeiten“
(sicher), rechts „Verwerfen“ (`danger`):

- Schließen der Seitenleiste oder des Fensters,
- Klick auf einen anderen Termin oder in eine freie Stelle,
- „Neuer Termin“,
- ein Sprung aus der Notch auf einen anderen Termin,
- Zurück, Vor, „Heute“ und der Wechsel zwischen Woche und Monat.

Nach „Verwerfen“ geschieht, was den Anlass gab; nach „Weiter bearbeiten“
nichts. Solange es ungespeicherte Änderungen gibt, ist das Ziehen anderer
Blöcke gesperrt.

**Abgleich im Hintergrund bei offenen Änderungen**
(Entscheidung Orchestrator, vom Nutzer prüfbar)**.** Er überschreibt die Felder
der Seitenleiste nicht und lässt den ETag stehen, mit dem sie geöffnet wurde.
Hat sich der Termin inzwischen bei Google geändert, läuft „Speichern“
dadurch in den Konfliktweg (412): Der neuere Stand gewinnt und wird geladen.
Im Raster darf der Block schon den neuen Stand zeigen.

**Tastatur in der Seitenleiste.** Angezeigt wird davon nichts (Anti-KI-Look),
und alles geht auch mit der Maus (G2).

| Taste | Wirkung |
|---|---|
| Tab, Umschalt+Tab | Reihenfolge wie auf dem Bild: Titel → Datum → Beginn → (Enddatum) → Ende → Ganztägig → Ort → Kalender → Erinnerung → Wiederholung → „Speichern“ → ⋮ → Schließen. Gesperrtes und Fehlendes wird übersprungen. |
| Enter | im Titel und im Ort: speichert, wenn es etwas zu speichern gibt. In Datum und Uhrzeit: übernimmt den Wert und schließt Blatt oder Liste, speichert nicht. Auf einer Dropdown-Zeile: klappt die Liste auf. |
| Leertaste | auf „Ganztägig“: schaltet; auf einer Dropdown-Zeile: klappt auf |
| Pfeil hoch, runter | in einer offenen Liste: wandert; im Monatsblatt bewegen die vier Pfeile den Tag |
| Strg+Enter, Strg+S | speichert von jeder Stelle der Seitenleiste aus |
| Esc | immer nur ein Schritt: erst schließt eine offene Liste oder das Monatsblatt; sonst stellt ein Feld, in dem getippt wird, seinen alten Wert wieder her und gibt den Fokus ab; sonst beantwortet es eine offene Rückfrage mit der sicheren Aktion; sonst schließt es die Seitenleiste, bei ungespeicherten Änderungen also mit „Änderungen verwerfen?“. Erst danach schließt Esc das Fenster. |
| in einer Rückfrage | Der Fokus liegt auf der sicheren Aktion links, Enter löst die Aktion mit dem Fokus aus, Tab wandert durch die Knöpfe. Eine gefährliche Aktion liegt nie unter dem ersten Enter. |

Eine Taste zum Löschen gibt es nicht; „Löschen“ steht im ⋮.

**Grenzfälle gegen `menu-style.md`, so entschieden**

- **Symbole am Zeilenanfang.** Verboten sind „Deko-Symbole vor Titeln“,
  erlaubt „Symbole, die einen Zustand zeigen“ (Abschnitt 2). Ein
  Deko-Symbol steht **zusätzlich** zu einem Titel, der dasselbe sagt (ein
  Kalender-Symbol vor „Kalender“). Hier steht das Symbol **anstelle** des
  Wortes: Die Zeilen haben kein Etikett mehr, das Symbol ist ihre einzige
  Beschriftung und trägt damit Bedeutung („Hörsaal 2“ oder „Uni“ sagen
  allein nicht, was sie sind). Das Wort links zurückzuholen brächte das Loch
  in der schmalen Leiste zurück. Vorbilder im Rice: die Einträge der Leiste
  im Einstellungsfenster, der Kopf des pkexec-Dialogs, die Erinnerungskarte.
  Regel daraus: **je Zeile genau eine Beschriftung, Symbol oder Wort, nie
  beides.** „Ganztägig“ hat das Wort und deshalb kein Symbol. Der Farbpunkt
  beim Kalender ist ein Zustand (welcher Kalender, welche Farbe) und ersetzt
  das Symbol.
- **Titelfeld ohne Kasten.** `menu-style.md` kennt als Textfeld nur
  `AccountField` (Kasten, Höhe 30) und in 3.14 keine Rolle für 20 px. Der
  Titel ist hier aber zugleich die Überschrift der Leiste, die sonst keinen
  Kopftitel hat; ein Kasten in Größe der anderen Felder macht ihn zu einem
  Feld unter vielen. Deshalb ein eigener Baustein `EventTitleField`, 20 px
  Medium (eine Stufe unter dem Fenstertitel mit 24 px Medium), mit Linie
  statt Kasten. Beim Bauen in 3.14 und Abschnitt 4 von `menu-style.md`
  nachtragen. Er gilt nur für dieses Feld und ist kein Ersatz für
  `AccountField`.
- **„Speichern“ im Kopf.** 3.1 sieht im Kopf Symbolknöpfe vor (⋮,
  Schließen). Der Textknopf steht trotzdem dort, weil die Leiste nach G5 mit
  ihrem Inhalt endet und ein Knopf am unteren Rand je nach Fensterhöhe
  mehrere hundert Pixel vom letzten Feld entfernt läge. Er ist ein
  `TextButton` `filled`, keine Pille, ohne Symbol, die einzige gefüllte
  Aktion der Ansicht (3.6), und er steht nur da, wenn er etwas tut.
- **Drei anklickbare Teile in der Zeile „Zeit“.** 3.3 will je Zeile ein
  Bedienelement. Datum, Beginn und Ende sind zusammen **ein** Wert, der
  Zeitraum, und stehen deshalb wie bei Google in einer Zeile statt in drei.
- **Zeilen zu 36 statt 50.** 50 ist die Zeile des Einstellungsfensters mit
  Etikett links und Bedienelement rechts. Die Zeilen hier haben kein Etikett
  und sind selbst das Bedienelement; sie folgen der Listenzeile aus 3.3
  (36 hoch, 13 px, Radius 10, Abstand 2, Rand der Liste 6).

**Rückfragen** (3.12), immer **an der Stelle der Kopfzeile** der Seitenleiste
(Überarbeitung 2026-12-19; vorher in einer Aktionszeile am unteren Rand):
Die Kopfzeile wechselt. Wo „Speichern“, ⋮ und Schließen standen, steht der
Text mit Fragezeichen (13 px `fgSurface`, Zeile 30 hoch), 8 darunter die
Knöpfe (`TextButton`, 30 hoch): sichere Aktion links, die anderen rechts.
Der Kopf ist so lange 38 höher, Titel und Fläche rücken mit `Morph` nach
unten und danach zurück. Solange die Rückfrage offen ist, nehmen Titel und
Fläche keine Eingabe an; sie sehen dabei aus wie vorher. Die Rückfrage steht damit dort, wo sie ausgelöst wurde
(„Speichern“, ⋮ und Schließen liegen alle im Kopf).

| Anlass | Text | Links | Rechts |
|---|---|---|---|
| Löschen, einzelner Termin | „Termin löschen?“ | „Abbrechen“ | „Löschen“ (`danger`) |
| Speichern oder Ziehen, Serientermin, nur Uhrzeit, Dauer, Titel, Ort oder Erinnerung geändert | „Serientermin ändern?“ | „Abbrechen“ | „Nur dieser Termin“, „Alle Termine“ (beide schlicht) |
| Speichern oder Ziehen, Serientermin, **Tag oder „Ganztägig“ geändert** (Entscheidung Orchestrator, vom Nutzer prüfbar) | „Serientermin ändern?“ | „Abbrechen“ | „Nur dieser Termin“ |
| Löschen, Serientermin | „Serientermin löschen?“ | „Abbrechen“ | „Nur dieser Termin“, „Alle Termine“ (beide `danger`) |
| Inhalt der Seitenleiste würde ersetzt, mit Änderungen (Entscheidung Orchestrator, vom Nutzer prüfbar) | „Änderungen verwerfen?“ | „Weiter bearbeiten“ | „Verwerfen“ (`danger`) |

„Dieser und alle folgenden“ gibt es nicht. „Alle Termine“ ändert an der Serie
Titel, Ort, Erinnerung, Uhrzeit und Dauer, nie den Tag, die Regel oder den
Kalender (siehe Schreibregeln).

**Serien mit Ausnahmen** (Entscheidung Orchestrator, vom Nutzer prüfbar)**.** Ändert
„Alle Termine“ die Uhrzeit einer Serie, die schon Ausnahmen hat (einzeln
verschobene oder geänderte Termine), könnten die Ausnahmen bei Google als
Dubletten neben den neuen Terminen stehen bleiben. Das klärt ein Prüfschritt
in Stufe 6 am Testkalender:

- Bleiben die Ausnahmen sauber: so hinnehmen, keine weitere Regel.
- Entstehen Dubletten: „Alle Termine“ gibt es bei einer Zeitänderung nur für
  Serien **ohne** Ausnahmen; hat die Serie welche, zeigt die Rückfrage nur
  „Nur dieser Termin“. Für Titel, Ort und Erinnerung bleibt „Alle Termine“.

Ausnahmen mitverschieben oder löschen wird die Shell in keinem Fall.

**Was sich ändern lässt**

| Termin | Verhalten |
|---|---|
| eigener Termin in einem Kalender mit Schreibrecht, ohne Gäste | alles |
| Kalender nur lesbar (abonniert, Feiertage) | gesperrt |
| Termin eines anderen Veranstalters (Einladung) | gesperrt |
| eigener Termin **mit Gästen** | gesperrt (entschieden): Eine Änderung müsste die Gäste benachrichtigen oder ließe sie im Unklaren; das macht man über „In Google öffnen“. |
| Serientermin | wie oben, aber die Zeilen „Kalender“ und „Wiederholung“ immer gesperrt (lesbar, ohne Pfeil), Tageswechsel nur für den einzelnen Termin |
| Geburtstag, Fokuszeit, Abwesenheit, Termin aus Gmail (`eventType` ≠ `default`) | gesperrt |

**Gesperrt heißt** (Entscheidung Nutzer 2026-12-19; vorher alles mit
Deckkraft 0,4): Die Seitenleiste ist eine **Leseansicht**. Titel, Zeit und
alle Werte stehen in voller Deckkraft, denn solche Termine liest man vor
allem. Weg fällt alles, was Bedienung anbietet:

- kein „Speichern“, zu keinem Zeitpunkt,
- keine Pfeile an „Kalender“, „Erinnerung“ und „Wiederholung“,
- **die Zeile „Ganztägig“ entfällt**: Ein Schalter in voller Deckkraft sähe
  bedienbar aus, und ob ein Termin ganztägig ist, zeigt die Zeit-Zeile schon
  (Daten ohne Uhrzeiten),
- eine leere Zeile „Ort“ entfällt, es gibt keinen Platzhalter,
- kein Hover auf Zeilen und Zeit-Teilen, keine Linie unter dem Titel, kein
  Textcursor, kein Fokusrand; Titel und Zeilen stehen nicht in der
  Tab-Reihenfolge (Tab erreicht nur ⋮ und Schließen),
- im ⋮ nur „In Google öffnen“ (ohne Netz gar kein ⋮),
- der Block lässt sich nicht ziehen, der Zeiger bleibt der normale.

**Woran man „gesperrt“ erkennt:** an genau diesen fehlenden Bedienteilen,
vor allem an den fehlenden Pfeilen und dem fehlenden Schalter, und daran,
dass das ⋮ nur den Weg „In Google öffnen“ anbietet. Eine Meldung, ein
Schloss oder eine Dämpfung gibt es dafür nicht. Ohne Netz sagt es zusätzlich
die Zeile im Kopf des Fensters („Kein Netz, Stand von 14:50“). Dasselbe
Mittel gilt für die beiden bei Serien gesperrten Zeilen; es gibt damit in
der Seitenleiste nur noch eine Darstellung für „nicht änderbar“, und
Deckkraft 0,4 kommt in ihr nicht mehr vor. Gedämpft bleibt, was außerhalb
der Seitenleiste ein gesperrter Knopf ist („Neuer Termin“ ohne Netz).

**Konflikt und Fehler beim Speichern.** Eine Zeile unter der Kopfzeile (11 px,
8 Abstand, höchstens zwei Zeilen, `fgSurfaceVariant` oder `error` wie in der
Tabelle), sonst nichts. Titel und Fläche rücken um ihre Höhe nach unten. Sie
verschwindet mit der nächsten Änderung an einem Feld, mit dem nächsten
Speichern und wenn ein anderer Termin geöffnet wird:

| Fall | Zeile | Danach |
|---|---|---|
| Termin inzwischen anderswo geändert (412) | „Inzwischen geändert, neuer Stand geladen“ | Der neuere Stand gewinnt: Die Felder zeigen ihn, die eigenen Änderungen sind weg, „Speichern“ ist wieder weg. Wer will, ändert noch einmal. |
| Termin inzwischen gelöscht (404/410) | – | Die Seitenleiste schließt, der Block verschwindet. |
| Netz weg beim Speichern | „Kein Netz, nicht gespeichert“ in `error` | Die Felder bleiben, wie sie sind; nichts wird vorgemerkt. Ab hier gilt „Ohne Netz“. |
| Google lehnt ab | „Google hat die Änderung abgelehnt“ in `error` | Die Felder bleiben, „Speichern“ bleibt stehen. |
| Kalenderwechsel gelungen, Änderungen danach nicht (Entscheidung Orchestrator, vom Nutzer prüfbar) | „Verschoben, Änderungen nicht gespeichert“ in `error` | Die Seitenleiste lädt den Stand aus dem neuen Kalender; die übrigen Änderungen sind weg. |
| Fehler nach dem Ziehen | dieselbe Zeile wie beim Speichern im Formular | Der Block springt zurück, die Seitenleiste öffnet mit dem Termin und der Zeile. |

Während ein Auftrag läuft, nehmen „Speichern“ und die Felder keine Eingabe
an; eine Fortschrittsanzeige gibt es nicht, weil es in der Regel unter einer
Sekunde dauert.

**Ohne Netz oder mit abgelaufener Anmeldung**

- **Ohne Netz** (`Events.state` ist `"offline"`): Das Fenster zeigt die
  Termine aus dem Cache. Im Kopf steht links von Zurück/Vor eine Textzeile in
  12 px `fgSurfaceVariant`: „Kein Netz, Stand von 14:50“. „Neuer Termin“ ist
  gesperrt, nichts lässt sich ziehen, die Seitenleiste zeigt Termine mit
  gesperrten Feldern, ohne „Speichern“ und ohne ⋮. **Nichts wird für später
  vorgemerkt.** Sobald ein Abgleich wieder gelingt, verschwindet die Zeile
  und alles ist wieder frei.
- **Anmeldung abgelaufen:** kein Raster, mittig „Anmeldung abgelaufen“ in
  `error` und der Textknopf „Neu anmelden“ (öffnet die Seite „Kalender“ im
  Einstellungsfenster). „Neuer Termin“ ist gesperrt.
- **Nicht angemeldet** (Entscheidung Orchestrator, vom Nutzer prüfbar; seit der Erweiterung
  hier statt auf der Kalenderseite der Notch): kein Raster, mittig der
  Leertext „Kein Kalender verbunden“ (12 px, `fgSurfaceVariant`, neuer
  Eintrag in der Tabelle 3.9) und darunter der Textknopf „Einrichten“ (Höhe
  30, Radius 8, schlicht), der die Seite „Kalender“ im Einstellungsfenster
  öffnet. „Neuer Termin“ ist gesperrt.
- Zeitraum außerhalb des Grundfensters: wird nachgeladen wie in der Notch.
  Bis dahin ist das Raster leer, ohne Ladeanzeige.

**Tastatur.** Das Fenster ist ein normales Fenster und hat den Fokus wie jede
App. Esc schließt erst die Seitenleiste, dann das Fenster. Was in der
Seitenleiste gilt (Tab-Reihenfolge, Enter, Esc in Schritten), steht dort
unter „Tastatur in der Seitenleiste“. Angezeigt wird davon nichts
(Anti-KI-Look), und alles geht auch mit der Maus (G2).

#### 6. Desktop-Widget `calendar` (spätere Stufe)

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
| Angemeldet | eine Zeile: Titel ist die Adresse des Kontos, Unterzeile „Abgeglichen um 14:50“, rechts ⋮ mit „Jetzt abgleichen“, „Kalender öffnen“ (das Kalenderfenster) und „Abmelden“ (`danger`) |
| Abmelden gewählt | die Zeile wechselt zur Rückfrage „Abmelden?“, links „Abbrechen“, rechts „Abmelden“ (3.12) |
| Anmeldung abgelaufen | Titel ist die Adresse, Unterzeile „Anmeldung abgelaufen“ in `error`, rechts „Neu anmelden“ (`filled`) |
| Kein Netz | Unterzeile „Kein Netz, Stand von 14:50“ |

Die Adresse des Kontos ist die Kennung des Hauptkalenders aus der
Kalenderliste; ein zusätzlicher Scope für das Profil ist nicht nötig.

**Gruppe „Anzeigen“** (nur angemeldet): je Kalender eine Zeile mit Farbpunkt,
Name und Schalter. Vorgabe ist, was in Google angehakt ist. Abgeschaltete
Kalender werden nicht mehr abgerufen. Die Auswahl gilt für Notch und
Kalenderfenster gleichermaßen.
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

| Zustand | Übersicht | Kalenderseite der Notch | Kalenderfenster | Einstellungsfenster | Glocke |
|---|---|---|---|---|---|
| Kein Netz, Cache jünger als 24 h | Termine und Punkte aus dem Cache | wie immer | Cache, Zeile im Kopf „Kein Netz, Stand von …“, Bearbeiten gesperrt | Unterzeile „Kein Netz, Stand von …“ | nichts |
| Kein Netz, Cache älter als 24 h | keine Termine | rechts statt der Liste: „Kein Netz“ | leeres Raster, dieselbe Zeile im Kopf, Bearbeiten gesperrt | wie oben | nichts |
| Anmeldung abgelaufen | keine Termine | rechts statt der Liste: „Anmeldung abgelaufen“ in `error` und Textknopf „Neu anmelden“, der die Seite im Einstellungsfenster öffnet; kein Sprung ins Kalenderfenster | mittig „Anmeldung abgelaufen“ in `error` und „Neu anmelden“ | siehe oben | **eine** Benachrichtigung „Anmeldung bei Google abgelaufen“, einmal je Vorfall |
| Google antwortet mit Fehler | Cache, solange jünger als 24 h | wie immer | Cache; ein Schreibversuch meldet „Google hat die Änderung abgelehnt“ in der Seitenleiste | Unterzeile „Google antwortet nicht, Stand von …“ | nichts |
| Nicht angemeldet | wie heute | nicht in der Blätter-Reihe | mittig „Kein Kalender verbunden“ und Textknopf „Einrichten“ | Gruppe „Google-Konto“ | nichts |
| Zeitraum außerhalb des Grundfensters lädt oder ist ohne Netz nicht im Cache | keine Punkte, keine Termine | keine Punkte, rechts nichts | leeres Raster | nichts | nichts |
| Konflikt beim Speichern | – | – | Zeile in der Seitenleiste, neuer Stand geladen | – | nichts |
| Fehler nach dem Ziehen | – | – | Block springt zurück, Seitenleiste öffnet mit der Zeile | – | nichts |
| Helferprozess beendet | wie „Google antwortet mit Fehler“ | wie immer | laufender Auftrag gilt als abgelehnt | Stand von … | nichts |
| Zugangsdatei ungültig | – | – | – | Unterzeile der Zeile in `error`: „Keine Desktop-Client-Datei“ | nichts |
| Anmeldung abgebrochen oder Zeit abgelaufen | – | – | – | Zeile springt zurück auf „Anmelden“ | nichts |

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
| Termine im Grundfenster −7 … +60 Tage: Titel, Zeiten, Ort, Link zu Google, Erinnerungen, Kalender, ETag, Zugehörigkeit zu einer Serie, ob man selbst Veranstalter ist, ob es Gäste gibt (nicht, wer) | `~/.cache/dynamic-island/plugins/google-calendar/events.json` | 0600, Ordner 0700 |
| Termine nachgeladener Monate, dieselben Felder (Entscheidung Orchestrator, vom Nutzer prüfbar) | ebenda, eine Datei je angesehenem Monat (`months/JJJJ-MM.json`); gelöscht 30 Tage nach dem letzten Anzeigen und beim Abmelden | 0600, Ordner 0700 |
| Kalenderliste: Name, Farbe, Kennung, Zugriffsrolle | ebenda | 0600 |
| Schalter „Erinnerungen“, Vorlaufzeit | `plugins.json` | wie bisher |
| Ansicht des Kalenderfensters (Woche/Monat), Fenstergröße | State der Shell, wie die Größe des Einstellungsfensters | wie bisher |
| Zuletzt zum Anlegen benutzter Kalender (Kennung) | State-Ordner des Plugins, `calendars.json` | 0600 |

**Nie gespeichert und nie abgerufen:** Beschreibungen, Teilnehmer und deren
Adressen (nur die eigene Zu- oder Absage), Anhänge, Konferenz-Links,
versteckte Felder anderer Programme, Termine aus Monaten, die weder im
Grundfenster liegen noch angesehen wurden. Das stellt die `fields`-Auswahl
schon bei der Anfrage sicher. Die Wiederholungsregel einer Serie wird nur für
die offene Seitenleiste geholt und nicht gespeichert.

**Was die Shell zu Google schickt:** nur auf Speichern, Ziehen oder Löschen
im Kalenderfenster, und nur die geänderten Felder (Titel, Zeiten, Ort,
Erinnerung, Wiederholung) bzw. beim Anlegen die Felder des Formulars. Ein
Entwurf verlässt den Rechner erst mit „Speichern“ und wird vorher nirgends
abgelegt. Nie Mails an Gäste (`sendUpdates=none`).

**Nie:** Access-Token auf der Platte, auch nicht in einem tmpfs (es lebt nur
im Speicher des langlebigen Helferprozesses);
Kalender-Kennungen, Titel oder Orte in der Befehlszeile des Helfers (sie
kommen als JSON-Zeile über stdin); Token,
Client-Geheimnis, Kalender-Kennungen oder Titel im Log, in `shell.json`, in
`plugins.json`, im Repo oder im Plugin-Export; Verbindungen zu anderen Adressen als
`accounts.google.com` (im Browser), `oauth2.googleapis.com` und
`www.googleapis.com`.

**Abmelden** widerruft das Token bei Google und löscht Token, Cache
(Grundfenster und Monatsdateien), Kalenderauswahl und `fired.json`. Ein
offenes Kalenderfenster wechselt auf „Kein Kalender verbunden“. Die
Client-Datei bleibt, damit man sich wieder anmelden kann.

**Sichtbarkeit:** Titel stehen in der Übersicht, auf der Kalenderseite, im
Kalenderfenster, in der Erinnerungskarte und im Eintrag unter der Glocke, also auch in
Bildschirmaufnahmen. Eingeklappt und auf dem Sperrbildschirm steht nie ein
Titel.

## Vorgeschlagene Reihenfolge beim Bauen

1. Helfer als langlebiger Prozess mit JSON-Zeilen (`serve`) und den Lese- und
   Verwaltungsbefehlen (auch `range`, `calendars`, `show`, `reload`), `login`
   und `client` als Kurzprozesse, Anmeldung **gleich mit beiden Scopes** (`calendar.events`,
   `calendar.calendarlist.readonly`), Plugin-Dienst, `Events` (lesend),
   Einstellungsseite. Prüfbar: anmelden, Kalender erscheinen, `sync` und
   `range` liefern Termine, abmelden räumt auf.
   **Dazu der 8-Tage-Test aus „Risiko: Personal mode und sensitiver Scope“**;
   erst mit ihm ist die Stufe abgeschlossen.
2. Übersicht: Liste (nur laufende und in 2 Stunden beginnende Termine von
   heute) und Punkte. Ein Klick auf eine Zeile oder einen Tag öffnet die
   Kalenderseite der Notch mit diesem Tag, sobald es sie gibt (Stufe 4); ab
   Stufe 5 öffnet die Zeile den Termin im Kalenderfenster.
3. Erinnerungen: Karte, Countdown, Eintrag, Sonderfälle.
4. Kalenderseite der Notch mit Nachladen (der Sprung-Knopf kommt mit
   Stufe 5).
5. **Kalenderfenster, nur Anzeige.** Zuerst `CardWindow` und `WindowHeader`
   aus `settings/` herauslösen (Einstellungsfenster unverändert, mit
   `docs/settings-shot/shot.sh` gegengeprüft), dann `CalendarState`,
   Fenster-Regel in `rice.lua`, Woche, Monat, Kopf, Launcher-Befehl, die
   Sprünge aus der Notch, Zustände „nicht angemeldet“, „abgelaufen“, „ohne
   Netz“. Ein Klick auf einen Termin öffnet die Seitenleiste mit gesperrten
   Feldern. Prüfbar ohne Schreibrecht zu benutzen.
6. **Bearbeiten im Formular.** Erst nach bestandenem 8-Tage-Test. Helfer:
   `get`, `create`, `update`, `move`, `delete` mit Tests; `Events`:
   Schreibaufträge; Seitenleiste nach der Überarbeitung vom 2026-12-19:
   `EventTitleField`, `flat` für `AccountField` und `SettingsDropdown`, Zeile
   „Zeit“ mit Monatsblatt und Zeitliste, „Neuer Termin“, Speichern, Löschen,
   alle Rückfragen, Serien, Konflikt, Sperren, Tastatur. Prüfbar an einem eigens
   angelegten Testkalender, bevor echte Termine angefasst werden.
   **Prüfschritt Ausnahmen** (Entscheidung Orchestrator, vom Nutzer prüfbar): im
   Testkalender eine wöchentliche Serie anlegen, zwei Termine einzeln
   verschieben, dann über „Alle Termine“ die Uhrzeit ändern und in Google
   nachsehen, ob die beiden Ausnahmen als Dubletten neben den neuen Terminen
   stehen. Ergebnis in der Spec festhalten und die Regel aus „Serien mit
   Ausnahmen“ danach schalten.
7. **Ziehen** im Zeitraster und in der Ganztagsleiste: verschieben, Länge
   ändern, Entwurf durch Klick oder Ziehen, vorläufiger Platz und
   Zurückspringen. Baut nur auf Stufe 6 auf.
8. Später: Desktop-Widget, Rust-Fassung des Helfers.

Jede Stufe ist für sich benutzbar.

## Was dem Bauenden überlassen bleibt

- Aufbau von `gcal.py` im Inneren, Namen der Funktionen, genaue Form des
  JSON, solange die Befehle und Zustände oben stimmen.
- Tests des Helfers gegen einen nachgebauten Google-Server (Vorlage: die
  Tests in `timeboxing-google.rs` und `gcal.rs`), mindestens: falscher
  `state`, fehlendes Refresh-Token, nicht erteilter Scope, `invalid_grant`,
  Zeitüberschreitung, zu große Antwort, 304, Blättern über mehrere Seiten,
  `range` ohne Netz mit und ohne Cache, Rechte 0600 aller geschriebenen
  Dateien. Fürs Schreiben: PATCH enthält nur die geänderten Felder (der
  nachgebaute Server prüft den Rumpf), `If-Match` wird gesendet, 412 liefert
  `conflict` mit neuem Stand und löst keinen zweiten Versuch aus, 410 beim
  Löschen gilt als Erfolg, `scope: "all"` trifft die Serie und überträgt den
  Uhrzeit ohne den Tag zu ändern und lehnt einen Tageswechsel ab, die
  `timeZone` eines Termins bleibt erhalten, `recurrence` wird an einer
  bestehenden Serie nie gesendet, `move` vor PATCH und das Ergebnis
  `moved: true` bei Fehler danach, ganztägige Termine gehen mit exklusivem
  Ende hinaus, in der Befehlszeile steht nur `serve`, das Access-Token
  erscheint in keiner Datei, Aufträge werden der Reihe nach mit ihrer `id`
  beantwortet.
- Wie die Seite „Kalender“ in die Leiste kommt (Plugin ohne `settings` im
  Manifest oder ein anderer Weg) und wie Schalter und Vorlaufzeit in
  `plugins.json` landen.
- Wie der Launcher-Befehl ohne vorbelegte Tasten auf die Seite Tastenkürzel
  kommt (Manifest `keybinds` mit leerem `keys` oder ein anderer Weg).
- Der genaue Schnitt von `CardWindow` und `WindowHeader` (welche
  Eigenschaften, wie viel von `SettingsCard` mitwandert), solange das
  Einstellungsfenster danach aussieht und sich verhält wie vorher.
- Wie überlappende Termine in Spuren verteilt werden, wenn mehr als zwei
  ineinandergreifen, und ab welcher Breite ein Block nur noch den Titel
  zeigt.
- Wie die Teile der Zeile „Zeit“ gebaut sind (ein Baustein je Teil oder einer
  für die Zeile), wie das Monatsblatt und die Zeitliste an ihrem Teil hängen
  und ob die Zeitliste weitere Schreibweisen annimmt als die genannten.
- Wie `flat` in `AccountField` und `SettingsDropdown` umgesetzt wird, solange
  beide ohne `flat` aussehen und sich verhalten wie vorher (mit
  `docs/settings-shot/shot.sh` gegengeprüft), und wie der Farbpunkt in die
  Einträge des Dropdowns „Kalender“ kommt.
- Wie der Ortsname aus der Zeitzone für die Zeile „… in New York“ entsteht
  (Vorschlag: letzter Teil des IANA-Namens, Unterstriche als Leerzeichen).
- Wie die Wiederholungsregeln der Liste als RRULE geschrieben (nur beim
  Anlegen und am Einzeltermin) und zur Anzeige erkannt werden; alles nicht
  Erkannte ist „Eigene“.
- Woran der Helfer erkennt, ob eine Serie Ausnahmen hat (falls der
  Prüfschritt in Stufe 6 das nötig macht).
- Der Wiederanlauf des Helferprozesses und wie QML offene Aufträge ihrer
  `id` zuordnet.
- Ob die Seitenleiste beim Auf- und Zugehen gleitet (`Morph`/`Fade`) und wie
  das Raster dabei seine Breite ändert.
- Wo `CalendarState` Ansicht und Größe ablegt.
- Wie ein vorhandener Eintrag unter der Glocke aktualisiert wird (ersetzen
  über die Kennung der Benachrichtigung oder alten Eintrag entfernen).
- Die Verzögerung beim Bündeln der Nachlade-Anfragen und das Dateiformat
  der Monatsdateien.
- Wie `Events` das Aufwachen und Zeitsprünge erkennt und wie der Zeitgeber
  für die nächste Erinnerung gebaut ist.
- Wie Vollbild und Game Mode abgefragt werden (`SessionModes`, Hyprland).
- Die Bewegung, wenn die Liste der Übersicht kommt oder geht (Streifen von
  heute weg oder zurück gedreht, Termin rückt ins Zeitfenster oder endet;
  Vorschlag: `Morph`, mit kurzer Verzögerung, damit schnelles Drehen nicht
  flattert).
- Ob der Eintrag unter der Glocke über `notify-send` oder direkt über den
  Dienst `Notifications` entsteht.
- Die Mischung der Kalenderfarbe und die genaue Breite der Zeitspalte.
- Zustände für `docs/notch-shot/shot.sh` und `docs/settings-shot/shot.sh`
  mit Attrappen-Terminen, und ein Render-Weg für das Kalenderfenster nach
  demselben Muster.
- README des Plugins mit den Schritten in der Cloud Console.

## Prüfliste nach `menu-style.md`, Abschnitt 5

Für die Ansichten, die mit der Erweiterung neu sind oder sich geändert haben.
Punkt 8 (Texte über `I18n.tr`, `i18n/check.py`) und Punkt 9 (Vorher/Nachher
aus der Shell gerendert) lassen sich erst beim Bauen erfüllen und stehen dort
in der Pflicht.

| # | Prüfpunkt | Kalenderfenster Woche | Kalenderfenster Monat | Seitenleiste | Kalenderseite der Notch |
|---|---|---|---|---|---|
| 1 | Kürzel, Bedienhinweis, Fußzeile | keine; Ziehen, Esc und Enter werden nirgends erklärt | keine | keine; die Leiste endet mit der Fläche (G5), die frühere Aktionszeile am unteren Rand ist weg; Tab, Enter, Strg+S und Esc werden nirgends genannt; Platzhalter („Titel hinzufügen“, „Ort hinzufügen“) sind leere Werte, keine Anleitung | keine |
| 2 | Jedes Element einmal, alles mit der Maus | Kalenderauswahl nur im Einstellungsfenster; „Heute“ nur, wenn es etwas tut; Anlegen per Knopf, Klick oder Ziehen führt in dasselbe Formular | wie Woche | „Speichern“ einmal und nur, wenn es etwas tut; „Löschen“ und „In Google öffnen“ nur im ⋮; Schließen führt bei Änderungen in die Rückfrage, kein zweiter „Abbrechen“-Knopf; je Zeile eine Beschriftung (Symbol **oder** Wort); Datum per Monatsblatt, Uhrzeit per Liste oder Mausrad, nichts nur über die Tastatur | Sprung ins Fenster einmal; kein Anlegen |
| 3 | Kopf nach 3.1 | Titel 24 px Medium = Zeitraum, rechts ⋮ und Schließen, keine zweite Zeile, kein Zähler im Titel | ebenso | kein Titel im Kopf, rechts ⋮ und Schließen; **Abweichung:** davor der Textknopf „Speichern“ (begründet unter „Grenzfälle“) | Kopf der Blätter-Seite unverändert; der eine Symbolknopf steht in der ersten Inhaltszeile |
| 4 | Je Zustand eine Markierung, je Zeile ein Bedienelement | heute = `error`; vergangen = Jetzt-Linie; gewählt = Rand `primary`; nichts doppelt | heute = `error`; gewählt = Fläche `alpha(primary, 0.18)` | Fokus = Linie (Titel) bzw. Rand (Zeile), aufgeklappt = Fläche, nicht änderbar = kein Pfeil (volle Deckkraft, keine Dämpfung, kein Schloss), gewählter Listeneintrag = Haken; je Zeile ein Bedienelement, **Abweichung:** die Zeile „Zeit“ hat drei Teile eines Werts (begründet unter „Grenzfälle“) | wie bisher |
| 5 | Pillen nur nach 3.7, Aktionen als Textknopf | keine Pillen; Blöcke sind Inhalt mit Radius 8; Aktionen als `TextButton`, Ansicht als Dropdown | Titel in den Zellen sind Text mit Punkt, keine Chips | keine Pillen, keine Chips: die Teile der Zeit sind Textteile mit Radius 6 und Fläche nur beim Bearbeiten; Auswahl über `SettingsDropdown` (`flat`), Aktionen als `TextButton` ohne Symbol, eine gefüllte Hauptaktion | – |
| 6 | Kein Zähler, Pfad, Etikett für Offensichtliches | keine Terminzahl, keine KW, keine Legende | kein „weitere“, keine Zahl je Tag | kein Titel „Termin bearbeiten“, keine Etiketten „Beginn“, „Ende“, „Ort“, „Kalender“, „Erinnerung“, „Wiederholung“, keine Dauer in der Zeitliste, keine Erklärtexte; die Zeile zur Zeitzone steht nur bei abweichender Zone | keine |
| 7 | Rückfragen: sicher links, gefährlich rechts | – | – | alle Rückfragen an Ort und Stelle: die Kopfzeile wechselt; Text mit „?“, links „Abbrechen“ bzw. „Weiter bearbeiten“, rechts `danger` beim Löschen und Verwerfen; der Tastaturfokus liegt auf der sicheren Aktion | – |

Die Spalte „Seitenleiste“ gilt für die Überarbeitung vom 2026-12-19 und ist
gegen die Mockups „Neuer Termin“, „Termin bearbeiten“, „Ganztägig“,
„Rückfragen“ und „Weitere Zustände der Seitenleiste“ geprüft.

Abweichungen, bewusst:

- Bei „Serientermin ändern?“ stehen rechts zwei Knöpfe statt einem. 3.12
  kennt nur zwei Wege; hier gibt es drei, und „Abbrechen“ bleibt allein
  links.
- Seitenleiste: Textknopf „Speichern“ im Kopf (3.1), drei Teile in der Zeile
  „Zeit“ (3.3), Titelfeld ohne Kasten in 20 px Medium (3.14, Abschnitt 4),
  Zeilen zu 36 statt 50, Symbol statt Etikett am Zeilenanfang (Abschnitt 2).
  Die Begründungen stehen in Ansicht 5 unter „Grenzfälle gegen
  `menu-style.md`“.

## Entschieden

Vom Nutzer am 2026-12-19 bestätigt. Die Nummern sind die der früheren offenen
Fragen.

| # | Frage | Antwort |
|---|---|---|
| 1 | Darf die Shell die Titel aller Termine lesen? | Ja, und sie darf auch schreiben: `calendar.events` + `calendar.calendarlist.readonly`. |
| 2 | Eigenes Google-Projekt oder das von Timeboxing? | Eigenes Projekt im Personal mode mit eigenem Desktop-Client, getrennt von Timeboxing. |
| 3 | Vorlaufzeit „Wie in Google“ als Vorgabe? | Ja. |
| 4 | Token als Datei oder in KWallet? | Datei mit 0600. |
| 5 | Sperrbildschirm | Nichts Eigenes; die Erinnerung zählt am vorhandenen Zähler mit. |
| 6 | Schlummern | Nein. Der Countdown ersetzt es. |
| 7 | Platz der Kalenderseite beim Blättern | Am Ende der Reihe. |
| 8 | Leerer Tag in der Übersicht | Nichts zeigen. |
| 8a | Wie viele Termine zeigt die Übersicht? (Entscheidung Nutzer (Variante B), 2026-12-19) | Nur, wenn es gleich losgeht: Streifen auf heute, Termin mit Uhrzeit läuft oder beginnt in den nächsten 2 Stunden; höchstens 2 Zeilen, kein Rollen. Den ganzen Tag zeigt die Kalenderseite der Notch (G1). Zeile und Tag im Streifen öffnen die Kalenderseite, ab Stufe 5 öffnet die Zeile das Kalenderfenster. |
| 9 | Feiertage auf der Kalenderseite | Vorerst nein; über den Google-Kalender „Feiertage in Deutschland“ kommen sie von selbst. |
| 10 | Termine mit Gästen ändern? | Nein. Sie sind in der Shell gesperrt und über „In Google öffnen“ erreichbar; die Shell verschickt nie etwas an andere. |
| S1 | Symbole am Zeilenanfang der Seitenleiste statt der Wörter „Ort“, „Kalender“, „Erinnerung“, „Wiederholung“? (Entscheidung Nutzer 2026-12-19) | Ja, wie im Entwurf: je Zeile Symbol oder Wort, nie beides. |
| S2 | Gesperrte Termine lesbar statt gedämpft? (Entscheidung Nutzer 2026-12-19) | Ja. Titel, Zeit und Werte in voller Deckkraft; Pfeile, Schalter und Hover fallen weg. Gilt für Termine mit Gästen, Einladungen, nur lesbare Kalender, ohne Netz und für die bei Serien gesperrten Zeilen „Kalender“ und „Wiederholung“. Erkennbar an den fehlenden Bedienteilen, ohne Schloss und ohne Meldung (Ansicht 5, „Gesperrt heißt“). |
| S3 | „Speichern“ nur zeigen, wenn es etwas zu speichern gibt? (Entscheidung Nutzer 2026-12-19) | Ja, wie im Entwurf. |

Dazu neu vom Nutzer: Termine anlegen und bearbeiten; eigenes Kalenderfenster
mit Woche (Vorgabe) und Monat; Seitenleiste zum Bearbeiten; bei Serien nur
„Nur dieser Termin“ und „Alle Termine“; bei Konflikt gewinnt der neuere
Stand; ohne Netz ist Bearbeiten gesperrt, ohne Warteschlange; die Notch bleibt
Anzeige und Erinnerung.

## Offene Fragen an den Nutzer

Keine. Was nach dem Bauen noch zu klären ist, steht als Prüfschritt in
den Stufen 1 (Token nach 8 Tagen) und 6 (Serien mit Ausnahmen).
