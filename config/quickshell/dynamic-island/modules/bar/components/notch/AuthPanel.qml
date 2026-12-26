pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

import qs
import qs.modules.services.auth
import qs.modules.services.config
import qs.modules.widgets
import qs.modules.settings.system
import qs.modules.services.user

Item {
    id: panel

    property real topOffset: 0
    property real cardRadius: 18
    property real inset: 2
    property bool active: false
    // AuthFlow von polkit oder AskRequest (SSH), nur letztere hat `kind`
    property var flow: null

    readonly property bool ssh: (flow?.kind ?? "") !== ""
    readonly property bool notice: flow?.kind === "notice"
    readonly property bool yesNo: Auth.isYesNo(flow)
    readonly property bool hasField: !notice && !yesNo

    readonly property real outerWidth: implicitWidth + inset * 2
    readonly property real outerHeight: implicitHeight + inset
    readonly property alias maxOuterHeight: panel.outerHeight

    implicitWidth: 440
    implicitHeight: buttons.y + buttons.height + 18

    // Mehrzeilige Meldung ragt unter den Kreis
    readonly property real headingOverhang: Math.max(0, heading.y + heading.height - shield.y - shield.height)

    // Fehlschlag: rot + schuetteln wie im Lock; Pruefen: Punkte als Welle
    property bool failed: false
    property bool checking: false

    anchors {
        left: parent.left
        right: parent.right
        leftMargin: inset
        rightMargin: inset
    }
    y: topOffset

    // Per LazyPanel entsteht die Ansicht bereits aktiv – dann gibt es kein
    // Wechsel-Signal, die Startarbeit (Fokus, Suchfeld) wird nachgeholt
    Component.onCompleted: if (panel.active) Qt.callLater(panel.activeChanged)

    onActiveChanged: reset()
    // Die naechste Abfrage loest die vorige ab, ohne dass die Karte zugeht
    onFlowChanged: if (active && flow) reset()

    // Waehrend der Sperre (Auth.locked) liegt der Fokus hier und schluckt alles
    Keys.onPressed: event => {
        if (Auth.locked) {
            Auth.extendLock();
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape) {
            panel.flow?.cancelAuthenticationRequest();
            event.accepted = true;
        }
    }

    // Kopf wie ein Eintrag der Einstellungs-Leiste: Symbol im 38-px-Kreis,
    // daneben die polkit-Meldung (sagt schon, wofuer – kein eigener Titel)
    Rectangle {
        id: shield

        anchors {
            left: parent.left
            top: parent.top
            leftMargin: 20
            topMargin: 18
        }
        width: 38
        height: 38
        radius: 19
        color: Colors.alpha(Colors.primary, 0.18)

        Text {
            anchors.centerIn: parent
            text: panel.ssh ? "key" : "shield_lock"
            color: Colors.primary
            font.family: "Material Symbols Outlined"
            font.pixelSize: 20
            // ungefuellt: gefuellt stanzt Material Symbols das Schloss als Loch aus
            font.variableAxes: { "wght": 500 }
        }
    }

    Column {
        id: heading

        anchors {
            left: shield.right
            right: parent.right
            leftMargin: 12
            rightMargin: 20
        }
        // Ein-/Zweizeiler mittig am Kreis, hoehere Bloecke buendig oben statt darueber hinaus
        y: shield.y + Math.max(0, (shield.height - height) / 2)
        spacing: 2

        Text {
            id: message

            width: parent.width
            text: panel.flow?.message || I18n.tr("Eine Anwendung benötigt zusätzliche Berechtigungen.")
            color: Colors.fgSurface
            font.family: Config.font
            font.pixelSize: 13
            textFormat: Text.PlainText
            // Die Meldung ist der freizugebende Befehl: lange Pfade umbrechen, nicht kuerzen
            wrapMode: Text.Wrap
            // Unbekannte SSH-Fragen stehen ganz da
            maximumLineCount: panel.ssh ? 30 : 6
            elide: Text.ElideRight
        }

        // Nur wenn nicht das eigene Konto gefragt ist (z. B. root)
        Text {
            width: parent.width
            visible: text !== ""
            text: panel.flow?.selectedIdentity && !panel.ownIdentity(panel.flow.selectedIdentity)
                ? I18n.tr("Als %1").arg(panel.flow.selectedIdentity.displayName) : ""
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 11
            elide: Text.ElideRight
        }

        // SSH: welches Programm fragt
        Text {
            width: parent.width
            visible: text !== ""
            text: panel.flow?.program ? I18n.tr("Gefragt von %1").arg(panel.flow.program) : ""
            textFormat: Text.PlainText
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }

    // SSH: Fingerabdruck und Ziel, ueber die volle Breite und nie gekuerzt
    Item {
        id: detail

        readonly property string text: panel.flow?.detail ?? ""

        anchors {
            left: parent.left
            right: parent.right
            top: shield.bottom
            leftMargin: 20
            rightMargin: 20
            topMargin: panel.headingOverhang
        }
        height: text !== "" ? detailText.implicitHeight + 12 : 0

        Text {
            id: detailText

            y: 12
            width: parent.width
            visible: detail.text !== ""
            text: detail.text
            textFormat: Text.PlainText
            color: Colors.fgSurface
            font.family: Config.font
            font.pixelSize: 12
            wrapMode: Text.Wrap
        }
    }

    // Wie das Passwortfeld des Sperrbildschirms: Punkte-Pille
    PasswordField {
        id: password

        anchors {
            left: parent.left
            right: parent.right
            top: detail.bottom
            leftMargin: 20
            rightMargin: 20
            topMargin: panel.hasField ? 16 : 0
        }
        visible: panel.hasField
        height: panel.hasField ? implicitHeight : 0
        enabled: (panel.flow?.isResponseRequired ?? false) && !Auth.locked
        reveal: panel.flow?.responseVisible ?? false
        error: panel.failed
        checking: panel.checking
        placeholder: panel.checking ? ""
            : panel.flow?.isResponseRequired
                ? panel.promptText((panel.flow.inputPrompt ?? "").replace(/:\s*$/, ""))
                : I18n.tr("Authentifizierung wird vorbereitet…")
        onTextChanged: if (text !== "") panel.failed = false
        onAccepted: panel.submit()
    }

    Text {
        id: supplementary
        font.family: Config.font
        anchors {
            left: password.left
            right: password.right
            top: password.bottom
            topMargin: text !== "" ? 6 : 0
        }
        height: text !== "" ? 16 : 0
        horizontalAlignment: Text.AlignHCenter
        text: panel.flow?.supplementaryMessage || (panel.failed ? panel.flow?.failText ?? I18n.tr("Falsches Passwort") : "")
        color: panel.flow?.supplementaryIsError || panel.failed ? Colors.error : Colors.fgSurfaceVariant
        font.pixelSize: 11
        font.weight: Font.Medium
        elide: Text.ElideRight
    }

    // Textknoepfe wie in den Einstellungen: Abbrechen links, Bestaetigen rechts
    Item {
        id: buttons

        anchors {
            left: parent.left
            right: parent.right
            top: supplementary.bottom
            leftMargin: 20
            rightMargin: 20
            topMargin: 14
        }
        height: confirm.height

        // Beide gleich breit, egal wie lang die Beschriftung ist
        TextButton {
            id: cancel

            anchors.left: parent.left
            width: Math.max(cancel.implicitWidth, confirm.implicitWidth)
            tonal: true
            label: panel.notice ? I18n.tr("Schließen") : panel.yesNo ? I18n.tr("Nein") : I18n.tr("Abbrechen")
            enabled: !Auth.locked
            border.width: activeFocus ? 2 : 0
            border.color: Colors.alpha(Colors.primary, 0.8)
            onClicked: panel.flow?.cancelAuthenticationRequest()

            // Nur bei Ja/Nein im Fokus (takeFocus)
            KeyNavigation.tab: confirm
            KeyNavigation.backtab: confirm
            Keys.onPressed: event => panel.pressButton(event, cancel)
        }

        TextButton {
            id: confirm

            anchors.right: parent.right
            width: cancel.width
            filled: true
            visible: !panel.notice
            label: panel.yesNo ? I18n.tr("Ja") : I18n.tr("Bestätigen")
            enabled: (panel.flow?.isResponseRequired ?? false) && !panel.checking && !Auth.locked
            // Auf der gefuellten Flaeche waere primary unsichtbar
            border.width: activeFocus ? 2 : 0
            border.color: Colors.fgSurface
            onClicked: panel.submit()

            KeyNavigation.tab: cancel
            KeyNavigation.backtab: cancel
            Keys.onPressed: event => panel.pressButton(event, confirm)
        }
    }

    Connections {
        target: panel.flow
        enabled: panel.active
        // AskRequest meldet Fehler ueber `retry`
        ignoreUnknownSignals: true

        function onIsResponseRequiredChanged(): void {
            if (panel.flow?.isResponseRequired) {
                panel.checking = false;
                password.clear();
                Qt.callLater(panel.takeFocus);
            }
        }

        function onAuthenticationFailed(): void {
            panel.checking = false;
            panel.failed = true;
            password.clear();
            password.shake();
            Qt.callLater(panel.takeFocus);
        }
    }

    Connections {
        target: Auth

        function onLockedChanged(): void {
            Qt.callLater(panel.takeFocus);
        }
    }

    function reset(): void {
        password.clear();
        panel.failed = panel.flow?.retry ?? false;
        panel.checking = false;
        if (panel.failed)
            password.shake();
        if (active)
            Qt.callLater(panel.takeFocus);
    }

    // Erst im naechsten Durchlauf, dann passt hasField zur neuen Abfrage
    function takeFocus(): void {
        if (Auth.locked)
            forceActiveFocus();
        else if (hasField)
            password.forceActiveFocus();
        else if (yesNo)
            cancel.forceActiveFocus();
        else
            forceActiveFocus();
    }

    // Enter und Leertaste loesen nur den Knopf mit dem Fokus aus
    function pressButton(event: var, button: var): void {
        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter && event.key !== Qt.Key_Space)
            return;
        event.accepted = true;
        if (button.enabled && !event.isAutoRepeat)
            button.clicked();
    }

    // polkit nennt das eigene Konto mal per Login, mal per Klarname
    function ownIdentity(id: var): bool {
        const name = id.displayName ?? "";
        return name === User.user || (User.name !== "" && name === User.name)
            || (id.string ?? "") === "unix-user:" + User.user;
    }

    // PAM fragt in der Systemsprache; das uebliche "Password" folgt der Shell-Sprache
    function promptText(prompt: string): string {
        return prompt === "" || /^passwor[dt]$/i.test(prompt) ? I18n.tr("Passwort") : prompt;
    }

    function submit(): void {
        if (!flow?.isResponseRequired || Auth.locked)
            return;

        // Zuerst: nach der Antwort kann schon die naechste Abfrage hier stehen
        panel.checking = true;
        flow.submit(password.text);
    }
}
