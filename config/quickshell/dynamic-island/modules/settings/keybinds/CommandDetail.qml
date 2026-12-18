pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.hypr
import qs.modules.settings.system
import qs.modules.widgets

// Der gewaehlte Befehl: Titel, Quelle, was er tut, wo er in der Config
// steht, und je Kombination die Tasten. Eigene Kuerzel lassen sich hier
// umbenennen und ihr Befehl aendern.
//
// Bedienung: eine Hauptaktion „Neu aufnehmen“ (erste aenderbare
// Kombination) und ein ⋮ im Kopf; weitere Kombinationen haben je ein ⋮.
// Die ⋮ oeffnen das Kontextmenue des Editors (menuRequested, gleiche
// Eintraege wie der Rechtsklick, mit Rueckfrage beim Loeschen).
//
// Aufnehmen laeuft ueber `capture` (KeyCapture des Editors), "Auf Tastatur
// wählen" startet das Menue des Editors (startPick).
Item {
    id: detail

    // Eintrag aus HyprBinds.commands oder null
    property var command: null
    required property var capture
    // (combo, scope) -> true, wenn das Menue dazu keine Eintraege haette
    property var menuEmpty: null

    // scope wie KeybindsEditor.menuRows: "head" | "combo"
    signal menuRequested(var combo, string scope, Item item)

    readonly property bool has: detail.command !== null
    // Kombination der Hauptaktion und des Kopf-⋮ (wie der Rechtsklick in der Liste)
    readonly property var mainCombo: detail.has ? (detail.command.combos.find(c => c.editable) ?? detail.command.combos[0] ?? null) : null
    readonly property string title: detail.has ? I18n.tr(detail.command.title) : ""
    readonly property var action: detail.has ? HyprBinds.actionOf(detail.command) : null
    // Erste Config-Kombination: Herkunft und Anker fuer Zusatztasten
    readonly property var configCombo: detail.has ? (detail.command.combos.find(c => c.source === "config") ?? null) : null
    readonly property var origin: detail.configCombo ? HyprBinds.originOf(detail.configCombo.ref) : null
    readonly property bool isCustom: detail.has && detail.command.source === "custom"
    // Maus-Taste/-Rad (nur fuer die Anzeige "Maus"; ob sich eine Kombination
    // aendern laesst, sagt combo.editable)
    function isMouse(combo: var): bool {
        return combo !== null && (combo.mouse === true || String(combo.key).startsWith("mouse"));
    }
    readonly property string customRef: detail.isCustom ? (detail.command.combos.find(c => c.source === "custom")?.ref ?? "") : ""
    // Fehler von Einschalten/Zuruecksetzen (Kombination inzwischen belegt)
    property string actionError: ""

    readonly property string sourceLabel: !detail.has ? ""
        : detail.command.source === "plugin" ? I18n.tr("Plugin „%1“").arg(detail.command.pluginName || "?")
        : detail.command.source === "custom" ? I18n.tr("Eigenes Kürzel")
        : I18n.tr("Hyprland-Config")

    readonly property string kindLabel: {
        switch (detail.action?.kind ?? "") {
        case "exec": return I18n.tr("Befehl");
        case "dispatch": return I18n.tr("Dispatcher");
        case "global": return I18n.tr("Global");
        case "lua": return I18n.tr("Lua");
        }
        return "";
    }

    // Eigene Kuerzel: Felder folgen dem Befehl – aber nur, wenn ein anderes
    // Kuerzel gewaehlt wird. Der Handler feuert bei jedem HyprBinds-Refresh,
    // getippter Text bliebe sonst nicht stehen. (isCustom ist im Handler noch
    // der alte Wert, darum direkt am Befehl pruefen.)
    property string shownCustomRef: ""
    // Stand der Felder beim Anzeigen – daran erkennt flushCustom() einen
    // ungespeicherten Entwurf, ohne den (schon neuen) Befehl zu fragen
    property string shownTitle: ""
    property string shownExec: ""

    onCommandChanged: {
        detail.actionError = "";
        const custom = detail.command?.source === "custom";
        const ref = custom ? (detail.command.combos.find(c => c.source === "custom")?.ref ?? "") : "";
        if (ref === detail.shownCustomRef)
            return;
        detail.flushCustom();
        detail.shownCustomRef = ref;
        if (ref !== "") {
            detail.shownTitle = detail.command.custom?.title ?? "";
            detail.shownExec = detail.command.custom?.exec ?? "";
            nameField.text = nameField.revertText = detail.shownTitle;
            execField.text = execField.revertText = detail.shownExec;
        }
    }

    // Anderes Kuerzel gewaehlt oder Seite zu: einen Entwurf speichern statt
    // ihn still zu verwerfen. Wie ueberall in den Einstellungen gilt eine
    // Aenderung sofort; eine Rueckfrage braeuchte einen eigenen Dialog und
    // haelt den Zeilenwechsel auf. Leere Felder lassen sich nicht speichern
    // (wie beim Speichern-Knopf) – dann bleibt der alte Stand.
    function flushCustom(): void {
        const ref = detail.shownCustomRef;
        if (ref === "" || !nameField || !execField || !(Keybinds.data.custom ?? []).some(c => `custom:${c.id}` === ref))
            return;
        const title = nameField.text.trim();
        const exec = execField.text.trim();
        if (title === "" || exec === "" || (title === detail.shownTitle && exec === detail.shownExec))
            return;
        Keybinds.editCustom(ref, title, exec);
    }

    Component.onDestruction: detail.flushCustom()
    readonly property bool customDirty: detail.isCustom
        && (nameField.text.trim() !== (detail.command.custom?.title ?? "") || execField.text.trim() !== (detail.command.custom?.exec ?? ""))

    function saveCustom(): void {
        if (detail.customRef !== "" && nameField.text.trim() !== "" && execField.text.trim() !== "") {
            detail.shownTitle = nameField.text.trim();
            detail.shownExec = execField.text.trim();
            Keybinds.editCustom(detail.customRef, detail.shownTitle, detail.shownExec);
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: Colors.surfaceContainer
        border.width: 1
        border.color: Colors.alpha(Colors.fgSurface, 0.06)
        clip: true

        // ---- Leer ----
        Text {
            anchors.centerIn: parent
            visible: !detail.has
            text: "keyboard_alt"
            color: Colors.alpha(Colors.fgSurfaceVariant, 0.5)
            font.family: "Material Symbols Outlined"
            font.pixelSize: 40
        }

        // ---- Inhalt ----
        Flickable {
            id: flick

            anchors {
                fill: parent
                margins: 14
            }
            visible: detail.has
            clip: true
            contentWidth: width
            contentHeight: column.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            interactive: false

            WheelHandler {
                enabled: flick.contentHeight > flick.height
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
                id: column

                width: flick.width
                spacing: 12

                // Kopf: Titel, Quelle, Neu aufnehmen, ⋮
                Item {
                    width: parent.width
                    height: Math.max(head.implicitHeight, headActions.height)

                    Column {
                        id: head

                        anchors {
                            left: parent.left
                            right: headActions.left
                            rightMargin: 10
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 3

                        Text {
                            width: parent.width
                            text: detail.title
                            color: Colors.fgSurface
                            font.family: Config.font
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: detail.has ? `${I18n.tr(detail.command.group)} · ${detail.sourceLabel}` : ""
                            color: Colors.fgSurfaceVariant
                            font.family: Config.font
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    Row {
                        id: headActions

                        anchors {
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 6

                        TextButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: detail.mainCombo !== null && detail.mainCombo.editable
                            label: I18n.tr("Neu aufnehmen")
                            filled: true
                            onClicked: detail.capture.start("set", detail.mainCombo.ref, detail.title, null)
                        }

                        IconButton {
                            id: headMenu

                            anchors.verticalCenter: parent.verticalCenter
                            visible: detail.has && !(detail.menuEmpty?.(detail.mainCombo, "head") ?? false)
                            icon: "more_vert"
                            onClicked: detail.menuRequested(detail.mainCombo, "head", headMenu)
                        }
                    }
                }

                // Eigenes Kuerzel: Name und Befehl aendern
                Column {
                    width: parent.width
                    visible: detail.isCustom
                    spacing: 6

                    KbField {
                        id: nameField

                        width: parent.width
                        icon: "label"
                        placeholder: I18n.tr("Name")
                        revertOnEscape: true
                        onAccepted: detail.saveCustom()
                    }

                    KbField {
                        id: execField

                        width: parent.width
                        icon: "terminal"
                        placeholder: I18n.tr("Shell-Befehl")
                        mono: true
                        revertOnEscape: true
                        onAccepted: detail.saveCustom()
                    }

                    // Loeschen steht im ⋮ des Kopfs (mit Rueckfrage)
                    TextButton {
                        label: I18n.tr("Speichern")
                        enabled: detail.customDirty && nameField.text.trim() !== "" && execField.text.trim() !== ""
                        onClicked: detail.saveCustom()
                    }
                }

                // Was der Befehl tut
                Rectangle {
                    width: parent.width
                    visible: detail.action !== null && !detail.isCustom
                    height: actionCol.implicitHeight + 20
                    radius: 10
                    color: Qt.darker(Colors.surface, 1.2)
                    border.width: 1
                    border.color: Colors.alpha(Colors.background, 0.6)

                    Column {
                        id: actionCol

                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 10
                        }
                        spacing: 6

                        Row {
                            spacing: 8

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: kindText.implicitWidth + 12
                                height: 18
                                radius: 5
                                color: Colors.alpha(Colors.primary, 0.16)

                                Text {
                                    id: kindText

                                    anchors.centerIn: parent
                                    text: detail.kindLabel
                                    color: Colors.primary
                                    font.family: Config.font
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: detail.origin !== null
                                text: detail.origin ? `${detail.origin.file.split("/").pop()}:${detail.origin.line}` : ""
                                color: Colors.fgSurfaceVariant
                                font.family: Config.font
                                font.pixelSize: 11
                            }
                        }

                        Text {
                            width: parent.width
                            text: detail.action?.text ?? ""
                            color: Colors.fgSurface
                            font.family: "monospace"
                            font.pixelSize: 11
                            wrapMode: Text.WrapAnywhere
                            maximumLineCount: 8
                            elide: Text.ElideRight
                        }
                    }
                }

                // ---- Kombinationen ----
                Text {
                    text: I18n.tr("Tasten")
                    color: Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                Repeater {
                    model: detail.has ? detail.command.combos : []

                    Rectangle {
                        id: comboRow

                        required property var modelData

                        readonly property var combo: comboRow.modelData
                        readonly property bool readOnly: !comboRow.combo.editable
                        readonly property bool main: detail.mainCombo !== null && comboRow.combo.ref === detail.mainCombo.ref
                        readonly property string status: {
                            const parts = [];
                            if (detail.isMouse(comboRow.combo))
                                parts.push(I18n.tr("Maus"));
                            if (comboRow.combo.source === "extra")
                                parts.push(I18n.tr("Zusatztaste"));
                            if (comboRow.combo.changed)
                                parts.push(I18n.tr("geändert"));
                            if (comboRow.combo.disabled)
                                parts.push(I18n.tr("aus"));
                            return parts.join(" · ");
                        }

                        width: column.width
                        height: 44
                        radius: 10
                        color: Colors.alpha(Colors.fgSurface, 0.05)
                        border.width: 1
                        border.color: Colors.alpha(Colors.fgSurface, comboRow.combo.disabled ? 0.04 : 0.08)

                        Row {
                            anchors {
                                left: parent.left
                                leftMargin: 10
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: 4

                            Repeater {
                                model: comboRow.combo.keys

                                Keycap {
                                    required property string modelData

                                    anchors.verticalCenter: parent?.verticalCenter
                                    text: modelData
                                    accent: comboRow.combo.changed
                                    dim: comboRow.combo.disabled
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: comboRow.status !== ""
                                text: comboRow.status
                                color: comboRow.combo.disabled ? Colors.fgSurfaceVariant : Colors.primary
                                font.family: Config.font
                                font.pixelSize: 10
                                leftPadding: 6
                            }
                        }

                        Row {
                            anchors {
                                right: parent.right
                                rightMargin: 6
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: 2

                            // Die Hauptkombination bedient der Kopf
                            IconButton {
                                id: comboMenu

                                visible: !comboRow.main && !(detail.menuEmpty?.(comboRow.combo, "combo") ?? false)
                                icon: "more_vert"
                                onClicked: detail.menuRequested(comboRow.combo, "combo", comboMenu)
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: comboRow.readOnly
                                text: I18n.tr("nur lesend")
                                color: Colors.alpha(Colors.fgSurfaceVariant, 0.7)
                                font.family: Config.font
                                font.pixelSize: 10
                                rightPadding: 6
                            }
                        }
                    }
                }

                // Einschalten/Zuruecksetzen ging nicht: die Kombination hat ein anderer
                Text {
                    width: parent.width
                    visible: detail.actionError !== ""
                    text: detail.actionError
                    color: Colors.error
                    font.family: Config.font
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
