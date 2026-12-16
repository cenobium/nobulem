-- verify_harness.luau
-- Sandboxed Luau verification harness for the deobfuscation project.
--
-- Run through verify_helpers.py, which prepends:
--   local PROTO_SRC = [N[ ...Luau source returning a table... ]N]
--   local LABEL = "original" | "candidate"
-- The harness then:
--   * builds a restricted environment (no require / no file or network APIs)
--   * loads PROTO_SRC inside that environment
--   * checks table shape, builder instantiation and deterministic proto behavior
--   * prints machine-readable lines: SNAPSHOT / INSTANTIATE / TEST / CAPTURE
-- It never loads fetched/ data and never calls Roblox APIs (stubs error on use).

-- Hard block require in the CLI global environment before anything is loaded.
if type(require) == "function" then
    require = function(name)
        error("blocked by verify harness: require(" .. tostring(name) .. ")")
    end
end

local realPrint = print
local realPcall = pcall
local realTypeof = typeof or type

if type(PROTO_SRC) ~= "string" then
    realPrint("verify_harness.luau: no PROTO_SRC supplied; run via verify_helpers.py")
    return
end
local LABEL = (type(LABEL) == "string" and LABEL) or "unknown"

local captured = { print = {}, warn = {} }
local capturedCount = { print = 0, warn = 0 }
local function capture(kind, ...)
    capturedCount[kind] += 1
    if #captured[kind] < 40 then
        local parts = {}
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            local s = tostring(v)
            if #s > 200 then s = string.sub(s, 1, 200) .. "..." end
            parts[#parts + 1] = s
        end
        captured[kind][#captured[kind] + 1] = table.concat(parts, " ")
    end
end

-- Build the restricted environment -------------------------------------------------
local realEnv = getfenv()
local env = {}

local safeNames = {
    "assert", "error", "ipairs", "pairs", "next", "pcall", "xpcall", "select",
    "tonumber", "tostring", "type", "typeof", "unpack", "rawget", "rawset",
    "rawequal", "rawlen", "getmetatable", "setmetatable", "newproxy", "gcinfo",
    "string", "table", "math", "coroutine", "bit32", "buffer", "utf8",
}
for _, name in ipairs(safeNames) do
    local ok, value = realPcall(function() return realEnv[name] end)
    if ok and value ~= nil then env[name] = value end
end
env.os = { clock = os.clock, time = os.time, date = os.date, difftime = os.difftime }
env.print = function(...) capture("print", ...) end
env.warn = function(...) capture("warn", ...) end
env.getfenv = function(f)
    if type(f) == "function" then
        local ok, e = realPcall(getfenv, f)
        if ok and e == env then return env end
    end
    return env
end
env.setfenv = function(f, t)
    if type(f) == "function" then realPcall(setfenv, f, t) end
    return f
end

local function stubNew(name)
    return {
        new = function(...)
            return { __stub = name, args = table.pack(...) }
        end,
    }
end
env.Vector3 = stubNew("Vector3")
env.Vector2 = stubNew("Vector2")
env.Color3 = stubNew("Color3")
env.UDim = stubNew("UDim")
env.UDim2 = stubNew("UDim2")
env.Rect = stubNew("Rect")
env.CFrame = stubNew("CFrame")
env.vector = stubNew("vector")

env.Enum = setmetatable({}, {
    __index = function(t, k)
        local group = setmetatable({}, {
            __index = function(tt, kk)
                local item = { Name = tostring(kk), Value = 0, EnumType = tostring(k) }
                tt[kk] = item
                return item
            end,
        })
        t[k] = group
        return group
    end,
})

local function blocked(name)
    return function(...)
        error("blocked Roblox stub called: " .. name, 2)
    end
end
env.Instance = setmetatable({}, { __index = function(_, k) return blocked("Instance." .. tostring(k)) end })
env.game = setmetatable({}, { __index = function(_, k) return blocked("game." .. tostring(k)) end })
env.workspace = setmetatable({}, { __index = function(_, k) return blocked("workspace." .. tostring(k)) end })
env.task = setmetatable({}, { __index = function(_, k) return blocked("task." .. tostring(k)) end })
env.require = function(name) error("blocked: require(" .. tostring(name) .. ")") end
env.shared = {}
env._G = env

-- Load the supplied table source inside the restricted environment --------------
realPrint("HARNESS\tlabel=" .. LABEL .. "\tsrc_bytes=" .. tostring(#PROTO_SRC))

local chunk, loadErr = loadstring(PROTO_SRC)
if not chunk then
    realPrint("LOAD\tFAIL\tloadstring: " .. tostring(loadErr))
    return
end
setfenv(chunk, env)
local ok, t = realPcall(chunk)
if not ok then
    realPrint("LOAD\tFAIL\t" .. tostring(t))
    return
end
if type(t) ~= "table" then
    realPrint("LOAD\tFAIL\texpected table, got " .. type(t))
    return
end
realPrint("LOAD\tOK\ttable")

-- Table snapshot ------------------------------------------------------------------
local counts = { total = 0, numfunc = 0, numnon = 0, strkeys = 0, otherkeys = 0 }
for k, v in pairs(t) do
    counts.total += 1
    if type(k) == "number" then
        if type(v) == "function" then counts.numfunc += 1 else counts.numnon += 1 end
    elseif type(k) == "string" then
        counts.strkeys += 1
    else
        counts.otherkeys += 1
    end
end
realPrint(string.format("SNAPSHOT\ttotal=%d\tnumfunc=%d\tnumnon=%d\tstrkeys=%d\totherkeys=%d",
    counts.total, counts.numfunc, counts.numnon, counts.strkeys, counts.otherkeys))

local requiredKeys = {
    ["1013"] = "function", ["6730"] = "function", ["5557"] = "function",
    ["6283"] = "function", ["6814"] = "function", ["9465"] = "function",
    ["jj"] = "function", ["gj"] = "function", ["oj"] = "function",
    ["Hj"] = "function", ["Fj"] = "function", ["Xj"] = "function",
    ["Ej"] = "function", ["Wj"] = "function", ["Yj"] = "function",
    ["tj"] = "function", ["Tj"] = "function", ["xj"] = "function",
    ["Rj"] = "function", ["Ij"] = "function", ["Vj"] = "function",
}
local requiredOk, requiredBad = 0, {}
for k, expect in pairs(requiredKeys) do
    local key = tonumber(k)
    local actual = type(key and t[key] or t[k])
    if actual == expect then requiredOk += 1 else requiredBad[#requiredBad + 1] = k .. ":" .. actual end
end
table.sort(requiredBad)
realPrint(string.format("KEYS\trequired_ok=%d\trequired_bad=%s", requiredOk, table.concat(requiredBad, ",")))

-- In the sandbox, builtin key [89] = vector.create resolves to nil (stub has only .new).
realPrint(string.format("BUILTINS\tkey89=%s\tkey60=%s\tkey107=%s\tkey113=%s\tkey37=%s",
    type(t[89]), type(t[60]), type(t[107]), type(t[113]), type(t[37])))

-- Builder instantiation check -----------------------------------------------------
-- Proto builders have shape outer(...) -> function(upvals) -> function(...).
local instantiated, instantiateFail = 0, {}
local candidateBuilderKeys = {}
for k, v in pairs(t) do
    if type(k) == "number" and type(v) == "function" then
        candidateBuilderKeys[#candidateBuilderKeys + 1] = k
    end
end
table.sort(candidateBuilderKeys)
for _, k in ipairs(candidateBuilderKeys) do
    -- Each attempt runs in its own coroutine: some non-builder entries (VM
    -- handlers/builtins) yield or error, and pcall alone cannot contain yields.
    local co = coroutine.create(function()
        local mid = t[k]()
        if type(mid) ~= "function" then return false end
        -- Duplicate parameter names are legal in Luau and shadow earlier ones.
        -- Proto middleware commonly reads V[1] from the last parameter named V,
        -- so pass a table in every parameter slot to cover any upvalue position.
        local arity = debug.info(mid, "a")
        local args = {}
        for i = 1, arity do args[i] = {} end
        local fn = mid(table.unpack(args, 1, arity))
        return type(fn) == "function"
    end)
    local okRes, res = coroutine.resume(co)
    if okRes and coroutine.status(co) == "dead" and res == true then
        instantiated += 1
    elseif #instantiateFail < 12 then
        instantiateFail[#instantiateFail + 1] = tostring(k)
    end
end
realPrint(string.format("INSTANTIATE\tnumeric_funcs=%d\tbuilders_ok=%d\tnonbuilders_or_fail=%s",
    #candidateBuilderKeys, instantiated, table.concat(instantiateFail, ",")))

-- Proto behavior tests ------------------------------------------------------------
local passed, failed = 0, 0
local function check(cond, msg)
    if not cond then error(msg or "assertion failed", 2) end
end
local function show(v)
    local tv = type(v)
    if tv == "string" then return string.format("%q", v) end
    if tv == "table" then return "<table>" end
    return tostring(v)
end
local function test(name, fn)
    local okTest, res = realPcall(fn)
    if okTest then
        passed += 1
        realPrint("TEST\t" .. name .. "\tPASS\t" .. tostring(res))
    else
        failed += 1
        realPrint("TEST\t" .. name .. "\tFAIL\t" .. tostring(res):gsub("[\r\n]+", " "))
    end
end
local function ins(key, upvals, opts)
    opts = opts or {}
    local outer = t[key]
    check(type(outer) == "function", "missing proto " .. tostring(key))
    local mid = outer(table.unpack(opts.outerArgs or {}))
    check(type(mid) == "function", "outer did not return function for " .. tostring(key))
    -- The upvalue table goes into parameter `midPos` (default 1). Builders with
    -- duplicate parameter names (e.g. function(V,V,y)) read V from the last
    -- parameter with that name, so tests pass midPos explicitly where needed.
    local pos = opts.midPos or 1
    local args = {}
    for i = 1, pos do args[i] = nil end
    args[pos] = upvals or {}
    local fn = mid(table.unpack(args, 1, pos))
    check(type(fn) == "function", "middle did not return function for " .. tostring(key))
    return fn
end

test("5781_set_FieldOfView", function()
    local fn = ins(5781)
    local obj = { FieldOfView = 120 }
    local r = fn(obj, 70)
    check(obj.FieldOfView == 70, "FieldOfView=" .. tostring(obj.FieldOfView))
    return "r=" .. show(r) .. " FieldOfView=" .. show(obj.FieldOfView)
end)

test("14235_set_Visible", function()
    local fn = ins(14235)
    local obj = { Visible = false }
    fn(obj, true)
    check(obj.Visible == true, "Visible=" .. tostring(obj.Visible))
    return "Visible=" .. show(obj.Visible)
end)

test("10622_get_FilterType", function()
    local fn = ins(10622)
    local obj = { FilterType = "Nearest" }
    local r = fn(obj)
    check(r == "Nearest", "got " .. tostring(r))
    return "r=" .. show(r)
end)

test("11990_forward_arg", function()
    local calls = {}
    local fn = ins(11990, { [1] = function(v) calls[#calls + 1] = v end })
    fn(42)
    fn("x")
    check(#calls == 2 and calls[1] == 42 and calls[2] == "x", "calls=" .. show(calls[1]) .. "," .. show(calls[2]))
    return "calls=" .. show(calls[1]) .. "," .. show(calls[2]) .. " n=" .. #calls
end)

test("14793_get_CurrentCamera", function()
    local fn = ins(14793)
    local obj = { CurrentCamera = "camA" }
    local r = fn(obj)
    check(r == "camA", "got " .. tostring(r))
    return "r=" .. show(r)
end)

test("8070_forward_true", function()
    local got = {}
    local fn = ins(8070, { [1] = function(a, b) got[1] = a; got[2] = b; return "cb" end })
    local r = fn("x")
    check(#got == 2 and got[1] == "x" and got[2] == true, "got=" .. tostring(got[1]) .. "," .. tostring(got[2]))
    check(r == nil, "expected nil return, got " .. tostring(r))
    return "args=" .. show(got[1]) .. "," .. show(got[2]) .. " r=" .. show(r)
end)

test("128_clear_key", function()
    local tab = { a = 1, b = 2 }
    local fn = ins(128, { [1] = tab })
    fn("a")
    check(tab.a == nil and tab.b == 2, "a=" .. tostring(tab.a) .. " b=" .. tostring(tab.b))
    return "a=" .. show(tab.a) .. " b=" .. show(tab.b)
end)

test("14653_call_queue_method", function()
    local obj = { count = 0 }
    function obj:queue() self.count += 1 end
    local fn = ins(14653, { [1] = obj }, { midPos = 2 })
    fn()
    check(obj.count == 1, "count=" .. tostring(obj.count))
    return "count=" .. show(obj.count)
end)

test("10924_nil_slot", function()
    local state = { [4] = 4, [5] = { [4] = "value" } }
    local fn = ins(10924, { [1] = state })
    fn()
    check(state[5][4] == nil, "slot=" .. tostring(state[5][4]))
    return "slot=" .. show(state[5][4])
end)

test("7056_return_zero_args", function()
    local fn = ins(7056, { [1] = function() return "ok" end }, { midPos = 2 })
    local r = fn()
    check(r == "ok", "got " .. tostring(r))
    return "r=" .. show(r)
end)

test("8350_set_dirty", function()
    local s = { dirty = false }
    local fn = ins(8350, { [1] = s }, { midPos = 2 })
    fn()
    check(s.dirty == true, "dirty=" .. tostring(s.dirty))
    return "dirty=" .. show(s.dirty)
end)

test("4197_assign_key", function()
    local tab = {}
    local fn = ins(4197, { [1] = tab, [2] = 7 })
    fn("x")
    check(tab.x == 7, "x=" .. tostring(tab.x))
    return "x=" .. show(tab.x)
end)

test("1259_nil_key", function()
    local tab = { k = 9 }
    local fn = ins(1259, { [1] = tab }, { midPos = 4 })
    fn("k")
    check(tab.k == nil, "k=" .. tostring(tab.k))
    return "k=" .. show(tab.k)
end)

test("3152_set_mouseHeld_false", function()
    local s = { mouseHeld = true }
    local fn = ins(3152, { [1] = s })
    fn()
    check(s.mouseHeld == false, "mouseHeld=" .. tostring(s.mouseHeld))
    return "mouseHeld=" .. show(s.mouseHeld)
end)

test("7809_direct_methods", function()
    local log = {}
    local obj = {
        Enqueue = function(self, v) log[#log + 1] = "E:" .. tostring(v) end,
        CanStart = function(self, v) log[#log + 1] = "C:" .. tostring(v); return v == 5 end,
    }
    local fn = ins(7809)
    local r = fn(obj, 5)
    check(r == true and #log == 2 and log[1] == "E:5" and log[2] == "C:5",
        "r=" .. tostring(r) .. " log=" .. table.concat(log, ","))
    return "r=" .. show(r) .. " log=" .. table.concat(log, ",")
end)

test("9251_attribute_helicopter", function()
    local fn = ins(9251)
    local objTrue = { GetAttribute = function(self, k) return k == "Helicopter" end }
    local objFalse = { GetAttribute = function(self, k) return false end }
    local a, b = fn(objTrue), fn(objFalse)
    check(a == true and b == false, "a=" .. tostring(a) .. " b=" .. tostring(b))
    return "a=" .. show(a) .. " b=" .. show(b)
end)

test("10945_guard_callback", function()
    local calls = 0
    local fn = ins(10945, { [1] = { go = true }, [2] = function() calls += 1 end })
    fn("go")
    fn("stop")
    check(calls == 1, "calls=" .. tostring(calls))
    return "calls=" .. show(calls)
end)

test("946_remove_registered_objects", function()
    local removed = 0
    local o1 = { Remove = function() removed += 1 end }
    local o2 = { Remove = function() removed += 1 end }
    local state = { objects = { [1] = { o1, o2 } } }
    local fn = ins(946, { [1] = state, [2] = function(list) return list end })
    fn(1)
    check(removed == 2 and state.objects[1] == nil, "removed=" .. tostring(removed) .. " slot=" .. tostring(state.objects[1]))
    return "removed=" .. show(removed) .. " slot=" .. show(state.objects[1])
end)

test("5557_date_format", function()
    local fn = ins(5557, { [1] = { date = function(fmt) return "FMT:" .. tostring(fmt) end } }, { midPos = 2 })
    local r = fn()
    check(r == "FMT:%H:%M:%S", "got " .. tostring(r))
    return "r=" .. show(r)
end)

test("10614_rpgBusy_false", function()
    local s = { rpgBusy = true }
    local fn = ins(10614, { [1] = s }, { midPos = 2 })
    fn()
    check(s.rpgBusy == false, "rpgBusy=" .. tostring(s.rpgBusy))
    return "rpgBusy=" .. show(s.rpgBusy)
end)

test("11912_focus_apply", function()
    local obj = { focused = false, applied = 0 }
    function obj:apply() self.applied += 1 end
    local fn = ins(11912, { [1] = obj }, { midPos = 2 })
    fn()
    check(obj.focused == true and obj.applied == 1, "focused=" .. tostring(obj.focused) .. " applied=" .. tostring(obj.applied))
    return "focused=" .. show(obj.focused) .. " applied=" .. show(obj.applied)
end)

test("1013_register_model", function()
    local hideCalls, registerCalls = 0, {}
    local registry = {}
    local typeEnabled = { ["Crate Workspace"] = true, ["Collectibles Workspace"] = true }
    local fn = ins(1013, {
        [1] = { enabled = true, typeEnabled = typeEnabled },
        [2] = function(v, key) return false end,
        [3] = registry,
        [4] = function(v) hideCalls += 1 end,
        [5] = function(v, key)
            registerCalls[#registerCalls + 1] = tostring(key)
            return { typeKey = key }
        end,
    })
    local function model(parentName, grandName)
        return {
            Parent = (parentName and { Name = parentName, Parent = grandName and { Name = grandName } or nil } or nil),
            IsA = function(self, cls) return cls == "Model" end,
        }
    end
    local crate = model("PartCrate", "Collectibles Workspace")
    fn(crate)
    check(#registerCalls == 1 and registerCalls[1] == "Crate Workspace" and registry[crate] and hideCalls == 0,
        "call1 reg=" .. table.concat(registerCalls, ",") .. " hide=" .. hideCalls)
    fn(crate) -- same type key: dedup, no new register
    check(#registerCalls == 1 and hideCalls == 0, "dedup failed regN=" .. #registerCalls)
    local m2 = model("Other")
    fn(m2, "Collectibles Workspace")
    check(#registerCalls == 2 and registerCalls[2] == "Collectibles Workspace", "explicit key failed")
    fn(m2, "Collectibles Workspace") -- dedup with explicit key
    check(#registerCalls == 2 and hideCalls == 0, "explicit key dedup failed")
    typeEnabled["Collectibles Workspace"] = false
    local m3 = model("Other")
    fn(m3, "Collectibles Workspace")
    check(#registerCalls == 2, "disabled type should not register")
    typeEnabled["Collectibles Workspace"] = true
    local m4 = model("Other")
    m4.IsA = function(self, cls) return false end
    fn(m4, "Collectibles Workspace")
    check(#registerCalls == 2, "non-model should not register")
    typeEnabled["AnotherKey"] = true
    fn(m2, "AnotherKey") -- registered typeKey differs: hide old, register new
    check(hideCalls == 1 and #registerCalls == 3 and registerCalls[3] == "AnotherKey" and registry[m2].typeKey == "AnotherKey",
        "switch failed hide=" .. hideCalls .. " reg=" .. table.concat(registerCalls, ","))
    return "calls=" .. #registerCalls .. " [" .. table.concat(registerCalls, ",") .. "] hide=" .. hideCalls
end)

test("10629_wait_for_child_unpack", function()
    local knit = { name = "knit" }
    local packages = {
        WaitForChild = function(self, name, timeout)
            check(name == "Knit" and timeout == 5, "unexpected WaitForChild(" .. tostring(name) .. "," .. tostring(timeout) .. ")")
            return knit
        end,
    }
    local root = {
        WaitForChild = function(self, name, timeout)
            check(name == "Packages" and timeout == 5, "unexpected root WaitForChild(" .. tostring(name) .. "," .. tostring(timeout) .. ")")
            return packages
        end,
    }
    local selfTable = {
        [58] = table.pack,
        Ij = function(self, packed) return table.unpack(packed, 1, packed.n) end,
    }
    local fn = ins(10629, {
        [1] = function(v) return "wrapped:" .. tostring(v.name) end,
        [2] = root,
    }, { outerArgs = { selfTable } })
    local r = fn()
    check(r == "wrapped:knit", "got " .. tostring(r))
    return "r=" .. show(r)
end)

realPrint(string.format("SUMMARY\ttests_passed=%d\ttests_failed=%d\tcapture_print=%d\tcapture_warn=%d",
    passed, failed, capturedCount.print, capturedCount.warn))
for i, msg in ipairs(captured.print) do
    realPrint("CAPTURE\tprint\t" .. i .. "\t" .. msg)
end
for i, msg in ipairs(captured.warn) do
    realPrint("CAPTURE\twarn\t" .. i .. "\t" .. msg)
end
