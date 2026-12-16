#!/usr/bin/env python3
"""vm_probe.py - stage 3 Luraph VM analysis helper (VM Analyst output).

Subcommands:
  catalog   Build a JSON catalog of the stage 3 table (entries, VM handlers, proto builders).
  show KEY  Print the source text of one table entry (numeric key or named key).
  trace     Run stage 3 in a sandboxed Luau process (stubbed Roblox globals, no fs/net),
            log numeric proto-table calls, returned-closure calls, and loop-limit failures.
  bootdump  Capture the 17 arguments of the first [12072] VM-closure instantiation
            (the decoded main-chunk bytecode arrays) into a JSON file.

Safety: generated Luau harness uses only the Luau CLI standard library with Roblox/executor
globals replaced by inert stubs. No filesystem, network, or fetched content is touched by
the harness. The stage 3 source and dump_chunk3_arg1.bin are read from work/dumps/.
"""
import argparse
import collections
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DUMPS = os.path.join(ROOT, "work", "dumps")
AST_DIR = os.path.join(ROOT, "work", "ast")
STAGE3 = os.path.join(DUMPS, "stage_3_plain.lua")
STAGE3_AST = os.path.join(AST_DIR, "stage_3_plain.json")
STAGE3_ARG = os.path.join(DUMPS, "dump_chunk3_arg1.bin")
VMDUMP = os.path.join(DUMPS, "vm_450d986ceeb9678f3455_32.lua")
LUAU = os.path.join(ROOT, "tools", "luau", "luau")


def load_stage3():
    src = open(STAGE3, "r", encoding="utf-8", errors="replace").read()
    ast = json.loads(open(STAGE3_AST, "rb").read().decode("utf-8", "replace"))
    tbl = ast["root"]["body"][0]["list"][0]["func"]["expr"]["args"][0]
    entries = {}
    for order, it in enumerate(tbl["items"]):
        v = it["value"]
        if it["kind"] == "record":
            key = it["key"]["value"]
        elif it["kind"] == "general" and it["key"]["type"] == "AstExprConstantNumber":
            key = int(it["key"]["value"])
        else:
            key = "<general:%s>" % it["key"].get("type")
        a, b = v["location"].split(" - ")
        start = int(a.split(",")[1])
        end = int(b.split(",")[1])
        entries[key] = {
            "order": order,
            "node": v,
            "type": v["type"],
            "span": (start, end),
            "src": src[start:end],
        }
    return src, entries


def vm_handler_keys():
    txt = open(VMDUMP, "r", encoding="utf-8", errors="replace").read()
    return sorted(int(x) for x in re.findall(r"^\[(\d+)\]=function", txt, re.M))


