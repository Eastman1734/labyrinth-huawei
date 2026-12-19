import { clamp } from './MathUtil';
import { lerpColor } from './Palette';

/**
 * Финальный мультик (порт Cutscene.kt, 20 секунд — ровно длина победной музыки): герой-шарик в сафари-шляпе выходит
 * из ворот лабиринта на рассвете и идёт по саванне; в конце прыгает от радости под конфетти.
 * Рисуется кодом на сетке 96×96 «больших пикселей» (на экране 480×480 — масштаб ×5, без сглаживания). Кадр — чистая
 * функция времени: render детерминирован. Растровых ассетов нет.
 * Буфер кадра — Uint32Array: ARGB как беззнаковое число (0xFFRRGGBB).
 */
export const CUT_W: number = 96;
export const CUT_H: number = 96;
export const CUT_DURATION_S: number = 20.0;
const HORIZON: number = 62;
const GROUND: number = 84; // линия, на которой стоят ноги героя

/** Сдвиг камеры (px мира): стоит 3 с, плавно разгоняется до 16 px/с, идёт, плавно тормозит к 17-й секунде. */
export function cameraX(t: number): number {
  const v = 16.0;
  if (t <= 3.0) {
    return 0.0;
  } else if (t <= 5.0) {
    return v * (t - 3.0) * (t - 3.0) / 4.0;
  } else if (t <= 15.5) {
    return 16.0 + v * (t - 5.0);
  } else if (t <= 17.0) {
    const tau = t - 15.5;
    return 184.0 + v * (tau - tau * tau / 3.0);
  }
  return 196.0;
}

/** Экранный x героя: выходит из ворот (0.8–3.0 с), дальше стоит на месте, камера едет за ним. */
export function heroScreenX(t: number): number {
  return 22.0 + 14.0 * clamp((t - 0.8) / 2.2, 0.0, 1.0);
}

function smooth(x: number): number {
  const c = clamp(x, 0.0, 1.0);
  return c * c * (3 - 2 * c);
}

/** Целочисленный хэш Int32 с переполнением, как в Kotlin. */
export function cutHash(n: number): number {
  let x = (Math.imul(n, 374761393) + 668265263) | 0;
  x = Math.imul(x ^ (x >>> 13), 1274126177);
  x = x ^ (x >>> 16);
  return (x & 0xFFFF) / 65535.0;
}

function rgb(hex: number): number {
  return (0xFF000000 | hex) >>> 0;
}

function mix(a: number, b: number, f: number): number {
  return lerpColor(a, b, clamp(f, 0.0, 1.0));
}

function ti(v: number): number {
  return Math.trunc(v);
}

const HERO: number = rgb(0xFF7A1A);
const HERO_D: number = rgb(0xD2570A);
const HERO_H: number = rgb(0xFFD9B0);
const HAT: number = rgb(0xD9B26F);
const HAT_D: number = rgb(0xA47E3F);
const LEG: number = rgb(0x6B4423);
const WHITE: number = rgb(0xFFFFFF);
const INK: number = rgb(0x1B1B22);
const STONE: number = rgb(0xE3CDA4);
const STONE_D: number = rgb(0xB79B6E);
const DARK_IN: number = rgb(0x1A120C);

class Pix {
  readonly buf: Uint32Array;

  constructor(buf: Uint32Array) {
    this.buf = buf;
  }

  set(x: number, y: number, c: number): void {
    if (x >= 0 && x < CUT_W && y >= 0 && y < CUT_H) {
      this.buf[y * CUT_W + x] = c;
    }
  }

  blend(x: number, y: number, c: number, a: number): void {
    if (x >= 0 && x < CUT_W && y >= 0 && y < CUT_H) {
      this.buf[y * CUT_W + x] = lerpColor(this.buf[y * CUT_W + x], c, a);
    }
  }

  rect(x: number, y: number, w: number, h: number, c: number): void {
    for (let j = y; j < y + h; j++) {
      for (let i = x; i < x + w; i++) {
        this.set(i, j, c);
      }
    }
  }

