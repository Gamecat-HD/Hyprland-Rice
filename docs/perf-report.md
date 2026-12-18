# Performance-Analyse & Optimierungsbericht (`dynamic-island`)

**Stand:** Worktree `/home/gamecat/hyprland-rice-pakete/perf` (Branch `mm-perf`), Zielplattform Quickshell / Qt 6.12 / Hyprland.  
**Basiscode:** `config/quickshell/dynamic-island/`

> **Hinweis:** Die Abschnitte 1–5 sind der ungepruefte Rohbericht. Was davon
> zurueckgenommen oder geaendert wurde, steht in Abschnitt 6 „Review“ – der
> gilt im Zweifel.

## 1. Ausgangsmessung & Architektur-Einordnung

Beobachtung der laufenden Shell (`qs -c dynamic-island -n`, lesend via `ps` und `/proc/<pid>`):

- **Speicher (RSS / PSS):** ~563–717 MB RSS (Spitze 758 MB), ~447 MB PSS (davon ~392 MB Private Anon + ~144 MB Swap).
- **Threads (52):** davon **8× `QSGRenderThread`**, **8× `qs:gl0`**, **8× `qs:gdrv0`**, **10× `qs:traceq0`** – exakt passend zu 4 dauerhaft gemappten `PanelWindow`-Ebenen auf 2 Monitoren (`Wallpaper`, `Bar`, `Osd`, `DesktopScreen`). Jeder aktive Qt-Quick-/Mesa-GL-Kontext bringt eigene Render- und Treiber-Threads samt Puffer-Overhead mit.
- **Leerlauf-CPU (~4 % eines Kerns):** 4 der 8 `QSGRenderThread`s waren dauerhaft aktiv (2× `Bar`, 2× `DesktopScreen`), gespeist durch den laufenden `cava`-Prozess (30 fps, ~0,7 % CPU, ~17,6 MB RSS) und die davon getriebenen Visualiser. Die übrigen 4 Render-Threads (`Wallpaper`, `Osd`) standen praktisch still.
- **Bereits gute Basis im Bestand:** Die Shell nutzt bereits `Demand`/`DemandRequest` für viele Dienste (`Cava`, `SystemStats`, `Media.positionDemand`, `Lyrics`, `Network`, `WifiStatus`, `Brightness`, `Vpn`, `BluetoothService`, `Clipboard`, `Airplane`), `LazyPanel`/`LazyLoader` für Notch-Ansichten, `SettingsWindow` und `ScreenshotOverlay`, `thumbs.sh` (480×270-Thumbs + Monitor-Screen-Cache) gegen Qt-Pixmap-Thread-Staus sowie `ListView`/`GridView`/`PathView` für lange Listen (Apps, Wallpaper, Clipboard, Benachrichtigungen, Tastenkürzel-Editor).

---

## 2. Tabelle der Funde

Alle Zeilennummern beziehen sich auf den Ausgangsstand vor den Änderungen unter `config/quickshell/dynamic-island/`.

