# Topflow Analyst report - stage 3 VM entry dynamics

## Files written
- `agents/topflow_probe.py` - second-wave harness generator / tracer (own harness, richer logging than `vm_probe.py`).
- `agents/topflow_trace.txt` - raw output of the canonical 600,000-step run (1,115 lines).
- `agents/topflow_findings.json` - parsed summary of the canonical run (counts, summary lines, loop owners, events).
- `agents/topflow_entry_pseudo.lua` - high-level outline of the observed entry flow (comments only, not executable).
- `agents/topflow_report.md` - this report.

No other files were written. No fetched content was read, loaded, or executed.

## Method (all sandboxed)
`agents/topflow_probe.py trace` builds a single Luau harness that embeds the stage 3 table (`work/dumps/stage_3_plain.lua`) and the 635,786-byte buffer (`work/dumps/dump_chunk3_arg1.bin`) and runs it in `tools/luau/luau` with:
- inert Roblox/executor stubs (`Instance`, `game`, `Enum`, `Vector3`, vectors, `CFrame`, `Random`, `task`, `wait`, file/HTTP/request APIs, etc.);
- `require` blocked, no `io`, `os` only has `clock/time/date`, no real filesystem/network calls possible;
- all 1,044 proto builders and all numeric/string function entries in `T` wrapped with transparent call loggers;
- a two-level wrapper around `T[12072]` that captures the factory values, wraps the actual returned VM closure, and logs its runtime arguments;
- every `while true do` loop in all 1,318 entries instrumented with a per-loop guard (`_LOOPC[id]`), so a spin stops with a marker instead of hanging;
- `Instance.new` and key stub methods logged (bounded), plus per-phase 513 call statistics and `buffer.readu8` read-offset tracking.

Runner safety: no shell access from the harness, 140 s subprocess timeout, every run is a fresh temporary `.luau` file deleted after the run.

## Canonical run
Command:
```bash
python3 agents/topflow_probe.py trace --evmax 2500 --vm-limit 600000 --proto-limit 30000 \
  --wait-limit 30 --progress-every 300000 --timeout 130
```
Result: `rc=0`, 881 events printed, 154 count labels, `TF_BOOT=true` (chunk returns a function), `TF_ENTRY=false` with `__VM_LOOP_LIMIT__ id=169 owner=12072 pc=627 B=513` (the guard stopped the persistent loop cleanly).

### Step-by-step observed flow

1. **Chunk bootstrap (`jj`) - before `res()` is called.**
   - `T[12072]` is instantiated once with `entryPC=11781`, `nregs=225`, `variant=161`, array lengths `11814 / 11814 / 11814 / 11811`.
   - The bootstrap decodes the 635,786-byte input: `buffer.readu8` is called 2,856 times on the 635,786 buffer (0..167,128), and 57,342+ times on a 63,758-byte working buffer. It produces the state table (`buffer(164273)`, `table(928 entries)`, `[5]=false`, `[4]=table`) and four arrays, then returns `res` (the closure for `entryPC=11781`, variant 161) to the caller. `TF_BOOT=true type=function`.

