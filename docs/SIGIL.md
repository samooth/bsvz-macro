**English** · [Español](SIGIL.es.md)

# Sigil NFT — verified mainnet reference

Reference data for the `SIGIL_NFT` template macro, verified byte-for-byte and
cryptographically against real mainnet Sigil transactions. Use this to check the
macro, and do not "symmetrize" the covenant: its shape is dictated by the
unlocking script it has to work with.

## Source transactions

| Role | txid |
|---|---|
| Mint (creates the NFT output) | `9d7d56d7de81d7694938cdd3b2caefd4f4b2b91409085e071bc685ed39acbc0a` |
| Spend (consumes it) | `80bba1749fcadfe5f76cf4668970735967a7a6ac85afecaf5f4ca7a0b97e821a` |

Raw JSON for both: `https://api.whatsonchain.com/v1/bsv/main/tx/<txid>`
(the HTML explorer page returns 403 to non-browser clients).

The spend's `vin[1]` spends `9d7d56d7…:0`, so the two transactions line up and
the covenant below is provably the real thing rather than a one-off.

## The covenant

Mint `vout[0]` locking script, opcode by opcode:

```
a914fadc8a4cb774ab05d31c5e5d03ec6c96290180b68876a914addfef217aed96c298b4c9ae35779d7489bed83f88ac6a4dcb01...
OP_HASH160 <project_hash> OP_EQUALVERIFY
OP_DUP OP_HASH160 <p2pkh> OP_EQUALVERIFY
OP_CHECKSIG
OP_RETURN <PUSHDATA2 metadata>
```

| Offset | Byte | Meaning |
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

The first 48 bytes are what `SIGIL_NFT` reproduces; `tests/templates_tests.zig`
asserts them byte-for-byte.

## How it is actually unlocked

The spend's `scriptSig` pushes three items, in this order:

```
[0] push 72B  <signature>   DER, trailing sighash byte 0x42 (NONE|FORKID)
[1] push 33B  <pubkey>      03a908383afe782633a624030c523532948533d982ed2bb83af645bca012616fb0
[2] push 32B  <preimage>    e84e2fd140fa80e5fab149a972ec1d85c100fb4de229daaeab4e20fa54da04db
```

Execution, bottom to top of the stack:

| Step | Consumes | Result |
|---|---|---|
| `OP_HASH160` (offset 0) | the **32-byte preimage** (top of stack) | pushes `HASH160(preimage)` |
| `OP_EQUALVERIFY` | that hash + `<project_hash>` | verifies, removes both |
| `OP_DUP` (offset 23) | the **pubkey**, now on top | duplicates it |
| `OP_HASH160` (offset 24) | that pubkey copy | pushes `HASH160(pubkey)` |
| `OP_EQUALVERIFY` | that hash + `<p2pkh>` | verifies, removes both |
| `OP_CHECKSIG` (offset 47) | pubkey, then signature | pushes the signature result |

Both hash relationships are verified:

```
HASH160(preimage) = fadc8a4cb774ab05d31c5e5d03ec6c96290180b6   == project hash
HASH160(pubkey)   = addfef217aed96c298b4c9ae35779d7489bed83f   == p2pkh
```

## Why there is no leading `OP_DUP`

`OP_HASH160` **pops** its operand, so each hash consumes whatever is on top. The
covenant therefore hashes two different things, in this order:

1. the 32-byte **preimage** of the project hash, and
2. the **pubkey**, supplied by `OP_DUP` for the second pass.

Adding a leading `OP_DUP` would change the first hash to cover the preimage *and*
leave a duplicate underneath, which no real spend pushes. The asymmetry is not a
stylistic choice; it is the only shape consistent with a three-push unlocking
script.

### The caller constraint this creates

Because the leading `OP_HASH160` consumes the top of stack, **the unlocking
script must push the preimage last**, after signature and pubkey:

```
sig, pubkey, preimage
```

Two consequences worth internalising:

- A plain `<sig> <pubkey>` unlocking script leaves the **signature** on top, so
  the leading `OP_HASH160` would hash the signature and `OP_EQUALVERIFY` against
  the project hash would fail.
- The 32-byte preimage is **not** a spare copy of the pubkey or the signature.
  It is a preimage of the project hash, and callers must already know it. Since
  HASH160 cannot be reversed, it cannot be derived from `project_hash`; it has to
  come from the minting side.

`SIGIL_NFT` takes `project_hash_hex` and says nothing about the matching
preimage, so this coupling is currently implicit. The macro itself is correct;
the gap is in documentation, not in the emitted bytes.

## Metadata payload

459-byte UTF-8 JSON from the mint's `OP_RETURN`:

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

Media uses `b://` URIs, and the payload carries arbitrary extra keys alongside the
`attributes` trait array.

## Contrast: an ordinary P2PKH from the same transaction

The mint's `vin[1]` spends a plain P2PKH output:

```
76a914575867d3adbcf322be9623f51678166a300f23bb88ac
OP_DUP OP_HASH160 575867d3adbcf322be9623f51678166a300f23bb OP_EQUALVERIFY OP_CHECKSIG
```

This is the symmetric shape a Sigil covenant might be expected to have. It is not
what Sigil uses, because Sigil checks two unrelated hashes and so needs two
different stack items at the moment each `OP_HASH160` runs.

## Verifying the Sigil spend under bsvz

`bsvz.script.engine.verifyScripts` can replay this, but it needs a real
`Transaction` for signature recovery: with `ctx.tx == null` it returns
`MissingTransactionContext` at `OP_CHECKSIG` (and `MissingChecksigContext` from
`verifyChecksigWithScriptCode`). The two hash relationships above are therefore
verified out of band, by computing `HASH160` directly rather than by executing.

## Timelock opcodes

`OP_CHECKLOCKTIMEVERIFY` is **not active on Bitcoin SV** and never appears in
Sigil output. BSV has no timelock opcode semantics: nLockTime and nSequence are
transaction-level fields only. See `macro_reference.md` for the `LOCK` and
`ORDLOCK` macros and their current status.
