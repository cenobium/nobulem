# Verification report (Verifier helper)

Run id: 2026-12-16 (UTC). Project root: `/workspace/chats/a75ae18e6febe2f51ea1ed0e`.
Raw output of the final run: `agents/verify_output.txt`.
Harness: `agents/verify_harness.luau`; driver: `agents/verify_helpers.py`.

## 1. What was verified

1. **Syntax / parse** of every layer and the cleaned candidate with `tools/luau/luau-compile --only-parse` (Luau 0.750).
2. **Structure** of the dumps: table entry counts, builder/handler counts, VM handler source equality, `hooked.txt` sections, file hashes/sizes, buffer properties, `dump_args.txt` notes.
3. **Safe runtime behavior** of the original stage-3 table and the Cleaner's candidate (`agents/clean_candidate.lua`) in an isolated Luau process:
   - restricted environment, no `require`, no `io`/`os.execute`/network APIs, Roblox globals are stubs that error on use;
   - each run is a separate `tools/luau/luau` process under timeout;
   - table tail `:jj(...)` is stripped in the test copy so only the table is loaded, never the VM entry, for the 23 proto tests.
4. **Original entry probe** (`stage_3_plain.lua` + `dump_chunk3_arg1.bin`, 20 s timeout): load the real chunk and call `chunk(buffer)` and then the returned function inside the sandbox, recording the first host dependency.
5. **Candidate comparison**: parse, AST string-literal multiset (streaming scan, 2308 unique / 5580 total), table snapshot, builder instantiation count, and all 23 behavior tests compared line-for-line with the original.

## 2. Safety model

- `verify_harness.luau` blocks the real global `require` before loading `PROTO_SRC`; the sandbox env has no `loadstring`, `load`, `dofile`, `loadfile`, `require`, or `collectgarbage`.
- `env.os` exposes only `clock`, `time`, `date`, `difftime`; `env.debug` (entry probe) exposes only `info` and `traceback`.
- Roblox globals (`game`, `workspace`, `task`, `Instance`) raise `blocked Roblox stub called: ...` when touched. `Vector2/3`, `Color3`, `UDim/2`, `Rect`, `CFrame`, `vector`, `Enum` are inert tables.
- `getfenv`/`setfenv` are replaced with sandbox-local wrappers in the entry probe.
- No file in `fetched/` was loaded, parsed, or executed. No network call was made by any verifier test.
- Separately, the existing original table dump was loaded without its entry call to inspect the 1317 runtime entries and run the 1040+ proto functions with synthetic upvalues only.

## 3. Syntax / parse results

All 10 inputs parse with exit 0 and empty stderr (`PARSE_SUMMARY all_ok=True`):

- `work/dumps/stage_1_plain.lua`, `stage_1_ui_library.lua`, `stage_2_plain.lua`, `stage_3_plain.lua`, `stage_4_plain.lua`
- `work/dumps/vm_450d986ceeb9678f3455_32.lua`
- `work/dumps/dump_args_pack.luau`, `dump_args_pack_1.luau`, `dump_args_pack_2.luau`
- `agents/clean_candidate.lua` (5,828,318 bytes at run time; SHA-256 `fe23b8de7548cb8453aa52cf61d56e1d0843d512964691b9cf90cb0dd2111b84`)

## 4. Structural results (all checks PASS)

| Check | Result |
|---|---|
| `stage_4_plain.lua` == `stage_1_ui_library.lua` | PASS, both SHA-256 `11a31b203150e248b04413bfcec72e0b2aeefffb32dd6af91274797885332c8b` |
| `hooked.txt` | 6006 lines, 4 URL-header sections |
| hooked section 1 (Lucide) | 235 lines, 113,217 joined bytes; equals `stage_1_plain.lua` (stripped) |
| hooked section 2 (stage 2) | 1 line, 1,157,290 joined bytes; equals `stage_2_plain.lua` |
| hooked section 3 (VM dump split) | 1 line, 692,747 bytes; shares 17,329-char prefix with stage 3; contains 32 stubbed handlers `[key]=function() end` |
| hooked section 4 (Blossom UI) | 5,765 lines, 232,003 joined bytes; equals `stage_4_plain.lua` (stripped) |
| stage 3 table AST | 1,318 items: 1,077 numeric function values, 148 string keys, 93 numeric non-function values |
| numeric non-functions | 68 index expressions, 19 globals, 5 numbers, 1 group `(0)` |
| stage 3 builders | 1,044 (outer -> middle -> closure shape) |
| stage 3 other numeric funcs | 33 = 32 VM handler keys + `[9465]` |
| VM handlers | 32 keys in `vm_..._32.lua`; all 32 function texts match stage 3 exactly |
| `dump_chunk3_arg1.bin` | 635,786 bytes, SHA-256 `d0e06a8cbc233f11b009c23b52acf29a39ef6b83b7b7cb242572679cfed24b46`, entropy 7.999602, header `855082813a88fc44...` |
| `dump_args.txt` | contains chunk 1/2/3 notes, `Luraph`, `buffer 635786 bytes`, `vm split: 32 handlers`, `1077 protos` |