def cmd_catalog(args):
    src, entries = load_stage3()
    vmkeys = vm_handler_keys()
    numeric = {k: e for k, e in entries.items() if isinstance(k, int)}
    named = {k: e for k, e in entries.items() if isinstance(k, str)}
    num_funcs = {k: e for k, e in numeric.items() if e["type"] == "AstExprFunction"}
    builders_all = {k: e for k, e in num_funcs.items() if k not in vmkeys}
    special_helpers = {k: e for k, e in builders_all.items() if len(e["node"].get("args", [])) == 18}
    builders = {k: e for k, e in builders_all.items() if k not in special_helpers}
    # shape statistics for builders: number of nested function layers
    layers = collections.Counter()
    outer_arg_counts = collections.Counter()
    outer_param_names = collections.Counter()
    for k, e in builders.items():
        layers[e["src"].count("return function")] += 1
        fnode = e["node"]
        outer_arg_counts[len(fnode.get("args", []))] += 1
        names = tuple(sorted(set(a.get("name", "") for a in fnode.get("args", []))))
        outer_param_names[names] += 1
    named_funcs = sorted(k for k, e in named.items() if e["type"] == "AstExprFunction")
    named_tables = sorted(k for k, e in named.items() if e["type"] == "AstExprTable")
    named_other = sorted(k for k, e in named.items() if e["type"] not in ("AstExprFunction", "AstExprTable"))
    out = {
        "source": {"path": "work/dumps/stage_3_plain.lua", "bytes": len(src),
                   "lines": src.count("\n") + 1},
        "table_items_total": len(entries),
        "numeric_items": len(numeric),
        "numeric_functions_total": len(num_funcs),
        "vm_handler_functions": {
            "count": len(vmkeys),
            "keys": vmkeys,
            "bytes": sum(len(entries[k]["src"]) for k in vmkeys),
            "source_file": "work/dumps/vm_450d986ceeb9678f3455_32.lua",
        },
        "proto_builders": {
            "count": len(builders),
            "bytes_total": sum(len(e["src"]) for e in builders.values()),
            "nested_return_function_counts": dict(layers),
            "outer_arg_counts": dict(outer_arg_counts),
            "outer_param_name_sets": {"|".join(k): v for k, v in outer_param_names.items()},
            "special_non_vm_helpers": {
                str(k): {"bytes": len(entries[k]["src"]), "outer_args": len(entries[k]["node"].get("args", []))}
                for k in special_helpers
            },
            "small_key_builders_le_127": sorted(k for k in builders if k <= 127),
            "largest": [
                {"key": k, "bytes": len(e["src"])}
                for k, e in sorted(builders.items(), key=lambda kv: -len(kv[1]["src"]))[:15]
            ],
        },
        "numeric_non_functions": {
            "count": sum(1 for e in numeric.values() if e["type"] != "AstExprFunction"),
            "by_type": dict(collections.Counter(e["type"] for e in numeric.values() if e["type"] != "AstExprFunction")),
        },
        "named_entries": {
            "count": len(named),
            "functions": named_funcs,
            "tables": named_tables,
            "other": named_other,
            "sizes": {k: len(named[k]["src"]) for k in sorted(named)},
        },
        "named_function_sizes_desc": [
            {"name": k, "bytes": len(named[k]["src"])}
            for k in sorted(named_funcs, key=lambda k: -len(named[k]["src"]))
        ],
        "stage3_tail": src[-80:],
    }
    text = json.dumps(out, indent=1)
    if args.out:
        open(args.out, "w", encoding="utf-8").write(text + "\n")
        print("wrote", args.out)
    else:
        print(text)


def cmd_show(args):
    src, entries = load_stage3()
    key = args.key
    if key not in entries:
        try:
            key = int(key)
        except ValueError:
            pass
    if key not in entries:
        print("no such key", file=sys.stderr)
        return 1
    print(entries[key]["src"])
    return 0


def instrument_loops(src, entries, limit, special_vm_key=12072):
    """Tag every 'while true do' with a unique id + loop guard. Returns (new_src, loopmap)."""
    spans = {k: e["span"] for k, e in entries.items() if isinstance(k, int)}
    orig = src
    matches = [m.start() for m in re.finditer(r"while true do", orig)]
    loopmap = {}
    out = []
    last = 0
    for i, pos in enumerate(matches, 1):
        owner = None
        for k, (a, b) in spans.items():
            if a <= pos < b:
                owner = k
                break
        ctx = orig[max(0, pos - 100):pos + 160].replace("\n", " ")
        loopmap[i] = {"entry": owner, "context": ctx}
        out.append(orig[last:pos])
        if owner == special_vm_key:
            out.append(
                'while true do _LOOPN=(_LOOPN or 0)+1; if _LOOPN>%d then '
                'error("__LOOP_LIMIT__ id=%d stack="..tostring(_STACK and _STACK[#_STACK])..'
                '" B="..tostring(B).." pc="..tostring(P).." Hpc="..tostring(H and H[P])..'
                '" ppc="..tostring(p and p[P]).." gpc="..tostring(g and g[P])..'
                '" Fpc="..tostring(F and F[P])) end; ' % (limit, i)
            )
        else:
            out.append(
                'while true do _LOOPN=(_LOOPN or 0)+1; if _LOOPN>%d then '
                'error("__LOOP_LIMIT__ id=%d stack="..tostring(_STACK and _STACK[#_STACK])) end; '
                % (limit, i)
            )
        last = pos + len("while true do")
    out.append(orig[last:])
    return "".join(out), loopmap


