#!/usr/bin/env python3
"""devirt_tools.py - Luraph stage-3 VM (interpreter [12072]) disassembler and tracer.

Commands:
  opcodes      Extract all four opcode dispatch tables from the [12072] interpreter
               (variant 161 / 42 / 74 / 77) and save raw blocks + semantics metadata.
  trace        Run the stage-3 chunk in an isolated Luau process with inert Roblox
               stubs, instrument all four interpreter loops and the lazy constant
               wrappers, and save a dynamic instruction/constant trace.
  disassemble  Merge opcode metadata + trace into devirt_ir.json / devirt_ir.txt.
  lift         Emit devirt_lifted.lua: the recovered top-level behaviour outline.
  all          Run opcodes, trace, disassemble, lift.

Safety: all execution happens inside the Luau CLI harness (no os/io/net APIs in the
sandbox; Roblox/executor globals are inert stubs; hard loop limit; timeout). No
fetched file is ever loaded or executed.
"""
import argparse
import collections
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DUMPS = os.path.join(ROOT, "work", "dumps")
LUAU = os.path.join(ROOT, "tools", "luau", "luau")
LUAU_AST = os.path.join(ROOT, "tools", "luau", "luau-ast")
CLEAN_CANDIDATE = os.path.join(HERE, "clean_candidate.lua")
VM_PROBE = os.path.join(HERE, "vm_probe.py")
STAGE3 = os.path.join(DUMPS, "stage_3_plain.lua")
STAGE3_ARG = os.path.join(DUMPS, "dump_chunk3_arg1.bin")

OUT_OPCODES = os.path.join(HERE, "devirt_opcodes.json")
OUT_BYTECODE = os.path.join(HERE, "devirt_bytecode.json")
OUT_TRACE = os.path.join(HERE, "devirt_trace.json")
OUT_IR_JSON = os.path.join(HERE, "devirt_ir.json")
OUT_IR_TXT = os.path.join(HERE, "devirt_ir.txt")
OUT_LIFTED = os.path.join(HERE, "devirt_lifted.lua")
OUT_STATE16_BIN = os.path.join(HERE, "devirt_state16.bin")
OUT_STATE16_TXT = os.path.join(HERE, "devirt_state16_offsets.txt")

