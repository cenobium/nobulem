#!/usr/bin/env python3
"""verify_helpers.py - safe verification harness for the Lua deobfuscation project.

Run from the project root:
    python3 agents/verify_helpers.py [--candidate agents/clean_candidate.lua]

What it does:
  1. Syntax/parse checks with tools/luau/luau-compile --only-parse.
  2. Structural checks on work/dumps/* and work/ast/stage_3_plain.json.
  3. Sandboxed runtime tests of the stage-3 proto table (verify_harness.luau).
  4. Sandboxed entry probe for stage 3 + dump_chunk3_arg1.bin (Luau only).
  5. If a clean candidate exists: parse it, compare strings and run the same
     proto tests against it, comparing outputs with the original baseline.

Safety: every runtime test runs in a separate `tools/luau/luau` process with
a timeout, a restricted environment, blocked require and stubbed Roblox
globals. Nothing from fetched/ is loaded or executed.
"""
from __future__ import annotations

import argparse
import collections
import hashlib
import json
import math
import os
import re
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DUMPS = os.path.join(ROOT, "work", "dumps")
AST_DIR = os.path.join(ROOT, "work", "ast")
LUAU_DIR = os.path.join(ROOT, "tools", "luau")
LUAU = os.path.join(LUAU_DIR, "luau")
LUAU_COMPILE = os.path.join(LUAU_DIR, "luau-compile")
LUAU_AST = os.path.join(LUAU_DIR, "luau-ast")
AGENTS = os.path.join(ROOT, "agents")
HARNESS = os.path.join(AGENTS, "verify_harness.luau")

OUT_LINES: list[str] = []


def emit(line: str = "") -> None:
    OUT_LINES.append(line)
    print(line)


