# Lua deobfuscation report

## Result

- Final readable script: **`script_clean.lua`** (5,889,734 bytes, 104,916 lines, SHA-256 `f3dea904fc5fcfc1f8cbcfa9500c9185c931fc4d604f4f5b7d49e6b9cbb93e34`).
- The archive `dumps.zip` contains four stages. Stage 3 (`stage_3_plain.lua`) is the obfuscated core script; stage 1 (Lucide) and stage 4 (Blossom UI) are already plain Luau libraries, and stage 2 is the decompression loader. See "Chosen defaults".
- All 1,044 real script functions inside stage 3 (the Luraph "proto builders") are recovered as readable Luau: pretty-printed, all locals/parameters renamed per entry, each with a semantic category/name header. All 1,318 table entries are preserved and the cleaned module compiles to the same bytecode as the original per entry (1318/1318 byte-identical checks).
- The top-level Luraph VM (15 VM closures + 635,786-byte bytecode buffer) could not be fully devirtualized into equivalent plain Luau. It is preserved in `script_clean.lua` as formatted/renamed code so behavior stays identical. Its architecture, executed instructions, constants and behavior are documented in `agents/vm_analyst.md`, `agents/devirt_report.md`, `agents/topflow_report.md` and `agents/devirt_lifted.lua`. This is the main remaining open point.
- Safe verification: `script_clean.lua` parses; string literals are identical (2,308 unique / 5,580 total); table shape is identical; 1,044 builders instantiate; **23/23 behavioral tests give identical output to stage 3** (`CANDIDATE_VERDICT PASS`). Roblox-only behavior was not runnable in this environment.
- All 6 full URLs and 1 bare domain found were handled: 6 responses saved in `fetched/`, 1 fetch failed with a DNS error and is recorded below. The 50-file recursion limit was not reached.

## 1. Input inventory and Lua version

`dumps.zip` was extracted to `work/dumps/` with `unzip`. Ignored `__MACOSX/._*` metadata files.

| File | Bytes | SHA-256 | What it is |
|---|---:|---|---|
| `stage_1_plain.lua` | 113,218 | `eb56e44212113ea60cdbd3bb04ff62eb7b7300aeb71c4fcce809acdd504f4643` | Lucide icon helper library; plain Luau; returns `Lucide`; 235 lines |
| `stage_1_ui_library.lua` | 232,006 | `11a31b203150e248b04413bfcec72e0b2aeefffb32dd6af91274797885332c8b` | Blossom UI library; plain Luau; identical to `stage_4_plain.lua`; 5,764 lines |
| `stage_2_plain.lua` | 1,157,290 | `3317bfc0dd8fae9f78f80eff7d3cceaf68f610bc49815feb3bc8b2758e50f61e` | Stage 2 loader (one line); decompresses and compiles stage 3 |
| `stage_3_plain.lua` | 1,434,676 | `310d777b53ae9f9cbd0280f9c6982f4e31ad10d7ff497dfd358c73deb05a5f99` | Stage 3 core: Luraph VM + 1,318 table entries (one line) |
| `stage_4_plain.lua` | 232,006 | `11a31b203150e248b04413bfcec72e0b2aeefffb32dd6af91274797885332c8b` | Blossom UI library; plain Luau |
| `vm_450d986ceeb9678f3455_32.lua` | 742,853 | `34f62779c0dbbe049eaa92d7de651ee384990b4b5b60c027d19c822e4aa57955` | Dump of the 32 numeric Luraph VM handlers; header names source URL |
| `dump_chunk3_arg1.bin` | 635,786 | `d0e06a8cbc233f11b009c23b52acf29a39ef6b83b7b7cb242572679cfed24b46` | Stage 3's single argument: encrypted/encoded VM bytecode buffer, entropy 7.999602 |
| `hooked.txt` | 2,195,702 | - | Combined 4-section hook log: stage 1, stage 2, stage 3 (32 handler bodies stubbed as `function() end`), stage 4 |
| `dump_args.txt`, `dump_args_pack*.luau` | small | - | Hook notes and reconstructed args for chunks 1/2 |
| `dump_keycheck.txt` | 36 | - | `needs key: Luarmor · named in body` |
| `dump_chunk1_arg1_src.lua` | 18 | - | `81d0bef710f-novend` |
| `dump_chunk2_arg1_Mode_src.lua` | 8 | - | `fastload` |
| `dump_chunk2_arg2_fn.lua` | 20 | - | `function() end` |
| `dump_chunk2_arg4_2_src.lua` | 634 | - | lowercase hex string (317 raw bytes) with timestamp `1797400820` |

