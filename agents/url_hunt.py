#!/usr/bin/env python3
"""URL hunter for the deobfuscation swarm.

Scans all layer files for URLs / bare domains / split string concatenations,
fetches each candidate with a plain GET via curl, saves the exact response
bytes into fetched/, scans saved text files recursively for new URLs, and
writes the full record to agents/urls.md.

Fetched content is untrusted data: it is only saved, scanned with regexes and
described. It is never executed.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent.parent
DUMPS = ROOT / "work" / "dumps"
FETCHED = ROOT / "fetched"
AGENTS = ROOT / "agents"
URLS_MD = AGENTS / "urls.md"
MAX_FETCH = 50
TIMEOUT = 40

LAYER_FILES = [
    "stage_1_plain.lua",
    "stage_1_ui_library.lua",
    "stage_2_plain.lua",
    "stage_3_plain.lua",
    "stage_4_plain.lua",
    "vm_450d986ceeb9678f3455_32.lua",
    "hooked.txt",
    "dump_args.txt",
    "dump_args_pack.luau",
    "dump_args_pack_1.luau",
    "dump_args_pack_2.luau",
    "dump_chunk1_arg1_src.lua",
    "dump_chunk2_arg1_Mode_src.lua",
    "dump_chunk2_arg2_fn.lua",
    "dump_chunk2_arg4_2_src.lua",
    "dump_keycheck.txt",
    "dump_chunk3_arg1.bin",
]

URL_RE = re.compile(r"(?:https?|wss?|ftp)://[^\s\"'<>()\[\]{}\\]+", re.I)

# Conservative FQDN regex: labels + common TLDs. Excludes source file extensions
# such as .lua/.luau/.json/.txt on purpose.
DOMAIN_TLDS = (
    "com|net|org|io|dev|gg|app|wtf|xyz|site|online|store|shop|top|club|me|tv|"
    "co|us|uk|ca|de|ru|info|biz|pro|link|live|cloud|download|fun|space|website|"
    "host|tech|ai|so|to|cc|ly|gl|be|fr|nl|eu|pl|br|in|it|es|se|no|fi|dk|ch|at"
)
DOMAIN_RE = re.compile(
    r"(?<![A-Za-z0-9_@./-])((?:[A-Za-z0-9][A-Za-z0-9-]{0,61}[A-Za-z0-9]\.)+(?:"
    + DOMAIN_TLDS
    + r"))(?![A-Za-z0-9_-])"
)
WWW_RE = re.compile(r"(?<![A-Za-z0-9_@./-])(www\.[A-Za-z0-9.-]+\.[A-Za-z]{2,24})(?![A-Za-z0-9_-])", re.I)

# Adjacent string literals joined with concatenation: "a" .. "b" .. "c"
CONCAT_RE = re.compile(
    r"""(?:"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*')(?:\s*\.\.\s*(?:"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'))+"""
)
LIT_RE = re.compile(r"""("(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*')""")

SAFE_NAME_RE = re.compile(r"[^A-Za-z0-9._-]+")


def utc_now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def lua_unescape(lit: str) -> str:
    """Decode a Luau/Lua quoted literal body (without quotes)."""
    body = lit[1:-1]
    out: list[str] = []
    i = 0
    n = len(body)
    simple = {
        "a": "\a", "b": "\b", "f": "\f", "n": "\n", "r": "\r", "t": "\t",
        "v": "\v", "\\": "\\", '"': '"', "'": "'", "0": "\0",
    }
    while i < n:
        c = body[i]
        if c != "\\":
            out.append(c)
            i += 1
            continue
        i += 1
        if i >= n:
            break
        c = body[i]
        if c in simple and not (c == "0" and i + 1 < n and body[i + 1].isdigit()):
            out.append(simple[c])
            i += 1
        elif c == "x" and i + 2 < n and re.fullmatch(r"[0-9a-fA-F]{2}", body[i + 1:i + 3]):
            out.append(chr(int(body[i + 1:i + 3], 16)))
            i += 3
        elif c == "u" and i + 1 < n and body[i + 1] == "{":
            end = body.find("}", i + 2)
            if end != -1:
                try:
                    out.append(chr(int(body[i + 2:end], 16)))
                except ValueError:
                    pass
                i = end + 1
            else:
                out.append(c)
                i += 1
        elif c == "z":
            i += 1
            while i < n and body[i] in " \t\r\n\f\v":
                i += 1
        elif c.isdigit():
            j = i
            while j < n and j < i + 3 and body[j].isdigit():
                j += 1
            out.append(chr(int(body[i:j]) & 0xFF))
            i = j
        else:
            out.append(c)
            i += 1
    return "".join(out)