| Datei:Zeile | Problem | Maßnahme | Umgesetzt | Erwarteter Effekt (ehrliche Schätzung) |
| --- | --- | --- | --- | --- |
| `modules/bar/components/settings/Settings.qml:121-191` | `wifiLoader`, `bluetoothLoader` und `audioLoader` hatten kein `active:`-Binding und bauten bei **jedem** Öffnen der Steuerung (`SUPER+A`/Blättern) synchron alle 3 Unterseiten (`WifiPanel`, `BluetoothPanel`, `AudioPanel` inkl. `ScriptModel`, `DeviceList`, PipeWire-Repeatern). | `active: settings.<x>Open \|\| opacity > 0` je Loader; bekannte Mindesthöhe `subPanelMinHeight` (`36 + 6 + listHeight`) in `settings.height` reserviert, damit die Karte nicht springt. | **ja** | **Ladezeit:** Steuerung öffnet spürbar schneller (~15–35 ms Ersparnis pro Öffnen). **RAM:** weniger temporärer QML-Heap. |
| `modules/bar/components/settings/SettingsTiles.qml:226` | Offene Kachel-Dropdowns (`sleepMenuOpen`, `vpnMenuOpen`, `powerMenuOpen`) blieben bei warmgehaltenem `ControlPanel` gesetzt, wenn das Panel geschlossen wurde. | `onVisibleChanged: if (!visible) root.closeMenus()`. | **ja** | Voraussetzung für fehlerfreies `keepAlive`-Caching; kein Overhead. |
| `modules/widgets/LazyPanel.qml:19-33`, `modules/bar/components/notch/Notch.qml:1057-1260`, `modules/launcher/PowerPanel.qml:84`, `modules/launcher/ViewPanel.qml:59` | Alle Notch-Menüs wurden beim Schließen sofort zerstört und beim nächsten Öffnen bzw. Blättern mit dem Mausrad komplett neu gebaut. | Optionales `keepAlive` (ms) in `LazyPanel` ergänzt; 30 s Warmhaltung für häufige/blätterbare Menüs (`Launcher`, `Control`, `Media`, `Notifications`, `System`, `Power`) mit `active: <loader>.open` und `Qt.callLater`-Fokus. Schwere/spezielle Panels (`Wallpaper`, `Theme`, `Keybinds`, `Clipboard`, `PluginView`, `Auth`) entladen weiter sofort (`keepAlive: 0`). | **ja** | **Ladezeit:** Wiederöffnen innerhalb von 30 s und Blättern in der Notch nahezu sofort (~0–2 ms statt 15–50 ms). **RAM:** temporär +3–10 MB für 30 s, im Leerlauf **0 MB**. |
| `modules/bar/Bar.qml:76-79`, `modules/bar/components/notch/Notch.qml:179,212,665` | `Cava.demand` blieb aktiv, auch wenn die Notch in einem Modus ohne Visualiser offen war (`Launcher`, `Control`, `Keys`, `Wallpaper` …), wenn `notch.nowPlaying` / `mediaRing` / `mediaCover` aus waren, oder wenn die Leiste hinter einem echten Vollbild-Fenster (Spiel/Video) bzw. bei DPMS-Aus unsichtbar war. Zudem rechnete `mediaBars` 30×/s weiter. | `bar.covered` (`Idle.screensOff \|\| (!notch.authOpen && LauncherState.fullscreenScreens.includes(...))`) ergänzt, an `Notch` durchgereicht; `Cava.demand` prüft `!bar.covered && Media.playing && ((notch.showVisualizer && !notch.open) \|\| notch.wantsVisualizer)`; `wantsVisualizer` prüft `showNowPlaying` bzw. `mediaCover && mediaRing`; `mediaBars.active` prüft `!notch.covered`. | **ja** | **CPU:** bis zu -1 bis -3 % im Vollbild/DPMS-Aus/offenen Menüs (kein 30-Hz-Neuzeichnen + `cava` beendet nach 5 s Nachlauf). **RAM:** -17 MB RSS (`cava`) sobald kein sichtbarer Verbraucher mehr aktiv ist. |
| `modules/desktop/DesktopScreen.qml:46` | Desktop-Widgets pausierten bei Vollbild/Game-Mode, aber nicht bei abgeschalteten Monitoren (`Idle.screensOff`). | `Idle.screensOff` in `win.covered` aufgenommen. | **ja** | **CPU/Wakeups:** 0 % Desktop-Widget-Aktivität (Visualiser/Cava, Matrix, Bonsai, NowPlaying, Lyrics, SystemStats) bei DPMS-Aus. |
| `plugins/desktop/widgets/VisualizerWidget.qml:154,231-382` | Bei den Desktop-Stilen `kapseln`, `welle` und `unten` lebte der unsichtbare `insel`-Zweig komplett mit: `RectangularShadow`, `Image` (`Media.art`), `coverMask` (`layer.enabled: true`), `MultiEffect` **und** `islandBars` mit `Repeater { model: root.bars }` (bis zu **64 unsichtbare Rechtecke**, die 30×/s pro Monitor neu berechnet wurden!). Auch `welle`-`Shape` lebte immer mit. | `insel`-Zweig in `Loader { active: root.style === "insel" }` und `welle`-`Shape` in `Loader { active: root.style === "welle" }` verschoben. | **ja** | **CPU:** spürbare Einsparung bei aktivem `unten`/`kapseln`-Visualiser (64×2 = 128 unnötige 30-Hz-Bindings entfallen). **RAM/VRAM:** -2 FBOs + Schatten + Cover-Textur je Widget. |
| `modules/bar/components/notch/Notch.qml:798-809` | `BatteryGlance` hatte `visible: Config.notch.batteries && batteries.length > 0` statt `visible: opacity > 0`. Bei aktivierter `notch.batteries`-Option und ladendem Akku blieb `BatteryGlyph.visible` auch bei **eingeklappter** Notch `true` – die `SequentialAnimation` (`loops: Animation.Infinite`) lief dauerhaft! | `notch.showBatteries` für `overviewBottom` eingeführt; `batteryGlance` setzt `opacity: notch.overviewShown && notch.showBatteries ? 1 : 0` und `visible: opacity > 0` (wie `NowPlayingRow` und `SystemGlance`). | **ja** | **CPU:** verhindert bei `notch.batteries: true` + Ladung dauerhaftes 180-Hz-Neuzeichnen der Leistenfenster im Leerlauf (mehrere % CPU). |
| `modules/bar/components/notch/NotchBatteryRing.qml:113`, `modules/bar/components/notch/Notch.qml:1300-1312` | `NotchBatteryRing` lebte dauerhaft auf jedem Monitor (auch bei `bar.battery: false` oder `batteryStyle !== "ring"`). Bei jeder Notch-Auf-/Zuklapp-Animation wurden `segments`, `fillEnd` und zwei `PathSvg`/`Shape.CurveRenderer`-Pfade je Frame neu berechnet, obwohl der Ring unsichtbar war. | `NotchBatteryRing` in `Notch.qml` in `Loader { active: notch.batteryRingShown && (!notch.open \|\| opacity > 0) }` gekapselt; zusätzlich `if (!ring.visible) return "";` in `buildPath()`. | **ja** | **CPU/Animation:** flüssigere Notch-Animation (kein unsichtbares CurveRenderer-Tessellieren). **RAM:** spart 2 `Shape`s + `BatteryGlyph` je Monitor wenn aus/offen. |
| `modules/widgets/Surface.qml:69-156,206-285` | Jede `Surface`-Instanz (Notch, OSD, Settings, SettingsCard, LockMedia, LockNotch, ShotToolbar) legte dauerhaft `shadowShape` + `MultiEffect` (auch bei `shadow: false` und eingeklappter Notch mit `shadowStrength: 0`) sowie 4 `Shape.CurveRenderer` (`earTop`, `earBottom`, `outlineTop`, `outlineRight`) an. | Schatten (`shadowShape + MultiEffect`), Ohren (`earTop`/`earBottom`), `outlineTop` und `outlineRight` in bedingte `Loader` ausgelagert (`shadow && shadowStrength > 0`, `dockedRight`, `docked && borderWidth > 0`). | **ja** | **RAM/VRAM:** entlädt dauerhafte `MultiEffect`-Schatten-FBOs auf allen nicht-schattierten Flächen und bei eingeklappter Notch (~2–6 MB VRAM/RAM). **CPU:** keine unnötigen Shape-Bindings beim Morph. |
| `modules/bar/components/notch/NowPlayingRow.qml:155-169`, `modules/bar/components/notch/NowPlayingCard.qml:54-169`, `modules/bar/components/notch/Notch.qml:995-1028` | Pro Monitor existierten dauerhaft 2 `NowPlayingCard`-Instanzen (`card` + unsichtbare Wisch-Karte `ghost`) samt 4 `layer.enabled: true`-Masken, 4 `MultiEffect`s (davon 2× 32px-Blur) und zusätzlich `mediaArt` (`layer.enabled: true` + `MultiEffect`) – auch bei eingeklappter Notch bzw. `notch.media: false`. | `ghost` in `Loader { active: root.pull !== 0 }`; in `NowPlayingCard` Blur-Hintergrund und Cover-Maske nur bei `card.visible` (+ Quelle vorhanden) laden; in `Notch.qml` `mediaArt`-Bild/Maske in `Loader { active: mediaArt.visible }`. | **ja** | **RAM/VRAM:** eliminiert ~10 dauerhafte Offscreen-FBOs/Layer-Texturen auf 2 Monitoren im Leerlauf (~3–8 MB VRAM/RAM). |
| `modules/window/WallpaperPlane.qml:113-145` | Beide Bildebenen (`planeA`, `planeB`) je Monitor hielten dauerhaft eine Viertelauflösungs-Kreismaske (`layer.enabled: true`, 640×360) + `MultiEffect`, selbst wenn `transition !== "kreis"` oder kein Übergang lief. | `circle` (`layer.enabled: true` ab Geburt) + `MultiEffect` gemeinsam in `Loader { active: plane.masked }` verpackt (umgeht das Qt-6-Layer-Toggle-Problem und gibt die FBOs sofort nach dem Übergang frei). | **ja** | **RAM/VRAM:** spart 4 dauerhafte 640×360-FBOs (~4–8 MB VRAM/RAM auf 2 Monitoren). |
| `plugins/desktop/widgets/ClockWidget.qml:128-341` | Im Stil `insel` lebte der unsichtbare Freistehend-Zweig (`layer.enabled: true` + `MultiEffect` 48px-Blur + `Loader`) weiter; im Freistehend-Stil lebten `RectangularShadow` + `card` inkl. `FontMetrics` weiter. | Beide Zweige in `Loader` (`active: !root.island` bzw. `active: root.island`) getrennt. | **ja** | **RAM/VRAM:** spart je Uhr-Widget eine ungenutzte `MultiEffect`-FBO-Textur bzw. `RectangularShadow` + `FontMetrics`. |
| `modules/launcher/LauncherState.qml:44-70`, `modules/launcher/LauncherPanel.qml:135-169`, `modules/launcher/LauncherFavorites.qml:12-17`, `modules/launcher/ResultItem.qml:96` | Bei jedem Öffnen und jedem Tastendruck im Launcher liefen `toLowerCase()`, Array-`join()` und `localeCompare()` über alle ~150–300 `.desktop`-Einträge; `LauncherFavorites.isFavorite` nutzte lineare `Array.includes`; `ResultItem` rief `Quickshell.iconPath()` bei jeder Delegat-Erzeugung neu auf (Filesystem-Lookup im Icon-Theme). | Vorindizierte, gefilterte und alphabetisch vorsortierte `LauncherState.indexedApps`; Fast-Path für leere Suche ohne Sortierung; O(1)-`idSet` in `LauncherFavorites`; Icon-Pfad-Cache `LauncherState.iconPathFor()` (wird bei App-Änderung geleert). | **ja** | **Ladezeit:** Launcher-Öffnen und Tippen messbar reaktionsschneller (~5–20 ms weniger JS/Filesystem-Arbeit pro Öffnen/Tastendruck). |
| `modules/settings/SettingsCard.qml:331-438` | `card.entries` nutzte `order.indexOf(id)` innerhalb `sort()` (O(N log N × M)), rief `movedInto(section)` mit vollem `Config.meta`-Scan pro Abschnitt auf (bei Suche ~25 × 200 Iterationen pro Tastendruck) und berechnete `catText` auch ohne Suche. | `movedIndex` einmalig vorindiziert; `rankMap` und `groupRank` als O(1)-Maps; `catText` nur bei aktiver Suche (`needle !== ""`). | **ja** | **Ladezeit:** Einstellungsfenster öffnet und filtert spürbar flüssiger (~5–15 ms pro Such-Tastendruck). |
| `modules/services/wallpaper/Wallpapers.qml:199-208,525-545` | `ensureLoaded()` rief bei **jedem** Öffnen von Einstellungsfenster oder Wallpaper-Auswahl bedingungslos `reload()` auf – startete jedes Mal `find` + `bash thumbs.sh` (480×270) + `bash thumbs.sh` (Monitor-Cache). | 15 s Cooldown (`lastLoaded`) in `ensureLoaded()`; bei späterer Nachprüfung läuft zunächst nur das schnelle `find` (`scanOnly`), `thumbs.sh`/`screenGen` starten nur bei geänderter Dateiliste oder fehlenden Thumbs/Screen-Caches. Explizites `reload()` bleibt unverändert. | **ja** | **CPU/Prozesse:** 2–3 Subprozesse pro Einstellungs-/Wallpaper-Öffnen eingespart; weniger Disk-I/O beim Öffnen. |
| `modules/services/hypr/HyprBinds.qml:64-68,421`, `modules/settings/KeybindsEditor.qml:293` | `HyprBinds.refresh()` (aufgerufen bei jedem `SUPER+K`) startete `originProc` (`sh` + `cut` + `sort` + `cat` aller Lua-Config-Dateien), obwohl `origins` ausschließlich vom `KeybindsEditor` in den Einstellungen genutzt wird. | `ensureOrigins()` getrennt; wird nur noch vom `KeybindsEditor` aufgerufen (und bei `configreloaded` nur neu geladen, falls bereits geladen). | **ja** | **Ladezeit/RAM:** `SUPER+K` startet 1 Shell-Pipeline weniger und lädt keine Lua-Quelldateien in den RAM. |
| `modules/services/notifications/Notifications.qml:158-163`, `modules/launcher/NotificationsPanel.qml:37` | 30-s-Timer (`tick++`) lief dauerhaft, sobald `Notifications.count > 0`, obwohl `Notifications.tick` nur in `NotificationRow.qml` (innerhalb des `LazyPanel` `NotificationsPanel`) genutzt wird. | `Demand` (`Notifications.demand`) ergänzt; Timer läuft nur bei `root.watching && root.count > 0`, sofortiges `tick++` beim Öffnen; `DemandRequest` in `NotificationsPanel.qml`. | **ja** | **Wakeups:** -2 Wakeups/Minute im Leerlauf bei ungelesenen Benachrichtigungen. |
| `plugins/weather/Main.qml:65,84-90`, `plugins/weather/WeatherWidget.qml:68` | `weather` ist standardmäßig aktiv (`defaultEnabled: true`) und startete `python3 weather.py get` beim Shell-Start sowie alle 15 min (bei Fehler alle 2 min), auch wenn kein Wetter-Widget aktiv/sichtbar ist. | `Demand` in `plugins/weather/Main.qml` + `Instantiator` mit `DemandRequest` in `WeatherWidget.qml`. `poll`/`retry` laufen nur bei aktivem Wetter-Widget. | **ja** | **Wakeups/CPU/RAM:** kein unnötiger Python-Prozess beim Start oder im Hintergrund ohne aktives Wetter-Widget. |
| `plugins/bonsai/BonsaiWidget.qml:200-209` | 60-s-Timer (`nextPeriod`) lief dauerhaft (`running: root.opts.regrow !== "nie"`), obwohl `onActiveChanged` verpasste Periodenwechsel bereits nachholt. | `running: root.active && root.opts.regrow !== "nie"`. | **ja** | **Wakeups:** -1 Wakeup/Minute je Bonsai-Widget bei verdecktem Desktop/DPMS-Aus. |
| `modules/services/system/SystemStats.qml:83-88` | `nameProc` (`sh` + `grep` + `cut` auf `/proc/cpuinfo`) startete immer beim Shell-Start, auch wenn Systemwerte nie geöffnet werden. | Lazy-Start in `refresh()` (einmalig bei leerem `cpuName`). | **ja** | **Startzeit/Prozesse:** 1 Prozess-Spawn weniger beim Shell-Start. |
| `modules/services/vpn/Vpn.qml:598-621` | 10-min-Timer für `recheckTools()` (`sh -c "for t in ... command -v ..."`) lief dauerhaft im Hintergrund. | `recheckTools()`-Timer auf `running: root.watching` begrenzt; beim Öffnen der Anzeige wird bei `!root.available` sofort neu geprüft. | **ja** | **Wakeups:** kein dauerhaftes Hintergrund-`sh`-Polling alle 10 min; nachinstallierte CLIs werden beim Öffnen sofort erkannt. |
| `modules/bar/components/notch/DatePanel.qml:46,100`, `modules/bar/components/notch/Notch.qml:1034` | `DatePanel` hatte eine eigene `SystemClock` (Duplikat zu `Clock.qml`, je Monitor) und ließ alle 17 `DayColumn`s jede Minute neu auswerten, obwohl sich das Datum nur um Mitternacht ändert. | `currentDate: clock.date` von `Notch` übergeben, zweite `SystemClock` entfernt; `today` über `todayKey` (YYYY-M-D) entkoppelt. | **ja** | **Wakeups/CPU:** 2 `SystemClock`-Instanzen weniger; 34 `DayColumn`-Reevals/Minute auf 1×/Tag reduziert. |
| `modules/osd/Osd.qml:67` | `PanelWindow` blieb immer `visible: win.enabled`, auch wenn `Config.osd.hover` ausgeschaltet ist. | `visible: win.enabled && (Config.osd.hover \|\| win.shown \|\| card.opacity > 0)`. | **ja** | **RAM/Threads:** bei `osd.hover: false` 2 `QSGRenderThread`s + GL-Kontexte weniger (~30–50 MB RAM); bei `osd.hover: true` unverändert. |
| `modules/idle/IdleDim.qml:15-68` | `IdleDim` hielt je Monitor ein `PanelWindow` dauerhaft im Baum; nach der ersten Idle-Warnphase konnten Render-Threads/Kontexte bestehen bleiben. | `PanelWindow` in `Scope` + `LazyLoader` verpackt; entsteht erst bei `Idle.warning` und wird nach Ausblenden (`shade.opacity === 0`) vollständig entladen. | **ja** | **RAM/Threads:** verhindert dauerhafte Overlay-Render-Threads nach der ersten Idle-Warnphase (~30–50 MB nach erstem Idle). |
| `modules/launcher/LauncherState.qml:287-370` | `whenAllowed()` startet bei **jedem** Tastenkürzel-Menüaufruf (`SUPER`, `SUPER+A`, `SUPER+M`, `SUPER+Tab` …) synchron `sh -c "hyprctl -j monitors; printf '\036'; hyprctl -j clients"` und wartet auf den Exit (~20–60 ms Latenz vor jedem Öffnen). | Event-getriebene Vollbild-Sperre oder ein einzelner `hyprctl --batch`-Aufruf (ohne `sh` + zweiten Prozess). | **nein** | **Ladezeit:** -20 bis -60 ms bei **jedem** Menüaufruf – größter verbliebener Hebel für gefühlte Menü-Geschwindigkeit (bewusst nicht blind geändert, s. Abschnitt 5). |
| `modules/settings/WallpaperManager.qml:433-478`, `modules/launcher/WallpaperList.qml:160-204`, `modules/bar/components/mediaPlayer/QueueRow.qml:100-136`, `modules/bar/components/mediaPlayer/MediaPanel.qml:314-352`, `modules/lock/LockMedia.qml:46-73`, `modules/widgets/LockAvatar.qml:29-58` | Zahlreiche abgerundete/runde `Image`-Thumbnails nutzen `Item { layer.enabled: true } + MultiEffect` statt `ClippingRectangle` (z. B. ~40–60 offscreen FBOs in der Wallpaper-Bibliothek, bis zu 30 in `QueueList`). | Prüfung, ob `ClippingRectangle` (bereits in `ClipRow`/`Overview`/`NotificationRow` genutzt) visuell identisches Anti-Aliasing liefert, besonders bei kleinen Kreisen. | **nein** | **RAM/VRAM:** -15 bis -40 MB in der offenen Wallpaper-Bibliothek und -5 bis -10 MB in `QueueList` (bewusst vorgeschlagen, s. Abschnitt 5). |
| `modules/desktop/DesktopScreen.qml:55` | Auch bei Szenen ohne Widgets (`stage.shown.length === 0 && !Scenes.editing`) bleibt je Monitor ein Vollbild-`PanelWindow` gemappt (2 `QSGRenderThread`s + Mesa-Kontexte). | `visible: !win.remapping && (win.editing \|\| stage.shown.length > 0)` inkl. `mappedUnderFs`-Pflege. | **nein** | **RAM/Threads:** bei leeren Szenen -2 `QSGRenderThread`s (~40–70 MB RAM); Risiko durch Hyprland-0.57-Bottom-Layer-Bug (s. Abschnitt 5). |
| `modules/bar/Bar.qml` + `modules/lock/Lock.qml` | Während der Bildschirm gesperrt ist (`WlSessionLock`), bleibt `Bar` im Hintergrund gemappt; läuft Musik weiter, bleibt `Cava.demand` über `Bar` aktiv. | Gemeinsamen Lock-Status (`LockState`-Singleton o. ä.) in `bar.covered` aufnehmen. | **nein** | **CPU/RAM:** `cava` stoppt während der Sperre (-0,7 % CPU, -17 MB RSS). |
| `modules/settings/SettingsWindow.qml:25` | `SettingsWindow` wird per `LazyLoader` beim Schließen sofort entladen; erneutes Öffnen baut die komplette `SettingsCard` neu. | Optionales kurzes `keepAlive` (z. B. 15–30 s) oder bewusstes Sofort-Entladen belassen. | **nein** | **Trade-off:** Sofort-Entladen spart ~20–40 MB RAM (inkl. eigenem `QSGRenderThread` für das `FloatingWindow`); Einstellungen werden deutlich seltener geöffnet als Notch-Menüs. |
| `modules/services/system/Power.qml:180-211` | `extraPoll` ruft bei aktivem `kdeconnect`/`novabase` alle 60 s `sh` + mehrere `qdbus6`-Aufrufe + `systemctl` auf. | D-Bus-Signale bzw. leichtgewichtiger Helfer statt `qdbus6`-Schleife; ggf. bei `Idle.screensOff` pausieren. | **nein** | **CPU/Wakeups:** ~6–10 kleine Prozess-Spawns/Minute weniger; Akku-Verlauf und Warnungen sollen unverändert bleiben. |
| `modules/services/record/Recorder.qml:110-116` | 30-s-Fallback-Timer startet `pidof gpu-screen-recorder`, obwohl CLI-Starts bereits über `FolderListModel` (inotify) erkannt werden. | Intervall auf z. B. 120 s erhöhen oder nur bei externen Starts beibehalten. | **nein** | **Wakeups:** marginal (~2 `pidof`/min); volle Erkennung extern gestarteter Recorder bleibt erhalten. |
| `modules/settings/wallpaper/ColorsPage.qml:210`, `modules/settings/PluginManager.qml:775`, `modules/settings/SettingsCard.qml:1380` | `Repeater` in `Flickable` statt `ListView`/`GridView` (ca. 30–60 Farbschema-Kacheln in `ColorsPage`, ~10–15 Plugins in `PluginManager`, ~3–8 Gruppenkarten pro Kategorie in `SettingsCard`). | `ColorsPage`: `GridView` statt `Flow`+`Repeater` (nur relevant ab >50 Schemata). `SettingsCard`/`PluginManager`: Listen kurz genug, `Repeater` hier sinnvoll (variable Höhen, Scroll-Ziel-Suche). | **nein** | **Ladezeit:** ~5–15 ms beim Öffnen von `@colors`; `Flow`+`Repeater` nur bei sehr vielen Schemata spürbar. |
| `modules/services/config/Config.qml`, `Colors.qml`, `Scenes.qml`, `Plugins.qml`, `Themes.qml` | Prüfung auf wiederholtes JSON-Lesen: Alle Konfigurations-/Zustandsdateien nutzen `FileView` mit `watchChanges: true` und cachen das geparste Objekt im Speicher (`Config.raw`, `Colors.scheme`, `Scenes.data`, `Plugins.state`). Kein wiederholtes Lesen pro Zugriff gefunden. | Keine Änderung nötig. | **nein** | Bereits sauber gelöst. |
| `modules/bar/Bar.qml` / `modules/window/Wallpaper.qml` / `modules/osd/Osd.qml` / `modules/desktop/Desktop.qml` | Doppelte Instanzen pro Monitor (`Variants { model: Quickshell.screens }`): Dienste (`Cava`, `SystemStats`, `Power`, `Media`, `HyprIpc`, `Wallpapers`, `LauncherState`, `Scenes`, `Config`) sind bereits Singletons; nur UI-Ebenen existieren pro Monitor. Doppelte `SystemClock` in `DatePanel` und ungenutzte `NowPlayingCard`-/`Surface`-FBOs pro Monitor wurden oben behoben. | Bereits umgesetzt (siehe Einträge zu `DatePanel`, `NowPlayingCard`, `Surface`, `WallpaperPlane`, `NotchBatteryRing`, `Osd`). | **ja** (Teile) | Reduziert den Pro-Monitor-Multiplikator für FBOs, Timer und Bindings deutlich. |

