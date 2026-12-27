[English](LESSONS_ZIG.md) · **Español**

# Lecciones aprendidas al trabajar con Zig en bsvz-macro

## Las dependencias se descargan de GitHub
El proyecto declara las dependencias como archivos Git fijados (`pinned`) en
`build.zig.zon` (descargados por el gestor de paquetes de Zig; no hace falta un
checkout hermano):
```zig
.bsvz = .{
    .url = "https://github.com/samooth/bsvz/archive/<commit>.tar.gz",
    .hash = "bsvz-0.1.0-wvsL-dviFQDU2Al1QQBlT1s8lDJPmNDXLWdg1-1Q4fBw",
},
.zig_wallet_toolbox = .{
    .url = "https://github.com/samooth/zig-wallet-toolbox/archive/<commit>.tar.gz",
    .hash = "zig_wallet_toolbox-0.1.0-yWfVolP1BADleEjqRBsj38XcHaWp2LnYkw7RzsHS0-hG",
},
```
Para actualizar o fijar una dependencia, usa
`zig fetch --save <tarball-or-git-url>`; escribe automáticamente el `.url` +
`.hash` correctos en `build.zig.zon`. CI no necesita hacer checkout de las
dependencias como hermanas.

## Cada archivo de pruebas es una raíz separada
En `build.zig`, `test_step` depende de muchos pares `addTest`/`addRunArtifact`,
cada uno con su propio `root_module`. En consecuencia:
- Los helpers de pruebas (`helpers.zig`, `test_data.zig`) deben ser `pub` e
  importarse explícitamente en cada archivo de pruebas.
- No hay compartición implícita de utilidades de pruebas entre raíces de
  pruebas; la duplicación solo se evita importando los módulos de helpers.

## Las opciones de compilación se aplican al hash literalmente
La estructura `CompileOptions` (en `src/lib.zig`) se aplica al hash mediante:
```zig
hasher.update(std.mem.asBytes(&options))
```
Cambiar cualquier campo, incluso los que no afectan al bytecode emitido como
`.emit_asm`, altera el hash final. Las pruebas de propiedades que afirman la
estabilidad del hash deben fijar todas las opciones o esperar explícitamente un
cambio cuando se alterna una opción.

## Error del argumento de profundidad del simulador (corregido)
`src/simulator/engine.zig` solía extraer el valor de profundidad de
`OP_PICK`/`OP_ROLL` y luego fijar `n = 0` a fuego, ignorando la profundidad
real. La corrección requirió dos cambios:
- **Rastrear valores literales**: `StackItem` ganó un campo `value: ?i64`,
  poblado por `OP_0`/`OP_1..OP_16`/`OP_1NEGATE`, opcodes directos
  `push`/`PUSHDATA*` (decodificados mediante `decodeScriptNum`, limitados a 8
  bytes), y `pushedValue`. `OP_PICK`/`OP_ROLL` ahora leen `n_item.value` y lo
  usan como profundidad.
- **Modelar la pila del llamante como ilimitada**: una macro es un *fragmento*,
  así que los cuatro elementos pre‑poblados no son toda la historia.
  `SymbolicStack.ensureDepth` materializa de forma perezosa los elementos
  faltantes en el fondo de la pila (como `.integer`, coincidiendo con la
  convención de pre‑poblado existente). Esto permite compilar `OP_XSWAP[100]` y
  `PUSHTX_FRAGMENT[10]`; su `max_stack_height` notificado cuenta hasta dónde
  llega el fragmento. Los errores de profundidad siguen disparándose para una
  profundidad negativa, una profundidad `>= max_stack_elements`, o un argumento
  de profundidad no entero.

Una profundidad que no es un literal conocido estáticamente (p. ej.
`OP_DEPTH OP_PICK`) mantiene correctas las alturas de pila pero produce un
elemento de tipo `.unknown` en la cima, de modo que el simulador se mantiene
conservador en lugar de adivinar.

## Consumo de pila de `OP_XDROP[2]`
La macro se expande a:
```zig
emitMinimalPushInt(n - 1);   // push depth argument
emitOpcode(.OP_ROLL);        // consumes the depth value (pops it)
emitOpcode(.OP_DROP);        // drops another item
```
Con el motor pre‑poblando cuatro enteros, cada iteración tiene un neto de
**-1**:
- `+1` de `push(n - 1)`,
- `-1` de `OP_ROLL` (elimina la profundidad que acabamos de empujar),
- `-1` de `OP_DROP`.
Iterar cinco o más veces, por tanto, desborda la pila por debajo.

