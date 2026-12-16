#!/usr/bin/env python3
"""
cleaner.py - AST-based cleaner for the Luraph stage-3 chunk
(work/dumps/stage_3_plain.lua + work/ast/stage_3_plain.json).

What it does
------------
1. Walks the Luau AST produced by tools/luau/luau-ast.
2. Renames every local binding per top-level table entry to a unique,
   readable, non-shadowing name:
      builder_argN  outer proto-builder parameters
      upvalues      wrapper parameter holding the upvalue table
      wrapper_argN  extra wrapper parameters
      up_N          local bound from upvalues[N] in the proto prelude
      argN          parameters of real functions (including nested ones)
      fnN           local function declarations
      vN            all other local variables / loop variables
   Generated names are unique inside one top-level entry, so captured
   outer locals can never be shadowed by a generated inner name.
3. Pretty-prints the full AST as formatted Luau (4-space indent, one
   statement per line, preserved control-flow structure, preserved
   empty branches so compiled bytecode stays identical).
4. Emits a drop-in module:
      local stage3 = {}
      ... assignments for all 1318 original table entries ...
      return setmetatable(stage3, {}):jj(...)
   with sections for load-time values, proto builders, VM helpers and
   named helpers, and a short header comment per entry.

Semantics
---------
No expression/statement is rewritten, folded, dropped or reordered
inside a function.  Only identifier names and whitespace/comments are
changed inside each entry.  Table-constructor items become ordered
assignments to a local table (same key/value evaluation order).

Verification
------------
`--verify` compiles every original entry and its cleaned single-line
equivalent with `luau-compile --binary -g0 -O0` and compares the bytes.
Because Luau embeds line info, the cleaned expression is expanded in
`flat` mode (single line) for this check; byte-identical output proves
alpha-equivalence (renaming/formating only).
"""
import argparse
import concurrent.futures
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC_PATH = ROOT / "work" / "dumps" / "stage_3_plain.lua"
AST_PATH = ROOT / "work" / "ast" / "stage_3_plain.json"
OUT_PATH = ROOT / "agents" / "clean_candidate.lua"
VERIFY_OUT = ROOT / "agents" / "cleaner_verify.txt"
INDEX_OUT = ROOT / "agents" / "cleaner_index.tsv"
LUAU_COMPILE = ROOT / "tools" / "luau" / "luau-compile"

BIN_OPS = {
    "Or": ("or", 1, False),
    "And": ("and", 2, False),
    "CompareEq": ("==", 3, None),
    "CompareNe": ("~=", 3, None),
    "CompareLt": ("<", 3, None),
    "CompareLe": ("<=", 3, None),
    "CompareGt": (">", 3, None),
    "CompareGe": (">=", 3, None),
    "Concat": ("..", 4, True),
    "Add": ("+", 5, False),
    "Sub": ("-", 5, False),
    "Mul": ("*", 6, False),
    "Div": ("/", 6, False),
    "FloorDiv": ("//", 6, False),
    "Mod": ("%", 6, False),
    "Pow": ("^", 8, True),
}
COMPOUND_OPS = {
    "Add": "+=", "Sub": "-=", "Mul": "*=", "Div": "/=",
    "FloorDiv": "//=", "Mod": "%=", "Pow": "^=", "Concat": "..=",
}
UNARY_OPS = {"Not": "not ", "Minus": "-", "Len": "#"}
IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
BASE_OK = {
    "AstExprLocal", "AstExprGlobal", "AstExprCall",
    "AstExprIndexName", "AstExprIndexExpr", "AstExprGroup",
}


def line_starts(src):
    starts = [0]
    for i, ch in enumerate(src):
        if ch == "\n":
            starts.append(i + 1)
    return starts


def span_from_loc(loc, starts, src):
    if not loc:
        return None
    a, b = loc.split(" - ")
    r1, c1 = map(int, a.split(","))
    r2, c2 = map(int, b.split(","))
    s = starts[r1] + c1 if r1 < len(starts) else None
    e = starts[r2] + c2 if r2 < len(starts) else None
    if s is None or e is None or e < s or e > len(src):
        return None
    return s, e


def is_proto_builder(fn):
    if not isinstance(fn, dict) or fn.get("type") != "AstExprFunction":
        return False
    body = fn.get("body", {}).get("body", [])
    if len(body) != 1 or body[0].get("type") != "AstStatReturn":
        return False
    lst = body[0].get("list", [])
    return len(lst) == 1 and lst[0].get("type") == "AstExprFunction"


