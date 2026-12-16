# VM Analyst report - stage 3 Luraph VM

## TL;DR for the main agent
- `work/dumps/stage_3_plain.lua` (1,434,676 B, one line) is still a **complete Luraph VM chunk**, not a VM-free source dump. It is `hooked.txt` line 240 (stage 3, 692,747 chars, where the 32 handler bodies are `function() end`) with the real bodies of those 32 handlers merged in from `vm_450d986ceeb9678f3455_32.lua` (verified: 32 stub keys == 32 vm-dump keys).
- The table has 1,318 entries: 1,170 numeric and 148 named.
  - 1,077 numeric entries are functions: **1,044 proto builders** (script function bodies, obfuscated names, 625,961 B total) + **32 big VM dispatcher/instantiator functions** (the ones in `vm_450...`, 742,619 B) + **1 extra numeric helper `[9465]`** (5,001 B, 18 args, VM-like).
  - 93 numeric entries are non-functions: builtin references (`buffer.*`, `bit32.*`, `table.*`, `string.*`, `coroutine.*`, `pcall`, `type`, `typeof`, ...), numeric constants, `Vector3.new` (11069), `Vector2.new` (11222), etc. Numeric keys are **not** a clean 0..127 builtin array: 32 proto builders have keys <=127 (10, 16, 23, ..., 118), 3 keys in 0..127 are absent, and builtins/proto IDs share the numeric namespace up to 16379.
  - 141 named functions (4 VM dispatcher loops `jj/Zj/Mj/Pj`, their handlers, helpers), 5 named tables (`Gj`, `J`, `k`, `n`, `pj`), 2 call-exprs (`Qj = getfenv()`, `fj = buffer.create(16)`).
- Entry: `return setmetatable({...}, {}):jj(...);` -> `jj(T, buf)` executes a bootstrap state machine, decodes `dump_chunk3_arg1.bin` (635,786 B, entropy 7.9996) into bytecode arrays and a 164,273 B secondary buffer, instantiates the main closure via `T[12072](...)`, calls it once, and returns a function (`res`). `CHUNK(buf)` (i.e. loading stage 3 with the buffer) returns that function.
- Calling `res()` in a sandboxed Luau run instantiates 14 more closures through `T[12072]` (entry PCs 22, 6, 1312, ..., 513), calls each once (all return under inert stubs), then enters a persistent loop in the yk==74 interpreter (around PC 369-389 of the closure created with entryPC=513). Missing globals on the first attempt were `CFrame`, `Random`, `identifyexecutor`, `Path2DControlPoint`; after stubbing them the VM ran into that loop. This is a working VM decode, not an unpack failure.
- The **1,044 proto builders are plain Luau function bodies** (no bytecode inside) with obfuscated single-letter names, duplicate/shadowed parameter names, and flattened conditionals (`if X then ... else return; end`). They bind upvalues from a table `V`: shape `function(V,V[,V..]) return function(V[,y..]) local y=V[1]; ... return function(<args>) <body> end end end` (1,044/1,044 have the two `return function` clauses; outer arg counts: 4 -> 406, 3 -> 241, 5 -> 298, 6 -> 99; outer params are `V` for 961 builders, `V`+`y` for 83). Examples: `[1013]` (crate label, "PartCrate"/"Collectibles Workspace", 558 B) and `[6730]` (RocketController wrapper: `WaitForChild("Packages",30)`, `Knit`, `RocketController`, wraps `Fire`, TorpedoControl/DepthCharge behavior table, 9,598 B). These bodies are the best source material for the readable script.
- **Not yet devirtualized:** the top-level/main-chunk logic runs from bytecode arrays and is driven by the 32 big `[key]` VM functions. Full plain-Lua recovery of that top-level control flow would need a disassembler/translator for the VM bytecode (arrays captured in `agents/vm_boot_arrays.json`; `agents/vm_probe.py` can re-capture nested proto arrays). The 1,044 builder bodies themselves are already ordinary Luau and can be cleaned/renamed/formatted directly.

