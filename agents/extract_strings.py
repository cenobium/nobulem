#!/usr/bin/env python3
"""Extract, decode and map string constants from the stage 3 Luraph chunk.

Reads:
  work/dumps/stage_3_plain.lua          (source, single line, ASCII)
  work/ast/stage_3_plain.json           (luau-ast JSON dump)
  work/dumps/vm_450d986ceeb9678f3455_32.lua (to classify VM handler keys)

Writes (by default, next to this script):
  agents/strings.txt         every string literal occurrence, offset sorted
  agents/strings_unique.txt  unique decoded strings with count + first location
  agents/strings_report.md   summary, split/concat reconstructions, URL candidates
  agents/strings_candidates.json machine-readable occurrences/candidates

Strings are decoded from the original source slices using Lua/Luau escape rules,
not from the AST JSON value field (luau-ast emits raw non-UTF-8 bytes for some
numeric escapes).  Nothing is executed.
"""
from __future__ import annotations

import bisect
import collections
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AGENTS = Path(__file__).resolve().parent
SRC3 = ROOT / "work" / "dumps" / "stage_3_plain.lua"
AST3 = ROOT / "work" / "ast" / "stage_3_plain.json"
VMDUMP = ROOT / "work" / "dumps" / "vm_450d986ceeb9678f3455_32.lua"

OTHER_LAYERS = [
    ("stage1_lucide", ROOT / "work/dumps/stage_1_plain.lua", ROOT / "work/ast/stage_1_plain.json"),
    ("stage2_loader", ROOT / "work/dumps/stage_2_plain.lua", ROOT / "work/ast/stage_2_plain.json"),
    ("stage4_blossom", ROOT / "work/dumps/stage_4_plain.lua", ROOT / "work/ast/stage_4_plain.json"),
    ("vm_dump", ROOT / "work/dumps/vm_450d986ceeb9678f3455_32.lua", None),
    ("hooked_txt", ROOT / "work/dumps/hooked.txt", None),
]

# ---------------------------------------------------------------- decoding ----

_SIMPLE_ESCAPES = {
    "a": 7, "b": 8, "f": 12, "n": 10, "r": 13, "t": 9, "v": 11,
    "\\": 92, '"': 34, "'": 39, "\n": 10,
}


def _long_bracket(lit: str):
    m = re.match(r"\[(=*)\[", lit)
    if not m:
        return None
    eq = m.group(1)
    opener = f"[{eq}["
    closer = f"]{eq}]"
    if lit.endswith(closer):
        return lit[len(opener):-len(closer)].encode("utf-8", "surrogateescape")
    return None


def decode_lua_string(lit: str) -> bytes:
    """Decode a Lua/Luau string literal token (including quotes)."""
    long_val = _long_bracket(lit)
    if long_val is not None:
        # A newline immediately after the opening long bracket is skipped.
        if long_val.startswith(b"\n"):
            long_val = long_val[1:]
        return long_val
    if len(lit) < 2 or lit[0] not in "\"'":
        return lit.encode("utf-8", "surrogateescape")
    quote = lit[0]
    body = lit[1:]
    # luau-ast locations sometimes exclude the trailing quote? Handle both.
    if body.endswith(quote):
        body = body[:-1]
    out = bytearray()
    i = 0
    n = len(body)
    while i < n:
        ch = body[i]
        if ch != "\\":
            out.extend(ch.encode("utf-8"))
            i += 1
            continue
        i += 1
        if i >= n:
            break
        c = body[i]
        if c in _SIMPLE_ESCAPES:
            out.append(_SIMPLE_ESCAPES[c])
            i += 1
        elif c.isdigit():
            j = i
            while j < n and j - i < 3 and body[j].isdigit():
                j += 1
            val = int(body[i:j], 10)
            out.append(val & 0xFF)
            i = j
        elif c == "x":
            h = body[i + 1:i + 3]
            if len(h) == 2 and all(x in "0123456789abcdefABCDEF" for x in h):
                out.append(int(h, 16))
                i += 3
            else:
                out.extend(b"x")
                i += 1
        elif c == "z":
            i += 1
            while i < n and body[i] in " \t\r\n\f\v":
                i += 1
        elif c == "u":
            m = re.match(r"u\{([0-9a-fA-F]+)\}", body[i:])
            if m:
                try:
                    out.extend(chr(int(m.group(1), 16)).encode("utf-8"))
                except (ValueError, OverflowError):
                    out.extend(m.group(0).encode())
                i += len(m.group(0))
            else:
                out.extend(b"u")
                i += 1
        else:
            # Lua 5.1/5.2 keep the escaped character without the backslash.
            out.extend(c.encode("utf-8"))
            i += 1
    return bytes(out)


def disp(b: bytes, max_len: int | None = None) -> str:
    """One-line, printable representation of decoded bytes (valid UTF-8 kept, bad bytes as \\xNN)."""
    out = []
    i, n = 0, len(b)
    while i < n:
        byte = b[i]
        if byte < 128:
            ch = chr(byte)
            if ch == "\\":
                out.append("\\\\")
            elif ch == "\n":
                out.append("\\n")
            elif ch == "\r":
                out.append("\\r")
            elif ch == "\t":
                out.append("\\t")
            elif byte < 32 or byte == 127:
                out.append(f"\\x{byte:02x}")
            else:
                out.append(ch)
            i += 1
            continue
        # try a valid UTF-8 multi-byte sequence starting here
        decoded = None
        for length in (2, 3, 4):
            if i + length <= n:
                try:
                    cand = b[i:i + length].decode("utf-8")
                except UnicodeDecodeError:
                    continue
                if len(cand) == 1:
                    decoded = (cand, length)
                    break
        if decoded:
            out.append(decoded[0])
            i += decoded[1]
        else:
            out.append(f"\\x{byte:02x}")
            i += 1
    text = "".join(out)
    if max_len and len(text) > max_len:
        text = text[:max_len] + f"...<+{len(text)-max_len} chars>"
    return text


