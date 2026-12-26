pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io

import qs

// Eine Anfrage von scripts/ssh-askpass, zugleich dessen Verbindung. Bietet
// AuthPanel dieselbe Schnittstelle wie der AuthFlow von polkit; `kind` gibt es
// nur hier:
//   secret, text     Eingabe verdeckt bzw. lesbar
//   confirm, hostkey Ja/Nein
//   notice           nur ein Hinweis, bis ssh das Programm beendet
Socket {
    id: request

    property string kind: ""
    property string prompt: ""
    property string program: ""
    // Aufrufendes Programm als "pid:startzeit"
    property string caller: ""
    // Wartet noch auf eine Antwort
    property bool open: false
    // Die vorige Antwort auf dieselbe Frage war falsch
    property bool retry: false

    // ---- wie AuthFlow ----
    readonly property string message: texts.message
    readonly property string inputPrompt: texts.input
    readonly property bool isResponseRequired: kind !== "notice"
    readonly property bool responseVisible: kind === "text"
    readonly property string supplementaryMessage: ""
    readonly property bool supplementaryIsError: false
    readonly property var selectedIdentity: null

    // ---- nur SSH ----
    // Was vollstaendig lesbar sein muss (Fingerabdruck, Ziel), unuebersetzt
    readonly property string detail: texts.detail ?? ""
    readonly property string failText: texts.input === "Passphrase" ? I18n.tr("Falsche Passphrase")
        : texts.input === "PIN" ? I18n.tr("Falsche PIN") : I18n.tr("Falsches Passwort")
    readonly property var texts: describe(kind, prompt)

    function submit(value: string): void {
        reply({ answer: value });
    }

    function cancelAuthenticationRequest(): void {
        reply({ cancel: true });
    }

    function reply(data: var): void {
        if (!open)
            return;
        open = false;
        write(JSON.stringify(data) + "\n");
        flush();
        Askpass.replied(request, data.answer !== undefined);
        connected = false;
    }

    function receive(line: string): void {
        if (prompt !== "" || open)
            return;
        let data;
        try {
            data = JSON.parse(line);
        } catch (e) {
            connected = false;
            return;
        }
        kind = data.kind;
        // Ohne Steuerzeichen und Schreibrichtungs-Tricks
        prompt = data.prompt.replace(/[\x00-\x09\x0b-\x1f\x7f\u202a-\u202e\u2066-\u2069]/g, "").trim();
        program = data.program;
        caller = data.parent;
        open = true;
        write("{\"queued\": true}\n");
        flush();
        Askpass.add(request);
    }

    // "~/.ssh/id_ed25519_smollServer" -> "smollServer"
    function keyName(path: string): string {
        const name = path.replace(/^.*\//, "");
        return name.replace(/^id_(?:rsa|dsa|ecdsa|ed25519|mldsa\d+_ed25519|mldsa\d+)(?:_sk)?[_-](?=.)/, "");
    }

    // Bekannte Prompts von OpenSSH in Klartext, alles andere unveraendert
    function describe(kind: string, prompt: string): var {
        const lines = prompt.split("\n");
        const rest = lines.slice(1).join("\n");
        let m;
        if (kind === "hostkey") {
            m = prompt.match(/^The authenticity of host '(.+)' can't be established\.\n([^]*)\nAre you sure you want to continue connecting \(yes\/no(?:\/\[fingerprint\])?\)\?$/);
            if (m)
                return {
                    message: I18n.tr("Der Server %1 ist unbekannt. Trotzdem verbinden?").arg(m[1]),
                    detail: m[2].replace(/\n?This key is not known by any other names\.?/, ""),
                    input: ""
                };
            // UpdateHostKeys=ask; welche Schluessel, schreibt ssh nur nach stderr
            if (prompt === "Accept updated hostkeys? (yes/no):")
                return { message: I18n.tr("Geänderte Host-Schlüssel des Servers übernehmen?"), input: "" };
        } else if (kind === "confirm") {
            m = lines[0].match(/^Allow use of key (.+)\?$/);
            if (m)
                return { message: I18n.tr("SSH-Schlüssel %1 verwenden?").arg(keyName(m[1])), detail: rest, input: "" };
            m = prompt.match(/^Add key (\S+) \(.*\) to agent\?$/);
            if (m)
                return { message: I18n.tr("SSH-Schlüssel %1 im Agent behalten?").arg(keyName(m[1])), input: "" };
        } else if (kind === "notice") {
            m = lines[0].match(/^Confirm user presence for key (.+)$/);
            if (m)
                return { message: I18n.tr("Sicherheitsschlüssel berühren"), detail: [m[1], rest].join("\n").trim(), input: "" };
        } else if (kind === "secret") {
            m = prompt.match(/^(?:Enter passphrase|Bad passphrase, try again) for (?:key '(.+)'|([^"].*?))(?: \(will confirm each use\))?:$/);
            if (m && m[2] !== "PKCS#11")
                return { message: I18n.tr("SSH-Schlüssel %1 entsperren").arg(keyName(m[1] ?? m[2])), input: "Passphrase" };
            m = prompt.match(/^(\S+@\S+)'s password:$/) ?? prompt.match(/^\((\S+@\S+)\) Password:$/i);
            if (m)
                return { message: I18n.tr("Bei %1 anmelden").arg(m[1]), input: I18n.tr("Passwort") };
        }
        return {
            message: prompt,
            input: /passphrase/i.test(prompt) ? "Passphrase" : /\bPIN\b/.test(prompt) ? "PIN"
                : /password/i.test(prompt) ? I18n.tr("Passwort") : I18n.tr("Antwort")
        };
    }

    parser: SplitParser {
        onRead: line => request.receive(line)
    }

    // Programm beendet (ssh weg, Hinweis erledigt): Anfrage zuruecknehmen
    onConnectedChanged: {
        if (connected)
            return;
        open = false;
        Askpass.remove(request);
    }
}
