pragma ComponentBehavior: Bound
import QtQuick

import qs
import qs.modules.services.config
import qs.modules.services.core
import qs.modules.services.system
import qs.modules.settings.system

// Einstellungsseite System (Config.meta editor "system") – die "Über"-Seite
// der Shell, nach dem Vorbild von Caelestias AboutPage.
//
// Oben der Kopf: Logo (assets/logo.svg), "Dynamic Island" und die
// Versionszeile (git describe · Datum · Branch). Darunter die Abschnitte:
//   Updates   – Stand gegenueber dem Upstream, neue Commits, eigene
//               Aenderungen, "Nach Updates suchen" / "Aktualisieren" /
//               "Shell neu starten" (ShellUpdateCard, Dienst ShellUpdate)
//   System    – Hostname, Geraet, Distribution, Kernel, Firmware, CPU, GPU,
//               RAM, Pakete, Laufzeit (SystemInfo)
//   Software  – CLI, Quickshell, Qt, Hyprland
//
// SystemInfo liest seine festen Daten und ShellUpdate den Git-Stand, sobald
// die Seite offen ist (DemandRequest, Muster Bar.qml). Die Bausteine
// (Logo, InfoLine, TextButton, Divider, SectionCard, ShellUpdateCard) liegen in
// settings/system/ – eine Inline-`component` in einer schon geladenen Datei
// loest erst nach einem Neustart der Shell auf.
Item {
    id: editor

    implicitHeight: content.implicitHeight

    readonly property string versionLine: {
        if (!ShellUpdate.loaded)
            return "…";
        if (ShellUpdate.repo === "")
            return I18n.tr("Kein Git-Repo");
        const parts = [];
        if (ShellUpdate.describe !== "")
            parts.push(ShellUpdate.describe);
        if (ShellUpdate.commitDate !== "")
            parts.push(Qt.formatDate(new Date(ShellUpdate.commitDate + "T12:00:00"), "d. MMM yyyy"));
        if (ShellUpdate.branch !== "")
            parts.push(ShellUpdate.branch);
        return parts.join("  ·  ");
    }

    DemandRequest {
        demand: SystemInfo.demand
        active: editor.visible
    }

    DemandRequest {
        demand: ShellUpdate.demand
        active: editor.visible
    }

    Column {
        id: content

        width: parent.width
        spacing: 20
        bottomPadding: 4

        // ---- Kopf: Logo, Name, Version ----
        Rectangle {
            width: parent.width
            height: 250
            radius: 16
            color: Colors.alpha(Colors.fgSurface, 0.04)

            Column {
                anchors.centerIn: parent
                width: parent.width - 32
                spacing: 4

                Logo {
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                Item {
                    width: 1
                    height: 8
                }

                Text {
                    width: parent.width
                    text: "Dynamic Island"
                    color: Colors.fgSurface
                    font.family: Config.font
                    font.pixelSize: 32
                    font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: editor.versionLine
                    color: Colors.fgSurfaceVariant
                    font.family: Config.font
                    font.pixelSize: 13
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
            }
        }

        ShellUpdateCard {
            width: parent.width
        }

        // ---- System ----
        SectionCard {
            width: parent.width
            title: I18n.tr("System")

            InfoLine {
                label: I18n.tr("Hostname")
                value: SystemInfo.hostname
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: I18n.tr("Gerät")
                value: SystemInfo.device
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: I18n.tr("Distribution")
                value: SystemInfo.distro
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: I18n.tr("Kernel")
                value: SystemInfo.kernel
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: I18n.tr("Firmware")
                value: SystemInfo.firmware
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: "CPU"
                value: SystemInfo.cpuName
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: "GPU"
                value: SystemInfo.gpuName
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: "RAM"
                value: SystemInfo.memTotal > 0 ? SystemStats.formatBytes(SystemInfo.memTotal) : ""
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: I18n.tr("Pakete")
                value: SystemInfo.packages > 0
                    ? `${SystemInfo.packages} ${SystemInfo.distroId === "nixos" ? "Nix" : "pacman"}` + (SystemInfo.hasFlatpak ? ` · ${SystemInfo.flatpaks} Flatpak` : "")
                    : ""
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: I18n.tr("Laufzeit")
                value: SystemInfo.uptime > 0 ? SystemInfo.formatUptime(SystemInfo.uptime) : ""
                pending: SystemInfo.uptime === 0
                last: true
            }
        }

        // ---- Software ----
        SectionCard {
            width: parent.width
            title: I18n.tr("Software")

            InfoLine {
                label: "CLI"
                value: SystemInfo.cliKind !== ""
                    ? (SystemInfo.cliVersion !== "" ? `${SystemInfo.cliVersion} · ` : "") + SystemInfo.cliKind
                    : ""
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: "Quickshell"
                value: SystemInfo.quickshell
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: "Qt"
                value: SystemInfo.qt
                pending: !SystemInfo.loaded
            }

            InfoLine {
                label: "Hyprland"
                value: SystemInfo.hyprland
                pending: !SystemInfo.loaded
                last: true
            }
        }
    }
}
