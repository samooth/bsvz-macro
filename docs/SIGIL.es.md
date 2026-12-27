[English](SIGIL.md) · **Español**

# Sigil NFT — referencia verificada en mainnet

Datos de referencia para la macro plantilla `SIGIL_NFT`, verificados byte a byte
y criptográficamente contra transacciones reales de Sigil en mainnet. Úsalos para
comprobar la macro y no "simetrices" el covenant: su forma viene dictada por el
script de desbloqueo con el que tiene que funcionar.

## Transacciones de origen

| Rol | txid |
|---|---|
| Mint (crea la salida NFT) | `9d7d56d7de81d7694938cdd3b2caefd4f4b2b91409085e071bc685ed39acbc0a` |
| Spend (la consume) | `80bba1749fcadfe5f76cf4668970735967a7a6ac85afecaf5f4ca7a0b97e821a` |

JSON en bruto para ambas: `https://api.whatsonchain.com/v1/bsv/main/tx/<txid>`
(la página HTML del explorador devuelve 403 a los clientes que no son navegadores).

El `vin[1]` del spend gasta `9d7d56d7…:0`, así que las dos transacciones encajan y
el covenant de abajo es demostrablemente el real y no un caso aislado.

## El covenant

Script de bloqueo del `vout[0]` del mint, opcode por opcode:

```
a914fadc8a4cb774ab05d31c5e5d03ec6c96290180b68876a914addfef217aed96c298b4c9ae35779d7489bed83f88ac6a4dcb01...
OP_HASH160 <project_hash> OP_EQUALVERIFY
OP_DUP OP_HASH160 <p2pkh> OP_EQUALVERIFY
OP_CHECKSIG
OP_RETURN <PUSHDATA2 metadata>
```

| Desplazamiento | Byte | Significado |
|---|---|---|
| 0 | `a9` | `OP_HASH160` — **sin `OP_DUP` inicial** |
| 1 | `14` | push de 20 bytes |
| 2..21 | `fadc8a4cb774ab05d31c5e5d03ec6c96290180b6` | hash del proyecto / colección |
| 22 | `88` | `OP_EQUALVERIFY` |
| 23 | `76` | `OP_DUP` |
| 24 | `a9` | `OP_HASH160` |
| 25 | `14` | push de 20 bytes |
| 26..45 | `addfef217aed96c298b4c9ae35779d7489bed83f` | pay-to-pubkey-hash del propietario |
| 46 | `88` | `OP_EQUALVERIFY` |
| 47 | `ac` | `OP_CHECKSIG` |
| 48 | `6a` | `OP_RETURN` |
| 49 | `4d` | `OP_PUSHDATA2` |
| 50..51 | `cb01` | longitud little-endian, 459 bytes |

Los primeros 48 bytes son los que reproduce `SIGIL_NFT`; `tests/templates_tests.zig`
los afirma byte a byte.

## Cómo se desbloquea realmente

El `scriptSig` del spend empuja tres elementos, en este orden:

```
[0] push 72B  <signature>   DER, trailing sighash byte 0x42 (NONE|FORKID)
[1] push 33B  <pubkey>      03a908383afe782633a624030c523532948533d982ed2bb83af645bca012616fb0
[2] push 32B  <preimage>    e84e2fd140fa80e5fab149a972ec1d85c100fb4de229daaeab4e20fa54da04db
```

Ejecución, de abajo arriba de la pila:

| Paso | Consume | Resultado |
|---|---|---|
| `OP_HASH160` (desplazamiento 0) | la **preimagen de 32 bytes** (tope de la pila) | empuja `HASH160(preimage)` |
| `OP_EQUALVERIFY` | ese hash + `<project_hash>` | verifica y elimina ambos |
| `OP_DUP` (desplazamiento 23) | la **pubkey**, ahora en el tope | la duplica |
| `OP_HASH160` (desplazamiento 24) | esa copia de la pubkey | empuja `HASH160(pubkey)` |
| `OP_EQUALVERIFY` | ese hash + `<p2pkh>` | verifica y elimina ambos |
| `OP_CHECKSIG` (desplazamiento 47) | pubkey, luego firma | empuja el resultado de la firma |

Ambas relaciones de hash están verificadas:

```
HASH160(preimage) = fadc8a4cb774ab05d31c5e5d03ec6c96290180b6   == project hash
HASH160(pubkey)   = addfef217aed96c298b4c9ae35779d7489bed83f   == p2pkh
```

## Por qué no hay un `OP_DUP` inicial

`OP_HASH160` **hace pop** de su operando, así que cada hash consume lo que esté en
el tope. Por tanto, el covenant hashea dos cosas distintas, en este orden:

1. la **preimagen** de 32 bytes del hash del proyecto, y
2. la **pubkey**, facilitada por `OP_DUP` para la segunda pasada.

Añadir un `OP_DUP` inicial cambiaría el primer hash para que cubriera la preimagen
*y* dejaría un duplicado debajo, cosa que ningún spend real empuja. La asimetría no
es una elección estilística; es la única forma coherente con un script de
desbloqueo de tres empujes.

### La restricción del llamador que esto crea

Como el `OP_HASH160` inicial consume el tope de la pila, **el script de desbloqueo
debe empujar la preimagen al final**, después de la firma y la pubkey:

```
sig, pubkey, preimage
```

Dos consecuencias que conviene interiorizar:

- Un script de desbloqueo plano `<sig> <pubkey>` deja la **firma** en el tope, así
  que el `OP_HASH160` inicial hashearía la firma y el `OP_EQUALVERIFY` contra el
  hash del proyecto fallaría.
- La preimagen de 32 bytes **no** es una copia sobrante de la pubkey ni de la
  firma. Es una preimagen del hash del proyecto, y los llamadores deben conocerla
  de antemano. Como HASH160 no puede invertirse, no puede derivarse de
  `project_hash`; tiene que venir del lado del mint.

`SIGIL_NFT` toma `project_hash_hex` y no dice nada sobre la preimagen
correspondiente, así que este acoplamiento es actualmente implícito. La macro en sí
es correcta; la laguna está en la documentación, no en los bytes emitidos.

## Carga útil de metadatos

JSON UTF-8 de 459 bytes del `OP_RETURN` del mint:

| Clave | Valor |
|---|---|
| `title` | `Slurp Juice #262` |
| `description` | A collection of 4000 SLURP JUICES from the darkest corner of space and time... |
| `image` | `b://35d25cd8bdf747f2c094ab64d3c18834e817005f80b81ad67b0b4e004aa3aa1f` |
| `number` | `262` |
| `series` | `4000` |
| `score` | `1` |
| `rank` | `6` |
| `rarity` | `Common` |
| `attributes` | `[{"trait_type":"Juice","value":"Kiwi Melon","count":2000,"rarity":"Common"}]` |
| `gif` | `b://b117edc542d1e6400ca754902835aa76a8105188caf1d91970004f2f23f4a225` |

Los medios usan URIs `b://`, y la carga útil lleva claves adicionales arbitrarias
junto al array de rasgos `attributes`.

## Contraste: un P2PKH ordinario de la misma transacción

El `vin[1]` del mint gasta una salida P2PKH simple:

```
76a914575867d3adbcf322be9623f51678166a300f23bb88ac
OP_DUP OP_HASH160 575867d3adbcf322be9623f51678166a300f23bb OP_EQUALVERIFY OP_CHECKSIG
```

Esta es la forma simétrica que cabría esperar en un covenant Sigil. No es la que
usa Sigil, porque Sigil comprueba dos hashes no relacionados y por eso necesita
dos elementos de pila distintos en el momento en que se ejecuta cada
`OP_HASH160`.

## Verificación del spend de Sigil con bsvz

`bsvz.script.engine.verifyScripts` puede reproducir esto, pero necesita una
`Transaction` real para la recuperación de firma: con `ctx.tx == null` devuelve
`MissingTransactionContext` en `OP_CHECKSIG` (y `MissingChecksigContext` desde
`verifyChecksigWithScriptCode`). Por tanto, las dos relaciones de hash de arriba se
verifican de forma externa, calculando `HASH160` directamente en vez de ejecutar.

## Opcodes de timelock

`OP_CHECKLOCKTIMEVERIFY` **no está activo en Bitcoin SV** y nunca aparece en la
salida de Sigil. BSV no tiene semántica de opcode de timelock: nLockTime y
nSequence son únicamente campos a nivel de transacción. Consulta `macro_reference.md`
para las macros `LOCK` y `ORDLOCK` y su estado actual.