## Files written by this agent
- `agents/vm_probe.py` - analysis helper (see commands at bottom).
- `agents/vm_analyst.md` - this report.
- `agents/vm_findings.json` - machine-readable catalog + architecture + runtime trace summary.
- `agents/vm_boot_arrays.json` - first `T[12072]` call (decoded main-chunk bytecode): full arrays 6/13/14/17 (11814/11814/11814/11811 numbers), table summaries, stateTbl16 summary (1.9 MB).
- `agents/vm_loopmap.json` - mapping of instrumented `while true do` loop ids to owning table entry.
- `agents/vm_trace_raw.txt` - raw output of the last sandboxed trace run.

## Protections found in stage 3
1. **Luraph VM entry wrapper**: chunk returns `setmetatable({table}, {}):jj(...)`; `jj` is a register/state machine with 11 state decoders plus helpers.
2. **State-machine bootstrap**: `gj()` returns `true, 15, nil*10` (running, state 15). State 15/16 (`Wj`) fills two 256-entry tables `V.Gj`/`V.pj` with a PRNG-like recurrence (`(F+I*y)%256` etc., values built from `{1,-1,255,nil,A}`); state 9..12 (`Xj`) unpacks varargs with `Ij` (`unpack(v,1,v.n)`), stores the packed arg into `V.i` (`V.i = ...`), uses `V[87]` = `(0)` as PC, and reads bytes with `V[22] = buffer.readu8`.
3. **Nested VM dispatchers**: `jj` -> `Yj` -> `Pj` (init state 18 from `y()`, 8 handlers: `JP,_P,iP,AP,uP,aP,DP,nP`) -> `JP` calls `V:Nj(A)` and `V:Mj(A,H)`; `Mj` (init 52 from `w()`, 43 handler calls) and `Zj` (init 153 from `wP()`, 61 handler calls). `Nj` -> `kP` -> `Bj` -> `Zj` form lazy proto-table/`__index` wiring (`kP` installs `__index=function(w,J) ... V:Bj(y,w,J) ... end`, `y[1][4]=I`, `y[1][5]` flag, `V[33]=coroutine.wrap`).
4. **Encoded bytecode blob**: `dump_chunk3_arg1.bin`, 635,786 B, entropy 7.9996, no readable header. Only consumed via `buffer.readu8`/`buffer.readu32` etc. inside the VM.
5. **32 big VM dispatcher/instantiator functions** (numeric keys listed below): each is a factory that returns a VM closure; each contains 2-7 `while true do` interpreter loops (register VM with variant switches, e.g. `A==161` branch reading `ck=H[P]`, later `yk==74` branch reading `A=p[P]`).
6. **String/constant hiding**: builtins (`buffer.readu8` at 22, `table.pack` at 58, `getfenv` at 60, `bit32.*`, `coroutine.wrap` at 32, ...) are accessed through numeric table fields of `V` instead of globals, and helper `Qj = getfenv()` captures the environment. Stage 3's own literal strings are mostly visible (String Mapper owns extraction; no `http(s)` URL literal was seen in stage 3's own strings).
7. **Upvalue indirection in 1,044 proto builders**: each builder returns nested closures; the outer layer discards args (params often repeated `V,V,V,V`), the middle layer reads `y=V[1]; c=V[2]; ...` from an upvalue table and returns the real function. Upvalues can be data or functions (`pcall`/globals captured in `V[n]`).
8. **Control-flow obfuscation in builders**: conditions rewritten as nested `if`/`else` with no-op `else end`, `if ... then ... else return end`, duplicated/negated predicates, `while true do if ... then return ... end end` loops, and state variables. Semantics remain ordinary Lua.
9. **Helper functions**: `Vj(V,y,c,F)` calls `V[127]` (`coroutine.yield`) then yields values (referenced by 25+ proto/builders); `dj(V,y,c,...)` packs varargs (`V[58]=table.pack`) and moves them into a table (`V[78]=table.move`) starting at c+1 (referenced 15+ times); `Lj` builds formatted error strings; `D(V,V,y) = V(3417612577, nil, y, 1286373368)`.