---

## 3. Risiken je umgesetzter Änderung

1. **`LazyPanel.keepAlive: 30000` (`LazyPanel.qml`, `Notch.qml`, `LauncherPanel.qml`, `PowerPanel.qml`, `ViewPanel.qml`, `SettingsTiles.qml`)**
   - *Risiko:* Beim Wiederöffnen innerhalb von 30 s muss jedes warmgehaltene Panel seinen Ausgangszustand (Suchfeld leer, Auswahl auf 0, Tastaturfokus, zugeklappte Untermenüs/Dropdowns) genauso sauber herstellen wie bei Neuerzeugung; im geschlossenen Zustand dürfen keine `DemandRequest`s oder Animationen weiterlaufen.
   - *Abgesichert durch:* `active: <loader>.open` statt `active: true`, `Qt.callLater`-Fokus nach Sichtbarwerden, `onVisibleChanged: if (!visible) root.closeMenus()` in `SettingsTiles`, `panel.armed = -1` in `PowerPanel`, und `keeping`-Setzen bereits beim Öffnen (vermeidet QML-Binding-Reihenfolge-Fehler beim Schließen). Alle `DemandRequest`s der 6 warmgehaltenen Panels hängen an `visible` oder `notch.<mode>Open`.
2. **Lazy-Subpanels in `Settings.qml` (`wifiLoader`, `bluetoothLoader`, `audioLoader`)**
   - *Risiko:* Beim ersten Klick auf WLAN/Bluetooth/Ton innerhalb der Steuerung entsteht die Unterseite erst beim Öffnen (statt schon beim Öffnen der Steuerung); bei automatischer Bluetooth-Kopplung (`Bar.qml`) wird `bluetoothOpen = true` gesetzt.
   - *Abgesichert durch:* `subPanelMinHeight` verhindert jedes Springen der Notch-Höhe; `WifiPanel` und `BluetoothPanel` hatten bereits `Component.onCompleted: if (panel.active) Qt.callLater(panel.activeChanged)` für Lazy-Erzeugung; `active: settings.<x>Open || opacity > 0` erhält die volle 160-ms-Ausblend-Animation.
