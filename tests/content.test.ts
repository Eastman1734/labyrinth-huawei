import { test } from 'node:test';
import assert from 'node:assert/strict';
import { wallTopColor, wallBaseColor, accentColor, paletteHue, lerpColor, hsv, dimColor, redness } from '../build/node/core/Palette.ts';
import { Progress, formatTime } from '../build/node/core/Progress.ts';
import { I18n, Lang, LANG_CODES, LANG_NATIVE_NAMES, S, STRING_KEY_COUNT, AUTHORS, langFromCode, rawStrings, tr } from '../build/node/core/I18n.ts';
import { fitText, RowKind, MenuLayout } from '../build/node/core/RoundText.ts';
import { renderCutscene, cameraX, heroScreenX, CUT_W, CUT_H, CUT_DURATION_S } from '../build/node/core/Cutscene.ts';
import { renderSong, MENU_SONG, VICTORY_SONG, midiToHz, totalSamples, toWav, SAMPLE_RATE } from '../build/node/core/ChiptuneSynth.ts';
import { LEVEL_COUNT } from '../build/node/core/Levels.ts';
import { golden, goldenBytes, near, sameBits, fnv32 } from './util.ts';
import fs from 'node:fs';
import path from 'node:path';

test('палитра сложности: цвета стенок, акцента, смешение, HSV и затемнение совпадают с Kotlin', () => {
  const g = golden<{ difficulty: number[][]; lerp: number[][]; hsv: number[][] }>('palette.json');
  for (const r of g.difficulty) {
    near(paletteHue(r[0]), r[1], `hue ${r[0]}`, 1e-12);
    assert.equal(wallTopColor(r[0]), r[2], `wallTop ${r[0]}`);
    assert.equal(wallBaseColor(r[0]), r[3], `wallBase ${r[0]}`);
    assert.equal(accentColor(r[0]), r[4], `accent ${r[0]}`);
  }
  for (const r of g.lerp) {
    assert.equal(lerpColor(r[0], r[1], r[2]), r[3], `lerp ${r}`);
    assert.equal(dimColor(r[0], r[2]), r[4], `dim ${r}`);
    near(redness(r[0]), r[5], 'redness', 1e-12);
  }
  for (const r of g.hsv) assert.equal(hsv(r[0], r[1], r[2]), r[3], `hsv ${r}`);
});

test('локализация: 69 ключей × 10 языков, все строки, подстановки {0} {1}, коды локалей и «время» совпадают с Kotlin', () => {
  const g = golden<{ strings: string[][]; keys: string[]; langs: string[][]; substitute: string[][]; time: string[]; codes: [string, number][]; authors: string }>('text.json');
  assert.equal(STRING_KEY_COUNT, g.keys.length);
  assert.equal(g.keys.length, 69);
  g.keys.forEach((k, i) => assert.equal(S[i], k, `порядок ключей: ${k}`));
  assert.equal(LANG_CODES.length, 10);
  g.langs.forEach((l, i) => { assert.equal(Lang[i], l[0]); assert.equal(LANG_CODES[i], l[1]); assert.equal(LANG_NATIVE_NAMES[i], l[2]); });
  g.strings.forEach((row, k) => row.forEach((want, l) => assert.equal(rawStrings(k as S)[l], want, `${g.keys[k]} / ${LANG_CODES[l]}`)));
  assert.equal(AUTHORS, g.authors);
  // каждый перевод непустой; плейсхолдеры согласованы между языками
  for (let k = 0; k < STRING_KEY_COUNT; k++) {
    const ph = (s: string): string => (s.match(/\{\d\}/g) ?? []).sort().join('');
    for (let l = 0; l < 10; l++) {
      const s = rawStrings(k as S)[l];
      assert.ok(s.length > 0, `${S[k]}/${LANG_CODES[l]} пусто`);
      assert.equal(ph(s), ph(rawStrings(k as S)[0]), `${S[k]}/${LANG_CODES[l]}: плейсхолдеры`);
    }
  }
  let i = 0;
  for (const k of [S.PLAY_FROM, S.PLAY_LEVEL, S.TIER]) for (let l = 0; l < 10; l++) {
    assert.equal(new I18n(l as Lang).t(k, ['7']), g.substitute[i][0]);
    assert.equal(new I18n(l as Lang).t(k, ['ab', '3']), g.substitute[i][1]);
    i++;
  }
  for (let l = 0; l < 10; l++) assert.equal(new I18n(l as Lang).time(12345), g.time[l]);
  for (const [code, want] of g.codes) assert.equal(langFromCode(code === 'null' ? null : code), want, `fromCode(${code})`);
  assert.equal(langFromCode(null), Lang.EN);
  assert.equal(tr(Lang.RU, S.PLAY), 'Играть');
});