# ------------------------------------------------------------ locations ------

class SourceMap:
    def __init__(self, src: str):
        self.src = src
        self.line_starts = [0]
        for i, ch in enumerate(src):
            if ch == "\n":
                self.line_starts.append(i + 1)

    def pos(self, r: int, c: int) -> int:
        if r < len(self.line_starts):
            return self.line_starts[r] + c
        return len(self.src)

    def span(self, loc: str):
        a, b = loc.split(" - ", 1)
        r1, c1 = map(int, a.split(","))
        r2, c2 = map(int, b.split(","))
        return self.pos(r1, c1), self.pos(r2, c2)

    def slice(self, loc: str) -> str:
        a, b = self.span(loc)
        return self.src[a:b]

    def line_of(self, pos: int) -> int:
        """1-based line number for a character offset."""
        return bisect.bisect_right(self.line_starts, pos)


# ------------------------------------------------------------ AST walk -------

def iter_nodes(node, parent=None):
    """Yield (node, parent) for every dict carrying a Luau AST type."""
    if isinstance(node, dict):
        yield node, parent
        for k, v in node.items():
            if k in ("location", "luauType", "type"):
                continue
            yield from iter_nodes(v, node)
    elif isinstance(node, list):
        for v in node:
            yield from iter_nodes(v, parent)


def load_ast(path: Path):
    raw = path.read_bytes()
    try:
        return json.loads(raw.decode("utf-8"))
    except UnicodeDecodeError:
        return json.loads(raw.decode("utf-8", "replace"))


# ------------------------------------------------------------ owners ---------

def _is_builder(fn_node) -> bool:
    if fn_node.get("type") != "AstExprFunction":
        return False
    body = fn_node.get("body", {}).get("body", [])
    if len(body) != 1 or body[0].get("type") != "AstStatReturn":
        return False
    lst = body[0].get("list", [])
    return bool(lst) and lst[0].get("type") == "AstExprFunction"


def vm_handler_keys() -> set[int]:
    if not VMDUMP.exists():
        return set()
    text = VMDUMP.read_text(encoding="utf-8", errors="replace")
    return {int(x) for x in re.findall(r"^\[(\d+)\]=function", text, re.M)}


def build_owner_index(ast_root, sm: SourceMap, vmkeys: set[int]):
    """Return sorted list of (start, end, label, key) for top-level table items."""
    if "root" in ast_root:
        ast_root = ast_root["root"]
    body = ast_root["body"]
    # root: return setmetatable(TABLE, {}):jj(...)
    ret = body[0]
    call = ret["list"][0]
    sm_call = call["func"]["expr"]              # setmetatable(...)
    table = sm_call["args"][0]                  # AstExprTable
    items = table["items"]
    owners = []
    for idx, it in enumerate(items):
        v = it["value"]
        spans = []
        if "location" in it:
            spans.append(sm.span(it["location"]))
        if "location" in it.get("key", {}):
            spans.append(sm.span(it["key"]["location"]))
        if "location" in v:
            spans.append(sm.span(v["location"]))
        a = min(s[0] for s in spans)
        b = max(s[1] for s in spans)
        kind = it["kind"]
        label = None
        key = None
        if kind == "record":
            key = it["key"]["value"]
            label = f"named:{key}"
        elif kind == "general":
            k = it["key"]
            if k.get("type") == "AstExprConstantNumber":
                key = int(k["value"])
                if v.get("type") == "AstExprFunction":
                    if _is_builder(v):
                        label = f"proto:{key}"
                    elif key in vmkeys:
                        label = f"vmhandler:{key}"
                    else:
                        label = f"helper:{key}"
                else:
                    label = f"entry:{key}"
            else:
                label = f"entry:{k.get('type','?')}"
                key = str(k.get("value", k.get("type", "?")))
        else:
            label = f"entry:{kind}:{idx}"
        owners.append((a, b, label, key))
    owners.sort(key=lambda x: x[0])
    return owners


def owner_at(owners, starts, pos: int, end: int | None = None) -> str:
    i = bisect.bisect_right(starts, pos) - 1
    if i >= 0:
        a, b, label, _ = owners[i]
        if pos >= a and (pos < b or (b == pos and end == pos)):
            return label
    return "root"


# ------------------------------------------------------------ evaluator ------

