export type Target = "bsv_mainnet" | "bsv_testnet" | "btc_strict";
export type Network =
  | "btc_mainnet" | "btc_testnet" | "bch_mainnet" | "bch_testnet"
  | "bsv_mainnet" | "bsv_testnet" | "bsv_regtest";
export type Era = "satoshi" | "bip" | "bch" | "bsv_pre_genesis" | "genesis" | "chronicle";

export type DiagnosticPhase = "lex" | "parse" | "expand" | "simulate" | "validate";
export type DiagnosticSeverity = "error" | "warning" | "note";

export interface Diagnostic {
  phase: DiagnosticPhase | string;
  severity: DiagnosticSeverity | string;
  line: number;
  column: number;
  offset: number;
  message: string;
}

export interface CompileOptions {
  target?: Target;
  network?: Network;
  era?: Era;
  blockHeight?: number;
  protocolVersion?: number;
  txVersion?: number;
  features?: string[];
  standardness?: string[];
  enforceStandardness?: boolean;
  maxScriptSize?: number;
  maxStackElements?: number;
  maxPushSize?: number;
  emitAsm?: boolean;
  /** Symbolic unlocking-stack item types, e.g. ["signature", "pubkey", "bytes:3"]. */
  unlockStack?: string[] | string;
  /** Record expansion records and symbolic stack transitions. */
  trace?: boolean;
}

export interface ExpansionRecord {
  name: string;
  sourceOffset: number;
  sourceLength: number;
  byteOffset: number;
  byteLength: number;
  line: number;
  column: number;
}

export interface StackStep {
  pc: number;
  opcode: string;
  stack: string;
  altStack: string;
}

export interface CompileTrace {
  expansions: ExpansionRecord[];
  steps: StackStep[];
}

export type MacroErrorName =
  | "LexError"
  | "ParseError"
  | "ExpandError"
  | "SimError"
  | "ValError"
  | "OutOfMemory"
  | "InvalidInput"
  | "InvalidOption";

export class CompileError extends Error {
  code: number;
  errorName: MacroErrorName;
  diagnostics: Diagnostic[];
}

export interface MacroExpansion {
  bytecode: Uint8Array;
  asmText: string | null;
  hash: Uint8Array;
  opcodeCount: number;
  byteLength: number;
  maxStackHeight: number;
  isStandard: boolean;
  diagnostics: Diagnostic[];
  trace: CompileTrace | null;
}

export declare const Target: {
  readonly bsv_mainnet: 0;
  readonly bsv_testnet: 1;
  readonly btc_strict: 2;
};

export declare const Network: {
  readonly btc_mainnet: 0;
  readonly btc_testnet: 1;
  readonly bch_mainnet: 2;
  readonly bch_testnet: 3;
  readonly bsv_mainnet: 4;
  readonly bsv_testnet: 5;
  readonly bsv_regtest: 6;
};

export declare const Era: {
  readonly satoshi: 0;
  readonly bip: 1;
  readonly bch: 2;
  readonly bsv_pre_genesis: 3;
  readonly genesis: 4;
  readonly chronicle: 5;
};

export declare const FEATURES: readonly string[];
export declare const STANDARDNESS: readonly string[];
export declare const DEFAULT_OPTIONS: Readonly<Required<CompileOptions>>;

export declare class BsvzMacro {
  constructor(instance: WebAssembly.Instance);
  compile(source: string, options?: CompileOptions): MacroExpansion;
  free(): void;
}

export declare function load(
  source: string | URL | WebAssembly.Module | ArrayBuffer | ArrayBufferView,
): Promise<BsvzMacro>;
