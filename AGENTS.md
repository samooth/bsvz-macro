**English** · [Español](AGENTS.es.md)

# AGENTS.md — Developer Guide for bsvz-macro

Atemporal guidance for anyone (human or automated agent) working in this
repository. Assumes Zig 0.16 and the project layout described in `README.md`.

## What this project is
A zero‑cost macro‑assembler that compiles a high‑level symbolic Bitcoin Script
(BSV) macro language into flat, legacy opcode sequences. Pipeline:
`lex → parse → expand → simulate → validate → (optional ASM)`. Public entry
point: `bsvz_macro.compile(allocator, source, options)` in `src/lib.zig`.

## Hard rules (do not violate)
- **Zig version**: target `0.16.0` (`minimum_zig_version` in `build.zig.zon`).
  Do not bump without updating CI and the README badge.
- **Dependencies are fetched, not local paths**: `bsvz` and
  `zig-wallet-toolbox` are pulled from GitHub as pinned Git archives in
  `build.zig.zon` (`.url` + `.hash`). Do not replace them with local
  `../` paths — the Zig package manager downloads and caches them on first
  build. A network connection is required for the initial fetch.
- **No mocks/stubs for `bsvz`**: the codebase integrates the real `bsvz`
  ScriptEngine/encoder. Keep it that way.
- **Never name a personal local folder**: no commit message, tracked source
  file, doc, or test may contain an absolute path to a developer's machine
  (`/home/…`, `/Users/…`, `/mnt/…`, `C:\…`, or any scratch checkout root).
  Reference sibling repos by project name only (e.g. "the `bsvz` repo"), and
  use repo-relative paths (`src/lib.zig`, `tests/helpers.zig`). Machine paths
  are not portable, leak the author's directory layout, and break the build
  for everyone else.