3. **`Cava.demand` & `bar.covered` (`Bar.qml`, `Notch.qml`, `DesktopScreen.qml`)**
   - *Risiko:* Falls `LauncherState.fullscreenScreens` einen Monitor fälschlich als Vollbild führt, bliebe der Notch-Visualiser auf diesem Monitor aus.
   - *Abgesichert durch:* `LauncherState.fullscreenScreens` ist die bereits etablierte Quelle für echtes Vollbild (`fullscreen >= 2`, ignoriert maximierte Fenster, berücksichtigt offene Scratchpads) und wird ereignisbasiert gepflegt. Bei `notch.authOpen` gilt `covered` nicht.
4. **Bedingte `Loader` für `MultiEffect` / `Shape` (`Surface.qml`, `NowPlayingCard.qml`, `NowPlayingRow.qml`, `WallpaperPlane.qml`, `Notch.qml`, `NotchBatteryRing.qml`, `VisualizerWidget.qml`, `ClockWidget.qml`)**
   - *Risiko:* In Qt 6.12 darf `layer.enabled` nicht nachträglich an einem bereits an `MultiEffect` angebundenen Item eingeschaltet werden (sonst leere Textur).
   - *Abgesichert durch:* Maske (`layer.enabled: true` von Geburt an) und zugehöriger `MultiEffect` werden immer **gemeinsam** im selben `Loader` erzeugt und wieder zerstört – identisch zu `LazyPanel`, `WallpaperPanel` und `Overview`.
   - *Nebenrisiko `Notch.qml` `BatteryGlance`:* `overviewBottom` nutzt `notch.showBatteries` statt `batteryGlance.visible`, sodass die Zielhöhe beim Aufklappen bereits vor dem Einblenden stimmt.
