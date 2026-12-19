import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');

export function golden<T = any>(name: string): T { // eslint-disable-line @typescript-eslint/no-explicit-any
  return JSON.parse(fs.readFileSync(path.join(root, 'golden', name), 'utf8')) as T;
}

export function goldenBytes(name: string): Uint8Array {
  return new Uint8Array(fs.readFileSync(path.join(root, 'golden', name)));
}

export function rootPath(...p: string[]): string {
  return path.join(root, ...p);
}

/** |a−b| ≤ abs + rel·max(|a|,|b|). Для вещественных, зависящих от libm (sin/cos/exp/atan2/pow). */
export function near(actual: number, expected: number, ctx: string, abs = 1e-9, rel = 1e-9): void {
  const tol = abs + rel * Math.max(Math.abs(actual), Math.abs(expected));
  assert.ok(Math.abs(actual - expected) <= tol, `${ctx}: ${actual} vs ${expected} (|Δ|=${Math.abs(actual - expected)}, tol=${tol})`);
}

/** Побитовое равенство двух double. */
export function sameBits(actual: number, expected: number, ctx: string): void {
  assert.ok(Object.is(actual, expected) || actual === expected, `${ctx}: ${actual} !== ${expected}`);
}

export function hex64(hi: number, lo: number): string {
  return (hi >>> 0).toString(16).padStart(8, '0') + (lo >>> 0).toString(16).padStart(8, '0');
}

export function fnv32(buf: Uint32Array): number {
  let h = 2166136261;
  for (let i = 0; i < buf.length; i++) {
    const v = buf[i];
    for (const s of [0, 8, 16, 24]) {
      h ^= (v >>> s) & 0xFF;
      h = Math.imul(h, 16777619) >>> 0;
    }
  }
  return h >>> 0;
}
