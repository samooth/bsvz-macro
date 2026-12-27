**English** · [Español](FAQ.es.md)

# bsvz-macro
---
## FAQ

### 1. What Problem Does This Solve?︂
**The Problem:** Native Bitcoin Script is a low-level,‪ stack-based language. It lacks modern programming conveniences like loops,︆ variables, or reusable functions.‌ Writing complex smart contracts,‍ covenants, or token logic in raw Bitcoin Script is highly verbose,︈ error-prone, and difficult to audit.︄ A single mistake in stack manipulation can lead to failed transactions or exploited contracts.︍

**The Solution:** `bsvz-macro` is a **zero-cost macro expansion compiler**.⁪ It allows developers to write high-level,︅ parameterized macros (e.g., loops, conditional logic, or complex contract templates) in a readable format.︈ At compile time (in the wallet), these macros are "unrolled" into flat, deterministic, standard Bitcoin Script opcodes. 
*Crucially, the Bitcoin node never sees the macro*; it only sees standard, consensus-compatible bytecode. This gives developers the ergonomics of a high-level language without sacrificing the security and compatibility of native Bitcoin Script.

---

### 2. How This Helps Your Business

#### ⏱️ **Save Time (Accelerated Development)**
* **Pre-Built Protocol Templates:** The library includes 51+ registered macros for established BSV standards out of the box. Instead of spending weeks reverse-engineering or manually coding stack logic for token protocols, you can instantly invoke macros like `BSV20_MINT`, `BOLT_SMB_LOCK_SUFFIX` (for Layer-1 tokens), `INSCRIPTION` (for Ordinals/NFTs), or `PUSHTX` (for transaction introspection/covenants).
* **Loop Unrolling & Conditional Compilation:** Developers can write `LOOP[5]{ OP_<i> OP_ADD }` once, and the compiler safely expands it. This eliminates hours of manual, repetitive coding and debugging.
* **Faster Time-to-Market:** By abstracting away low-level stack manipulation, your engineering team can focus on business logic and product features rather than blockchain opcode quirks.

#### 💰 **Cut Costs (Optimized Fees & Risk Mitigation)**
* **Lower Transaction Fees:** On BSV, transaction fees are based on byte size. The macro compiler guarantees "bit-for-bit identical" output to hand-optimized, highly efficient Script. It prevents developers from accidentally writing bloated, inefficient code that would cost more in network fees.
* **"Fail-Fast" Compile-Time Safety:** The tool includes a *symbolic stack simulator* and *bounds validation*. It simulates how the stack will behave and enforces consensus/policy limits *before* the code is ever broadcast to the network. This prevents costly failed transactions, wasted fees, and expensive smart contract vulnerabilities.
* **Zero Runtime Overhead:** Because all expansion happens at compile time (even at `comptime` in Zig), there is absolutely no computational overhead or latency added to your wallet or backend services.

#### 📈 **Make Money (Enable Advanced, Revenue-Generating Applications)**
* **Unlock Complex Smart Contracts:** By making covenants and advanced logic feasible to write, your business can build sophisticated decentralized applications (dApps) on BSV that were previously too risky or expensive to develop.
* **Launch Token Economies:** With built-in, audited macros for **BOLT** (BSV's native Layer-1 token protocol), **BSV-20**, and **BSV-21**, your business can rapidly deploy fungible tokens, NFTs, or loyalty programs with built-in, secure covenant rules.
* **New Data & NFT Business Models:** Native support for `MAP`, `BCAT`, `Ordinals`, and `Sigil NFT` macros allows your business to easily build applications around decentralized data storage, metadata inscription, and digital ownership, opening up new monetization streams.

---

### 3. Key Technical Advantages for Your Engineering Team
* **Language & Ecosystem:** Written in **Zig**, a modern, high-performance, memory-safe systems language. It integrates directly with `bsvz` (the foundational BSV Zig library) and `zig-wallet-toolbox`.
* **WebAssembly (WASM) Support:** The core compiler compiles down to a tiny (~70 KB), dependency-free WASM module. This means you can run this macro compiler securely *client-side* in a web browser or mobile wallet, ensuring the private keys never leave the user's device.
* **Strict BSV Focus:** The tool is explicitly designed for the BSV network (supporting its larger script size limits and specific opcodes) and is licensed under the Open BSV License, ensuring alignment with the BSV ecosystem.

### Summary Recommendation
If your business is building wallets, smart contracts, token platforms, or data applications on **Bitcoin SV**, `bsvz-macro` is a force multiplier. It will significantly reduce your development and auditing costs, minimize the risk of costly on-chain errors, and enable your team to deploy complex, revenue-generating BSV protocols in a fraction of the time it would take using raw Bitcoin Script.