STUB_HEADER = r'''
-- ===== sandbox harness (generated by agents/vm_probe.py) =====
local _LOG = {}
local _LOGMAX = 6000
local _LOGIMMAX = 2000
local _immediate = 0
local function _log(s)
  if #_LOG < _LOGMAX then _LOG[#_LOG+1] = s end
  if _immediate < _LOGIMMAX then _immediate += 1; print("L " .. s) end
end
local HEX = "__HEX__"
local _bufLen = #HEX // 2
local b = buffer.create(_bufLen)
for i = 1, _bufLen do
  buffer.writeu8(b, i - 1, tonumber(string.sub(HEX, i * 2 - 1, i * 2), 16))
end
-- Value-type stubs (inert tables/functions; no I/O)
local function mkvec(...) return {...} end
local _E = getfenv()
local _origMT = getmetatable(_E)
local _origIndex = _origMT and _origMT.__index
local _missingGuard = false
setmetatable(_E, {__index = function(t, k)
  local v = _origIndex and _origIndex[k]
  if v == nil and not _missingGuard then
    _missingGuard = true
    if #_LOG < _LOGMAX then _LOG[#_LOG+1] = "GLOBAL_NIL " .. k end
    _missingGuard = false
  end
  return v
end})
local function mkSignal()
  return {Connect = function() return {Disconnect = function() end, Connected = true} end,
          Once = function() return {Disconnect = function() end, Connected = true} end,
          Wait = function() return nil end, Fire = function() end}
end
Vector3 = {new = mkvec, zero = mkvec(0,0,0), one = mkvec(1,1,1), xAxis = mkvec(1,0,0), yAxis = mkvec(0,1,0), zAxis = mkvec(0,0,1)}
Vector2 = {new = mkvec, zero = mkvec(0,0), one = mkvec(1,1)}
Color3 = {new = mkvec, fromRGB = mkvec, fromHSV = mkvec, fromHex = mkvec, white = mkvec(1,1,1), black = mkvec(0,0,0)}
Rect = {new = mkvec}
UDim = {new = mkvec}
UDim2 = {new = mkvec, fromScale = mkvec, fromOffset = mkvec}
vector = {create = mkvec}
CFrame = {new = mkvec, lookAt = mkvec, fromEulerAnglesXYZ = mkvec, Angles = mkvec, fromMatrix = mkvec, Identity = mkvec,
          fromEulerAnglesYXZ = mkvec, fromOrientation = mkvec, fromAxisAngle = mkvec}
TweenInfo = {new = mkvec}
NumberRange = {new = mkvec}
NumberSequence = {new = mkvec, new = mkvec}
ColorSequence = {new = mkvec}
ColorSequenceKeypoint = {new = mkvec}
NumberSequenceKeypoint = {new = mkvec}
Ray = {new = mkvec}
Region3 = {new = mkvec}
BrickColor = {new = function() return {Number = 1, Name = "White", Color = mkvec()} end}
Font = {new = mkvec, fromName = mkvec, fromEnum = mkvec}
PhysicalProperties = {new = mkvec}
Path2DControlPoint = {new = mkvec}
CatalogSearchParams = {new = mkvec}
RaycastParams = {new = function() return {FilterDescendantsInstances = {}, FilterType = 0, IgnoreWater = false} end}
OverlapParams = {new = function() return {FilterDescendantsInstances = {}, FilterType = 0} end}
Random = {new = function() return {NextNumber = function() return 0.5 end,
  NextInteger = function(_, a, b2) return a or 0 end, NextUnitVector = mkvec} end}
DateTime = {now = function() return {UnixTimestamp = 0, UnixTimestampMillis = 0} end}
local function mkInst(cls, name)
  local kids = {}
  local obj = {ClassName = cls or "Instance", Name = name or cls or "Instance", _children = kids, _attrs = {}}
  local methods = {}
  methods.IsA = function(self, c) return c == self.ClassName or c == "Instance" end
  methods.GetChildren = function(self) return {} end
  methods.GetDescendants = function(self) return {} end
  methods.FindFirstChild = function(self, n) for _, k in ipairs(kids) do if k.Name == n then return k end end return nil end
  methods.FindFirstChildOfClass = function(self) return nil end
  methods.FindFirstChildWhichIsA = function(self) return nil end
  methods.WaitForChild = function(self, n) return self:FindFirstChild(n) end
  methods.GetAttribute = function(self, n) return rawget(self, "_attr_" .. tostring(n)) end
  methods.SetAttribute = function(self, n, v) rawset(self, "_attr_" .. tostring(n), v) end
  methods.GetAttributes = function(self) return {} end
  methods.GetPropertyChangedSignal = function(self) return mkSignal() end
  methods.GetChangedSignal = function(self) return mkSignal() end
  methods.IsDescendantOf = function(self) return false end
  methods.Destroy = function() end
  methods.Remove = function() end
  methods.Clone = function(self) return mkInst(self.ClassName, self.Name) end
  methods.Play = function() end
  methods.Stop = function() end
  methods.Pause = function() end
  methods.Kick = function() end
  methods.BreakJoints = function() end
  methods.ClearAllChildren = function() end
  methods.GetBoundingBox = function(self) return mkvec(0,0,0), mkvec(1,1,1) end
  methods.GetExtentsSize = function(self) return mkvec(1,1,1) end
  methods.GetPivot = function(self) return CFrame.new() end
  methods.PivotTo = function() end
  methods.GetMouse = function(self) return {Hit = CFrame.new(), Target = nil, X = 0, Y = 0} end
  methods.ViewportPointToRay = function(self) return {Origin = mkvec(0,0,0), Direction = mkvec(0,0,-1)} end
  setmetatable(obj, {__index = function(_, k)
    if methods[k] then return methods[k] end
    if k == "Parent" or k == "Character" or k == "Humanoid" or k == "HumanoidRootPart" then return nil end
    rawset(obj, k, mkInst("Folder", k))
    return rawget(obj, k)
  end})
  return obj
end
Instance = {new = function(cls) return mkInst(cls) end}
local _enumCache = {}
Enum = setmetatable({}, {__index = function(_, tname)
  local t = {}
  return setmetatable(t, {__index = function(_, k)
    local id = tname .. "." .. k
    if not _enumCache[id] then _enumCache[id] = {Name = k, Value = 0, EnumType = tname} end
    return _enumCache[id]
  end})
end})
local _services = {}
local function _service(name)
  if not _services[name] then
    local svc = mkInst("Service", name)
    if name == "HttpService" then
      rawset(svc, "JSONEncode", function(_, x) return "{}" end)
      rawset(svc, "JSONDecode", function(_, s) return {} end)
      rawset(svc, "GenerateGUID", function() return "00000000-0000-0000-0000-000000000000" end)
    elseif name == "RunService" then
      rawset(svc, "Heartbeat", mkSignal())
      rawset(svc, "RenderStepped", mkSignal())
      rawset(svc, "Stepped", mkSignal())
      rawset(svc, "IsStudio", function() return false end)
    end
    _services[name] = svc
  end
  return _services[name]
end
game = setmetatable({
  GetService = function(_, name) return _service(name) end,
  GetChildren = function() return {} end,
  FindFirstChild = function(_, n) return _service(n) end,
  Players = mkInst("Players", "Players"),
  Workspace = mkInst("Workspace", "Workspace"),
}, {__index = function(_, k) if k == "GetService" then return function(s, n) return _service(n) end end
  return mkInst("Service", k) end})
workspace = mkInst("Workspace", "Workspace")
game.Workspace = workspace
task = {
  cancel = function() end, wait = function() return nil end,
  spawn = function(f, ...) return f end, defer = function(f, ...) return f end,
  delay = function(t, f, ...) return f end,
}
wait = function() return nil end
spawn = function(f) return f end
delay = function(t, f) return f end
identifyexecutor = function() return "stub" end
getgenv = function() return _E end
getrenv = function() return _E end
shared = {}
script = mkInst("LocalScript", "script")
readfile = function() return nil end
isfile = function() return false end
isfolder = function() return false end
writefile = function() end
makefolder = function() end
listfiles = function() return {} end
delfile = function() end
delfolder = function() end
getcustomasset = function(p) return p end
filtergc = function() return {} end
getgc = function() return {} end
getconnections = function() return {} end
firesignal = function() end
fireproximityprompt = function() end
firetouchinterest = function() end
fireclickdetector = function() end
checkcaller = function() return false end
getnamecallmethod = function() return nil end
setnamecallmethod = function() end
getupvalue = function() return nil end
setupvalue = function() end
getrawmetatable = function() return {} end
setrawmetatable = function() end
hookfunction = function(a, b) return a end
hookmetamethod = function() return function() end end
islclosure = function() return false end
iscclosure = function() return false end
newcclosure = function(f) return f end
setclipboard = function() end
request = function() return {Success = false} end
http_request = request
syn = {request = request}
-- ===== harness state =====
local _savedBoot = nil
local _PROTOS = nil
local _STACK = nil
local _LOOPN = 0
local _dbgcount = false
local _wrapFns = __WRAPFN__
local _doCall = __DOCALL__
local function CHUNK(...)
  local __T = {__TABLE_BODY__};
  local nWrapped = 0
  for k, v in pairs(__T) do
    if type(k) == "number" and type(v) == "function" and _wrapFns then
      __T[k] = function(...)
        local a = table.pack(...)
        if k == 12072 and not _savedBoot then _savedBoot = a end
        if k == 12072 then
          _PROTOS = _PROTOS or {}
          local function _len(x) if type(x) == "table" then return #x end return -1 end
          _PROTOS[#_PROTOS+1] = {a8 = a[8], a2 = a[2], a7 = a[7], n6 = _len(a[6]), n13 = _len(a[13]), n14 = _len(a[14]), n17 = _len(a[17])}
          _log("CALL[" .. tostring(k) .. "] nargs=" .. tostring(a.n) .. " nregs=" .. tostring(a[2]) .. " variant=" .. tostring(a[7]) .. " entryPC=" .. tostring(a[8]) .. " len6=" .. _len(a[6]) .. " len13=" .. _len(a[13]) .. " len14=" .. _len(a[14]) .. " len17=" .. _len(a[17]))
        end
        if k == 12072 and (not _dbgcount) then
          _dbgcount = true
          for i = 1, a.n do
            local x = a[i]; local ts = type(x)
            if ts == "table" then
              local cnt = 0; local sample = {}; local kk, vv = next(x)
              while kk ~= nil and cnt < 6 do cnt += 1; sample[#sample+1] = tostring(kk) .. ":" .. type(vv) .. (type(vv) == "number" and ("=" .. tostring(vv)) or (type(vv) == "string" and ("=" .. string.sub(vv, 1, 60)) or "")); kk, vv = next(x, kk) end
              _log("  arg" .. i .. " table keys6=" .. cnt .. " {" .. table.concat(sample, ", ") .. "}")
            elseif ts == "string" then _log("  arg" .. i .. " string len=" .. #x .. " " .. string.sub(x, 1, 80))
            elseif ts == "buffer" then _log("  arg" .. i .. " buffer len=" .. buffer.len(x))
            else _log("  arg" .. i .. " " .. ts .. " " .. tostring(x)) end
          end
        end
        local r = table.pack(v(...))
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
        return table.unpack(r, 1, r.n)
      end
      nWrapped += 1
    end
  end
  _log("wrappedFns=" .. tostring(nWrapped))
  return __T:jj(...)
end
local ok, res = xpcall(function() return CHUNK(b) end, function(e) return debug.traceback(tostring(e), 2) end)
print("=== BOOT", ok, type(res), tostring(res):sub(1, 200))
if ok and _doCall and type(res) == "function" then
  _log("--- calling entry ---")
  local ok2, res2 = xpcall(function() return res() end, function(e) return debug.traceback(tostring(e), 2) end)
  print("=== ENTRY", ok2, type(res2), tostring(res2):sub(1, 300))
end
if _PROTOS then
  for i, pr in ipairs(_PROTOS) do
    print(string.format("PROTO %d entryPC=%s nregs=%s variant=%s len6=%s len13=%s len14=%s len17=%s",
      i, tostring(pr.a8), tostring(pr.a2), tostring(pr.a7), tostring(pr.n6), tostring(pr.n13), tostring(pr.n14), tostring(pr.n17)))
  end
end
print("=== LOGCOUNT", #_LOG)
for i = 1, #_LOG do print("LOG " .. _LOG[i]) end
'''


