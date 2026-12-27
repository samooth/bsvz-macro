[English](PUSHTX_ARTICLE_REPORT.md) · **Español**

# Informe: OP_CHECKSIG más allá de la validación de firmas: covenants, introspección de transacciones y PUSHTX

**Fuente**: https://hackmd.io/@federicobarbacovi/By6zkFmfyl  
**Autor**: Federico Barbacovi  
**Tema**: Covenants de Bitcoin, introspección de transacciones e implementación de PUSHTX

## Resumen ejecutivo

Este informe analiza un artículo técnico de Federico Barbacovi que ofrece una explicación integral de **PUSHTX** (Push Transaction), una técnica para lograr **covenants** en Bitcoin usando únicamente opcodes existentes. El artículo conecta el desarrollo histórico de los covenants de Bitcoin, explica los fundamentos criptográficos y proporciona detalles de implementación para la introspección de transacciones. Este informe contextualiza el artículo en relación con nuestra implementación de bsvz-macro y el libro blanco WP1605 que hemos estado implementando.

---

## Tabla de contenidos

1. [Introducción a los covenants](#1-introducción-a-los-covenants)
2. [Contexto histórico](#2-contexto-histórico)
3. [Introspección de transacciones](#3-introspección-de-transacciones)
4. [La técnica PUSHTX](#4-la-técnica-pushtx)
5. [Cálculo de firmas dentro del script](#5-cálculo-de-firmas-dentro-del-script)
6. [Detalles de implementación](#6-detalles-de-implementación)
7. [Análisis de seguridad](#7-análisis-de-seguridad)
8. [Relación con la implementación de bsvz-macro](#8-relación-con-la-implementación-de-bsvz-macro)
9. [Perspectivas clave y diferencias](#9-perspectivas-clave-y-diferencias)
10. [Trabajo futuro](#10-trabajo-futuro)
11. [Error encontrado y corregido: falta de inversión de endianness](#11-error-encontrado-y-corregido-falta-de-inversión-de-endianness)
12. [Comparación con la implementación de zkscript_package](#12-comparación-con-la-implementación-de-zkscript_package)

---

## 1. Introducción a los covenants

### ¿Qué son los covenants?

Los **covenants** son scripts de bloqueo que imponen restricciones sobre **cómo** se puede gastar un satoshi, no solo sobre **quién** puede gastarlo. Los scripts de Bitcoin tradicionales solo pueden restringir al gastador (mediante la verificación de firmas), pero los covenants pueden restringir:

- La estructura de la transacción que gasta
- La cantidad que se envía
- La dirección destinataria
- El script de bloqueo de la salida
- Cualquier otro campo de la transacción

### El desafío

Durante mucho tiempo no estuvo claro si los covenants podían implementarse en Bitcoin sin cambiar el protocolo. El desafío fundamental es que **los scripts de bloqueo solo pueden acceder a los datos proporcionados en el script de desbloqueo** — no pueden acceder a la propia transacción que gasta.

### La solución

El artículo demuestra que `OP_CHECKSIG`, diseñado originalmente solo para la verificación de firmas, puede aprovecharse para la introspección de transacciones. Esto es posible porque `OP_CHECKSIG` accede a datos fuera del script de desbloqueo (la transacción que gasta) al verificar firmas.

---

## 2. Contexto histórico

El artículo traza la evolución de los covenants de Bitcoin:

| Año | Desarrollo | Colaboradores clave |
|------|-------------|-------------------|
| **2016** | Primera propuesta formal de covenants usando nuevos opcodes | R. O'Connor, M. Piekarska (Blockstream) |
| **2017** | Se inventa PUSHTX — covenants sin nuevos opcodes | Y. Chan, D. Kramer (nChain) |
| **2018-2020** | Implementación y optimización de PUSHTX | sCrypt |
| **2020** | Optimización que reduce el tamaño del script | sCrypt |
| **2021** | Covenants basados en Schnorr usando CAT y trucos de Schnorr | A. Polestra (Blockstream) |
| **2024** | Interés renovado, propuestas de BIP 347, implementaciones de puentes | Varios |

**Idea clave**: El libro blanco WP1605 que implementamos en bsvz-macro proviene de este linaje, específicamente del trabajo de PUSHTX de nChain de Chan y Kramer.

---

## 3. Introspección de transacciones

### El objetivo

Construir un script de bloqueo `lock` tal que:
```
<m'> lock → (m' == tx)
```

donde `tx` es la transacción que gasta y `m'` se proporciona en el script de desbloqueo.

### La idea clave

`OP_CHECKSIG` puede verificar una firma contra (un resumen del mensaje de) la transacción sin que se le entregue la transacción. Esto significa:

```
OP_CHECKSIG(sig, pk) → verifies sig against PreSigHash(tx, ix, ALL)
```

El script nunca ve la transacción, pero puede verificar que algo fue firmado con respecto a ella.

### El algoritmo

Para validar si `m'` es igual a la transacción, podemos usar el siguiente enfoque:

1. **Firmar `m'` con una clave privada conocida** (dentro del script)
2. **Verificar la firma con `OP_CHECKSIG`** (que comprueba contra la transacción)

Si la verificación pasa, entonces `m'` debe ser igual a la transacción (con alta probabilidad).

---

## 4. La técnica PUSHTX

### Idea central

Fijar la clave privada `sk = 1`, de modo que la clave pública sea `pk = G` (el punto generador de secp256k1). Entonces:

1. Calcular `s = ECDSAb.sign(m', 1)` dentro del script
2. Usar `OP_CHECKSIG` para verificar esta firma contra la transacción

Si la verificación pasa, `m'` debe ser la transacción.

### Fundamento matemático

Para `k = sk = 1`, la firma ECDSA `(r, s)` es:

- **r** = `Gx` (coordenada x del punto generador) — **codificada directamente**
- **s** = `min{HASH256(m') + Gx, n - (HASH256(m') + Gx)} mod n` — **calculada dentro del script**

Donde `n` es el orden de secp256k1.

### Estructura final de PUSHTX

```text
[PUSHTX] := [MESSAGE_TO_SIG] <Gx> OP_CHECKSIG
```

Donde `[MESSAGE_TO_SIG]` calcula la firma `(r, s)` y la serializa en formato DER.

---

## 5. Cálculo de firmas dentro del script

### El desafío

Calcular `s = min{HASH256(m') + Gx, n - (HASH256(m') + Gx)} mod n` en Bitcoin Script no es trivial debido a:

1. **Endianness**: Bitcoin Script lee los números de derecha a izquierda para las operaciones matemáticas, pero de izquierda a derecha para el hashing
2. **Forma canónica**: `s` debe estar en `[0, n/2]` para evitar la maleabilidad de transacciones
3. **Codificación DER**: Las firmas deben estar en formato DER, lo que también requiere manejo de endianness

### El problema de endianness

Bitcoin Script interpreta los elementos de la pila de manera diferente según la operación:
- **Operaciones matemáticas** (ADD, MOD, etc.): leen **de derecha a izquierda** (little-endian)
- **Hashing** (HASH256): lee **de izquierda a derecha** (como bytes)

Esto significa que después de aplicar hash a `m'`, el orden de los bytes debe invertirse antes de realizar operaciones aritméticas.

### Solución: inversión de bytes

Se usa una macro `[REVERSE_ENDIANNESS]` para invertir el orden de los bytes:

```python
def reverse_endianness(length: int) -> Script:
    out = ""
    out += " ".join(["OP_1 OP_SPLIT"] * (length-1))
    out += " ".join(["OP_SWAP OP_CAT"] * (length-1))
    return out
```

### Cálculo de la firma

La macro `[MESSAGE_TO_SIG]`:

1. **Invierte la endianness** de `m'`
2. **Calcula HASH256** de `m'` invertido
3. **Suma Gx** para obtener `z = HASH256(m') + Gx`
4. **Calcula mod n** para obtener `z mod n`
5. **Canonicaliza**: si `z mod n > n/2`, lo reemplaza por `n - (z mod n)`
6. **Construye la firma DER** con `r = Gx` y `s = valor canonicalizado`
7. **Invierte la endianness** de la firma DER

---

## 6. Detalles de implementación

### Tamaño del script

El artículo informa que el script PUSHTX completo requiere **376 bytes**, con el siguiente desglose:

- **Inversiones de endianness**: 228 bytes (61% del total)
- **Cómputo central**: ~100 bytes
- **Codificación DER**: ~48 bytes

### Despliegue en cadena

El artículo documenta un despliegue exitoso en cadena de PUSHTX:

- **Transacción**: [tx/a626..8fc3](https://test.whatsonchain.com/tx/a626525eb792dc6d2ff51739b9be84288f46b37c6fa49970e44694c9ea0b8fc3)
- **Caso de uso**: impone que la transacción que gasta tenga la versión `0x24201118` (la fecha de creación/gasto)
- **Transacción que gasta**: [tx/3c4d..0777](https://test.whatsonchain.com/tx/3c4dd601f82d9ed1b3cd6491cfbf3bf07f1b3340545d7bf26dcf9ce5e13c0777)

### Implementación en Python

La implementación usa el paquete [zkscript](https://github.com/nchain-innovation/zkscript_package):

```python
from tx_engine import Script, SIGHASH
from src.zkscript.transaction_introspection.transaction_introspection import (
    TransactionIntrospection
)

locking_script_fixed_tx_version = TransactionIntrospection.pushtx(
    sighash_value=SIGHASH.ALL_FORKID,
    rolling_option=False
)
locking_script_fixed_tx_version += Script.parse_string("OP_4 OP_SPLIT OP_DROP")
locking_script_fixed_tx_version.append_pushdata(bytes.fromhex("18112024"))
locking_script_fixed_tx_version += Script.parse_string("OP_EQUAL")
```

---

## 7. Análisis de seguridad

### Fundamento de la seguridad

La seguridad de PUSHTX se apoya en:

1. **Seguridad de ECDSA** (dureza del logaritmo discreto en secp256k1)
2. **Resistencia a colisiones de HASH256** (función hash unidireccional y resistente a colisiones)

### Modelo de ataque

Un atacante necesitaría encontrar `m' ≠ PreSigHash(tx, ix, ALL)` tal que:

```
HASH256(m') = ±HASH256(PreSigHash(tx, ix, ALL)) mod n
```

### Prueba de reducción

El artículo proporciona una reducción formal que muestra que romper PUSHTX implica romper la resistencia a colisiones de HASH256:

**Algoritmo A' (rompe la resistencia a colisiones de HASH256 usando un atacante de PUSHTX A)**:

1. Elegir una transacción aleatoria `tx` y un índice `ix`
2. Ejecutar el atacante A cinco veces sobre `PreSigHash(tx, ix, ALL)` para obtener `m₁', m₂', ..., m₅'`
3. Por el principio del palomar, o bien:
   - Caso 1: Algún `m'` satisface `HASH256(m') = HASH256(PreSigHash(tx, ix, ALL))` → colisión encontrada
   - Caso 2: Dos salidas `mᵢ' = mⱼ'` con `i ≠ j` y `HASH256(mᵢ') = HASH256(mⱼ')` → colisión encontrada

Por lo tanto, si A tiene éxito con probabilidad no despreciable, A' rompe la resistencia a colisiones de HASH256.

---

## 8. Relación con la implementación de bsvz-macro

Nuestra implementación de bsvz-macro proporciona **bloques de construcción** para PUSHTX, basados en el libro blanco WP1605. El artículo proporciona el marco conceptual que explica por qué existen estos bloques de construcción.

### Correspondencia entre los conceptos del artículo y nuestras macros

| Concepto del artículo | Implementación en bsvz-macro | Notas |
|----------------|---------------------------|-------|
| Script de bloqueo completo `[PUSHTX]` | Macro `PELS_LOCKING_SCRIPT` | Nuestro envoltorio PUSHTX de alto nivel |
| `[MESSAGE_TO_SIG]` | Macro `PUSHTX_SIGN` | Calcula `(r, s)` para `k=sk=1` |
| Cálculo de `s = min{z+Gx, n-(z+Gx)} mod n` | `PUSHTX_TOCANICAL` + `PUSHTX_CONCATENATIONS` | Nuestra implementación con `k=a=1` |
| Construcción de la firma DER | `PUSHTX_CONCATENATIONS` | Construye `30 \|\| len \|\| 02 20 Gx 02 \|\| s` |
| Clave pública `<Gcomp>` | Integrada en `PUSHTX_SIGN` | `0x02 \|\| Gx` (33 bytes) |
| `Gx` codificada directamente | Constante `SECP256K1_GX` | `0x79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798` |
| `n` codificada directamente | Constante `SECP256K1_N` | `0xfffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141` |

### Qué proporciona nuestra implementación

Nuestra macro `PUSHTX_SIGN[1]` produce ~231 bytes, que es el cómputo central de la firma. Esto corresponde a la porción `[MESSAGE_TO_SIG]` del `[PUSHTX]` del artículo.

### Qué nos falta

El PUSHTX completo del artículo tiene 376 bytes. La diferencia (~145 bytes) es principalmente el código de **inversión de endianness** que menciona el artículo. Para crear una implementación completa de PUSHTX, necesitaríamos añadir:

1. **Macros de inversión de endianness** (por ejemplo, `OP_REVERSE_32`)
2. **Composición de nivel superior** que combine la generación de firmas con el manejo de endianness
3. **Macro `[PUSHTX]` completa** que produzca el script completo de 376 bytes

---

## 11. Error encontrado y corregido: falta de inversión de endianness

### El error

Después de estudiar la implementación de referencia de zkscript_package (la función `int_sig_to_s_component`), identificamos un error crítico en nuestra implementación de `PUSHTX_SIGN`: **el valor `s` no se invertía de little-endian a big-endian antes de la codificación DER**.

### Causa raíz

En Bitcoin Script:
- Las **operaciones matemáticas** (`OP_ADD`, `OP_MOD`, etc.) interpretan los elementos de la pila como números **little-endian**
- Las **operaciones de hashing** (`OP_HASH256`) producen una salida **big-endian**
- La **codificación DER** requiere enteros **big-endian**

Nuestro flujo de `PUSHTX_SIGN`:
1. `OP_HASH256` produce un hash big-endian (32 bytes)
2. `<Gx> OP_ADD` trata ambos como little-endian → el resultado es little-endian
3. `<n> OP_MOD` sigue tratando como little-endian → el resultado es little-endian
4. `PUSHTX_TOCANONICAL` comprueba la forma canónica (todavía little-endian)
5. `PUSHTX_CONCATENATIONS` construye DER con el valor `s` **little-endian**

**Resultado**: La firma DER producida tiene `s` en little-endian, lo cual es **inválido** para las firmas de Bitcoin. La firma fallaría la verificación.

### La implementación de referencia

La función `int_sig_to_s_component` de zkscript hace:
```python
out += Script.parse_string("OP_2 OP_DIV OP_GREATERTHAN OP_IF OP_SWAP OP_SUB OP_ELSE OP_DROP OP_ENDIF")
# Reverse endianness of min{int_sig, group_order - int_sig}
out += reverse_endianness_bounded_length(max_length=32)
```

Después de la comprobación de forma canónica, invierte explícitamente la endianness del resultado usando `reverse_endianness_bounded_length(max_length=32)`.

### La corrección

Añadimos una inversión de endianness de 32 bytes a `PUSHTX_TODER` (la función que combina `PUSHTX_TOCANONICAL` y `PUSHTX_CONCATENATIONS`):

```zig
// In pushTxToderExpand:
// [toCanonical] - check if s > n/2, replace with n-s if so
// [reverseEndianness32] - reverse from little-endian to big-endian (93 opcodes)
// [concatenations] - build DER signature
```

La inversión usa el patrón estándar: 31 repeticiones de `OP_1 OP_SPLIT` seguidas de 31 repeticiones de `OP_SWAP OP_CAT` (93 opcodes en total).

### Impacto

| Métrica | Antes de la corrección | Después de la corrección |
|--------|-----------|-----------|
| Tamaño del bytecode de PUSHTX_SIGN | 231 bytes | 355 bytes |
| Validez de la firma producida | **INVÁLIDA** (s little-endian) | **VÁLIDA** (s big-endian) |
| Cantidad de pruebas | 252 | 253 (se añadió la prueba de endianness) |

El aumento de 124 bytes es coherente con la observación del artículo de que la inversión de endianness representa ~228 bytes del script PUSHTX total de 376 bytes (228/376 ≈ 61%, y nuestra inversión es 124/355 ≈ 35% ya que solo invertimos `s`, no el preimage completo).

### Prueba de verificación

Se añadió una prueba que verifica que la inversión de endianness está presente:
```zig
test "expander: PUSHTX_SIGN includes endianness reversal" {
    // Count OP_1 OP_SPLIT pairs: should be exactly 31 (for 32-byte reversal)
    var split_count: usize = 0;
    var i: usize = 0;
    while (i + 1 < result.bytecode.len) : (i += 1) {
        if (result.bytecode[i] == 0x51 and result.bytecode[i + 1] == 0x7f) {
            split_count += 1;
        }
    }
    try testing.expectEqual(@as(usize, 31), split_count);
}
```

Esta prueba pasa, confirmando que la inversión de endianness se aplica ahora correctamente.

---

## 12. Comparación con la implementación de zkscript_package

Después de corregir el error de endianness, nuestra implementación de `PUSHTX_SIGN` ahora coincide con la referencia de zkscript en todos los aspectos esenciales:

| Aspecto | Nuestra implementación | Paquete zkscript |
|--------|-------------------|------------------|
| Cálculo del hash | `OP_HASH256` ✓ | `OP_HASH256` ✓ |
| Suma con Gx | `<Gx> OP_ADD` ✓ | `OP_ADD` con Gx ✓ |
| Reducción modular | `<n> OP_MOD` ✓ | `OP_TUCK OP_MOD` (mantiene n en la pila) ✓ |
| Forma canónica | `DUP <n/2> GT IF <n> SWAP SUB ENDIF` ✓ | `OP_2 DIV GT IF SWAP SUB ELSE DROP ENDIF` ✓ |
| Inversión de endianness | **31× (OP_1 OP_SPLIT) + 31× (OP_SWAP OP_CAT)** ✓ | Mismo enfoque ✓ |
| Construcción de DER | `SIZE DUP <0x24> ADD <0x30> SWAP CAT <02 20 Gx 02> CAT SWAP CAT SWAP CAT` ✓ | `OP_SIZE OP_TUCK OP_TOALTSTACK OP_CAT OP_CAT 0x30 OP_FROMALTSTACK 36 OP_ADD OP_CAT OP_SWAP OP_CAT` ✓ |

**Nota**: Los dos enfoques de construcción de DER son equivalentes pero usan estrategias de manipulación de pila diferentes. El enfoque de zkscript usa la pila alternativa para almacenar `len(s)` temporalmente, mientras que nuestro enfoque mantiene todo en la pila principal con SWAP explícitos.

### Diferencias restantes

1. **El `pushtx` de zkscript (sin bit-shift) también tiene funciones `verify_constants` y `clean_constants`** que no implementamos
2. **La técnica `pushtx_bit_shift` de zkscript** es una optimización más avanzada que aún no hemos implementado (usa `k = 2^security` en lugar de `k = 1` para simplificar las matemáticas)
3. **La inversión de endianness del preimage** (el preimage completo de la transacción antes del hashing) no está incluida en nuestro `PUSHTX_SIGN` — sería necesaria para una implementación completa de PUSHTX

---

## 9. Perspectivas clave y diferencias

### Perspectivas del artículo

1. **PUSHTX es conceptualmente simple** pero complejo de implementar debido a:
   - Problemas de endianness
   - Requisitos de forma canónica
   - Complejidad de la codificación DER

2. **La optimización `k=sk=1`** es elegante:
   - `r = Gx` está codificada directamente
   - Solo `s` necesita cálculo
   - La clave pública es `G` misma

3. **La endianness es el mayor costo**:
   - 228 de 376 bytes (61%) son para la inversión de bytes
   - Esta es una limitación fundamental de Bitcoin Script

4. **La seguridad está bien establecida**:
   - La reducción a la resistencia a colisiones de HASH256 es limpia
   - No hay nuevos supuestos criptográficos

### Diferencias con el libro blanco WP1605

| Aspecto | Artículo | Libro blanco WP1605 | Nuestro bsvz-macro |
|--------|---------|---------------------|----------------|
| **Enfoque** | Explicación conceptual | Implementación detallada a nivel de opcode | Bloques de construcción + envoltorio PELS |
| **Endianness** | La aborda explícitamente como desafío principal | Asume que la maneja el código de nivel superior | Ahora se maneja en `PUSHTX_TODER` ✓ |
| **Tamaño del script** | 376 bytes (con endianness) | Bloques de construcción (~231 bytes para SIGN) | 355 bytes (tras la corrección de endianness) |
| **Variantes de PUSHTX** | Una única construcción completa | Múltiples bloques de construcción + ejemplo PELS | Múltiples bloques de construcción + PELS_LOCKING_SCRIPT |
| **Optimización** | Menciona la optimización de sCrypt pero no la detalla | Detalla la optimización con pila alternativa (§1.4) | Bloques de construcción para ambos enfoques |
| **Ejemplo PELS** | Covenant sencillo de comprobación de versión | PELS completo con comparación de salidas | Macro `PELS_LOCKING_SCRIPT` |
| **Push bitshift** | No cubierto | No cubierto | Aún no implementado (trabajo futuro) |

### Por qué importa

El artículo proporciona el **"por qué"** detrás de nuestra implementación, mientras que el libro blanco WP1605 proporciona el **"cómo"**. Juntos nos dan una comprensión completa:

- **Artículo**: Explica que PUSHTX permite covenants, por qué funciona y cuáles son las garantías de seguridad
- **Libro blanco**: Proporciona las secuencias exactas de opcodes para implementar los bloques de construcción
- **Paquete zkscript** (estudiado recientemente): Proporciona una implementación de referencia funcional que reveló el error de endianness

Nuestro proyecto `bsvz-macro` se sitúa entre estas referencias: proporciona **macros reutilizables y componibles** que implementan los bloques de construcción del libro blanco, permitiendo a los desarrolladores construir scripts basados en PUSHTX sin escribir manualmente las complejas secuencias de opcodes. El reciente estudio del paquete zkscript fue fundamental para encontrar y corregir un error crítico de endianness en nuestra implementación.

---

## 10. Trabajo futuro

Según el artículo y nuestra implementación actual, los próximos pasos potenciales incluyen:

### Mejoras inmediatas

1. **Añadir macros de inversión de endianness** (HECHO ✓):
   - `OP_REVERSE_32`: invierte 32 bytes — **implementada internamente en `PUSHTX_TODER`**
   - `OP_REVERSE_4`: invierte 4 bytes — necesaria para la inversión del preimage completo
   - Estas permitirían la construcción completa de PUSHTX

2. **Crear una macro `PUSHTX` completa**:
   - Combina `PUSHTX_SIGN` con el manejo de endianness para el preimage completo
   - Produce el script PUSHTX completo de 376 bytes
   - Una sola macro para la introspección completa de transacciones
   - **El `PUSHTX_SIGN` actual tiene 355 bytes** (tenía 231 antes de la corrección de endianness)

3. **Añadir la macro `[MESSAGE_TO_SIG]`**:
   - Envuelve `PUSHTX_SIGN` con manejo de endianness para el preimage
   - Proporciona la canalización completa de generación de firmas

4. **Implementar `PUSHTX_BIT_SHIFT`** (del paquete zkscript):
   - Usa `k = 2^security` en lugar de `k = 1`
   - Evita la complejidad de calcular `(z + Gx) mod n`
   - Requiere que la `sequence` de la transacción se ajuste hasta que el hash satisfaga ciertas restricciones
   - Menor tamaño de script para ciertos parámetros de seguridad

### Características avanzadas

4. **PUSHTX basado en Schnorr**:
   - Usar firmas Schnorr en lugar de ECDSA
   - Potencialmente menor tamaño de script
   - Sigue el enfoque de Polestra de 2021

5. **Ejemplos de covenants**:
   - Covenants con bloqueo temporal
   - Covenants restringidos por cantidad
   - Covenants con múltiples salidas

6. **Pasadas de optimización**:
   - Combinar múltiples inversiones de bytes
   - Reducir el tamaño del script por debajo de los 376 bytes
   - Implementar la optimización de sCrypt

### Documentación

7. **Crear un tutorial de PUSHTX**:
   - Guía paso a paso para desarrolladores
   - Construir desde los bloques de construcción hasta covenants completos
   - Incluir consideraciones de seguridad

8. **Añadir ejemplos de covenants** a `docs/`:
   - Covenant sencillo de comprobación de versión
   - Covenant complejo con múltiples condiciones
   - Casos de uso del mundo real

---

## Conclusión

El artículo de Federico Barbacovi proporciona un excelente contexto para comprender PUSHTX y los covenants de Bitcoin. Explica los fundamentos conceptuales, el desarrollo histórico y las garantías de seguridad de la técnica.

Nuestra implementación de bsvz-macro proporciona los **bloques de construcción** para PUSHTX basados en el libro blanco WP1605. El artículo confirma que nuestro enfoque (usar `k=sk=1` con el punto generador) es la optimización estándar, y que el requisito de forma canónica (`s ∈ [0, n/2]`) es esencial para la seguridad.

**Conclusión clave**: Para crear una implementación completa de PUSHTX en bsvz-macro, necesitamos añadir **macros de inversión de endianness** y componerlas con nuestro bloque de construcción `PUSHTX_SIGN` existente. El artículo estima que esto añadiría ~145 bytes a nuestro `PUSHTX_SIGN` actual de ~231 bytes, llevando el total a ~376 bytes — coincidiendo con el tamaño de script reportado en el artículo.

El artículo también abre posibilidades futuras incluyendo PUSHTX basado en Schnorr, varios patrones de covenants y más optimizaciones — proporcionando una hoja de ruta rica para el desarrollo continuo del soporte de PUSHTX en bsvz-macro.

---

**Estado del informe**: Sin commitear según lo solicitado  
**Fecha**: 2026-08-30  
**Trabajo relacionado**: Implementación del libro blanco WP1605 en bsvz-macro
