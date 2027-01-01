# Nachher-Bilder – Google Kalender Teil 1

Aus der Shell gerendert (Stand `84129bd`, Übersicht neu nach Variante B, Branch `google-kalender`) mit den
Skripten `docs/notch-shot/shot.sh` und `docs/settings-shot/shot.sh`.
Die Notch-Bilder sind 900 × 640 bzw. 900 × 520 groß, die Fensterbilder
1400 × 900. Vorher = Mockups in [`../mockup/`](../mockup/).

| Ansicht / Zustand | Vorher (Mockup) | Nachher (Render) |
|---|---|---|
| Übersicht, was gleich ansteht: laufend + nächster in 2 h, höchstens zwei Zeilen (`CAL=1`) | [`notch-uebersicht.png`](../mockup/notch-uebersicht.png) | [`notch-uebersicht.png`](notch-uebersicht.png) |
| Übersicht, heute nichts in den nächsten 2 h: keine Liste, nur Punkte (`CAL=later`) | – | [`notch-uebersicht-spaeter.png`](notch-uebersicht-spaeter.png) |
| Kalenderseite nach Klick auf morgen in der Übersicht (`calendar:1`, `CAL=1`) | – | [`notch-kalender-aus-uebersicht.png`](notch-kalender-aus-uebersicht.png) |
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
Rückfrage „Abmelden?“, nur interaktiv).

## Rendern

Vom Repo-Root aus. `OUT` muss existieren; der Ordnername `out` unten ist
dieser Ordner. Die Shot-Skripte rendern in einer Sandbox mit Wegwerf-`$HOME`
(Overlay über `$HOME`); `PRE` läuft dort vor dem Start der Shell. Die
Einstellungs-Renders laufen mit `DELAY=9000`, damit der Helfer den Zustand
gemeldet hat.

### Notch

```
out="$PWD/docs/mockups/google-kalender/nachher"
CAL=1 OUT="$out" docs/notch-shot/shot.sh overview notch-uebersicht.png 900 640
CAL=later OUT="$out" docs/notch-shot/shot.sh overview notch-uebersicht-spaeter.png 900 640
CAL=1 OUT="$out" docs/notch-shot/shot.sh calendar:1 notch-kalender-aus-uebersicht.png 900 640
CAL=1 OUT="$out" docs/notch-shot/shot.sh notifications notch-benachrichtigung.png 900 640
CAL=1 OUT="$out" docs/notch-shot/shot.sh collapsed notch-eingeklappt-countdown.png 900 520
CAL=1 OUT="$out" docs/notch-shot/shot.sh reminder notch-erinnerung.png 900 520
CAL=1 OUT="$out" docs/notch-shot/shot.sh calendar notch-kalender.png 900 640
CAL=empty OUT="$out" docs/notch-shot/shot.sh calendar notch-kalender-leer.png 900 640
CAL=offline OUT="$out" docs/notch-shot/shot.sh calendar notch-kalender-ohne-netz.png 900 640
CAL=auth OUT="$out" docs/notch-shot/shot.sh calendar notch-kalender-abgelaufen.png 900 640
```

### Einstellungsfenster

Die vier Zustände schalten das Plugin in `plugins.json` ein und legen
Zustands- und Cache-Dateien (`0600`, Ordner `0700`) im Wegwerf-`$HOME` an.
Dieses Bash-Snippet enthält das vollständige `PRE` für jeden Zustand; `S`/`C`
sind die beiden Plugin-Ordner unter `~/.local/state` bzw. `~/.cache`:

