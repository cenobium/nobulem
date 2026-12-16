# Cleaner report - stage 3 AST cleanup

## Scope
Owned files (only these were written):
- `agents/clean_candidate.lua` - cleaned, pretty-printed, drop-in stage 3 module
- `agents/cleaner.py` - reproducible AST cleaner + bytecode verifier
- `agents/cleaner_index.tsv` - index of all 1,318 entries (key, category, size, candidate line, hints)
- `agents/cleaner_verify.txt` - bytecode verification summary
- `agents/clean_report.md` - this report

Inputs read: `work/dumps/stage_3_plain.lua` (1,434,676 B, single line), `work/ast/stage_3_plain.json` (62,148,513 B, AST from `tools/luau/luau-ast`), `tools/luau/luau-compile`.

## What stage 3 contains (cleaned structure)
Top-level expression: `return setmetatable({ <1318 entries> }, {}):jj(...)`.

| Category | Count | Notes |
|---|---:|---|
| Proto builders (`proto`) | 1,044 | numeric keys; shape `function(...) return function(...) local up_N=upvalues[N]; ...; return function(...) <real script logic> end end end` |
| Numeric VM handlers (`vm_numeric`) | 33 | numeric keys; 32 Luraph handlers + `[9465]` extra helper |
| Named helper functions (`named_function`) | 141 | e.g. `jj`, `gj`, `MP`, `dP`, opcode handlers |
| Numeric load-time values (`numeric_value`) | 93 | builtin bindings like `[22] = buffer.readu8`, aliases, constants |
| Named load-time values (`named_value`) | 7 | `pj={}`, `n={}`, `Qj=getfenv()`, `Gj={}`, `J={<9 constants>}`, `k={}`, `fj=buffer.create(16)` |
| **Total** | **1,318** | all keys unique (1,170 numeric, 148 record strings) |

All 30,934 local definitions (`AstLocal` locations) are unique. Globals are untouched. No Lua types, generics, attributes, goto/labels, or `AstStatFunction` nodes are present; 3 `continue` statements and 72 vararg functions exist and are preserved.

## Cleaner method (`agents/cleaner.py`)
1. Parses the JSON AST; reads exact source slices for number/string literals (preserves original escapes/format).
2. **Renamer (per top-level entry)** assigns a unique readable name to every `AstLocal` definition location. References (`AstExprLocal.local.location`) are mapped to that same definition, so Luau's reused/shadowed parameter names such as `function(V,V,V,V)` / `function(V,y,y)` are resolved correctly by location, not by text.
   - `builder_argN` - parameters of the outer proto-builder factory.
   - `upvalues` - the wrapper parameter that actually holds the upvalue table. It is detected by scanning the wrapper prelude for `param[<number>]` references; this matters because the wrapper has duplicate parameter names (for example `function(V,V,V,y,y)` uses the 3rd `V` as the upvalue table), not always the first parameter.
   - `wrapper_argN` - other wrapper parameters.
   - `up_N` - prelude locals of the form `local x = upvalues[N]`.
   - `argN` - parameters of real functions (innermost function and nested functions).
   - `fnN` - `local function` declarations.
   - `vN` - all other local variables and `for`/`for in` loop variables.
   - Names are allocated with per-entry counters and every name is unique inside its top-level entry, so a renamed inner variable can never shadow a captured outer variable.
3. **Printer** emits Luau from the AST with 4-space indentation, one statement per line, preserved parentheses/group nodes, precedence-aware binary/unary/if-expression printing, and multiline function expressions.
   - Empty `then` blocks (843) and empty `else` blocks (959) are kept as-is. Removing an empty `else` changed compiled bytecode in a test, so it was not done; keeping them guarantees exact structure.
   - No statement/expression is simplified, folded, reordered inside a function, or deleted. Only whitespace, comments, and local identifier names change inside entries.
4. **Top-level assembly**: all 1,318 table entries become assignments to `local stage3 = {}` in original item order within sections:
   - load-time numeric/named values first, then proto builders, numeric VM handlers, named helpers, then `return setmetatable(stage3, {}):jj(...)`.
   - Grouping moves the 100 load-time value evaluations ahead of function closure creation. This is safe here: the only call-valued load-time entries are `Qj = getfenv()` and `fj = buffer.create(16)`, the rest are builtin references, constants, or literal tables; function creation has no side effects and there are no cross-entry dependencies.
   - The candidate is a drop-in replacement for `stage_3_plain.lua` (same table keys, same values, same final entry call).
5. **Comments**: each entry gets a one-line header with its original key, byte size, category, and hints extracted from distinctive string literals/API field names found in its AST. Blank lines separate entries. `agents/cleaner_index.tsv` lists every entry with its candidate line number for navigation.

