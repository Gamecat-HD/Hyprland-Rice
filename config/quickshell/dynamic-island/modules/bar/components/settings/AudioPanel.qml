pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.Pipewire

import qs.modules.services.audio
import qs
import qs.modules.services.config
import qs.modules.widgets

// Ton-Ansicht der Steuerung: Ausgabe- und Eingabegeraete von PipeWire, der
// Mikrofon-Pegel und – nur mit quick.appVolumes – die Lautstaerke je App.
// Die Lautstaerke selbst stellt die Kachel, hier steht sie nicht noch einmal.
Item {
    id: panel

    property bool active: false
    readonly property real rowHeight: 48
    // Setzt Settings.qml (eine Hoehe fuer alle Unteransichten)
    required property real listHeight

    signal closed()

    implicitHeight: header.height + 6 + listWrapper.height

    PanelHeader {
        id: header

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        title: I18n.tr("Ton")
        switchable: false
        onBack: panel.closed()
    }

    Item {
        id: listWrapper

        anchors {
            top: header.bottom
            topMargin: 6
            left: parent.left
            right: parent.right
        }
        height: panel.listHeight

        Flickable {
            id: deviceList

            anchors.fill: parent
            contentHeight: devices.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const amount = event.angleDelta.y !== 0 ? event.angleDelta.y / 120
                                                            : event.pixelDelta.y / 40;
                    const maximum = Math.max(0, deviceList.contentHeight - deviceList.height);
                    deviceList.contentY = Math.max(0, Math.min(maximum,
                        deviceList.contentY - amount * panel.rowHeight));
                    event.accepted = true;
                }
            }

            Column {
                id: devices

                width: deviceList.width
                spacing: 2

                SectionLabel {
                    width: devices.width
                    text: I18n.tr("Ausgabe")
                }

                Repeater {
                    model: Audio.sinks

                    DeviceRow {
                        width: devices.width
                        selected: Audio.isSinkSelected(modelData)
                        icon: "speaker"
                        onPicked: Audio.setSink(modelData)
                    }
                }

                EmptyText {
                    width: devices.width
                    height: 36
                    shown: Audio.sinks.length === 0
                    text: I18n.tr("Kein Ausgabegerät gefunden")
                }

                SectionLabel {
                    width: devices.width
                    text: I18n.tr("Eingabe")
                }

                // Pegel des gewaehlten Eingabegeraets (Mikrofon)
                LevelRow {
                    width: devices.width
                    node: Audio.source
                    label: I18n.tr("Mikrofon")
                    icon: "mic"
                    mutedIcon: "mic_off"
                    accent: Colors.secondary
                }

                Repeater {
                    model: Audio.sources

                    DeviceRow {
                        width: devices.width
                        selected: Audio.isSourceSelected(modelData)
                        icon: "mic"
                        onPicked: Audio.setSource(modelData)
                    }
                }

                EmptyText {
                    width: devices.width
                    height: 36
                    shown: Audio.sources.length === 0
                    text: I18n.tr("Kein Eingabegerät gefunden")
                }

                // ---- Lautstaerke je App (quick.appVolumes) ----
                SectionLabel {
                    width: devices.width
                    visible: Config.quick.appVolumes && Audio.streams.length > 0
                    text: I18n.tr("Apps")
                }

                Repeater {
                    model: Config.quick.appVolumes ? Audio.streams : []

                    LevelRow {
                        required property PwNode modelData

                        width: devices.width
                        node: modelData
                        label: Audio.streamLabel(modelData)
                        icon: "graphic_eq"
                        mutedIcon: "volume_off"
                        accent: Colors.tertiary
                    }
                }
            }
        }
    }

    // Kompakter Pegel fuer einen Knoten (Geraet oder App-Stream):
    // Symbol = stummschalten, Spur = Klicken/Ziehen setzt den Wert. Kein
    // eigenes Mausrad – das scrollt die Liste.
    component LevelRow: Item {
        id: level

        property PwNode node: null
        property string label: ""
        property string icon: "volume_up"
        property string mutedIcon: "volume_off"
        property color accent: Colors.primary

        readonly property real value: level.node?.audio?.volume ?? 0
        readonly property bool muted: level.node?.audio?.muted ?? false

        height: 36
        visible: level.node !== null

        // Stummschalten
        IconButton {
            id: muteButton

            anchors {
                left: parent.left
                leftMargin: 4
                verticalCenter: parent.verticalCenter
            }
            icon: level.muted ? level.mutedIcon : level.icon
            iconColor: level.muted ? Colors.error : level.accent
            onClicked: Audio.toggleNodeMute(level.node)
        }

        Text {
            id: levelLabel

            anchors {
                left: muteButton.right
                leftMargin: 6
                verticalCenter: parent.verticalCenter
            }
            width: 96
            text: level.label
            elide: Text.ElideRight
            font.family: Config.font
            font.pixelSize: 11
            font.weight: Font.Medium
            color: Colors.fgBackground
        }

        Text {
            id: percent

            anchors {
                right: parent.right
                rightMargin: 10
                verticalCenter: parent.verticalCenter
            }
            width: 34
            horizontalAlignment: Text.AlignRight
            text: `${Math.round(level.value * 100)} %`
            font.family: Config.font
            font.pixelSize: 11
            color: Colors.fgSurfaceVariant
        }

        // Spur
        Rectangle {
            id: track

            anchors {
                left: levelLabel.right
                leftMargin: 8
                right: percent.left
                rightMargin: 8
                verticalCenter: parent.verticalCenter
            }
            height: 8
            radius: 4
            color: Colors.alpha(Colors.fgSurface, 0.1)

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, level.value))
                height: parent.height
                radius: parent.radius
                color: level.muted ? Colors.alpha(level.accent, 0.35) : level.accent

                Behavior on width {
                    enabled: !trackArea.pressed
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }
            }

            MouseArea {
                id: trackArea

                anchors.fill: parent
                anchors.margins: -10        // groessere Trefferflaeche als die 8-px-Spur
                cursorShape: Qt.PointingHandCursor
                preventStealing: true

                function setAt(x: real): void {
                    Audio.setNodeVolume(level.node, (x - 10) / track.width);
                }

                onPressed: mouse => setAt(mouse.x)
                onPositionChanged: mouse => {
                    if (pressed)
                        setAt(mouse.x);
                }
            }
        }
    }

    // Ein Geraet: Symbol, Name, beim gewaehlten Haken rechts und Text in
    // primary (docs/menu-style.md 3.4, "Gewaehlte Option")
    component DeviceRow: Rectangle {
        id: row

        required property PwNode modelData
        required property bool selected
        required property string icon

        signal picked()

        height: panel.rowHeight
        radius: 14
        color: rowArea.containsMouse ? Colors.alpha(Colors.fgSurface, 0.04) : "transparent"

        Behavior on color {
            ColorAnimation { duration: 120 }
        }

        Text {
            id: rowIcon

            anchors {
                left: parent.left
                leftMargin: 14
                verticalCenter: parent.verticalCenter
            }
            text: row.icon
            color: Colors.fgSurfaceVariant
            font.family: "Material Symbols Outlined"
            font.pixelSize: 18
        }

        Text {
            font.family: Config.font
            anchors {
                left: parent.left
                leftMargin: 44
                right: check.left
                rightMargin: 8
                verticalCenter: parent.verticalCenter
            }
            text: Audio.deviceLabel(row.modelData)
            color: row.selected ? Colors.primary : Colors.fgBackground
            font.pixelSize: 12
            elide: Text.ElideRight
        }

        Text {
            id: check

            anchors {
                right: parent.right
                rightMargin: 12
                verticalCenter: parent.verticalCenter
            }
            text: "check"
            opacity: row.selected ? 1 : 0
            color: Colors.primary
            font.family: "Material Symbols Outlined"
            font.pixelSize: 18
        }

        MouseArea {
            id: rowArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.picked()
        }
    }
}