def build_harness(src, entries, limit=400000, wrap_fns=True, do_call=True, instrument=True):
    if instrument:
        src_inst, loopmap = instrument_loops(src, entries, limit=limit)
    else:
        src_inst, loopmap = src, {}
    prefix = "return setmetatable({"
    suffix = "},{}):jj(...);"
    assert src_inst.startswith(prefix) and src_inst.rstrip().endswith(suffix)
    body = src_inst[len(prefix):-len(suffix)]
    bufhex = open(STAGE3_ARG, "rb").read().hex()
    harness = STUB_HEADER
    harness = harness.replace("__HEX__", bufhex)
    harness = harness.replace("__TABLE_BODY__", body)
    harness = harness.replace("__WRAPFN__", "true" if wrap_fns else "false")
    harness = harness.replace("__DOCALL__", "true" if do_call else "false")
    return harness, loopmap


def run_luau(harness, timeout):
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as f:
        f.write(harness)
        path = f.name
    try:
        proc = subprocess.run([LUAU, path], capture_output=True, text=True, timeout=timeout,
                              env={"PATH": os.environ.get("PATH", "/usr/bin:/bin")})
        out = proc.stdout + proc.stderr
        return proc.returncode, out
    except subprocess.TimeoutExpired as e:
        out = (e.stdout or "") + (e.stderr or "")
        if isinstance(out, bytes):
            out = out.decode("utf-8", "replace")
        return -9, out
    finally:
        try:
            os.unlink(path)
        except OSError:
            pass