**Lua version: Luau (Roblox).** Evidence: Luau-only syntax (`continue`, `if ... then ... else` expressions, `//`), Roblox globals (`typeof`, `Instance`, `Vector3`, `UDim2`, `Enum`, `game:GetService`, `task`, `buffer`, `bit32`, `fireproximityprompt`, `getgc`), and `--!nocheck`. Luau 0.750 tools (`tools/luau/luau`, `luau-ast`, `luau-compile`, `luau-analyze`) parse and compile every layer and the final file. Python 3.12 + `lupa` were installed for helper analysis.

## 2. Protection layers found and how each was handled

### Layer A - Luarmor loader / key gate and chunk staging (outer bundle)

- **Evidence:** `dump_keycheck.txt` says `needs key: Luarmor · named in body`; `dump_args.txt` mentions `run luarmor 450d986c · id 450d986ceeb9678f3455712371a99053 · key set`, `luarmor: key visible in the loader env`, `request watch: 3 call(s)`, `shield: AntiHookFunction is a local, not a global`, `shield: no metatable access, watchdog only`. The source URL in `vm_..._32.lua` line 3 and `hooked.txt` headers is the Luarmor loader URL (see URL table).
- **What was done:** Read-only inspection of the hook notes and VM dump. The Luarmor loader URL was fetched and saved (`fetched/05_...lua`), but it returned a 3,739-byte **HTML page**, not the Lua loader body; the HTML was not executed and its embedded `https://luarmor.net/` link was fetched separately (403 HTML, saved as `fetched/07_...html`).
- **Status:** The outer key/license handshake was not executed. It is outside the recovered stage 3 source. The 634-character hex arg (317 bytes, with timestamp `1797400820`) is forwarded to stage 3's returned function but is not used by stage 2's decompression path; its exact runtime use remains unconfirmed (see Open points).

### Layer B - Stage 2 loader: aliased builtins, substitution encoding, LZ decompression, opaque driver

- **Protections:**
  1. Builtins accessed through a numeric table (`[113]=assert`, `[28]=type`, `[37]=buffer.readu8`, `[67]=string.sub`, `[116]=string.gsub`, `[90]=loadstring`, `[64]=buffer.create`, `[104]=buffer.tostring`, `[94]=table.move`, `[39]=pcall`, etc.).
  2. Two huge opaque payloads (`q` = 802,580 chars, `y` = 349,189 chars), each starting with `LPH}`; first 4 chars stripped, then a `string.gsub` expansion of the 10-character set `' '..')'` using a 5-char substitution map `N`, then `buffer.fromstring(..., "binary")`.
  3. **LZMA-style range decompressor `k(self, inputBuffer, outputSize)`** (2,737 source bytes; 5 header bytes, 32-bit range, 12-entry probability table, powers-of-two table `V`).
  4. **Opaque 18-state driver `T`** (1,971 bytes) that runs `k` twice, calls `loadstring(source, "Luraph")`, calls the compiled chunk with the decoded buffer, and returns its result.
  5. Four forwarded args to the stage-3 returned function: `{Mode="fastload"}`, a `function() end` stub, empty table, and `{[1]=1797400820, [2]=<634-char hex>}`.
- **Understanding/removal:** Builtin aliases and the state machine were mapped with Python AST/source slicing (`agents/stage2_probe.py`). The decompression was verified in an isolated Luau sandbox with `loadstring` hooked to compile-only capture; no obfuscated code was executed. Results:
  - `y` -> 1,434,676-byte source, byte-identical to `work/dumps/stage_3_plain.lua` (SHA-256 `310d777b...`).
  - `q` -> 635,786-byte buffer, byte-identical to `work/dumps/dump_chunk3_arg1.bin` (SHA-256 `d0e06a8c...`).
  - `loadstring` called once with `(1434676-byte string, "Luraph", nil)`; compiled chunk called with 1 arg `buffer(len=635786)`; returned value is a function; stage 2 returns it and the outer `(...)` invokes it with the four args.
- **Result:** Stage 2 contains no script logic itself and no URLs/domains. `agents/stage2_analyst.md`, `agents/stage2_strings.txt`, `agents/stage2_probe.py`, `agents/stage2_runner.luau`.

### Layer C - Stage 3 Luraph VM: table of closures, upvalue indirection, four-variant register VM, lazy constants, self-modifying bytecode