## Verification
- Per-entry semantic check (`--verify`): for every one of the 1,318 entries, the original expression slice and the cleaned expression (printer `flat` single-line mode, no comments) were compiled with `tools/luau/luau-compile --binary -g0 -O0` as `return <expr>` and compared byte-for-byte.
  - Result: **1318/1318 byte-identical, 0 mismatches** (`agents/cleaner_verify.txt`).
  - Flat single-line format is used because Luau bytecode embeds line info; with identical line layout, byte-identical output proves alpha-equivalence (renaming/whitespace only).
- Whole candidate checks:
  - `tools/luau/luau-compile --only-parse agents/clean_candidate.lua` -> exit 0.
  - `tools/luau/luau-compile --binary -O0 agents/clean_candidate.lua` -> exit 0, 3,200,017 bytes bytecode.
- Output stats: `agents/clean_candidate.lua` is 5,828,318 bytes, 104,892 lines; max line length 394 chars; only 6 lines exceed 300 chars; 1,318 `stage3[...] = ...` assignments; 0 missing name references; 0 unsupported AST nodes.
- Runtime behavior was not executed here (static/compile-only per safety rules); runtime comparison of original vs clean belongs to the Verifier/main safe harness.

## Example output shape
```lua
-- [13468] proto builder - 135 B - hints: connect, connections
stage3[13468] = function(builder_arg1, builder_arg2, builder_arg3)
    return function(wrapper_arg1, upvalues)
        local up_1 = upvalues[1]
        return function(arg1, arg2, arg3)
            local v1 = up_1:connect(arg2, arg3)
            arg1.connections[v1] = true
            return v1
        end
    end
end
```

## Choices made and reasons
- **Luau dialect**: stage 3 uses Luau-only syntax (`if ... then ... else` expressions, `continue`, `//`, `typeof`, `buffer`, `bit32`, `game:GetService`). Parsed/compiled with Luau 0.750.
- **Systematic names over guessed semantic names**: there are 1,044 proto functions and 30,934 locals; original names are 1-2 letter collisions reused across scopes. Guessing semantic names automatically would risk mislabels. The systematic scheme plus per-entry hint comments and the TSV index gives deterministic, collision-free readable names; semantic comments/renames can be layered on top by the main agent or later passes.
- **Keep empty branches and all control-flow junk**: exact behavior and byte-identical compilation were prioritized. Removing `else end` was tested and changed emitted bytecode; other simplifications (opaque predicates, flattened `if` chains) were not attempted to avoid semantic risk.
- **Emit assignments instead of a table constructor**: enables section grouping, headers and line-based navigation while preserving key/value semantics and evaluation order of the only side-effecting load-time expressions. The local name `stage3` does not appear as a global or original local in stage 3.
- **Keep VM entries and named helpers in the candidate**: makes the file complete and directly parseable/compilable as the stage 3 chunk; main can merge it as-is or copy sections.

## Still unclear / left for main
- The VM bytecode buffer (`dump_chunk3_arg1.bin`, 635,786 B) and the VM's top-level control flow (`jj`, opcode handlers) are preserved but not devirtualized into higher-level Lua; that is the VM Analyst's part. The 1,044 proto builders already expose the script's real functions.
- The script's control-flow obfuscation inside functions (redundant `if` nesting, opaque guards, `if cond then ... else end`) remains structurally intact for exactness. Only names/formatting/comments are cleaned.
- Semantic purposes of individual proto functions are summarized by the automatic hint line only, not manually annotated.
- Runtime equivalence under a Roblox stub environment was not tested here; main/Verifier should run the safe harness against `agents/clean_candidate.lua`.

## Artifacts and SHA-256
- `agents/clean_candidate.lua` - 5,828,318 B - `fe23b8de7548cb8453aa52cf61d56e1d0843d512964691b9cf90cb0dd2111b84`
- `agents/cleaner.py` - 37,410 B - `53349dce3599bb67e617c631fd0f14eb9f758d88b45ae5d41138e77175681d6a`
- `agents/cleaner_index.tsv` - 92,416 B - `5bb9ea5bfffc4d7bc72cdba1845d0a40aa24ec8f278298a259de29d76197beff`
- `agents/cleaner_verify.txt` - 53 B - `27f981956675fb86237f69759f9a77d95a0002fa97ca2afb676a5181db75fef1`
- `agents/clean_report.md` - `a09e0d34aee43b8e2d041f7330b5392a74f54a6488203c0d08870f35443d319a` (before this section was appended)
