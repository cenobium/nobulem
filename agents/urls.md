# URL hunt record

Generated: 2026-12-16T06:21:08Z  
Scope: every layer file in `work/dumps/`, any `agents/*strings*` report present, and every saved file in `fetched/` scanned recursively.  
Method: regex extraction of full URLs (`http`, `https`, `ws`, `wss`, `ftp`), Lua string escapes decoded, adjacent string concatenations joined, bare FQDN domains collected. Fetches are plain GETs with `curl -sS -L` and the response body is saved byte-for-byte; fetched content is never executed.

- Fetch limit: 50 files. Limit reached: NO.
- Fetch attempts recorded: 7; saved files: 6; failed attempts: 1
- Distinct full URLs found overall (layers + fetched): 6; bare domains found: 2; split-concat URL hits: 0

## Fetch results

| # | Full URL | Where found | UTC time | HTTP | Bytes | SHA-256 | Saved file | Notes |
|---|---|---|---|---|---|---|---|---|
| 1 | https://raw.githubusercontent.com/notpoiu/lucide-roblox-direct/d64d9e669ba2b9aad9491dbbf6a8443b3ffd173d/ | `work/dumps/stage_1_plain.lua`:131 (col 25, offset 3553); `work/dumps/stage_1_plain.lua`:131 (col 24, offset 3552); `work/dumps/hooked.txt`:132 (col 25, offset 3643); `work/dumps/hooked.txt`:132 (col 24, offset 3642) | 2026-12-16T06:21:08Z | 404 | 14 | d5558cd419c8d46bdc958064cb97f963d1ea793866414c025906ec15033512ed | fetched/01_raw.githubusercontent.com_d64d9e669ba2b9aad9491dbbf6a8443b3ffd173d.txt | origin=full; type=text/plain; charset=utf-8 |
| 2 | https://raw.githubusercontent.com/Emplic/nobulem-v3/main/assets/nobulem-christmas.png | `work/dumps/stage_1_ui_library.lua`:139 (col 29, offset 8083); `work/dumps/stage_1_ui_library.lua`:139 (col 28, offset 8082); `work/dumps/stage_4_plain.lua`:139 (col 29, offset 8083); `work/dumps/stage_4_plain.lua`:139 (col 28, offset 8082); `work/dumps/hooked.txt`:380 (col 29, offset 1971775); `work/dumps/hooked.txt`:380 (col 28, offset 1971774) | 2026-12-16T06:21:08Z | 200 | 256686 | 0d354f50bc62e2a5d3456151fb60cf6a0d0b9a795200233846e3611a73b65aef | fetched/02_raw.githubusercontent.com_nobulem-christmas.png | origin=full; type=image/png |
| 3 | https://raw.githubusercontent.com/notpoiu/lucide-roblox-direct/refs/heads/main/source.lua | `work/dumps/stage_1_ui_library.lua`:828 (col 36, offset 32671); `work/dumps/stage_1_ui_library.lua`:828 (col 35, offset 32670); `work/dumps/stage_4_plain.lua`:828 (col 36, offset 32671); `work/dumps/stage_4_plain.lua`:828 (col 35, offset 32670); `work/dumps/hooked.txt`:1069 (col 36, offset 1996363); `work/dumps/hooked.txt`:1069 (col 35, offset 1996362) | 2026-12-16T06:21:08Z | 200 | 113218 | eb56e44212113ea60cdbd3bb04ff62eb7b7300aeb71c4fcce809acdd504f4643 | fetched/03_raw.githubusercontent.com_source.lua | origin=full; type=text/plain; charset=utf-8 |
| 4 | https://nobulem-configs.fazelsa3.workers.dev | `work/dumps/stage_1_ui_library.lua`:3493 (col 26, offset 140097); `work/dumps/stage_1_ui_library.lua`:3493 (col 25, offset 140096); `work/dumps/stage_4_plain.lua`:3493 (col 26, offset 140097); `work/dumps/stage_4_plain.lua`:3493 (col 25, offset 140096); `work/dumps/hooked.txt`:3734 (col 26, offset 2103789); `work/dumps/hooked.txt`:3734 (col 25, offset 2103788) | 2026-12-16T06:21:08Z | 200 | 39 | 20feb031d88d85960280d31d5e305bed95a466c0a7dc4ed32dd28a599d4ee3bd | fetched/04_nobulem-configs.fazelsa3.workers.dev_root.json | origin=full; type=application/json; effective=https://nobulem-configs.fazelsa3.workers.dev/ |
| 5 | https://api.luarmor.net/files/v4/loaders/450d986ceeb9678f3455712371a99053.lua | `work/dumps/vm_450d986ceeb9678f3455_32.lua`:3 (col 11, offset 82); `work/dumps/hooked.txt`:1 (col 6, offset 5); `work/dumps/hooked.txt`:237 (col 6, offset 113313); `work/dumps/hooked.txt`:239 (col 6, offset 1270704); `work/dumps/hooked.txt`:241 (col 6, offset 1963597); `fetched/05_api.luarmor.net_450d986ceeb9678f3455712371a99053.lua`:3 (col 26, offset 2208); `fetched/05_api.luarmor.net_450d986ceeb9678f3455712371a99053.lua`:3 (col 25, offset 2207) | 2026-12-16T06:21:08Z | 200 | 3739 | 5b5e244524f5725f24bf95149444dd84fdfe476985976386f9d0c1728bbc2394 | fetched/05_api.luarmor.net_450d986ceeb9678f3455712371a99053.lua | origin=full; type=text/html |
| 6 | https://nobulem.wtf/ | `work/dumps/stage_1_ui_library.lua`:4823 (offset 195888); `work/dumps/stage_3_plain.lua`:1 (offset 564791); `work/dumps/stage_3_plain.lua`:1 (offset 947901); `work/dumps/stage_3_plain.lua`:1 (offset 948148); `work/dumps/stage_3_plain.lua`:1 (offset 948268); `work/dumps/stage_4_plain.lua`:4823 (offset 195888); `work/dumps/hooked.txt`:240 (offset 1571634); `work/dumps/hooked.txt`:240 (offset 1760241) | 2026-12-16T06:21:08Z | FAILED | 0 | - | (not saved) | origin=bare-domain; ERROR: curl: (6) Could not resolve host: nobulem.wtf |
| 7 | https://luarmor.net/ | `fetched/05_api.luarmor.net_450d986ceeb9678f3455712371a99053.lua`:1 (col 2051, offset 2050); `fetched/07_luarmor.net_root.html`:182 (offset 18202) | 2026-12-16T06:21:08Z | 403 | 20539 | b3650a6255b04fd58ae7c1e2fc65dd28ea570565cad8ee37eede2d7ababe61f4 | fetched/07_luarmor.net_root.html | origin=recursive; type=text/html; charset=UTF-8 |

