pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.settings
import qs.modules.settings.system

// Seite "Kalender" des Plugins google-calendar (Manifest `pages`, sidebar).
// Zeichnet ihre Gruppen selbst im Stil von GroupCard und SettingsRow:
// Google-Konto (Zugangsdatei, Anmeldung, Konto, Abmelden mit Rueckfrage),
// Anzeigen (je Kalender Farbpunkt und Schalter, nur angemeldet) und
// Erinnerungen (Schalter und Vorlaufzeit, nur angemeldet).
Item {
    id: page

    required property var plugin
    // Von SettingsState.openPage; hier nicht benutzt, aber vom Loader gesetzt
    property var args: ({})

    readonly property var svc: page.plugin ? page.plugin.main : null

    // Zustand des Dienstes, mit sicheren Vorgaben solange er fehlt
    readonly property string svcState: page.svc?.state ?? "setup"
    readonly property string error: page.svc?.error ?? ""
    readonly property real updated: page.svc?.updated ?? 0
    readonly property string account: page.svc?.account ?? ""
    readonly property string clientError: page.svc?.clientError ?? ""
    readonly property bool reminders: page.svc?.reminders ?? true
    readonly property string lead: page.svc?.lead ?? "google"

    // Angemeldet = Konto vorhanden (auch abgelaufene Anmeldung); dann stehen
    // Anzeigen und Erinnerungen mit dem letzten Stand da
    readonly property bool signedIn: page.svcState === "ok" || page.svcState === "auth"

    // Kalenderliste aus dem Dienst; bei abgelaufener Anmeldung nach dem Start
    // holt die Seite sie einmal aus dem Cache des Helfers
    property var extraCalendars: []
    property bool calendarsAsked: false
    readonly property var calendars: {
        const live = page.svc?.calendars;
        if (Array.isArray(live) && live.length > 0)
            return live;
        return page.extraCalendars;
    }

    // Rueckfrage "Abmelden?" in der Kontozeile
    property bool logoutAsk: false

    function clockText(ms: real): string {
        if (!ms || ms <= 0)
            return "–";
        const d = new Date(ms);
        return String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0");
    }

    function syncText(): string {
        if (page.error === "network")
            return I18n.tr("Kein Netz, Stand von %1").arg(page.clockText(page.updated));
        if (page.error === "api")
            return I18n.tr("Google antwortet nicht, Stand von %1").arg(page.clockText(page.updated));
        return I18n.tr("Abgeglichen um %1").arg(page.clockText(page.updated));
    }

    function clientSubtitle(): string {
        if (page.clientError !== "")
            return I18n.tr("Keine Desktop-Client-Datei");
        if (page.svcState === "setup")
            return I18n.tr("Desktop-Client aus der Google Cloud Console");
        return I18n.tr("Hinterlegt");
    }

    function loginSubtitle(): string {
        return page.svcState === "waiting" ? I18n.tr("Warte auf den Browser…") : I18n.tr("Öffnet den Browser");
    }

    function leadLabel(value: var): string {
        switch (String(value)) {
        case "google": return I18n.tr("Wie in Google");
        case "0": return I18n.tr("Zum Beginn");
        case "5": return I18n.tr("5 Minuten");
        case "10": return I18n.tr("10 Minuten");
        case "15": return I18n.tr("15 Minuten");
        case "30": return I18n.tr("30 Minuten");
        default: return I18n.tr("Wie in Google");
        }
    }

    // Kalenderliste einmal holen, wenn der Dienst nach dem Start (noch) keine
    // im Speicher hat (z. B. abgelaufene Anmeldung mit Cache)
    function ensureCalendars(): void {
        if (page.calendarsAsked || !page.svc)
            return;
        if (!page.signedIn)
            return;
        if ((page.svc.calendars?.length ?? 0) > 0)
            return;
        page.calendarsAsked = true;
        page.svc.request("calendars", {}, res => {
            if (!res?.ok) {
                page.calendarsAsked = false;
                return;
            }
            if (Array.isArray(res.calendars) && page.extraCalendars.length === 0)
                page.extraCalendars = res.calendars;
        });
    }

    function toggleCalendar(id: string, on: bool): void {
        if (!page.svc)
            return;
        if (page.extraCalendars.length > 0) {
            // Erst nach der Bestaetigung des Helfers umschalten; schlaegt
            // `show` fehl, bleibt der Schalter auf dem alten Stand
            page.svc.request("show", { calendar: id, on: on }, res => {
                if (!res?.ok)
                    return;
                page.extraCalendars = page.extraCalendars.map(c => c.id === id
                    ? Object.assign({}, c, { shown: on })
                    : c);
            });
            return;
        }
        page.svc.setShown(id, on);
    }

    onVisibleChanged: if (!visible) page.logoutAsk = false
    onSvcStateChanged: page.ensureCalendars()

    Component.onCompleted: page.ensureCalendars()

    Connections {
        target: page.svc

        function onStateChanged(): void {
            page.logoutAsk = false;
            if (!page.signedIn) {
                page.extraCalendars = [];
                page.calendarsAsked = false;
            }
            page.ensureCalendars();
        }

        function onCalendarsChanged(): void {
            if ((page.svc?.calendars?.length ?? 0) > 0)
                page.extraCalendars = [];
        }
    }

    Flickable {
        id: flick

        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: content.y + content.implicitHeight + 24
        boundsBehavior: Flickable.StopAtBounds
        interactive: false

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

            onWheel: event => {
                const angle = event.angleDelta.y + event.angleDelta.x;
                const pixels = event.pixelDelta.y + event.pixelDelta.x;
                const delta = angle !== 0 ? angle / 120 : pixels / 40;
                const max = Math.max(0, flick.contentHeight - flick.height);
                flick.contentY = Math.max(0, Math.min(max, flick.contentY - delta * 60));
                event.accepted = true;
            }
        }

        Column {
            id: content

            width: Math.min(760, flick.width)
            x: (flick.width - width) / 2 - 2
            y: 7
            spacing: 22

            // ---- Gruppe "Google-Konto" ----
            Item {
                id: accountGroup

                width: parent.width
                height: accountHeading.implicitHeight + 8 + accountBox.height

                Text {
                    id: accountHeading

                    leftPadding: 4
                    text: I18n.tr("Google-Konto")
                    color: Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    id: accountBox

                    y: accountHeading.implicitHeight + 8
                    width: parent.width
                    height: accountRows.implicitHeight
                    radius: 16
                    color: Colors.alpha(Colors.fgSurface, 0.04)

                    Column {
                        id: accountRows

                        width: parent.width

                        // Zeile "Zugangsdatei": nur ohne Konto (auch waehrend der Anmeldung)
                        Item {
                            id: fileRow

                            width: parent.width
                            height: 60
                            visible: !page.signedIn

                            Column {
                                anchors {
                                    left: parent.left
                                    leftMargin: 16
                                    right: fileButton.left
                                    rightMargin: 8
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: I18n.tr("Zugangsdatei")
                                    color: Colors.fgSurface
                                    font.family: Config.font
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: page.clientSubtitle()
                                    color: page.clientError !== "" ? Colors.error : Colors.fgSurfaceVariant
                                    font.family: Config.font
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            TextButton {
                                id: fileButton

                                anchors {
                                    right: parent.right
                                    rightMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                label: I18n.tr("Datei wählen")
                                enabled: page.svcState !== "waiting"
                                onClicked: if (page.svc)
                                    page.svc.pickClient()
                            }
                        }

                        // Zeile "Anmeldung": Anmelden bzw. waehrend der Anmeldung Abbrechen
                        Item {
                            id: loginRow

                            width: parent.width
                            height: 60
                            visible: !page.signedIn

                            Rectangle {
                                x: 16
                                width: parent.width - 32
                                height: 1
                                color: Colors.alpha(Colors.outline, 0.15)
                            }

                            Column {
                                anchors {
                                    left: parent.left
                                    leftMargin: 16
                                    right: loginButton.left
                                    rightMargin: 8
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: I18n.tr("Anmeldung")
                                    color: Colors.fgSurface
                                    font.family: Config.font
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: page.loginSubtitle()
                                    color: Colors.fgSurfaceVariant
                                    font.family: Config.font
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            TextButton {
                                id: loginButton

                                anchors {
                                    right: parent.right
                                    rightMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                label: page.svcState === "waiting" ? I18n.tr("Abbrechen") : I18n.tr("Anmelden")
                                filled: page.svcState !== "waiting"
                                enabled: page.svcState === "waiting" || page.svcState === "signedout"
                                onClicked: {
                                    if (!page.svc)
                                        return;
                                    if (page.svcState === "waiting")
                                        page.svc.cancelLogin();
                                    else
                                        page.svc.login();
                                }
                            }
                        }

                        // Zeile "Konto" (angemeldet): Adresse, Stand des Abgleichs, ⋮
                        Item {
                            id: accountRow

                            width: parent.width
                            height: 60
                            visible: page.svcState === "ok" && !page.logoutAsk

                            Column {
                                anchors {
                                    left: parent.left
                                    leftMargin: 16
                                    right: accountMenu.left
                                    rightMargin: 8
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: page.account
                                    color: Colors.fgSurface
                                    font.family: Config.font
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: page.syncText()
                                    color: Colors.fgSurfaceVariant
                                    font.family: Config.font
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            SettingsMenuButton {
                                id: accountMenu

                                anchors {
                                    right: parent.right
                                    rightMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                entries: [
                                    { text: I18n.tr("Jetzt abgleichen"), icon: "sync", action: () => {
                                        if (page.svc)
                                            page.svc.syncNow();
                                    } },
                                    { separator: true },
                                    { text: I18n.tr("Abmelden"), icon: "logout", danger: true, action: () => page.logoutAsk = true }
                                ]
                            }
                        }

                        // Rueckfrage "Abmelden?" an Ort und Stelle: sicher links, gefaehrlich rechts
                        Item {
                            id: logoutRow

                            width: parent.width
                            height: 50
                            visible: page.svcState === "ok" && page.logoutAsk

                            Text {
                                anchors {
                                    left: parent.left
                                    leftMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                text: I18n.tr("Abmelden?")
                                color: Colors.fgSurface
                                font.family: Config.font
                                font.pixelSize: 13
                            }

                            Row {
                                anchors {
                                    right: parent.right
                                    rightMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 8

                                TextButton {
                                    label: I18n.tr("Abbrechen")
                                    onClicked: page.logoutAsk = false
                                }

                                TextButton {
                                    label: I18n.tr("Abmelden")
                                    filled: true
                                    danger: true
                                    onClicked: {
                                        page.logoutAsk = false;
                                        if (page.svc)
                                            page.svc.logout();
                                    }
                                }
                            }
                        }

                        // Zeile "Konto" (Anmeldung abgelaufen): Adresse, error-Zeile, Neu anmelden
                        Item {
                            id: expiredRow

                            width: parent.width
                            height: 60
                            visible: page.svcState === "auth"

                            Column {
                                anchors {
                                    left: parent.left
                                    leftMargin: 16
                                    right: renewButton.left
                                    rightMargin: 8
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: page.account
                                    color: Colors.fgSurface
                                    font.family: Config.font
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: I18n.tr("Anmeldung abgelaufen")
                                    color: Colors.error
                                    font.family: Config.font
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            TextButton {
                                id: renewButton

                                anchors {
                                    right: parent.right
                                    rightMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                label: I18n.tr("Neu anmelden")
                                filled: true
                                onClicked: if (page.svc)
                                    page.svc.login()
                            }
                        }
                    }
                }
            }

            // ---- Gruppe "Anzeigen" (nur angemeldet) ----
            Item {
                id: calendarsGroup

                width: parent.width
                visible: page.signedIn && page.calendars.length > 0
                height: visible ? calendarsHeading.implicitHeight + 8 + calendarsBox.height : 0

                Text {
                    id: calendarsHeading

                    leftPadding: 4
                    text: I18n.tr("Anzeigen", "calendar")
                    color: Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    id: calendarsBox

                    y: calendarsHeading.implicitHeight + 8
                    width: parent.width
                    height: calendarsColumn.implicitHeight
                    radius: 16
                    color: Colors.alpha(Colors.fgSurface, 0.04)

                    Column {
                        id: calendarsColumn

                        width: parent.width

                        Repeater {
                            model: page.calendars

                            Item {
                                id: calendarRow

                                required property var modelData
                                required property int index

                                width: calendarsColumn.width
                                height: 50

                                Rectangle {
                                    visible: calendarRow.index > 0
                                    x: 16
                                    width: parent.width - 32
                                    height: 1
                                    color: Colors.alpha(Colors.outline, 0.15)
                                }

                                Rectangle {
                                    id: calendarDot

                                    anchors {
                                        left: parent.left
                                        leftMargin: 16
                                        verticalCenter: parent.verticalCenter
                                    }
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: calendarRow.modelData.color && calendarRow.modelData.color !== ""
                                           ? calendarRow.modelData.color
                                           : Colors.fgSurfaceVariant
                                }

                                Text {
                                    anchors {
                                        left: calendarDot.right
                                        leftMargin: 10
                                        right: calendarSwitch.left
                                        rightMargin: 10
                                        verticalCenter: parent.verticalCenter
                                    }
                                    text: calendarRow.modelData.name
                                    color: Colors.fgSurface
                                    font.family: Config.font
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                }

                                SettingsSwitch {
                                    id: calendarSwitch

                                    anchors {
                                        right: parent.right
                                        rightMargin: 16
                                        verticalCenter: parent.verticalCenter
                                    }
                                    checked: calendarRow.modelData.shown === true
                                    onToggled: page.toggleCalendar(calendarRow.modelData.id, !calendarSwitch.checked)
                                }
                            }
                        }
                    }
                }
            }

            // ---- Gruppe "Erinnerungen" (nur angemeldet) ----
            Item {
                id: remindersGroup

                width: parent.width
                visible: page.signedIn
                height: visible ? remindersHeading.implicitHeight + 8 + remindersBox.height : 0

                Text {
                    id: remindersHeading

                    leftPadding: 4
                    text: I18n.tr("Erinnerungen")
                    color: Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    id: remindersBox

                    y: remindersHeading.implicitHeight + 8
                    width: parent.width
                    height: remindersColumn.implicitHeight
                    radius: 16
                    color: Colors.alpha(Colors.fgSurface, 0.04)

                    Column {
                        id: remindersColumn

                        width: parent.width

                        Item {
                            width: parent.width
                            height: 50

                            Text {
                                anchors {
                                    left: parent.left
                                    leftMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                text: I18n.tr("Erinnerungen")
                                color: Colors.fgSurface
                                font.family: Config.font
                                font.pixelSize: 13
                            }

                            SettingsSwitch {
                                id: remindersSwitch

                                anchors {
                                    right: parent.right
                                    rightMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                checked: page.reminders
                                onToggled: if (page.svc)
                                    page.svc.setReminders(!remindersSwitch.checked)
                            }
                        }

                        Item {
                            width: parent.width
                            height: 50

                            Rectangle {
                                x: 16
                                width: parent.width - 32
                                height: 1
                                color: Colors.alpha(Colors.outline, 0.15)
                            }

                            Text {
                                anchors {
                                    left: parent.left
                                    leftMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                text: I18n.tr("Vorlaufzeit")
                                color: Colors.fgSurface
                                font.family: Config.font
                                font.pixelSize: 13
                            }

                            SettingsDropdown {
                                anchors {
                                    right: parent.right
                                    rightMargin: 16
                                    verticalCenter: parent.verticalCenter
                                }
                                width: implicitWidth
                                maxWidth: 180
                                options: ["google", "0", "5", "10", "15", "30"]
                                current: page.lead
                                labelOf: v => page.leadLabel(v)
                                onPicked: v => {
                                    if (page.svc)
                                        page.svc.setLead(String(v));
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