- **Fail‑fast on invalid bytecode**: prefer returning an error over emitting
  questionable output (the project philosophy is "better not to emit than to
  emit invalid bytecode").
- **No comments in source unless explicitly requested.** Code should be
  self‑documenting; update docs in `docs/` instead.

## Build & test
```sh
zig build test                 # run the whole suite (exit 0 == all pass)
zig build test -Doptimize=ReleaseSafe   # safety checks + stack traces
```
- `zig build test` prints **no per‑test summary on success**—rely on the exit
  code, not an "N passed" line.
- Each file under `tests/` is its own test root. To add a test utility, put it
  in `tests/helpers.zig` or `tests/test_data.zig` as a `pub` declaration and
  `@import` it from the test file that needs it.
- After editing test files, run `zig build test` and confirm exit 0 before
  considering work done.
- **Test runner `--listen=-` workaround**: Zig 0.16.0 injects `--listen=-` into
  every test binary via `lib/std/Build/Step/Compile.zig` — this happens on the
  **stable 0.16.0 release too**, not only on dev builds. The runner then fails
  with `internal test runner failure: EndOfStream` wherever the compiler-server
  pipe closes prematurely (e.g. a coding-chat terminal multiplexer). This repo
  replaces `b.addRunArtifact(test)` with a custom `addTestStep` helper in
  `build.zig` that builds a `Step.Run` manually **without** `--listen=-`.
- **The `--listen=-` workaround is a correctness guard, not a convenience**:
  with `b.addRunArtifact`, `zig build test` returned **exit 0 having executed
  zero tests** (the runner died mid-run and the build system swallowed it), so
  CI would go green without running anything. Never revert `addTestStep` to
  `addRunArtifact` — if you must verify, compare the `...OK` count, not just
  the exit code.
- **Pin the toolchain**: use the stable compiler for builds and tests
  (`zig version` must report a release, e.g. `0.16.0`, never `0.16.0-dev…`).
  A dev build of the same nominal version is also present on some machines and
  has different `--listen=-` and diagnostic behaviour.

## Adding tests (preferred patterns)
- Use the helpers in `tests/helpers.zig`: `compileDefault`, `compileWith`,
  `compileExpectError`, `expectBytecodeLength`, `expectDeterministicBytecode`,
  `expectBytecodeEquals`, `expectHashChangesWithOptions`, and `helpers.Prng`
  (deterministic xorshift32) for randomized/property inputs.
- Use `tests/test_data.zig`'s `ScriptBuilder` to construct sources instead of
  hand‑concatenating strings.
- Name property/invariant tests `property: <what holds>` and prefer
  Given/When/Then phrasing for clarity.

## Known pitfalls (read before touching these areas)
- **`OP_RETURN` is a halting data carrier, not an error.** Under BSV rules it
  stops execution *leaving the stack as-is*, and the top of stack decides the
  outcome (non-empty and non-zero ⇒ success). The engine models this: it sets
  `SimulationReport.halted_at_op_return`, skips every trailing opcode, and
  reports `is_valid` from `truthiness()` of the top item — it never returns
  `SimError` for `OP_RETURN`. Truthiness is **tri-state** (`.truthy`/`.falsy`/`.unknown`):
  byte payloads wider than 8 bytes are not retained, so they cannot be proven
  all-zero and resolve to `.unknown`. If you add an opcode that needs
  truthiness (`OP_IF`, `OP_NOTIF`, `OP_VERIFY` currently discard their operand
  via `_ = item`), reuse `truthiness()` rather than re-deriving the rule.
- **`OP_VERIFY` deliberately does *not* enforce truthiness** in the symbolic
  simulator. The engine has no branch tracking: `OP_IF`/`OP_ELSE`/`OP_ENDIF`
  pop their condition and both arms then execute linearly. Enforcing
  `OP_VERIFY` therefore mis-reads conditional covenants — `OPNS_LOCK`'s
  5892-byte contract contains 20 `OP_VERIFY` opcodes whose operands are
  conditional state, and checking them rejects a valid script. There is
  intentionally no `SimError.VerifyFailed` variant: it was removed rather than
  left as a dead public error. Do not "fix" this locally — it is a property of
  the symbolic pass, not a missing check.
- **Two engines exist, and bsvz is the authoritative one.** `src/simulator/`
  is a *symbolic analysis pass*, not an interpreter: it exists because
  `compile()` must analyze a bare fragment with no unlocking script, no
  transaction and no UTXO, and because it cheaply yields `max_stack_height` for
  the validator and stays deterministic for fuzzing. `bsvz`'s
  `script/engine.zig` is the real interpreter and gets everything right
  (`condition_stack` branching, byte-exact `isTruthy`, era-aware `OP_RETURN`,
  enforcing `OP_VERIFY`).
- **`src/simulator/bsvz_pass.zig` bridges the two, and it is the default.**
  `compileInternal` calls `evaluateWithUnlockingScript` on every compile and
  lets a non-null verdict override the symbolic report: `falsy` and `rejected`
  both become `MacroError.SimError` with an explanatory diagnostic. It is
  deliberately **not** wired into bare `compile()`, because a fragment has no
  stack to be truthy at the end and a real interpreter would reject it. The
  pass returns `null` when the items are symbolic placeholders with no payload,
  since bsvz would then be evaluating fiction — the symbolic pass decides then.
- **`OP_SPLIT` failures are usually a caller-data problem, not a macro bug.**
  bsvz returns `InvalidSplitPosition` when a split position exceeds the item
  length. `OPNS_LOCK`'s covenant hits this against synthetic filler items; it
  needs real unlocking data, not a deeper stack of placeholders.
- **`flagsForOptions` must mirror the era mapping.** The pass derives bsvz
  `ExecutionFlags` from `CompileOptions.effectiveEra()`, so `.satoshi`/`.bip`/
  `.bch`/`.bsv_pre_genesis` map to `legacyReference()`, `.genesis` to
  `postGenesisBsv()`, and `.chronicle` to `postChronicleBsv()`. This matters:
  pre-Genesis `OP_RETURN` must be *rejected* (`ReturnEncountered`), not silently
  accepted. If you add an era, add it here too.
- **`bsvz` should never be mocked.** `AGENTS.md` already forbids stubs for it;
  the bsvz pass deepens that dependency rather than reducing it.
- **`SIGIL_NFT` is byte-correct — verified against a mint *and* a spend.**
  `sigilNftExpand` emits `OP_HASH160 <project> OP_EQUALVERIFY OP_DUP OP_HASH160
  <pkh> OP_EQUALVERIFY OP_CHECKSIG OP_RETURN <metadata>`; its first 48 bytes are
  byte-identical to a real mainnet Sigil minting output. The missing leading
  `OP_DUP` is **not** a transcription slip, and the reason is subtle:
  `OP_HASH160` **pops**, so the covenant hashes two *different* stack items. The
  real spend (`80bba174…`) unlocks with `sig, pubkey, preimage`, and the leading
  `OP_HASH160` consumes the **32-byte preimage** (a preimage of the project
  hash), not the pubkey. `OP_DUP` then feeds the pubkey to the second hash.
  Verified: `HASH160(preimage) == fadc8a4c…` and `HASH160(pubkey) == addfef21…`.
  Consequences: a plain `<sig> <pubkey>` unlock fails, and the preimage cannot
  be derived from the project hash (HASH160 is not reversible), so the caller
  must already know it. `docs/SIGIL.md` has the full stack trace. Do not
  "symmetrize" this macro.
- **Don't try to replay `OP_CHECKSIG` in `bsvz` without a transaction.**
  `verifyScripts` needs `ctx.tx` for signature recovery and otherwise returns
  `MissingTransactionContext` / `MissingChecksigContext`. The Sigil hash
  relationships were therefore checked by computing `HASH160` directly.
- **Don't try to replay `OP_CHECKSIG` in `bsvz` without a transaction.**
  `verifyScripts` needs `ctx.tx` for signature recovery and otherwise returns
  `MissingTransactionContext` / `MissingChecksigContext`. The Sigil hash
  relationships were therefore checked by computing `HASH160` directly.
- **`OP_CHECKLOCKTIMEVERIFY` is not a BSV opcode, so `LOCK` is wrong for this
  protocol.** BSV has no timelock opcode semantics: nLockTime and nSequence are
  transaction-level fields only, and the opcode was never reinstated after
  Genesis. So `LOCK` must not be "modelled" by teaching the simulator about it —
  the macro itself is invalid on Bitcoin SV and should be dropped or reworked.
  `ORDLOCK` is a separate case and *does* work: its prefix/suffix contain no
  `0xb1`, so it never depended on the opcode. Do not lump the two together.
- **`STAS_CONTRACT`/`STAS_LOCK`/`SIGIL_NFT` embed `OP_CHECKSIG`**, which rejects
  the pre-populated `.integer` items with `SimError.TypeMismatch`; they need
  `compileWithUnlockingScript` supplying a signature and pubkey. For `SIGIL_NFT`
  the pubkey is required **twice** — see `docs/SIGIL.md` for the byte-exact
  mainnet reference.
- **`OP_PICK`/`OP_ROLL` depth model**: the simulator honors the popped depth
  (it tracks literal push values in `StackItem.value`). Because a macro is a
  *fragment*, the caller's stack is modeled as unbounded: reaching a depth below
  the modeled items lazily materializes `.integer` items at the bottom
  (`SymbolicStack.ensureDepth`), so `OP_XSWAP[100]` and `PUSHTX_FRAGMENT[10]`
  compile and their reported `max_stack_height` includes the depth they reach.
  Errors are raised for a negative depth, a depth `>= max_stack_elements`, and a
  non‑integer depth. A depth that is not a statically known literal (e.g.
  `OP_DEPTH OP_PICK`) keeps heights correct and yields an `.unknown`‑typed item.
- **Net‑negative macros can still underflow in loops**: macros that only pop
  (`SAFE_DIV`, `RANGE_CHECK`) underflow the 4 pre‑populated items when looped
  (e.g. `LOOP[10]{ SAFE_DIV }` → `SimError`). `OP_XDROP[n]` no longer underflows,
  because `OP_ROLL` materializes the caller items it reaches for. Prefer
  stack‑neutral / stack‑growing macros (`OP_XSWAP`, `OP_XROT`, `OP_HASHCAT`) in
  loop properties.
- **Iterator `<i>` is now supported**: the parser accepts `<i>` both as a loop
  body statement and inside macro argument lists (e.g. `LOOP[n]{ RANGE_CHECK[<i>,100] }`).
  The index runs `0..n-1`; macros requiring `arg >= 1` (e.g. `OP_XSWAP[<i>]`) fail
  on the first iteration (`i=0`). Outside a `LOOP` body, `<i>` is still invalid.
- **`compileComptime` returns dangling slices**: its result lives in a
  stack‑local `FixedBufferAllocator` buffer; never retain/compare it at
  runtime. Use runtime `compile` for assertions.
- **`@intCast` needs an inferable destination type** in arithmetic; bind to a
  typed variable first. `std.fmt.bufPrint` needs `{s}` (not `{}`) for slices.
  See `LESSONS_ZIG.md` for all language gotchas.

## Compile options & hashing
`CompileOptions` (target, `enforce_standardness`, `max_script_size`,
`max_stack_elements`, `max_push_size`, `emit_asm`) is hashed verbatim into the
result hash. Changing any option changes the hash even when bytecode is
identical. Preserve this invariant.

## CI
`.github/workflows/ci.yml` checks out this repo and runs `zig build test` in
Debug and ReleaseSafe. Dependencies are fetched automatically from GitHub by
the Zig package manager (see `build.zig.zon`), so no sibling checkout is
needed. Keep it in sync if dependency URLs/hashes or Zig version change.

## Docs
- `README.md` — project overview, features, macros.
- `docs/` — `blueprint.md`, `dsl_grammar.md`, `macro_reference.md`,
  `article_analysis.md`, `bsvz-macro-instrucciones.md`, `PUSHTX.md`,
  `SIGIL.md` (byte-exact mainnet Sigil reference), and `TESTING.md`
  (coverage + benchmark baselines).
- `LESSONS_ZIG.md` — Zig‑specific and project‑specific lessons (read it when
  something builds but shouldn't, or fails for non‑obvious reasons).

## Commit etiquette
- Keep the working tree clean; commit only intended files (`git status` first).
- Write concise, imperative commit messages matching the existing style
  (e.g. `test: …`, `fix: …`).
- Do not commit secrets or keys. Do not push unless explicitly asked.
