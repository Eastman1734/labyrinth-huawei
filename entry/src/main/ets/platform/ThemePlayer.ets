import { audio } from '@kit.AudioKit';
import { SAMPLE_RATE } from '../core/ChiptuneSynth';
import { AudioPlayer } from '../app/AppController';

/**
 * Проигрыватель 8-битной темы (порт ThemePlayer): PCM 16 бит, моно, 22050 Гц — тот же формат, что у синтезатора и
 * готовых WAV в ресурсах. Играется ОДИН раз (без зацикливания), громкость 0.6, принудительная остановка через maxMs.
 * Вывод — AudioRenderer (@kit.AudioKit) в режиме обратного вызова writeData: данные подкладываются порциями из массива.
 * Каждый start() после stop() начинает тему с начала.
 */
export class ThemePlayer implements AudioPlayer {
  private readonly load: () => Int16Array;
  private readonly maxMs: number;
  private readonly volume: number;
  private pcm: Int16Array | undefined = undefined;
  private renderer: audio.AudioRenderer | undefined = undefined;
  private pos: number = 0;
  private wanted: boolean = false;
  private generation: number = 0;
  private timer: number = -1;
  private finished: boolean = false;

  /** load — поставщик PCM (разбор WAV из rawfile; запасной путь — ChiptuneSynth.renderSong). */
  constructor(load: () => Int16Array, maxMs: number, volume: number = 0.6) {
    this.load = load;
    this.maxMs = maxMs;
    this.volume = volume;
  }

  start(): void {
    if (this.wanted) {
      return;
    }
    this.wanted = true;
    this.finished = false;
    this.generation++;
    const gen = this.generation;
    if (this.pcm === undefined) {
      try {
        this.pcm = this.load();
      } catch (e) {
        this.wanted = false;
        return;
      }
    }
    this.pos = 0;
    const options: audio.AudioRendererOptions = {
      streamInfo: {
        samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_22050,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW,
      },
      rendererInfo: {
        usage: audio.StreamUsage.STREAM_USAGE_GAME,
        rendererFlags: 0,
      },
    };
    audio.createAudioRenderer(options).then((r: audio.AudioRenderer): void => {
      if (gen !== this.generation || !this.wanted) {
        r.release().catch((): void => {
        });
        return;
      }
      this.renderer = r;
      r.on('writeData', (data: ArrayBuffer): audio.AudioDataCallbackResult => {
        return this.fill(data, gen);
      });
      r.setVolume(this.volume).catch((): void => {
      });
      r.start().then((): void => {
        if (gen !== this.generation || !this.wanted) {
          this.stop();
          return;
        }
        this.timer = setTimeout((): void => {
          this.stop();
        }, this.maxMs);
      }).catch((): void => {
        this.stop();
      });
    }).catch((): void => {
      this.wanted = false;
    });
  }

  /** Заполнить буфер рендерера следующим куском PCM; после конца — тишина и остановка. */
  private fill(data: ArrayBuffer, gen: number): audio.AudioDataCallbackResult {
    const pcm = this.pcm;
    const out = new Int16Array(data);
    if (pcm === undefined || gen !== this.generation) {
      out.fill(0);
      return audio.AudioDataCallbackResult.VALID;
    }
    let n = 0;
    while (n < out.length && this.pos < pcm.length) {
      out[n++] = pcm[this.pos++];
    }
    while (n < out.length) {
      out[n++] = 0;
    }
    if (this.pos >= pcm.length && !this.finished) {
      this.finished = true;
      setTimeout((): void => {
        if (gen === this.generation) {
          this.stop();
        }
      }, 300); // дать хвосту доиграть из внутреннего буфера
    }
    return audio.AudioDataCallbackResult.VALID;
  }

  stop(): void {
    this.wanted = false;
    this.generation++;
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
    const r = this.renderer;
    this.renderer = undefined;
    if (r !== undefined) {
      r.stop().catch((): void => {
      }).finally((): void => {
        r.release().catch((): void => {
        });
      });
    }
  }
}

/** WAV из ресурсов → PCM: заголовок ровно 44 байта (его пишет наш же toWav), 16 бит, моно, little-endian. */
export function parseWav(bytes: Uint8Array): Int16Array {
  const header = 44;
  const n = Math.floor((bytes.length - header) / 2);
  const out = new Int16Array(n);
  for (let i = 0; i < n; i++) {
    const lo = bytes[header + 2 * i];
    const hi = bytes[header + 2 * i + 1];
    const v = (hi << 8) | lo;
    out[i] = v >= 32768 ? v - 65536 : v;
  }
  return out;
}

export const THEME_SAMPLE_RATE: number = SAMPLE_RATE;