  ellipse(cx: number, cy: number, rx: number, ry: number, c: number): void {
    const j0 = ti(Math.floor(cy - ry));
    const j1 = ti(Math.floor(cy + ry));
    const i0 = ti(Math.floor(cx - rx));
    const i1 = ti(Math.floor(cx + rx));
    for (let j = j0; j <= j1; j++) {
      for (let i = i0; i <= i1; i++) {
        const dx = (i + 0.5 - cx) / rx;
        const dy = (j + 0.5 - cy) / ry;
        if (dx * dx + dy * dy <= 1.0) {
          this.set(i, j, c);
        }
      }
    }
  }
}

/** ASCII-спрайт: «.» — прозрачно, остальные символы — цвета из палитры. Все строки одной длины. */
class Sprite {
  readonly h: number;
  readonly w: number;
  private readonly data: string[];
  private readonly pal: Map<string, number>;

  constructor(rows: string[], pal: Map<string, number>) {
    this.h = rows.length;
    this.w = rows[0].length;
    this.data = rows;
    this.pal = pal;
    for (const r of rows) {
      if (r.length !== this.w) {
        throw new Error('спрайт: строки разной длины («' + r + '»)');
      }
      for (let k = 0; k < r.length; k++) {
        const ch = r.charAt(k);
        if (ch !== '.' && !pal.has(ch)) {
          throw new Error("нет цвета для '" + ch + "'");
        }
      }
    }
  }

  draw(p: Pix, x: number, y: number): void {
    for (let j = 0; j < this.h; j++) {
      for (let i = 0; i < this.w; i++) {
        const ch = this.data[j].charAt(i);
        if (ch !== '.') {
          p.set(x + i, y + j, this.pal.get(ch) as number);
        }
      }
    }
  }
}

function heroPalette(): Map<string, number> {
  const m = new Map<string, number>();
  m.set('O', HERO);
  m.set('o', HERO_D);
  m.set('h', HERO_H);
  m.set('W', WHITE);
  m.set('K', INK);
  m.set('T', HAT);
  m.set('t', HAT_D);
  m.set('L', LEG);
  return m;
}

function inkPalette(): Map<string, number> {
  const m = new Map<string, number>();
  m.set('K', INK);
  return m;
}

const HERO_BODY: string[] = [
  '...tTTt...',
  '.tTTTTTTt.',
  '..OOOOOO..',
  '.OhhOOOOOo',
  'OOOWKOWKOo',
  'OOOOOOOOOo',
  'OOOOOOOOoo',
  '.OOOOOOooo',
  '..oooooo..',
];
const LEGS_WALK_A: string[] = ['..L....L..', '.LL....LL.'];
const LEGS_WALK_B: string[] = ['...L..L...', '..LL..LL..'];
const LEGS_JUMP: string[] = ['..LL..LL..', '..........'];

const HERO_WALK_A: Sprite = new Sprite(HERO_BODY.concat(LEGS_WALK_A), heroPalette());
const HERO_WALK_B: Sprite = new Sprite(HERO_BODY.concat(LEGS_WALK_B), heroPalette());
const HERO_JUMP: Sprite = new Sprite(HERO_BODY.concat(LEGS_JUMP), heroPalette());
const BIRD_UP: Sprite = new Sprite(['K...K', '.K.K.', '..K..'], inkPalette());
const BIRD_DOWN: Sprite = new Sprite(['..K..', '.K.K.', 'K...K'], inkPalette());