5. **Launcher-Index & Icon-Cache (`LauncherState.qml`, `LauncherPanel.qml`, `LauncherFavorites.qml`, `ResultItem.qml`)**
   - *Risiko:* Nach einem Icon-Theme-Wechsel zur Laufzeit ohne App-Änderung könnten alte Icon-Pfade gecacht bleiben (bis zum nächsten App-Refresh oder Shell-Reload). Sehr gering, da `DesktopEntries`-Änderungen den Cache leeren und Icon-Themes selten live gewechselt werden.
6. **`SettingsCard.qml` Vorindizierung (`movedIndex`, `rankMap`, `groupRank`)**
   - *Risiko:* Sehr gering – `Config.meta` ist statisch, die Sortierreihenfolge ist mathematisch identisch zur vorherigen `indexOf`-Logik.
7. **`Wallpapers.qml` Cooldown (15 s) & `scanOnly`**
   - *Risiko:* Wird eine Datei im Wallpaper-Ordner **ersetzt** (gleicher Dateiname, neuer Inhalt), erkennt `ensureLoaded()` das ohne `reload()` nicht automatisch über `mtime`, sondern erst beim manuellen Aktualisieren (`reload()`). Neue oder gelöschte Dateien werden nach Ablauf der 15 s sofort erkannt.
8. **`HyprBinds.ensureOrigins()` (`HyprBinds.qml`, `KeybindsEditor.qml`)**
   - *Risiko:* Keins für bekannte Aufrufer – `rg` bestätigt, dass `originOf`/`actionOf` ausschließlich in `KeybindsEditor.qml` und `CommandDetail.qml` genutzt werden.