class ConstEval:
    """Evaluate tiny constant string expressions for split-string recovery."""

    def __init__(self, sm: SourceMap):
        self.sm = sm

    def value(self, node):
        """Return bytes if node is a constant string expression, else None."""
        if not isinstance(node, dict):
            return None
        t = node.get("type")
        if t == "AstExprConstantString":
            return decode_lua_string(self.sm.slice(node["location"]))
        if t == "AstExprGroup":
            return self.value(node["expr"])
        if t == "AstExprBinary":
            op = node.get("op")
            if op == "Concat":
                l = self.value(node["left"])
                r = self.value(node["right"])
                if l is not None and r is not None:
                    return l + r
                return None
            if op in ("Add", "Sub", "Mul", "Div", "Mod", "Pow", "FloorDiv"):
                l = self.value_num(node["left"])
                r = self.value_num(node["right"])
                if l is not None and r is not None:
                    try:
                        if op == "Add": v = l + r
                        elif op == "Sub": v = l - r
                        elif op == "Mul": v = l * r
                        elif op == "Div": v = l / r
                        elif op == "Mod": v = l % r
                        elif op == "Pow": v = l ** r
                        else: v = l // r
                        return str(int(v) if float(v).is_integer() else v).encode()
                    except Exception:
                        return None
        if t == "AstExprCall":
            fn = node.get("func", {})
            args = node.get("args", [])
            name = None
            if fn.get("type") == "AstExprIndexName":
                idx = fn.get("index")
                base = fn.get("expr", {})
                if base.get("type") == "AstExprGlobal" and base.get("name") == "string":
                    name = "string." + idx
                elif base.get("type") == "AstExprIndexName" and base.get("index") == "string":
                    # unlikely
                    name = "string." + idx
            elif fn.get("type") == "AstExprGlobal" and fn.get("name") in ("tostring", "tonumber"):
                name = fn.get("name")
            if name == "string.char":
                vals = []
                for a in args:
                    x = self.value_num(a)
                    if x is None or not float(x).is_integer():
                        return None
                    vals.append(int(x) & 0xFF)
                return bytes(vals)
            if name == "string.rep" and len(args) >= 2:
                s = self.value(args[0])
                n = self.value_num(args[1])
                if s is not None and n is not None and 0 <= n <= 10000:
                    return s * int(n)
            if name == "tostring" and len(args) == 1:
                b = self.value(args[0])
                if b is not None:
                    return b
        return None

    def value_num(self, node):
        if not isinstance(node, dict):
            return None
        t = node.get("type")
        if t == "AstExprConstantNumber":
            try:
                return float(node["value"])
            except Exception:
                return None
        if t == "AstExprGroup":
            return self.value_num(node["expr"])
        if t == "AstExprUnary":
            v = self.value_num(node["expr"])
            if v is None:
                return None
            op = node.get("op")
            return -v if op == "Minus" else v if op in ("Plus",) else None
        if t == "AstExprBinary":
            op = node.get("op")
            l, r = self.value_num(node["left"]), self.value_num(node["right"])
            if l is None or r is None:
                return None
            try:
                if op == "Add": return l + r
                if op == "Sub": return l - r
                if op == "Mul": return l * r
                if op == "Div": return l / r if r else None
                if op == "Mod": return l % r if r else None
                if op == "Pow": return l ** r
                if op == "FloorDiv": return l // r if r else None
            except Exception:
                return None
        return None

    def skeleton(self, node, depth=0):
        """Return (parts, all_const) where parts are bytes | ('expr', src)."""
        if depth > 64:
            return ([("expr", "<deep>")], False)
        if not isinstance(node, dict):
            return ([("expr", "<?>")], False)
        t = node.get("type")
        if t == "AstExprGroup":
            return self.skeleton(node["expr"], depth + 1)
        if t == "AstExprBinary" and node.get("op") == "Concat":
            lp, lc = self.skeleton(node["left"], depth + 1)
            rp, rc = self.skeleton(node["right"], depth + 1)
            return (lp + rp, lc and rc)
        v = self.value(node)
        if v is not None:
            return ([v], True)
        a, b = self.sm.span(node["location"])
        src = self.sm.src[a:b]
        if len(src) > 100:
            src = src[:97] + "..."
        return ([("expr", src)], False)


def parts_to_skeleton(parts) -> str:
    out = []
    for p in parts:
        if isinstance(p, bytes):
            out.append('"' + disp(p) + '"')
        else:
            out.append("<" + p[1] + ">")
    return " .. ".join(out)


def parts_const_value(parts):
    if all(isinstance(p, bytes) for p in parts):
        return b"".join(parts)
    return None


# ------------------------------------------------------------ URL scan -------

# Bare-domain matching is deliberately case-sensitive and limited to TLDs that are
# credible in this project.  Case-insensitive matching against code/opaque blobs
# produced false hits such as `pane.Top`, `debug.info`, and random bytes in stage 2.
TLDS = (
    "workers\\.dev|githubusercontent\\.com|luarmor\\.net|"
    "com|net|org|io|dev|gg|xyz|app|wtf"
)
RE_SCHEME_URL = re.compile(r"(?i)\b(?:https?|wss?|ftp)://[^\s\"'<>\\)\]\}]+")
RE_DOMAIN = re.compile(
    r"(?<![A-Za-z0-9_.-])(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+"
    r"(?:" + TLDS + r")(?![A-Za-z0-9-])(?::\d+)?(?:/[^\s\"'<>\\)\]\}]*)?"
)
RE_FRAGMENT_TOKENS = re.compile(
    r"(?i)(://|www\.|\bhttps?\b|\bwss?\b|\bftp\b|\.(?:com|net|org|dev|wtf|io|gg|app|xyz)\b|"
    r"workers\.dev|luarmor|githubusercontent|github\.com|nobulem|fazelsa|raw\.github|\bapi\.)"
)
TRIM_CHARS = ".,;:!?)>]}'\""
OPAQUE_LEN = 600  # literals longer than this are treated as opaque blobs, not URL carriers


def find_urls(text: str):
    urls = []
    for m in RE_SCHEME_URL.finditer(text):
        u = m.group(0).rstrip(TRIM_CHARS)
        urls.append(("scheme", u, m.start()))
    for m in RE_DOMAIN.finditer(text):
        u = m.group(0).rstrip(TRIM_CHARS)
        # skip things that are part of a scheme URL already captured (start inside)
        if any(s <= m.start() < s + len(v) for _, v, s in urls):
            continue
        urls.append(("domain", u, m.start()))
    return urls