2. **`res()` runs VM closure `entryPC=11781` (nregs=225, variant=161).**
   - It resolves builtin/global handles through nested closure `entryPC=1` (nregs=37, arrays 7/3/7/4). That helper is called 97 times at depth 2: 85 logged `(function, "name")` probes plus 12 other arguments. Names include all core builtins: `getmetatable, setmetatable, tonumber, tostring, rawset, rawget, select, xpcall, assert, error, pcall, type, next, getfenv, setfenv, typeof`; `string.*` (`gmatch, format, match, find, char, byte, gsub, sub, rep, unpack, pack, concat, insert`); `table.*` (`pack, clear, create, move`); `bit32.*` (`bor, bnot, bxor, band, lshift, rshift, rrotate, lrotate, countlz, countrz`); `buffer.*` (`len, fill, copy, create, tostring, fromstring, readstring, writestring, read*/write*, readbits, writebits`); `coroutine.*` (`isyieldable, running, create, status, yield, close, resume, wrap`); `task.*` (`cancel, spawn, defer, delay, wait`); `debug.info/traceback`.
   - It creates four instances via the script path: `Folder`, `ScreenGui`, `Frame`, `Path2D` (the only `Instance.new` calls seen).
   - It instantiates nested VM closures via `T[12072]` (all variant 161): `22, 6, 1312, 407, 24, 3, 100, 182, 14, 53, 1(37), 961, 1(18), 513` (exact nregs/array lengths are in `topflow_entry_pseudo.lua` and `topflow_findings.json`).
   - It calls closure `entryPC=1` (nregs=18): it recursively calls itself 197 times with `(table{}, nil)`, going from stack depth 3 to 199; at depth 200 it calls closure `entryPC=6` with `(105001604, 4)` (returns), then calls closure `entryPC=24` with no args. The 197-deep chain is deterministic under the stubs and sits above `11781`.
   - Closure `entryPC=24` instantiates closure `entryPC=513` (factory args `[1273604312, 4244373525, nil, 3988677233]`) and invokes it with 5 arguments: state table `{[6]=buffer(164273), [7]=table(928), [5]=false, [4]=table}` plus four numeric arrays/register tables.

3. **Closure `entryPC=513` (nregs=47) enters the persistent loop.**
   - The VM loop guard says the loop is `id=169` (the `variant=74` interpreter loop inside `T[12072]`), closure `B=513`, and it never leaves during the whole run.
   - **No proto builder from the 1,044-entry set was called.** Zero `CALL p<key>` events; zero user function calls; zero `print`/`warn` outputs.
   - **No environment-side action:** no `task.wait`/`wait`, no `task.spawn/defer/delay`, no `GetService`, no signal `Connect`, no file API, no `request`/HTTP call, no missing global (`GLOBAL_NIL` = 0). Only the 4 `Instance.new` calls happened earlier.
   - Only `T[12072]` was used among the 32 numeric VM handler factories; the other 31 factories were instantiated zero times. Its nested VM helpers (`LP, HP, gP, eP, RP, hP, Bj, Zj, jP, wP, yP, ...`) were called during bootstrap/main and inside the loop (counts below).
   - Inside phase 513 (tracked separately), calls are dominated by VM/primitive functions:
     - `FN:6` (bit32.band) 407,649, `FN:119` (bit32.rshift) 133,474, `FN:120` (bit32.lshift) 67,527, `FN:3` (bit32.bxor) 33,056, `FN:85` (bit32.bor) 14,674, `FN:61` (bit32.bnot) 6,474
     - `FN:78` (table.move) 4,223, `FN:40` (unpack) 4,216, `FN:58` (table.pack) 4,216, `FN:108` (buffer.readi16) 4,216, `FN:125` (buffer.writeu16) 2,108, `FN:30` (buffer.writei8) 2,108, `FN:69` (buffer.readu32) 144, `FN:22` (buffer.readu8) 109, `FN:95` (buffer.writeu32) 93, `FN:126` (buffer.readi32) 42
     - state helpers: `Bj, Zj, jP, wP, yP` 97 each; `ZP` 89; `QP/pP` 55; `XP` 53; `PP` 47; `YP/sP/tP` 42; `LP`/`eP`/`HP`/`RP`/`hP`/`zP` only 1-6 each after the initial phase.
   - The loop is **not** a meaningless spin: it mutates the 164,273-byte state buffer in place. In phase 513 over 600,000 VM steps:
     - `buffer.writeu16` (T[125]) 2,108 calls on the 164,273 buffer, offsets `30,145 .. 147,097`
     - `buffer.writei8` (T[30]) 2,108 calls, offsets `30,323 .. 147,218`
     - `buffer.readi16` (T[108]) 4,216 calls, offsets `30,145 .. 147,218`
     - first offsets show an increasing walk: read/write pairs at `30145, 30323, 30194, 30371, 30255, 30444, 30323, 30519, ...`; writes at `30145, 30194, 30255, 30323, 30345, 30390, 30451, ...` (roughly +45..+90 per step).
   - Extended runs (same harness, larger `--vm-limit`, builtins tracked) show the walk covers the whole buffer and repeats passes without exiting:
     - 4,000,000 steps (~4 s): writeu16/writei8 n=32,196, offsets `21 .. 164,241`; readi16 n=64,394.
     - 50,000,000 steps (~16 s): writeu16/writei8 n=439,276, offsets `21 .. 164,241`; readi16 n=878,552.
     - 150,000,000 steps (~40 s): writeu16/writei8 n=1,324,232, offsets `21 .. 164,241`; readi16 n=2,648,464; still stopped only by the loop guard (`id=169`, `B=513`).
   - Interpretation: after setup, the top-level stays inside closure 513, which runs repeated passes over its 164,273-byte state buffer using `table.move/pack/unpack` and 16-bit buffer reads/writes. Under inert stubs it never reaches user proto builders. This could be a real runtime/main worker loop (e.g. one that yields only on Roblox signals that the stubs never provide), a long data-transform loop, or a loop whose exit condition depends on a stub value; the trace cannot distinguish these without either devirtualizing closure 513 or running in Roblox.