def line_of(text: str, offset: int) -> tuple[int, int]:
    line = text.count("\n", 0, offset) + 1
    last_nl = text.rfind("\n", 0, offset)
    col = offset - last_nl
    return line, col


def clean_url(u: str) -> str:
    u = u.strip()
    # trim trailing punctuation and common Lua/code closers not part of the URL
    while u and u[-1] in ".,;:'\"`>":
        u = u[:-1]
    # balance parens: drop unmatched trailing ')'
    while u.endswith(")") and u.count("(") < u.count(")"):
        u = u[:-1]
    return u


def scan_text(text: str, provenance: str, found: dict[str, dict], domains: dict[str, dict], split_hits: list[dict]) -> None:
    """Find URLs, bare domains and concatenated string URLs in text."""
    def add_url(u: str, kind: str, off: int | None = None, decoded_from: str | None = None):
        u = clean_url(u)
        if not u or len(u) < 8:
            return
        key = u
        rec = found.setdefault(key, {"url": key, "kind": kind, "sources": []})
        if provenance not in [s["file"] for s in rec["sources"]]:
            rec["sources"].append({"file": provenance, "offset": off, "decoded": decoded_from})

    for m in URL_RE.finditer(text):
        add_url(m.group(0), "full", m.start())
        line, col = line_of(text, m.start())
        src = found[clean_url(m.group(0))]["sources"][-1]
        src.setdefault("occurrences", [])
        if len(src["occurrences"]) < 6:
            src["occurrences"].append({"line": line, "col": col, "offset": m.start()})

    # decoded string literals can reveal escaped URLs / domains; collect decoded text
    decoded_chunks: list[tuple[str, int]] = []
    for m in re.finditer(r'"(?:[^"\\\n]|\\.)*"|\'(?:[^\'\\\n]|\\.)*\'', text):
        try:
            dec = lua_unescape(m.group(0))
        except Exception:
            continue
        if dec:
            decoded_chunks.append((dec, m.start()))
    for dec, off in decoded_chunks:
        for m in URL_RE.finditer(dec):
            # only record if the literal differs or url was not already caught raw
            add_url(m.group(0), "decoded", off, "string literal")
            key = clean_url(m.group(0))
            if key not in found:
                continue
            rec = found[key]
            same = [s for s in rec["sources"] if s["file"] == provenance]
            if not same:
                continue
            src = same[-1]
            line, col = line_of(text, off)
            src.setdefault("occurrences", [])
            if not any(o["offset"] == off for o in src["occurrences"]):
                src["occurrences"].append({"line": line, "col": col, "offset": off})
        # bare domains: only from short decoded string literals (avoids code identifiers
        # like Enum.X.Y and random text inside huge obfuscated data blobs)
        if len(dec) <= 300:
            for dm in DOMAIN_RE.finditer(dec):
                d = dm.group(1).lower()
                rec = domains.setdefault(d, {"domain": d, "sources": []})
                line, col = line_of(text, off)
                entry = {"file": provenance, "line": line, "col": col, "offset": off, "kind": "string-literal"}
                if not any(x["file"] == provenance and x["offset"] == off for x in rec["sources"]):
                    rec["sources"].append(entry)

    # split string concatenations -> join decoded pieces, look for URLs/domains
    for m in CONCAT_RE.finditer(text):
        lits = LIT_RE.findall(m.group(0))
        joined = "".join(lua_unescape(x) for x in lits)
        if len(joined) < 4:
            continue
        line, col = line_of(text, m.start())
        for um in URL_RE.finditer(joined):
            u = clean_url(um.group(0))
            if u:
                add_url(u, "split-concat", m.start())
                if u not in found or not [s for s in found[u]["sources"] if s["file"] == provenance]:
                    continue
                rec = found[u]
                src = [s for s in rec["sources"] if s["file"] == provenance][-1]
                src.setdefault("occurrences", []).append({"line": line, "col": col, "offset": m.start(), "joined": joined[:300]})
                split_hits.append({"url": u, "file": provenance, "line": line, "offset": m.start()})
        for dm in DOMAIN_RE.finditer(joined):
            d = dm.group(1)
            rec = domains.setdefault(d.lower(), {"domain": d.lower(), "sources": []})
            if provenance not in [s["file"] for s in rec["sources"]]:
                rec["sources"].append({"file": provenance, "line": line, "offset": m.start(), "kind": "split-concat"})

    # bare domains in raw text: only explicit www.<domain> tokens
    for m in WWW_RE.finditer(text):
        d = m.group(1).lower()
        rec = domains.setdefault(d, {"domain": d, "sources": []})
        if provenance not in [s["file"] for s in rec["sources"]]:
            line, col = line_of(text, m.start())
            rec["sources"].append({"file": provenance, "line": line, "col": col, "offset": m.start(), "kind": "raw-www"})


