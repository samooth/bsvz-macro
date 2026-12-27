**English** · [Español](article_analysis.es.md)

# Macro Expansion in Bitcoin Script
## Summary and Analysis of the Substack Article

> **Original title:** Macro Expansion in Bitcoin Script  
> **Author:** Craig Wright (published on [Substack](https://singulargrit.substack.com/p/macro-expansion-in-bitcoin-script))  
> **Date read:** August 2026  
> **Focus:** Automata theory, wallet-side compilers, and static computation in Bitcoin Script

---

## Table of Contents

1. [Executive Summary](#1-executive-summary)
2. [The Central Argument: Script as a 2PDA](#2-the-central-argument-script-as-a-2pda)
3. [The Solution: Wallet-Side Macro Expansion](#3-the-solution-wallet-side-macro-expansion)
4. [The Canonical Family of Macros](#4-the-canonical-family-of-macros)
5. [Mathematical Formalism](#5-mathematical-formalism)
6. [Stack Algebra and Symbolic Verification](#6-stack-algebra-and-symbolic-verification)
7. [Compiler Architecture](#7-compiler-architecture)
8. [Hygiene and Boundedness](#8-hygiene-and-boundedness)
9. [Error Handling](#9-error-handling)
10. [Implications for BSV](#10-implications-for-bsv)
11. [Critique and Limitations](#11-critique-and-limitations)
12. [Conclusions](#12-conclusions)

---

## 1. Executive Summary

The [article](https://singulargrit.substack.com/p/macro-expansion-in-bitcoin-script) presents a formal view of Bitcoin Script not as a limited language, but as a **two-stack pushdown automaton (2PDA)** — computationally equivalent to a Turing machine, provided all control flow is **statically bounded and unrolled at compile time**.

The practical thesis is: instead of modifying the protocol to add loops, recursion, or new opcodes, all the complexity is shifted to the **wallet**, which acts as a macro-expanding compiler. The wallet transforms a high-level symbolic language (parameterized macros) into flat sequences of legacy opcodes. The node never sees a macro; it only executes static, acyclic, deterministic bytecode.

> *"You write the loop once, but emit it many times — fully expanded, and verifiable by the node interpreter as a static script."*

---

## 2. The Central Argument: Script as a 2PDA

### 2.1 The Two-Stack Model

Bitcoin Script maintains two LIFO structures during execution:

- **Main Stack (S):** The main stack where most opcodes operate.
- **Alt Stack (A):** Secondary stack accessible via `OP_TOALTSTACK` and `OP_FROMALTSTACK`.

From formal language theory, this configuration constitutes a **two-stack pushdown automaton (2PDA)**. A 2PDA is known to be equivalent in computational power to a **universal Turing machine**.

### 2.2 Why It Is Turing-Equivalent (Conditionally)

The equivalence works as follows:
- One stack simulates the **left side** of the Turing tape.
- The other stack simulates the **right side** of the tape.
- Head movements are simulated by popping from one stack and pushing onto the other.

**But there is a critical condition:** this equivalence holds only if all control flow is **statically bounded**. There can be no dynamic loops, runtime recursion, or unbounded memory. The "program" must have a fixed, finite path for any input.

### 2.3 Bitcoin's Restriction: Intentionally Total

Bitcoin imposes strict limits that make computation **total** (always terminating):
- Bounded script size (~10,000 bytes on BTC, 1GB in BSV consensus)
- Bounded stack (~1,000 elements)
- No `OP_JUMP`, `OP_CALL`, `OP_LOOP`, `OP_RECURSE`
- Non-interactive evaluation: a single program against a transaction input

The article argues that Bitcoin is not "underpowered" — it is **intentionally total** over a finite symbolic space. Complexity is not eliminated; it is shifted to the compiler.

### 2.4 Hardware Analogy

The author compares this model to:
- **FPGAs:** where the designer writes structured logic that is synthesized into a static physical circuit.
- **zk-SNARKs:** where a program is "unrolled" into an acyclic arithmetic circuit.

In both cases, expressiveness is achieved through **static transformation**, not dynamic extension of the runtime.

---

## 3. The Solution: Wallet-Side Macro Expansion

### 3.1 Separation of Responsibilities

| Component | Role | Complexity |
|---|---|---|
| **Wallet / Compiler** | Macro expansion, symbolic verification, bytecode generation | High (abstraction, structure, logic) |
| **Node / ScriptEngine** | Legacy opcode execution, consensus validation | Low (deterministic, acyclic, finite) |

The wallet is where all the "symbolic computation" happens. The node only validates finite state transitions.

### 3.2 The Loop as Static Unrolling

Instead of:
```
for i in 0..n:
    body(i)
```

The compiler emits:
```
body(0)
body(1)
body(2)
...
body(n-1)
```

Each `body(i)` is a concrete sequence of opcodes. The result is an **acyclic data-flow graph** (DAG), not a program with dynamic control.

### 3.3 Properties of the Model

- **Protocol immutability:** No forks, soft forks, or new opcodes are needed.
- **Full compatibility:** The expanded bytecode is indistinguishable from hand-written Script.
- **Verifiability:** The macro source + parameters can be published, and anyone can reproduce the bytecode.
- **Determinism:** Same source + same parameters = same bytecode, bit for bit.

---

## 4. The Canonical Family of Macros

The article defines a minimal but expressive set of macros covering the most frequent operations in contract design.

### 4.1 OP_XSWAP_n

**Purpose:** Swap the top stack element with the n-th element from the top.

**Expansion:**
```
PUSH(n-1) OP_PICK       ; copia S[n-1] al top
PUSH(n-1) OP_ROLL       ; mueve S[0] a profundidad n-1
OP_SWAP
OP_DROP
```

**Stack transformation (n=3):**
```
[a, b, c] -> [c, b, a]
```

**Use:** Reorder operands without breaking stack determinism.

### 4.2 OP_XDROP_n

**Purpose:** Remove the n-th element from the top without affecting the rest.

**Expansion:**
```
PUSH(n-1) OP_ROLL
OP_DROP
```

**Stack transformation (n=4):**
```
[a, b, c, d] -> [a, b, c]
```

**Use:** Clean up intermediate or context values.

### 4.3 OP_XROT_n

**Purpose:** Rotate the n-th element to the top, shifting the upper elements down.

**Expansion:**
```
PUSH(n-1) OP_ROLL
```

**Stack transformation (n=5):**
```
[a, b, c, d, e] -> [e, a, b, c, d]
```

**Use:** Simulate registers or structured-data slots.

### 4.4 OP_HASHCAT

**Purpose:** Duplicate the top element, compute its hash, and concatenate the result to the original.

**Expansion (BSV with OP_CAT enabled):**
```
OP_DUP
OP_SHA256
OP_SWAP
OP_CAT
```

**Transformation:**
```
[x] -> [x || SHA256(x)]
```

**Fallback (BTC where OP_CAT is disabled):**
- The compiler computes `SHA256(x)` off-chain and emits two literal `PUSHDATA`s.
- Concatenation is not expressible in Script and must be handled structurally.

**Use:** Token locking, address-derived commitments, identity binding.

### 4.5 LOOP[n]{body(i)}

**Purpose:** Repeat a `body(i)` template exactly `n` times with parameter substitution.

**Example:**
```
LOOP[3]{ OP_<i> OP_DUP OP_MUL }
```

**Expansion:**
```
OP_0 OP_DUP OP_MUL
OP_1 OP_DUP OP_MUL
OP_2 OP_DUP OP_MUL
```

**Use:** Static iteration over array-like structures, batch arithmetic, deterministic state progression.

### 4.6 Properties of the Canonical Family

Each macro is:
- **Purely syntactic:** no runtime interpretation
- **Finite and acyclic:** terminates without conditionals or jumps
- **Parametric over N:** accepts only non-negative integer literals
- **Composable:** can be nested in loop bodies or other macros
- **Legacy-safe:** emits only opcodes from the 2009 base set

---

## 5. Mathematical Formalism

### 5.1 Macro Definition

A macro **M** is formally defined as a triple:

> **M = <sigma, pi, rho>**
>
> where:
> - **sigma** belongs to Sigma: symbolic name (e.g. "OP_XSWAP", "LOOP")
> - **pi = [p1, p2, ..., pk]:** ordered list of formal parameters (integers)
> - **rho: Z^k -> Omega+:** function mapping k-tuples of integers to finite sequences of opcodes

Omega is the set of Bitcoin base opcodes (2009). Omega+ is the Kleene closure (all finite non-empty sequences over Omega).

### 5.2 Constraints on rho

For a macro to be valid, its expansion function must satisfy:

1. **Totality:** rho terminates in finitely many steps for every valid input.
2. **Finite expansion:** rho(n1,...,nk) returns a list bounded by a static constant.
3. **Opcode validity:** all elements of the output belong to Omega.
4. **Stack soundness:** for declared precondition P and postcondition Q, the opcode sequence correctly transforms P into Q.
5. **Non-interactivity:** expansion is stateless, side-effect-free, and independent of invocation order.

### 5.3 Example: OP_XDROP

**M = OP_XDROP, pi = [n]**

```
rho(n) = [PUSH(n-1), OP_ROLL, OP_DROP]
```

**Expansion of OP_XDROP_4:**
```
OP_3
OP_ROLL
OP_DROP
```

Transforms `[a, b, c, d]` into `[a, b, c]`.

### 5.4 Parameter Encoding

When an integer parameter is emitted as a push:

| Range | Encoding |
|---|---|
| 0 | OP_0 (0x00) |
| 1-16 | OP_1..OP_16 (0x51..0x60) |
| -1 | OP_1NEGATE (0x4f) |
| 17-75 | [0x01, byte] |
| 76-255 | PUSHDATA1 + 1 byte length |
| 256-65535 | PUSHDATA2 + 2 bytes length |
| > 65535 | PUSHDATA4 + 4 bytes length |

The compiler always selects the minimal representation.

---

## 6. Stack Algebra and Symbolic Verification

### 6.1 Execution Configuration

The execution state at any step is the pair:

> **C = (S, A)**
>
> S = [s0, s1, ..., sn-1] (main stack, s0 = top)
> A = [a0, a1, ..., ak-1] (alt stack)

Each opcode **op** is a partial function:

> **f_op: C -> C'**

### 6.2 Examples of Symbolic Rewriting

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

### 6.3 Function Composition

For a macro M(n) that expands to `[op1, op2, ..., opk]`:

> **f_M(n) = f_opk o f_op(k-1) o ... o f_op1**

The compiler symbolizes f_M(n) to verify:
- That stack depth is never insufficient
- That the final stack state matches the declared postcondition Q
- That the maximum stack height does not exceed consensus limits

### 6.4 Simulation Example: OP_XSWAP_3

**Initial symbolic stack:**
```
S = [x0, x1, x2, x3, ..., xn]
```

**Step by step:**
```
OP_2            -> [2, x0, x1, x2, x3, ..., xn]
OP_PICK         -> [x2, x0, x1, x2, x3, ..., xn]
OP_2            -> [2, x2, x0, x1, x2, x3, ..., xn]
OP_ROLL         -> [x0, x1, x2, x3, ..., xn, x2]  (wait, correction)
```

**Correction of the article:**
```
OP_2 OP_PICK    -> [x2, x0, x1, x2, x3, ..., xn]
OP_2 OP_ROLL    -> [x0, x1, x2, x3, ..., xn]  (x2 movido al top)
OP_SWAP         -> [x2, x1, x0, x3, ..., xn]
OP_DROP         -> [x2, x1, x3, ..., xn]
```

The symbolic engine tracks every intermediate transformation and verifies that every intermediate stack is well-formed.

### 6.5 Per-Macro Type Metadata

Each macro carries a type specification:

> **M : P -> Q**

Where P is the expected symbolic stack before expansion and Q is the stack after. This works as a type system over the stack, where each macro is a morphism between "stack types".

---

## 7. Compiler Architecture

### 7.1 The Macro Table (𝓜)

It is a deterministic, read-only mapping:

> **𝓜: Sigma -> <pi, rho>**

Each entry defines an expansion schema. Example entry:

```
M["OP_XSWAP"] = (
    ["n"],
    lambda n: [PUSH(n-1), OP_PICK, PUSH(n-1), OP_ROLL, OP_SWAP, OP_DROP]
)
```

### 7.2 Expander Algorithm (Single-Pass)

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

### 7.3 Properties of the Expander

- **One-pass:** no backtracking or lookahead beyond the macro's arity.
- **Stateless:** no program counter, conditional branching, or global variables.
- **Pure:** given the same S and M, Expand(S) always produces the same O.
- **Semantics-oblivious:** the expander does not simulate the Script machine; it only performs syntactic substitution.

### 7.4 Feature Flags for Multi-Chain

The compiler can target different networks via flags:

- **@bsv:** enables OP_CAT, OP_SPLIT, OP_NUM2BIN, etc.
- **@chronicle:** enables OP_SUBSTR, OP_LSHIFTNUM, 32MB numbers.
- **@btc_strict:** disables opcodes absent from BTC; emits an error if they are used.

This allows the same macro source to compile to valid bytecode for different networks without protocol changes.

---

## 8. Hygiene and Boundedness

### 8.1 Hygiene

The macro system is hygienic by construction:

- **Isolated scope:** a macro's parameters exist only within its template.
- **No name leaks:** a parameter `n` in `OP_XSWAP` and another `n` in `OP_XDROP` are completely independent.
- **No shared state:** no global variables or environment.
- **No recursion:** the macro table is a DAG; cycles are detected statically.
- **Eager evaluation:** arguments are evaluated before being passed to the macro.

This guarantees **referential transparency:** the same invocation always expands to the same opcode stream, regardless of the surrounding context.

### 8.2 Boundedness

Every expansion must be finite and bounded:

| Constraint | Description |
|---|---|
| **No recursion** | Macros cannot invoke themselves or form cycles. |
| **Finite loops** | `LOOP[n]` expands to exactly n copies; n must be an integer literal. |
| **Script size** | Max 10,000 bytes (BTC consensus); 1GB (BSV consensus). |
| **Opcode count** | Max 201 (standard relay); unlimited (BSV consensus). |
| **Stack height** | Max 1,000 elements. |
| **Push size** | Max 520 bytes (policy); 32MB (Chronicle BSV). |

The compiler maintains an **expansion ledger** and aborts if any limit is exceeded.

### 8.3 Guaranteed Termination

Expansion is an acyclic computation:
- Each token is visited once.
- Each macro substitution is a finite function.
- There is no runtime computation.
- The output script is finite, well-formed, and valid under legacy opcodes.

By structural induction, the expander always terminates for any valid input.

---

## 9. Error Handling

### 9.1 Philosophy: Fail-Fast, No Undefined Behavior

The compiler is a **partial function that is total over the valid domain**. For every invalid input, it returns ⊥ (rejection) rather than emitting partial or incorrect bytecode.

> *"It is better to emit nothing than to emit a script that miners can reject."*

### 9.2 Error Categories

| Error | Cause | Compiler response |
|---|---|---|
| **UnboundMacro** | Token does not exist in 𝓜 | Abort; suggest similar macros (fuzzy match). |
| **ArityMismatch** | Incorrect number of arguments | Abort; diagnose expected vs. received. |
| **TypeError** | Non-integer argument, negative where not allowed, etc. | Abort; specify expected type. |
| **TemplateError** | Template evaluates to invalid opcodes or malformed pushes | Abort; report macro and arguments. |
| **OverflowError** | Expanded script exceeds 10KB (or policy limit) | Abort; report current size vs. limit. |
| **StackError** | Stack would exceed 1,000 elements during simulation | Abort; report opcode and depth. |

### 9.3 Compilation Modes

- **Fail-fast (default):** stops at the first error. Required for production wallets.
- **Debug mode:** accumulates all errors found to help the developer.

### 9.4 Structured Diagnostics

```
{
    "error": "TemplateError",
    "message": "Invalid opcode OP_PUSH17 in expansion of macro XDROP(17)",
    "location": 48,
    "context": "XDROP(17)"
}
```

This enables CI/CD integration, automated testing, and independent auditing.

---

## 10. Implications for BSV

### 10.1 Natural Alignment

The article is written from a general Bitcoin Script perspective, but it is **maximally compatible** with BSV:

| Article feature | How BSV enhances it |
|---|---|
| Legacy opcode emission | BSV has all opcodes enabled (including CAT, SPLIT, MUL, DIV). |
| Arbitrary-size scripts | BSV consensus allows up to 1GB; policy typically 10MB. |
| OP_CAT enabled | BSV has it natively; no precomputation fallback is needed. |
| Large numbers | Chronicle (2026) raises the limit to 32MB, enabling massive on-chain arithmetic. |
| OTDA (0x20) | Improves preimage robustness for PUSHTX, which is the next step after macros. |

### 10.2 BSV's Competitive Advantage

On BTC, the macro system is severely limited:
- OP_CAT disabled -> OP_HASHCAT requires off-chain precomputation.
- 10KB script size -> very small unrolled loops.
- Limited arithmetic opcodes -> complex calculations cannot be done.

On BSV, the same macro source can expand to scripts **orders of magnitude larger and more expressive**, while maintaining the same validation compatibility (the node still sees only legacy opcodes).

### 10.3 Use Cases on BSV

- **PELS tokens:** The script replicates itself on every spend; macros generate the replication logic.
- **Covenants:** Output verification using PUSHTX; macros build the preimage byte by byte.
- **STARK verification:** 32MB numbers allow zero-knowledge proofs to be verified directly in Script.
- **On-chain DRM:** Content Covenant + License Covenant with perpetual transfer rules.

---

## 11. Critique and Limitations

### 11.1 Inherent Limitations of the Model

1. **Input must be known at compile time:** If a parameter depends on data only available at runtime (e.g. current block height), it cannot be a macro argument. It must be handled via `nLockTime` or conditional logic in Script (IF/ELSE), not in macros.

2. **Size explosion:** A loop with a large bound generates a massive script. On BTC this is impractical; on BSV it is viable but expensive in fees.

3. **Does not replace PUSHTX:** Macros abstract stack manipulation, but PUSHTX (in-script signature that sees the transaction) requires byte-by-byte preimage construction. Macros can *help* generate that bytecode, but they do not eliminate the complexity.

4. **Learning curve:** Writing correct macros requires understanding stack algebra. It is not "easy Solidity"; it is a different model of computation.

### 11.2 Limitations of the Article

- **No concrete implementation:** The article is theoretical. There is no source code, repository, or benchmarks.
- **No treatment of OP_IF/ELSE:** The article mentions that Script's conditional flow (IF/ELSE) is static, but does not explain how macros interact with conditional branches.
- **No cost analysis:** It does not discuss how much more expensive (in satoshis/byte) an unrolled script is compared to a dynamic one.
- **No reference to sCrypt:** sCrypt already does something very similar (transpiling TypeScript to Script). The article does not contrast its approach with sCrypt.

### 11.3 Comparison with sCrypt

| Aspect | Macro Expansion (article) | sCrypt |
|---|---|---|
| **Source language** | Minimalist macro DSL | TypeScript with decorators |
| **Compiler** | Wallet-side, single-pass | scrypt-ts (transpiler) |
| **Output** | Flat opcode stream | Flat opcode stream |
| **Verification** | Symbolic stack algebra | TS type checking + simulation |
| **Loops** | Static unrolling | Static unrolling |
| **State** | Embedded in script (code+data) | Embedded in script (code+data) |
| **Maturity** | Theoretical / blueprint | Production (actively used) |

The article is valuable as a **theoretical foundation** and as a **specification of a minimalist compiler**, but sCrypt already covers the practical need in the BSV ecosystem.

---

## 12. Conclusions

### 12.1 What the Article Achieves

1. **Formalizes Bitcoin Script as a 2PDA:** It rigorously demonstrates that Script is not "underpowered", but intentionally total over a finite space.

2. **Defines a wallet-side compilation model:** It shows that all complexity can be shifted to the wallet without touching the protocol.

3. **Proposes a canonical family of macros:** XSWAP, XDROP, XROT, HASHCAT, LOOP are sufficient to express most stack manipulations required in contracts.

4. **Establishes security invariants:** Hygiene, boundedness, determinism, and fail-fast are non-negotiable.

5. **Connects to compiler theory:** Stack algebra, preconditions/postconditions, and composition proofs are standard tools of formal compilers applied to Bitcoin.

### 12.2 What It Means for BSV Developers

- **You don't need to wait for forks:** You can write complex contracts today using only 2009 opcodes.
- **The wallet is your compiler:** Invest in wallet-side tooling, not in lobbying for new opcodes.
- **Macros are building blocks:** The article's canonical family + the blocks from your previous guide = a complete toolkit.
- **Chronicle amplifies the model:** With 32MB script numbers and restored opcodes, unrolled scripts can be much more expressive.

### 12.3 Key Quotes

> *"Bitcoin Script, when viewed as a two-stack push-down automaton, is computationally equivalent to a universal Turing machine — provided all control flow is statically bounded and unrolled."*

> *"You write the loop once, but emit it many times — fully expanded, and verifiable by the node interpreter as a static script."*

> *"The wallet becomes the domain for symbolic computation. The node remains a deterministic verifier of finite acyclic state transitions."*

> *"By relocating complexity to the wallet compiler and leaving miners to validate only austere, legacy opcodes, the scheme reconciles expressive contract engineering with the immutability of the original protocol."*

---

*Analysis document generated from the article "Macro Expansion in Bitcoin Script" published on Substack.*
*This summary aims to make a dense, formal text accessible while maintaining the technical rigor of the original.*