## Table layout (exact numbers)
- Total items: 1318. Numeric: 1170. Named: 148.
- Numeric functions: 1077 = 1044 builders + 32 vmkeys + `[9465]`.
- Builders bytes: 625,961 (min 80 B at key 5781; max 9,598 B at key 6730).
- VM handler keys and source sizes (all present in stage 3; `vm_450...` holds same 32): 615(10239), 1028(15625), 1078(14378), 1240(12895), 3694(26045), 4713(55296), 5786(13922), 5855(11531), 6283(68866), 6364(58837), 6814(21233), 7919(16359), 9168(13694), 10186(12042), 10269(13627), 11937(14933), 12072(55577), 12081(12070), 12160(14838), 12466(12864), 12684(13835), 12980(12148), 13668(12300), 14253(84405), 14467(13387), 14715(56932), 14722(14150), 15205(10046), 15219(15743), 15447(11377), 15605(10625), 15878(12093). Sum 741,912 B in stage 3; vm dump file is 742,853 B incl. 3 header lines/return wrapper.
- Extra numeric helper `[9465]` 5,001 B, 18 outer params, returns closure with `while true do local y=J[p]` VM-like loop; never referenced statically by `V.<name>`/`V[const]` scan.
- Named entries: 141 functions, 5 tables (`Gj,J,k,n,pj`), 2 call-expressions (`Qj=getfenv()`, `fj=buffer.create(16)`).
  - Named functions of interest (offset in single-line source, bytes): `jj` @493480 (751), `gj` @954109 (69), `oj` @1219755 (207), `Hj` @273501 (249), `Fj` @1217593 (324), `Xj` @578104 (435), `Ej` @686492 (232), `Wj` @419683 (329), `Yj` @1216169 (503), `tj` @427791 (239), `Tj` @598856 (212), `xj` @154921 (345), `Rj` @198059 (332), `Ij` @1208486 (38), `Zj` @448275 (3574), `Mj` @342719 (2541), `Pj` @535214 (640), `JP` @599072 (355), `Nj` @478468 (76), `kP` @420016 (427), `Bj` @555144 (153), `Lj` @790297 (443), `Vj` @494235 (75), `dj` @573728 (62), `[12072]` @1259549 (55577), `[6730]` @116445 (9598), `[1013]` @28 (558).
- `jj` calls: `gj`, `oj,Hj,Fj,Xj,Ej,Wj,Yj,tj,Tj,xj,Rj`, `Ij`. State ranges: Y<=3 oj; <=5 Hj; <=8 Fj; <=12 Xj; <=14 Ej; <=17 Wj; <=21 Yj; <=23 tj; <=26 Tj; <=31 xj; else Rj. `Xj` returns 2 -> `jj` returns register `O`; returns 1 -> updates state registers from returned values.

## How the buffer was consumed (observed)
- `CHUNK(b)` where `b` = 635,786-byte buffer built from `dump_chunk3_arg1.bin`; `jj` state machine reaches `T[12072](...)`.
- First `T[12072]` call args (captured in `agents/vm_boot_arrays.json`):
  - arg1 = `T` (the 1318-entry table itself; at runtime 1319-1320 entries after V.i/V.Gj/V.pj added).
  - arg2 = 225 (register count `nregs` for main closure).
  - arg3 = `{[-1]={}, [-2]=arr17}`; arg10 = `{[-1]={}, [-2]=arr6}`; arg11 = `{[-1]={}, [-2]=arr13}`; arg12 = `{[-1]={}, [-2]=arr14}` (wrapper tables: `[-1]` upvalue links, `[-2]` operand arrays). arg9 = `{}`.
  - arg6/13/14/17 = four dense numeric arrays: lengths 11,814 / 11,814 / 11,814 / 11,811 (min 0, max 535,678,834 / 520,771,706 / 505,337,499 / 536,870,904; values mix opcodes, registers, ints and encoded constants).
  - arg7 = 161 (VM variant/selector `A`), arg8 = 11,781 (entry PC / `B`), arg15 = nil.
  - arg16 = state table: `[4]` = metatable `{__index=function}`, `[5]=false`, `[6]` = decoded **buffer of 164,273 bytes**, `[7]` = table of ~928 numeric entries (max keys > 20k in the runtime T clone; offsets/const pool).
