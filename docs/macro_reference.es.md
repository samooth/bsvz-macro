[English](macro_reference.md) · **Español**

# Referencia de bsvz-macro

## Macros canónicas

### OP_XSWAP[n]
Intercambia el elemento superior de la pila con el elemento en la profundidad n.
- Aridad: 1 (entero)
- Pila: [..., x0, xn] -> [..., xn, x0]
- Expansión: PUSH(n-1) PICK PUSH(n-1) ROLL SWAP DROP

### OP_XDROP[n]
Descarta el elemento en la profundidad n.
- Aridad: 1 (entero)
- Pila: [..., x0, xn] -> [...]
- Expansión: PUSH(n-1) ROLL DROP

### OP_XROT[n]
Rota el elemento en la profundidad n hasta la cima.
- Aridad: 1 (entero)
- Pila: [..., x0, xn] -> [xn, ..., x0]
- Expansión: PUSH(n-1) ROLL

### OP_HASHCAT
Concatena el elemento superior con su hash SHA256.
- Aridad: 0
- Pila: [x] -> [x || SHA256(x)]
- Expansión: DUP SHA256 SWAP CAT

### IFDUP
Duplica el elemento superior si es verdadero (truthy).
- Aridad: 0
- Pila: [x] -> [x] or [x, x]
- Expansión: DUP IF { DUP } ENDIF

### SAFE_DIV
División segura con comprobación de cero.
- Aridad: 0
- Pila: [a, b] -> [a / b]
- Expansión: SWAP DUP 0NOTEQUAL VERIFY DIV

### RANGE_CHECK[min, max]
Verifica que el elemento superior esté dentro del rango [min, max].
- Aridad: 2 (enteros)
- Pila: [x] -> []
- Expansión: DUP min GE SWAP max LE BOOLAND VERIFY

### P2PKH_FROM_PUBKEY
P2PKH estándar a partir de la clave pública (con hash de marcador de posición).
- Aridad: 0
- Pila: [sig, pubkey] -> []
- Expansión: DUP HASH160 <20-zero-bytes> EQUALVERIFY CHECKSIG

### VERIFY_ALL[n]
Verifica que n elementos booleanos de la pila sean todos verdaderos.
- Aridad: 1 (entero, cantidad)
- Pila: [b1, b2, ..., bn] -> []
- Expansión: BOOLAND...VERIFY

### VERIFY_ANY[n]
Verifica que al menos uno de n elementos booleanos sea verdadero.
- Aridad: 1 (entero, cantidad)
- Pila: [b1, b2, ..., bn] -> []
- Expansión: BOOLOR...VERIFY

### PUSHTX_FRAGMENT[n]
Ayudante PUSHTX según la sección 1.2 de WP1605 (nChain, 2021): toma el elemento en la profundidad n, lo duplica, hashea la copia y concatena el original con el hash para formar un fragmento de preimagen.
- Aridad: 1 (entero, profundidad 1-10)
- Pila: [..., xn] -> [..., xn, xn || HASH256(xn)]
- Expansión: PICK DUP HASH256 CAT

### PUSHTX_TOCANONICAL
Bloque PUSHTX [toCanonical] según WP1605 §1.1: fuerza s al rango [0, n/2] reemplazando s por n-s cuando s > n/2.
- Aridad: 0
- Pila: [s] -> [s' donde s' = s si s <= n/2, en otro caso n-s]
- Expansión: DUP <n/2> GREATERTHAN IF <n> SWAP SUB ENDIF

### PUSHTX_TOCANONICAL_FAST
Variante con pila alternativa de `PUSHTX_TOCANONICAL` (erratas del white paper corregidas según WP1605 §1.4: la comparación es contra `n/2`, no contra `Gx/2`). Produce una s canónica idéntica byte a byte. El orden de la curva `n` se empuja literalmente aquí (la pila alternativa está reservada para `Gx` en `PUSHTX_CONCATENATIONS_FAST`, de modo que el simulador simbólico —que ejecuta linealmente ambas ramas condicionales— no desbordene la pila alternativa).
- Aridad: 0
- Pila: [s] -> [s' donde s' = s si s <= n/2, en otro caso n-s]
- Expansión: DUP <n/2> GREATERTHAN IF <n> SWAP SUB ENDIF

