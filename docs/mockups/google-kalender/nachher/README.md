# Nachher-Bilder – Google Kalender Teil 1

Aus der Shell gerendert (Stand `84129bd`, Branch `google-kalender`) mit den
Skripten `docs/notch-shot/shot.sh` und `docs/settings-shot/shot.sh`.
Die Notch-Bilder sind 900 × 640 bzw. 900 × 520 groß, die Fensterbilder
1400 × 900. Vorher = Mockups in [`../mockup/`](../mockup/).

| Ansicht / Zustand | Vorher (Mockup) | Nachher (Render) |
|---|---|---|
| Übersicht, Termine unter dem Streifen (`CAL=1`) | [`notch-uebersicht.png`](../mockup/notch-uebersicht.png) | [`notch-uebersicht.png`](notch-uebersicht.png) |
| Benachrichtigungen, Eintrag unter der Glocke (`CAL=1`) | [`notch-benachrichtigung.png`](../mockup/notch-benachrichtigung.png) | [`notch-benachrichtigung.png`](notch-benachrichtigung.png) |
| Eingeklappt, Countdown (`CAL=1`) | [`notch-eingeklappt.png`](../mockup/notch-eingeklappt.png) (drei Zustände) | [`notch-eingeklappt-countdown.png`](notch-eingeklappt-countdown.png) (nur Countdown-Zeile) |
| Erinnerungskarte (`CAL=1`) | [`notch-erinnerung.png`](../mockup/notch-erinnerung.png) | [`notch-erinnerung.png`](notch-erinnerung.png) |
| Kalenderseite der Notch (`CAL=1`) | [`notch-kalender.png`](../mockup/notch-kalender.png) | [`notch-kalender.png`](notch-kalender.png) |
| Kalenderseite, leer (`CAL=empty`) | [`notch-kalender-leer.png`](../mockup/notch-kalender-leer.png) | [`notch-kalender-leer.png`](notch-kalender-leer.png) |
| Kalenderseite, ohne Netz (`CAL=offline`, Stand älter als 24 h) | – | [`notch-kalender-ohne-netz.png`](notch-kalender-ohne-netz.png) |
| Kalenderseite, Anmeldung abgelaufen (`CAL=auth`) | [`notch-kalender-abgelaufen.png`](../mockup/notch-kalender-abgelaufen.png) | [`notch-kalender-abgelaufen.png`](notch-kalender-abgelaufen.png) |
| Einstellungsfenster, ohne Zugangsdatei | [`settings-kalender-abgemeldet.png`](../mockup/settings-kalender-abgemeldet.png) | [`settings-kalender-setup.png`](settings-kalender-setup.png) |
| Einstellungsfenster, Datei hinterlegt | [`settings-kalender-bereit.png`](../mockup/settings-kalender-bereit.png) | [`settings-kalender-signedout.png`](settings-kalender-signedout.png) |
| Einstellungsfenster, ohne Netz („Kein Netz, Stand von 14:50“) | [`settings-kalender.png`](../mockup/settings-kalender.png) | [`settings-kalender-offline.png`](settings-kalender-offline.png) |
| Einstellungsfenster, Anmeldung abgelaufen | [`settings-kalender-abgelaufen.png`](../mockup/settings-kalender-abgelaufen.png) | [`settings-kalender-auth.png`](settings-kalender-auth.png) |

Noch keine Nachher-Bilder: Kalenderfenster (Teil 2) sowie die Mockup-Varianten
ohne eigenen Render (Tag ohne Termine, Streifen auf einen anderen Tag gedreht,
Rückfrage „Abmelden?“, die in Task 9 nur über eine temporäre Kopie geprüft
wurde).

## Rendern

Vom Repo-Root, `OUT` ist dieser Ordner:

```
# Notch (CAL=1|empty|offline|auth)
CAL=1 OUT=… docs/notch-shot/shot.sh overview notch-uebersicht.png 900 640
CAL=1 OUT=… docs/notch-shot/shot.sh notifications notch-benachrichtigung.png 900 640
CAL=1 OUT=… docs/notch-shot/shot.sh collapsed notch-eingeklappt-countdown.png 900 520
CAL=1 OUT=… docs/notch-shot/shot.sh reminder notch-erinnerung.png 900 520
CAL=1 OUT=… docs/notch-shot/shot.sh calendar notch-kalender.png 900 640
CAL=empty OUT=… docs/notch-shot/shot.sh calendar notch-kalender-leer.png 900 640
CAL=offline OUT=… docs/notch-shot/shot.sh calendar notch-kalender-ohne-netz.png 900 640
CAL=auth OUT=… docs/notch-shot/shot.sh calendar notch-kalender-abgelaufen.png 900 640

# Einstellungsfenster (@page:google-calendar/calendar, 1400 900, DELAY=9000)
# PRE schaltet das Plugin in plugins.json ein und legt client.json/token.json,
# calendars.json sowie calendarlist.json/events.json im Wegwerf-HOME an
# (Muster: .superpowers/…/task-9-report.md, /tmp/opencode/render_task9.sh).
PRE='…' OUT=… docs/settings-shot/shot.sh @page:google-calendar/calendar settings-kalender-setup.png
PRE='…' OUT=… docs/settings-shot/shot.sh @page:google-calendar/calendar settings-kalender-signedout.png
PRE='…' OUT=… docs/settings-shot/shot.sh @page:google-calendar/calendar settings-kalender-offline.png
PRE='…' OUT=… docs/settings-shot/shot.sh @page:google-calendar/calendar settings-kalender-auth.png
```

Alle Bilder enthalten nur Attrappen-Daten: Termine aus
`docs/notch-shot/FakeCalendar.qml`, Konto `m.beispiel@gmail.com` und
Kalendernamen aus dem `PRE`-Beispiel in Task 9. Keine echten Zugangsdaten,
Kalender-Kennungen oder Termine.