# ---------------------------------------------------------------------------
# Variant 161 opcode semantics (all 127 opcodes 0..126), recovered from the
# interpreter body's dispatch tree. Operand naming follows the interpreter:
#   R = register array (v54 / o), P = PC (v56 / P), F/g/p = arg6/arg14/arg17 arrays,
#   K3/K10/K12 = lazy constants arg3[P]/arg10[P]/arg12[P], C = decode key v58,
#   state = arg16 = {[4]=metatable,[5]=false,[6]=buffer,[7]=offset map},
#   upcell = arg20 (upvalue cell table), T = arg1 (1318-entry VM table).
# ---------------------------------------------------------------------------
V161_SEMANTICS = {
    0: ("MOVE", "R[g] = R[p]"),
    1: ("SETTABLE_K10", "R[p][R[g]] = K10[P]"),
    2: ("GETENV_PATH", "R[p] = getfenv()[K12[P]][K10[P]]"),
    3: ("GETTABLE_RAW", "R[F] = R[g][p_raw]"),
    4: ("VARARG_COPY", "table.move({...}, 1, g, F, R)"),
    5: ("BXOR_K10_K12", "R[p] = bxor(K10[P], K12[P])"),
    6: ("CALL0_PACK", "R[p] = table.pack(R[g]())"),
    7: ("CALL2_STMT", "R[p](R[F], R[g])"),
    8: ("BXOR_RAW", "R[p] = bxor(R[F], g_raw)"),
    9: ("JMP", "P = g_raw"),
    10: ("CALL0_STMT", "R[F]()"),
    11: ("BAND_R_K3", "R[g] = band(R[F], K3[P])"),
    12: ("CALL1", "R[p] = R[F](R[g])"),
    13: ("DECODE_BLOCK_A", "decrypt variable-length block using state[6]/state[7]; patch current instr -> NOP; (self-modifying bytecode)"),
    14: ("DECODE_INSTR_A", "decrypt current instruction fields in place from C/decode key; P -= 1 (re-execute decoded instr)"),
    15: ("CLOSE_UPVAL_P", "if open-upvalue map v47 then close upvalue slot p_raw"),
    16: ("GETGLOBAL_K3", "R[g] = getfenv()[K3[P]]"),
    17: ("PACK_SLICE", "R[g] = {n=...}; table.move(R, p_raw, F_raw, 1, R[g])"),
    18: ("LSHIFT", "R[F] = lshift(R[g], p_raw)"),
    19: ("SETTABLE", "R[g][R[F]] = R[p]"),
    20: ("DECODE_BLOCK_B", "decrypt variable-length block (second decoder); patch current instr -> NOP"),
    21: ("MUL_R_RAW", "R[p] = R[g] * F_raw"),
    22: ("IDIV", "R[p] = R[F] // R[g]"),
    23: ("SET_C", "C = R[F]"),
    24: ("CALL1_PACK", "R[F] = table.pack(R[g](R[p]))"),
    25: ("RETURN0", "close upvalues/pending slices; return (no values)"),
    26: ("MULTI_MOVE", "tmp=R[p]; table.move(R, p+1, p+g, F+1, tmp)"),
    27: ("LOADK3", "R[g] = K3[P]"),
    28: ("CALL_PACK_DYN", "R[F] = table.pack(R[F](unpack(R, F+1, F+p_raw)))"),
    29: ("JNE_RAW", "if R[g] ~= p_raw then P = F"),
    30: ("LOAD2_K10_RAW", "R[g], R[g+1] = K10[P], p_raw"),
    31: ("CLOSURE", "R[F] = K12[P](unpack(K3[P] descriptor, 1, [-2])) -- build closure via proto builder + upvalue triples"),
    32: ("DECODE_BLOCK_C", "decrypt block keyed by p_raw/C; patch current instr -> NOP"),
    33: ("SUPER4", "fused 4-step: load2(K3,K12); move; R[F]=R[F](R[F+1],R[F+2]); R[F+3]=R[g][R[p]]; P+=4"),
    34: ("DECODE_INSTR_B", "decrypt current instruction fields in place from C; P -= 1"),
    35: ("SETTABLE_K12", "R[p][K12[P]] = R[F]"),
    36: ("ADD_R_K12", "R[F] = R[p] + K12[P]"),
    37: ("IDIV_R_RAW", "R[F] = R[p] // g_raw"),
    38: ("GT_R_RAW", "R[F] = R[p] > g_raw"),
    39: ("SUB", "R[p] = R[g] - R[F]"),
    40: ("JLE_RAW", "if R[p] <= g_raw then keep P else P = F"),
    41: ("JLT_RAW", "if R[F] < g_raw then keep P else P = p_raw"),
    42: ("MOD_R_K3", "R[F] = R[g] % K3[P]"),
    43: ("CLOSE_UPVAL3", "close upvalue slots F, g, p when open-upvalue map is active"),
    44: ("BAND_R_RAW", "R[F] = band(R[p], g_raw)"),
    45: ("CALL1_K10", "R[g] = R[p](K10[P])"),
    46: ("PROTECTED_BRANCH", "ok,a,b = v44(); if ok then R[F]=a; R[F+1]=b; P=g else P=p"),
    47: ("LOAD_RAW_F", "R[p] = F_raw"),
    48: ("MUL", "R[p] = R[g] * R[F]"),
    49: ("NE", "R[p] = R[g] ~= R[F]"),
    50: ("SWITCH_VARIANT", "next_variant = F_raw; P = p_raw + 1; break (switch interpreter variant)"),
    51: ("ADD_R_RAW", "R[F] = R[g] + p_raw"),
    52: ("MUL32_K10_K3", "R[g] = (K10[P] * K3[P]) mod 2^32"),
    53: ("SETUPVAL_K12", "arg20[F][5][arg20[F][4]] = K12[P]"),
    54: ("SET_C2", "C = R[F]"),
    55: ("LOAD2_LOW_HIGH", "R[g], R[g+1] = R[F], p_raw"),
    56: ("JGT_RAW_REV", "if p_raw < R[g] then keep P else P = F"),
    57: ("METHOD_LOAD", "tmp=R[p]; R[F+1]=tmp; R[F]=tmp[K12[P]]"),
    58: ("RETURN1", "close pending slices/upvalues; return R[p]"),
    59: ("CALL_PACK_TABLE", "R[F] = table.pack(R[p](unpack(R[g], 1, R[g].n)))"),
    60: ("GETUPVAL_TABLE", "R[g] = arg20[F][R[p]]"),
    61: ("TABLE_APPEND_MOVE", "multi-move: shift table slice and append packed slice (vararg/list helper)"),
    62: ("NEWTABLE", "R[g] = {}"),
    63: ("MOD", "R[F] = R[g] % R[p]"),
    64: ("JMP_IND", "P = R[p]"),
    65: ("LOAD2_K3_K12", "R[F], R[F+1] = K3[P], K12[P]"),
    66: ("BXOR", "R[p] = bxor(R[F], R[g])"),
    67: ("LOAD2_K3_R", "R[g], R[g+1] = K3[P], R[F]"),
    68: ("NE_RAW", "R[F] = R[p] ~= g_raw"),
    69: ("LOAD2_RAW", "R[F], R[F+1] = g_raw, p_raw"),
    70: ("DECODE_BLOCK_D", "decrypt block (keyed by p_raw/C); patch current instr -> NOP"),
    71: ("SETUPVAL_R", "arg20[g][5][arg20[g][4]] = R[F]"),
    72: ("JNE_K10", "if R[g] ~= K10[P] then P = p_raw"),
    73: ("GETUPVAL_VAL", "R[g] = arg20[F][5][arg20[F][4]]"),
    74: ("MOD_RAW", "R[F] = R[g] % p_raw"),
    75: ("GET_C", "R[F] = C"),
    76: ("CALL2_STMT_K10", "R[p](R[g], K10[P])"),
    77: ("FOR_INIT", "R[p] numeric-for state init onto v45 stack; P = g"),
    78: ("MUL32_K12_R", "R[p] = (K12[P] * R[F]) mod 2^32"),
    79: ("GETUPVAL_TABLE_K10", "R[g] = arg20[p][K10[P]]"),
    80: ("DECODE_BLOCK_E", "decrypt block at p_raw+1 for g_raw instructions; patch current instr -> NOP"),
    81: ("JGESWAP_RAW", "if g_raw <= R[F] then keep P else P = p_raw"),
    82: ("MUL32", "R[g] = (R[F] * R[p]) mod 2^32"),
    83: ("TOINT", "R[p] = floor(R[F]) mod 2^32"),
    84: ("SLICE_PACK", "R[g] = table.pack(unpack(R[F], p_raw, R[F].n))"),
    85: ("JNE_R", "if R[F] ~= R[p] then P = g"),
    86: ("CONCAT", "R[p] = R[g] .. R[F]"),
    87: ("CALL1_STMT_K10", "R[g](K10[P])"),
    88: ("SETGLOBAL_K12", "getfenv()[K12[P]] = R[p]"),
    89: ("GETUPVAL_INDEX", "R[g] = arg20[p][5][arg20[p][4]][R[F]]"),
    90: ("JMP_IND2", "P = R[g]"),
    91: ("CALL0", "R[F] = R[g]()"),
    92: ("CALL1_STMT", "R[g](R[F])"),
    93: ("BNOT", "R[F] = bnot(R[p])"),
    94: ("CALL2_INPLACE", "tmp=R[F]; R[F] = tmp(R[F+1], R[F+2])"),
    95: ("JLT_R", "if R[F] < R[p] then keep P else P = g"),
    96: ("GETTABLE_K10", "R[p] = R[g][K10[P]]"),
    97: ("GETUPVAL_OBJ", "R[g] = arg20[F]"),
    98: ("NOP", "no operation (also the patched-opcode marker used by decoders)"),
    99: ("LOAD_TABLE_ENTRY", "R[g] = T[p_raw]  (T = arg1, the 1318-entry VM table)"),
    100: ("BAND", "R[p] = band(R[F], R[g])"),
    101: ("NOT", "R[g] = not R[F]"),
    102: ("BOR", "R[p] = bor(R[F], R[g])"),
    103: ("CALL_MULTI_VARARG", "build vararg table + table.move, call R[p] with args, pack results into R"),
    104: ("NEG", "R[g] = -R[p]"),
    105: ("ADD_RAW_R", "R[g] = F_raw + R[p]"),
    106: ("BRANCH_TRUTHY", "if R[F] then P = g else P = p"),
    107: ("FOR_STEP", "numeric-for step: index += step; if in range then R[g]=index; P=p else P=F"),
    108: ("ADD", "R[g] = R[p] + R[F]"),
    109: ("LEN", "R[g] = #R[F]"),
    110: ("VARARG", "copy varargs (select/pack) into R"),
    111: ("CALL_MULTI", "R[p] = R[p](unpack(R, p+1, p+g)); store F results back"),
    112: ("FOR_POP", "restore numeric-for frame from v45"),
    113: ("DIV_RAW", "R[p] = R[g] / F_raw"),
    114: ("EQ", "R[F] = R[g] == R[p]"),
    115: ("RETURN1_CALL", "close pending slices/upvalues; return R[p](R[F])"),
    116: ("COROUTINE_WRAP_CALL", "push frame; wrap v32 (Vj) with coroutine.wrap and call it (generic-for/yield bridge)"),
    117: ("LOAD2_MOVE", "R[p], R[p+1] = R[g], R[F]"),
    118: ("RETURN1_K12", "close pending slices/upvalues; return K12[P]"),
    119: ("MUL_R_RAW2", "R[p] = F_raw * R[g]"),
    120: ("SUB_R_RAW", "R[p] = R[g] - F_raw"),
    121: ("DECODE_BLOCK_F", "decrypt block at g_raw+1 for F_raw instructions; patch current instr -> NOP"),
    122: ("BXOR_R_K10", "R[p] = bxor(R[g], K10[P])"),
    123: ("GET_C3", "R[F] = C"),
    124: ("EQ_RAW", "R[F] = R[g] == p_raw"),
    125: ("BRANCH_TRUTHY2", "if R[F] then P = g else P = p"),
    126: ("NOP2", "no operation"),
}


