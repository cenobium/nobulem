# Devirtualizer report - stage 3 Luraph VM (`[12072]`)

## TL;DR for the main agent
- `work/dumps/stage_3_plain.lua` is a complete Luraph VM chunk. Its top-level bytecode is driven by `T[12072]`, a **four-variant register interpreter** (variants 161, 42, 74, 77), not just the single 161 loop.
- **Variant 161 semantics are fully mapped**: 127 opcodes (0..126), with mnemonics and effects in `agents/devirt_opcodes.json` / `agents/devirt_ir.json`.
- **Variants 42, 74 and 77 raw dispatch blocks** are extracted too (141/170/165 non-empty opcode leaves; ranges 0..141, 0..170, 0..165). Their effects are included verbatim in `devirt_ir.json` and summarised by first effect line in `devirt_ir.txt`; they are not individually hand-named like variant 161.
- **Dynamic disassembly recovered** in an isolated Luau sandbox with inert Roblox stubs:
  - Main closure `entryPC=11781` (`nregs=225`): **1,431 executed VM instructions**, 1,065 unique (variant,PC) pairs, 183 lazy-constant resolutions (131 strings, 21 numbers, 13 function objects + wrapper 11 tables). It runs in 4 phases: v161 x101, v42 x89, v74 x65, v77 x1176, then returns function `res`.
  - Calling `res()` instantiates 14 more VM closures via `T[12072]` (entryPCs 22, 6, 1312, 407, 24, 3, 100, 182, 14, 53, 1, 961, 1, 513). Under the stub environment closures with entryPC **1, 6, 24, 513** execute; closure 513 recurses until the sandbox loop limit. The others are created and stored for later callbacks and were not reached in the inert run.
  - All 15 prototype bytecode sets (four arrays each: arg6/13/14/17) are captured in `agents/devirt_bytecode.json`.
- **Top-level behaviour recovered** (see `agents/devirt_lifted.lua`): `T[12072]` decodes the 635,786-byte buffer into bytecode arrays; the main closure decrypts self-modifying blocks, then captures the whole global environment (`task`, `Instance`, `Vector3`, `Vector2`, `CFrame`, `Random`, `identifyexecutor`, `loadstring`, `debug`, `string.*`, `table.*`, `bit32.*`, `buffer.*`, `coroutine.*`, ...), installs a debug-library fallback (`debug.info`/`traceback`/`getinfo`, error string "The debug library is required on Luau platforms. Please open a support ticket."), builds environment/runtime objects (constants `Folder`, `ScreenGui`, `Frame`, `Path2D`, `Path2DControlPoint`, `__index`, `__newindex`) and returns `res`.
- **Remaining gap**: I did not produce a byte-exact decompiled top-level in plain Lua. The full CFG/dataflow lift of all 15 closures, and static decoding of unexecuted branches (self-modifying decoders depend on runtime key C), remain open. `devirt_lifted.lua` is an honest behavioural outline, not a drop-in replacement.

## Files written (all `agents/devirt_*`)
| File | Bytes | Content |
|---|---:|---|
| `agents/devirt_tools.py` | 42,023 | Reproducible tool: `opcodes`, `trace`, `state16`, `disassemble`, `lift`, `all` |
| `agents/devirt_opcodes.json` | 179,948 | Variant 161 full semantics + all four variants' extracted raw opcode blocks |
| `agents/devirt_bytecode.json` | 704,803 | 15 `T[12072]` calls: metadata + decoded arrays 6/13/14/17 |
| `agents/devirt_trace.json` | 1,004,583 | Raw sandbox trace: 19,448 events (instructions + constant accesses), call metadata, stats |
| `agents/devirt_ir.json` | 5,442,961 | Full merged IR: executed instruction streams with constants, unique PCs, opcode tables, calls |
| `agents/devirt_ir.txt` | 209,596 | Readable disassembly: all 1,431 main steps, first 250 steps of each executed nested closure |
| `agents/devirt_lifted.lua` | 19,772 | Partial lifted top-level outline (parses with `luau-compile --only-parse`, exit 0) |
| `agents/devirt_state16.bin` | 164,273 | Decoded `state16[6]` constant buffer from the main closure's 17 args |
| `agents/devirt_state16_offsets.txt` | 10,062 | `state16[7]` 928-entry offset table |

No files outside `agents/devirt_*` were modified. No fetched content was loaded or executed.

## VM architecture
Entry: `stage_3_plain.lua` returns `setmetatable(T, {}):jj(buffer655786)`. `jj` (751 B) is a state machine that decodes the 635,786-byte arg into four bytecode arrays per prototype and calls `T[12072]` with 17 args:
`arg1=T, arg2=nregs, arg3/arg10/arg11/arg12=lazy constant wrappers, arg6/arg13/arg14/arg17=operand arrays, arg7=variant(161), arg8=entryPC, arg9={}, arg16=state table {[4]=shared metatable, [5]=false, [6]=constant buffer, [7]=928 offsets}, plus nil args`.
`T[12072]` returns a factory `function(G, m, m, Q)` which returns the actual VM closure `function(...)`. Inside, `o` (registers) is `table.create(nregs)`.

