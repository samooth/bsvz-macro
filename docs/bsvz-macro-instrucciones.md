**English** · [Español](bsvz-macro-instrucciones.es.md)

# bsvz-macro Instructions

## What is bsvz-macro

`bsvz-macro` is a wallet-side macro expansion compiler for Bitcoin Script (BSV). It transforms a high-level symbolic language (parameterized macros) into legacy opcode sequences compatible with the original Bitcoin protocol (2009).

**Philosophy:** *"You write the loop once, but emit it many times"* — total determinism, zero-cost abstraction, immutable consensus.

## Requirements

- **Zig 0.16.0** or higher
- Network access (dependencies are downloaded automatically via Zig's package manager from GitHub: `bsvz` and `zig-wallet-toolbox`, pinned by commit in `build.zig.zon`). No sibling repositories need to be cloned and no special directory layout is required.

## Project structure

```
bsvz-macro/
  build.zig
  build.zig.zon
  src/
    lib.zig              # API publica: compile, compileComptime, compileWithTable, ...
    options.zig           # CompileOptions (Target, Era, Network, FeatureSet, LimitSet)
    prelude.zig           # 24 macros canonicos (XSWAP, PUSHTX/PELS, ...)
    bolt.zig              # 7 macros BOLT (b017): covenant suffixes + pay2Proof
    diagnostics.zig       # Diagnostico con SourceLocation
    cli.zig               # CLI ejecutable
    wasm.zig              # Bindings wasm32-freestanding
    lexer/
      token.zig          # Definicion de tokens
      scanner.zig        # Analisis lexico
      error.zig          # Errores del lexer
    parser/
      ast.zig            # Arbol de sintaxis abstracta
      parser.zig         # Parser recursive descent
      error.zig          # Errores del parser
    expander/
      table.zig          # Tabla de macros
      expander.zig       # Expansionor single-pass
      error.zig          # Errores de expansion
    simulator/
      stack.zig          # Modelo simbolico del stack
      engine.zig         # Ejecutor simbolico
      error.zig          # Errores de simulacion
    encoder/
      push.zig           # Minimal push encoding
      asm.zig            # Emision a ASM
      hex.zig            # Emision a hex
    validator/
      bounds.zig         # Limites de consenso/policy
      policy.zig         # Reglas de policy
      error.zig          # Errores de validacion
    bridge/
      bsvz.zig           # Integracion con bsvz ScriptEngine
      wallet.zig         # Integracion con zig-wallet-toolbox
  tests/
    macro_e2e.zig        # Tests end-to-end
    canonical.zig        # Tests de macros canonicas
    stack_sim.zig        # Tests del simulador
    bolt_port_tests.zig  # Tests del port BOLT (b017): goldens sha256 + layouts
    ...                  # (lexer, parser, expander, simulator, validator, flags,
                         #  negative, property, benchmark, bridge, diagnostics,
                         #  user_macros, pushtx_fast, script_engine, helpers,
                         #  test_data, examples)
    fixtures/
      xswap_cases.zig
      loop_cases.zig
  docs/
    blueprint.md         # Especificacion completa
    macro_reference.md   # Referencia de macros
    dsl_grammar.md       # Gramatica formal EBNF
```

## Installation

### 1. Clone the repository

```bash
git clone https://github.com/tu-usuario/bsvz-macro
```

The dependencies (`bsvz`, `zig-wallet-toolbox`) are fetched automatically the
first time you run `zig build`, thanks to Zig's package manager.

### 2. Build

```bash
cd bsvz-macro
zig build
```

### 3. Run tests

```bash
zig build test
```

## Basic usage

### Runtime compilation

```zig
const std = @import("std");
const bsvz_macro = @import("bsvz-macro");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const result = try bsvz_macro.compile(allocator, "OP_XSWAP[3]", .{});
    defer result.deinit(allocator);

    std.debug.print("Bytecode: ", .{});
    for (result.bytecode) |b| {
        std.debug.print("{x:0>2}", .{b});
    }
    std.debug.print("\n", .{});
}
```

### Comptime compilation

```zig
const contract = comptime bsvz_macro.compileComptime(
    "OP_XSWAP 3; LOOP[5]{ OP_<i> OP_DUP OP_MUL }",
    .{ .target = .bsv_mainnet },
) catch unreachable;

// contract.bytecode es un slice comptime, zero-cost en runtime
```

### With ASM output

```zig
const result = try bsvz_macro.compile(allocator, "OP_HASHCAT", .{
    .emit_asm = true,
});
if (result.asm) |asm_str| {
    std.debug.print("ASM: {s}\n", .{asm_str});
}
```

## Available macros

### OP_XSWAP[n]
Swaps the top of the stack with the element at depth n.
```
OP_XSWAP[3]
```
Expansion: `PUSH(2) PICK PUSH(2) ROLL SWAP DROP`

### OP_XDROP[n]
Removes the element at depth n.
```
OP_XDROP[2]
```
Expansion: `PUSH(1) ROLL DROP`

### OP_XROT[n]
Rotates the element at depth n to the top of the stack.
```
OP_XROT[3]
```
Expansion: `PUSH(2) ROLL`

### OP_HASHCAT
Concatenates the top of the stack with its SHA256.
```
OP_HASHCAT
```
Expansion: `DUP SHA256 SWAP CAT`

### IFDUP
Duplicates if the top of the stack is truthy.
```
IFDUP
```

### SAFE_DIV
Safe division (checks divisor != 0).
```
SAFE_DIV
```
Expansion: `SWAP DUP 0NOTEQUAL VERIFY DIV`

### RANGE_CHECK[min, max]
Verifies that the top of the stack is in range.
```
RANGE_CHECK[0, 100]
```

### P2PKH_FROM_PUBKEY
Standard P2PKH (with placeholder hash).
```
P2PKH_FROM_PUBKEY
```

### VERIFY_ALL[n]
Verifies that n booleans are all true.
```
VERIFY_ALL[3]
```

### VERIFY_ANY[n]
Verifies that at least one of n booleans is true.
```
VERIFY_ANY[2]
```

### PUSHTX_FRAGMENT[n]
Helper for building PUSHTX according to WP1605 (nChain, 2021) section 1.2: pick at depth n, duplicate, hash the copy, and concatenate the original with the hash.
```
PUSHTX_FRAGMENT[3]
```

### PUSHTX_TOCANONICAL
[toCanonical] block from WP1605 §1.1: forces s into the range [0, n/2] by replacing s with n-s when s > n/2.

### PUSHTX_CONCATENATIONS
[concatenations] block from WP1605 §1.1: builds the DER structure for (r, s).

### PUSHTX_TODER
[toDER] block from WP1605 §1.1: canonicalizes s and builds the DER structure.

### PUSHTX_SIGN[sighash_flag]
[sign] block from WP1605 §1.1 with the k = a = 1 optimization. The `sighash_flag` parameter is the sighash flag in little-endian format (1 for SIGHASH_ALL, 0x83 for SINGLE|ANYONECANPAY, etc.).
```
PUSHTX_SIGN[1]
```

### PUSHTX_OUTPUTS_REQUEST[item8_hex, items10_11_hex]
[outputsRequest] block from WP1605 §1.3. Both arguments are hexadecimal strings (with or without the `0x` prefix, even length) pushed as raw bytes. `item8_hex` is the 4-byte sequence for item 8 (sequence number), and `items10_11_hex` is the concatenation of items 10 and 11 (locktime and sighash, 8 bytes total).
```
PUSHTX_OUTPUTS_REQUEST[0xffffffff, 0x0000000001000000]
```

### PELS_LOCKING_SCRIPT[sighash_flag, item8_hex, items10_11_hex, pk_b_hash160_hex]
Full Perpetually Enforcing Locking Script from WP1605 §1.3 (Figure 1). Composes `PUSHTX_OUTPUTS_REQUEST` + `PUSHTX_SIGN` + the fixed tail of OP_SWAP / OP_SPLIT / OP_EQUALVERIFY / OP_HASH160 / OP_CHECKSIG. The `pk_b_hash160_hex` argument must decode to exactly 20 bytes.
```
PELS_LOCKING_SCRIPT[1, 0xffffffff, 0x0000000001000000, 0x0102030405060708090a0b0c0d0e0f1011121314]
```

## DSL syntax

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

### Iterator loops

```
LOOP[5]{ OP_<i> OP_ADD }
```

`<i>` is substituted with 0, 1, 2, 3, 4 on each iteration.

### Conditional compilation: 4 orthogonal layers

```
@era(chronicle){ OP_LSHIFTNUM } else { OP_NOP }      // era del protocolo
@has(cat){ OP_CAT } else { OP_NOP }                 // feature de la era
@limit(push, 32MB){ OP_DUP } else { OP_DROP }        // limite efectivo
@network(bsv_mainnet){ OP_DUP } else { OP_DROP }    // red
@standardness(cleanstack){ OP_DUP } else { OP_DROP } // predicado de policy
@compileError("requiere Chronicle")                   // error al expandir
```

The era is auto-detected from `block_height` if set; otherwise it uses the
network default. `@era(X)` implicitly enables all `@has(...)` of that era.
Legacy flags: `@bsv`, `@btc_strict`, `@version[N]` (checked against
`protocol_version`), and `@chronicle` — which now requires the chronicle era
(no longer an alias for `@bsv`).

## Compilation options

```zig
const options = bsvz_macro.CompileOptions{
    .target = .bsv_mainnet,           // .bsv_mainnet, .bsv_testnet, .btc_strict
    .enforce_standardness = true,     // Aplicar reglas de policy
    .max_script_size = 10_000,       // Limite de tamano (consenso: 1GB, policy: 10MB)
    .max_stack_elements = 1_000,     // Max elementos en stack (legacy → limits.stack)
    .max_push_size = 520,            // Max push (policy; Chronicle: 32MB) (legacy → limits.push)
    .emit_asm = false,               // Generar salida ASM
    .network = .bsv_mainnet,          // NUEVO: red (overrides target)
    .era = .chronicle,                // NUEVO: override manual de era
    .block_height = 943_816,          // NUEVO: auto-detecta era
    .protocol_version = 1,           // NUEVO: para @version[N]
    .features = .{},                 // NUEVO: OR-ed con features de la era
    .standardness = .{},             // NUEVO: leido por @standardness(...)
    .limits = .{},                    // NUEVO: leido por @limit(kind, n)
};
```

## bsvz integration

```zig
const bsvz = @import("bsvz");
const bsvz_macro = @import("bsvz-macro");

const expansion = try bsvz_macro.compile(allocator, source, .{});
const script = bsvz.script.Script.init(expansion.bytecode);

// Ejecutar en ScriptEngine
var engine = bsvz.script.engine.ScriptEngine.init(allocator);
const result = try engine.execute(script);
```

## zig-wallet-toolbox integration

```zig
const wallet = @import("zig-wallet-toolbox");
const bsvz_macro = @import("bsvz-macro");

// Anadir output con macro
var builder = bsvz.transaction.Builder.init(allocator);
try bsvz_macro.bridge.wallet.addMacroOutput(
    &builder,
    "OP_HASH160 0x0000000000000000000000000000000000000000 OP_EQUALVERIFY OP_CHECKSIG",
    1000,
    .{},
);
```

## Compilation pipeline

```
Source DSL
    |
    v
[1] Lexer  -> Tokens
    |
    v
[2] Parser -> AST
    |
    v
[3] Expander -> Bytecode plano (con MacroTable)
    |
    v
[4] Simulator -> Stack transitions (validacion simbolica)
    |
    v
[5] Validator -> Bounds + Policy checks
    |
    v
[6] Encoder -> Hex / ASM
```

## Limits and safety

| Limit | Value | Action |
|---|---|---|
| Max tokens per source | 10,000 | Abort |
| Max opcodes after expansion | 1,000,000 | Abort |
| Macro recursion depth | 32 | Abort |
| Maximum LOOP bound | 1,000 | Abort |
| Maximum script size (consensus) | 1 GB | Reject |
| Maximum script size (policy) | 10 MB | Mark non-standard |
| Max stack elements | 1,000 | Reject |
| Max push (policy) | 520 bytes | Reject |
| Max push (Chronicle) | 32 MB | Warning |

## Errors

| Phase | Error | Cause |
|---|---|---|
| Lex | `UnrecognizedToken` | Unrecognized token |
| Lex | `InvalidLiteral` | Malformed literal |
| Parse | `UnexpectedToken` | Unexpected token |
| Parse | `ArityMismatch` | Wrong number of arguments |
| Parse | `InvalidLoopBound` | LOOP requires a positive integer |
| Expand | `UnboundMacro` | Undefined macro |
| Expand | `MacroRecursionDepthExceeded` | Recursion > 32 |
| Expand | `LoopBoundTooLarge` | LOOP[n] with n > 1000 |
| Simulate | `StackUnderflow` | Opcode requires more elements |
| Simulate | `StackOverflow` | Stack exceeds the limit |
| Simulate | `TypeMismatch` | Incompatible types |
| Validate | `ScriptTooLarge` | Script exceeds max_script_size |
| Validate | `StackTooDeep` | Stack exceeds max_stack_elements |
| Validate | `NonStandard` | Does not satisfy policy rules |

## Tests

```bash
# Todos los tests
zig build test

# Tests especificos
zig test src/lib.zig
zig test tests/macro_e2e.zig
zig test tests/canonical.zig
zig test tests/stack_sim.zig
```

## WASM target

```bash
zig build -Dtarget=wasm32-freestanding
```

The core is pure Zig with no network or I/O dependencies, compatible with WASM.

## License

MIT — part of the bsvz / zig-wallet-toolbox ecosystem.