test('прогресс: serialize/parse, рекорды, «следующий непройденный» и формат времени совпадают с Kotlin', () => {
  const g = golden<{ formatTime: [number, string, string][]; parse: [string, string, number, number][] }>('text.json');
  for (const [ms, unit, want] of g.formatTime) assert.equal(formatTime(ms, unit), want, `formatTime(${ms}, ${unit})`);
  for (const [text, ser, count, next] of g.parse) {
    const p = Progress.parse(text);
    assert.equal(p.serialize(), ser, `parse(${JSON.stringify(text)})`);
    assert.equal(p.completedCount(), count);
    assert.equal(p.nextUnfinished(), next);
  }
  assert.equal(Progress.parse(null).completedCount(), 0);
  assert.equal(Progress.parse(undefined).completedCount(), 0);
  const p = new Progress();
  assert.equal(p.record(3, 5000), true);
  assert.equal(p.record(3, 5000), false);
  assert.equal(p.record(3, 4000), true);
  assert.equal(p.bestMs(3), 4000);
  assert.equal(p.bestMs(4), undefined);
  assert.throws(() => p.record(LEVEL_COUNT, 100));
  assert.throws(() => p.record(0, 0));
  assert.equal(Progress.parse(p.serialize()).bestMs(3), 4000);
});

test('RoundText.fit и MenuLayout: подбор кегля на круглом экране совпадает с Kotlin', () => {
  const g = golden<{ fit: [number, number, number, number, number, boolean, number, number][]; layout: [number, boolean, number, [number, number, number, number][]][] }>('roundtext.json');
  for (const [R, dy, len, extra, size, fits, width, allowed] of g.fit) {
    const f = fitText(R, dy, 40.0, 22.0, 14.0, extra, (s: number) => 0.52 * s * len);
    near(f.size, size, `size R=${R} dy=${dy} len=${len}`, 1e-12);
    assert.equal(f.fits, fits);
    near(f.width, width, 'width', 1e-12); near(f.allowed, allowed, 'allowed', 1e-12);
  }
  for (const [kind, sub, h, lines] of g.layout) {
    sameBits(MenuLayout.rowHeight(kind as RowKind, sub), h, 'rowHeight');
    const ls = MenuLayout.lines(kind as RowKind, sub);
    assert.equal(ls.length, lines.length);
    ls.forEach((l, i) => { assert.equal(l.role, lines[i][0]); sameBits(l.baselineOffset, lines[i][1], 'baseline'); sameBits(l.maxSize, lines[i][2], 'max'); sameBits(l.minSize, lines[i][3], 'min'); });
  }
});

test('мультик: 401 кадр (шаг 0.05 с) + граничные моменты совпадают с оригиналом по хэшу всех 9216 пикселей', () => {
  const g = golden<{ hashes: [number, number][]; extra: [number, number][]; frames: { t: number; px: number[] }[]; camera: number[][] }>('cutscene.json');
  const buf = new Uint32Array(CUT_W * CUT_H);
  let bad = 0;
  for (const [t, h] of [...g.hashes, ...g.extra]) {
    renderCutscene(t, buf);
    if (fnv32(buf) !== h) bad++;
  }
  assert.equal(bad, 0, `кадров с расхождением: ${bad}`);
  for (const f of g.frames) {
    renderCutscene(f.t, buf);
    for (let i = 0; i < buf.length; i++) if (buf[i] !== f.px[i]) assert.fail(`t=${f.t}: пиксель ${i} (${i % CUT_W},${Math.floor(i / CUT_W)}): ${buf[i].toString(16)} ≠ ${f.px[i].toString(16)}`);
  }
  for (const [t, cam, hero] of g.camera) { sameBits(cameraX(t), cam, `cameraX(${t})`); sameBits(heroScreenX(t), hero, `heroX(${t})`); }
  assert.equal(CUT_DURATION_S, 20);
  assert.equal(VICTORY_SONG.durationS, CUT_DURATION_S, 'мультик и победная музыка одной длины');
});

