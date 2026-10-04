# Sigil NFT — verified mainnet reference

Reference data for the `SIGIL_NFT` template macro, verified byte-for-byte against
a real mainnet Sigil minting transaction. Use this to check the macro, and do not
"symmetrize" the covenant: its asymmetry is part of the real protocol.

## Source transaction

| Field | Value |
|---|---|
| txid | `9d7d56d7de81d7694938cdd3b2caefd4f4b2b91409085e071bc685ed39acbc0a` |
| Explorer | `https://whatsonchain.com/tx/9d7d56d7de81d7694938cdd3b2caefd4f4b2b91409085e071bc685ed39acbc0a` |
| Raw API | `https://api.whatsonchain.com/v1/bsv/main/tx/<txid>` (the HTML page returns 403 to non-browser clients) |
| Network | Bitcoin SV mainnet |
| Size | 894 bytes |

## Output 0 — the Sigil covenant

Value is `0.0000218` satoshis. Full locking script:

```
a914fadc8a4cb774ab05d31c5e5d03ec6c96290180b68876a914addfef217aed96c298b4c9ae35779d7489bed83f88ac6a4dcb017b227469746c65223a22...
```

Decoded:

```
OP_HASH160 fadc8a4cb774ab05d31c5e5d03ec6c96290180b6 OP_EQUALVERIFY
OP_DUP
OP_HASH160 addfef217aed96c298b4c9ae35779d7489bed83f OP_EQUALVERIFY
OP_CHECKSIG
OP_RETURN <PUSHDATA2 metadata>
```

Covenant prefix through `OP_CHECKSIG`, which is the part `SIGIL_NFT` reproduces
exactly (48 bytes):

```
a914fadc8a4cb774ab05d31c5e5d03ec6c96290180b68876a914addfef217aed96c298b4c9ae35779d7489bed83f88ac
```

| Offset | Bytes | Meaning |
|---|---|---|
| 0 | `a9` | `OP_HASH160` — **no leading `OP_DUP`** |
| 1 | `14` | push 20 bytes |
| 2..21 | `fadc8a4cb774ab05d31c5e5d03ec6c96290180b6` | project / collection hash |
| 22 | `88` | `OP_EQUALVERIFY` |
| 23 | `76` | `OP_DUP` |
| 24 | `a9` | `OP_HASH160` |
| 25 | `14` | push 20 bytes |
| 26..45 | `addfef217aed96c298b4c9ae35779d7489bed83f` | pay-to-pubkey-hash of the owner |
| 46 | `88` | `OP_EQUALVERIFY` |
| 47 | `ac` | `OP_CHECKSIG` |
| 48 | `6a` | `OP_RETURN` |
| 49 | `4d` | `OP_PUSHDATA2` |
| 50..51 | `cb01` | little-endian length, 459 bytes |
| 52..510 | ... | UTF-8 JSON metadata |

### Why there is no leading `OP_DUP`

`OP_HASH160` **pops** its operand. So the first hash consumes the pubkey that the
unlocking script left on the stack. The second `OP_DUP` then re-materializes that
same pubkey so the P2PKH check can hash it a second time.

The consequence is that the unlocking script must leave the pubkey on the stack
twice. A standard `<sig> <pubkey>` unlocking script is **not** sufficient, because
the later `OP_DUP` would duplicate the *signature*, which `OP_CHECKSIG` rejects
with a type error.

This is the single most likely thing to "fix" by mistake. Adding a leading
`OP_DUP` would make the macro simulate with an ordinary unlocking script while
breaking every real Sigil output. `tests/templates_tests.zig` pins both halves:
the byte-exact prefix, and the duplicated-pubkey caller stack.

## Witness (vin 0)

```
<sig> SINGLE|FORKID|ANYONECANPAY
035267b9ee4077ee9e1147838e26d410cb01dc7c7f74bc21bfd66e7f4481a9576e   (33 B compressed pubkey)
e84e2fd140fa80e5fab149a972ec1d85c100fb4de229daaeab4e20fa54da04db   (32 B)
```

Three pushes: the signature, the pubkey, then a 32-byte blob. The third push is
what supplies the duplicate pubkey material the covenant consumes.

## Metadata payload

JSON, 459 bytes, decoded from the `OP_RETURN` data:

| Key | Value |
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

Note the metadata uses `b://` URIs for media, and carries arbitrary extra keys
(`gif`, `score`, `rank`) alongside the trait `attributes` array.

## Related transaction

`vin[1]` spends an ordinary P2PKH output, a useful contrast for the standard
form:

```
76a914575867d3adbcf322be9623f51678166a300f23bb88ac
OP_DUP OP_HASH160 575867d3adbcf322be9623f51678166a300f23bb OP_EQUALVERIFY OP_CHECKSIG
```

This is the symmetric shape one might expect the Sigil covenant to have. It is
*not* what Sigil uses, because Sigil checks two different hashes.

## Macro correspondence

`SIGIL_NFT[project_hash_hex, p2pkh_hash_hex, metadata_json]` expands to:

```
OP_HASH160 <project_hash> OP_EQUALVERIFY
OP_DUP
OP_HASH160 <p2pkh_hash> OP_EQUALVERIFY
OP_CHECKSIG
OP_RETURN <metadata_json>
```

The project's own test uses the two hashes from this transaction, so a change to
the opcode order or to the push layout will fail the byte-exact assertion.

## Timelock opcodes

`OP_CHECKLOCKTIMEVERIFY` is **not active on Bitcoin SV** and never appears in
Sigil output. The BSV protocol has no timelock opcode semantics: nLockTime and
nSequence are transaction-level fields only. Do not model Sigil, or any other
BSV template, as though `OP_CHECKLOCKTIMEVERIFY` were available — see
`macro_reference.md` for the `LOCK` / `ORDLOCK` macros and their current status.