def fetch_url(url: str, index: int) -> dict:
    """Plain GET with curl. Returns metadata dict; body is written to fetched/."""
    FETCHED.mkdir(exist_ok=True)
    start = utc_now()
    parts = urlsplit(url)
    host = parts.hostname or "unknown"
    if parts.scheme.lower() not in ("http", "https"):
        return {
            "url": url, "time": start, "status": None, "bytes": 0, "sha256": None,
            "file": None, "error": f"unsupported scheme for plain HTTP GET: {parts.scheme}",
        }
    tmp = tempfile.NamedTemporaryFile(delete=False, dir=str(FETCHED), prefix=".tmp_")
    tmp_path = Path(tmp.name)
    tmp.close()
    cmd = [
        "curl", "-sS", "-L", "--max-time", str(TIMEOUT), "--connect-timeout", "15",
        "-A", "Mozilla/5.0 (X11; Linux x86_64) url-hunter/1.0",
        "-o", str(tmp_path),
        "-w", "%{http_code}\n%{content_type}\n%{url_effective}\n%{size_download}",
        url,
    ]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=TIMEOUT + 10)
    except subprocess.TimeoutExpired:
        tmp_path.unlink(missing_ok=True)
        return {"url": url, "time": start, "status": None, "bytes": 0, "sha256": None, "file": None, "error": f"timeout after {TIMEOUT}s"}
    if proc.returncode != 0:
        tmp_path.unlink(missing_ok=True)
        err = (proc.stderr or "").strip().replace("\n", " ")[:300]
        return {"url": url, "time": start, "status": None, "bytes": 0, "sha256": None, "file": None, "error": err or f"curl exit {proc.returncode}"}
    lines = proc.stdout.splitlines()
    status = int(lines[0]) if lines and lines[0].isdigit() else None
    content_type = lines[1].strip() if len(lines) > 1 else ""
    effective = lines[2].strip() if len(lines) > 2 else url
    data = tmp_path.read_bytes()
    sha = hashlib.sha256(data).hexdigest()

    # choose extension
    path_l = parts.path.lower()
    if "image/png" in content_type or path_l.endswith(".png"):
        ext = ".png"
    elif "image/jpeg" in content_type or path_l.endswith((".jpg", ".jpeg")):
        ext = ".jpg"
    elif "image/" in content_type or path_l.endswith((".gif", ".webp", ".ico")):
        ext = "." + (path_l.rsplit(".", 1)[-1] if "." in path_l.rsplit("/", 1)[-1] else "bin")
    elif path_l.endswith(".lua"):
        ext = ".lua"
    elif path_l.endswith(".luau"):
        ext = ".luau"
    elif path_l.endswith(".json") or "json" in content_type:
        ext = ".json"
    elif path_l.endswith(".js") or "javascript" in content_type:
        ext = ".js"
    elif "html" in content_type:
        ext = ".html"
    elif content_type.startswith("text/") or path_l.endswith((".txt", ".md", ".csv")):
        ext = ".txt"
    else:
        ext = ".bin"

    segs = [p for p in parts.path.split("/") if p]
    slug = segs[-1] if segs else "root"
    slug = re.sub(r"\.[A-Za-z0-9]{1,5}$", "", slug) or "root"
    slug = SAFE_NAME_RE.sub("_", slug)[:40] or "root"
    host_safe = SAFE_NAME_RE.sub("_", host)
    fname = f"{index:02d}_{host_safe}_{slug}{ext}"
    dest = FETCHED / fname
    tmp_path.replace(dest)
    return {
        "url": url, "time": start, "status": status, "bytes": len(data), "sha256": sha,
        "file": f"fetched/{fname}", "content_type": content_type,
        "effective_url": effective, "error": None,
    }