/** Рисует кадр момента t (секунды; вне 0…20 зажимается) в out — CUT_W×CUT_H пикселей ARGB без прозрачности. */
export function renderCutscene(t: number, out: Uint32Array): void {
  if (out.length !== CUT_W * CUT_H) {
    throw new Error('bad buffer size');
  }
  const p = new Pix(out);
  const tt = clamp(t, 0.0, CUT_DURATION_S);
  const day = smooth(tt / 16.0); // 0 — предрассветная заря, 1 — день
  const cam = cameraX(tt);

  sky(p, tt, day);
  stars(p, tt, day);
  sun(p, tt, day);
  clouds(p, tt, cam, day);
  mountains(p, cam, day);
  hills(p, cam, day);
  ground(p, day);
  baobab(p, cam, day);
  acacias(p, cam, day);
  animals(p, tt, cam, day);
  gate(p, cam);
  foreground(p, tt, cam, day);
  hero(p, tt);
  birds(p, tt);
  confetti(p, tt);

  if (tt < 0.8) {
    const black = rgb(0);
    for (let i = 0; i < out.length; i++) {
      out[i] = lerpColor(out[i], black, 1.0 - tt / 0.8); // выход из темноты
    }
  }
}

function sky(p: Pix, t: number, day: number): void {
  const top = mix(rgb(0x1B1E4B), rgb(0x4FA3E0), day);
  const hor = mix(rgb(0xE8825A), rgb(0xBFE3F5), day);
  const glow = rgb(0xFFB347);
  for (let y = 0; y < HORIZON; y++) {
    const f = y / HORIZON;
    let c = mix(top, hor, f * f);
    const g = (1.0 - day) * Math.exp(-(HORIZON - y) / 9.0) * 0.55; // тёплое зарево у горизонта на рассвете
    c = mix(c, glow, g);
    for (let x = 0; x < CUT_W; x++) {
      p.set(x, y, c);
    }
  }
}

function stars(p: Pix, t: number, day: number): void {
  if (day > 0.4) {
    return;
  }
  for (let i = 0; i < 26; i++) {
    const x = ti(cutHash(i * 3) * CUT_W);
    const y = ti(cutHash(i * 3 + 1) * 36);
    const tw = ((t * 2.5 + i) % 2.0) < 1.0 ? 1.0 : 0.45;
    p.blend(x, y, WHITE, (1.0 - day / 0.4) * tw);
  }
}

function sun(p: Pix, t: number, day: number): void {
  const cx = 68.0;
  const cy = 70.0 + (24.0 - 70.0) * smooth(t / 19.0);
  const col = mix(rgb(0xFF8A3A), rgb(0xFFF1A8), smooth(t / 14.0));
  for (let y = 0; y < HORIZON; y++) {
    for (let x = 0; x < CUT_W; x++) {
      const d = Math.sqrt((x + 0.5 - cx) * (x + 0.5 - cx) + (y + 0.5 - cy) * (y + 0.5 - cy));
      if (d <= 7.0) {
        p.set(x, y, col);
      } else if (d <= 13.0) {
        p.blend(x, y, col, 0.28 * (1.0 - (d - 7.0) / 6.0));
      }
    }
  }
}

function clouds(p: Pix, t: number, cam: number, day: number): void {
  const c = mix(rgb(0xF3A6A0), rgb(0xFFFFFF), day);
  const ys: number[] = [14, 26, 20];
  for (let i = 0; i < ys.length; i++) {
    const y = ys[i];
    const wx = (i * 83 + 20 - t * (1.5 + i * 0.4) - cam * 0.06);
    const x = (((wx % 140) + 140) % 140) - 24;
    p.ellipse(x, y, 9.0, 2.6, c);
    p.ellipse(x + 6, y - 2.0, 6.0, 2.6, c);
    p.ellipse(x - 6, y - 1.0, 5.0, 2.0, c);
  }
}

function mountainHeight(u: number): number {
  const a = ((u % 240) + 240) % 240;
  const massif = 25.0 * smooth((46 - Math.abs(a - 90)) / 34.0); // плавный купол с плоской вершиной
  const hill = 13.0 * smooth((34 - Math.abs(a - 190)) / 26.0);
  return Math.max(massif, hill);
}