def find_scheme_urls(text: str):
    """Scheme-only scan for raw text/code (bare-domain regex is too noisy there)."""
    return [("scheme", m.group(0).rstrip(TRIM_CHARS), m.start()) for m in RE_SCHEME_URL.finditer(text)]


# ------------------------------------------------------------ extraction -----

def extract_layer(name: str, src_path: Path, ast_path: Path | None, owner_mode: bool):
    """Extract strings and concats from one layer. Returns dict."""
    src = src_path.read_text(encoding="utf-8", errors="surrogateescape") if src_path.exists() else ""
    sm = SourceMap(src)
    res = {
        "name": name, "src": str(src_path.relative_to(ROOT)),
        "occurrences": [], "concats": [], "constructs": [], "owners": [],
    }
    if not ast_path or not ast_path.exists():
        # raw text scan only: scheme URLs only (bare domains in raw code/blob are noise)
        res["raw_urls"] = find_scheme_urls(src)
        return res
    ast = load_ast(ast_path)
    vmkeys = vm_handler_keys() if owner_mode else set()
    owners = build_owner_index(ast, sm, vmkeys) if owner_mode else []
    starts = [o[0] for o in owners]
    res["owners"] = owners
    ev = ConstEval(sm)

    nodes = list(iter_nodes(ast["root"]))
    # strings
    for node, parent in nodes:
        t = node.get("type")
        if t == "AstExprConstantString":
            loc = node["location"]
            a, b = sm.span(loc)
            lit = sm.slice(loc)
            dec = decode_lua_string(lit)
            owner = owner_at(owners, starts, a, b) if owner_mode else f"offset:{a}"
            res["occurrences"].append({
                "offset": a, "end": b, "line": sm.line_of(a), "owner": owner, "raw": lit,
                "decoded": dec, "text": disp(dec),
                "parent": parent.get("type") if parent else None,
            })
        elif t == "AstExprBinary" and node.get("op") == "Concat":
            a, b = sm.span(node["location"])
            if owner_mode:
                # only record top-level concat chain? record all; dedupe nested later
                pass
            parts, allc = ev.skeleton(node)
            owner = owner_at(owners, starts, a, b) if owner_mode else f"offset:{a}"
            res["concats"].append({
                "offset": a, "end": b, "line": sm.line_of(a), "owner": owner,
                "all_const": allc, "value": parts_const_value(parts),
                "skeleton": parts_to_skeleton(parts),
                "operands": len(parts),
            })
        elif t == "AstExprCall":
            v = ev.value(node)
            if v is not None and parent is not None and parent.get("type") != "AstExprBinary":
                a, b = sm.span(node["location"])
                owner = owner_at(owners, starts, a, b) if owner_mode else f"offset:{a}"
                res["constructs"].append({
                    "offset": a, "end": b, "owner": owner,
                    "value": v, "text": disp(v),
                    "kind": "string.char/rep/const-call",
                })
            elif v is not None:
                # check if parent is a concat (then the concat captures it)
                if parent.get("type") != "AstExprBinary" or parent.get("op") != "Concat":
                    a, b = sm.span(node["location"])
                    owner = owner_at(owners, starts, a, b) if owner_mode else f"offset:{a}"
                    res["constructs"].append({
                        "offset": a, "end": b, "owner": owner,
                        "value": v, "text": disp(v), "kind": "const-call",
                    })
    return res


def analyze_candidates(res, include_owner=True):
    """Scan strings/concats/constructs for URL + domain candidates."""
    cands = []

    def add(found, owner, offset, src, note, line=0):
        kind, u, pos = found
        cands.append({"url": u, "type": kind, "owner": owner, "offset": offset,
                      "line": line, "in": src, "note": note})

    seen = set()
    opaque_skipped = 0
    for o in res["occurrences"]:
        text = o["decoded"].decode("utf-8", "replace")
        if len(text) > OPAQUE_LEN:
            opaque_skipped += 1
            continue
        for f in find_urls(text):
            k = (f[1], o["offset"], "string")
            if k in seen: continue
            seen.add(k)
            add(f, o["owner"], o["offset"], "string", f"literal: {o['text'][:160]}", o.get("line", 0))
    res["opaque_skipped"] = opaque_skipped
    for c in res["concats"]:
        if c["all_const"] and c["value"] is not None:
            text = c["value"].decode("utf-8", "replace")
            if len(text) > OPAQUE_LEN:
                continue
            for f in find_urls(text):
                k = (f[1], c["offset"], "concat-const")
                if k in seen: continue
                seen.add(k)
                add(f, c["owner"], c["offset"], "concat-const", f"concat: {c['skeleton'][:200]}", c.get("line", 0))
        else:
            sk = c["skeleton"]
            if len(sk) > OPAQUE_LEN * 2:
                continue
            # flag partial concat if it contains URL-ish fragments
            frags = sorted({m.group(0) for m in RE_FRAGMENT_TOKENS.finditer(sk)})
            if frags:
                # heuristic: split parts, look for scheme + fragments
                cands.append({"url": None, "type": "concat-fragment", "owner": c["owner"],
                              "offset": c["offset"], "line": c.get("line", 0), "in": "concat-expr",
                              "note": f"fragments={frags} skeleton={sk[:300]}"})
            for f in find_urls(sk):
                k = (f[1], c["offset"], "concat-skel")
                if k in seen: continue
                seen.add(k)
                add(f, c["owner"], c["offset"], "concat-skel", f"skeleton: {sk[:200]}", c.get("line", 0))
    for ct in res["constructs"]:
        text = ct["value"].decode("utf-8", "replace")
        for f in find_urls(text):
            add(f, ct["owner"], ct["offset"], "constructed", f"{ct['kind']}: {ct['text'][:160]}", ct.get("line", 0))
    return cands