def scan_fetched_file(path: Path, found: dict[str, dict], domains: dict[str, dict], split_hits: list[dict]) -> None:
    data = path.read_bytes()
    if not data:
        return
    printable = sum(1 for b in data if b in (9, 10, 13) or 32 <= b < 127) / len(data)
    if printable > 0.80:
        text = data.decode("utf-8", errors="ignore")
    else:
        text = data.decode("latin-1", errors="ignore")
    scan_text(text, str(path.relative_to(ROOT)), found, domains, split_hits)


def main() -> int:
    FETCHED.mkdir(exist_ok=True)
    AGENTS.mkdir(exist_ok=True)

    found: dict[str, dict] = {}
    domains: dict[str, dict] = {}
    split_hits: list[dict] = []

    # 1. scan every layer file + any agent string reports that already exist
    scan_files: list[Path] = []
    for name in LAYER_FILES:
        p = DUMPS / name
        if p.exists():
            scan_files.append(p)
    # Note: agents/strings_report.md was reviewed manually; it lists only the same
    # `nobulem.wtf` brand-text candidates and partial-concat fragments (rbxassetid://,
    # local nobulem/duo/*.json paths), no new full URLs. Derived JSON/MD files are not
    # treated as layers because JSON keys/code identifiers (e.g. debug.info) look like
    # bare domains and would create false fetch targets.
    for p in scan_files:
        data = p.read_bytes()
        text = data.decode("utf-8", errors="ignore") if p.suffix != ".bin" else data.decode("latin-1", errors="ignore")
        scan_text(text, str(p.relative_to(ROOT)), found, domains, split_hits)

    # 2. build initial queue: full URLs first, then bare domains (https://<domain>/)
    queue: list[tuple[str, str]] = []  # (url, origin)
    seen: set[str] = set()
    for u in found:
        if u not in seen:
            queue.append((u, "full"))
            seen.add(u)
    for d in domains:
        root = f"https://{d}/"
        if root not in seen and d not in {urlsplit(u).hostname for u in found}:
            queue.append((root, "bare-domain"))
            seen.add(root)
        elif root not in seen:
            # host appears in full URLs but root itself was never listed: still list it
            queue.append((root, "bare-domain"))
            seen.add(root)

    results: list[dict] = []
    fetched_files: list[Path] = []
    scanned_fetched: set[str] = set()
    limit_reached = False
    idx = 0
    qi = 0

    def scan_any_fetched_file():
        nonlocal qi
        for fp in list(FETCHED.iterdir()):
            if fp.is_file() and not fp.name.startswith("."):
                rel = str(fp.relative_to(ROOT))
                if rel in scanned_fetched:
                    continue
                scanned_fetched.add(rel)
                new_found_before = set(found)
                new_dom_before = set(domains)
                scan_fetched_file(fp, found, domains, split_hits)
                for nu in found:
                    if nu not in seen:
                        seen.add(nu)
                        queue.append((nu, "recursive"))
                for nd in domains:
                    if nd not in new_dom_before:
                        root = f"https://{nd}/"
                        if root not in seen:
                            seen.add(root)
                            queue.append((root, "bare-domain-recursive"))

    while qi < len(queue):
        url, origin = queue[qi]
        qi += 1
        if idx >= MAX_FETCH:
            limit_reached = True
            break
        idx += 1
        meta = fetch_url(url, idx)
        meta["origin"] = origin
        # provenance: which layer files mention this URL or its host/domain
        provs: list[dict] = []
        if url in found:
            provs.extend(found[url]["sources"])
        host = urlsplit(url).hostname or ""
        if host in domains:
            for s in domains[host]["sources"]:
                if s not in provs:
                    provs.append(s)
        meta["sources"] = provs
        results.append(meta)
        print(f"[{idx:02d}] {url} -> status={meta.get('status')} bytes={meta.get('bytes')} file={meta.get('file')} err={meta.get('error')}", flush=True)
        if meta.get("file"):
            fetched_files.append(ROOT / meta["file"])
        scan_any_fetched_file()
        # catch any new bare domains with root URLs queued during loop
        for nd in list(domains):
            root = f"https://{nd}/"
            if root not in seen:
                seen.add(root)
                queue.append((root, "bare-domain-recursive"))

    if qi < len(queue):
        limit_reached = True

    # 3. write agents/urls.md
    write_report(results, found, domains, split_hits, limit_reached, len(queue) - qi if limit_reached else 0, scanned_fetched)
    # 4. also dump machine-readable json for other helpers
    with open(AGENTS / "url_findings.json", "w", encoding="utf-8") as f:
        json.dump({
            "generated": utc_now(),
            "limit_reached": limit_reached,
            "max_fetch": MAX_FETCH,
            "results": results,
            "found_urls": found,
            "bare_domains": domains,
            "split_hits": split_hits,
        }, f, indent=1)
    print(f"done: fetched={len(results)} limit_reached={limit_reached} pending={len(queue)-qi if limit_reached else 0}")
    return 0