## All full URLs discovered (including failures / not-yet-fetched)

| URL | Kind | Where found | Fetch outcome |
|---|---|---|---|
| https://raw.githubusercontent.com/notpoiu/lucide-roblox-direct/d64d9e669ba2b9aad9491dbbf6a8443b3ffd173d/ | full | `work/dumps/stage_1_plain.lua`:131 (col 25, offset 3553); `work/dumps/stage_1_plain.lua`:131 (col 24, offset 3552); `work/dumps/hooked.txt`:132 (col 25, offset 3643); `work/dumps/hooked.txt`:132 (col 24, offset 3642); `fetched/03_raw.githubusercontent.com_source.lua`:131 (col 25, offset 3553); `fetched/03_raw.githubusercontent.com_source.lua`:131 (col 24, offset 3552) | #1: HTTP 404 |
| https://raw.githubusercontent.com/Emplic/nobulem-v3/main/assets/nobulem-christmas.png | full | `work/dumps/stage_1_ui_library.lua`:139 (col 29, offset 8083); `work/dumps/stage_1_ui_library.lua`:139 (col 28, offset 8082); `work/dumps/stage_4_plain.lua`:139 (col 29, offset 8083); `work/dumps/stage_4_plain.lua`:139 (col 28, offset 8082); `work/dumps/hooked.txt`:380 (col 29, offset 1971775); `work/dumps/hooked.txt`:380 (col 28, offset 1971774) | #2: HTTP 200 |
| https://raw.githubusercontent.com/notpoiu/lucide-roblox-direct/refs/heads/main/source.lua | full | `work/dumps/stage_1_ui_library.lua`:828 (col 36, offset 32671); `work/dumps/stage_1_ui_library.lua`:828 (col 35, offset 32670); `work/dumps/stage_4_plain.lua`:828 (col 36, offset 32671); `work/dumps/stage_4_plain.lua`:828 (col 35, offset 32670); `work/dumps/hooked.txt`:1069 (col 36, offset 1996363); `work/dumps/hooked.txt`:1069 (col 35, offset 1996362) | #3: HTTP 200 |
| https://nobulem-configs.fazelsa3.workers.dev | full | `work/dumps/stage_1_ui_library.lua`:3493 (col 26, offset 140097); `work/dumps/stage_1_ui_library.lua`:3493 (col 25, offset 140096); `work/dumps/stage_4_plain.lua`:3493 (col 26, offset 140097); `work/dumps/stage_4_plain.lua`:3493 (col 25, offset 140096); `work/dumps/hooked.txt`:3734 (col 26, offset 2103789); `work/dumps/hooked.txt`:3734 (col 25, offset 2103788) | #4: HTTP 200 |
| https://api.luarmor.net/files/v4/loaders/450d986ceeb9678f3455712371a99053.lua | full | `work/dumps/vm_450d986ceeb9678f3455_32.lua`:3 (col 11, offset 82); `work/dumps/hooked.txt`:1 (col 6, offset 5); `work/dumps/hooked.txt`:237 (col 6, offset 113313); `work/dumps/hooked.txt`:239 (col 6, offset 1270704); `work/dumps/hooked.txt`:241 (col 6, offset 1963597); `fetched/05_api.luarmor.net_450d986ceeb9678f3455712371a99053.lua`:3 (col 26, offset 2208); `fetched/05_api.luarmor.net_450d986ceeb9678f3455712371a99053.lua`:3 (col 25, offset 2207) | #5: HTTP 200 |
| https://luarmor.net/ | full | `fetched/05_api.luarmor.net_450d986ceeb9678f3455712371a99053.lua`:1 (col 2051, offset 2050) | #7: HTTP 403 |

