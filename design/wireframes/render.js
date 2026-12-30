// Turns the sheet of wireframes into one picture. Usage: node render.js sheet.html sheet.png
const { chromium } = require('playwright');
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ deviceScaleFactor: 2 });
  await page.goto('file://' + require('path').resolve(process.argv[2]));
  await page.locator('body').screenshot({ path: process.argv[3] });
  await browser.close();
})();
