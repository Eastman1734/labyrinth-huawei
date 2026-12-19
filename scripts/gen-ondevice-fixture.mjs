// Генерирует компактный набор эталонных значений для проверки на самих часах (Hypium, ArkTS-рантайм):
// golden/*.json (снято с оригинала на Kotlin) → entry/src/ohosTest/ets/test/ParityFixture.ets.
import fs from 'node:fs';
import path from 'node:path';

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const g = (n) => JSON.parse(fs.readFileSync(path.join(root, 'golden', n), 'utf8'));

function fnvString(s) {
  let h = 2166136261;
  for (const b of Buffer.from(s, 'utf8')) { h ^= b; h = Math.imul(h, 16777619) >>> 0; }
  return h >>> 0;
}
function fnvInt16(pcm) {
  let h = 2166136261;
  for (let i = 0; i < pcm.length; i++) { const v = pcm[i]; h ^= v & 0xFF; h = Math.imul(h, 16777619) >>> 0; h ^= (v >> 8) & 0xFF; h = Math.imul(h, 16777619) >>> 0; }
  return h >>> 0;
}

const levels = g('levels.json').levels.map((l) => fnvString(l.maze.openNext + '|' + l.maze.openIn + '|' + l.maze.solution.join(',')));
const rng = g('rng.json').cases.slice(0, 4).map((c) => ({ seed: c.seed, longs: c.longs.slice(0, 6) }));
const cut = g('cutscene.json');
const cutHashes = [0, 40, 100, 160, 240, 320, 380].map((i) => cut.hashes[i]);
const phys = g('physics.json').scenarios.find((s) => s.label === 'calm-l1');
const physRows = phys.rows.slice(0, 40).filter((_, i) => i % 2 === 0).map((r) => [r[0], r[1]]);
const wav = (f) => { const b = fs.readFileSync(path.join(root, 'golden', f)); const n = (b.length - 44) / 2; const a = new Int16Array(n); for (let i = 0; i < n; i++) a[i] = b.readInt16LE(44 + 2 * i); return a; };
const menuH = fnvInt16(wav('menu_theme.kt.wav')), victH = fnvInt16(wav('victory_theme.kt.wav'));
const solve = g('physics.json').solve.slice(0, 6).map((r) => r.frames);

const out = `// ФАЙЛ СГЕНЕРИРОВАН scripts/gen-ondevice-fixture.mjs из golden/*.json (эталон снят с оригинала на Kotlin). Не править вручную.
export const RNG_SEEDS: string[] = ${JSON.stringify(rng.map((c) => c.seed))};
export const RNG_LONGS: string[][] = ${JSON.stringify(rng.map((c) => c.longs))};
export const LEVEL_HASHES: number[] = ${JSON.stringify(levels)};
export const CUTSCENE_FRAME_STEP: number[] = ${JSON.stringify([0, 40, 100, 160, 240, 320, 380])};
export const CUTSCENE_HASHES: number[] = ${JSON.stringify(cutHashes.map((h) => h[1]))};
export const PHYSICS_ROWS: number[][] = ${JSON.stringify(physRows)};
export const SOLVE_FRAMES: number[] = ${JSON.stringify(solve)};
export const MENU_PCM_HASH: number = ${menuH};
export const VICTORY_PCM_HASH: number = ${victH};
`;
fs.writeFileSync(path.join(root, 'entry/src/ohosTest/ets/test/ParityFixture.ets'), out);
console.log('ParityFixture.ets: levels', levels.length, 'cutscene', cutHashes.length, 'phys rows', physRows.length);