- **Structure of `stage_3_plain.lua`:** `return setmetatable({...}, {}):jj(...)`. Table has **1,318 entries**:
  - **1,044 proto builders** (numeric keys, 625,961 bytes): the real script functions (War Tycoon automation/combat/ESP/UI etc.). Shape: `function(V,V,...) return function(V,y[,y...]) local y=V[1]; local c=V[2]; ... return function(<args>) <real Lua body> end end end`. Obfuscated via single/two-letter names, reused/shadowed parameter names (e.g. `function(V,V,V,V)`, `function(V,y,y)`), and flattened/nested conditions with empty branches.
  - **33 numeric VM functions:** 32 large VM handler factories (741,912 B total; keys 615, 1028, 1078, 1240, 3694, 4713, 5786, 5855, 6283, 6364, 6814, 7919, 9168, 10186, 10269, 11937, 12072, 12081, 12160, 12466, 12684, 12980, 13668, 14253, 14467, 14715, 14722, 15205, 15219, 15447, 15605, 15878) plus extra numeric helper `[9465]` (5,001 B, VM-like, no static reference found).
  - **141 named VM functions + 5 named tables + 2 named calls:** dispatchers `jj`, `gj`, `oj`, `Hj`, `Fj`, `Xj`, `Ej`, `Wj`, `Yj`, `tj`, `Tj`, `xj`, `Rj`, `Ij`, plus ~127 opcode handlers (`MP`, `dP`, ..., `Pj`, `Mj`, `Zj`) and helpers (`Vj`, `dj`, `Lj`, ...). `Qj = getfenv()`, `fj = buffer.create(16)`.
  - **93 numeric non-function values:** builtin references (`buffer.*`, `bit32.*`, `string.*`, `table.*`, `coroutine.*`, `pcall`, `type`, `typeof`, `wrap`/`xpcall`, `Vector2.new`, `Vector3.new`, ...), 5 numeric constants.
  - **7 named values:** tables `Gj`, `J`, `k`, `n`, `pj` and the two calls above.
- **VM mechanics (as reversed):**
  - `jj(T, buffer635786)` decodes the 635,786-byte buffer using 256-entry PRNG tables (`V.Gj`, `V.pj`), `buffer.readu8`, `table.pack/unpack/move`, `bit32.*`, and a 11-way state dispatch (`oj/Hj/Fj/Xj/Ej/Wj/Yj/tj/Tj/xj/Rj`) into four parallel bytecode arrays per prototype plus a **164,273-byte constant/state buffer** and a **928-entry offset table**. It calls `T[12072]` with 17 args: `T`, nregs=225, four lazy-constant wrapper tables, four operand arrays (lengths 11,814/11,814/11,814/11,811), variant=161, entryPC=11781, state table `{[4]=metatable,[5]=false,[6]=buffer(164273),[7]=table(928)}`, etc. It returns the main VM closure `res`.
  - `T[12072]` is a **four-variant register interpreter** selected by opcode 50: variants 161/42/74/77. Variant 161 semantics were fully mapped (127 opcodes, 0..126). Variants 42/74/77 raw dispatch blocks were extracted (141/170/165 non-empty opcodes) with first-effect hints, but not hand-mapped (see Open points).
  - **Self-modifying code/constants:** opcodes decrypt blocks in place from `state16[6]` using `state16[7]`, runtime key `C`, and varint parsing; lazy constants resolve through wrapper metatable `__index` -> `kP` -> `Bj` -> `Zj` state machine (3,574 B, 61 handlers), cached into the wrapper tables.
  - **Entry execution (sandbox, inert stubs):** main closure `11781` runs 1,431 executed instructions in 4 phases (161 x101, 42 x89, 74 x65, 77 x1176), resolves 183 constants (131 strings, 21 numbers, 13 function objects + wrapper tables), captures the global environment (`task`, `Instance`, `Vector3`, `Vector2`, `CFrame`, `Random`, `identifyexecutor`, `loadstring`, `debug`, `string.*`, `table.*`, `bit32.*`, `buffer.*`, `coroutine.*`, ...), installs a debug-library fallback (`debug.info`/`traceback`/`getinfo`; error string `"The debug library is required on Luau platforms. Please open a support ticket."`), builds `Folder`/`ScreenGui`/`Frame`/`Path2D`/`Path2DControlPoint` structures via `__index`/`__newindex`, then returns `res`. Calling `res()` instantiates 14 more VM closures (entryPCs 22, 6, 1312, 407, 24, 3, 100, 182, 14, 53, 1, 961, 1, 513). Under inert stubs: closure 1 (18 regs) recurses 197 deep, calls closure 6 `(105001604, 4)`, then closure 24 creates/invokes closure 513 (47 regs); closure 513 stays in the variant-74 interpreter loop (loop id 169) walking the 164,273-byte state buffer with `buffer.readi16/writeu16/writei8` + `table.move/pack/unpack` + `bit32` ops, repeating passes. No calls to any of the 1,044 proto builders occurred under stubs; no file/network/print/wait/service calls occurred.
