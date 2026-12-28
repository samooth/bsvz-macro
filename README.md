**English** · [Español](README.es.md)

# bsvz-macro

> **Zero-Cost Macro Assembler for Bitcoin Script (BSV)**  
> *"You write the loop once, but emit it many times"*

[![Zig](https://img.shields.io/badge/Zig-0.16.0%20%7C%200.17.0%20%7C%20master-orange.svg)](https://ziglang.org)
[![BSV](https://img.shields.io/badge/BSV-Chronicle%20ready-green.svg)](https://bsvblockchain.org)
[![License](https://img.shields.io/badge/License-Open%20BSV-blue.svg)](LICENSE)

`bsvz-macro` is a **wallet-side macro expansion compiler** for Bitcoin Script (BSV). It transforms a high-level symbolic language (parameterized macros) into legacy opcode sequences compatible with the original Bitcoin protocol (2009). The node never sees a macro; it only sees flat, acyclic, deterministic bytecode.

## Philosophy

| Principle | Description |
|---|---|
| **Totality** | Every expansion is finite, bounded, and terminates |
| **Hygiene** | Each macro operates in isolated scope — no leaks, no shadowing |
| **Zero-Cost** | Macros add zero runtime overhead |
| **Consensus Compatible** | Output is bit-for-bit identical to hand-written Script |
| **Auditability** | Source macro + params → reproducible bytecode |
| **Fail-Fast** | Better not to emit than to emit invalid bytecode |

## Inspiration

This project is a direct implementation of the ideas presented in the article [**"Macro Expansion in Bitcoin Script"**](https://singulargrit.substack.com/p/macro-expansion-in-bitcoin-script) published on Substack. The article formalizes Bitcoin Script as a two-stack pushdown automaton (2PDA) — computationally equivalent to a Turing machine when all control flow is statically bounded and unrolled at compile time — and proposes a wallet-side macro expansion compiler that transforms high-level symbolic macros into flat, acyclic, deterministic legacy opcode sequences.

> *"You write the loop once, but emit it many times — fully expanded, and verifiable by the node interpreter as a static script."*

The article establishes the theoretical foundation (stack algebra, pre/postconditions, macro hygiene, boundedness) that `bsvz-macro` implements in Zig. For a detailed analysis of the original article, see [`docs/article_analysis.md`](docs/article_analysis.md).

For a business-oriented overview, see the [FAQ](docs/FAQ.md).

## Features

- **51 registered macros**: **24 canonical** — `OP_XSWAP`, `OP_XDROP`, `OP_XROT`, `OP_HASHCAT`, `IFDUP`, `SAFE_DIV`, `RANGE_CHECK`, `P2PKH_FROM_PUBKEY`, `VERIFY_ALL`, `VERIFY_ANY`, plus the full PUSHTX (WP1605) family: `PUSHTX_FRAGMENT`, `PUSHTX_TOCANONICAL(_FAST)`, `PUSHTX_CONCATENATIONS(_FAST)`, `PUSHTX_TODER(_FAST)`, `PUSHTX_SIGN(_FAST)`, `PUSHTX_SIGN_BIT_SHIFT`, `PUSHTX_OUTPUTS_REQUEST(_FAST)`, `PELS_LOCKING_SCRIPT(_FAST)`, `PELS_LOCKING_SCRIPT_BIT_SHIFT` — **7 BOLT (b017)** contract macros, and **17 template** protocol macros (`INSCRIPTION`, `LOCK`, `BSV21_*`, `BSV20_*`, `MAP_*`, `ORDLOCK`, `B_ENCODE`, `OPNS_*`, `BCAT_*`, `SIGIL_NFT`, `AIP_ENCODE`, `SIGMA_ENCODE`, `STAS_*`)
- **BOLT (b017) contract macros**: the full covenant suffixes of the BSV layer-1 token protocol — `BOLT_SMB_LOCK_SUFFIX` / `BOLT_SMB_UNLOCK_SUFFIX` (fungible `SimpleMultiBOLT`, 5103/414 bytes), `BOLT_MS_LOCK_SUFFIX` (identity NFT `MinSimpleBOLT`, 1113 bytes), the composed locks `BOLT_SMB_LOCK[11 args]` / `BOLT_MS_LOCK[6 args]`, and the `pay2Proof` pair `BOLT_P2P_LOCK[pkh]` / `BOLT_P2P_UNLOCK[sig, pubkey]` — each suffix byte-faithful and golden-tested against the sha256 fingerprints in the b017 `REGISTRY`
- **CLI**: `zig build run -- <source>` — hex/JSON output, full `CompileOptions` flags (see [CLI](#cli))
- **Loop unrolling**: `LOOP[n]{ body }` with iterator substitution `<i>`
- **Conditional compilation, 4 orthogonal layers**: eras (`@era(chronicle)`),
  features (`@has(cat)`, `@has(substr)`, `@has(otda)`, ...), limits
  (`@limit(push, 32MB)`), networks (`@network(bsv_mainnet)`), plus
  `@standardness(flag)` predicates, `@compileError("msg")`, and legacy
  `@bsv` / `@chronicle` / `@btc_strict` / `@version[n]`
- **Symbolic stack simulator**: Validates stack transitions before emission
- **Bounds & policy validation**: Enforces consensus and standardness rules
- **Dual mode**: `compile()` (runtime) and `compileComptime()` (zero-cost at build time)
- **Real bsvz integration**: Uses `bsvz` ScriptEngine, ASM encoder, and transaction builder directly — **no mocks, no stubs**

## Quick Start

```zig
const bsvz_macro = @import("bsvz-macro");

// Runtime compilation
const result = try bsvz_macro.compile(allocator, "OP_XSWAP[3]", .{});
defer result.deinit(allocator);

// Comptime compilation — zero runtime cost
const contract = comptime bsvz_macro.compileComptime(
     "LOOP[5]{ <i> OP_DUP OP_MUL }",
    .{ .target = .bsv_mainnet },
) catch unreachable;
```

## CLI

`zig build` installs a native binary at `zig-out/bin/bsvz-macro` (also runnable
via `zig build run -- <args>`):

```bash
# Compile a file, hex bytecode to stdout
bsvz-macro script.bsv

# From stdin, era-gated Chronicle opcodes
echo 'OP_LSHIFTNUM' | bsvz-macro --era chronicle -

# Structured JSON result
bsvz-macro --json --emit-asm script.bsv

# Full CompileOptions surface
bsvz-macro --network bsv_mainnet --block-height 950000 \
  --features cat,split --standardness cleanstack \
  --emit-asm --asm-out out.asm -o out.hex script.bsv
```

Every `CompileOptions` field maps to a flag: `--target`, `--network`, `--era`,
`--block-height`, `--protocol-version`, `--tx-version`, `--features`
(`+name`/`-name` toggles), `--standardness`, `--max-script-size`,
`--max-stack-elements`, `--max-push-size`, `--max-opcodes`,
`--(no-)enforce-standardness`, `--(no-)emit-asm`, `--verbose`/`-v`,
`--output`/`-o`, `--asm-out`, `--json`. Exit codes: 0 ok, 1 compile error
(diagnostics on stderr), 2 usage error.

## Installation

### Prerequisites

- [Zig 0.16.0 or 0.17.0 (also tested against master)](https://ziglang.org/download/)
- Network access (dependencies are fetched automatically by the Zig package manager)

### Dependencies

`bsvz` and `zig-wallet-toolbox` are fetched from GitHub as pinned Git archives
(see `build.zig.zon`). No manual checkout or sibling-directory layout is
required — `zig build` downloads them on first use and caches them.

### Build

```bash
zig build
zig build test
```

## Usage

### Compile a Macro

```zig
const std = @import("std");
const bsvz_macro = @import("bsvz-macro");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const result = try bsvz_macro.compile(allocator, "OP_HASHCAT", .{
        .emit_asm = true,
    });
    defer result.deinit(allocator);

    std.debug.print("Bytecode: ", .{});
    for (result.bytecode) |b| std.debug.print("{x:0>2}", .{b});
    std.debug.print("\nASM: {s}\n", .{result.asm.?});
    std.debug.print("Max stack: {}\n", .{result.max_stack_height});
    std.debug.print("Standard: {}\n", .{result.is_standard});
}
```

### Loop Unrolling

```zig
const result = try bsvz_macro.compile(allocator,
    "LOOP[3]{ <i> OP_ADD }", .{});
// Expands to: OP_0 OP_ADD OP_1 OP_ADD OP_2 OP_ADD
```

### Conditional Compilation

```zig
const result = try bsvz_macro.compile(allocator,
    "@bsv{ OP_CAT } else { OP_NOP }", .{});
```

### Integration with bsvz ScriptEngine

```zig
const bsvz = @import("bsvz");
const expansion = try bsvz_macro.compile(allocator, source, .{});
const script = bsvz.script.Script.init(expansion.bytecode);

var engine = bsvz.script.engine.ScriptEngine.init(allocator);
const exec_result = try engine.execute(script);
```

### Integration with zig-wallet-toolbox

```zig
const bsvz_macro = @import("bsvz-macro");

// Add a macro-generated output to a transaction
var builder = bsvz.transaction.Builder.init(allocator);
try bsvz_macro.bridge.wallet.addMacroOutput(
    &builder,
    "OP_HASH160 0x0000...0000 OP_EQUALVERIFY OP_CHECKSIG",
    1000,
    .{},
);
```

## Architecture

```
Source DSL
    |
    v
[Lexer]     → Tokens
    |
    v
[Parser]    → AST
    |
    v
[Expander]  → Bytecode (via MacroTable)
    |
    v
[Simulator] → Stack transitions (symbolic)
    |
    v
[Validator] → Bounds + Policy checks
    |
    v
[Encoder]   → Hex / ASM
```

## Available Macros

| Macro | Arity | Stack Effect | Expansion |
|---|---|---|---|
| `OP_XSWAP[n]` | 1 | `[..., xn, ..., x0]` → `[..., x0, ..., xn]` | `ROLL(n-2)` repeated `(n-2)` times, then `ROLL(n-1)` |
| `OP_XDROP[n]` | 1 | `[..., x0, xn]` → `[...]` | `PUSH(n-1) ROLL DROP` |
| `OP_XROT[n]` | 1 | `[..., x0, xn]` → `[xn, ..., x0]` | `PUSH(n-1) ROLL` |
| `OP_HASHCAT` | 0 | `[x]` → `[SHA256(x) \|\| x]` | `DUP SHA256 SWAP CAT` |
| `IFDUP` | 0 | `[x]` → `[x]` or `[x, x]` | `DUP IF { DUP } ENDIF` |
| `SAFE_DIV` | 0 | `[a, b]` → `[a / b]` | `DUP 0NOTEQUAL VERIFY DIV` |
| `RANGE_CHECK[min,max]` | 2 | `[x]` → `[]` | `DUP min GE SWAP max LE BOOLAND VERIFY` |
| `P2PKH_FROM_PUBKEY` | 0 | `[sig, pubkey]` → `[]` | `DUP HASH160 <20b> EQUALVERIFY CHECKSIG` |
| `VERIFY_ALL[n]` | 1 | `[b1...bn]` → `[]` | `BOOLAND...VERIFY` |
| `VERIFY_ANY[n]` | 1 | `[b1...bn]` → `[]` | `BOOLOR...VERIFY` |
| `PUSHTX_FRAGMENT[n]` | 1 | `[..., xn]` → `[..., xn, xn \|\| HASH256(xn)]` | `PICK DUP HASH256 CAT` |
| `PUSHTX_TOCANONICAL` | 0 | `[s]` → `[s' ∈ [0, n/2]]` | `DUP n/2 GT IF n SWAP SUB ENDIF` |
| `PUSHTX_TOCANONICAL_FAST` | 0 | `[s]` → `[s' ∈ [0, n/2]]` | `DUP n/2 GT IF n SWAP SUB ENDIF` (byte-identical; `n` literal) |
| `PUSHTX_CONCATENATIONS` | 0 | `[r, s]` → `[DER(r,s)]` | `SIZE DUP 0x24 ADD 0x30 SWAP CAT 0x0220\|\|Gx\|\|02 CAT SWAP CAT SWAP CAT` |
| `PUSHTX_CONCATENATIONS_FAST` | 0 | `[r, s]` → `[DER(r,s)]` | same, but `0x0220\|\|Gx\|\|02` is built from `Gx` on the alt stack |
| `PUSHTX_TODER` | 0 | `[r, s]` → `[DER(r,s)]` | `PUSHTX_TOCANONICAL PUSHTX_CONCATENATIONS` |
| `PUSHTX_TODER_FAST` | 0 | `[r, s]` → `[DER(r,s)]` | `PUSHTX_TOCANONICAL_FAST` + reverse + `PUSHTX_CONCATENATIONS_FAST` |
| `PUSHTX_SIGN[sighash]` | 1 | `[z]` → `[sig\|\|sighash\|\|Gcomp]` | `HASH256 Gx ADD n MOD PUSHTX_TODER <sighash> CAT Gcomp CAT` |
| `PUSHTX_SIGN_FAST[sighash]` | 1 | `[z]` → `[sig\|\|sighash\|\|Gcomp]` | `HASH256 Gx DUP TOALTSTACK ADD n MOD PUSHTX_TODER_FAST <sighash> CAT Gcomp CAT` (byte-identical to `PUSHTX_SIGN`) |
| `PUSHTX_OUTPUTS_REQUEST[item8, items10_11]` | 2 | `[..., H, F]` → `[..., F, H, HASH256(H), ...]` | `2DUP HASH256 SWAP <item8> CAT SWAP CAT <items10_11> CAT` |
| `PUSHTX_OUTPUTS_REQUEST_FAST[item8, items10_11]` | 2 | (byte-identical output) | `2DUP CAT TOALTSTACK SWAP CAT HASH256 <item8> SWAP CAT FROMALTSTACK SWAP CAT CAT <items10_11> CAT` (WP1605 §1.4 alt-stack optimisation) |
| `PUSHTX_SIGN_BIT_SHIFT[security, sighash]` | 2 | `[..., z]` → `[..., z, <sig>]` | `push security OP_RSHIFT push <prefix‖R‖0x0220> SWAP CAT push sighash CAT push P CHECKSIG` |
| `PELS_LOCKING_SCRIPT[sighash, item8, items10_11, pk_b_hash160]` | 4 | (full PELS script) | `[outputsRequest] [sign] OP_CHECKSIGVERIFY OP_SWAP 0x68 SPLIT NIP SWAP 0x8 SPLIT SWAP CAT EQUALVERIFY DUP HASH160 <H(PK_B)> EQUALVERIFY OP_CHECKSIG` |
| `PELS_LOCKING_SCRIPT_FAST[sighash, item8, items10_11, pk_b_hash160]` | 4 | (full PELS script, alt-stack) | `[outputsRequest_FAST] [sign] OP_CHECKSIGVERIFY OP_SWAP 0x68 SPLIT NIP SWAP 0x8 SPLIT SWAP CAT EQUALVERIFY DUP HASH160 <H(PK_B)> EQUALVERIFY OP_CHECKSIG` |
| `PELS_LOCKING_SCRIPT_BIT_SHIFT[security, sighash, item8, items10_11, pk_b_hash160]` | 5 | (full PELS script, bit-shift) | `[outputsRequest] [sign_bit_shift] OP_CHECKSIGVERIFY OP_SWAP 0x68 SPLIT NIP SWAP 0x8 SPLIT SWAP CAT EQUALVERIFY DUP HASH160 <H(PK_B)> EQUALVERIFY OP_CHECKSIG` |
| `BOLT_SMB_LOCK_SUFFIX` | 0 | n/a | the b017 `SimpleMultiBOLT` covenant suffix (5103 B, golden sha256 `368c45fd…`) |
| `BOLT_SMB_UNLOCK_SUFFIX` | 0 | n/a | the b017 `SimpleMultiBOLT` unlock suffix (414 B, golden sha256 `1b826327…`) |
| `BOLT_MS_LOCK_SUFFIX` | 0 | n/a | the b017 `MinSimpleBOLT` covenant suffix (1113 B, golden sha256 `2892679d…`) |
| `BOLT_SMB_LOCK[b, bc, pkh, pkhc1, pkhc2, ogp, txo, idx, parent, gp, issuer]` | 11 | n/a (lock assembly) | 11 hex data pushes (16/16/20/20/20/36/1/1/36/36/33 B) + `BOLT_SMB_LOCK_SUFFIX` |
| `BOLT_MS_LOCK[pkh, issuer, pkhc, txo, parent, gp]` | 6 | n/a (lock assembly) | 6 hex data pushes (20/33/20/1/36/36 B) + `BOLT_MS_LOCK_SUFFIX` |
| `BOLT_P2P_LOCK[pkh]` | 1 | n/a | `0x02b017 OP_EQUALVERIFY OP_DUP OP_HASH160 <pkh> OP_EQUALVERIFY OP_CHECKSIG` |
 | `BOLT_P2P_UNLOCK[sig, pubkey]` | 2 | n/a | `<sig> <pubkey> 0x02b017` |
 | `STAS_CONTRACT[issuer_pkh, schema]` | 2 | n/a | `OP_DUP OP_HASH160 <pkh> OP_EQUALVERIFY OP_CHECKSIG OP_RETURN <schema>` |
 | `STAS_LOCK[dest_pkh, redemption_pkh, symbol, data, splittable]` | 5 | n/a | STAS v2 covenant template + symbol + optional data + splittable flag |
 | `STAS_SEGMENT[satoshis, pubkey]` | 2 | n/a | `<satoshis> <compressed_pubkey>` |
 | `STAS_FUNDING[index, txid]` | 2 | n/a | `<index> <reversed_txid>` |
 | `STAS_UNLOCK_VERSION[version]` | 1 | n/a | `<version 0..5>` |
 | `STAS_PREIMAGE[hex]` | 1 | n/a | `<preimage_push>` |
 | `STAS_SIG[hex]` | 1 | n/a | `<der_sig_push>` |
 | `STAS_PUBKEY[hex]` | 1 | n/a | `<compressed_pubkey_push>` |
 | `INSCRIPTION[content_type, data]` | 2 | n/a | `OP_0 OP_IF "ord" OP_1 <content_type> <data> OP_ENDIF` |
 | `INSCRIPTION_FULL[envelope, content_type, suffix, flags]` | 4 | n/a | custom envelope + `OP_0 OP_IF "ord" OP_1 <content_type> <data> OP_ENDIF OP_RETURN <suffix> <flags>` |
 | `LOCK[pkh_hex, block_height]` | 2 | n/a | **Invalid on BSV** — `OP_CHECKLOCKTIMEVERIFY` was never reinstated after Genesis; BSV has transaction-level nLockTime only. Drop or rework. |
 | `BSV21_DEPLOY[symbol, decimals, max_supply]` | 3 | n/a | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-21","op":"deploy","sym":"<symbol>","dec":"<decimals>","max":"<max_supply>"} OP_ENDIF` |
 | `BSV21_TRANSFER[token_id, amount]` | 2 | n/a | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-21","op":"transfer","id":"<token_id>","amt":"<amount>"} OP_ENDIF` |
 | `BSV21_BURN[token_id, amount]` | 2 | n/a | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-21","op":"burn","id":"<token_id>","amt":"<amount>"} OP_ENDIF` |
 | `BSV20_DEPLOY[tick, max_supply, decimals, mint_limit]` | 4 | n/a | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-20","op":"deploy","tick":"<tick>","max":"<max_supply>","lim":"<mint_limit>","dec":"<decimals>"} OP_ENDIF` |
 | `BSV20_MINT[tick, amount]` | 2 | n/a | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-20","op":"mint","tick":"<tick>","amt":"<amount>"} OP_ENDIF` |
 | `BSV20_TRANSFER[tick, amount]` | 2 | n/a | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-20","op":"transfer","tick":"<tick>","amt":"<amount>"} OP_ENDIF` |
 | `MAP_SET[key, value]` | 2 | n/a | `OP_RETURN <MAP_PREFIX> "SET" <key> <value>` |
 | `MAP_DEL[key]` | 1 | n/a | `OP_RETURN <MAP_PREFIX> "DEL" <key>` |
 | `ORDLOCK[pkh_hex, covenant_pkh_hex, block_height]` | 3 | n/a | `OP_DUP OP_HASH160 <pkh> OP_EQUALVERIFY OP_1NEGATE OP_CHECKLOCKTIMEVERIFY OP_DROP OP_HASH160 <covenant_pkh> OP_EQUALVERIFY OP_CHECKSIG` |
 | `B_ENCODE[payload_hex, content_type, charset, filename]` | 4 | n/a | `OP_RETURN <B_PREFIX> <payload> <content_type> <charset> <filename>` |
 | `OPNS_LOCK[claimed_hex, domain, pow_hex]` | 3 | n/a | `<OPNS_CONTRACT> OP_RETURN OP_0 <genesis_outpoint> <claimed> <domain> <pow> <state_len>` |
 | `OPNS_INSCRIBE[name, owner_script_hex]` | 2 | n/a | `<owner_script> OP_0 OP_IF "ord" OP_1 "application/op-ns" OP_0 <name> OP_ENDIF OP_RETURN "1opNS..." <genesis_outpoint>` |
 | `BCAT_HEADER[info, mime, charset, filename, flag, txids_hex]` | 6 | n/a | `OP_RETURN <BCAT_NAMESPACE> <info> <mime> <charset> <filename> <flag> <TX1> <TX2> ...` |
 | `BCAT_PART[data_hex]` | 1 | n/a | `OP_RETURN <BCAT_PART_NAMESPACE> <raw_data>` |
 | `SIGIL_NFT[project_hash_hex, p2pkh_hash_hex, metadata_json]` | 3 | n/a | `OP_HASH160 <project_hash> OP_EQUALVERIFY OP_DUP OP_HASH160 <p2pkh_hash> OP_EQUALVERIFY OP_CHECKSIG OP_RETURN <metadata_json>` (verified byte-exact vs a mainnet mint and spend; the unlock must push `sig, pubkey, preimage` where the 32-byte preimage hashes to `project_hash_hex` — see [`docs/SIGIL.md`](docs/SIGIL.md)) |
 | `AIP_ENCODE[method, address, payload_hex]` | 3 | n/a | `<AIP_PREFIX> <method> <address> <payload>` |
 | `SIGMA_ENCODE[protocol, address, payload_hex, type]` | 4 | n/a | `<SIGMA_PREFIX> <protocol> <address> <payload> <type>` |

## DSL Grammar

```ebnf
script      ::= statement (";" statement)* ";"?
statement   ::= opcode
              | macro "[" args "]" ["{" body "}"]
              | "LOOP" "[" integer "]" "{" body "}"
              | "@" flag ["(" args ")"] "{" body "}" ["else" "{" body "}"]
              | "@compileError" "(" string ")"

opcode      ::= "OP_" IDENT
args        ::= arg ("," arg)*
arg         ::= integer | string | opcode | "<i>"
body        ::= statement (";" statement)* ";"?
flag        ::= "era" "(" era ")"
              | "has" "(" feature ")"
              | "limit" "(" kind "," magnitude ")"
              | "network" "(" network ")"
              | "standardness" "(" std_flag ")"
              | "version" "[" integer "]"
              | "bsv" | "chronicle" | "btc_strict"
era         ::= "satoshi" | "bip" | "bch" | "bsv_pre_genesis" | "genesis" | "chronicle"
kind        ::= "push" | "script" | "opcodes" | "stack"
network     ::= "btc_mainnet" | "btc_testnet" | "bch_mainnet" | "bch_testnet"
              | "bsv_mainnet" | "bsv_testnet" | "bsv_regtest"
std_flag    ::= "dersig" | "low_s" | "forkid" | "cleanstack" | "nulldummy"
              | "sigpushonly" | "minimaldata" | "minimalif"
```

All flags are pure predicates over `CompileOptions` (era auto-derived from
`block_height` when provided, feature set derived from the era). A dead
branch is discarded wholesale; `@compileError` inside it never fires.

## Safety Limits

| Limit | Value |
|---|---|
| Max tokens per source | 10,000 |
| Max opcodes post-expansion | 1,000,000 |
| Macro recursion depth | 32 |
| Max loop bound | 1,000 |
| Script size (consensus) | 1 GB |
| Script size (policy) | 10 MB |
| Stack elements | 1,000 |
| Push size (policy) | 520 B |
| Push size (Chronicle) | 32 MB |

## API Reference

```zig
/// Compile source macro to bytecode (runtime)
pub fn compile(allocator, source, options) MacroError!MacroExpansion;

/// Compile source macro to bytecode (comptime — zero runtime cost)
pub fn compileComptime(source, options) MacroError!MacroExpansion;

/// Validate stack transitions symbolically
pub fn validateStack(allocator, bytecode, expected_pre, expected_post) MacroError!void;

/// Bytecode → ASM
pub fn toAsm(allocator, bytecode) ![]const u8;

/// ASM → Bytecode
pub fn fromAsm(allocator, asm_source) MacroError![]const u8;
```

## CompileOptions

```zig
pub const CompileOptions = struct {
    target: Target = .bsv_mainnet,          // legacy; maps to network
    network: ?Network = null,               // overrides target when set
    era: ?Era = null,                       // overrides block_height detection
    block_height: ?u32 = null,               // auto-derives era
    protocol_version: u32 = 1,              // @version[N] compares against this
    tx_version: u32 = 1,                    // Chronicle features (nVersion > 1)
    features: FeatureSet = .{},             // OR-ed with era-derived features
    standardness: StandardnessFlags = .{},  // read by @standardness(...)
    limits: LimitSet = .{},                  // read by @limit(kind, n)
    enforce_standardness: bool = true,
    max_script_size: u32 = 10_000,          // legacy; overrides limits.script
    max_stack_elements: u16 = 1_000,        // legacy; overrides limits.stack
    max_push_size: u16 = 520,               // legacy; overrides limits.push
    emit_asm: bool = false,
};
```

Effective values resolve as `network ?? Network.fromTarget(target)`,
`era ?? eraFromBlockHeightForNetwork(block_height, network) ??
defaultEraForNetwork(network)` (height→era is network-aware: BTC caps at
`bip`, BCH at `bch`), and `features ∪ featuresForEra(era)`. The whole struct
is hashed verbatim into the result hash — changing any option changes the
hash even when the bytecode is identical.

## Testing

```bash
# All tests
zig build test

# Specific test suites
zig test src/lib.zig
zig test tests/macro_e2e.zig
zig test tests/canonical.zig
zig test tests/stack_sim.zig
```

## WASM Target

The core is pure Zig with no network or I/O dependencies, so it compiles to a
self-contained wasm32-freestanding module (~70 KB, zero imports, no libc).

```bash
zig build wasm
# -> zig-out/wasm/bsvz_macro.wasm
```

JS bindings live in `web/` (ESM + TypeScript types):

```js
import { load } from "./web/bsvz-macro.js";

const m = await load("./zig-out/wasm/bsvz_macro.wasm");
const result = m.compile("SAFE_DIV", { emitAsm: true });
// result: { bytecode: Uint8Array, asmText, hash, opcodeCount,
//           byteLength, maxStackHeight, isStandard }
```

Run the Node smoke test against the built artifact:

```bash
zig build wasm && node web/test/smoke.mjs
```

The wasm module graph intentionally excludes `zig-wallet-toolbox` (it is not
referenced by the macro compiler); only `bsvz` is imported.

## Related Projects

| Project | Description |
|---|---|
| [bsvz](https://github.com/samooth/bsvz) | BSV foundation library for Zig |
| [zig-wallet-toolbox](https://github.com/samooth/zig-wallet-toolbox) | Wallet toolkit for BSV |
| [ts-sdk](https://github.com/bsv-blockchain/ts-sdk) | TypeScript BSV SDK |
| [go-sdk](https://github.com/bsv-blockchain/go-sdk) | Go BSV SDK |

## License

This project is licensed under the **Open BSV License**.

The Open BSV License is a modified form of the MIT license that grants full rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell the software, with the following conditions:

1. The copyright notice and license text must be included in all copies or substantial portions.
2. **The software, and any software derived from it, must only be used on the BSV Blockchains** (mainnet and testnets).

This license is inherited from the upstream [`bsvz`](https://github.com/opldotdev/bsvz) dependency, which is released under the Open BSV License. See [LICENSE](LICENSE) for the full text.

> **Note:** The Open BSV License is not OSI-approved. It is a blockchain-specific license designed to prevent unauthorized use on competing blockchains while maintaining open-source accessibility within the BSV ecosystem.
