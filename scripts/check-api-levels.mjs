// Сверяет уровень API (@since) КАЖДОГО платформенного вызова с целевым API проекта (compatibleSdkVersion в build-profile.json5).
// Берёт .d.ts из SDK (OHOS_SDK_JS) и список вызовов из scripts/used-apis.json. Падает, если что-то новее целевого API.
import fs from 'node:fs';
import path from 'node:path';

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const sdk = path.resolve(process.env.OHOS_SDK_JS ?? path.join(root, '../tools/interface_sdk-js'));
const target = Number(/\((\d+)\)/.exec(fs.readFileSync(path.join(root, 'build-profile.json5'), 'utf8'))[1]);
const list = JSON.parse(fs.readFileSync(path.join(root, 'scripts/used-apis.json'), 'utf8'));
let bad = 0;
for (const { file, pattern, what } of list) {
  const L = fs.readFileSync(path.join(sdk, 'api', file), 'utf8').split('\n');
  const re = new RegExp(pattern);
  const levels = [];
  L.forEach((line, i) => {
    if (!re.test(line)) return;
    const vals = [];
    for (let j = i - 1; j > Math.max(i - 80, 0); j--) {
      const m = /@since\s+(\d+)\s*(\w+)?/.exec(L[j]);
      if (m && (m[2] === undefined || m[2] === 'dynamic' || m[2] === 'dynamiconly')) vals.push(Number(m[1]));
      if (L[j].trim().startsWith('/**')) break;
    }
    if (vals.length) levels.push(Math.min(...vals));
  });
  if (!levels.length) { console.log(`?? не найдено: ${what} (${pattern})`); bad++; continue; }
  const lvl = Math.min(...levels);
  const ok = lvl <= target;
  if (!ok) bad++;
  console.log(`${ok ? 'ok ' : 'НОВЕЕ'} API ${String(lvl).padStart(2)}  ${what}`);
}
console.log(bad ? `\nПроблем: ${bad} (целевой API ${target})` : `\nвсе вызовы ≤ API ${target}`);
process.exit(bad ? 1 : 0);