class Renamer:
    """Assigns a unique readable name to every AstLocal definition of one entry."""

    def __init__(self, value_ast, src, starts):
        self.src = src
        self.starts = starts
        self.names = {}          # definition location -> new name
        self.used = set()
        self.counter = {"arg": 0, "v": 0, "fn": 0, "builder": 0, "wrapper": 0}
        self.wrapper_ids = set()
        self.wrapper_upvalue_loc = None
        self.missing_refs = 0
        self.total_defs = 0

        if is_proto_builder(value_ast):
            wrapper = value_ast["body"]["body"][0]["list"][0]
            self.wrapper_ids.add(id(wrapper))
            self.assign_function(value_ast, "builder")
        else:
            self.walk_node(value_ast)

    def _uniq(self, base):
        name = base
        n = 2
        while name in self.used:
            name = f"{base}_{n}"
            n += 1
        self.used.add(name)
        return name

    def _assign(self, local, base):
        loc = local.get("location")
        name = self._uniq(base)
        if loc:
            if loc in self.names:
                # Same definition visited twice: keep existing name.
                self.used.discard(name)
                return self.names[loc]
            self.names[loc] = name
            self.total_defs += 1
        return name

    def _next(self, key, prefix):
        self.counter[key] += 1
        return f"{prefix}{self.counter[key]}"

    def _upvalue_index(self, expr):
        """Return int index if expr is <wrapper_upvalue_table>[<number>]."""
        if not isinstance(expr, dict) or expr.get("type") != "AstExprIndexExpr":
            return None
        base = expr.get("expr")
        idx = expr.get("index")
        if not isinstance(base, dict) or base.get("type") != "AstExprLocal":
            return None
        base_loc = base.get("local", {}).get("location")
        if base_loc is None or base_loc != self.wrapper_upvalue_loc:
            return None
        if isinstance(idx, dict) and idx.get("type") == "AstExprConstantNumber":
            val = idx.get("value")
            if isinstance(val, (int, float)) and float(val).is_integer():
                return int(val)
        return None

    def _find_upvalue_param(self, fn, args):
        """Find which wrapper parameter holds upvalues: the local indexed as
        param[<number>] in the wrapper's top-level `local x = param[k]` prelude."""
        arg_locs = {a.get("location") for a in args}
        counts = {}
        order = []
        for st in fn.get("body", {}).get("body", []):
            if st.get("type") != "AstStatLocal":
                continue
            for val in st.get("values", []):
                if not isinstance(val, dict) or val.get("type") != "AstExprIndexExpr":
                    continue
                base = val.get("expr")
                idx = val.get("index")
                if not (isinstance(base, dict) and base.get("type") == "AstExprLocal"):
                    continue
                if not (isinstance(idx, dict) and idx.get("type") == "AstExprConstantNumber"):
                    continue
                bl = base.get("local", {}).get("location")
                if bl in arg_locs:
                    if bl not in counts:
                        order.append(bl)
                    counts[bl] = counts.get(bl, 0) + 1
        if not counts:
            return args[0].get("location") if args else None
        # most referenced; tie -> later parameter (duplicate parameter names
        # shadow earlier ones in Luau, so the effective one is the last)
        best = None
        for loc in order:
            if best is None or counts[loc] >= counts[best]:
                best = loc
        return best

    def assign_function(self, fn, role):
        args = fn.get("args", [])
        if role == "builder":
            for a in args:
                self._assign(a, self._next("builder", "builder_arg"))
        elif role == "wrapper":
            up_loc = self._find_upvalue_param(fn, args)
            self.wrapper_upvalue_loc = up_loc
            for a in args:
                if a.get("location") == up_loc:
                    self._assign(a, "upvalues")
                else:
                    self._assign(a, self._next("wrapper", "wrapper_arg"))
        else:
            for a in args:
                self._assign(a, self._next("arg", "arg"))

        if role == "wrapper":
            for st in fn.get("body", {}).get("body", []):
                self._stmt(st, prelude=True)
        else:
            self._block(fn.get("body", {}), prelude=False)

    def _block(self, block, prelude=False):
        for st in block.get("body", []):
            self._stmt(st, prelude=False)

    def _expr(self, e):
        if not isinstance(e, dict):
            return
        t = e.get("type")
        if t == "AstExprFunction":
            if id(e) in self.wrapper_ids:
                self.assign_function(e, "wrapper")
            else:
                self.assign_function(e, "inner")
            return
        if t == "AstExprLocal":
            return
        if t == "AstExprTable":
            for it in e.get("items", []):
                if it.get("kind") == "general":
                    self._expr(it.get("key"))
                self._expr(it.get("value"))
            return
        for k, v in e.items():
            if k in ("location", "local"):
                continue
            if isinstance(v, dict) and isinstance(v.get("type"), str) and v["type"].startswith("Ast"):
                self._expr(v)
            elif isinstance(v, list):
                for x in v:
                    if isinstance(x, dict) and isinstance(x.get("type"), str) and x["type"].startswith("Ast"):
                        self._expr(x)

    def _nodes(self, xs):
        for x in xs or []:
            if isinstance(x, dict) and isinstance(x.get("type"), str) and x["type"].startswith("Ast"):
                self._expr(x)

    def _stmt(self, st, prelude=False):
        t = st.get("type")
        if t == "AstStatLocal":
            vars_ = st.get("vars", [])
            vals = st.get("values", [])
            for i, var in enumerate(vars_):
                up_idx = None
                if prelude and i < len(vals):
                    up_idx = self._upvalue_index(vals[i])
                if up_idx is not None:
                    self._assign(var, f"up_{up_idx}")
                else:
                    self._assign(var, self._next("v", "v"))
            self._nodes(vals)
        elif t == "AstStatLocalFunction":
            self._assign(st["name"], self._next("fn", "fn"))
            fn = st.get("func")
            if fn is not None:
                if id(fn) in self.wrapper_ids:
                    self.assign_function(fn, "wrapper")
                else:
                    self.assign_function(fn, "inner")
        elif t == "AstStatFor":
            self._expr(st.get("from"))
            self._expr(st.get("to"))
            self._expr(st.get("step"))
            self._assign(st["var"], self._next("v", "v"))
            self._block(st.get("body", {}))
        elif t == "AstStatForIn":
            self._nodes(st.get("values", []))
            for v in st.get("vars", []):
                self._assign(v, self._next("v", "v"))
            self._block(st.get("body", {}))
        elif t == "AstStatIf":
            self._expr(st.get("condition"))
            self._block(st.get("thenbody", {}))
            eb = st.get("elsebody")
            while isinstance(eb, dict):
                if eb.get("type") == "AstStatIf":
                    self._expr(eb.get("condition"))
                    self._block(eb.get("thenbody", {}))
                    eb = eb.get("elsebody")
                elif eb.get("type") == "AstStatBlock":
                    self._block(eb)
                    break
                else:
                    self._expr(eb)
                    break
        elif t == "AstStatWhile":
            self._expr(st.get("condition"))
            self._block(st.get("body", {}))
        elif t == "AstStatRepeat":
            self._block(st.get("body", {}))
            self._expr(st.get("condition"))
        elif t == "AstStatReturn":
            self._nodes(st.get("list", []))
        elif t == "AstStatAssign":
            self._nodes(st.get("vars", []))
            self._nodes(st.get("values", []))
        elif t == "AstStatCompoundAssign":
            self._expr(st.get("var"))
            self._expr(st.get("value"))
        elif t == "AstStatExpr":
            self._expr(st.get("expr"))
        elif t in ("AstStatBreak", "AstStatContinue"):
            pass
        else:
            raise ValueError(f"unsupported statement type {t}")

    def walk_node(self, node):
        if node is None:
            return
        t = node.get("type")
        if t is None:
            return
        if t.startswith("AstExpr"):
            self._expr(node)
        elif t == "AstStatBlock":
            self._block(node)
        elif t.startswith("AstStat"):
            self._stmt(node)


