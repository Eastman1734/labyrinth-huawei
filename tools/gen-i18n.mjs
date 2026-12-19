// Генерирует core/I18n.ets из оригинального I18n.kt, чтобы 66×10 строк не переписывались руками.
// Запуск: node tools/gen-i18n.mjs <путь к I18n.kt> <куда писать I18n.ets>
import fs from 'node:fs';

const [src, dst] = process.argv.slice(2);
const kt = fs.readFileSync(src, 'utf8');

// enum S
const enumBody = kt.match(/enum class S \{([\s\S]*?)\n\}/)[1];
const keys = enumBody.split(',').map(s => s.replace(/\/\/.*$/gm, '').trim()).filter(Boolean);

// enum Lang
const langs = [...kt.matchAll(/([A-Z]{2})\("([a-z]{2})", "([^"]+)"\)/g)].map(m => ({ id: m[1], code: m[2], name: m[3] }));
if (langs.length !== 10) throw new Error('expected 10 languages, got ' + langs.length);

// TABLE rows
const rows = new Map();
for (const line of kt.split('\n')) {
  const m = line.match(/^\s*S\.(\w+) to row\((.*)\),?\s*$/);
  if (!m) continue;
  const strs = [...m[2].matchAll(/"((?:[^"\\]|\\.)*)"/g)].map(x => x[1]);
  // подстановки Kotlin: единственный «$» в таблице — литерал «$1»
  const fixed = strs.map(s => s.replace(/\\"/g, '"').replace(/\\\\/g, '\\'));
  if (fixed.length !== 10) throw new Error(`${m[1]}: ${fixed.length} strings`);
  rows.set(m[1], fixed);
}
for (const k of keys) if (!rows.has(k)) throw new Error('missing row ' + k);
if (rows.size !== keys.length) throw new Error(`rows ${rows.size} != keys ${keys.length}`);

const authors = kt.match(/const val AUTHORS = "([^"]+)"/)[1];
const q = s => JSON.stringify(s);

let out = `// ФАЙЛ СГЕНЕРИРОВАН tools/gen-i18n.mjs из оригинального I18n.kt — не править вручную.
import { formatTime } from './Progress';

/** Языки интерфейса. Порядок фиксирован: он же порядок колонок в таблице. */
export enum Lang {
${langs.map((l, i) => `  ${l.id} = ${i},`).join('\n')}
}

export const LANG_CODES: string[] = [${langs.map(l => q(l.code)).join(', ')}];
export const LANG_NATIVE_NAMES: string[] = [${langs.map(l => q(l.name)).join(', ')}];
export const LANG_COUNT: number = ${langs.length};

/** Язык по коду локали («ru», «zh-Hans-CN», «ko»…): сравниваются первые 2 символа без учёта регистра; неизвестный — английский. */
export function langFromCode(code: string | null | undefined): Lang {
  if (code === null || code === undefined) {
    return Lang.EN;
  }
  const c = code.substring(0, 2).toLowerCase();
  for (let i = 0; i < LANG_CODES.length; i++) {
    if (LANG_CODES[i] === c) {
      return i as Lang;
    }
  }
  return Lang.EN;
}

/** Ключи строк интерфейса. */
export enum S {
${keys.map((k, i) => `  ${k} = ${i},`).join('\n')}
}

export const STRING_KEY_COUNT: number = ${keys.length};
export const AUTHORS: string = ${q(authors)};

// колонки: ${langs.map(l => l.code).join(', ')}
const TABLE: string[][] = [
${keys.map(k => '  [' + rows.get(k).map(q).join(', ') + '],').join('\n')}
];

export function rawStrings(key: S): string[] {
  return TABLE[key];
}

/** Строка на языке lang; подстановки {0}, {1}… (без локалезависимого format). */
export function tr(lang: Lang, key: S, args: string[] = []): string {
  let s = TABLE[key][lang];
  for (let i = 0; i < args.length; i++) {
    s = s.split('{' + i + '}').join(args[i]);
  }
  return s;
}

export class I18n {
  readonly lang: Lang;

  constructor(lang: Lang) {
    this.lang = lang;
  }

  t(key: S, args: string[] = []): string {
    return tr(this.lang, key, args);
  }

  /** Время прохождения: «12.3 с» / «12.3 s» / «12.3 秒»; от минуты — «1:15.0». */
  time(ms: number): string {
    return formatTime(ms, this.t(S.SECONDS));
  }
}
`;
fs.writeFileSync(dst, out);
console.log(`I18n.ets: ${keys.length} keys × ${langs.length} languages`);
