// Копирует entry/src/main/ets/{core,app,platform,ui}/*.ets → build/node/<dir>/*.ts.
// Исходники — подмножество ArkTS, оно же валидный TypeScript, поэтому те же файлы выполняются и проверяются в Node
// без трансформаций (кроме расширения). Относительные импорты ('../core/X') сохраняют работоспособность.
import fs from 'node:fs';
import path from 'node:path';

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const srcRoot = path.join(root, 'entry/src/main/ets');
const dstRoot = path.join(root, 'build/node');
fs.rmSync(dstRoot, { recursive: true, force: true });
let n = 0;
for (const dir of ['core', 'app', 'platform', 'ui', 'entryability']) {
  const src = path.join(srcRoot, dir);
  if (!fs.existsSync(src)) continue;
  const dst = path.join(dstRoot, dir);
  fs.mkdirSync(dst, { recursive: true });
  for (const f of fs.readdirSync(src)) {
    if (!f.endsWith('.ets')) continue;
    fs.copyFileSync(path.join(src, f), path.join(dst, f.replace(/\.ets$/, '.ts')));
    n++;
  }
}
// тесты для часов (Hypium): копия с подменой относительных путей, чтобы тот же файл выполнялся в Node
const ohTest = path.join(root, 'entry/src/ohosTest/ets/test');
if (fs.existsSync(ohTest)) {
  const dst = path.join(dstRoot, 'ohostest');
  fs.mkdirSync(dst, { recursive: true });
  for (const f of fs.readdirSync(ohTest)) {
    if (!f.endsWith('.ets')) continue;
    let t = fs.readFileSync(path.join(ohTest, f), 'utf8');
    t = t.replace(/\.\.\/\.\.\/\.\.\/main\/ets\//g, '../');
    fs.writeFileSync(path.join(dst, f.replace(/\.ets$/, '.ts')), t);
    n++;
  }
}
console.log(`sync: ${n} files → build/node/{core,app,platform,ui}`);
