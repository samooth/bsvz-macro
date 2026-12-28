[English](README.md) · **Español**

# bsvz-macro

> **Ensamblador de macros de costo cero para Bitcoin Script (BSV)**  
> *"Escribes el bucle una vez, pero lo emites muchas veces"*

[![Zig](https://img.shields.io/badge/Zig-0.16.0%20%7C%200.17.0%20%7C%20master-orange.svg)](https://ziglang.org)
[![BSV](https://img.shields.io/badge/BSV-Chronicle%20ready-green.svg)](https://bsvblockchain.org)
[![License](https://img.shields.io/badge/License-Open%20BSV-blue.svg)](LICENSE)

`bsvz-macro` es un **compilador de expansión de macros del lado de la billetera (wallet-side)** para Bitcoin Script (BSV). Transforma un lenguaje simbólico de alto nivel (macros parametrizadas) en secuencias de opcodes heredados compatibles con el protocolo Bitcoin original (2009). El nodo nunca ve una macro; solo ve bytecode plano, acíclico y determinista.

## Filosofía

| Principio | Descripción |
|---|---|
| **Totalidad** | Toda expansión es finita, acotada y termina |
| **Higiene** | Cada macro opera en un ámbito aislado — sin fugas, sin sombreado |
| **Costo cero** | Las macros no añaden sobrecarga en tiempo de ejecución |
| **Compatible con consenso** | La salida es bit a bit idéntica a Script escrito a mano |
| **Auditabilidad** | Macro fuente + parámetros → bytecode reproducible |
| **Fallo rápido** | Mejor no emitir que emitir bytecode inválido |

## Inspiración

Este proyecto es una implementación directa de las ideas presentadas en el artículo [**"Macro Expansion in Bitcoin Script"**](https://singulargrit.substack.com/p/macro-expansion-in-bitcoin-script) publicado en Substack. El artículo formaliza Bitcoin Script como un autómata de pila con dos pilas (2PDA) — computacionalmente equivalente a una máquina de Turing cuando todo el flujo de control está acotado estáticamente y desenrollado en tiempo de compilación — y propone un compilador de expansión de macros del lado de la billetera que transforma macros simbólicas de alto nivel en secuencias planas, acíclicas y deterministas de opcodes heredados.

> *"Escribes el bucle una vez, pero lo emites muchas veces — totalmente expandido y verificable por el intérprete del nodo como un script estático."*

El artículo establece la base teórica (álgebra de pila, pre/postcondiciones, higiene de macros, acotación) que `bsvz-macro` implementa en Zig. Para un análisis detallado del artículo original, consulta [`docs/article_analysis.es.md`](docs/article_analysis.es.md).

Para una visión orientada a negocio, consulta el [FAQ](docs/FAQ.es.md).

## Características

- **51 macros registradas**: **24 canónicas** — `OP_XSWAP`, `OP_XDROP`, `OP_XROT`, `OP_HASHCAT`, `IFDUP`, `SAFE_DIV`, `RANGE_CHECK`, `P2PKH_FROM_PUBKEY`, `VERIFY_ALL`, `VERIFY_ANY`, además de toda la familia PUSHTX (WP1605): `PUSHTX_FRAGMENT`, `PUSHTX_TOCANONICAL(_FAST)`, `PUSHTX_CONCATENATIONS(_FAST)`, `PUSHTX_TODER(_FAST)`, `PUSHTX_SIGN(_FAST)`, `PUSHTX_SIGN_BIT_SHIFT`, `PUSHTX_OUTPUTS_REQUEST(_FAST)`, `PELS_LOCKING_SCRIPT(_FAST)`, `PELS_LOCKING_SCRIPT_BIT_SHIFT` — **7 macros de contrato BOLT (b017)** y **17 macros de protocolo de plantilla** (`INSCRIPTION`, `LOCK`, `BSV21_*`, `BSV20_*`, `MAP_*`, `ORDLOCK`, `B_ENCODE`, `OPNS_*`, `BCAT_*`, `SIGIL_NFT`, `AIP_ENCODE`, `SIGMA_ENCODE`, `STAS_*`)
- **Macros de contrato BOLT (b017)**: los sufijos completos de covenant del protocolo de tokens de capa 1 de BSV — `BOLT_SMB_LOCK_SUFFIX` / `BOLT_SMB_UNLOCK_SUFFIX` (`SimpleMultiBOLT` fungible, 5103/414 bytes), `BOLT_MS_LOCK_SUFFIX` (NFT de identidad `MinSimpleBOLT`, 1113 bytes), los bloqueos compuestos `BOLT_SMB_LOCK[11 args]` / `BOLT_MS_LOCK[6 args]` y el par `pay2Proof` `BOLT_P2P_LOCK[pkh]` / `BOLT_P2P_UNLOCK[sig, pubkey]` — cada sufijo fiel byte a byte y verificado con pruebas doradas contra las huellas sha256 del `REGISTRY` de b017
- **CLI**: `zig build run -- <source>` — salida hex/JSON, todas las banderas de `CompileOptions` (ver [CLI](#cli))
- **Desenrollado de bucles**: `LOOP[n]{ body }` con sustitución del iterador `<i>`
- **Compilación condicional, 4 capas ortogonales**: eras (`@era(chronicle)`),
  características (`@has(cat)`, `@has(substr)`, `@has(otda)`, ...), límites
  (`@limit(push, 32MB)`), redes (`@network(bsv_mainnet)`), más
  predicados `@standardness(flag)`, `@compileError("msg")` y los heredados
  `@bsv` / `@chronicle` / `@btc_strict` / `@version[n]`
- **Simulador simbólico de pila**: valida las transiciones de pila antes de la emisión
- **Validación de límites y políticas**: aplica las reglas de consenso y de estandarización
- **Doble modo**: `compile()` (en tiempo de ejecución) y `compileComptime()` (costo cero en tiempo de compilación)
- **Integración real con bsvz**: usa directamente `bsvz` ScriptEngine, el codificador ASM y el constructor de transacciones — **sin mocks, sin stubs**

## Inicio rápido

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

`zig build` instala un binario nativo en `zig-out/bin/bsvz-macro` (también ejecutable
mediante `zig build run -- <args>`):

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

Cada campo de `CompileOptions` se corresponde con una bandera: `--target`, `--network`, `--era`,
`--block-height`, `--protocol-version`, `--tx-version`, `--features`
(alternativas `+name`/`-name`), `--standardness`, `--max-script-size`,
`--max-stack-elements`, `--max-push-size`, `--max-opcodes`,
`--(no-)enforce-standardness`, `--(no-)emit-asm`, `--verbose`/`-v`,
`--output`/`-o`, `--asm-out`, `--json`. Códigos de salida: 0 correcto, 1 error de compilación
(diagnósticos en stderr), 2 error de uso.

## Instalación

### Requisitos previos

- [Zig 0.16.0 o 0.17.0 (también probado contra master)](https://ziglang.org/download/)
- Acceso a la red (las dependencias las descarga automáticamente el gestor de paquetes de Zig)

### Dependencias

`bsvz` y `zig-wallet-toolbox` se descargan de GitHub como archivos Git fijados
(ver `build.zig.zon`). No se requiere una descarga manual ni una disposición de directorios hermanos —
`zig build` los descarga en el primer uso y los almacena en caché.

### Compilación

```bash
zig build
zig build test
```

## Uso

### Compilar una macro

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

### Desenrollado de bucles

```zig
const result = try bsvz_macro.compile(allocator,
    "LOOP[3]{ <i> OP_ADD }", .{});
// Expands to: OP_0 OP_ADD OP_1 OP_ADD OP_2 OP_ADD
```

### Compilación condicional

```zig
const result = try bsvz_macro.compile(allocator,
    "@bsv{ OP_CAT } else { OP_NOP }", .{});
```

### Integración con bsvz ScriptEngine

```zig
const bsvz = @import("bsvz");
const expansion = try bsvz_macro.compile(allocator, source, .{});
const script = bsvz.script.Script.init(expansion.bytecode);

var engine = bsvz.script.engine.ScriptEngine.init(allocator);
const exec_result = try engine.execute(script);
```

### Integración con zig-wallet-toolbox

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

## Arquitectura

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

## Macros disponibles

| Macro | Aridad | Efecto en la pila | Expansión |
|---|---|---|---|
| `OP_XSWAP[n]` | 1 | `[..., x0, xn]` → `[..., xn, x0]` | `PUSH(n-1) PICK PUSH(n-1) ROLL SWAP DROP` |
| `OP_XDROP[n]` | 1 | `[..., x0, xn]` → `[...]` | `PUSH(n-1) ROLL DROP` |
| `OP_XROT[n]` | 1 | `[..., x0, xn]` → `[xn, ..., x0]` | `PUSH(n-1) ROLL` |
| `OP_HASHCAT` | 0 | `[x]` → `[x \|\| SHA256(x)]` | `DUP SHA256 SWAP CAT` |
| `IFDUP` | 0 | `[x]` → `[x]` or `[x, x]` | `DUP IF { DUP } ENDIF` |
| `SAFE_DIV` | 0 | `[a, b]` → `[a / b]` | `SWAP DUP 0NOTEQUAL VERIFY DIV` |
| `RANGE_CHECK[min,max]` | 2 | `[x]` → `[]` | `DUP min GE SWAP max LE BOOLAND VERIFY` |
| `P2PKH_FROM_PUBKEY` | 0 | `[sig, pubkey]` → `[]` | `DUP HASH160 <20b> EQUALVERIFY CHECKSIG` |
| `VERIFY_ALL[n]` | 1 | `[b1...bn]` → `[]` | `BOOLAND...VERIFY` |
| `VERIFY_ANY[n]` | 1 | `[b1...bn]` → `[]` | `BOOLOR...VERIFY` |
| `PUSHTX_FRAGMENT[n]` | 1 | `[..., xn]` → `[..., xn, xn \|\| HASH256(xn)]` | `PICK DUP HASH256 CAT` |
| `PUSHTX_TOCANONICAL` | 0 | `[s]` → `[s' ∈ [0, n/2]]` | `DUP n/2 GT IF n SWAP SUB ENDIF` |
| `PUSHTX_TOCANONICAL_FAST` | 0 | `[s]` → `[s' ∈ [0, n/2]]` | `DUP n/2 GT IF n SWAP SUB ENDIF` (idéntico byte a byte; `n` literal) |
| `PUSHTX_CONCATENATIONS` | 0 | `[r, s]` → `[DER(r,s)]` | `SIZE DUP 0x24 ADD 0x30 SWAP CAT 0x0220\|\|Gx\|\|02 CAT SWAP CAT SWAP CAT` |
| `PUSHTX_CONCATENATIONS_FAST` | 0 | `[r, s]` → `[DER(r,s)]` | lo mismo, pero `0x0220\|\|Gx\|\|02` se construye a partir de `Gx` en la pila alternativa |
| `PUSHTX_TODER` | 0 | `[r, s]` → `[DER(r,s)]` | `PUSHTX_TOCANONICAL PUSHTX_CONCATENATIONS` |
| `PUSHTX_TODER_FAST` | 0 | `[r, s]` → `[DER(r,s)]` | `PUSHTX_TOCANONICAL_FAST` + inversión + `PUSHTX_CONCATENATIONS_FAST` |
| `PUSHTX_SIGN[sighash]` | 1 | `[z]` → `[sig\|\|sighash\|\|Gcomp]` | `HASH256 Gx ADD n MOD PUSHTX_TODER <sighash> CAT Gcomp CAT` |
| `PUSHTX_SIGN_FAST[sighash]` | 1 | `[z]` → `[sig\|\|sighash\|\|Gcomp]` | `HASH256 Gx DUP TOALTSTACK ADD n MOD PUSHTX_TODER_FAST <sighash> CAT Gcomp CAT` (idéntico byte a byte a `PUSHTX_SIGN`) |
| `PUSHTX_OUTPUTS_REQUEST[item8, items10_11]` | 2 | `[..., H, F]` → `[..., F, H, HASH256(H), ...]` | `2DUP HASH256 SWAP <item8> CAT SWAP CAT <items10_11> CAT` |
| `PUSHTX_OUTPUTS_REQUEST_FAST[item8, items10_11]` | 2 | (salida idéntica byte a byte) | `2DUP CAT TOALTSTACK SWAP CAT HASH256 <item8> SWAP CAT FROMALTSTACK SWAP CAT CAT <items10_11> CAT` (optimización con pila alternativa de WP1605 §1.4) |
| `PUSHTX_SIGN_BIT_SHIFT[security, sighash]` | 2 | `[..., z]` → `[..., z, <sig>]` | `push security OP_RSHIFT push <prefix‖R‖0x0220> SWAP CAT push sighash CAT push P CHECKSIG` |
| `PELS_LOCKING_SCRIPT[sighash, item8, items10_11, pk_b_hash160]` | 4 | (script PELS completo) | `[outputsRequest] [sign] OP_CHECKSIGVERIFY OP_SWAP 0x68 SPLIT NIP SWAP 0x8 SPLIT SWAP CAT EQUALVERIFY DUP HASH160 <H(PK_B)> EQUALVERIFY OP_CHECKSIG` |
| `PELS_LOCKING_SCRIPT_FAST[sighash, item8, items10_11, pk_b_hash160]` | 4 | (script PELS completo, pila alternativa) | `[outputsRequest_FAST] [sign] OP_CHECKSIGVERIFY OP_SWAP 0x68 SPLIT NIP SWAP 0x8 SPLIT SWAP CAT EQUALVERIFY DUP HASH160 <H(PK_B)> EQUALVERIFY OP_CHECKSIG` |
| `PELS_LOCKING_SCRIPT_BIT_SHIFT[security, sighash, item8, items10_11, pk_b_hash160]` | 5 | (script PELS completo, desplazamiento de bits) | `[outputsRequest] [sign_bit_shift] OP_CHECKSIGVERIFY OP_SWAP 0x68 SPLIT NIP SWAP 0x8 SPLIT SWAP CAT EQUALVERIFY DUP HASH160 <H(PK_B)> EQUALVERIFY OP_CHECKSIG` |
| `BOLT_SMB_LOCK_SUFFIX` | 0 | n/d | el sufijo de covenant `SimpleMultiBOLT` de b017 (5103 B, sha256 dorado `368c45fd…`) |
| `BOLT_SMB_UNLOCK_SUFFIX` | 0 | n/d | el sufijo de desbloqueo `SimpleMultiBOLT` de b017 (414 B, sha256 dorado `1b826327…`) |
| `BOLT_MS_LOCK_SUFFIX` | 0 | n/d | el sufijo de covenant `MinSimpleBOLT` de b017 (1113 B, sha256 dorado `2892679d…`) |
| `BOLT_SMB_LOCK[b, bc, pkh, pkhc1, pkhc2, ogp, txo, idx, parent, gp, issuer]` | 11 | n/d (ensamblaje de bloqueo) | 11 pushes de datos hex (16/16/20/20/20/36/1/1/36/36/33 B) + `BOLT_SMB_LOCK_SUFFIX` |
| `BOLT_MS_LOCK[pkh, issuer, pkhc, txo, parent, gp]` | 6 | n/d (ensamblaje de bloqueo) | 6 pushes de datos hex (20/33/20/1/36/36 B) + `BOLT_MS_LOCK_SUFFIX` |
| `BOLT_P2P_LOCK[pkh]` | 1 | n/d | `0x02b017 OP_EQUALVERIFY OP_DUP OP_HASH160 <pkh> OP_EQUALVERIFY OP_CHECKSIG` |
| `BOLT_P2P_UNLOCK[sig, pubkey]` | 2 | n/d | `<sig> <pubkey> 0x02b017` |
| `STAS_CONTRACT[issuer_pkh, schema]` | 2 | n/d | `OP_DUP OP_HASH160 <pkh> OP_EQUALVERIFY OP_CHECKSIG OP_RETURN <schema>` |
| `STAS_LOCK[dest_pkh, redemption_pkh, symbol, data, splittable]` | 5 | n/d | plantilla de covenant STAS v2 + símbolo + datos opcionales + indicador de divisibilidad |
| `STAS_SEGMENT[satoshis, pubkey]` | 2 | n/d | `<satoshis> <compressed_pubkey>` |
| `STAS_FUNDING[index, txid]` | 2 | n/d | `<index> <reversed_txid>` |
| `STAS_UNLOCK_VERSION[version]` | 1 | n/d | `<version 0..5>` |
| `STAS_PREIMAGE[hex]` | 1 | n/d | `<preimage_push>` |
| `STAS_SIG[hex]` | 1 | n/d | `<der_sig_push>` |
| `STAS_PUBKEY[hex]` | 1 | n/d | `<compressed_pubkey_push>` |
| `INSCRIPTION[content_type, data]` | 2 | n/d | `OP_0 OP_IF "ord" OP_1 <content_type> <data> OP_ENDIF` |
| `INSCRIPTION_FULL[envelope, content_type, suffix, flags]` | 4 | n/d | envoltura personalizada + `OP_0 OP_IF "ord" OP_1 <content_type> <data> OP_ENDIF OP_RETURN <suffix> <flags>` |
| `LOCK[pkh_hex, block_height]` | 2 | n/d | **Inválida en BSV** — `OP_CHECKLOCKTIMEVERIFY` nunca se restableció después de Genesis; BSV solo tiene nLockTime a nivel de transacción. Eliminar o reelaborar. |
| `BSV21_DEPLOY[symbol, decimals, max_supply]` | 3 | n/d | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-21","op":"deploy","sym":"<symbol>","dec":"<decimals>","max":"<max_supply>"} OP_ENDIF` |
| `BSV21_TRANSFER[token_id, amount]` | 2 | n/d | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-21","op":"transfer","id":"<token_id>","amt":"<amount>"} OP_ENDIF` |
| `BSV21_BURN[token_id, amount]` | 2 | n/d | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-21","op":"burn","id":"<token_id>","amt":"<amount>"} OP_ENDIF` |
| `BSV20_DEPLOY[tick, max_supply, decimals, mint_limit]` | 4 | n/d | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-20","op":"deploy","tick":"<tick>","max":"<max_supply>","lim":"<mint_limit>","dec":"<decimals>"} OP_ENDIF` |
| `BSV20_MINT[tick, amount]` | 2 | n/d | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-20","op":"mint","tick":"<tick>","amt":"<amount>"} OP_ENDIF` |
| `BSV20_TRANSFER[tick, amount]` | 2 | n/d | `OP_0 OP_IF "ord" OP_1 {"p":"bsv-20","op":"transfer","tick":"<tick>","amt":"<amount>"} OP_ENDIF` |
| `MAP_SET[key, value]` | 2 | n/d | `OP_RETURN <MAP_PREFIX> "SET" <key> <value>` |
| `MAP_DEL[key]` | 1 | n/d | `OP_RETURN <MAP_PREFIX> "DEL" <key>` |
| `ORDLOCK[pkh_hex, covenant_pkh_hex, block_height]` | 3 | n/d | `OP_DUP OP_HASH160 <pkh> OP_EQUALVERIFY OP_1NEGATE OP_CHECKLOCKTIMEVERIFY OP_DROP OP_HASH160 <covenant_pkh> OP_EQUALVERIFY OP_CHECKSIG` |
| `B_ENCODE[payload_hex, content_type, charset, filename]` | 4 | n/d | `OP_RETURN <B_PREFIX> <payload> <content_type> <charset> <filename>` |
| `OPNS_LOCK[claimed_hex, domain, pow_hex]` | 3 | n/d | `<OPNS_CONTRACT> OP_RETURN OP_0 <genesis_outpoint> <claimed> <domain> <pow> <state_len>` |
| `OPNS_INSCRIBE[name, owner_script_hex]` | 2 | n/d | `<owner_script> OP_0 OP_IF "ord" OP_1 "application/op-ns" OP_0 <name> OP_ENDIF OP_RETURN "1opNS..." <genesis_outpoint>` |
| `BCAT_HEADER[info, mime, charset, filename, flag, txids_hex]` | 6 | n/d | `OP_RETURN <BCAT_NAMESPACE> <info> <mime> <charset> <filename> <flag> <TX1> <TX2> ...` |
| `BCAT_PART[data_hex]` | 1 | n/d | `OP_RETURN <BCAT_PART_NAMESPACE> <raw_data>` |
| `SIGIL_NFT[project_hash_hex, p2pkh_hash_hex, metadata_json]` | 3 | n/d | `OP_HASH160 <project_hash> OP_EQUALVERIFY OP_DUP OP_HASH160 <p2pkh_hash> OP_EQUALVERIFY OP_CHECKSIG OP_RETURN <metadata_json>` (verificada exacta byte a byte contra un mint y un gasto en mainnet; el desbloqueo debe empujar `sig, pubkey, preimage` donde el preimage de 32 bytes tiene hash `project_hash_hex` — ver [`docs/SIGIL.es.md`](docs/SIGIL.es.md)) |
| `AIP_ENCODE[method, address, payload_hex]` | 3 | n/d | `<AIP_PREFIX> <method> <address> <payload>` |
| `SIGMA_ENCODE[protocol, address, payload_hex, type]` | 4 | n/d | `<SIGMA_PREFIX> <protocol> <address> <payload> <type>` |

## Gramática del DSL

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

Todas las banderas son predicados puros sobre `CompileOptions` (la era se deriva automáticamente de
`block_height` cuando se proporciona, el conjunto de características se deriva de la era). Una rama
muerta se descarta por completo; un `@compileError` en su interior nunca se dispara.

## Límites de seguridad

| Límite | Valor |
|---|---|
| Tokens máximos por fuente | 10,000 |
| Opcodes máximos tras la expansión | 1,000,000 |
| Profundidad de recursión de macros | 32 |
| Límite máximo de bucle | 1,000 |
| Tamaño del script (consenso) | 1 GB |
| Tamaño del script (política) | 10 MB |
| Elementos de la pila | 1,000 |
| Tamaño del push (política) | 520 B |
| Tamaño del push (Chronicle) | 32 MB |

## Referencia de la API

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

Los valores efectivos se resuelven como `network ?? Network.fromTarget(target)`,
`era ?? eraFromBlockHeightForNetwork(block_height, network) ??
defaultEraForNetwork(network)` (la relación altura→era depende de la red: BTC se limita a
`bip`, BCH a `bch`), y `features ∪ featuresForEra(era)`. La estructura completa
se incluye literalmente en el hash del resultado — cambiar cualquier opción cambia el
hash aunque el bytecode sea idéntico.

## Pruebas

```bash
# All tests
zig build test

# Specific test suites
zig test src/lib.zig
zig test tests/macro_e2e.zig
zig test tests/canonical.zig
zig test tests/stack_sim.zig
```

## Objetivo WASM

El núcleo es Zig puro sin dependencias de red ni de E/S, por lo que se compila en un
módulo wasm32-freestanding autocontenido (~70 KB, cero importaciones, sin libc).

```bash
zig build wasm
# -> zig-out/wasm/bsvz_macro.wasm
```

Los enlaces de JS viven en `web/` (ESM + tipos de TypeScript):

```js
import { load } from "./web/bsvz-macro.js";

const m = await load("./zig-out/wasm/bsvz_macro.wasm");
const result = m.compile("SAFE_DIV", { emitAsm: true });
// result: { bytecode: Uint8Array, asmText, hash, opcodeCount,
//           byteLength, maxStackHeight, isStandard }
```

Ejecuta la prueba de humo de Node contra el artefacto compilado:

```bash
zig build wasm && node web/test/smoke.mjs
```

El grafo del módulo wasm excluye intencionalmente `zig-wallet-toolbox` (no lo
referencia el compilador de macros); solo se importa `bsvz`.

## Proyectos relacionados

| Proyecto | Descripción |
|---|---|
| [bsvz](https://github.com/samooth/bsvz) | Biblioteca fundacional de BSV para Zig |
| [zig-wallet-toolbox](https://github.com/samooth/zig-wallet-toolbox) | Caja de herramientas de billetera para BSV |
| [ts-sdk](https://github.com/bsv-blockchain/ts-sdk) | SDK de BSV en TypeScript |
| [go-sdk](https://github.com/bsv-blockchain/go-sdk) | SDK de BSV en Go |

## Licencia

Este proyecto está licenciado bajo la **Open BSV License**.

La Open BSV License es una forma modificada de la licencia MIT que otorga plenos derechos para usar, copiar, modificar, fusionar, publicar, distribuir, sublicenciar y/o vender el software, con las siguientes condiciones:

1. El aviso de copyright y el texto de la licencia deben incluirse en todas las copias o porciones sustanciales.
2. **El software, y cualquier software derivado de él, solo debe usarse en las Blockchains BSV** (mainnet y testnets).

Esta licencia se hereda de la dependencia ascendente [`bsvz`](https://github.com/opldotdev/bsvz), publicada bajo la Open BSV License. Consulta [LICENSE](LICENSE) para el texto completo.

> **Nota:** La Open BSV License no está aprobada por la OSI. Es una licencia específica de blockchain diseñada para evitar el uso no autorizado en blockchains competidoras mientras mantiene la accesibilidad de código abierto dentro del ecosistema BSV.
