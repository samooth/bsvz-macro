[English](TESTING.md) · **Español**

# Guía de pruebas

Este documento describe cómo ejecutar, medir la cobertura y evaluar el rendimiento
de la suite de pruebas de `bsvz-macro`, además de recomendaciones para mantener
la suite saludable a medida que el proyecto crece.

## Ejecutar las pruebas

Todas las pruebas están conectadas a un único paso de `zig build`:

```sh
zig build test
```

Esto compila y ejecuta cada módulo de pruebas en `tests/` además de los bloques
de prueba en el código fuente de `src/lib.zig` y `src/bolt.zig`. Cada módulo es
una raíz de pruebas separada, de modo que los fallos quedan aislados por archivo.
Al momento de escribir esto, la suite contiene **342 pruebas aprobadas** en:

- `tests/lexer_tests.zig`, `tests/parser_tests.zig`, `tests/expander_tests.zig`,
  `tests/simulator_tests.zig`, `tests/validator_tests.zig` — cobertura de
  pruebas unitarias + negativas + casos límite por módulo.
- `tests/flags_tests.zig` — sistema de banderas de compilación condicional (eras,
  `@has`, `@limit`, `@network`, `@standardness`, `@compileError`,
  compatibilidad heredada, tabla de derivación era→característica).
- `tests/negative_tests.zig` — cobertura de condiciones de error (lexer/parser/
  expander/simulator/validator).
- `tests/bolt_port_tests.zig` — macros de contrato BOLT (b017): cada sufijo de
  covenant embebido se hashea y se compara con las huellas dactilares doradas
  sha256 publicadas en el `REGISTRY` de b017; los locks compuestos se verifican
  contra el diseño exacto de bytes de push de datos inicial + sufijo, además de
  casos de aridad / hex malformado que fallan de forma cerrada.
- `tests/pushtx_fast_tests.zig` — pares FAST de pila alternativa WP1605 §1.4 +
  el punto de entrada de simulación de extremo a extremo
  `compileWithUnlockingScript`.
- `tests/property_tests.zig` — **invariantes basados en propiedades**
  (determinismo, desenrollado de bucles, composición, selección condicional de
  banderas, entradas aleatorizadas).
- `tests/benchmark_tests.zig` — pruebas de humo de rendimiento + pruebas de
  estrés.
- `tests/helpers.zig`, `tests/test_data.zig` — autopruebas de las utilidades de
  prueba mismas (constructores + ayudantes de aserción).
- `tests/examples_tests.zig`, `tests/canonical.zig`, `tests/macro_e2e.zig`,
  `tests/stack_sim.zig` — cobertura de ejemplos / de extremo a extremo.
- `tests/script_engine_tests.zig` — pruebas de humo del cableado de
  `ScriptEngine` de bsvz (motor real, sin mocks).
- `tests/bridge_tests.zig` — ayudantes de salida de billetera P2PKH/P2SH/PELS.
- `tests/diagnostics_tests.zig` — reporte de errores de `compileWithDiagnostics`
  + `SourceLocation`.
- `tests/user_macros_tests.zig` — flujos de `MacroTable` definida por el usuario
  + `registerMacro`.

### CLI

El ejecutable de CLI se construye con `zig build` (se instala en
`zig-out/bin/bsvz-macro`). Pruébalo directamente:

```sh
echo 'OP_DUP OP_DROP' | zig-out/bin/bsvz-macro -        # -> 7675, exit 0
echo 'UNKNOWN' | zig-out/bin/bsvz-macro -               # diagnostics, exit 1
zig-out/bin/bsvz-macro --era nada - < /dev/null         # usage error, exit 2
```

La lógica pura (`runCliFromArgs`) está diseñada para seguir siendo testeable a
nivel unitario sin lanzar un proceso; registrar `tests/cli_tests.zig` es el
siguiente paso natural de cableado si la superficie crece.

### Sanitizadores / modo release

```sh
zig build test -Doptimize=ReleaseSafe   # enables safety checks + stack traces
```

## Estructura y convenciones de las pruebas

