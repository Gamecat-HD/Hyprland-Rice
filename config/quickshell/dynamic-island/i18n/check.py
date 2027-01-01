#!/usr/bin/env python3
"""Prueft i18n/en.js gegen die Texte im Code.

    python i18n/check.py            fehlende Uebersetzungen (I18n.tr("…") ohne Eintrag)
    python i18n/check.py --unused   dazu Eintraege, die kein Literal im Code mehr nutzt

Erfasst String-Literale in I18n.tr(...)-Ausdruecken in QML- und JS-Dateien
(auch Ternaries und Objekt-Maps direkt im Aufruf), ausserdem label/labels/
desc/title/zero-Texte aus der Config.qml-Meta und aus plugin.json-Dateien.
Ein zweites String-Literal als Kontext (`I18n.tr("Text", "ctx")`) erwartet
den Schluessel `ctx|Text` in i18n/en.js.
Texte, die komplett ueber Variablen kommen, meldet die Shell selbst im Log
("i18n: keine Uebersetzung fuer …"), sobald sie angezeigt werden.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DESIGN_KEYS = {"label", "labels", "desc", "title", "group", "zero"}

# JS-Objekt -> JSON: Kommentare und haengende Kommas raus
def unquote(lit: str) -> str:
    if lit[0] == "'":
        inner = lit[1:-1]
        out = []
        i = 0
        while i < len(inner):
            c = inner[i]
            if c == "\\" and i + 1 < len(inner):
                n = inner[i + 1]
                if n == "'":
                    out.append("'")
                elif n == '"':
                    out.append('\\"')
                else:
                    out.append(c + n)
                i += 2
                continue
            if c == '"':
                out.append('\\"')
            else:
                out.append(c)
            i += 1
        return json.loads('"' + "".join(out) + '"')
    return json.loads(lit)


def load_dict() -> dict:
    src = (ROOT / "i18n" / "en.js").read_text()
    body = src[src.index("{"):src.rindex("}") + 1]
    body = re.sub(r"^\s*//.*$", "", body, flags=re.M)
    body = re.sub(r",(\s*})", r"\1", body)
    return json.loads(body)


def skip_string(src: str, i: int) -> int:
    quote = src[i]
    i += 1
    while i < len(src):
        c = src[i]
        if c == "\\":
            i += 2
        elif c == quote:
            return i + 1
        elif c == "\n" and quote != "`":
            return i
        else:
            i += 1
    return i


def skip_comment(src: str, i: int) -> int:
    if src.startswith("//", i):
        j = src.find("\n", i)
        return len(src) if j < 0 else j + 1
    if src.startswith("/*", i):
        j = src.find("*/", i + 2)
        return len(src) if j < 0 else j + 2
    return i


def split_args(expr: str) -> list[str]:
    """Argumente eines Aufrufs an Kommas ausserhalb von Strings und Klammern."""
    parts: list[str] = []
    start = 0
    depth = 0
    i = 0
    n = len(expr)
    while i < n:
        if expr.startswith("//", i) or expr.startswith("/*", i):
            i = skip_comment(expr, i)
            continue
        c = expr[i]
        if c in "\"'`":
            i = skip_string(expr, i)
            continue
        if c in "([{":
            depth += 1
        elif c in ")]}":
            depth = max(0, depth - 1)
        elif c == "," and depth == 0:
            parts.append(expr[start:i])
            start = i + 1
        i += 1
    parts.append(expr[start:])
    return parts


def single_literal(expr: str) -> str | None:
    """Wert, wenn der Ausdruck genau ein String-Literal ist, sonst None."""
    s = expr.strip()
    if len(s) < 2 or s[0] not in "\"'" or s[-1] != s[0]:
        return None
    if skip_string(s, 0) != len(s):
        return None
    try:
        return unquote(s)
    except (ValueError, json.JSONDecodeError):
        return None


def find_matching(src: str, open_idx: int) -> int:
    pairs = {"(": ")", "[": "]", "{": "}"}
    stack: list[str] = []
    i = open_idx
    while i < len(src):
        c = src[i]
        if src.startswith("//", i) or src.startswith("/*", i):
            i = skip_comment(src, i)
        elif c in "\"'`":
            i = skip_string(src, i)
        elif c in pairs:
            stack.append(pairs[c])
            i += 1
        elif c in ")]}":
            if stack and stack[-1] == c:
                stack.pop()
                if not stack:
                    return i
            i += 1
        else:
            i += 1
    return -1


def is_object_key(expr: str, start: int, end: int) -> bool:
    j = end
    while j < len(expr) and expr[j].isspace():
        j += 1
    if j >= len(expr) or expr[j] != ":":
        return False
    k = start - 1
    while k >= 0 and expr[k].isspace():
        k -= 1
    return k >= 0 and expr[k] in "{,"


def literal_values(expr: str) -> list[str]:
    """Alle String-Literale im Ausdruck, ohne Objekt-Schluessel und leere."""
    out: list[str] = []
    i = 0
    n = len(expr)
    while i < n:
        if expr.startswith("//", i) or expr.startswith("/*", i):
            i = skip_comment(expr, i)
            continue
        c = expr[i]
        if c in "\"'`":
            end = skip_string(expr, i)
            if c != "`" and not is_object_key(expr, i, end):
                val = unquote(expr[i:end])
                if val != "":
                    out.append(val)
            i = end
            continue
        i += 1
    return out


def call_literals(src: str) -> list[str]:
    """Erwartete i18n-Schluessel aus allen I18n.tr(...)-Aufrufen.

    Mit Kontext-Literal (`I18n.tr("Text", "ctx")`) wird `ctx|Text` erwartet;
    sonst gelten die String-Literale des Ausdrucks selbst als Schluessel.
    """
    out: list[str] = []
    i = 0
    n = len(src)
    while i < n:
        if src.startswith("//", i) or src.startswith("/*", i):
            i = skip_comment(src, i)
            continue
        c = src[i]
        if c in "\"'`":
            i = skip_string(src, i)
            continue
        if (src.startswith("I18n.tr", i)
                and (i == 0 or not (src[i - 1].isalnum() or src[i - 1] in "_$"))
                and (i + 7 >= n or not (src[i + 7].isalnum() or src[i + 7] in "_$"))):
            j = i + 7
            while j < n and src[j].isspace():
                j += 1
            if j < n and src[j] == "(":
                close = find_matching(src, j)
                if close != -1:
                    args = src[j + 1:close]
                    parts = split_args(args)
                    ctx = single_literal(parts[1]) if len(parts) >= 2 else None
                    if ctx:
                        out.extend(f"{ctx}|{lit}" for lit in literal_values(parts[0]))
                    else:
                        out.extend(literal_values(args))
                    i = close + 1
                    continue
        i += 1
    return out


TOKEN_RE = re.compile(r"""
      (?P<ws>\s+)
    | (?P<line>//[^\n]*)
    | (?P<block>/\*.*?\*/)
    | (?P<string>"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')
    | (?P<ident>[A-Za-z_$][\w$]*)
    | (?P<number>-?\d+(?:\.\d+)?)
    | (?P<punct>[{}[\]:,()])
""", re.X | re.S)


def tokenize(src: str) -> list[tuple[str, str]]:
    tokens = []
    for m in TOKEN_RE.finditer(src):
        kind = m.lastgroup
        if kind in ("ws", "line", "block"):
            continue
        tokens.append((kind, m.group()))
    return tokens


def parse_value(tokens: list[tuple[str, str]], i: int):
    if i >= len(tokens):
        return None, i
    kind, text = tokens[i]
    if text == "{":
        return parse_object(tokens, i)
    if text == "[":
        return parse_array(tokens, i)
    if kind == "string":
        return unquote(text), i + 1
    return None, i + 1


def parse_object(tokens: list[tuple[str, str]], i: int):
    i += 1  # {
    obj = {}
    while i < len(tokens) and tokens[i][1] != "}":
        if tokens[i][1] == ",":
            i += 1
            continue
        kind, text = tokens[i]
        if kind not in ("string", "ident", "number"):
            i += 1
            continue
        key = unquote(text) if kind == "string" else text
        i += 1
        if i < len(tokens) and tokens[i][1] == ":":
            val, i = parse_value(tokens, i + 1)
            obj[key] = val
    if i < len(tokens) and tokens[i][1] == "}":
        i += 1
    return obj, i


def parse_array(tokens: list[tuple[str, str]], i: int):
    i += 1  # [
    arr = []
    while i < len(tokens) and tokens[i][1] != "]":
        if tokens[i][1] == ",":
            i += 1
            continue
        val, i = parse_value(tokens, i)
        arr.append(val)
    if i < len(tokens) and tokens[i][1] == "]":
        i += 1
    return arr, i


def collect_strings(value, out: list[str]) -> None:
    if isinstance(value, str):
        if value != "":
            out.append(value)
    elif isinstance(value, dict):
        for v in value.values():
            collect_strings(v, out)
    elif isinstance(value, list):
        for v in value:
            collect_strings(v, out)


def collect_design_texts(value, out: list[str]) -> None:
    if isinstance(value, dict):
        for k, v in value.items():
            if k in DESIGN_KEYS:
                collect_strings(v, out)
            collect_design_texts(v, out)
    elif isinstance(value, list):
        for v in value:
            collect_design_texts(v, out)


def config_object(path: Path, name: str):
    src = path.read_text()
    m = re.search(r"\bproperty\s+var\s+" + re.escape(name) + r"\s*:\s*\(\s*\{", src)
    if not m:
        return None
    brace = src.index("{", m.start())
    end = find_matching(src, brace)
    if end < 0:
        return None
    obj, _ = parse_object(tokenize(src[brace:end + 1]), 0)
    return obj


def config_meta_texts(path: Path) -> list[str]:
    out: list[str] = []
    meta = config_object(path, "meta")
    if meta is not None:
        collect_design_texts(meta, out)
    # Config.sectionMeta wird als Ganzes in I18n.tr(Config.sectionMeta[s]) genutzt
    section_meta = config_object(path, "sectionMeta")
    if section_meta is not None:
        collect_strings(section_meta, out)
    return out


def plugin_texts(path: Path) -> list[str]:
    try:
        data = json.loads(path.read_text())
    except (OSError, json.JSONDecodeError) as exc:
        print(f"warnung {path.relative_to(ROOT)}: {exc}")
        return []
    out: list[str] = []
    collect_design_texts(data, out)
    return out


def main() -> int:
    strings = load_dict()
    used: dict[str, str] = {}

    sources = sorted(list(ROOT.rglob("*.qml")) + list(ROOT.rglob("*.js")))
    for f in sources:
        rel = str(f.relative_to(ROOT))
        if f.name == "I18n.qml" or rel == "i18n/en.js":
            continue
        for lit in call_literals(f.read_text()):
            used.setdefault(lit, rel)

    config_path = ROOT / "modules" / "services" / "config" / "Config.qml"
    for lit in config_meta_texts(config_path):
        used.setdefault(lit, str(config_path.relative_to(ROOT)))

    for f in sorted(ROOT.rglob("plugin.json")):
        rel = str(f.relative_to(ROOT))
        for lit in plugin_texts(f):
            used.setdefault(lit, rel)

    missing = {k: v for k, v in used.items() if k not in strings}
    for k, f in sorted(missing.items(), key=lambda kv: kv[1]):
        print(f"fehlt   {f}: {k!r}")
    if "--unused" in sys.argv:
        for k in sorted(set(strings) - set(used)):
            print(f"unbenutzt (oder indirekt): {k!r}")
    print(f"{len(used)} Texte im Code, {len(strings)} Uebersetzungen, {len(missing)} fehlen")
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