class Printer:
    """Deterministic AST -> Luau source printer."""

    def __init__(self, src, starts, names, flat=False, missing_log=None):
        self.src = src
        self.starts = starts
        self.names = names
        self.flat = flat
        self.missing_log = missing_log
        self.indent_unit = "    "

    # ---------- helpers ----------
    def pad(self, ind):
        return "" if self.flat else self.indent_unit * ind

    def join_lines(self, parts):
        sep = " " if self.flat else "\n"
        return sep.join(p for p in parts if p != "")

    def block(self, blk, ind):
        stmts = [self.stmt(s, ind) for s in blk.get("body", [])]
        sep = " " if self.flat else "\n"
        return sep.join(s for s in stmts if s != "")

    def slice(self, node):
        sp = span_from_loc(node.get("location"), self.starts, self.src)
        if sp is None:
            return None
        return self.src[sp[0]:sp[1]]

    def local_name(self, local, ref=False):
        name = self.names.get(local.get("location"))
        if name is None:
            if self.missing_log is not None:
                self.missing_log.append(local.get("location"))
            return local.get("name", "_missing_")
        return name

    # ---------- statements ----------
    def stmt(self, st, ind):
        t = st.get("type")
        p = self.pad(ind)

        if t == "AstStatLocal":
            names = ", ".join(self.local_name(v) for v in st.get("vars", []))
            vals = st.get("values", [])
            if vals:
                vs = ", ".join(self.expr(v, ind) for v in vals)
                return f"{p}local {names} = {vs}"
            return f"{p}local {names}"

        if t == "AstStatLocalFunction":
            name = self.local_name(st["name"])
            fn = st["func"]
            header = f"{p}local function {name}{self.fn_params(fn)}"
            body = self.block(fn.get("body", {}), ind + 1)
            if self.flat:
                return " ".join(x for x in (header, body, "end") if x)
            out = [header]
            if body:
                out.append(body)
            out.append(f"{p}end")
            return "\n".join(out)

        if t == "AstStatIf":
            return self.if_chain(st, ind, "if")

        if t == "AstStatWhile":
            cond = self.expr(st["condition"], ind)
            body = self.block(st["body"], ind + 1)
            if self.flat:
                return " ".join(x for x in (f"{p}while {cond} do", body, "end") if x)
            out = [f"{p}while {cond} do"]
            if body:
                out.append(body)
            out.append(f"{p}end")
            return "\n".join(out)

        if t == "AstStatRepeat":
            body = self.block(st["body"], ind + 1)
            cond = self.expr(st["condition"], ind)
            if self.flat:
                return " ".join(x for x in (f"{p}repeat", body, f"until {cond}") if x)
            out = [f"{p}repeat"]
            if body:
                out.append(body)
            out.append(f"{p}until {cond}")
            return "\n".join(out)

        if t == "AstStatFor":
            var = self.local_name(st["var"])
            frm = self.expr(st["from"], ind)
            to = self.expr(st["to"], ind)
            step = self.expr(st["step"], ind)
            header = f"{p}for {var} = {frm}, {to}, {step} do"
            body = self.block(st["body"], ind + 1)
            if self.flat:
                return " ".join(x for x in (header, body, "end") if x)
            out = [header]
            if body:
                out.append(body)
            out.append(f"{p}end")
            return "\n".join(out)

        if t == "AstStatForIn":
            vars_ = ", ".join(self.local_name(v) for v in st.get("vars", []))
            vals = ", ".join(self.expr(v, ind) for v in st.get("values", []))
            header = f"{p}for {vars_} in {vals} do"
            body = self.block(st["body"], ind + 1)
            if self.flat:
                return " ".join(x for x in (header, body, "end") if x)
            out = [header]
            if body:
                out.append(body)
            out.append(f"{p}end")
            return "\n".join(out)

        if t == "AstStatReturn":
            lst = st.get("list", [])
            if lst:
                return f"{p}return " + ", ".join(self.expr(v, ind) for v in lst)
            return f"{p}return"

        if t == "AstStatAssign":
            lhs = ", ".join(self.expr(v, ind) for v in st.get("vars", []))
            rhs = ", ".join(self.expr(v, ind) for v in st.get("values", []))
            return f"{p}{lhs} = {rhs}"

        if t == "AstStatCompoundAssign":
            return f"{p}{self.expr(st['var'], ind)} {COMPOUND_OPS[st['op']]} {self.expr(st['value'], ind)}"

        if t == "AstStatExpr":
            e = self.expr(st["expr"], ind)
            if e.startswith("("):
                e = ";" + e
            return f"{p}{e}"

        if t == "AstStatBreak":
            return f"{p}break"
        if t == "AstStatContinue":
            return f"{p}continue"
        raise ValueError(f"unsupported statement {t}")

    def if_chain(self, first, ind, keyword):
        p = self.pad(ind)
        out = []
        cur = first
        kw = keyword
        while True:
            cond = self.expr(cur["condition"], ind)
            header = f"{p}{kw} {cond} then"
            body = self.block(cur.get("thenbody", {}), ind + 1)
            eb = cur.get("elsebody")
            if self.flat:
                # flat path handled by collecting tokens
                out.append(header)
                if body:
                    out.append(body)
                if eb is None:
                    out.append("end")
                    return " ".join(out)
                if eb.get("type") == "AstStatIf":
                    cur = eb
                    kw = "elseif"
                    continue
                # block else (possibly empty; keep to match AST/bytecode)
                out.append("else")
                if eb.get("body"):
                    out.append(self.block(eb, ind + 1))
                out.append("end")
                return " ".join(out)
            else:
                out.append(header)
                if body:
                    out.append(body)
                if eb is None:
                    out.append(f"{p}end")
                    return "\n".join(out)
                if eb.get("type") == "AstStatIf":
                    cur = eb
                    kw = "elseif"
                    continue
                out.append(f"{p}else")
                if eb.get("body"):
                    out.append(self.block(eb, ind + 1))
                out.append(f"{p}end")
                return "\n".join(out)

    # ---------- expressions ----------
    def expr(self, n, ind):
        s, _ = self._expr(n, ind)
        return s

    def prec(self, n):
        t = n.get("type")
        if t == "AstExprBinary":
            return BIN_OPS[n["op"]][1]
        if t == "AstExprUnary":
            return 7
        if t in ("AstExprIfElse", "AstExprFunction"):
            return 0
        return 9

    def _wrap(self, n, s):
        return "(" + s + ")"

    def _base(self, n, ind):
        s, prec = self._expr(n, ind)
        if n.get("type") in BASE_OK:
            return s
        return "(" + s + ")"

    def fn_params(self, fn):
        args = [self.local_name(a) for a in fn.get("args", [])]
        if fn.get("vararg"):
            args.append("...")
        return "(" + ", ".join(args) + ")"

    def _expr(self, n, ind):
        t = n.get("type")

        if t == "AstExprLocal":
            return self.local_name(n["local"], ref=True), 9
        if t == "AstExprGlobal":
            return n["global"], 9
        if t == "AstExprConstantNil":
            return "nil", 9
        if t == "AstExprConstantBool":
            return ("true" if n["value"] else "false"), 9
        if t == "AstExprConstantNumber":
            s = self.slice(n)
            if s is None:
                s = repr(n["value"]).replace("e+", "e")
            return s, 9
        if t == "AstExprConstantString":
            s = self.slice(n)
            if s is None:
                v = str(n.get("value", "")).replace("\\", "\\\\").replace('"', '\\"')
                s = '"' + v + '"'
            return s, 9
        if t == "AstExprVarargs":
            return "...", 9
        if t == "AstExprGroup":
            inner = self.expr(n["expr"], ind)
            return "(" + inner + ")", 9
        if t == "AstExprUnary":
            op = n["op"]
            child = n["expr"]
            cs, cp = self._expr(child, ind)
            ct = child.get("type")
            need = cp < 7
            if ct == "AstExprUnary":
                # avoid "--" comment, and parenthesize mixed unary operators
                if not (op == "Not" and child.get("op") == "Not"):
                    need = True
            if need:
                cs = "(" + cs + ")"
            sym = UNARY_OPS[op]
            return sym + cs, 7
        if t == "AstExprBinary":
            opname, p, right_assoc = BIN_OPS[n["op"]]
            left, right = n["left"], n["right"]
            ls, lp = self._expr(left, ind)
            rs, rp = self._expr(right, ind)
            if lp < p or (lp == p and (right_assoc is True or right_assoc is None)):
                ls = "(" + ls + ")"
            if rp < p or (rp == p and right_assoc is not True):
                rs = "(" + rs + ")"
            return f"{ls} {opname} {rs}", p
        if t == "AstExprIndexName":
            base = self._base(n["expr"], ind)
            op = n.get("op", ".")
            return base + op + n["index"], 9
        if t == "AstExprIndexExpr":
            base = self._base(n["expr"], ind)
            idx = self.expr(n["index"], ind)
            # parenthesize a low-precedence index expression just in case
            if self.prec(n["index"]) == 0:
                idx = "(" + idx + ")"
            return base + "[" + idx + "]", 9
        if t == "AstExprCall":
            func = n["func"]
            fs, _ = self._expr(func, ind)
            if func.get("type") not in BASE_OK:
                fs = "(" + fs + ")"
            args = ", ".join(self.expr(a, ind) for a in n.get("args", []))
            return fs + "(" + args + ")", 9
        if t == "AstExprTable":
            items = []
            for it in n.get("items", []):
                kind = it.get("kind")
                val = self.expr(it["value"], ind)
                if kind == "record":
                    key = it["key"]["value"]
                    if IDENT_RE.match(key):
                        items.append(f"{key} = {val}")
                    else:
                        ks = self.slice(it["key"])
                        items.append(f"[{ks}] = {val}")
                elif kind == "general":
                    key = it["key"]
                    kt = key.get("type")
                    if kt in ("AstExprConstantNumber", "AstExprConstantString"):
                        ks = self.slice(key)
                        if ks is None:
                            ks = self.expr(key, ind)
                    else:
                        ks = self._base(key, ind)
                    items.append(f"[{ks}] = {val}")
                else:
                    items.append(val)
            if not items:
                return "{}", 9
            return "{ " + ", ".join(items) + " }", 9
        if t == "AstExprFunction":
            header = "function" + self.fn_params(n)
            body = self.block(n.get("body", {}), ind + 1)
            if self.flat:
                return " ".join(x for x in (header, body, "end") if x), 0
            out = [header]
            if body:
                out.append(body)
            out.append(self.pad(ind) + "end")
            return "\n".join(out), 0
        if t == "AstExprIfElse":
            return self._ifelse(n, ind), 0

        raise ValueError(f"unsupported expression {t}")

    def _if_branch(self, n, ind):
        """trueExpr of an if-expression: wrap nested if-expressions."""
        if n.get("type") == "AstExprIfElse":
            return "(" + self.expr(n, ind) + ")"
        return self.expr(n, ind)

    def _if_cond(self, n, ind):
        if n.get("type") in ("AstExprIfElse", "AstExprFunction"):
            return "(" + self.expr(n, ind) + ")"
        return self.expr(n, ind)

    def _ifelse(self, n, ind):
        s = "if " + self._if_cond(n["condition"], ind) + " then " + self._if_branch(n["trueExpr"], ind)
        cur = n
        while cur["falseExpr"].get("type") == "AstExprIfElse":
            nxt = cur["falseExpr"]
            s += " elseif " + self._if_cond(nxt["condition"], ind) + " then " + self._if_branch(nxt["trueExpr"], ind)
            cur = nxt
        s += " else " + self.expr(cur["falseExpr"], ind)
        return s