def sha256(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def short(s: str, n: int = 300) -> str:
    s = s.replace("\r", "\\r").replace("\n", "\\n")
    return s if len(s) <= n else s[:n] + f"...<+{len(s) - n} chars>"


def _dec(b) -> str:
    if b is None:
        return ""
    if isinstance(b, bytes):
        return b.decode("utf-8", "replace")
    return b


def run(cmd: list[str], timeout: int = 120) -> tuple[int, str, str, bool]:
    """Run a command, capturing bytes and decoding leniently (luau-ast can emit raw bytes)."""
    try:
        p = subprocess.run(cmd, cwd=ROOT, capture_output=True, timeout=timeout)
        return p.returncode, _dec(p.stdout), _dec(p.stderr), False
    except subprocess.TimeoutExpired as e:
        return -9, _dec(e.stdout), _dec(e.stderr), True


# ---------------------------------------------------------------------------
# 1. Syntax checks
# ---------------------------------------------------------------------------
def syntax_checks(candidate: str | None) -> dict:
    emit("== 1. SYNTAX / PARSE CHECKS (luau-compile --only-parse) ==")
    inputs = [
        "work/dumps/stage_1_plain.lua",
        "work/dumps/stage_1_ui_library.lua",
        "work/dumps/stage_2_plain.lua",
        "work/dumps/stage_3_plain.lua",
        "work/dumps/stage_4_plain.lua",
        "work/dumps/vm_450d986ceeb9678f3455_32.lua",
        "work/dumps/dump_args_pack.luau",
        "work/dumps/dump_args_pack_1.luau",
        "work/dumps/dump_args_pack_2.luau",
    ]
    if candidate and os.path.isfile(candidate):
        inputs.append(os.path.relpath(candidate, ROOT))
    results = {}
    for rel in inputs:
        path = os.path.join(ROOT, rel)
        if not os.path.isfile(path):
            emit(f"PARSE\t{rel}\tMISSING")
            results[rel] = False
            continue
        code, out, err, timedout = run([LUAU_COMPILE, "--only-parse", path], timeout=60)
        ok = code == 0 and not timedout and not err.strip()
        results[rel] = ok
        emit(f"PARSE\t{rel}\t{'OK' if ok else 'FAIL'}\texit={code}\tstderr={short(err, 200)!r}")
    emit("PARSE_SUMMARY\tall_ok=" + str(all(results.values())))
    return results


# ---------------------------------------------------------------------------
# 2. Structural checks
# ---------------------------------------------------------------------------
def _ast_off(loc: str) -> tuple[int, int]:
    a, b = loc.split(" - ")
    return int(a.split(",")[1]), int(b.split(",")[1])


def ast_table_profile(ast_json: str, src_text: str) -> dict:
    """Profile a `return setmetatable({...}, {}):jj(...)` style chunk from luau-ast JSON."""
    d = json.loads(open(ast_json, "rb").read().decode("utf-8", "replace"))
    root = d["root"]
    body = root.get("body", [])
    prof: dict = {"root_stmts": len(body), "error": None}
    if not body or body[0]["type"] != "AstStatReturn":
        prof["error"] = "first root statement is not return"
        return prof
    ret = body[0]
    if not ret.get("list"):
        prof["error"] = "empty return"
        return prof
    e = ret["list"][0]

    def find_table(node, depth=0):
        if not isinstance(node, dict) or depth > 10:
            return None
        t = node.get("type")
        if t == "AstExprTable":
            return node
        if t == "AstExprCall":
            # setmetatable({...}, {}) passes the payload table as an argument
            for a in node.get("args", []):
                r = find_table(a, depth + 1)
                if r is not None:
                    return r
            return find_table(node.get("func"), depth + 1)
        if t in ("AstExprIndexName", "AstExprGroup"):
            return find_table(node.get("expr"), depth + 1)
        return None

    tbl = find_table(e)
    if tbl is None:
        # try setmetatable call args
        m = re.search(r"setmetatable\s*\(\s*\{", src_text)
        if m:
            prof["error"] = "table literal not located via AST traversal"
        else:
            prof["error"] = "table literal not found"
        return prof
    items = tbl["items"]
    prof["items"] = len(items)
    numfunc = numnon = strkeys = 0
    num_nonfn_types = collections.Counter()
    builders = 0
    numeric_function_keys = []
    duplicate_numeric = collections.Counter()
    for it in items:
        k = it.get("key")
        v = it["value"]
        if it["kind"] == "general" and k and k["type"] == "AstExprConstantNumber":
            key = int(k["value"])
            duplicate_numeric[key] += 1
            if v["type"] == "AstExprFunction":
                numfunc += 1
                numeric_function_keys.append(key)
                b = v["body"]["body"]
                if (
                    len(b) == 1
                    and b[0]["type"] == "AstStatReturn"
                    and b[0].get("list")
                    and b[0]["list"][0]["type"] == "AstExprFunction"
                ):
                    builders += 1
            else:
                numnon += 1
                num_nonfn_types[v["type"]] += 1
        elif it["kind"] == "record":
            strkeys += 1
        else:
            strkeys += 1
    prof.update(
        numeric_function_values=numfunc,
        numeric_nonfunction_values=numnon,
        numeric_nonfunction_types=dict(num_nonfn_types),
        string_keys=strkeys,
        builders=builders,
        numeric_function_keys=set(numeric_function_keys),
        duplicate_numeric_keys=sorted(k for k, c in duplicate_numeric.items() if c > 1),
    )
    return prof


def collect_ast_strings(ast_json: str) -> collections.Counter:
    d = json.loads(open(ast_json, "rb").read().decode("utf-8", "replace"))
    c: collections.Counter = collections.Counter()

    def walk(node):
        if isinstance(node, dict):
            if node.get("type") == "AstExprConstantString":
                c[node.get("value", "")] += 1
            for v in node.values():
                walk(v)
        elif isinstance(node, list):
            for v in node:
                walk(v)

    walk(d["root"])
    return c


def collect_ast_strings_stream(ast_path: str) -> collections.Counter:
    """Extract AstExprConstantString values from a (possibly huge) luau-ast JSON file
    without loading the whole document, using a chunked regex scan."""
    import codecs

    c: collections.Counter = collections.Counter()
    pat = re.compile(r'"type":"AstExprConstantString","location":"[^"]*","value":"((?:[^"\\]|\\.)*)"')
    overlap = 1 << 20
    tail = ""
    dec = codecs.getincrementaldecoder("utf-8")("replace")
    with open(ast_path, "rb") as f:
        while True:
            chunk = f.read(1 << 22)
            if not chunk:
                text = tail + dec.decode(b"", final=True)
                for m in pat.finditer(text):
                    if m.end() <= len(tail):
                        continue
                    raw = m.group(1)
                    try:
                        val = json.loads('"' + raw + '"')
                    except Exception:  # noqa: BLE001
                        val = raw
                    c[val] += 1
                break
            text = tail + dec.decode(chunk)
            carry_len = len(tail)
            for m in pat.finditer(text):
                if m.end() <= carry_len:
                    continue  # already counted in the previous chunk
                raw = m.group(1)
                try:
                    val = json.loads('"' + raw + '"')
                except Exception:  # noqa: BLE001
                    val = raw
                c[val] += 1
            tail = text[-overlap:] if len(text) > overlap else text
    return c


def structural_checks() -> dict:
    emit("== 2. STRUCTURAL CHECKS ==")
    files = sorted(f for f in os.listdir(DUMPS) if os.path.isfile(os.path.join(DUMPS, f)))
    for f in files:
        p = os.path.join(DUMPS, f)
        emit(f"FILE\t{f}\tbytes={os.path.getsize(p)}\tsha256={sha256(p)}")

    s4 = sha256(os.path.join(DUMPS, "stage_4_plain.lua"))
    s1ui = sha256(os.path.join(DUMPS, "stage_1_ui_library.lua"))
    emit(f"CHECK\tstage_4_equals_stage_1_ui_library\t{'PASS' if s4 == s1ui else 'FAIL'}\tsha256={s4}")

    # --- hooked.txt sections ---
    lines = open(os.path.join(DUMPS, "hooked.txt"), encoding="utf-8").read().split("\n")
    hdrs = [(i, l) for i, l in enumerate(lines) if l.startswith("---- https://api.luarmor.net/")]
    emit(f"HOOKED\tlines={len(lines)}\tsections={len(hdrs)}")
    sections = []
    for j, (i, h) in enumerate(hdrs):
        end = hdrs[j + 1][0] if j + 1 < len(hdrs) else len(lines)
        body = "\n".join(lines[i + 1 : end])
        sec = {"idx": j + 1, "header": h, "lines": end - i - 1, "bytes_joined": len(body), "body": body}
        sections.append(sec)
        emit(f"HOOKED_SECTION\t{j+1}\tlines={sec['lines']}\tbytes_joined={sec['bytes_joined']}\theader={short(h, 110)!r}")
    if len(sections) >= 4:
        checks = [
            ("section1_is_stage_1_plain", sections[0]["body"].strip() == open(os.path.join(DUMPS, "stage_1_plain.lua"), encoding="utf-8").read().strip()),
            ("section2_is_stage_2_plain", sections[1]["body"] == open(os.path.join(DUMPS, "stage_2_plain.lua"), encoding="utf-8").read()),
            ("section4_is_stage_4_plain", sections[3]["body"].strip() == open(os.path.join(DUMPS, "stage_4_plain.lua"), encoding="utf-8").read().strip()),
        ]
        # section 3 is the split VM dump: check it has stubbed handlers and matches stage_3 prefix
        s3 = open(os.path.join(DUMPS, "stage_3_plain.lua"), encoding="utf-8").read()
        sec3 = sections[2]["body"]
        n = min(len(sec3), len(s3))
        k = 0
        while k < n and sec3[k] == s3[k]:
            k += 1
        stub_count = len(re.findall(r"\[\d+\]=function\(\) end", sec3))
        checks.append(("section3_has_32_stub_handlers", stub_count == 32))
        checks.append(("section3_is_prefix_of_stage_3_until_stub", k > 10000))
        emit(f"HOOKED_PREFIX\tcommon_chars={k}\tsection3_len={len(sec3)}\tstage3_len={len(s3)}\tstub_handlers={stub_count}")
        for name, ok in checks:
            emit(f"CHECK\t{name}\t{'PASS' if ok else 'FAIL'}")

    # --- stage 3 AST profile ---
    s3_path = os.path.join(DUMPS, "stage_3_plain.lua")
    s3_text = open(s3_path, encoding="utf-8").read()
    ast3 = os.path.join(AST_DIR, "stage_3_plain.json")
    prof = ast_table_profile(ast3, s3_text)
    emit("STAGE3_AST\t" + json.dumps({k: v for k, v in prof.items() if k not in ("numeric_function_keys",)}, sort_keys=True))
    vm_keys = sorted(
        int(m.group(1))
        for m in re.finditer(r"^\[(\d+)\]=function", open(os.path.join(DUMPS, "vm_450d986ceeb9678f3455_32.lua"), encoding="utf-8").read(), re.M)
    )
    emit(f"VM_HANDLERS\tcount={len(vm_keys)}\tkeys={vm_keys}")
    if prof.get("error") is None:
        numfn_keys = prof["numeric_function_keys"]
        other_func_keys = sorted(numfn_keys - set(vm_keys))
        # builders are the 1044 elementary proto wrappers; VM handlers + 9465 are the rest
        # recompute builder keys for exactness
        d3 = json.loads(open(ast3, "rb").read().decode("utf-8", "replace"))
        tbl = d3["root"]["body"][0]["list"][0]["func"]["expr"]["args"][0]
        builder_keys = set()
        func_keys = set()
        for it in tbl["items"]:
            if it["kind"] == "general" and it["key"]["type"] == "AstExprConstantNumber" and it["value"]["type"] == "AstExprFunction":
                kk = int(it["key"]["value"])
                func_keys.add(kk)
                b = it["value"]["body"]["body"]
                if len(b) == 1 and b[0]["type"] == "AstStatReturn" and b[0].get("list") and b[0]["list"][0]["type"] == "AstExprFunction":
                    builder_keys.add(kk)
        other_keys = sorted(func_keys - builder_keys)
        expected_other = sorted(set(vm_keys) | {9465})
        checks = {
            "stage3_items_1318": prof["items"] == 1318,
            "stage3_numeric_function_values_1077": len(func_keys) == 1077,
            "stage3_builders_1044": len(builder_keys) == 1044,
            "stage3_other_numeric_funcs_33": len(other_keys) == 33,
            "stage3_other_funcs_are_vm_handlers_plus_9465": other_keys == expected_other,
            "stage3_string_keys_148": prof["string_keys"] == 148,
            "stage3_numeric_nonfunctions_93": prof["numeric_nonfunction_values"] == 93,
            "stage3_nonfunc_breakdown_68_19_5_1": prof["numeric_nonfunction_types"] == {
                "AstExprIndexName": 68,
                "AstExprGlobal": 19,
                "AstExprConstantNumber": 5,
                "AstExprGroup": 1,
            },
            "stage3_no_duplicate_numeric_keys": not prof["duplicate_numeric_keys"],
        }
        # vm handler source equality
        vm_entries = {}
        for line in open(os.path.join(DUMPS, "vm_450d986ceeb9678f3455_32.lua"), encoding="utf-8").read().split("\n"):
            m = re.match(r"^\[(\d+)\]=function", line)
            if m:
                vm_entries[int(m.group(1))] = line.rstrip(",")
        vm_match = 0
        for kk, line in vm_entries.items():
            func = line.split("=", 1)[1]
            idx = s3_text.find(f"[{kk}]=")
            if idx >= 0 and s3_text[idx + len(f"[{kk}]=") : idx + len(f"[{kk}]=") + len(func)] == func:
                vm_match += 1
        checks["vm_32_handlers_exact_match_stage3"] = vm_match == 32
        emit(f"VM_HANDLER_MATCH\texact={vm_match}/32")
        for name, ok in checks.items():
            emit(f"CHECK\t{name}\t{'PASS' if ok else 'FAIL'}")

    # --- buffer ---
    buf_path = os.path.join(DUMPS, "dump_chunk3_arg1.bin")
    b = open(buf_path, "rb").read()
    cnt = collections.Counter(b)
    ent = -sum((v / len(b)) * math.log2(v / len(b)) for v in cnt.values())
    emit(f"BUFFER\tbytes={len(b)}\tsha256={sha256(buf_path)}\tentropy={ent:.6f}\thead_hex={b[:32].hex()}")
    # expected: 635786 bytes, entropy 7.9996
    emit(f"CHECK\tbuffer_size_635786\t{'PASS' if len(b) == 635786 else 'FAIL'}")
    emit(f"CHECK\tbuffer_high_entropy_gt_7.99\t{'PASS' if ent > 7.99 else 'FAIL'}")

    # --- arg/chunk notes consistency ---
    args_txt = open(os.path.join(DUMPS, "dump_args.txt"), encoding="utf-8").read()
    for key in ["chunk 1:", "chunk 2:", "chunk 3:", "Luraph", "buffer 635786 bytes", "vm split: 32 handlers", "1077 protos"]:
        emit(f"CHECK\targs_txt_contains_{key.split(':')[0].replace(' ', '_')}\t{'PASS' if key in args_txt else 'FAIL'}")
    return {"profile": {k: v for k, v in prof.items() if k != "numeric_function_keys"}, "vm_keys": vm_keys}


# ---------------------------------------------------------------------------
# 3. Sandboxed runtime harness
# ---------------------------------------------------------------------------
def long_bracket(text: str) -> str:
    """Return a Luau long-bracket literal delimiting text safely."""
    eq = ""
    while f"]{eq}]" in text:
        eq += "="
    return f"[{eq}[\n{text}\n]{eq}]"


def table_source_from_stage3(path: str) -> str:
    s = open(path, encoding="utf-8").read()
    stripped = s.rstrip()
    suffix = "},{}):jj(...);"
    if stripped.endswith(suffix):
        return stripped[: -len(suffix)] + "},{})"
    # generic :jj(...) tail
    m = re.search(r":jj\(\.\.\.\)\s*;?\s*$", stripped)
    if m:
        return stripped[: m.start()]
    return s


def candidate_table_source(path: str) -> str | None:
    s = open(path, encoding="utf-8").read()
    stripped = s.rstrip()
    # exact original suffix
    if stripped.endswith("},{}):jj(...);"):
        return stripped[: -len("},{}):jj(...);")] + "},{})"
    m = re.search(r":jj\(\.\.\.\)\s*;?\s*$", stripped)
    if m:
        return stripped[: m.start()]
    return s


def sandbox_run(proto_src: str, label: str, timeout: int = 60) -> tuple[str, str, int, bool]:
    harness = open(HARNESS, encoding="utf-8").read()
    prefix = f"local LABEL = {json.dumps(label)}\nlocal PROTO_SRC = {long_bracket(proto_src)}\n"
    script = prefix + harness + "\n"
    fd, tmp = tempfile.mkstemp(prefix=f"verify_tmp_{label}_", suffix=".luau", dir=AGENTS)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(script)
    try:
        code, out, err, timedout = run([LUAU, os.path.relpath(tmp, ROOT)], timeout=timeout)
    finally:
        try:
            os.unlink(tmp)
        except OSError:
            pass
    return out, err, code, timedout


def parse_harness_output(out: str) -> dict:
    res = {"tests": [], "test_map": {}, "lines": out.splitlines()}
    for line in out.splitlines():
        parts = line.split("\t")
        if parts and parts[0] == "TEST" and len(parts) >= 4:
            res["tests"].append(parts[1:4])
            res["test_map"][parts[1]] = parts[2:]
    return res


def runtime_original() -> dict:
    emit("== 3. SANDBOXED RUNTIME TESTS - ORIGINAL STAGE 3 TABLE ==")
    s3_path = os.path.join(DUMPS, "stage_3_plain.lua")
    table_src = table_source_from_stage3(s3_path)
    emit(f"HARNESS_INPUT\toriginal\tsource_bytes={len(table_src)}\tmode=stripped_entry_tail")
    out, err, code, timedout = sandbox_run(table_src, "original", timeout=60)
    emit(f"HARNESS_RUN\toriginal\texit={code}\ttimedout={timedout}\tstderr={short(err, 300)!r}")
    for line in out.splitlines():
        emit("ORIG\t" + line)
    if timedout:
        emit("HARNESS_RESULT\toriginal\tTIMEOUT")
    parsed = parse_harness_output(out)
    parsed.update({"exit": code, "timedout": timedout, "stderr": err, "raw": out})
    return parsed


# ---------------------------------------------------------------------------
# 4. Entry probe for original stage 3 + buffer
# ---------------------------------------------------------------------------
ENTRY_TEMPLATE_HEAD = r'''-- generated by verify_helpers.py: sandboxed stage-3 entry probe
if type(require) == "function" then
    require = function(name) error("blocked by verify: require(" .. tostring(name) .. ")") end
end
local realPrint = print
local realPcall = pcall
local captured = { print = 0, warn = 0 }
local capMsgs = {}
local function cap(kind, ...)
    captured[kind] += 1
    if #capMsgs < 12 then
        local parts = {}
        for i = 1, select("#", ...) do
            local s = tostring(select(i, ...))
            if #s > 160 then s = string.sub(s, 1, 160) .. "..." end
            parts[#parts + 1] = s
        end
        capMsgs[#capMsgs + 1] = kind .. ":" .. table.concat(parts, " ")
    end
end
local env = {}
local safe = {"assert","error","ipairs","pairs","next","pcall","xpcall","select","tonumber","tostring","type","typeof","unpack","rawget","rawset","rawequal","rawlen","getmetatable","setmetatable","newproxy","gcinfo","string","table","math","coroutine","bit32","buffer","utf8"}
for _, n in ipairs(safe) do
    local ok, v = realPcall(function() return (getfenv())[n] end)
    if ok and v ~= nil then env[n] = v end
end
env.os = { clock = os.clock, time = os.time, date = os.date, difftime = os.difftime }
env.print = function(...) cap("print", ...) end
env.warn = function(...) cap("warn", ...) end
do
    local ok, dbg = realPcall(function() return (getfenv()).debug end)
    if ok and type(dbg) == "table" then
        env.debug = { info = dbg.info, traceback = dbg.traceback }
    end
end
env.getfenv = function(f) return env end
env.setfenv = function(f, t) if type(f) == "function" then realPcall(setfenv, f, t) end return f end
local function stubNew(name) return { new = function(...) return { __stub = name, args = table.pack(...) } end } end
env.Vector3 = stubNew("Vector3"); env.Vector2 = stubNew("Vector2"); env.Color3 = stubNew("Color3")
env.UDim = stubNew("UDim"); env.UDim2 = stubNew("UDim2"); env.Rect = stubNew("Rect"); env.CFrame = stubNew("CFrame"); env.vector = stubNew("vector")
env.Enum = setmetatable({}, { __index = function(t, k) local g = setmetatable({}, { __index = function(tt, kk) local item = { Name = tostring(kk), Value = 0 }; tt[kk] = item; return item end }); t[k] = g; return g end })
local function blocked(name) return function(...) error("blocked Roblox stub called: " .. name, 2) end end
env.Instance = setmetatable({}, { __index = function(_, k) return blocked("Instance." .. tostring(k)) end })
env.game = setmetatable({}, { __index = function(_, k) return blocked("game." .. tostring(k)) end })
env.workspace = setmetatable({}, { __index = function(_, k) return blocked("workspace." .. tostring(k)) end })
env.task = setmetatable({}, { __index = function(_, k) return blocked("task." .. tostring(k)) end })
env.require = function(name) error("blocked: require(" .. tostring(name) .. ")") end
env.shared = {}
env._G = env
local missingGlobals = {}
setmetatable(env, { __index = function(_, k)
    if #missingGlobals < 30 then missingGlobals[#missingGlobals + 1] = tostring(k) end
    return nil
end })
'''

ENTRY_TEMPLATE_TAIL = r'''
local chunk, lerr = loadstring(STAGE_SRC)
realPrint("ENTRY\tloadstring=" .. type(chunk) .. "\terr=" .. tostring(lerr))
if not chunk then return end
setfenv(chunk, env)
local buf = buffer.fromstring(BUF_LITERAL)
realPrint("ENTRY\tbuffer_len=" .. buffer.len(buf))
local co = coroutine.create(function() return chunk(buf) end)
local ok, res = coroutine.resume(co)
realPrint("ENTRY\tresume_ok=" .. tostring(ok) .. "\ttype=" .. type(res) .. "\tstatus=" .. coroutine.status(co) .. "\tvalue=" .. tostring(res))
if ok and type(res) == "function" then
    local co2 = coroutine.create(function() return res() end)
    local ok2, res2 = coroutine.resume(co2)
    realPrint("ENTRY_CALL\tok=" .. tostring(ok2) .. "\ttype=" .. type(res2) .. "\tstatus=" .. coroutine.status(co2) .. "\tvalue=" .. tostring(res2))
end
realPrint("ENTRY_CAPTURE\tprint=" .. captured.print .. "\twarn=" .. captured.warn)
for i, m in ipairs(capMsgs) do realPrint("ENTRY_CAPTURE_MSG\t" .. i .. "\t" .. m) end
realPrint("ENTRY_MISSING_GLOBALS\t" .. table.concat(missingGlobals, ","))
'''


def entry_probe() -> dict:
    emit("== 4. SANDBOXED ENTRY PROBE - ORIGINAL STAGE 3 + BUFFER (SAFE, TIMEOUT 20s) ==")
    s3 = open(os.path.join(DUMPS, "stage_3_plain.lua"), encoding="utf-8").read()
    raw = open(os.path.join(DUMPS, "dump_chunk3_arg1.bin"), "rb").read()
    lit = "".join("\\%03d" % b for b in raw)
    # Keep script size manageable: ~4 MB
    script = (
        "local STAGE_SRC = "
        + long_bracket(s3)
        + "\nlocal BUF_LITERAL = \""
        + lit
        + "\"\n"
        + ENTRY_TEMPLATE_HEAD
        + ENTRY_TEMPLATE_TAIL
    )
    fd, tmp = tempfile.mkstemp(prefix="verify_tmp_entry_", suffix=".luau", dir=AGENTS)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(script)
    emit(f"ENTRY_INPUT\tstage3_bytes={len(s3)}\tbuffer_bytes={len(raw)}\tscript_bytes={len(script)}")
    try:
        code, out, err, timedout = run([LUAU, os.path.relpath(tmp, ROOT)], timeout=20)
    finally:
        try:
            os.unlink(tmp)
        except OSError:
            pass
    emit(f"ENTRY_RUN\texit={code}\ttimedout={timedout}\tstderr={short(err, 400)!r}")
    for line in out.splitlines()[:80]:
        emit("ENTRY_OUT\t" + short(line, 400))
    if timedout:
        emit("ENTRY_RESULT\tTIMEOUT (bounded at 20s; first Roblox dependency likely looped or blocked)")
    return {"exit": code, "timedout": timedout, "out": out, "err": err}


# ---------------------------------------------------------------------------
# 5. Candidate checks
# ---------------------------------------------------------------------------
def candidate_checks(candidate: str, orig_runtime: dict, orig_strings: collections.Counter) -> None:
    emit("== 5. CANDIDATE CHECKS ==")
    if not os.path.isfile(candidate):
        emit(f"CANDIDATE\tnot_found\t{candidate} (skipped; harness is ready for when it exists)")
        return
    emit(f"CANDIDATE\tpath={os.path.relpath(candidate, ROOT)}\tbytes={os.path.getsize(candidate)}\tsha256={sha256(candidate)}")

    # AST / string comparison. The candidate AST can be very large (formatting
    # adds locations), so stream luau-ast output to a temp file and scan it
    # without loading the full JSON into Python memory.
    ast_tmp = os.path.join(AGENTS, "verify_tmp_candidate_ast.json")
    try:
        with open(ast_tmp, "wb") as astf:
            p = subprocess.run([LUAU_AST, candidate], cwd=ROOT, stdout=astf, stderr=subprocess.PIPE, timeout=240)
        ast_bytes = os.path.getsize(ast_tmp)
        err_b = p.stderr or b""
        emit(f"CANDIDATE_AST\texit={p.returncode}\tbytes={ast_bytes}\tstderr={short(err_b.decode('utf-8','replace'), 200)!r}")
        if p.returncode == 0 and ast_bytes > 100:
            cand_strings = collect_ast_strings_stream(ast_tmp)
            orig_set, cand_set = set(orig_strings), set(cand_strings)
            missing = sorted(orig_set - cand_set)
            extra = sorted(cand_set - orig_set)
            emit(
                f"CANDIDATE_STRINGS\torig_unique={len(orig_set)}\tcand_unique={len(cand_set)}\t"
                f"orig_total={sum(orig_strings.values())}\tcand_total={sum(cand_strings.values())}\t"
                f"missing={len(missing)}\textra={len(extra)}"
            )
            for s in missing[:15]:
                emit(f"CANDIDATE_STRING_MISSING\t{short(s, 160)!r}")
            for s in extra[:15]:
                emit(f"CANDIDATE_STRING_EXTRA\t{short(s, 160)!r}")
        else:
            emit("CANDIDATE_AST\tFAIL")
    except subprocess.TimeoutExpired:
        emit("CANDIDATE_AST\tFAIL\ttimed out after 240s")
    except Exception as e:  # noqa: BLE001
        emit(f"CANDIDATE_AST\tFAIL\t{e}")
    finally:
        try:
            os.unlink(ast_tmp)
        except OSError:
            pass

    # Runtime comparison if candidate loads as a table
    src = candidate_table_source(candidate)
    is_tableish = bool(re.search(r"\breturn\b", src)) and ("{" in src)
    if not is_tableish:
        emit("CANDIDATE_RUNTIME\tSKIP\tcandidate has no return table literal")
        return
    out, err, code, timedout = sandbox_run(src, "candidate", timeout=60)
    emit(f"CANDIDATE_HARNESS_RUN\texit={code}\ttimedout={timedout}\tstderr={short(err, 300)!r}")
    for line in out.splitlines():
        emit("CAND\t" + line)
    parsed = parse_harness_output(out)
    if "LOAD\tOK\ttable" not in out:
        emit("CANDIDATE_RUNTIME\tSKIP\tcandidate did not load as table in sandbox (see LOAD line)")
        return
    orig_tests = {n: r for n, r in orig_runtime.get("test_map", {}).items()}
    cand_tests = {n: r for n, r in parsed.get("test_map", {}).items()}
    common = sorted(set(orig_tests) & set(cand_tests))
    same = [n for n in common if orig_tests[n] == cand_tests[n]]
    diff = [n for n in common if orig_tests[n] != cand_tests[n]]
    only_orig = sorted(set(orig_tests) - set(cand_tests))
    only_cand = sorted(set(cand_tests) - set(orig_tests))
    emit(
        f"CANDIDATE_TEST_COMPARE\tcommon={len(common)}\tsame={len(same)}\tdiff={len(diff)}\t"
        f"only_orig={len(only_orig)}\tonly_cand={len(only_cand)}"
    )
    for n in diff[:20]:
        emit(f"CANDIDATE_TEST_DIFF\t{n}\torig={orig_tests[n]}\tcand={cand_tests[n]}")
    for n in only_orig[:10]:
        emit(f"CANDIDATE_TEST_ONLY_ORIG\t{n}")
    for n in only_cand[:10]:
        emit(f"CANDIDATE_TEST_ONLY_CAND\t{n}")
    emit(f"CANDIDATE_VERDICT\t{'PASS' if (not diff and not only_orig and len(same) == len(orig_tests) and len(same) > 0) else 'REVIEW'}")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--candidate", default=os.path.join(AGENTS, "clean_candidate.lua"))
    ap.add_argument("--output", default=os.path.join(AGENTS, "verify_output.txt"))
    ap.add_argument("--skip-entry", action="store_true")
    ap.add_argument("--skip-runtime", action="store_true")
    args = ap.parse_args()

    start = time.time()
    emit("VERIFY_RUN\tutc=" + time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()))
    emit(f"ENV\tpython={sys.version.split()[0]}\troot={ROOT}")
    emit("NOTE\tall runtime runs use tools/luau/luau in separate processes with timeout, restricted env, blocked require, stubbed Roblox globals")

    syntax_checks(args.candidate if os.path.isfile(args.candidate) else None)
    structural_checks()

    orig_runtime = {"test_map": {}}
    if not args.skip_runtime:
        orig_runtime = runtime_original()
        if orig_runtime.get("timedout"):
            emit("WARN\toriginal table harness timed out")
    else:
        emit("== 3. SANDBOXED RUNTIME TESTS - SKIPPED ==")

    if not args.skip_entry:
        entry_probe()
    else:
        emit("== 4. SANDBOXED ENTRY PROBE - SKIPPED ==")

    # Original strings for candidate comparison
    ast3 = os.path.join(AST_DIR, "stage_3_plain.json")
    try:
        orig_strings = collect_ast_strings(ast3)
        emit(f"ORIGINAL_STRINGS\tunique={len(orig_strings)}\ttotal={sum(orig_strings.values())}")
    except Exception as e:  # noqa: BLE001
        orig_strings = collections.Counter()
        emit(f"ORIGINAL_STRINGS\tFAIL\t{e}")

    candidate_checks(args.candidate, orig_runtime, orig_strings)

    elapsed = time.time() - start
    emit(f"VERIFY_DONE\tseconds={elapsed:.1f}\toutput={os.path.relpath(args.output, ROOT)}")
    with open(args.output, "w", encoding="utf-8") as f:
        f.write("\n".join(OUT_LINES) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