### PUSHTX_CONCATENATIONS
Bloque PUSHTX [concatenations] según WP1605 §1.1: construye la cadena de bytes (r, s) codificada en DER a partir de r (debajo) y s (en la cima).
- Aridad: 0
- Pila: [r, s] -> [DER(r, s)]
- Expansión: SIZE DUP <0x24> ADD <0x30> SWAP CAT <02 20||Gx||02> CAT SWAP CAT SWAP CAT

### PUSHTX_CONCATENATIONS_FAST
Variante con pila alternativa de `PUSHTX_CONCATENATIONS` (WP1605 §1.4). Salida DER idéntica byte a byte, pero la etiqueta `02 20 || Gx || 02` se ensambla en línea a partir del `Gx` que se mantiene en la pila alternativa en lugar de volver a empujar un literal de 35 bytes.
- Aridad: 0
- Pila: [r, s] -> [DER(r, s)]
- Expansión: SIZE DUP <0x24> ADD <0x30> SWAP CAT <02 20> FROMALTSTACK CAT <02> CAT CAT SWAP CAT SWAP CAT

### PUSHTX_TODER
Bloque PUSHTX [toDER] según WP1605 §1.1: canonicaliza s y construye la estructura DER.
- Aridad: 0
- Pila: [r, s] -> [DER(r, s)]
- Expansión: PUSHTX_TOCANONICAL PUSHTX_CONCATENATIONS (en línea)

### PUSHTX_TODER_FAST
Variante con pila alternativa de `PUSHTX_TODER` (WP1605 §1.4): `PUSHTX_TOCANONICAL_FAST` + inversión de endianness + `PUSHTX_CONCATENATIONS_FAST`, idéntica byte a byte a `PUSHTX_TODER`.
- Aridad: 0
- Pila: [r, s] -> [DER(r, s)]
- Expansión: PUSHTX_TOCANONICAL_FAST (inversión en línea) PUSHTX_CONCATENATIONS_FAST (en línea)

### PUSHTX_SIGN[sighash_flag]
Bloque PUSHTX [sign] según WP1605 §1.1, usando la optimización k = a = 1. Calcula una firma determinista sobre el hash del mensaje z que está en la cima de la pila. El indicador sighash se añade a la firma DER junto con la clave pública comprimida (0x02 || Gx), lista para OP_CHECKSIG.
- Aridad: 1 (entero, indicador sighash; p. ej. 1 para SIGHASH_ALL, 0x83 para SINGLE|ANYONECANPAY)
- Pila: [z] -> [DER(r,s) || sighash || Gcomp]
- Expansión: HASH256 <Gx> ADD <n> MOD PUSHTX_TODER <sighash> CAT <0x02||Gx> CAT

### PUSHTX_SIGN_FAST[sighash_flag]
Variante con pila alternativa de `PUSHTX_SIGN` (erratas del white paper corregidas según WP1605 §1.4). Produce una firma idéntica byte a byte, pero empuja `Gx` a la pila alternativa una sola vez (consumido en el paso de concatenaciones), evitando volver a empujar el literal `Gx` de 35 bytes. Una prueba de paridad con el ScriptEngine de `bsvz` verifica que coincide con `PUSHTX_SIGN` byte a byte sobre varias preimágenes de mensaje.
- Aridad: 1 (entero, indicador sighash)
- Pila: [z] -> [DER(r,s) || sighash || Gcomp]
- Expansión: HASH256 <Gx> DUP TOALTSTACK ADD <n> MOD PUSHTX_TODER_FAST <sighash> CAT <0x02||Gx> CAT

### PUSHTX_OUTPUTS_REQUEST[item8_hex, items10_11_hex]
Bloque PUSHTX [outputsRequest] según WP1605 §1.3. Construye el fragmento de mensaje para la sección de salidas (elemento 9 más elemento 8 y elementos 10/11). Ambos argumentos son cadenas hexadecimales (con o sin el prefijo `0x`, longitud par) que se empujan como bytes en bruto.
- Aridad: 2 (string, string) — elemento 8 de 4 bytes y elementos 10+11 concatenados de 8 bytes
- Pila: [..., item1..7, serialised_outputs] -> [..., item1..7, serialised_outputs, item9, item8, items10||11]
- Expansión: 2DUP HASH256 SWAP <item8> CAT SWAP CAT <items10||11> CAT