def _load_json(path):
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        return json.load(f)


def _write_json(path, obj, compact=False):
    with open(path, "w", encoding="utf-8") as f:
        if compact:
            json.dump(obj, f, separators=(",", ":"))
        else:
            json.dump(obj, f, indent=1)


# ---------------------------------------------------------------------------
# 1. Opcode extraction from the cleaned [12072] interpreter
# ---------------------------------------------------------------------------
def _extract_12072_source():
    text = open(CLEAN_CANDIDATE, "r", encoding="utf-8", errors="replace").read()
    start = text.find("stage3[12072] = function(")
    if start < 0:
        raise RuntimeError("stage3[12072] not found in clean_candidate.lua")
    m = re.search(r"^-- \[", text[start:], re.M)
    end = start + (m.start() if m else len(text) - start)
    return text[start:end].rstrip() + "\n"


def _strip_comments(code):
    lines = [l for l in code.splitlines() if l.strip() and not l.strip().startswith("--")]
    return "\n".join(lines)


def extract_opcode_tables():
    """Return {variant:int -> {opcode:int -> raw Lua block}} for variants 161/42/74/77."""
    src = _extract_12072_source()
    with tempfile.TemporaryDirectory() as td:
        lua_path = os.path.join(td, "f.lua")
        ast_path = os.path.join(td, "f.json")
        open(lua_path, "w", encoding="utf-8").write(src)
        with open(ast_path, "w", encoding="utf-8") as out:
            subprocess.run([LUAU_AST, lua_path], stdout=out, stderr=subprocess.PIPE, timeout=120, check=False)
        d = json.load(open(ast_path, "r", encoding="utf-8", errors="replace"))
    lines = src.split("\n")

    def pos(loc):
        a, b = loc.split(" - ")

        def p(x):
            r, c = x.split(",")
            return int(r), int(c)
        return p(a), p(b)

    def sl(loc):
        (r1, c1), (r2, c2) = pos(loc)
        if r1 == r2:
            return lines[r1][c1:c2]
        out = [lines[r1][c1:]] + lines[r1 + 1:r2] + [lines[r2][:c2]]
        return "\n".join(out)

    body0 = d["root"]["body"][0]
    fn = body0["values"][0] if body0["type"] == "AstStatAssign" else body0
    fn2 = fn["body"]["body"][1]["list"][0]
    fn3 = fn2["body"]["body"][1]["list"][0]
    stmts = fn3["body"]["body"]

    def norm(branch):
        if branch is None:
            return []
        if branch["type"] == "AstStatBlock":
            return branch["body"]
        return [branch]

    def has_var(cond, var):
        s = json.dumps(cond)
        return ('"name": "%s"' % var) in s or ('"name":"%s"' % var) in s

    def cond_consts(cond, var, val):
        t = cond["type"]
        if t == "AstExprBinary":
            op = cond["op"]
            L, R = cond["left"], cond["right"]

            def side(e):
                if e["type"] == "AstExprLocal" and e["local"]["name"] == var:
                    return "var"
                if e["type"] == "AstExprConstantNumber":
                    return ("num", e["value"])
                return "other"
            ls, rs = side(L), side(R)
            tbl = {
                "CompareGe": lambda a, c: a >= c, "CompareGt": lambda a, c: a > c,
                "CompareLt": lambda a, c: a < c, "CompareLe": lambda a, c: a <= c,
                "CompareEq": lambda a, c: a == c, "CompareNe": lambda a, c: a != c,
            }
            if ls == "var" and isinstance(rs, tuple):
                return tbl[op](val, rs[1])
            if rs == "var" and isinstance(ls, tuple):
                inv = {"CompareGe": "CompareLe", "CompareGt": "CompareLt", "CompareLt": "CompareGt",
                       "CompareLe": "CompareGe", "CompareEq": "CompareEq", "CompareNe": "CompareNe"}[op]
                return tbl[inv](val, ls[1])
            return None
        if t == "AstExprUnary" and cond["op"] == "Not":
            inner = cond["expr"]
            if inner["type"] == "AstExprGroup":
                inner = inner["expr"]
            r = cond_consts(inner, var, val)
            return None if r is None else not r
        if t == "AstExprGroup":
            return cond_consts(cond["expr"], var, val)
        return None

    tables = {}
    for st in stmts:
        if st["type"] != "AstStatIf":
            continue
        cond = st["condition"]
        if not (cond["type"] == "AstExprBinary" and cond["left"].get("local", {}).get("name") in ("v59", "arg7")):
            continue
        varid = int(cond["right"]["value"])
        w = [x for x in norm(st["thenbody"]) if x["type"] == "AstStatWhile"][0]
        body = w["body"]["body"]
        opvar = None
        for x in body:
            if x["type"] == "AstStatLocal" and x["values"] and x["values"][0].get("type") == "AstExprIndexExpr":
                opvar = x["vars"][0]["name"]
                break
        alltext = "\n".join(sl(s["location"]) for s in body)
        nums = [int(mm.group(1)) for mm in re.finditer(opvar + r"\s*(?:==|~=|>=|<=|>|<)\s*(\d+)", alltext)]
        maxv = max(nums) if nums else 200
        leaves = {}

        def walk(bs, cands):
            idx = 0
            while idx < len(bs):
                s = bs[idx]
                if s["type"] == "AstStatIf" and has_var(s["condition"], opvar):
                    for val in cands:
                        r = cond_consts(s["condition"], opvar, val)
                        if r is None:
                            continue
                        br = s["thenbody"] if r else s.get("elsebody")
                        if br is None:
                            leaves.setdefault(val, "")
                            continue
                        walk(norm(br), [val])
                    return
                idx += 1
            code = "\n".join(sl(s["location"]) for s in bs).strip()
            for val in cands:
                leaves[val] = code

        walk(body, list(range(0, maxv + 3)))
        tables[varid] = {k: _strip_comments(v) for k, v in sorted(leaves.items()) if v and k <= maxv}
    return tables


