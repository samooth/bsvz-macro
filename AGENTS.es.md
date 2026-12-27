[English](AGENTS.md) · **Español**

# AGENTS.md — Guía para desarrolladores de bsvz-macro

Orientación atemporal para cualquiera (persona o agente automatizado) que trabaje
en este repositorio. Asume Zig 0.16 y la estructura del proyecto descrita en `README.md`.

## Qué es este proyecto
Un macro‑ensamblador de coste cero que compila un lenguaje de macros simbólico de
alto nivel de Bitcoin Script (BSV) a secuencias planas de opcodes heredados. Flujo:
`lex → parse → expand → simulate → validate → (optional ASM)`. Punto de entrada
público: `bsvz_macro.compile(allocator, source, options)` en `src/lib.zig`.

## Reglas estrictas (no vulnerar)
- **Versión de Zig**: objetivo `0.16.0` (`minimum_zig_version` en `build.zig.zon`).
  No la aumentes sin actualizar CI y la insignia del README.
- **Las dependencias se descargan, no son rutas locales**: `bsvz` y
  `zig-wallet-toolbox` se obtienen de GitHub como archivos Git fijados
  (`pinned`) en `build.zig.zon` (`.url` + `.hash`). No las sustituyas por rutas
  locales `../`: el gestor de paquetes de Zig las descarga y las almacena en
  caché en la primera compilación. Se necesita conexión de red para la
  descarga inicial.
- **Sin mocks/stubs para `bsvz`**: el código integra el `ScriptEngine` y el
  codificador reales de `bsvz`. Mantenlo así.
- **Nunca menciones una carpeta local personal**: ninguna confirmación de
  cambios (commit), archivo fuente versionado, documento o prueba puede
  contener una ruta absoluta de la máquina de un desarrollador
  (`/home/…`, `/Users/…`, `/mnt/…`, `C:\…`, o cualquier raíz de checkout de
  trabajo). Referencia los repositorios hermanos solo por su nombre de proyecto
  (p. ej. "el repositorio `bsvz`") y usa rutas relativas al repositorio
  (`src/lib.zig`, `tests/helpers.zig`). Las rutas de máquina no son portables,
  filtran la estructura de directorios del autor y rompen la compilación para
  los demás.