### Interpreter state (variant 161 names)
- `P` = PC, `C` (a.k.a. `v58`) = runtime decode key, `W`, `yk` = active variant id.
- `o` = register array; `F/g/p` = operand arrays arg6/arg14/arg17; `H` = opcode array arg13 for variants 161/42, arg17 for variant 74, arg14 for variant 77.
- `I/w/J/c` = constant wrappers arg10/arg11/arg12/arg3. `K3=arg3[P]`, `K10=arg10[P]`, `K12=arg12[P]` (lazy, cached by assignment back into the wrapper).
- `v45` = numeric-for frame stack; `v47`/`v41` = open-upvalue / pending-slice maps; `arg20` = upvalue cell table; `arg1` = VM table T (proto lookup by raw index).
- Builtins captured from `T`: `table.create` (124), `bit32.rshift` (119), `band` (6), `bxor` (3), `lshift` (120), `getfenv()` (`Qj`), `bnot` (61), `table.pack` (58), `unpack` (40), `table.move` (78), `next` (17), `coroutine.wrap` (32), `Vj` (yield bridge), `bor` (85), `select` (84), `buffer.readu8` (22), `buffer.writeu32` (95), `buffer.readu32` (69), `buffer.writeu8` (83).

### Four variants and switching
Each VM instruction has an opcode and three operands, but the interpreter has four dispatch loops:
- **161** (opcode = arg13[P]): range 0..126, 127 opcodes mapped in `V161_SEMANTICS` (semantic names/effects in `devirt_opcodes.json`).
- **42** (opcode = arg13[P]): range 0..141, raw blocks extracted (141 non-empty).
- **74** (opcode = arg17[P]): range 0..170, raw blocks extracted (170 non-empty).
- **77** (opcode = arg14[P]): range 0..165, raw blocks extracted (165 non-empty).
Opcode 50 in variant 161 (and the equivalent exits in the other loops) switches variant: `yk = raw operand; P = target + 1; break`. The main closure visits 161 -> 42 -> 74 -> 77 in order; other closures switch similarly. Variant 42/74/77 ops include additional fused, conditional, call, table and loop primitives; e.g. in trace: v42 `op22 R[p]=raw`, `op27 P=target`, `op50 P=R[F]`, `op58 R[F],R[F+1]=R[p],R[F]`, `op107/108 R=raw/R`, `op119 switch`, `op120 closure`, `op125/127 block decoders`; v74 `op3 R[F]=R[g][raw]`, `op12/31/100 calls/proto builds`, `op25 return`, `op46 call`, `op52/134 raw ops`, `op37/100 switches`; v77 `op7/13/14/27/36/53/55/57/63/76/80/98/105/115/128/151` cover call/const/global/field operations, `op22/50/57/165` control flow, `op159` etc. Full raw code per opcode is in `devirt_ir.json` (`opcode_blocks`).

### Self-modifying instruction stream and constants
- Opcodes 13/20/32/70/80/121 (v161) and equivalents in other variants decrypt blocks in place from `state16[6]` (164,273 B) using `state16[7]` (928 offsets), the runtime key `C`, and varint parsing; they patch the current opcode to 98 (NOP) and decode following instruction fields. Opcodes 14/34 decrypt the current instruction and decrement PC to re-execute it.
- Lazy constants: wrappers arg3/10/11/12 share a metatable `{[4]}` whose `__index` is the closure from `kP` -> `Bj` -> `Zj` (a 3,574-byte state machine with 61 handlers). `wrapper[key]` computes `Zj(offsets[rawArray[key]], state16, key, wrapper[-1])`, caches the result in the wrapper, and returns it. This is how strings/functions/tables hidden in `state16[6]` are resolved on demand; it also explains why querying a wrapper at a PC where that operand is not a constant throws ("buffer access out of bounds" / "invalid argument").
- Sandbox trace resolved 13 function constants for main (proto builders/helpers), including globals and UI class strings listed in `devirt_lifted.lua`.

## Dynamic disassembly results
Sandbox: `agents/vm_probe.py` STUB_HEADER (inert Roblox/executor globals, no fs/net/require), loop limit 40,000, timeout 120 s; all four loops instrumented with `_VMLOG`; wrapper metatable `__index` wrapped to log resolved constants; T[12072] wrapper captures arrays and returned closures. Result: 1.25 s runtime, 19,448 events.

| Closure pid (entryPC) | Executed instr (events) | Variants | Notes |
|---|---:|---|---|
| 11781 (main) | 1,431 | 161x101, 42x89, 74x65, 77x1176 | Returns `res`; 183 constant resolutions |
| 24 | 27 | 161x3, 42x24 | First closure created that executes |
| 6 | 262 | 161x6, 74x255, 77x1 | Short setup path |
| 513 | 3,000 captured (23,222 total per ST) | 161x25, 42x3, 74x2972 | Recurses ~200 deep; event capture capped at 3,000 for this pid; sandbox hits loop limit at PC 42 in v74 |
| 1 (two closures share entryPC=1) | 14,445 | 161x3340, 74x11066, 77x39 | Long loop; step list is highly repetitive (`v161 pc1 VARARG_COPY`, `pc2 RETURN1_K12`) |