def cmd_opcodes(args):
    raw = extract_opcode_tables()
    out = {
        "interpreter": "[12072] (stage3[12072] in clean_candidate.lua / original stage_3_plain.lua)",
        "variants": list(raw.keys()),
        "variant_161_semantics": {
            str(k): {"mnemonic": m, "effect": e} for k, (m, e) in sorted(V161_SEMANTICS.items())
        },
        "opcode_tables": {
            str(v): {str(op): {"chars": len(code), "raw": code[:1600]} for op, code in ops.items()}
            for v, ops in raw.items()
        },
        "counts": {str(v): len(ops) for v, ops in raw.items()},
    }
    _write_json(OUT_OPCODES, out)
    print("wrote", OUT_OPCODES, "counts", out["counts"])


# ---------------------------------------------------------------------------
# 2. Sandboxed tracer
# ---------------------------------------------------------------------------
def _load_vm_probe():
    spec = importlib.util.spec_from_file_location("vm_probe", VM_PROBE)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _valstr_lua(v):
    t = type(v).__name__
    if t == "str":
        return "s:" + v
    if t == "bool":
        return "b:" + ("true" if v else "false")
    if t in ("int", "float"):
        return "n:" + str(v)
    return t


def parse_trace_output(out):
    events = []
    calls = []
    stats = []
    for ln in out.splitlines():
        if ln.startswith("EV\t"):
            p = ln.split("\t")[1:]
            if p[0] == "I" and len(p) >= 8:
                events.append(["I", p[1], int(p[2]), int(p[3]), p[4], p[5], p[6], p[7]])
            elif p[0] == "C" and len(p) >= 6:
                events.append(["C", p[1], int(p[2]), p[3], p[4], p[5]])
        elif ln.startswith("CALLMETA\t"):
            p = ln.split("\t")
            calls.append({"call": int(p[1]), "entry": int(p[2]), "nregs": int(p[3]), "variant": int(p[4]),
                          "lens": [int(p[5]), int(p[6]), int(p[7]), int(p[8])],
                          "wrappers": {"3": int(p[9]), "10": int(p[10]), "11": int(p[11]), "12": int(p[12])}})
        elif ln.startswith("CALLARR\t"):
            p = ln.split("\t")
            ci = int(p[1]); idx = int(p[2])
            arr = [int(x) for x in p[3].split(",") if x != ""] if len(p) > 3 else []
            calls[ci - 1].setdefault("arrays", {})[str(idx)] = arr
        elif ln.startswith("ST\t"):
            p = ln.split("\t")
            stats.append({"pid": int(p[1]), "executed": int(p[2])})
    loop_limit = None
    m = re.search(r"__LOOP_LIMIT__[^\n]*", out)
    if m:
        loop_limit = m.group(0)[:400]
    entry_error = None
    for ln in out.splitlines():
        if ln.startswith("=== ENTRY"):
            entry_error = ln[:400]
    return {"events": events, "calls": calls, "stats": stats, "loop_limit": loop_limit, "entry_line": entry_error}


