import { describe, it, expect } from '@ohos/hypium';
import { renderSong, MENU_SONG, VICTORY_SONG } from '../../../main/ets/core/ChiptuneSynth';
import { renderCutscene, CUT_H, CUT_W } from '../../../main/ets/core/Cutscene';
import { LEVEL_COUNT, LevelCatalog } from '../../../main/ets/core/Levels';
import { MazeGenerator } from '../../../main/ets/core/MazeGenerator';
import { Maze } from '../../../main/ets/core/Maze';
import { BallWorld, PhysicsConfig } from '../../../main/ets/core/Physics';
import { SplitMix64, hex32 } from '../../../main/ets/core/Rng';
import { SplitMix64 as Rng2 } from '../../../main/ets/core/Rng';
import {
  CUTSCENE_FRAME_STEP, CUTSCENE_HASHES, LEVEL_HASHES, MENU_PCM_HASH, PHYSICS_ROWS, RNG_LONGS, RNG_SEEDS, VICTORY_PCM_HASH
} from './ParityFixture';

/**
 * Проверка на САМОМ устройстве (ArkTS-рантайм часов): ядро должно давать то же, что оригинал на Kotlin.
 * Эталон снят с оригинала (golden/*.json → ParityFixture.ets). Зачем, если те же проверки идут в Node: рантайм ArkTS —
 * другой движок; здесь ловится любое расхождение целочисленной арифметики (imul, сдвиги), Float32Array, Math.* и т.п.
 * Запуск: DevEco Studio → правый клик на папке ohosTest → Run (подробнее — README, «Тесты на часах»).
 */

function fnvString(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i) & 0xFF; // строки здесь только ASCII (цифры, '|' и ',')
    h = Math.imul(h, 16777619) >>> 0;
  }
  return h >>> 0;
}

function fnvInt16(pcm: Int16Array): number {
  let h = 2166136261;
  for (let i = 0; i < pcm.length; i++) {
    const v = pcm[i];
    h ^= v & 0xFF;
    h = Math.imul(h, 16777619) >>> 0;
    h ^= (v >> 8) & 0xFF;
    h = Math.imul(h, 16777619) >>> 0;
  }
  return h >>> 0;
}

function fnvPixels(buf: Uint32Array): number {
  let h = 2166136261;
  for (let i = 0; i < buf.length; i++) {
    const v = buf[i];
    for (let s = 0; s < 32; s += 8) {
      h ^= (v >>> s) & 0xFF;
      h = Math.imul(h, 16777619) >>> 0;
    }
  }
  return h >>> 0;
}

function mazeSignature(m: Maze): string {
  let a = '';
  let b = '';
  for (let i = 0; i < m.openNext.length; i++) {
    a += m.openNext[i] !== 0 ? '1' : '0';
    b += m.openIn[i] !== 0 ? '1' : '0';
  }
  const sol: string[] = [];
  for (let i = 0; i < m.solution.length; i++) {
    sol.push(String(m.solution[i]));
  }
  return a + '|' + b + '|' + sol.join(',');
}

export default function parityTest(): void {
  describe('ParityWithKotlinOriginal', (): void => {
    it('rng_splitmix64', 0, (): void => {
      for (let c = 0; c < RNG_SEEDS.length; c++) {
        const r = SplitMix64.fromNumber(Number(RNG_SEEDS[c]));
        for (let i = 0; i < RNG_LONGS[c].length; i++) {
          r.nextLong();
          expect(hex32(r.lastHi()) + hex32(r.lastLo())).assertEqual(RNG_LONGS[c][i]);
        }
      }
      expect(new Rng2(0, 1).nextInt(7) >= 0).assertTrue();
    });

    it('all_30_mazes_identical', 0, (): void => {
      expect(LEVEL_COUNT).assertEqual(30);
      for (let i = 0; i < LEVEL_COUNT; i++) {
        const m = MazeGenerator.generate(LevelCatalog.levels[i].spec());
        expect(fnvString(mazeSignature(m))).assertEqual(LEVEL_HASHES[i]);
      }
    });

    it('cutscene_frames_pixel_identical', 0, (): void => {
      const buf = new Uint32Array(CUT_W * CUT_H);
      for (let k = 0; k < CUTSCENE_FRAME_STEP.length; k++) {
        renderCutscene(CUTSCENE_FRAME_STEP[k] * 0.05, buf);
        expect(fnvPixels(buf)).assertEqual(CUTSCENE_HASHES[k]);
      }
    });

    it('physics_trajectory_level_1_5', 0, (): void => {
      const def = LevelCatalog.levels[0];
      const maze = MazeGenerator.generate(def.spec());
      const cfg = new PhysicsConfig(def.spec().ballRadiusPx, 2.0 * maze.outerEdgeRadius / 0.09);
      cfg.gravityScale = 1.6;
      const world = new BallWorld(maze, cfg);
      const rng = SplitMix64.fromNumber(11);
      let gx = 0;
      let gy = 0;
      let nextChange = 0;
      let t = 0;
      let frame = 0;
      let row = 0;
      let maxDev = 0;
      while (row < PHYSICS_ROWS.length) {
        if (t >= nextChange) {
          nextChange = t + rng.nextDoubleRange(0.05, 0.5);
          gx = rng.nextDoubleRange(-5.5, 5.5);
          gy = rng.nextDoubleRange(-5.5, 5.5);
        }
        world.step(1.0 / 60, gx, gy, 0.0, 0.0);
        if (frame % 2 === 0 && frame / 2 % 2 === 0) {
          const w = PHYSICS_ROWS[row++];
          maxDev = Math.max(maxDev, Math.abs(world.x - w[0]), Math.abs(world.y - w[1]));
        }
        t += 1.0 / 60;
        frame++;
      }
      expect(maxDev < 1e-6).assertTrue();
    });

    it('menu_and_victory_pcm_identical_to_original', 0, (): void => {
      expect(fnvInt16(renderSong(VICTORY_SONG))).assertEqual(VICTORY_PCM_HASH);
      expect(fnvInt16(renderSong(MENU_SONG))).assertEqual(MENU_PCM_HASH);
    });
  });
}
