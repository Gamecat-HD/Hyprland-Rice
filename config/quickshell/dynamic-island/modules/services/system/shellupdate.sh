#!/bin/sh
# shellupdate.sh <repo> <log> — die Shell (dieses Repo) aktualisieren
#
# Schritte: `git pull --ff-only`, danach – nur wenn der Pull die Dateien
# beruehrt hat – Rust-Helfer bauen (wie install.sh build_helpers) und
# `hyprctl reload`, zum Schluss die Shell so neu starten, wie es die CLI
# tut (`dynamic-island shell -k`, kurz warten, `dynamic-island shell -d`).
#
# Laeuft abgekoppelt von der Shell (Quickshell.execDetached, ShellUpdate.qml):
# der Pull aendert QML-Dateien, Quickshell laedt daraufhin neu und beendet
# dabei seine Kindprozesse – ein Process im QML stuerbe mitten im Pull.
# Fortschritt und Fehler landen deshalb in der Logdatei, die die Shell
# beobachtet. ShellUpdate.qml liest dieses Skript vorher komplett in den
# Speicher, weil der Pull auch diese Datei ueberschreiben kann.
#
# Kein autostash, kein reset (eigene Commits: Rebase, bei Konflikt
# abgebrochen). Wer uncommittete Aenderungen hat, bekommt den
# Fehlertext von git zu sehen (E-Zeilen) und sichert sie selbst (README,
# "Updating").
#
# Zeilen im Log, je eine pro Ereignis:
#   START <epoch>            Beginn
#   STEP pull|build|hypr|restart
#   E <text>                 Ausgabe von git/cargo (mehrzeilig, eine E-Zeile je Zeile)
#   WARN build               Helfer-Build gescheitert, die alten bleiben
#   FAIL pull                Pull abgebrochen, Grund in den E-Zeilen
#   PULLED <alt> <neu> <n>   n Commits uebernommen
#   DONE <neu>               fertig, die Shell startet gleich neu

repo="$1"
log="$2"
if [ -z "$repo" ] || [ -z "$log" ]; then
    echo "usage: shellupdate.sh <repo> <log>" >&2
    exit 64
fi

mkdir -p "$(dirname "$log")"
: > "$log"

say() { printf '%s\n' "$*" >> "$log"; }
dump() { printf '%s\n' "$1" | sed 's/^/E /' >> "$log"; }

# git darf nie nach einem Passwort fragen – es gibt kein Terminal
export GIT_TERMINAL_PROMPT=0

say "START $(date +%s)"

if ! cd "$repo" 2>/dev/null; then
    say "E $repo: Verzeichnis nicht gefunden"
    say "FAIL pull"
    exit 1
fi

# ---- 1. Pull -------------------------------------------------------------
say "STEP pull"
old=$(git rev-parse HEAD 2>/dev/null)
# Eigene Commits vor dem Upstream: ff-only ginge nie mehr, also die eigenen
# Commits per Rebase obendrauf legen. Geht das schief (Konflikt), wird der
# Rebase abgebrochen – der Stand ist danach wie vorher.
ahead=$(git rev-list --count '@{u}..HEAD' 2>/dev/null || echo 0)
if [ "$ahead" -gt 0 ]; then
    if ! out=$(git pull --rebase --no-autostash 2>&1); then
        git rebase --abort >/dev/null 2>&1
        dump "$out"
        say "FAIL pull"
        exit 1
    fi
elif ! out=$(git pull --ff-only 2>&1); then
    dump "$out"
    say "FAIL pull"
    exit 1
fi
new=$(git rev-parse HEAD)
n=$(git rev-list --count "$old..$new" 2>/dev/null || echo 0)
say "PULLED $old $new $n"

changed=$(git diff --name-only "$old" "$new")

# ---- 2. Rust-Helfer, falls Quellen neu, Binaries alt oder fehlend -------
# Wie install.sh (build_helpers): Binaries nach ~/.local/bin, die CLI
# nach config/dynamic-island/bin. Ohne cargo bleibt alles beim Alten –
# die Shell nimmt dann die Python-Fassungen. Kommen sie aus der Flake
# (NixOS), wuerde ein Build sie in ~/.local/bin dauerhaft ueberdecken.
#
# Gebaut wird auch ohne Pull-Aenderung, wenn ein Binary fehlt, sich der
# Quellbaum (Tree-Hash von HEAD:config/dynamic-island/rust) vom zuletzt
# gebauten Stand in rust-build.stamp unterscheidet, oder eine Quelldatei
# neuer ist als das aelteste installierte Binary (lokale Commits/Änderungen,
# die nicht aus dem Pull stammen). Nach erfolgreicher Installation wird der
# Stempel geschrieben.
di="$repo/config/dynamic-island"
bin="$HOME/.local/bin"
stamp="$HOME/.local/state/dynamic-island/rust-build.stamp"
rust_changed=0
printf '%s\n' "$changed" | grep -q '^config/dynamic-island/rust/' && rust_changed=1
tree=$(git rev-parse 'HEAD:config/dynamic-island/rust' 2>/dev/null) || tree=

