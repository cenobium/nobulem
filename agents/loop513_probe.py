#!/usr/bin/env python3
"""loop513_probe.py - targeted sandbox tracer for stage-3 VM closure entryPC=513
(and optionally the 197-deep helper closure entryPC=1).

Builds on agents/devirt_tools.py's sandbox harness (inert Roblox/executor stubs,
no fs/net, loop guards) and adds:
  * higher per-closure event caps for pid 513
  * register snapshots (o[1..47]) at each executed VM instruction of pid 513
  * optional buffer-call logging for the 164,273-byte state buffer

Commands:
  trace [--limit N] [--timeout S] [--pid 513] [--rlog-cap N] [--evcap N] [--out PREFIX]
  summary <prefix>.json
"""
import argparse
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
LUAU = os.path.join(ROOT, "tools", "luau", "luau")
VM_PROBE = os.path.join(HERE, "vm_probe.py")
DEVirt = os.path.join(HERE, "devirt_tools.py")
STAGE3 = os.path.join(ROOT, "work", "dumps", "stage_3_plain.lua")
STAGE3_ARG = os.path.join(ROOT, "work", "dumps", "dump_chunk3_arg1.bin")


def load_mod(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def run_trace(limit=40000, timeout=120, target_pid=513, rlog_cap=6000, evcap=60000,
              wrap_buf=False):
    vp = load_mod("vm_probe", VM_PROBE)
    src, entries = vp.load_stage3()
    anchors = [
        ("if A==161 then P,C,W,yk=B,Q,G,A;while true do local ck=H[P];", "161", "ck"),
        ("if yk==42 then while true do local A,B=H[P];", "42", "A"),
        ("if yk==74 then while true do local A=p[P];", "74", "A"),
        ("if yk==77 then while true do local A=g[P];", "77", "A"),
    ]
    for nd, var, opv in anchors:
        if src.count(nd) != 1:
            raise RuntimeError("anchor not found once: " + nd[:60])
        ins = nd + "_VMLOG(" + var + ",P," + opv + ",F[P],g[P],p[P]);_RLOG(" + var + "," + opv + ",P,o,C,F[P],g[P],p[P],H[P]);"
        src = src.replace(nd, ins)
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
    # optional wrapping of buffer functions in T
    if wrap_buf:
        anchor = "_log(\"wrappedFns=\" .. tostring(nWrapped))"
        inject_wrap = '''  if _WRAP_BUF then
    for _, bk in ipairs({22, 30, 69, 95, 108, 125, 126, 83, 42, 5, 0}) do
      local bv = __T[bk]
      if type(bv) == "function" then
        __T[bk] = function(...)
          local pid = (_STACK and _STACK[#_STACK]) or -1
          if pid == _RLOG_PID then
            local p = table.pack(...)
            local parts = {}
            for i = 1, math.min(p.n, 5) do
              local v = p[i]
              local t = type(v)
              if t == "buffer" then parts[#parts+1] = "buf(" .. buffer.len(v) .. ")"
              elseif t == "number" then parts[#parts+1] = tostring(v)
              elseif t == "string" then parts[#parts+1] = "s:" .. string.sub(v, 1, 16)
              else parts[#parts+1] = t end
            end
            local st = _BST; st.n = st.n + 1
            if st.n <= _BUF_CAP then
              _REV[#_REV+1] = "B\\t" .. tostring(pid) .. "\\t" .. tostring(bk) .. "\\t" .. table.concat(parts, ",") .. "\\t" .. tostring(st.n)
            end
          end
          return bv(...)
        end
      end
    end
  end
'''
        h = h.replace(anchor, inject_wrap + anchor, 1)
    h = h.replace("if k == 12072 and not _savedBoot then _savedBoot = a end",
                  "if k == 12072 and not _savedBoot then _savedBoot = a; _hookWrappers(a) end")
    inject = r'''
local _VMLOG
local _EV = {}
local _REV = {}
local _BST = {n=0}
local _EVCAP = __EVCAP__
local _RLOG_PID = __RLOG_PID__
local _RLOG_CAP = __RLOG_CAP__
local _BUF_CAP = __BUF_CAP__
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
local _RST = {}
_VMLOG = function(var, P, ck, fv, gv, pv)
  local pid = (_STACK and _STACK[#_STACK]) or -1
  local st = _ST[pid]
  if not st then st = {n=0}; _ST[pid] = st end
  st.n = st.n + 1
  if #_EV < _EVCAP and not (pid ~= _RLOG_PID and st.n > 4000) then
    _EV[#_EV+1] = "I\t"..pid.."\t"..P.."\t"..ck.."\t"..tostring(fv).."\t"..tostring(gv).."\t"..tostring(pv).."\t"..tostring(var)
  end
end
_RLOG = function(tag, op, P, regs, key, fval, gval, pval, hval)
  local pid = (_STACK and _STACK[#_STACK]) or -1
  if pid ~= _RLOG_PID then return end
  local st = _RST[pid]
  if not st then st = {n=0}; _RST[pid] = st end
  st.n = st.n + 1
  if st.n > _RLOG_CAP then return end
  local parts = {}
  for i = 1, 47 do
    local v = regs[i]; local t = type(v)
    if t == "string" then
      parts[i] = "s:" .. string.gsub(string.sub(v, 1, 48), "[\t\n\r;]", " ")
    elseif t == "number" then parts[i] = "n:" .. tostring(v)
    elseif t == "boolean" then parts[i] = "b:" .. tostring(v)
    elseif t == "table" then parts[i] = "t:" .. tostring(v) .. "#" .. tostring(#v)
    elseif t == "function" then parts[i] = "f:" .. tostring(v)
    else parts[i] = t end
  end
  _REV[#_REV+1] = "R\t"..pid.."\t"..tag.."\t"..tostring(P).."\t"..tostring(op).."\t"..tostring(key).."\t"..tostring(fval).."\t"..tostring(gval).."\t"..tostring(pval).."\t"..tostring(hval).."\t"..table.concat(parts, ";")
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
        if pid == _RLOG_PID and #_REV < 60000 then
          _REV[#_REV+1] = "C\t"..pid.."\t"..wm.wid.."\t"..string.sub(tostring(key),1,40).."\t"..string.gsub(_valstr(r), "[\t\n\r;]", " ")
        end
      end
      return r
    end)
  end
end
'''
    inject = inject.replace("__EVCAP__", str(evcap)).replace("__RLOG_PID__", str(target_pid))
    inject = inject.replace("__RLOG_CAP__", str(rlog_cap)).replace("__BUF_CAP__", str(rlog_cap))
    h = h.replace("local function CHUNK(...)", inject + "\nlocal function CHUNK(...)", 1)
    h = h.replace("__HEX__", bufhex).replace("__TABLE_BODY__", body)
    h = h.replace("__WRAPFN__", "true").replace("__DOCALL__", "true")
    h = h.replace("local _doCall = true", "local _doCall = true\nlocal _WRAP_BUF = " + ("true" if wrap_buf else "false"))
    extra = r'''
print("EV_BEGIN")
for i, s in ipairs(_EV) do print("EV\t"..s) end
print("EV_END")
print("REV_BEGIN")
for i, s in ipairs(_REV) do print("REV\t"..s) end
print("REV_END")
for pid, st in pairs(_ST) do print("ST\t"..tostring(pid).."\t"..tostring(st.n)) end
print("CALLS_BEGIN")
for n, rec in ipairs(_CALLS) do
  print("CALLMETA\t"..n.."\t"..tostring(rec.entry).."\t"..tostring(rec.nregs).."\t"..tostring(rec.var).."\t"..tostring(rec.lens[6]).."\t"..tostring(rec.lens[13]).."\t"..tostring(rec.lens[14]).."\t"..tostring(rec.lens[17]))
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
    # parse
    events = []
    revents = []
    stats = []
    calls = []
    loop_limit = None
    entry_line = None
    for ln in out.splitlines():
        if ln.startswith("EV\t"):
            p = ln.split("\t")[1:]
            if p[0] == "I" and len(p) >= 8:
                events.append(["I", p[1], int(p[2]), int(p[3]), p[4], p[5], p[6], p[7]])
        elif ln.startswith("REV\t"):
            p = ln.split("\t")[1:]
            revents.append(p)
        elif ln.startswith("ST\t"):
            p = ln.split("\t")
            stats.append({"pid": int(p[1]), "executed": int(p[2])})
        elif ln.startswith("CALLMETA\t"):
            p = ln.split("\t")
            calls.append({"call": int(p[1]), "entry": int(p[2]), "nregs": int(p[3]), "variant": int(p[4]),
                          "lens": [int(p[5]), int(p[6]), int(p[7]), int(p[8])]})
        elif "__LOOP_LIMIT__" in ln and loop_limit is None:
            m = re.search(r"__LOOP_LIMIT__[^\n]*", ln)
            if m: loop_limit = m.group(0)[:300]
        elif ln.startswith("=== ENTRY"):
            entry_line = ln[:300]
    return {"elapsed": round(elapsed, 2), "harness_bytes": len(h), "events": events,
            "revents": revents, "stats": stats, "calls": calls,
            "loop_limit": loop_limit, "entry_line": entry_line, "raw_tail": out[-1500:]}


def cmd_trace(args):
    tr = run_trace(limit=args.limit, timeout=args.timeout, target_pid=args.pid,
                   rlog_cap=args.rlog_cap, evcap=args.evcap, wrap_buf=args.wrap_buf)
    out = args.out
    with open(out + ".json", "w", encoding="utf-8") as f:
        json.dump(tr, f, separators=(",", ":"))
    print("wrote", out + ".json", "events", len(tr["events"]), "revents", len(tr["revents"]),
          "elapsed", tr["elapsed"], "loop_limit", tr["loop_limit"])
    for st in tr["stats"]:
        print("ST", st)


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    t = sub.add_parser("trace")
    t.add_argument("--limit", type=int, default=40000)
    t.add_argument("--timeout", type=int, default=120)
    t.add_argument("--pid", type=int, default=513)
    t.add_argument("--rlog-cap", type=int, default=6000)
    t.add_argument("--evcap", type=int, default=60000)
    t.add_argument("--wrap-buf", action="store_true")
    t.add_argument("--out", default=os.path.join(HERE, "loop513_trace"))
    t.set_defaults(func=cmd_trace)
    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
