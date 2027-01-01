pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Einstellungen der Shell, als Datei neben der CLI-Konfiguration:
//
//     ~/.config/dynamic-island/shell.json
//
// Nur Bordmittel: FileView +
// JsonAdapter (dasselbe Gespann wie in LauncherFavorites.qml). Die Defaults
// stehen unten im Adapter – fehlt ein Schluessel in der Datei, gilt der
// Default, und die Datei wird beim ersten Start angelegt.
//
// Geaendert wird ueber die Einstellungs-Ansicht (`>einstellungen` im
// Launcher), die nach jeder Aenderung `save()` ruft. Wer lieber tippt, kann
// die Datei auch von Hand bearbeiten – `watchChanges` liest sie sofort neu.
//
// Benutzung:  import qs.modules.services.config
Singleton {
    id: root

    readonly property string path: Quickshell.env("HOME") + "/.config/dynamic-island/shell.json"

    readonly property alias bar: adapter.bar
    readonly property alias notifications: adapter.notifications
    readonly property alias appearance: adapter.appearance
    readonly property alias vpn: adapter.vpn
    readonly property alias notch: adapter.notch
    readonly property alias quick: adapter.quick
    readonly property alias osd: adapter.osd
    readonly property alias wallpaper: adapter.wallpaper
    readonly property alias media: adapter.media
    readonly property alias lock: adapter.lock
    readonly property alias idle: adapter.idle
    readonly property alias sounds: adapter.sounds
    readonly property alias bluetooth: adapter.bluetooth
    readonly property alias battery: adapter.battery
    readonly property alias system: adapter.system
    readonly property alias login: adapter.login
    readonly property alias launcher: adapter.launcher
    readonly property alias screenshot: adapter.screenshot
    // Nur Anker-Gruppen der Editoren – ohne Alias fiele set()/get() durch
    readonly property alias network: adapter.network
    readonly property alias keybinds: adapter.keybinds
    readonly property alias monitors: adapter.monitors
    readonly property alias account: adapter.account
    readonly property alias users: adapter.users

    // Leer = alles gut. Sonst die Fehlermeldung zu shell.json (kaputtes JSON,
    // keine Leserechte). Solange gesetzt, schreibt save() nichts: sonst
    // ersetzten die Vorgaben plus die eine Aenderung die ganze Datei
    property string fileError: ""
    // Erst nach dem ersten Lesen (oder "Datei fehlt") schreiben: das
    // loaded-Signal kommt nachgereicht, bis dahin weiss save() nicht, ob die
    // Datei kaputt ist
    property bool fileLoaded: false

    // Schrift fuer alle Texte der Shell (Icons behalten Material Symbols)
    readonly property string font: adapter.appearance.font
    // Grosse Ziffern (Desktop-Widgets): Inter hat dafuer einen eigenen Schnitt
    readonly property string displayFont: font === "Inter" && Qt.fontFamilies().includes("Inter Display") ? "Inter Display" : font

    // Klartext zu den Schluesseln. Steht hier neben den Vorgaben, damit eine
    // neue Einstellung an einer einzigen Stelle entsteht: Default eintragen,
    // Beschriftung dazu – im Menue erscheint sie von selbst.
    //
    // Felder:  title, desc        Beschriftung
    //          options: [...]     feste Auswahl (Chips) fuer Strings
    //          source             Auswahl samt Namen live statt `options`:
    //                             "batteries" (UPower-Akkus), "bootSplash"
    //                             (Wert und Setzen ueber services/system/BootSplash.qml,
    //                             `splash` nennt den Schluessel dort),
    //                             "loginStyles" (services/system/LoginScreen.qml), "screens"
    //          labels: {...}      Anzeigenamen der Optionen (sonst I18n.tr(Wert))
    //          min, max, step     Zahl mit Schieberegler; `unit` haengt hinten dran
    //          zero               Wort, das der Regler bei 0 statt "0 <unit>"
    //                             zeigt ("Nie", "Aus"); 0 braucht dann keine
    //                             Erklaerung im Untertitel
    //          requires           Zeile nur aktiv, wenn erfuellt: "bar.battery"
    //                             (Wahrheitswert) oder { "wallpaper.random": "timer" }
    //          hidden             nicht im Menue (wird anderswo bedient)
    //          page               auf einer anderen Seite zeigen ("battery"),
    //                             gespeichert wird weiter unter dem eigenen Schluessel
    //          group              Karte innerhalb der Gruppe ("Workspaces", "Akku" …);
    //                             ohne Angabe teilen sich die Zeilen eine Karte ohne Titel
    readonly property var meta: ({
        // Anzahl der Workspaces in der Notch (NotchWorkspaces.qml)
        "bar.workspaceCount": {
            group: "Workspaces",
            title: "Workspaces je Monitor",
            min: 1, max: 10, step: 1
        },
        // Akku-Zeilen stehen auf der Seite "Akku" (meta.page), gespeichert
        // bleiben sie unter bar/notch
        "bar.battery": { title: "Akkuanzeige", group: "Anzeige", page: "battery" },
        // Auswahl kommt live aus UPower (source "batteries", siehe SettingsCard)
        "bar.batteryDevice": {
            title: "Akku von", group: "Anzeige", page: "battery", source: "batteries", requires: "bar.battery",
            desc: "Automatisch = Systemakku, sonst der schwächste Geräte-Akku"
        },
        // Was die Notch zeigt. Titel ohne "in der Notch":
        // die Seite heisst schon so
        "notch.clock": { title: "Uhr", group: "Eingeklappt" },
        "notch.workspaces": { title: "Workspaces", group: "Eingeklappt" },
        "notch.date": { title: "Datum", group: "Eingeklappt" },
        "notch.reminder": { title: "Erinnerung", group: "Eingeklappt" },
        "notch.media": { title: "Cover", group: "Eingeklappt" },
        "notch.visualizer": { title: "Visualiser", group: "Eingeklappt" },
        "notch.messages": { title: "Nachrichten-Zähler", group: "Eingeklappt" },
        "notch.record": { title: "Aufnahme-Punkt", group: "Eingeklappt" },
        // Aufgeklappte Uebersicht (Hover-Karte)
        "notch.hoverOpen": { title: "Beim Hovern aufklappen", group: "Aufgeklappt", desc: "Sonst per Klick" },
        "notch.calendar": { title: "Kalender", group: "Aufgeklappt" },
        "notch.events": { title: "Termine", group: "Aufgeklappt" },
        "notch.nowPlaying": { title: "Jetzt läuft", group: "Aufgeklappt" },
        "notch.stats": { title: "Systemwerte", group: "Aufgeklappt" },
        "notch.batteries": { title: "Geräte-Akkus", group: "Aufgeklappt" },
        "notch.bell": { title: "Glocke", group: "Aufgeklappt" },
        // Seiten zum Blaettern (LauncherState.views): Schalter fuer die ganze
        // Karte, › oeffnet ihre Unterseite (meta.sub, Titel in
        // SettingsCard.pageTitles) mit den einzelnen Teilen.
        // Eine Seite ohne sichtbaren Teil faellt aus dem Blaettern
        "notch.pageMedia": { title: "Medien", group: "Seiten", sub: "notch-media" },
        "notch.pageControl": { title: "Steuerung", group: "Seiten", sub: "notch-control" },
        "notch.pageNotifications": { title: "Benachrichtigungen", group: "Seiten", sub: "notch-notifications" },
        "notch.pageSystem": { title: "System", group: "Seiten", sub: "notch-system" },
        // Nur mit angemeldetem Kalender in der Reihe (LauncherState.views)
        "notch.pageCalendar": { title: "Kalender", group: "Seiten" },
        "notch.mediaSources": { title: "Quellenwahl", group: "Anzeigen", page: "notch-media", requires: { "notch.pageMedia": true } },
        "notch.mediaCover": { title: "Cover", group: "Anzeigen", page: "notch-media", requires: { "notch.pageMedia": true } },
        "notch.mediaRing": { title: "Visualiser-Ring", group: "Anzeigen", page: "notch-media", requires: { "notch.pageMedia": true, "notch.mediaCover": true } },
        "notch.mediaTitle": { title: "Titel", group: "Anzeigen", page: "notch-media", requires: { "notch.pageMedia": true } },
        "notch.mediaProgress": { title: "Fortschritt", group: "Anzeigen", page: "notch-media", requires: { "notch.pageMedia": true } },
        "notch.mediaControls": { title: "Bedienknöpfe", group: "Anzeigen", page: "notch-media", requires: { "notch.pageMedia": true } },
        "notch.mediaQueue": { title: "Warteschlange", group: "Anzeigen", page: "notch-media", requires: { "notch.pageMedia": true } },
        "notch.controlTray": { title: "Tray-Symbole", group: "Anzeigen", page: "notch-control", requires: { "notch.pageControl": true } },
        "notch.notifTools": { title: "Werkzeugleiste", desc: "Nicht stören, Alle löschen", group: "Anzeigen", page: "notch-notifications", requires: { "notch.pageNotifications": true } },
        "notch.sysCpu": { title: "CPU", group: "Anzeigen", page: "notch-system", requires: { "notch.pageSystem": true } },
        "notch.sysGpu": { title: "GPU", group: "Anzeigen", page: "notch-system", requires: { "notch.pageSystem": true } },
        "notch.sysVram": { title: "VRAM", group: "Anzeigen", page: "notch-system", requires: { "notch.pageSystem": true } },
        "notch.sysRam": { title: "RAM", group: "Anzeigen", page: "notch-system", requires: { "notch.pageSystem": true } },
        "notch.sysDisk": { title: "Platte", group: "Anzeigen", page: "notch-system", requires: { "notch.pageSystem": true } },
        "notch.sysTemps": { title: "Weitere Temperaturen", group: "Anzeigen", page: "notch-system", requires: { "notch.pageSystem": true } },
        "notch.sysThrottle": { title: "Drosselungs-Hinweis", group: "Anzeigen", page: "notch-system", requires: { "notch.pageSystem": true } },
        // Akku in der eingeklappten Notch: Batterie neben der Uhr oder Ring
        // innen am Rand mit Batterie unten in der Mitte (NotchBatteryRing)
        "notch.batteryStyle": {
            group: "Anzeige",
            page: "battery",
            title: "Akkuanzeige in der Notch",
            options: ["symbol", "ring"],
            labels: { "symbol": "Symbol neben der Uhr", "ring": "Ring mit Symbol unten" }
        },
        // Wer in der eingeklappten Notch weicht, wenn Musik laeuft und ein
        // Akku angezeigt wird (Notch.batteryWins) – nur beim Symbol, der
        // Ring kostet keinen Platz
        "notch.batteryPriority": {
            group: "Anzeige",
            page: "battery",
            title: "Akku oder Visualiser",
            options: ["system", "akku", "visualiser"],
            labels: { "system": "Nur Systemakku vor Visualiser", "akku": "Akku vor Visualiser", "visualiser": "Visualiser vor Akku" }
        },
        // Stil-Varianten der Notch-Anzeigen. `preview` zeigt im Menue statt
        // Text-Chips eine kleine Vorschau der Variante (SettingsRow -> StylePreview)
        "notch.clockStyle": {
            group: "Stile",
            title: "Uhr-Stil",
            options: ["digital", "split", "analog"], preview: "clock",
            requires: "notch.clock"
        },
        "notch.workspaceStyle": {
            group: "Stile",
            title: "Workspace-Stil",
            options: ["staebchen", "punkte", "zahlen"], preview: "workspaces",
            labels: { "staebchen": "Stäbchen" },
            requires: "notch.workspaces"
        },
        "notch.visualizerStyle": {
            group: "Stile",
            title: "Visualiser-Stil",
            options: ["spiegel", "saeulen", "punkte", "welle"], preview: "visualizer",
            labels: { "saeulen": "Säulen" },
            requires: "notch.visualizer"
        },
        // Medienansicht (MediaPanel)
        "media.cover": {
            group: "Darstellung", page: "notch-media",
            title: "Cover-Stil",
            options: ["rund", "vinyl"]
        },
        "media.lyrics": {
            group: "Darstellung", page: "notch-media",
            title: "Songtexte", desc: "Spotify-Extension, sonst lrclib.net"
        },
        // Sperrbildschirm (modules/lock)
        // Was hinter dem Sperrbildschirm liegt. Das Desktop-Foto braucht er
        // ohnehin fuer den Uebergang, "wallpaper" blendet nur dahin ueber
        "lock.background": {
            group: "Bild",
            title: "Hintergrund",
            options: ["wallpaper", "desktop"]
        },
        "lock.blur": { title: "Wallpaper unscharf", group: "Bild" },
        // Sichtbarkeit von Uhr/Karte steht im Anordnungs-Editor (lock.layout
        // hidden); der alte Schalter gilt nur noch als Vorgabe dafuer
        "lock.media": { title: "Medien-Karte", hidden: true },
        "lock.notifications": { title: "Nachrichten-Zähler" },
        // "Passwort eingeben" unter der Notch (LockScreen.qml). Ohne Gruppe:
        // die Ueberschrift "Sperrbildschirm" steht schon ueber dem Abschnitt
        "lock.hint": { title: "Passwort-Hinweis" },
        "lock.layout": { title: "Anordnung", editor: "lock" },
        // Login-Screen (NixOS, services/system/LoginScreen.qml)
        "login.style": { title: "Stil", group: "Stil", source: "loginStyles", labels: { "streifen": "Streifen" } },
        "login.screens": { title: "Eigene Login-Screens", desc: "Ordner mit einer Login.qml, sieht beim Anmelden dein Passwort", group: "Stil", editor: "login" },
        "login.blur": { title: "Unschärfe", group: "Hintergrund", min: 0, max: 100, step: 5, unit: "%" },
        "login.dim": { title: "Abdunkeln", group: "Hintergrund", min: 0, max: 80, step: 5, unit: "%" },
        "login.accent": { title: "Akzentfarbe aus dem Wallpaper", group: "Hintergrund" },
        "login.size": { title: "Größe", group: "Anzeige", min: 60, max: 150, step: 5, unit: "%" },
        "login.clock": { title: "Uhr", group: "Anzeige" },
        "login.date": { title: "Datum", group: "Anzeige" },
        "login.session": { title: "Sitzungsauswahl", group: "Anzeige" },
        "login.power": { title: "Neu starten und Herunterfahren", group: "Anzeige" },
        "login.monitor": { title: "Anmeldung auf", group: "Bildschirme", source: "screens", labels: { "auto": "Automatisch" } },
        "login.others": { title: "Andere Monitore", group: "Bildschirme", options: ["wallpaper", "schwarz"] },
        // Inaktivitaet (services/idle), ersetzt hypridle
        "idle.enabled": { title: "Automatisch sperren", group: "Sperren" },
        "idle.lockMinutes": {
            group: "Sperren",
            title: "Sperren nach", min: 1, max: 60, step: 1, unit: "min", requires: "idle.enabled"
        },
        "idle.warnSeconds": {
            group: "Sperren",
            title: "Vorher abdunkeln", min: 0, max: 30, step: 1, unit: "s", requires: "idle.enabled"
        },
        "idle.screenOffMinutes": {
            group: "Energie",
            title: "Bildschirme aus nach", zero: "Nie", min: 0, max: 60, step: 1, unit: "min", requires: "idle.enabled"
        },
        "idle.suspendMinutes": {
            group: "Energie",
            title: "Ruhezustand nach", zero: "Nie", min: 0, max: 120, step: 5, unit: "min", requires: "idle.enabled"
        },
        "idle.media": { title: "Nicht bei laufender Musik", group: "Ausnahmen", requires: "idle.enabled" },
        "idle.fullscreen": { title: "Nicht bei Vollbild-Apps", group: "Ausnahmen", requires: "idle.enabled" },
        "idle.lockOnSleep": { title: "Vor dem Ruhezustand sperren", group: "Sperren" },
        // Netzwerk (NetworkEditor) und Bluetooth (BluetoothEditor, dort auch der
        // Adapter): `wifi` und `devices` sind nur die Anker der Editoren
        "network.wifi": { title: "Netzwerk", desc: "WLAN und LAN", editor: "network" },
        "bluetooth.devices": { title: "Geräte", editor: "bluetooth" },
        "bluetooth.adapter": { hidden: true },
        "bluetooth.autoConnect": { hidden: true },
        "bluetooth.notify": { title: "Verbinden und Trennen melden", group: "Meldungen", desc: "Nur was von allein passiert, nicht Klicks im Panel" },
        "bluetooth.lowBattery": { title: "Warnung bei schwachem Akku", group: "Meldungen", min: 0, max: 50, step: 5, unit: "%", zero: "Aus" },
        "bluetooth.scanSeconds": { title: "Suche endet nach", group: "Suche", min: 15, max: 300, step: 15, unit: "s" },
        // Kurze Systemklaenge (services/sounds)
        "sounds.enabled": { title: "Systemklänge" },
        "sounds.volume": { title: "Lautstärke", min: 10, max: 100, step: 5, unit: "%", requires: "sounds.enabled" },
        "sounds.notifications": { title: "Neue Nachricht", group: "Anlässe", requires: "sounds.enabled" },
        "sounds.screenshot": { title: "Screenshot", group: "Anlässe", requires: "sounds.enabled" },
        "sounds.power": { title: "Ladekabel", group: "Anlässe", requires: "sounds.enabled" },
        "sounds.lock": { title: "Sperren und Entsperren", group: "Anlässe", requires: "sounds.enabled" },
        "sounds.bluetooth": { title: "Bluetooth verbunden/getrennt", group: "Anlässe", requires: "sounds.enabled" },
        "sounds.library": { title: "Eigene Klänge", group: "Eigene Klänge", editor: "sounds" },
        // Seite System (SystemEditor): Rechnerdaten, Auslastung und Updates
        // aus services/system/SystemInfo.qml – `info` ist nur der Anker
        "system.info": { title: "System", desc: "Shell-Version, Updates und Rechner", editor: "system" },
        // Konto (AccountEditor): Profilbild, Name, Passwort ueber AccountsService
        "account.profile": { title: "Konto", editor: "account" },
        // Andere Konten (UsersEditor und seine Unterseiten)
        "users.list": { title: "Nutzer", editor: "users" },
        "users.add": { title: "Nutzer hinzufügen", editor: "useradd", page: "users-add" },
        "users.edit": { title: "Nutzer bearbeiten", editor: "useredit", page: "users-edit" },
        "system.updateCheckHours": {
            title: "Im Hintergrund nach Shell-Updates suchen alle", group: "Update-Suche",
            min: 0, max: 24, step: 1, unit: "h", zero: "Nie"
        },
        "battery.history": { title: "Akkuverlauf", editor: "battery" },
        // Tastenkuerzel (KeybindsEditor): Daten in keybinds.json, siehe
        // services/hypr/Keybinds.qml – hier nur der Anker der Seite
        "keybinds.editor": { title: "Tastenkürzel", editor: "keybinds" },
        // Monitore (MonitorsEditor): Regeln in monitors.json/.lua, siehe
        // services/hypr/Monitors.qml – hier nur der Anker der Seite
        "monitors.editor": { title: "Monitore", editor: "monitors" },
        "battery.warnLow": { title: "Warnung bei schwachem Akku", group: "Meldungen", min: 0, max: 50, step: 5, unit: "%", zero: "Aus" },
        "battery.warnCritical": { title: "Warnung bei fast leerem Akku", group: "Meldungen", min: 0, max: 20, step: 1, unit: "%", zero: "Aus" },
        "battery.notifyFull": { title: "Meldung bei vollem Akku", group: "Meldungen" },
        "battery.kdeconnect": { title: "Handy über KDE Connect", group: "Quellen" },
        "battery.novabase": { title: "Headset über novabase", group: "Quellen" },
        // Schaltet das Medien-Menue selbst (MediaPanel)
        "media.queueOpen": {
            group: "Darstellung", page: "notch-media",
            title: "Warteschlange offen", desc: "Die ganze Spotify-Warteschlange zeigen statt nur vorigem und nächstem Titel",
            hidden: true
        },
        // Schaltet die Benachrichtigungs-Seite der Notch (Notifications.qml)
        "notifications.dnd": { title: "Nicht stören", hidden: true },
        // Anbieter-Register (VpnEditor): eingebaute plus eigene aus vpn.custom
        "vpn.provider": {
            title: "VPN-Anbieter",
            desc: "Eingebaute Anbieter oder eigene Befehle",
            editor: "vpn"
        },
        "vpn.custom": { hidden: true },
        // Sprache der Oberflaeche (I18n.qml). `labels` zeigt statt des Werts
        // einen Namen – Sprachnamen stehen immer in ihrer eigenen Sprache
        "appearance.language": {
            page: "region",
            title: "Sprache",
            options: ["en", "de"],
            labels: { "en": "English", "de": "Deutsch" }
        },
        // `options` macht aus der Zeile eine Auswahl. Nicht installierte
        // Schriften blendet das Menue aus.
        "appearance.font": {
            group: "Oberfläche",
            title: "Schriftart",
            options: ["Rubik", "Inter", "SF Pro", "SF Pro Rounded", "Adwaita Sans", "Open Sans", "Fira Sans", "Noto Sans", "Cantarell"]
        },
        // Nachschwingen der Pillen beim Aufklappen (siehe Appearance.qml)
        "appearance.bounce": {
            group: "Bewegung",
            title: "Nachschwingen",
            options: ["aus", "leicht", "mittel", "stark"]
        },
        "appearance.speed": {
            group: "Bewegung",
            title: "Animationstempo",
            min: 0.5, max: 2, step: 0.1, unit: "x"
        },
        // Deckkraft der Karten und Pillen (Surface.qml); die Notch bleibt schwarz
        "appearance.transparency": {
            group: "Oberfläche",
            title: "Transparenz",
            min: 0, max: 60, step: 5, unit: "%"
        },
        "appearance.radius": {
            group: "Oberfläche",
            title: "Eckenrundung",
            min: 8, max: 28, step: 1, unit: "px"
        },
        "appearance.shadow": { title: "Schatten", group: "Oberfläche" },
        "appearance.clock": { title: "Uhrzeit", page: "region", options: ["24h", "12h"], labels: { "24h": "24 Stunden", "12h": "12 Stunden" } },
        "appearance.bootSplash": {
            group: "Start und Ausschalten",
            title: "Animation beim Hochfahren",
            desc: "Gilt ab dem nächsten Start, fragt nach dem Passwort",
            source: "bootSplash",
            splash: "bootSplash",
            labels: { "netz": "Netz", "welle": "Welle", "orbit": "Orbit", "fortschritt": "Fortschritt" }
        },
        "appearance.exitSplash": {
            group: "Start und Ausschalten",
            title: "Animation beim Ausschalten",
            desc: "Fragt nach dem Passwort",
            source: "bootSplash",
            splash: "exitSplash",
            labels: { "punkte": "Punkte", "staub": "Staub", "roehre": "Röhre", "einklappen": "Einklappen", "sog": "Sog" }
        },
        "appearance.rebootSplash": {
            group: "Start und Ausschalten",
            title: "Animation beim Neustart",
            desc: "Fragt nach dem Passwort",
            source: "bootSplash",
            splash: "rebootSplash",
            labels: { "kreisel": "Kreisel", "neuaufbau": "Neuaufbau", "netzwelle": "Netzwelle" }
        },
        // Kopf der Seite Aussehen (modules/settings/wallpaper/WallpaperHero.qml):
        // das gesetzte Bild gross, Knoepfe Wallpaper/Farben – nur Anker
        "wallpaper.hero": { title: "Wallpaper", editor: "wallpaperhero" },
        // Uebergang beim Wallpaperwechsel (modules/window/WallpaperStage.qml)
        "wallpaper.transition": {
            group: "Wechsel",
            title: "Übergang",
            options: ["blende", "wischen", "schieben", "kreis", "zoom", "aus", "zufall"]
        },
        "wallpaper.duration": {
            group: "Wechsel",
            title: "Dauer",
            min: 200, max: 2000, step: 100, unit: "ms"
        },
        // Zufallsmodus (Wallpapers.qml): "start" wuerfelt einmal je Login,
        // "timer" zusaetzlich alle randomMinutes
        "wallpaper.random": {
            group: "Zufall",
            title: "Zufallsmodus",
            desc: "Start: bei jedem Login ein zufälliges Wallpaper. Timer: dazu regelmäßig ein neues",
            options: ["aus", "start", "timer"]
        },
        "wallpaper.randomMinutes": {
            group: "Zufall",
            title: "Wechsel alle",
            desc: "Wartet bei Vollbild oder Game-Mode",
            min: 5, max: 240, step: 5, unit: "min", requires: { "wallpaper.random": "timer" }
        },
        "wallpaper.randomScope": {
            group: "Zufall",
            title: "Zufall aus",
            desc: "Ordner: nur der Ordner des aktuellen Bilds",
            options: ["alle", "ordner"]
        },
        // `editor` statt Bedienelement: das Menue laedt dafuer einen eigenen
        // Editor (z. B. modules/settings/QuickTilesEditor.qml)
        // Regler am rechten Rand (modules/osd)
        "osd.enabled": { title: "Regler am rechten Rand" },
        "osd.hover": { title: "Beim Hovern zeigen", requires: "osd.enabled" },
        "osd.brightness": { title: "Helligkeitsregler", requires: "osd.enabled" },
        "osd.hideDelay": {
            title: "Einblenddauer",
            min: 1, max: 10, step: 1, unit: "s", requires: "osd.enabled"
        },
        "quick.columns": {
            title: "Raster",
            min: 2, max: 6, step: 1
        },
        "quick.rows": {
            title: "Aufbau der Karte",
            editor: "quick"
        },
        // Ton-Ansicht der Steuerung: Abschnitt "Apps" (AudioPanel.qml)
        "quick.appVolumes": { title: "App-Lautstärken", desc: "In der Ton-Ansicht", group: "Anzeigen" },
        // Launcher (modules/launcher): Abschnitt auf der Seite Notch
        "launcher.favoritesFilter": { title: "Favoritenfilter", desc: "Stern in der Suchzeile" },
        "launcher.descriptions": { title: "App-Beschreibungen" },
        // Knoepfe "Text erkennen" und "QR-Code" der Screenshot-Leiste (ShotToolbar.qml)
        "screenshot.extraTools": { title: "Text erkennen und QR-Code", desc: "Knöpfe in der Screenshot-Leiste" },
        // Stand der Datei fuer die Migration (siehe migrate())
        "system.configVersion": { hidden: true }
    })

    // Reihenfolge und Symbole der Gruppen im Menue (Material-Symbols-Namen).
    // Gruppen, die hier fehlen, haengt das Menue hinten an.
    readonly property var sectionOrder: ["bar", "battery", "quick", "network", "bluetooth", "osd", "notch", "media", "launcher", "screenshot", "lock", "login", "idle", "sounds", "keybinds", "monitors", "system", "account", "users", "appearance", "wallpaper", "notifications", "vpn"]
    readonly property var sectionIcons: ({
        "bar": "space_dashboard",
        "battery": "battery_horiz_075",
        "quick": "dashboard_customize",
        "network": "wifi",
        "bluetooth": "bluetooth",
        "osd": "volume_up",
        "notch": "web_asset",
        "media": "music_note",
        "launcher": "search",
        "screenshot": "screenshot_region",
        "lock": "lock",
        "login": "login",
        "idle": "bedtime",
        "sounds": "notifications_active",
        "keybinds": "keyboard",
        "monitors": "desktop_windows",
        "system": "monitoring",
        "appearance": "palette",
        "wallpaper": "wallpaper_slideshow",
        "notifications": "notifications",
        "vpn": "vpn_key",
        "account": "account_circle",
        "users": "group"
    })

    readonly property var sectionMeta: ({
        "bar": "Leiste",
        "battery": "Akku",
        "quick": "Schnelleinstellungen",
        "network": "Netzwerk",
        "bluetooth": "Bluetooth",
        "osd": "Regler am Rand",
        "notifications": "Benachrichtigungen",
        "vpn": "VPN",
        "appearance": "Darstellung",
        "wallpaper": "Wallpaper",
        "notch": "Notch",
        "media": "Medien",
        "launcher": "Launcher",
        "screenshot": "Screenshot",
        "lock": "Sperrbildschirm",
        "idle": "Inaktivität",
        "sounds": "Klänge",
        "keybinds": "Tastenkürzel",
        "monitors": "Monitore",
        "system": "System",
        "account": "Konto",
        "users": "Nutzer"
    })

    // Die Datei als einfaches Objekt – daraus baut das Einstellungs-Fenster
    // seine Liste, ohne dass dort jeder Schluessel einzeln stehen muss.
    // Neue Schluessel im Adapter tauchen dadurch von selbst im Menue auf.
    property var raw: ({})

    // Die Vorgaben aus dem Adapter, eingesammelt bevor die Datei geladen ist
    // (FileView laedt asynchron, onCompleted des Adapters kommt vorher).
    // Damit kann das Menue "geaendert" markieren und zuruecksetzen.
    property var defaults: ({})

    function snapshot(adapterObj: var): var {
        const out = {};
        for (const section in adapterObj) {
            const group = adapterObj[section];
            if (section === "objectName" || typeof group !== "object" || group === null)
                continue;
            out[section] = {};
            for (const key in group) {
                const v = group[key];
                if (key === "objectName" || typeof v === "function")
                    continue;
                // Listen (list<string>) kopieren, einfache JS-Objekte (var,
                // z. B. lock.layout) tief kopieren, QObjects ueberspringen
                if (typeof v === "object" && v !== null) {
                    if (v.length !== undefined)
                        out[section][key] = Array.prototype.slice.call(v);
                    else if (typeof v.objectName !== "string")
                        out[section][key] = JSON.parse(JSON.stringify(v));
                    continue;
                }
                out[section][key] = v;
            }
        }
        return out;
    }

    function isDefault(section: string, key: string): bool {
        const d = root.defaults[section]?.[key];
        if (d === undefined)
            return true;
        const v = root.raw[section]?.[key];
        // Listen inhaltlich vergleichen
        return typeof d === "object" ? JSON.stringify(d) === JSON.stringify(v) : d === v;
    }

    function reset(section: string, key: string): void {
        const d = root.defaults[section]?.[key];
        if (d !== undefined)
            root.set(section, key, typeof d === "object" && d !== null ? JSON.parse(JSON.stringify(d)) : d);
    }

    // Was der Nutzer angelegt hat, keine Einstellung: "Alles zuruecksetzen"
    // laesst das stehen (eigene VPN-Anbieter samt Befehlen, Liste der
    // automatisch verbundenen Bluetooth-Geraete, Widgets/Anordnung des
    // Sperrbildschirms). Die Kachel-Anordnung (quick.rows) geht mit zurueck.
    readonly property var userData: ["vpn.custom", "bluetooth.autoConnect", "lock.layout"]

    function resetAll(): void {
        const next = {};
        for (const section in root.defaults) {
            const target = root[section];
            if (!target)
                continue;
            next[section] = Object.assign({}, root.raw[section] ?? {});
            for (const key in root.defaults[section]) {
                if (root.userData.includes(`${section}.${key}`))
                    continue;
                // Kopie: sonst teilten sich Adapter und `defaults` ein Objekt
                const d = root.defaults[section][key];
                target[key] = typeof d === "object" && d !== null ? JSON.parse(JSON.stringify(d)) : d;
                next[section][key] = root.defaults[section][key];
            }
        }
        root.raw = Object.assign({}, root.raw, next);
        root.save();
    }

    // Ist die Voraussetzung einer Einstellung (meta.requires) erfuellt?
    function satisfied(req: var): bool {
        if (!req)
            return true;
        if (typeof req === "string") {
            const [s, k] = req.split(".");
            return !!root.get(s, k);
        }
        for (const id in req) {
            const [s, k] = id.split(".");
            if (root.get(s, k) !== req[id])
                return false;
        }
        return true;
    }

    function save(): void {
        saveDelay.stop();
        if (!root.fileLoaded || root.fileError !== "") {
            console.warn(`Config: ${root.path} nicht geschrieben – Datei ist nicht lesbar (${root.fileError || "noch nicht geladen"}). Erst die Datei reparieren.`);
            return;
        }
        saveGuard.restart();
        file.writeAdapter();
    }

    // Nach dem eigenen Schreiben meldet der Watcher kurz noch den alten
    // Dateistand (siehe QuickLayout.qml) – der wuerde Adapter und `raw` kurz
    // zurueckdrehen. Waehrend der Sperre nur merken und danach einmal lesen:
    // dann steht der neue Stand (oder eine echte Fremdaenderung) in der Datei.
    property bool reloadPending: false

    Timer {
        id: saveGuard

        interval: 400
        onTriggered: {
            if (root.reloadPending) {
                root.reloadPending = false;
                file.reload();
            }
        }
    }

    // Schieberegler rufen set() bei jedem Rasterschritt – sofort schreiben
    // hiesse: Datei schreiben, Watcher, JSON neu parsen, alles neu binden,
    // dutzendfach pro Sekunde. Der Adapter und `raw` haben den Wert schon,
    // auf die Platte geht er gesammelt.
    Timer {
        id: saveDelay

        interval: 300
        onTriggered: root.save()
    }

    Component.onDestruction: if (saveDelay.running && root.fileLoaded && root.fileError === "") file.writeAdapter()

    // Schluessel sortiert serialisieren: die Datei kommt alphabetisch zurueck,
    // `raw` in Einfuege-Reihenfolge – fuer den Vergleich in reread()
    function canonical(v: var): string {
        if (Array.isArray(v))
            return "[" + v.map(x => root.canonical(x)).join(",") + "]";
        if (typeof v === "object" && v !== null)
            return "{" + Object.keys(v).sort().map(k => JSON.stringify(k) + ":" + root.canonical(v[k])).join(",") + "}";
        return JSON.stringify(v);
    }

    // Wert setzen, ohne den Namen fest zu verdrahten
    function set(section: string, key: string, value: var): void {
        const target = root[section];
        if (!target || typeof target !== "object") {
            console.warn(`Config.set: unbekannte Gruppe "${section}" (${section}.${key}) – nichts gespeichert`);
            return;
        }
        target[key] = value;

        // FileView writes asynchronously. Reflect the new value immediately
        // instead of reading the still-old file back into the settings model.
        const next = Object.assign({}, root.raw);
        next[section] = Object.assign({}, next[section] ?? {});
        next[section][key] = value;
        root.raw = next;

        // Zahlen kommen von Schiebereglern (viele Schritte pro Sekunde) –
        // gesammelt schreiben. Alles andere sofort: QuickLayout rechnet mit
        // seinem 400-ms-Schutz ab dem Aufruf.
        if (typeof value === "number")
            saveDelay.restart();
        else
            root.save();
    }

    function get(section: string, key: string): var {
        return root[section]?.[key];
    }

    // Einmal pro Start schreiben wir die Datei zurueck – aber nur, wenn ihr
    // Schluessel fehlen. Der Adapter hat dann schon alles aus ihr gelesen,
    // ergaenzt aber fehlende Schluessel mit ihren Vorgaben – so taucht eine
    // neu dazugekommene Einstellung im Menue auf, das sich ja aus der Datei
    // baut. Ohne fehlende Schluessel waere das Schreiben nur ein zweiter
    // Ladedurchlauf (Watcher -> reread -> alles neu). Das Flag verhindert die
    // Schleife Schreiben -> Dateiwaechter -> Schreiben.
    property bool normalised: false

    // ---- Migration ----
    // Stand der Datei (system.configVersion). Aendert sich eine Vorgabe so,
    // dass bestehende Dateien mit umgestellt werden sollen: Version hier und
    // im Adapter hochzaehlen und in migrate() einen `if (from < n)`-Block
    // anhaengen. Dateien ohne den Schluessel stammen von vor Version 2.
    readonly property int configVersion: 2
    // Je Start hoechstens ein Versuch – wie `normalised` gegen die Schleife
    // Schreiben -> Dateiwaechter -> Lesen
    property bool migrationChecked: false

    // Vorgabe von quick.rows vor Version 2 (mit Mikrofon-Regler)
    readonly property var quickRowsV1: ["wifi:2,bluetooth:2", "vpn:2,nosleep:2", "gamemode:2,settings:2", "record:4", "volume:4", "mic:4", "brightness:4"]

    // Stellt eine aeltere Datei einmalig um. `parsed` ist ihr Inhalt; er wird
    // mit angepasst, damit `raw` (und damit das Einstellungs-Fenster) sofort
    // stimmt und nicht erst nach dem Echo des Schreibens.
    function migrate(parsed: var, from: int): void {
        const put = (section, key, value) => {
            adapter[section][key] = value;
            parsed[section] = Object.assign({}, parsed[section] ?? {});
            parsed[section][key] = value;
        };
        if (from < 2) {
            // Systemwerte der Uebersicht und Regler beim Hovern: neue
            // Vorgabe aus, fuer alle einmal umgestellt
            put("notch", "stats", false);
            put("osd", "hover", false);
            // Mikrofon-Regler aus dem Raster – nur, wer es nie angepasst hat
            const rows = parsed.quick?.rows;
            if (Array.isArray(rows) && JSON.stringify(rows) === JSON.stringify(root.quickRowsV1))
                put("quick", "rows", root.quickRowsV1.filter(r => r !== "mic:4"));
            // Insel-Layout, Pillen und Akku-Ring gibt es nicht mehr. Der Adapter
            // kennt die Schluessel nicht, beim Schreiben fallen sie von selbst
            // weg; hier nur, damit `raw` sie bis dahin nicht als Zeilen anbietet
            const gone = { appearance: ["layout"], bar: ["batteryPulse", "workspaces", "stats", "tray", "settings", "media", "notifications"], notifications: ["peekSeconds"] };
            for (const section in gone) {
                if (typeof parsed[section] !== "object" || parsed[section] === null)
                    continue;
                parsed[section] = Object.assign({}, parsed[section]);
                for (const key of gone[section])
                    delete parsed[section][key];
            }
        }
        put("system", "configVersion", root.configVersion);
        console.info(`Config: ${root.path} von Version ${from} auf ${root.configVersion} umgestellt`);
    }

    function missingKeys(): bool {
        const full = root.snapshot(adapter);
        for (const section in full) {
            for (const key in full[section]) {
                if (root.raw[section]?.[key] === undefined)
                    return true;
            }
        }
        return false;
    }

    // Leere Datei (0 Bytes/nur Leerraum, z. B. Absturz mitten im Schreiben)
    // gilt wie "Datei fehlt": anlegen statt sperren. Vorher einmal kurz
    // nachsehen – ein Editor oder `>` kuerzt erst und schreibt dann.
    property int emptyTries: 0

    Timer {
        id: emptyRetry

        interval: 500
        onTriggered: file.reload()
    }

    function reread(): void {
        if (file.text().trim() === "") {
            if (root.emptyTries++ < 1) {
                emptyRetry.restart();
                return;
            }
            root.emptyTries = 0;
            console.warn(`Config: ${root.path} ist leer – wird neu angelegt`);
            root.fileError = "";
            root.fileLoaded = true;
            root.save();
            return;
        }
        root.emptyTries = 0;
        let parsed;
        try {
            parsed = JSON.parse(file.text());
            if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed))
                throw new Error("kein JSON-Objekt");
        } catch (e) {
            // Kaputt (oder halb geschrieben): nicht mit den Vorgaben
            // ueberschreiben. Schreiben sperren, bis ein Lesen wieder klappt
            // (naechstes Watcher-Signal, z. B. nach dem Reparieren von Hand)
            root.fileError = String(e?.message ?? e);
            console.warn(`Config: ${root.path} unlesbar (${root.fileError}) – Schreiben gesperrt, bis die Datei wieder gueltig ist`);
            return;
        }
        root.fileError = "";
        root.fileLoaded = true;

        // Aeltere Datei: einmal umstellen und schreiben (vor dem Normalisieren,
        // das Schreiben deckt fehlende Schluessel gleich mit ab)
        let migrated = false;
        if (!root.migrationChecked) {
            root.migrationChecked = true;
            const stored = Number(parsed.system?.configVersion ?? 1);
            const from = Number.isFinite(stored) ? Math.floor(stored) : 1;
            if (from < root.configVersion) {
                root.migrate(parsed, from);
                migrated = true;
            }
        }

        // Meist ist das nur das Echo des eigenen Schreibens: dann `raw` nicht
        // neu setzen, sonst baut z.B. das Einstellungs-Fenster jede Zeile neu
        if (root.canonical(parsed) !== root.canonical(root.raw))
            root.raw = parsed;

        if (migrated) {
            root.normalised = true;
            root.save();
        } else if (!root.normalised) {
            root.normalised = true;
            if (root.missingKeys())
                root.save();
        }
    }

    FileView {
        id: file

        path: root.path
        watchChanges: true
        // Synchron lesen (die Datei ist ~1 KB): sonst baut sich die ganze
        // Oberflaeche erst mit den Vorgaben auf (andere
        // Schrift, andere Kachel-Raster) und gleich danach noch einmal
        blockLoading: true
        onLoaded: root.reread()
        // Beim allerersten Start gibt es die Datei noch nicht – das ist kein
        // Fehler, den man melden muesste (angelegt wird sie unten)
        printErrors: false
        onFileChanged: {
            if (saveGuard.running)
                root.reloadPending = true;
            else
                reload();
        }
        // Beim ersten Start gibt es die Datei noch nicht – dann einmal anlegen.
        // Jeder andere Fehler (z. B. keine Leserechte) sperrt das Schreiben
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) {
                root.fileError = "";
                root.fileLoaded = true;
                root.save();
            } else {
                root.fileError = `FileViewError ${error}`;
                console.warn(`Config: ${root.path} nicht lesbar (${root.fileError}) – Schreiben gesperrt`);
            }
        }

        adapter: JsonAdapter {
            id: adapter

            Component.onCompleted: root.defaults = root.snapshot(adapter)

            // Was in der Leiste sichtbar ist. Die Notch selbst steht nicht zur
            // Wahl – ohne sie gaebe es weder Uhr noch Launcher.
            // Alles, was hier steht, erscheint automatisch im Menue
            property JsonObject notifications: JsonObject {
                property bool dnd: false
            }

            property JsonObject appearance: JsonObject {
                // "en" oder "de" (I18n.qml); install.sh setzt es beim Einrichten
                property string language: "en"
                property string font: "Rubik"
                property string bounce: "mittel"
                // Faktor auf Appearance.morphDuration (2 = doppelt so schnell)
                property real speed: 1.0
                property int radius: 20
                property bool shadow: true
                // 0 = deckend, 60 = stark durchscheinend (Prozent)
                property int transparency: 0
                property string clock: "24h"
                // nur Anker der Zeilen, die Werte kommen aus BootSplash.qml
                property string bootSplash: ""
                property string exitSplash: ""
                property string rebootSplash: ""
            }

            property JsonObject vpn: JsonObject {
                property string provider: "nordvpn"
                // Eigene Anbieter (services/vpn/Vpn.qml), je Eintrag
                // { id, name, icon, connect, disconnect, status, connectedRegex }
                property var custom: []
            }

            // Wallpaperwechsel: Animation und ihre Dauer in ms, dazu der
            // Zufallsmodus (aus | start | timer) samt Abstand und Auswahl
            property JsonObject wallpaper: JsonObject {
                // Nur Anker fuer den Kopf der Seite (WallpaperHero)
                property string hero: ""
                property string transition: "kreis"
                property int duration: 800
                property string random: "aus"
                property int randomMinutes: 30
                property string randomScope: "alle"
            }

            property JsonObject bar: JsonObject {
                property int workspaceCount: 5
                property bool battery: true
                // "auto", "system" oder das Modell eines Geraets (Power.target)
                property string batteryDevice: "auto"
            }

            // Was die Notch eingeklappt und aufgeklappt zeigt
            property JsonObject notch: JsonObject {
                property bool clock: true
                property bool workspaces: true
                property bool date: true
                // Countdown zum naechsten Termin statt des Datums (Kalender)
                property bool reminder: true
                property bool media: true
                property bool visualizer: true
                property bool record: true
                property bool hoverOpen: true
                property bool calendar: true
                // Termine unter dem Streifen (nur mit angemeldetem Kalender)
                property bool events: true
                property bool nowPlaying: true
                // Systemwerte der Uebersicht; seit configVersion 2 aus
                property bool stats: false
                property bool batteries: true
                property bool bell: true
                property bool pageMedia: true
                property bool pageControl: true
                property bool pageNotifications: true
                property bool pageSystem: true
                property bool pageCalendar: true
                property bool mediaSources: true
                property bool mediaCover: true
                property bool mediaRing: true
                property bool mediaTitle: true
                property bool mediaProgress: true
                property bool mediaControls: true
                property bool mediaQueue: true
                property bool controlTray: true
                property bool notifTools: true
                property bool sysCpu: true
                property bool sysGpu: true
                property bool sysVram: true
                property bool sysRam: true
                property bool sysDisk: true
                property bool sysTemps: true
                property bool sysThrottle: true
                // "symbol" | "ring"
                property string batteryStyle: "symbol"
                // "system" | "akku" | "visualiser"
                property string batteryPriority: "system"
                property bool messages: true
                property string clockStyle: "digital"
                property string workspaceStyle: "staebchen"
                property string visualizerStyle: "spiegel"
            }

            property JsonObject media: JsonObject {
                property string cover: "rund"
                property bool lyrics: true
                property bool queueOpen: false
            }

            // Sperrbildschirm (modules/lock)
            property JsonObject lock: JsonObject {
                // "wallpaper" | "desktop" (Foto des Desktops, LockScreen.qml)
                property string background: "wallpaper"
                property bool blur: true
                property bool media: true
                property bool notifications: true
                // "Passwort eingeben" unter der Notch
                property bool hint: false
                // Positionen von Uhr und Medien-Karte, leer = Standard
                // (modules/lock/LockLayout.qml)
                property var layout: ({})
            }

            // Login-Screen; login-screen-sync reicht den Abschnitt weiter
            property JsonObject login: JsonObject {
                property string style: "streifen"
                // nur Anker fuer den Editor (LoginEditor)
                property string screens: ""
                property int blur: 0
                property int dim: 0
                property bool accent: true
                property int size: 100
                property bool clock: true
                property bool date: true
                property bool session: true
                property bool power: true
                property string monitor: "auto"
                property string others: "wallpaper"
            }

            // Inaktivitaet (services/idle/Idle.qml), Zeiten in Minuten
            property JsonObject idle: JsonObject {
                property bool enabled: true
                property int lockMinutes: 3
                property int warnSeconds: 10
                property int screenOffMinutes: 4
                property int suspendMinutes: 0
                property bool media: true
                property bool fullscreen: true
                property bool lockOnSleep: true
            }

            // Seite "Netzwerk": nur Anker fuer den Editor (NetworkEditor)
            property JsonObject network: JsonObject {
                property string wifi: ""
            }

            // Bluetooth (services/bluetooth/BluetoothService.qml)
            property JsonObject bluetooth: JsonObject {
                // Nur Anker fuer den Editor (BluetoothEditor)
                property string devices: ""
                // adapterId ("hci1"), leer = automatisch
                property string adapter: ""
                property bool notify: true
                // Prozent, 0 = aus
                property int lowBattery: 15
                property int scanSeconds: 60
                // Adressen ("AA:BB:…") der Geraete, die automatisch verbunden
                // werden; schaltet die Bluetooth-Seite der Einstellungen
                property list<string> autoConnect: []
            }

            property JsonObject sounds: JsonObject {
                property bool enabled: false
                property int volume: 60
                property bool notifications: true
                property bool screenshot: true
                property bool power: true
                property bool lock: false
                property bool bluetooth: true
                // Nur Anker fuer den Editor (SoundsEditor); die Dateien liegen
                // in ~/.config/dynamic-island/sounds
                property string library: ""
            }

            // Seite "Tastenkürzel": nur Anker fuer den Editor (KeybindsEditor)
            property JsonObject keybinds: JsonObject {
                property string editor: ""
            }

            // Seite "Monitore": nur Anker fuer den Editor (MonitorsEditor);
            // die Regeln liegen in ~/.local/state/dynamic-island/monitors.json
            property JsonObject monitors: JsonObject {
                property string editor: ""
            }

            // Seite "Akku": nur Anker fuer den Verlauf (BatteryHistoryEditor);
            // die Daten schreibt upowerd nach /var/lib/upower
            property JsonObject battery: JsonObject {
                property string history: ""
                // Meldungen (Power.checkWarnings), 0 = aus
                property int warnLow: 15
                property int warnCritical: 5
                property bool notifyFull: true
                // Akkus, die UPower nicht kennt (Power.extraBatteries)
                property bool kdeconnect: true
                property bool novabase: true
            }

            // Aufbau der Schnelleinstellungen (Settings-Karte): je Eintrag eine
            // Reihe, Kachel-IDs mit Komma getrennt (siehe QuickLayout.qml).
            // Was hier fehlt, ist ausgeblendet.
            // Seite "System": Anker fuer den Editor (SystemEditor) und die
            // Update-Pruefung der Shell selbst (services/system/ShellUpdate.qml)
            property JsonObject account: JsonObject {
                property string profile: ""
            }

            // nur Anker fuer die Editoren (UsersEditor, UserAddEditor, UserEditEditor)
            property JsonObject users: JsonObject {
                property string list: ""
                property string add: ""
                property string edit: ""
            }

            property JsonObject system: JsonObject {
                property string info: ""
                // Stand der Datei; aelter als root.configVersion -> migrate()
                property int configVersion: 2
                // Stunden zwischen Hintergrund-Pruefungen (git fetch), 0 = aus
                property int updateCheckHours: 12
            }

            // Regler am rechten Bildschirmrand (modules/osd/Osd.qml)
            property JsonObject osd: JsonObject {
                property bool enabled: true
                // Seit configVersion 2 aus: Lautstaerke und Helligkeit stehen
                // als Kacheln in der Steuerung, der Regler kommt nur bei Aenderung
                property bool hover: false
                property bool brightness: true
                // Sekunden nach einer Aenderung
                property int hideDelay: 2
            }

            // Aufbau der Schnelleinstellungen: ein Raster mit `columns` Spalten,
            // je Eintrag eine Reihe, Kacheln als "id:breite" (Breite in
            // Spalten). Was fehlt, ist ausgeblendet. Siehe QuickLayout.qml.
            property JsonObject quick: JsonObject {
                property int columns: 4
                property list<string> rows: [
                    "wifi:2,bluetooth:2",
                    "vpn:2,nosleep:2",
                    "gamemode:2,settings:2",
                    "record:4",
                    "volume:4",
                    "brightness:4"
                ]
                // Abschnitt "Apps" in der Ton-Ansicht
                property bool appVolumes: false
            }

            // Launcher (modules/launcher/LauncherPanel.qml, ResultItem.qml)
            property JsonObject launcher: JsonObject {
                // Stern in der Suchzeile (nur Favoriten zeigen)
                property bool favoritesFilter: false
                // Untertitel der Apps (Beschreibung aus der .desktop-Datei)
                property bool descriptions: false
            }

            // Screenshot-Leiste (modules/screenshot/ShotToolbar.qml)
            property JsonObject screenshot: JsonObject {
                // "Text erkennen" und "QR-Code" als Knoepfe
                property bool extraTools: false
            }
        }
    }
}