Full per-file sizes and SHA-256 values are in `agents/verify_output.txt` (`FILE` lines).

## 5. Runtime behavior tests (original vs candidate)

`agents/verify_harness.luau` runs in a fresh sandbox. It loads a table-only copy of the source (tail `:jj(...)` removed), then checks:

- **Load**: `LOAD OK table`.
- **Snapshot** (both original and candidate): `total=1317 numfunc=1163 numnon=6 strkeys=148 otherkeys=0`. The runtime total is 1317 (not 1318) because builtin `[89]=vector.create` is `nil` in the stub env (`vector` stub has only `.new`); the AST literal still has all 1318 entries. `[0]`, `[37]`, `[60]`, `[107]`, `[113]` resolve to function/number as expected.
- **Required keys**: 21/21 present (`1013`, `6730`, `5557`, `6283`, `6814`, `9465`, `jj`, `gj`, `oj`, `Hj`, `Fj`, `Xj`, `Ej`, `Wj`, `Yj`, `tj`, `Tj`, `xj`, `Rj`, `Ij`, `Vj`).
- **Builder instantiation**: `numeric_funcs=1163`, `builders_ok=1044` for both original and candidate (the same non-builder numeric entries fail the outer/middle shape check, as expected: builtin functions/VM handlers).
- **Behavior tests** (all PASS on original and candidate, exact output strings identical): 23/23, `diff=0`, `only_orig=0`, `only_cand=0`.

Tests cover setters/getters, callbacks/guards, upvalue binding, duplicate-parameter middleware, method calls, object registry logic, and table cleanup:

1. `5781_set_FieldOfView`
2. `14235_set_Visible`
3. `10622_get_FilterType`
4. `11990_forward_arg`
5. `14793_get_CurrentCamera`
6. `8070_forward_true`
7. `128_clear_key`
8. `14653_call_queue_method`
9. `10924_nil_slot`
10. `7056_return_zero_args`
11. `8350_set_dirty`
12. `4197_assign_key`
13. `1259_nil_key`
14. `3152_set_mouseHeld_false`
15. `7809_direct_methods`
16. `9251_attribute_helicopter`
17. `10945_guard_callback`
18. `946_remove_registered_objects`
19. `5557_date_format`
20. `10614_rpgBusy_false`
21. `11912_focus_apply`
22. `1013_register_model` (multi-branch model registry test: dedup, disabled type, non-model rejection, typeKey switch with hide/register)
23. `10629_wait_for_child_unpack` (outer-captured self table + `WaitForChild` chain + unpack)

Print/warn capture for the 23 proto tests: `capture_print=0 capture_warn=0` for both original and candidate. No Roblox-dependent logging/filter path is exercised (not testable without Roblox).

### Important harness finding: duplicate parameter names

Luau allows duplicate parameter names (`function(V,V,y)`); the later parameter shadows the earlier one. Proto middleware often reads upvalues from `V[1]`, so the upvalue table must be passed in the position of the last parameter with that name (e.g. position 2 for `(V,V,y)`, position 4 for `(V,V,V,V,y,y,y)`). The harness `ins()` helper takes `{ midPos = N }` for those builders. If Cleaner/main changes the number or names of wrapper parameters, the affected tests will fail with `attempt to index nil with number` — that is a real ABI mismatch, not a test flake.

## 6. Original entry probe (`stage_3_plain.lua` + `dump_chunk3_arg1.bin`)

Bounded to 20 s in the sandbox; output recorded in `agents/verify_output.txt` (`ENTRY_*` lines):

