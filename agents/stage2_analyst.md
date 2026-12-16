# Stage 2 analyst report

## Files written
- `agents/stage2_probe.py` - AST summary + sandbox runner for stage 2 (hooked `loadstring`, hex capture, SHA-256 comparison).
- `agents/stage2_runner.luau` - generated Luau runner (created by the probe; 1.16 MB, embeds stage 2 source and only hooks `loadstring`).
- `agents/stage2_strings.txt` - complete string/constant inventory and URL scan.
- `agents/stage2_analyst.md` - this report.

## What stage 2 is
`work/dumps/stage_2_plain.lua` (1,157,290 bytes, one line, Luau) is a **Luraph decompression/loader stage**. It is valid Luau (`luau-compile --only-parse` exit 0). It does not contain the script logic itself.

Root expression:

```lua
return setmetatable({ ...26 entries... }, {}):T()(...)
```

- `setmetatable({...}, {})` returns the table with a method `T` (record key `T`).
- `T()` decompresses and loads stage 3; `T()` returns whatever stage 3 returns (a function).
- That result is then called with `...`, the 4 arguments supplied to chunk 2 (from `dump_args_pack.luau`):
  - `t[1] = { Mode = "fastload" }`
  - `t[2] = function() end` (rebuilt from `dump_chunk2_arg2_fn.lua`)
  - `t[3] = {}`
  - `t[4] = { [1] = 1797400820, [2] = "3594...471c" }` (634 hex chars)
- Stage 2 itself has no `...` reference inside `T`; the 4 args are ignored during decompression and forwarded to stage 3's returned function.

## Protections found in stage 2
1. **Renamed/aliased builtins through a numeric table** (`[113]=assert`, `[28]=type`, `[37]=buffer.readu8`, `[67]=string.sub`, `[116]=string.gsub`, `[64]=buffer.create`, `[90]=loadstring`, `[104]=buffer.tostring`, `[94]=table.move`, `[109]=buffer.readu32`, `[46]=buffer.writeu32`, `[39]=pcall`, `[31]=table.create`, `[70]=buffer.fromstring`, `[114]=buffer.writeu8`, `[59]=table.pack`, `[41]=buffer.copy`, `[75]=tostring`). `[90] = loadstring` is the only code-loading primitive.
2. **Two huge encoded payloads** (`q` = 802,580 chars, `y` = 349,189 chars). Both start with `LPH}`; stage 2 strips the first 4 chars (`string.sub(blob, 5)`), then runs `string.gsub` with pattern `U = "[ -)]"` and map `N` (10 entries, each char in `' '..')'` expands to a 5-char code), then `buffer.fromstring`.
3. **LZMA-style decompressor `k(self, inputBuffer, outputSize)`** (2,737 source bytes). It reads 5 header bytes from the input buffer big-endian, keeps a 32-bit range, and uses a 12-entry probability table `{[0]=0,0,0,0,1,2,3,4,5,6,4,5}`. It uses `buffer.readu8/buffer.writeu8/buffer.copy/table.create` and the table-of-powers `V` (`[0]=1 ... [32]=4294967296`). It writes exactly `outputSize` bytes and returns the output buffer.
4. **Opaque state-machine driver `T`** (1,971 source bytes, 18 states `D=0..17`): drives payload decode, calls `k` twice, compiles with `loadstring`, calls the chunk, and returns its result. No filesystem, network, or OS calls exist in stage 2.
5. **Substitution table `N`**: `$ -> uN|-5`, `# -> pJk6m`, `' -> 5gNq4`, space -> `xED3@`, `( -> /],g:`, `" -> Iv\\PZ`, `) -> o:>21`, `% -> s<C2f`, `! -> [h``]`, `& -> /MVY;`.
6. **Helper `Q`**: `function(Q,j,a,...) local W=Q[59](...); Q[94](W,1,W.n,a+1,j); end` (appends varargs into table `j` starting after index `a`). Used inside `k`.
7. **`V` table**: 33 entries `{[0]=1, 2, 4, ..., 4294967296}` (powers of 2).

## Decoded stage 2 behavior (confirmed in sandbox)
The probe runs stage 2 inside `tools/luau/luau` with only `loadstring` replaced by a hook that compiles the chunk (does not execute it) and logs calls. No filesystem or network APIs exist in the Luau CLI script; `require`, `os`, `debug` are not referenced by stage 2.

Observed sequence:
1. `loadstring` is called with a **1,434,676-byte string**, name `"Luraph"`, mode `nil`; compile succeeds (it is valid Luau).
2. The compiled chunk is called with **1 arg: `buffer(len=635786)`**.
3. The returned value is a function; stage 2 returns it and the outer `(...)` call invokes it with the 4 chunk-2 args.

Byte-exact verification:
- Decompressed source: 1,434,676 bytes, SHA-256 `310d777b53ae9f9cbd0280f9c6982f4e31ad10d7ff497dfd358c73deb05a5f99` -> **equal to `work/dumps/stage_3_plain.lua` byte-for-byte**.
- Decompressed arg buffer: 635,786 bytes, SHA-256 `d0e06a8cbc233f11b009c23b52acf29a39ef6b83b7b7cb242572679cfed24b46` -> **equal to `work/dumps/dump_chunk3_arg1.bin` byte-for-byte**.

Which payload maps to which output (from `T`):
- `y` (349,189 chars) -> `k(self, buf(y), 1434676)` -> stage 3 source buffer -> `buffer.tostring` -> `loadstring`.
- `q` (802,580 chars) -> `k(self, buf(q), 635786)` -> `dump_chunk3_arg1.bin` buffer passed to stage 3.

## Connection to the 634-char hex string (`dump_chunk2_arg4_2_src.lua`)
- All 634 chars are lowercase hex (`0-9a-f`), i.e. 317 raw bytes.
- It sits in arg 4: `t[4] = {[1] = 1797400820, [2] = "<hex>"}`.
- Stage 2's decompression/loading path does not read args at all, so this value is forwarded to the stage 3 returned function (probably Luarmor key/handshake data).
- `dump_keycheck.txt` says `needs key: Luarmor · named in body`; the key check/use is not in stage 2's visible decompressor, so it is in stage 3 / the outer Luarmor loader.

## URLs / domains
- `stage_2_plain.lua`: no URL scheme, no domain-like token. Only 33 short literals (plus `q`/`y` blobs), all listed in `agents/stage2_strings.txt`.
- Decoded `stage_3_plain.lua`: 0 `http/https/ws/wss/ftp` URLs and 0 domain-like tokens from regex scan (String Mapper / URL Hunter do the full job).
- `dump_chunk3_arg1.bin`: no `http`, `https`, `www.`, `.com`, `.net`, `.ru`, `roblox`, `luarmor`, `nobulem` ASCII hits; entropy 7.9996, 37.1% printable bytes; treated as opaque VM bytecode.
- `dump_chunk2_arg4_2_src.lua`: hex only, no URL.

## Methods / failures / defaults
- Looked up builtin aliases via AST; first attempt assumed wrong AST field names (`AstExprGlobal.name`), fixed by slicing source by AST location.
- Sandbox runner first assigned `__buf_hex` before its local declaration, so buffer capture was empty; moved declaration above hook and re-ran successfully.
- Default choice: treat `k` as a range-coded LZ decompressor (LZMA-like) rather than reimplementing it in Python, because the sandboxed Luau hook reproduced both outputs byte-for-byte. No need to rewrite it.
- No unsandboxed execution was done. The hooked chunk was only compiled, never run.
- Not unclear/blocking: exact role of arg 4 hex string is for downstream stage 3/key logic; noted for VM Analyst.