def cmd_trace(args):
    src, entries = load_stage3()
    harness, loopmap = build_harness(src, entries, limit=args.limit, wrap_fns=True,
                                     do_call=not args.no_call, instrument=not args.no_instrument)
    rc, out = run_luau(harness, args.timeout)
    if args.loopmap_out:
        open(args.loopmap_out, "w", encoding="utf-8").write(json.dumps(loopmap, indent=1) + "\n")
    if args.raw_out:
        open(args.raw_out, "w", encoding="utf-8").write(out)
    # Print bounded summary
    lines = out.splitlines()
    for ln in lines:
        if ln.startswith("PROTO ") or ln.startswith("=== ") or ln.startswith("L CALL[") or \
           ln.startswith("L ENTER[") or ln.startswith("L LEAVE[") or ln.startswith("L GLOBAL_NIL") or \
           ln.startswith("L ---") or ln.startswith("L   arg"):
            print(ln)
    m = re.search(r"__LOOP_LIMIT__[^\n]*", out)
    if m:
        print("LOOP_LIMIT_LINE:", m.group(0)[:300])
        ids = re.findall(r"id=(\d+)", m.group(0))
        if ids and ids[0] in loopmap:
            lm = loopmap[ids[0]]
            print("LOOP_OWNER entry=%s context=%s" % (lm["entry"], lm["context"][-200:]))
    print("luau_rc=%d raw_lines=%d" % (rc, len(lines)))
    return 0


