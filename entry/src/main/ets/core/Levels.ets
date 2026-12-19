import { MazeGenerator } from './MazeGenerator';
import { MazeSpec } from './MazeSpec';
import { SplitMix64 } from './Rng';

/** Расчётный радиус лабиринта (экран 480 → запас 16 px под сдвиг стенок при параллаксе). */
export const DESIGN_RADIUS: number = 224.0;

export const LEVEL_TIERS: number = 6;
export const LEVEL_PER_TIER: number = 5;
export const LEVEL_COUNT: number = LEVEL_TIERS * LEVEL_PER_TIER;
export const LEVEL_FIRST_RINGS: number = 5;
export const LEVEL_CANDIDATES: number = 48;

/**
 * Описание уровня (порт LevelDef). index 0…29 (у уровней «Супер-игры» — 29, в прогресс кампании они не пишутся),
 * tier 0…5, slot 0…4 (Kotlin: number) внутри ступени; superIndex 0 — уровень кампании, ≥1 — номер в «Супер-игре».
 */
export class LevelDef {
  readonly index: number;
  readonly tier: number;
  readonly slot: number;
  readonly rings: number;
  readonly seed: number;
  readonly superIndex: number;
  /** Вес тангенциальных шагов генератора (у кампании 3.0; у «Супер-игры» варьируется). */
  readonly bias: number;

  constructor(index: number, tier: number, slot: number, rings: number, seed: number,
    superIndex: number = 0, bias: number = 3.0) {
    this.index = index;
    this.tier = tier;
    this.slot = slot;
    this.rings = rings;
    this.seed = seed;
    this.superIndex = superIndex;
    this.bias = bias;
  }

  get isSuper(): boolean {
    return this.superIndex > 0;
  }

  /** Подпись для меню: «3-2»; в «Супер-игре» — «∞7». */
  get label(): string {
    return this.isSuper ? '∞' + this.superIndex : (this.tier + 1) + '-' + (this.slot + 1);
  }

  /** Сложность 0.0…1.0 (линейно по номеру); «Супер-игра» — всегда 1.0 (красный). */
  get difficulty(): number {
    return this.isSuper ? 1.0 : this.index / (LEVEL_COUNT - 1);
  }

  spec(outerRadiusPx: number = DESIGN_RADIUS): MazeSpec {
    return MazeSpec.proportional(this.rings, this.seed, outerRadiusPx).withBias(this.bias);
  }
}

/**
 * «Супер-игра» (порт SuperMode): бесконечная последовательность лабиринтов на самом высоком уровне сложности
 * (10 колец). Уровень n детерминирован по seed забега: из CANDIDATES кандидатов берётся тот, где путь самый длинный,
 * вес тангенциальных шагов меняется (1.5…3.5).
 */
export const SUPER_RINGS: number = 10;
export const SUPER_CANDIDATES: number = 8;

export function superLevel(runSeed: number, n: number): LevelDef {
  if (!(n >= 1)) {
    throw new Error('номер уровня с 1');
  }
  const rng = SplitMix64.fromLinear(runSeed, 1000003, n);
  let bestSeed = 0;
  let bestBias = 3.0;
  let bestLen = -1;
  for (let i = 0; i < SUPER_CANDIDATES; i++) {
    rng.nextLong();
    const seed = rng.lastLo() & 0x7FFFFFFF;
    const bias = 1.5 + rng.nextInt(5) * 0.5;
    const len = MazeGenerator.generate(MazeSpec.proportional(SUPER_RINGS, seed, DESIGN_RADIUS).withBias(bias)).solution.length;
    if (len > bestLen) {
      bestLen = len;
      bestSeed = seed;
      bestBias = bias;
    }
  }
  return new LevelDef(LEVEL_COUNT - 1, LEVEL_TIERS - 1, LEVEL_PER_TIER - 1, SUPER_RINGS, bestSeed, n, bestBias);
}

/** Зашитый результат selectForTier: seed по уровням, подряд по 5 на ступень. */
const TABLE: number[] = [
  1023, 1001, 1012, 1040, 1005,
  2005, 2007, 2000, 2038, 2022,
  3041, 3046, 3007, 3042, 3030,
  4015, 4036, 4033, 4046, 4004,
  5008, 5018, 5003, 5019, 5017,
  6000, 6047, 6044, 6027, 6009,
];

export class SeedLen {
  readonly seed: number;
  readonly len: number;

  constructor(seed: number, len: number) {
    this.seed = seed;
    this.len = len;
  }
}

function buildLevels(): LevelDef[] {
  const out: LevelDef[] = [];
  for (let i = 0; i < LEVEL_COUNT; i++) {
    const tier = Math.floor(i / LEVEL_PER_TIER);
    out.push(new LevelDef(i, tier, i % LEVEL_PER_TIER, LEVEL_FIRST_RINGS + tier, TABLE[i]));
  }
  return out;
}

export class LevelCatalog {
  static readonly levels: LevelDef[] = buildLevels();

  static byIndex(i: number): LevelDef {
    const k = i < 0 ? 0 : (i > LEVEL_COUNT - 1 ? LEVEL_COUNT - 1 : i);
    return LevelCatalog.levels[k];
  }

  /** Кольца ступени. */
  static ringsForTier(tier: number): number {
    return LEVEL_FIRST_RINGS + tier;
  }

  /** Правило отбора (строит TABLE и проверяется тестом): среди 48 seed берём 5 равномерно по длине решения. */
  static selectForTier(tier: number): SeedLen[] {
    const rings = LevelCatalog.ringsForTier(tier);
    const candidates: SeedLen[] = [];
    for (let i = 0; i < LEVEL_CANDIDATES; i++) {
      const seed = 1000 * (tier + 1) + i;
      const maze = MazeGenerator.generate(MazeSpec.proportional(rings, seed, DESIGN_RADIUS));
      candidates.push(new SeedLen(seed, maze.solution.length));
    }
    candidates.sort((a: SeedLen, b: SeedLen): number => (a.len !== b.len) ? (a.len - b.len) : (a.seed - b.seed));
    const out: SeedLen[] = [];
    for (let j = 0; j < LEVEL_PER_TIER; j++) {
      out.push(candidates[Math.floor(((2 * j + 1) * LEVEL_CANDIDATES) / (2 * LEVEL_PER_TIER))]);
    }
    return out;
  }
}
