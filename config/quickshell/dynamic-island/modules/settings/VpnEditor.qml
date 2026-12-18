pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.widgets
import qs.modules.services.config
import qs.modules.services.vpn
import qs.modules.settings.account
import qs.modules.settings.system

// Block unter "VPN > VPN-Anbieter" (Config.meta editor "vpn"): das Register
// aus services/vpn/Vpn.qml als Karten – eingebaute nur mit Status, eigene
// mit Menue zum Bearbeiten und Loeschen – darunter "Anbieter hinzufuegen"
// und das Formular (Vorlage, Name, Symbol, Befehle, Regex, Probelauf).
// Gespeichert wird ueber Vpn.addCustom/updateCustom/removeCustom in
// Config.vpn.custom.
Column {
    id: editor

    spacing: 6
    bottomPadding: 8

    // ---- Zustand ----
    property bool formOpen: false
    // id des eigenen Anbieters im Formular, "" = neuer Anbieter
    property string editing: ""
    // id, deren Loeschen gerade bestaetigt werden will (3 s, dann wieder scharf)
    property string trashArmed: ""

    property string fName: ""
    property string fIcon: "vpn_key"
    property string fConnect: ""
    property string fDisconnect: ""
    property string fStatus: ""
    property string fRegex: ""

    // Fehlermeldung eines ungueltigen Regex, "" = in Ordnung. Ein kaputter
    // Regex passte nie – speichern liesse den Anbieter ewig "getrennt" zeigen
    readonly property string regexError: Vpn.regexError(editor.fRegex)
    readonly property string regexErrorText: editor.regexError !== ""
        ? I18n.tr("Ungültiger Ausdruck: %1").arg(editor.regexError) : ""
    readonly property bool canSave: editor.fName.trim() !== "" && editor.fConnect.trim() !== "" && editor.regexError === ""
    readonly property bool canTest: editor.fStatus.trim() !== "" && !(Vpn.testResult?.running ?? false)

    // Ein altes Testergebnis gehoert zu den alten Feldern – beim Tippen weg
    onFStatusChanged: if (editor.formOpen) Vpn.clearTest()
    onFRegexChanged: if (editor.formOpen) Vpn.clearTest()

    // "Eigenen Anbieter hinzufügen…" aus dem Kachel-Menue (Vpn.requestAdd):
    // Formular gleich offen – beim Entstehen und, falls die Karte schon
    // offen ist, bei einer neuen Anforderung
    Component.onCompleted: if (Vpn.takeAddRequest()) editor.openForm("", null)

    Connections {
        target: Vpn

        function onAddRequestedAtChanged(): void {
            if (Vpn.addRequestedAt > 0 && Vpn.takeAddRequest())
                editor.openForm("", null);
        }
    }

    readonly property var icons: ["vpn_key", "shield", "lock", "public", "wifi_lock", "security", "dns", "travel_explore"]

    // Vorlagen fuers Formular – Befehle sind Vorschlaege, die man anpasst
    readonly property var presets: [
        {
            title: "WireGuard", icon: "shield", name: "WireGuard",
            connect: "wg-quick up wg0", disconnect: "wg-quick down wg0",
            status: "ip link show wg0", connectedRegex: "wg0"
        },
        {
            title: "Tailscale", icon: "dns", name: "Tailscale",
            connect: "tailscale up", disconnect: "tailscale down",
            status: "tailscale status", connectedRegex: "100\\.\\d+\\.\\d+\\.\\d+"
        },
        {
            title: "NetworkManager", icon: "public", name: "NetworkManager-VPN",
            connect: "nmcli con up id \"VPN\"", disconnect: "nmcli con down id \"VPN\"",
            status: "nmcli -t -f NAME,TYPE con show --active", connectedRegex: "vpn|wireguard"
        }
    ]

    function openForm(id: string, values: var): void {
        editor.editing = id;
        editor.fName = String(values?.name ?? "");
        editor.fIcon = String(values?.icon ?? "") || "vpn_key";
        editor.fConnect = String(values?.connect ?? "");
        editor.fDisconnect = String(values?.disconnect ?? "");
        editor.fStatus = String(values?.status ?? "");
        editor.fRegex = String(values?.connectedRegex ?? "");
        editor.trashArmed = "";
        Vpn.clearTest();
        editor.formOpen = true;
        // Formular oeffnet sich unterhalb der Anbieterliste: Karte bis zum
        // unteren Ende des VPN-Abschnitts nachfuehren
        SettingsState.reveal("vpn", "", true);
    }

    function closeForm(): void {
        editor.formOpen = false;
        editor.editing = "";
        editor.trashArmed = "";
        Vpn.clearTest();
    }

    function save(): void {
        if (!editor.canSave)
            return;
        const obj = {
            name: editor.fName, icon: editor.fIcon, connect: editor.fConnect,
            disconnect: editor.fDisconnect, status: editor.fStatus, connectedRegex: editor.fRegex
        };
        if (editor.editing === "") {
            const id = Vpn.addCustom(obj);
            // Gleich benutzen – aber keinen laufenden Tunnel dafuer kappen
            if (!Vpn.connected)
                Vpn.selectProvider(id);
        } else {
            Vpn.updateCustom(editor.editing, obj);
        }
        editor.closeForm();
    }

    function armTrash(id: string): void {
        editor.trashArmed = id;
        disarmTrash.restart();
    }

    function removeProvider(id: string): void {
        editor.trashArmed = "";
        if (editor.editing === id)
            editor.closeForm();
        Vpn.removeCustom(id);
    }

    Timer {
        id: disarmTrash

        interval: 6000
        onTriggered: editor.trashArmed = ""
    }

    // ================= Register =================

    Repeater {
        model: Vpn.providers

        Rectangle {
            id: prow

            required property var modelData
            readonly property string pid: String(prow.modelData.id)
            readonly property bool selected: Vpn.provider === prow.pid
            readonly property bool custom: !prow.modelData.builtin
            readonly property bool installed: prow.modelData.available === true
            readonly property var def: prow.custom ? Vpn.definition(prow.pid) : null
            readonly property bool armed: editor.trashArmed === prow.pid

            width: editor.width
            height: 46
            radius: 10
            color: prow.selected ? Colors.alpha(Colors.primary, 0.1)
                 : rowHover.hovered ? Colors.alpha(Colors.fgSurface, 0.05) : "transparent"
            border.width: 1
            border.color: prow.selected ? Colors.alpha(Colors.primary, 0.35) : "transparent"

            Behavior on color {
                ColorAnimation { duration: Appearance.fadeDuration }
            }
            Behavior on border.color {
                ColorAnimation { duration: Appearance.fadeDuration }
            }

            HoverHandler {
                id: rowHover

                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                onTapped: if (!prow.armed) Vpn.selectProvider(prow.pid)
            }

            Rectangle {
                id: iconBubble

                anchors {
                    left: parent.left
                    leftMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                width: 30
                height: 30
                radius: 15
                color: prow.selected ? Colors.alpha(Colors.primary, 0.2) : Colors.alpha(Colors.fgSurface, 0.08)

                Behavior on color {
                    ColorAnimation { duration: Appearance.fadeDuration }
                }

                Text {
                    anchors.centerIn: parent
                    text: prow.modelData.icon
                    color: prow.selected ? Colors.primary : Colors.fgBackground
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 17
                }
            }

            Column {
                anchors {
                    left: iconBubble.right
                    leftMargin: 10
                    right: actions.left
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                spacing: 1

                Text {
                    width: parent.width
                    text: prow.modelData.name
                    color: Colors.fgSurface
                    font.family: Config.font
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: prow.installed ? "" : I18n.tr("Nicht installiert")
                    color: Colors.secondary
                    font.family: Config.font
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }

            Row {
                id: actions

                anchors {
                    right: parent.right
                    rightMargin: 10
                    verticalCenter: parent.verticalCenter
                }
                spacing: 6

                // Rueckfrage zum Loeschen direkt in der Zeile
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: prow.armed
                    text: I18n.tr("Wirklich löschen?")
                    color: Colors.fgSurface
                    font.family: Config.font
                    font.pixelSize: 12
                }

                TextButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: prow.armed
                    label: I18n.tr("Abbrechen")
                    onClicked: editor.trashArmed = ""
                }

                TextButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: prow.armed
                    label: I18n.tr("Löschen")
                    filled: true
                    danger: true
                    onClicked: editor.removeProvider(prow.pid)
                }

                // Status nur beim gewaehlten Anbieter – nur den fragt der Dienst
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: prow.selected && !prow.armed
                    width: statusLabel.implicitWidth + 16
                    height: 22
                    radius: 11
                    color: Vpn.connected ? Colors.alpha(Colors.primary, 0.18) : Colors.alpha(Colors.fgSurface, 0.08)

                    Behavior on color {
                        ColorAnimation { duration: Appearance.fadeDuration }
                    }

                    Text {
                        id: statusLabel

                        anchors.centerIn: parent
                        text: Vpn.statusText
                        color: Vpn.connected ? Colors.primary : Colors.fgSurfaceVariant
                        font.family: Config.font
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }

                SettingsMenuButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: prow.custom && !prow.armed
                    entries: [
                        { text: I18n.tr("Bearbeiten"), icon: "edit", action: () => editor.openForm(prow.pid, prow.def) },
                        { separator: true },
                        { text: I18n.tr("Löschen"), icon: "delete", danger: true, action: () => editor.armTrash(prow.pid) }
                    ]
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: prow.selected && !prow.armed
                    text: "check"
                    color: Colors.primary
                    font.family: "Material Symbols Outlined"
                    font.pixelSize: 18
                }
            }
        }
    }

    // Letzter Fehlschlag beim Verbinden/Trennen des gewaehlten Anbieters
    // (Ausgabe des Befehls, siehe Vpn.lastError)
    Text {
        width: editor.width
        leftPadding: 8
        visible: Vpn.lastError !== ""
        text: Vpn.providerName + ": " + Vpn.lastError
        color: Colors.error
        font.family: "monospace"
        font.pixelSize: 11
        wrapMode: Text.WrapAnywhere
        maximumLineCount: 4
        elide: Text.ElideRight
    }

    // ================= Hinzufuegen =================

    Item {
        width: editor.width
        height: 32

        TextButton {
            anchors.verticalCenter: parent.verticalCenter
            label: I18n.tr("Anbieter hinzufügen")
            filled: !editor.formOpen
            onClicked: editor.formOpen && editor.editing === "" ? editor.closeForm() : editor.openForm("", null)
        }
    }

    // ================= Formular =================

    Rectangle {
        id: form

        width: editor.width
        height: editor.formOpen ? formColumn.implicitHeight + 28 : 0
        visible: height > 0
        clip: true
        radius: 12
        color: Colors.alpha(Colors.fgSurface, 0.04)
        border.width: 1
        border.color: Colors.alpha(Colors.primary, 0.25)

        Behavior on height {
            NumberAnimation { duration: Appearance.fadeDuration; easing.type: Easing.OutCubic }
        }

        Column {
            id: formColumn

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 14
            }
            spacing: 8

            Text {
                text: editor.editing === "" ? I18n.tr("Neuer Anbieter") : I18n.tr("Anbieter bearbeiten")
                color: Colors.fgSurface
                font.family: Config.font
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            FormRow {
                label: I18n.tr("Vorlage")

                SettingsDropdown {
                    width: implicitWidth
                    maxWidth: 260
                    options: editor.presets.map(p => p.title)
                    current: editor.presets.find(p => p.name === editor.fName && p.connect === editor.fConnect)?.title ?? ""
                    labelOf: title => title
                    onPicked: title => {
                        const preset = editor.presets.find(p => p.title === title);
                        if (preset)
                            editor.openForm(editor.editing, preset);
                    }
                }
            }

            FormRow {
                label: I18n.tr("Name")

                AccountField {
                    width: parent.width
                    value: editor.fName
                    placeholder: I18n.tr("z. B. Mullvad")
                    onTextChanged: editor.fName = text
                    onAccepted: editor.save()
                }
            }

            FormRow {
                label: I18n.tr("Symbol")

                Row {
                    spacing: 4

                    Repeater {
                        model: editor.icons

                        Rectangle {
                            id: iconChip

                            required property string modelData
                            readonly property bool picked: editor.fIcon === iconChip.modelData

                            width: 28
                            height: 28
                            radius: 14
                            color: iconChip.picked ? Colors.primary
                                 : chipHover.hovered ? Colors.alpha(Colors.fgSurface, 0.12)
                                 : Colors.alpha(Colors.fgSurface, 0.06)

                            Behavior on color {
                                ColorAnimation { duration: Appearance.fadeDuration }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: iconChip.modelData
                                color: iconChip.picked ? Colors.fgPrimary : Colors.fgBackground
                                font.family: "Material Symbols Outlined"
                                font.pixelSize: 16
                            }

                            HoverHandler {
                                id: chipHover

                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                onTapped: editor.fIcon = iconChip.modelData
                            }
                        }
                    }
                }
            }

            FormRow {
                label: I18n.tr("Verbinden")

                AccountField {
                    width: parent.width
                    value: editor.fConnect
                    placeholder: "wg-quick up wg0"
                    onTextChanged: editor.fConnect = text
                }
            }

            FormRow {
                label: I18n.tr("Trennen")

                AccountField {
                    width: parent.width
                    value: editor.fDisconnect
                    placeholder: "wg-quick down wg0"
                    onTextChanged: editor.fDisconnect = text
                }
            }

            FormRow {
                label: I18n.tr("Status")

                AccountField {
                    width: parent.width
                    value: editor.fStatus
                    placeholder: "ip link show wg0"
                    onTextChanged: editor.fStatus = text
                }
            }

            FormRow {
                label: I18n.tr("Verbunden, wenn Ausgabe passt auf")

                AccountField {
                    width: parent.width
                    value: editor.fRegex
                    placeholder: I18n.tr("Regex, leer = Exit-Code 0")
                    onTextChanged: editor.fRegex = text
                }
            }

            // Ungueltiger Regex: deutsche Meldung vor der JS-Engine-Meldung
            Text {
                width: parent.width
                leftPadding: 120
                visible: editor.regexErrorText !== ""
                text: editor.regexErrorText
                color: Colors.error
                font.family: Config.font
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }

            // Probelauf des Status-Befehls
            Row {
                spacing: 8

                TextButton {
                    label: I18n.tr("Testen")
                    enabled: editor.canTest
                    onClicked: Vpn.testStatus(editor.fStatus, editor.fRegex)
                }

                Row {
                    id: verdict

                    anchors.verticalCenter: parent.verticalCenter
                    visible: Vpn.testResult !== null
                    spacing: 5

                    readonly property bool running: Vpn.testResult?.running ?? false
                    readonly property bool ok: Vpn.testResult?.connected ?? false

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: verdict.running ? "hourglass_top" : verdict.ok ? "check_circle" : "cancel"
                        color: verdict.running ? Colors.fgSurfaceVariant : verdict.ok ? Colors.primary : Colors.error
                        font.family: "Material Symbols Outlined"
                        font.pixelSize: 16
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: verdict.running ? I18n.tr("Läuft…")
                            : (verdict.ok ? I18n.tr("Verbunden") : I18n.tr("Nicht verbunden"))
                              + "  ·  " + I18n.tr("Exit-Code %1").arg(Vpn.testResult?.code ?? 0)
                        color: verdict.running ? Colors.fgSurfaceVariant : verdict.ok ? Colors.primary : Colors.error
                        font.family: Config.font
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }
            }

            Rectangle {
                width: parent.width
                visible: Vpn.testResult !== null && !(Vpn.testResult?.running ?? false)
                height: outputText.implicitHeight + 14
                radius: 9
                color: Colors.alpha(Colors.fgSurface, 0.06)

                Text {
                    id: outputText

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 7
                    }
                    readonly property string output: String(Vpn.testResult?.output ?? "")
                    text: output !== "" ? output : I18n.tr("(keine Ausgabe)")
                    color: output !== "" ? Colors.fgSurface : Colors.fgSurfaceVariant
                    font.family: "monospace"
                    font.pixelSize: 11
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 5
                    elide: Text.ElideRight
                }
            }

            Item {
                width: parent.width
                height: 28

                Row {
                    anchors.left: parent.left
                    spacing: 8

                    TextButton {
                        label: I18n.tr("Speichern")
                        filled: true
                        enabled: editor.canSave
                        onClicked: editor.save()
                    }

                    TextButton {
                        label: I18n.tr("Abbrechen")
                        onClicked: {
                            // Bei offener Loesch-Rueckfrage nur diese abbrechen
                            if (editor.trashArmed !== "" && editor.trashArmed === editor.editing)
                                editor.trashArmed = "";
                            else
                                editor.closeForm();
                        }
                    }
                }

                // Zweistufig wie in der Liste
                TextButton {
                    anchors.right: parent.right
                    visible: editor.editing !== ""
                    label: editor.trashArmed === editor.editing ? I18n.tr("Wirklich löschen?") : I18n.tr("Löschen")
                    filled: editor.trashArmed === editor.editing
                    danger: true
                    onClicked: editor.trashArmed === editor.editing ? editor.removeProvider(editor.editing)
                                                                    : editor.armTrash(editor.editing)
                }
            }
        }
    }

    // ================= Bausteine =================

    // Beschriftung links, Bedienelement rechts
    component FormRow: Item {
        id: formRow

        property string label: ""
        default property alias content: slot.data

        width: parent.width
        implicitHeight: Math.max(28, slot.childrenRect.height, labelText.implicitHeight)

        Text {
            id: labelText

            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            width: 112
            text: formRow.label
            color: Colors.fgSurfaceVariant
            font.family: Config.font
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        Item {
            id: slot

            anchors {
                left: parent.left
                right: parent.right
                leftMargin: 120
                verticalCenter: parent.verticalCenter
            }
            height: childrenRect.height
        }
    }
}