def main():
    AGENTS.mkdir(exist_ok=True)
    src = SRC3.read_text(encoding="utf-8", errors="surrogateescape")
    print(f"stage3 source bytes={len(src)}")
    res3 = extract_layer("stage3", SRC3, AST3, owner_mode=True)
    occ = res3["occurrences"]
    concats = res3["concats"]
    constructs = res3["constructs"]
    print(f"string literal occurrences={len(occ)} concat-exprs={len(concats)} const-calls={len(constructs)} top-owners={len(res3['owners'])}")

    # de-duplicate nested concats: keep only outermost chain per identical start or contained
    # (we keep all for report, but mark nesting)
    concat_all = sorted(concats, key=lambda c: (c["offset"], -(c["end"] - c["offset"])))
    outer = []
    last_end = -1
    for c in concat_all:
        if c["offset"] >= last_end:
            outer.append(c)
            last_end = c["end"]
    print(f"outermost concat chains={len(outer)} / {len(concats)}")

    # ---- strings.txt: all occurrences sorted by source offset
    occ_sorted = sorted(occ, key=lambda o: o["offset"])
    lines = [
        "# stage 3 decoded string literal occurrences",
        f"# source: work/dumps/stage_3_plain.lua ({len(src)} chars, 1 line)",
        f"# occurrences: {len(occ_sorted)}  unique: {len({o['decoded'] for o in occ_sorted})}",
        "# format: <owner>\\t@<byte-offset>\\t<decoded string>",
        "# owner labels: proto:<key> = readable proto builder, vmhandler:<key> = 32 VM handlers,",
        "#               helper:<key> = numeric helper 9465, named:<name> = named table entry,",
        "#               entry:<key> = builtin/non-function table entry",
        "# escapes: \\\\ literal backslash, \\n newline, \\t tab, \\xNN non-ASCII/control byte",
    ]
    for o in occ_sorted:
        lines.append(f"{o['owner']}\t@{o['offset']}\t{o['text']}")
    (AGENTS / "strings.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")

    # ---- strings_unique.txt
    uniq = {}
    for o in occ_sorted:
        key = o["decoded"]
        if key not in uniq:
            uniq[key] = {"count": 0, "first_owner": o["owner"], "first_offset": o["offset"],
                         "text": o["text"], "bytes": key}
        uniq[key]["count"] += 1
    ulines = [
        "# unique decoded strings from stage 3 (first occurrence order)",
        f"# unique: {len(uniq)}",
        "# format: <count>\\t<first-owner>\\t@<first-offset>\\t<decoded string>",
    ]
    for key, u in uniq.items():
        ulines.append(f"{u['count']}\t{u['first_owner']}\t@{u['first_offset']}\t{u['text']}")
    (AGENTS / "strings_unique.txt").write_text("\n".join(ulines) + "\n", encoding="utf-8")

    # ---- candidates
    cands3 = analyze_candidates(res3)
    # cross layers
    other_summary = []
    other_cands = []
    for name, sp, ap in OTHER_LAYERS:
        if not sp.exists():
            other_summary.append({"name": name, "missing": str(sp)})
            continue
        r = extract_layer(name, sp, ap, owner_mode=False)
        cds = analyze_candidates(r)
        # raw scan for layers without AST
        raw_urls = []
        if not ap or not ap.exists():
            txt = sp.read_text(encoding="utf-8", errors="replace")
            raw_urls = [{"type": k, "url": u, "offset": pos, "line": txt.count("\n", 0, pos) + 1} for k, u, pos in find_scheme_urls(txt)]
        other_summary.append({
            "name": name, "src": str(sp.relative_to(ROOT)),
            "occurrences": len(r["occurrences"]),
            "unique": len({o["decoded"] for o in r["occurrences"]}),
            "concats": len(r["concats"]),
            "url_candidates": len(cds),
            "opaque_skipped": r.get("opaque_skipped", 0),
            "raw_urls": raw_urls[:40],
        })
        for c in cds:
            c["layer"] = name
            other_cands.append(c)
        # collect URL-like strings even if not full URL (for fragments)
        for o in r["occurrences"]:
            txt = o["decoded"].decode("utf-8", "replace")
            if RE_FRAGMENT_TOKENS.search(txt) and len(txt) <= 400:
                other_cands.append({"layer": name, "url": None, "type": "string-fragment",
                                    "owner": o["owner"], "offset": o["offset"], "line": o.get("line", 0), "in": "string",
                                    "note": txt[:250]})
        for u in raw_urls:
            other_cands.append({"layer": name, "url": u["url"], "type": "raw-" + u["type"],
                                "owner": "raw", "offset": u["offset"], "line": u.get("line", 0), "in": "raw",
                                "note": "raw text regex"})

    # de-duplicate other_cands
    def dedupe(cs):
        out = []
        seen = set()
        for c in cs:
            k = (c.get("layer"), c.get("url"), c.get("type"), c.get("owner"), c.get("offset"), c.get("note"))
            if k in seen: continue
            seen.add(k)
            out.append(c)
        return out
    other_cands = dedupe(other_cands)

    # ---- encoded/obfuscated string access heuristic
    # pattern: <base>[<fn>("literal", <number>)] or similar - detect in AST
    enc_hits = find_encoded_access(res3)
    # ---- write JSON candidates
    payload = {
        "stage3": {
            "source": "work/dumps/stage_3_plain.lua",
            "source_chars": len(src),
            "string_occurrences": len(occ),
            "unique_strings": len(uniq),
            "concat_exprs": len(concat_all),
            "outermost_concat_chains": len(outer),
            "const_calls": len(constructs),
            "top_owners": len(res3["owners"]),
            "candidates": cands3,
            "outermost_concats": outer,
            "constant_concats": [c for c in outer if c["all_const"]],
            "encoded_access_hits": enc_hits,
            "constructs": [{"owner": c["owner"], "offset": c["offset"], "text": c["text"], "kind": c["kind"]} for c in constructs],
        },
        "other_layers": other_summary,
        "other_candidates": other_cands,
    }
    (AGENTS / "strings_candidates.json").write_text(json.dumps(payload, indent=1, ensure_ascii=False), encoding="utf-8")

    # ---- report
    write_report(res3, occ, concat_all, outer, constructs, uniq, cands3, other_summary, other_cands, enc_hits, src)
    print("wrote agents/strings.txt, agents/strings_unique.txt, agents/strings_report.md, agents/strings_candidates.json")