BOOTDUMP_HARNESS = r'''
local HEX = "__HEX__"
local _n = #HEX // 2
local b = buffer.create(_n)
for i = 1, _n do buffer.writeu8(b, i - 1, tonumber(string.sub(HEX, i * 2 - 1, i * 2), 16)) end
Vector3 = {new = function(...) return {...} end}
Vector2 = {new = function(...) return {...} end}
Color3 = {new = function(...) return {...} end}
Rect = {new = function(...) return {...} end}
UDim = {new = function(...) return {...} end}
UDim2 = {new = function(...) return {...} end}
vector = {create = function(...) return {...} end}
local _saved = nil
local function CHUNK(...)
  local __T = {__TABLE_BODY__};
  local orig = rawget(__T, 12072)
  __T[12072] = function(...)
    if not _saved then _saved = table.pack(...); return function() end end
    return orig(...)
  end
  return __T:jj(...)
end
local ok, res = xpcall(function() return CHUNK(b) end, function(e) return debug.traceback(tostring(e), 2) end)
print("BOOTOK", ok, type(res))
for _, idx in ipairs({6, 13, 14, 17}) do
  local x = _saved[idx]
  print("ARR" .. idx .. " " .. table.concat(x, ",", 1, #x))
end
for _, idx in ipairs({3, 10, 11, 12}) do
  local x = _saved[idx]
  local p = {}
  for k, v in pairs(x) do
    if type(v) == "table" then
      local sub = {}
      for kk, vv in pairs(v) do sub[#sub+1] = tostring(kk) .. ":" .. type(vv) .. "=" .. tostring(vv):sub(1, 60) end
      p[#p+1] = tostring(k) .. "={}" .. table.concat(sub, ",")
    else p[#p+1] = tostring(k) .. "=" .. type(v) .. ":" .. tostring(v):sub(1, 60) end
  end
  print("TBL" .. idx .. " " .. table.concat(p, " | "))
end
local s16 = _saved[16]
for k, v in pairs(s16) do
  if type(v) == "buffer" then print("S16[" .. tostring(k) .. "] buffer len=" .. buffer.len(v))
  elseif type(v) == "table" then
    local c = 0; local p = {}
    for kk, vv in pairs(v) do c += 1; if #p < 8 then p[#p+1] = tostring(kk) .. ":" .. type(vv) .. "=" .. tostring(vv):sub(1, 40) end end
    print("S16[" .. tostring(k) .. "] table n=" .. c .. " sample={" .. table.concat(p, ",") .. "}")
  else print("S16[" .. tostring(k) .. "] " .. type(v) .. " " .. tostring(v)) end
end
local T = _saved[1]
local nfn, nnum, nstr, noth = 0, 0, 0, 0
for k, v in pairs(T) do
  if type(v) == "function" then nfn += 1 elseif type(v) == "table" then noth += 1 elseif type(v) == "number" then nnum += 1 else nstr += 1 end
end
print("TSTATS", "nfn=" .. nfn, "nnum=" .. nnum, "nstr=" .. nstr, "nother=" .. noth)
'''