### PUSHTX_OUTPUTS_REQUEST_FAST[item8_hex, items10_11_hex]
Variante con pila alternativa de `PUSHTX_OUTPUTS_REQUEST` (optimización de WP1605 §1.4). Salida idéntica byte a byte, pero cachea el `Data2` intermedio en la pila alternativa para evitar volver a derivarlo.
- Aridad: 2 (string, string)
- Expansión: 2DUP CAT TOALTSTACK SWAP CAT HASH256 <item8> SWAP CAT FROMALTSTACK SWAP CAT CAT <items10||11> CAT

### PELS_LOCKING_SCRIPT[sighash_flag, item8_hex, items10_11_hex, pk_b_hash160_hex]
Script de bloqueo Perpetually Enforcing completo según WP1605 §1.3 (Figura 1). Compone `PUSHTX_OUTPUTS_REQUEST` + `PUSHTX_SIGN` + la cola fija OP_SWAP / OP_SPLIT / OP_EQUALVERIFY / OP_HASH160 / OP_CHECKSIG. El argumento `pk_b_hash160_hex` debe decodificarse a exactamente 20 bytes. Nota: el script PELS asume que la clave pública del gastador ya está en la pila (proveniente del script de desbloqueo); el simulador simbólico no modela una clave pública preexistente y devolverá `error.SimError` con `compile()` simple. Use `compileWithUnlockingScript()` con un elemento de clave pública ficticio para simular PELS de extremo a extremo.
- Aridad: 4 (entero, string, string, string)
- Expansión: `[outputsRequest] [sign] OP_CHECKSIGVERIFY OP_SWAP <0x68> OP_SPLIT OP_NIP OP_SWAP <0x8> OP_SPLIT OP_SWAP OP_CAT OP_EQUALVERIFY OP_DUP OP_HASH160 <H(PK_B)> OP_EQUALVERIFY OP_CHECKSIG`

### PELS_LOCKING_SCRIPT_FAST[sighash_flag, item8_hex, items10_11_hex, pk_b_hash160_hex]
Variante con pila alternativa de `PELS_LOCKING_SCRIPT` (WP1605 §1.4). Compone `PUSHTX_OUTPUTS_REQUEST_FAST` + `PUSHTX_SIGN` + la misma cola PELS. Como el `outputsRequest` con pila alternativa cambia el consumo de la pila, simular esta variante mediante `compileWithUnlockingScript()` requiere una pila de script de desbloqueo más profunda (8 elementos) que la de PELS no FAST (5 elementos).
- Aridad: 4 (entero, string, string, string)
- Expansión: `[outputsRequest_FAST] [sign] OP_CHECKSIGVERIFY OP_SWAP <0x68> OP_SPLIT OP_NIP OP_SWAP <0x8> OP_SPLIT OP_SWAP OP_CAT OP_EQUALVERIFY OP_DUP OP_HASH160 <H(PK_B)> OP_EQUALVERIFY OP_CHECKSIG`

### PUSHTX_SIGN_BIT_SHIFT[security, sighash_flag]
Bloque PUSHTX [sign] según zkscript_package (WP1605 §1.4 / optimización sCrypt). Usa `k = 2^security` en lugar de `k = 1`, evitando el costoso cálculo `(z + Gx) mod n`. La firma se construye en línea usando un `R = 2^security * G` precalculado y una "clave pública" `P = a * G` tal que `a * R_x ≡ -1 mod n`. La clave de desbloqueo debe hacer grinding sobre `tx_in.sequence` hasta que `HASH256(z) % 2^security == 1` y `HASH256(z) >> security >= 2^248`.
- Aridad: 2 (entero, entero) — `security ∈ {2, 3}`, `sighash_flag` (p. ej. 1 para SIGHASH_ALL)
- Pila: `[.., z, ..]` → `[.., z, .., <DER(R,s) || sighash || P>]` (verificado por OP_CHECKSIG)
- Expansión: `push security OP_RSHIFT push <prefix || R || 0x0220> OP_SWAP OP_CAT push <sighash_flag> OP_CAT push P OP_CHECKSIG`
- Tamaño: ~85 bytes (frente a ~355 bytes de `PUSHTX_SIGN`)