def extract_hints(node, src, starts, limit_strings=4, limit_apis=3):
    strings = []
    apis = []
    api_counts = {}
    seen_s = set()
    seen_a = set()

    def walk(n):
        if isinstance(n, dict):
            t = n.get("type")
            if t == "AstExprConstantString":
                v = n.get("value")
                if (isinstance(v, str) and 3 <= len(v) <= 42 and all(32 <= ord(c) < 127 for c in v)
                        and not re.match(r"^[%\d\s.,:;!?=\-_/\\]+$", v)):
                    if v not in seen_s:
                        seen_s.add(v)
                        strings.append(v)
            elif t == "AstExprIndexName":
                idx = n.get("index")
                if isinstance(idx, str) and 5 <= len(idx) <= 28 and re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", idx):
                    if idx not in seen_a:
                        seen_a.add(idx)
                        apis.append(idx)
                    api_counts[idx] = api_counts.get(idx, 0) + 1
            for k, v in n.items():
                if k in ("location",):
                    continue
                walk(v)
        elif isinstance(n, list):
            for x in n:
                walk(x)

    walk(node)
    # Prefer strings; cap lengths
    parts = []
    for v in strings[:limit_strings]:
        parts.append('"' + (v[:36] + "..." if len(v) > 39 else v) + '"')
    apis_sorted = sorted(apis, key=lambda x: (-api_counts.get(x, 0), x))
    for v in apis_sorted[:limit_apis]:
        parts.append(v)
    text = ", ".join(parts)
    if len(text) > 130:
        text = text[:127] + "..."
    return text


