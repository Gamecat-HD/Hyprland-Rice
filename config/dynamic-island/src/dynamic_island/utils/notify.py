import os
import subprocess
import sys
import time
import traceback
from collections.abc import Callable
from pathlib import Path

STATE = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local" / "state")) / "dynamic-island"
LOG = STATE / "notify.log"
NOTIFY_TIMEOUT = 120


def notify(*args: str) -> str:
    return subprocess.check_output(["notify-send", "-a", "dynamic-island", *args], text=True).strip()


def notify_detached(args: list[str], actions: dict[str, tuple[str, Callable[[], None]]]) -> None:
    """notify-send mit Knoepfen ({key: (Beschriftung, Funktion)}). Wartet in
    einem abgekoppelten Enkelprozess auf die Antwort (notify-send --wait) und
    ruft dort die Funktion auf; der Aufrufer kehrt sofort zurueck. Das Warten
    ist auf NOTIFY_TIMEOUT s begrenzt; Fehler gehen in ein Logfile."""
    if os.fork() != 0:
        return
    os.setsid()
    if os.fork() != 0:
        os._exit(0)
    try:
        STATE.mkdir(parents=True, exist_ok=True)
        out = os.open(LOG, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    except OSError:
        out = os.open(os.devnull, os.O_WRONLY)
    devnull = os.open(os.devnull, os.O_RDONLY)
    os.dup2(devnull, 0)
    os.dup2(out, 1)
    os.dup2(out, 2)
    for fd in (devnull, out):
        if fd > 2:
            os.close(fd)
    try:
        cmd = ["notify-send", "-a", "dynamic-island", "--wait", "-t", str(NOTIFY_TIMEOUT * 1000)]
        cmd += [f"--action={key}={label}" for key, (label, _fn) in actions.items()]
        try:
            res = subprocess.run(cmd + args, capture_output=True, text=True, timeout=NOTIFY_TIMEOUT)
            lines = res.stdout.strip().splitlines()
            chosen = lines[-1] if lines else ""
            if chosen in actions:
                actions[chosen][1]()
        except subprocess.TimeoutExpired:
            print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} notify-send: Zeitlimit "
                  f"({NOTIFY_TIMEOUT}s) erreicht, beendet", file=sys.stderr, flush=True)
        except Exception:
            traceback.print_exc()
            sys.stderr.flush()
    finally:
        os._exit(0)


def close_notification(id: str) -> None:
    subprocess.run(
        [
            "gdbus",
            "call",
            "--session",
            "--dest=org.freedesktop.Notifications",
            "--object-path=/org/freedesktop/Notifications",
            "--method=org.freedesktop.Notifications.CloseNotification",
            id,
        ],
        stdout=subprocess.DEVNULL,
    )