def run_trace(limit=40000, timeout=120):
    vp = _load_vm_probe()
    src, entries = vp.load_stage3()
    needles = [
        ("if A==161 then P,C,W,yk=B,Q,G,A;while true do local ck=H[P];", "161", "ck"),
        ("if yk==42 then while true do local A,B=H[P];", "42", "A"),
        ("if yk==74 then while true do local A=p[P];", "74", "A"),
        ("if yk==77 then while true do local A=g[P];", "77", "A"),
    ]
    for nd, var, opv in needles:
        if src.count(nd) != 1:
            raise RuntimeError("interpreter loop anchor not found exactly once: " + nd[:50])
        src = src.replace(nd, nd + "_VMLOG(" + var + ",P," + opv + ",F[P],g[P],p[P]);")
    src_inst, _loopmap = vp.instrument_loops(src, entries, limit=limit)
    prefix = "return setmetatable({"
    suffix = "},{}):jj(...);"
    body = src_inst[len(prefix):-len(suffix)]
    bufhex = open(STAGE3_ARG, "rb").read().hex()
    h = vp.STUB_HEADER
    old = '''        local r = table.pack(v(...))
        if k == 12072 and type(r[1]) == "function" then
          local f = r[1]; local pid = a[8]
          r[1] = function(...)
            if not _STACK then _STACK = {} end
            _STACK[#_STACK+1] = pid
            _log("ENTER[" .. tostring(pid) .. "] depth=" .. #_STACK)
            local rr = table.pack(f(...))
            _log("LEAVE[" .. tostring(pid) .. "]")
            _STACK[#_STACK] = nil
            return table.unpack(rr, 1, rr.n)
          end
        end
        return table.unpack(r, 1, r.n)'''
    new = '''        local r = table.pack(v(...))
        if k == 12072 and type(r[1]) == "function" then
          local f = r[1]; local pid = a[8]; local cidx = _CAPTURE(a)
          r[1] = function(...)
            if not _STACK then _STACK = {} end
            _STACK[#_STACK+1] = pid
            _log("ENTER[" .. tostring(pid) .. "] depth=" .. #_STACK)
            local rr = table.pack(f(...))
            _log("LEAVE[" .. tostring(pid) .. "]")
            _STACK[#_STACK] = nil
            if type(rr[1]) == "function" then
              local g = rr[1]
              rr[1] = function(...)
                _STACK[#_STACK+1] = pid
                local q = table.pack(g(...))
                _STACK[#_STACK] = nil
                return table.unpack(q, 1, q.n)
              end
            end
            return table.unpack(rr, 1, rr.n)
          end
        end
        return table.unpack(r, 1, r.n)'''
    if old not in h:
        raise RuntimeError("vm_probe CHUNK wrapper layout changed")
    h = h.replace(old, new, 1)
    h = h.replace("if k == 12072 and not _savedBoot then _savedBoot = a end",
                  "if k == 12072 and not _savedBoot then _savedBoot = a; _hookWrappers(a) end")
    inject = r'''
local _VMLOG
local _EV = {}
local _EVCAP = 60000
local _CALLS = {}
local _ST = {}
local _wrapMap = {}
local function _valstr(v)
  local t=type(v)
  if t=="string" then return "s:"..v
  elseif t=="number" then return "n:"..tostring(v)
  elseif t=="boolean" then return "b:"..tostring(v)
  elseif t=="table" then return "t"
  elseif t=="function" then return "f:"..tostring(v)
  else return t end
end
local _CAPTURE
_CAPTURE = function(a)
  local n = #_CALLS + 1
  local rec = {n=n, nregs=a[2], var=a[7], entry=a[8], lens={}}
  for _, idx in ipairs({6,13,14,17}) do rec.lens[idx] = type(a[idx])=="table" and #a[idx] or -1 end
  for _, idx in ipairs({3,10,11,12}) do
    local w = a[idx]
    if type(w) == "table" then
      local nb = rawget(w, -2)
      local key = table.find({a[6],a[13],a[14],a[17]}, nb)
      rec["w"..idx] = key or 0
      _wrapMap[w] = {wid=idx, call=n}
    end
  end
  for _, idx in ipairs({6,13,14,17}) do
    local arr = a[idx]
    if type(arr) == "table" then
      local parts = {}
      for i = 1, #arr do parts[i] = tostring(arr[i]) end
      rec["arr"..idx] = table.concat(parts, ",")
    end
  end
  _CALLS[n] = rec
  return n
end
_VMLOG = function(var, P, ck, fv, gv, pv)
  local pid = (_STACK and _STACK[#_STACK]) or -1
  local st = _ST[pid]
  if not st then st = {n=0}; _ST[pid] = st end
  st.n = st.n + 1
  if #_EV < _EVCAP and not (pid == 513 and st.n > 3000) then
    _EV[#_EV+1] = "I\t"..pid.."\t"..P.."\t"..ck.."\t"..tostring(fv).."\t"..tostring(gv).."\t"..tostring(pv).."\t"..tostring(var)
  end
end
local function _hookWrappers(a)
  local mt = getmetatable(a[3])
  if mt and not rawget(mt, "__wrapped") then
    local mi = rawget(mt, "__index")
    rawset(mt, "__wrapped", true)
    rawset(mt, "__index", function(t, key)
      local r = mi(t, key)
      local wm = _wrapMap[t]
      if wm then
        local pid = (_STACK and _STACK[#_STACK]) or -1
        local st = _ST[pid]
        if #_EV < _EVCAP and not (pid == 513 and st and st.n > 3000) then
          _EV[#_EV+1] = "C\t"..pid.."\t"..wm.wid.."\t"..wm.call.."\t"..tostring(key).."\t".._valstr(r)
        end
      end
      return r
    end)
  end
end
'''
    h = h.replace("local function CHUNK(...)", inject + "\nlocal function CHUNK(...)", 1)
    h = h.replace("__HEX__", bufhex).replace("__TABLE_BODY__", body)
    h = h.replace("__WRAPFN__", "true").replace("__DOCALL__", "true")
    extra = r'''
print("EV_BEGIN")
for i, s in ipairs(_EV) do print("EV\t"..s) end
print("EV_END")
for pid, st in pairs(_ST) do print("ST\t"..tostring(pid).."\t"..tostring(st.n)) end
print("CALLS_BEGIN")
for n, rec in ipairs(_CALLS) do
  print("CALLMETA\t"..n.."\t"..tostring(rec.entry).."\t"..tostring(rec.nregs).."\t"..tostring(rec.var).."\t"..tostring(rec.lens[6]).."\t"..tostring(rec.lens[13]).."\t"..tostring(rec.lens[14]).."\t"..tostring(rec.lens[17]).."\t"..tostring(rec.w3).."\t"..tostring(rec.w10).."\t"..tostring(rec.w11).."\t"..tostring(rec.w12))
  for _, idx in ipairs({6,13,14,17}) do
    if rec["arr"..idx] then print("CALLARR\t"..n.."\t"..idx.."\t"..rec["arr"..idx]) end
  end
end
print("CALLS_END")
'''
    h = h.rstrip() + "\n" + extra
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as f:
        f.write(h)
        path = f.name
    try:
        t0 = time.time()
        proc = subprocess.run([LUAU, path], capture_output=True, timeout=timeout,
                              env={"PATH": os.environ.get("PATH", "/usr/bin:/bin")})
        out = proc.stdout.decode("utf-8", "replace") + proc.stderr.decode("utf-8", "replace")
        elapsed = time.time() - t0
    finally:
        try:
            os.unlink(path)
        except OSError:
            pass
    parsed = parse_trace_output(out)
    parsed["elapsed_sec"] = round(elapsed, 2)
    parsed["harness_bytes"] = len(h)
    return parsed


