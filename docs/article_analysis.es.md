[English](article_analysis.md) · **Español**

# Expansión de Macros en Bitcoin Script
## Resumen y Análisis del artículo de Substack

> **Título original:** Expansión de Macros in Bitcoin Script  
> **Autor:** Craig Wright (publicado en [Substack](https://singulargrit.substack.com/p/macro-expansión-in-bitcoin-script))  
> **Fecha de lectura:** Agosto 2026  
> **Enfoque:** Teoría de autómatas, compiladores wallet-side y computación estática en Bitcoin Script

---

## Tabla de Contenidos

1. [Resumen Ejecutivo](#1-resumen-ejecutivo)
2. [El Argumento Central: Script como 2PDA](#2-el-argumento-central-script-como-2pda)
3. [La Solución: Wallet-Side Expansión de Macros](#3-la-solución-wallet-side-macro-expansión)
4. [Familia Canónica de Macros](#4-familia-canónica-de-macros)
5. [Formalismo Matemático](#5-formalismo-matemático)
6. [Álgebra de Stack y Verificación Simbólica](#6-álgebra-de-stack-y-verificación-simbólica)
7. [Arquitectura del Compilador](#7-arquitectura-del-compilador)
8. [Higiene y Boundedness](#8-higiene-y-boundedness)
9. [Manejo de Errores](#9-manejo-de-errores)
10. [Implicaciones para BSV](#10-implicaciones-para-bsv)
11. [Crítica y Limitaciones](#11-crítica-y-limitaciones)
12. [Conclusiones](#12-conclusiones)

---

## 1. Resumen Ejecutivo

El [artículo](https://singulargrit.substack.com/p/macro-expansión-in-bitcoin-script) presenta una visión formal de Bitcoin Script no como un lenguaje limitado, sino como un **autómata de pila de dos stacks (2PDA)** — computacionalmente equivalente a una máquina de Turing, siempre y cuando todo el control de flujo sea **estáticamente acotado y desenrollado en tiempo de compilación**.

La tesis práctica es: en lugar de modificar el protocolo para añadir loops, recursión o nuevos opcodes, se traslada toda la complejidad al **wallet**, que funciona como un compilador macro-expansor. El wallet transforma un lenguaje simbólico de alto nivel (macros parametrizados) en secuencias planas de opcodes legacy. El nodo nunca ve un macro; solo ejecuta bytecode estático, acíclico y determinista.

> *"You write the loop once, but emit it many times — fully expanded, and verifiable by the node interpreter as a static script."*

---

## 2. El Argumento Central: Script como 2PDA

### 2.1 El modelo de dos pilas

Bitcoin Script maneja dos estructuras LIFO durante la ejecución:

- **Main Stack (S):** La pila principal donde la mayoría de opcodes operan.
- **Alt Stack (A):** Pila secundaria accesible vía `OP_TOALTSTACK` y `OP_FROMALTSTACK`.

Desde la teoría de lenguajes formales, esta configuración constituye un **two-stack pushdown automaton (2PDA)**. Un 2PDA es conocido por ser equivalente en poder computacional a una **máquina de Turing universal**.

### 2.2 Por qué es Turing-equivalente (condicionalmente)

La equivalencia funciona así:
- Una pila simula el **lado izquierdo** de la cinta de Turing.
- La otra pila simula el **lado derecho** de la cinta.
- Los movimientos del cabezal se simulan haciendo pop de una pila y push en la otra.

**Pero hay una condición crítica:** esta equivalencia solo se mantiene si todo el control de flujo es **estáticamente acotado**. No puede haber loops dinámicos, recursión en runtime, ni memoria no acotada. El "programa" debe tener una trayectoria fija y finita para cualquier input.

### 2.3 La restricción de Bitcoin: intencionalmente total

Bitcoin impone límites estrictos que hacen la computación **total** (siempre termina):
- Tamaño de script acotado (~10,000 bytes en BTC, 1GB en BSV consenso)
- Stack limitado (~1,000 elementos)
- Sin `OP_JUMP`, `OP_CALL`, `OP_LOOP`, `OP_RECURSE`
- Evaluación no interactiva: un solo programa contra un input de transacción

El artículo argumenta que Bitcoin no está "subpotenciado" — está **intencionalmente total** sobre un espacio simbólico finito. La complejidad no se elimina; se traslada al compilador.

### 2.4 Analogía con hardware

El autor compara este modelo con:
- **FPGAs:** donde el diseñador escribe lógica estructurada que se sintetiza en un circuito físico estático.
- **zk-SNARKs:** donde un programa se "desenrolla" en un circuito aritmético acíclico.

En ambos casos, la expresividad se logra mediante **transformación estática**, no extensión dinámica del runtime.

---

## 3. La Solución: Wallet-Side Expansión de Macros

### 3.1 Separación de responsabilidades

| Componente | Rol | Complejidad |
|---|---|---|
| **Wallet / Compilador** | Macro expansión, verificación simbólica, generación de bytecode | Alta (abstracción, estructura, lógica) |
| **Nodo / ScriptEngine** | Ejecución de opcodes legacy, validación de consenso | Baja (determinista, acíclico, finito) |

El wallet es donde ocurre toda la "computación simbólica". El nodo solo valida transiciones de estado finitas.

### 3.2 El loop como desenrollado estático

En lugar de:
```
for i in 0..n:
    body(i)
```

El compilador emite:
```
body(0)
body(1)
body(2)
...
body(n-1)
```

Cada `body(i)` es una secuencia concreta de opcodes. El resultado es un **grafo acíclico de flujo de datos** (DAG), no un programa con control dinámico.

### 3.3 Propiedades del modelo

- **Inmutabilidad del protocolo:** No se necesitan forks, soft-forks ni nuevos opcodes.
- **Compatibilidad total:** El bytecode expandido es indistinguible de Script escrito a mano.
- **Verificabilidad:** Se puede publicar el source macro + parámetros, y cualquiera puede reproducir el bytecode.
- **Determinismo:** Mismo source + mismos parámetros = mismo bytecode, bit a bit.

---

## 4. Familia Canónica de Macros

El artículo define un conjunto mínimo pero expresivo de macros que cubren las operaciones más frecuentes en el diseño de contratos.

### 4.1 OP_XSWAP_n

**Propósito:** Intercambiar el elemento superior del stack con el n-ésimo elemento desde arriba.

**Expansión:**
```
PUSH(n-1) OP_PICK       ; copia S[n-1] al top
PUSH(n-1) OP_ROLL       ; mueve S[0] a profundidad n-1
OP_SWAP
OP_DROP
```

**Transformación de stack (n=3):**
```
[a, b, c] -> [c, b, a]
```

**Uso:** Reordenar operandos sin romper el determinismo del stack.

### 4.2 OP_XDROP_n

**Propósito:** Eliminar el n-ésimo elemento desde arriba sin afectar el resto.

**Expansión:**
```
PUSH(n-1) OP_ROLL
OP_DROP
```

**Transformación de stack (n=4):**
```
[a, b, c, d] -> [a, b, c]
```

**Uso:** Limpiar valores intermedios o de contexto.

### 4.3 OP_XROT_n

**Propósito:** Rotar el n-ésimo elemento al tope, desplazando los elementos superiores hacia abajo.

**Expansión:**
```
PUSH(n-1) OP_ROLL
```

**Transformación de stack (n=5):**
```
[a, b, c, d, e] -> [e, a, b, c, d]
```

**Uso:** Simular registros o slots de datos estructurados.

### 4.4 OP_HASHCAT

**Propósito:** Duplicar el elemento superior, calcular su hash y concatenar el resultado al original.

**Expansión (BSV con OP_CAT habilitado):**
```
OP_DUP
OP_SHA256
OP_SWAP
OP_CAT
```

**Transformación:**
```
[x] -> [x || SHA256(x)]
```

**Fallback (BTC donde OP_CAT está deshabilitado):**
- El compilador calcula `SHA256(x)` off-chain y emite dos `PUSHDATA` literales.
- La concatenación no es expresable en Script y debe manejarse estructuralmente.

**Uso:** Token locking, address-derived commitments, binding de identidad.

### 4.5 LOOP[n]{body(i)}

**Propósito:** Repetir una plantilla `body(i)` exactamente `n` veces con sustitución de parámetros.

**Ejemplo:**
```
LOOP[3]{ OP_<i> OP_DUP OP_MUL }
```

**Expansión:**
```
OP_0 OP_DUP OP_MUL
OP_1 OP_DUP OP_MUL
OP_2 OP_DUP OP_MUL
```

**Uso:** Iteración estática sobre estructuras tipo array, aritmética por lotes, progresión de estado determinista.

### 4.6 Propiedades de la familia canónica

Cada macro es:
- **Pura sintáctica:** sin interpretación en runtime
- **Finita y acíclica:** termina sin condicionales ni jumps
- **Paramétrica sobre N:** acepta solo literales enteros no negativos
- **Composable:** puede anidarse en cuerpos de loop u otros macros
- **Legacy-safe:** emite solo opcodes del set base de 2009

---

## 5. Formalismo Matemático

### 5.1 Definición de macro

Un macro **M** se define formalmente como una tripleta:

> **M = <sigma, pi, rho>**
>
> donde:
> - **sigma** pertenece a Sigma: nombre simbólico (ej. "OP_XSWAP", "LOOP")
> - **pi = [p1, p2, ..., pk]:** lista ordenada de parámetros formales (enteros)
> - **rho: Z^k -> Omega+:** función que mapea k-tuplas de enteros a secuencias finitas de opcodes

Omega es el conjunto de opcodes base de Bitcoin (2009). Omega+ es la clausura de Kleene (todas las secuencias finitas no vacías sobre Omega).

### 5.2 Restricciones de rho

Para que un macro sea válido, su función de expansión debe cumplir:

1. **Totalidad:** rho termina en pasos finitos para toda entrada válida.
2. **Expansión finita:** rho(n1,...,nk) devuelve una lista acotada por una constante estática.
3. **Validez de opcodes:** todos los elementos de la salida pertenecen a Omega.
4. **Solidez de stack:** para precondición P y postcondición Q declaradas, la secuencia de opcodes transforma P en Q correctamente.
5. **No-interactividad:** la expansión es stateless, sin side-effects, e independiente del orden de invocación.

### 5.3 Ejemplo: OP_XDROP

**M = OP_XDROP, pi = [n]**

```
rho(n) = [PUSH(n-1), OP_ROLL, OP_DROP]
```

**Expansión de OP_XDROP_4:**
```
OP_3
OP_ROLL
OP_DROP
```

Transforma `[a, b, c, d]` en `[a, b, c]`.

### 5.4 Encoding de parámetros

Cuando un parámetro entero se emite como push:

| Rango | Encoding |
|---|---|
| 0 | OP_0 (0x00) |
| 1-16 | OP_1..OP_16 (0x51..0x60) |
| -1 | OP_1NEGATE (0x4f) |
| 17-75 | [0x01, byte] |
| 76-255 | PUSHDATA1 + 1 byte length |
| 256-65535 | PUSHDATA2 + 2 bytes length |
| > 65535 | PUSHDATA4 + 4 bytes length |

El compilador selecciona siempre la representación minimal.

---

## 6. Álgebra de Stack y Verificación Simbólica

### 6.1 Configuración de ejecución

El estado de ejecución en cualquier paso es el par:

> **C = (S, A)**
>
> S = [s0, s1, ..., sn-1] (main stack, s0 = top)
> A = [a0, a1, ..., ak-1] (alt stack)

Cada opcode **op** es una función parcial:

> **f_op: C -> C'**

### 6.2 Ejemplos de reescritura simbólica

**OP_DUP:**
```
S = [x, ...]  =>  S' = [x, x, ...]
```

**OP_PICK:**
```
S = [n, s0, s1, ..., sn, ...]  =>  S' = [sn, s0, s1, ..., sn, ...]
```

**OP_ROLL:**
```
S = [n, s0, s1, ..., sn, ...]  =>  S' = [s1, ..., sn, s0]
```

**OP_SWAP:**
```
S = [x, y, ...]  =>  S' = [y, x, ...]
```

### 6.3 Composición de funciones

Para un macro M(n) que expande a `[op1, op2, ..., opk]`:

> **f_M(n) = f_opk o f_op(k-1) o ... o f_op1**

El compilador simboliza f_M(n) para verificar:
- Que la profundidad del stack nunca sea insuficiente
- Que el estado final del stack coincida con la postcondición Q declarada
- Que la altura máxima del stack no exceda límites de consenso

### 6.4 Ejemplo de simulación: OP_XSWAP_3

**Stack simbólico inicial:**
```
S = [x0, x1, x2, x3, ..., xn]
```

**Paso a paso:**
```
OP_2            -> [2, x0, x1, x2, x3, ..., xn]
OP_PICK         -> [x2, x0, x1, x2, x3, ..., xn]
OP_2            -> [2, x2, x0, x1, x2, x3, ..., xn]
OP_ROLL         -> [x0, x1, x2, x3, ..., xn, x2]  (wait, correction)
```

**Corrección del artículo:**
```
OP_2 OP_PICK    -> [x2, x0, x1, x2, x3, ..., xn]
OP_2 OP_ROLL    -> [x0, x1, x2, x3, ..., xn]  (x2 movido al top)
OP_SWAP         -> [x2, x1, x0, x3, ..., xn]
OP_DROP         -> [x2, x1, x3, ..., xn]
```

El motor simbólico rastrea cada transformación intermedia y verifica que cada stack intermedio esté bien formado.

### 6.5 Metadatos de tipo por macro

Cada macro lleva una especificación de tipo:

> **M : P -> Q**

Donde P es el stack simbólico esperado antes de la expansión y Q es el stack después. Esto funciona como un sistema de tipos sobre el stack, donde cada macro es un morfismo entre "tipos de stack".

---

## 7. Arquitectura del Compilador

### 7.1 La tabla de macros (𝓜)

Es un mapeo determinista y de solo lectura:

> **𝓜: Sigma -> <pi, rho>**

Cada entrada define un esquema de expansión. Ejemplo de entrada:

```
M["OP_XSWAP"] = (
    ["n"],
    lambda n: [PUSH(n-1), OP_PICK, PUSH(n-1), OP_ROLL, OP_SWAP, OP_DROP]
)
```

### 7.2 Algoritmo del expander (single-pass)

```
Expand(S) -> Omega+

Input: S = [t0, t1, ..., tn] (token stream)
Output: O (opcode stream)

1. Inicializar O = [], i = 0
2. Mientras i < len(S):
   a. t = S[i]
   b. Si t pertenece a Omega (opcode base):
      - Append t a O
      - i += 1
   c. Si t pertenece a Sigma (macro):
      - Recuperar <pi, rho> = M[t]
      - Leer los siguientes |pi| tokens: args = [S[i+1], ..., S[i+|pi|]]
      - Evaluar W = rho(args)
      - Append W a O
      - i += |pi| + 1
   d. Si no: raise UnboundTokenError(t)
3. Retornar O
```

### 7.3 Propiedades del expander

- **One-pass:** sin backtracking ni lookahead más allá de la aridad del macro.
- **Stateless:** no hay program counter, branching condicional ni variables globales.
- **Puro:** dado el mismo S y M, Expand(S) siempre produce el mismo O.
- **Oblivious a semántica:** el expander no simula la máquina Script; solo hace sustitución sintáctica.

### 7.4 Feature flags para multi-chain

El compilador puede apuntar a diferentes redes mediante flags:

- **@bsv:** habilita OP_CAT, OP_SPLIT, OP_NUM2BIN, etc.
- **@chronicle:** habilita OP_SUBSTR, OP_LSHIFTNUM, números de 32MB.
- **@btc_strict:** deshabilita opcodes no presentes en BTC; emite error si se usan.

Esto permite que el mismo source macro compile a bytecode válido para diferentes redes sin cambios de protocolo.

---

## 8. Higiene y Boundedness

### 8.1 Higiene (Hygiene)

El sistema de macros es higiénico por construcción:

- **Scope aislado:** los parámetros de un macro solo existen dentro de su plantilla.
- **Sin fugas de nombres:** un parámetro `n` en `OP_XSWAP` y otro `n` en `OP_XDROP` son completamente independientes.
- **Sin estado compartido:** no hay variables globales ni ambiente.
- **Sin recursión:** la tabla de macros es un DAG; los ciclos se detectan estáticamente.
- **Evaluación eager:** los argumentos se evalúan antes de pasarse al macro.

Esto garantiza **transparencia referencial:** la misma invocación siempre expande al mismo opcode stream, independientemente del contexto circundante.

### 8.2 Boundedness (acotación)

Toda expansión debe ser finita y acotada:

| Restricción | Descripción |
|---|---|
| **Sin recursión** | Los macros no pueden invocarse a sí mismos ni formar ciclos. |
| **Loops finitos** | `LOOP[n]` expande exactamente n copias; n debe ser un literal entero. |
| **Script size** | Máx. 10,000 bytes (consenso BTC); 1GB (consenso BSV). |
| **Opcode count** | Máx. 201 (standard relay); ilimitado (consenso BSV). |
| **Stack height** | Máx. 1,000 elementos. |
| **Push size** | Máx. 520 bytes (policy); 32MB (Chronicle BSV). |

El compilador mantiene un **ledger de expansión** y aborta si se excede cualquier límite.

### 8.3 Terminación garantizada

La expansión es un cómputo acíclico:
- Cada token se visita una sola vez.
- Cada sustitución de macro es una función finita.
- No hay cómputo en runtime.
- El script de salida es finito, está bien formado y es válido bajo opcodes legacy.

Por inducción estructural, el expander siempre termina para cualquier input válido.

---

## 9. Manejo de Errores

### 9.1 Filosofía: fail-fast, no undefined behavior

El compilador es una **función parcial que es total sobre el dominio válido**. Para todo input inválido, retorna ⊥ (rechazo) en lugar de emitir bytecode parcial o incorrecto.

> *"Es mejor no emitir nada que emitir un script que los mineros puedan rechazar."*

### 9.2 Categorías de error

| Error | Causa | Respuesta del compilador |
|---|---|---|
| **UnboundMacro** | El token no existe en 𝓜 | Abortar; sugerir macros similares (fuzzy match). |
| **ArityMismatch** | Número incorrecto de argumentos | Abortar; diagnosticar esperado vs. recibido. |
| **TypeError** | Argumento no entero, negativo donde no se permite, etc. | Abortar; especificar el tipo esperado. |
| **TemplateError** | La plantilla evalúa a opcodes inválidos o pushes malformados | Abortar; reportar macro y argumentos. |
| **OverflowError** | El script expandido excede 10KB (o el límite de policy) | Abortar; reportar tamaño actual vs. límite. |
| **StackError** | El stack excedería 1,000 elementos durante la simulación | Abortar; reportar opcode y profundidad. |

### 9.3 Modos de compilación

- **Fail-fast (default):** se detiene en el primer error. Requerido para wallets en producción.
- **Debug mode:** acumula todos los errores encontrados para ayudar al desarrollador.

### 9.4 Diagnósticos estructurados

```
{
    "error": "TemplateError",
    "message": "Invalid opcode OP_PUSH17 in expansion of macro XDROP(17)",
    "location": 48,
    "context": "XDROP(17)"
}
```

Esto permite integración con CI/CD, testing automatizado y auditoría independiente.

---

## 10. Implicaciones para BSV

### 10.1 Alineación natural

El artículo está escrito desde una perspectiva general de Bitcoin Script, pero es **máximamente compatible** con BSV:

| Característica del artículo | Cómo BSV la potencia |
|---|---|
| Emisión de opcodes legacy | BSV tiene todos los opcodes habilitados (incluyendo CAT, SPLIT, MUL, DIV). |
| Scripts de tamaño arbitrario | El consenso de BSV permite hasta 1GB; la policy, típicamente 10MB. |
| OP_CAT habilitado | BSV lo tiene nativo; no se necesita fallback de precálculo. |
| Números grandes | Chronicle (2026) eleva el límite a 32MB, permitiendo aritmética masiva on-chain. |
| OTDA (0x20) | Mejora la robustez de preimages para PUSHTX, que es el siguiente paso después de las macros. |

### 10.2 Ventaja competitiva de BSV

En BTC, el sistema de macros está severamente limitado:
- OP_CAT deshabilitado -> OP_HASHCAT requiere precálculo off-chain.
- Script size 10KB -> loops desenrollados muy pequeños.
- Opcodes aritméticos limitados -> no se pueden hacer cálculos complejos.

En BSV, el mismo source macro puede expandir a scripts **órdenes de magnitud más grandes y expresivos**, manteniendo la misma compatibilidad de validación (el nodo sigue viendo solo opcodes legacy).

### 10.3 Casos de uso en BSV

- **Tokens PELS:** El script se replica a sí mismo en cada gasto; los macros generan la lógica de replicación.
- **Covenants:** Verificación de outputs usando PUSHTX; los macros construyen el preimage byte a byte.
- **Verificación STARK:** Números de 32MB permiten verificar pruebas de conocimiento cero directamente en Script.
- **DRM on-chain:** Content Covenant + License Covenant con reglas de transferencia perpetuas.

---

## 11. Crítica y Limitaciones

### 11.1 Limitaciones inherentes al modelo

1. **Input debe ser conocido en compile-time:** Si un parámetro depende de datos solo disponibles en runtime (ej. altura de bloque actual), no puede ser argumento de un macro. Debe manejarse vía `nLockTime` o lógica condicional en Script (IF/ELSE), no en macros.

2. **Explosión de tamaño:** Un loop con bound grande genera un script masivo. En BTC esto es impracticable; en BSV es viable pero costoso en fees.

3. **No reemplaza PUSHTX:** Los macros abstraen la manipulación del stack, pero PUSHTX (firma in-script que ve la transacción) requiere construcción byte a byte del preimage. Los macros pueden *ayudar* a generar ese bytecode, pero no eliminan la complejidad.

4. **Curva de aprendizaje:** Escribir macros correctos requiere entender el álgebra de stack. No es "Solidity fácil"; es un modelo de computación diferente.

### 11.2 Limitaciones del artículo

- **Sin implementación concreta:** El artículo es teórico. No hay código fuente, repositorio ni benchmarks.
- **Sin tratamiento de OP_IF/ELSE:** El artículo menciona que el flujo condicional de Script (IF/ELSE) es estático, pero no explica cómo los macros interactúan con ramas condicionales.
- **Sin análisis de costo:** No discute cuánto más caro (en satoshis/byte) es un script desenrollado frente a uno dinámico.
- **Sin referencia a sCrypt:** sCrypt ya hace algo muy similar (transpilación de TypeScript a Script). El artículo no contrasta su enfoque con sCrypt.

### 11.3 Comparación con sCrypt

| Aspecto | Expansión de Macros (artículo) | sCrypt |
|---|---|---|
| **Lenguaje fuente** | DSL macro minimalista | TypeScript con decoradores |
| **Compilador** | Wallet-side, single-pass | scrypt-ts (transpilador) |
| **Output** | Opcode stream plano | Opcode stream plano |
| **Verificación** | Stack algebra simbólica | Type checking de TS + simulación |
| **Loops** | Unrolling estático | Unrolling estático |
| **Estado** | Embebido en script (code+data) | Embebido en script (code+data) |
| **Madurez** | Teórico / blueprint | Producción (usado activamente) |

El artículo es valioso como **fundamentación teórica** y como **especificación de un compilador minimalista**, pero sCrypt ya cubre la necesidad práctica en el ecosistema BSV.

---

## 12. Conclusiones

### 12.1 Lo que el artículo logra

1. **Formaliza Bitcoin Script como 2PDA:** Demuestra rigurosamente que Script no es "subpotenciado", sino intencionalmente total sobre un espacio finito.

2. **Define un modelo de compilación wallet-side:** Muestra que toda la complejidad puede trasladarse al wallet sin tocar el protocolo.

3. **Propone una familia canónica de macros:** XSWAP, XDROP, XROT, HASHCAT y LOOP son suficientes para expresar la mayoría de las manipulaciones de stack requeridas en contratos.

4. **Establece invariantes de seguridad:** Higiene, boundedness, determinismo y fail-fast son no negociables.

5. **Conecta con teoría de compiladores:** Stack algebra, precondiciones/postcondiciones y pruebas de composición son herramientas estándar de compiladores formales aplicadas a Bitcoin.

### 12.2 Lo que significa para desarrolladores BSV

- **No necesitas esperar forks:** Puedes escribir contratos complejos hoy, usando solo opcodes de 2009.
- **El wallet es tu compilador:** Invierte en tooling wallet-side, no en lobbying por nuevos opcodes.
- **Los macros son bloques de construcción:** La familia canónica del artículo + los bloques de tu guía anterior = un toolkit completo.
- **Chronicle amplifica el modelo:** Con 32MB de script numbers y opcodes restaurados, los scripts desenrollados pueden ser mucho más expresivos.

### 12.3 Citas clave

> *"Bitcoin Script, when viewed as a two-stack push-down automaton, is computationally equivalent to a universal Turing machine — provided all control flow is statically bounded and unrolled."*

> *"You write the loop once, but emit it many times — fully expanded, and verifiable by the node interpreter as a static script."*

> *"The wallet becomes the domain for symbolic computation. The node remains a deterministic verifier of finite acyclic state transitions."*

> *"By relocating complexity to the wallet compiler and leaving miners to validate only austere, legacy opcodes, the scheme reconciles expressive contract engineering with the immutability of the original protocol."*

---

*Documento de análisis generado a partir del artículo "Expansión de Macros in Bitcoin Script" publicado en Substack.*
*Este resumen busca hacer accesible un texto denso y formal, manteniendo la rigurosidad técnica del original.*