9. **`Notifications.demand` & `weather` `Demand` (`Notifications.qml`, `NotificationsPanel.qml`, `plugins/weather/*`)**
   - *Risiko:* Ein Aufruf von `ipc call plugins call weather status ""` ohne aktives Wetter-Widget sieht `data: null`, bis `ipc call plugins call weather refresh ""` aufgerufen oder ein Widget angezeigt wird. Sobald ein Wetter-Widget auf Desktop oder Sperrbildschirm aktiv ist, lädt `Main.qml` sofort.
10. **`IdleDim.qml` `LazyLoader` & `Osd.qml` `visible`**
    - *Risiko:* Bei `IdleDim` muss das sanfte Einblenden von `opacity: 0` auf `0.6` trotz Lazy-Erzeugung greifen (abgesichert durch `Qt.callLater(() => { if (Idle.warning) win.dimmed = true; })` und Aufräum-Check bei sofortigem Abbruch). Bei `Osd` greift die Änderung ausschließlich bei `osd.hover: false`.
11. **`DatePanel.qml` `todayKey`**
    - *Risiko:* `DatePanel` nutzt `clock.date` aus `Notch.qml`; wird `DatePanel` je isoliert ohne `currentDate` verwendet, greift der Default `new Date()`.

---

## 4. Was live geprüft werden muss

Nach einem Shell-Reload (`dynamic-island shell -r` bzw. Hot-Reload durch den Nutzer) sollten folgende Punkte kurz live verifiziert werden:

1. **Menü-Start, Fokus & Warm-Cache (`LazyPanel.keepAlive`):**
   - `SUPER` (Launcher) öffnen, tippen, mit `Esc` schließen, innerhalb von 5 s erneut öffnen → sofortige Öffnung, Suchfeld leer, Fokus direkt im Textfeld, Pfeiltasten & Enter funktionieren.
   - `SUPER+A` (Steuerung) öffnen → schnelleres Öffnen; Klick auf WLAN, Bluetooth und Ton → Unterseiten blenden ohne Höhen-Sprung ein und beim Zurück-Klick weich aus. Dropdowns (No-Sleep / VPN / Power) öffnen, mit `Esc` schließen, Steuerung neu öffnen → Dropdowns sind wieder zu.
   - Mit dem Mausrad über die Notch-Kopfzeile durch `Übersicht ↔ Medien ↔ Steuerung ↔ Benachrichtigungen ↔ System` blättern → flüssiger Wechsel, `Esc` schließt jede Ansicht.
   - `PowerPanel` öffnen, 1× auf Neustart drücken (scharf), mit `Esc` schließen, wieder öffnen → nicht mehr scharf.
   - Nach >35 s ohne Öffnen prüfen, dass alle `DemandRequest`s aus sind und keine Fehler im Log (`qs -c dynamic-island log`) erscheinen.
2. **Cava & Visualiser:**
   - Bei laufender Musik:
     - Eingeklappte Notch zeigt Visualiser normal.
     - `SUPER` (Launcher) oder `SUPER+A` (Steuerung) >6 s offen halten → `cava` beendet sich, startet beim Schließen sofort wieder.
     - Vollbild-Fenster (z. B. Browser `F11` auf allen Monitoren mit Visualiser) >6 s aktiv → `cava` beendet sich; nach Verlassen des Vollbilds läuft Visualiser sofort wieder an.
     - Auf Desktop-Szene mit `VisualizerWidget` (Stil `unten`, `kapseln`, `welle`, `insel`) jeden Stil kurz im Editor umschalten → Darstellung identisch, kein Flackern.
3. **Offscreen-Layer / Übergänge / Effekte:**
   - Notch auf- und zuklappen → Schatten blendet weich ein/aus (`Surface.qml`), `NowPlayingRow` zeigt weichen Cover-Blur und rundes Cover, seitliches Wischen zum nächsten Song zeigt die zweite Karte (`ghost`) sauber.
   - Wallpaper-Wechsel mit Übergang `kreis` (einmal in Einstellungen testen) → Kreis-Übergang wächst sichtbar aus der Notch (kein unsichtbares Bild durch Qt-Layer-Bug).
   - `notch.batteryStyle: "ring"` und `bar.battery: true` sowie `notch.batteries: true` kurz testen → Ring erscheint eingeklappt, verschwindet aufgeklappt sauber; `BatteryGlance` erscheint in der Übersicht.
   - `ClockWidget` im Desktop-Editor zwischen `insel` und freistehend (`sperrbildschirm` / `kontrast`) wechseln → Schatten und Größe identisch.
4. **Einstellungen, Tastenkürzel, Benachrichtigungen, Wetter, Idle:**
   - Einstellungsfenster öffnen, nach Begriffen suchen (`blur`, `wlan`, `akku`), in `Tastenkürzel` einen Befehl anklicken → Herkunft/Aktion wird geladen (`ensureOrigins()`).
   - `SUPER+K` öffnen → lädt ohne Fehler.
   - Benachrichtigung senden (`notify-send Test`), `SUPER+N` öffnen → Altersangabe („jetzt“ / „1m“) aktualisiert sich, solange offen.
   - Wetter-Widget auf Desktop/Editor legen → Daten erscheinen sofort.
   - Idle-Warnung testen (kurze `lockMinutes` oder abwarten) → Bildschirm dunkelt weich ab und hellt bei Mausbewegung weich auf; danach bleibt kein überflüssiger `QSGRenderThread` zurück.
5. **Nachmessung (`ps` / `/proc`):**
   - Leerlauf-CPU, Thread-Anzahl (`cat /proc/<pid>/task/*/comm | sort | uniq -c`), RSS/PSS und ob `cava` im Vollbild / ohne sichtbaren Visualiser wirklich stoppt.

---

## 5. Bewusst nicht umgesetzte Vorschläge (mit Grund)

1. **`LauncherState.qml` – `fullscreenProbe` (`sh -c "hyprctl -j monitors; ...; hyprctl -j clients"`) vor jedem Menü-Öffnen**
   - *Potenzial:* Sehr hoch für gefühlte Menü-Geschwindigkeit (-20 bis -60 ms pro Menü-Tastendruck).
   - *Grund für Nicht-Umsetzung:* `whenAllowed()` löst eine echte Hyprland-Race-Condition beim Start von Vollbild-Spielen (SUPER-Loslassen landet nach Spielstart bei Hyprland). Ohne Live-Test mit `hyprctl --batch` bzw. einem laufenden Vollbild-Spiel besteht ein echtes Risiko, dass Menüs wieder ungewollt im Spiel aufgehen.
   - *Vorschlag:* Live prüfen, ob ein einzelner `hyprctl --batch "j/monitors ; j/clients"`-Aufruf (ohne `sh` + zweiten Prozess) die Latenz halbiert, oder ob `openwindow`/`fullscreen`-Events + synchroner Check gegen `Hyprland.monitors`/`Hyprland.toplevels` zuverlässig reichen.