- `[12072]` returns `function(G,m,m,Q)` -> `function(...)`; the inner function creates registers with `table.create(nregs)`, sets `P=entryPC`, and runs the selected interpreter loop reading opcodes/operands from arrays (`H[P]`/`p[P]`, operands in `F[P]`, `g[P]`, `H[P]`, `p[P]`, `c[-2][P]`-style wrapper accesses, etc.). `jj` calls this returned closure once during boot; `CHUNK(b)` returns a function (`res`).
- The closure 11781's execution returns `res`. Calling `res()` instantiates 14 nested closures via `T[12072]` with their own bytecode arrays (captured trace rows below) and calls each immediately; after the last one returns it enters a long-running/blocked VM loop.

### Proto instantiations observed
```
PROTO 1  entryPC=11781 nregs=225 variant=161 len6=11814 len13=11814 len14=11814 len17=11811  (boot main)
PROTO 2  entryPC=22    nregs=15  variant=161 len6=100   len13=100   len14=100   len17=99
PROTO 3  entryPC=6     nregs=35  variant=161 len6=145   len13=149   len14=146   len17=147
PROTO 4  entryPC=1312  nregs=25  variant=161 len6=2123  len13=2124  len14=2123  len17=2121
PROTO 5  entryPC=407   nregs=46  variant=161 len6=752   len13=754   len14=753   len17=754
PROTO 6  entryPC=24    nregs=16  variant=161 len6=126   len13=123   len14=124   len17=125
PROTO 7  entryPC=3     nregs=10  variant=161 len6=37    len13=37    len14=37    len17=37
PROTO 8  entryPC=100   nregs=36  variant=161 len6=199   len13=199   len14=199   len17=201
PROTO 9  entryPC=182   nregs=20  variant=161 len6=251   len13=250   len14=248   len17=251
PROTO 10 entryPC=14    nregs=23  variant=161 len6=257   len13=257   len14=259   len17=261
PROTO 11 entryPC=53    nregs=32  variant=161 len6=72    len13=70    len14=69    len17=70
PROTO 12 entryPC=1     nregs=37  variant=161 len6=7     len13=3     len14=7     len17=4
PROTO 13 entryPC=961   nregs=56  variant=161 len6=1047  len13=1047  len14=1046  len17=1044
PROTO 14 entryPC=1     nregs=18  variant=161 len6=329   len13=329   len14=329   len17=328
PROTO 15 entryPC=513   nregs=47  variant=161 len6=1128  len13=1129  len14=1126  len17=1130
```
- Trace with `--limit 150000` stopped at `__LOOP_LIMIT__ id=169 stack=nil B=513 variant=161 pc=389 Hpc=10 ppc=56 gpc=30 Fpc=25`; with limit 400000 it stopped at PC 369, ppc=100, gpc=1053. Loop id 169 is the `if yk==74 then while true do local A=p[P]; ...` interpreter loop in `[12072]`; opcode 100 in that loop is `P = g[P]` (unconditional jump). The loop stays in a small PC region (≈360-390) → persistent main/worker/wait loop or a spin caused by inert stubs (no `task.wait` log was emitted; stubs return immediately). No nested proto builder (`CALL[k]` for k != 12072) was invoked before that point in this stubbed run.
- Sandbox note: Luau CLI's `getfenv()` returns a table whose builtins are in its metatable `__index`; do not replace that metatable with a plain nil-logging one (we hit a C stack overflow doing that). `vm_probe.py` wraps the original `__index` table instead.
- First run without CFrame/Random/identifyexecutor/Path2DControlPoint stubs reached `attempt to index nil with 'new'` / missing-global messages, proving decode progressed into script logic; full stub list is in `agents/vm_probe.py`.

