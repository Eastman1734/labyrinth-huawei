// Прогон НАСТОЯЩЕГО линтера ArkTS от Huawei (правила arkts-no-any-unknown, arkts-no-structural-typing,
// arkts-no-untyped-obj-literals и т.д.) по исходникам .ets. Линтер берётся из npm-пакета ohos-typescript —
// это тот же код, который DevEco Studio запускает при сборке. Типы платформы подтягиваются из деклараций SDK
// (см. typecheck-platform.mjs: путь в OHOS_SDK_JS). Страница pages/Index.ets (struct/@Component) сюда не входит:
// её разбирает только компилятор ArkUI в DevEco.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { spawnSync } from 'node:child_process';

const require = createRequire(import.meta.url);
const ts = require('ohos-typescript');
const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const sdk = path.resolve(process.env.OHOS_SDK_JS ?? path.join(root, '../tools/interface_sdk-js'));
// подготовка пропатченных деклараций ArkUI (тот же шаг, что в typecheck-platform.mjs)
const needPatch = !fs.existsSync(path.join(root, 'build/sdk-patch/ets/common.d.ts'));
if (needPatch) spawnSync('node', [path.join(root, 'scripts/typecheck-platform.mjs')], { stdio: 'ignore', env: process.env });
const patched = path.join(root, 'build/sdk-patch/ets');

const srcRoot = path.join(root, 'entry/src/main/ets');
const dirs = ['core', 'app', 'platform', 'ui', 'entryability'];
const rootNames = [];
for (const d of dirs) for (const f of fs.readdirSync(path.join(srcRoot, d))) if (f.endsWith('.ets')) rootNames.push(path.join(srcRoot, d, f));
const decls = fs.readdirSync(patched).filter((f) => f.endsWith('.d.ts')).map((f) => path.join(patched, f));

const options = {
  target: ts.ScriptTarget.ES2021, module: ts.ModuleKind.ESNext, moduleResolution: ts.ModuleResolutionKind.NodeJs,
  strict: true, noEmit: true, skipLibCheck: true, types: [], lib: ['lib.es2021.d.ts'],
  baseUrl: root, etsAnnotationsEnable: false, skipArkTSLinter: false,
  paths: {
    '@kit.*': [path.join(sdk, 'kits/@kit.*')],
    '@ohos.*': [path.join(sdk, 'api/@ohos.*')],
    '@system.*': [path.join(sdk, 'api/@system.*')],
    '@internal/*': [path.join(sdk, 'api/@internal/*')],
  },
};
const host = ts.createIncrementalCompilerHost(options);
const builder = ts.createIncrementalProgramForArkTs({ rootNames: [...rootNames, ...decls, path.join(root, 'tests/ambient.d.ts')], options, host });
const diags = ts.ArkTSLinter_1_1.runArkTSLinter(builder, undefined, undefined, 1);
const mine = diags.filter((d) => d.file && d.file.fileName.startsWith(srcRoot));
console.log(`ArkTS-линтер: файлов ${rootNames.length}, замечаний в нашем коде: ${mine.length}`);
for (const d of mine) {
  const pos = d.file.getLineAndCharacterOfPosition(d.start);
  console.log(`  ${path.relative(srcRoot, d.file.fileName)}:${pos.line + 1}:${pos.character + 1} ${ts.flattenDiagnosticMessageText(d.messageText, '\n')}`);
}
process.exit(mine.length ? 1 : 0);