## Las utilidades auxiliares reducen el código repetitivo
Añadir helpers pequeños y enfocados a `tests/helpers.zig` mantiene legibles las
pruebas de propiedades:
- `expectDeterministicBytecode(allocator, source)` – compila dos veces y compara
  el bytecode.
- `expectBytecodeEquals(allocator, a, b)` – compara el bytecode de dos fuentes.
- `expectHashChangesWithOptions(allocator, source, base, variant)` – afirma que
  cambiar las opciones cambia el hash.
- `helpers.Prng` – un PRNG xorshift32 sencillo para entradas aleatorias
  reproducibles en pruebas de propiedades.

Cada nueva prueba en `tests/property_tests.zig` ahora se lee como una aserción
de una o dos líneas en lugar de repetir la lógica de compilar/deinit/comparar.

## PRNG determinista para pruebas de propiedades
Las crates externas o las fuentes no deterministas como `std.rand` son
innecesarias para las pruebas basadas en propiedades en Zig. Un diminuto PRNG
xorshift32 (`helpers.Prng`) proporciona:
- Flujos reproducibles a partir de una semilla fija.
- Generación uniforme de enteros mediante `.range(max)`.
- Cero dependencias y sin sobrecarga en tiempo de ejecución más allá de unas
  pocas operaciones con enteros.

Impulsa la prueba "las fuentes compilables aleatorias son deterministas", que
genera 200 scripts aleatorios a partir de un alfabeto de opcodes seguros y
afirma que cualquier fuente que compile lo hace de forma determinista.

## Nota sobre la sustitución del iterador (`<i>`)
El lexer emite tokens `.iterator_var` para `<i>`. El analizador ahora los
acepta tanto como sentencia (`AstNode.iterator_ref`) como dentro de listas de
argumentos de macros (`parseArg`). El `substituteIterator` del expansor
sustituye cada `iterator_ref` cuyo nombre coincide con el `iterator_var` del
bucle por un `integer_literal` del índice actual (0..n-1) antes de la
expansión. Como resultado, `LOOP[n]{ RANGE_CHECK[<i>,100] }` se expande a la
concatenación de `RANGE_CHECK[0,100]`, `RANGE_CHECK[1,100]`, … .

Advertencias:
- `<i>` solo tiene sentido dentro del cuerpo de un `LOOP`; fuera de uno sigue
  siendo un `iterator_ref` y el expansor devuelve `TypeMismatch`.
- El índice recorre `0..n-1`, así que las macros que requieren `arg >= 1`
  (p. ej. `OP_XSWAP[<i>]`) fallan en la primera iteración (`i=0`).

## Trampas del lenguaje Zig (aprendidas en esta sesión)
Semánticas específicas de Zig que dieron problemas a la implementación y son
fáciles de olvidar:

### `@intCast` necesita un tipo de destino inferible
Dentro de una expresión binaria, `@intCast` no puede inferir su tipo de
resultado:
```zig
// ERROR: @intCast must have a known result type
const len = @intCast(n) * single.byte_length;
// OK: bind to a typed variable first
const n_u32: u32 = @intCast(n);
const len: u32 = n_u32 * single.byte_length;
```
El tipo de destino del cast debe poder recuperarse del contexto; un
`@intCast(x)` desnudo en una expresión aritmética no basta.

### `std.fmt.bufPrint` requiere `{s}` para slices
Un argumento `[]const u8` debe usar el especificador `{s}`, no `{}`:
```zig
// ERROR: cannot format slice without a specifier (i.e. {s}, {x}, {b64}, or {any})
const s = try std.fmt.bufPrint(&buf, "LOOP[{}]{{ {} }}", .{ n, macro });
// OK
const s = try std.fmt.bufPrint(&buf, "LOOP[{}]{{ {s} }}", .{ n, macro });
```

### `compileComptime` devuelve slices colgantes en tiempo de ejecución
`bsvz_macro.compileComptime` ejecuta `compile` contra un
`std.heap.FixedBufferAllocator` respaldado por un `buf: [4096]u8` **local a la
pila**. Por tanto, el `bytecode`/`asm_text` devueltos apuntan a memoria que se
libera cuando la función retorna. Comparar esos slices en tiempo de ejecución
(p. ej. `comptime bsvz_macro.compileComptime(...)` y luego leer `.bytecode`) es
un riesgo de uso tras liberación (use‑after‑free). Usa `compile` en tiempo de
ejecución para cualquier aserción que inspeccione el resultado más allá del
límite de la función.

### `zig build test` oculta los recuentos de éxito
Cuando todas las pruebas pasan, `zig build test` sale con 0 y **no imprime
ningún resumen por prueba**; solo se muestran los fallos. Confirma éxito/fallo
mediante el código de salida del proceso, no mediante una línea "N passed". Para
ver recuentos, fuerza un fallo o ejecuta un módulo directamente.