## What the 1,044 proto builders look like
- Shape (all 1,044): outer function takes 3-6 dummy args (mostly all named `V`, 83 include `y`), returns `function(V[,y...])` which copies upvalues `local y=V[1]; local c=V[2]; ...` and returns the actual script function. Example `[1013]`:
  `function(V,V,V,V)return function(V,y,y)local y=V[1];local c=V[2];local F=V[3];local A=V[4];local B=V[5];return function(V,I) I=if V then if V.Parent then if V.Parent.Name=="PartCrate" ... return "Crate Workspace" else I ...; if y.enabled then ... end; ... end end end`
- Example `[6730]` (9,598 B, biggest): RocketController interceptor: `WaitForChild("Packages",30)`, `WaitForChild("Knit",30)`, `pcall(g.GetController,"RocketController")`, checks `type(w.Fire)=="function"`, wraps `E.Fire = function(X,v,...) pcall(V[5],v); return p(X,v,...) end`, builds `TorpedoControl`/`DepthCharge`/`FireForget`/`GuidedBomb`/`SetFireMissile` behavior table from `RocketSimulationShared`/`Behaviors`, cleans up on `c.alive`.
- Example `[4669]` (7,698 B): visual/box targeting helper with `GetBoundingBox`, corners, distance checks.
- These bodies use globals like `pcall`, `type`, `typeof`, `rawget`, `Enum`, `Instance`, `UDim2`, `Vector3`, `fireproximityprompt`, `getgc`, `filtergc`, `checkcaller`, etc., and upvalues like `A.wait`, `B.insert(c.cleanups, ...)`; they are plain Luau and can be cleaned/renamed/formatted as-is.
- Whether every builder is reached from the main bytecode: static numeric constant scan found proto keys in operands (e.g. 1013 appears in arr17 at indices 2717, 3551, 5188; 110 of the >1000 values in arr17 intersect numeric proto keys; arr6 has 78, arr13 has 48), and `V[F[P]]`-style constant loads index `T`. The exact call sites are in the VM bytecode, not yet decoded.

## Unclear / not decoded yet
- Full disassembly/semantics of the register VM (`[12072]` and the other 31 big functions) is not produced. The interpreter loops and opcode semantics are visible in source (branch cascade on opcode `A`/`ck`, ~170 opcodes per variant) and could be extracted by a script; `agents/vm_boot_arrays.json` + `agents/vm_probe.py trace` provide the arrays and PCs needed.
- Meaning of the yk==74 persistent loop (PC ~369-389) under stubs: likely the script's runtime loop/wait spinner, not the loader. It was not reached with a real Roblox environment.
- Which of the 32 big instantiators are used for other protos, and how each of the 1,044 builders maps to a proto ID/constant; the table maps numeric proto keys directly, but the decoded main bytecode is needed to link calls.
- `[9465]` extra numeric VM-like helper (5,001 B) has no static reference; role unconfirmed (likely another VM variant/helper).
- Stage 2 (Luarmor loader) is owned by Stage2 Analyst; this report did not analyze it beyond noting how chunk 3 is loaded with one buffer arg.

## Reproduce
```
python3 agents/vm_probe.py catalog --out agents/vm_findings.json
python3 agents/vm_probe.py show 12072 | head -c 2000
python3 agents/vm_probe.py trace --limit 150000 --loopmap-out agents/vm_loopmap.json --raw-out agents/vm_trace_raw.txt
python3 agents/vm_probe.py bootdump --out agents/vm_boot_arrays.json
python3 agents/vm_probe.py trace --no-call --no-instrument   # just boot, minimal
```
- Luau binary: `tools/luau/luau` (0.750). All harness runs use only inert stubs; no fs/network calls, no fetched data.
- Recommendation for `script_clean.lua`: use the cleaner's renamed/pretty-printed 1,044 builders as the readable core; keep or clearly wrap the VM entry (`jj`/`[12072]` + buffer) if exact main-chunk behavior must be preserved, and document the remaining VM as the only unresolved obfuscated layer unless a disassembler for the captured arrays is added.