def cmd_bootdump(args):
    src, entries = load_stage3()
    prefix = "return setmetatable({"
    suffix = "},{}):jj(...);"
    body = src[len(prefix):-len(suffix)]
    bufhex = open(STAGE3_ARG, "rb").read().hex()
    harness = BOOTDUMP_HARNESS.replace("__HEX__", bufhex).replace("__TABLE_BODY__", body)
    rc, out = run_luau(harness, args.timeout)
    data = {"boot_ok": None, "arrays": {}, "tables": {}, "state16": {}, "t_stats": {}}
    arrs = {}
    for line in out.splitlines():
        if line.startswith("BOOTOK "):
            data["boot_ok"] = line.split(" ", 2)[1] == "true"
        elif line.startswith("TBL"):
            parts = line.split(" ", 1)
            data["tables"][parts[0][3:]] = parts[1] if len(parts) > 1 else ""
        elif line.startswith("S16"):
            data["state16"][line] = True
        elif line.startswith("TSTATS"):
            data["t_stats"]["raw"] = line
        elif re.match(r"^ARR\d+ ", line):
            m = re.match(r"^ARR(\d+) (.*)$", line)
            if m:
                arrs[int(m.group(1))] = [int(x) for x in m.group(2).split(",") if x]
    for idx, a in arrs.items():
        data["arrays"][str(idx)] = {
            "length": len(a),
            "min": min(a) if a else None,
            "max": max(a) if a else None,
            "distinct": len(set(a)),
            "top10": collections.Counter(a).most_common(10),
            "values": a,
        }
    data["raw_non_array_lines"] = [l for l in out.splitlines() if not l.startswith("ARR")][:60]
    text = json.dumps(data, indent=1)
    if args.out:
        open(args.out, "w", encoding="utf-8").write(text + "\n")
        print("wrote", args.out, "arrays:", {k: v["length"] for k, v in data["arrays"].items()})
    else:
        print(text)
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("catalog")
    p.add_argument("--out")
    p.set_defaults(func=cmd_catalog)
    p = sub.add_parser("show")
    p.add_argument("key")
    p.set_defaults(func=cmd_show)
    p = sub.add_parser("trace")
    p.add_argument("--limit", type=int, default=400000)
    p.add_argument("--timeout", type=int, default=60)
    p.add_argument("--no-call", action="store_true")
    p.add_argument("--no-instrument", action="store_true")
    p.add_argument("--raw-out")
    p.add_argument("--loopmap-out")
    p.set_defaults(func=cmd_trace)
    p = sub.add_parser("bootdump")
    p.add_argument("--timeout", type=int, default=60)
    p.add_argument("--out")
    p.set_defaults(func=cmd_bootdump)
    args = ap.parse_args()
    return args.func(args) or 0


if __name__ == "__main__":
    sys.exit(main())