function mountains(p: Pix, cam: number, day: number): void {
  const lit = mix(rgb(0x6A5B98), rgb(0x9DB4D6), day);
  const shade = mix(rgb(0x4A3F72), rgb(0x7088AE), day);
  const snow = mix(rgb(0xF6C9C0), WHITE, day);
  const snowShade = mix(rgb(0xD9A9B0), rgb(0xDCE8F4), day);
  for (let x = 0; x < CUT_W; x++) {
    const wx = x + cam * 0.05;
    const h = ti(mountainHeight(wx));
    const rightSide = ((wx % 240) + 240) % 240 > 96.0; // правый склон в тени (солнце слева)
    for (let y = HORIZON - h; y < HORIZON; y++) {
      const depth = y - (HORIZON - h);
      const onSnow = h >= 20 && (depth < 4 || (depth < 8 && (x * 3 + y) % 5 === 0));
      p.set(x, y, onSnow ? (rightSide ? snowShade : snow) : (rightSide ? shade : lit));
    }
  }
}

function hills(p: Pix, cam: number, day: number): void {
  const c = mix(rgb(0x4A4A3A), rgb(0x6B8E4E), day);
  for (let x = 0; x < CUT_W; x++) {
    const wx = x + cam * 0.15;
    const h = ti(7 + 4 * Math.sin(wx * 0.07) + 2.5 * Math.sin(wx * 0.19));
    for (let y = HORIZON - h; y < HORIZON + 2; y++) {
      p.set(x, y, c);
    }
  }
}

function ground(p: Pix, day: number): void {
  const far = mix(rgb(0xA8703A), rgb(0xD9A441), day);
  const near = mix(rgb(0x7A4A25), rgb(0xB5772F), day);
  for (let y = HORIZON; y < CUT_H; y++) {
    const c = mix(far, near, (y - HORIZON) / (CUT_H - HORIZON));
    for (let x = 0; x < CUT_W; x++) {
      p.set(x, y, c);
    }
  }
}

function tree(p: Pix, x: number, base: number, scale: number, leaf: number): void {
  const trunk = rgb(0x4A2F1A);
  p.rect(x, base - 6 * scale, scale, 6 * scale, trunk); // ствол
  p.rect(x - scale, base - 8 * scale, scale, scale * 2, trunk); // развилка
  p.rect(x + scale, base - 8 * scale, scale, scale * 2, trunk);
  p.ellipse(x + scale / 2.0, base - 9.5 * scale, 7.0 * scale, 2.2 * scale, leaf); // плоская крона акации
  p.ellipse(x - 3.0 * scale, base - 8.5 * scale, 3.5 * scale, 1.6 * scale, leaf);
}

function acacias(p: Pix, cam: number, day: number): void {
  const leaf = mix(rgb(0x2A2A3E), rgb(0x3E7D32), day);
  const wxs: number[] = [8, 58, 112, 150, 205];
  for (const wx of wxs) {
    let x = ti((wx - cam * 0.35) % 260);
    if (x < -20) {
      x += 260;
    }
    if (x >= -16 && x <= CUT_W + 16) {
      tree(p, x, 70, 2, leaf);
    }
  }
}

function baobab(p: Pix, cam: number, day: number): void {
  let x = ti(96 - ((cam * 0.4) % 400));
  if (x < -20) {
    x += 400;
  }
  x += 40;
  if (x < -16 || x > CUT_W + 16) {
    return;
  }
  const trunk = mix(rgb(0x5A4636), rgb(0x8A6B49), day);
  const leaf = mix(rgb(0x2A2A3E), rgb(0x4A8F3A), day);
  p.rect(x - 4, 52, 9, 19, trunk);
  p.rect(x - 5, 66, 11, 5, trunk);
  p.rect(x - 3, 48, 7, 4, trunk);
  p.rect(x - 9, 47, 3, 2, trunk);
  p.rect(x + 7, 46, 3, 2, trunk);
  p.rect(x - 7, 48, 3, 4, trunk);
  p.rect(x + 5, 47, 3, 5, trunk);
  const cdx: number[] = [-9, -2, 6, 10, -6];
  const cdy: number[] = [44, 42, 43, 44, 45];
  for (let k = 0; k < cdx.length; k++) {
    p.ellipse(x + cdx[k], cdy[k], 3.5, 2.2, leaf);
  }
}