- **Ayudantes** en `tests/helpers.zig`: `compileDefault`, `compileWith`,
  `compileExpectError`, `expectBytecodeLength`, `expectDeterministicBytecode`,
  `expectBytecodeEquals`, `expectHashChangesWithOptions`, además de un pequeño
  PRNG determinista (`helpers.Prng`) para entradas basadas en propiedades.
- **Constructores** en `tests/test_data.zig` (`ScriptBuilder`) para construir
  fuentes de script sin concatenación de cadenas.
- **Nombres Given/When/Then** se usan cuando mejoran la legibilidad, p. ej.
  `"property: LOOP[n]{ OP_DUP } peak stack height equals n"`.
- Al agregar una prueba que compile una fuente, prefiere los ayudantes en lugar
  de reincrustar `bsvz_macro.compile` + `defer deinit` para que las fugas de
  memoria sigan siendo verificadas y los fallos se lean con claridad.

## Reporte de cobertura

Zig admite cobertura basada en instrumentación. Habilitarla para este proyecto
requeriría conectar la bandera de cobertura a cada paso de compilación de
pruebas en `build.zig`, y luego postprocesar la ejecución con `llvm-cov`
(incluido con Zig):

```sh
zig build test -Dcoverage
llvm-cov report ./.zig-cache/o/*/test \
  --instr-profile ./.zig-cache/o/*/test.profdata \
  --object ./.zig-cache/o/*/test
```

> **Estado:** el campo `Step.Compile.coverage` que exponían compilaciones
> anteriores de Zig 0.16 **no está presente** en esta compilación de Zig
> 0.16.0-dev, por lo que la bandera aún no está conectada. El reporte de
> cobertura está documentado como una tarea futura de cableado; hasta entonces,
> la suite de pruebas se verifica únicamente en cuanto a corrección y fugas de
> memoria (consulta "Validación" arriba). Para agregarla, cada paso
> `addTest(...)` en `build.zig` necesita la instrumentación habilitada mediante
> el mecanismo que exponga el sistema de construcción de Zig instalado (revisa
> los campos de `std.Build.Step.Compile` para la versión actual), y una opción
> `-Dcoverage` propagada a través de ellos.

`zig build test` produce el binario de pruebas bajo `.zig-cache/o/*/`. Las
invocaciones manuales de `zig test` deben referenciar las fuentes de paquetes en
caché del caché global de Zig en lugar de rutas locales hermanas.

Consulta `build.zig.zon` (las dependencias se obtienen automáticamente) y
`.github/workflows/ci.yml` para la configuración de CI. El gestor de paquetes de
Zig descarga y almacena en caché `bsvz` en la primera compilación, por lo que
tampoco se necesita una copia manual para la cobertura.

## Puntos de referencia y rendimiento

`tests/benchmark_tests.zig` es intencionalmente ligero: cada prueba
`bench:`/`stress:` ejecuta una ruta caliente muchas veces y solo falla por
**corrección** o **tiempo agotado**, no por tiempos absolutos. Esto mantiene la
CI rápida y portable.

Para detectar regresiones de rendimiento, ejecuta la suite y registra los tiempos
localmente:

```sh
time zig build test
```

Flujo de trabajo recomendado para los puntos de referencia:

1. Después de un cambio significativo, ejecuta `time zig build test` en una
   máquina silenciosa.
2. Registra los tiempos de `bench:`/`stress:` en una nota breve (o un artefacto
   de CI).
3. Si una prueba `bench:` regresa de forma notable, aplica bisección al cambio
   antes de fusionar.

**No** afirmes umbrales estrictos de latencia en el árbol de código — las
máquinas de CI varían demasiado. Mantén las pruebas de estrés como pruebas de
humo (ejercitan bucles profundos / entradas grandes) y trata los números
absolutos como puntos de referencia fuera de banda.

## CI

Consulta `.github/workflows/ci.yml`. Hace checkout de `bsvz-macro` y ejecuta
`zig build test` tanto en modo debug como en `ReleaseSafe`. Las dependencias se
obtienen automáticamente desde GitHub mediante el gestor de paquetes de Zig, por
lo que no se necesita ninguna copia hermana de `bsvz`/`zig-wallet-toolbox`.