## Bare domains discovered

| Domain | Found at | Root URL outcome |
|---|---|---|
| nobulem.wtf | `work/dumps/stage_1_ui_library.lua`:4823 (offset 195888); `work/dumps/stage_3_plain.lua`:1 (offset 564791); `work/dumps/stage_3_plain.lua`:1 (offset 947901); `work/dumps/stage_3_plain.lua`:1 (offset 948148); `work/dumps/stage_3_plain.lua`:1 (offset 948268); `work/dumps/stage_4_plain.lua`:4823 (offset 195888); `work/dumps/hooked.txt`:240 (offset 1571634); `work/dumps/hooked.txt`:240 (offset 1760241) | #6: FAILED (curl: (6) Could not resolve host: nobulem.wtf) |
| luarmor.net | `fetched/07_luarmor.net_root.html`:182 (offset 18202) | #7: HTTP 403 |

## Split-string concatenation hits

No URL was found only through adjacent string concatenation in the scanned layers.

## Recursive scan log

Fetched files scanned for new URLs/domains: 6
- `fetched/01_raw.githubusercontent.com_d64d9e669ba2b9aad9491dbbf6a8443b3ffd173d.txt`
- `fetched/02_raw.githubusercontent.com_nobulem-christmas.png`
- `fetched/03_raw.githubusercontent.com_source.lua`
- `fetched/04_nobulem-configs.fazelsa3.workers.dev_root.json`
- `fetched/05_api.luarmor.net_450d986ceeb9678f3455712371a99053.lua`
- `fetched/07_luarmor.net_root.html`

## Notes / failures

- FAILED `https://nobulem.wtf/`: curl: (6) Could not resolve host: nobulem.wtf
- Recursion stopped with no new URLs left in the queue; the 50-file limit was not reached (7 attempts, 6 saved files).
- Fetched files are untrusted data. They were only saved and scanned with regexes; nothing was executed.

## Observations on responses and constructed URLs
- `fetched/01_...`: raw GitHub directory-style URL (trailing slash). Response is HTTP 404, 14 bytes (`404: Not Found`), saved as-is.
- `fetched/02_...`: PNG image, 256,686 bytes, content-type `image/png`, saved byte-for-byte.
- `fetched/03_...`: Lucide `source.lua`, 113,218 bytes, HTTP 200; SHA-256 `eb56e44212113ea60cdbd3bb04ff62eb7b7300aeb71c4fcce809acdd504f4643` is byte-identical to `work/dumps/stage_1_plain.lua`.
- `fetched/04_...`: JSON `{"ok":true,"service":"nobulem-configs"}` (39 bytes), effective URL has trailing `/`.
- `fetched/05_...`: the Luarmor loader URL returned an HTML page (`text/html`, 3,739 bytes), not the Lua loader body. It embeds the same loader URL and `https://luarmor.net/`; that second URL was fetched as #7 (HTTP 403, 20,539-byte HTML saved as-is).
- `nobulem.wtf`: bare domain found only as UI title/branding text in stage 3 (`Title="nobulem.wtf"`) and stage 4 (`[nobulem.wtf]`). The root fetch failed with DNS error `curl: (6) Could not resolve host: nobulem.wtf`; listed as a failed URL.
- Constructed/runtime URLs in stage 4 (not static complete URLs, so not fetched separately): `CloudDefaultUrl` (`https://nobulem-configs.fazelsa3.workers.dev`) is concatenated with path templates `/configs`, `/configs/<name>`, `/share`, `/share/<code>`, `/market`, `/market/<id>`, `/market/<id>/like`, `/market/<id>/report`, each with a runtime `?scope=<ConfigFolder>` and an `X-Nobulem-Key` header; the base root was fetched as #4. Stage 3's `nobulem/duo/<name>.json` strings are local `writefile` paths, not URLs. `rbxassetid://138831083704120` is a Roblox asset id, not a network URL in the requested schemes.
- No full URL was found only through adjacent string concatenation in stage 1-4 layers; `agents/strings_report.md` was reviewed and lists the same `nobulem.wtf` candidates plus partial-concat fragments (`rbxassetid://`, local `nobulem/duo/...json`), no new full URLs.