function giraffe(p: Pix, x: number, feet: number, step: boolean, day: number): void {
  const skin = mix(rgb(0xB88A2E), rgb(0xE8B33C), day);
  const spot = rgb(0x8A5A1E);
  const l = step ? 1 : 0;
  p.rect(x + 1, feet - 8, 1, 8 - l, skin);
  p.rect(x + 3, feet - 8, 1, 8 + l - 1, skin);
  p.rect(x + 9, feet - 8, 1, 8 + l - 1, skin);
  p.rect(x + 11, feet - 8, 1, 8 - l, skin); // ноги
  p.rect(x, feet - 14, 13, 6, skin); // туловище
  p.rect(x + 11, feet - 27, 3, 14, skin); // шея
  p.rect(x + 12, feet - 30, 5, 3, skin);
  p.set(x + 13, feet - 32, spot);
  p.set(x + 15, feet - 32, spot);
  p.set(x + 16, feet - 29, INK); // голова, рожки, глаз
  p.rect(x - 2, feet - 13, 2, 1, spot);
  p.set(x - 3, feet - 12, spot); // хвост
  const sxs: number[] = [2, 6, 9, 4, 11, 12, 11];
  const sys: number[] = [12, 13, 11, 10, 20, 24, 17];
  for (let k = 0; k < sxs.length; k++) {
    p.rect(x + sxs[k], feet - sys[k], 2, 2, spot);
  }
}

function elephant(p: Pix, x: number, feet: number, step: boolean, day: number): void {
  const skin = mix(rgb(0x6A6A78), rgb(0x9A9AA6), day);
  const dark = mix(rgb(0x4A4A58), rgb(0x74747F), day);
  const l = step ? 1 : 0;
  p.rect(x + 2, feet - 5, 3, 5 - l, dark);
  p.rect(x + 7, feet - 5, 3, 4 + l, dark);
  p.rect(x + 12, feet - 5, 3, 5 - l, dark);
  p.rect(x + 16, feet - 5, 3, 4 + l, dark);
  p.ellipse(x + 10.0, feet - 10.0, 10.0, 5.5, skin); // туловище
  p.ellipse(x + 19.5, feet - 12.0, 4.0, 4.5, skin); // голова
  p.rect(x + 22, feet - 11, 2, 7, skin);
  p.rect(x + 23, feet - 5, 2, 2, skin); // хобот
  p.set(x + 20, feet - 13, INK);
  p.rect(x + 22, feet - 8, 2, 1, WHITE); // глаз и бивень
  p.ellipse(x + 16.0, feet - 12.0, 2.5, 3.5, dark); // ухо
  p.rect(x - 1, feet - 12, 1, 4, dark); // хвост
}

function animals(p: Pix, t: number, cam: number, day: number): void {
  const step = ti(t * 3.0) % 2 === 0;
  const gx1 = ti(70 + t * 2.5 - cam * 0.5);
  const gx2 = ti(210 + t * 2.0 - cam * 0.5);
  const ex = ti(140 + t * 1.5 - cam * 0.5);
  if (gx1 >= -20 && gx1 <= CUT_W + 20) {
    giraffe(p, gx1, 70, step, day);
  }
  if (gx2 >= -20 && gx2 <= CUT_W + 20) {
    giraffe(p, gx2, 70, step, day);
  }
  if (ex >= -28 && ex <= CUT_W + 28) {
    elephant(p, ex, 72, step, day);
  }
}

/** Брусчатый лабиринтный бастион и ворота, из которых выходит герой; уезжает влево вместе с камерой. */
function gate(p: Pix, cam: number): void {
  const ox = -ti(cam);
  if (ox < -50) {
    return;
  }
  for (let y = 48; y < GROUND + 1; y++) {
    for (let x = 0; x <= 34; x++) {
      const row = Math.trunc((y - 48) / 4);
      const brickShift = row % 2 === 0 ? 0 : 4;
      const mortar = (y - 48) % 4 === 3 || (x + brickShift) % 8 === 7;
      p.set(ox + x, y, mortar ? STONE_D : STONE);
    }
  }
  p.rect(ox + 12, 60, 14, GROUND + 1 - 60, STONE_D); // косяк
  p.ellipse(ox + 19.0, 60.0, 7.0, 7.0, STONE_D);
  p.rect(ox + 14, 62, 10, GROUND + 1 - 62, DARK_IN);
  p.ellipse(ox + 19.0, 62.0, 5.0, 5.5, DARK_IN); // тёмный проём
}