def cmd_trace(args):
    tr = run_trace(limit=args.limit, timeout=args.timeout)
    data = {
        "meta": {"limit": args.limit, "elapsed_sec": tr["elapsed_sec"], "harness_bytes": tr["harness_bytes"],
                 "loop_limit": tr["loop_limit"], "entry_line": tr["entry_line"]},
        "stats": tr["stats"], "calls": tr["calls"], "events": tr["events"],
    }
    _write_json(OUT_TRACE, data, compact=True)
    # bytecode dump separately (readable, indented only at top)
    bc = {"calls": tr["calls"]}
    _write_json(OUT_BYTECODE, bc)
    # state buffer / offset map saved by helper (see capture_state16)
    print("wrote", OUT_TRACE, "events", len(tr["events"]), "calls", len(tr["calls"]), "elapsed", tr["elapsed_sec"])


def capture_state16():
    """Save state16[6] (164273-byte constant buffer) and state16[7] (928 offsets)."""
    vp = _load_vm_probe()
    src, entries = vp.load_stage3()
    h = vp.BOOTDUMP_HARNESS
    extra = '''
local _s16 = _saved[16]
local _buf = _s16[6]
local _hex = {}
local _tbl_hex = "0123456789abcdef"
for i = 0, buffer.len(_buf) - 1 do
  local b = buffer.readu8(_buf, i)
  _hex[#_hex+1] = string.sub(_tbl_hex, (b // 16) + 1, (b // 16) + 1) .. string.sub(_tbl_hex, (b % 16) + 1, (b % 16) + 1)
end
print("BUFHEX_BEGIN")
print(table.concat(_hex))
print("BUFHEX_END")
print("S16TBL_BEGIN")
local keys = {}
for k,v in pairs(_s16[7]) do keys[#keys+1]=k end
table.sort(keys)
for _,k in ipairs(keys) do print("S16T", k, tostring(_s16[7][k])) end
print("S16TBL_END")
'''
    h = h.replace('print("TSTATS"', extra + '\nprint("TSTATS"')
    prefix = "return setmetatable({"
    suffix = "},{}):jj(...);"
    body = src[len(prefix):-len(suffix)]
    bufhex = open(STAGE3_ARG, "rb").read().hex()
    h = h.replace("__HEX__", bufhex).replace("__TABLE_BODY__", body)
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as f:
        f.write(h)
        path = f.name
    try:
        proc = subprocess.run([LUAU, path], capture_output=True, timeout=120)
    finally:
        try:
            os.unlink(path)
        except OSError:
            pass
    out = proc.stdout.decode("utf-8", "replace")
    lines = out.splitlines()
    if "BUFHEX_BEGIN" not in lines or "BUFHEX_END" not in lines:
        print("state16 capture failed")
        return
    i0 = lines.index("BUFHEX_BEGIN")
    i1 = lines.index("BUFHEX_END")
    bh = "".join(lines[i0 + 1:i1])
    data = bytes.fromhex(bh)
    open(OUT_STATE16_BIN, "wb").write(data)
    offs = [ln.split("\t") for ln in lines if ln.startswith("S16T\t")]
    open(OUT_STATE16_TXT, "w", encoding="utf-8").write("\n".join("\t".join(x[1:]) for x in offs) + "\n")
    print("wrote", OUT_STATE16_BIN, len(data), "bytes;", len(offs), "offsets")


# ---------------------------------------------------------------------------
# 3. Disassembly (merge trace + opcode tables)
# ---------------------------------------------------------------------------
def _group_trace(events, pid):
    groups = []
    cur = None
    for p in events:
        if p[0] == "I":
            if int(p[1]) == pid:
                cur = {"idx": len(groups), "pid": pid, "pc": int(p[2]), "op": int(p[3]),
                       "F": p[4], "g": p[5], "p": p[6], "variant": int(p[7]), "constants": []}
                groups.append(cur)
            else:
                cur = None
        elif p[0] == "C" and cur is not None and int(p[1]) == pid:
            cur["constants"].append({"wrapper": int(p[2]), "call": p[3], "key": int(p[4]), "value": p[5]})
    return groups


def _decode_wrapper_values(v):
    if v.startswith("s:"):
        return v[2:]
    if v.startswith("n:"):
        s = v[2:]
        try:
            return int(s)
        except ValueError:
            try:
                return float(s)
            except ValueError:
                return s
    if v.startswith("b:"):
        return v[2:] == "true"
    return v


def build_ir():
    tr = _load_json(OUT_TRACE)
    ops = _load_json(OUT_OPCODES)
    events = tr["events"]
    by_pid = collections.defaultdict(int)
    for p in events:
        if p[0] == "I":
            by_pid[int(p[1])] += 1
    traces = {}
    for pid in sorted(by_pid, key=lambda x: (-by_pid[x], x)):
        gs = _group_trace(events, pid)
        for g in gs:
            sem = ops["variant_161_semantics"].get(str(g["op"])) if g["variant"] == 161 else None
            if sem:
                g["mnemonic"] = sem["mnemonic"]
                g["effect"] = sem["effect"]
            else:
                raw = ops["opcode_tables"].get(str(g["variant"]), {}).get(str(g["op"]), {})
                first = (raw.get("raw", "").split("\n") or [""])[0].strip()
                g["mnemonic"] = "V%d_OP%d" % (g["variant"], g["op"])
                g["effect"] = first[:200]
            for c in g["constants"]:
                c["decoded"] = _decode_wrapper_values(c["value"])
        traces[str(pid)] = gs
    return {"ops": ops, "trace": tr, "traces": traces, "by_pid": dict(by_pid)}