Main phase trace:
- v161 phase: PC 11781..11686, 101 steps. Decoders + constant loads + closure/table setup; ends with v161 op50 switching to variant 42 at PC 11728+1.
- v42 phase: PC 11729..10020, 89 steps. Table/env construction, calls, ends with switch to v74 at PC 769.
- v74 phase: PC 769..10059, 65 steps. Arithmetic/calls/closure builds, ends switching to v77 at PC 953.
- v77 phase: PC 953..1563 (plus jumps), 1,176 steps. Captures the environment and builds the runtime/UI class structures; returns.

Top-level constants observed in main (ordered, recovered from encrypted pool): `_`, `task` (`cancel`, `spawn`, `defer`, `delay`, `wait`), `Instance`, `Vector3`, `Vector2`, `CFrame`, `Random`, `identifyexecutor`, `loadstring`, `debug` (`info`, `traceback`, `getinfo`; fallback message), `Path2DControlPoint`, `getmetatable`, `setmetatable`, `tonumber`, `tostring`, `rawset`, `rawget`, `select`, `xpcall`, `assert`, `error`, `pcall`, `type`, `next`, `getfenv`, `setfenv`, `typeof`, `string.gmatch/format/match/find/char/byte/gsub/sub/rep`, `table.unpack/pack/concat/insert/clear/create/move`, `bit32.bor/bnot/bxor/band/lshift/rshift/rrotate/lrotate/countlz/countrz`, `buffer.len/fill/copy/create/tostring/fromstring/readstring/writestring/readi8/readu8/readi16/readu16/readi32/readu32/readf32/readf64/writei8/writeu8/writei16/writeu16/writei32/writeu32/writef32/writef64/readbits/writebits`, `coroutine.isyieldable/running/create/status/yield/close/resume/wrap`, `task.cancel` (again), `spawn/defer/delay/wait`, `Folder`, `ScreenGui`, `Frame`, `Path2D`, `Parent`, `__index`, `__newindex`, plus numbers `4294967294`, `4294967295`, `3924537627`, and floats `0.20524524976558`, `0.0890303779477968`, `0.934459328743208`, `0.533421146292917`, `0.831043928834017`, `0.414420756168829`.

## Lifting (`agents/devirt_lifted.lua`)
The lifted file contains:
1. `bootstrapTopLevel(buffer635786)` outline: decode -> `T[12072](T, 225, ...)` main closure -> `res`.
2. Main closure phase summary + recovered globals/constants.
3. Table of all 14 closures instantiated by `res()` with entryPC/nregs/lens, and observed execution counts.
4. A behavioural outline of `res()`: installs a sandboxed environment with debug fallbacks, captures all builtins, builds `Folder`/`ScreenGui`/`Frame`/`Path2D` classes via `__index`/`__newindex`, stores callbacks, and stops in a recursive loop for closure 513 under inert stubs.
5. The first 160 constant-bearing main steps as comments (full list in `devirt_ir.txt/json`).
The file parses (`tools/luau/luau-compile --only-parse agents/devirt_lifted.lua`, exit 0). It is **not** a byte-exact replacement: it is a readable reconstruction of observed top-level behaviour.

## What is still unclear / not done
- No complete CFG decompilation of the 15 VM closures. Each executed stream is available, but the four-variant opcode set, self-modifying instruction decryption, and runtime-key-dependent operand decoding make static lifting of unexecuted branches non-trivial.
- Variants 42/74/77 have raw semantics blocks and observed opcode names by effect line, but not the same hand-verified mapping as variant 161.
- Constants are resolved only for executed PCs; unexecuted PCs with encrypted constants remain undecoded.
- Closures 22, 1312, 407, 3, 100, 182, 14, 53, 961 were instantiated but not executed under the inert stub environment, so their behaviour is unknown; 513's full loop beyond 3,000 captured steps is unknown.
- `[9465]` helper role remains unconfirmed (not executed in trace).
- Stage 3 still contains the VM engine; `agents/clean_candidate.lua` remains the best exact (compile-equivalent) deliverable for the 1,044 plain-Luau proto builders. `devirt_lifted.lua` is the readable top-level outline.

## Reproduce
```bash
python3 agents/devirt_tools.py all          # opcodes + trace + state16 + disassemble + lift
python3 agents/devirt_tools.py opcodes      # variant opcode tables -> devirt_opcodes.json
python3 agents/devirt_tools.py trace --limit 40000 --timeout 120  # sandboxed trace -> devirt_trace.json / devirt_bytecode.json
python3 agents/devirt_tools.py disassemble  # -> devirt_ir.json / devirt_ir.txt
python3 agents/devirt_tools.py lift         # -> devirt_lifted.lua
tools/luau/luau-compile --only-parse agents/devirt_lifted.lua
```
Safety: the trace harness uses only `tools/luau/luau` with the inert stub environment from `agents/vm_probe.py`; it never calls os/io/require/network and never reads `fetched/`.