function foreground(p: Pix, t: number, cam: number, day: number): void {
  const band = mix(rgb(0x5A3A1E), rgb(0x9A6A2C), day);
  for (let y = 80; y < CUT_H; y++) {
    for (let x = 0; x < CUT_W; x++) {
      p.set(x, y, band);
    }
  }
  const g1 = mix(rgb(0x6B6B2A), rgb(0xA6B83A), day);
  const g2 = mix(rgb(0x7A5A22), rgb(0xD1B84A), day);
  let wx = 0;
  while (wx < 400) {
    const x = ti(wx - cam);
    if (x >= -4 && x <= CUT_W + 4) {
      const h = 3 + ti(cutHash(wx) * 4);
      const sway = ti(Math.sin(t * 2.0 + wx) * 0.9);
      p.rect(x, 80 - h + 3, 1, h, g1);
      p.rect(x + 1 + Math.trunc(sway / 2), 80 - h + 2, 1, h, g2);
      p.rect(x + 2, 80 - h + 4, 1, h - 1, g1);
    }
    wx += 5 + ti(cutHash(wx + 7) * 4);
  }
  const pebble = mix(band, WHITE, 0.25);
  for (let i = 0; i < 14; i++) { // камешки на тропе
    const x = ti((((cutHash(i + 40) * 300 - cam) % 300 + 300) % 300)) - 20;
    p.set(x, 90 + ti(cutHash(i + 90) * 5), pebble);
  }
}

function hero(p: Pix, t: number): void {
  if (t < 0.8) {
    return;
  }
  const x = ti(heroScreenX(t)) - 5;
  const moving = t < 17.0;
  let y = GROUND - 11;
  let sprite: Sprite;
  if (t >= 17.2) {
    const ph = ((t - 17.2) % 0.8) / 0.8;
    const hop = Math.abs(Math.sin(Math.PI * ph)) * 7;
    y -= ti(hop);
    sprite = hop > 1.0 ? HERO_JUMP : HERO_WALK_B;
  } else if (!moving) {
    sprite = HERO_WALK_B;
  } else {
    const a = ti(t * 5.0) % 2 === 0;
    if (!a) {
      y -= 1;
    }
    sprite = a ? HERO_WALK_A : HERO_WALK_B;
  }
  sprite.draw(p, x, y);
}

function birds(p: Pix, t: number): void {
  if (t < 3.5) {
    return;
  }
  for (let i = 0; i < 4; i++) {
    const x = (((60 + i * 21 - (t - 3.5) * (6 + i)) % 140) + 140) % 140 - 20;
    const y = ti(16 + i * 7 + 2 * Math.sin(t * 1.7 + i));
    const sprite = ((t * 4 + i) % 2.0) < 1.0 ? BIRD_UP : BIRD_DOWN;
    sprite.draw(p, ti(x), y);
  }
}

function confetti(p: Pix, t: number): void {
  if (t < 17.0) {
    return;
  }
  const colors: number[] = [rgb(0xFF7A1A), rgb(0xFFD54F), rgb(0x4FC3F7), rgb(0xE05CFF), rgb(0x7CFC6A), WHITE];
  const s = t - 17.0;
  for (let i = 0; i < 46; i++) {
    const x = ti(cutHash(i * 5) * CUT_W) + ti(Math.sin(s * 3 + i) * 2);
    const y = ti(((cutHash(i * 5 + 1) * -40 + s * (14 + cutHash(i * 5 + 2) * 16)) % 110) - 6);
    const c = colors[i % colors.length];
    p.set(x, y, c);
    if (i % 3 === 0) {
      p.set(x + 1, y, c);
    }
  }
}
