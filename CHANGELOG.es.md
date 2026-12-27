[English](CHANGELOG.md) · **Español**

# Registro de cambios

Todos los cambios notables de este proyecto se documentarán en este archivo.

El formato se basa en [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
y este proyecto se adhiere a [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Añadido

- **Macros de contrato BOLT (b017)** (`src/bolt.zig`, registradas junto a las
  macros canónicas): las plantillas de covenant de Bitcoin Original Layer-1
  Token portadas byte a byte desde la biblioteca b017. Siete macros:
  `BOLT_SMB_LOCK_SUFFIX` (covenant fungible `SimpleMultiBOLT`, 5103 bytes),
  `BOLT_SMB_UNLOCK_SUFFIX` (414 bytes), `BOLT_MS_LOCK_SUFFIX` (NFT de identidad
  `MinSimpleBOLT`, 1113 bytes), los locks compuestos `BOLT_SMB_LOCK[11 hex args]`
  y `BOLT_MS_LOCK[6 hex args]` (empujes de datos + sufijo, que coinciden con la
  disposición exacta de `SimpleMultiTemplate.lock()`), y el par `pay2Proof`
  `BOLT_P2P_LOCK[pkh]` / `BOLT_P2P_UNLOCK[sig, pubkey]` (la prueba del marcador
  `b017`). Los arreglos de bytes de los sufijos se someten a pruebas doradas
  frente a las huellas sha256 publicadas en el `REGISTRY` de b017 (`368c45fd…`,
  `1b826327…`, `2892679d…`), de modo que una deriva en la portación es un fallo
  de prueba, no una divergencia silenciosa de consenso.
- **Simulador: las operaciones aritméticas booleanas ahora producen enteros
  (corrección de consenso).** `OP_NOT`, `OP_0NOTEQUAL`, `OP_BOOLAND`,
  `OP_BOOLOR` empujan resultados `integer` (con valores 0/1 calculados cuando
  los literales de los operandos son conocidos) en lugar de `bool`, coincidiendo
  con la semántica de Bitcoin Script, donde estas operaciones producen números.
  Esto desbloquea scripts que alimentan su resultado a posiciones numéricas
  (p. ej. el patrón de desplazamiento de división `OP_0NOTEQUAL OP_SPLIT` del
  covenant b017); las operaciones de comparación puras (`OP_EQUAL`,
  `OP_LESSTHAN`, …) siguen empujando `bool`.
- **Ejecutable CLI** (`zig-out/bin/bsvz-macro`, `zig build run -- <args>`):
  archivo de origen posicional o `-` para stdin, superficie completa de opciones
  de `CompileOptions`
  (`--target/--network/--era/--block-height/--protocol-version/--tx-version/
  --features/--standardness/--max-*/--enforce-standardness`), bytecode en
  hexadecimal a stdout o a `--output`/`-o`, `--asm-out`, salida estructurada
  `--json`, diagnósticos a stderr; semántica de salida 0/1/2.
- **Opcodes de la era Chronicle de bsvz 0.2.0.** `OP_SUBSTR`, `OP_LEFT`,
  `OP_RIGHT`, `OP_LSHIFTNUM`, `OP_RSHIFTNUM`, `OP_2MUL`, `OP_2DIV` se tratan
  léxicamente como opcodes de primera clase (los nombres heredados
  `OP_NOP4`–`OP_NOP8` siguen funcionando mediante alias de bsvz); el simulador
  modela sus efectos en la pila (neto −1 para los desplazamientos de
  cadena/numéricos, neutro para 2mul/2div) para que `max_stack_height` sea
  correcto en scripts de Chronicle. Características `@has` correspondientes:
  `substr`, `left`, `right`, `2mul`, `2div`, `ver`, `verif` (solo en la era
  chronicle).
- **API WASM/JS: reenvío completo de `CompileOptions`.** La exportación
  `bsvz_compile` y `BsvzMacro.compile()` ahora aceptan las opciones que antes
  eran valores predeterminados silenciosos: `era`, `network`, `blockHeight`,
  `protocolVersion`, `txVersion`, `features` (arreglo de nombres de
  características), y `standardness` (arreglo de nombres de indicadores). Los
  mapas de enums de JS (`Network`, `Era`, `FEATURES`, `STANDARDNESS`) se
  exportan para que los consumidores puedan validar valores; los códigos
  enteros coinciden con los enums de Zig en `src/options.zig`.
- Nuevas exportaciones WASM: `bsvz_scratch_alloc` / `bsvz_scratch_free` (búferes
  temporales de cadenas para nombres de características/estandardness).
- Pruebas de FFI de WASM ampliadas con casos de compilación condicional: los
  indicadores de características y la era seleccionan ramas distintas, y una
  red/era fuera de rango devuelve `invalid_option`.

### Cambiado

- **Derivación de era consciente de la red.** La resolución de
  `block_height` → era (`eraFromBlockHeightForNetwork`) ahora respeta la familia
  de red: las alturas de BTC se limitan a `bip`, las de BCH a `bch`; solo BSV
  alcanza `bsv_pre_genesis`/`genesis`/`chronicle`. Antes,
  `block_height=620000` con `network=btc_mainnet` derivaba `.genesis`
  (historia de BSV).
- **Caché de opciones del expansor.** `effectiveFeatures()`/`effectiveLimits()`
  se resuelven una vez en `Expander.init` en lugar de en cada evaluación
  condicional.
- Dependencia `bsvz` actualizada 0.1.0 → **0.2.0** (etiqueta de soporte de
  Chronicle).

### Corregido

- Sección de cobertura de `docs/TESTING.md`: el campo `Step.Compile.coverage`
  no está presente en esta compilación Zig 0.16.0-dev; queda documentado como
  una tarea futura de integración en lugar de conectar un indicador no
  funcional.
- `tests/user_macros_tests.zig` usaba la inicialización antigua de literal de
  estructura `ArrayListUnmanaged(u8){}`, que la versión oficial de Zig 0.16.0
  rechaza (la compilación de desarrollo local lo aceptaba); se migró a `.empty`
  (fallo de CI).

## [0.1.0] - 2026-08-30

### Añadido

- **Compilación condicional (sistema de indicadores de 4 capas):** eras
  (`@era`), características (`@has`), límites (`@limit`, con sufijos `K`/`M`/`G`),
  redes (`@network`), predicados `@standardness(...)`, `@compileError("msg")`,
  más los indicadores heredados `@bsv` / `@chronicle` / `@btc_strict` /
  `@version[N]` con semántica fija (`@chronicle` requiere la era chronicle;
  `@version[N]` lee `protocol_version`).
- **Diagnósticos:** `CompileDiagnostic` + `SourceLocation` propagados por
  lexer/parser/expander/simulator/validator; API `compileWithDiagnostics()`;
  getters de WASM + `err.diagnostics` en JS.
- **Macros definidas por el usuario:** `MacroTable` + `registerMacro` exportados
  desde `lib.zig`; APIs `compileWithTable()` / `compileWithTableAndDiagnostics()`.
- **Helpers de puente:** espacio de nombres `bridge` (helpers de salida
  P2PKH/P2SH/PELS).
- **Variantes de pila alternativa `_FAST` de PUSHTX:** `PUSHTX_SIGN_FAST`,
  `PUSHTX_TODER_FAST`, `PUSHTX_TOCANONICAL_FAST`,
  `PUSHTX_CONCATENATIONS_FAST`, `PUSHTX_OUTPUTS_REQUEST_FAST`,
  `PELS_LOCKING_SCRIPT_FAST` (optimización de pila alternativa WP1605 1.4).
- **`compileWithUnlockingScript()`:** punto de entrada de compilación que
  inyecta elementos del script de desbloqueo en la pila del simulador para que
  los scripts PELS se simulen de extremo a extremo; `StackItem` se reexporta.
- **Pruebas de la superficie de FFI de WASM:** prueba de Node
  (`web/wasm_api.test.mjs`) que cubre enums de estado, getters de resultado,
  getters de diagnóstico, indicador de ASM, y seguridad del reinicio.

### Cambiado

- **Rendimiento: ruta rápida de LOOP:** los cuerpos que nunca referencian `<i>`
  se expanden una vez y repiten el bytecode en lugar de clonar + expandir el
  AST en cada iteración.
- **Rendimiento: arena temporal:** `compileInternal` encamina los tokens del
  lexer, el AST del analizador y las ubicaciones de sentencias a través de un
  único `ArenaAllocator`, liberado de una sola vez, reemplazando la limpieza
  manual por fase.
- **Salida de temporización de benchmarks:** las pruebas `bench:` en
  `tests/benchmark_tests.zig` imprimen los ms transcurridos (sin umbrales en el
  repositorio).

### Corregido

- Fugas de memoria en rutas de error en `lexer/scanner.zig` y
  `parser/parser.zig` puestas de manifiesto por nuevas pruebas de fuzzing.
- Arnés de pruebas basadas en propiedades ampliado con ida y vuelta de ASM
  (idempotencia del texto ASM), fuzzing del lexer (bytes aleatorios), y fuzzing
  por mutación (fuentes válidas mutadas).

[Unreleased]: https://github.com/samooth/bsvz-macro/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/samooth/bsvz-macro/releases/tag/v0.1.0
