// Saves each picture in pictures.html to docs/images/. See README.md here.
import { mkdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const here = (path) => fileURLToPath(new URL(path, import.meta.url));
const out = here('../../docs/images/');
await mkdir(out, { recursive: true });

const browser = await chromium.launch();
const page = await browser.newPage({
  viewport: { width: 1240, height: 1000 },
  deviceScaleFactor: 2,
});
await page.goto(new URL('pictures.html', import.meta.url).href);
await page.evaluate(() => document.fonts.ready);
await page.waitForLoadState('networkidle');

const broken = await page.evaluate(() =>
  [...document.images].filter((i) => !i.naturalWidth).map((i) => i.src));
if (broken.length) throw new Error(`Missing screenshots:\n${broken.join('\n')}`);

for (const picture of await page.locator('.picture').all()) {
  const id = await picture.getAttribute('id');
  await picture.screenshot({ path: `${out}${id}.png`, omitBackground: true });
  console.log(`docs/images/${id}.png`);
}
await browser.close();