def find_encoded_access(res3):
    """Detect suspicious patterns like X[Y("literal", <large number>)] used for string tables."""
    # reload AST and find IndexExpr whose index is a Call with a string literal + big number
    ast = load_ast(AST3)
    sm = SourceMap(SRC3.read_text(encoding="utf-8", errors="surrogateescape"))
    owners = res3["owners"]
    starts = [o[0] for o in owners]
    hits = []
    for node, parent in iter_nodes(ast["root"]):
        if node.get("type") != "AstExprIndexExpr":
            continue
        idx = node.get("index", {})
        if idx.get("type") != "AstExprCall":
            continue
        args = idx.get("args", [])
        if len(args) != 2:
            continue
        has_str = any(a.get("type") == "AstExprConstantString" for a in args)
        has_big = any(a.get("type") == "AstExprConstantNumber" and abs(float(a.get("value", 0))) >= 1000 for a in args)
        if has_str and has_big:
            a, b = sm.span(node["location"])
            fn = idx.get("func", {})
            fn_txt = sm.slice(fn["location"]) if "location" in fn else "?"
            hits.append({
                "owner": owner_at(owners, starts, a, b),
                "offset": a,
                "call": fn_txt,
                "args_src": [sm.slice(x["location"]) for x in args],
                "src": sm.src[a:b][:160],
            })
    return hits


