[English](bsvz-macro-instrucciones.md) · **Español**

# Instrucciones de bsvz-macro

## Qué es bsvz-macro

`bsvz-macro` es un compilador wallet-side de macro expansion para Bitcoin Script (BSV). Transforma un lenguaje simbólico de alto nivel (macros parametrizadas) en secuencias de opcodes legacy compatibles con el protocolo Bitcoin original (2009).

**Filosofía:** *"You write the loop once, but emit it many times"* — determinismo total, zero-cost abstraction, consenso inmutable.

## Requisitos

- **Zig 0.16.0** o superior
- Acceso a red (las dependencias se descargan automáticamente mediante el gestor de paquetes de Zig desde GitHub: `bsvz` y `zig-wallet-toolbox`, fijadas por commit en `build.zig.zon`). No se requiere clonar repositorios hermanos ni configurar un layout de directorios especial.

## Estructura del proyecto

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

## Instalación

### 1. Clonar el repositorio

```bash
git clone https://github.com/tu-usuario/bsvz-macro
```

Las dependencias (`bsvz`, `zig-wallet-toolbox`) se obtienen automáticamente al
ejecutar `zig build` la primera vez, gracias al gestor de paquetes de Zig.

### 2. Compilar

```bash
cd bsvz-macro
zig build
```

### 3. Ejecutar tests

```bash
zig build test
```

## Uso básico

### Compilación en runtime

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

### Compilación en comptime

```zig
const contract = comptime bsvz_macro.compileComptime(
    "OP_XSWAP 3; LOOP[5]{ OP_<i> OP_DUP OP_MUL }",
    .{ .target = .bsv_mainnet },
) catch unreachable;

// contract.bytecode es un slice comptime, zero-cost en runtime
```

### Con ASM de salida

```zig
const result = try bsvz_macro.compile(allocator, "OP_HASHCAT", .{
    .emit_asm = true,
});
if (result.asm) |asm_str| {
    std.debug.print("ASM: {s}\n", .{asm_str});
}
```

## Macros disponibles

### OP_XSWAP[n]
Intercambia el tope con el elemento a profundidad n.
```
OP_XSWAP[3]
```
Expansión: `PUSH(2) PICK PUSH(2) ROLL SWAP DROP`

### OP_XDROP[n]
Elimina el elemento a profundidad n.
```
OP_XDROP[2]
```
Expansión: `PUSH(1) ROLL DROP`

### OP_XROT[n]
Rota el elemento a profundidad n al tope.
```
OP_XROT[3]
```
Expansión: `PUSH(2) ROLL`

### OP_HASHCAT
Concatena el tope con su SHA256.
```
OP_HASHCAT
```
Expansión: `DUP SHA256 SWAP CAT`

### IFDUP
Duplica si el tope es truthy.
```
IFDUP
```

### SAFE_DIV
División segura (comprueba divisor != 0).
```
SAFE_DIV
```
Expansión: `SWAP DUP 0NOTEQUAL VERIFY DIV`

### RANGE_CHECK[min, max]
Verifica que el tope está en rango.
```
RANGE_CHECK[0, 100]
```

### P2PKH_FROM_PUBKEY
P2PKH estándar (con hash placeholder).
```
P2PKH_FROM_PUBKEY
```

### VERIFY_ALL[n]
Verifica que n booleanos son todos true.
```
VERIFY_ALL[3]
```

### VERIFY_ANY[n]
Verifica que al menos uno de n booleanos es true.
```
VERIFY_ANY[2]
```

### PUSHTX_FRAGMENT[n]
Helper para construir PUSHTX según WP1605 (nChain, 2021) sección 1.2: hacer pick a profundidad n, duplicar, hashear la copia y concatenar el original con el hash.
```
PUSHTX_FRAGMENT[3]
```

### PUSHTX_TOCANONICAL
Bloque [toCanonical] de WP1605 §1.1: fuerza s al rango [0, n/2] reemplazando s con n-s cuando s > n/2.

### PUSHTX_CONCATENATIONS
Bloque [concatenations] de WP1605 §1.1: construye la estructura DER para (r, s).

### PUSHTX_TODER
Bloque [toDER] de WP1605 §1.1: canonicaliza s y construye la estructura DER.

### PUSHTX_SIGN[sighash_flag]
Bloque [sign] de WP1605 §1.1 con la optimización k = a = 1. El parámetro `sighash_flag` es la bandera sighash en formato little-endian (1 para SIGHASH_ALL, 0x83 para SINGLE|ANYONECANPAY, etc.).
```
PUSHTX_SIGN[1]
```