```bash
out="$PWD/docs/mockups/google-kalender/nachher"

render_settings() {
  local state="$1" pre
  case "$state" in
    setup)
      # Ohne Google-Kalender-Dateien: „Datei wählen“, „Anmelden“ gesperrt.
      pre=$(cat <<'SH'
umask 077
rm -rf "$HOME/.local/state/dynamic-island/plugins/google-calendar" "$HOME/.cache/dynamic-island/plugins/google-calendar"
mkdir -p "$HOME/.config/dynamic-island"
chmod 700 "$HOME/.config/dynamic-island"
printf '%s\n' '{"format": 1, "enabled": {"google-calendar": true}, "settings": {}}' > "$HOME/.config/dynamic-island/plugins.json"
chmod 600 "$HOME/.config/dynamic-island/plugins.json"
SH
)
      ;;
    signedout)
      # Client-Datei vorhanden, kein Token: „Hinterlegt“, „Anmelden“ frei.
      pre=$(cat <<'SH'
umask 077
rm -rf "$HOME/.local/state/dynamic-island/plugins/google-calendar" "$HOME/.cache/dynamic-island/plugins/google-calendar"
mkdir -p "$HOME/.config/dynamic-island" "$HOME/.local/state/dynamic-island/plugins/google-calendar" "$HOME/.cache/dynamic-island/plugins/google-calendar"
chmod 700 "$HOME/.config/dynamic-island" "$HOME/.local/state/dynamic-island/plugins/google-calendar" "$HOME/.cache/dynamic-island/plugins/google-calendar"
printf '%s\n' '{"format": 1, "enabled": {"google-calendar": true}, "settings": {}}' > "$HOME/.config/dynamic-island/plugins.json"
S="$HOME/.local/state/dynamic-island/plugins/google-calendar"
C="$HOME/.cache/dynamic-island/plugins/google-calendar"
printf '%s\n' '{"installed": {"client_id": "x", "client_secret": "y"}}' > "$S/client.json"
chmod 600 "$HOME/.config/dynamic-island/plugins.json" "$S/client.json"
SH
)
      ;;
    offline)
      # Angemeldet mit vollem Cache; ohne Netz in der Sandbox meldet der
      # Helfer NetError, angezeigt wird „Kein Netz, Stand von 14:50“.
      pre=$(cat <<'SH'
umask 077
rm -rf "$HOME/.local/state/dynamic-island/plugins/google-calendar" "$HOME/.cache/dynamic-island/plugins/google-calendar"
mkdir -p "$HOME/.config/dynamic-island" "$HOME/.local/state/dynamic-island/plugins/google-calendar" "$HOME/.cache/dynamic-island/plugins/google-calendar"
chmod 700 "$HOME/.config/dynamic-island" "$HOME/.local/state/dynamic-island/plugins/google-calendar" "$HOME/.cache/dynamic-island/plugins/google-calendar"
printf '%s\n' '{"format": 1, "enabled": {"google-calendar": true}, "settings": {}}' > "$HOME/.config/dynamic-island/plugins.json"
S="$HOME/.local/state/dynamic-island/plugins/google-calendar"
C="$HOME/.cache/dynamic-island/plugins/google-calendar"
printf '%s\n' '{"installed": {"client_id": "x", "client_secret": "y"}}' > "$S/client.json"
printf '%s\n' '{"refresh_token": "r", "account": "m.beispiel@gmail.com"}' > "$S/token.json"
printf '%s\n' '{"shown": {"privat@example.com": true, "familie@example.com": true, "uni@example.com": true, "timeboxing@example.com": true, "feiertage@example.com": false}}' > "$S/calendars.json"
printf '%s\n' '{"fetched": 0, "items": [{"id": "privat@example.com", "summary": "Privat", "backgroundColor": "#8796c2", "primary": true, "selected": true, "accessRole": "owner"}, {"id": "familie@example.com", "summary": "Familie", "backgroundColor": "#c7a64d", "primary": false, "selected": true, "accessRole": "owner"}, {"id": "uni@example.com", "summary": "Uni", "backgroundColor": "#55b98a", "primary": false, "selected": true, "accessRole": "writer"}, {"id": "timeboxing@example.com", "summary": "Timeboxing", "backgroundColor": "#d98a7a", "primary": false, "selected": true, "accessRole": "owner"}, {"id": "feiertage@example.com", "summary": "Feiertage in Deutschland", "backgroundColor": "#9b6ec7", "primary": false, "selected": false, "accessRole": "reader"}]}' > "$C/calendarlist.json"
printf '%s\n' '{"updated": "2026-12-19T14:50:00+01:00", "from": "2026-12-12", "to": "2027-02-17", "etags": {}, "events": []}' > "$C/events.json"
chmod 600 "$HOME/.config/dynamic-island/plugins.json" "$S/client.json" "$S/token.json" "$S/calendars.json" "$C/calendarlist.json" "$C/events.json"
SH
)
      ;;
    auth)
      # Token als ungültig markiert, Kalender-Cache vorhanden:
      # „Anmeldung abgelaufen“ mit „Neu anmelden“ und letztem Kalenderstand.
      pre=$(cat <<'SH'
umask 077
rm -rf "$HOME/.local/state/dynamic-island/plugins/google-calendar" "$HOME/.cache/dynamic-island/plugins/google-calendar"
mkdir -p "$HOME/.config/dynamic-island" "$HOME/.local/state/dynamic-island/plugins/google-calendar" "$HOME/.cache/dynamic-island/plugins/google-calendar"
chmod 700 "$HOME/.config/dynamic-island" "$HOME/.local/state/dynamic-island/plugins/google-calendar" "$HOME/.cache/dynamic-island/plugins/google-calendar"
printf '%s\n' '{"format": 1, "enabled": {"google-calendar": true}, "settings": {}}' > "$HOME/.config/dynamic-island/plugins.json"
S="$HOME/.local/state/dynamic-island/plugins/google-calendar"
C="$HOME/.cache/dynamic-island/plugins/google-calendar"
printf '%s\n' '{"installed": {"client_id": "x", "client_secret": "y"}}' > "$S/client.json"
printf '%s\n' '{"refresh_token": "r", "account": "m.beispiel@gmail.com", "invalid": true}' > "$S/token.json"
printf '%s\n' '{"shown": {"privat@example.com": true, "familie@example.com": true, "uni@example.com": true, "timeboxing@example.com": true, "feiertage@example.com": false}}' > "$S/calendars.json"
printf '%s\n' '{"fetched": 0, "items": [{"id": "privat@example.com", "summary": "Privat", "backgroundColor": "#8796c2", "primary": true, "selected": true, "accessRole": "owner"}, {"id": "familie@example.com", "summary": "Familie", "backgroundColor": "#c7a64d", "primary": false, "selected": true, "accessRole": "owner"}, {"id": "uni@example.com", "summary": "Uni", "backgroundColor": "#55b98a", "primary": false, "selected": true, "accessRole": "writer"}, {"id": "timeboxing@example.com", "summary": "Timeboxing", "backgroundColor": "#d98a7a", "primary": false, "selected": true, "accessRole": "owner"}, {"id": "feiertage@example.com", "summary": "Feiertage in Deutschland", "backgroundColor": "#9b6ec7", "primary": false, "selected": false, "accessRole": "reader"}]}' > "$C/calendarlist.json"
chmod 600 "$HOME/.config/dynamic-island/plugins.json" "$S/client.json" "$S/token.json" "$S/calendars.json" "$C/calendarlist.json"
SH
)
      ;;
  esac
  PRE="$pre" OUT="$out" DELAY=9000 LOG=15 \
    docs/settings-shot/shot.sh @page:google-calendar/calendar \
    "settings-kalender-$state.png" 1400 900
}

render_settings setup
render_settings signedout
render_settings offline
render_settings auth
```

Alle Bilder enthalten nur Attrappen-Daten: Termine aus
`docs/notch-shot/FakeCalendar.qml`, Konto `m.beispiel@gmail.com` und
Kalendernamen aus dem `PRE` oben. Keine echten Zugangsdaten,
Kalender-Kennungen oder Termine.