## Other checks and failures
- **First wrapper was wrong:** wrapping `T[12072]`'s returned function only wrapped the 4-arg middle factory, not the real VM closure; it looked like all 15 closures "entered and left" and then the error came from an unattributed loop. Fixed by wrapping the second-level factory to wrap the actual closure (`VM_FACTORY` and `VM_RUN_ENTER/LEAVE`), which also put `513` into `_STACK` and exposed the 197-deep `pid=1` chain.
- **Strict vs auto-parent Instances:** an early `mkInst` auto-created children for every unknown property. I changed it to return nil and log `INST_MISSING`; the trace was identical (same 420 pre-builtin events, same loop), so the persistent loop is not an artifact of auto-creating children.
- **No instrumentation run:** `--no-instrument --timeout 15` timed out (never completed), consistent with the same persistent loop; so the loop guard did not create the loop.
- **`T` builtins wrapping:** wrapping all builtin functions in `T` revealed that the giant call counts were VM-interpreter primitive calls; without wrapping them, the loop still ran 100,000,000 steps (~11 s) with no other event. Wrappers add extra Lua frames, which could in principle affect stack/`debug.info` introspection; however the independent `vm_probe.py` harness (which does not wrap builtins or proto builders) also reaches the loop at `B=513` (`vm_analyst.md`), so the main conclusion is stable.
- **Names table dump attempt:** dumping the first large string table passed to `LP/eP` produced ASCII art (a mixed constant/string pool), not a global list; I removed that dump from the harness to keep logs bounded. The table did show hint names like `Random, wait, task, defer, getinfo, Vector3` in its first entries.
- **No URLs/domains seen in this trace**, and no network/file stub was called. (URL Hunter's separate scan covers static URLs.)

## Useful data for the Devirtualizer / main agent
- Entry closure factory: `T[12072]`, `entryPC=11781`, `nregs=225`, `variant=161`, arrays 11814/11814/11814/11811; returned closure runs only after `res()` is invoked.
- Loop closure: `entryPC=513`, `nregs=47`, `variant=161`, arrays 1128/1129/1126/1130; factory args `[1273604312, 4244373525, nil, 3988677233]`; runtime args = state table `{[6]=buffer(164273), [7]=table(928), [5]=false, [4]=table}` + four numeric tables.
- The 197-deep recursion is in closure `entryPC=1` (nregs=18, arrays 329/329/329/328) with `(table{}, nil)`, starting from call depth 3 and reaching 199; it is the immediate caller of closures `entryPC=6` (args `105001604, 4`) and `entryPC=24` (which creates/enters `513`).
- All other nested factory instantiations are listed in `agents/topflow_entry_pseudo.lua` and in `agents/topflow_findings.json` (`call_events`).

## Still unclear / not verified
- What closure 513's loop computes, whether it terminates in a real Roblox environment, and whether an inert stub value prevents its exit.
- Full devirtualization of closure 513's bytecode (its primitive calls and offsets are known dynamically, but the instruction stream is not lifted).
- Why the recursive helper goes exactly 197 levels deep; it is deterministic under stubs but its semantic purpose is not decoded.
- No Roblox-side behavior (UI rendering, services, events, actual proto builder execution) can be tested here.