- **What was recovered/cleaned:**
  - All 1,044 proto builders extracted from the AST, pretty-printed, locals/params renamed uniquely per top-level entry with the right duplicate-parameter shadowing resolved by AST location (outer `builder_argN`, upvalue table `upvalues`, captured `up_N`, function params `argN`, locals `vN`, local functions `fnN`). No logic was simplified or dropped; empty `then`/`else` branches were kept because removing an empty `else` was tested and changed compiled bytecode.
  - Per-entry semantic headers were merged from `agents/proto_catalog.tsv` (category, suggested name, confidence) into `script_clean.lua` by `helpers/merge_final.py`.
  - Compilation equivalence: for all 1,318 entries, original slice vs cleaned flat expression compiled with `luau-compile --binary -g0 -O0` produced **byte-identical bytecode (1318/1318)**. Whole `script_clean.lua` parses with exit 0.
- **Result files:** `agents/clean_candidate.lua`, `agents/clean_report.md`, `agents/cleaner.py`, `agents/cleaner_index.tsv`, `agents/cleaner_verify.txt`; semantic catalog `agents/proto_catalog.tsv`, `agents/proto_catalog.md`, `agents/proto_semantic_names.tsv`, `agents/tagger.py`; final `script_clean.lua`; merge helper `helpers/merge_final.py`.

### Layer D - Stage 3 strings, split strings, constants, URLs