### PUSHTX_OUTPUTS_REQUEST[item8_hex, items10_11_hex]
Bloque [outputsRequest] de WP1605 §1.3. Ambos argumentos son strings hexadecimales (con o sin prefijo `0x`, longitud par) que se empujan como bytes crudos. `item8_hex` es la secuencia de 4 bytes del item 8 (sequence number), e `items10_11_hex` es la concatenación de los items 10 y 11 (locktime y sighash, 8 bytes en total).
```
PUSHTX_OUTPUTS_REQUEST[0xffffffff, 0x0000000001000000]
```

### PELS_LOCKING_SCRIPT[sighash_flag, item8_hex, items10_11_hex, pk_b_hash160_hex]
Script completo de Perpetually Enforcing Locking Script de WP1605 §1.3 (Figura 1). Compone `PUSHTX_OUTPUTS_REQUEST` + `PUSHTX_SIGN` + la cola fija de OP_SWAP / OP_SPLIT / OP_EQUALVERIFY / OP_HASH160 / OP_CHECKSIG. El argumento `pk_b_hash160_hex` debe decodificarse a exactamente 20 bytes.
```
PELS_LOCKING_SCRIPT[1, 0xffffffff, 0x0000000001000000, 0x0102030405060708090a0b0c0d0e0f1011121314]
```

## Sintaxis del DSL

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

### Bucles con iterador

```
LOOP[5]{ OP_<i> OP_ADD }
```

`<i>` se sustituye por 0, 1, 2, 3, 4 en cada iteración.

### Compilación condicional: 4 capas ortogonales

```
@era(chronicle){ OP_LSHIFTNUM } else { OP_NOP }      // era del protocolo
@has(cat){ OP_CAT } else { OP_NOP }                 // feature de la era
@limit(push, 32MB){ OP_DUP } else { OP_DROP }        // limite efectivo
@network(bsv_mainnet){ OP_DUP } else { OP_DROP }    // red
@standardness(cleanstack){ OP_DUP } else { OP_DROP } // predicado de policy
@compileError("requiere Chronicle")                   // error al expandir
```

La era se autodetecta desde `block_height` si está establecida; si no, usa el
valor por defecto de la red. `@era(X)` activa implícitamente todos los `@has(...)`
de esa era. Flags legacy: `@bsv`, `@btc_strict`, `@version[N]` (contra
`protocol_version`), y `@chronicle` — que ahora exige la era chronicle
(ya no es un alias de `@bsv`).

## Opciones de compilación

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

## Integración con bsvz

```zig
const bsvz = @import("bsvz");
const bsvz_macro = @import("bsvz-macro");

const expansion = try bsvz_macro.compile(allocator, source, .{});
const script = bsvz.script.Script.init(expansion.bytecode);

// Ejecutar en ScriptEngine
var engine = bsvz.script.engine.ScriptEngine.init(allocator);
const result = try engine.execute(script);
```

## Integración con zig-wallet-toolbox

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

## Pipeline de compilación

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

## Límites y seguridad

| Límite | Valor | Acción |
|---|---|---|
| Máx. tokens por source | 10,000 | Abortar |
| Máx. opcodes post-expansión | 1,000,000 | Abortar |
| Profundidad de recursión de macros | 32 | Abortar |
| Bound máximo de LOOP | 1,000 | Abortar |
| Tamaño máximo de script (consenso) | 1 GB | Rechazar |
| Tamaño máximo de script (policy) | 10 MB | Marcar como no estándar |
| Elementos máx. en stack | 1,000 | Rechazar |
| Push máx. (policy) | 520 bytes | Rechazar |
| Push máx. (Chronicle) | 32 MB | Advertencia |

## Errores

| Fase | Error | Causa |
|---|---|---|
| Lex | `UnrecognizedToken` | Token no reconocido |
| Lex | `InvalidLiteral` | Literal malformado |
| Parse | `UnexpectedToken` | Token inesperado |
| Parse | `ArityMismatch` | Número incorrecto de argumentos |
| Parse | `InvalidLoopBound` | LOOP requiere entero positivo |
| Expand | `UnboundMacro` | Macro no definido |
| Expand | `MacroRecursionDepthExceeded` | Recursión > 32 |
| Expand | `LoopBoundTooLarge` | LOOP[n] con n > 1000 |
| Simulate | `StackUnderflow` | Opcode requiere más elementos |
| Simulate | `StackOverflow` | El stack excede el límite |
| Simulate | `TypeMismatch` | Tipos incompatibles |
| Validate | `ScriptTooLarge` | Script excede max_script_size |
| Validate | `StackTooDeep` | Stack excede max_stack_elements |
| Validate | `NonStandard` | No cumple reglas de policy |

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

## Target WASM

```bash
zig build -Dtarget=wasm32-freestanding
```

El core es puro Zig sin dependencias de red ni I/O, compatible con WASM.

## Licencia

MIT — parte del ecosistema bsvz / zig-wallet-toolbox.