- `loadstring(stage3)` succeeds; `chunk(buffer)` (buffer length 635,786) returns a **function** (`resume_ok=true type=function status=dead`).
- Calling the returned function passes the Luau debug-library check only when a `debug` stub (`info`, `traceback`) is present; without it the script raises the Luraph message "The debug library is required on Luau platforms. Please open a support ticket." (logged failure, fixed by adding the restricted debug stub).
- With the debug stub, calling the returned function runs until the first missing host global/API: captured missing globals are `Random, identifyexecutor, loadstring, Path2DControlPoint`; the terminating error is `attempt to index nil with 'new'` (stub env has no Roblox `Random`). No print/warn output was produced before that error.
- This is as far as a safe non-Roblox sandbox can execute the entry; it does not execute the full game script, does not touch files/network, and does not prove full entry behavior.

## 7. Candidate comparison summary

- Parse: PASS.
- AST string literals: `orig_unique=2308 cand_unique=2308 orig_total=5580 cand_total=5580 missing=0 extra=0`.
- Runtime table snapshot: identical (1317/1163/6/148).
- Builders instantiated: 1044 both.
- Behavior tests: `common=23 same=23 diff=0 only_orig=0 only_cand=0` → `CANDIDATE_VERDICT PASS`.
- Applies to `agents/clean_candidate.lua` at SHA-256 `fe23b8de...` (5,828,318 bytes). If Cleaner/main produces a newer `script_clean.lua`, rerun:
  `python3 agents/verify_helpers.py --candidate script_clean.lua`
  The candidate must still return a table (or the original `:jj(...)` shape) for runtime tests; otherwise the driver records `CANDIDATE_RUNTIME SKIP` and still checks parse + AST strings.

## 8. Failures met and fixes

1. First builder-instantiation loop died with `thread yielded unexpectedly` because some non-builder numeric entries yield and `pcall` cannot contain yields. Fixed by running each key attempt in its own coroutine and passing a table in every middle parameter slot (covers duplicate-parameter shadowing).
2. Several behavior tests initially failed because wrong upvalue argument position with duplicate parameter names (see section 5). Fixed with `midPos` per test; one test (`1013`) also had an invalid first draft expecting a nil type key to bypass `typeEnabled[nil]`; rewritten with explicit keys and a same-object type switch.
3. Entry probe initially stopped at the Luraph debug-library error; added restricted `debug.info`/`debug.traceback` and a missing-global logger; now records the first missing host globals cleanly.
4. Candidate string comparison first reported 35 missing / 36 extra because the stream scanner decoded raw UTF-8 bytes as latin-1 and double-counted matches across chunk overlap. Fixed with an incremental UTF-8 decoder and boundary check; now 0 missing / 0 extra.
5. `luau-ast` emits raw non-UTF-8 bytes for some escaped strings; subprocess capture now decodes with `errors="replace"` and candidate AST is scanned from a temp file to avoid loading a large JSON.

## 9. What is not verified / still unclear

- **Roblox runtime behavior**: actual `game`, `Instance`, `Knit`, UI (Lucide/Blossom), weapon/fire logic, `task` scheduling, HTTP, and UI rendering cannot be run here. Tests only cover pure table/proto behavior with synthetic stubs and static equivalence (parse, strings, counts, handler text).
- **Stage 2 loader / key flow**: stage 2 is a separate Luarmor-style VM chunk; verifier only parses it and checks consistency, not its runtime license/key behavior. (Stage2 Analyst owns that.)
- **Full top-level flow**: the entry returns a function from `chunk(buffer)`, but its body cannot run to completion without a Roblox/executor environment. Devirtualized top-level logic is the VM Analyst's part.
- **Fetched content**: never opened by verifier; URL Hunter owns URL accuracy and metadata.
- Candidate hash is a moving target; re-run after final merge into `script_clean.lua`.

## 10. How to rerun

```bash
python3 agents/verify_helpers.py                                  # tests original + agents/clean_candidate.lua if present
python3 agents/verify_helpers.py --candidate script_clean.lua     # test the final deliverable
python3 agents/verify_helpers.py --skip-entry --candidate script_clean.lua
```

`agents/verify_harness.luau` needs `PROTO_SRC` and `LABEL` prepended by the driver; running it directly only prints a usage line. Temporary `agents/verify_tmp_*` files are created only during a run and deleted by the driver.
