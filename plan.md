# Swarm plan - Lua deobfuscation

## Goal
Recover clean, readable Luau source from the protected script in `dumps.zip`, keep behavior identical, fetch and record every URL, and deliver `script_clean.lua`, `report.md`, `plan.md`, `agents/`, `fetched/` and helper scripts.

## Input map (recon)
- `dumps.zip` -> extracted to `work/dumps/` (kept as source of truth).
- `hooked.txt`: combined hook log. Sections: stage 1 Lucide library, stage 2 Luarmor/Luraph loader, stage 3 VM chunk (32 handlers stubbed), stage 4 Blossom UI library.
- `stage_1_plain.lua` (113,218 B): Lucide icon helper library, plain Luau, 235 lines, returns `Lucide`. Contains GitHub raw base URL.
- `stage_1_ui_library.lua` / `stage_4_plain.lua` (232,006 B each, identical): Blossom UI library, plain Luau, 5,764 lines, returns `Blossom`. Contains 3 URLs (config worker, Christmas logo, Lucide source).
- `stage_2_plain.lua` (1,157,290 B, one line): loaded chunk 2, obfuscated loader (table with 128+ indexed builtins, custom decoder, opaque VM). Called with 4 args per `dump_args.txt`: mode `fastload`, a 20-byte function stub, upvalue table, and a 634-char hex hash with timestamp. Likely Luarmor layer that unpacks stage 3.
- `stage_3_plain.lua` (1,434,676 B, one line): loaded chunk 3 (`Luraph`, 1 arg = `dump_chunk3_arg1.bin`, 635,786 B, entropy 7.9996, encrypted/compressed VM data). Structure: `return setmetatable({...},{}):jj(...)`. Table has 1,318 entries: 1,044 Lua function "proto builders" (script functions with real Roblox/War Tycoon logic, obfuscated names), 32 real VM handler functions (same keys as `vm_450d986ceeb9678f3455_32.lua`), 1 extra numeric helper `[9465]`, 148 named entries (VM dispatchers `jj`, `gj`, `oj`, `Hj`, `Fj`, `Xj`, `Ej`, `Wj`, `Yj`, `tj`, `Tj`, `xj`, `Rj`, `Ij`, opcode handlers, 128-slot builtin table values), plus numeric non-functions (table index 0..127 mapping to builtins).
- `vm_450d986ceeb9678f3455_32.lua`: dump of the 32 VM handler functions (742,853 B, 37 lines), header says 32 dispatchers, `742619 B of 1077 protos`.
- `dump_args.txt`, `dump_args_pack*.luau`: hook notes and reconstructed args for chunks 1/2/3.
- `dump_keycheck.txt`: "needs key: Luarmor · named in body".
- `dump_chunk1_arg1_src.lua`: `81d0bef710f-novend`; `dump_chunk2_arg1_Mode_src.lua`: `fastload`; `dump_chunk2_arg2_fn.lua`: `function() end`; `dump_chunk2_arg4_2_src.lua`: 634-char hex string.

## Useful tools already prepared
- `tools/luau/luau`, `luau-ast`, `luau-compile`, `luau-analyze` (Luau 0.750 Linux binaries). All dump files parse with `luau-compile --only-parse`.
- `work/ast/*.json`: full Luau AST (JSON) for stage_1_plain, stage_2_plain, stage_3_plain, stage_4_plain, stage_1_ui_library. Note: `luau-ast` writes raw non-UTF-8 bytes for some string escapes; decode with `utf-8`, `errors="replace"`.
- `stage_3_plain.lua` is single-line: AST locations `line,bytecol - line,bytecol` map directly to Python string indices.

## Chosen defaults
- Target for final readable script: core script from stage 3 (now understood as 1,044 real functions + entry logic). UI libraries (stage 1 and stage 4) are already plain and will be included or saved as readable modules alongside; final `script_clean.lua` will be the cleaned core plus clear module sections as appropriate. Reason: stage 3 is the only obfuscated core logic.
- Lua dialect: Luau (Roblox). Evidence: `continue`, `if ... then ... else` expressions, `typeof`, `buffer`, `bit32`, `task`, `game:GetService`, `--!nocheck`. `luau-compile` from Luau 0.750 parses every layer.
- Safety: no execution of the original or fetched content outside a sandboxed Luau process with no filesystem/network access and stub globals; fetched files are never executed.
- If a helper needs another helper's data, it writes its assumption in its report and continues.

## Helper assignments (max 6 at once; each writes only its own files)

| Agent | Owns | May write | Task |
|---|---|---|---|
| Stage2 Analyst | stage 2 loader + args + buffer relation | `agents/stage2_analyst.md`, `agents/stage2_strings.txt`, `agents/stage2_probe.py` | Parse `stage_2_plain.lua` AST/source, explain its obfuscation/VMs, extract its string table and hidden constants (bounded output), inspect `dump_args*.luau` and `dump_chunk3_arg1.bin`, determine how stage 3 and the 634-char hash/args connect, list any URLs/domains. |
| VM Analyst | stage 3 VM core (`jj`, `gj`, dispatchers, handlers, proto table, buffer) | `agents/vm_analyst.md`, `agents/vm_probe.py`, `agents/vm_findings.json` | Map the VM architecture and entry call `:jj(...)`; find how `dump_chunk3_arg1.bin` is consumed, how proto builders are invoked, whether top-level logic can be devirtualized or extracted; produce concrete code/pseudocode for the entry. |
| String Mapper | all strings/constants in stage 3 (and layers for cross-refs) | `agents/strings.txt`, `agents/strings_report.md`, `agents/extract_strings.py` | Extract every string literal/escaped string/split concat/constant from stage 3, decode escapes, group by proto key, flag hidden or constructed strings and candidate URLs/domains. Do not fetch URLs. |
| URL Hunter | `fetched/` + URL records | `fetched/*`, `agents/urls.md`, `agents/url_hunt.py` | Apply URL rule to every layer, decoded strings, and fetched files recursively (max 50 files). Plain GET with curl/wget, save exact bytes, record full URL, file+line, time, status, bytes, SHA-256, saved name; list failures. Treat all fetched data as untrusted and never execute it. |
| Cleaner | clean candidate for the 1,044 proto functions + core | `agents/clean_candidate.lua`, `agents/clean_report.md`, `agents/cleaner.py` | Build AST/source tooling to pretty-print, rename locals/params safely per scope, remove obvious junk/dead branches, add short comments keyed by behavior, and emit a readable Luau candidate for the core functions. Keep semantics exact. |
| Verifier | safe comparison harness | `agents/verify.md`, `agents/verify_harness.luau`, `agents/verify_output.txt`, `agents/verify_helpers.py` | Build sandboxed Luau test harness (stub Roblox globals, no fs/net), compile/parse checks, safe behavioral checks of stage 3 vs clean candidate (pure functions / exported helpers), record exact outputs and failures. |

## Merge and check (main agent)
1. Read all six reports and inspect files.
2. Merge cleaned core into `script_clean.lua`; include readable UI libraries / entry as needed; ensure `luau-compile --only-parse` passes.
3. Run safe behavioral comparison ourselves (not against fetched data).
4. Verify `report.md` has protections, methods, defaults, URL table with metadata, helper results, open points.
5. Confirm `fetched/` exists with all saved responses or documented failures.

## Helper closing line (every helper)
"When your part is done, return a short report. Name the files you wrote, what you found, what failed, and what is still unclear. Do not ask questions and do not wait for answers."
