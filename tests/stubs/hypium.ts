// Мини-реализация @ohos/hypium поверх node:test — чтобы тот же Parity.test.ets, что пойдёт на часы, прогнать в Node.
import { test } from 'node:test';
import assert from 'node:assert/strict';
const names: string[] = [];
export function describe(name: string, fn: () => void): void { names.push(name); fn(); names.pop(); }
export function it(name: string, _filter: number, fn: () => void): void { test(`${names.join('/')}/${name}`, () => { fn(); }); }
export function expect(actual: unknown) {
  return {
    assertEqual(want: unknown) { assert.equal(actual, want); },
    assertTrue() { assert.equal(actual, true); },
    assertFalse() { assert.equal(actual, false); },
  };
}