def build_hints_for_value(node, src, starts):
    return extract_hints(node, src, starts)


def strip_ws(s):
    return re.sub(r"\s+", " ", s).strip()


# ------------------------- bytecode verification -------------------------
def compile_binary(code):
    """Compile Luau source string; return (ok, bytes_or_err)."""
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as f:
        f.write(code)
        path = f.name
    try:
        r = subprocess.run(
            [str(LUAU_COMPILE), "--binary", "-g0", "-O0", path],
            capture_output=True, timeout=60,
        )
        return (r.returncode == 0, r.stdout if r.returncode == 0 else r.stderr.decode("utf-8", "replace"))
    finally:
        try:
            os.unlink(path)
        except OSError:
            pass


def verify_entry(job):
    key, orig_src, clean_flat = job
    ok1, a = compile_binary("return " + orig_src)
    if not ok1:
        return (key, "orig_compile_fail", a[:300])
    ok2, b = compile_binary("return " + clean_flat)
    if not ok2:
        return (key, "clean_compile_fail", b[:300])
    if a == b:
        return (key, "ok", len(a))
    return (key, "mismatch", (len(a), len(b)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--verify", action="store_true", help="compile-compare every entry")
    ap.add_argument("--verify-sample", type=int, default=0, help="verify first N entries only")
    ap.add_argument("--out", default=str(OUT_PATH))
    args = ap.parse_args()

    src = SRC_PATH.read_text(encoding="utf-8")
    starts = line_starts(src)
    raw_ast = AST_PATH.read_bytes().decode("utf-8", "replace")
    ast = json.loads(raw_ast)
    root_call = ast["root"]["body"][0]["list"][0]
    table_ast = root_call["func"]["expr"]["args"][0]
    items = table_ast["items"]

    entries = []   # dicts with key, key_kind, value, orig_src, category, proto flag
    for it in items:
        kind = it["kind"]
        if kind == "record":
            key_kind = "str"
            key_val = it["key"]["value"]
            key_repr = f'["{key_val}"]'
            key_id = key_val
        elif kind == "general":
            k = it["key"]
            if k["type"] == "AstExprConstantNumber":
                key_kind = "num"
                key_val = k["value"]
                key_repr = f"[{int(key_val)}]"
                key_id = str(int(key_val))
            elif k["type"] == "AstExprConstantString":
                key_kind = "str"
                key_val = k["value"]
                key_repr = f'["{key_val}"]'
                key_id = key_val
            else:
                raise ValueError("unexpected table key kind " + k["type"])
        else:
            raise ValueError("unexpected table item kind " + kind)

        val = it["value"]
        sp = span_from_loc(val.get("location"), starts, src)
        orig_src = src[sp[0]:sp[1]] if sp else ""
        proto = is_proto_builder(val)
        if val["type"] == "AstExprFunction":
            category = "proto" if proto else ("vm_numeric" if key_kind == "num" else "named_function")
        else:
            category = "numeric_value" if key_kind == "num" else "named_value"
        entries.append({
            "key_kind": key_kind, "key_val": key_val, "key_repr": key_repr,
            "key_id": key_id, "value": val, "orig_src": orig_src,
            "category": category, "proto": proto, "index": len(entries),
        })

    missing_log = []
    output_blocks = {}  # category -> list of (sortidx, text)
    verify_jobs = []
    stats = {
        "total": len(entries),
        "proto": 0, "vm_numeric": 0, "named_function": 0,
        "numeric_value": 0, "named_value": 0,
    }
    rename_defs = 0

    for idx, e in enumerate(entries):
        val = e["value"]
        renamer = Renamer(val, src, starts)
        rename_defs += renamer.total_defs
        pr = Printer(src, starts, renamer.names, flat=False, missing_log=missing_log)
        clean_expr = pr.expr(val, 0)
        pr_flat = Printer(src, starts, renamer.names, flat=True, missing_log=missing_log)
        clean_flat = pr_flat.expr(val, 0)

        # sanity: flat must be a single line
        if "\n" in clean_flat:
            raise RuntimeError(f"flat output contains newline for {e['key_repr']}")

        hints = build_hints_for_value(val, src, starts)
        e["hints"] = hints
        e["size"] = len(e["orig_src"])
        size = e["size"]
        cat = e["category"]
        stats[cat] += 1

        if cat == "proto":
            label = f"-- {e['key_repr']} proto builder - {size} B"
        elif cat == "vm_numeric":
            label = f"-- {e['key_repr']} VM handler - {size} B"
        elif cat == "named_function":
            label = f"-- {e['key_repr']} helper function - {size} B"
        elif cat == "numeric_value":
            label = f"-- {e['key_repr']} = {strip_ws(e['orig_src'])[:90]}"
        else:
            label = f"-- {e['key_repr']} = {strip_ws(e['orig_src'])[:90]}"
        if cat in ("proto", "vm_numeric", "named_function") and hints:
            label += " - hints: " + hints

        text = label + "\n" + f"stage3{e['key_repr']} = {clean_expr}"
        output_blocks.setdefault(cat, []).append((idx, text))

        verify_jobs.append((e["key_repr"], e["orig_src"], clean_flat))

    # ---- assemble clean_candidate.lua ----
    header_lines = [
        "--!nocheck",
        "-- ============================================================================",
        "-- Cleaned stage-3 core (Luau) - generated by agents/cleaner.py",
        "-- Source: work/dumps/stage_3_plain.lua (1,434,676 bytes, single line)",
        "--",
        f"-- Entries: {stats['total']} total = {stats['proto']} proto builders + "
        f"{stats['vm_numeric']} numeric VM handlers + {stats['named_function']} named functions",
        f"--          + {stats['numeric_value']} numeric values + {stats['named_value']} named values.",
        "-- Naming: builder_argN / wrapper_argN = factory params; upvalues = upvalue table;",
        "--         up_N = captured upvalue from upvalues[N]; argN = function parameter;",
        "--         fnN = local function; vN = other local/loop variable.",
        "-- Each generated name is unique inside its top-level entry (no shadowing).",
        "-- Function bodies are printed from the exact AST: only names/whitespace change;",
        "-- empty else/then branches are kept so compiled bytecode stays identical.",
        "-- ============================================================================",
        "",
        "local stage3 = {}",
        "",
    ]

    sections = [
        ("numeric_value", "-- ===== Load-time values and builtins ====="),
        ("named_value", "-- ===== Load-time named values ====="),
        ("proto", "-- ===== Proto builders (original script functions) ====="),
        ("vm_numeric", "-- ===== Numeric VM handlers ====="),
        ("named_function", "-- ===== Named VM dispatchers and helpers ====="),
    ]
    body_parts = []
    for cat, title in sections:
        lst = output_blocks.get(cat, [])
        if not lst:
            continue
        body_parts.append(title)
        body_parts.append("")
        for _idx, text in lst:
            body_parts.append(text)
            body_parts.append("")
    body_parts.append("-- ===== Entry point =====")
    body_parts.append("return setmetatable(stage3, {}):jj(...)")
    body_parts.append("")

    out_text = "\n".join(header_lines + body_parts)
    Path(args.out).write_text(out_text, encoding="utf-8")
    # Map assignment lines for the index (candidate line numbers are 1-based)
    key_line = {}
    for lineno, line in enumerate(out_text.split("\n"), 1):
        m = re.match(r"^stage3(\[[^\]]+\]) = ", line)
        if m:
            key_line[m.group(1)] = lineno
    idx_lines = ["index\tkey\tcategory\torig_bytes\tcandidate_line\thints"]
    for e in entries:
        idx_lines.append("\t".join([
            str(e["index"]), e["key_repr"], e["category"], str(e["size"]),
            str(key_line.get(e["key_repr"], "")), e.get("hints", "").replace("\t", " "),
        ]))
    INDEX_OUT.write_text("\n".join(idx_lines) + "\n", encoding="utf-8")
    print(f"wrote {args.out}: {len(out_text)} bytes, {out_text.count(chr(10))} lines")
    print(f"wrote {INDEX_OUT}: {len(entries)} entries indexed")
    print(f"stats: {stats}; local definitions renamed: {rename_defs}; missing name refs: {len(missing_log)}")
    if missing_log:
        print("missing locations (first 10):", missing_log[:10])

    # quick parse check of candidate (only if out is final candidate; parse of
    # clean_candidate.lua is run by caller too)
    if args.verify or args.verify_sample:
        jobs = verify_jobs if not args.verify_sample else verify_jobs[:args.verify_sample]
        results = []
        workers = min(8, os.cpu_count() or 4)
        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as ex:
            for res in ex.map(verify_entry, jobs):
                results.append(res)
        ok = sum(1 for r in results if r[1] == "ok")
        bad = [r for r in results if r[1] != "ok"]
        lines = [f"verified {len(results)} entries: {ok} byte-identical, {len(bad)} not ok"]
        for r in bad[:80]:
            lines.append(f"  {r[0]}: {r[1]} {r[2]}")
        report = "\n".join(lines) + "\n"
        VERIFY_OUT.write_text(report, encoding="utf-8")
        print(report, end="")
        if bad:
            sys.exit(1)


if __name__ == "__main__":
    main()
