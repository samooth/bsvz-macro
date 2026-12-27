[English](dsl_grammar.md) · **Español**

# Gramática del DSL (EBNF)

```ebnf
script          = statement_list, EOF;
statement_list  = statement, { ";", statement }, [ ";" ];
statement       = opcode_literal
                | macro_invocation
                | loop_block
                | conditional
                | compile_error
                | block;

opcode_literal  = "OP_", identifier;
macro_invocation= identifier, [ "[", arg_list, "]" ], [ "{", body, "}" ];
loop_block      = "LOOP", "[", integer, "]", "{", body, "}";
conditional     = "@", flag, "{", body, "}", [ "else", "{", body, "}" ];
compile_error   = "@compileError", "(", string, ")";

flag            = "era", "(", era, ")"
                | "has", "(", feature, ")"
                | "limit", "(", limit_kind, ",", magnitude, ")"
                | "network", "(", network, ")"
                | "standardness", "(", std_flag, ")"
                | "version", "[", integer, "]"
                | "bsv" | "chronicle" | "btc_strict";

arg_list        = arg, { ",", arg };
arg             = integer | string | opcode_literal | iterator_var;
body            = statement_list;

magnitude       = integer, [ ("K"|"M"|"G"|"KB"|"MB"|"GB") ];
integer         = [ "-" ], digit, { digit };
string          = hex_string | quoted_string;
hex_string      = "0x", hex_digit, { hex_digit };
quoted_string   = '"', { character - '"' }, '"';
identifier      = letter, { letter | digit | "_" };
iterator_var    = "<", identifier, ">";

era             = "satoshi" | "bip" | "bch" | "bsv_pre_genesis" | "genesis" | "chronicle";
feature         = identifier;
limit_kind      = "push" | "script" | "opcodes" | "stack";
network         = "btc_mainnet" | "btc_testnet" | "bch_mainnet" | "bch_testnet"
                | "bsv_mainnet" | "bsv_testnet" | "bsv_regtest";
std_flag        = "dersig" | "low_s" | "forkid" | "cleanstack" | "nulldummy"
                | "sigpushonly" | "minimaldata" | "minimalif";
```

## Semántica de flags

Los flags son predicados puros evaluados contra `CompileOptions`. La rama
elegida se expande; la otra se descarta por completo (un `@compileError` en una
rama muerta nunca se dispara).

| Directiva | Se evalúa como verdadera cuando |
|---|---|
| `@era(e)` | la era efectiva es igual a `e` (coincidencia exacta). Era efectiva = `options.era` ?? `eraFromBlockHeightForNetwork(block_height, network ?? target)` ?? `defaultEraForNetwork(network ?? target)`. La conversión altura→era depende de la red: BTC nunca sale de `bip`, BCH se detiene en `bch`, solo BSV alcanza `bsv_pre_genesis`/`genesis`/`chronicle` |
| `@has(f)` | el conjunto de características efectivo contiene `f`. El conjunto de características es `options.features` combinado con OR con `featuresForEra(effective_era)`, más `bsv`/`btc_strict` derivados de la red. Los nombres desconocidos emiten una advertencia y se evalúan como falsos |
| `@limit(kind, n)` | el límite efectivo de `kind` es `>= n`. Los límites heredados `max_script_size`/`max_stack_elements`/`max_push_size` sobrescriben `limits.script`/`limits.stack`/`limits.push` cuando no tienen el valor predeterminado |
| `@network(net)` | la red efectiva es igual a `net` (`options.network` tiene prioridad sobre el `target` heredado) |
| `@standardness(f)` | `options.standardness.f` está activado (solo predicado; sin validación estructural) |
| `@version[N]` | `options.protocol_version >= N` |
| `@bsv` | heredado: la red efectiva es cualquier red BSV |
| `@chronicle` | heredado: la era efectiva es `chronicle` (ya no es un alias de `@bsv`) |
| `@btc_strict` | heredado: la red efectiva es una red BTC |
| `@compileError("msg")` | sentencia, no condicional: siempre falla la expansión con `ExpandError.CompileError` cuando se alcanza |

Fronteras de eras (alturas de mainnet): satoshi 0–173,804 · bip 173,805–478,557 ·
bch 478,558–556,766 · bsv_pre_genesis 556,767–620,537 · genesis
620,538–943,815 · chronicle 943,816+.

## Opcodes de Chronicle (bsvz 0.2.0)

Desde bsvz 0.2.0 los nombres de opcodes de Chronicle son de primera clase en el DSL:
`OP_SUBSTR` (0xb3), `OP_LEFT` (0xb4), `OP_RIGHT` (0xb5), `OP_LSHIFTNUM`
(0xb6), `OP_RSHIFTNUM` (0xb7), `OP_2MUL` (0x8d), `OP_2DIV` (0x8e). Los nombres
heredados `OP_NOP4`–`OP_NOP8` todavía se lexean (bsvz los conserva como alias).
Fíltralos con `@has(substr)`, `@has(lshiftnum)`, `@has(2mul)`, ... o `@era(chronicle)`
— las características son exclusivas de la era chronicle.