### Indicadores de módulo manuales de `zig test`
Montar a mano los indicadores de módulo de `zig test` falla con *"main module
provided both by '-M…' and by positional argument"* si un `-Mname=path` también
colisiona con la raíz. La forma que funciona es:
```sh
zig test -ODebug --dep bsvz-macro --dep bsvz \
  -Mroot=tests/property_tests.zig \
  -Mbsvz-macro=src/lib.zig -Mbsvz=$(zig env ZIG_GLOBAL_CACHE_DIR)/.../bsvz/lib.zig \
  -Mzig-wallet-toolbox=$(zig env ZIG_GLOBAL_CACHE_DIR)/.../zig-wallet-toolbox/lib.zig --dep bsvz-macro
```
es decir, entrega la raíz mediante `-Mroot=` y declara las aristas de
dependencia con `--dep`, en lugar de pasar el archivo de pruebas como argumento
posicional. Cuando las dependencias se descargan (no son hermanas locales),
apunta `-Mbsvz`/`-Mzig-wallet-toolbox` a las fuentes del paquete en caché bajo
la caché global de Zig, o simplemente ejecuta las suites mediante
`zig build test`.

---
*Generado durante la sesión de mejoras de pruebas el 2026-08-28.*

### Los umbrales fijos de indicadores se pudren
La implementación original de indicadores condicionales comparaba `@version[N]`
con un `ver <= 2` fijo a fuego y trataba `@chronicle` como alias de `@bsv`
(ambos se activaban en cualquier objetivo BSV). El rediseño reemplaza ambos con
evaluación basada en datos: `@version[N]` lee `options.protocol_version`, y
`@chronicle` lee la era efectiva. Lección: nunca codifiques constantes de
protocolo en el expansor; ponlas en `src/options.zig` (única fuente de verdad) y
deriva todo lo demás.

### `packed struct` + `inline for` da una búsqueda gratuita por cadena
`FeatureSet.hasByName(name)` / `isKnownFeature(name)` usan
`inline for (@typeInfo(...).@"struct".fields)` sobre una estructura empaquetada:
una coincidencia de nombres desenrollada en tiempo de compilación que a la vez
sirve de registro. Añadir una característica significa añadir un campo; no hay
cambios en el analizador ni en el expansor. El mismo patrón funciona para enums
(`Era.fromString`).

### Las cargas condicionales necesitan copia profunda en la sustitución de iteradores
`substituteIterator` clona el AST en cada iteración del bucle. Cuando una carga
de unión transporta slices en el montículo (`Condition.has_feature: []const u8`),
una copia superficial las aliasa al original. El caso `.conditional` debe
duplicar las cargas de cadena (véase `substituteNode`) o el nodo sustituido
libera memoria que no posee. Si una variante futura de Condition gana una carga
de slice, amplía ese switch.

### Brechas en nombres de opcodes de la dependencia: condiciona la solución alternativa a la versión
Cuando una dependencia va por detrás de la especificación (bsvz 0.1.0 carecía de
`OP_LSHIFTNUM`/`OP_RSHIFTNUM`), evita bifurcar nombres en el DSL de forma
permanente. Mantén un sustituto documentado (`OP_NOP7`), informa aguas arriba, y
cambia a los nombres reales cuando llegue la versión: bsvz 0.2.0 añadió
`OP_SUBSTR`/`OP_LEFT`/`OP_RIGHT`/`OP_LSHIFTNUM`/`OP_RSHIFTNUM`/`OP_2MUL`/`OP_2DIV`
como variantes de primera clase con `OP_NOP4`–`OP_NOP8` conservados como alias,
de modo que tanto los scripts antiguos como los nuevos siguen siendo analizados
léxicamente.

### El simulador debe aprender las formas de pila de los nuevos opcodes
Añadir un nombre al mapa del lexer no basta. Cada nuevo opcode necesita su
efecto neto en la pila en `src/simulator/engine.zig` (`substr/left/right` son
−1, `lshiftnum/rshiftnum` son −1, `2mul/2div` son neutros); de lo contrario,
`max_stack_height` informa mal en silencio y las operaciones con saldo negativo
ocultan el desbordamiento por debajo de la pila. Cuando bsvz cambia el nombre de
una familia de opcodes, poda los nombres antiguos de las ramas de no‑hacer‑nada
del simulador (`.OP_NOP4`–`.OP_NOP8` tuvieron que salir del caso NOP) o ambas
ramas reclamarán el mismo byte.

---
*Añadido durante la sesión de rediseño del sistema de indicadores el 2026-08-30.*