need_build() {
    for h in dynamic-island-idle dynamic-island-bluetooth-agent dynamic-island-looks dynamic-island-lyrics; do
        [ -x "$bin/$h" ] || return 0
    done
    [ -x "$di/bin/dynamic-island-rs" ] || return 0
    stored=$(head -n 1 "$stamp" 2>/dev/null) || stored=
    if [ -n "$tree" ] && [ "$tree" != "$stored" ]; then
        return 0
    fi
    oldest=
    oldest_m=
    for f in "$bin/dynamic-island-idle" "$bin/dynamic-island-bluetooth-agent" \
             "$bin/dynamic-island-looks" "$bin/dynamic-island-lyrics" "$di/bin/dynamic-island-rs"; do
        m=$(stat -c %Y "$f" 2>/dev/null) || continue
        if [ -z "$oldest" ] || [ "$m" -lt "$oldest_m" ]; then
            oldest="$f"
            oldest_m="$m"
        fi
    done
    [ -n "$oldest" ] || return 0
    if [ -n "$(find "$di/rust" -name target -prune -o -type f \
            \( -name '*.rs' -o -name 'Cargo.toml' -o -name 'Cargo.lock' \) \
            -newer "$oldest" -print 2>/dev/null | head -n 1)" ]; then
        return 0
    fi
    return 1
}

# Atomar: erst in eine Temp-Datei neben dem Ziel, dann umbenennen.
install_bin() {
    tmp="$2.tmp.$$"
    if install -m755 "$1" "$tmp" && mv -f "$tmp" "$2"; then
        return 0
    fi
    rm -f "$tmp"
    return 1
}

if [ -x /run/current-system/sw/bin/dynamic-island ]; then
    if [ "$rust_changed" = 1 ]; then
        say "STEP build"
        say "E Helfer kommen aus der Flake – nix flake update und nixos-rebuild switch holen die neuen"
        say "WARN build"
    fi
elif [ "$rust_changed" = 1 ] || need_build; then
    say "STEP build"
    if ! command -v cargo >/dev/null 2>&1; then
        say "E cargo fehlt – ./install.sh baut die Helfer, sobald es da ist"
        say "WARN build"
    elif out=$(cargo build --release --quiet --manifest-path "$di/rust/Cargo.toml" --target-dir "$di/rust/target" 2>&1); then
        built="$di/rust/target/release"
        ok=1
        for h in dynamic-island-idle dynamic-island-bluetooth-agent dynamic-island-looks dynamic-island-lyrics; do
            if [ -x "$built/$h" ]; then
                install_bin "$built/$h" "$bin/$h" || ok=0
            else
                ok=0
            fi
        done
        if [ -x "$built/dynamic-island-rs" ]; then
            install_bin "$built/dynamic-island-rs" "$di/bin/dynamic-island-rs" || ok=0
        else
            ok=0
        fi
        if [ "$ok" = 1 ]; then
            mkdir -p "$(dirname "$stamp")"
            printf '%s\n' "$tree" > "$stamp.tmp.$$" && mv -f "$stamp.tmp.$$" "$stamp"
        else
            say "E nicht alle Helfer konnten installiert werden"
            say "WARN build"
        fi
    else
        dump "$(printf '%s\n' "$out" | tail -n 15)"
        say "WARN build"
    fi
fi

# ---- 3. Hyprland, falls seine Config dabei war --------------------------
if printf '%s\n' "$changed" | grep -q '^config/hypr/'; then
    say "STEP hypr"
    hyprctl reload >/dev/null 2>&1 || say "E hyprctl reload fehlgeschlagen"
fi

# ---- 4. Shell neu starten ------------------------------------------------
say "STEP restart"
cli="$HOME/.local/bin/dynamic-island"
[ -x "$cli" ] || cli=dynamic-island
# DONE vor dem Neustart: die neue Shell liest das Protokoll beim Start
say "DONE $new"
sleep 1
"$cli" shell -k >/dev/null 2>&1
sleep 1.5
exec "$cli" shell -d
