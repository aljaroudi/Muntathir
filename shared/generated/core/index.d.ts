/* tslint:disable */
/* eslint-disable */

export enum CorrectionStatus {
    Valid = 0,
    InvalidDate = 1,
    ConflictingMonths = 2,
}

export function baseline_month(epoch_day: number): number | undefined;

export function baseline_start(month_index: number): number | undefined;

export function corrected_start(month: number, indices: Int32Array | number[], days: Int32Array | number[]): number | undefined;

export function prayer_times(day: number, lat: number, lon: number, method: string, imsak: number): Float64Array;

/**
 * Initial great-circle bearing clockwise from true north, matching the Adhan Kaaba coordinates.
 */
export function qibla(latitude: number, longitude: number): number | undefined;

/**
 * Search keys for both Qdrant ingestion and API queries. Display text is untouched.
 */
export function search_key(text: string): string;

export function validate_corrections(indices: Int32Array | number[], days: Int32Array | number[]): CorrectionStatus;

export type InitInput = RequestInfo | URL | Response | BufferSource | WebAssembly.Module;

export interface InitOutput {
    readonly memory: WebAssembly.Memory;
    readonly baseline_month: (a: number) => number;
    readonly baseline_start: (a: number) => number;
    readonly corrected_start: (a: number, b: number, c: number, d: number, e: number) => number;
    readonly prayer_times: (a: number, b: number, c: number, d: number, e: number, f: number) => [number, number];
    readonly qibla: (a: number, b: number) => [number, number];
    readonly search_key: (a: number, b: number) => [number, number];
    readonly validate_corrections: (a: number, b: number, c: number, d: number) => number;
    readonly __wbindgen_externrefs: WebAssembly.Table;
    readonly __wbindgen_malloc: (a: number, b: number) => number;
    readonly __wbindgen_free: (a: number, b: number, c: number) => void;
    readonly __wbindgen_realloc: (a: number, b: number, c: number, d: number) => number;
    readonly __wbindgen_start: () => void;
}

export type SyncInitInput = BufferSource | WebAssembly.Module;

/**
 * Instantiates the given `module`, which can either be bytes or
 * a precompiled `WebAssembly.Module`.
 *
 * @param {{ module: SyncInitInput }} module - Passing `SyncInitInput` directly is deprecated.
 *
 * @returns {InitOutput}
 */
export function initSync(module: { module: SyncInitInput } | SyncInitInput): InitOutput;

/**
 * If `module_or_path` is {RequestInfo} or {URL}, makes a request and
 * for everything else, calls `WebAssembly.instantiate` directly.
 *
 * @param {{ module_or_path: InitInput | Promise<InitInput> }} module_or_path - Passing `InitInput` directly is deprecated.
 *
 * @returns {Promise<InitOutput>}
 */
export default function __wbg_init (module_or_path: { module_or_path: InitInput | Promise<InitInput> } | InitInput | Promise<InitInput>): Promise<InitOutput>;