### PELS_LOCKING_SCRIPT_BIT_SHIFT[security, sighash_flag, item8_hex, items10_11_hex, pk_b_hash160_hex]
Script de bloqueo PELS que usa `PUSHTX_SIGN_BIT_SHIFT` en lugar de `PUSHTX_SIGN`. Misma estructura que `PELS_LOCKING_SCRIPT`, pero con el bloque de firma mucho más pequeño. La clave de desbloqueo debe hacer grinding sobre `tx_in.sequence` (normalmente ~4-8 iteraciones) hasta que el hash satisfaga las restricciones de desplazamiento de bits.
- Aridad: 5 (entero, entero, string, string, string)
- Expansión: `[outputsRequest] [sign_bit_shift] OP_CHECKSIGVERIFY OP_SWAP <0x68> OP_SPLIT OP_NIP OP_SWAP <0x8> OP_SPLIT OP_SWAP OP_CAT OP_EQUALVERIFY OP_DUP OP_HASH160 <H(PK_B)> OP_EQUALVERIFY OP_CHECKSIG`

## Macros de contrato BOLT (b017)

Trasladadas de las plantillas de [b017](https://github.com/BOLT-Association/b017) Bitcoin
Original Layer-1 Token. Un token b017 es un UTXO de 1 satoshi cuyo script
de bloqueo consiste en N empujes de datos iniciales (el estado del token) seguidos por un
sufijo de covenant estático. Los cuatro sufijos incrustados son fieles byte a byte a
las plantillas de b017 `0.0.0-b2+` — cada uno está verificado (golden test) contra las
huellas sha256 publicadas en el `REGISTRY` de b017:

| Sufijo | Bytes | sha256 (referencia golden del REGISTRY de b017) |
|---|---|---|
| bloqueo `SimpleMultiBOLT` | 5103 | `368c45fdf92164e4e0869c9062be84621ea8ef040e8591399bf6ff3b8c819b11` |
| desbloqueo `SimpleMultiBOLT` | 414 | `1b826327a9c9f8b7098047d3f3b6c996a01ad3474796f2d1d33faf0c0fed290d` |
| bloqueo `MinSimpleBOLT` | 1113 | `2892679d85ef021d754036094ecd77e14f0c3934a23a48e09e7da337e50f823d` |
| desbloqueo `MinSimpleBOLT` (compartido con SMB) | 414 | `1b826327a9c9f8b7098047d3f3b6c996a01ad3474796f2d1d33faf0c0fed290d` |

### BOLT_SMB_LOCK_SUFFIX
Emite el sufijo estático de covenant de token fungible `SimpleMultiBOLT` (5103 bytes).
- Aridad: 0
- Pila: n/a (emite el sufijo de bloqueo; anteponga usted mismo los 11 argumentos de empuje de datos, o use `BOLT_SMB_LOCK`)

### BOLT_SMB_UNLOCK_SUFFIX
Emite el sufijo estático de desbloqueo `SimpleMultiBOLT` (414 bytes).
- Aridad: 0
- Pila: n/a (los ~198 argumentos de datos de desbloqueo — piezas de ancestros, argumentos de interoperabilidad, partes de preimagen de firma — los proporciona el gastador en tiempo de ejecución y deben empujarse antes de este sufijo)

### BOLT_MS_LOCK_SUFFIX
Emite el sufijo estático de covenant de NFT de identidad `MinSimpleBOLT` (1113 bytes).
- Aridad: 0
- Pila: n/a

### BOLT_SMB_LOCK[balance, balanceCommit, pubKeyHash, pubKeyHashCommit, pubKeyHashCommit2, otherGrandparentOutpoint, txoType, outputIndexN, parentOutpoint, grandparentOutpoint, issuerPubKey]
Ensambla un script de bloqueo `SimpleMultiBOLT` completo: 11 empujes de datos hex
(tamaños de campo 16/16/20/20/20/36/1/1/36/36/33 bytes) seguidos por el sufijo
golden de covenant — el diseño de bytes que `SimpleMultiTemplate.lock()` produce en
b017.
- Aridad: 11 (string, todos hex; los argumentos deben ser campos de longitud exacta)
- Ejemplo (génesis): `BOLT_SMB_LOCK[0x<16B balance>, 0x<16B>, 0x<20B>, 0x<20B>, 0x<20B>, 0x<36B>, 0x20, 0x00, 0x<36B>, 0x<36B>, 0x02<32B issuer>]`

### BOLT_MS_LOCK[pubKeyHash, issuerPubKey, pubKeyHashCommitment, txoType, parentOutpoint, grandparentOutpoint]
Ensambla un script de bloqueo `MinSimpleBOLT` completo: 6 empujes de datos hex
(20/33/20/1/36/36 bytes) seguidos por el sufijo golden de covenant.
- Aridad: 6 (string, todos hex)

### BOLT_P2P_LOCK[pkh]
El UTXO de prueba de marcador `pay2Proof` de b017: `<02b017> OP_EQUALVERIFY OP_DUP OP_HASH160 <pkh> OP_EQUALVERIFY OP_CHECKSIG`. El desbloqueo lleva su propio empuje de marcador `02b017`, de modo que el EQUALVERIFY del marcador en el bloqueo prueba que el marcador fue suministrado.
- Aridad: 1 (string, pkh hex de 20 bytes)
- Expansión: `0x02b017 OP_EQUALVERIFY OP_DUP OP_HASH160 <pkh> OP_EQUALVERIFY OP_CHECKSIG`

### BOLT_P2P_UNLOCK[sig, pubkey]
El script de desbloqueo `pay2Proof`: firma, clave pública comprimida y luego el empuje de marcador b017.
- Aridad: 2 (string: sig DER en hex, clave pública comprimida de 33 bytes en hex)
- Expansión: `<sig> <pubkey> 0x02b017`

Nota: los sufijos de covenant usan empujes deliberadamente no mínimos (empujes de datos
desnudos protegidos por `OP_BIN2NUM`, estilo sX) — son válidos por consenso pero
no cumplen `minimaldata`; compile con `enforce_standardness = false` si
la validación de política los rechaza.

## Macros de plantilla

Macros de protocolo de alto nivel que emiten bytecode estándar de inscripción BSV y de
empuje de datos. Codifican protocolos de capa de aplicación (ordinales, tokens, servicios
de nombres, concatenación de archivos grandes) dentro de empujes de datos y **no forman parte**
de la capa canónica de máquina de pila.

### INSCRIPTION[content, content_type]
Sobre de inscripción ordinal 1Sat estándar.
- Aridad: 2 (string, string)
- Expansión: `OP_0 OP_IF "ord" OP_1 <content_type> OP_0 <content> OP_ENDIF`

### INSCRIPTION_FULL[prefix_hex, content_type, suffix_hex, marker_hex]
Inscripción personalizada con bytes de prefijo/sufijo/marcador explícitos.
- Aridad: 4 (string, string, string, string) — todos hex de longitud par
- Expansión: `<prefix> OP_0 OP_IF "ord" OP_1 <content_type> OP_0 OP_RETURN <suffix> <marker>`

### LOCK[pkh_hex, block_height]
Bloqueo pay-to-pubkey-hash con tiempo bloqueado CLTV. **Inválida en Bitcoin SV.**
- Aridad: 2 (string hex de 20 bytes, entero)
- Expansión: `<block_height> OP_CHECKLOCKTIMEVERIFY OP_DROP OP_DUP OP_HASH160 <20B-pkh> OP_EQUALVERIFY OP_CHECKSIG`
- **Advertencia:** `OP_CHECKLOCKTIMEVERIFY` nunca fue reinstaurado después de Genesis. BSV
  aplica nLockTime y nSequence como campos de la transacción, sin semántica de opcode
  de timelock. Por lo tanto, esta macro no puede gastarse en BSV y debe
  descartarse o rehacerse, no simplemente dejarla sin soporte en el simulador.
- `ORDLOCK` no está relacionada y sí funciona: su prefijo/sufijo no contiene ningún `0xb1`.

### BSV21_DEPLOY[symbol, decimals, max_supply]
Despliega un token BSV-21 con inscripción deploy+mint.
- Aridad: 3 (string ≤32 caracteres, entero 0-18, entero >0)
- Expansión: `OP_0 OP_IF "ord" OP_1 {"p":"bsv-20","op":"deploy+mint","sym":"<symbol>","amt":"<max_supply>","dec":"<decimals>"} OP_ENDIF`

### BSV21_TRANSFER[token_id, amount]
Transfiere un saldo de token BSV-21.
- Aridad: 2 (string, entero >0)
- Expansión: `OP_0 OP_IF "ord" OP_1 {"p":"bsv-20","op":"transfer","id":"<token_id>","amt":"<amount>"} OP_ENDIF`

### BSV21_BURN[token_id, amount]
Quema un saldo de token BSV-21.
- Aridad: 2 (string, entero >0)
- Expansión: `OP_0 OP_IF "ord" OP_1 {"p":"bsv-20","op":"burn","id":"<token_id>","amt":"<amount>"} OP_ENDIF`

### BSV20_DEPLOY[tick, max_supply, decimals, mint_limit]
Despliega un token BSV-20 (obsoleto; use BSV-21 para nuevos tokens).
- Aridad: 4 (string, entero >0, entero 0-18, entero ≥0)
- Expansión: `OP_0 OP_IF "ord" OP_1 {"p":"bsv-20","op":"deploy","tick":"<tick>","max":"<max_supply>","lim":"<mint_limit>","dec":"<decimals>"} OP_ENDIF`

### BSV20_MINT[tick, amount]
Acuña tokens BSV-20 (obsoleto).
- Aridad: 2 (string, entero >0)

### BSV20_TRANSFER[tick, amount]
Transfiere tokens BSV-20 (obsoleto).
- Aridad: 2 (string, entero >0)

### MAP_SET[key, value]
Escribe un par clave-valor en el protocolo MAP (OP_RETURN).
- Aridad: 2 (string, string)
- Expansión: `OP_RETURN <MAP_PREFIX> "SET" <key> <value>`

### MAP_DEL[key]
Elimina una clave del protocolo MAP (OP_RETURN).
- Aridad: 1 (string)
- Expansión: `OP_RETURN <MAP_PREFIX> "DEL" <key>`

### ORDLOCK[seller_pkh_hex, pay_pkh_hex, price_sats]
Covenant Ordinal Lock (reembolso con tiempo bloqueado + carga útil de intercambio atómico).
- Aridad: 3 (string hex de 20 bytes, string hex de 20 bytes, entero)
- Expansión: `<ORDLOCK_PREFIX> <seller_pkh> <payout_script> <ORDLOCK_SUFFIX>`

### B_ENCODE[content_hex, content_type, encoding, filename]
Incorporación de datos del protocolo B:// (OP_RETURN).
- Aridad: 4 (string, string, string, string)
- Expansión: `OP_RETURN <B_PREFIX> <content> <content_type> <encoding> <filename>`

### OPNS_LOCK[claimed_hex, domain, pow_hex]
Covenant de reclamo de nombre OpNS (contrato de árbol de minería con bytecode incrustado).
- Aridad: 3 (string, string, string) — claimed y pow son hex de longitud par
- Expansión: `<OPNS_CONTRACT> OP_RETURN OP_0 <genesis_outpoint> <claimed> <domain> <pow> <state_len>`

### OPNS_INSCRIBE[name, owner_script_hex]
Inscripción de nombre ordinal 1Sat de OpNS.
- Aridad: 2 (string, string)
- Expansión: `<owner_script> OP_0 OP_IF "ord" OP_1 "application/op-ns" OP_0 <name> OP_ENDIF OP_RETURN "1opNS..." <genesis_outpoint>`

### BCAT_HEADER[info, mime, charset, filename, flag, txids_hex]
Transacción de cabecera Bcat (índice de concatenación).
- Aridad: 6 (string ≤128, string ≤128, string ≤16, string ≤256, string ≤16, string) — txids_hex tiene 64×N caracteres
- Expansión: `OP_RETURN <BCAT_NAMESPACE> <info> <mime> <charset> <filename> <flag> <TX1> <TX2> ...`

### BCAT_PART[data_hex]
Transacción de parte Bcat (fragmento de archivo en bruto).
- Aridad: 1 (string, hex de longitud par)
- Expansión: `OP_RETURN <BCAT_PART_NAMESPACE> <raw_data>`

### SIGIL_NFT[project_hash_hex, p2pkh_hash_hex, metadata_json]
Script de bloqueo de Sigil NFT con hash de proyecto, pay-to-pubkey-hash y metadatos.
Verificado byte a byte contra una acuñación y un gasto reales; consulte [`docs/SIGIL.es.md`](SIGIL.es.md).

El covenant comienza con `OP_HASH160`, **no** con `OP_DUP OP_HASH160`, y eso es
obligatorio. `OP_HASH160` consume el elemento de la pila, por lo que el covenant hashea dos elementos distintos de la pila:
primero una **preimagen de 32 bytes** de `project_hash_hex`, luego (mediante `OP_DUP`) la
clave pública. El script de desbloqueo debe por lo tanto empujar `sig, pubkey, preimage` en ese
orden. Un desbloqueo simple `<sig> <pubkey>` falla, y la preimagen no puede derivarse
del hash de proyecto porque HASH160 no es reversible — el llamador debe
conocerla de antemano.
- Aridad: 3 (string hex de 20 bytes, string hex de 20 bytes, string JSON)
- Expansión: `OP_HASH160 <project_hash> OP_EQUALVERIFY OP_DUP OP_HASH160 <p2pkh_hash> OP_EQUALVERIFY OP_CHECKSIG OP_RETURN <metadata_json>`

### STAS_CONTRACT[issuer_pkh_hex, schema]
Contrato de emisor de token STAS (P2PKH + esquema OP_RETURN).
- Aridad: 2 (string hex de 20 bytes, string)
- Expansión: `OP_DUP OP_HASH160 <issuer_pkh> OP_EQUALVERIFY OP_CHECKSIG OP_RETURN <schema>`

### STAS_LOCK[dest_pkh_hex, redemption_pkh_hex, symbol, data_hex, is_splittable]
Script de bloqueo de token STAS v2 con plantilla de covenant.
- Aridad: 5 (string hex de 20 bytes, string hex de 20 bytes, string, string hex, entero 0|1)
- Expansión: `<covenant> <splittable_flag> <symbol> [<data>]`
- El covenant incrusta `dest_pkh` y `redemption_pkh` en la plantilla binaria de STAS v2.

### STAS_SEGMENT[satoshis, pubkey_hex]
Segmento de desbloqueo: importe + clave pública comprimida.
- Aridad: 2 (entero ≥0, string hex de 33 bytes)
- Expansión: `<satoshis_push> <pubkey_push>`

### STAS_FUNDING[funding_index, funding_txid_hex]
Referencia de financiación de desbloqueo: índice + txid invertido.
- Aridad: 2 (entero ≥0, string hex de 64 caracteres)
- Expansión: `<index_push> <reversed_txid>`

### STAS_UNLOCK_VERSION[version]
Indicador de versión de desbloqueo (0–5).
- Aridad: 1 (entero 0–5)
- Expansión: `<version_push>`

### STAS_PREIMAGE[preimage_hex]
Empuja datos de preimagen (hex).
- Aridad: 1 (string hex de longitud par)
- Expansión: `<preimage_push>`

### STAS_SIG[sig_hex]
Empuja firma DER (hex).
- Aridad: 1 (string hex de longitud par)
- Expansión: `<sig_push>`

### STAS_PUBKEY[pubkey_hex]
Empuja clave pública comprimida (hex de 33 bytes).
 - Aridad: 3 (string hex de 66 caracteres)
 - Expansión: `<pubkey_push>`

### AIP_ENCODE[method, address, payload_hex]
Codificador de carga útil AIP (Authenticated Identity Protocol).
- Aridad: ≥3 (strings) — el primer argumento es method, el segundo es address, el resto son campos de carga útil
- Expansión: `<AIP_PREFIX> <method> <address> <field1> <field2> ...`

### SIGMA_ENCODE[protocol, address, payload_hex, type]
Codificador de carga útil del protocolo SIGMA.
- Aridad: ≥4 (strings/enteros) — el primer argumento es protocol, el segundo es address, el resto son campos de carga útil (los enteros se convierten a cadenas decimales)
- Expansión: `<SIGMA_PREFIX> <protocol> <address> <field1> <field2> ...`

## Sintaxis DSL

```
script      ::= statement (";" statement)* ";"?
statement   ::= opcode | macro "[" args "]" "{" body "}"
              | "@" flag ["(" args ")"] "{" body "}" ["else" "{" body "}"]
              | "@compileError" "(" string ")"
```

## Indicadores condicionales

Cuatro capas ortogonales, todas evaluadas contra `CompileOptions`:

- **Era**: `@era(satoshi|bip|bch|bsv_pre_genesis|genesis|chronicle)` —
  era del protocolo, derivada automáticamente de `block_height` cuando está definido
  (según la red: BTC se limita a `bip`, BCH a `bch`; los límites
  bsv_pre_genesis/genesis/chronicle son historia de BSV), o bien del valor por defecto de la red.
  `@era(X)` habilita implícitamente cada característica de `@has(...)` de esa era.
- **Características**: `@has(cat)`, `@has(mul)`, `@has(lshiftnum)`, `@has(otda)`,
  `@has(substr)`, `@has(left)`, `@has(right)`, `@has(2mul)`, `@has(2div)`,
  `@has(ver)`, `@has(verif)`, `@has(p2sh)`, `@has(cltv)`, `@has(forkid)`,
  `@has(bigscript)`, ... — el conjunto de características derivado de la era
  (consulte `src/options.zig` para la tabla completa). Los opcodes de cadena de Chronicle
  (`substr`/`left`/`right`), `2mul`/`2div` y `ver`/`verif` son exclusivos de la era chronicle.
  Los nombres desconocidos emiten una advertencia y se evalúan como falsos.
- **Límites**: `@limit(push, 32MB)`, `@limit(script, 10MB)`,
  `@limit(opcodes, 1M)`, `@limit(stack, 1000)` — verdadero cuando el límite
  efectivo es al menos la magnitud solicitada. Los sufijos `K`/`M`/`G`
  (decimales) son opcionales.
- **Red**: `@network(bsv_mainnet)`, `@network(btc_mainnet)`, ... — cualquiera
  de las siete redes soportadas.
- **Cumplimiento de estándar (standardness)**: `@standardness(cleanstack)`, `@standardness(dersig)`,
  `@standardness(low_s)`, `@standardness(nulldummy)`,
  `@standardness(sigpushonly)`, `@standardness(minimaldata)`,
  `@standardness(minimalif)`, `@standardness(forkid)` — predicados sobre
  `CompileOptions.standardness` (sin validación estructural).
- `@compileError("message")` — sentencia que siempre falla la expansión con
  `ExpandError.CompileError` cuando se selecciona su rama; inerte en
  ramas muertas.

Indicadores heredados, aún soportados: `@bsv`, `@chronicle`, `@btc_strict`,
`@version[N]`. Tenga en cuenta que `@chronicle` ahora requiere la era chronicle (ya
no es un alias de `@bsv`), y `@version[N]` se compara contra
`options.protocol_version` en lugar de un umbral fijado en el código.

## Sintaxis de bucle

```
LOOP[n]{ body }
```

El cuerpo puede referenciar el índice del bucle con `<i>`:
```
LOOP[5]{ OP_<i> OP_ADD }
```
Esto se expande a: OP_0 OP_ADD OP_1 OP_ADD OP_2 OP_ADD OP_3 OP_ADD OP_4 OP_ADD