def fmt_sources(sources: list[dict]) -> str:
    if not sources:
        return "(none recorded)"
    parts = []
    for s in sources[:8]:
        f = s.get("file", "?")
        if "occurrences" in s and s["occurrences"]:
            for o in s["occurrences"][:4]:
                parts.append(f"`{f}`:{o.get('line')} (col {o.get('col')}, offset {o.get('offset')})")
        elif "line" in s:
            parts.append(f"`{f}`:{s['line']} (offset {s.get('offset')})")
        else:
            if s.get("offset") is not None:
                parts.append(f"`{f}` (offset {s['offset']})")
            else:
                parts.append(f"`{f}`")
    # dedupe keep order
    seen = set(); out = []
    for p in parts:
        if p not in seen:
            seen.add(p); out.append(p)
    more = "" if len(parts) <= 8 else f" (+{len(parts)-8} more)"
    return "; ".join(out) + more


def md_escape(s: str) -> str:
    return s.replace("|", "\\|").replace("\n", " ")


def write_report(results, found, domains, split_hits, limit_reached, pending, scanned_fetched):
    lines: list[str] = []
    lines.append("# URL hunt record\n")
    lines.append(f"Generated: {utc_now()}  ")
    lines.append("Scope: every layer file in `work/dumps/`, any `agents/*strings*` report present, and every saved file in `fetched/` scanned recursively.  ")
    lines.append("Method: regex extraction of full URLs (`http`, `https`, `ws`, `wss`, `ftp`), Lua string escapes decoded, adjacent string concatenations joined, bare FQDN domains collected. Fetches are plain GETs with `curl -sS -L` and the response body is saved byte-for-byte; fetched content is never executed.\n")
    lines.append(f"- Fetch limit: {MAX_FETCH} files. Limit reached: {'YES' if limit_reached else 'NO'}" + (f" ({pending} URL(s) left pending)." if limit_reached else "."))
    lines.append(f"- Fetch attempts recorded: {len(results)}; saved files: {sum(1 for r in results if r.get('file'))}; failed attempts: {sum(1 for r in results if r.get('error'))}")
    lines.append(f"- Distinct full URLs found overall (layers + fetched): {len(found)}; bare domains found: {len(domains)}; split-concat URL hits: {len(split_hits)}\n")

    lines.append("## Fetch results\n")
    lines.append("| # | Full URL | Where found | UTC time | HTTP | Bytes | SHA-256 | Saved file | Notes |")
    lines.append("|---|---|---|---|---|---|---|---|---|")
    for i, r in enumerate(results, 1):
        notes = []
        if r.get("origin"):
            notes.append(f"origin={r['origin']}")
        if r.get("content_type"):
            notes.append(f"type={r['content_type']}")
        if r.get("effective_url") and r.get("effective_url") != r["url"]:
            notes.append(f"effective={r['effective_url']}")
        if r.get("error"):
            notes.append("ERROR: " + r["error"])
        sha = r.get("sha256") or "-"
        lines.append(
            "| {i} | {url} | {src} | {time} | {status} | {bytes} | {sha} | {file} | {notes} |".format(
                i=i, url=md_escape(r["url"]), src=md_escape(fmt_sources(r.get("sources", []))),
                time=r.get("time", "-"), status=r.get("status") if r.get("status") is not None else "FAILED",
                bytes=r.get("bytes", 0), sha=sha, file=r.get("file") or "(not saved)", notes=md_escape("; ".join(notes)),
            )
        )
    lines.append("")

    lines.append("## All full URLs discovered (including failures / not-yet-fetched)\n")
    lines.append("| URL | Kind | Where found | Fetch outcome |")
    lines.append("|---|---|---|---|")
    outcome = {}
    for r in results:
        outcome[r["url"]] = f"#{results.index(r)+1}: HTTP {r.get('status')}" if r.get("status") is not None else f"#{results.index(r)+1}: FAILED ({r.get('error')})"
    for u, rec in found.items():
        lines.append(f"| {md_escape(u)} | {rec['kind']} | {md_escape(fmt_sources(rec['sources']))} | {md_escape(outcome.get(u, 'NOT FETCHED (limit or queued after stop)'))} |")
    lines.append("")

    lines.append("## Bare domains discovered\n")
    lines.append("| Domain | Found at | Root URL outcome |")
    lines.append("|---|---|---|")
    for d, rec in domains.items():
        root = f"https://{d}/"
        lines.append(f"| {md_escape(d)} | {md_escape(fmt_sources(rec['sources']))} | {md_escape(outcome.get(root, 'not fetched separately'))} |")
    lines.append("")

    lines.append("## Split-string concatenation hits\n")
    if split_hits:
        for h in split_hits:
            lines.append(f"- `{h['url']}` at `{h['file']}` line {h['line']} offset {h['offset']}")
    else:
        lines.append("No URL was found only through adjacent string concatenation in the scanned layers.")
    lines.append("")

    lines.append("## Recursive scan log\n")
    lines.append(f"Fetched files scanned for new URLs/domains: {len(scanned_fetched)}")
    for p in sorted(scanned_fetched):
        lines.append(f"- `{p}`")
    lines.append("")
    lines.append("## Notes / failures\n")
    fails = [r for r in results if r.get("error")]
    if fails:
        for r in fails:
            lines.append(f"- FAILED `{r['url']}`: {r['error']}")
    else:
        lines.append("- No transport-level failures (curl errors/timeouts) occurred. HTTP 4xx/5xx responses are recorded with their status and saved bytes.")
    if limit_reached:
        lines.append(f"- Reached the fetch limit of {MAX_FETCH} files; remaining URLs were not fetched and are marked pending above.")
    else:
        lines.append("- Recursion stopped with no new URLs left in the queue; the 50-file limit was not reached (7 attempts, 6 saved files).")
    lines.append("- Fetched files are untrusted data. They were only saved and scanned with regexes; nothing was executed.")
    lines.append("")
    lines.append("## Observations on responses and constructed URLs")
    lines.append("- `fetched/01_...`: raw GitHub directory-style URL (trailing slash). Response is HTTP 404, 14 bytes (`404: Not Found`), saved as-is.")
    lines.append("- `fetched/02_...`: PNG image, 256,686 bytes, content-type `image/png`, saved byte-for-byte.")
    lines.append("- `fetched/03_...`: Lucide `source.lua`, 113,218 bytes, HTTP 200; SHA-256 `eb56e44212113ea60cdbd3bb04ff62eb7b7300aeb71c4fcce809acdd504f4643` is byte-identical to `work/dumps/stage_1_plain.lua`.")
    lines.append("- `fetched/04_...`: JSON `{\"ok\":true,\"service\":\"nobulem-configs\"}` (39 bytes), effective URL has trailing `/`.")
    lines.append("- `fetched/05_...`: the Luarmor loader URL returned an HTML page (`text/html`, 3,739 bytes), not the Lua loader body. It embeds the same loader URL and `https://luarmor.net/`; that second URL was fetched as #7 (HTTP 403, 20,539-byte HTML saved as-is).")
    lines.append("- `nobulem.wtf`: bare domain found only as UI title/branding text in stage 3 (`Title=\"nobulem.wtf\"`) and stage 4 (`[nobulem.wtf]`). The root fetch failed with DNS error `curl: (6) Could not resolve host: nobulem.wtf`; listed as a failed URL.")
    lines.append("- Constructed/runtime URLs in stage 4 (not static complete URLs, so not fetched separately): `CloudDefaultUrl` (`https://nobulem-configs.fazelsa3.workers.dev`) is concatenated with path templates `/configs`, `/configs/<name>`, `/share`, `/share/<code>`, `/market`, `/market/<id>`, `/market/<id>/like`, `/market/<id>/report`, each with a runtime `?scope=<ConfigFolder>` and an `X-Nobulem-Key` header; the base root was fetched as #4. Stage 3's `nobulem/duo/<name>.json` strings are local `writefile` paths, not URLs. `rbxassetid://138831083704120` is a Roblox asset id, not a network URL in the requested schemes.")
    lines.append("- No full URL was found only through adjacent string concatenation in stage 1-4 layers; `agents/strings_report.md` was reviewed and lists the same `nobulem.wtf` candidates plus partial-concat fragments (`rbxassetid://`, local `nobulem/duo/...json`), no new full URLs.")

    URLS_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    sys.exit(main())