def cmd_disassemble(args):
    data = build_ir()
    tr = data["trace"]
    ops = data["ops"]
    out = {
        "meta": tr["meta"],
        "opcode_counts": ops["counts"],
        "variant_161_semantics": ops["variant_161_semantics"],
        "calls": tr["calls"],
        "stats": tr["stats"],
        "by_pid": data["by_pid"],
        "executed": {},
        "executed_unique_pcs": {},
        "opcode_blocks": {v: {op: ops["opcode_tables"][v][op]["raw"] for op in ops["opcode_tables"][v]} for v in ops["opcode_tables"]},
    }
    for pid, groups in data["traces"].items():
        out["executed"][pid] = groups
        out["executed_unique_pcs"][pid] = sorted({(g["variant"], g["pc"]) for g in groups})
    _write_json(OUT_IR_JSON, out)

    # compact readable text
    lines = []
    lines.append("Luraph stage-3 VM [12072] dynamic disassembly (variant 161 mnemonics; variants 42/74/77 show raw first effect line)")
    lines.append("Trace: " + str(tr["meta"]))
    lines.append("Executed instructions per closure pid: " + json.dumps(data["by_pid"]))
    lines.append("")
    lines.append("== Closure table (T[12072] calls) ==")
    for c in tr["calls"]:
        lines.append("call %2d entryPC=%-6d nregs=%-4d variant=%d lens=%s wrappers=%s" % (
            c["call"], c["entry"], c["nregs"], c["variant"], c["lens"], c["wrappers"]))
    lines.append("")
    order = sorted(data["traces"], key=lambda x: (0 if x == "11781" else 1 if x == "24" else 2 if x == "6" else 3 if x == "513" else 4, int(x)))
    for pid in order:
        groups = data["traces"][pid]
        lines.append("== pid %s : %d executed instructions ==" % (pid, len(groups)))
        lim = len(groups) if pid == "11781" else min(len(groups), 250)
        for g in groups[:lim]:
            cs = " ".join("w%d[%d]=%s" % (c["wrapper"], c["key"], c["value"][:90]) for c in g["constants"])
            lines.append("%4d v%-3d pc=%-6d op=%-3d F=%-8s g=%-8s p=%-8s %-24s %s%s" % (
                g["idx"], g["variant"], g["pc"], g["op"], g["F"], g["g"], g["p"],
                g.get("mnemonic", ""), cs, ("  ; " + g.get("effect", "")) if not cs and g["variant"] == 161 else ""))
        if len(groups) > lim:
            lines.append("... %d more instructions (see devirt_ir.json)" % (len(groups) - lim))
        lines.append("")
    open(OUT_IR_TXT, "w", encoding="utf-8").write("\n".join(lines) + "\n")
    print("wrote", OUT_IR_JSON, "and", OUT_IR_TXT, "pids", data["by_pid"])