- **Fallo rápido ante bytecode inválido**: prefiere devolver un error antes que
  emitir salida dudosa (la filosofía del proyecto es "mejor no emitir que
  emitir bytecode inválido").
- **Sin comentarios en el código fuente salvo que se pida explícitamente.** El
  código debe ser autoexplicativo; actualiza la documentación en `docs/` en su
  lugar.

## Compilación y pruebas
```sh
zig build test                 # run the whole suite (exit 0 == all pass)
zig build test -Doptimize=ReleaseSafe   # safety checks + stack traces
```
- `zig build test` **no imprime un resumen por prueba cuando tiene éxito**:
  fíate del código de salida, no de una línea "N passed".
- Cada archivo bajo `tests/` es su propia raíz de pruebas. Para añadir una
  utilidad de pruebas, ponla en `tests/helpers.zig` o `tests/test_data.zig` como
  declaración `pub` e impórtala con `@import` desde el archivo de pruebas que la
  necesite.
- Tras editar archivos de pruebas, ejecuta `zig build test` y confirma la salida
  0 antes de dar el trabajo por terminado.
- **Solución alternativa para `--listen=-` del ejecutor de pruebas**: Zig
  0.16.0 inyecta `--listen=-` en cada binario de pruebas mediante
  `lib/std/Build/Step/Compile.zig`; esto ocurre también en la **versión estable
  0.16.0**, no solo en compilaciones de desarrollo. El ejecutor falla entonces
  con `internal test runner failure: EndOfStream` allí donde la tubería del
  servidor de compilación se cierra prematuramente (p. ej. un multiplexor de
  terminal de chat de codificación). Este repositorio sustituye
  `b.addRunArtifact(test)` por un helper `addTestStep` propio en `build.zig` que
  construye a mano un `Step.Run` **sin** `--listen=-`.
- **La solución para `--listen=-` es una salvaguarda de corrección, no una
  comodidad**: con `b.addRunArtifact`, `zig build test` devolvía **salida 0
  habiendo ejecutado cero pruebas** (el ejecutor moría a mitad y el sistema de
  compilación lo ocultaba), así que CI pasaría en verde sin ejecutar nada.
  Nunca reviertas `addTestStep` a `addRunArtifact`; si necesitas verificar,
  compara el recuento de `...OK`, no solo el código de salida.
- **Fija la cadena de herramientas**: usa el compilador estable para compilar y
  probar (`zig version` debe informar de una versión estable, p. ej. `0.16.0`,
  nunca `0.16.0-dev…`). En algunas máquinas también hay una compilación de
  desarrollo con la misma versión nominal y tiene un comportamiento distinto
  respecto de `--listen=-` y los diagnósticos.

## Añadir pruebas (patrones preferidos)
- Usa los helpers de `tests/helpers.zig`: `compileDefault`, `compileWith`,
  `compileExpectError`, `expectBytecodeLength`, `expectDeterministicBytecode`,
  `expectBytecodeEquals`, `expectHashChangesWithOptions`, y `helpers.Prng`
  (xorshift32 determinista) para entradas aleatorias/propiedades.
- Usa `ScriptBuilder` de `tests/test_data.zig` para construir fuentes en lugar
  de concatenar cadenas a mano.
- Nombra las pruebas de propiedades/invariantes `property: <qué se cumple>` y
  prefiere la formulación Dado/Cuando/Entonces (Given/When/Then) por claridad.

## Trampas conocidas (léelo antes de tocar estas áreas)
- **`OP_RETURN` es un portador de datos que detiene la ejecución, no un error.**
  Según las reglas de BSV, detiene la ejecución *dejando la pila tal cual*, y
  la cima de la pila decide el resultado (no vacía y distinta de cero ⇒ éxito).
  El motor lo modela: fija `SimulationReport.halted_at_op_return`, omite todos
  los opcodes posteriores e informa `is_valid` a partir de `truthiness()` del
  elemento superior; nunca devuelve `SimError` por `OP_RETURN`. La veracidad
  (truthiness) es **tri‑estado** (`.truthy`/`.falsy`/`.unknown`): las cargas
  de bytes mayores de 8 bytes no se retienen, así que no se puede demostrar
  que sean todo ceros y se resuelven a `.unknown`. Si añades un opcode que
  necesite veracidad (`OP_IF`, `OP_NOTIF`, `OP_VERIFY` actualmente descartan su
  operando con `_ = item`), reutiliza `truthiness()` en lugar de volver a
  derivar la regla.
- **`OP_VERIFY` deliberadamente *no* aplica la veracidad** en el simulador
  simbólico. El motor no lleva seguimiento de ramas: `OP_IF`/`OP_ELSE`/`OP_ENDIF`
  extraen su condición y después ambas ramas se ejecutan linealmente. Por eso,
  aplicar `OP_VERIFY` malinterpreta los covenants condicionales: el contrato de
  5892 bytes de `OPNS_LOCK` contiene 20 opcodes `OP_VERIFY` cuyos operandos son
  estado condicional, y comprobarlos rechaza un script válido. Intencionadamente
  no existe la variante `SimError.VerifyFailed`: se eliminó en vez de dejarla
  como un error público muerto. No lo "arregles" localmente: es una propiedad de
  la pasada simbólica, no una comprobación ausente.
- **Existen dos motores, y bsvz es el autoritativo.** `src/simulator/` es una
  *pasada de análisis simbólico*, no un intérprete: existe porque `compile()`
  debe analizar un fragmento en solitario sin script de desbloqueo, sin
  transacción y sin UTXO, y porque obtiene de forma barata el `max_stack_height`
  para el validador y se mantiene determinista para el fuzzing. El
  `script/engine.zig` de `bsvz` es el intérprete real y lo hace todo bien
  (ramificación con `condition_stack`, `isTruthy` exacto a nivel de bytes,
  `OP_RETURN` consciente de la era, aplicación de `OP_VERIFY`).
- **`src/simulator/bsvz_pass.zig` conecta ambos, y es el comportamiento por
  defecto.** `compileInternal` llama a `evaluateWithUnlockingScript` en cada
  compilación y permite que un veredicto no nulo anule el informe simbólico:
  `falsy` y `rejected` se convierten ambos en `MacroError.SimError` con un
  diagnóstico explicativo. Deliberadamente **no** está conectado a `compile()`
  directo, porque un fragmento no tiene una pila que deba ser verdadera al final
  y un intérprete real lo rechazaría. La pasada devuelve `null` cuando los
  elementos son marcadores simbólicos sin carga, ya que entonces bsvz estaría
  evaluando ficción; en ese caso decide la pasada simbólica.
- **Los fallos de `OP_SPLIT` suelen ser un problema de los datos del llamante,
  no un error de la macro.** bsvz devuelve `InvalidSplitPosition` cuando la
  posición de división supera la longitud del elemento. El covenant de
  `OPNS_LOCK` acierta con esto ante elementos de relleno sintéticos; necesita
  datos de desbloqueo reales, no una pila más profunda de marcadores.
- **`flagsForOptions` debe reflejar el mapeo de eras.** La pasada deriva los
  `ExecutionFlags` de bsvz a partir de `CompileOptions.effectiveEra()`, de modo
  que `.satoshi`/`.bip`/`.bch`/`.bsv_pre_genesis` se asignan a
  `legacyReference()`, `.genesis` a `postGenesisBsv()`, y `.chronicle` a
  `postChronicleBsv()`. Esto importa: el `OP_RETURN` anterior a Genesis debe ser
  *rechazado* (`ReturnEncountered`), no aceptado en silencio. Si añades una era,
  añádela aquí también.
- **`bsvz` nunca debe ser simulado con mocks.** `AGENTS.md` ya prohíbe los stubs
  para él; la pasada de bsvz profundiza esa dependencia en lugar de reducirla.
- **`SIGIL_NFT` es correcta a nivel de bytes, verificada contra un acuñado
  *y* un gasto.** `sigilNftExpand` emite `OP_HASH160 <project> OP_EQUALVERIFY
  OP_DUP OP_HASH160 <pkh> OP_EQUALVERIFY OP_CHECKSIG OP_RETURN <metadata>`; sus
  primeros 48 bytes son idénticos byte a byte a una salida real de acuñado de
  Sigil en mainnet. El `OP_DUP` inicial ausente **no** es un error de
  transcripción, y la razón es sutil: `OP_HASH160` **hace pop**, así que el
  covenant aplica hash a dos elementos *distintos* de la pila. El gasto real
  (`80bba174…`) desbloquea con `sig, pubkey, preimage`, y el `OP_HASH160`
  inicial consume la **preimagen de 32 bytes** (una preimagen del hash del
  proyecto), no la clave pública. `OP_DUP` entonces alimenta la clave pública al
  segundo hash. Verificado: `HASH160(preimage) == fadc8a4c…` y
  `HASH160(pubkey) == addfef21…`. Consecuencias: un desbloqueo simple
  `<sig> <pubkey>` falla, y la preimagen no puede derivarse del hash del
  proyecto (HASH160 no es reversible), así que el llamante debe conocerla de
  antemano. `docs/SIGIL.md` contiene el trazado completo de la pila. No
  "simetrices" esta macro.
- **No intentes reproducir `OP_CHECKSIG` en `bsvz` sin una transacción.**
  `verifyScripts` necesita `ctx.tx` para la recuperación de firmas y, si no,
  devuelve `MissingTransactionContext` / `MissingChecksigContext`. Por eso las
  relaciones de hash de Sigil se comprobaron calculando `HASH160` directamente.
- **No intentes reproducir `OP_CHECKSIG` en `bsvz` sin una transacción.**
  `verifyScripts` necesita `ctx.tx` para la recuperación de firmas y, si no,
  devuelve `MissingTransactionContext` / `MissingChecksigContext`. Por eso las
  relaciones de hash de Sigil se comprobaron calculando `HASH160` directamente.
- **`OP_CHECKLOCKTIMEVERIFY` no es un opcode de BSV, así que `LOCK` es
  incorrecto para este protocolo.** BSV no tiene semántica de opcode de
  timelock: nLockTime y nSequence son solo campos a nivel de transacción, y el
  opcode nunca se reinstauró tras Genesis. Por tanto, `LOCK` no debe
  "modelarse" enseñándoselo al simulador: la macro misma es inválida en Bitcoin
  SV y debe eliminarse o rehacerse. `ORDLOCK` es un caso aparte y *sí*
  funciona: su prefijo/sufijo no contiene `0xb1`, así que nunca dependió del
  opcode. No los mezcles.
- **`STAS_CONTRACT`/`STAS_LOCK`/`SIGIL_NFT` incorporan `OP_CHECKSIG`**, que
  rechaza los elementos `.integer` pre‑poblados con `SimError.TypeMismatch`;
  necesitan `compileWithUnlockingScript` que aporte una firma y una clave
  pública. Para `SIGIL_NFT` la clave pública se requiere **dos veces**; consulta
  `docs/SIGIL.md` para la referencia de mainnet exacta a nivel de bytes.
- **Modelo de profundidad de `OP_PICK`/`OP_ROLL`**: el simulador respeta la
  profundidad extraída de la pila (rastrea los valores literales empujados en
  `StackItem.value`). Como una macro es un *fragmento*, la pila del llamante se
  modela como ilimitada: alcanzar una profundidad por debajo de los elementos
  modelados materializa de forma perezosa elementos `.integer` en el fondo
  (`SymbolicStack.ensureDepth`), así que `OP_XSWAP[100]` y
  `PUSHTX_FRAGMENT[10]` compilan y su `max_stack_height` notificado incluye la
  profundidad que alcanzan. Se producen errores para una profundidad negativa,
  una profundidad `>= max_stack_elements`, y una profundidad no entera. Una
  profundidad que no es un literal conocido estáticamente (p. ej.
  `OP_DEPTH OP_PICK`) mantiene las alturas correctas y produce un elemento de
  tipo `.unknown`.
- **Las macros con saldo neto negativo aún pueden desbordar por debajo en
  bucles**: las macros que solo hacen pop (`SAFE_DIV`, `RANGE_CHECK`)
  desbordan los 4 elementos pre‑poblados al iterar (p. ej.
  `LOOP[10]{ SAFE_DIV }` → `SimError`). `OP_XDROP[n]` ya no desborda, porque
  `OP_ROLL` materializa los elementos del llamante que alcanza. Prefiere macros
  neutras o que hacen crecer la pila (`OP_XSWAP`, `OP_XROT`, `OP_HASHCAT`) en
  las propiedades con bucles.
- **El iterador `<i>` ya está soportado**: el analizador acepta `<i>` tanto como
  sentencia del cuerpo de un bucle como dentro de listas de argumentos de macros
  (p. ej. `LOOP[n]{ RANGE_CHECK[<i>,100] }`). El índice recorre `0..n-1`; las
  macros que requieren `arg >= 1` (p. ej. `OP_XSWAP[<i>]`) fallan en la primera
  iteración (`i=0`). Fuera del cuerpo de un `LOOP`, `<i>` sigue siendo inválido.
- **`compileComptime` devuelve slices colgantes**: su resultado vive en un búfer
  `FixedBufferAllocator` local a la pila; nunca lo retengas ni lo compares en
  tiempo de ejecución. Usa `compile` en tiempo de ejecución para las
  aserciones.
- **`@intCast` necesita un tipo de destino inferible** en aritmética; primero
  vincúlalo a una variable con tipo. `std.fmt.bufPrint` necesita `{s}` (no `{}`)
  para slices. Consulta `LESSONS_ZIG.md` para todas las trampas del lenguaje.

## Opciones de compilación y hashing
`CompileOptions` (target, `enforce_standardness`, `max_script_size`,
`max_stack_elements`, `max_push_size`, `emit_asm`) se aplica hash literalmente en
el hash del resultado. Cambiar cualquier opción cambia el hash incluso cuando el
bytecode es idéntico. Preserva esta invariante.

## CI
`.github/workflows/ci.yml` hace checkout de este repositorio y ejecuta
`zig build test` en Debug y ReleaseSafe. El gestor de paquetes de Zig descarga
las dependencias automáticamente desde GitHub (consulta `build.zig.zon`), así
que no se necesita un checkout hermano. Mantenlo sincronizado si cambian las
URLs/hashes de las dependencias o la versión de Zig.

## Documentación
- `README.md` — descripción general del proyecto, características, macros.
- `docs/` — `blueprint.md`, `dsl_grammar.md`, `macro_reference.md`,
  `article_analysis.md`, `bsvz-macro-instrucciones.md`, `PUSHTX.md`,
  `SIGIL.md` (referencia de Sigil en mainnet exacta a nivel de bytes), y
  `TESTING.md` (cobertura + líneas base de referencia de benchmarks).
- `LESSONS_ZIG.md` — lecciones específicas de Zig y del proyecto (léelo cuando
  algo compile pero no deba, o falle por razones no evidentes).

## Etiqueta de commits
- Mantén el árbol de trabajo limpio; haz commit solo de los archivos previstos
  (ejecuta `git status` primero).
- Escribe mensajes de commit concisos e imperativos que sigan el estilo
  existente (p. ej. `test: …`, `fix: …`).
- No hagas commit de secretos ni claves. No hagas push salvo que se pida
  explícitamente.