2. **Umstellung von `Image + Maske (layer.enabled) + MultiEffect` auf `ClippingRectangle` in `WallpaperManager`, `WallpaperList`, `QueueRow`, `MediaPanel`, `LockMedia`, `LockAvatar`**
   - *Potenzial:* Spürbare RAM-/VRAM-Ersparnis in der offenen Wallpaper-Bibliothek (~40–60 FBOs) und Warteschlange (~30 FBOs).
   - *Grund für Nicht-Umsetzung:* Im Bestand wird `ClippingRectangle` bislang nur für Rechtecke mit kleinem Radius genutzt, nicht für runde Cover/Avatare. Ohne Live-Blick ist nicht sicher, ob `ClippingRectangle` auf Qt 6.12 bei allen Radien und skalierten `PathView`-Kacheln identisch geglättete Kanten liefert.
   - *Vorschlag:* Zunächst an `WallpaperManager.qml` (`Thumb`) live testen und Kantenqualität vergleichen; bei identischem Bild auf `WallpaperList` und `QueueRow` ausweiten.
3. **`DesktopScreen.qml` – `PanelWindow` bei leerer Szene (`shown.length === 0`) ausblenden**
   - *Potenzial:* Spart 2 `QSGRenderThread`s + 2 Vollbild-GL-Kontexte (~40–70 MB RAM), sobald eine Szene keine Widgets hat.
   - *Grund für Nicht-Umsetzung:* Der Code enthält explizit einen Workaround für einen Hyprland-0.57-Bug (`mappedUnderFs`), bei dem neu gemappte `WlrLayer.Bottom`-Fenster unter Vollbild dauerhaft `alpha 0` behalten. Häufiges Unmappen/Remappen beim Wallpaper-Wechsel birgt das Risiko unsichtbarer Widgets.
   - *Vorschlag:* Erst nach gezieltem Live-Test (Wallpaper-Wechsel zwischen leerer und belegter Szene während/nach Vollbild) umsetzen.
4. **Cava-Pause bei gesperrtem Bildschirm (`Lock.qml` ↔ `Bar.qml`)**
   - *Grund für Nicht-Umsetzung:* `Lock.qml` ist eine Instanz in `shell.qml`, kein Singleton; eine saubere Kopplung erfordert ein kleines Status-Singleton oder eine Property-Weitergabe über `shell.qml` (inkl. Prüfung, ob `LockMedia` bzw. `LockWidget` mit `VisualizerWidget` weiterhin Cava anfordert). Geringer Aufwand, aber lieber als bewusste Folgeänderung.
5. **`SettingsWindow.qml` – `keepAlive` für das Einstellungsfenster**
   - *Grund für Nicht-Umsetzung:* Das `FloatingWindow` bringt einen eigenen `QSGRenderThread` + GL-Kontext (~20–40 MB) mit und wird im Alltag selten kurz hintereinander geöffnet; sofortiges Entladen schont hier den Leerlauf-RAM sinnvoll.
6. **`Power.qml` `extraPoll` & `Recorder.qml` 30-s-`pidof`**
   - *Grund für Nicht-Umsetzung:* `extraPoll` liefert Akku-Warnungen und -Verlauf für KDE Connect und Arctis Nova Pro; Änderungen daran könnten Meldungen verzögern oder Verlaufslücken erzeugen. `Recorder.qml`s 30-s-Fallback kostet minimal und deckt extern gestartete Recorder ab.
7. **`ColorsPage.qml` (`Flow` + `Repeater`)**
   - *Grund für Nicht-Umsetzung:* Die Seite wird selten geöffnet und zählt typischerweise ~30–60 Kacheln; ein Umbau auf `GridView` innerhalb des kombinierten Scroll-Layouts (Kopf + Dynamisch-Karte + Schemata) wäre invasiv bei kleinem Nutzen.

---

## 6. Review

Geprueft wurde `git diff e503f91 9125af6` Datei fuer Datei. Massstab: keine
Funktion faellt weg, kein sichtbares Verhalten aendert sich. Was das nicht
sicher erfuellt und dafuer wenig bringt, ist zurueckgenommen.

### 6.1 Zurueckgenommen

| Aenderung | Grund |
| --- | --- |
| `LazyPanel.keepAlive` (30 s Warmhalten) samt `keepAlive`/`active: <x>.open` in `Notch.qml`, `Qt.callLater`-Fokus in `LauncherPanel`/`PowerPanel`/`ViewPanel`, `armed`-Reset in `PowerPanel`, `closeMenus()` in `SettingsTiles` | Aendert Verhalten: Ansichten behielten bis 30 s ihren Zustand (Scrollposition, aufgeklappte Eintraege, Unterseiten), Zeilen-Intros spielten beim Wiederoeffnen nicht mehr. Nutzen nur beim Wiederoeffnen binnen 30 s, im Leerlauf 0. Die Begleitaenderungen waren nur fuer das Warmhalten noetig. |
| Lazy-Unterseiten WLAN/Bluetooth/Ton in `Settings.qml` | Die Hoehe der Steuerung haengt an `WifiPanel.implicitHeight`, das die Statuszeile mitzaehlt (z. B. WLAN aus). Ohne geladene Unterseite waere die Karte niedriger und spraenge beim Oeffnen von WLAN. Ausserdem ginge der Zustand einer Unterseite beim Zurueckwechseln verloren. |
| 15-s-Cooldown und `scanOnly` in `Wallpapers.ensureLoaded()` | Bilder, die ausserhalb der Shell in den Ordner kommen (`wallmgr.py import` per CLI, Dateimanager), waeren beim Oeffnen binnen 15 s nicht sichtbar; ersetzte Dateien behielten alte Thumbs. Gespart wurden nur Hintergrundprozesse, die das Oeffnen nicht blockieren. |
| `Vpn.qml`: 10-min-`recheckTools` nur bei offener Kachel | Die VPN-Seite der Einstellungen zeigt `Vpn.statusText` ohne Kachel-Demand und haette eine nachinstallierte CLI nie erkannt. Nutzen: ein `sh` alle 10 min. |
| `Demand` fuer das Wetter-Plugin (`Main.qml`, `WeatherWidget.qml`) | Das Widget ist bei Vollbild bzw. Pause „fenster“ inaktiv; jedes Wieder-Aktivwerden haette den Poll mit `triggeredOnStart` neu gestartet, also mehr statt weniger `weather.py`-Starts. Ohne Widget lieferte der IPC-Status `null`. |
| `Osd.qml`: Fenster bei `osd.hover: false` unmappen | Bei der Live-Konfiguration (`osd.hover: true`) ohne Wirkung; bei `false` haette jede Anzeige ein neues Wayland-Surface gemappt (Verzoegerung im ersten Frame des Einfahrens). |
| Loader um Cover/Blur in `NowPlayingCard`, Ghost-Karte in `NowPlayingRow`, `mediaArt` in `Notch.qml` | Die Bilder (asynchron) wuerden bei jedem Auf-/Zuklappen neu geladen: kurz Platzhalter „music_note“, Blur springt ein. Unsichtbare `MultiEffect`s zeichnen ohnehin nicht, die Ersparnis ist minimal. |
| Loader um Kreismaske in `WallpaperPlane.qml` | Widerspricht dem dokumentierten Qt-Layer-Workaround an genau dieser Stelle; im Software-Renderer nicht pruefbar (keine Masken). Ersparnis hoechstens wenige MB. |
| Loader um `NotchBatteryRing` | Haette die Shapes bei jedem Zuklappen der Notch mitten in der Animation neu gebaut. Der billige Schutz `if (!ring.visible) return ""` in `buildPath()` bleibt. |