# ---------------------------------------------------------------------------
# 4. Lift top-level outline
# ---------------------------------------------------------------------------
def cmd_lift(args):
    data = build_ir()
    tr = data["trace"]
    groups = data["traces"].get("11781", [])
    # phase runs
    runs = []
    for g in groups:
        if not runs or runs[-1]["variant"] != g["variant"]:
            runs.append({"variant": g["variant"], "count": 1, "first_pc": g["pc"], "last_pc": g["pc"]})
        else:
            runs[-1]["count"] += 1
            runs[-1]["last_pc"] = g["pc"]
    # constants of main in order, de-duplicated
    strings = []
    funcs = 0
    numbers = []
    for g in groups:
        for c in g["constants"]:
            v = c["decoded"]
            if isinstance(v, str) and v not in strings:
                strings.append(v)
            elif isinstance(v, bool):
                pass
            elif isinstance(v, float) or isinstance(v, int):
                numbers.append(v)
            elif isinstance(v, str) and v.startswith("f:"):
                funcs += 1
    # Actually _decode_wrapper_values returns "f:function..." as raw string starting f:
    fn_consts = [s for s in strings if s.startswith("f:")]
    strings = [s for s in strings if not s.startswith(("f:", "t"))]
    stats = {s["pid"]: s["executed"] for s in tr["stats"]}
    calls = tr["calls"]
    lines = []
    A = lines.append
    A("--!nocheck")
    A("-- devirt_lifted.lua - partial, human-readable lift of the Luraph stage-3 top-level VM")
    A("-- Generated by agents/devirt_tools.py from agents/devirt_trace.json + devirt_opcodes.json")
    A("--")
    A("-- STATUS: top-level control flow is a 4-variant register VM (opcode arrays arg13/arg17/arg14;")
    A("-- variant 161 semantics fully mapped, variants 42/74/77 mapped as raw blocks in devirt_ir.json).")
    A("-- This file is a behavioural outline of the executed top-level, not a byte-exact reimplementation.")
    A("-- Everything below was observed in an isolated Luau sandbox with inert Roblox/executor stubs.")
    A("")
    A("-- ===== 1. Bootstrap (jj state machine -> T[12072]) =====")
    A("-- jj() decodes the 635,786-byte arg buffer using state 15/16 PRNG tables and unpack;")
    A("-- builds four parallel operand arrays per prototype and calls T[12072] with 17 args:")
    A("--   arg1=T, arg2=nregs, arg3/10/11/12=lazy constant wrappers, arg6/13/14/17=operand arrays,")
    A("--   arg7=variant(161), arg8=entryPC, arg16={[4]=mt,[5]=false,[6]=buffer(164273 B),[7]=928 offsets}")
    A("local function bootstrapTopLevel(buffer635786)")
    A("    -- decode buffer -> bytecode arrays for 15 VM closures (see devirt_bytecode.json)")
    A("    local mainClosure = T[12072](T, 225, wrap17, nil, nil, arr6, 161, 11781, {}, wrap6, wrap13, wrap14, arr13, arr14, nil, state16, arr17)")
    A("    local res = mainClosure()  -- runs the 1431-instruction main VM closure and returns function res")
    A("    return res")
    A("end")
    A("")
    A("-- ===== 2. Main VM closure (entryPC 11781, nregs 225, variant 161) =====")
    A("-- Executed %d VM instructions in %d variant runs:" % (len(groups), len(runs)))
    for r in runs:
        A("--   variant %-3d: %4d instructions, PC %d..%d" % (r["variant"], r["count"], r["first_pc"], r["last_pc"]))
    A("-- Observed behaviour:")
    A("--   * phase 1 (variant 161) decrypts self-modifying instruction blocks (ops 13/20/32/34/70/80/121),")
    A("--     loads constants and enters four embedded interpreter variants via op 50.")
    A("--   * phase 2 (variant 42) builds env/prototype tables and calls closures.")
    A("--   * phase 3 (variant 74) runs setup arithmetic/calls and switches to variant 77.")
    A("--   * phase 4 (variant 77) captures every global builtin listed below, installs a debug-library")
    A("--     shim and builds the runtime environment / UI class tables, then returns `res`.")
    A("")
    A("-- Global/builtin names resolved from the encrypted constant pool (in observed order):")
    seen = []
    for s in strings:
        if re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", s) and s not in seen:
            seen.append(s)
    line = "--   "
    for s in seen:
        if len(line) + len(s) + 2 > 110:
            A(line); line = "--   "
        line += s + ", "
    if line.strip() != "--":
        A(line)
    A("-- Other recovered string constants (messages, fields, class names):")
    other = [s for s in strings if not re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", s)]
    for i in range(0, len(other), 4):
        A("--   " + " | ".join(repr(x) for x in other[i:i + 4]))
    A("-- Numeric constants observed: " + ", ".join(str(n) for n in numbers[:40]) + (" ..." if len(numbers) > 40 else ""))
    A("-- Function constants resolved from wrappers: %d (proto builders / helper closures, see devirt_ir.txt)" % len(fn_consts))
    A("")
    A("-- ===== 3. Closures created by the returned function res() =====")
    A("-- Calling res() instantiates 14 VM closures via T[12072] (in this order):")
    for c in calls[1:]:
        A("--   entryPC=%-5d nregs=%-4d variant=%d lens=%s" % (c["entry"], c["nregs"], c["variant"], c["lens"]))
    A("-- Under inert stubs the closures with these entryPCs executed VM code:")
    for pid, n in sorted(stats.items(), key=lambda kv: int(kv[0])):
        if int(pid) == 11781:
            continue
        A("--   entryPC=%-5s executed %d instructions (variants: %s)" % (
            pid, n, ", ".join("v%d x%d" % (v, k) for v, k in collections.Counter(
                g["variant"] for g in data["traces"].get(str(pid), [])).items()) or "n/a"))
    A("-- The remaining closures were created and stored for later callbacks; the sandbox stopped at a")
    A("-- recursive stub loop in closure 513 (limit %s)." % (tr["meta"].get("loop_limit") or "n/a"))
    A("")
    A("-- ===== 4. Reconstructed outline (pseudo-Luau) =====")
    A("local T = {}                     -- 1318-entry VM table: 1044 proto builders + VM handlers + builtins")
    A("local function res()")
    A("    -- Installs the sandbox/environment: getfenv, setfenv, debug.info/traceback/getinfo fallbacks")
    A("    -- Captures globals: task, Instance, Vector3, Vector2, CFrame, Random, identifyexecutor, loadstring,")
    A("    --   debug, getmetatable, setmetatable, tonumber, tostring, rawset, rawget, select, xpcall, assert,")
    A("    --   error, pcall, type, next, getfenv, setfenv, typeof, string.*, table.*, bit32.*, buffer.*, coroutine.*")
    A("    -- Builds the UI/runtime object classes using Folder, ScreenGui, Frame, Path2D, Path2DControlPoint")
    A("    --   and metatable fields __index / __newindex; stores closures for callbacks.")
    A("    -- 14 VM closures are instantiated via T[12072](...) (one per top-level code block).")
    A("    -- EntryPCs: 22, 6, 1312, 407, 24, 3, 100, 182, 14, 53, 1, 961, 1, 513.")
    A("    -- Under inert stubs, entryPCs 1, 6, 24 and 513 ran; 513 recursed until the loop limit.")
    A("    return nil")
    A("end")
    A("")
    A("-- Selected main-closure instructions with resolved constants (from the full disassembly):")
    key_groups = [g for g in groups if g["constants"]]
    for g in key_groups[:160]:
        cs = "; ".join("w%d[%d]=%r" % (c["wrapper"], c["key"], c["decoded"]) for c in g["constants"])
        A("-- step %4d v%-3d pc=%-6d op=%-3d %-22s %s" % (g["idx"], g["variant"], g["pc"], g["op"], g.get("mnemonic", ""), cs[:200]))
    if len(key_groups) > 160:
        A("-- ... %d more constant-bearing steps; full list in devirt_ir.txt/json" % (len(key_groups) - 160))
    A("")
    A("return { bootstrap = bootstrapTopLevel, res = res, closures = { %s } }" % ", ".join(str(c["entry"]) for c in calls[1:]))
    open(OUT_LIFTED, "w", encoding="utf-8").write("\n".join(lines) + "\n")
    print("wrote", OUT_LIFTED, "lines", len(lines))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("opcodes")
    p_tr = sub.add_parser("trace")
    p_tr.add_argument("--limit", type=int, default=40000)
    p_tr.add_argument("--timeout", type=int, default=120)
    sub.add_parser("disassemble")
    sub.add_parser("lift")
    sub.add_parser("all")
    p_s16 = sub.add_parser("state16")
    args = ap.parse_args()
    if args.cmd == "opcodes":
        cmd_opcodes(args)
    elif args.cmd == "trace":
        cmd_trace(args)
    elif args.cmd == "disassemble":
        cmd_disassemble(args)
    elif args.cmd == "lift":
        cmd_lift(args)
    elif args.cmd == "state16":
        capture_state16()
    elif args.cmd == "all":
        ns = argparse.Namespace(limit=40000, timeout=120)
        cmd_opcodes(ns)
        cmd_trace(ns)
        capture_state16()
        cmd_disassemble(ns)
        cmd_lift(ns)


if __name__ == "__main__":
    main()
