// Проверка платформенного слоя против НАСТОЯЩИХ деклараций API (.d.ts) из SDK OpenHarmony:
// имена функций, сигнатуры, типы Canvas/сенсоров/аудио/вибро проверяет компилятор, а не память автора.
// Нужен клон https://github.com/openharmony/interface_sdk-js (каталоги api и kits); путь — в OHOS_SDK_JS
// (по умолчанию ../tools/interface_sdk-js рядом с проектом).
// ВАЖНО: это проверка типов TypeScript, а не сборка ArkTS (компилятор ArkTS и правила arkts-* — только в DevEco Studio).
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const sdk = path.resolve(process.env.OHOS_SDK_JS ?? path.join(root, '../tools/interface_sdk-js'));
if (!fs.existsSync(path.join(sdk, 'api/@ohos.sensor.d.ts'))) {
  console.error(`SDK-декларации не найдены в ${sdk}. Склонируйте openharmony/interface_sdk-js и задайте OHOS_SDK_JS.`);
  process.exit(2);
}
spawnSync('node', [path.join(root, 'scripts/sync-core.mjs')], { stdio: 'inherit' });
fs.mkdirSync(path.join(root, 'build'), { recursive: true });
// Декларации ArkUI в репозитории лежат «как до упаковки SDK»: относительные импорты '../api/…' ведут не туда, а в common.d.ts
// потерян закрывающий '}' (TypeScript из-за этого вообще не выполняет проверку типов). Чиним КОПИЮ в build/, оригинал не трогаем.
const ets = path.join(sdk, 'api/@internal/component/ets');
const patched = path.join(root, 'build/sdk-patch/ets');
fs.rmSync(path.join(root, 'build/sdk-patch'), { recursive: true, force: true });
fs.mkdirSync(patched, { recursive: true });
for (const f of fs.readdirSync(ets)) {
  if (!f.endsWith('.d.ts')) continue;
  let t = fs.readFileSync(path.join(ets, f), 'utf8');
  t = t.replace(/(from\s+['"])\.\.\/api\//g, `$1${path.join(sdk, 'api')}/`);
  if (f === 'common.d.ts') {
    const marker = '/**\n * Define EdgeEffect Options.';
    const i = t.indexOf(marker);
    if (i > 0 && !/\}\s*$/.test(t.slice(Math.max(0, i - 40), i))) t = t.slice(0, i) + '}\n' + t.slice(i);
  }
  fs.writeFileSync(path.join(patched, f), t);
}
const cfg = {
  compilerOptions: {
    target: 'ES2021', module: 'ESNext', moduleResolution: 'Bundler', strict: true, noEmit: true, skipLibCheck: true,
    noUnusedLocals: true, noImplicitReturns: true, types: [], lib: ['ES2021'],
    baseUrl: '.',
    paths: {
      '@kit.*': [path.join(sdk, 'kits/@kit.*')],
      '@ohos.*': [path.join(sdk, 'api/@ohos.*')],
      '@system.*': [path.join(sdk, 'api/@system.*')],
      '@internal/*': [path.join(sdk, 'api/@internal/*')],
    },
  },
  include: [
    ...['core', 'app', 'platform', 'ui', 'entryability'].map((d) => path.join(root, 'build/node', d, '*.ts')),
    path.join(root, 'tests/ambient.d.ts'),
    path.join(patched, '*.d.ts'),
  ],
};
fs.writeFileSync(path.join(root, 'build/tsconfig.platform.json'), JSON.stringify(cfg, null, 2));
// ВАЖНО: tsc именно из пакета typescript (пакет ohos-typescript тоже кладёт свой bin/tsc, версии 4.9 — он не годится)
const tscBin = path.join(root, 'node_modules/typescript/bin/tsc');
const r = spawnSync(process.execPath, [tscBin, '-p', 'build/tsconfig.platform.json'], { cwd: root, encoding: 'utf8' });
const lines = (r.stdout + r.stderr).split('\n').filter((l) => l.includes('error TS'));
const mine = lines.filter((l) => !(l.includes('interface_sdk-js') || l.includes('sdk-patch')));
const sdkErr = lines.filter((l) => l.includes('interface_sdk-js') || l.includes('sdk-patch'));
console.log(`ошибки разбора/разрешения в декларациях SDK (не наш код): ${sdkErr.length}`);
for (const l of sdkErr.slice(0, 3)) console.log('  ' + l.replace(sdk, '<SDK>'));
if (mine.length) {
  console.error(`\nОШИБКИ В НАШЕМ КОДЕ (${mine.length}):`);
  for (const l of mine) console.error('  ' + l);
  process.exit(1);
}
console.log('платформенный слой: ошибок типов нет');