### 6.2 Korrigiert

- `Surface.qml`: Der Schatten-Loader hing an `shadow && shadowStrength > 0`. Die Notch blendet `shadowStrength` bei jedem Aufklappen ein, der `MultiEffect` waere also jedes Mal mitten in der Animation neu entstanden. Jetzt haengt er nur am festen `shadow`; `shadowStrength > 0` schaltet wie vorher `visible`. Flaechen mit `shadow: false` (Steuerung, OSD) sparen den Effekt weiter.

### 6.3 Behalten (geprueft)

| Aenderung | Erwarteter Nutzen |
| --- | --- |
| `bar.covered` (DPMS aus oder echtes Vollbild) + `Cava.demand` nur bei eingeklappter Notch bzw. sichtbarem Verbraucher (`wantsVisualizer` nur mit Jetzt-laeuft bzw. Medien-Ring) | Groesster Leerlauf-Hebel bei laufender Musik: `cava` (30 fps, ~17 MB) stoppt nach 5 s im Vollbild, bei DPMS aus und bei offenen Menues ohne Pegel. |
| `DesktopScreen.covered` inkl. `Idle.screensOff` | Desktop-Widgets (Visualiser, Matrix, Bonsai …) pausieren bei abgeschalteten Monitoren. |
| `VisualizerWidget`: `insel`-Zweig und `welle`-Shape per Loader | Bis zu 64 unsichtbare, 30x/s neu gebundene Balken je Widget entfallen bei Stil `kapseln`/`unten`/`welle`. Stil `insel` existiert weiter (Visualiser und Uhr). |
| `ClockWidget`: Freistehend- und Insel-Zweig per Loader | Ein ungenutzter Zweig samt Layer/Schatten weniger je Uhr. |
| `BatteryGlance` `visible: opacity > 0` | Verhindert die Dauer-Animation von `BatteryGlyph` bei eingeklappter Notch (`notch.batteries` + Laden). |
| `Surface`: Ohren/Konturen per Loader (feste `docked`/`dockedRight`) | Keine Pfadneuberechnung unsichtbarer Shapes beim Morph. |
| Launcher-Index, Favoriten-Set, Icon-Pfad-Cache | Oeffnen und Tippen im Launcher ohne `toLowerCase`/`join`/Sortieren ueber alle Apps; gleiche Reihenfolge (Punkte, dann Name). Der Index wird wie vorher bei jeder Aenderung von `DesktopEntries` (80 ms gesammelt) neu gebaut, neue Apps/geaenderte `.desktop` kommen also an. |
| `SettingsCard`: `movedIndex`, `rankMap`, `groupRank`, `catText` nur bei Suche | Gleiches Ergebnis, weniger Arbeit je Such-Tastendruck. |
| `HyprBinds.ensureOrigins()` nur im Tastenkuerzel-Editor | `SUPER+K` ohne Lua-Quell-Pipeline; `originOf`/`actionOf` nutzen nur `KeybindsEditor`/`CommandDetail`, die beide `ensureOrigins()` ausloesen. |
| `Notifications.demand` (30-s-Tick nur bei offenem Panel) | Altersangaben werden nur in `NotificationsPanel` angezeigt; beim Oeffnen sofort frisch. |
| `BonsaiWidget`-Timer nur aktiv | `onActiveChanged` holt verpasste Wechsel nach. |
| `SystemStats.cpuName` erst bei Bedarf | Ein Prozess weniger beim Start. |
| `DatePanel` ohne eigene `SystemClock` | Tages-Spalten rechnen nur noch um Mitternacht neu. |
| `IdleDim` per `LazyLoader` | Overlay-Fenster samt GL-Kontext existiert nur waehrend der Warnphase. |

### 6.4 Sandbox-Pruefung

- Alle 45 Zustaende aus `docs/mockups/menues-minimal/nachher/` neu gerendert (`notch-shot`, `settings-shot`, `lock-shot`, `desktop-shot`): pixelgleich mit `nachher/` und mit einem frischen Render von `e503f91`.
- Eigener Harness fuer Uhr (6 Stile) und Visualiser (4 Stile, `editing`): pixelgleich zu `e503f91`, Groessen identisch.
- Logs: gegenueber `e503f91` nur andere Zeilennummern/Zeitstempel; keine neuen Fehler, Warnungen oder Binding-Loops (der Loop `launcherOpen` in `Notch` besteht schon in `e503f91`).
- Volle `shell.qml` unter `sway` headless (pixman, 2 Ausgaben) in derselben bwrap-Sandbox: laedt fehlerfrei, Log identisch zu `e503f91`. Messung nach 40 s Ruhe, 30 s: RSS 594/632 MB (vorher) gegen 614/621 MB (nachher), je 11 Threads, 0–1 Ticks. Ohne Musik, Hyprland und GL-Render-Threads misst die Sandbox die Hebel nicht; die Werte liegen im Rauschen.

### 6.5 Live zu pruefen

1. Musik an: eingeklappte Notch zeigt Pegel; Launcher bzw. Steuerung >6 s offen → `cava` endet, beim Schliessen laufen die Pegel wieder an (kurz flach, bis `cava` startet). Uebersicht mit Jetzt-laeuft und Medien-Menue mit Ring zeigen Pegel.
2. Vollbild (F11, Spiel) >6 s → `cava` endet; nach Verlassen laufen die Pegel wieder. Monitor per DPMS aus → `cava` endet, Desktop-Widgets pausieren, nach dem Aufwachen laufen sie wieder.
3. Idle-Warnung: Bildschirm dunkelt weich ab, hellt bei Bewegung weich auf; mehrmals hintereinander ausloesen.
4. Launcher: Reihenfolge, Favoriten, Suche, Icons wie vorher; eine App installieren bzw. eine `.desktop` aendern → erscheint ohne Neustart.
5. `SUPER+K` zeigt alle Kuerzel; Einstellungen → Tastenkuerzel: Herkunft/Aktion eines Befehls werden angezeigt.
6. `SUPER+N`: Altersangaben stimmen beim Oeffnen und laufen weiter, solange offen.
7. `notch.batteries` bei ladendem Geraet: Akkus in der Uebersicht; Ring-Stil ein-/ausgeklappt.
8. Kalender der Notch nach Mitternacht: „heute“ wechselt.
9. Desktop-Uhr und -Visualiser in allen Stilen: Schatten/Masken (zeichnet die Sandbox nicht).
10. Nachmessung: RSS, Threads (`/proc/<pid>/task/*/comm`), Leerlauf-CPU ueber 30 s, mit und ohne Musik.