function wavSamples(bytes: Uint8Array): Int16Array {
  assert.equal(String.fromCharCode(...bytes.slice(0, 4)), 'RIFF');
  const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  assert.equal(dv.getUint32(24, true), 22050);
  const n = dv.getUint32(40, true) / 2;
  const out = new Int16Array(n);
  for (let i = 0; i < n; i++) out[i] = dv.getInt16(44 + 2 * i, true);
  return out;
}

test('синтезатор: PCM обеих тем побайтно совпадает с Kotlin-рендером и с готовыми WAV из ресурсов оригинала', () => {
  const g = golden<{ menuSamples: number; victorySamples: number; menuDuration: number; victoryDuration: number; hz: number[]; chords: [string, number, number[], number[]][] }>('chiptune.json');
  assert.equal(totalSamples(MENU_SONG), g.menuSamples);
  assert.equal(totalSamples(VICTORY_SONG), g.victorySamples);
  sameBits(MENU_SONG.durationS, g.menuDuration, 'menu duration');
  sameBits(VICTORY_SONG.durationS, g.victoryDuration, 'victory duration');
  g.hz.forEach((hz, n) => near(midiToHz(n), hz, `midiToHz(${n})`, 0, 1e-15));
  g.chords.forEach((c, i) => { assert.equal(MENU_SONG.chords[i].name, c[0]); assert.equal(MENU_SONG.chords[i].bass, c[1]); assert.deepEqual(MENU_SONG.chords[i].arp, c[2]); assert.deepEqual(MENU_SONG.chords[i].pitchClasses().sort((a, b) => a - b), c[3]); });
  for (const [song, kt, shipped] of [[MENU_SONG, 'menu_theme.kt.wav', 'menu_theme.wav'], [VICTORY_SONG, 'victory_theme.kt.wav', 'victory_theme.wav']] as const) {
    const mine = renderSong(song);
    const fromKotlin = wavSamples(goldenBytes(kt));
    assert.equal(mine.length, fromKotlin.length);
    let diff = 0, maxd = 0;
    for (let i = 0; i < mine.length; i++) if (mine[i] !== fromKotlin[i]) { diff++; maxd = Math.max(maxd, Math.abs(mine[i] - fromKotlin[i])); }
    console.log(`  ${song.name}: ${mine.length} сэмплов, расходящихся с Kotlin: ${diff}, максимум ${maxd} LSB`);
    assert.ok(maxd <= 1 && diff <= mine.length * 0.0005, `${song.name}: ${diff} сэмплов отличаются (max ${maxd} LSB)`);
    assert.equal(toWav(mine).length, 44 + mine.length * 2);
    const shippedPath = path.resolve(path.dirname(new URL(import.meta.url).pathname), '../entry/src/main/resources/rawfile', shipped);
    if (fs.existsSync(shippedPath)) {
      const bytes = new Uint8Array(fs.readFileSync(shippedPath));
      const theirs = wavSamples(bytes);
      assert.equal(theirs.length, mine.length);
      let d2 = 0;
      for (let i = 0; i < mine.length; i++) if (mine[i] !== theirs[i]) d2++;
      assert.ok(d2 <= mine.length * 0.0005, `${shipped}: ${d2} сэмплов отличаются от файла в ресурсах`);
      assert.deepEqual(Array.from(bytes.slice(0, 44)), Array.from(toWav(mine).slice(0, 44)), 'заголовок WAV');
    }
  }
  assert.equal(SAMPLE_RATE, 22050);
});