- **String extraction (`agents/extract_strings.py`):** all `AstExprConstantString` nodes sliced from source and decoded with Lua escape rules (not trusting `luau-ast`'s raw non-UTF-8 bytes for numeric escapes): **5,580 literal occurrences, 2,309 unique**. Owners: 5,424 in the 1,044 protos, 155 in 148 named entries, 1 in VM handlers.
- **No encrypted string blob inside stage 3 itself.** Strings are plain literals in the proto bodies. 46 literals contain non-ASCII/control bytes after decoding (e.g. `\226\128\162` = `•`, `\194\183` = `·`, `\226\152\176` = `☰`); decoded text is in `agents/strings.txt` and `agents/strings_unique.txt`.
- **Split/concatenated strings:** 609 nested `..` expressions, 381 outermost chains, **0 fully constant chains**. Partial chains evaluated where possible; URL-like partial fragments are only `rbxassetid://` + asset id (`proto:12624`) and local file paths `nobulem/duo` + `/` + name + `.json` (`proto:3301`, `proto:9311`), plus UI title `nobulem.wtf`.
- **Unresolved encoded access:** `proto:36` has 5 expressions `B[I("literal", <large number>)]` (offsets 280470–280615) where `B=V[5]`, `I=V[6]` are runtime upvalues. Context is a 20-step progress bar; likely bar/block glyphs, not a URL. Exact characters not resolved statically.
- **URL/domain candidates in stage 3:** `nobulem.wtf` (4 occurrences: `proto:12292` @564791 and `proto:14294` @947901, 948148, 948268), used only as default notification `Title` branding. No `http/https/ws/wss/ftp` URL literal in stage 3. Non-fetchable Roblox asset schemes (`rbxassetid://...`, `rbxasset://sounds/electronicpingshort.wav`) and local `nobulem/duo/...json` paths were recorded but not fetched.
- **Stage 2 strings:** 33 short literals + substitution map `N` + 2 giant opaque payloads; no URLs/domains. The payloads decoded to the stage 3 source and buffer, not text.
- **URL scan across all layers** (scheme + bare-domain, case-sensitive TLD list, skip opaque literals >600 chars to avoid random false matches) found 5 full URLs in layers + 1 bare domain, plus 1 new URL inside a fetched file.

### Layer E - Plain UI libraries (stage 1 Lucide, stage 4 Blossom)

- `stage_1_plain.lua` / `stage_1_ui_library.lua` / `stage_4_plain.lua` are **already plain, readable Luau** (Blossom is 5,764 lines with comments). They are loaded as separate library chunks in the bundle; they contain the GitHub raw and worker URLs listed below. `stage_4_plain.lua` and `stage_1_ui_library.lua` are byte-identical. Not modified. `fetched/03_...source.lua` equals `stage_1_plain.lua` byte-for-byte. Chosen default: leave these plain libraries in `work/dumps/` and do not duplicate them inside `script_clean.lua`, which is the cleaned stage-3 core.

## 3. Unpacking/cleaning pipeline (files)

The archive already supplied the staged dumps, so the existing `work/dumps/stage_N_plain.lua` names are kept as the per-layer step files rather than duplicating them as `stepN_*.lua`:

1. `work/dumps/stage_1_plain.lua` - Lucide library (plain).
2. `work/dumps/stage_2_plain.lua` - loader; sandbox decode reproduced `work/dumps/stage_3_plain.lua` and `work/dumps/dump_chunk3_arg1.bin` byte-for-byte.
3. `work/dumps/stage_3_plain.lua` - obfuscated stage 3 (Luraph VM + 1,044 proto builders); `work/dumps/vm_450...32.lua` supplies the 32 handler bodies that were stubbed in `hooked.txt` line 240; stage 3 source itself already has all 32 real handlers merged.
4. `work/dumps/stage_4_plain.lua` - Blossom UI library (plain).
5. `agents/clean_candidate.lua` - AST-cleaned stage 3 module (5,828,318 B; 1,318 entries; compiles).
6. `script_clean.lua` - final cleaned stage 3 module with semantic proto headers (5,889,734 B; 1,318 entries; parses).
7. `agents/devirt_lifted.lua` - partial behavioral outline of the VM top-level (parses; not a replacement).
8. `helpers/merge_final.py` - final semantic-header merge helper.

## 4. URLs and fetch results

All fetch records are also in `agents/urls.md` and `agents/url_hunt.log`; raw data in `agents/url_findings.json`; helper `agents/url_hunt.py`. Fetches were plain `curl -sS -L` GETs, saved byte-for-byte. Fetched files were only read/scanned, never executed. Recursion scanned every saved file for new URLs/domains; **7 attempts total, 6 saved, 1 failed; no new URLs remained; 50-file limit NOT reached.**

| # | Full URL | Where found (file and line/offset) | UTC time | HTTP | Bytes | SHA-256 | Saved file |
|---|---|---|---|---|---:|---|---|---|
| 1 | `https://raw.githubusercontent.com/notpoiu/lucide-roblox-direct/d64d9e669ba2b9aad9491dbbf6a8443b3ffd173d/` | `work/dumps/stage_1_plain.lua`:131 (offset 3552/3553); `work/dumps/hooked.txt`:132; `fetched/03_...source.lua`:131 | 2026-12-16T06:21:08Z | 404 | 14 | `d5558cd419c8d46bdc958064cb97f963d1ea793866414c025906ec15033512ed` | `fetched/01_raw.githubusercontent.com_d64d9e669ba2b9aad9491dbbf6a8443b3ffd173d.txt` |
| 2 | `https://raw.githubusercontent.com/Emplic/nobulem-v3/main/assets/nobulem-christmas.png` | `work/dumps/stage_4_plain.lua`:139 (offset 8082/8083); `work/dumps/stage_1_ui_library.lua`:139; `work/dumps/hooked.txt`:380 | 2026-12-16T06:21:08Z | 200 | 256,686 | `0d354f50bc62e2a5d3456151fb60cf6a0d0b9a795200233846e3611a73b65aef` | `fetched/02_raw.githubusercontent.com_nobulem-christmas.png` |
| 3 | `https://raw.githubusercontent.com/notpoiu/lucide-roblox-direct/refs/heads/main/source.lua` | `work/dumps/stage_4_plain.lua`:828 (offset 32670/32671); `work/dumps/stage_1_ui_library.lua`:828; `work/dumps/hooked.txt`:1069 | 2026-12-16T06:21:08Z | 200 | 113,218 | `eb56e44212113ea60cdbd3bb04ff62eb7b7300aeb71c4fcce809acdd504f4643` | `fetched/03_raw.githubusercontent.com_source.lua` |
| 4 | `https://nobulem-configs.fazelsa3.workers.dev` | `work/dumps/stage_4_plain.lua`:3493 (offset 140096/140097); `work/dumps/stage_1_ui_library.lua`:3493; `work/dumps/hooked.txt`:3734 | 2026-12-16T06:21:08Z | 200 | 39 | `20feb031d88d85960280d31d5e305bed95a466c0a7dc4ed32dd28a599d4ee3bd` | `fetched/04_nobulem-configs.fazelsa3.workers.dev_root.json` |
| 5 | `https://api.luarmor.net/files/v4/loaders/450d986ceeb9678f3455712371a99053.lua` | `work/dumps/vm_450d986ceeb9678f3455_32.lua`:3 (offset 82); `work/dumps/hooked.txt`:1, 237, 239, 241; also `fetched/05_...lua`:3 | 2026-12-16T06:21:08Z | 200 | 3,739 | `5b5e244524f5725f24bf95149444dd84fdfe476985976386f9d0c1728bbc2394` | `fetched/05_api.luarmor.net_450d986ceeb9678f3455712371a99053.lua` |
| 6 | `https://nobulem.wtf/` (bare domain `nobulem.wtf`) | `work/dumps/stage_3_plain.lua`:1 offsets 564791, 947901, 948148, 948268; `work/dumps/stage_4_plain.lua`:4823 (offset 195888); `work/dumps/stage_1_ui_library.lua`:4823; `work/dumps/hooked.txt`:240 (offsets 1571634, 1760241) | 2026-12-16T06:21:08Z | FAILED | 0 | - | not saved - `curl: (6) Could not resolve host: nobulem.wtf` |
| 7 | `https://luarmor.net/` | found inside `fetched/05_api.luarmor.net_450d986ceeb9678f3455712371a99053.lua`:1 (col 2051, offset 2050); also `fetched/07_luarmor.net_root.html`:182 | 2026-12-16T06:21:08Z | 403 | 20,539 | `b3650a6255b04fd58ae7c1e2fc65dd28ea570565cad8ee37eede2d7ababe61f4` | `fetched/07_luarmor.net_root.html` |

Response notes:
- #1: body is `404: Not Found` (14 B, `text/plain`).
- #2: PNG image, 512x512 RGBA (binary saved as-is).
- #3: Lucide `source.lua`; byte-identical to `work/dumps/stage_1_plain.lua`.
- #4: JSON `{"ok":true,"service":"nobulem-configs"}` (39 B; effective URL has trailing `/`).
- #5: **HTML page** (`text/html`, 3,739 B, title "Luarmor | Loadstring"), not a Lua file; kept as raw bytes with the `.lua` name and this note.
- #6: DNS failure; the domain only appears as UI notification title branding.
- #7: HTML (403 "Hold on.." page), saved as-is.
- Runtime-constructed cloud API paths in stage 4 (`/configs`, `/share`, `/market`, `/market/<id>/like`, `/market/<id>/report`, with `?scope=` and `X-Nobulem-Key` header) are not static complete URLs and were not fetched separately; base #4 was fetched. `rbxasset://`, `rbxassetid://`, and local `nobulem/duo/*.json` paths are non-HTTP and not fetched.

## 5. Safe verification and comparison

Verifier: `agents/verify.md`, `agents/verify_helpers.py`, `agents/verify_harness.luau`, raw output `agents/verify_output.txt`. Re-run command: `python3 agents/verify_helpers.py --candidate script_clean.lua`. All runs use isolated `tools/luau/luau` processes under timeout, no `require`/`io`/`os.execute`/network, Roblox globals as inert/blocking stubs, and never touch `fetched/`.

Final run against `script_clean.lua` (SHA-256 `f3dea904...`):
- **Parse:** `PARSE_SUMMARY all_ok=True` (all layer files, arg packs, VM dump, `script_clean.lua`).
- **Structure:** `stage_4_plain.lua` == `stage_1_ui_library.lua` (same SHA-256); `hooked.txt` 6,006 lines and 4 sections, sections match dumps where complete; stage 3 AST = 1,318 items, 1,077 numeric function values (1,044 builders + 32 VM handlers + `[9465]`), 148 string keys, 93 numeric non-function values; all 32 handler function texts equal the VM dump; buffer 635,786 B, entropy 7.999602, header `855082813a88fc44...`.
- **Cleaned equivalence:** per-entry bytecode test **1318/1318 identical** (Cleaner); candidate vs original AST string literals **2,308 unique / 5,580 total, missing=0 extra=0**; runtime table snapshot identical (`total=1317 numfunc=1163 numnon=6 strkeys=148`); 1,044 builders instantiate identically.
- **Behavior tests:** 23/23 PASS on both original and `script_clean.lua` with identical results, `diff=0`, `only_orig=0`, `only_cand=0`, `capture_print=0`, `capture_warn=0` → `CANDIDATE_VERDICT PASS`. Tests cover getters/setters, guards/callbacks, upvalue binding, duplicate-parameter middleware, method calls, object registry, table cleanup, model classification (`1013`), Knit unpack (`10629`), etc.
- **Original entry probe:** `chunk(buffer635786)` returns a function; calling it in the stub sandbox requires `debug.info/traceback` (otherwise Luraph's debug-library error fires), then stops at the first missing Roblox/executor globals: `Random, identifyexecutor, loadstring, Path2DControlPoint`, ending with `attempt to index nil with 'new'`. No print/warn output before that. Full Roblox execution, UI rendering, HTTP, weapon/fire logic, and the top-level runtime loop were not testable here.

## 6. Helper results (all completed reports read and merged)

### Wave 1 (six helpers)

| Helper | Written files | Result |
|---|---|---|
| Stage2 Analyst | `agents/stage2_analyst.md`, `agents/stage2_strings.txt`, `agents/stage2_probe.py`, `agents/stage2_runner.luau` (regenerated later) | Decoded stage 2's LZMA-style blobs in a loadstring-hook sandbox: outputs equal `stage_3_plain.lua` and `dump_chunk3_arg1.bin` byte-for-byte; documented builtin alias table, substitution map, decompressor, 18-state driver, forwarded args; no URLs in stage 2; 634-char hex arg unused by decompression. |
| VM Analyst | `agents/vm_analyst.md`, `agents/vm_probe.py`, `agents/vm_findings.json`, `agents/vm_boot_arrays.json`, `agents/vm_loopmap.json`, `agents/vm_trace_raw.txt` | Mapped 1,318-entry table, entry `jj` -> `T[12072]` -> `res`, 15 VM closures, buffer -> 4 arrays + 164,273-byte state, 32 handlers, 1,044 plain-Lua protos, persistent loop in closure 513. |
| String Mapper | `agents/extract_strings.py`, `agents/strings.txt`, `agents/strings_unique.txt`, `agents/strings_report.md`, `agents/strings_candidates.json` | 5,580 literals / 2,309 unique decoded, owner mapping, concat scan, non-ASCII decode, encoded-access hits, URL/domain handoff (`nobulem.wtf`), cross-layer URLs. |
| URL Hunter | `fetched/*` (6 files), `agents/urls.md`, `agents/url_hunt.py`, `agents/url_findings.json`, `agents/url_hunt.log` | 7 fetch attempts, 6 saved, 1 DNS failure, recursion found `https://luarmor.net/` in fetched file 05; no new URLs after that; limit not reached. |
| Cleaner | `agents/clean_candidate.lua`, `agents/cleaner.py`, `agents/cleaner_index.tsv`, `agents/cleaner_verify.txt`, `agents/clean_report.md` | Pretty-printed/renamed stage 3 (104,892 lines, 5,828,318 B), 1,318 entries; 1318/1318 compiled entries byte-identical; full candidate compiles. |
| Verifier | `agents/verify.md`, `agents/verify_helpers.py`, `agents/verify_harness.luau`, `agents/verify_output.txt` | Parse/structure/runtime checks; 23/23 behavioral tests identical original vs cleaned; entry probe; final re-run against `script_clean.lua` PASS (`CANDIDATE_VERDICT PASS`). |

### Wave 2 (three helpers)

| Helper | Written files | Result |
|---|---|---|
| Devirtualizer | `agents/devirt_report.md`, `agents/devirt_tools.py`, `agents/devirt_opcodes.json`, `agents/devirt_bytecode.json`, `agents/devirt_trace.json`, `agents/devirt_ir.json`, `agents/devirt_ir.txt`, `agents/devirt_lifted.lua`, `agents/devirt_state16.bin`, `agents/devirt_state16_offsets.txt` | Mapped `T[12072]` as four-variant register VM; full variant-161 opcode table (127 opcodes); raw blocks for 42/74/77; traced main closure 1,431 instructions; recovered 183 main constants and 164,273-byte state buffer; partial lifted outline (parses). Did not finish byte-exact decompilation of all 15 closures. |
| Topflow Analyst | `agents/topflow_report.md`, `agents/topflow_probe.py`, `agents/topflow_trace.txt`, `agents/topflow_findings.json`, `agents/topflow_entry_pseudo.lua` | Confirmed entry path, ~97 builtin/global probes, 4 instances created (`Folder`, `ScreenGui`, `Frame`, `Path2D`), 14 nested closures, 197-deep recursion in closure 1, closure 513 loop over state buffer; 0 calls to the 1,044 protos under inert stubs; no file/network/wait/print calls. |
| Semantic Tagger | `agents/proto_catalog.tsv`, `agents/proto_catalog.md`, `agents/proto_semantic_names.tsv`, `agents/tagger.py` | Cataloged all 1,044 protos: 398 high / 309 medium / 337 low confidence; 188 manual evidence-checked overrides; 120 top semantic names; category counts (utility 334, combat 87, player 80, vehicle 61, automation 55, ui 48, inventory 47, movement 44, world 36, esp 36, economy 35, quest 24, unknown 24, ...). Merged into `script_clean.lua` headers. |

### Wave 3 (cancelled by runner restart)

A focused follow-up on variants 42/74/77 and closure 513 was started, but the Cloud runner restarted and both runs were cancelled before reports. No `agents/vm2_*` files were written. The Loop513 helper left partial files `agents/loop513_probe.py`, `agents/loop513_trace.json`, `agents/loop513_trace_buf.json` (trace data only, no conclusion); they are not used for any claim in this report. The full un-mapped VM details remain listed under Open points.

## 7. Chosen defaults and reasons

1. **Target = stage 3 core.** `dumps.zip` has four stages with no single `script.lua`; stage 3 is the only obfuscated core logic. Stage 1 and stage 4 are already plain Luau libraries and are left in `work/dumps/` (stage 4 is identical to the UI library copy). `script_clean.lua` is the cleaned stage-3 module, drop-in shape `return setmetatable(stage3, {}):jj(...)`, expecting the 635,786-byte buffer as its argument like the original chunk 3.
2. **Lua dialect = Luau.** Determined from syntax and APIs, not asked; Luau 0.750 used for parse/compile checks.
3. **Keep stage names.** Existing `work/dumps/stage_N_plain.lua` files serve as the per-layer step files; no duplicate `stepN_*.lua` copies.
4. **Exactness over aggressive simplification.** Empty branches, nested conditionals and opaque-looking guards in proto builders were kept because removing even an empty `else` changed compiled bytecode in testing. Locals/params were renamed systematically and semantics verified by byte-identical compile of every entry. Semantic names were added as headers (from the catalog) rather than renaming functions blindly, because 337 catalog entries are low confidence.
5. **Preserve the VM layer in the final script.** A partial top-level lift would risk changing behavior; `script_clean.lua` keeps the VM interpreter and buffer entry (formatted/renamed) with clear comments. A separate partial outline is in `agents/devirt_lifted.lua`.
6. **Bare domain fetch uses `https://`.** `nobulem.wtf` appears only as a title string without scheme; the https root was fetched and failed DNS. Runtime cloud path templates and Roblox asset schemes were not fetched as standalone URLs.
7. **Luarmor URL response saved as-is.** HTTP 200 returned HTML, not Lua; it was kept byte-for-byte in `fetched/05_*.lua` and noted as `text/html`.
8. **No execution of untrusted/obfuscated/fetched code.** Stage 2's loader was run only inside a sandbox with `loadstring` replaced by a compile-only capture hook; stage 3 was tested only in a stub sandbox with timeout and no filesystem/network access; fetched files were never executed. `agents/stage2_runner.luau` was regenerated with `python3 agents/stage2_probe.py sandbox` after it went missing; capture matched byte-for-byte.

## 8. Open points / still unclear

- **Top-level VM not fully devirtualized.** `T[12072]`'s variant 161 has full opcode semantics; variants 42/74/77 have raw dispatch blocks and first-effect hints only. The 15 nested closures were disassembled dynamically only where executed under inert stubs (main 1,431 instructions; closures 513/1 partial); unexecuted branches and lazy constants beyond executed PCs remain undecoded. A byte-exact plain-Luau top-level replacement was not produced.
- **Closure 513 loop and 197-deep recursion.** Under inert stubs closure 513 repeats passes over the 164,273-byte state buffer (reads two i16, writes u16/i8, with table/bit32 ops) and never calls any proto builder. It is unclear whether this is a real runtime/main loop that needs Roblox values, a data-transform loop, or a stub-induced non-exit. Partial third-wave traces are in `agents/loop513_trace*.json`.
- **VM helper `[9465]`** (5,001 B) has no static reference and was not executed; role unconfirmed. The 32 handlers other than `[12072]` were not instantiated in traces.
- **Proto call ordering and upvalue wiring across the 1,044 builders** live in the un-lifted VM bytecode, so the exact top-level ordering/arguments that attach these functions is not recovered; their bodies are recovered.
- **Encoded accesses in `proto:36`** (5 `B[I("literal", <big number>)]` lookups, progress-bar context) depend on runtime upvalues `V[5]`/`V[6]` and were not decoded.
- **Luarmor key/license flow and 634-char hex arg.** Key gate is outside stage 2's decompressor; arg 4 (`{timestamp, 634-char hex}`) is forwarded to stage 3's returned function but its exact runtime use was not observed. The Luarmor loader URL returned HTML, so the outer loader body was not available.
- **Roblox runtime behavior** (game services, UI rendering, Knit packages, weapon/fire logic, HTTP, task scheduler, real anti-tamper checks) cannot run in this environment; verification relies on parse/compile equivalence, structural checks, string equality, and 23 synthetic proto tests.
- **Semantic labels** are inferred statically: 398 high, 309 medium, 337 low confidence; 24 protos remain `unknown`. Exact purposes of low-confidence functions are not confirmed.

No question is left for the user; defaults above were used and the work products are complete to the extent recorded here.

## 9. Deliverables map

- `script_clean.lua` - final cleaned stage-3 core (1,318 entries; 5,889,734 B; SHA-256 `f3dea904fc5fcfc1f8cbcfa9500c9185c931fc4d604f4f5b7d49e6b9cbb93e34`).
- `report.md` - this file.
- `plan.md` - swarm plan and ownership map.
- `agents/` - 50 helper output files: analysis reports, decoders, traces, catalogs, verifier, candidate, partial VM work.
- `fetched/` - 6 saved HTTP responses (01, 02, 03, 04, 05, 07; 06 failed and is not saved).
- `helpers/merge_final.py` - final semantic-header merge helper (other helper scripts are in `agents/`: `stage2_probe.py`, `vm_probe.py`, `extract_strings.py`, `url_hunt.py`, `cleaner.py`, `verify_helpers.py`, `devirt_tools.py`, `topflow_probe.py`, `tagger.py`, `loop513_probe.py`).
- `work/dumps/`, `work/ast/`, `tools/luau/` - extracted source layers, ASTs, and Luau toolchain used for analysis/verification.