def write_report(res3, occ, concat_all, outer, constructs, uniq, cands3, other_summary, other_cands, enc_hits, src):
    owners = res3["owners"]
    by_kind = collections.Counter()
    for _, _, label, _ in owners:
        by_kind[label.split(":")[0]] += 1
    # occurrences per owner kind
    occ_by_kind = collections.Counter(o["owner"].split(":")[0] for o in occ)
    # owner counts: top protos by string count
    per_owner = collections.Counter(o["owner"] for o in occ)
    # non-ASCII / escaped strings
    nonascii = [o for o in occ if any(b > 126 or (b < 32 and b not in (9, 10, 13)) for b in o["decoded"])]
    # suspicious strings / domains
    scheme_urls = sorted({c["url"] for c in cands3 if c["url"] and c["type"] == "scheme"})
    domain_hits = sorted({c["url"] for c in cands3 if c["url"] and c["type"] == "domain"})
    concat_frag = [c for c in cands3 if c["type"] == "concat-fragment"]

    # classify concats
    const_outer = [c for c in outer if c["all_const"]]
    partial_outer = [c for c in outer if not c["all_const"]]
    frag_outer = [c for c in partial_outer if RE_FRAGMENT_TOKENS.search(c["skeleton"])]

    L = []
    a = L.append
    a("# String extraction report - stage 3")
    a("")
    a("Generated by `agents/extract_strings.py` (read-only static analysis; no code was executed).")
    a("")
    a("## Sources")
    a(f"- `work/dumps/stage_3_plain.lua`: {len(src):,} chars, 1 line, pure ASCII source.")
    a(f"- `work/ast/stage_3_plain.json`: luau-ast JSON AST (locations `line,col - line,col`).")
    a(f"- Owner classification uses `work/dumps/vm_450d986ceeb9678f3455_32.lua` for the 32 VM handler keys.")
    a("")
    a("## Method")
    a("- Every `AstExprConstantString` was located in the AST, sliced from the original source and decoded with Lua/Luau escape rules:")
    a("  `\\a \\b \\f \\n \\r \\t \\v \\\\ \\\" \\' \\ddd \\xXX \\z \\u{...}`, long brackets `[=[...]=]`.")
    a("- I did not trust the AST `value` field directly because `luau-ast` emits raw non-UTF-8 bytes for some numeric escapes (e.g. `\\206`).")
    a("- Each occurrence is mapped to its top-level table item in the `setmetatable({...},{}):jj(...)` table:")
    a("  `proto:<key>` (1,044 readable builders), `vmhandler:<key>` (32 numeric VM handlers), `helper:<key>` (`[9465]`), `named:<name>` (VM dispatchers/opcode handlers/constants), `entry:<key>` (builtins 0..127 etc.).")
    a("- Concatenations (`AstExprBinary` op `Concat`) were flattened and constant-folded with a small evaluator (`string.char`, `string.rep`, constant strings, `tostring`, numeric ops). Outermost chains are reported below.")
    a("- Candidate URLs/domains were matched with scheme regex (`http`, `https`, `ws`, `wss`, `ftp`) plus a bare-domain regex and suspicious-fragment tokens. No URLs were fetched by this agent.")
    a("")
    a("## Counts")
    a(f"- String literal occurrences: **{len(occ)}**")
    a(f"- Unique decoded strings: **{len(uniq)}**")
    a(f"- Top-level table owners: {len(owners)} ({dict(by_kind)})")
    a(f"- Occurrences by owner kind: {dict(occ_by_kind)}")
    a(f"- Concat expressions (all nested): {len(concat_all)}; outermost chains: {len(outer)}")
    a(f"- Outermost fully-constant concat chains: {len(const_outer)}; partial chains: {len(partial_outer)}")
    a(f"- Constant-evaluable `string.char`/`string.rep` calls outside concat: {len(constructs)}")
    a(f"- String literals containing non-ASCII/control bytes after decoding: {len(nonascii)}")
    a(f"- Encoded-access heuristics `<x>[<fn>(\"lit\", <big-number>)]`: {len(enc_hits)}")
    a("")
    a("## Files written")
    a("- `agents/strings.txt`: all literal occurrences, sorted by byte offset: `<owner>\\t@<offset>\\t<decoded>`.")
    a("- `agents/strings_unique.txt`: unique decoded strings with count, first owner/offset.")
    a("- `agents/strings_candidates.json`: machine-readable occurrences-relevant candidates, outer concat chains, encoded-access hits, cross-layer candidates.")
    a("- `agents/strings_report.md`: this file.")
    a("")
    a("## URL / domain candidates in stage 3")
    if scheme_urls or domain_hits:
        a("| Type | Value | Owner | Offset | Context (source around offset) |")
        a("|---|---|---|---|---|")
        rows = [c for c in cands3 if c["url"]]
        seen_rows = set()
        for c in rows:
            k = (c["url"], c["owner"], c["offset"])
            if k in seen_rows: continue
            seen_rows.add(k)
            ctx = src[max(0, c["offset"] - 70):c["offset"] + 130]
            ctx = ctx.replace("\n", " ").replace("|", "/")
            a(f"| {c['type']} | `{c['url']}` | `{c['owner']}` | {c['offset']} | `{ctx[:220]}` |")
    else:
        a("- No scheme URLs or bare domains matched in stage 3 decoded strings or constant concats.")
    a("")
    a("### URL Hunter handoff (stage 3)")
    if domain_hits or scheme_urls:
        a("- Stage 3 has no `http(s)://`, `ws(s)://` or `ftp://` URL literal. It has bare domain(s) only:")
        for d in domain_hits:
            hits = [c for c in cands3 if c.get("url") == d]
            owners = sorted({c["owner"] for c in hits})
            a(f"  - `{d}`: {len(hits)} occurrence(s) in {owners}; candidate URL forms to test: `https://{d}/`, `http://{d}/` (bare domain, not written with a scheme in stage 3).")
        a("- Context: in `proto:12292` and `proto:14294`, `nobulem.wtf` is the default notification `Title` (UI branding) and is not concatenated with a scheme or path in stage 3. It is still listed because the URL rule includes bare domains.")
    else:
        a("- No stage 3 domain/URL candidates.")
    a("- Non-HTTP Roblox asset schemes found in stage 3 literals (not fetchable with curl/wget; recorded for completeness):")
    asset_hits = [o for o in occ if re.search(r"rbxasset(?:id)?://", o["decoded"].decode("utf-8", "replace"))]
    for o in asset_hits[:12]:
        a(f"  - `{o['owner']}` @{o['offset']}: `{o['text'][:120]}`")
    if len(asset_hits) > 12:
        a(f"  - ... and {len(asset_hits) - 12} more `rbxasset*://` literals in `strings.txt`.")
    a("- Local path fragments, not URLs: `\"nobulem/duo\" .. \"/\" .. name .. \".json\"` in `proto:3301` @241032, `proto:9311` @826533 and `nobulem/duo` in `proto:8760` @585310; used with `writefile`/`readfile`/`isfile` (executor local files).")
    a("")
    a("### Partial concat fragments with URL-ish tokens")
    if concat_frag:
        for c in concat_frag[:40]:
            a(f"- `{c['owner']}` @{c['offset']}: {c['note'][:320]}")
        if len(concat_frag) > 40:
            a(f"- ... {len(concat_frag) - 40} more in `strings_candidates.json`")
    else:
        a("- None.")
    a("")
    a("## Split / concatenated string findings")
    a(f"- Fully constant outermost concat chains: {len(const_outer)}.")
    for c in const_outer[:80]:
        val = c["value"].decode("utf-8", "replace") if c["value"] else ""
        a(f"  - `{c['owner']}` @{c['offset']}: `{disp(c['value'] or b'')[:200]}`  (from `{c['skeleton'][:180]}`)")
    if len(const_outer) > 80:
        a(f"  - ... {len(const_outer) - 80} more in `strings_candidates.json` (`stage3.constant_concats`).")
    if not const_outer:
        a("- None: no constant-only concat chain was found.")
    a("")
    a("### Partially constant chains that contain URL/domain fragments")
    if frag_outer:
        for c in frag_outer[:60]:
            a(f"- `{c['owner']}` @{c['offset']}: `{c['skeleton'][:300]}`")
        if len(frag_outer) > 60:
            a(f"- ... {len(frag_outer) - 60} more in `strings_candidates.json`.")
    else:
        a("- None. The tested fragment tokens were not present in partial concat skeletons.")
    a("")
    a("### Other partial concat chains (counts only)")
    a(f"- {len(partial_outer)} partial chains; most are runtime messages/formatting (e.g. `\"Countermeasures: \" .. value`). Full list in `strings_candidates.json` (`outermost_concats`).")
    a("")
    a("## Encoded / suspicious string-table access")
    if enc_hits:
        a("Pattern `<table>[<fn>(\"literal\", <big number>)]` looks like an in-script string lookup/decoder (not plain literals).")
        by_owner = collections.Counter(h["owner"] for h in enc_hits)
        a(f"- Hits: {len(enc_hits)} across {len(by_owner)} owners: {dict(by_owner)}")
        for h in enc_hits[:30]:
            a(f"  - `{h['owner']}` @{h['offset']}: `{h['src']}` (call `{h['call']}`, args `{h['args_src']}`)")
        if len(enc_hits) > 30:
            a(f"  - ... {len(enc_hits) - 30} more in `strings_candidates.json` (`stage3.encoded_access_hits`).")
    else:
        a("- No `<table>[<fn>(\"literal\", <big number>)]` hits.")
    a("")
    a("## Non-ASCII / control-byte literals (decoded)")
    if nonascii:
        for o in nonascii[:60]:
            a(f"- `{o['owner']}` @{o['offset']}: raw=`{o['raw'][:80]}` decoded=`{o['text'][:120]}`")
        if len(nonascii) > 60:
            a(f"- ... {len(nonascii) - 60} more in `strings.txt` / `strings_candidates.json`.")
    else:
        a("- None.")
    a("")
    a("## Ownership highlights (most string literals)")
    for owner, cnt in per_owner.most_common(25):
        a(f"- `{owner}`: {cnt}")
    a("")
    a("## URL Hunter handoff (cross-layer candidates)")
    a("Unique full/bare URL candidates found outside stage 3 (source line/offset details below):")
    seen_urls = {}
    for c in other_cands:
        if c.get("url"):
            key = c["url"]
            if key not in seen_urls:
                seen_urls[key] = c
    for u, c in sorted(seen_urls.items()):
        srcf = next((s['src'] for s in other_summary if s['name'] == c.get('layer')), '?')
        a(f"- `{u}` - layer `{c.get('layer')}`, type `{c['type']}`, file `{srcf}` line {c.get('line', '?')}, offset {c['offset']}")
    a("")
    a("Non-HTTP schemes (Roblox assets, not for HTTP fetch): `rbxassetid://...`, `rbxasset://...` appear in stage 1, stage 4 and stage 3 literals; `debug.info`/`pane.Top`-style false positives from earlier regex passes were removed.")
    a("")
    a("## Cross-layer check (stages 1/2/4, vm dump, hooked.txt)")
    for s in other_summary:
        if "missing" in s:
            a(f"- {s['name']}: MISSING {s['missing']}")
            continue
        extra = f" opaque_literals_skipped={s.get('opaque_skipped', 0)}" if s.get("opaque_skipped") else ""
        a(f"- **{s['name']}** (`{s['src']}`): literals={s['occurrences']} unique={s['unique']} concats={s['concats']} url_candidates={s['url_candidates']}{extra}")
        for c in [x for x in other_cands if x.get("layer") == s["name"] and x.get("url")][:20]:
            a(f"  - {c['type']}: `{c['url']}` (line {c.get('line', '?')}, offset {c['offset']}) {c['note'][:160]}")
    a("- Stage 2 note: the loader has two huge opaque string literals (encrypted payload blobs, > 40 KB each). They were excluded from domain/URL regex scanning because high-entropy blobs produce random false matches; no real URL literal was found in the 35 short stage-2 literals. The URL `https://api.luarmor.net/files/v4/loaders/450d986ceeb9678f3455712371a99053.lua` appears only in the vm/hooked headers and dump metadata, not inside stage 3 source.")
    a("")
    a("### Cross-layer fragment strings (not full URLs) worth checking by URL Hunter")
    frags = [c for c in other_cands if c.get("type") in ("string-fragment", "concat-fragment")]
    # filter out pure Roblox asset scheme fragments to keep the list focused
    for c in frags[:50]:
        a(f"- `{c.get('layer')}` line {c.get('line', '?')} @{c['offset']} ({c['owner']}): {c['note'][:220]}")
    if len(frags) > 50:
        a(f"- ... {len(frags) - 50} more in `strings_candidates.json` (`other_candidates`).")
    a("")
    a("## Notes / limitations")
    a("- All 5,580 literals in stage 3 are plain source literals; no encrypted string blob was found inside stage 3 itself by the AST scan. The 635,786-byte `dump_chunk3_arg1.bin` is handled by the Stage2/VM analysts (it is high-entropy and may contain encoded bytecode/strings).")
    a("- Runtime-built strings from table lookups or hashed keys cannot be recovered by pure constant folding; see the encoded-access section and `agents/strings_candidates.json`.")
    a("- Literal string decoding follows Lua rules; for `\\ddd` sequences, bytes are preserved and shown as UTF-8 when valid (e.g. `\\226\\128\\162` -> `•`), otherwise as `\\xNN`.")
    (AGENTS / "strings_report.md").write_text("\n".join(L) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
